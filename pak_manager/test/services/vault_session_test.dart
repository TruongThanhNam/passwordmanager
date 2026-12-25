import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:pak_manager/core/model/card_draft.dart';
import 'package:pak_manager/core/model/recent_entry.dart';
import 'package:pak_manager/core/model/vault_card.dart';
import 'package:pak_manager/services/vault_session.dart';
import 'package:sodium/sodium_sumo.dart';

import '../support/account_fakes.dart';
import '../support/port_fakes.dart';

void main() {
  const card = VaultCard(
    id: '3f2b8c1e-5d4a-4e6f-9a7b-1c2d3e4f5a6b',
    title: 'Example Mail',
    username: 'alice@example.com',
    password: 'Fake-Pass-0001',
    note: '',
    createdAt: 1762300800000,
  );
  const entry = RecentEntry(password: 'K9mVq2xLp7wZr00', recordedAt: 1);

  VaultSession sessionWith([FakeSecureKey? dek]) => VaultSession(
    dek: dek ?? FakeSecureKey(),
    cards: const [card],
    recent: const [entry],
  );

  test('ad22_vault_session_to_string_hides_secrets', () {
    final session = sessionWith();

    final text = session.toString();
    expect(text, 'VaultSession(cards: 1, recent: 1)');
    expect(text, isNot(contains('Fake-Pass')));
    expect(text, isNot(contains('K9mVq2')));
    expect(session.readCards().toString(), isNot(contains('Fake-Pass')));
    session.lock();
  });

  test('fr49_nfr04_lock_destroys_dek_and_drops_plaintext', () {
    final dek = FakeSecureKey();
    final session = sessionWith(dek);
    expect(session.isLocked, isFalse);
    expect((session.readCards() as SessionOk<List<VaultCard>>).value, [card]);

    session.lock();

    expect(dek.disposed, isTrue);
    expect(session.isLocked, isTrue);
    expect(session.readCards(), isA<SessionLocked<List<VaultCard>>>());
    expect(session.readRecent(), isA<SessionLocked<List<RecentEntry>>>());
    expect(session.toString(), 'VaultSession(locked)');
    // Gọi lại không lỗi.
    session.lock();
  });

  test('ad22_session_lists_are_read_only', () {
    final session = sessionWith();

    final cards = (session.readCards() as SessionOk<List<VaultCard>>).value;
    final recent = (session.readRecent() as SessionOk<List<RecentEntry>>).value;
    expect(() => cards.add(card), throwsUnsupportedError);
    expect(() => recent.clear(), throwsUnsupportedError);
    session.lock();
  });

  test('ad06_run_after_lock_returns_locked_and_skips_op', () async {
    final session = sessionWith()..lock();
    var ran = false;

    final result = await session.run((_) => ran = true);

    expect(result, isA<SessionLocked<bool>>());
    expect(ran, isFalse);
  });

  test('ad06_run_is_sequential_and_passes_dek', () async {
    final dek = FakeSecureKey();
    final session = sessionWith(dek);
    final log = <String>[];
    final gate = Completer<void>();

    final first = session.run((key) async {
      expect(key, same(dek));
      log.add('a-start');
      await gate.future;
      log.add('a-end');
      return 1;
    });
    final second = session.run((_) {
      log.add('b');
      return 2;
    });
    await pumpEventQueue();
    expect(log, ['a-start']);

    gate.complete();
    expect((await first as SessionOk<int>).value, 1);
    expect((await second as SessionOk<int>).value, 2);
    expect(log, ['a-start', 'a-end', 'b']);
    session.lock();
  });

  test('ad06_op_error_propagates_and_queue_continues', () async {
    final session = sessionWith();

    await expectLater(
      session.run<int>((_) => throw StateError('fake')),
      throwsStateError,
    );
    expect(await session.run((_) => 3), isA<SessionOk<int>>());
    session.lock();
  });

  test('ad09_idle_waits_running_op_then_lock_cancels_queued', () async {
    final dek = FakeSecureKey();
    final session = sessionWith(dek);
    final gate = Completer<void>();
    var runningDone = false;
    var queuedRan = false;

    final running = session.run((_) async {
      await gate.future;
      // DEK chưa bị hủy khi op đang chạy.
      expect(dek.disposed, isFalse);
      runningDone = true;
    });
    final queued = session.run((_) => queuedRan = true);
    await pumpEventQueue();

    var idle = false;
    final waiting = session.idle().then((_) => idle = true);
    await pumpEventQueue();
    expect(idle, isFalse);

    gate.complete();
    await waiting;
    expect(runningDone, isTrue);
    session.lock();

    expect(await running, isA<SessionOk<void>>());
    expect(await queued, isA<SessionLocked<bool>>());
    expect(queuedRan, isFalse);
    expect(dek.disposed, isTrue);
  });

  test('ad06_idle_without_lock_resumes_queue', () async {
    final session = sessionWith();
    final gate = Completer<void>();
    unawaited(session.run((_) => gate.future));
    final queued = session.run((_) => 5);
    final waiting = session.idle();
    gate.complete();
    await waiting;

    expect((await queued as SessionOk<int>).value, 5);
    session.lock();
  });

  test('ad06_idle_on_idle_session_completes', () async {
    final session = sessionWith();
    await session.idle();
    session.lock();
    await session.idle();
  });

  group('upsertCard (story 3.1)', () {
    const older = VaultCard(
      id: '11111111-1111-4111-8111-111111111111',
      title: 'Cũ',
      username: 'u-old',
      password: 'Fake-Old-0001',
      note: '',
      createdAt: 100,
    );

    VaultSession storeSession(
      FakeCardStore store, {
      List<VaultCard> cards = const [older],
      FakeSecureKey? dek,
    }) => VaultSession(
      dek: dek ?? FakeSecureKey(),
      cards: cards,
      recent: const [],
      cardStore: store,
    );

    Future<SessionResult<CardSaveResult>> save(
      VaultSession session,
      String id, {
      String title = 'Mới',
    }) => session.upsertCard(
      id: id,
      title: title,
      username: 'u-new',
      password: 'Fake-New-0001',
      note: 'ghi chú giả',
    );

    List<VaultCard> cardsOf(VaultSession session) =>
        (session.readCards() as SessionOk<List<VaultCard>>).value;

    test('fr18_cards_sorted_by_created_at_desc_then_id', () {
      VaultCard at(String id, int createdAt) => VaultCard(
        id: id,
        title: 't',
        username: 'u',
        password: 'p',
        note: '',
        createdAt: createdAt,
      );
      final a = at('aaaaaaaa-0000-4000-8000-000000000000', 5);
      final b = at('bbbbbbbb-0000-4000-8000-000000000000', 5);
      final c = at('cccccccc-0000-4000-8000-000000000000', 9);
      final d = at('dddddddd-0000-4000-8000-000000000000', 1);
      final session = VaultSession(
        dek: FakeSecureKey(),
        cards: [d, b, a, c],
        recent: const [],
      );

      expect(cardsOf(session), [c, a, b, d]);
      session.lock();
    });

    test('fr21_ad07_new_card_written_once_then_first_in_ram', () async {
      final store = FakeCardStore(now: 500);
      final dek = FakeSecureKey();
      final session = storeSession(store, dek: dek);
      var changes = 0;
      final sub = session.cardsChanged.listen((_) => changes++);
      final id = session.newCardId()!;

      final result = await save(session, id);

      final saved = ((result as SessionOk).value as CardSaved).card;
      expect(saved.id, id);
      expect(saved.createdAt, 500);
      expect(saved.note, 'ghi chú giả');
      expect(store.writes, hasLength(1));
      expect(store.writes.single, [saved, older]);
      expect(cardsOf(session), [saved, older]);
      expect(changes, 1);
      // Kết quả không lộ nội dung card (AD-22).
      expect(result.toString(), isNot(contains('Fake-New')));
      expect(
        CardSaved(saved).toString(),
        allOf(isNot(contains('Fake-New')), isNot(contains('ghi chú'))),
      );
      await sub.cancel();
      session.lock();
    });

    test('fr18_upsert_same_id_keeps_created_at_and_position', () async {
      final store = FakeCardStore(now: 900);
      final session = storeSession(store);
      final id = session.newCardId()!;
      await save(session, id);
      store.now = 5000;

      final result = await save(session, older.id, title: 'Đổi tên');

      final updated = ((result as SessionOk).value as CardSaved).card;
      expect(updated.createdAt, older.createdAt);
      expect(updated.title, 'Đổi tên');
      expect(cardsOf(session).map((c) => c.id), [id, older.id]);
      expect(cardsOf(session), hasLength(2));
      session.lock();
    });

    test('fr21_retry_with_same_id_never_duplicates', () async {
      final store = FakeCardStore()..result = const CardWriteFailure();
      final session = storeSession(store);
      final id = session.newCardId()!;

      expect(
        (await save(session, id) as SessionOk).value,
        isA<CardSaveFailed>(),
      );
      store.result = const CardWriteSuccess();
      expect((await save(session, id) as SessionOk).value, isA<CardSaved>());
      expect((await save(session, id) as SessionOk).value, isA<CardSaved>());

      expect(cardsOf(session).where((c) => c.id == id), hasLength(1));
      expect(store.writes.last.where((c) => c.id == id), hasLength(1));
      session.lock();
    });

    for (final (name, write, expected) in [
      ('failure', const CardWriteFailure(), isA<CardSaveFailed>()),
      ('too_large', const CardWriteTooLarge(), isA<CardSaveTooLarge>()),
    ]) {
      test('ad07_write_${name}_keeps_ram_cards_and_emits_nothing', () async {
        final store = FakeCardStore()..result = write;
        final session = storeSession(store);
        var changes = 0;
        final sub = session.cardsChanged.listen((_) => changes++);

        final result = await save(session, session.newCardId()!);

        expect((result as SessionOk).value, expected);
        expect(store.writes, hasLength(1));
        expect(cardsOf(session), [older]);
        expect(changes, 0);
        await sub.cancel();
        session.lock();
      });
    }

    test('ad03_store_throwing_is_save_failed_not_a_throw', () async {
      final session = VaultSession(
        dek: FakeSecureKey(),
        cards: const [older],
        recent: const [],
        cardStore: _ThrowingStore(),
      );

      final result = await save(
        session,
        '22222222-2222-4222-8222-222222222222',
      );

      expect((result as SessionOk).value, isA<CardSaveFailed>());
      expect(cardsOf(session), [older]);
      session.lock();
    });

    test('ad03_upsert_after_lock_is_locked_without_io', () async {
      final store = FakeCardStore();
      final session = storeSession(store);
      final id = session.newCardId()!;
      session.lock();

      expect(await save(session, id), isA<SessionLocked<CardSaveResult>>());
      expect(store.writes, isEmpty);
      expect(session.newCardId(), isNull);
    });

    test('ad03_ad09_queued_upsert_is_locked_when_lock_runs_first', () async {
      final store = FakeCardStore();
      final session = storeSession(store);
      final gate = Completer<void>();
      final running = session.run((_) => gate.future);
      final queued = save(session, session.newCardId()!);
      await pumpEventQueue();

      session.lock();
      gate.complete();

      expect(await queued, isA<SessionLocked<CardSaveResult>>());
      await running;
      expect(store.writes, isEmpty);
    });

    test('ad03_lock_during_write_leaves_ram_empty_and_closes_stream', () async {
      final store = FakeCardStore()..hold = Completer<void>();
      final session = storeSession(store);
      var changes = 0;
      var closed = false;
      session.cardsChanged.listen(
        (_) => changes++,
        onDone: () => closed = true,
      );
      final pending = save(session, session.newCardId()!);
      await pumpEventQueue();
      expect(store.writes, hasLength(1));

      session.lock();
      await pumpEventQueue();
      expect(closed, isTrue);
      store.hold!.complete();

      // File đã commit nhưng phiên đã bỏ dữ liệu giải mã.
      expect((await pending as SessionOk).value, isA<CardSaved>());
      expect(session.readCards(), isA<SessionLocked<List<VaultCard>>>());
      expect(changes, 0);
    });

    test('ad03_session_without_store_cannot_write_cards', () async {
      final session = sessionWith();

      expect(session.newCardId(), isNull);
      final result = await save(
        session,
        '22222222-2222-4222-8222-222222222222',
      );
      expect((result as SessionOk).value, isA<CardSaveFailed>());
      expect(cardsOf(session), [card]);
      session.lock();
    });

    test('ad03_upsert_waits_for_running_op_in_queue', () async {
      final store = FakeCardStore();
      final session = storeSession(store);
      final gate = Completer<void>();
      unawaited(session.run((_) => gate.future));
      final pending = save(session, session.newCardId()!);
      await pumpEventQueue();
      expect(store.writes, isEmpty);

      gate.complete();
      expect((await pending as SessionOk).value, isA<CardSaved>());
      expect(store.writes, hasLength(1));
      session.lock();
    });
  });

  group('deleteCard (story 3.5)', () {
    VaultCard at(int n) => VaultCard(
      id: '$n$n$n$n$n$n$n$n-0000-4000-8000-000000000000',
      title: 'Thẻ $n',
      username: 'u',
      password: 'Fake-$n',
      note: '',
      createdAt: n,
    );
    final cards = [at(3), at(2), at(1)];

    VaultSession storeSession(CardStorePort? store) => VaultSession(
      dek: FakeSecureKey(),
      cards: cards,
      recent: const [],
      cardStore: store,
    );

    List<VaultCard> cardsOf(VaultSession session) =>
        (session.readCards() as SessionOk<List<VaultCard>>).value;

    test('fr25_ad07_delete_writes_once_then_updates_ram', () async {
      final store = FakeCardStore()..hold = Completer<void>();
      final session = storeSession(store);
      var changes = 0;
      final sub = session.cardsChanged.listen((_) => changes++);

      final pending = session.deleteCard(cards[1].id);
      await pumpEventQueue();
      // Đang ghi: RAM chưa đổi.
      expect(cardsOf(session), cards);
      expect(changes, 0);
      store.hold!.complete();

      expect((await pending as SessionOk).value, isA<CardDeleted>());
      expect(store.writes, [
        [cards[0], cards[2]],
      ]);
      expect(cardsOf(session), [cards[0], cards[2]]);
      expect(() => cardsOf(session).clear(), throwsUnsupportedError);
      expect(changes, 1);
      await sub.cancel();
      session.lock();
    });

    test('fr25_deleting_missing_id_is_deleted_without_io', () async {
      final store = FakeCardStore();
      final session = storeSession(store);
      await session.deleteCard(cards[0].id);

      final again = await session.deleteCard(cards[0].id);

      expect((again as SessionOk).value, isA<CardDeleted>());
      expect(store.writes, hasLength(1));
      session.lock();
    });

    for (final (name, write) in [
      ('failure', const CardWriteFailure()),
      ('too_large', const CardWriteTooLarge()),
    ]) {
      test('fr25_ad07_delete_${name}_keeps_card_and_retries', () async {
        final store = FakeCardStore()..result = write;
        final session = storeSession(store);
        var changes = 0;
        final sub = session.cardsChanged.listen((_) => changes++);

        final result = await session.deleteCard(cards[0].id);

        expect((result as SessionOk).value, isA<CardDeleteFailed>());
        expect(store.writes, hasLength(1));
        expect(cardsOf(session), cards);
        expect(changes, 0);

        store.result = const CardWriteSuccess();
        await session.deleteCard(cards[0].id);
        expect(cardsOf(session), [cards[1], cards[2]]);
        await sub.cancel();
        session.lock();
      });
    }

    test('ad03_delete_with_throwing_or_missing_store_fails', () async {
      for (final store in [_ThrowingStore(), null]) {
        final session = storeSession(store);
        final result = await session.deleteCard(cards[0].id);
        expect((result as SessionOk).value, isA<CardDeleteFailed>());
        expect(cardsOf(session), cards);
        session.lock();
      }
    });

    test('ad03_delete_after_lock_is_locked_without_io', () async {
      final store = FakeCardStore();
      final session = storeSession(store)..lock();

      expect(
        await session.deleteCard(cards[0].id),
        isA<SessionLocked<CardDeleteResult>>(),
      );
      expect(store.writes, isEmpty);
    });

    test('ad03_lock_during_delete_leaves_ram_empty', () async {
      final store = FakeCardStore()..hold = Completer<void>();
      final session = storeSession(store);
      var changes = 0;
      session.cardsChanged.listen((_) => changes++);
      final pending = session.deleteCard(cards[0].id);
      await pumpEventQueue();
      expect(store.writes, hasLength(1));

      session.lock();
      store.hold!.complete();

      expect((await pending as SessionOk).value, isA<CardDeleted>());
      expect(session.readCards(), isA<SessionLocked<List<VaultCard>>>());
      expect(changes, 0);
    });
  });

  group('bản nháp (story 3.6)', () {
    const id = 'dddddddd-0000-4000-8000-000000000000';
    const other = 'eeeeeeee-0000-4000-8000-000000000000';

    VaultSession open(
      CardStorePort? store, {
      List<VaultCard> cards = const [],
      CardDraft? draft,
    }) => VaultSession(
      dek: FakeSecureKey(),
      cards: cards,
      recent: const [],
      cardStore: store,
      draft: draft,
    );

    void type(VaultSession session, String title, {String cardId = id}) =>
        session.updateDraft(
          mode: CardDraftMode.create,
          cardId: cardId,
          title: title,
          username: 'u',
          password: 'Fake-Draft',
          note: '',
        );

    Future<CardSaveResult> save(VaultSession session, String title) async =>
        switch (await session.upsertCard(
          id: id,
          title: title,
          username: 'u',
          password: 'Fake-Draft',
          note: '',
        )) {
          SessionOk(:final value) => value,
          SessionLocked() => fail('đã khóa'),
        };

    CardDraft? draftOf(VaultSession session) =>
        (session.readDraft() as SessionOk<CardDraft?>).value;

    testWidgets('fr26_ad03_continuous_typing_still_writes_within_500_ms', (
      tester,
    ) async {
      final store = FakeCardStore(now: 77);
      final session = open(store);
      // Gõ mỗi 50 ms trong 3 giây: hạn ghi không bị lùi.
      for (var i = 1; i <= 60; i++) {
        type(session, 'x' * i);
        await tester.pump(const Duration(milliseconds: 50));
        if (i >= 10) {
          // Mọi thứ đã gõ từ 500 ms trước đã ở trên đĩa.
          expect(store.draftOnDisk!.title.length, greaterThanOrEqualTo(i - 9));
        }
      }
      // Gộp: ít lần ghi hơn nhiều so với số lần gõ.
      expect(store.log.length, lessThanOrEqualTo(10));
      await tester.pump(const Duration(milliseconds: 500));
      expect(store.draftOnDisk!.title, 'x' * 60);
      expect(store.draftOnDisk!.updatedAt, 77);
      expect(store.draftOnDisk, draftOf(session));
      final writes = store.log.length;
      await tester.pump(const Duration(seconds: 5));
      expect(store.log, hasLength(writes));
      session.lock();
    });

    testWidgets('fr26_change_during_write_is_written_afterwards', (
      tester,
    ) async {
      final store = FakeCardStore()..draftHold = Completer<void>();
      final session = open(store);
      type(session, 'a');
      await tester.pump(const Duration(milliseconds: 500));
      expect(store.log, ['draft']);
      type(session, 'ab');
      store.draftHold!.complete();
      await tester.pump(const Duration(milliseconds: 500));
      expect(store.log, ['draft', 'draft']);
      expect(store.draftOnDisk!.title, 'ab');
      session.lock();
    });

    test('fr26_ad09_flush_writes_pending_change_once', () async {
      final store = FakeCardStore();
      final session = open(store);
      type(session, 'cuối');

      await session.flushDraft();
      expect(store.draftOnDisk!.title, 'cuối');
      await session.flushDraft();
      expect(store.log, ['draft']);
      session.lock();
    });

    test('fr26_flush_picks_up_change_made_during_write', () async {
      final store = FakeCardStore()..draftHold = Completer<void>();
      final session = open(store);
      type(session, 'a');
      final flushing = session.flushDraft();
      await pumpEventQueue();
      type(session, 'ab');
      store.draftHold!.complete();
      await flushing;
      expect(store.draftOnDisk!.title, 'ab');
      session.lock();
    });

    testWidgets('fr26_write_failure_is_silent_and_retried', (tester) async {
      final store = FakeCardStore()..draftOk = false;
      final session = open(store);
      type(session, 'a');
      await tester.pump(const Duration(seconds: 2));
      expect(store.log, ['draft']);
      type(session, 'ab');
      await tester.pump(const Duration(seconds: 2));
      expect(store.log, ['draft', 'draft']);
      // Khóa: thử lại đúng một lần rồi thôi.
      unawaited(session.flushDraft());
      await tester.pump();
      expect(store.log, hasLength(3));
      store.draftOk = true;
      unawaited(session.flushDraft());
      await tester.pump();
      expect(store.draftOnDisk!.title, 'ab');
      session.lock();
    });

    testWidgets('fr26_discard_deletes_and_cancels_pending_write', (
      tester,
    ) async {
      final store = FakeCardStore();
      final session = open(store);
      type(session, 'a');
      unawaited(session.discardDraft());
      await tester.pump(const Duration(seconds: 1));
      expect(store.log, ['draft:delete']);
      expect(draftOf(session), isNull);
      // Không còn gì để bỏ: không I/O.
      unawaited(session.discardDraft());
      await tester.pump(const Duration(seconds: 1));
      expect(store.log, hasLength(1));
      session.lock();
    });

    test('fr26_failed_discard_is_retried_by_flush', () async {
      final store = FakeCardStore()..draftOk = false;
      final session = open(store);
      type(session, 'a');
      await session.discardDraft();
      store.draftOk = true;
      await session.flushDraft();
      expect(store.log, ['draft:delete', 'draft:delete']);
      session.lock();
    });

    test('fr26_ad07_save_writes_cards_then_deletes_draft', () async {
      final store = FakeCardStore();
      final session = open(store);
      type(session, 'a');

      expect(await save(session, 'a'), isA<CardSaved>());

      // Bản nháp còn chờ được ghi trước `cards`: app chết trước bước xóa thì
      // bản nháp trên đĩa giống hệt card.
      expect(store.log, ['draft', 'cards', 'draft:delete']);
      expect(store.draftOnDisk, isNull);
      expect(draftOf(session), isNull);
      session.lock();
    });

    test(
      'fr26_ad07_crash_before_draft_delete_leaves_redundant_draft',
      () async {
        for (final mode in CardDraftMode.values) {
          final store = FakeCardStore();
          final session = open(
            store,
            cards: [
              if (mode == CardDraftMode.edit)
                const VaultCard(
                  id: id,
                  title: 'cũ',
                  username: 'u',
                  password: 'p',
                  note: '',
                  createdAt: 1,
                ),
            ],
          );
          void change(String title) => session.updateDraft(
            mode: mode,
            cardId: id,
            title: title,
            username: 'u',
            password: 'Fake-Draft',
            note: '',
          );
          change('gõ dở');
          await session.flushDraft();
          change('mới');
          store.hold = Completer<void>();
          final saving = save(session, 'mới');
          await pumpEventQueue();
          // Trạng thái đĩa nếu app chết ngay sau khi `cards` commit.
          expect(
            store.draftOnDisk!.isRedundantFor(store.writes.single),
            isTrue,
            reason: mode.name,
          );
          store.hold!.complete();
          await saving;
          session.lock();
        }
      },
    );

    test('fr26_failed_draft_delete_is_still_saved', () async {
      final store = FakeCardStore()..draftOk = false;
      final session = open(store);
      type(session, 'a');
      expect(await save(session, 'a'), isA<CardSaved>());
      store.draftOk = true;
      await session.flushDraft();
      expect(store.log.last, 'draft:delete');
      session.lock();
    });

    test('fr26_failed_save_keeps_draft', () async {
      final store = FakeCardStore()..result = const CardWriteFailure();
      final session = open(store);
      type(session, 'a');
      expect(await save(session, 'a'), isA<CardSaveFailed>());
      expect(store.draftOnDisk!.title, 'a');
      expect(draftOf(session)!.title, 'a');
      session.lock();
    });

    for (final draftOk in [true, false]) {
      test('fr25_fr26_delete_drops_draft_of_same_card_ok_$draftOk', () async {
        final store = FakeCardStore();
        final session = open(store);
        await save(session, 'a');
        type(session, 'ab');
        await session.flushDraft();
        store.log.clear();
        store.draftOk = draftOk;

        final result = await session.deleteCard(id);

        expect((result as SessionOk).value, isA<CardDeleted>());
        expect(store.log, ['cards', 'draft:delete']);
        expect(draftOf(session), isNull);
        expect(store.draftOnDisk, draftOk ? isNull : isNotNull);
        session.lock();
      });
    }

    test('fr25_fr26_delete_keeps_draft_of_another_card', () async {
      final store = FakeCardStore();
      final session = open(store);
      await save(session, 'a');
      type(session, 'b', cardId: other);
      await session.flushDraft();
      store.log.clear();
      await session.deleteCard(id);
      expect(store.log, ['cards']);
      expect(draftOf(session)!.cardId, other);
      expect(store.draftOnDisk!.cardId, other);
      session.lock();
    });

    test('fr26_ad09_flush_is_bounded_while_typing_continues', () async {
      final store = _TypingStore();
      final session = open(store);
      store.onWrite = (n) => type(session, 'x' * (n + 1));
      type(session, 'x');
      await session.flushDraft();
      expect(store.draftWrites, 3);
      session.lock();
    });

    test('fr26_saving_another_card_keeps_draft', () async {
      final store = FakeCardStore();
      final session = open(store);
      type(session, 'a', cardId: other);
      await session.flushDraft();
      await save(session, 'b');
      expect(store.log, ['draft', 'cards']);
      expect(draftOf(session)!.cardId, other);
      session.lock();
    });

    testWidgets('fr26_ad22_locked_session_has_no_draft_and_no_io', (
      tester,
    ) async {
      final store = FakeCardStore();
      final session = open(store);
      type(session, 'a');
      session.lock();
      type(session, 'b');
      unawaited(session.discardDraft());
      unawaited(session.flushDraft());
      await tester.pump(const Duration(seconds: 1));
      expect(session.readDraft(), isA<SessionLocked<CardDraft?>>());
      expect(store.log, isEmpty);
      // Timer còn treo thì `testWidgets` báo lỗi.
    });

    test('fr26_throwing_or_missing_store_never_throws', () async {
      for (final store in [_ThrowingStore(), null]) {
        final session = open(store);
        type(session, 'a');
        await session.flushDraft();
        await session.discardDraft();
        await session.flushDraft();
        session.lock();
      }
    });
  });
}

/// `CardStorePort` mà `write` ném.
final class _ThrowingStore implements CardStorePort {
  @override
  String newId() => '22222222-2222-4222-8222-222222222222';

  @override
  int nowUtcMs() => 1;

  @override
  Future<CardWriteResult> write(List<VaultCard> cards, SecureKey dek) =>
      throw StateError('ghi giả lỗi');

  @override
  Future<bool> writeDraft(CardDraft draft, SecureKey dek) =>
      throw StateError('ghi nháp giả lỗi');

  @override
  Future<bool> deleteDraft() => throw StateError('xóa nháp giả lỗi');
}

/// Người dùng gõ tiếp trong mỗi lần ghi bản nháp; tự dừng sau 10 lần để
/// vòng lặp không giới hạn làm test fail chứ không treo.
final class _TypingStore implements CardStorePort {
  int draftWrites = 0;
  late void Function(int writes) onWrite;

  @override
  String newId() => '22222222-2222-4222-8222-222222222222';

  @override
  int nowUtcMs() => 1;

  @override
  Future<CardWriteResult> write(List<VaultCard> cards, SecureKey dek) async =>
      const CardWriteSuccess();

  @override
  Future<bool> writeDraft(CardDraft draft, SecureKey dek) async {
    draftWrites++;
    if (draftWrites < 10) {
      onWrite(draftWrites);
    }
    return true;
  }

  @override
  Future<bool> deleteDraft() async => true;
}
