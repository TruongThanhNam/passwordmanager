import 'dart:async';

import '../core/crypto/random_source.dart';
import '../core/model/settings.dart';
import '../core/ports/clipboard_port.dart';
import '../core/ports/clock_port.dart';
import 'session_controller.dart' show TimerFactory;

/// Số byte ngẫu nhiên của nonce một lần copy (ghi dạng hex chữ thường).
const int clipboardNonceBytes = 16;

/// Kết quả [ClipboardService.copy].
sealed class CopyResult {
  const CopyResult();
}

/// Đã ghi lên clipboard; nơi gọi hiện toast `toast.copied`.
final class Copied extends CopyResult {
  const Copied();

  @override
  String toString() => 'Copied()';
}

/// Không ghi được (đồng hồ hoặc native lỗi, hoặc khóa/xóa dữ liệu chen vào):
/// không toast.
final class CopyFailed extends CopyResult {
  const CopyFailed();

  @override
  String toString() => 'CopyFailed()';
}

/// Hạn của bản ghi phải xóa ở lần [ClipboardService.onResume] kế tiếp:
/// nhỏ hơn mọi giá trị `monotonicMs` (luôn ≥ 0).
const int _dueNow = -1;

Timer _realTimer(Duration duration, void Function() wake) =>
    Timer(duration, wake);

/// Bản ghi lần copy gần nhất: chỉ nonce và hạn (ms đơn điệu). Không giữ
/// giá trị đã copy, không giữ digest (AD-17, AD-22).
final class _Entry {
  const _Entry(this.nonce, this.deadline);

  final String nonce;
  final int deadline;
}

/// Lối duy nhất ghi clipboard (AD-17). Không đọc nội dung clipboard.
///
/// - [copy]: hạn = `monotonicMs` lúc copy + `clipboardMin` của cài đặt hiện
///   tại (chụp lúc copy). Copy mới thay bản ghi cũ và hẹn lại timer.
/// - Timer chỉ đánh thức và chỉ chạy khi app có focus: [enteredBackground]
///   (gọi cả lúc `inactive`) hủy timer; [onResume] xóa nếu đã quá hạn, chưa
///   thì hẹn phần còn lại. Mọi hạn tính bằng [ClockPort]; đồng hồ lỗi thì
///   xóa (fail closed).
/// - [clearIfOurs] (khóa ở tiền cảnh, xóa dữ liệu) xóa bất kể hạn.
/// - Không gọi native lúc mất focus: Android 10+ khi đó không cho đọc
///   `getPrimaryClipDescription()` (trả `null`), nên native sẽ báo "không
///   phải của app" và bản ghi bị bỏ trong khi mật khẩu còn trên clipboard.
///   Việc xóa dồn lại cho [onResume] kế tiếp.
///
/// Xóa luôn qua [ClipboardPort.clearIfOurs]: native chỉ xóa khi clipboard
/// vẫn là lần copy mang nonce đó. Không có thông báo khi xóa; không method
/// nào ném.
final class ClipboardService {
  ClipboardService(
    this._port,
    this._clock,
    this._random, {
    this._limits = _defaultLimits,
    this._timerFactory = _realTimer,
  });

  static Settings _defaultLimits() => Settings.defaults;

  final ClipboardPort _port;
  final ClockPort _clock;
  final RandomSource _random;
  final Settings Function() _limits;
  final TimerFactory _timerFactory;

  _Entry? _entry;
  Timer? _timer;
  bool _inBackground = false;
  bool _disposed = false;

  /// Tăng mỗi lần [clearIfOurs]; copy đang chờ đồng hồ mà thấy số này đổi
  /// thì không ghi (khóa hay xóa dữ liệu đã chen vào).
  int _clearGen = 0;

  /// Còn bản ghi của một lần copy chưa xóa (cho test).
  bool get hasPending => _entry != null;

  /// Ghi [value] lên clipboard. Bản ghi mới được đặt trước lời gọi native,
  /// để [clearIfOurs] chen vào lúc đang ghi vẫn xóa đúng lần copy này.
  Future<CopyResult> copy(String value) async {
    if (_disposed) {
      return const CopyFailed();
    }
    final ttlMs = _limits().clipboardMin * Duration.millisecondsPerMinute;
    final clearGen = _clearGen;
    final String nonce;
    final int now;
    try {
      nonce = _hex(_random.bytes(clipboardNonceBytes));
      now = await _clock.monotonicMs();
    } on Object {
      return const CopyFailed();
    }
    if (_disposed || clearGen != _clearGen) {
      return const CopyFailed();
    }
    final previous = _entry;
    final entry = _Entry(nonce, now + ttlMs);
    _entry = entry;
    _cancelTimer();
    try {
      await _port.copy(value, nonce: nonce, expireMs: ttlMs);
    } on Object {
      // Native lỗi thì clipboard vẫn là lần copy trước: giữ bản ghi cũ.
      if (identical(_entry, entry)) {
        _entry = previous;
        if (previous != null) {
          _schedule(previous, now);
        }
      }
      return const CopyFailed();
    }
    if (identical(_entry, entry)) {
      _schedule(entry, now);
    }
    return const Copied();
  }

  /// Xóa clipboard nếu còn là lần copy gần nhất của app, bất kể hạn (khóa ở
  /// tiền cảnh, xóa dữ liệu). Lỗi native bị nuốt. Lúc mất focus thì không
  /// gọi native: giữ bản ghi với hạn đã qua để [onResume] kế tiếp xóa.
  Future<void> clearIfOurs() async {
    _clearGen++;
    final entry = _entry;
    if (entry == null) {
      return;
    }
    if (_inBackground) {
      _entry = _Entry(entry.nonce, _dueNow);
      _cancelTimer();
      return;
    }
    await _clear(entry);
  }

  /// App mất focus (`inactive`) hoặc vào nền: hủy timer, giữ bản ghi (lần
  /// [onResume] sau xử lý).
  void enteredBackground() {
    _inBackground = true;
    _cancelTimer();
  }

  /// App trở lại tiền cảnh: quá hạn thì xóa, chưa thì hẹn timer phần còn
  /// lại. Chạy trước `SessionController.evaluate` (AD-9). Không ném.
  Future<void> onResume() async {
    _inBackground = false;
    await _expireIfDue();
  }

  /// Hủy timer; sau đó không hẹn timer nào nữa.
  void dispose() {
    _disposed = true;
    _cancelTimer();
  }

  Future<void> _expireIfDue() async {
    final entry = _entry;
    if (entry == null) {
      return;
    }
    final int now;
    try {
      now = await _clock.monotonicMs();
    } on Object {
      // Mất focus trong lúc chờ: giữ bản ghi cho lần resume sau.
      if (!_inBackground) {
        await _clear(entry);
      }
      return;
    }
    if (!identical(_entry, entry) || _inBackground) {
      return;
    }
    if (now >= entry.deadline) {
      await _clear(entry);
      return;
    }
    _schedule(entry, now);
  }

  Future<void> _clear(_Entry entry) async {
    if (!identical(_entry, entry)) {
      return;
    }
    _entry = null;
    _cancelTimer();
    try {
      await _port.clearIfOurs(entry.nonce);
    } on Object {
      // Không thông báo, không ném: bước khóa/xóa dữ liệu phải đi tiếp.
    }
  }

  /// Hẹn timer tới hạn của [entry] tính từ [now]; ở nền thì không hẹn.
  void _schedule(_Entry entry, int now) {
    _cancelTimer();
    if (_inBackground || _disposed) {
      return;
    }
    final remaining = entry.deadline - now;
    _timer = _timerFactory(
      Duration(milliseconds: remaining < 0 ? 0 : remaining),
      () => unawaited(_expireIfDue()),
    );
  }

  void _cancelTimer() {
    _timer?.cancel();
    _timer = null;
  }

  static String _hex(List<int> bytes) {
    final out = StringBuffer();
    for (final b in bytes) {
      out.write(b.toRadixString(16).padLeft(2, '0'));
    }
    return out.toString();
  }
}
