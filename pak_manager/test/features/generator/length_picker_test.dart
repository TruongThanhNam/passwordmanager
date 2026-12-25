import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pak_manager/core/model/settings.dart';
import 'package:pak_manager/features/auth/login_screen.dart';
import 'package:pak_manager/features/generator/generator_screen.dart';
import 'package:pak_manager/features/generator/length_picker.dart';
import 'package:pak_manager/features/shared/theme/pak_colors.dart';
import 'package:pak_manager/features/shared/theme/pak_spacing.dart';
import 'package:pak_manager/features/shared/theme/pak_text_styles.dart';

import '../../support/account_fakes.dart';
import '../../support/text_colors.dart';
import 'generator_test_support.dart';

// Story 4.2: S15 chọn độ dài mật khẩu.

final Finder _picker = find.byType(LengthPicker);

/// Bốn cách đóng S15.
final _closers =
    <String, Future<void> Function(WidgetTester, GeneratorHarness)>{
      'done': (tester, _) => tester.tap(doneFinder),
      'swipe_down': (tester, _) => tester.dragFrom(
        tester.getTopLeft(_picker) + const Offset(60, 20),
        const Offset(0, 200),
      ),
      'back': (_, h) => h.gate.didPopRoute(),
      'scrim': (tester, _) => tester.tapAt(const Offset(200, 150)),
    };

void main() {
  testWidgets('ux_dr18_panel_layout_and_seven_values', (tester) async {
    usePhoneView(tester);
    await openGenerator(tester);
    await openPicker(tester);

    final panel = tester.getRect(_picker);
    expect(panel.height, moreOrLessEquals(302));
    expect(panel.bottom, 844);
    expect(panel.width, 390);

    // Thanh trên chỉ có "Xong" bên phải.
    final done = tester.getRect(doneFinder);
    expect(done.top, panel.top);
    expect(done.height, PakSpacing.rowHeight);
    expect(panel.right - done.right, PakSpacing.margin);

    // Bánh xe mở ở giá trị hiện tại, thấy 7 số, số giữa trên dải chọn.
    final numbers = [
      for (final t in tester.widgetList<Text>(
        find.descendant(of: wheelFinder, matching: find.byType(Text)),
      ))
        int.parse(t.data!),
    ]..sort();
    expect(numbers, [13, 14, 15, 16, 17, 18, 19]);
    final band = tester.getRect(
      find.byKey(const ValueKey('lengthPicker.band')),
    );
    expect(band.height, lengthPickerItemExtent);
    expect(band.left, PakSpacing.margin);
    final selected = tester.getCenter(
      find.descendant(of: wheelFinder, matching: find.text('16')),
    );
    expect(selected.dy, moreOrLessEquals(band.center.dy, epsilon: 0.5));
  });

  testWidgets('ux_dr18_panel_clears_taller_bottom_inset', (tester) async {
    usePhoneView(tester);
    // Thanh điều hướng 3 nút của Android: cao hơn khoảng đáy tối thiểu 34.
    final inset = FakeViewPadding(bottom: 48 * tester.view.devicePixelRatio);
    tester.view
      ..padding = inset
      ..viewPadding = inset;
    await openGenerator(tester);
    await openPicker(tester);

    expect(tester.getSize(_picker).height, moreOrLessEquals(316));
    expect(tester.getRect(wheelFinder).bottom, moreOrLessEquals(844 - 48));
  });

  testWidgets('ux_dr18_short_screen_shrinks_wheel_without_overflow', (
    tester,
  ) async {
    usePhoneView(tester);
    await openGenerator(tester);
    // Thu nhỏ sau khi đã vào app: màn tạo tài khoản cần chiều cao thường.
    tester.view.physicalSize = const Size(1170, 780);
    await tester.pumpAndSettle();
    await openPicker(tester);

    expect(tester.takeException(), isNull);
    expect(
      tester.getSize(wheelFinder).height,
      lessThan(lengthPickerItemExtent * lengthPickerVisibleItems),
    );
    await tester.tap(doneFinder);
    await tester.pumpAndSettle();
    expect(_picker, findsNothing);
  });

  testWidgets('ux_dr18_max_text_scale_fits_wheel_item', (tester) async {
    usePhoneView(tester);
    await openGenerator(tester);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    await openPicker(tester);

    expect(tester.takeException(), isNull);
    // Chữ cao đủ cỡ 1,3 (không bị ép) mà vẫn lọt trong một ô.
    final number = tester.getSize(
      find.descendant(of: wheelFinder, matching: find.text('16')),
    );
    expect(number.height, greaterThan(28));
    expect(number.height, lessThan(lengthPickerItemExtent));
  });

  testWidgets('ux_dr18_panel_is_a_named_route_for_screen_readers', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    usePhoneView(tester);
    await openGenerator(tester);
    await openPicker(tester);

    expect(
      tester.getSemantics(_picker),
      isSemantics(
        label: 'Độ dài mật khẩu',
        scopesRoute: true,
        namesRoute: true,
      ),
    );
    handle.dispose();
  });

  testWidgets('ux_dr18_double_tap_on_row_opens_one_picker', (tester) async {
    final handle = tester.ensureSemantics();
    usePhoneView(tester);
    await openGenerator(tester);

    // Hai lần bấm trước khung hình kế tiếp, qua trình đọc màn hình: chạm thật
    // thì Navigator đã nuốt lần sau, còn hành động trợ năng tới thẳng `onTap`.
    final row = find.semantics.byLabel('Độ dài mật khẩu');
    tester.semantics.tap(row);
    tester.semantics.tap(row);
    await tester.pumpAndSettle();
    expect(_picker, findsOneWidget);

    await tester.tap(doneFinder);
    await tester.pumpAndSettle();
    expect(_picker, findsNothing);
    handle.dispose();
  });

  testWidgets('fr29_wheel_covers_4_to_99', (tester) async {
    usePhoneView(tester);
    final h = await openGenerator(tester);
    for (final (jump, expected) in [(0, genLengthMin), (95, genLengthMax)]) {
      await openPicker(tester);
      wheelOf(tester).jumpToItem(jump);
      await tester.pumpAndSettle();
      await tester.tap(doneFinder);
      await tester.pumpAndSettle();
      expect(h.saved.length, expected);
      expect(shownPassword(tester), hasLength(expected));
    }
  });

  testWidgets('fr31_scrolling_does_not_change_s14_until_closed', (
    tester,
  ) async {
    usePhoneView(tester);
    final h = await openGenerator(tester);
    final before = shownPassword(tester);
    await openPicker(tester);

    await scrollWheel(tester, 4);

    expect(wheelValue(tester), 20);
    expect(shownLength(tester), '16');
    expect(shownPassword(tester), before);
    expect(h.saved.length, 16);
  });

  for (final MapEntry(key: name, value: close) in _closers.entries) {
    testWidgets('fr29_fr31_closing_applies_selected_value ($name)', (
      tester,
    ) async {
      usePhoneView(tester);
      final h = await openGenerator(tester);
      final before = shownPassword(tester);
      await openPicker(tester);
      await scrollWheel(tester, 4);

      await close(tester, h);
      await tester.pumpAndSettle();

      expect(_picker, findsNothing);
      expect(shownLength(tester), '20');
      expect(shownPassword(tester), hasLength(20));
      expect(shownPassword(tester), isNot(before));
      expect(h.saved, GenSettings.defaults.copyWith(length: 20));
    });

    testWidgets('fr31_closing_unchanged_keeps_password ($name)', (
      tester,
    ) async {
      usePhoneView(tester);
      final h = await openGenerator(tester);
      final before = shownPassword(tester);
      await openPicker(tester);
      // Cuộn đi rồi về đúng số cũ cũng là không đổi.
      await scrollWheel(tester, 3);
      await scrollWheel(tester, -3);
      expect(wheelValue(tester), 16);

      await close(tester, h);
      await tester.pumpAndSettle();

      expect(_picker, findsNothing);
      expect(shownLength(tester), '16');
      expect(shownPassword(tester), before);
      expect(h.saved, GenSettings.defaults);
    });
  }

  testWidgets('fr29_done_while_spinning_applies_value_at_band', (tester) async {
    usePhoneView(tester);
    final h = await openGenerator(tester);
    await openPicker(tester);

    await tester.fling(wheelFinder, const Offset(0, -150), 2500);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    final wheel = wheelOf(tester);
    expect(wheel.position.isScrollingNotifier.value, isTrue);
    final atBand = wheelValue(tester);
    expect(atBand, greaterThan(16));

    await tester.tap(doneFinder);
    await tester.pumpAndSettle();

    expect(h.saved.length, atBand);
    expect(shownLength(tester), '$atBand');
    expect(shownPassword(tester), hasLength(atBand));
  });

  testWidgets('ux_dr18_overscroll_past_4_does_not_close_panel', (tester) async {
    usePhoneView(tester);
    final h = await openGenerator(
      tester,
      criteria: GenSettings.defaults.copyWith(length: 6),
    );
    await openPicker(tester);

    await tester.fling(wheelFinder, const Offset(0, 300), 4000);
    await tester.pumpAndSettle();
    expect(wheelValue(tester), genLengthMin);
    // Đang ở 4, kéo tiếp xuống quá đầu.
    await tester.drag(wheelFinder, const Offset(0, 300));
    await tester.pumpAndSettle();

    expect(_picker, findsOneWidget);
    expect(h.saved.length, 6);
  });

  testWidgets('ad22_lock_while_open_removes_panel_applies_nothing', (
    tester,
  ) async {
    usePhoneView(tester);
    final h = await openGenerator(tester);
    await openPicker(tester);
    await scrollWheel(tester, 4);

    await h.gate.controller.lock();
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(_picker, findsNothing);
    expect(find.byType(GeneratorScreen, skipOffstage: false), findsNothing);
    expect(h.saved, GenSettings.defaults);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ux_dr18_reopens_at_applied_value', (tester) async {
    usePhoneView(tester);
    await openGenerator(tester);
    await openPicker(tester);
    await scrollWheel(tester, 4);
    await tester.tap(doneFinder);
    await tester.pumpAndSettle();

    await openPicker(tester);
    expect(wheelValue(tester), 20);
  });

  testWidgets('ux_dr49_tablet_panel_is_672_centered_at_bottom', (tester) async {
    useTabletView(tester);
    await openGenerator(tester);
    await openPicker(tester);

    final panel = tester.getRect(_picker);
    expect(panel.width, PakSpacing.contentMaxTablet);
    expect(panel.center.dx, moreOrLessEquals(512));
    expect(panel.bottom, 1366);
  });

  testWidgets('nfr13_ux_dr01_picker_dark_colors', (tester) async {
    usePhoneView(tester);
    await openGenerator(tester, appearance: Appearance.dark);
    await openPicker(tester);

    // 17 chỉ có trên bánh xe (S14 phía sau hiện 16).
    expect(
      renderedTextColor(tester, '17'),
      PakColors.inkPrimary.darkColor.toARGB32(),
    );
    expect(
      tester.widget<Text>(find.text('17')).style!.fontSize,
      PakTextStyles.body.fontSize,
    );
    expect(
      renderedTextColor(tester, 'Xong'),
      PakColors.accent.darkColor.toARGB32(),
    );
    final band = tester.widget<Container>(
      find.byKey(const ValueKey('lengthPicker.band')),
    );
    expect(
      (band.decoration! as BoxDecoration).color!.toARGB32(),
      PakColors.surfaceMuted.darkColor.toARGB32(),
    );
  });
}
