import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pak_manager/core/model/settings.dart';
import 'package:pak_manager/core/model/vault_card.dart';
import 'package:pak_manager/features/auth/create_account_screen.dart';
import 'package:pak_manager/features/auth/login_screen.dart';
import 'package:pak_manager/features/auth/wiping_screen.dart';
import 'package:pak_manager/features/shared/home_shell.dart';
import 'package:pak_manager/features/shared/icons/tab_icons.dart';
import 'package:pak_manager/features/shared/pak_buttons.dart';
import 'package:pak_manager/features/shared/secret_field.dart';
import 'package:pak_manager/features/shared/secret_text.dart';
import 'package:pak_manager/features/shared/session_gate.dart';
import 'package:pak_manager/features/shared/theme/pak_colors.dart';
import 'package:pak_manager/services/account_service.dart';
import 'package:pak_manager/services/clipboard_service.dart';
import 'package:pak_manager/services/session_controller.dart';

import '../../support/account_fakes.dart';
import '../../support/port_fakes.dart';

/// Gõ hai ô S2 hợp lệ, bấm tạo, rồi trả [result] từ dịch vụ giả.
Future<void> _createWith(
  WidgetTester tester,
  FakeAccountService service,
  CreateResult result,
) async {
  await tester.enterText(
    find.byKey(const ValueKey('create.field.main')),
    validPassword,
  );
  await tester.enterText(
    find.byKey(const ValueKey('create.field.confirm')),
    validPassword,
  );
  await tester.pump();
  await tester.tap(find.byType(PakPrimaryButton));
  await tester.pump();
  service.completeCreate(result);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('fr01_fr10_s1_shows_title_and_only_create_button', (
    tester,
  ) async {
    await pumpGateApp(tester, service: FakeAccountService());

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text('PAK Manager'), findsOneWidget);
    expect(find.text('Tạo tài khoản'), findsOneWidget);
    // Đúng một nút, không ô mật khẩu, không "Quên mật khẩu"/gợi ý/câu hỏi.
    expect(find.byType(PakPrimaryButton), findsOneWidget);
    expect(find.byType(CupertinoButton), findsOneWidget);
    expect(find.byType(SecretField), findsNothing);
    expect(find.byType(CupertinoNavigationBar), findsNothing);
    final texts = tester
        .widgetList<Text>(find.byType(Text))
        .map((t) => t.data)
        .toList();
    expect(texts, ['PAK Manager', 'Tạo tài khoản']);
  });

  testWidgets('ux_dr31_s1_button_sits_48_below_title', (tester) async {
    await pumpGateApp(tester, service: FakeAccountService());

    final title = tester.getRect(find.text('PAK Manager'));
    final button = tester.getRect(find.byType(PakPrimaryButton));
    expect(button.top - title.bottom, 48);
    expect(button.height, 48);
    // Lề ngang 16 trong cột nội dung (tên app phủ hết bề ngang cột).
    expect(button.left - title.left, 16);
    expect(title.right - button.right, 16);
  });

  testWidgets('fr03_has_account_shows_s3_with_field_and_login_button', (
    tester,
  ) async {
    await pumpGateApp(
      tester,
      bootstrap: const BootstrapHasAccount(),
      service: FakeAccountService(),
    );

    expect(find.text('PAK Manager'), findsOneWidget);
    expect(find.byType(SecretField), findsOneWidget);
    expect(find.text('Đăng nhập'), findsOneWidget);
    expect(find.text('Tạo tài khoản'), findsNothing);
    expect(
      tester.widget<LoginScreen>(find.byType(LoginScreen)).hasAccount,
      isTrue,
    );
  });

  testWidgets('fr03_ad23_unlock_success_replaces_s3_with_shell_tab_0', (
    tester,
  ) async {
    final service = FakeAccountService();
    await pumpGateApp(
      tester,
      bootstrap: const BootstrapHasAccount(),
      service: service,
    );
    final gate = tester.state<SessionGateState>(find.byType(SessionGate));
    final controller = tester
        .widget<SecretField>(find.byType(SecretField))
        .controller;

    await tester.enterText(find.byType(SecretField), validPassword);
    await tester.pump();
    await tester.tap(find.byType(PakPrimaryButton));
    await tester.pump();
    final session = fakeSession();
    service.completeUnlock(UnlockSuccess(session));
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsNothing);
    expect(find.byType(SecretField), findsNothing);
    expect(controller.text, isEmpty);
    expect(gate.epoch, 1);
    expect(gate.session, same(session));
    expect(find.byType(CupertinoTabScaffold), findsOneWidget);
    expect(
      tester.widget<CupertinoTabBar>(find.byType(CupertinoTabBar)).currentIndex,
      0,
    );
  });

  testWidgets('ad22_unlock_finishing_after_tree_is_gone_disposes_session', (
    tester,
  ) async {
    final service = FakeAccountService();
    await pumpGateApp(
      tester,
      bootstrap: const BootstrapHasAccount(),
      service: service,
    );
    await tester.enterText(find.byType(SecretField), validPassword);
    await tester.pump();
    await tester.tap(find.byType(PakPrimaryButton));
    await tester.pump();
    expect(service.unlockCalls, hasLength(1));

    await tester.pumpWidget(const SizedBox.shrink());
    final dek = FakeSecureKey();
    service.completeUnlock(UnlockSuccess(fakeSession(dek)));
    await tester.pump();
    expect(dek.disposed, isTrue);
  });

  testWidgets('ad11_unavailable_storage_disables_create_and_explains', (
    tester,
  ) async {
    await pumpGateApp(
      tester,
      bootstrap: const BootstrapUnavailable(),
      withPolicy: false,
    );

    final button = tester.widget<PakPrimaryButton>(
      find.byType(PakPrimaryButton),
    );
    expect(button.onPressed, isNull);
    expect(
      find.text('Không mở được dữ liệu của app. Hãy khởi động lại app.'),
      findsOneWidget,
    );
    await tester.tap(find.byType(PakPrimaryButton));
    await tester.pumpAndSettle();
    expect(find.byType(CreateAccountScreen), findsNothing);
  });

  testWidgets('ux_dr32_s1_pushes_s2_with_back_chevron_only', (tester) async {
    await pumpGateApp(tester, service: FakeAccountService());
    await openCreateScreen(tester);

    expect(find.byType(CreateAccountScreen), findsOneWidget);
    final nav = tester.widget<CupertinoNavigationBar>(
      find.byType(CupertinoNavigationBar),
    );
    expect(nav.previousPageTitle, isNull);
    expect(find.byType(CupertinoNavigationBarBackButton), findsOneWidget);
    // Nút back chỉ có chevron (glyph icon), không chữ: S1 không có tiêu đề.
    expect(
      find.descendant(
        of: find.byType(CupertinoNavigationBarBackButton),
        matching: find.textContaining(RegExp('[A-Za-zÀ-ỹ]')),
      ),
      findsNothing,
    );

    await tester.tap(find.byType(CupertinoNavigationBarBackButton));
    await tester.pumpAndSettle();
    expect(find.byType(CreateAccountScreen), findsNothing);
    expect(find.text('PAK Manager'), findsOneWidget);
  });

  testWidgets('ux_dr50_android_back_pops_s2_then_leaves_s1_to_os', (
    tester,
  ) async {
    await pumpGateApp(tester, service: FakeAccountService());
    await openCreateScreen(tester);

    expect(await tester.binding.handlePopRoute(), isTrue);
    await tester.pumpAndSettle();
    expect(find.byType(CreateAccountScreen), findsNothing);

    // Ở gốc: gate không giữ Back, để OS xử lý.
    final gate = tester.state<SessionGateState>(find.byType(SessionGate));
    expect(await gate.didPopRoute(), isFalse);
  });

  testWidgets('fr45_ad23_create_success_replaces_tree_with_three_tab_shell', (
    tester,
  ) async {
    final service = FakeAccountService();
    await pumpGateApp(tester, service: service);
    await openCreateScreen(tester);
    final gate = tester.state<SessionGateState>(find.byType(SessionGate));
    expect(gate.epoch, 0);

    final fields = tester
        .widgetList<SecretField>(find.byType(SecretField))
        .map((f) => f.controller)
        .toList();
    expect(fields, hasLength(2));

    final session = fakeSession();
    await _createWith(tester, service, CreateSuccess(session));

    // Cây cũ (S1, S2, mọi SecretField) đã bị gỡ; controller đã xóa.
    expect(find.byType(LoginScreen), findsNothing);
    expect(find.byType(CreateAccountScreen), findsNothing);
    expect(find.byType(SecretField), findsNothing);
    for (final controller in fields) {
      expect(controller.text, isEmpty);
    }
    expect(gate.epoch, 1);
    expect(gate.session, same(session));
    expect(
      find.ancestor(
        of: find.byType(HomeShell),
        matching: find.byKey(const ValueKey<int>(1)),
      ),
      findsOneWidget,
    );

    // Khung 3 tab, mặc định tab Quản lý mật khẩu.
    expect(find.byType(CupertinoTabScaffold), findsOneWidget);
    final bar = tester.widget<CupertinoTabBar>(find.byType(CupertinoTabBar));
    expect(bar.items.map((i) => i.label), [
      'Quản lý mật khẩu',
      'Tạo mật khẩu',
      'Cài đặt',
    ]);
    expect(bar.currentIndex, 0);
    expect(find.byType(CupertinoTabView), findsOneWidget);
    final title = tester.widget<CupertinoNavigationBar>(
      find.byType(CupertinoNavigationBar),
    );
    expect((title.middle! as Text).data, 'Quản lý mật khẩu');
  });

  testWidgets('fr45_each_tab_has_own_navigator_and_title', (tester) async {
    final service = FakeAccountService();
    await pumpGateApp(tester, service: service);
    await openCreateScreen(tester);
    await _createWith(tester, service, CreateSuccess(fakeSession()));

    await tester.tap(find.text('Tạo mật khẩu'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<CupertinoTabBar>(find.byType(CupertinoTabBar)).currentIndex,
      1,
    );
    // Tab 2 có tiêu đề `generator.title` (vi trùng nhãn tab).
    expect(
      find.byType(CupertinoTabView, skipOffstage: false),
      findsNWidgets(2),
    );

    await tester.tap(find.text('Cài đặt'));
    await tester.pumpAndSettle();
    expect(
      find.byType(CupertinoTabView, skipOffstage: false),
      findsNWidgets(3),
    );
    // Mỗi tab có navigator riêng, dưới navigator gốc của phiên.
    expect(find.byType(Navigator, skipOffstage: false), findsNWidgets(4));
  });

  testWidgets('ux_dr29_ux_dr06_tab_bar_visuals', (tester) async {
    final service = FakeAccountService();
    await pumpGateApp(tester, service: service);
    await openCreateScreen(tester);
    await _createWith(tester, service, CreateSuccess(fakeSession()));

    final bar = tester.widget<CupertinoTabBar>(find.byType(CupertinoTabBar));
    expect(bar.height, 49);
    expect(bar.iconSize, 26);
    expect(bar.backgroundColor, PakColors.surfaceToolbar);
    expect(bar.activeColor, PakColors.accent);
    expect(bar.inactiveColor, PakColors.inkTabInactive);
    expect(bar.border?.top.color, PakColors.separator);

    // Icon vẽ bằng CustomPainter theo màu IconTheme: tab chọn = accent.
    final painters = tester
        .widgetList<CustomPaint>(
          find.descendant(
            of: find.byType(PakTabIcon),
            matching: find.byType(CustomPaint),
          ),
        )
        .map((p) => p.painter! as PakTabIconPainter)
        .toList();
    expect(painters.map((p) => p.glyph), PakTabGlyph.values);
    expect(painters[0].color.toARGB32(), PakColors.accent.color.toARGB32());
    for (final inactive in painters.skip(1)) {
      expect(
        inactive.color.toARGB32(),
        PakColors.inkTabInactive.color.toARGB32(),
      );
    }
    for (final icon in find.byType(PakTabIcon).evaluate()) {
      expect(tester.getSize(find.byWidget(icon.widget)), const Size(26, 26));
    }
  });

  testWidgets('fr45_gate_disposes_session_with_tree', (tester) async {
    final service = FakeAccountService();
    await pumpGateApp(tester, service: service);
    await openCreateScreen(tester);
    final dek = FakeSecureKey();
    await _createWith(tester, service, CreateSuccess(fakeSession(dek)));
    expect(dek.disposed, isFalse);

    await tester.pumpWidget(const SizedBox.shrink());
    expect(dek.disposed, isTrue);
  });

  testWidgets('ad22_create_finishing_after_tree_is_gone_disposes_session', (
    tester,
  ) async {
    final service = FakeAccountService();
    await pumpGateApp(tester, service: service);
    await openCreateScreen(tester);
    await tester.enterText(
      find.byKey(const ValueKey('create.field.main')),
      validPassword,
    );
    await tester.enterText(
      find.byKey(const ValueKey('create.field.confirm')),
      validPassword,
    );
    await tester.pump();
    await tester.tap(find.byType(PakPrimaryButton));
    await tester.pump();
    expect(service.createCalls, hasLength(1));

    // Cây bị gỡ khi `create` còn treo; xong sau đó thì DEK vẫn phải bị hủy.
    await tester.pumpWidget(const SizedBox.shrink());
    final dek = FakeSecureKey();
    service.completeCreate(CreateSuccess(fakeSession(dek)));
    await tester.pump();
    expect(dek.disposed, isTrue);
  });

  testWidgets('ux_dr50_android_back_pops_page_inside_tab_first', (
    tester,
  ) async {
    final service = FakeAccountService();
    await pumpGateApp(tester, service: service);
    await openCreateScreen(tester);
    await _createWith(tester, service, CreateSuccess(fakeSession()));

    // Trang con trong tab (story 3.1 trở đi): Back lùi trong tab, không
    // thoát app.
    final tabNavigator = tester.state<NavigatorState>(
      find
          .descendant(
            of: find.byType(CupertinoTabView),
            matching: find.byType(Navigator),
          )
          .first,
    );
    unawaited(
      tabNavigator.push(
        CupertinoPageRoute<void>(builder: (_) => const Text('trang con')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('trang con'), findsOneWidget);

    final gate = tester.state<SessionGateState>(find.byType(SessionGate));
    expect(await gate.didPopRoute(), isTrue);
    await tester.pumpAndSettle();
    expect(find.text('trang con'), findsNothing);
    expect(find.byType(CupertinoTabScaffold), findsOneWidget);

    // Ở gốc của tab: để OS xử lý.
    expect(await gate.didPopRoute(), isFalse);
  });

  testWidgets('fr49_ad23_lock_vault_replaces_tree_with_s3', (tester) async {
    final service = FakeAccountService();
    await pumpGateApp(
      tester,
      bootstrap: const BootstrapHasAccount(),
      service: service,
    );
    final gate = tester.state<SessionGateState>(find.byType(SessionGate));
    await tester.enterText(find.byType(SecretField), validPassword);
    await tester.pump();
    await tester.tap(find.byType(PakPrimaryButton));
    await tester.pump();
    final dek = FakeSecureKey();
    service.completeUnlock(UnlockSuccess(fakeSession(dek)));
    await tester.pumpAndSettle();
    expect(gate.epoch, 1);
    expect(find.byType(ProviderScope), findsNWidgets(2));

    await tester.tap(find.text('Cài đặt'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Khóa Vault'));
    await tester.pumpAndSettle();

    expect(dek.disposed, isTrue);
    expect(gate.session, isNull);
    expect(gate.epoch, 2);
    expect(find.byType(HomeShell), findsNothing);
    expect(find.byType(CupertinoTabScaffold), findsNothing);
    // Scope của phiên đã bị gỡ, chỉ còn scope gốc.
    expect(find.byType(ProviderScope), findsOneWidget);
    // S3 mới: ô mật khẩu trống, không thông báo lý do, không dialog.
    expect(
      tester.widget<LoginScreen>(find.byType(LoginScreen)).hasAccount,
      isTrue,
    );
    final field = tester.widget<SecretField>(find.byType(SecretField));
    expect(field.controller.text, isEmpty);
    expect(find.byType(CupertinoAlertDialog), findsNothing);
    expect(find.text('Sai mật khẩu.'), findsNothing);
  });

  testWidgets('fr49_ux_dr43_lock_removes_open_dialog', (tester) async {
    final service = FakeAccountService();
    await pumpGateApp(tester, service: service);
    await createAndEnterShell(tester, service);
    final gate = tester.state<SessionGateState>(find.byType(SessionGate));

    final shellNavigator = tester.state<NavigatorState>(
      find.byType(Navigator).first,
    );
    unawaited(
      showCupertinoDialog<void>(
        context: shellNavigator.context,
        builder: (_) => const CupertinoAlertDialog(content: Text('hộp giả')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('hộp giả'), findsOneWidget);

    await gate.controller.lock();
    await tester.pumpAndSettle();

    expect(find.text('hộp giả'), findsNothing);
    expect(find.byType(CupertinoAlertDialog), findsNothing);
    expect(find.byType(SecretField), findsOneWidget);
  });

  testWidgets('fr49_session_from_s2_locks_to_s3_not_s1', (tester) async {
    final service = FakeAccountService();
    await pumpGateApp(tester, service: service);
    await createAndEnterShell(tester, service);
    final gate = tester.state<SessionGateState>(find.byType(SessionGate));
    expect(gate.epoch, 1);

    await tester.tap(find.text('Cài đặt'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Khóa Vault'));
    await tester.pumpAndSettle();

    expect(gate.epoch, 2);
    expect(
      tester.widget<LoginScreen>(find.byType(LoginScreen)).hasAccount,
      isTrue,
    );
    expect(find.text('Tạo tài khoản'), findsNothing);
    expect(find.byType(SecretField), findsOneWidget);
  });

  testWidgets('ad09_double_tap_lock_bumps_epoch_once', (tester) async {
    final service = FakeAccountService();
    await pumpGateApp(tester, service: service);
    await createAndEnterShell(tester, service);
    final gate = tester.state<SessionGateState>(find.byType(SessionGate));

    await tester.tap(find.text('Cài đặt'));
    await tester.pumpAndSettle();
    // Hai lần bấm thật trước khi cây kịp dựng lại.
    await tester.tap(find.text('Khóa Vault'));
    await tester.tap(find.text('Khóa Vault'), warnIfMissed: false);
    await tester.pumpAndSettle();

    expect(gate.epoch, 2);
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text('Khóa Vault'), findsNothing);
  });

  group('tự khóa theo vòng đời (FR-14/15/16)', () {
    late FakeClock clock;
    late FakeTimers timers;
    // `limits` được chụp một lần ở `enter` và một lần mỗi lần vào nền.
    late int limitReads;
    int backgroundCalls() => limitReads - 1;

    SessionController factory() => SessionController(
      clock: clock,
      timerFactory: timers.create,
      limits: () {
        limitReads++;
        return Settings.defaults;
      },
    );

    setUp(() {
      clock = FakeClock();
      timers = FakeTimers();
      limitReads = 0;
    });

    // Đi qua từng bước hợp lệ resumed ↔ inactive ↔ hidden ↔ paused.
    const chain = [
      AppLifecycleState.resumed,
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ];
    void lifecycle(WidgetTester tester, AppLifecycleState state) {
      var i = chain.indexOf(
        tester.binding.lifecycleState ?? AppLifecycleState.resumed,
      );
      final target = chain.indexOf(state);
      while (i != target) {
        i += target > i ? 1 : -1;
        tester.binding.handleAppLifecycleStateChanged(chain[i]);
      }
    }

    Future<void> enterShell(WidgetTester tester) async {
      final service = FakeAccountService();
      await pumpGateApp(tester, service: service, controllerFactory: factory);
      await createAndEnterShell(tester, service);
      addTearDown(() => lifecycle(tester, AppLifecycleState.resumed));
    }

    testWidgets('fr16_gate_built_while_inactive_is_foreground', (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await enterShell(tester);
      await tester.pump();
      expect(backgroundCalls(), 0);
      expect(timers.active.single.duration, const Duration(minutes: 10));
    });

    testWidgets('fr16_inactive_is_not_background', (tester) async {
      await enterShell(tester);
      lifecycle(tester, AppLifecycleState.inactive);
      lifecycle(tester, AppLifecycleState.resumed);
      await tester.pump();
      expect(backgroundCalls(), 0);
    });

    testWidgets('fr16_hidden_then_paused_marks_background_once', (
      tester,
    ) async {
      await enterShell(tester);
      lifecycle(tester, AppLifecycleState.hidden);
      lifecycle(tester, AppLifecycleState.paused);
      await tester.pump();
      expect(backgroundCalls(), 1);
      expect(timers.active.single.duration, const Duration(minutes: 3));
      lifecycle(tester, AppLifecycleState.resumed);
      await tester.pump();
      lifecycle(tester, AppLifecycleState.hidden);
      await tester.pump();
      expect(backgroundCalls(), 2);
    });

    testWidgets('fr14_late_resume_locks_to_s3', (tester) async {
      await enterShell(tester);
      lifecycle(tester, AppLifecycleState.hidden);
      await tester.pump();
      clock.advance(const Duration(minutes: 3));
      lifecycle(tester, AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.byType(HomeShell), findsNothing);
      expect(find.text('Đăng nhập'), findsOneWidget);
    });

    testWidgets('fr14_timely_resume_keeps_tab_and_route', (tester) async {
      await enterShell(tester);
      await tester.tap(find.text('Cài đặt'));
      await tester.pumpAndSettle();
      lifecycle(tester, AppLifecycleState.hidden);
      await tester.pump();
      clock.advance(const Duration(minutes: 2, seconds: 59));
      lifecycle(tester, AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.byType(HomeShell), findsOneWidget);
      expect(
        tester
            .widget<CupertinoTabBar>(find.byType(CupertinoTabBar))
            .currentIndex,
        2,
      );
    });

    testWidgets('fr14_session_entered_while_hidden_gets_background_mark', (
      tester,
    ) async {
      final service = FakeAccountService();
      await pumpGateApp(tester, service: service, controllerFactory: factory);
      addTearDown(() => lifecycle(tester, AppLifecycleState.resumed));
      await openCreateScreen(tester);
      await tester.enterText(
        find.byKey(const ValueKey('create.field.main')),
        validPassword,
      );
      await tester.enterText(
        find.byKey(const ValueKey('create.field.confirm')),
        validPassword,
      );
      await tester.pump();
      await tester.tap(find.byType(PakPrimaryButton));
      await tester.pump();
      // Người dùng rời app trong lúc KDF chạy.
      lifecycle(tester, AppLifecycleState.hidden);
      service.completeCreate(CreateSuccess(fakeSession()));
      await tester.pump();
      await tester.pump();
      expect(backgroundCalls(), 1);
      clock.advance(const Duration(minutes: 3));
      lifecycle(tester, AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.byType(HomeShell), findsNothing);
      expect(find.text('Đăng nhập'), findsOneWidget);
    });

    testWidgets('fr16_os_kill_reopens_at_s3', (tester) async {
      await enterShell(tester);
      // OS kill: tiến trình mới, không restoration.
      await tester.pumpWidget(const SizedBox());
      await pumpGateApp(
        tester,
        service: FakeAccountService(
          bootstrapResult: const BootstrapHasAccount(),
        ),
        bootstrap: const BootstrapHasAccount(),
        controllerFactory: factory,
      );
      await tester.pumpAndSettle();
      expect(find.byType(HomeShell), findsNothing);
      expect(find.text('Đăng nhập'), findsOneWidget);
    });
  });

  group('xóa dữ liệu (S3 → S5 → S1)', () {
    Future<FakeAccountService> pumpS3(WidgetTester tester) async {
      final service = FakeAccountService(
        bootstrapResult: const BootstrapHasAccount(),
      )..attemptsLeft = 1;
      await pumpGateApp(
        tester,
        bootstrap: const BootstrapHasAccount(),
        service: service,
      );
      await tester.pump();
      return service;
    }

    Future<void> tenthWrong(
      WidgetTester tester,
      FakeAccountService service,
    ) async {
      await tester.enterText(
        find.byKey(const ValueKey('login.field')),
        validPassword,
      );
      await tester.pump();
      await tester.tap(find.byType(PakPrimaryButton));
      await tester.pump();
      service.attemptsLeft = 0;
      service.completeUnlock(const UnlockWipeRequired());
      await tester.pump();
    }

    testWidgets('fr04_ux_dr42_tenth_wrong_shows_s5_then_s1_when_done', (
      tester,
    ) async {
      final service = await pumpS3(tester);
      await tenthWrong(tester, service);

      expect(find.byType(WipingScreen), findsOneWidget);
      expect(find.byType(SecretField), findsNothing);
      expect(find.byType(CupertinoAlertDialog), findsNothing);
      expect(service.wipeCalls, 1);

      service.completeWipe();
      await tester.pumpAndSettle();

      // Về S1: chỉ nút "Tạo tài khoản", không ô mật khẩu, không S5.
      expect(find.byType(WipingScreen), findsNothing);
      expect(find.text('Tạo tài khoản'), findsOneWidget);
      expect(find.byType(SecretField), findsNothing);
      expect(
        tester.widget<LoginScreen>(find.byType(LoginScreen)).hasAccount,
        isFalse,
      );
      expect(
        tester
            .widget<PakPrimaryButton>(find.byType(PakPrimaryButton))
            .onPressed,
        isNotNull,
      );
      expect(service.wipeCalls, 1);
    });

    testWidgets('fr12_after_wipe_s1_leads_to_create_and_new_session', (
      tester,
    ) async {
      final service = await pumpS3(tester);
      await tenthWrong(tester, service);
      service.completeWipe();
      await tester.pumpAndSettle();

      await createAndEnterShell(tester, service);

      expect(find.byType(HomeShell), findsOneWidget);
    });

    testWidgets('fr12_wipe_failure_shows_s1_unavailable_fail_closed', (
      tester,
    ) async {
      final service = await pumpS3(tester);
      await tenthWrong(tester, service);

      service.completeWipe(const WipeFailed());
      await tester.pumpAndSettle();

      expect(find.byType(WipingScreen), findsNothing);
      expect(
        tester.widget<LoginScreen>(find.byType(LoginScreen)).unavailable,
        isTrue,
      );
      expect(
        tester
            .widget<PakPrimaryButton>(find.byType(PakPrimaryButton))
            .onPressed,
        isNull,
      );
      expect(
        find.text('Không mở được dữ liệu của app. Hãy khởi động lại app.'),
        findsOneWidget,
      );
    });

    testWidgets('ad26_fr12_bootstrap_wiping_shows_s5_then_s1', (tester) async {
      final service = FakeAccountService(
        bootstrapResult: const BootstrapWiping(),
      );
      await pumpGateApp(
        tester,
        bootstrap: const BootstrapWiping(),
        service: service,
      );
      await tester.pump();

      // S5 ngay từ frame đầu; S1/S3 chưa hiện.
      expect(find.byType(WipingScreen), findsOneWidget);
      expect(find.byType(LoginScreen), findsNothing);
      expect(service.wipeCalls, 1);

      service.completeWipe();
      await tester.pumpAndSettle();

      expect(find.byType(WipingScreen), findsNothing);
      expect(find.text('Tạo tài khoản'), findsOneWidget);
    });

    testWidgets('ad26_bootstrap_wiping_failure_shows_s1_unavailable', (
      tester,
    ) async {
      final service = FakeAccountService(
        bootstrapResult: const BootstrapWiping(),
      );
      await pumpGateApp(
        tester,
        bootstrap: const BootstrapWiping(),
        service: service,
      );
      await tester.pump();

      service.completeWipe(const WipeFailed());
      await tester.pumpAndSettle();

      expect(
        tester.widget<LoginScreen>(find.byType(LoginScreen)).unavailable,
        isTrue,
      );
    });

    testWidgets('ux_dr32_back_during_s5_does_not_leave_or_restart_wipe', (
      tester,
    ) async {
      final service = await pumpS3(tester);
      await tenthWrong(tester, service);

      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pump();

      expect(find.byType(WipingScreen), findsOneWidget);
      expect(service.wipeCalls, 1);
    });
  });

  group('clipboard trong vòng đời phiên (story 3.3)', () {
    late FakeClipboardPort port;
    late FakeClock clipClock;
    late FakeClock sessionClock;
    late FakeTimers timers;
    late ClipboardService clipboard;

    setUp(() {
      port = FakeClipboardPort();
      clipClock = FakeClock();
      sessionClock = FakeClock();
      timers = FakeTimers();
      clipboard = ClipboardService(
        port,
        clipClock,
        CountingRandom(),
        timerFactory: timers.create,
      );
    });

    const card = VaultCard(
      id: 'cccccccc-0000-4000-8000-000000000001',
      title: 'Thẻ 1',
      username: 'user1@example.com',
      password: 'Fake-Pass-1',
      note: '',
      createdAt: 1000,
    );

    /// Vào khung 3 tab với một card; controller dùng [hook] (mặc định
    /// `clipboard.clearIfOurs`) và đồng hồ phiên riêng.
    Future<SessionGateState> enter(
      WidgetTester tester, {
      LockHook? hook,
    }) async {
      usePhoneView(tester);
      final service = FakeAccountService();
      await pumpGateApp(
        tester,
        service: service,
        clipboard: clipboard,
        controllerFactory: () => SessionController(
          clock: sessionClock,
          timerFactory: timers.create,
          clearClipboardIfOurs: hook ?? clipboard.clearIfOurs,
        ),
      );
      await createAndEnterShell(
        tester,
        service,
        fakeSession(null, FakeCardStore(), [card]),
      );
      return tester.state<SessionGateState>(find.byType(SessionGate));
    }

    void toBackground(WidgetTester tester) => tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.hidden);

    void toForeground(WidgetTester tester) => tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);

    testWidgets('ad09_slow_clipboard_hook_removes_home_shell_in_one_frame', (
      tester,
    ) async {
      final slow = Completer<void>();
      final gate = await enter(tester, hook: () => slow.future);
      await tester.tap(find.byKey(const ValueKey('card.reveal')));
      await tester.pump();
      expect(find.byType(SecretText), findsWidgets);

      unawaited(gate.controller.lock());
      await tester.pump();

      // Hook còn treo, epoch chưa đổi, nhưng cây phiên đã bị gỡ (nhánh
      // `_lastInSession` của gate đổi navigator key).
      expect(slow.isCompleted, isFalse);
      expect(gate.epoch, 1);
      expect(find.byType(HomeShell), findsNothing);
      expect(find.byType(SecretText, skipOffstage: false), findsNothing);
      expect(find.byType(LoginScreen), findsOneWidget);

      slow.complete();
      await tester.pumpAndSettle();
      expect(gate.epoch, 2);
      expect(find.byType(HomeShell), findsNothing);
      expect(
        tester.widget<LoginScreen>(find.byType(LoginScreen)).hasAccount,
        isTrue,
      );
    });

    testWidgets('fr12_ad09_foreground_lock_clears_clipboard_if_ours', (
      tester,
    ) async {
      await enter(tester);
      await tester.tap(find.byKey(const ValueKey('card.copyPassword')));
      await tester.pump();
      final nonce = port.copies.single.nonce;

      await tester.tap(find.text('Cài đặt'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Khóa Vault'));
      await tester.pumpAndSettle();

      expect(find.byType(LoginScreen), findsOneWidget);
      expect(port.clears, [nonce]);
      expect(port.content, isNull);
    });

    testWidgets('fr12_ad09_background_lock_keeps_clipboard_entry', (
      tester,
    ) async {
      final gate = await enter(tester);
      await tester.tap(find.byKey(const ValueKey('card.copyUsername')));
      await tester.pump();
      toBackground(tester);
      await tester.pump();

      await gate.controller.lock(foreground: false);
      await tester.pumpAndSettle();

      expect(gate.session, isNull);
      expect(port.clears, isEmpty);
      expect(clipboard.hasPending, isTrue);
      // Lần resume sau đã quá hạn: xóa.
      clipClock.advance(const Duration(minutes: 3));
      toForeground(tester);
      await tester.pumpAndSettle();
      expect(port.clears, [port.copies.single.nonce]);
      expect(find.byType(LoginScreen), findsOneWidget);
    });

    testWidgets('fr65_ad09_resume_clears_clipboard_before_evaluate', (
      tester,
    ) async {
      await enter(tester);
      await tester.tap(find.byKey(const ValueKey('card.copyPassword')));
      await tester.pump();
      toBackground(tester);
      await tester.pump();
      expect(
        timers.active.where((t) => t.duration.inMinutes == 3),
        hasLength(1),
      );
      clipClock.advance(const Duration(minutes: 4));
      // Chưa hết hạn nền 3 phút: evaluate không khóa.
      sessionClock.advance(const Duration(minutes: 1));
      final readsBefore = sessionClock.reads;
      clipClock.hold = Completer<void>();

      toForeground(tester);
      await tester.pump();
      // onResume còn chờ đồng hồ: evaluate chưa chạy.
      expect(sessionClock.reads, readsBefore);
      expect(port.clears, isEmpty);

      clipClock.hold!.complete();
      clipClock.hold = null;
      await tester.pump();

      expect(port.clears, [port.copies.single.nonce]);
      expect(sessionClock.reads, greaterThan(readsBefore));
      expect(find.byType(HomeShell), findsOneWidget);
    });

    testWidgets('fr65_ad09_resume_clipboard_errors_still_evaluate', (
      tester,
    ) async {
      await enter(tester);
      await tester.tap(find.byKey(const ValueKey('card.copyPassword')));
      await tester.pump();
      toBackground(tester);
      await tester.pump();
      clipClock.error = StateError('clock lỗi');
      port.clearError = StateError('native lỗi');
      // Quá hạn nền 3 phút: evaluate phải khóa.
      sessionClock.advance(const Duration(minutes: 3));

      toForeground(tester);
      await tester.pumpAndSettle();

      expect(port.clears, [port.copies.single.nonce]);
      expect(find.byType(HomeShell), findsNothing);
      expect(find.byType(LoginScreen), findsOneWidget);
    });

    testWidgets(
      'ad09_inactive_cancels_clipboard_timer_resume_clears_when_due',
      (tester) async {
        final gate = await enter(tester);
        await tester.tap(find.byKey(const ValueKey('card.copyPassword')));
        await tester.pump();
        final nonce = port.copies.single.nonce;
        expect(
          timers.active.where((t) => t.duration == const Duration(minutes: 3)),
          hasLength(1),
        );

        // Mất focus (split-screen, thanh thông báo): không kiểm clipboard.
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        await tester.pump();
        expect(
          timers.active.where((t) => t.duration == const Duration(minutes: 3)),
          isEmpty,
        );
        // Khóa lúc `inactive` (vẫn là tiền cảnh): không gọi native.
        clipClock.advance(const Duration(minutes: 1));
        await gate.controller.lock();
        await tester.pump();
        expect(port.clears, isEmpty);
        expect(clipboard.hasPending, isTrue);

        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();
        expect(port.clears, [nonce]);
        expect(port.content, isNull);
      },
    );

    testWidgets(
      'fr14_ad09_background_during_pending_clipboard_resume_keeps_autolock',
      (tester) async {
        final gate = await enter(tester);
        await tester.tap(find.byKey(const ValueKey('card.copyPassword')));
        await tester.pump();
        toBackground(tester);
        await tester.pump();
        sessionClock.advance(const Duration(minutes: 1));
        clipClock.hold = Completer<void>();

        // `resumed` còn chờ clipboard thì app vào nền lần nữa.
        toForeground(tester);
        await tester.pump();
        toBackground(tester);
        await tester.pump();
        clipClock.hold!.complete();
        clipClock.hold = null;
        await tester.pump();
        expect(gate.session, isNotNull);

        // 3 phút tính từ lần vào nền đầu: hạn autolock không bị lùi.
        sessionClock.advance(const Duration(minutes: 2));
        timers.fireAll();
        await tester.pump();
        expect(gate.session, isNull);
        toForeground(tester);
        await tester.pumpAndSettle();
        expect(find.byType(LoginScreen), findsOneWidget);
      },
    );

    testWidgets('fr65_resume_within_deadline_keeps_clipboard_and_rearms', (
      tester,
    ) async {
      await enter(tester);
      await tester.tap(find.byKey(const ValueKey('card.copyUsername')));
      await tester.pump();
      toBackground(tester);
      await tester.pump();
      clipClock.advance(const Duration(minutes: 1));

      toForeground(tester);
      await tester.pumpAndSettle();

      expect(port.clears, isEmpty);
      expect(
        timers.active.where((t) => t.duration == const Duration(minutes: 2)),
        hasLength(1),
      );
    });
  });
}
