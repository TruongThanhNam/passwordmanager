import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pak_manager/core/model/settings.dart';
import 'package:pak_manager/core/model/vault_card.dart';
import 'package:pak_manager/features/auth/login_screen.dart';
import 'package:pak_manager/features/cards/card_form_sheet.dart';
import 'package:pak_manager/features/cards/card_tile.dart';
import 'package:pak_manager/features/cards/cards_screen.dart';
import 'package:pak_manager/features/shared/home_shell.dart';
import 'package:pak_manager/features/shared/secret_text.dart';
import 'package:pak_manager/features/shared/session_gate.dart';
import 'package:pak_manager/features/shared/theme/pak_colors.dart';
import 'package:pak_manager/features/shared/theme/pak_radius.dart';
import 'package:pak_manager/features/shared/theme/pak_spacing.dart';
import 'package:pak_manager/features/shared/theme/pak_text_styles.dart';
import 'package:pak_manager/features/shared/toast_host.dart';
import 'package:pak_manager/services/clipboard_service.dart';
import 'package:pak_manager/services/session_controller.dart';

import '../../support/account_fakes.dart';
import '../../support/port_fakes.dart';

// Story 3.3: Copy trên credential-card, toast S28 (FR-64, FR-65, UX-DR9,
// UX-DR47).

const _card = VaultCard(
  id: 'cccccccc-0000-4000-8000-000000000001',
  title: 'Facebook',
  username: 'chi.lan@example.com',
  password: 'Fake-Pass-Hidden-1',
  note: '',
  createdAt: 1000,
);

const _copied = 'Đã copy';

final Finder _toast = find.byKey(const ValueKey('toast'));
final Finder _copyUsername = find.byKey(const ValueKey('card.copyUsername'));
final Finder _copyPassword = find.byKey(const ValueKey('card.copyPassword'));

/// Port clipboard giả của lần [_enter] gần nhất.
late FakeClipboardPort _port;

/// Vào tab Quản lý mật khẩu với một card và `ClipboardService` thật trên
/// port giả; khóa ở tiền cảnh gọi `clearIfOurs`.
Future<SessionGateState> _enter(
  WidgetTester tester, {
  Appearance appearance = Appearance.light,
  List<VaultCard> cards = const [_card],
}) async {
  usePhoneView(tester);
  _port = FakeClipboardPort();
  final clipboard = ClipboardService(
    _port,
    FakeClock(),
    CountingRandom(),
    timerFactory: FakeTimers().create,
  );
  final service = FakeAccountService();
  await pumpGateApp(
    tester,
    service: service,
    appearance: appearance,
    clipboard: clipboard,
    controllerFactory: () =>
        SessionController(clearClipboardIfOurs: clipboard.clearIfOurs),
  );
  await createAndEnterShell(
    tester,
    service,
    fakeSession(null, FakeCardStore(), cards),
  );
  return tester.state<SessionGateState>(find.byType(SessionGate));
}

double _opacity(WidgetTester tester) => tester
    .widget<FadeTransition>(
      find.ancestor(of: _toast, matching: find.byType(FadeTransition)),
    )
    .opacity
    .value;

BoxDecoration _toastDecoration(WidgetTester tester) =>
    tester
            .widget<DecoratedBox>(
              find.descendant(of: _toast, matching: find.byType(DecoratedBox)),
            )
            .decoration
        as BoxDecoration;

void main() {
  testWidgets('fr64_ux_dr47_copy_username_writes_value_and_shows_toast', (
    tester,
  ) async {
    await _enter(tester);

    await tester.tap(_copyUsername);
    await tester.pump();

    expect(_port.copies.single.value, _card.username);
    expect(
      _port.copies.single.expireMs,
      const Duration(minutes: 3).inMilliseconds,
    );
    expect(find.text(_copied), findsOneWidget);
  });

  testWidgets('fr64_copy_hidden_password_copies_original_and_stays_hidden', (
    tester,
  ) async {
    await _enter(tester);

    await tester.tap(_copyPassword);
    await tester.pump();

    expect(_port.copies.single.value, _card.password);
    expect(find.text(_copied), findsOneWidget);
    // Mật khẩu vẫn ẩn: không có SecretText dạng mật khẩu nào.
    expect(
      find.byWidgetPredicate((w) => w is SecretText && w.password),
      findsNothing,
    );
    expect(find.text(cardHiddenPassword), findsOneWidget);
    await tester.pumpAndSettle();
  });

  testWidgets('fr64_copy_failed_shows_no_toast', (tester) async {
    await _enter(tester);
    _port.copyError = StateError('native lỗi');

    await tester.tap(_copyPassword);
    await tester.pump();

    expect(_toast, findsNothing);
    expect(find.text(_copied), findsNothing);
  });

  testWidgets('fr64_ux_dr06_copy_buttons_geometry_accent_and_label', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _enter(tester);

    final tile = tester.getRect(find.byType(CardTile));
    for (final button in [_copyUsername, _copyPassword]) {
      final rect = tester.getRect(button);
      expect(rect.size, const Size.square(PakSpacing.touchIcon));
      expect(rect.right, moreOrLessEquals(tile.right));
      final icon = tester.widget<Icon>(
        find.descendant(of: button, matching: find.byType(Icon)),
      );
      expect(icon.icon, CupertinoIcons.doc_on_doc);
      expect(icon.size, cardIconSize);
      expect(icon.color!.toARGB32(), PakColors.accent.color.toARGB32());
    }
    // Hàng Mật khẩu: nút mắt bên trái nút Copy.
    final eye = tester.getRect(find.byKey(const ValueKey('card.reveal')));
    expect(eye.right, moreOrLessEquals(tester.getRect(_copyPassword).left));
    expect(find.bySemanticsLabel('Copy'), findsNWidgets(2));
    handle.dispose();
  });

  testWidgets('ux_dr09_toast_shape_position_and_live_region', (tester) async {
    final handle = tester.ensureSemantics();
    await _enter(tester);

    await tester.tap(_copyUsername);
    await tester.pump();

    final toast = tester.getRect(_toast);
    final tabBar = tester.getRect(find.byType(CupertinoTabBar));
    final screen = tester.getRect(find.byType(HomeShell));
    // Đáy cách mép trên tab bar 16, căn giữa ngang.
    expect(toast.bottom, moreOrLessEquals(tabBar.top - PakSpacing.margin));
    expect(toast.center.dx, moreOrLessEquals(screen.center.dx));
    // Đệm 8×16 quanh một dòng subhead-emphasis (line 20).
    final text = tester.getRect(find.text(_copied));
    expect(text.top - toast.top, moreOrLessEquals(8));
    expect(text.left - toast.left, moreOrLessEquals(16));
    expect(toast.height, moreOrLessEquals(36));

    final decoration = _toastDecoration(tester);
    expect(decoration.color!.toARGB32(), PakColors.toastBg.color.toARGB32());
    expect(decoration.borderRadius, BorderRadius.circular(PakRadius.full));
    final style = tester
        .widget<DefaultTextStyle>(
          find
              .ancestor(
                of: find.text(_copied),
                matching: find.byType(DefaultTextStyle),
              )
              .first,
        )
        .style;
    expect(style.fontSize, PakTextStyles.subheadEmphasis.fontSize);
    expect(style.fontWeight, PakTextStyles.subheadEmphasis.fontWeight);
    expect(style.color!.toARGB32(), PakColors.toastInk.color.toARGB32());

    expect(
      tester.getSemantics(_toast),
      matchesSemantics(label: _copied, isLiveRegion: true),
    );
    handle.dispose();
    await tester.pumpAndSettle();
  });

  testWidgets('ux_dr09_toast_sits_above_keyboard', (tester) async {
    await _enter(tester);
    // Bàn phím cao 300 (cao hơn tab bar).
    tester.view.viewInsets = FakeViewPadding(
      bottom: 300 * tester.view.devicePixelRatio,
    );
    addTearDown(tester.view.resetViewInsets);
    await tester.pump();

    await tester.tap(_copyUsername);
    await tester.pump();

    final screen = tester.getRect(find.byType(HomeShell));
    expect(
      tester.getRect(_toast).bottom,
      moreOrLessEquals(screen.bottom - 300 - PakSpacing.margin),
    );
    await tester.pumpAndSettle();
  });

  testWidgets('ux_dr09_ux_dr01_toast_resolves_dark_colors', (tester) async {
    await _enter(tester, appearance: Appearance.dark);

    await tester.tap(_copyUsername);
    await tester.pump();

    expect(
      _toastDecoration(tester).color!.toARGB32(),
      PakColors.toastBg.darkColor.toARGB32(),
    );
    final style = tester
        .widget<DefaultTextStyle>(
          find
              .ancestor(
                of: find.text(_copied),
                matching: find.byType(DefaultTextStyle),
              )
              .first,
        )
        .style;
    expect(style.color!.toARGB32(), PakColors.toastInk.darkColor.toARGB32());
    await tester.pumpAndSettle();
  });

  testWidgets('ux_dr09_toast_holds_1_5s_then_fades_out', (tester) async {
    await _enter(tester);

    await tester.tap(_copyUsername);
    await tester.pump();
    await tester.pump(toastHold - const Duration(milliseconds: 1));
    expect(_opacity(tester), 1);

    await tester.pump(toastFade ~/ 2);
    expect(_opacity(tester), allOf(greaterThan(0), lessThan(1)));

    await tester.pump(toastFade);
    await tester.pump();
    expect(_toast, findsNothing);
  });

  testWidgets('ux_dr09_second_toast_replaces_first_and_restarts_timer', (
    tester,
  ) async {
    await _enter(tester);

    await tester.tap(_copyUsername);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1000));
    await tester.tap(_copyPassword);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1000));

    // 2 giây sau toast đầu vẫn hiện rõ: hẹn giờ đã tính lại từ lần thứ hai.
    expect(_toast, findsOneWidget);
    expect(find.text(_copied), findsOneWidget);
    expect(_opacity(tester), 1);
    expect(_port.copies, hasLength(2));

    await tester.pump(toastHold + toastFade);
    await tester.pump();
    expect(_toast, findsNothing);
  });

  testWidgets('ux_dr09_toast_shows_above_open_sheet_and_lets_taps_through', (
    tester,
  ) async {
    await _enter(tester);
    await tester.tap(find.byType(NewCardButton));
    await tester.pumpAndSettle();
    expect(find.byType(CardFormSheet), findsOneWidget);

    ProviderScope.containerOf(tester.element(find.byType(CardFormSheet)))
        .read(toastProvider)
        .show(_copied);
    await tester.pump();

    expect(_toast, findsOneWidget);
    // Toast nằm ngoài navigator gốc của phiên, nên trên mọi route.
    expect(
      find.ancestor(of: _toast, matching: find.byType(Navigator)),
      findsNothing,
    );
    expect(
      find.ancestor(of: _toast, matching: find.byType(IgnorePointer)),
      findsWidgets,
    );
    // Chạm vào vùng toast: hit test rơi xuống sheet, không trúng toast.
    final center = tester.getCenter(_toast);
    final toastBox = tester.renderObject(_toast);
    final path = tester.hitTestOnBinding(center).path.map((e) => e.target);
    expect(path, isNot(contains(toastBox)));
    expect(path, contains(tester.renderObject(find.byType(CardFormSheet))));
    await tester.pumpAndSettle();
  });

  testWidgets('ux_dr09_ad22_lock_removes_toast', (tester) async {
    final gate = await _enter(tester);
    await tester.tap(_copyPassword);
    await tester.pump();
    expect(_toast, findsOneWidget);
    final nonce = _port.copies.single.nonce;

    await gate.controller.lock();
    await tester.pump();

    expect(_toast, findsNothing);
    expect(find.text(_copied), findsNothing);
    expect(find.byType(LoginScreen), findsOneWidget);
    // Khóa ở tiền cảnh xóa clipboard của app.
    expect(_port.clears, [nonce]);
    await tester.pumpAndSettle();
  });

  // UJ-1: tìm → copy tên đăng nhập → sang app khác → quay lại → copy mật
  // khẩu. Card đích không đứng đầu danh sách chưa lọc.
  testWidgets('uj01_fr19_fr64_copy_after_search_copies_the_shown_card', (
    tester,
  ) async {
    const other = VaultCard(
      id: 'cccccccc-0000-4000-8000-000000000002',
      title: 'Ngân hàng',
      username: 'khac@example.com',
      password: 'Fake-Pass-Other',
      note: '',
      createdAt: 2000,
    );
    await _enter(tester, cards: const [other, _card]);
    await tester.enterText(find.byKey(const ValueKey('cards.search')), 'face');
    await tester.pump();
    expect(find.byType(CardTile), findsOneWidget);

    await tester.tap(_copyUsername);
    await tester.pumpAndSettle();
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(find.byType(CardTile), findsOneWidget);
    await tester.tap(_copyPassword);
    await tester.pumpAndSettle();

    expect(_port.copies.map((c) => c.value), [_card.username, _card.password]);
  });
}
