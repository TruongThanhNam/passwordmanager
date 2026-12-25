import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pak_manager/core/model/settings.dart';
import 'package:pak_manager/core/model/vault_card.dart';
import 'package:pak_manager/services/generator_service.dart';
import 'package:pak_manager/services/settings_store.dart';

import '../../support/account_fakes.dart';
import '../../support/port_fakes.dart';
import '../generator/generator_test_support.dart' show tapTab;

// UX-DR29: bấm lại tab đang chọn thì cuộn về đầu.

const _cardsTab = 'Quản lý mật khẩu';
const _generatorTab = 'Tạo mật khẩu';

final Finder _cardsList = find.byKey(const ValueKey('cards.list'));
final Finder _generator = find.byKey(const ValueKey('generator.scroll'));

Future<void> _enter(WidgetTester tester) async {
  // Màn thấp để S14 cuộn được.
  tester.view
    ..physicalSize = const Size(375, 560)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final settings = SettingsStore.inMemory(
    Settings.defaults.copyWith(gen: GenSettings.defaults.copyWith(length: 99)),
  );
  addTearDown(settings.dispose);
  final service = FakeAccountService();
  await pumpGateApp(
    tester,
    service: service,
    generator: GeneratorService(CountingRandom(), settings),
  );
  await createAndEnterShell(
    tester,
    service,
    fakeSession(null, FakeCardStore(), [
      for (var i = 0; i < 12; i++)
        VaultCard(
          id: 'cccccccc-0000-4000-8000-${'$i'.padLeft(12, '0')}',
          title: 'Card $i',
          username: 'user$i',
          password: 'Fake-Pass-$i',
          note: '',
          createdAt: 1000 - i,
        ),
    ]),
  );
}

double _offset(WidgetTester tester, Finder scrollView) => tester
    .state<ScrollableState>(
      find
          .descendant(
            of: scrollView,
            matching: find.byType(Scrollable),
            skipOffstage: false,
          )
          .first,
    )
    .position
    .pixels;

void main() {
  testWidgets('ux_dr29_reselecting_tab_scrolls_to_top', (tester) async {
    await _enter(tester);

    await tester.drag(_cardsList, const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(_offset(tester, _cardsList), greaterThan(300));
    await tapTab(tester, _cardsTab);
    expect(_offset(tester, _cardsList), 0);

    await tapTab(tester, _generatorTab);
    await tester.drag(_generator, const Offset(0, -150));
    await tester.pumpAndSettle();
    expect(_offset(tester, _generator), greaterThan(100));
    await tapTab(tester, _generatorTab);
    expect(_offset(tester, _generator), 0);
  });

  testWidgets('ux_dr29_switching_tabs_keeps_scroll_position', (tester) async {
    await _enter(tester);
    await tester.drag(_cardsList, const Offset(0, -500));
    await tester.pumpAndSettle();
    final cards = _offset(tester, _cardsList);
    await tapTab(tester, _generatorTab);
    await tester.drag(_generator, const Offset(0, -150));
    await tester.pumpAndSettle();
    final generator = _offset(tester, _generator);

    await tapTab(tester, _cardsTab);
    expect(_offset(tester, _cardsList), cards);
    await tapTab(tester, _generatorTab);
    expect(_offset(tester, _generator), generator);
    expect(cards, greaterThan(0));
    expect(generator, greaterThan(0));
  });

  testWidgets('ux_dr29_reselecting_tab_without_scroll_view_is_safe', (
    tester,
  ) async {
    await _enter(tester);
    await tapTab(tester, 'Cài đặt');
    await tapTab(tester, 'Cài đặt');

    expect(tester.takeException(), isNull);
    expect(
      tester.widget<CupertinoTabBar>(find.byType(CupertinoTabBar)).currentIndex,
      2,
    );
  });
}
