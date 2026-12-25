import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pak_manager/core/io/atomic_file_writer.dart';
import 'package:pak_manager/core/model/card_draft.dart';
import 'package:pak_manager/services/account_service.dart';
import 'package:pak_manager/services/vault_session.dart';

import '../core/vault_fixture.dart';
import '../support/account_harness.dart';
import '../support/port_fakes.dart';

void main() {
  setUpAccountService();

  group('bản nháp (story 3.6)', () {
    const cardId = '3f2b8c1e-5d4a-4e6f-9a7b-1c2d3e4f5a6b';

    AccountService plainService({int? cap, RecordingFileSync? sync}) {
      final fileSync = sync ?? RecordingFileSync();
      return service(
        writer: AtomicFileWriter(fileSync),
        fileSync: fileSync,
        dataFileCap: cap ?? AccountService.maxDataFileBytes,
      );
    }

    Future<VaultSession> createSession(AccountService s) async =>
        (await s.create(accountPassword) as CreateSuccess).session;

    Future<VaultSession> unlock(AccountService s) async =>
        (await s.unlock(accountPassword) as UnlockSuccess).session;

    CardDraft? draftOf(VaultSession session) =>
        (session.readDraft() as SessionOk<CardDraft?>).value;

    void change(
      VaultSession session, {
      CardDraftMode mode = CardDraftMode.create,
      String title = 'gõ dở',
      String note = '',
    }) => session.updateDraft(
      mode: mode,
      cardId: cardId,
      title: title,
      username: 'u',
      password: 'Fake-Draft',
      note: note,
    );

    Future<void> saveCard(VaultSession session, String title) async {
      final result = await session.upsertCard(
        id: cardId,
        title: title,
        username: 'u',
        password: 'Fake-Draft',
        note: '',
      );
      expect((result as SessionOk).value, isA<CardSaved>());
    }

    bool draftExists() => File(paths.draftFile).existsSync();

    test('fr26_ad20_draft_survives_lock_and_is_encrypted', () async {
      final s = plainService();
      final session = await createSession(s);
      expect(draftOf(session), isNull);
      change(session);
      await session.flushDraft();
      final written = draftOf(session);
      session.lock();

      expect(
        utf8.decode(
          File(paths.draftFile).readAsBytesSync(),
          allowMalformed: true,
        ),
        isNot(contains('Fake-Draft')),
      );
      final again = await unlock(s);
      expect(draftOf(again), written);
      expect(draftExists(), isTrue);

      // Lưu bản nháp: một card, lần mở sau không còn bản nháp.
      await saveCard(again, 'gõ dở');
      expect(draftExists(), isFalse);
      again.lock();
      final last = await unlock(s);
      expect((last.readCards() as SessionOk).value, hasLength(1));
      expect(draftOf(last), isNull);
      last.lock();
    });

    test('fr26_discard_removes_file_and_syncs_directory', () async {
      final sync = RecordingFileSync();
      final session = await createSession(plainService(sync: sync));
      change(session);
      await session.flushDraft();
      sync.calls.clear();
      await session.discardDraft();
      expect(draftExists(), isFalse);
      expect(sync.calls, [paths.vaultDir]);
      session.lock();
    });

    // `create` fsync 4 lần (`pak/`, `cards`, `recent`, `header`).
    test('fr26_failed_draft_write_is_retried_by_next_flush', () async {
      final sync = RecordingFileSync(failAt: 5);
      final s = plainService(sync: sync);
      final session = await createSession(s);
      expect(sync.calls, hasLength(4), reason: 'tiền đề');
      change(session);
      await session.flushDraft();
      expect(sync.calls, hasLength(5));

      // Lần ghi lỗi giữ cờ chờ: flush kế ghi lại, rồi thôi.
      await session.flushDraft();
      expect(sync.calls, hasLength(6));
      await session.flushDraft();
      expect(sync.calls, hasLength(6));
      session.lock();

      final again = await unlock(s);
      expect(draftOf(again)!.title, 'gõ dở');
      again.lock();
    });

    test('fr26_failed_discard_fsync_is_retried_by_flush', () async {
      final sync = RecordingFileSync(failAt: 6);
      final session = await createSession(plainService(sync: sync));
      change(session);
      await session.flushDraft();
      expect(sync.calls, hasLength(5), reason: 'tiền đề');
      await session.discardDraft();
      expect(sync.calls, hasLength(6));

      await session.flushDraft();
      expect(sync.calls, hasLength(7));
      expect(sync.calls.last, paths.vaultDir);
      expect(draftExists(), isFalse);
      await session.flushDraft();
      expect(sync.calls, hasLength(7));
      session.lock();
    });

    for (final (name, mode, saved, title) in [
      ('create_already_saved', CardDraftMode.create, 'đã lưu', 'khác'),
      ('edit_card_missing', CardDraftMode.edit, null, 'khác'),
      ('edit_same_content', CardDraftMode.edit, 'đã lưu', 'đã lưu'),
    ]) {
      test('fr26_ad07_redundant_draft_${name}_is_deleted', () async {
        final s = plainService();
        final session = await createSession(s);
        if (saved != null) {
          await saveCard(session, saved);
        }
        change(session, mode: mode, title: title);
        await session.flushDraft();
        expect(draftExists(), isTrue);
        session.lock();

        final again = await unlock(s);
        expect(draftOf(again), isNull);
        expect(draftExists(), isFalse);
        expect(
          (again.readCards() as SessionOk).value,
          hasLength(saved == null ? 0 : 1),
        );
        again.lock();
      });
    }

    test('fr26_edit_draft_with_changes_is_kept', () async {
      final s = plainService();
      final session = await createSession(s);
      await saveCard(session, 'đã lưu');
      change(session, mode: CardDraftMode.edit, title: 'đang sửa');
      await session.flushDraft();
      session.lock();
      final again = await unlock(s);
      expect(draftOf(again)!.title, 'đang sửa');
      again.lock();
    });

    test('fr26_unreadable_draft_never_blocks_unlock', () async {
      final s = plainService();
      (await createSession(s)).lock();
      for (final bytes in [
        <int>[],
        [1, 2, 3],
        List<int>.filled(200, 7),
        // Khóa bằng DEK khác.
        vaultFixture('draft'),
      ]) {
        File(paths.draftFile).writeAsBytesSync(bytes);
        final session = await unlock(s);
        expect(draftOf(session), isNull);
        session.lock();
        // Để nguyên tới khi bản nháp mới ghi đè.
        expect(File(paths.draftFile).readAsBytesSync(), bytes);
      }

      final session = await unlock(s);
      change(session);
      await session.flushDraft();
      session.lock();
      final again = await unlock(s);
      expect(draftOf(again)!.title, 'gõ dở');
      again.lock();
    });

    test('fr26_draft_over_cap_is_neither_written_nor_read', () async {
      const cap = 400;
      final s = plainService(cap: cap);
      final session = await createSession(s);
      change(session, note: 'x' * cap);
      await session.flushDraft();
      expect(draftExists(), isFalse);
      session.lock();

      // Bản nháp hợp lệ, ghi bằng trần mặc định: chỉ trần đọc mới loại được.
      final uncapped = plainService();
      final writer = await unlock(uncapped);
      change(writer, note: 'x' * cap);
      await writer.flushDraft();
      writer.lock();
      final big = File(paths.draftFile).readAsBytesSync();
      expect(big.length, greaterThan(cap));

      final again = await unlock(s);
      expect(draftOf(again), isNull);
      again.lock();
      expect(File(paths.draftFile).readAsBytesSync(), big);

      final control = await unlock(uncapped);
      expect(draftOf(control)!.note, 'x' * cap);
      control.lock();
    });
  });
}
