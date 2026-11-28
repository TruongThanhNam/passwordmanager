import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pak_manager/core/model/settings.dart';
import 'package:pak_manager/core/model/vault_card.dart';
import 'package:pak_manager/features/cards/card_form_sheet.dart';
import 'package:pak_manager/features/cards/card_tile.dart';
import 'package:pak_manager/features/cards/cards_screen.dart';
import 'package:pak_manager/features/shared/theme/pak_colors.dart';
import 'package:pak_manager/features/shared/theme/pak_spacing.dart';
import 'package:pak_manager/services/vault_session.dart';

import '../../support/account_fakes.dart';

const _empty = 'Chưa có card nào. Bấm + để lưu thông tin đăng nhập đầu tiên.';

VaultCard _card(int n, {int? createdAt, String note = ''}) => VaultCard(
  id: 'cccccccc-0000-4000-8000-${n.toString().padLeft(12, '0')}',
  title: 'Thẻ $n',
  username: 'user$n@example.com',
  password: 'Fake-Pass-$n',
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
    final navBottom = tester.getBottomLeft(find.byType(CupertinoNavigationBar));
    final tabTop = tester.getTopLeft(find.byType(CupertinoTabBar));
    expect(center.dy, moreOrLessEquals((navBottom.dy + tabTop.dy) / 2));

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
    // Card đầu cách nav-bar 16, cách nhau 12.
    final navBottom = tester.getBottomLeft(find.byType(CupertinoNavigationBar));
    final tiles = find.byType(CardTile);
    expect(
      tester.getTopLeft(tiles.first).dy - navBottom.dy,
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
}
