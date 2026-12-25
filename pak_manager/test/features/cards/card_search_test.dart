import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:pak_manager/core/model/settings.dart';
import 'package:pak_manager/core/model/vault_card.dart';
import 'package:pak_manager/features/auth/login_screen.dart';
import 'package:pak_manager/features/cards/card_form_sheet.dart';
import 'package:pak_manager/features/cards/card_search_bar.dart';
import 'package:pak_manager/features/cards/card_tile.dart';
import 'package:pak_manager/features/cards/cards_screen.dart';
import 'package:pak_manager/features/shared/pak_buttons.dart';
import 'package:pak_manager/features/shared/secret_field.dart';
import 'package:pak_manager/features/shared/session_gate.dart';
import 'package:pak_manager/features/shared/theme/pak_colors.dart';
import 'package:pak_manager/features/shared/theme/pak_radius.dart';
import 'package:pak_manager/features/shared/theme/pak_spacing.dart';
import 'package:pak_manager/services/account_service.dart';

import '../../support/account_fakes.dart';
import '../../support/text_colors.dart';

// Story 3.4: tìm card theo tiêu đề trên S7 (FR-19, NFR-5, UX-DR27, UX-DR46).

const _placeholder = 'Tìm theo tiêu đề';
const _emptyCards =
    'Chưa có card nào. Bấm + để lưu thông tin đăng nhập đầu tiên.';

VaultCard _card(int n, String title, {String? username, String note = ''}) =>
    VaultCard(
      id: 'cccccccc-0000-4000-8000-${n.toString().padLeft(12, '0')}',
      title: title,
      username: username ?? 'user$n@example.com',
      password: 'Fake-Pass-$n',
      note: note,
      createdAt: n * 1000,
    );

final _cards = [
  _card(1, 'Ngân hàng'),
  _card(2, 'Facebook'),
  _card(3, 'Tài khoản Gmail'),
  _card(4, 'Facebook', username: 'zalo@example.com', note: 'zalo'),
];

final Finder _field = find.byKey(const ValueKey('cards.search'));
final Finder _clear = find.byKey(const ValueKey('cards.search.clear'));

Future<FakeAccountService> _enter(
  WidgetTester tester, {
  List<VaultCard>? cards,
  Appearance appearance = Appearance.light,
  void Function(WidgetTester) useView = usePhoneView,
}) async {
  useView(tester);
  final service = FakeAccountService();
  await pumpGateApp(tester, service: service, appearance: appearance);
  await createAndEnterShell(
    tester,
    service,
    fakeSession(null, FakeCardStore(), cards ?? _cards),
  );
  return service;
}

Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(_field, text);
  await tester.pump();
}

/// Tạo card mới [title] qua FAB rồi Lưu.
Future<void> _createCard(WidgetTester tester, String title) async {
  await tester.tap(find.byType(NewCardButton));
  await tester.pumpAndSettle();
  for (final (field, value) in [
    ('title', title),
    ('username', 'moi@example.com'),
    ('password', 'Fake-Pass-New'),
  ]) {
    await tester.enterText(
      find.descendant(
        of: find.byKey(ValueKey('card.field.$field')),
        matching: find.byType(EditableText),
      ),
      value,
    );
  }
  await tester.pump();
  await tester.tap(find.byKey(const ValueKey('card.form.save')));
  await tester.pumpAndSettle();
}

/// Số thứ tự các card đang hiện, từ trên xuống.
List<int> _shown(WidgetTester tester) => [
  for (final tile in tester.widgetList<CardTile>(find.byType(CardTile)))
    tile.card.createdAt ~/ 1000,
];

String _query(WidgetTester tester) =>
    tester.widget<CupertinoTextField>(_field).controller!.text;

Finder _tab(String label) => find.descendant(
  of: find.byType(CupertinoTabBar),
  matching: find.text(label),
);

int _argb(Color? color) => color!.toARGB32();

void main() {
  for (final appearance in [Appearance.light, Appearance.dark]) {
    testWidgets('ux_dr27_ux_dr01_search_bar_look_${appearance.name}', (
      tester,
    ) async {
      await _enter(tester, appearance: appearance);
      final dark = appearance == Appearance.dark;
      int pick(CupertinoDynamicColor c) => _argb(dark ? c.darkColor : c.color);

      // Dải nối liền nav-bar, cùng nền surface-base, đệm dưới 8.
      final nav = find.byType(CupertinoNavigationBar);
      final band = tester.getRect(find.byType(CardSearchBar));
      final field = tester.getRect(_field);
      expect(band.top, tester.getRect(nav).bottom);
      expect(band.left, 0);
      expect(field.top, band.top);
      expect(field.height, cardSearchHeight);
      expect(band.bottom - field.bottom, PakSpacing.s2);
      expect(field.left, PakSpacing.margin);
      expect(band.right - field.right, PakSpacing.margin);
      final navColor = tester.widget<CupertinoNavigationBar>(nav);
      expect(_argb(navColor.backgroundColor), pick(PakColors.surfaceBase));
      final bandBox = tester.widget<ColoredBox>(
        find
            .descendant(
              of: find.byType(CardSearchBar),
              matching: find.byType(ColoredBox),
            )
            .first,
      );
      expect(_argb(bandBox.color), pick(PakColors.surfaceBase));

      final decoration = tester.widget<CupertinoTextField>(_field).decoration!;
      expect(_argb(decoration.color), pick(PakColors.fillSearch));
      expect(decoration.borderRadius, BorderRadius.circular(PakRadius.md));
      expect(
        renderedTextColor(tester, _placeholder),
        pick(PakColors.inkSecondary),
      );
      final glyph = tester.widget<Icon>(
        find.descendant(of: _field, matching: find.byType(Icon)),
      );
      expect(glyph.icon, CupertinoIcons.search);
      expect(glyph.size, cardSearchGlyph);
      expect(_argb(glyph.color), pick(PakColors.inkSecondary));

      // Chữ đã gõ, nút x và empty.search.
      await _type(tester, 'zalo');
      final typed = tester.widget<EditableText>(find.byType(EditableText));
      expect(_argb(typed.style.color), pick(PakColors.inkPrimary));
      expect(_argb(typed.cursorColor), pick(PakColors.accent));
      final clear = tester.widget<Icon>(
        find.descendant(of: _clear, matching: find.byType(Icon)),
      );
      expect(_argb(clear.color), pick(PakColors.inkSecondary));
      expect(
        renderedTextColor(tester, 'Không có card nào khớp "zalo".'),
        pick(PakColors.inkSecondary),
      );
    });
  }

  testWidgets('ux_dr07_ux_dr27_search_field_aligns_with_cards_on_tablet', (
    tester,
  ) async {
    await _enter(tester, useView: useTabletView);
    final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
    final band = tester.getRect(find.byType(CardSearchBar));
    expect(band.left, 0);
    expect(band.right, screen.width);
    final field = tester.getRect(_field);
    final card = tester.getRect(find.byType(CardTile).first);
    expect(field.left, card.left);
    expect(field.right, card.right);
    expect(field.width, lessThan(screen.width - 2 * PakSpacing.margin));
  });

  testWidgets('fr19_filters_on_every_change_and_keeps_order', (tester) async {
    await _enter(tester);
    expect(_shown(tester), [4, 3, 2, 1]);

    await _type(tester, 'a');
    expect(_shown(tester), [4, 3, 2, 1]);
    // Hai card trùng tiêu đề đều hiện, theo thứ tự FR-18.
    await _type(tester, 'FACE');
    expect(_shown(tester), [4, 2]);
    await _type(tester, 'ngan hang');
    expect(_shown(tester), [1]);
    await _type(tester, 'gmail ');
    expect(_shown(tester), [3]);
    await _type(tester, '');
    expect(_shown(tester), [4, 3, 2, 1]);
  });

  testWidgets('fr19_ux_dr46_no_match_shows_empty_search_and_clear_restores', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _enter(tester);
    expect(_clear, findsNothing);

    // "zalo" chỉ có ở tên đăng nhập và Ghi chú của card 4: không khớp.
    await _type(tester, 'zalo');
    expect(_shown(tester), isEmpty);
    expect(find.text('Không có card nào khớp "zalo".'), findsOneWidget);
    expect(find.text(_emptyCards), findsNothing);
    expect(find.byType(NewCardButton), findsOneWidget);
    expect(_query(tester), 'zalo');
    expect(
      tester.getSemantics(_clear),
      isSemantics(label: 'Xóa từ khóa', isButton: true, hasTapAction: true),
    );

    await tester.tap(_clear);
    await tester.pump();
    expect(_query(tester), '');
    // Vẫn gõ tiếp được ngay.
    expect(tester.testTextInput.isVisible, isTrue);
    expect(_clear, findsNothing);
    expect(_shown(tester), [4, 3, 2, 1]);

    // Trình đọc màn hình đi lối riêng (Semantics.onTap), không qua nút.
    await _type(tester, 'zalo');
    expect(_shown(tester), isEmpty);
    tester.semantics.tap(find.semantics.byLabel('Xóa từ khóa'));
    await tester.pump();
    expect(_query(tester), '');
    expect(_shown(tester), [4, 3, 2, 1]);
    handle.dispose();
  });

  testWidgets('fr20_ux_dr46_empty_vault_keeps_search_bar_and_empty_cards', (
    tester,
  ) async {
    await _enter(tester, cards: []);
    expect(find.text(_placeholder), findsOneWidget);
    await _type(tester, 'zalo');
    expect(find.text(_emptyCards), findsOneWidget);
    expect(find.byType(NewCardButton), findsOneWidget);
  });

  testWidgets('fr19_new_query_shows_results_from_the_top', (tester) async {
    await _enter(
      tester,
      cards: [for (var n = 1; n <= 20; n++) _card(n, 'Thẻ $n')],
    );
    final list = find.byKey(const ValueKey('cards.list'));
    await tester.drag(list, const Offset(0, -900));
    await tester.pumpAndSettle();
    expect(_shown(tester), isNot(contains(20)));

    await _type(tester, 'the');
    expect(_shown(tester).first, 20);
    expect(
      tester.getRect(find.byType(CardTile).first).top,
      moreOrLessEquals(
        tester.getRect(find.byType(CardSearchBar)).bottom + cardsListTop,
      ),
    );
  });

  testWidgets('ux_dr27_ux_dr46_long_query_and_fab_fit_above_the_keyboard', (
    tester,
  ) async {
    await _enter(tester);
    const keyboard = 300.0;
    tester.view.viewInsets = FakeViewPadding(
      bottom: keyboard * tester.view.devicePixelRatio,
    );
    addTearDown(tester.view.resetViewInsets);
    await _type(tester, 'zalo ' * 200);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
    final top = screen.height - keyboard;
    final text = find.textContaining('Không có card nào');
    final paragraph = tester.renderObject<RenderParagraph>(
      find.descendant(of: text, matching: find.byType(RichText)),
    );
    expect(paragraph.maxLines, cardsEmptyMaxLines);
    expect(paragraph.overflow, TextOverflow.ellipsis);
    expect(paragraph.didExceedMaxLines, isTrue);
    final message = tester.getRect(text);
    expect(
      message.top,
      greaterThanOrEqualTo(tester.getRect(find.byType(CardSearchBar)).bottom),
    );
    expect(message.bottom, lessThanOrEqualTo(top));
    final fab = find.byType(NewCardButton);
    expect(
      tester.getRect(fab).bottom,
      moreOrLessEquals(top - PakSpacing.margin),
    );
    await tester.tap(fab);
    await tester.pumpAndSettle();
    expect(find.byType(CardFormSheet), findsOneWidget);
  });

  testWidgets('fr19_scrolling_results_closes_the_keyboard', (tester) async {
    await _enter(
      tester,
      cards: [for (var n = 1; n <= 20; n++) _card(n, 'Thẻ $n')],
    );
    await tester.showKeyboard(_field);
    expect(tester.testTextInput.isVisible, isTrue);
    await tester.drag(
      find.byKey(const ValueKey('cards.list')),
      const Offset(0, -300),
    );
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isFalse);
  });

  testWidgets('fr19_ux_dr46_keyboard_stays_closed_after_tab_switch', (
    tester,
  ) async {
    await _enter(tester);
    // Lần hai: bàn phím đã ẩn (Back trên Android) nhưng ô còn focus.
    for (final hideFirst in [false, true]) {
      await tester.showKeyboard(_field);
      await _type(tester, 'face');
      expect(tester.testTextInput.isVisible, isTrue);
      if (hideFirst) {
        tester.testTextInput.hide();
      }
      await tester.tap(_tab('Cài đặt'));
      await tester.pumpAndSettle();
      await tester.tap(_tab('Quản lý mật khẩu'));
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isFalse, reason: '$hideFirst');
      expect(_query(tester), 'face');
      expect(_shown(tester), [4, 2]);
    }
  });

  testWidgets('fr19_ux_dr46_keyboard_stays_closed_after_closing_form', (
    tester,
  ) async {
    await _enter(tester);
    await _type(tester, 'face');
    expect(tester.testTextInput.isVisible, isTrue);
    await tester.tap(find.byType(NewCardButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();
    expect(find.byType(CardFormSheet), findsNothing);
    expect(tester.testTextInput.isVisible, isFalse);
    expect(_query(tester), 'face');
    expect(_shown(tester), [4, 2]);
  });

  testWidgets('fr17_fr19_revealed_password_survives_filtering', (tester) async {
    await _enter(tester);
    Set<int> revealed() => {
      for (final tile in tester.widgetList<CardTile>(find.byType(CardTile)))
        if (tile.revealed) tile.card.createdAt ~/ 1000,
    };
    tester
        .widgetList<CardTile>(find.byType(CardTile))
        .firstWhere((tile) => tile.card.title == 'Tài khoản Gmail')
        .onToggleReveal();
    await tester.pump();
    expect(revealed(), {3});

    await _type(tester, 'face');
    expect(_shown(tester), [4, 2]);
    expect(revealed(), isEmpty);
    await _type(tester, '');
    expect(_shown(tester), [4, 3, 2, 1]);
    expect(revealed(), {3});
  });

  testWidgets('ad22_search_field_keeps_query_out_of_keyboard_learning', (
    tester,
  ) async {
    await _enter(tester);
    final field = tester.widget<CupertinoTextField>(_field);
    expect(field.autocorrect, isFalse);
    expect(field.enableSuggestions, isFalse);
    expect(field.enableIMEPersonalizedLearning, isFalse);
    expect(field.autofillHints, isNull);
    expect(field.restorationId, isNull);
  });

  testWidgets('fr19_ux_dr46_query_survives_tab_switch_and_background', (
    tester,
  ) async {
    await _enter(tester);
    await _type(tester, 'face');

    await tester.tap(_tab('Cài đặt'));
    await tester.pumpAndSettle();
    await tester.tap(_tab('Quản lý mật khẩu'));
    await tester.pumpAndSettle();
    expect(_query(tester), 'face');
    expect(_shown(tester), [4, 2]);

    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(_query(tester), 'face');
    expect(_shown(tester), [4, 2]);
  });

  testWidgets('fr19_ad22_lock_clears_query', (tester) async {
    final service = await _enter(tester);
    await _type(tester, 'face');
    final controller = tester.widget<CupertinoTextField>(_field).controller!;

    final gate = tester.state<SessionGateState>(find.byType(SessionGate));
    await gate.controller.lock();
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(CardSearchBar, skipOffstage: false), findsNothing);
    expect(controller.text, isEmpty);

    await tester.enterText(find.byType(SecretField), validPassword);
    await tester.pump();
    await tester.tap(find.byType(PakPrimaryButton));
    await tester.pump();
    service.completeUnlock(
      UnlockSuccess(fakeSession(null, FakeCardStore(), _cards)),
    );
    await tester.pumpAndSettle();
    expect(_query(tester), '');
    expect(_shown(tester), [4, 3, 2, 1]);
  });

  for (final (name, title, kept) in [
    ('matching_new_card_keeps_query', 'Mặt sách (FACE)', true),
    ('non_matching_new_card_clears_query', 'Hộp thư', false),
  ]) {
    testWidgets('fr19_fr21_ux_dr46_$name', (tester) async {
      await _enter(tester);
      await _type(tester, 'face');
      await _createCard(tester, title);

      expect(find.byType(CardFormSheet), findsNothing);
      expect(_query(tester), kept ? 'face' : isEmpty);
      expect(find.text(title), findsOneWidget);
      if (kept) {
        expect(find.byType(CardTile), findsNWidgets(3));
      } else {
        expect(_clear, findsNothing);
        expect(tester.testTextInput.isVisible, isFalse);
      }
    });
  }

  testWidgets('fr19_fr21_ux_dr46_cleared_query_shows_new_card_at_top', (
    tester,
  ) async {
    await _enter(
      tester,
      cards: [for (var n = 1; n <= 20; n++) _card(n, 'Thẻ $n')],
    );
    await _type(tester, 'the');
    await tester.drag(
      find.byKey(const ValueKey('cards.list')),
      const Offset(0, -900),
    );
    await tester.pumpAndSettle();
    expect(_shown(tester), isNot(contains(20)), reason: 'tiền đề');

    await _createCard(tester, 'Hộp thư');

    expect(_query(tester), isEmpty);
    final first = find.byType(CardTile).first;
    expect(tester.widget<CardTile>(first).card.title, 'Hộp thư');
    expect(
      tester.getRect(first).top,
      moreOrLessEquals(
        tester.getRect(find.byType(CardSearchBar)).bottom + cardsListTop,
      ),
    );
  });
}
