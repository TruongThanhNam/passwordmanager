import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/semantics.dart' show SemanticsNode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pak_manager/core/model/settings.dart';
import 'package:pak_manager/core/model/vault_card.dart';
import 'package:pak_manager/features/auth/login_screen.dart';
import 'package:pak_manager/features/cards/card_form_sheet.dart';
import 'package:pak_manager/features/cards/card_tile.dart';
import 'package:pak_manager/features/cards/cards_screen.dart';
import 'package:pak_manager/features/shared/modal_presenter.dart';
import 'package:pak_manager/features/shared/pak_alert_dialog.dart';
import 'package:pak_manager/features/shared/pak_buttons.dart';
import 'package:pak_manager/features/shared/popup_menu.dart';
import 'package:pak_manager/features/shared/session_gate.dart';
import 'package:pak_manager/features/shared/theme/pak_colors.dart';
import 'package:pak_manager/features/shared/theme/pak_radius.dart';
import 'package:pak_manager/features/shared/theme/pak_spacing.dart';
import 'package:pak_manager/services/vault_session.dart';

import '../../support/account_fakes.dart';
import '../../support/text_colors.dart';

// Story 3.5: menu ⋯ (S8), sửa (S10) và xóa (S13) card (FR-23, FR-24, FR-25).

const _deleteFailed = 'Không xóa được card. Hãy thử lại.';

VaultCard _card(int n, {String? title, String note = ''}) => VaultCard(
  id: 'cccccccc-0000-4000-8000-${n.toString().padLeft(12, '0')}',
  title: title ?? 'Thẻ $n',
  username: 'user$n@example.com',
  password: 'Fake-Pass-$n',
  note: note,
  createdAt: n * 1000,
);

/// Ba card: hiện theo thứ tự 3, 2, 1.
final _cards = [_card(1), _card(2), _card(3)];

final Finder _menu = find.byWidgetPredicate((w) => w is PakPopupMenu);
final Finder _search = find.byKey(const ValueKey('cards.search'));

Future<(FakeCardStore, VaultSession)> _enter(
  WidgetTester tester, {
  List<VaultCard>? cards,
  Appearance appearance = Appearance.light,
  void Function(WidgetTester) useView = usePhoneView,
}) async {
  useView(tester);
  final service = FakeAccountService();
  final store = FakeCardStore();
  final session = fakeSession(null, store, cards ?? _cards);
  await pumpGateApp(tester, service: service, appearance: appearance);
  await createAndEnterShell(tester, service, session);
  return (store, session);
}

Finder _tile(VaultCard card) => find.byKey(ValueKey<String>(card.id));

Finder _more(VaultCard card) => find.descendant(
  of: _tile(card),
  matching: find.byKey(const ValueKey('card.more')),
);

Finder _item(String label) =>
    find.descendant(of: _menu, matching: find.text(label));

Future<void> _openMenu(WidgetTester tester, VaultCard card) async {
  await tester.tap(_more(card));
  await tester.pumpAndSettle();
  expect(_menu, findsOneWidget);
}

Future<void> _choose(WidgetTester tester, VaultCard card, String label) async {
  await _openMenu(tester, card);
  await tester.tap(_item(label));
  await tester.pumpAndSettle();
  expect(_menu, findsNothing);
}

Finder _dialogButton(String label) => find.widgetWithText(PakTextButton, label);

Finder _input(String name) => find.descendant(
  of: find.byKey(ValueKey('card.field.$name')),
  matching: find.byType(EditableText),
);

Future<void> _type(WidgetTester tester, String name, String text) async {
  await tester.enterText(_input(name), text);
  await tester.pump();
}

Future<void> _save(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('card.form.save')));
  await tester.pumpAndSettle();
}

Future<void> _back(WidgetTester tester) async {
  await tester.state<SessionGateState>(find.byType(SessionGate)).didPopRoute();
  await tester.pumpAndSettle();
}

Future<void> _lock(WidgetTester tester) async {
  await tester
      .state<SessionGateState>(find.byType(SessionGate))
      .controller
      .lock();
  await tester.pumpAndSettle();
}

/// Số thứ tự các card đang hiện, từ trên xuống.
List<int> _shown(WidgetTester tester) => [
  for (final tile in tester.widgetList<CardTile>(find.byType(CardTile)))
    tile.card.createdAt ~/ 1000,
];

String _query(WidgetTester tester) =>
    tester.widget<CupertinoTextField>(_search).controller!.text;

Size _screen(WidgetTester tester) =>
    tester.view.physicalSize / tester.view.devicePixelRatio;

ScrollPosition _listPosition(WidgetTester tester) => tester
    .state<ScrollableState>(
      find.descendant(
        of: find.byKey(const ValueKey('cards.list')),
        matching: find.byType(Scrollable),
      ),
    )
    .position;

/// Mở menu khi phần dưới của nút ⋯ nằm sau FAB: bấm vào phần trên của nút.
Future<void> _tapTopOfMore(WidgetTester tester, VaultCard card) async {
  await tester.tapAt(
    tester.getRect(_more(card)).topCenter + const Offset(0, 4),
  );
  await tester.pumpAndSettle();
  expect(_menu, findsOneWidget);
}

int _argb(Color? color) => color!.toARGB32();

void main() {
  for (final appearance in [Appearance.light, Appearance.dark]) {
    testWidgets('fr23_ux_dr15_ux_dr01_menu_look_${appearance.name}', (
      tester,
    ) async {
      await _enter(tester, appearance: appearance);
      final dark = appearance == Appearance.dark;
      int pick(CupertinoDynamicColor c) => _argb(dark ? c.darkColor : c.color);
      final card = _cards[2];
      await _openMenu(tester, card);

      // Ngay dưới nút, mép phải trùng mép phải card.
      final menu = tester.getRect(_menu);
      expect(menu.top, moreOrLessEquals(tester.getRect(_more(card)).bottom));
      expect(menu.right, moreOrLessEquals(tester.getRect(_tile(card)).right));
      expect(menu.width, popupMenuWidth);

      // Hai hàng cao 44, "Sửa" trên "Xóa", cùng màu ink-primary.
      final rows = find.descendant(
        of: _menu,
        matching: find.byType(CupertinoButton),
      );
      expect(rows, findsNWidgets(2));
      for (final row in rows.evaluate()) {
        expect(row.size!.height, PakSpacing.rowHeight);
      }
      expect(
        tester.getCenter(_item('Sửa')).dy,
        lessThan(tester.getCenter(_item('Xóa')).dy),
      );
      expect(renderedTextColor(tester, 'Sửa'), pick(PakColors.inkPrimary));
      expect(renderedTextColor(tester, 'Xóa'), pick(PakColors.inkPrimary));

      // Phẳng: nền raised, viền 1px, bo 10, không bóng, không scrim.
      final decoration =
          tester
                  .widget<Container>(
                    find
                        .descendant(of: _menu, matching: find.byType(Container))
                        .first,
                  )
                  .decoration!
              as BoxDecoration;
      expect(_argb(decoration.color), pick(PakColors.surfaceRaised));
      expect(decoration.borderRadius, BorderRadius.circular(PakRadius.md));
      expect(decoration.boxShadow, isNull);
      final border = decoration.border! as Border;
      expect(border.top.width, 1);
      expect(_argb(border.top.color), pick(PakColors.border));
      // Một hairline giữa hai hàng.
      final hairline = find.descendant(
        of: _menu,
        matching: find.byWidgetPredicate(
          (w) => w is ColoredBox && _argb(w.color) == pick(PakColors.separator),
        ),
      );
      expect(hairline, findsOneWidget);
      expect(
        tester.getSize(hairline).height,
        moreOrLessEquals(1 / tester.view.devicePixelRatio),
      );
      final route = ModalRoute.of(tester.element(_item('Sửa')))!;
      expect(route.barrierColor, isNull);
    });
  }

  // Vùng an toàn dưới 34: menu chỉ vừa phía dưới nếu bỏ qua vùng này.
  for (final (name, inset) in [('', 0.0), ('_in_safe_area', 34.0)]) {
    testWidgets('ux_dr15_menu_opens_above_button_without_room_below$name', (
      tester,
    ) async {
      await _enter(tester, cards: [for (var i = 1; i <= 8; i++) _card(i)]);
      final safeArea = FakeViewPadding(
        bottom: inset * tester.view.devicePixelRatio,
      );
      tester.view
        ..padding = safeArea
        ..viewPadding = safeArea;
      await tester.pumpAndSettle();
      // Cuộn để nút ⋯ của một card nằm sát đáy danh sách.
      final wanted =
          tester.getRect(find.byKey(const ValueKey('cards.list'))).bottom - 45;
      final position = _listPosition(tester)..jumpTo(200);
      await tester.pumpAndSettle();
      final target = tester.widget<CardTile>(find.byType(CardTile).last).card;
      position.jumpTo(200 + tester.getRect(_more(target)).bottom - wanted);
      await tester.pumpAndSettle();
      final button = tester.getRect(_more(target));
      expect(button.bottom, moreOrLessEquals(wanted), reason: 'tiền đề');

      await _tapTopOfMore(tester, target);

      final menu = tester.getRect(_menu);
      if (inset > 0) {
        expect(
          button.bottom + menu.height,
          lessThan(_screen(tester).height - popupMenuScreenInset),
          reason: 'tiền đề: vừa phía dưới nếu bỏ qua vùng an toàn',
        );
      }
      expect(menu.bottom, moreOrLessEquals(button.top));
      expect(menu.right, moreOrLessEquals(button.right));
    });
  }

  testWidgets('ux_dr15_menu_stays_on_screen_without_room_either_side', (
    tester,
  ) async {
    await _enter(tester, cards: [for (var i = 1; i <= 8; i++) _card(i)]);
    tester.view.physicalSize = const Size(390, 230) * 3;
    await tester.pumpAndSettle();
    _listPosition(tester).jumpTo(14);
    await tester.pumpAndSettle();
    final button = tester.getRect(_more(_card(8)));

    await _tapTopOfMore(tester, _card(8));

    final menu = tester.getRect(_menu);
    final bottom = _screen(tester).height - popupMenuScreenInset;
    expect(
      button.top - menu.height,
      lessThan(popupMenuScreenInset),
      reason: 'tiền đề: không vừa phía trên',
    );
    expect(
      button.bottom + menu.height,
      greaterThan(bottom),
      reason: 'tiền đề: không vừa phía dưới',
    );
    expect(menu.top, moreOrLessEquals(popupMenuScreenInset));
    expect(menu.bottom, lessThanOrEqualTo(bottom));
  });

  testWidgets('ux_dr15_ux_dr49_menu_aligns_with_card_on_tablet', (
    tester,
  ) async {
    await _enter(tester, useView: useTabletView);
    await _openMenu(tester, _cards[2]);
    final menu = tester.getRect(_menu);
    expect(
      menu.right,
      moreOrLessEquals(tester.getRect(_tile(_cards[2])).right),
    );
    expect(menu.top, moreOrLessEquals(tester.getRect(_more(_cards[2])).bottom));
  });

  testWidgets('ux_dr15_outside_tap_only_closes_menu', (tester) async {
    final (store, _) = await _enter(tester);

    // Bấm vào nút mắt và FAB bên dưới: chỉ đóng menu.
    for (final below in [
      find.descendant(
        of: _tile(_cards[0]),
        matching: find.byKey(const ValueKey('card.reveal')),
      ),
      find.byType(NewCardButton),
    ]) {
      await _openMenu(tester, _cards[2]);
      await tester.tap(below, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(_menu, findsNothing);
      expect(find.byType(CardFormSheet), findsNothing);
      expect(find.byIcon(CupertinoIcons.eye_slash), findsNothing);
    }
    expect(store.writes, isEmpty);
    expect(_shown(tester), [3, 2, 1]);
  });

  testWidgets('ux_dr15_ux_dr50_back_only_closes_menu', (tester) async {
    await _enter(tester);
    await _openMenu(tester, _cards[2]);
    await _back(tester);
    expect(_menu, findsNothing);
    expect(find.byType(CardTile), findsNWidgets(3));
    // Mở lại được: cờ chặn đã nhả.
    await _openMenu(tester, _cards[1]);
  });

  testWidgets('fr19_ux_dr15_menu_closes_keyboard_and_follows_button', (
    tester,
  ) async {
    await _enter(tester, cards: [for (var i = 1; i <= 8; i++) _card(i)]);
    await tester.showKeyboard(_search);
    tester.view.viewInsets = const FakeViewPadding(bottom: 300 * 3);
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isTrue);
    // Cuối danh sách: bàn phím đóng thì danh sách giãn ra và card dịch xuống.
    final position = _listPosition(tester);
    position.jumpTo(position.maxScrollExtent);
    await tester.pumpAndSettle();
    final before = tester.getRect(_more(_card(1)));

    await tester.tap(_more(_card(1)));
    await tester.pump();
    expect(tester.testTextInput.isVisible, isFalse);
    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.pumpAndSettle();

    final button = tester.getRect(_more(_card(1)));
    expect(button.top, greaterThan(before.top), reason: 'tiền đề');
    final menu = tester.getRect(_menu);
    expect(menu.right, moreOrLessEquals(button.right));
    expect(menu.top, moreOrLessEquals(button.bottom));

    await _back(tester);
    expect(tester.testTextInput.isVisible, isFalse);
  });

  testWidgets('ux_dr15_menu_stays_below_button_while_keyboard_closes', (
    tester,
  ) async {
    await _enter(tester, cards: [for (var i = 1; i <= 8; i++) _card(i)]);
    await tester.showKeyboard(_search);
    const keyboard = 300.0;
    tester.view.viewInsets = FakeViewPadding(
      bottom: keyboard * tester.view.devicePixelRatio,
    );
    await tester.pumpAndSettle();
    // Nút nằm sát trên bàn phím: chỗ còn lại phía trên bàn phím không đủ menu.
    final card = _card(6);
    final keyboardTop = _screen(tester).height - keyboard;
    final before = tester.getRect(_more(card));
    expect(
      keyboardTop - before.bottom,
      inInclusiveRange(0, 2 * PakSpacing.rowHeight),
      reason: 'tiền đề',
    );

    await _tapTopOfMore(tester, card);
    expect(tester.getRect(_menu).top, moreOrLessEquals(before.bottom));

    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.pumpAndSettle();
    expect(
      tester.getRect(_menu).top,
      moreOrLessEquals(tester.getRect(_more(card)).bottom),
    );
  });

  testWidgets('fr23_nfr13_more_and_items_are_operable_by_screen_reader', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _enter(tester, cards: [_card(1)]);
    void activate(FinderBase<SemanticsNode> node) => tester.semantics.tap(node);

    final more = find.semantics.byLabel('Thao tác khác');
    expect(
      more.evaluate().single,
      isSemantics(isButton: true, hasTapAction: true, label: 'Thao tác khác'),
    );
    activate(more);
    await tester.pumpAndSettle();
    expect(_menu, findsOneWidget);
    // Tên menu được đọc khi mở.
    expect(
      find.semantics.byLabel('Thao tác khác').evaluate().single,
      isSemantics(scopesRoute: true, namesRoute: true, label: 'Thao tác khác'),
    );
    for (final label in ['Sửa', 'Xóa']) {
      expect(
        find.semantics.byLabel(label).evaluate().single,
        isSemantics(isButton: true, hasTapAction: true, label: label),
      );
    }
    activate(find.semantics.byLabel('Sửa'));
    await tester.pumpAndSettle();
    expect(find.byType(CardFormSheet), findsOneWidget);
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();

    activate(find.semantics.byLabel('Thao tác khác'));
    await tester.pumpAndSettle();
    activate(find.semantics.byLabel('Xóa'));
    await tester.pumpAndSettle();
    expect(find.text('Xóa card "Thẻ 1"?'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('fr23_double_tap_opens_one_modal_and_pops_once', (tester) async {
    await _enter(tester);
    // Hai lần bấm trong cùng khung hình: ⋯ rồi FAB.
    await tester.tap(_more(_cards[2]));
    await tester.tap(find.byType(NewCardButton), warnIfMissed: false);
    await tester.tap(_more(_cards[1]), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.byType(CardFormSheet), findsNothing);
    expect(_menu, findsOneWidget);

    // Bấm đúp một mục: menu đóng một lần, đúng một sheet, S7 còn nguyên.
    await tester.tap(_item('Sửa'));
    await tester.tap(_item('Sửa'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.byType(CardFormSheet), findsOneWidget);
    final presenter = ProviderScope.containerOf(
      tester.element(find.byType(CardsScreen)),
    ).read(modalPresenterProvider);
    expect(presenter.sheetDepth, 1);
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();
    expect(find.byType(CardTile), findsNWidgets(3));
  });

  group('S10', () {
    testWidgets('fr24_fr18_edit_saves_once_and_keeps_position', (tester) async {
      final (store, _) = await _enter(tester);
      store.now = 99999;
      await _choose(tester, _cards[1], 'Sửa');
      expect(find.text('Sửa card'), findsOneWidget);
      await _type(tester, 'title', 'Tên mới');
      await _save(tester);

      expect(find.byType(CardFormSheet), findsNothing);
      expect(store.writes, hasLength(1));
      final saved = store.writes.single[1];
      expect(saved.id, _cards[1].id);
      expect(saved.createdAt, _cards[1].createdAt);
      expect(saved.title, 'Tên mới');
      expect(saved.username, _cards[1].username);
      expect(saved.password, _cards[1].password);
      expect(_shown(tester), [3, 2, 1]);
      expect(find.text('Tên mới'), findsOneWidget);
      expect(find.text('Thẻ 2'), findsNothing);
    });

    testWidgets('fr24_ux_dr46_non_matching_edit_clears_query', (tester) async {
      await _enter(tester);
      await tester.enterText(_search, 'thẻ 2');
      await tester.pump();
      expect(_shown(tester), [2]);

      // Vẫn khớp: giữ từ khóa.
      await _choose(tester, _cards[1], 'Sửa');
      await _type(tester, 'title', 'The 2 moi');
      await _save(tester);
      expect(_query(tester), 'thẻ 2');
      expect(_shown(tester), [2]);

      // Lưu không đổi gì, hoặc Hủy: giữ từ khóa.
      await _choose(tester, _cards[1], 'Sửa');
      await _save(tester);
      expect(_query(tester), 'thẻ 2');
      await _choose(tester, _cards[1], 'Sửa');
      await tester.tap(find.text('Hủy'));
      await tester.pumpAndSettle();
      expect(find.byType(CardFormSheet), findsNothing);
      expect(_query(tester), 'thẻ 2');

      // Hết khớp: xóa từ khóa, hiện cả danh sách.
      await _choose(tester, _cards[1], 'Sửa');
      await _type(tester, 'title', 'Khác hẳn');
      await _save(tester);
      expect(_query(tester), isEmpty);
      expect(_shown(tester), [3, 2, 1]);
      expect(find.text('Khác hẳn'), findsOneWidget);
      expect(tester.testTextInput.isVisible, isFalse);
    });
  });

  group('S13', () {
    for (final appearance in [Appearance.light, Appearance.dark]) {
      testWidgets('fr25_ux_dr13_ux_dr01_dialog_look_${appearance.name}', (
        tester,
      ) async {
        await _enter(tester, appearance: appearance);
        final dark = appearance == Appearance.dark;
        int pick(CupertinoDynamicColor c) =>
            _argb(dark ? c.darkColor : c.color);
        await _choose(tester, _cards[2], 'Xóa');

        final dialog = tester.widget<PakAlertDialog>(
          find.byType(PakAlertDialog),
        );
        expect(dialog.title, 'Xóa card "Thẻ 3"?');
        expect(dialog.body, 'Không thể hoàn tác.');
        expect(dialog.actions.map((a) => (a.label, a.emphasis)), [
          ('Hủy', true),
          ('Xóa', false),
        ]);
        expect(
          tester.getCenter(find.text('Hủy')).dx,
          lessThan(tester.getCenter(find.text('Xóa')).dx),
        );
        expect(
          renderedTextColor(tester, dialog.title),
          pick(PakColors.inkPrimary),
        );
        expect(
          renderedTextColor(tester, dialog.body!),
          pick(PakColors.inkPrimary),
        );
        expect(renderedTextColor(tester, 'Hủy'), pick(PakColors.accent));
        expect(renderedTextColor(tester, 'Xóa'), pick(PakColors.accent));
      });
    }

    testWidgets('fr25_long_title_is_cut_and_dialog_fits', (tester) async {
      final long = _card(1, title: 'Tiêu đề\nrất dài ' * 100);
      await _enter(tester, cards: [long]);
      await _choose(tester, long, 'Xóa');

      expect(tester.takeException(), isNull);
      final title = tester
          .widget<PakAlertDialog>(find.byType(PakAlertDialog))
          .title;
      expect(title, startsWith('Xóa card "Tiêu đề rất dài Tiêu đề'));
      expect(title, endsWith('…"?'));
      expect(
        tester.getRect(find.text(title)).height,
        lessThan(_screen(tester).height / 3),
      );
      expect(_dialogButton('Xóa').hitTestable(), findsOneWidget);
    });

    test('fr25_title_cut_counts_whole_characters', () {
      expect(cardTitleForDialog('  a \n b  '), 'a b');
      final exact = '👩‍👩‍👧' * cardDeleteTitleMaxChars;
      expect(cardTitleForDialog(exact), exact);
      final cut = cardTitleForDialog('$exact!');
      expect(cut.characters.length, cardDeleteTitleMaxChars);
      expect(cut, '${'👩‍👩‍👧' * (cardDeleteTitleMaxChars - 1)}…');
    });

    testWidgets('fr25_confirm_writes_once_and_forgets_card_state', (
      tester,
    ) async {
      final (store, session) = await _enter(tester);
      final card = _cards[2];
      await tester.tap(
        find.descendant(
          of: _tile(card),
          matching: find.byKey(const ValueKey('card.reveal')),
        ),
      );
      await tester.pump();
      expect(find.byIcon(CupertinoIcons.eye_slash), findsOneWidget);

      await _choose(tester, card, 'Xóa');
      await tester.tap(_dialogButton('Xóa'));
      await tester.pumpAndSettle();

      expect(find.byType(PakAlertDialog), findsNothing);
      expect(store.writes, hasLength(1));
      expect(store.writes.single, [_cards[1], _cards[0]]);
      expect(_shown(tester), [2, 1]);

      // Card cùng id quay lại thì mật khẩu ở trạng thái ẩn.
      unawaited(
        session.upsertCard(
          id: card.id,
          title: card.title,
          username: card.username,
          password: card.password,
          note: card.note,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(CardTile), findsNWidgets(3));
      expect(find.byIcon(CupertinoIcons.eye_slash), findsNothing);
    });

    testWidgets('fr17_fr25_delete_forgets_expanded_note', (tester) async {
      final note = List.filled(12, 'dòng ghi chú').join('\n');
      final card = _card(3, note: note);
      final (_, session) = await _enter(
        tester,
        cards: [_cards[0], _cards[1], card],
      );
      bool expanded() => tester.widget<CardTile>(_tile(card)).noteExpanded;
      tester.widget<CardTile>(_tile(card)).onToggleNote();
      await tester.pump();
      expect(expanded(), isTrue, reason: 'tiền đề');

      await _choose(tester, card, 'Xóa');
      await tester.tap(_dialogButton('Xóa'));
      await tester.pumpAndSettle();
      expect(_tile(card), findsNothing);

      // Card cùng id quay lại thì Ghi chú ở trạng thái thu gọn.
      unawaited(
        session.upsertCard(
          id: card.id,
          title: card.title,
          username: card.username,
          password: card.password,
          note: card.note,
        ),
      );
      await tester.pumpAndSettle();
      expect(expanded(), isFalse);
    });

    testWidgets('fr25_ux_dr50_back_closes_delete_failed_alert', (tester) async {
      final (store, _) = await _enter(tester);
      store.result = const CardWriteFailure();
      await _choose(tester, _cards[2], 'Xóa');
      await tester.tap(_dialogButton('Xóa'));
      await tester.pumpAndSettle();
      expect(find.text(_deleteFailed), findsOneWidget);

      await _back(tester);
      expect(find.byType(PakAlertDialog), findsNothing);
      expect(_shown(tester), [3, 2, 1]);
      // Luồng ⋯ đã kết thúc: menu mở lại được.
      await _openMenu(tester, _cards[2]);
    });

    testWidgets('fr25_ux_dr08_cancel_and_back_write_nothing', (tester) async {
      final (store, _) = await _enter(tester);
      await _choose(tester, _cards[2], 'Xóa');
      await tester.tap(_dialogButton('Hủy'));
      await tester.pumpAndSettle();
      expect(find.byType(PakAlertDialog), findsNothing);

      await _choose(tester, _cards[2], 'Xóa');
      await _back(tester);
      expect(find.byType(PakAlertDialog), findsNothing);
      expect(store.writes, isEmpty);
      expect(_shown(tester), [3, 2, 1]);
    });

    for (final (name, result) in [
      ('failure', const CardWriteFailure()),
      ('too_large', const CardWriteTooLarge()),
    ]) {
      testWidgets('fr25_write_${name}_keeps_card_and_shows_alert', (
        tester,
      ) async {
        final (store, _) = await _enter(tester, appearance: Appearance.dark);
        store.result = result;
        await _choose(tester, _cards[2], 'Xóa');
        await tester.tap(_dialogButton('Xóa'));
        await tester.pumpAndSettle();

        final dialog = tester.widget<PakAlertDialog>(
          find.byType(PakAlertDialog),
        );
        expect(dialog.title, _deleteFailed);
        expect(dialog.body, isNull);
        expect(dialog.actions.single.label, 'OK');
        expect(
          renderedTextColor(tester, _deleteFailed),
          _argb(PakColors.inkPrimary.darkColor),
        );
        expect(
          renderedTextColor(tester, 'OK'),
          _argb(PakColors.accent.darkColor),
        );
        expect(_shown(tester), [3, 2, 1]);

        // Thử lại được sau khi đóng alert.
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
        expect(find.byType(PakAlertDialog), findsNothing);
        store.result = const CardWriteSuccess();
        await _choose(tester, _cards[2], 'Xóa');
        await tester.tap(_dialogButton('Xóa'));
        await tester.pumpAndSettle();
        expect(_shown(tester), [2, 1]);
      });
    }

    testWidgets('fr25_ux_dr46_deleting_matches_keeps_query', (tester) async {
      await _enter(
        tester,
        cards: [
          ..._cards,
          _card(4, title: 'Khác'),
        ],
      );
      await tester.enterText(_search, 'thẻ');
      await tester.pump();
      expect(_shown(tester), [3, 2, 1]);

      // Còn card khớp: giữ từ khóa và các card đó.
      await _choose(tester, _cards[1], 'Xóa');
      await tester.tap(_dialogButton('Xóa'));
      await tester.pumpAndSettle();
      expect(_query(tester), 'thẻ');
      expect(_shown(tester), [3, 1]);

      // Xóa card khớp cuối cùng: `empty.search`, vẫn giữ từ khóa.
      await tester.enterText(_search, 'thẻ 1');
      await tester.pump();
      expect(_shown(tester), [1]);
      await _choose(tester, _cards[0], 'Xóa');
      await tester.tap(_dialogButton('Xóa'));
      await tester.pumpAndSettle();
      expect(_query(tester), 'thẻ 1');
      expect(_shown(tester), isEmpty);
      expect(find.text('Không có card nào khớp "thẻ 1".'), findsOneWidget);
    });

    testWidgets('fr25_fr20_deleting_only_card_shows_empty_cards', (
      tester,
    ) async {
      await _enter(tester, cards: [_card(1)]);
      await _choose(tester, _card(1), 'Xóa');
      await tester.tap(_dialogButton('Xóa'));
      await tester.pumpAndSettle();
      expect(find.byType(CardTile), findsNothing);
      expect(
        find.text(
          'Chưa có card nào. Bấm + để lưu thông tin đăng nhập đầu tiên.',
        ),
        findsOneWidget,
      );
    });

    for (final (name, result) in [
      ('success', const CardWriteSuccess()),
      ('failure', const CardWriteFailure()),
    ]) {
      testWidgets('fr16_ad09_lock_during_delete_write_$name', (tester) async {
        final (store, _) = await _enter(tester);
        store
          ..hold = Completer<void>()
          ..result = result;
        await _choose(tester, _cards[2], 'Xóa');
        await tester.tap(_dialogButton('Xóa'));
        await tester.pumpAndSettle();
        expect(store.writes, hasLength(1));

        final locking = tester
            .state<SessionGateState>(find.byType(SessionGate))
            .controller
            .lock();
        await tester.pump();
        store.hold!.complete();
        await tester.pumpAndSettle();
        await locking;

        expect(find.byType(LoginScreen), findsOneWidget);
        expect(find.byType(PakAlertDialog), findsNothing);
        expect(find.text(_deleteFailed), findsNothing);
        expect(store.writes, hasLength(1));
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('fr25_taps_while_deleting_are_ignored', (tester) async {
      final (store, _) = await _enter(tester);
      store.hold = Completer<void>();
      await _choose(tester, _cards[2], 'Xóa');
      await tester.tap(_dialogButton('Xóa'));
      await tester.pumpAndSettle();
      expect(store.writes, hasLength(1));

      await tester.tap(_more(_cards[1]));
      await tester.pumpAndSettle();
      expect(_menu, findsNothing);
      await tester.tap(find.byType(NewCardButton));
      await tester.pumpAndSettle();
      expect(find.byType(CardFormSheet), findsNothing);

      store.hold!.complete();
      await tester.pumpAndSettle();
      expect(_shown(tester), [2, 1]);
      await _openMenu(tester, _cards[1]);
    });
  });

  for (final (name, action) in [('s8', null), ('s10', 'Sửa'), ('s13', 'Xóa')]) {
    testWidgets('fr49_ad23_lock_removes_${name}_without_write', (tester) async {
      final (store, _) = await _enter(tester);
      if (action == null) {
        await _openMenu(tester, _cards[2]);
      } else {
        await _choose(tester, _cards[2], action);
        expect(find.textContaining('card'), findsWidgets);
      }

      await _lock(tester);

      expect(find.byType(LoginScreen), findsOneWidget);
      expect(_menu, findsNothing);
      expect(find.byType(CardFormSheet), findsNothing);
      expect(find.byType(PakAlertDialog), findsNothing);
      expect(find.textContaining('Thẻ'), findsNothing);
      expect(store.writes, isEmpty);
      expect(tester.takeException(), isNull);
    });
  }
}
