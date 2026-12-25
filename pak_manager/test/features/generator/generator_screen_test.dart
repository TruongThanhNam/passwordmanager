import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pak_manager/core/model/generator_model.dart';
import 'package:pak_manager/core/model/settings.dart';
import 'package:pak_manager/features/auth/login_screen.dart';
import 'package:pak_manager/features/generator/generator_screen.dart';
import 'package:pak_manager/features/generator/length_picker.dart';
import 'package:pak_manager/features/shared/icons/history_icon.dart';
import 'package:pak_manager/features/shared/pak_buttons.dart';
import 'package:pak_manager/features/shared/secret_text.dart';
import 'package:pak_manager/features/shared/theme/pak_colors.dart';
import 'package:pak_manager/features/shared/theme/pak_spacing.dart';
import 'package:pak_manager/features/shared/theme/pak_text_styles.dart';
import 'package:pak_manager/services/account_service.dart';

import '../../support/account_fakes.dart';
import '../../support/text_colors.dart';
import 'generator_test_support.dart';

// Story 4.2: S14 màn hình Tạo mật khẩu.

final Finder _screen = find.byType(GeneratorScreen);
final Finder _toast = find.byKey(const ValueKey('toast'));
final Finder _nav = find.descendant(
  of: _screen,
  matching: find.byType(CupertinoNavigationBar),
);

/// Nhãn các hàng của list, theo thứ tự.
const _rowLabels = [
  'Độ dài mật khẩu',
  'Chữ hoa (A–Z)',
  'Chữ thường (a–z)',
  'Chữ số (0–9)',
  'Ký tự đặc biệt',
  genSpecialChars,
];

void main() {
  testWidgets('fr27_ux_dr34_nav_bar_and_two_groups_in_order', (tester) async {
    usePhoneView(tester);
    await openGenerator(tester);

    final nav = tester.widget<CupertinoNavigationBar>(_nav);
    expect((nav.middle! as Text).data, 'Tạo mật khẩu');
    final icon = tester.getRect(find.byType(HistoryIcon));
    expect(icon.size, const Size.square(24));
    expect(icon.right, moreOrLessEquals(tester.getRect(_nav).right - 16));
    expect(find.byType(CupertinoNavigationBarBackButton), findsNothing);

    final texts = tester
        .widgetList<Text>(
          find.descendant(of: _screen, matching: find.byType(Text)),
        )
        .map((t) => t.data)
        .whereType<String>()
        .toList();
    // Không có nhãn độ mạnh hay chữ nào khác.
    expect(texts, [
      'Copy',
      'Độ dài mật khẩu',
      '16',
      'Chữ hoa (A–Z)',
      'Chữ thường (a–z)',
      'Chữ số (0–9)',
      'Ký tự đặc biệt',
      genSpecialChars,
      'Tạo mật khẩu',
    ]);
    expect(
      find.descendant(of: _screen, matching: find.byType(CupertinoSwitch)),
      findsNWidgets(4),
    );
    expect(
      find.descendant(
        of: lengthRowFinder,
        matching: find.byIcon(CupertinoIcons.chevron_forward),
      ),
      findsOneWidget,
    );
    // Trong list chỉ hàng độ dài bấm được; hàng bộ ký tự là chỉ đọc.
    bool tappable(String label) => find
        .ancestor(
          of: find.text(label),
          matching: find.descendant(
            of: find.byKey(const ValueKey('generator.scroll')),
            matching: find.byWidgetPredicate(
              (w) =>
                  w is CupertinoButton ||
                  w is GestureDetector && w.onTap != null,
            ),
          ),
        )
        .evaluate()
        .isNotEmpty;
    expect(_rowLabels.where(tappable), ['Độ dài mật khẩu']);
  });

  testWidgets('ux_dr34_ux_dr23_vertical_rhythm_and_insets', (tester) async {
    usePhoneView(tester);
    // Font test rộng 24 mỗi ký tự: 8 ký tự mới vừa một dòng.
    await openGenerator(
      tester,
      criteria: GenSettings.defaults.copyWith(length: 8),
    );

    final nav = tester.getRect(_nav);
    final password = tester.getRect(passwordFinder);
    final copy = tester.getRect(
      find.descendant(of: _screen, matching: find.byType(PakPrimaryButton)),
    );
    expect(password.height, moreOrLessEquals(30));
    expect(password.center.dy - nav.bottom, moreOrLessEquals(80));
    expect(copy.top - nav.bottom, moreOrLessEquals(164));
    expect(copy.height, PakSpacing.buttonHeight);
    expect(copy.left, PakSpacing.buttonInsetGenerator);
    expect(nav.right - copy.right, PakSpacing.buttonInsetGenerator);

    // Cụm mật khẩu + khe 10 + icon 22 nằm giữa màn; vùng chạm 44.
    final icon = tester.getRect(
      find.descendant(of: refreshFinder, matching: find.byType(Icon)),
    );
    expect(icon.left - password.right, moreOrLessEquals(10));
    expect(
      (password.left + icon.right) / 2,
      moreOrLessEquals(nav.center.dx, epsilon: 0.01),
    );
    expect(tester.getSize(refreshFinder), const Size.square(44));

    // Nhóm 1 cách nút 60 (cộng hairline), nhóm 2 cách nhóm 1 đúng 35.
    const hair = 1 / 3;
    final length = tester.getRect(lengthRowFinder);
    expect(length.top - copy.bottom, moreOrLessEquals(60 + hair));
    expect(length.height, PakSpacing.rowHeight);
    final digits = tester.getRect(
      find.byKey(const ValueKey('generator.digits')),
    );
    final special = tester.getRect(
      find.byKey(const ValueKey('generator.special')),
    );
    expect(special.top - digits.bottom, moreOrLessEquals(35 + 2 * hair));

    // Track 51 nằm giữa khung công tắc 59, cách mép màn 10.
    final toggle = tester.getRect(switchOf('upper'));
    expect(toggle.width, 59);
    expect(nav.right - (toggle.right - (59 - 51) / 2), moreOrLessEquals(10));

    // Nhãn mọi hàng thụt 16.
    for (final label in _rowLabels) {
      expect(
        tester.getTopLeft(find.text(label)).dx,
        PakSpacing.cellInset,
        reason: label,
      );
    }
  });

  for (final appearance in [Appearance.light, Appearance.dark]) {
    testWidgets('ux_dr22_ux_dr01_group_separators_${appearance.name}', (
      tester,
    ) async {
      usePhoneView(tester);
      await openGenerator(tester, appearance: appearance);

      final color = appearance == Appearance.dark
          ? PakColors.separator.darkColor
          : PakColors.separator.color;
      final lines = find.descendant(
        of: find.byKey(const ValueKey('generator.scroll')),
        matching: find.byWidgetPredicate(
          (w) => w is ColoredBox && w.color.toARGB32() == color.toARGB32(),
        ),
      );
      final rects = [
        for (final element in lines.evaluate())
          tester.getRect(find.byElementPredicate((e) => e == element)),
      ];
      // Đầu và cuối nhóm chạy hết bề ngang, giữa hai hàng thụt 16.
      const inset = PakSpacing.cellInset;
      expect(rects.map((r) => r.left), [
        ...[0, inset, inset, inset, 0],
        ...[0, inset, 0],
      ]);
      for (final rect in rects) {
        expect(rect.right, 390);
        expect(rect.height, moreOrLessEquals(1 / 3));
      }
    });
  }

  testWidgets('ux_dr34_max_text_scale_on_narrow_screen', (tester) async {
    usePhoneView(tester);
    await openGenerator(
      tester,
      criteria: GenSettings.defaults.copyWith(length: genLengthMax),
    );
    tester.view.physicalSize = const Size(960, 1704);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Hàng bộ ký tự xuống dòng mà chữ vẫn cách đường kẻ trên và dưới.
    final text = find.text(genSpecialChars);
    await tester.ensureVisible(text);
    await tester.pumpAndSettle();
    final row = tester.getRect(
      find.ancestor(of: text, matching: find.byType(ConstrainedBox)).first,
    );
    final label = tester.getRect(text);
    expect(label.height, greaterThan(2 * 22 * 1.3 - 1));
    expect(label.top - row.top, moreOrLessEquals(11));
    expect(row.bottom - label.bottom, moreOrLessEquals(11));
    expect(tester.takeException(), isNull);
  });

  testWidgets('ux_dr49_tablet_column_is_centered_at_672', (tester) async {
    useTabletView(tester);
    await openGenerator(tester);

    final screen = tester.getRect(_screen);
    final row = tester.getRect(lengthRowFinder);
    expect(row.width, PakSpacing.contentMaxTablet);
    expect(row.center.dx, moreOrLessEquals(screen.center.dx));
  });

  testWidgets('fr27_fr35_opens_with_password_matching_saved_criteria', (
    tester,
  ) async {
    usePhoneView(tester);
    await openGenerator(
      tester,
      criteria: const GenSettings(
        length: 24,
        upper: false,
        lower: false,
        digits: true,
        special: false,
      ),
    );

    expect(shownPassword(tester), matches(RegExp(r'^[0-9]{24}$')));
    expect(shownLength(tester), '24');
    expect(tester.widget<CupertinoSwitch>(switchOf('upper')).value, isFalse);
    expect(tester.widget<CupertinoSwitch>(switchOf('lower')).value, isFalse);
    expect(tester.widget<CupertinoSwitch>(switchOf('digits')).value, isTrue);
    expect(tester.widget<CupertinoSwitch>(switchOf('special')).value, isFalse);

    final secret = tester.widget<SecretText>(passwordFinder);
    expect(secret.password, isTrue);
    expect(secret.style, PakTextStyles.passwordDisplay);
  });

  testWidgets('fr27_without_service_no_password_copy_disabled', (tester) async {
    usePhoneView(tester);
    await openGenerator(tester, withService: false);

    expect(passwordFinder, findsNothing);
    final copy = tester.widget<PakPrimaryButton>(
      find.descendant(of: _screen, matching: find.byType(PakPrimaryButton)),
    );
    expect(copy.onPressed, isNull);

    await tester.tap(refreshFinder);
    await tester.tap(lengthRowFinder);
    await tester.tap(switchOf('upper'));
    await tester.pumpAndSettle();
    expect(find.byType(LengthPicker), findsNothing);
    expect(tester.widget<CupertinoSwitch>(switchOf('upper')).value, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('fr31_refresh_generates_new_password_same_criteria', (
    tester,
  ) async {
    usePhoneView(tester);
    final h = await openGenerator(tester);
    final before = shownPassword(tester);

    await tester.tap(refreshFinder);
    await tester.pump();

    expect(shownPassword(tester), isNot(before));
    expect(shownPassword(tester), hasLength(16));
    expect(h.saved, GenSettings.defaults);
    await tester.pumpAndSettle();
  });

  testWidgets('fr30_fr31_fr35_each_switch_regenerates_and_saves', (
    tester,
  ) async {
    usePhoneView(tester);
    final h = await openGenerator(tester);
    const d = GenSettings.defaults;
    final steps = <(String, GenSettings, RegExp)>[
      ('special', d.copyWith(special: false), RegExp(r'^[A-Za-z0-9]{16}$')),
      (
        'digits',
        d.copyWith(special: false, digits: false),
        RegExp(r'^[A-Za-z]{16}$'),
      ),
      (
        'lower',
        d.copyWith(special: false, digits: false, lower: false),
        RegExp(r'^[A-Z]{16}$'),
      ),
      // Tắt cả 4: chỉ chữ thường, không chặn.
      (
        'upper',
        d.copyWith(special: false, digits: false, lower: false, upper: false),
        RegExp(r'^[a-z]{16}$'),
      ),
      // Bật lại.
      (
        'digits',
        d.copyWith(special: false, lower: false, upper: false),
        RegExp(r'^[0-9]{16}$'),
      ),
    ];
    for (final (field, saved, pattern) in steps) {
      final before = shownPassword(tester);
      await tester.ensureVisible(switchOf(field));
      await tester.tap(switchOf(field));
      await tester.pumpAndSettle();

      expect(h.saved, saved, reason: field);
      expect(shownPassword(tester), isNot(before), reason: field);
      expect(shownPassword(tester), matches(pattern), reason: field);
    }
  });

  testWidgets('fr64_ux_dr47_copy_writes_shown_password_and_toasts', (
    tester,
  ) async {
    usePhoneView(tester);
    final h = await openGenerator(tester);
    final password = shownPassword(tester);

    await tester.tap(find.text('Copy'));
    await tester.pump();

    expect(h.clipboard.copies.single.value, password);
    expect(_toast, findsOneWidget);
    expect(find.text('Đã copy'), findsOneWidget);
    expect(shownPassword(tester), password);
    await tester.pumpAndSettle();
  });

  testWidgets('fr64_copy_failed_is_silent_and_keeps_password', (tester) async {
    usePhoneView(tester);
    final h = await openGenerator(tester);
    final password = shownPassword(tester);
    h.clipboard.copyError = StateError('native lỗi');

    await tester.tap(find.text('Copy'));
    // Không `pumpAndSettle`: nó chờ qua cả lúc toast tự tắt.
    await tester.pump();

    expect(h.clipboard.copies, hasLength(1));
    expect(_toast, findsNothing);
    expect(shownPassword(tester), password);
    await tester.pumpAndSettle();
  });

  testWidgets('ad22_lock_while_copy_in_flight_no_toast_no_error', (
    tester,
  ) async {
    usePhoneView(tester);
    final h = await openGenerator(tester);
    final hold = h.clipboard.copyHold = Completer<void>();
    await tester.tap(find.text('Copy'));
    await tester.pump();
    expect(h.clipboard.copies, hasLength(1));

    await h.gate.controller.lock();
    await tester.pump();
    expect(find.byType(LoginScreen), findsOneWidget);
    hold.complete();
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(_toast, findsNothing);
    await tester.pumpAndSettle();
  });

  testWidgets('fr33_99_chars_wrap_push_content_down_and_scroll', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(320, 568)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await openGenerator(
      tester,
      criteria: GenSettings.defaults.copyWith(length: 99),
    );

    expect(tester.takeException(), isNull);
    expect(shownPassword(tester), hasLength(99));
    final nav = tester.getRect(_nav);
    final password = tester.getRect(passwordFinder);
    expect(password.height, greaterThan(60));
    expect(password.left, greaterThanOrEqualTo(PakSpacing.margin - 0.01));
    expect(password.top - nav.bottom, moreOrLessEquals(65));
    final paragraph = tester.renderObject<RenderParagraph>(
      find.descendant(of: passwordFinder, matching: find.byType(RichText)),
    );
    expect(paragraph.textAlign, TextAlign.center);
    expect(paragraph.didExceedMaxLines, isFalse);
    final copy = tester.getRect(
      find.descendant(of: _screen, matching: find.byType(PakPrimaryButton)),
    );
    expect(copy.top - password.bottom, moreOrLessEquals(69));

    // Hàng cuối nằm ngoài màn, cuộn tới được.
    final last = find.text(genSpecialChars);
    final tabBar = tester.getRect(find.byType(CupertinoTabBar));
    expect(tester.getRect(last).top, greaterThan(tabBar.top));
    await tester.drag(
      find.byKey(const ValueKey('generator.scroll')),
      const Offset(0, -2000),
    );
    await tester.pumpAndSettle();
    expect(tester.getRect(last).bottom, lessThan(tabBar.top));
  });

  testWidgets('ad22_password_survives_tab_switch_not_lock', (tester) async {
    usePhoneView(tester);
    final h = await openGenerator(tester);
    final password = shownPassword(tester);

    await tapTab(tester, 'Cài đặt');
    await tapTab(tester, 'Tạo mật khẩu');
    expect(shownPassword(tester), password);

    await h.gate.controller.lock();
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(SecretText, skipOffstage: false), findsNothing);

    await tester.enterText(find.byType(EditableText), validPassword);
    await tester.pump();
    await tester.tap(find.byType(PakPrimaryButton));
    await tester.pump();
    h.service.completeUnlock(UnlockSuccess(fakeSession()));
    await tester.pumpAndSettle();
    await tapTab(tester, 'Tạo mật khẩu');
    expect(shownPassword(tester), hasLength(16));
    expect(shownPassword(tester), isNot(password));
  });

  testWidgets('nfr14_english_labels', (tester) async {
    usePhoneView(tester);
    await openGenerator(tester, language: AppLanguage.en);

    for (final label in [
      'Password Generator',
      'Password Length',
      'Uppercase Letters (A–Z)',
      'Lowercase Letters (a–z)',
      'Digits (0–9)',
      'Special Characters',
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    await openPicker(tester);
    expect(find.text('Done'), findsOneWidget);
  });

  testWidgets('fr27_semantics_of_controls', (tester) async {
    final handle = tester.ensureSemantics();
    usePhoneView(tester);
    await openGenerator(tester);

    expect(
      tester.getSemantics(refreshFinder),
      isSemantics(
        label: 'Tạo mật khẩu khác',
        isButton: true,
        isEnabled: true,
        hasTapAction: true,
      ),
    );
    expect(
      tester.getSemantics(lengthRowFinder),
      isSemantics(
        label: 'Độ dài mật khẩu',
        value: '16',
        isButton: true,
        hasTapAction: true,
      ),
    );
    expect(
      tester.getSemantics(switchOf('upper')),
      isSemantics(label: 'Chữ hoa (A–Z)', isToggled: true, hasTapAction: true),
    );

    // Hành động trợ năng của refresh sinh mật khẩu mới thật.
    final before = shownPassword(tester);
    tester.semantics.tap(find.semantics.byLabel('Tạo mật khẩu khác'));
    await tester.pumpAndSettle();
    expect(shownPassword(tester), isNot(before));
    handle.dispose();
  });

  testWidgets('nfr13_ux_dr01_dark_colors', (tester) async {
    usePhoneView(tester);
    await openGenerator(tester, appearance: Appearance.dark);

    int dark(CupertinoDynamicColor c) => c.darkColor.toARGB32();
    for (final label in _rowLabels) {
      expect(
        renderedTextColor(tester, label),
        dark(PakColors.inkPrimary),
        reason: label,
      );
    }
    expect(renderedTextColor(tester, '16'), dark(PakColors.inkSecondary));
    expect(renderedTextColor(tester, 'Copy'), dark(PakColors.onAccent));

    // Từng loại ký tự của mật khẩu.
    final colors = <int>{};
    tester
        .renderObject<RenderParagraph>(
          find.descendant(of: passwordFinder, matching: find.byType(RichText)),
        )
        .text
        .visitChildren((span) {
          if (span is TextSpan && span.text != null) {
            colors.add(span.style!.color!.toARGB32());
          }
          return true;
        });
    expect(colors, {
      dark(PakColors.pwLetter),
      dark(PakColors.pwDigit),
      dark(PakColors.pwSymbol),
    });

    final history = tester.widget<CustomPaint>(
      find.descendant(
        of: find.byType(HistoryIcon),
        matching: find.byType(CustomPaint),
      ),
    );
    expect(
      (history.painter! as HistoryIconPainter).color.toARGB32(),
      dark(PakColors.inkPrimary),
    );
    // Vòng, mũi tên cùng kim đồng hồ, và bốn chấm đều được vẽ.
    final ink = PakColors.inkPrimary.darkColor;
    expect(
      tester.renderObject(
        find.descendant(
          of: find.byType(HistoryIcon),
          matching: find.byType(CustomPaint),
        ),
      ),
      paints
        ..arc(color: ink, style: PaintingStyle.stroke)
        ..path(color: ink, style: PaintingStyle.stroke)
        ..circle(color: ink)
        ..circle(color: ink)
        ..circle(color: ink)
        ..circle(color: ink),
    );
    final chevron = tester.widget<Icon>(
      find.descendant(of: lengthRowFinder, matching: find.byType(Icon)),
    );
    expect(chevron.color!.toARGB32(), dark(PakColors.inkSecondary));
    final refresh = tester.widget<Icon>(
      find.descendant(of: refreshFinder, matching: find.byType(Icon)),
    );
    expect(refresh.color!.toARGB32(), dark(PakColors.accent));
    final toggle = tester.widget<CupertinoSwitch>(switchOf('upper'));
    expect(toggle.activeTrackColor!.toARGB32(), dark(PakColors.accent));
    expect(toggle.inactiveTrackColor!.toARGB32(), dark(PakColors.track));
    final scaffold = tester.widget<CupertinoPageScaffold>(
      find.descendant(
        of: _screen,
        matching: find.byType(CupertinoPageScaffold),
      ),
    );
    expect(scaffold.backgroundColor!.toARGB32(), dark(PakColors.surfaceBase));
  });
}
