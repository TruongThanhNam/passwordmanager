import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pak_manager/core/format/vault_file_codec.dart';
import 'package:pak_manager/core/io/atomic_file_writer.dart';
import 'package:pak_manager/core/model/card_draft.dart';
import 'package:pak_manager/core/model/vault_card.dart';
import 'package:pak_manager/services/account_service.dart';
import 'package:pak_manager/services/vault_session.dart';

import '../core/vault_fixture.dart';
import '../support/account_harness.dart';
import '../support/port_fakes.dart';

void main() {
  setUpAccountService();

  group('cards (story 3.1)', () {
    /// Tài khoản mới qua `create`, với đồng hồ UTC và trần tiêm.
    Future<(AccountService, VaultSession)> createAccount({
      int Function()? nowUtcMs,
      int dataFileCap = AccountService.maxDataFileBytes,
      AtomicFileWriter? writer,
    }) async {
      final sync = RecordingFileSync();
      final s = service(
        writer: writer ?? AtomicFileWriter(sync),
        fileSync: sync,
        nowUtcMs: nowUtcMs,
        dataFileCap: dataFileCap,
      );
      final created = await s.create(accountPassword);
      return (s, (created as CreateSuccess).session);
    }

    Future<SessionResult<CardSaveResult>> saveCard(
      VaultSession session, {
      required String id,
      String title = 'Hộp thư giả',
      String note = 'ghi chú giả',
    }) => session.upsertCard(
      id: id,
      title: title,
      username: 'alice@example.com',
      password: 'Fake-Pass-0001!',
      note: note,
    );

    /// Bytes `cards` mã hóa của [cards] (nonce từ RandomSource giả).
    int encodedLength(List<VaultCard> cards) {
      final dek = sodium.secureCopy(fixtureDek());
      try {
        return VaultFileCodec(
          sodium,
          CountingRandom(),
        ).encodeCards(cards, dek)!.length;
      } finally {
        dek.dispose();
      }
    }

    test('fr21_ad07_saved_card_reopens_after_unlock', () async {
      var now = 1762300800000;
      final (_, session) = await createAccount(nowUtcMs: () => now);
      final firstId = session.newCardId()!;
      expect(
        firstId,
        matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab]')),
      );
      expect(
        (await saveCard(session, id: firstId) as SessionOk).value,
        isA<CardSaved>(),
      );
      now += 1000;
      final secondId = session.newCardId()!;
      expect(secondId, isNot(firstId));
      expect(
        (await saveCard(
          session,
          id: secondId,
          title: 'Ngân hàng giả',
        ) as SessionOk).value,
        isA<CardSaved>(),
      );
      final inRam = (session.readCards() as SessionOk<List<VaultCard>>).value;
      session.lock();

      // Ghi được thì mở được: `unlock` thật đọc lại đúng thứ tự.
      final reopened = service(
        writer: AtomicFileWriter(RecordingFileSync()),
        fileSync: RecordingFileSync(),
      );
      await reopened.bootstrap();
      final result = await reopened.unlock(accountPassword);
      final again = (result as UnlockSuccess).session;
      final cards = (again.readCards() as SessionOk<List<VaultCard>>).value;
      expect(cards, inRam);
      expect(cards.map((c) => c.id), [secondId, firstId]);
      expect(cards.map((c) => c.createdAt), [1762300801000, 1762300800000]);
      expect(cards.last.note, 'ghi chú giả');
      again.lock();
    });

    test('fr21_ad07_card_saved_from_unlocked_session_reopens', () async {
      var now = 1000;
      final (s, created) = await createAccount(nowUtcMs: () => now);
      final firstId = created.newCardId()!;
      expect(
        (await saveCard(created, id: firstId) as SessionOk).value,
        isA<CardSaved>(),
      );
      created.lock();

      // Phiên từ `unlock` cũng ghi được card (có `CardStorePort`).
      final unlocked =
          (await s.unlock(accountPassword) as UnlockSuccess).session;
      final secondId = unlocked.newCardId();
      expect(secondId, isNotNull);
      now = 2000;
      expect(
        (await saveCard(
          unlocked,
          id: secondId!,
          title: 'Thứ hai',
        ) as SessionOk).value,
        isA<CardSaved>(),
      );
      unlocked.lock();

      final again = (await s.unlock(accountPassword) as UnlockSuccess).session;
      final cards = (again.readCards() as SessionOk<List<VaultCard>>).value;
      expect(cards.map((c) => c.id), [secondId, firstId]);
      expect(cards.map((c) => c.title), ['Thứ hai', 'Hộp thư giả']);
      again.lock();
    });

    test('fr18_ad07_edit_same_id_keeps_created_at_on_disk', () async {
      var now = 1000;
      final (s, session) = await createAccount(nowUtcMs: () => now);
      final id = session.newCardId()!;
      await saveCard(session, id: id);
      now = 9000;
      await saveCard(session, id: id, title: 'Tên mới');
      session.lock();

      final result = await s.unlock(accountPassword);
      final again = (result as UnlockSuccess).session;
      final cards = (again.readCards() as SessionOk<List<VaultCard>>).value;
      expect(cards, hasLength(1));
      expect(cards.single.title, 'Tên mới');
      expect(cards.single.createdAt, 1000);
      again.lock();
    });

    test('fr25_ad07_deleted_card_is_gone_after_unlock', () async {
      var now = 1000;
      final (s, session) = await createAccount(nowUtcMs: () => now);
      final keptId = session.newCardId()!;
      await saveCard(session, id: keptId, title: 'Giữ lại');
      now = 2000;
      final deletedId = session.newCardId()!;
      await saveCard(session, id: deletedId);

      final result = await session.deleteCard(deletedId);
      expect((result as SessionOk).value, isA<CardDeleted>());
      session.lock();

      final again = (await s.unlock(accountPassword) as UnlockSuccess).session;
      final cards = (again.readCards() as SessionOk<List<VaultCard>>).value;
      expect(cards.map((c) => c.id), [keptId]);
      again.lock();
    });

    test('ad07_card_write_failure_keeps_file_and_ram', () async {
      var failCards = false;
      final writer = AtomicFileWriter(
        RecordingFileSync(),
        onStep: (step) {
          if (failCards && step == AtomicWriteStep.writeTmp) {
            throw SimulatedCrash();
          }
        },
      );
      final (_, session) = await createAccount(writer: writer);
      final before = File(paths.cardsFile).readAsBytesSync();
      failCards = true;
      final id = session.newCardId()!;

      final result = await saveCard(session, id: id);

      expect((result as SessionOk).value, isA<CardSaveFailed>());
      expect(File(paths.cardsFile).readAsBytesSync(), before);
      expect((session.readCards() as SessionOk).value, isEmpty);
      expect(vaultNames(), ['cards', 'header', 'recent']);

      // Ghi lại sau lỗi: cùng id, không trùng.
      failCards = false;
      expect(
        (await saveCard(session, id: id) as SessionOk).value,
        isA<CardSaved>(),
      );
      expect((session.readCards() as SessionOk).value, hasLength(1));
      session.lock();
    });

    // Rename đã xong thì `cards` mới là sự thật trên đĩa (`DW-3.5-1`).
    for (final (name, failures) in [('once', 1), ('twice', 2)]) {
      /// Tài khoản có một card, rồi fsync thư mục lỗi [failures] lần kế.
      Future<(AccountService, VaultSession, String, RecordingFileSync)>
      failingAfterRename() async {
        var left = 0;
        final sync = RecordingFileSync(
          onCall: (_) {
            if (left > 0) {
              left--;
              throw const FileSystemException('fsync giả lỗi');
            }
          },
        );
        final s = service(writer: AtomicFileWriter(sync), fileSync: sync);
        final session =
            (await s.create(accountPassword) as CreateSuccess).session;
        final id = session.newCardId()!;
        await saveCard(session, id: id);
        sync.calls.clear();
        left = failures;
        return (s, session, id, sync);
      }

      List<String> titles(VaultSession session) => [
        for (final c
            in (session.readCards() as SessionOk<List<VaultCard>>).value)
          c.title,
      ];

      test('ad07_save_is_committed_when_fsync_fails_$name', () async {
        final (s, session, id, sync) = await failingAfterRename();

        final result = await saveCard(session, id: id, title: 'Đã sửa');

        expect((result as SessionOk).value, isA<CardSaved>());
        expect(titles(session), ['Đã sửa']);
        // Lần trong writer và đúng một lần thử lại.
        expect(sync.calls, [paths.vaultDir, paths.vaultDir]);
        session.lock();
        final again =
            (await s.unlock(accountPassword) as UnlockSuccess).session;
        expect(titles(again), ['Đã sửa']);
        again.lock();
      });

      test('fr25_ad07_delete_is_committed_when_fsync_fails_$name', () async {
        final (s, session, id, _) = await failingAfterRename();

        final result = await session.deleteCard(id);

        expect((result as SessionOk).value, isA<CardDeleted>());
        expect(titles(session), isEmpty);
        session.lock();
        final again =
            (await s.unlock(accountPassword) as UnlockSuccess).session;
        expect(titles(again), isEmpty);
        again.lock();
      });

      // `DW-3.6-1`: gõ tiếp sau khi lưu là sửa card đã có, không phải tạo
      // mới, nên bản nháp không bị bỏ lúc mở khóa.
      test(
        'fr26_ad07_edit_after_fsync_failed_save_keeps_draft_$name',
        () async {
          final (s, session, _, _) = await failingAfterRename();
          final id = session.newCardId()!;
          final result = await saveCard(session, id: id, title: 'Mới');
          expect((result as SessionOk).value, isA<CardSaved>());
          session.updateDraft(
            mode: CardDraftMode.edit,
            cardId: id,
            title: 'Mới, gõ tiếp',
            username: 'u',
            password: 'Fake-Draft',
            note: '',
          );
          await session.flushDraft();
          session.lock();

          final again =
              (await s.unlock(accountPassword) as UnlockSuccess).session;
          final draft = (again.readDraft() as SessionOk<CardDraft?>).value;
          expect(draft?.title, 'Mới, gõ tiếp');
          again.lock();
        },
      );
    }

    test('ad07_cards_exactly_at_cap_write_then_unlock', () async {
      const now = 1762300800000;
      // Trần tiêm = đúng kích thước file `cards` có một card.
      final (_, probe) = await createAccount(nowUtcMs: () => now);
      final id = probe.newCardId()!;
      probe.lock();
      final card = VaultCard(
        id: id,
        title: 'Hộp thư giả',
        username: 'alice@example.com',
        password: 'Fake-Pass-0001!',
        note: 'ghi chú giả',
        createdAt: now,
      );
      final cap = encodedLength([card]);
      Directory(paths.vaultDir).deleteSync(recursive: true);

      final (s, session) = await createAccount(
        nowUtcMs: () => now,
        dataFileCap: cap,
      );
      expect(
        (await saveCard(session, id: id) as SessionOk).value,
        isA<CardSaved>(),
      );
      expect(File(paths.cardsFile).lengthSync(), cap);
      final atCap = File(paths.cardsFile).readAsBytesSync();

      // Card thứ hai làm file vượt trần: không ghi, RAM giữ nguyên.
      final over = await saveCard(
        session,
        id: session.newCardId()!,
        title: 'Thứ hai',
      );
      expect((over as SessionOk).value, isA<CardSaveTooLarge>());
      expect(File(paths.cardsFile).readAsBytesSync(), atCap);
      expect((session.readCards() as SessionOk).value, [card]);
      session.lock();

      // Ghi được thì mở được, kể cả ở đúng trần.
      final result = await s.unlock(accountPassword);
      final again = (result as UnlockSuccess).session;
      expect((again.readCards() as SessionOk).value, [card]);
      again.lock();
    });
  });
}
