import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pak_manager/core/model/card_draft.dart';
import 'package:pak_manager/core/model/settings.dart';
import 'package:pak_manager/core/model/vault_card.dart';
import 'package:pak_manager/features/auth/login_screen.dart';
import 'package:pak_manager/features/cards/card_form_sheet.dart';
import 'package:pak_manager/features/cards/card_tile.dart';
import 'package:pak_manager/features/cards/cards_screen.dart';
import 'package:pak_manager/features/shared/pak_alert_dialog.dart';
import 'package:pak_manager/features/shared/pak_buttons.dart';
import 'package:pak_manager/features/shared/session_gate.dart';
import 'package:pak_manager/features/shared/theme/pak_colors.dart';
import 'package:pak_manager/services/account_service.dart';
import 'package:pak_manager/services/vault_session.dart';

import '../../support/account_fakes.dart';
import '../../support/text_colors.dart';

// Story 3.6: bản nháp tự lưu, S6 "Tiếp tục bản nháp?" (FR-26, UX-DR44).

const _s6 = 'Tiếp tục bản nháp?';
const _s12 = 'Bỏ thay đổi?';
const _empty = 'Chưa có card nào. Bấm + để lưu thông tin đăng nhập đầu tiên.';

const _card = VaultCard(
  id: 'cccccccc-0000-4000-8000-000000000001',
  title: 'Hộp thư giả',
  username: 'alice@example.com',
  password: 'Fake-Pass-1',
  note: '',
  createdAt: 1000,
);

const _createDraft = CardDraft(
  mode: CardDraftMode.create,
  cardId: 'dddddddd-0000-4000-8000-000000000001',
  title: 'Nháp mới',
  username: 'bob',
  password: 'Fake-Draft-1',
  note: 'ghi chú nháp',
  updatedAt: 1,
);

final _editDraft = CardDraft(
  mode: CardDraftMode.edit,
  cardId: _card.id,
  title: 'Hộp thư đang sửa',
  username: _card.username,
  password: _card.password,
  note: _card.note,
  updatedAt: 1,
);

/// App giả với một "đĩa" ([store]) sống qua nhiều phiên.
final class _App {
  _App(this.tester, this.store, this.cards);

  final WidgetTester tester;
  final FakeCardStore store;
  final service = FakeAccountService(
    bootstrapResult: const BootstrapHasAccount(),
  );

  /// Card "trên đĩa" ở lần đăng nhập kế.
  List<VaultCard> cards;

  /// Đăng nhập: phiên mới đọc lại [store], lọc bản nháp thừa như
  /// `AccountService.unlock`.
  Future<VaultSession> login() async {
    if (store.writes.isNotEmpty) {
      cards = store.writes.last;
    }
    final draft = store.draftOnDisk;
    final session = fakeSession(null, store, cards, draft);
    if (draft != null && draft.isRedundantFor(cards)) {
      await session.discardDraft();
    }
    await tester.enterText(
      find.byKey(const ValueKey('login.field')),
      validPassword,
    );
    await tester.pump();
    await tester.tap(find.byType(PakPrimaryButton));
    await tester.pump();
    service.completeUnlock(UnlockSuccess(session));
    await tester.pumpAndSettle();
    return session;
  }

  Future<void> lock() async {
    unawaited(
      tester
          .state<SessionGateState>(find.byType(SessionGate))
          .controller
          .lock(),
    );
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(CardFormSheet), findsNothing);
    expect(find.byType(PakAlertDialog), findsNothing);
  }
}

Future<_App> _start(
  WidgetTester tester, {
  CardDraft? draft,
  List<VaultCard> cards = const [_card],
  Appearance appearance = Appearance.light,
}) async {
  usePhoneView(tester);
  final app = _App(tester, FakeCardStore()..draftOnDisk = draft, cards);
  await pumpGateApp(
    tester,
    service: app.service,
    bootstrap: const BootstrapHasAccount(),
    appearance: appearance,
  );
  await tester.pumpAndSettle();
  await app.login();
  return app;
}

Finder _input(String name) => find.descendant(
  of: find.byKey(ValueKey('card.field.$name')),
  matching: find.byType(EditableText),
);

String _text(WidgetTester tester, String name) =>
    tester.widget<EditableText>(_input(name)).controller.text;

Future<void> _type(WidgetTester tester, String name, String text) async {
  await tester.enterText(_input(name), text);
  await tester.pump();
}

/// Đợi quá hạn 500 ms của bản nháp.
Future<void> _settleDraft(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump();
}

Future<void> _tap(WidgetTester tester, String label) async {
  await tester.tap(find.widgetWithText(PakTextButton, label));
  await tester.pumpAndSettle();
}

Future<void> _tapSave(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('card.form.save')));
  await tester.pumpAndSettle();
}

Future<void> _tapCancel(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('card.form.cancel')));
  await tester.pumpAndSettle();
}

Future<void> _openNew(WidgetTester tester) async {
  await tester.tap(find.byType(NewCardButton));
  await tester.pumpAndSettle();
  expect(find.byType(CardFormSheet), findsOneWidget);
}

Future<void> _openEdit(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('card.more')));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Sửa'));
  await tester.pumpAndSettle();
  expect(find.byType(CardFormSheet), findsOneWidget);
}

Future<void> _back(WidgetTester tester) async {
  await tester.state<SessionGateState>(find.byType(SessionGate)).didPopRoute();
  await tester.pumpAndSettle();
}

void main() {
  for (final appearance in [Appearance.light, Appearance.dark]) {
    testWidgets('fr26_ux_dr44_ux_dr01_s6_look_${appearance.name}', (
      tester,
    ) async {
      await _start(tester, draft: _createDraft, appearance: appearance);
      int pick(CupertinoDynamicColor c) =>
          (appearance == Appearance.dark ? c.darkColor : c.color).toARGB32();

      const body = 'Bạn có một card chưa lưu.';
      expect(renderedTextColor(tester, _s6), pick(PakColors.inkPrimary));
      expect(renderedTextColor(tester, body), pick(PakColors.inkPrimary));
      expect(renderedTextColor(tester, 'Bỏ bản nháp'), pick(PakColors.accent));
      expect(renderedTextColor(tester, 'Tiếp tục'), pick(PakColors.accent));

      // "Bỏ bản nháp" trái, "Tiếp tục" phải và đậm.
      final actions = tester
          .widget<PakAlertDialog>(find.byType(PakAlertDialog))
          .actions;
      expect(actions.map((a) => a.label), ['Bỏ bản nháp', 'Tiếp tục']);
      expect(actions.map((a) => a.emphasis), [false, true]);

      // Nền: khung S7, chưa có danh sách.
      expect(find.byKey(const ValueKey('cards.search')), findsOneWidget);
      expect(find.byType(NewCardButton), findsOneWidget);
      expect(find.byType(CardTile), findsNothing);
      expect(find.byKey(const ValueKey('cards.list')), findsNothing);

      // Bấm ra ngoài không đóng.
      await tester.tapAt(const Offset(10, 300));
      await tester.pumpAndSettle();
      expect(find.text(_s6), findsOneWidget);
    });
  }

  testWidgets('fr26_ux_dr44_list_never_flashes_before_s6', (tester) async {
    usePhoneView(tester);
    final service = FakeAccountService();
    await pumpGateApp(
      tester,
      service: service,
      bootstrap: const BootstrapHasAccount(),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('login.field')),
      validPassword,
    );
    await tester.pump();
    await tester.tap(find.byType(PakPrimaryButton));
    await tester.pump();
    service.completeUnlock(
      UnlockSuccess(fakeSession(null, FakeCardStore(), [_card], _createDraft)),
    );
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(find.byType(CardTile), findsNothing);
    }
    expect(find.text(_s6), findsOneWidget);
  });

  testWidgets('fr26_ux_dr44_s6_background_has_no_empty_state', (tester) async {
    await _start(tester, draft: _createDraft, cards: const []);
    expect(find.text(_s6), findsOneWidget);
    expect(find.text(_empty), findsNothing);
    await _tap(tester, 'Bỏ bản nháp');
    expect(find.text(_empty), findsOneWidget);
  });

  testWidgets('fr26_no_draft_shows_list_without_s6', (tester) async {
    final app = await _start(tester);
    expect(find.text(_s6), findsNothing);
    expect(find.byType(CardTile), findsOneWidget);
    expect(app.store.log, isEmpty);
  });

  testWidgets('fr26_typing_locks_resumes_saves_exactly_one_card', (
    tester,
  ) async {
    final app = await _start(tester, cards: const []);
    await _openNew(tester);
    await _type(tester, 'title', 'Diễn đàn giả');
    await _type(tester, 'username', 'carol');
    await _type(tester, 'password', 'Fake-Pass-9');
    // Khóa ngay, chưa tới hạn ghi.
    expect(app.store.log, isEmpty);
    await app.lock();
    expect(app.store.log, ['draft']);

    await app.login();
    await _tap(tester, 'Tiếp tục');
    expect(find.text('Card mới'), findsOneWidget);
    expect(_text(tester, 'title'), 'Diễn đàn giả');
    expect(_text(tester, 'username'), 'carol');
    expect(_text(tester, 'password'), 'Fake-Pass-9');
    expect(_text(tester, 'note'), '');
    await _tapSave(tester);

    expect(find.byType(CardFormSheet), findsNothing);
    expect(find.byType(CardTile), findsOneWidget);
    expect(app.store.writes.single.single.title, 'Diễn đàn giả');
    expect(app.store.draftOnDisk, isNull);

    await app.lock();
    await app.login();
    expect(find.text(_s6), findsNothing);
    expect(find.byType(CardTile), findsOneWidget);
  });

  testWidgets('fr26_every_field_change_is_saved_silently', (tester) async {
    final app = await _start(tester);
    await _openEdit(tester);
    for (final (field, value) in [
      ('title', 'T2'),
      ('username', 'U2'),
      ('password', 'P2'),
      ('note', 'N2'),
    ]) {
      await _type(tester, field, value);
      await _settleDraft(tester);
      final draft = app.store.draftOnDisk!;
      expect(draft.mode, CardDraftMode.edit);
      expect(draft.cardId, _card.id);
      expect(switch (field) {
        'title' => draft.title,
        'username' => draft.username,
        'password' => draft.password,
        _ => draft.note,
      }, value);
    }
    expect(app.store.writes, isEmpty);
  });

  testWidgets('fr26_failed_draft_write_is_silent', (tester) async {
    final app = await _start(tester);
    app.store.draftOk = false;
    await _openNew(tester);
    await _type(tester, 'title', 'a');
    await _settleDraft(tester);
    expect(app.store.log, ['draft']);
    expect(find.byType(PakAlertDialog), findsNothing);
    expect(_text(tester, 'title'), 'a');
    // Vẫn khóa được.
    await app.lock();
  });

  testWidgets('fr26_reverting_to_initial_discards_draft', (tester) async {
    final app = await _start(tester);
    await _openEdit(tester);
    await _type(tester, 'title', 'khác');
    await _settleDraft(tester);
    expect(app.store.draftOnDisk, isNotNull);
    await _type(tester, 'title', _card.title);
    await _settleDraft(tester);
    expect(app.store.draftOnDisk, isNull);
    // Chưa thay đổi: đóng ngay, không hỏi S12.
    await _tapCancel(tester);
    expect(find.text(_s12), findsNothing);
    expect(find.byType(CardFormSheet), findsNothing);
  });

  testWidgets('fr26_resumed_edit_opens_s10_as_changed', (tester) async {
    final app = await _start(tester, draft: _editDraft);
    await _tap(tester, 'Tiếp tục');
    expect(find.text('Sửa card'), findsOneWidget);
    expect(_text(tester, 'title'), _editDraft.title);

    // Tính là đã thay đổi dù chưa gõ gì: Hủy và Back đều hỏi S12.
    await _back(tester);
    expect(find.text(_s12), findsOneWidget);
    await _tap(tester, 'Tiếp tục sửa');
    await _tapCancel(tester);
    expect(find.text(_s12), findsOneWidget);
    await _tap(tester, 'Tiếp tục sửa');
    expect(app.store.draftOnDisk, _editDraft);

    await _tapSave(tester);
    expect(app.store.writes.single.single.title, _editDraft.title);
    expect(app.store.writes.single.single.createdAt, _card.createdAt);
    expect(app.store.draftOnDisk, isNull);
  });

  testWidgets('fr26_resumed_form_discarded_at_s12_deletes_draft', (
    tester,
  ) async {
    final app = await _start(tester, draft: _createDraft);
    await _tap(tester, 'Tiếp tục');
    expect(_text(tester, 'note'), _createDraft.note);
    await _tapCancel(tester);
    await _tap(tester, 'Bỏ thay đổi');
    expect(find.byType(CardFormSheet), findsNothing);
    expect(app.store.draftOnDisk, isNull);
    await app.lock();
    await app.login();
    expect(find.text(_s6), findsNothing);
  });

  testWidgets('fr26_discard_then_immediate_lock_leaves_no_draft', (
    tester,
  ) async {
    final app = await _start(tester);
    await _openNew(tester);
    await _type(tester, 'title', 'a');
    await _settleDraft(tester);
    expect(app.store.draftOnDisk, isNotNull);
    await _tapCancel(tester);
    // Khóa ngay sau cú bấm, sheet còn đang trượt xuống.
    await tester.tap(find.widgetWithText(PakTextButton, 'Bỏ thay đổi'));
    await app.lock();
    expect(app.store.draftOnDisk, isNull);
    await app.login();
    expect(find.text(_s6), findsNothing);
  });

  testWidgets('fr26_typing_while_sheet_closes_does_not_revive_draft', (
    tester,
  ) async {
    final app = await _start(tester);
    await _openNew(tester);
    await _type(tester, 'title', 'a');
    await _tapCancel(tester);
    await tester.tap(find.widgetWithText(PakTextButton, 'Bỏ thay đổi'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    final field = tester.widget<EditableText>(_input('title'));
    field.onChanged!('ab');
    await tester.pumpAndSettle();
    await _settleDraft(tester);
    expect(app.store.draftOnDisk, isNull);
  });

  testWidgets('fr26_failed_save_keeps_form_and_draft', (tester) async {
    final app = await _start(tester, draft: _createDraft);
    app.store.result = const CardWriteFailure();
    await _tap(tester, 'Tiếp tục');
    await _tapSave(tester);
    expect(find.text('Không lưu được card. Hãy thử lại.'), findsOneWidget);
    expect(_text(tester, 'title'), _createDraft.title);
    expect(app.store.draftOnDisk, _createDraft);
  });

  testWidgets('fr26_s6_discard_deletes_and_shows_list', (tester) async {
    final app = await _start(tester, draft: _createDraft);
    await _tap(tester, 'Bỏ bản nháp');
    expect(app.store.log, ['draft:delete']);
    expect(find.byType(CardFormSheet), findsNothing);
    expect(find.byType(CardTile), findsOneWidget);
  });

  testWidgets('fr26_ux_dr50_s6_back_keeps_draft_and_asks_next_login', (
    tester,
  ) async {
    final app = await _start(tester, draft: _createDraft);
    await _back(tester);
    expect(find.text(_s6), findsNothing);
    expect(find.byType(CardTile), findsOneWidget);
    await app.lock();
    expect(app.store.log, isEmpty);
    await app.login();
    expect(find.text(_s6), findsOneWidget);
  });

  testWidgets('fr26_nfr04_lock_during_s6_keeps_draft', (tester) async {
    final app = await _start(tester, draft: _createDraft);
    await app.lock();
    expect(app.store.draftOnDisk, _createDraft);
    await app.login();
    expect(find.text(_s6), findsOneWidget);
  });

  testWidgets('fr26_old_draft_replaced_only_by_first_change', (tester) async {
    final app = await _start(tester, draft: _editDraft);
    await _back(tester);
    // Mở rồi đóng form khác khi chưa đổi gì.
    await _openNew(tester);
    await _tapCancel(tester);
    await _settleDraft(tester);
    expect(app.store.log, isEmpty);
    expect(app.store.draftOnDisk, _editDraft);

    await _openNew(tester);
    await _type(tester, 'title', 'form mới');
    await _settleDraft(tester);
    expect(app.store.draftOnDisk!.title, 'form mới');
    expect(app.store.draftOnDisk!.mode, CardDraftMode.create);
  });

  testWidgets('fr26_edit_of_same_card_continues_kept_draft', (tester) async {
    final app = await _start(tester, draft: _editDraft);
    await _back(tester);
    await _openEdit(tester);
    await _type(tester, 'username', 'moi@example.com');
    await _settleDraft(tester);
    final draft = app.store.draftOnDisk!;
    expect(draft.mode, CardDraftMode.edit);
    expect(draft.cardId, _card.id);
    // Gõ tiếp trên bản nháp cũ, không mất phần đã sửa trước đó.
    expect(draft.title, _editDraft.title);
    expect(draft.username, 'moi@example.com');
  });

  testWidgets('fr26_resumed_edit_compares_with_its_own_card', (tester) async {
    const newer = VaultCard(
      id: 'cccccccc-0000-4000-8000-000000000002',
      title: 'Card mới hơn',
      username: 'dave',
      password: 'Fake-Pass-2',
      note: '',
      createdAt: 2000,
    );
    final app = await _start(
      tester,
      draft: _editDraft,
      cards: const [newer, _card],
    );
    await _tap(tester, 'Tiếp tục');
    await _type(tester, 'title', _card.title);
    await _settleDraft(tester);
    expect(app.store.draftOnDisk, isNull);
    await _tapCancel(tester);
    expect(find.text(_s12), findsNothing);
    expect(find.byType(CardFormSheet), findsNothing);
  });

  // Retro Epic 3, A4 (người dùng, 2026-12-25).
  testWidgets('fr26_edit_same_card_after_s6_back_opens_kept_draft', (
    tester,
  ) async {
    final app = await _start(tester, draft: _editDraft);
    await _back(tester);
    expect(find.text(_s6), findsNothing);

    await _openEdit(tester);
    expect(_text(tester, 'title'), _editDraft.title);
    // Bản nháp là thay đổi chưa lưu: Hủy phải hỏi S12.
    await _tapCancel(tester);
    expect(find.text(_s12), findsOneWidget);
    await _tap(tester, 'Tiếp tục sửa');
    await _tapSave(tester);
    expect(app.store.writes.single.single.title, _editDraft.title);
    expect(app.store.writes.single.single.id, _card.id);
    expect(app.store.draftOnDisk, isNull);
  });

  testWidgets('fr26_edit_other_card_after_s6_back_ignores_kept_draft', (
    tester,
  ) async {
    final app = await _start(tester, draft: _createDraft);
    await _back(tester);
    await _openEdit(tester);
    expect(_text(tester, 'title'), _card.title);
    await _tapCancel(tester);
    expect(find.byType(CardFormSheet), findsNothing);
    expect(app.store.draftOnDisk, _createDraft);
  });
}
