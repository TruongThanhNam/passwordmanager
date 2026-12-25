import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pak_manager/core/model/settings.dart';
import 'package:pak_manager/features/cards/cards_screen.dart';
import 'package:pak_manager/features/shared/modal_presenter.dart';
import 'package:pak_manager/features/shared/pak_alert_dialog.dart';
import 'package:pak_manager/features/shared/pak_buttons.dart';
import 'package:pak_manager/features/shared/popup_menu.dart';
import 'package:pak_manager/features/shared/session_gate.dart';
import 'package:pak_manager/features/shared/theme/pak_colors.dart';
import 'package:pak_manager/features/shared/theme/pak_radius.dart';
import 'package:pak_manager/features/shared/theme/pak_spacing.dart';

import '../../support/account_fakes.dart';

/// Vào khung 3 tab với phiên giả rồi trả presenter của phiên.
Future<ModalPresenter> enterShell(
  WidgetTester tester, {
  Appearance appearance = Appearance.light,
}) async {
  final service = FakeAccountService();
  await pumpGateApp(tester, service: service, appearance: appearance);
  await createAndEnterShell(tester, service);
  return ProviderScope.containerOf(tester.element(find.byType(CardsScreen)))
      .read(modalPresenterProvider);
}

/// Mở một sheet chứa chữ [text]; trả handle của nó.
Future<ModalSheetHandle<void>> openSheet(
  WidgetTester tester,
  ModalPresenter presenter,
  String text, {
  ModalDismissPolicy policy = ModalDismissPolicy.dismissible,
}) async {
  late ModalSheetHandle<void> handle;
  unawaited(
    presenter.showSheet<void>(
      policy: policy,
      builder: (context, h) {
        handle = h;
        return ColoredBox(
          color: const Color(0xFFFFFFFF),
          child: ListView(
            children: [SizedBox(height: 200, child: Center(child: Text(text)))],
          ),
        );
      },
    ),
  );
  await tester.pumpAndSettle();
  return handle;
}

Future<void> back(WidgetTester tester) async {
  final gate = tester.state<SessionGateState>(find.byType(SessionGate));
  await gate.didPopRoute();
  await tester.pumpAndSettle();
}

Future<void> swipeDown(WidgetTester tester, String onText) async {
  await tester.drag(find.text(onText), const Offset(0, 400));
  await tester.pumpAndSettle();
}

/// Mở panel đáy: thanh trên chữ 'thanh' cao 60, bên dưới là vùng cuộn cao
/// 200. Trả future kết quả và hàm đóng.
Future<({Future<int?> result, void Function([int?]) close})> openPanel(
  WidgetTester tester,
  ModalPresenter presenter,
) async {
  late void Function([int?]) close;
  final result = presenter.showPanel<int>(
    builder: (context, c) {
      close = c;
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 60, child: Center(child: Text('thanh'))),
          SizedBox(
            height: 200,
            child: ListView(
              children: [
                for (var i = 0; i < 20; i++)
                  SizedBox(height: 40, child: Text('hàng $i')),
              ],
            ),
          ),
        ],
      );
    },
  );
  await tester.pumpAndSettle();
  return (result: result, close: close);
}

void main() {
  testWidgets('ux_dr08_third_sheet_is_refused_alert_still_opens', (
    tester,
  ) async {
    usePhoneView(tester);
    final presenter = await enterShell(tester);

    await openSheet(tester, presenter, 'tầng một');
    await openSheet(tester, presenter, 'tầng hai');
    expect(presenter.sheetDepth, ModalPresenter.maxSheetDepth);

    expect(
      () => presenter.showSheet<void>(builder: (_, _) => const Text('tầng ba')),
      throwsA(isA<AssertionError>()),
    );
    await tester.pumpAndSettle();
    expect(find.text('tầng ba'), findsNothing);
    expect(presenter.sheetDepth, 2);

    // Alert không tính tầng.
    unawaited(
      presenter.showAlert<void>(
        builder: (context) => PakAlertDialog(
          title: 'hộp giả',
          actions: [
            PakAlertAction(
              label: 'OK',
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('hộp giả'), findsOneWidget);
    expect(presenter.sheetDepth, 2);
  });

  testWidgets('ux_dr08_closing_a_sheet_frees_its_level', (tester) async {
    usePhoneView(tester);
    final presenter = await enterShell(tester);
    await openSheet(tester, presenter, 'tầng một');
    final second = await openSheet(tester, presenter, 'tầng hai');

    second.close();
    await tester.pumpAndSettle();
    expect(find.text('tầng hai'), findsNothing);
    expect(presenter.sheetDepth, 1);

    await openSheet(tester, presenter, 'tầng hai mới');
    expect(find.text('tầng hai mới'), findsOneWidget);
    expect(presenter.sheetDepth, 2);
  });

  testWidgets('ux_dr08_ux_dr50_back_follows_policy', (tester) async {
    usePhoneView(tester);
    final presenter = await enterShell(tester);

    // Đóng được: Back đóng ngay.
    await openSheet(tester, presenter, 'tờ');
    await back(tester);
    expect(find.text('tờ'), findsNothing);
    expect(presenter.sheetDepth, 0);

    // Chặn hẳn / chặn khi đang ghi: Back không đóng, không hỏi.
    for (final policy in [
      ModalDismissPolicy.blocked,
      ModalDismissPolicy.blockWhileBusy,
    ]) {
      final handle = await openSheet(tester, presenter, 'tờ', policy: policy);
      await back(tester);
      expect(find.text('tờ'), findsOneWidget, reason: policy.name);
      expect(find.byType(PakAlertDialog), findsNothing);
      handle.close();
      await tester.pumpAndSettle();
    }

    // Hỏi khi có thay đổi: Back hiện S12; Back trên S12 = Tiếp tục sửa.
    await openSheet(
      tester,
      presenter,
      'tờ',
      policy: ModalDismissPolicy.confirmIfDirty,
    );
    await back(tester);
    expect(find.text('Bỏ thay đổi?'), findsOneWidget);
    await back(tester);
    expect(find.text('Bỏ thay đổi?'), findsNothing);
    expect(find.text('tờ'), findsOneWidget);

    // "Bỏ thay đổi" đóng sheet.
    await back(tester);
    await tester.tap(find.text('Bỏ thay đổi'));
    await tester.pumpAndSettle();
    expect(find.text('tờ'), findsNothing);
    expect(presenter.sheetDepth, 0);
  });

  testWidgets('ux_dr08_swipe_down_follows_policy', (tester) async {
    usePhoneView(tester);
    final presenter = await enterShell(tester);

    // Đóng được: kéo-đóng của page-sheet.
    await openSheet(tester, presenter, 'tờ');
    await swipeDown(tester, 'tờ');
    expect(find.text('tờ'), findsNothing);
    expect(presenter.sheetDepth, 0);

    // Chặn: vuốt không đóng, không hỏi.
    final blocked = await openSheet(
      tester,
      presenter,
      'tờ',
      policy: ModalDismissPolicy.blocked,
    );
    await swipeDown(tester, 'tờ');
    expect(find.text('tờ'), findsOneWidget);
    expect(find.byType(PakAlertDialog), findsNothing);
    blocked.close();
    await tester.pumpAndSettle();

    // Hỏi khi có thay đổi: vuốt hiện S12, sheet vẫn mở.
    final dirty = await openSheet(
      tester,
      presenter,
      'tờ',
      policy: ModalDismissPolicy.confirmIfDirty,
    );
    await swipeDown(tester, 'tờ');
    expect(find.text('Bỏ thay đổi?'), findsOneWidget);
    expect(find.text('tờ'), findsOneWidget);
    await tester.tap(find.text('Tiếp tục sửa'));
    await tester.pumpAndSettle();
    expect(find.text('tờ'), findsOneWidget);

    // Đổi về đóng được: kéo-đóng chạy lại.
    dirty.policy = ModalDismissPolicy.dismissible;
    await tester.pump();
    await swipeDown(tester, 'tờ');
    expect(find.text('tờ'), findsNothing);
  });

  testWidgets('ux_dr08_policy_changed_after_open_turns_route_drag_off', (
    tester,
  ) async {
    usePhoneView(tester);
    final presenter = await enterShell(tester);
    final handle = await openSheet(tester, presenter, 'tờ');

    handle.policy = ModalDismissPolicy.blockWhileBusy;
    await tester.pump();
    await swipeDown(tester, 'tờ');
    expect(find.text('tờ'), findsOneWidget);

    handle.policy = ModalDismissPolicy.dismissible;
    await tester.pump();
    await swipeDown(tester, 'tờ');
    expect(find.text('tờ'), findsNothing);
  });

  testWidgets('ux_dr13_s12_has_keep_editing_left_bold_discard_right', (
    tester,
  ) async {
    usePhoneView(tester);
    final presenter = await enterShell(tester);

    final answer = presenter.confirmDiscard();
    await tester.pumpAndSettle();

    final dialog = tester.widget<PakAlertDialog>(find.byType(PakAlertDialog));
    expect(dialog.title, 'Bỏ thay đổi?');
    expect(dialog.body, isNull);
    expect(dialog.actions.map((a) => (a.label, a.emphasis)), [
      ('Tiếp tục sửa', true),
      ('Bỏ thay đổi', false),
    ]);
    final left = tester.getCenter(find.text('Tiếp tục sửa'));
    final right = tester.getCenter(find.text('Bỏ thay đổi'));
    expect(left.dx, lessThan(right.dx));
    expect(tester.getSize(find.byType(PakAlertDialog).first).width, isNonZero);

    // Chạm ra ngoài không đóng.
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.byType(PakAlertDialog), findsOneWidget);

    await tester.tap(find.text('Bỏ thay đổi'));
    await tester.pumpAndSettle();
    expect(await answer, isTrue);
  });

  testWidgets('ux_dr13_alert_back_policy', (tester) async {
    usePhoneView(tester);
    final presenter = await enterShell(tester);
    Widget dialog(BuildContext context) => PakAlertDialog(
      title: 'hộp giả',
      actions: [
        PakAlertAction(
          label: 'OK',
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );

    unawaited(
      presenter.showAlert<void>(
        builder: dialog,
        policy: ModalDismissPolicy.blocked,
      ),
    );
    await tester.pumpAndSettle();
    await back(tester);
    expect(find.text('hộp giả'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    unawaited(presenter.showAlert<void>(builder: dialog));
    await tester.pumpAndSettle();
    await back(tester);
    expect(find.text('hộp giả'), findsNothing);
  });

  testWidgets('ux_dr49_tablet_shows_centered_form_sheet', (tester) async {
    useTabletView(tester);
    final presenter = await enterShell(tester);

    late ModalRoute<Object?> route;
    unawaited(
      presenter.showSheet<void>(
        builder: (context, _) {
          route = ModalRoute.of(context)!;
          return const ColoredBox(
            key: ValueKey('nội dung'),
            color: Color(0xFFFFFFFF),
            child: Center(child: Text('tờ')),
          );
        },
      ),
    );
    await tester.pumpAndSettle();

    expect(route, isNot(isA<CupertinoSheetRoute<void>>()));
    final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
    final rect = tester.getRect(find.byKey(const ValueKey('nội dung')));
    expect(rect.width, lessThanOrEqualTo(PakSpacing.contentMaxTablet));
    expect(rect.center.dx, moreOrLessEquals(screen.width / 2));
    expect(rect.top, greaterThan(0));

    // Đóng được: vuốt xuống đóng (form sheet tự bắt cử chỉ), Back cũng vậy.
    await swipeDown(tester, 'tờ');
    expect(find.text('tờ'), findsNothing);
    expect(presenter.sheetDepth, 0);

    final handle = await openSheet(
      tester,
      presenter,
      'tờ',
      policy: ModalDismissPolicy.confirmIfDirty,
    );
    await swipeDown(tester, 'tờ');
    expect(find.text('Bỏ thay đổi?'), findsOneWidget);
    await tester.tap(find.text('Tiếp tục sửa'));
    await tester.pumpAndSettle();
    handle.policy = ModalDismissPolicy.dismissible;
    await back(tester);
    expect(find.text('tờ'), findsNothing);
  });

  testWidgets('ux_dr01_s12_resolves_dark_colors', (tester) async {
    usePhoneView(tester);
    final presenter = await enterShell(tester, appearance: Appearance.dark);

    unawaited(presenter.confirmDiscard());
    await tester.pumpAndSettle();

    final box = tester.widget<Container>(
      find.descendant(
        of: find.byType(PakAlertDialog),
        matching: find.byType(Container),
      ),
    );
    expect(
      (box.decoration! as BoxDecoration).color!.toARGB32(),
      PakColors.surfaceRaised.darkColor.toARGB32(),
    );
    final title = tester.widget<Text>(find.text('Bỏ thay đổi?'));
    expect(
      title.style!.color!.toARGB32(),
      PakColors.inkPrimary.darkColor.toARGB32(),
    );
    final keep = tester.widget<Text>(
      find.descendant(
        of: find.byType(PakTextButton).first,
        matching: find.byType(Text),
      ),
    );
    expect(
      keep.style!.color!.toARGB32(),
      PakColors.accent.darkColor.toARGB32(),
    );
  });

  testWidgets('ux_dr08_ux_dr15_popup_menu_returns_value_and_uses_no_level', (
    tester,
  ) async {
    usePhoneView(tester);
    final presenter = await enterShell(tester);
    await openSheet(tester, presenter, 'tầng một');
    await openSheet(tester, presenter, 'tầng hai');
    Future<int?> open() => presenter.showPopupMenu<int>(
      anchor: tester.element(find.text('tầng hai')),
      semanticsLabel: 'menu giả',
      items: const [
        PakPopupMenuItem(value: 1, label: 'một'),
        PakPopupMenuItem(value: 2, label: 'hai'),
      ],
    );

    // Mở được trên hai tầng sheet, không tính tầng.
    var result = open();
    await tester.pumpAndSettle();
    expect(presenter.sheetDepth, 2);
    await tester.tap(find.text('hai'));
    await tester.pumpAndSettle();
    expect(await result, 2);
    expect(find.text('một'), findsNothing);

    // Bấm ra ngoài và Back: `null`, sheet bên dưới còn nguyên.
    result = open();
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 700));
    await tester.pumpAndSettle();
    expect(await result, isNull);
    result = open();
    await tester.pumpAndSettle();
    await back(tester);
    expect(await result, isNull);
    expect(find.text('tầng hai'), findsOneWidget);
    expect(presenter.sheetDepth, 2);
  });

  testWidgets('ad23_ux_dr18_panel_closes_by_back_scrim_swipe_or_close', (
    tester,
  ) async {
    usePhoneView(tester);
    final presenter = await enterShell(tester);

    var panel = await openPanel(tester, presenter);
    expect(find.text('thanh'), findsOneWidget);
    expect(presenter.sheetDepth, 0);
    await back(tester);
    expect(find.text('thanh'), findsNothing);
    expect(await panel.result, isNull);

    panel = await openPanel(tester, presenter);
    await tester.tapAt(const Offset(200, 100));
    await tester.pumpAndSettle();
    expect(find.text('thanh'), findsNothing);
    expect(await panel.result, isNull);

    panel = await openPanel(tester, presenter);
    await swipeDown(tester, 'thanh');
    expect(find.text('thanh'), findsNothing);
    expect(await panel.result, isNull);

    panel = await openPanel(tester, presenter);
    panel.close(7);
    await tester.pumpAndSettle();
    expect(find.text('thanh'), findsNothing);
    expect(await panel.result, 7);
  });

  testWidgets('ux_dr18_short_drag_or_drag_inside_scroll_keeps_panel', (
    tester,
  ) async {
    usePhoneView(tester);
    final presenter = await enterShell(tester);
    await openPanel(tester, presenter);

    // Kéo chậm chưa tới ngưỡng; các lần kéo rời không cộng dồn.
    for (var i = 0; i < 3; i++) {
      await tester.drag(find.text('thanh'), const Offset(0, 60));
      await tester.pumpAndSettle();
      expect(find.text('thanh'), findsOneWidget);
    }
    // Kéo lên, dù dài, không đóng.
    await tester.drag(find.text('thanh'), const Offset(0, -200));
    await tester.pumpAndSettle();
    expect(find.text('thanh'), findsOneWidget);
    // Vùng cuộn đang ở đầu: kéo quá đầu không phải vuốt đóng.
    await swipeDown(tester, 'hàng 0');
    expect(find.text('thanh'), findsOneWidget);
  });

  testWidgets('ux_dr18_short_flick_down_closes_panel_flick_up_does_not', (
    tester,
  ) async {
    usePhoneView(tester);
    final presenter = await enterShell(tester);
    await openPanel(tester, presenter);
    const speed = modalFlickDismissVelocity * 2;

    await tester.fling(find.text('thanh'), const Offset(0, -50), speed);
    await tester.pumpAndSettle();
    expect(find.text('thanh'), findsOneWidget);

    // Ngắn và chậm hơn ngưỡng hất: vẫn mở.
    await tester.fling(
      find.text('thanh'),
      const Offset(0, 50),
      modalFlickDismissVelocity / 2,
    );
    await tester.pumpAndSettle();
    expect(find.text('thanh'), findsOneWidget);

    await tester.fling(find.text('thanh'), const Offset(0, 50), speed);
    await tester.pumpAndSettle();
    expect(find.text('thanh'), findsNothing);
  });

  testWidgets('ux_dr18_long_drag_then_flick_up_keeps_panel', (tester) async {
    usePhoneView(tester);
    final presenter = await enterShell(tester);
    await openPanel(tester, presenter);

    // Kéo xuống 170, rồi ngược lên 48 trong [step] mỗi nhịp: còn lại 122, quá
    // ngưỡng 80.
    Future<void> dragDownThenUp(Duration step) async {
      final gesture = await tester.startGesture(
        tester.getCenter(find.text('thanh')),
      );
      var time = Duration.zero;
      for (var i = 0; i < 10; i++) {
        time += const Duration(milliseconds: 16);
        await gesture.moveBy(const Offset(0, 17), timeStamp: time);
      }
      for (var i = 0; i < 4; i++) {
        time += step;
        await gesture.moveBy(const Offset(0, -12), timeStamp: time);
      }
      await gesture.up(timeStamp: time);
      await tester.pumpAndSettle();
    }

    // Hất lên là đổi ý.
    await dragDownThenUp(const Duration(milliseconds: 8));
    expect(find.text('thanh'), findsOneWidget);

    // Nhích lên chậm mà vẫn quá ngưỡng thì đóng.
    await dragDownThenUp(const Duration(milliseconds: 60));
    expect(find.text('thanh'), findsNothing);
  });

  testWidgets('ad23_panel_closed_twice_does_not_pop_layer_below', (
    tester,
  ) async {
    usePhoneView(tester);
    final presenter = await enterShell(tester);
    await openSheet(tester, presenter, 'tờ');
    final panel = await openPanel(tester, presenter);
    // Panel mở được trên sheet mà không tính tầng.
    expect(presenter.sheetDepth, 1);

    panel.close(1);
    await tester.pump(const Duration(milliseconds: 50));
    panel.close(2);
    await tester.pumpAndSettle();

    expect(await panel.result, 1);
    expect(find.text('tờ'), findsOneWidget);
    expect(presenter.sheetDepth, 1);
  });

  for (final tablet in [false, true]) {
    testWidgets('ux_dr18_ux_dr49_ux_dr01_panel_frame (tablet: $tablet)', (
      tester,
    ) async {
      tablet ? useTabletView(tester) : usePhoneView(tester);
      final presenter = await enterShell(tester, appearance: Appearance.dark);
      await openPanel(tester, presenter);

      final frame = find
          .ancestor(of: find.text('thanh'), matching: find.byType(Container))
          .first;
      final decoration =
          tester.widget<Container>(frame).decoration! as BoxDecoration;
      expect(
        decoration.color!.toARGB32(),
        PakColors.surfaceSheet.darkColor.toARGB32(),
      );
      expect(
        decoration.borderRadius,
        const BorderRadius.vertical(top: Radius.circular(PakRadius.lg)),
      );
      final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
      final rect = tester.getRect(frame);
      expect(rect.width, tablet ? PakSpacing.contentMaxTablet : screen.width);
      expect(rect.center.dx, moreOrLessEquals(screen.width / 2));
      expect(rect.bottom, moreOrLessEquals(screen.height));
      expect(rect.height, 260);
      final route = ModalRoute.of(tester.element(find.text('thanh')))!;
      expect(
        route.barrierColor!.toARGB32(),
        PakColors.scrim.darkColor.toARGB32(),
      );
    });
  }
}
