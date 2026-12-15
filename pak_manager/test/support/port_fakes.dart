// Fake dùng chung cho port, timer và `SecureKey`: Dart thuần, không phụ
// thuộc Flutter, nên test core, service lẫn UI đều dùng được. Không gọi
// libsodium thật hay plugin; chỉ dữ liệu giả.

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:pak_manager/core/crypto/random_source.dart';
import 'package:pak_manager/core/ports/app_directory_port.dart';
import 'package:pak_manager/core/ports/backup_port.dart';
import 'package:pak_manager/core/ports/clipboard_port.dart';
import 'package:pak_manager/core/ports/clock_port.dart';
import 'package:pak_manager/core/ports/file_sync_port.dart';
import 'package:pak_manager/core/ports/system_info_port.dart';
import 'package:sodium/sodium_sumo.dart';

import '../core/vault_fixture.dart' show seq;

/// `SecureKey` giả [length] byte toàn 0 (mặc định 32), chỉ ghi nhận
/// `dispose`.
final class FakeSecureKey implements SecureKey {
  FakeSecureKey({this.length = 32});

  @override
  final int length;

  bool disposed = false;

  @override
  void dispose() => disposed = true;

  @override
  T runUnlockedSync<T>(SecureCallbackFn<T> callback, {bool writable = false}) =>
      callback(Uint8List(length));

  @override
  FutureOr<T> runUnlockedAsync<T>(
    SecureCallbackFn<FutureOr<T>> callback, {
    bool writable = false,
  }) => callback(Uint8List(length));

  @override
  Uint8List extractBytes() => Uint8List(length);

  @override
  SecureKey copy() => FakeSecureKey(length: length);
}

/// Đồng hồ đơn điệu giả: [ms] đặt tay; [error] khác `null` thì ném. [boot]
/// là `bootId` (đổi tay để mô phỏng khởi động lại máy); [bootError] khác
/// `null` thì `bootId()` ném.
final class FakeClock implements ClockPort {
  FakeClock([this.ms = 1000000]);

  int ms;
  Object? error;

  String boot = 'fake-boot';
  Object? bootError;

  /// Khác `null` thì [monotonicMs] chờ nó rồi mới đọc [ms]/[error].
  Completer<void>? hold;

  /// Số lần đọc [monotonicMs].
  int reads = 0;

  /// Số lần đọc [bootId] (tính cả lần ném [bootError]).
  int bootReads = 0;

  void advance(Duration d) => ms += d.inMilliseconds;

  @override
  Future<int> monotonicMs() async {
    reads++;
    final gate = hold;
    if (gate != null) {
      await gate.future;
    }
    final e = error;
    if (e != null) {
      Error.throwWithStackTrace(e, StackTrace.current);
    }
    return ms;
  }

  @override
  Future<String> bootId() async {
    bootReads++;
    final e = bootError;
    if (e != null) {
      Error.throwWithStackTrace(e, StackTrace.current);
    }
    return boot;
  }
}

/// Timer giả do [FakeTimers.create] dựng; chỉ chạy khi test gọi [fire].
final class FakeTimer implements Timer {
  FakeTimer(this.duration, this._wake);

  final Duration duration;
  final void Function() _wake;
  bool _active = true;

  @override
  bool get isActive => _active;

  @override
  int get tick => 0;

  @override
  void cancel() => _active = false;

  void fire() {
    if (_active) {
      _active = false;
      _wake();
    }
  }
}

/// Nhà máy timer giả (tear-off [create] thay cho `Timer.new`): không timer
/// nào tự chạy, test bắn bằng [FakeTimer.fire] hoặc [fireAll].
final class FakeTimers {
  final List<FakeTimer> created = [];

  Timer create(Duration duration, void Function() wake) {
    final timer = FakeTimer(duration, wake);
    created.add(timer);
    return timer;
  }

  /// Timer còn hiệu lực.
  List<FakeTimer> get active => created.where((t) => t.isActive).toList();

  /// Bắn mọi timer còn hiệu lực.
  void fireAll() {
    for (final t in active) {
      t.fire();
    }
  }
}

/// fsync thư mục giả: mỗi lần gọi ghi đường dẫn vào [calls], gọi [onCall]
/// rồi ném [error] nếu [failAlways] hoặc đây là lần gọi thứ [failAt] (đếm
/// từ 1).
final class RecordingFileSync implements FileSyncPort {
  RecordingFileSync({
    this.failAt,
    this.failAlways = false,
    this.onCall,
    this.error = const FileSystemException('fsync giả lỗi'),
  });

  final int? failAt;
  final bool failAlways;

  /// Chạy sau khi ghi [calls], trước khi (có thể) ném; ví dụ để chụp trạng
  /// thái file lúc fsync.
  final void Function(String path)? onCall;

  /// Lỗi ném ra khi fsync thất bại.
  final Object error;

  /// Đường dẫn của từng lần gọi, theo thứ tự.
  final List<String> calls = [];

  @override
  Future<void> fsyncDirectory(String path) async {
    calls.add(path);
    onCall?.call(path);
    if (failAlways || calls.length == failAt) {
      Error.throwWithStackTrace(error, StackTrace.current);
    }
  }
}

/// Cờ loại khỏi backup giả: chỉ ghi đường dẫn vào [calls].
final class RecordingBackup implements BackupPort {
  /// Thư mục của từng lần gọi, theo thứ tự.
  final List<String> calls = [];

  @override
  Future<void> excludeFromBackup(String dirPath) async => calls.add(dirPath);
}

/// API Android giả: trả [sdkInt]; `null` thì ném [error] (mặc định
/// `StateError`) như kênh nền tảng lỗi.
final class FakeSystemInfo implements SystemInfoPort {
  FakeSystemInfo(this.sdkInt, {this.error});

  final int? sdkInt;

  /// Lỗi ném ra khi [sdkInt] là `null`.
  final Object? error;

  @override
  Future<int> androidSdkInt() async {
    final value = sdkInt;
    if (value == null) {
      Error.throwWithStackTrace(
        error ?? StateError('API Android giả lỗi'),
        StackTrace.current,
      );
    }
    return value;
  }
}

/// Clipboard giả (chỉ dữ liệu giả): ghi lại mọi lời gọi; [owner] là nonce
/// của lần copy đang nằm trên clipboard (`null` = clipboard đã bị xóa hoặc
/// người dùng copy thứ khác, xem [otherAppCopied]). [copyError] /
/// [clearError] khác `null` thì lời gọi tương ứng ném; [copyHold] /
/// [clearHold] khác `null` thì lời gọi treo tới khi test hoàn tất nó (sau
/// khi đã ghi nhận và áp lên clipboard giả, như native nhận lệnh theo thứ
/// tự gọi).
final class FakeClipboardPort implements ClipboardPort {
  /// Từng lần `copy`, theo thứ tự.
  final List<({String value, String nonce, int expireMs})> copies = [];

  /// Nonce của từng lần `clearIfOurs`, theo thứ tự.
  final List<String> clears = [];

  /// Kết quả của từng lần `clearIfOurs`, theo thứ tự.
  final List<bool> clearResults = [];

  /// Nonce của lần copy còn trên clipboard.
  String? owner;

  /// Giá trị còn trên clipboard (giả).
  String? content;

  Object? copyError;
  Object? clearError;
  Completer<void>? copyHold;
  Completer<void>? clearHold;

  /// Mọi lời gọi theo thứ tự: `copy:<nonce>` / `clear:<nonce>`.
  final List<String> log = [];

  /// Người dùng copy thứ khác ở app khác.
  void otherAppCopied([String value = 'thứ khác']) {
    owner = null;
    content = value;
  }

  @override
  Future<void> copy(
    String value, {
    required String nonce,
    required int expireMs,
  }) async {
    copies.add((value: value, nonce: nonce, expireMs: expireMs));
    log.add('copy:$nonce');
    final e = copyError;
    if (e != null) {
      Error.throwWithStackTrace(e, StackTrace.current);
    }
    owner = nonce;
    content = value;
    final gate = copyHold;
    if (gate != null) {
      await gate.future;
    }
  }

  @override
  Future<bool> clearIfOurs(String nonce) async {
    clears.add(nonce);
    log.add('clear:$nonce');
    final e = clearError;
    if (e != null) {
      Error.throwWithStackTrace(e, StackTrace.current);
    }
    final ours = owner == nonce;
    if (ours) {
      owner = null;
      content = null;
    }
    clearResults.add(ours);
    final gate = clearHold;
    if (gate != null) {
      await gate.future;
    }
    return ours;
  }
}

/// Thư mục ứng dụng giả luôn lỗi (`StateError`).
final class FailingDirectory implements AppDirectoryPort {
  @override
  Future<String> applicationSupportPath() async =>
      throw StateError('không có thư mục');
}

/// Thư mục ứng dụng giả treo tới khi test hoàn tất [completer]; đếm số lần
/// gọi ở [calls].
final class PendingDirectory implements AppDirectoryPort {
  final Completer<String> completer = Completer<String>();
  int calls = 0;

  @override
  Future<String> applicationSupportPath() {
    calls++;
    return completer.future;
  }
}

/// Lỗi giả mô phỏng app bị tắt giữa chừng (ném từ hook của test).
final class SimulatedCrash implements Exception {}

/// [RandomSource] tất định: mỗi lần gọi trả một dãy byte mới; [requested]
/// ghi lại độ dài từng lần gọi.
final class CountingRandom implements RandomSource {
  int _next = 1;
  final List<int> requested = [];

  @override
  Uint8List bytes(int length) {
    requested.add(length);
    return seq((_next++) * 7, length);
  }
}

/// Đồng hồ hiệu chỉnh KDF giả: mỗi lần đọc tăng 1000 ms nên hiệu chỉnh nhận
/// ngay lần đầu. Truyền thẳng làm `nowMs` của `AccountService`.
int Function() kdfClock() {
  var now = 0;
  return () {
    final value = now;
    now += 1000;
    return value;
  };
}
