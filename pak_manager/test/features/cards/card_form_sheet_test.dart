import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pak_manager/core/model/settings.dart';
import 'package:pak_manager/core/model/vault_card.dart';
import 'package:pak_manager/features/auth/login_screen.dart';
import 'package:pak_manager/features/cards/card_form_sheet.dart';
import 'package:pak_manager/features/cards/card_tile.dart';
import 'package:pak_manager/features/cards/cards_screen.dart';
import 'package:pak_manager/features/shared/inline_message.dart';
import 'package:pak_manager/features/shared/modal_presenter.dart';
import 'package:pak_manager/features/shared/pak_alert_dialog.dart';
import 'package:pak_manager/features/shared/pak_buttons.dart';
import 'package:pak_manager/features/shared/secret_field.dart';
import 'package:pak_manager/features/shared/session_gate.dart';
import 'package:pak_manager/features/shared/theme/pak_colors.dart';
import 'package:pak_manager/features/shared/theme/pak_spacing.dart';
import 'package:pak_manager/services/account_service.dart';
import 'package:pak_manager/services/vault_session.dart';

import '../../support/account_fakes.dart';
import '../../support/text_colors.dart';

const _saveFailed = 'Không lưu được card. Hãy thử lại.';

/// Vào khung 3 tab với phiên giả rồi mở S9.
Future<FakeCardStore> _openForm(
  WidgetTester tester, {
  List<VaultCard> cards = const [],
  Appearance appearance = Appearance.light,
  bool tablet = false,
}) async {
  tablet ? useTabletView(tester) : usePhoneView(tester);
  final service = FakeAccountService();
  final store = FakeCardStore();
  await pumpGateApp(tester, service: service, appearance: appearance);
  await createAndEnterShell(tester, service, fakeSession(null, store, cards));
  await tester.tap(find.byType(NewCardButton));
  await tester.pumpAndSettle();
  expect(find.byType(CardFormSheet), findsOneWidget);
  return store;
}

const _editing = VaultCard(
  id: 'cccccccc-0000-4000-8000-000000000001',
  title: 'Hộp thư',
  username: 'bob',
  password: 'Fake-Old',
  note: 'dòng 1\ndòng 2',
  createdAt: 1,
);

/// Vào khung 3 tab với card [_editing] rồi mở S10 qua ⋯ → "Sửa".
Future<FakeCardStore> _openEdit(
  WidgetTester tester, {
  Appearance appearance = Appearance.light,
  VaultCard card = _editing,
  bool tablet = false,
}) async {
  tablet ? useTabletView(tester) : usePhoneView(tester);
  final service = FakeAccountService();
  final store = FakeCardStore();
  await pumpGateApp(tester, service: service, appearance: appearance);
  await createAndEnterShell(tester, service, fakeSession(null, store, [card]));
  await _reopenEdit(tester);
  return store;
}

/// Ghi chú dài hơn nhiều lần màn hình.
final _longNote = [for (var i = 1; i <= 60; i++) 'dòng $i'].join('\n');

final _longCard = VaultCard(
  id: _editing.id,
  title: _editing.title,
  username: _editing.username,
  password: _editing.password,
  note: _longNote,
  createdAt: _editing.createdAt,
);

/// Vùng cuộn của form (không phải vùng cuộn bên trong ô chữ).
ScrollPosition _formScroll(WidgetTester tester) => tester
    .state<ScrollableState>(
      find
          .descendant(
            of: find.byType(CardFormSheet),
            matching: find.byType(Scrollable),
          )
          .first,
    )
    .position;

/// Đáy con trỏ của ô Ghi chú, theo tọa độ màn hình.
double _noteCaretBottom(WidgetTester tester) {
  final editable = tester
      .state<EditableTextState>(_input('card.field.note'))
      .renderEditable;
  final caret = editable.getLocalRectForCaret(editable.selection!.extent);
  return editable.localToGlobal(caret.bottomLeft).dy;
}

Future<void> _reopenEdit(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('card.more')));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Sửa'));
  await tester.pumpAndSettle();
  expect(find.byType(CardFormSheet), findsOneWidget);
}

String _text(WidgetTester tester, String key) =>
    tester.widget<EditableText>(_input(key)).controller.text;

Finder _input(String key) => find.descendant(
  of: find.byKey(ValueKey(key)),
  matching: find.byType(EditableText),
);

Future<void> _type(WidgetTester tester, String key, String text) async {
  await tester.enterText(_input(key), text);
  await tester.pump();
}

Future<void> _fillRequired(
  WidgetTester tester, {
  String title = 'Hộp thư',
}) async {
  await _type(tester, 'card.field.title', title);
  await _type(tester, 'card.field.username', 'alice@example.com');
  await _type(tester, 'card.field.password', 'Fake-Pass-0001');
}

PakTextButton _save(WidgetTester tester) =>
    tester.widget<PakTextButton>(find.byKey(const ValueKey('card.form.save')));

Future<void> _back(WidgetTester tester) async {
  await tester.state<SessionGateState>(find.byType(SessionGate)).didPopRoute();
  await tester.pumpAndSettle();
}

Future<void> _swipeDown(WidgetTester tester) async {
  await tester.drag(find.text('Card mới'), const Offset(0, 400));
  await tester.pumpAndSettle();
}

int _argb(Color? color) => color!.toARGB32();

void main() {
  testWidgets('fr21_ux_dr17_ux_dr19_form_has_header_and_four_labeled_fields', (
    tester,
  ) async {
    await _openForm(tester);

    // Header: Hủy trái, tiêu đề giữa, Lưu phải (đậm).
    final cancel = tester.getCenter(find.text('Hủy'));
    final title = tester.getCenter(find.text('Card mới'));
    final save = tester.getCenter(find.text('Lưu'));
    expect(cancel.dx, lessThan(title.dx));
    expect(title.dx, lessThan(save.dx));
    final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
    expect(title.dx, moreOrLessEquals(screen.width / 2));
    expect(_save(tester).emphasis, isTrue);

    // 4 nhãn phía trên ô; 3 ô bắt buộc mang placeholder, Ghi chú thì không.
    final sheet = find.byType(CardFormSheet);
    for (final (label, key) in [
      ('Tiêu đề', 'card.field.title'),
      ('Tên đăng nhập', 'card.field.username'),
      ('Mật khẩu', 'card.field.password'),
      ('Ghi chú', 'card.field.note'),
    ]) {
      final labelRect = tester.getRect(
        find.descendant(of: sheet, matching: find.text(label)),
      );
      final fieldRect = tester.getRect(
        find.descendant(
          of: find.byKey(ValueKey(key)),
          matching: find.byType(CupertinoTextField),
        ),
      );
      expect(labelRect.bottom, lessThan(fieldRect.top), reason: label);
      expect(fieldRect.height, greaterThanOrEqualTo(PakSpacing.rowHeight));
      // Ô lề 16, nhãn thụt 32.
      expect(fieldRect.left, moreOrLessEquals(PakSpacing.margin));
      expect(labelRect.left, moreOrLessEquals(32));
    }
    final placeholders = tester
        .widgetList<CupertinoTextField>(
          find.descendant(of: sheet, matching: find.byType(CupertinoTextField)),
        )
        .map((f) => f.placeholder)
        .toList();
    expect(placeholders, ['Bắt buộc', 'Bắt buộc', 'Bắt buộc', null]);
    // Mật khẩu là SecretField, Ghi chú nhiều dòng tự giãn.
    expect(
      find.descendant(of: sheet, matching: find.byType(SecretField)),
      findsOneWidget,
    );
    final note = tester.widget<CupertinoTextField>(
      find.descendant(
        of: find.byKey(const ValueKey('card.field.note')),
        matching: find.byType(CupertinoTextField),
      ),
    );
    expect(note.maxLines, isNull);
    expect(note.obscureText, isFalse);
    final before = tester.getSize(
      find.byKey(const ValueKey('card.field.note')),
    );
    await _type(tester, 'card.field.note', 'a\nb\nc\nd');
    expect(
      tester.getSize(find.byKey(const ValueKey('card.field.note'))).height,
      greaterThan(before.height),
    );
  });

  testWidgets('fr22_ux_dr45_save_enabled_only_with_three_non_blank_fields', (
    tester,
  ) async {
    await _openForm(tester);
    expect(_save(tester).onPressed, isNull);
    final saveText = tester.widget<Text>(find.text('Lưu'));
    expect(_argb(saveText.style!.color), _argb(PakColors.inkDisabled.color));

    await _type(tester, 'card.field.title', 'Hộp thư');
    await _type(tester, 'card.field.username', 'alice');
    expect(_save(tester).onPressed, isNull);
    // Chỉ khoảng trắng = trống.
    await _type(tester, 'card.field.password', '   ');
    expect(_save(tester).onPressed, isNull);
    await _type(tester, 'card.field.password', ' x ');
    expect(_save(tester).onPressed, isNotNull);
    await _type(tester, 'card.field.title', '  ');
    expect(_save(tester).onPressed, isNull);
    // Ghi chú không bắt buộc.
    await _type(tester, 'card.field.title', 'Hộp thư');
    expect(_save(tester).onPressed, isNotNull);
    expect(
      _argb(tester.widget<Text>(find.text('Lưu')).style!.color),
      _argb(PakColors.accent.color),
    );
  });

  testWidgets('fr21_duplicate_title_is_saved_with_new_id', (tester) async {
    const existing = VaultCard(
      id: 'cccccccc-0000-4000-8000-000000000001',
      title: 'Hộp thư',
      username: 'bob',
      password: 'Fake-Old',
      note: '',
      createdAt: 1,
    );
    final store = await _openForm(tester, cards: [existing]);
    await _fillRequired(tester, title: 'Hộp thư');
    await _type(tester, 'card.field.note', 'ghi chú giả');

    await tester.tap(find.byKey(const ValueKey('card.form.save')));
    await tester.pumpAndSettle();

    expect(find.byType(CardFormSheet), findsNothing);
    expect(store.writes.single, hasLength(2));
    final saved = store.writes.single.first;
    expect(saved.id, isNot(existing.id));
    expect(saved.title, 'Hộp thư');
    expect(saved.username, 'alice@example.com');
    expect(saved.password, 'Fake-Pass-0001');
    expect(saved.note, 'ghi chú giả');
    expect(find.text('Hộp thư'), findsNWidgets(2));
  });

  testWidgets('ux_dr45_clean_form_closes_on_cancel_swipe_and_back', (
    tester,
  ) async {
    final store = await _openForm(tester);

    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();
    expect(find.byType(CardFormSheet), findsNothing);
    expect(find.byType(PakAlertDialog), findsNothing);

    await tester.tap(find.byType(NewCardButton));
    await tester.pumpAndSettle();
    await _swipeDown(tester);
    expect(find.byType(CardFormSheet), findsNothing);
    expect(find.byType(PakAlertDialog), findsNothing);

    await tester.tap(find.byType(NewCardButton));
    await tester.pumpAndSettle();
    await _back(tester);
    expect(find.byType(CardFormSheet), findsNothing);
    expect(store.writes, isEmpty);
  });

  testWidgets('ux_dr45_ux_dr50_dirty_form_asks_s12_on_cancel_swipe_and_back', (
    tester,
  ) async {
    final store = await _openForm(tester);
    await _type(tester, 'card.field.note', 'chỉ ghi chú');

    // Hủy → S12 → Tiếp tục sửa: giữ form.
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();
    expect(find.text('Bỏ thay đổi?'), findsOneWidget);
    final dialog = tester.widget<PakAlertDialog>(find.byType(PakAlertDialog));
    expect(dialog.actions.first.label, 'Tiếp tục sửa');
    expect(dialog.actions.first.emphasis, isTrue);
    expect(dialog.actions.last.label, 'Bỏ thay đổi');
    expect(dialog.actions.last.emphasis, isFalse);
    await tester.tap(find.text('Tiếp tục sửa'));
    await tester.pumpAndSettle();
    expect(find.byType(CardFormSheet), findsOneWidget);
    expect(find.text('chỉ ghi chú'), findsOneWidget);

    // Vuốt xuống (kéo-đóng của route bị tắt) → S12, sheet không đóng.
    await _swipeDown(tester);
    expect(find.text('Bỏ thay đổi?'), findsOneWidget);
    expect(find.byType(CardFormSheet), findsOneWidget);
    await _back(tester);
    expect(find.byType(PakAlertDialog), findsNothing);
    expect(find.byType(CardFormSheet), findsOneWidget);

    // Vuốt trong vùng ô (vùng cuộn) cũng hỏi.
    await tester.drag(find.text('Tiêu đề'), const Offset(0, 300));
    await tester.pumpAndSettle();
    expect(find.text('Bỏ thay đổi?'), findsOneWidget);
    await tester.tap(find.text('Tiếp tục sửa'));
    await tester.pumpAndSettle();

    // Android Back → S12 → Bỏ thay đổi: đóng, không ghi gì.
    await _back(tester);
    expect(find.text('Bỏ thay đổi?'), findsOneWidget);
    await tester.tap(find.text('Bỏ thay đổi'));
    await tester.pumpAndSettle();
    expect(find.byType(CardFormSheet), findsNothing);
    expect(store.writes, isEmpty);
    expect(find.byType(CardTile), findsNothing);
  });

  testWidgets('ux_dr45_clearing_all_fields_is_clean_again', (tester) async {
    await _openForm(tester);
    await _type(tester, 'card.field.title', 'x');
    await _type(tester, 'card.field.title', '');

    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();
    expect(find.byType(PakAlertDialog), findsNothing);
    expect(find.byType(CardFormSheet), findsNothing);
  });

  for (final (name, result) in [
    ('write_failure', const CardWriteFailure()),
    ('too_large', const CardWriteTooLarge()),
  ]) {
    testWidgets('fr21_${name}_keeps_data_shows_message_and_save_retries', (
      tester,
    ) async {
      final store = await _openForm(tester);
      store.result = result;
      await _fillRequired(tester);

      await tester.tap(find.byKey(const ValueKey('card.form.save')));
      await tester.pumpAndSettle();

      expect(find.byType(CardFormSheet), findsOneWidget);
      expect(find.text(_saveFailed), findsOneWidget);
      expect(find.text('Hộp thư'), findsOneWidget);
      expect(find.text('alice@example.com'), findsOneWidget);
      expect(find.byType(CardTile), findsNothing);
      expect(_save(tester).onPressed, isNotNull);
      final message = tester.widget<Text>(find.text(_saveFailed));
      expect(_argb(message.style!.color), _argb(PakColors.inkSecondary.color));
      // Live region: trình đọc màn hình đọc thông báo ngay khi hiện.
      final semantics = tester.ensureSemantics();
      await tester.pump();
      expect(
        tester.getSemantics(find.text(_saveFailed)),
        isSemantics(isLiveRegion: true, label: _saveFailed),
      );
      semantics.dispose();

      store.result = const CardWriteSuccess();
      await tester.tap(find.byKey(const ValueKey('card.form.save')));
      await tester.pumpAndSettle();

      expect(find.byType(CardFormSheet), findsNothing);
      expect(store.writes, hasLength(2));
      // Ghi lại cùng id: không card trùng.
      expect(store.writes.first.single.id, store.writes.last.single.id);
      expect(find.byType(CardTile), findsOneWidget);
    });
  }

  testWidgets('nfr13_ux_dr21_save_failed_uses_shared_message_in_dark_ink', (
    tester,
  ) async {
    final store = await _openForm(tester, appearance: Appearance.dark);
    store.result = const CardWriteFailure();
    await _fillRequired(tester);
    await tester.tap(find.byKey(const ValueKey('card.form.save')));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(InlineMessage, _saveFailed), findsOneWidget);
    expect(
      renderedTextColor(tester, _saveFailed),
      PakColors.inkSecondary.darkColor.toARGB32(),
    );
    // Danh sách của form đã đệm lề ngoài: dòng chỉ thụt thêm cellInset.
    expect(
      tester.getRect(find.text(_saveFailed)).left,
      moreOrLessEquals(PakSpacing.margin + PakSpacing.cellInset),
    );
  });

  testWidgets('ux_dr08_ux_dr50_saving_blocks_back_swipe_and_buttons', (
    tester,
  ) async {
    final store = await _openForm(tester);
    store.hold = Completer<void>();
    await _fillRequired(tester);

    await tester.tap(find.byKey(const ValueKey('card.form.save')));
    await tester.pump();
    expect(store.writes, hasLength(1));
    expect(_save(tester).onPressed, isNull);
    expect(
      tester
          .widget<PakTextButton>(find.byKey(const ValueKey('card.form.cancel')))
          .onPressed,
      isNull,
    );

    await _back(tester);
    expect(find.byType(CardFormSheet), findsOneWidget);
    await _swipeDown(tester);
    expect(find.byType(PakAlertDialog), findsNothing);
    expect(find.byType(CardFormSheet), findsOneWidget);
    // Bấm Lưu lần nữa không ghi thêm.
    await tester.tap(find.byKey(const ValueKey('card.form.save')));
    await tester.pump();
    expect(store.writes, hasLength(1));

    store.hold!.complete();
    await tester.pumpAndSettle();
    expect(find.byType(CardFormSheet), findsNothing);
    expect(find.byType(CardTile), findsOneWidget);
  });

  testWidgets('fr64_ad14_password_and_note_paste_but_never_copy_or_cut', (
    tester,
  ) async {
    final clipboardWrites = <Object?>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        clipboardWrites.add(call.arguments);
      }
      if (call.method == 'Clipboard.hasStrings') {
        return <String, Object?>{'value': true};
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await _openForm(tester);
    await _type(tester, 'card.field.password', 'fake secret value');
    await _type(tester, 'card.field.note', 'fake note value');
    // Hiện mật khẩu: lúc này Flutter mặc định cho Copy/Cut.
    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('card.field.password')),
        matching: find.byIcon(CupertinoIcons.eye),
      ),
    );
    await tester.pump();

    for (final key in ['card.field.password', 'card.field.note']) {
      final state = tester.state<EditableTextState>(_input(key));
      await tester.tap(_input(key));
      await tester.pump();
      state.userUpdateTextEditingValue(
        state.textEditingValue.copyWith(
          selection: TextSelection(
            baseOffset: 0,
            extentOffset: state.textEditingValue.text.length,
          ),
        ),
        SelectionChangedCause.longPress,
      );
      await tester.pump();
      final types = {
        for (final item in state.contextMenuButtonItems) item.type,
      };
      expect(types, contains(ContextMenuButtonType.copy), reason: key);

      expect(state.showToolbar(), isTrue, reason: key);
      await tester.pumpAndSettle();
      final toolbar = tester.widget<CupertinoAdaptiveTextSelectionToolbar>(
        find.byType(CupertinoAdaptiveTextSelectionToolbar),
      );
      expect(
        toolbar.buttonItems!.map((item) => item.type),
        allOf(
          contains(ContextMenuButtonType.paste),
          isNot(contains(ContextMenuButtonType.copy)),
          isNot(contains(ContextMenuButtonType.cut)),
        ),
        reason: key,
      );
      state.hideToolbar();
      await tester.pumpAndSettle();

      for (final shortcut in [
        LogicalKeyboardKey.keyC,
        LogicalKeyboardKey.keyX,
      ]) {
        for (final modifier in [
          LogicalKeyboardKey.controlLeft,
          LogicalKeyboardKey.metaLeft,
        ]) {
          await tester.sendKeyDownEvent(modifier);
          await tester.sendKeyEvent(shortcut);
          await tester.sendKeyUpEvent(modifier);
          await tester.pump();
        }
      }
    }

    expect(clipboardWrites, isEmpty);
    expect(
      tester
          .state<EditableTextState>(_input('card.field.password'))
          .textEditingValue
          .text,
      'fake secret value',
    );
    expect(
      tester
          .state<EditableTextState>(_input('card.field.note'))
          .textEditingValue
          .text,
      'fake note value',
    );
  });

  testWidgets('fr49_ux_dr43_lock_removes_open_form_and_clears_fields', (
    tester,
  ) async {
    final store = await _openForm(tester);
    await _fillRequired(tester);
    final controllers = [
      for (final key in [
        'card.field.title',
        'card.field.username',
        'card.field.password',
        'card.field.note',
      ])
        tester.widget<EditableText>(_input(key)).controller,
    ];
    await _type(tester, 'card.field.note', 'ghi chú giả');
    expect(controllers.last.text, 'ghi chú giả');

    final gate = tester.state<SessionGateState>(find.byType(SessionGate));
    await gate.controller.lock();
    await tester.pumpAndSettle();

    expect(find.byType(CardFormSheet), findsNothing);
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(PakAlertDialog), findsNothing);
    expect(store.writes, isEmpty);
    expect(find.text('Hộp thư'), findsNothing);
    for (final controller in controllers) {
      expect(controller.text, isEmpty);
    }
  });

  testWidgets('ad23_ux_dr08_sheet_opens_again_after_lock_and_reentry', (
    tester,
  ) async {
    usePhoneView(tester);
    final service = FakeAccountService();
    await pumpGateApp(tester, service: service);
    await createAndEnterShell(
      tester,
      service,
      fakeSession(null, FakeCardStore()),
    );
    await tester.tap(find.byType(NewCardButton));
    await tester.pumpAndSettle();
    await _type(tester, 'card.field.title', 'x');
    expect(find.byType(CardFormSheet), findsOneWidget);

    // Khóa khi form đang mở, rồi vào phiên mới qua S3.
    final gate = tester.state<SessionGateState>(find.byType(SessionGate));
    await gate.controller.lock();
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
    await tester.enterText(find.byType(SecretField), validPassword);
    await tester.pump();
    await tester.tap(find.byType(PakPrimaryButton));
    await tester.pump();
    service.completeUnlock(UnlockSuccess(fakeSession(null, FakeCardStore())));
    await tester.pumpAndSettle();
    expect(find.byType(CardFormSheet), findsNothing);

    await tester.tap(find.byType(NewCardButton));
    await tester.pumpAndSettle();

    expect(find.byType(CardFormSheet), findsOneWidget);
    final presenter = ProviderScope.containerOf(
      tester.element(find.byType(CardsScreen)),
    ).read(modalPresenterProvider);
    expect(presenter.sheetDepth, 1);
  });

  testWidgets('ux_dr45_fr64_long_press_drag_in_note_does_not_ask_s12', (
    tester,
  ) async {
    await _openForm(tester);
    await _type(tester, 'card.field.note', 'dòng một\ndòng hai\ndòng ba');

    // Bấm giữ (chọn chữ) rồi kéo xuống ≥ 80 trong ô Ghi chú.
    final gesture = await tester.startGesture(
      tester.getTopLeft(_input('card.field.note')) + const Offset(20, 8),
    );
    await tester.pump(const Duration(milliseconds: 700));
    for (var i = 0; i < 6; i++) {
      await gesture.moveBy(const Offset(0, 20));
      await tester.pump();
    }
    await gesture.up();
    await tester.pumpAndSettle();

    expect(find.byType(PakAlertDialog), findsNothing);
    expect(find.byType(CardFormSheet), findsOneWidget);
  });

  testWidgets('ux_dr45_trackpad_pull_does_not_leave_swipe_for_next_tap', (
    tester,
  ) async {
    await _openForm(tester);
    await _type(tester, 'card.field.note', 'ghi chú');

    // Kéo xuống bằng trackpad trong vùng ô: kết thúc bằng PanZoomEnd, không
    // có PointerUp.
    final pan = await tester.startGesture(
      tester.getCenter(find.text('Tiêu đề')),
      kind: PointerDeviceKind.trackpad,
    );
    for (var i = 0; i < 10; i++) {
      await pan.moveBy(const Offset(0, 30));
      await tester.pump();
    }
    await pan.up();
    await tester.pumpAndSettle();
    if (find.byType(PakAlertDialog).evaluate().isNotEmpty) {
      await tester.tap(find.text('Tiếp tục sửa'));
      await tester.pumpAndSettle();
    }

    // Lần chạm kế tiếp không bị coi là vuốt đóng.
    await tester.tap(find.text('Card mới'));
    await tester.pumpAndSettle();
    expect(find.byType(PakAlertDialog), findsNothing);
    expect(find.byType(CardFormSheet), findsOneWidget);
  });

  testWidgets('ux_dr19_title_and_username_disable_smart_punctuation', (
    tester,
  ) async {
    await _openForm(tester);

    for (final key in ['card.field.title', 'card.field.username']) {
      final field = tester.widget<CupertinoTextField>(
        find.descendant(
          of: find.byKey(ValueKey(key)),
          matching: find.byType(CupertinoTextField),
        ),
      );
      expect(field.smartDashesType, SmartDashesType.disabled, reason: key);
      expect(field.smartQuotesType, SmartQuotesType.disabled, reason: key);
    }
  });

  testWidgets('ux_dr49_tablet_form_is_centered_and_follows_policy', (
    tester,
  ) async {
    final store = await _openForm(tester, tablet: true);
    final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
    final rect = tester.getRect(find.byType(CardFormSheet));
    expect(rect.width, lessThanOrEqualTo(PakSpacing.contentMaxTablet));
    expect(rect.center.dx, moreOrLessEquals(screen.width / 2));

    await _type(tester, 'card.field.title', 'x');
    await _swipeDown(tester);
    expect(find.text('Bỏ thay đổi?'), findsOneWidget);
    await tester.tap(find.text('Bỏ thay đổi'));
    await tester.pumpAndSettle();
    expect(find.byType(CardFormSheet), findsNothing);
    expect(store.writes, isEmpty);
  });

  // S12 tối: `modal_presenter_test.dart` › `ux_dr01_s12_resolves_dark_colors`.
  testWidgets('ux_dr01_form_resolves_dark_colors', (tester) async {
    await _openForm(tester, appearance: Appearance.dark);

    final background = tester.widget<ColoredBox>(
      find
          .descendant(
            of: find.byType(CardFormSheet),
            matching: find.byType(ColoredBox),
          )
          .first,
    );
    expect(
      _argb(background.color),
      _argb(PakColors.surfaceSheetGrouped.darkColor),
    );
    for (final key in ['card.field.title', 'card.field.note']) {
      final field = tester.widget<CupertinoTextField>(
        find.descendant(
          of: find.byKey(ValueKey(key)),
          matching: find.byType(CupertinoTextField),
        ),
      );
      expect(
        _argb(field.decoration!.color),
        _argb(PakColors.surfaceSheetCell.darkColor),
        reason: key,
      );
    }
    final label = tester.widget<Text>(
      find.descendant(
        of: find.byType(CardFormSheet),
        matching: find.text('Tiêu đề'),
      ),
    );
    expect(_argb(label.style!.color), _argb(PakColors.inkSecondary.darkColor));
    expect(
      _argb(tester.widget<Text>(find.text('Card mới')).style!.color),
      _argb(PakColors.inkPrimary.darkColor),
    );
    expect(
      _argb(tester.widget<Text>(find.text('Lưu')).style!.color),
      _argb(PakColors.inkDisabled.darkColor),
    );

    // Ô Mật khẩu dáng form cũng resolve nền tối (trạng thái bật).
    final password = tester.widget<CupertinoTextField>(
      find.descendant(
        of: find.byKey(const ValueKey('card.field.password')),
        matching: find.byType(CupertinoTextField),
      ),
    );
    expect(
      _argb(password.decoration!.color),
      _argb(PakColors.surfaceSheetCell.darkColor),
    );
  });

  group('S10', () {
    for (final appearance in [Appearance.light, Appearance.dark]) {
      testWidgets('fr24_ux_dr01_edit_form_is_prefilled_${appearance.name}', (
        tester,
      ) async {
        await _openEdit(tester, appearance: appearance);
        final dark = appearance == Appearance.dark;
        int pick(CupertinoDynamicColor c) =>
            _argb(dark ? c.darkColor : c.color);

        expect(find.text('Card mới'), findsNothing);
        expect(
          renderedTextColor(tester, 'Sửa card'),
          pick(PakColors.inkPrimary),
        );
        // Đủ ba ô bắt buộc: "Lưu" bật ngay.
        expect(renderedTextColor(tester, 'Lưu'), pick(PakColors.accent));
        expect(_text(tester, 'card.field.title'), _editing.title);
        expect(_text(tester, 'card.field.username'), _editing.username);
        expect(_text(tester, 'card.field.password'), _editing.password);
        expect(_text(tester, 'card.field.note'), _editing.note);
        // Mật khẩu điền sẵn vẫn ẩn.
        expect(
          tester
              .widget<EditableText>(_input('card.field.password'))
              .obscureText,
          isTrue,
        );
        expect(
          _argb(
            tester.widget<EditableText>(_input('card.field.title')).style.color,
          ),
          pick(PakColors.inkPrimary),
        );
      });
    }

    testWidgets('fr24_saving_unchanged_card_closes_without_write', (
      tester,
    ) async {
      final store = await _openEdit(tester);
      await tester.tap(find.byKey(const ValueKey('card.form.save')));
      await tester.pumpAndSettle();
      expect(find.byType(CardFormSheet), findsNothing);
      expect(store.writes, isEmpty);
    });

    testWidgets('fr24_ux_dr45_dirty_compares_with_initial_values', (
      tester,
    ) async {
      final store = await _openEdit(tester);
      Future<void> swipe() async {
        await tester.drag(find.text('Sửa card'), const Offset(0, 400));
        await tester.pumpAndSettle();
      }

      // Chưa đổi: Hủy, vuốt, Back đóng ngay.
      final dismissals = <Future<void> Function()>[
        () async {
          await tester.tap(find.text('Hủy'));
          await tester.pumpAndSettle();
        },
        swipe,
        () => _back(tester),
      ];
      for (final dismiss in dismissals) {
        await dismiss();
        expect(find.byType(CardFormSheet), findsNothing);
        expect(find.byType(PakAlertDialog), findsNothing);
        await _reopenEdit(tester);
      }

      // Đổi từng ô (kể cả xóa trắng) là bẩn; gõ lại như cũ là sạch.
      for (final (key, original) in [
        ('card.field.title', _editing.title),
        ('card.field.username', _editing.username),
        ('card.field.password', _editing.password),
        ('card.field.note', _editing.note),
      ]) {
        await _type(tester, key, '');
        for (final dismiss in dismissals) {
          await dismiss();
          expect(find.text('Bỏ thay đổi?'), findsOneWidget, reason: key);
          await tester.tap(find.text('Tiếp tục sửa'));
          await tester.pumpAndSettle();
        }
        await _type(tester, key, original);
      }
      await _back(tester);
      expect(find.byType(CardFormSheet), findsNothing);
      expect(find.byType(PakAlertDialog), findsNothing);
      expect(store.writes, isEmpty);
    });

    testWidgets('fr24_write_failure_keeps_data_and_save_retries_same_id', (
      tester,
    ) async {
      final store = await _openEdit(tester);
      store.result = const CardWriteFailure();
      await _type(tester, 'card.field.username', 'carol');
      await tester.tap(find.byKey(const ValueKey('card.form.save')));
      await tester.pumpAndSettle();
      expect(find.text(_saveFailed), findsOneWidget);
      expect(_text(tester, 'card.field.username'), 'carol');

      store.result = const CardWriteSuccess();
      await tester.tap(find.byKey(const ValueKey('card.form.save')));
      await tester.pumpAndSettle();
      expect(find.byType(CardFormSheet), findsNothing);
      expect(store.writes, hasLength(2));
      expect(store.writes.last.single.id, _editing.id);
      expect(store.writes.last.single.createdAt, _editing.createdAt);
      expect(store.writes.last.single.username, 'carol');
    });

    testWidgets('fr24_reverting_after_write_failure_still_writes', (
      tester,
    ) async {
      final store = await _openEdit(tester);
      store.result = const CardWriteFailure();
      await _type(tester, 'card.field.username', 'carol');
      await tester.tap(find.byKey(const ValueKey('card.form.save')));
      await tester.pumpAndSettle();

      store.result = const CardWriteSuccess();
      await _type(tester, 'card.field.username', _editing.username);
      await tester.tap(find.byKey(const ValueKey('card.form.save')));
      await tester.pumpAndSettle();
      expect(find.byType(CardFormSheet), findsNothing);
      expect(store.writes.last, [_editing]);
      expect(store.writes, hasLength(2));
    });
  });

  // Retro Epic 3, A1: hàng Mật khẩu từng bị hủy khi cuộn xa, làm trống
  // controller mà form còn dùng.
  testWidgets('fr26_ad14_scrolling_long_note_keeps_password_and_draft', (
    tester,
  ) async {
    final store = await _openEdit(tester, card: _longCard);
    final password = tester
        .widget<SecretField>(find.byKey(const ValueKey('card.field.password')))
        .controller;

    _formScroll(tester).jumpTo(_formScroll(tester).maxScrollExtent);
    await tester.pumpAndSettle();
    expect(password.text, 'Fake-Old');

    await _type(tester, 'card.field.note', '$_longNote thêm');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(store.draftOnDisk!.password, 'Fake-Old');
    expect(store.draftOnDisk!.note, '$_longNote thêm');

    await tester.tap(find.byKey(const ValueKey('card.form.save')));
    await tester.pumpAndSettle();
    expect(find.byType(CardFormSheet), findsNothing);
    expect(store.writes.single.single.password, 'Fake-Old');
    expect(store.writes.single.single.note, '$_longNote thêm');
  });

  testWidgets('fr24_save_failed_is_scrolled_into_view_with_long_note', (
    tester,
  ) async {
    final store = await _openEdit(tester, card: _longCard);
    store.result = const CardWriteFailure();
    await _type(tester, 'card.field.title', 'Hộp thư 2');
    await tester.tap(find.byKey(const ValueKey('card.form.save')));
    await tester.pumpAndSettle();

    final message = tester.getRect(find.text(_saveFailed));
    final sheet = tester.getRect(find.byType(CardFormSheet));
    expect(message.bottom, lessThanOrEqualTo(sheet.bottom));
    expect(message.top, greaterThan(sheet.top + cardFormHeaderHeight));
  });

  for (final tablet in [false, true]) {
    final name = tablet ? 'tablet' : 'phone';
    testWidgets('fr21_note_caret_stays_above_keyboard_$name', (tester) async {
      await _openEdit(tester, tablet: tablet);
      final view = tester.view;
      const keyboard = 400.0;
      view.viewInsets = FakeViewPadding(
        bottom: keyboard * view.devicePixelRatio,
      );
      addTearDown(view.reset);
      await tester.pumpAndSettle();
      await tester.showKeyboard(_input('card.field.note'));

      final keyboardTop =
          view.physicalSize.height / view.devicePixelRatio - keyboard;
      var text = '';
      for (var i = 1; i <= 40; i++) {
        text += 'dòng $i\n';
        tester.testTextInput.updateEditingValue(
          TextEditingValue(
            text: text,
            selection: TextSelection.collapsed(offset: text.length),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          _noteCaretBottom(tester),
          lessThanOrEqualTo(keyboardTop),
          reason: 'dòng $i',
        );
      }
    });
  }
}
