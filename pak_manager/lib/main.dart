import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sodium/sodium_sumo.dart';

import 'core/crypto/random_source.dart';
import 'core/io/atomic_file_writer.dart';
import 'core/io/pak_paths.dart';
import 'core/policy/blocklist_filter.dart';
import 'core/policy/password_policy.dart';
import 'core/policy/strength_estimator.dart';
import 'core/ports/clipboard_port.dart';
import 'core/ports/clock_port.dart';
import 'core/ports/file_sync_port.dart';
import 'core/ports/system_info_port.dart';
import 'error_policy.dart';
import 'features/shared/orientation.dart';
import 'features/shared/pak_app.dart';
import 'features/shared/providers.dart';
import 'platform/path_provider_directory.dart';
import 'platform/pigeon_ports.dart';
import 'services/account_service.dart';
import 'services/clipboard_service.dart';
import 'services/generator_service.dart';
import 'services/lockout_guard.dart';
import 'services/session_controller.dart';
import 'services/settings_store.dart';
import 'services/storage_bootstrap.dart';
import 'services/wipe_coordinator.dart';

/// Asset Bloom filter blocklist (AD-15).
const blocklistAsset = 'assets/blocklist.bloom';

/// Composition root duy nhất: file duy nhất ngoài `lib/platform/` được import
/// `lib/platform/` để nối adapter vào port (AD-2).
void main() {
  final ports = PigeonPlatformPorts();
  runPakApp(
    StorageBootstrap(directories: const PathProviderDirectory(), backup: ports),
    fileSync: ports,
    systemInfo: ports,
    clock: ports,
    clipboard: ports,
    releaseMode: kReleaseMode,
  );
}

/// Chạy app theo chính sách lỗi (AD-18), cùng zone với `ensureInitialized`.
///
/// Thứ tự: edge-to-edge → khóa hướng màn hình → khởi động lưu trữ (AD-11) →
/// nạp `settings` trước frame đầu (AD-13) → nối tài khoản (Sodium, blocklist,
/// `ClipboardService`, `GeneratorService`, `AccountService.bootstrap`) → đọc API Android →
/// `runApp`. Không bước nào ném ra trước `runApp`: lưu trữ lỗi thì
/// `settings` chỉ ở RAM với giá trị mặc định; lưu trữ, Sodium hoặc
/// blocklist lỗi thì `SessionGate` nhận `BootstrapUnavailable` (fail closed,
/// không đọc/ghi vault); không đọc được API Android thì dùng `0` (style an
/// toàn nhất).
void runPakApp(
  StorageBootstrap storage, {
  required FileSyncPort fileSync,
  required SystemInfoPort systemInfo,
  required ClockPort clock,
  required ClipboardPort clipboard,
  required bool releaseMode,
}) {
  runWithErrorPolicy(() async {
    final binding = WidgetsFlutterBinding.ensureInitialized();
    // Vẽ sau thanh hệ thống (Android < 15 không tự bật; chỉ có tác dụng từ
    // API 29, máy cũ hơn xem `pakSystemUiStyle`) để thanh trong suốt lộ nền
    // app thay vì nền cửa sổ. Lỗi bị nuốt, không chặn khởi động.
    try {
      unawaited(
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge)
            .catchError((Object _) {}),
      );
    } on Object {
      // Giữ chế độ mặc định của hệ thống.
    }
    final view = binding.platformDispatcher.implicitView;
    if (view != null) {
      applyOrientationPolicy(view);
    }
    final result = await storage.run();
    final writer = AtomicFileWriter(fileSync);
    final settings = await SettingsStore.load(switch (result) {
      StorageReady(:final paths) => paths.settingsFile,
      StorageUnavailable() => null,
    }, writer);
    final account = switch (result) {
      StorageReady(:final paths) => await _wireAccount(
        paths,
        writer: writer,
        fileSync: fileSync,
        clock: clock,
        clipboard: clipboard,
        settings: settings,
      ),
      StorageUnavailable() => const _AccountWiring.unavailable(),
    };
    final androidSdkInt = await _readAndroidSdkInt(systemInfo);
    runApp(
      ProviderScope(
        overrides: [
          accountServiceProvider.overrideWithValue(account.service),
          passwordPolicyProvider.overrideWithValue(account.policy),
          if (account.estimator case final estimator?)
            strengthEstimatorProvider.overrideWithValue(estimator),
          bootstrapResultProvider.overrideWithValue(account.bootstrap),
          clipboardServiceProvider.overrideWithValue(account.clipboard),
          generatorServiceProvider.overrideWithValue(account.generator),
          // Tự khóa (FR-14/15): hạn chụp từ cài đặt hiện tại mỗi lần đếm.
          // Khóa ở tiền cảnh xóa clipboard nếu còn của app (AD-9).
          sessionControllerFactoryProvider.overrideWithValue(
            () => SessionController(
              clock: clock,
              limits: () => settings.current,
              clearClipboardIfOurs:
                  account.clipboard?.clearIfOurs ?? _noClipboard,
            ),
          ),
        ],
        child: PakApp(settings: settings, androidSdkInt: androidSdkInt),
      ),
    );
  }, releaseMode: releaseMode);
}

/// Những gì `SessionGate` cần từ tầng dưới.
final class _AccountWiring {
  const _AccountWiring({
    required this.service,
    required this.policy,
    required this.estimator,
    required this.bootstrap,
    required this.clipboard,
    required this.generator,
  });

  /// Fail closed: không có dịch vụ, không có luật, không đọc/ghi vault.
  const _AccountWiring.unavailable()
    : service = null,
      policy = null,
      estimator = null,
      bootstrap = const BootstrapUnavailable(),
      clipboard = null,
      generator = null;

  final AccountService? service;
  final ClipboardService? clipboard;
  final GeneratorService? generator;
  final PasswordPolicy? policy;
  final StrengthEstimator? estimator;
  final BootstrapResult bootstrap;
}

/// Nối `AccountService` khi lưu trữ đã sẵn sàng: khởi tạo Sodium, nạp
/// blocklist, dựng `StrengthEstimator` (làm nóng từ điển) và `LockoutGuard`
/// (đo thời gian chờ bằng [clock]), `ClipboardService` (nonce từ Sodium, hạn
/// đo bằng [clock], `clipboardMin` từ [settings]), `GeneratorService` (tiêu chí
/// ở [settings]) và `WipeCoordinator` (xóa ngày export gần nhất qua [settings],
/// xóa clipboard qua `ClipboardService`) rồi chạy `bootstrap()` (kiểm `vault/header`
/// và nạp `guard` 4 KiB, nên không cần màn chờ, UX-DR30; xóa dở dang thì
/// trả `BootstrapWiping` để S5 xóa nốt).
/// Sodium hoặc blocklist lỗi → [_AccountWiring.unavailable]. Không ném.
Future<_AccountWiring> _wireAccount(
  PakPaths paths, {
  required AtomicFileWriter writer,
  required FileSyncPort fileSync,
  required ClockPort clock,
  required ClipboardPort clipboard,
  required SettingsStore settings,
}) async {
  final SodiumSumo sodium;
  try {
    sodium = await SodiumSumoInit.init();
  } on Object {
    return const _AccountWiring.unavailable();
  }
  final BlocklistFilter? blocklist;
  try {
    final data = await rootBundle.load(blocklistAsset);
    blocklist = BlocklistFilter.parse(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
  } on Object {
    return const _AccountWiring.unavailable();
  }
  if (blocklist == null) {
    return const _AccountWiring.unavailable();
  }
  final StrengthEstimator estimator;
  try {
    estimator = StrengthEstimator();
  } on Object {
    return const _AccountWiring.unavailable();
  }
  final LockoutGuard guard;
  try {
    guard = LockoutGuard(
      sodium: sodium,
      writer: writer,
      path: paths.guardFile,
      clock: clock,
    );
  } on Object {
    return const _AccountWiring.unavailable();
  }
  final random = SodiumRandomSource(sodium);
  final clipboardService = ClipboardService(
    clipboard,
    clock,
    random,
    limits: () => settings.current,
  );
  final service = AccountService(
    sodium: sodium,
    random: random,
    writer: writer,
    fileSync: fileSync,
    paths: paths,
    guard: guard,
    wipe: WipeCoordinator(
      paths: paths,
      guard: guard,
      settings: settings,
      fileSync: fileSync,
      clearClipboard: clipboardService.clearIfOurs,
    ),
  );
  final bootstrap = await service.bootstrap();
  if (bootstrap is BootstrapUnavailable) {
    return const _AccountWiring.unavailable();
  }
  return _AccountWiring(
    service: service,
    policy: PasswordPolicy(blocklist),
    estimator: estimator,
    bootstrap: bootstrap,
    clipboard: clipboardService,
    generator: GeneratorService(random, settings),
  );
}

/// Hook clipboard rỗng khi không có `ClipboardService` (không có phiên nào).
Future<void> _noClipboard() async {}

Future<int> _readAndroidSdkInt(SystemInfoPort systemInfo) async {
  try {
    return await systemInfo.androidSdkInt();
  } on Object {
    return 0;
  }
}
