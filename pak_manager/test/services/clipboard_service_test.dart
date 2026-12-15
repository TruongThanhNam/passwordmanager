import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:pak_manager/core/model/settings.dart';
import 'package:pak_manager/services/clipboard_service.dart';

import '../support/port_fakes.dart';

/// Bộ dựng service với port, đồng hồ, timer giả.
final class _Rig {
  _Rig({this.clipboardMin = 3}) {
    service = ClipboardService(
      port,
      clock,
      random,
      limits: () => Settings.defaults.copyWith(clipboardMin: clipboardMin),
      timerFactory: timers.create,
    );
  }

  /// `clipboardMin` của cài đặt hiện tại; đổi được giữa chừng.
  int clipboardMin;
  final port = FakeClipboardPort();
  final clock = FakeClock();
  final timers = FakeTimers();
  final random = CountingRandom();
  late final ClipboardService service;

  /// Nonce của lần copy gần nhất mà port nhận.
  String get lastNonce => port.copies.last.nonce;
}

void main() {
  group('copy', () {
    test('fr64_ad17_copy_sends_value_nonce_and_ttl_to_port', () async {
      final r = _Rig();

      final result = await r.service.copy('Fake-Pass-1');

      expect(result, isA<Copied>());
      expect(r.port.copies, hasLength(1));
      final copy = r.port.copies.single;
      expect(copy.value, 'Fake-Pass-1');
      // Nonce 16 byte từ RandomSource, hex chữ thường.
      expect(r.random.requested, [clipboardNonceBytes]);
      expect(copy.nonce, matches(RegExp(r'^[0-9a-f]{32}$')));
      expect(copy.expireMs, const Duration(minutes: 3).inMilliseconds);
      // Timer hẹn đúng hạn: monotonicMs lúc copy + clipboardMin.
      expect(r.timers.active.single.duration, const Duration(minutes: 3));
      expect(r.service.hasPending, isTrue);
    });

    test('fr65_ad17_ttl_is_captured_from_current_settings_at_copy', () async {
      final r = _Rig(clipboardMin: 1);
      await r.service.copy('a');
      expect(r.port.copies.last.expireMs, 60000);

      // Đổi cài đặt sau khi copy không đổi hạn của lần copy đó.
      r.clipboardMin = 10;
      r.clock.advance(const Duration(minutes: 1));
      r.timers.active.single.fire();
      await pumpEventQueue();
      expect(r.port.clears, [r.port.copies.first.nonce]);

      await r.service.copy('b');
      expect(r.port.copies.last.expireMs, 600000);
    });

    test('fr64_ad17_native_error_is_copy_failed_and_keeps_previous', () async {
      final r = _Rig();
      await r.service.copy('cũ');
      final oldNonce = r.lastNonce;
      r.port.copyError = StateError('native lỗi');

      final result = await r.service.copy('mới');

      expect(result, isA<CopyFailed>());
      // Clipboard vẫn là lần copy cũ: bản ghi cũ vẫn được xóa tới hạn.
      r.port.copyError = null;
      r.clock.advance(const Duration(minutes: 3));
      r.timers.active.single.fire();
      await pumpEventQueue();
      expect(r.port.clears, [oldNonce]);
      expect(r.port.content, isNull);
    });

    test('fr64_clock_error_is_copy_failed_without_writing', () async {
      final r = _Rig();
      r.clock.error = StateError('clock lỗi');

      expect(await r.service.copy('a'), isA<CopyFailed>());
      expect(r.port.copies, isEmpty);
      expect(r.service.hasPending, isFalse);
    });

    test('fr65_new_copy_replaces_entry_and_reschedules_timer', () async {
      final r = _Rig();
      await r.service.copy('a');
      final first = r.timers.active.single;
      r.clock.advance(const Duration(minutes: 2));

      await r.service.copy('b');

      expect(first.isActive, isFalse);
      expect(r.timers.active.single.duration, const Duration(minutes: 3));
      r.clock.advance(const Duration(minutes: 3));
      r.timers.active.single.fire();
      await pumpEventQueue();
      expect(r.port.clears, [r.port.copies.last.nonce]);
    });
  });

  group('hạn ở tiền cảnh', () {
    test('fr65_ad17_deadline_in_foreground_clears_if_ours', () async {
      final r = _Rig();
      await r.service.copy('Fake-Pass-1');
      final nonce = r.lastNonce;

      r.clock.advance(const Duration(minutes: 3));
      r.timers.active.single.fire();
      await pumpEventQueue();

      expect(r.port.clears, [nonce]);
      expect(r.port.clearResults, [isTrue]);
      expect(r.port.content, isNull);
      expect(r.service.hasPending, isFalse);
      expect(r.timers.active, isEmpty);
    });

    test(
      'fr65_ad17_user_copied_other_keeps_clipboard_and_drops_entry',
      () async {
        final r = _Rig();
        await r.service.copy('Fake-Pass-1');
        r.port.otherAppCopied('thứ khác');

        r.clock.advance(const Duration(minutes: 3));
        r.timers.active.single.fire();
        await pumpEventQueue();

        expect(r.port.clearResults, [isFalse]);
        expect(r.port.content, 'thứ khác');
        expect(r.service.hasPending, isFalse);
        // Không gọi lại lần nào nữa.
        await r.service.clearIfOurs();
        expect(r.port.clears, hasLength(1));
      },
    );

    test('ad08_early_wake_reschedules_remaining_by_clock', () async {
      final r = _Rig();
      await r.service.copy('a');

      // Timer đánh thức sớm: đồng hồ mới qua 1 phút.
      r.clock.advance(const Duration(minutes: 1));
      r.timers.active.single.fire();
      await pumpEventQueue();

      expect(r.port.clears, isEmpty);
      expect(r.timers.active.single.duration, const Duration(minutes: 2));
    });

    test('ad08_clock_error_on_wake_clears_fail_closed', () async {
      final r = _Rig();
      await r.service.copy('a');
      r.clock.error = StateError('clock lỗi');

      r.timers.active.single.fire();
      await pumpEventQueue();

      expect(r.port.clears, [r.lastNonce]);
    });
  });

  group('nền và resume', () {
    test('ad09_entered_background_cancels_timer_and_keeps_entry', () async {
      final r = _Rig();
      await r.service.copy('a');

      r.service.enteredBackground();

      expect(r.timers.active, isEmpty);
      expect(r.service.hasPending, isTrue);
      expect(r.port.clears, isEmpty);
    });

    test('fr65_ad09_resume_after_deadline_clears', () async {
      final r = _Rig();
      await r.service.copy('a');
      r.service.enteredBackground();
      r.clock.advance(const Duration(minutes: 4));

      await r.service.onResume();

      expect(r.port.clears, [r.lastNonce]);
      expect(r.port.content, isNull);
      expect(r.timers.active, isEmpty);
    });

    test('fr65_ad09_resume_within_deadline_schedules_remaining', () async {
      final r = _Rig();
      await r.service.copy('a');
      r.service.enteredBackground();
      r.clock.advance(const Duration(seconds: 70));

      await r.service.onResume();

      expect(r.port.clears, isEmpty);
      expect(r.timers.active.single.duration, const Duration(seconds: 110));
    });

    test('fr65_ad09_resume_errors_are_swallowed', () async {
      final r = _Rig();
      await r.service.copy('a');
      r.service.enteredBackground();
      r.clock.error = StateError('clock lỗi');
      r.port.clearError = StateError('native lỗi');

      await expectLater(r.service.onResume(), completes);
      // Đồng hồ lỗi: xóa (fail closed); lỗi native bị nuốt.
      expect(r.port.clears, [r.lastNonce]);
      expect(r.service.hasPending, isFalse);
    });

    test('ad09_resume_without_entry_does_nothing', () async {
      final r = _Rig();
      await r.service.onResume();
      expect(r.clock.reads, 0);
      expect(r.port.clears, isEmpty);
    });

    test('ad09_background_during_resume_does_not_schedule_timer', () async {
      final r = _Rig();
      await r.service.copy('a');
      r.service.enteredBackground();
      r.clock.hold = Completer<void>();
      final resuming = r.service.onResume();
      r.service.enteredBackground();
      r.clock.hold!.complete();
      r.clock.hold = null;
      await resuming;

      expect(r.timers.active, isEmpty);
      expect(r.service.hasPending, isTrue);
    });
  });

  group('mất focus (Android 10+ không cho kiểm clipboard)', () {
    test('fr12_ad09_clear_while_unfocused_keeps_entry_until_resume', () async {
      final r = _Rig();
      await r.service.copy('a');
      r.service.enteredBackground();

      await r.service.clearIfOurs();

      // Không gọi native lúc mất focus; bản ghi còn, hạn coi như đã qua.
      expect(r.port.clears, isEmpty);
      expect(r.service.hasPending, isTrue);
      expect(r.timers.active, isEmpty);

      await r.service.onResume();
      expect(r.port.clears, [r.lastNonce]);
      expect(r.port.content, isNull);
      expect(r.service.hasPending, isFalse);
    });

    test('ad09_wake_then_unfocus_before_clock_does_not_call_port', () async {
      final r = _Rig();
      await r.service.copy('a');
      r.clock.advance(const Duration(minutes: 3));
      r.clock.hold = Completer<void>();

      r.timers.active.single.fire();
      r.service.enteredBackground();
      r.clock.hold!.complete();
      r.clock.hold = null;
      await pumpEventQueue();

      expect(r.port.clears, isEmpty);
      expect(r.service.hasPending, isTrue);
      await r.service.onResume();
      expect(r.port.clears, [r.lastNonce]);
    });

    test('ad09_clock_error_while_unfocused_keeps_entry', () async {
      final r = _Rig();
      await r.service.copy('a');
      r.clock.error = StateError('clock lỗi');
      r.clock.hold = Completer<void>();

      r.timers.active.single.fire();
      r.service.enteredBackground();
      r.clock.hold!.complete();
      r.clock.hold = null;
      await pumpEventQueue();

      expect(r.port.clears, isEmpty);
      expect(r.service.hasPending, isTrue);
    });
  });

  group('clearIfOurs', () {
    test('fr12_ad09_clear_if_ours_ignores_deadline', () async {
      final r = _Rig();
      await r.service.copy('a');

      await r.service.clearIfOurs();

      expect(r.port.clears, [r.lastNonce]);
      expect(r.port.content, isNull);
      expect(r.timers.active, isEmpty);
      expect(r.service.hasPending, isFalse);
    });

    test('fr12_clear_if_ours_without_entry_does_not_call_port', () async {
      final r = _Rig();
      await r.service.clearIfOurs();
      expect(r.port.clears, isEmpty);
    });

    test('fr12_clear_if_ours_swallows_native_error', () async {
      final r = _Rig();
      await r.service.copy('a');
      r.port.clearError = StateError('native lỗi');

      await expectLater(r.service.clearIfOurs(), completes);
      expect(r.service.hasPending, isFalse);
    });

    test('ad09_clear_while_copy_in_flight_clears_that_copy', () async {
      final r = _Rig();
      r.port.copyHold = Completer<void>();
      final copying = r.service.copy('a');
      await pumpEventQueue();

      await r.service.clearIfOurs();
      r.port.copyHold!.complete();
      await copying;

      // Native nhận copy rồi clear cùng nonce, theo thứ tự gọi.
      expect(r.port.log, ['copy:${r.lastNonce}', 'clear:${r.lastNonce}']);
      expect(r.port.content, isNull);
      expect(r.timers.active, isEmpty);
    });

    test('ad09_clear_while_clock_pending_cancels_copy', () async {
      final r = _Rig();
      r.clock.hold = Completer<void>();
      final copying = r.service.copy('a');

      await r.service.clearIfOurs();
      r.clock.hold!.complete();

      expect(await copying, isA<CopyFailed>());
      expect(r.port.copies, isEmpty);
    });
  });

  test('ad17_dispose_cancels_timer_and_refuses_copy', () async {
    final r = _Rig();
    await r.service.copy('a');

    r.service.dispose();

    expect(r.timers.active, isEmpty);
    expect(await r.service.copy('b'), isA<CopyFailed>());
  });
}
