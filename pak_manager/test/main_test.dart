import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pak_manager/core/format/guard_codec.dart';
import 'package:pak_manager/core/format/settings_codec.dart';
import 'package:pak_manager/core/guard/guard_state.dart';
import 'package:pak_manager/core/model/card_draft.dart';
import 'package:pak_manager/core/model/settings.dart';
import 'package:pak_manager/features/auth/login_screen.dart';
import 'package:pak_manager/features/auth/wiping_screen.dart';
import 'package:pak_manager/features/shared/content_column.dart';
import 'package:pak_manager/features/shared/home_shell.dart';
import 'package:pak_manager/features/shared/pak_app.dart';
import 'package:pak_manager/features/shared/pak_buttons.dart';
import 'package:pak_manager/features/shared/providers.dart';
import 'package:pak_manager/features/shared/secret_field.dart';
import 'package:pak_manager/features/shared/session_gate.dart';
import 'package:pak_manager/main.dart' as app;
import 'package:pak_manager/platform/platform_api.g.dart';
import 'package:pak_manager/services/clipboard_service.dart';
import 'package:pak_manager/services/storage_bootstrap.dart';
import 'package:pak_manager/services/wipe_coordinator.dart';
import 'package:sodium/sodium_sumo.dart';

import 'support/account_fakes.dart' show FakeCardStore, fakeSession;
import 'support/port_fakes.dart';
import 'support/sandbox.dart';

// Composition root: `main()` và `runPakApp` nối port thật/giả vào `PakApp`.

void main() {
  testWidgets('ad18_main_keeps_handlers_outside_release_mode', (tester) async {
    final savedDebugPrint = debugPrint;
    final savedFlutterOnError = FlutterError.onError;
    final savedPlatformOnError = PlatformDispatcher.instance.onError;

    // Cùng đường chạy với main() nhưng port giả, để test không chạm plugin
    // hay hệ thống file thật.
    app.runPakApp(
      _unavailableStorage(),
      fileSync: RecordingFileSync(),
      systemInfo: FakeSystemInfo(35),
      clock: FakeClock(),
      clipboard: FakeClipboardPort(),
      releaseMode: kReleaseMode,
    );
    await tester.pump();

    // Ghi nhận rồi khôi phục handler trước khi assert: nếu main() lỡ cài chính
    // sách release, handler nuốt lỗi sẽ nuốt luôn lỗi assert và test bị treo.
    final kept = (
      identical(debugPrint, savedDebugPrint),
      identical(FlutterError.onError, savedFlutterOnError),
      identical(PlatformDispatcher.instance.onError, savedPlatformOnError),
    );
    debugPrint = savedDebugPrint;
    FlutterError.onError = savedFlutterOnError;
    PlatformDispatcher.instance.onError = savedPlatformOnError;

    // `flutter test` không chạy ở release mode: main() phải giữ nguyên handler.
    expect(find.byType(CupertinoApp), findsOneWidget);
    expect(kept, (true, true, true));
  });

  testWidgets('ad18_nfr08_real_main_bootstraps_storage_then_builds_app', (
    tester,
  ) async {
    final savedDebugPrint = debugPrint;
    final savedFlutterOnError = FlutterError.onError;
    final savedPlatformOnError = PlatformDispatcher.instance.onError;
    final sep = Platform.pathSeparator;

    // ApplicationSupport giả: kênh path_provider trả về thư mục tạm, để main()
    // chạy hết bootstrap mà không chạm thư mục dữ liệu thật của máy.
    final sandbox = Directory.systemTemp.createTempSync('pak_main_');
    addTearDown(() => deleteSandbox(sandbox));
    final pak = '${sandbox.path}${sep}pak';
    Directory('$pak${sep}vault').createSync(recursive: true);
    final staleTmp = File('$pak${sep}vault${sep}cards.tmp')
      ..writeAsBytesSync([1]);
    // `settings` có sẵn, khác mặc định ở ngôn ngữ (vi) và giao diện (dark).
    final settingsFile = File('$pak${sep}settings')
      ..writeAsBytesSync(
        File('test/fixtures/settings/v1/custom.json').readAsBytesSync(),
      );
    final settingsBytes = settingsFile.readAsBytesSync();

    final messenger = tester.binding.defaultBinaryMessenger;
    const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
    messenger.setMockMethodCallHandler(pathProvider, (call) async {
      if (call.method == 'getApplicationSupportDirectory') {
        return sandbox.path;
      }
      throw MissingPluginException(call.method);
    });
    addTearDown(() => messenger.setMockMethodCallHandler(pathProvider, null));

    // Ghi lại mọi lời gọi Pigeon kèm tham số; trả lời thành công.
    final pigeonCalls = <(String, Object?)>[];
    const prefix = 'dev.flutter.pigeon.pak_manager.PlatformApi.';
    const replies = <String, Object?>{
      'bootId': '',
      'monotonicMs': 0,
      'excludeFromBackup': null,
      'fsyncDirectory': null,
      'androidSdkInt': 28,
    };
    for (final MapEntry(key: method, value: reply) in replies.entries) {
      final channel = BasicMessageChannel<Object?>(
        '$prefix$method',
        PlatformApi.pigeonChannelCodec,
      );
      messenger.setMockDecodedMessageHandler<Object?>(channel, (message) async {
        pigeonCalls.add((method, message));
        return [reply];
      });
      addTearDown(
        () => messenger.setMockDecodedMessageHandler<Object?>(channel, null),
      );
    }

    app.main();
    // Bootstrap xen kẽ I/O thật (tạo `pak/`, dọn tmp) với phản hồi của kênh
    // giả trong FakeAsync: chờ async thật rồi pump, lặp tới khi có app.
    for (var i = 0; i < 100; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
      if (find.byType(CupertinoApp).evaluate().isNotEmpty) {
        break;
      }
    }

    final kept = (
      identical(debugPrint, savedDebugPrint),
      identical(FlutterError.onError, savedFlutterOnError),
      identical(PlatformDispatcher.instance.onError, savedPlatformOnError),
    );
    debugPrint = savedDebugPrint;
    FlutterError.onError = savedFlutterOnError;
    PlatformDispatcher.instance.onError = savedPlatformOnError;

    expect(find.byType(CupertinoApp), findsOneWidget);
    expect(kept, (true, true, true));
    // main() nối adapter Pigeon thật vào bootstrap: cờ backup được đặt trên
    // `pak/`, rồi `*.tmp` sót bị dọn bằng sweeper mặc định. Khởi động chỉ
    // gọi Pigeon đúng hai lần: cờ backup, rồi đọc API Android. Nạp
    // `settings` không ghi nên không có `fsyncDirectory`.
    expect(pigeonCalls.map((c) => c.$1), [
      'excludeFromBackup',
      'androidSdkInt',
    ]);
    expect(pigeonCalls.first.$2, [pak]);
    expect(Directory(pak).existsSync(), isTrue);
    expect(staleTmp.existsSync(), isFalse);

    // main() nạp `settings` từ `pak/` đã bootstrap và áp vào app; chỉ nạp
    // thì không ghi lại file. API Android đi qua cùng PigeonPlatformPorts.
    final inside = tester.element(find.byType(ContentColumn));
    expect(Localizations.localeOf(inside).languageCode, 'vi');
    expect(CupertinoTheme.brightnessOf(inside), Brightness.dark);
    expect(settingsFile.readAsBytesSync(), settingsBytes);
    final pakApp = tester.widget<PakApp>(find.byType(PakApp));
    expect(pakApp.androidSdkInt, 28);

    // FR-1: máy mới (không có `vault/header`) → S1, khung đầu không màn chờ.
    // Bootstrap chỉ kiểm `header`: không ghi gì, không gọi Pigeon thêm. Máy
    // dev thiếu libsodium thì gate nhận `BootstrapUnavailable` (fail closed),
    // vẫn là S1.
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(
      tester.widget<LoginScreen>(find.byType(LoginScreen)).hasAccount,
      isFalse,
    );
    expect(find.text('PAK Manager'), findsOneWidget);
    expect(find.text('Tạo tài khoản'), findsOneWidget);
    expect(Directory('$pak${sep}vault').listSync(), isEmpty);
    // Có libsodium (CI): main() nạp được blocklist từ asset và nối dịch vụ,
    // nên nút bật. Chỉ khi Sodium không khởi tạo được mới fail closed.
    expect(
      tester.widget<LoginScreen>(find.byType(LoginScreen)).unavailable,
      !_sodiumAvailable(),
    );
    if (_sodiumAvailable()) {
      // main() override đủ dịch vụ và luật cho S2: mật khẩu hợp lệ, khớp →
      // nút bật (không bấm: không chạy KDF thật).
      await tester.tap(find.text('Tạo tài khoản'));
      await tester.pumpAndSettle();
      const password = 'Wq7#vLp2!zR9@kT4mX';
      await tester.enterText(
        find.byKey(const ValueKey('create.field.main')),
        password,
      );
      await tester.enterText(
        find.byKey(const ValueKey('create.field.confirm')),
        password,
      );
      await tester.pump();
      expect(
        tester.widget<PakPrimaryButton>(find.byType(PakPrimaryButton)).enabled,
        isTrue,
      );
      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);
    }

    // Đổi cài đặt rồi cho app ẩn: store ghi ngay qua `fileSync` của main(),
    // tức chính PigeonPlatformPorts (fsync thư mục `pak/`).
    final store = pakApp.settings;
    expect(
      store.update((s) => s.copyWith(appearance: Appearance.light)),
      isTrue,
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    for (var i = 0; i < 100 && store.dirty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);

    expect(store.dirty, isFalse);
    expect(
      pigeonCalls.where((c) => c.$1 == 'fsyncDirectory').map((c) => c.$2),
      anyElement(equals([pak])),
    );
    expect(SettingsCodec.decode(settingsFile.readAsBytesSync()), store.current);
    expect(store.current.appearance, Appearance.light);
  });

  testWidgets('fr03_real_main_with_header_shows_s3_field_and_login', (
    tester,
  ) async {
    final savedDebugPrint = debugPrint;
    final savedFlutterOnError = FlutterError.onError;
    final savedPlatformOnError = PlatformDispatcher.instance.onError;
    final sep = Platform.pathSeparator;

    final sandbox = Directory.systemTemp.createTempSync('pak_main_s3_');
    addTearDown(() => deleteSandbox(sandbox));
    final vault = '${sandbox.path}${sep}pak${sep}vault';
    Directory(vault).createSync(recursive: true);
    final files = <String, List<int>>{
      for (final name in const ['header', 'cards', 'recent'])
        name: File('test/fixtures/vault/v1/$name').readAsBytesSync(),
    };
    for (final MapEntry(key: name, value: bytes) in files.entries) {
      File('$vault$sep$name').writeAsBytesSync(bytes);
    }

    final messenger = tester.binding.defaultBinaryMessenger;
    const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
    messenger.setMockMethodCallHandler(pathProvider, (call) async {
      if (call.method == 'getApplicationSupportDirectory') {
        return sandbox.path;
      }
      throw MissingPluginException(call.method);
    });
    addTearDown(() => messenger.setMockMethodCallHandler(pathProvider, null));

    const prefix = 'dev.flutter.pigeon.pak_manager.PlatformApi.';
    const replies = <String, Object?>{
      'bootId': '',
      'monotonicMs': 0,
      'excludeFromBackup': null,
      'fsyncDirectory': null,
      'androidSdkInt': 28,
    };
    for (final MapEntry(key: method, value: value) in replies.entries) {
      final channel = BasicMessageChannel<Object?>(
        '$prefix$method',
        PlatformApi.pigeonChannelCodec,
      );
      messenger.setMockDecodedMessageHandler<Object?>(
        channel,
        (message) async => [value],
      );
      addTearDown(
        () => messenger.setMockDecodedMessageHandler<Object?>(channel, null),
      );
    }

    app.main();
    for (var i = 0; i < 100; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
      if (find.byType(CupertinoApp).evaluate().isNotEmpty) {
        break;
      }
    }

    debugPrint = savedDebugPrint;
    FlutterError.onError = savedFlutterOnError;
    PlatformDispatcher.instance.onError = savedPlatformOnError;

    final login = tester.widget<LoginScreen>(find.byType(LoginScreen));
    if (_sodiumAvailable()) {
      // FR-3: có `header` → S3: tên app, ô mật khẩu, nút "Đăng nhập".
      expect(login.hasAccount, isTrue);
      expect(find.text('PAK Manager'), findsOneWidget);
      expect(find.byType(SecretField), findsOneWidget);
      expect(find.byType(PakPrimaryButton), findsOneWidget);
      expect(find.text('Log In'), findsOneWidget);
      // AD-8: main() nối `LockoutGuard`; có `header` mà thiếu `guard` thì
      // bootstrap tạo lại với failCount 0, S3 hiện đủ 10 lần thử.
      expect(
        find.text('10 attempts left before your data is erased.'),
        findsOneWidget,
      );
      expect(
        File('${sandbox.path}${sep}pak${sep}guard').readAsStringSync(),
        '{"v":1,"failCount":0,"waitBootId":null,"waitStartMono":null,'
        '"wiping":false}',
      );
    } else {
      // Thiếu libsodium: fail closed như 1.6 (S1, nút vô hiệu).
      expect(login.hasAccount, isFalse);
      expect(login.unavailable, isTrue);
    }
    // Khởi động không đổi file vault nào.
    for (final MapEntry(key: name, value: bytes) in files.entries) {
      expect(File('$vault$sep$name').readAsBytesSync(), bytes);
    }
  });

  testWidgets('ad26_fr12_main_wires_wipe_with_shared_guard_and_settings', (
    tester,
  ) async {
    final savedDebugPrint = debugPrint;
    final savedFlutterOnError = FlutterError.onError;
    final savedPlatformOnError = PlatformDispatcher.instance.onError;
    final sep = Platform.pathSeparator;

    final sandbox = Directory.systemTemp.createTempSync('pak_main_wipe_');
    addTearDown(() => deleteSandbox(sandbox));
    final pak = '${sandbox.path}${sep}pak';
    final vault = '$pak${sep}vault';
    Directory(vault).createSync(recursive: true);
    for (final name in const ['header', 'cards', 'recent']) {
      File('$vault$sep$name').writeAsBytesSync(
        File('test/fixtures/vault/v1/$name').readAsBytesSync(),
      );
    }
    File('$vault${sep}draft').writeAsBytesSync([1, 2, 3]);
    // Tắt app lúc kiểm lần 10, và có ngày export gần nhất.
    File('$pak${sep}guard')
        .writeAsBytesSync(GuardCodec.encode(const GuardState(failCount: 10)));
    File('$pak${sep}settings').writeAsBytesSync(
      SettingsCodec.encode(
        Settings.defaults.copyWith(lastExportAt: 1762300800000),
      ),
    );

    final messenger = tester.binding.defaultBinaryMessenger;
    const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
    messenger.setMockMethodCallHandler(pathProvider, (call) async {
      if (call.method == 'getApplicationSupportDirectory') {
        return sandbox.path;
      }
      throw MissingPluginException(call.method);
    });
    addTearDown(() => messenger.setMockMethodCallHandler(pathProvider, null));

    const prefix = 'dev.flutter.pigeon.pak_manager.PlatformApi.';
    const replies = <String, Object?>{
      'bootId': '',
      'monotonicMs': 0,
      'excludeFromBackup': null,
      'fsyncDirectory': null,
      'androidSdkInt': 28,
    };
    for (final MapEntry(key: method, value: value) in replies.entries) {
      final channel = BasicMessageChannel<Object?>(
        '$prefix$method',
        PlatformApi.pigeonChannelCodec,
      );
      messenger.setMockDecodedMessageHandler<Object?>(
        channel,
        (message) async => [value],
      );
      addTearDown(
        () => messenger.setMockDecodedMessageHandler<Object?>(channel, null),
      );
    }

    app.main();
    for (var i = 0; i < 100; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
      if (find.byType(CupertinoApp).evaluate().isNotEmpty) {
        break;
      }
    }

    debugPrint = savedDebugPrint;
    FlutterError.onError = savedFlutterOnError;
    PlatformDispatcher.instance.onError = savedPlatformOnError;

    if (!_sodiumAvailable()) {
      // Thiếu libsodium: fail closed, không đụng vault.
      expect(
        tester.widget<LoginScreen>(find.byType(LoginScreen)).unavailable,
        isTrue,
      );
      expect(File('$vault${sep}header').existsSync(), isTrue);
      return;
    }

    // Khung đầu: S5. `guard` của service đã mang `failCount` 10 do
    // `resumeIfNeeded` nạp, tức coordinator và service dùng chung một guard.
    expect(find.byType(WipingScreen), findsOneWidget);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(PakApp)),
    );
    final service = container.read(accountServiceProvider)!;
    expect(service.attemptsLeft, 0);

    for (var i = 0; i < 100; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
      if (find.byType(WipingScreen).evaluate().isEmpty) {
        break;
      }
    }

    // Xong: S1 (chưa có tài khoản), vault sạch, guard và settings về đầu.
    final login = tester.widget<LoginScreen>(find.byType(LoginScreen));
    expect(login.hasAccount, isFalse);
    expect(login.unavailable, isFalse);
    expect(Directory(vault).existsSync(), isFalse);
    expect(
      File('$pak${sep}guard').readAsBytesSync(),
      GuardCodec.encode(GuardState.initial),
    );
    expect(
      SettingsCodec.decode(File('$pak${sep}settings').readAsBytesSync())
          .lastExportAt,
      isNull,
    );
    // Cùng một guard và cùng một `SettingsStore` với app.
    expect(service.attemptsLeft, 10);
    expect(
      tester.widget<PakApp>(find.byType(PakApp)).settings.current.lastExportAt,
      isNull,
    );
  });

  // Blocklist hỏng hoặc không nạp được → fail closed (AD-15, deferred 1.5):
  // S1 nút vô hiệu, không đọc/ghi vault. Máy thiếu libsodium thì Sodium lỗi
  // trước, kết quả vẫn phải là unavailable.
  final blocklistFailures = <String, ByteData? Function()>{
    'garbage_bytes': () =>
        ByteData.sublistView(Uint8List.fromList(List<int>.filled(64, 0x5A))),
    'load_fails': () => null,
  };
  blocklistFailures.forEach((name, reply) {
    testWidgets('ad15_ad11_broken_blocklist_fails_closed_$name', (
      tester,
    ) async {
      final savedDebugPrint = debugPrint;
      final savedFlutterOnError = FlutterError.onError;
      final savedPlatformOnError = PlatformDispatcher.instance.onError;
      final sep = Platform.pathSeparator;

      final sandbox = Directory.systemTemp.createTempSync('pak_blocklist_');
      addTearDown(() => deleteSandbox(sandbox));
      final vault = '${sandbox.path}${sep}pak${sep}vault';

      final messenger = tester.binding.defaultBinaryMessenger;
      const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
      messenger.setMockMethodCallHandler(pathProvider, (call) async {
        if (call.method == 'getApplicationSupportDirectory') {
          return sandbox.path;
        }
        throw MissingPluginException(call.method);
      });
      addTearDown(() => messenger.setMockMethodCallHandler(pathProvider, null));

      // Chỉ chặn asset blocklist; asset khác không được nạp lúc khởi động.
      final assetKeys = <String>[];
      messenger.setMockMessageHandler('flutter/assets', (message) async {
        final key = utf8.decode(Uint8List.sublistView(message!));
        assetKeys.add(key);
        return key == app.blocklistAsset ? reply() : null;
      });
      addTearDown(
        () => messenger.setMockMessageHandler('flutter/assets', null),
      );

      const prefix = 'dev.flutter.pigeon.pak_manager.PlatformApi.';
      const replies = <String, Object?>{
        'bootId': '',
        'monotonicMs': 0,
        'excludeFromBackup': null,
        'fsyncDirectory': null,
        'androidSdkInt': 28,
      };
      for (final MapEntry(key: method, value: value) in replies.entries) {
        final channel = BasicMessageChannel<Object?>(
          '$prefix$method',
          PlatformApi.pigeonChannelCodec,
        );
        messenger.setMockDecodedMessageHandler<Object?>(
          channel,
          (message) async => [value],
        );
        addTearDown(
          () => messenger.setMockDecodedMessageHandler<Object?>(channel, null),
        );
      }

      app.main();
      for (var i = 0; i < 100; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
        if (find.byType(CupertinoApp).evaluate().isNotEmpty) {
          break;
        }
      }

      debugPrint = savedDebugPrint;
      FlutterError.onError = savedFlutterOnError;
      PlatformDispatcher.instance.onError = savedPlatformOnError;

      if (_sodiumAvailable()) {
        // Có libsodium: lỗi đến từ đúng bước nạp blocklist.
        expect(assetKeys, contains(app.blocklistAsset));
      }
      final login = tester.widget<LoginScreen>(find.byType(LoginScreen));
      expect(login.hasAccount, isFalse);
      expect(login.unavailable, isTrue);
      expect(
        find.text("Can't open app data. Restart the app."),
        findsOneWidget,
      );
      expect(Directory(vault).existsSync(), isFalse);
    });
  });

  testWidgets('ad01_run_app_enables_edge_to_edge_without_blocking', (
    tester,
  ) async {
    final calls = <MethodCall>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      calls.add(call);
      // Lỗi của lời gọi edge-to-edge không được chặn khởi động.
      if (call.method == 'SystemChrome.setEnabledSystemUIMode') {
        throw PlatformException(code: 'unavailable');
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );

    app.runPakApp(
      _unavailableStorage(),
      fileSync: RecordingFileSync(),
      systemInfo: FakeSystemInfo(35),
      clock: FakeClock(),
      clipboard: FakeClipboardPort(),
      releaseMode: false,
    );
    await tester.pump();

    expect(
      calls.where((c) => c.method == 'SystemChrome.setEnabledSystemUIMode'),
      [
        isA<MethodCall>().having(
          (c) => c.arguments,
          'arguments',
          'SystemUiMode.edgeToEdge',
        ),
      ],
    );
    expect(find.byType(CupertinoApp), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('fr14_run_pak_app_wires_clock_and_settings_into_gate', (
    tester,
  ) async {
    final clock = FakeClock();
    app.runPakApp(
      _unavailableStorage(),
      fileSync: RecordingFileSync(),
      systemInfo: FakeSystemInfo(35),
      clock: clock,
      clipboard: FakeClipboardPort(),
      releaseMode: false,
    );
    await tester.pump();
    await tester.pump();
    final gate = tester.state<SessionGateState>(find.byType(SessionGate));
    gate.controller.enter(fakeSession());
    await tester.pumpAndSettle();
    expect(find.byType(HomeShell), findsOneWidget);

    final binding = tester.binding;
    binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pump();
    // Mặc định settings: autolock 3 phút.
    clock.advance(const Duration(minutes: 3));
    binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.byType(HomeShell), findsNothing);
    expect(find.byType(LoginScreen), findsOneWidget);
  });

  testWidgets('fr26_ad09_run_pak_app_flushes_draft_on_background_and_lock', (
    tester,
  ) async {
    app.runPakApp(
      _unavailableStorage(),
      fileSync: RecordingFileSync(),
      systemInfo: FakeSystemInfo(35),
      clock: FakeClock(),
      clipboard: FakeClipboardPort(),
      releaseMode: false,
    );
    await tester.pump();
    await tester.pump();
    final gate = tester.state<SessionGateState>(find.byType(SessionGate));
    final store = FakeCardStore();
    final session = fakeSession(null, store);
    gate.controller.enter(session);
    await tester.pumpAndSettle();

    void type(String title) => session.updateDraft(
      mode: CardDraftMode.create,
      cardId: 'dddddddd-0000-4000-8000-000000000001',
      title: title,
      username: '',
      password: '',
      note: '',
    );
    // `pump()` không đẩy đồng hồ: hạn debounce chưa tới, chỉ flush mới ghi.
    type('nền');
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pump();
    expect(store.draftOnDisk?.title, 'nền');
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    type('khóa');
    unawaited(gate.controller.lock());
    await tester.pump();
    expect(store.draftOnDisk?.title, 'khóa');
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
  });

  testWidgets('fr12_ad09_run_pak_app_wires_clipboard_into_lock_and_wipe', (
    tester,
  ) async {
    final sandbox = Directory.systemTemp.createTempSync('pak_main_clip_');
    addTearDown(() => deleteSandbox(sandbox));
    // `clipboardMin` khác mặc định, để thấy hạn lấy từ cài đặt hiện tại.
    final sep = Platform.pathSeparator;
    Directory('${sandbox.path}${sep}pak').createSync();
    File('${sandbox.path}${sep}pak${sep}settings').writeAsBytesSync(
      SettingsCodec.encode(Settings.defaults.copyWith(clipboardMin: 1)),
    );
    final directories = PendingDirectory()..completer.complete(sandbox.path);
    final port = FakeClipboardPort();
    final clock = FakeClock();
    app.runPakApp(
      StorageBootstrap(directories: directories, backup: RecordingBackup()),
      fileSync: RecordingFileSync(),
      systemInfo: FakeSystemInfo(35),
      clock: clock,
      clipboard: port,
      releaseMode: false,
    );
    for (var i = 0; i < 100; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
      if (find.byType(CupertinoApp).evaluate().isNotEmpty) {
        break;
      }
    }
    final container = ProviderScope.containerOf(
      tester.element(find.byType(PakApp)),
    );
    final clipboard = container.read(clipboardServiceProvider);
    if (!_sodiumAvailable()) {
      // Thiếu libsodium: fail closed, không có phiên nào để copy.
      expect(clipboard, isNull);
      return;
    }
    expect(clipboard, isNotNull);

    // Khóa ở tiền cảnh gọi `clearIfOurs` của cùng service.
    final gate = tester.state<SessionGateState>(find.byType(SessionGate));
    gate.controller.enter(fakeSession());
    await tester.pumpAndSettle();
    expect(await clipboard!.copy('Fake-Pass-1'), isA<Copied>());
    // Hạn lấy từ `clipboardMin` của cài đặt đã nạp (1 phút).
    expect(port.copies.single.expireMs, 60000);
    await gate.controller.lock();
    await tester.pumpAndSettle();
    expect(port.clears, [port.copies.single.nonce]);

    // Xóa dữ liệu gọi `clearIfOurs` ở bước clipboard.
    expect(await clipboard.copy('Fake-Pass-2'), isA<Copied>());
    final service = container.read(accountServiceProvider)!;
    // I/O thật xen kẽ việc trong FakeAsync: chờ async thật rồi pump.
    WipeResult? wiped;
    unawaited(service.wipe().then((r) => wiped = r));
    for (var i = 0; i < 100 && wiped == null; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    expect(wiped, isA<WipeDone>());
    expect(port.clears, [port.copies.first.nonce, port.copies.last.nonce]);
  });

  testWidgets('fr35_run_pak_app_wires_generator_to_loaded_settings', (
    tester,
  ) async {
    final sandbox = Directory.systemTemp.createTempSync('pak_main_gen_');
    addTearDown(() => deleteSandbox(sandbox));
    // Tiêu chí khác mặc định, để thấy service đọc đúng `settings` đã nạp.
    const saved = GenSettings(
      length: 20,
      upper: false,
      lower: false,
      digits: true,
      special: false,
    );
    final sep = Platform.pathSeparator;
    Directory('${sandbox.path}${sep}pak').createSync();
    File('${sandbox.path}${sep}pak${sep}settings').writeAsBytesSync(
      SettingsCodec.encode(Settings.defaults.copyWith(gen: saved)),
    );
    app.runPakApp(
      StorageBootstrap(
        directories: PendingDirectory()..completer.complete(sandbox.path),
        backup: RecordingBackup(),
      ),
      fileSync: RecordingFileSync(),
      systemInfo: FakeSystemInfo(35),
      clock: FakeClock(),
      clipboard: FakeClipboardPort(),
      releaseMode: false,
    );
    for (var i = 0; i < 100; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
      if (find.byType(CupertinoApp).evaluate().isNotEmpty) {
        break;
      }
    }
    final generator = ProviderScope.containerOf(
      tester.element(find.byType(PakApp)),
    ).read(generatorServiceProvider);
    if (!_sodiumAvailable()) {
      // Thiếu libsodium: fail closed, không có nguồn ngẫu nhiên.
      expect(generator, isNull);
      return;
    }
    expect(generator!.screenCriteria, saved);
    expect(generator.generate(saved), matches(RegExp(r'^[0-9]{20}$')));
    // Ghi vào chính store mà app đang dùng, xuống tới file.
    expect(generator.updateScreen(length: 21), isTrue);
    final settings = tester.widget<PakApp>(find.byType(PakApp)).settings;
    expect(settings.current.gen, saved.copyWith(length: 21));
    // I/O thật xen kẽ việc trong FakeAsync: chờ async thật rồi pump.
    unawaited(settings.flush());
    for (var i = 0; i < 100 && settings.dirty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    expect(
      SettingsCodec.decode(
        File('${sandbox.path}${sep}pak${sep}settings').readAsBytesSync(),
      ).gen,
      saved.copyWith(length: 21),
    );
  });

  testWidgets('ad11_run_pak_app_without_storage_has_no_generator', (
    tester,
  ) async {
    app.runPakApp(
      _unavailableStorage(),
      fileSync: RecordingFileSync(),
      systemInfo: FakeSystemInfo(35),
      clock: FakeClock(),
      clipboard: FakeClipboardPort(),
      releaseMode: false,
    );
    await tester.pump();
    await tester.pump();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(PakApp)),
    );
    expect(container.read(generatorServiceProvider), isNull);
  });

  testWidgets('nfr08_run_app_waits_for_storage_bootstrap', (tester) async {
    final directories = PendingDirectory();
    final backup = RecordingBackup();
    final fileSync = RecordingFileSync();
    final orientations = <Object?>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemChrome.setPreferredOrientations') {
        orientations.add(call.arguments);
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    // Màn hình điện thoại (390 × 844 logic).
    tester.view.display
      ..devicePixelRatio = 3
      ..size = const Size(1170, 2532);
    addTearDown(tester.view.display.reset);

    app.runPakApp(
      StorageBootstrap(directories: directories, backup: backup),
      fileSync: fileSync,
      systemInfo: FakeSystemInfo(35),
      clock: FakeClock(),
      clipboard: FakeClipboardPort(),
      releaseMode: false,
    );
    await tester.pump();
    // Bootstrap chưa xong: chưa runApp, nhưng điện thoại đã khóa dọc (AD-1).
    expect(find.byType(CupertinoApp), findsNothing);
    expect(directories.calls, 1);
    expect(orientations, [
      ['DeviceOrientation.portraitUp'],
    ]);

    // Khởi động lỗi vẫn runApp (fail-closed ở tầng dữ liệu, không ở UI).
    directories.completer.completeError(StateError('không có thư mục'));
    await tester.pump();
    expect(find.byType(CupertinoApp), findsOneWidget);
    expect(backup.calls, isEmpty);
    // Lưu trữ lỗi: settings chỉ ở RAM, không đọc/ghi file.
    expect(fileSync.calls, isEmpty);
    // Fail closed (story 1.2 → 1.6): S1 với nút vô hiệu và
    // `create.unavailable`; không có dịch vụ tài khoản để đọc/ghi vault.
    final login = tester.widget<LoginScreen>(find.byType(LoginScreen));
    expect(login.hasAccount, isFalse);
    expect(login.unavailable, isTrue);
    expect(find.text("Can't open app data. Restart the app."), findsOneWidget);
  });

  testWidgets('nfr13_run_app_passes_android_sdk_and_falls_back_to_0', (
    tester,
  ) async {
    app.runPakApp(
      _unavailableStorage(),
      fileSync: RecordingFileSync(),
      systemInfo: FakeSystemInfo(27),
      clock: FakeClock(),
      clipboard: FakeClipboardPort(),
      releaseMode: false,
    );
    await tester.pump();
    expect(tester.widget<PakApp>(find.byType(PakApp)).androidSdkInt, 27);

    // Đọc lỗi không chặn khởi động; `0` cho style an toàn nhất.
    app.runPakApp(
      _unavailableStorage(),
      fileSync: RecordingFileSync(),
      systemInfo: FakeSystemInfo(
        null,
        error: PlatformException(code: 'unavailable'),
      ),
      clock: FakeClock(),
      clipboard: FakeClipboardPort(),
      releaseMode: false,
    );
    await tester.pump();
    expect(tester.widget<PakApp>(find.byType(PakApp)).androidSdkInt, 0);
    expect(tester.takeException(), isNull);
  });
}

/// `true` khi libsodium nạp được trong môi trường test (CI có build hook;
/// máy dev Windows thiếu VS Build Tools thì không).
bool _sodiumAvailable() {
  try {
    SodiumSumoInit.init();
    return true;
  } on Object {
    return false;
  }
}

StorageBootstrap _unavailableStorage() => StorageBootstrap(
  directories: FailingDirectory(),
  backup: RecordingBackup(),
);
