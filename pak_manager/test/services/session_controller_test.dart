import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:pak_manager/core/model/card_draft.dart';
import 'package:pak_manager/core/model/settings.dart';
import 'package:pak_manager/services/session_controller.dart';
import 'package:pak_manager/services/vault_session.dart';

import '../support/account_fakes.dart' show FakeCardStore, fakeSession;
import '../support/port_fakes.dart';

/// Controller có mọi hook ghi vào [log].
SessionController _logged(
  List<String> log, {
  Future<void> Function()? flushDraft,
}) => SessionController(
  flushDraft: (_) async =>
      flushDraft == null ? log.add('flushDraft') : await flushDraft(),
  awaitPendingWrites: () async => log.add('awaitPendingWrites'),
  cancelUnstarted: () async => log.add('cancelUnstarted'),
  clearClipboardIfOurs: () async => log.add('clearClipboard'),
);

void main() {
  test('ad09_enter_takes_session_and_bumps_epoch', () {
    final controller = SessionController();
    var notified = 0;
    controller.addListener(() => notified++);
    final session = fakeSession();

    controller.enter(session);

    expect(controller.session, same(session));
    expect(controller.epoch, 1);
    expect(notified, 1);
    controller.dispose();
  });

  test('ad09_enter_locks_previous_session', () {
    final controller = SessionController();
    final oldDek = FakeSecureKey();
    controller
      ..enter(fakeSession(oldDek))
      ..enter(fakeSession());

    expect(oldDek.disposed, isTrue);
    expect(controller.epoch, 2);
    controller.dispose();
  });

  test('fr49_ad09_lock_runs_steps_in_order', () async {
    final log = <String>[];
    final dek = FakeSecureKey();
    final release = Completer<void>();
    late VaultSession session;
    final controller = SessionController(
      flushDraft: (_) async => log.add('flushDraft'),
      awaitPendingWrites: () async => log.add('awaitPendingWrites'),
      cancelUnstarted: () async {
        log.add('cancelUnstarted');
        release.complete();
      },
      clearClipboardIfOurs: () async =>
          log.add('clearClipboard(locked: ${session.isLocked})'),
    );
    controller
      ..enter(fakeSession(dek))
      ..addListener(() => log.add('notify(epoch ${controller.epoch})'));
    session = controller.session!;
    // Op đang chạy chỉ xong sau cancelUnstarted: `idle` phải chờ nó.
    unawaited(
      session.run((_) async {
        await release.future;
        log.add('op done(locked: ${session.isLocked})');
      }),
    );
    await pumpEventQueue();

    await controller.lock();

    // idle chờ op xong sau cancelUnstarted, rồi mới lock() trước clipboard.
    // Listener được báo ngay sau lock() (gate gỡ cây phiên), rồi lần nữa
    // sau epoch++.
    expect(log, [
      'flushDraft',
      'awaitPendingWrites',
      'cancelUnstarted',
      'op done(locked: false)',
      'notify(epoch 1)',
      'clearClipboard(locked: true)',
      'notify(epoch 2)',
    ]);
    expect(dek.disposed, isTrue);
    expect(session.isLocked, isTrue);
    expect(controller.session, isNull);
    expect(controller.epoch, 2);
  });

  test('ad09_lock_notifies_before_slow_clipboard_hook', () async {
    final slow = Completer<void>();
    final c = SessionController(clearClipboardIfOurs: () => slow.future)
      ..enter(fakeSession());
    final seen = <(int, bool)>[];
    c.addListener(() => seen.add((c.epoch, c.session == null)));

    final locking = c.lock();
    await pumpEventQueue();
    // Hook còn treo: listener đã biết phiên không còn, epoch chưa đổi.
    expect(seen, [(1, true)]);

    slow.complete();
    await locking;
    expect(seen, [(1, true), (2, true)]);
  });

  test('ad09_session_locked_before_clipboard_step', () async {
    late bool lockedAtClipboard;
    final session = fakeSession();
    final controller = SessionController(
      clearClipboardIfOurs: () async => lockedAtClipboard = session.isLocked,
    )..enter(session);

    await controller.lock();
    expect(lockedAtClipboard, isTrue);
  });

  test('ad09_lock_waits_running_op_before_destroying_dek', () async {
    final dek = FakeSecureKey();
    final controller = SessionController()..enter(fakeSession(dek));
    final session = controller.session!;
    final gate = Completer<void>();
    final running = session.run((_) => gate.future);
    final queued = session.run((_) => 1);
    await pumpEventQueue();

    var locked = false;
    final locking = controller.lock().then((_) => locked = true);
    await pumpEventQueue();
    expect(locked, isFalse);
    expect(dek.disposed, isFalse);

    gate.complete();
    await locking;
    expect(dek.disposed, isTrue);
    expect(await running, isA<SessionOk<void>>());
    expect(await queued, isA<SessionLocked<int>>());
  });

  test('ad09_slow_cancel_hook_does_not_let_queued_op_run', () async {
    final dek = FakeSecureKey();
    final controller = SessionController(
      cancelUnstarted: () => Future<void>.delayed(Duration.zero),
    )..enter(fakeSession(dek));
    final session = controller.session!;
    final gate = Completer<void>();
    final running = session.run((_) => gate.future);
    var queuedRan = false;
    final queued = session.run((_) => queuedRan = true);
    await pumpEventQueue();

    final locking = controller.lock();
    gate.complete();
    await locking;

    expect(await running, isA<SessionOk<void>>());
    expect(await queued, isA<SessionLocked<bool>>());
    expect(queuedRan, isFalse);
    expect(dek.disposed, isTrue);
  });

  test('ad09_overlapping_lock_returns_same_future_runs_once', () async {
    final log = <String>[];
    final controller = _logged(log)..enter(fakeSession());

    final a = controller.lock();
    final b = controller.lock();
    expect(identical(a, b), isTrue);
    await Future.wait([a, b]);

    expect(log.where((s) => s == 'flushDraft'), hasLength(1));
    expect(controller.epoch, 2);
  });

  test(
    'fr26_ad09_default_flush_writes_draft_before_dek_is_destroyed',
    () async {
      final dek = FakeSecureKey();
      final store = FakeCardStore()..draftHold = Completer<void>();
      final session = fakeSession(dek, store);
      final controller = SessionController()..enter(session);
      session.updateDraft(
        mode: CardDraftMode.create,
        cardId: session.newCardId()!,
        title: 'gõ dở',
        username: '',
        password: '',
        note: '',
      );

      final locking = controller.lock();
      await pumpEventQueue();
      expect(store.log, ['draft']);
      expect(dek.disposed, isFalse);

      store.draftHold!.complete();
      await locking;
      expect(store.draftOnDisk!.title, 'gõ dở');
      expect(dek.disposed, isTrue);
    },
  );

  for (final (name, clock) in [
    ('with_clock', FakeClock(1000)),
    ('without_clock', null),
  ]) {
    test('fr26_background_flushes_pending_draft_$name', () async {
      final store = FakeCardStore();
      final session = fakeSession(null, store);
      final controller = SessionController(
        clock: clock,
        timerFactory: FakeTimers().create,
      )..enter(session);
      session.updateDraft(
        mode: CardDraftMode.create,
        cardId: session.newCardId()!,
        title: 'gõ dở',
        username: '',
        password: '',
        note: '',
      );

      controller.enteredBackground();
      // Chỉ lượt microtask, không chờ timer debounce.
      await Future<void>.value();
      expect(store.log, ['draft']);
      await pumpEventQueue();
      expect(store.draftOnDisk!.title, 'gõ dở');
      expect(session.isLocked, isFalse);
      controller.dispose();
    });
  }

  test('fr26_ad09_failed_draft_flush_still_locks', () async {
    final store = FakeCardStore()..draftOk = false;
    final session = fakeSession(null, store);
    final controller = SessionController()..enter(session);
    session.updateDraft(
      mode: CardDraftMode.create,
      cardId: session.newCardId()!,
      title: 'gõ dở',
      username: '',
      password: '',
      note: '',
    );

    await controller.lock();
    expect(session.isLocked, isTrue);
    expect(store.log, ['draft']);
  });

  test('ad09_hook_error_still_locks_and_bumps_epoch', () async {
    final log = <String>[];
    final dek = FakeSecureKey();
    final controller = _logged(
      log,
      flushDraft: () async => throw StateError('fake'),
    )..enter(fakeSession(dek));

    await controller.lock();

    expect(dek.disposed, isTrue);
    expect(controller.epoch, 2);
    expect(log, contains('cancelUnstarted'));
    expect(log, contains('clearClipboard'));
  });

  test('ad09_background_lock_skips_clipboard', () async {
    final log = <String>[];
    final controller = _logged(log)..enter(fakeSession());

    await controller.lock(foreground: false);

    expect(log, isNot(contains('clearClipboard')));
    expect(controller.session, isNull);
  });

  test('ad09_is_current_rejects_result_from_old_epoch', () async {
    final controller = SessionController()..enter(fakeSession());
    final before = controller.epoch;
    expect(controller.isCurrent(before), isTrue);

    await controller.lock();

    expect(controller.isCurrent(before), isFalse);
    expect(controller.isCurrent(controller.epoch), isTrue);
  });

  test('ad09_lock_without_session_is_noop', () async {
    final log = <String>[];
    final controller = _logged(log);
    var notified = 0;
    controller.addListener(() => notified++);

    await controller.lock();

    expect(log, isEmpty);
    expect(controller.epoch, 0);
    expect(notified, 0);
  });

  test('ad09_dispose_locks_session', () {
    final dek = FakeSecureKey();
    SessionController()
      ..enter(fakeSession(dek))
      ..dispose();
    expect(dek.disposed, isTrue);
  });

  group('autolock & giới hạn phiên (FR-14/15, AD-8)', () {
    late FakeClock clock;
    late FakeTimers timers;
    late Settings settings;
    late List<String> log;

    SessionController timed() => SessionController(
      clearClipboardIfOurs: () async => log.add('clearClipboard'),
      clock: clock,
      limits: () => settings,
      timerFactory: timers.create,
    );

    const min = Duration(minutes: 1);

    setUp(() {
      clock = FakeClock();
      timers = FakeTimers();
      settings = Settings.defaults;
      log = [];
    });

    Future<SessionController> entered() async {
      final c = timed()..enter(fakeSession());
      await pumpEventQueue();
      return c;
    }

    test('fr14_resume_within_autolock_keeps_session', () async {
      final c = await entered();
      c.enteredBackground();
      await pumpEventQueue();
      clock.advance(const Duration(minutes: 2, seconds: 59));
      expect(await c.evaluate(resumed: true), isFalse);
      await pumpEventQueue();
      expect(c.session, isNotNull);
      // Mốc nền đã xóa: lâu sau đó (vẫn trong hạn phiên) không khóa.
      clock.advance(const Duration(minutes: 5));
      expect(await c.evaluate(), isFalse);
      c.dispose();
    });

    test('fr14_resume_at_autolock_locks_in_foreground', () async {
      final c = await entered();
      c.enteredBackground();
      await pumpEventQueue();
      clock.advance(min * 3);
      expect(await c.evaluate(resumed: true), isTrue);
      await pumpEventQueue();
      expect(c.session, isNull);
      expect(log, ['clearClipboard']);
    });

    test('fr14_background_timer_locks_without_clipboard', () async {
      final c = await entered();
      c.enteredBackground();
      await pumpEventQueue();
      expect(timers.active.single.duration, min * 3);
      clock.advance(min * 3);
      timers.fireAll();
      await pumpEventQueue();
      expect(c.session, isNull);
      expect(log, isEmpty);
    });

    test('fr15_session_limit_locks_while_in_use_no_warning', () async {
      final c = await entered();
      expect(timers.active.single.duration, min * 10);
      clock.advance(min * 10);
      timers.fireAll();
      await pumpEventQueue();
      expect(c.session, isNull);
      expect(log, ['clearClipboard']);
    });

    // Retro Epic 1 item 7 / B3: `enter` chen vào lúc lock cũ còn chờ hook.
    test('fr15_ad09_enter_during_slow_clipboard_keeps_session_limit', () async {
      final slow = Completer<void>();
      final c = SessionController(
        clearClipboardIfOurs: () => slow.future,
        clock: clock,
        limits: () => settings,
        timerFactory: timers.create,
      )..enter(fakeSession());
      await pumpEventQueue();
      var notified = 0;
      c.addListener(() => notified++);

      final locking = c.lock();
      await pumpEventQueue();
      expect(c.session, isNull, reason: 'phiên cũ đã khóa, hook còn treo');
      expect(notified, 1, reason: 'báo ngay sau lock(), trước hook clipboard');
      final next = fakeSession();
      c.enter(next);
      final epochAfterEnter = c.epoch;
      expect(notified, 2);
      slow.complete();
      await locking;
      await pumpEventQueue();

      expect(c.session, same(next));
      expect(c.epoch, epochAfterEnter, reason: 'lock cũ không tăng epoch nữa');
      expect(notified, 2, reason: 'lock cũ không báo thêm cho phiên mới');
      // Hạn phiên của phiên mới phải được đặt: hết 10 phút thì khóa.
      expect(timers.active.single.duration, min * 10);
      clock.advance(min * 10);
      timers.fireAll();
      await pumpEventQueue();
      expect(c.session, isNull);
    });

    test('ad09_lock_of_new_session_not_merged_into_old_lock', () async {
      final slow = Completer<void>();
      final newDek = FakeSecureKey();
      final c = SessionController(clearClipboardIfOurs: () => slow.future)
        ..enter(fakeSession());
      final oldLocking = c.lock();
      await pumpEventQueue();
      c.enter(fakeSession(newDek));

      final newLocking = c.lock();
      expect(identical(oldLocking, newLocking), isFalse);
      slow.complete();
      await Future.wait([oldLocking, newLocking]);

      expect(newDek.disposed, isTrue);
      expect(c.session, isNull);
    });

    test(
      'ad09_enter_during_flush_draft_is_not_disturbed_by_old_lock',
      () async {
        final slow = Completer<void>();
        final oldDek = FakeSecureKey();
        final newDek = FakeSecureKey();
        final c = SessionController(flushDraft: (_) => slow.future)
          ..enter(fakeSession(oldDek));
        var notified = 0;
        c.addListener(() => notified++);
        final locking = c.lock();
        await pumpEventQueue();

        final next = fakeSession(newDek);
        c.enter(next);
        final epochAfterEnter = c.epoch;
        slow.complete();
        await locking;

        expect(oldDek.disposed, isTrue);
        expect(newDek.disposed, isFalse);
        expect(c.session, same(next));
        expect(c.epoch, epochAfterEnter);
        expect(notified, 1);
        c.dispose();
      },
    );

    test('ad08_early_timer_reschedules_by_clock', () async {
      final c = await entered();
      clock.advance(min * 4);
      timers.fireAll();
      await pumpEventQueue();
      expect(c.session, isNotNull);
      expect(timers.active.single.duration, min * 6);
      c.dispose();
      expect(timers.active, isEmpty);
    });

    test('fr14_fr15_first_deadline_wins', () async {
      final c = await entered();
      clock.advance(min * 8);
      c.enteredBackground();
      await pumpEventQueue();
      // Hạn phiên (còn 2 phút) đến trước autolock (3 phút).
      expect(timers.active.single.duration, min * 2);
      clock.advance(min * 2);
      timers.fireAll();
      await pumpEventQueue();
      expect(c.session, isNull);
      expect(log, isEmpty);
    });

    test('fr14_fr15_autolock_first_wins_over_session_limit', () async {
      final c = await entered();
      clock.advance(min * 1);
      c.enteredBackground();
      await pumpEventQueue();
      // Autolock (3 phút) đến trước hạn phiên (còn 9 phút).
      expect(timers.active.single.duration, min * 3);
      clock.advance(min * 3);
      timers.fireAll();
      await pumpEventQueue();
      expect(c.session, isNull);
      expect(log, isEmpty);
    });

    test('ad09_resume_invalidates_pending_background_mark', () async {
      final c = await entered();
      final hold = Completer<void>();
      clock.hold = hold;
      c.enteredBackground();
      await pumpEventQueue();
      clock.hold = null;
      // Trở lại tiền cảnh trước khi `_markBackground` đọc được clock.
      expect(await c.evaluate(resumed: true), isFalse);
      hold.complete();
      await pumpEventQueue();
      // Mốc nền cũ không được ghi: quá autolock vẫn không khóa.
      clock.advance(min * 4);
      expect(await c.evaluate(), isFalse);
      expect(c.session, isNotNull);
      expect(timers.active.single.duration, min * 6);
      c.dispose();
    });

    test('fr14_fr15_settings_change_applies_next_count_only', () async {
      final c = await entered();
      settings = settings.copyWith(sessionMin: 1, autolockMin: 1);
      clock.advance(min * 5);
      expect(await c.evaluate(), isFalse);
      c.enteredBackground();
      await pumpEventQueue();
      clock.advance(min * 1);
      expect(await c.evaluate(resumed: true), isTrue);
    });

    test('fr15_session_limit_snapshot_survives_settings_change', () async {
      final c = await entered();
      settings = settings.copyWith(sessionMin: 1);
      clock.advance(min * 9);
      expect(await c.evaluate(), isFalse);
      clock.advance(min * 1);
      expect(await c.evaluate(), isTrue);
    });

    test('ad09_expiry_waits_running_write', () async {
      final dek = FakeSecureKey();
      final c = timed()..enter(fakeSession(dek));
      await pumpEventQueue();
      final gate = Completer<void>();
      final running = c.session!.run((_) => gate.future);
      await pumpEventQueue();
      clock.advance(min * 10);
      timers.fireAll();
      await pumpEventQueue();
      expect(dek.disposed, isFalse);
      gate.complete();
      expect(await running, isA<SessionOk<void>>());
      await pumpEventQueue();
      expect(dek.disposed, isTrue);
    });

    test('ad08_clock_backwards_fails_closed', () async {
      final c = await entered();
      clock.ms -= 1;
      expect(await c.evaluate(), isTrue);
      await pumpEventQueue();
      expect(c.session, isNull);
    });

    test('ad08_clock_error_fails_closed', () async {
      final c = await entered();
      clock.error = StateError('fake');
      expect(await c.evaluate(), isTrue);
      await pumpEventQueue();
      expect(c.session, isNull);
    });

    test('ad08_clock_error_on_enter_fails_closed', () async {
      clock.error = StateError('fake');
      final c = timed()..enter(fakeSession());
      await pumpEventQueue();
      expect(c.session, isNull);
    });

    test('ad09_clock_result_after_epoch_change_is_dropped', () async {
      final c = await entered();
      final hold = Completer<void>();
      clock.hold = hold;
      final pending = c.evaluate();
      await pumpEventQueue();
      clock.hold = null;
      await c.lock();
      c.enter(fakeSession());
      await pumpEventQueue();
      final fresh = c.session;
      // Giá trị đã quá hạn của phiên cũ tới sau khi epoch đổi.
      clock.advance(min * 20);
      hold.complete();
      expect(await pending, isFalse);
      await pumpEventQueue();
      expect(c.session, same(fresh));
      c.dispose();
    });

    test('ad08_clock_backwards_vs_background_mark_fails_closed', () async {
      final c = await entered();
      clock.advance(min * 2);
      c.enteredBackground();
      await pumpEventQueue();
      clock.advance(-const Duration(minutes: 1));
      expect(await c.evaluate(resumed: true), isTrue);
      await pumpEventQueue();
      expect(c.session, isNull);
    });

    test('fr14_autolock_snapshot_survives_settings_change', () async {
      final c = await entered();
      c.enteredBackground();
      await pumpEventQueue();
      settings = settings.copyWith(autolockMin: 1);
      clock.advance(const Duration(minutes: 2, seconds: 59));
      expect(await c.evaluate(resumed: true), isFalse);
      c.dispose();
    });

    test('ad09_manual_lock_cancels_timer', () async {
      final c = await entered();
      expect(timers.active, hasLength(1));
      await c.lock();
      expect(timers.active, isEmpty);
    });

    test('ad08_without_clock_never_autolocks', () async {
      final c = SessionController()..enter(fakeSession());
      c.enteredBackground();
      expect(await c.evaluate(), isFalse);
      expect(c.session, isNotNull);
      c.dispose();
    });
  });
}
