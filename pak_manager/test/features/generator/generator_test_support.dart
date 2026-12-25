import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pak_manager/core/model/settings.dart';
import 'package:pak_manager/features/generator/generator_screen.dart';
import 'package:pak_manager/features/generator/length_picker.dart';
import 'package:pak_manager/features/shared/secret_text.dart';
import 'package:pak_manager/features/shared/session_gate.dart';
import 'package:pak_manager/services/clipboard_service.dart';
import 'package:pak_manager/services/generator_service.dart';
import 'package:pak_manager/services/session_controller.dart';
import 'package:pak_manager/services/settings_store.dart';

import '../../support/account_fakes.dart';
import '../../support/port_fakes.dart';

/// Những gì test S14/S15 cần đọc sau khi vào tab Tạo mật khẩu.
final class GeneratorHarness {
  GeneratorHarness(this.service, this.settings, this.clipboard, this.gate);

  final FakeAccountService service;

  /// Nơi `GeneratorService` lưu tiêu chí.
  final SettingsStore settings;
  final FakeClipboardPort clipboard;
  final SessionGateState gate;

  GenSettings get saved => settings.current.gen;
}

/// Mở tab Tạo mật khẩu (nhãn tab, không phải tiêu đề nav trùng chữ).
Future<void> tapTab(WidgetTester tester, String label) async {
  await tester.tap(
    find.descendant(
      of: find.byType(CupertinoTabBar),
      matching: find.text(label),
    ),
  );
  await tester.pumpAndSettle();
}

/// Vào S14 với `GeneratorService` thật trên nguồn ngẫu nhiên giả.
Future<GeneratorHarness> openGenerator(
  WidgetTester tester, {
  GenSettings criteria = GenSettings.defaults,
  Appearance appearance = Appearance.light,
  AppLanguage language = AppLanguage.vi,
  bool withService = true,
}) async {
  final settings = SettingsStore.inMemory(
    Settings.defaults.copyWith(gen: criteria),
  );
  addTearDown(settings.dispose);
  final port = FakeClipboardPort();
  final clipboard = ClipboardService(
    port,
    FakeClock(),
    CountingRandom(),
    timerFactory: FakeTimers().create,
  );
  final service = FakeAccountService();
  await pumpGateApp(
    tester,
    service: service,
    appearance: appearance,
    language: language,
    clipboard: clipboard,
    generator: withService
        ? GeneratorService(CountingRandom(), settings)
        : null,
    controllerFactory: () =>
        SessionController(clearClipboardIfOurs: clipboard.clearIfOurs),
  );
  await createAndEnterShell(tester, service);
  await tapTab(
    tester,
    language == AppLanguage.vi ? 'Tạo mật khẩu' : 'Generator',
  );
  return GeneratorHarness(
    service,
    settings,
    port,
    tester.state<SessionGateState>(find.byType(SessionGate)),
  );
}

final Finder passwordFinder = find.descendant(
  of: find.byType(GeneratorScreen),
  matching: find.byType(SecretText),
);

/// Mật khẩu đang hiện ở S14.
String shownPassword(WidgetTester tester) =>
    tester.widget<SecretText>(passwordFinder).text;

/// Độ dài đang hiện ở hàng "Độ dài mật khẩu" của S14.
String shownLength(WidgetTester tester) => tester
    .widget<Text>(
      find
          .descendant(
            of: find.byKey(const ValueKey('generator.length')),
            matching: find.byType(Text),
          )
          .last,
    )
    .data!;

Finder switchOf(String field) => find.descendant(
  of: find.byKey(ValueKey('generator.$field')),
  matching: find.byType(CupertinoSwitch),
);

final Finder refreshFinder = find.byKey(const ValueKey('generator.refresh'));
final Finder lengthRowFinder = find.byKey(const ValueKey('generator.length'));
final Finder doneFinder = find.byKey(const ValueKey('lengthPicker.done'));
final Finder wheelFinder = find.byType(CupertinoPicker);

Future<void> openPicker(WidgetTester tester) async {
  await tester.ensureVisible(lengthRowFinder);
  await tester.pumpAndSettle();
  await tester.tap(lengthRowFinder);
  await tester.pumpAndSettle();
  expect(find.byType(LengthPicker), findsOneWidget);
}

FixedExtentScrollController wheelOf(WidgetTester tester) =>
    tester.widget<CupertinoPicker>(wheelFinder).scrollController!;

/// Số đang nằm ở dải chọn.
int wheelValue(WidgetTester tester) =>
    genLengthMin + wheelOf(tester).selectedItem;

/// Kéo bánh xe thêm đúng [steps] số (âm = số nhỏ hơn), dừng tay rồi mới nhả
/// nên không có đà.
Future<void> scrollWheel(WidgetTester tester, int steps) async {
  final expected = wheelValue(tester) + steps;
  final gesture = await tester.startGesture(tester.getCenter(wheelFinder));
  for (var i = 0; i < steps.abs(); i++) {
    await gesture.moveBy(
      Offset(0, -steps.sign * lengthPickerItemExtent),
      timeStamp: Duration(milliseconds: 100 * (i + 1)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
  await gesture.moveBy(Offset.zero, timeStamp: const Duration(seconds: 2));
  await gesture.up(timeStamp: const Duration(seconds: 3));
  await tester.pumpAndSettle();
  expect(wheelValue(tester), expected);
}
