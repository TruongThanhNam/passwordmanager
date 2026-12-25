// Dựng `AccountService` thật trên thư mục tạm, KDF giả; dùng chung cho
// `test/services/account_service_*_test.dart`. Trạng thái là biến top-level
// vì mỗi file test chạy trong isolate riêng; `setUp` đặt lại trước từng test.

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pak_manager/core/crypto/kdf.dart';
import 'package:pak_manager/core/crypto/random_source.dart';
import 'package:pak_manager/core/format/guard_codec.dart';
import 'package:pak_manager/core/guard/guard_state.dart';
import 'package:pak_manager/core/io/atomic_file_writer.dart';
import 'package:pak_manager/core/io/pak_paths.dart';
import 'package:pak_manager/core/ports/file_sync_port.dart';
import 'package:pak_manager/services/account_service.dart';
import 'package:pak_manager/services/lockout_guard.dart';
import 'package:pak_manager/services/settings_store.dart';
import 'package:pak_manager/services/wipe_coordinator.dart';
import 'package:sodium/sodium_sumo.dart';

import '../core/vault_fixture.dart';
import 'port_fakes.dart';
import 'sandbox.dart';

/// Mật khẩu giả (đã qua `PasswordPolicy` trong UI).
const accountPassword = 'fake purple lantern 42 drift';

/// KEK giả cố định mà `derive` giả trả về (không chạy Argon2id thật).
Uint8List accountKekBytes() => seq(0xA0, kekBytes);

/// KEK thật (bọc `SecureKey` của libsodium) ghi nhận `dispose`, để kiểm
/// service luôn hủy KEK do `derive` trả về.
final class TrackedKey implements SecureKey {
  TrackedKey(this._inner);

  final SecureKey _inner;
  bool disposed = false;

  @override
  int get length => _inner.length;

  @override
  void dispose() {
    disposed = true;
    _inner.dispose();
  }

  @override
  T runUnlockedSync<T>(SecureCallbackFn<T> callback, {bool writable = false}) =>
      _inner.runUnlockedSync(callback, writable: writable);

  @override
  FutureOr<T> runUnlockedAsync<T>(
    SecureCallbackFn<FutureOr<T>> callback, {
    bool writable = false,
  }) => _inner.runUnlockedAsync(callback, writable: writable);

  @override
  Uint8List extractBytes() => _inner.extractBytes();

  @override
  SecureKey copy() => _inner.copy();
}

late SodiumSumo sodium;
late Directory sandbox;
late PakPaths paths;
late FakeClock clock;

/// Mọi bước `WipeCoordinator` đã chạy trong test hiện tại (spy qua
/// `onStep`): `corrupt`/`retry` không bao giờ được thêm bước nào.
late List<WipeStep> wipeSteps;

/// Mọi KEK mà `derive` mặc định đã trả về trong test hiện tại.
late List<TrackedKey> keks;

/// `derive` đã chạy và mọi KEK nó trả về đều đã bị hủy.
void expectKeksDisposed() {
  expect(keks, isNotEmpty);
  expect(keks.map((k) => k.disposed), everyElement(isTrue));
}

/// Đăng ký dựng và dọn thư mục tạm cho mỗi test; gọi đầu `main`.
void setUpAccountService() {
  setUpAll(() async => sodium = await initSodium());

  setUp(() {
    sandbox = Directory.systemTemp.createTempSync('pak_account_');
    paths = PakPaths(sandbox.path);
    keks = [];
    wipeSteps = [];
    // Đủ lớn để mọi mốc chờ giả đều không âm.
    clock = FakeClock(const Duration(hours: 10).inMilliseconds);
    // `pak/` do StorageBootstrap tạo; service không tạo thư mục cha.
    Directory(paths.pakDir).createSync();
  });
  tearDown(() => deleteSandbox(sandbox));
}

/// Tên file (không đường dẫn) trong `vault/`, đã sắp xếp.
List<String> vaultNames() {
  final dir = Directory(paths.vaultDir);
  if (!dir.existsSync()) {
    return const [];
  }
  return [
    for (final e in dir.listSync())
      e.uri.pathSegments.lastWhere((s) => s.isNotEmpty),
  ]..sort();
}

/// Writer thật, ghi nhận thứ tự commit (tên file lúc rename) và có thể
/// mô phỏng lỗi khi ghi [failFile].
AtomicFileWriter recordingWriter(
  FileSyncPort sync,
  List<String> commits, {
  String? failFile,
}) => AtomicFileWriter(
  sync,
  onStep: (step) {
    final tmps = [
      for (final name in vaultNames())
        if (name.endsWith('.tmp')) name.substring(0, name.length - 4),
    ];
    if (failFile != null &&
        step == AtomicWriteStep.writeTmp &&
        tmps.contains(failFile)) {
      throw SimulatedCrash();
    }
    if (step == AtomicWriteStep.rename) {
      commits.addAll(tmps);
    }
  },
);

/// Bytes của `guard`, hoặc `null` khi chưa có file.
List<int>? guardBytes() {
  final file = File(paths.guardFile);
  return file.existsSync() ? file.readAsBytesSync() : null;
}

/// Trạng thái `guard` trên đĩa (file phải đọc được).
GuardState diskState() => (GuardCodec.decode(guardBytes()!) as GuardOk).state;

/// `failCount` trên đĩa (file phải đọc được).
int diskFailCount() => diskState().failCount;

void writeGuard(int failCount) =>
    File(paths.guardFile)
        .writeAsBytesSync(GuardCodec.encode(GuardState(failCount: failCount)));

AccountService service({
  required AtomicFileWriter writer,
  required FileSyncPort fileSync,
  RandomSource? random,
  Future<SecureKey?> Function(Uint8List, Uint8List, KdfParams)? derive,
  LockoutGuard? guard,
  SettingsStore? settings,
  int Function()? nowUtcMs,
  int dataFileCap = AccountService.maxDataFileBytes,
  Future<FileSystemEntityType> Function(String path)? entityType,
}) {
  final lockout =
      guard ??
      LockoutGuard(
        sodium: sodium,
        writer: writer,
        path: paths.guardFile,
        clock: clock,
      );
  return AccountService(
    sodium: sodium,
    random: random ?? CountingRandom(),
    writer: writer,
    fileSync: fileSync,
    paths: paths,
    guard: lockout,
    wipe: WipeCoordinator(
      paths: paths,
      guard: lockout,
      settings: settings ?? SettingsStore.inMemory(),
      fileSync: fileSync,
      onStep: wipeSteps.add,
    ),
    deriveKek:
        derive ??
        (_, _, _) async {
          final kek = TrackedKey(sodium.secureCopy(accountKekBytes()));
          keks.add(kek);
          return kek;
        },
    // Mỗi lần KDF "mất" 1000 ms: hiệu chỉnh nhận ngay lần đầu.
    nowMs: kdfClock(),
    nowUtcMs: nowUtcMs,
    dataFileCap: dataFileCap,
    entityType: entityType,
  );
}

/// `stat` báo nhầm `notFound` cho `vault/header` dù file còn sống
/// (`DW-2.3-1`); đường dẫn khác dùng `stat` thật.
Future<FileSystemEntityType> blindToHeader(String path) async =>
    path == paths.headerFile
    ? FileSystemEntityType.notFound
    : FileSystemEntity.type(path, followLinks: false);
