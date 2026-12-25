import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/rendering.dart';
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
import 'package:pak_manager/features/shared/secret_text.dart';
import 'package:pak_manager/features/shared/session_gate.dart';
import 'package:pak_manager/features/shared/theme/pak_colors.dart';
import 'package:pak_manager/features/shared/theme/pak_spacing.dart';
import 'package:pak_manager/features/shared/theme/pak_text_styles.dart';
import 'package:pak_manager/services/account_service.dart';
import 'package:pak_manager/services/vault_session.dart';

import '../../support/account_fakes.dart';

const _empty = 'Chưa có card nào. Bấm + để lưu thông tin đăng nhập đầu tiên.';

VaultCard _card(int n, {int? createdAt, String note = '', String? password}) =>
    VaultCard(
      id: 'cccccccc-0000-4000-8000-${n.toString().padLeft(12, '0')}',
      title: 'Thẻ $n',
      username: 'user$n@example.com',
      password: password ?? 'Fake-Pass-$n',
      note: note,
      createdAt: createdAt ?? n * 1000,
    );

/// Vào khung 3 tab (tab Quản lý mật khẩu) với phiên giả có [cards].
Future<(FakeCardStore, VaultSession)> _enter(
  WidgetTester tester, {
  List<VaultCard> cards = const [],
  Appearance appearance = Appearance.light,
}) async {
  usePhoneView(tester);
  final service = FakeAccountService();
  final store = FakeCardStore();
  final session = fakeSession(null, store, cards);
  await pumpGateApp(tester, service: service, appearance: appearance);
  await createAndEnterShell(tester, service, session);
  return (store, session);
}

int _argb(Color? color) => color!.toARGB32();

/// Ghi chú một đoạn, vừa đúng 3 dòng ở bề rộng card trên điện thoại (font
/// thử: mỗi ký tự rộng bằng cỡ chữ, subhead 15 → 21 ký tự mỗi dòng).
final String _noteFitting3Lines = 'x' * 60;

Finder _tile(VaultCard card) => find.byKey(ValueKey<String>(card.id));

Finder _in(VaultCard card, Finder finder) =>
    find.descendant(of: _tile(card), matching: finder);

/// Mọi mật khẩu đang hiện rõ, kể cả trong cây offstage.
final Finder _shownPasswords = find.byWidgetPredicate(
  (widget) => widget is SecretText && widget.password,
  skipOffstage: false,
);

/// Mật khẩu đang hiện trên card [card].
String _shownPassword(WidgetTester tester, VaultCard card) => tester
    .widget<SecretText>(
      find.descendant(of: _tile(card), matching: _shownPasswords),
    )
    .text;

IconData _eyeIcon(WidgetTester tester, VaultCard card) => tester
    .widget<Icon>(
      _in(
        card,
        find.descendant(
          of: find.byKey(const ValueKey('card.reveal')),
          matching: find.byType(Icon),
        ),
      ),
    )
    .icon!;

Future<void> _tapEye(WidgetTester tester, VaultCard card) async {
  await tester.tap(_in(card, find.byKey(const ValueKey('card.reveal'))));
  await tester.pump();
}

/// Mọi `Text`/`RichText` (kể cả offstage) mà chữ, sau khi bỏ
/// [secretTextBreak], có chứa [value].
Finder _textContaining(String value) => find.byWidgetPredicate((widget) {
  final plain = switch (widget) {
    RichText(:final text) => text.toPlainText(),
    Text(:final data?) => data,
    Text(:final textSpan?) => textSpan.toPlainText(),
    _ => null,
  };
  return plain != null && plain.replaceAll(secretTextBreak, '').contains(value);
}, skipOffstage: false);

Finder _tabLabel(String label) => find.descendant(
  of: find.byType(CupertinoTabBar),
  matching: find.text(label),
);

void main() {
  testWidgets('fr20_ux_dr30_ux_dr27_empty_vault_shows_title_text_and_fab', (
    tester,
  ) async {
    await _enter(tester);

    expect(find.byType(CardsScreen), findsOneWidget);
    final nav = tester.widget<CupertinoNavigationBar>(
      find.byType(CupertinoNavigationBar),
    );
    expect((nav.middle! as Text).data, 'Quản lý mật khẩu');
    expect(find.byType(CardTile), findsNothing);

    // empty-state căn giữa vùng nội dung, chữ body ink-secondary.
    final text = tester.widget<Text>(find.text(_empty));
    expect(text.textAlign, TextAlign.center);
    expect(_argb(text.style!.color), _argb(PakColors.inkSecondary.color));
    final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
    final center = tester.getCenter(find.text(_empty));
    expect(center.dx, moreOrLessEquals(screen.width / 2));
    // Giữa dải tìm kiếm và tab bar (UX-DR33).
    final bandBottom = tester.getBottomLeft(find.byType(CardSearchBar));
    final tabTop = tester.getTopLeft(find.byType(CupertinoTabBar));
    expect(center.dy, moreOrLessEquals((bandBottom.dy + tabTop.dy) / 2));

    // FAB tròn 56 teal, cách mép phải 16 và cách đỉnh tab bar 16.
    final fab = tester.getRect(find.byType(NewCardButton));
    expect(fab.size, const Size.square(PakSpacing.fabSize));
    expect(fab.right, moreOrLessEquals(screen.width - PakSpacing.margin));
    expect(fab.bottom, moreOrLessEquals(tabTop.dy - PakSpacing.margin));
    final circle = tester.widget<DecoratedBox>(
      find
          .descendant(
            of: find.byType(NewCardButton),
            matching: find.byType(DecoratedBox),
          )
          .first,
    );
    final decoration = circle.decoration as BoxDecoration;
    expect(decoration.shape, BoxShape.circle);
    expect(_argb(decoration.color), _argb(PakColors.accent.color));
    expect(decoration.boxShadow, isNotEmpty);
    expect(find.bySemanticsLabel('Card mới'), findsOneWidget);
  });

  testWidgets('fr17_ux_dr26_card_shows_fields_hidden_password_and_note', (
    tester,
  ) async {
    final withNote = _card(2, note: 'dòng 1\ndòng 2\ndòng 3\ndòng 4\ndòng 5');
    final noNote = _card(1);
    await _enter(tester, cards: [noNote, withNote]);

    expect(find.text(_empty), findsNothing);
    expect(find.byType(CardTile), findsNWidgets(2));
    final tile = find.byKey(ValueKey<String>(withNote.id));
    Finder inTile(Finder f) => find.descendant(of: tile, matching: f);
    expect(inTile(find.text('Thẻ 2')), findsOneWidget);
    expect(inTile(find.text('Tên đăng nhập')), findsOneWidget);
    expect(inTile(find.text('user2@example.com')), findsOneWidget);
    expect(inTile(find.text('Mật khẩu')), findsOneWidget);
    expect(inTile(find.text('••••••••')), findsOneWidget);
    expect(find.text('Fake-Pass-2'), findsNothing);
    final note = tester.widget<Text>(inTile(find.text(withNote.note)));
    expect(note.maxLines, cardNoteMaxLines);
    expect(note.overflow, TextOverflow.ellipsis);
    expect(inTile(find.byKey(const ValueKey('card.more'))), findsOneWidget);
    // Không chọn được chữ trên card (FR-64).
    expect(inTile(find.byType(EditableText)), findsNothing);
    expect(find.byType(SelectableRegion), findsNothing);

    // Card không có Ghi chú: ẩn cả hàng.
    final plain = find.byKey(ValueKey<String>(noNote.id));
    expect(
      find.descendant(of: plain, matching: find.text('Ghi chú')),
      findsNothing,
    );
    expect(tester.getSize(find.text('Thẻ 2')).height, greaterThan(0));
    // Hàng tiêu đề cao 48.
    expect(
      tester.getTopLeft(inTile(find.text('Tên đăng nhập'))).dy -
          tester.getTopLeft(tile).dy,
      greaterThanOrEqualTo(cardTitleRowHeight),
    );
  });

  testWidgets('fr18_ux_dr27_order_by_created_at_and_fab_floats_on_scroll', (
    tester,
  ) async {
    // Hai card cùng `createdAt` thì id tăng dần.
    final cards = [
      for (var n = 1; n <= 8; n++) _card(n),
      _card(9, createdAt: 8000),
    ];
    await _enter(tester, cards: cards);

    final ids = tester
        .widgetList<CardTile>(find.byType(CardTile))
        .map((t) => t.card.id)
        .toList();
    expect(ids.take(3), [cards[7].id, cards[8].id, cards[6].id]);
    final first = tester.getTopLeft(find.text('Thẻ 8')).dy;
    final second = tester.getTopLeft(find.text('Thẻ 9')).dy;
    expect(first, lessThan(second));
    // Card đầu cách dải search-bar 16, cách nhau 12.
    final bandBottom = tester.getBottomLeft(find.byType(CardSearchBar));
    final tiles = find.byType(CardTile);
    expect(
      tester.getTopLeft(tiles.first).dy - bandBottom.dy,
      moreOrLessEquals(PakSpacing.s4),
    );
    expect(
      tester.getTopLeft(tiles.at(1)).dy - tester.getBottomLeft(tiles.first).dy,
      moreOrLessEquals(PakSpacing.cardGap),
    );

    final fabBefore = tester.getRect(find.byType(NewCardButton));
    await tester.drag(
      find.byKey(const ValueKey('cards.list')),
      const Offset(0, -600),
    );
    await tester.pumpAndSettle();
    final scrollable = tester.state<ScrollableState>(
      find.descendant(
        of: find.byKey(const ValueKey('cards.list')),
        matching: find.byType(Scrollable),
      ),
    );
    expect(scrollable.position.pixels, greaterThan(0));
    expect(tester.getRect(find.byType(NewCardButton)), fabBefore);
    // Vẫn bấm được: mở S9.
    await tester.tap(find.byType(NewCardButton));
    await tester.pumpAndSettle();
    expect(find.byType(CardFormSheet), findsOneWidget);
  });

  testWidgets('fr21_saved_card_appears_on_top_without_toast', (tester) async {
    final (store, session) = await _enter(tester, cards: [_card(1)]);
    store.now = 99999;

    await tester.tap(find.byType(NewCardButton));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey('card.field.title')),
        matching: find.byType(EditableText),
      ),
      'Thẻ mới',
    );
    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey('card.field.username')),
        matching: find.byType(EditableText),
      ),
      'moi@example.com',
    );
    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey('card.field.password')),
        matching: find.byType(EditableText),
      ),
      'Fake-Pass-New',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('card.form.save')));
    await tester.pumpAndSettle();

    expect(find.byType(CardFormSheet), findsNothing);
    expect(store.writes, hasLength(1));
    final tiles = tester.widgetList<CardTile>(find.byType(CardTile)).toList();
    expect(tiles.first.card.title, 'Thẻ mới');
    expect(tiles.first.card.createdAt, 99999);
    expect(tiles, hasLength(2));
    expect(
      (session.readCards() as SessionOk<List<VaultCard>>).value.first.id,
      tiles.first.card.id,
    );
    // Không toast.
    expect(find.text('Đã copy'), findsNothing);
  });

  testWidgets('fr21_session_without_store_does_not_open_form', (tester) async {
    usePhoneView(tester);
    final service = FakeAccountService();
    await pumpGateApp(tester, service: service);
    await createAndEnterShell(tester, service);

    await tester.tap(find.byType(NewCardButton));
    await tester.pumpAndSettle();
    expect(find.byType(CardFormSheet), findsNothing);
  });

  testWidgets('ux_dr01_cards_screen_resolves_dark_colors', (tester) async {
    await _enter(tester, appearance: Appearance.dark);

    final text = tester.widget<Text>(find.text(_empty));
    expect(_argb(text.style!.color), _argb(PakColors.inkSecondary.darkColor));
    final scaffold = tester.widget<CupertinoPageScaffold>(
      find.ancestor(
        of: find.byType(NewCardButton),
        matching: find.byType(CupertinoPageScaffold),
      ),
    );
    expect(
      _argb(scaffold.backgroundColor),
      _argb(PakColors.surfaceGrouped.darkColor),
    );
    final circle = tester.widget<DecoratedBox>(
      find
          .descendant(
            of: find.byType(NewCardButton),
            matching: find.byType(DecoratedBox),
          )
          .first,
    );
    expect(
      _argb((circle.decoration as BoxDecoration).color),
      _argb(PakColors.accent.darkColor),
    );
  });

  testWidgets('ux_dr01_card_tile_resolves_dark_colors', (tester) async {
    await _enter(
      tester,
      cards: [_card(1, note: 'ghi chú giả')],
      appearance: Appearance.dark,
    );

    final box = tester.widget<DecoratedBox>(
      find
          .descendant(
            of: find.byType(CardTile),
            matching: find.byType(DecoratedBox),
          )
          .first,
    );
    expect(
      _argb((box.decoration as BoxDecoration).color),
      _argb(PakColors.surfaceRaised.darkColor),
    );
    for (final (text, color) in [
      ('Thẻ 1', PakColors.inkPrimary),
      ('user1@example.com', PakColors.inkPrimary),
      ('••••••••', PakColors.inkPrimary),
      ('ghi chú giả', PakColors.inkPrimary),
      ('Tên đăng nhập', PakColors.inkSecondary),
    ]) {
      expect(
        _argb(tester.widget<Text>(find.text(text)).style!.color),
        _argb(color.darkColor),
        reason: text,
      );
    }
    final more = tester.widget<Icon>(
      find.descendant(
        of: find.byKey(const ValueKey('card.more')),
        matching: find.byType(Icon),
      ),
    );
    expect(_argb(more.color), _argb(PakColors.inkSecondary.darkColor));
  });

  testWidgets('fr17_ux_dr12_eye_reveals_only_that_card_then_hides_again', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final a = _card(1);
    final b = _card(2);
    await _enter(tester, cards: [a, b]);

    expect(_eyeIcon(tester, a), CupertinoIcons.eye);
    expect(find.bySemanticsLabel(RegExp('Mật khẩu đang ẩn')), findsNWidgets(2));
    expect(find.bySemanticsLabel('Hiện mật khẩu'), findsNWidgets(2));
    expect(find.bySemanticsLabel(RegExp('•')), findsNothing);
    expect(
      tester.getSemantics(_in(a, find.byKey(const ValueKey('card.reveal')))),
      isSemantics(label: 'Hiện mật khẩu', isButton: true, hasTapAction: true),
    );

    await _tapEye(tester, a);

    // A hiện password-inline, B vẫn ẩn.
    expect(_shownPassword(tester, a), a.password);
    expect(_in(b, find.text(cardHiddenPassword)), findsOneWidget);
    expect(_in(a, find.text(cardHiddenPassword)), findsNothing);
    expect(_shownPasswords, findsOneWidget);
    expect(_eyeIcon(tester, a), CupertinoIcons.eye_slash);
    expect(_eyeIcon(tester, b), CupertinoIcons.eye);
    expect(
      find.bySemanticsLabel(RegExp(RegExp.escape(a.password))),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('Ẩn mật khẩu'), findsOneWidget);
    expect(find.bySemanticsLabel('Hiện mật khẩu'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Mật khẩu đang ẩn')), findsOneWidget);

    // Bấm lại: ẩn.
    await _tapEye(tester, a);
    expect(_shownPasswords, findsNothing);
    expect(_in(a, find.text(cardHiddenPassword)), findsOneWidget);
    expect(_eyeIcon(tester, a), CupertinoIcons.eye);
    handle.dispose();
  });

  testWidgets('ux_dr06_ux_dr12_ux_dr26_eye_button_geometry_and_accent', (
    tester,
  ) async {
    final a = _card(1);
    await _enter(tester, cards: [a]);

    final eye = _in(a, find.byKey(const ValueKey('card.reveal')));
    final button = tester.getRect(eye);
    expect(button.size, const Size.square(PakSpacing.touchIcon));
    // Nút mắt ngay bên trái nút Copy; Copy ở mép phải card (story 3.3).
    final copy = tester.getRect(
      _in(a, find.byKey(const ValueKey('card.copyPassword'))),
    );
    expect(button.right, moreOrLessEquals(copy.left));
    expect(copy.right, moreOrLessEquals(tester.getRect(_tile(a)).right));
    final icon = tester.widget<Icon>(
      find.descendant(of: eye, matching: find.byType(Icon)),
    );
    expect(icon.size, cardIconSize);
    expect(_argb(icon.color), _argb(PakColors.accent.color));
    // Căn giữa dọc theo hàng Mật khẩu (nhãn + giá trị).
    final label = tester.getRect(_in(a, find.text('Mật khẩu')));
    final value = tester.getRect(_in(a, find.text(cardHiddenPassword)));
    expect(
      button.center.dy,
      moreOrLessEquals((label.top + value.bottom) / 2, epsilon: 0.5),
    );
  });

  testWidgets('ux_dr25_long_password_wraps_and_row_grows', (tester) async {
    final a = _card(1, password: 'Fake-Pass-${'x-' * 35}');
    expect(a.password.length, 80);
    await _enter(tester, cards: [a]);
    final before = tester.getSize(_tile(a)).height;

    await _tapEye(tester, a);

    final rich = tester.widget<RichText>(
      find.descendant(of: _shownPasswords, matching: find.byType(RichText)),
    );
    expect(rich.maxLines, isNull);
    expect(rich.overflow, isNot(TextOverflow.ellipsis));
    final paragraph = tester.renderObject<RenderParagraph>(
      find.descendant(of: _shownPasswords, matching: find.byType(RichText)),
    );
    expect(paragraph.didExceedMaxLines, isFalse);
    expect(
      tester.getSize(_shownPasswords).height,
      greaterThan(2 * PakTextStyles.passwordInline.fontSize! * 1.2),
    );
    expect(tester.getSize(_tile(a)).height, greaterThan(before));
    // Không tràn ngang khỏi card.
    expect(
      tester.getRect(_shownPasswords).right,
      lessThanOrEqualTo(
        tester.getRect(_in(a, find.byKey(const ValueKey('card.reveal')))).left,
      ),
    );
  });

  for (final appearance in [Appearance.light, Appearance.dark]) {
    testWidgets(
      'fr17_fr33_ux_dr25_ux_dr01_revealed_password_colors_${appearance.name}',
      (tester) async {
        final a = _card(1, password: 'Pá 9!');
        await _enter(tester, cards: [a], appearance: appearance);
        final dark = appearance == Appearance.dark;
        int pick(CupertinoDynamicColor c) =>
            _argb(dark ? c.darkColor : c.color);

        await _tapEye(tester, a);

        final chars = <(String, int)>[];
        tester
            .widget<RichText>(
              find.descendant(
                of: _shownPasswords,
                matching: find.byType(RichText),
              ),
            )
            .text
            .visitChildren((span) {
              if (span is TextSpan && span.text != null) {
                for (final rune in span.text!.runes) {
                  final char = String.fromCharCode(rune);
                  if (char != secretTextBreak) {
                    chars.add((char, _argb(span.style!.color)));
                  }
                }
              }
              return true;
            });
        expect(chars, [
          ('P', pick(PakColors.pwLetter)),
          ('á', pick(PakColors.pwLetter)),
          (' ', pick(PakColors.pwSymbol)),
          ('9', pick(PakColors.pwDigit)),
          ('!', pick(PakColors.pwSymbol)),
        ]);
        final icon = tester.widget<Icon>(
          find.descendant(
            of: _in(a, find.byKey(const ValueKey('card.reveal'))),
            matching: find.byType(Icon),
          ),
        );
        expect(_argb(icon.color), pick(PakColors.accent));
      },
    );
  }

  testWidgets('fr17_ux_dr26_long_note_expands_and_collapses_on_tap', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    // Dòng xuống bằng \n, và một Ghi chú không xuống dòng nhưng tự gãy quá 3
    // dòng ở bề rộng card.
    final lines = _card(1, note: 'dòng 1\ndòng 2\ndòng 3\ndòng 4\ndòng 5');
    final wrapped = _card(2, note: List.filled(60, 'chữ').join(' '));
    await _enter(tester, cards: [wrapped, lines]);

    for (final card in [lines, wrapped]) {
      Text note() => tester.widget<Text>(_in(card, find.text(card.note)));
      final noteTap = _in(card, find.byKey(const ValueKey('card.note')));
      expect(noteTap, findsOneWidget);
      expect(note().maxLines, cardNoteMaxLines);
      expect(note().overflow, TextOverflow.ellipsis);
      expect(
        tester.getSemantics(noteTap),
        isSemantics(isButton: true, hasTapAction: true, isExpanded: false),
      );
      final collapsed = tester.getSize(_in(card, find.text(card.note))).height;

      await tester.tap(noteTap);
      await tester.pump();
      expect(note().maxLines, isNull);
      expect(note().overflow, isNot(TextOverflow.ellipsis));
      expect(
        tester.getSize(_in(card, find.text(card.note))).height,
        greaterThan(collapsed),
      );
      expect(
        tester.getSemantics(noteTap),
        isSemantics(isButton: true, isExpanded: true),
      );

      await tester.tap(noteTap);
      await tester.pump();
      expect(note().maxLines, cardNoteMaxLines);
      expect(note().overflow, TextOverflow.ellipsis);
      expect(tester.getSize(_in(card, find.text(card.note))).height, collapsed);
    }
    handle.dispose();
  });

  testWidgets('fr17_ux_dr26_short_note_is_not_tappable', (tester) async {
    final handle = tester.ensureSemantics();
    final a = _card(1, note: 'dòng 1\ndòng 2');
    final b = _card(2, note: 'một\nhai\nba');
    await _enter(tester, cards: [a, b]);

    for (final card in [a, b]) {
      expect(_in(card, find.byKey(const ValueKey('card.note'))), findsNothing);
      expect(
        find.ancestor(
          of: _in(card, find.text(card.note)),
          matching: find.byType(GestureDetector),
        ),
        findsNothing,
        reason: card.note,
      );
      final before = tester.getSize(_in(card, find.text(card.note)));
      await tester.tap(_in(card, find.text(card.note)));
      await tester.pump();
      expect(tester.getSize(_in(card, find.text(card.note))), before);
      expect(
        tester.getSemantics(_in(card, find.text(card.note))),
        isNot(isSemantics(isButton: true)),
      );
    }
    handle.dispose();
  });

  testWidgets('fr17_ux_dr26_trailing_blank_lines_do_not_make_note_tappable', (
    tester,
  ) async {
    final a = _card(1, note: 'a\nb\nc\n');
    final b = _card(2, note: 'a\nb\nc\n\n  \n\t');
    await _enter(tester, cards: [a, b]);

    for (final card in [a, b]) {
      expect(_in(card, find.byKey(const ValueKey('card.note'))), findsNothing);
      // Hiện bản đã bỏ khoảng trắng cuối, không "…".
      final note = _in(card, find.text('a\nb\nc'));
      expect(note, findsOneWidget, reason: card.id);
      final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(of: note, matching: find.byType(RichText)),
      );
      expect(paragraph.didExceedMaxLines, isFalse);
    }
  });

  testWidgets(
    'fr17_ux_dr26_blank_note_hides_row_and_leading_blank_lines_dropped',
    (tester) async {
      final blank = _card(1, note: '  \n\t\n ');
      final leading = _card(2, note: '\n  \n\n\t\nabc');
      await _enter(tester, cards: [blank, leading]);

      // Ghi chú chỉ có khoảng trắng: ẩn cả hàng như Ghi chú rỗng.
      expect(_in(blank, find.text('Ghi chú')), findsNothing);
      // Dòng trống đầu không tính, cũng không hiện: nội dung thật ở dòng 1,
      // không "…", không bấm được.
      expect(
        _in(leading, find.byKey(const ValueKey('card.note'))),
        findsNothing,
      );
      final note = _in(leading, find.text('abc'));
      expect(note, findsOneWidget);
      final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(of: note, matching: find.byType(RichText)),
      );
      expect(paragraph.didExceedMaxLines, isFalse);
    },
  );

  testWidgets('fr17_ux_dr26_note_overflow_respects_text_scale', (tester) async {
    // Một đoạn không xuống dòng: vừa 3 dòng ở cỡ chữ gốc, gãy thành ≥ 4 dòng
    // khi cỡ chữ hệ thống 1,3. Chữ đậm hệ thống: xem
    // `card_note_bold_text_test.dart` (cần font thật).
    final a = _card(1, note: _noteFitting3Lines);
    await _enter(tester, cards: [a]);
    final noteTap = _in(a, find.byKey(const ValueKey('card.note')));
    Text note() => tester.widget<Text>(_in(a, find.text(a.note)));
    expect(noteTap, findsNothing);

    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    expect(noteTap, findsOneWidget);
    expect(note().maxLines, cardNoteMaxLines);
    await tester.tap(noteTap);
    await tester.pump();
    expect(note().maxLines, isNull);
  });

  testWidgets('fr64_ad14_card_long_press_on_secrets_has_no_selection_or_menu', (
    tester,
  ) async {
    final a = _card(1, note: 'dòng 1\ndòng 2\ndòng 3\ndòng 4\ndòng 5');
    await _enter(tester, cards: [a]);
    await _tapEye(tester, a);
    expect(_shownPassword(tester, a), a.password);

    for (final type in [EditableText, SelectableRegion]) {
      expect(_in(a, find.byType(type)), findsNothing, reason: '$type');
    }
    expect(find.byType(SelectableRegion), findsNothing);

    for (final target in [
      find.descendant(of: _tile(a), matching: _shownPasswords),
      _in(a, find.byKey(const ValueKey('card.note'))),
    ]) {
      await tester.longPress(target);
      await tester.pumpAndSettle();
      expect(find.byType(CupertinoAdaptiveTextSelectionToolbar), findsNothing);
      expect(find.byType(CupertinoTextSelectionToolbar), findsNothing);
      expect(find.text('Copy'), findsNothing);
      // Bấm giữ không phải bấm: Ghi chú không mở, mật khẩu vẫn hiện.
      expect(tester.widget<CardTile>(_tile(a)).noteExpanded, isFalse);
      expect(tester.widget<CardTile>(_tile(a)).revealed, isTrue);
    }
  });

  testWidgets('fr17_ux_dr26_leaving_tab_hides_passwords_and_collapses_notes', (
    tester,
  ) async {
    final a = _card(1, note: 'dòng 1\ndòng 2\ndòng 3\ndòng 4\ndòng 5');
    await _enter(tester, cards: [a]);
    await _tapEye(tester, a);
    await tester.tap(_in(a, find.byKey(const ValueKey('card.note'))));
    await tester.pump();
    expect(_shownPassword(tester, a), a.password);
    expect(tester.widget<CardTile>(_tile(a)).noteExpanded, isTrue);

    await tester.tap(_tabLabel('Cài đặt'));
    await tester.pumpAndSettle();
    // Tab card còn sống offstage nhưng không còn bản rõ trong cây.
    expect(find.byType(CardsScreen, skipOffstage: false), findsOneWidget);
    expect(_shownPasswords, findsNothing);
    final offstage = tester.widget<CardTile>(
      find.byKey(ValueKey<String>(a.id), skipOffstage: false),
    );
    expect(offstage.revealed, isFalse);
    expect(offstage.noteExpanded, isFalse);

    await tester.tap(_tabLabel('Quản lý mật khẩu'));
    await tester.pumpAndSettle();
    expect(_in(a, find.text(cardHiddenPassword)), findsOneWidget);
    expect(_eyeIcon(tester, a), CupertinoIcons.eye);
    expect(
      tester.widget<Text>(_in(a, find.text(a.note))).maxLines,
      cardNoteMaxLines,
    );
  });

  testWidgets('ad22_fr17_lock_removes_secret_text_and_reentry_is_hidden', (
    tester,
  ) async {
    usePhoneView(tester);
    final a = _card(1, note: 'dòng 1\ndòng 2\ndòng 3\ndòng 4\ndòng 5');
    final service = FakeAccountService();
    await pumpGateApp(tester, service: service);
    await createAndEnterShell(
      tester,
      service,
      fakeSession(null, FakeCardStore(), [a]),
    );
    await _tapEye(tester, a);
    await tester.tap(_in(a, find.byKey(const ValueKey('card.note'))));
    await tester.pump();
    expect(_shownPassword(tester, a), a.password);
    expect(_textContaining(a.password), findsWidgets);
    expect(tester.widget<CardTile>(_tile(a)).noteExpanded, isTrue);

    final gate = tester.state<SessionGateState>(find.byType(SessionGate));
    await gate.controller.lock();
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(SecretText, skipOffstage: false), findsNothing);
    expect(_textContaining(a.password), findsNothing);

    // Mở khóa lại: A ẩn, Ghi chú thu gọn.
    await tester.enterText(find.byType(SecretField), validPassword);
    await tester.pump();
    await tester.tap(find.byType(PakPrimaryButton));
    await tester.pump();
    service.completeUnlock(
      UnlockSuccess(fakeSession(null, FakeCardStore(), [a])),
    );
    await tester.pumpAndSettle();
    expect(find.byType(CardsScreen), findsOneWidget);
    expect(_shownPasswords, findsNothing);
    expect(_in(a, find.text(cardHiddenPassword)), findsOneWidget);
    expect(_eyeIcon(tester, a), CupertinoIcons.eye);
    expect(tester.widget<CardTile>(_tile(a)).noteExpanded, isFalse);
    expect(
      tester.widget<Text>(_in(a, find.text(a.note))).maxLines,
      cardNoteMaxLines,
    );
  });

  testWidgets('fr17_fr21_saving_new_card_keeps_reveal_state_by_id', (
    tester,
  ) async {
    final a = _card(1);
    final (store, _) = await _enter(tester, cards: [a]);
    store.now = 99999;
    await _tapEye(tester, a);

    await tester.tap(find.byType(NewCardButton));
    await tester.pumpAndSettle();
    for (final (key, value) in [
      ('card.field.title', 'Thẻ mới'),
      ('card.field.username', 'moi@example.com'),
      ('card.field.password', 'Fake-Pass-New'),
    ]) {
      await tester.enterText(
        find.descendant(
          of: find.byKey(ValueKey(key)),
          matching: find.byType(EditableText),
        ),
        value,
      );
    }
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('card.form.save')));
    await tester.pumpAndSettle();

    final tiles = tester.widgetList<CardTile>(find.byType(CardTile)).toList();
    expect(tiles, hasLength(2));
    // Card mới lên đầu, A dời xuống nhưng vẫn hiện.
    expect(tiles.first.card.title, 'Thẻ mới');
    expect(tiles.first.revealed, isFalse);
    expect(tiles.last.card.id, a.id);
    expect(tiles.last.revealed, isTrue);
    expect(_shownPassword(tester, a), a.password);
    expect(_shownPasswords, findsOneWidget);
  });
}
