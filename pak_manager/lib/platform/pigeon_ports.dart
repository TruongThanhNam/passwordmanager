import '../core/ports/backup_port.dart';
import '../core/ports/clipboard_port.dart';
import '../core/ports/clock_port.dart';
import '../core/ports/file_sync_port.dart';
import '../core/ports/system_info_port.dart';
import 'platform_api.g.dart';

/// Cài [ClockPort], [FileSyncPort], [BackupPort], [SystemInfoPort],
/// [ClipboardPort] bằng API Pigeon (AD-11).
final class PigeonPlatformPorts
    implements
        ClockPort,
        FileSyncPort,
        BackupPort,
        SystemInfoPort,
        ClipboardPort {
  PigeonPlatformPorts({PlatformApi? api}) : _api = api ?? PlatformApi();

  final PlatformApi _api;

  @override
  Future<int> monotonicMs() => _api.monotonicMs();

  @override
  Future<String> bootId() => _api.bootId();

  @override
  Future<void> fsyncDirectory(String path) => _api.fsyncDirectory(path);

  @override
  Future<void> excludeFromBackup(String dirPath) =>
      _api.excludeFromBackup(dirPath);

  @override
  Future<int> androidSdkInt() => _api.androidSdkInt();

  @override
  Future<void> copy(
    String value, {
    required String nonce,
    required int expireMs,
  }) => _api.clipboardCopy(value, nonce, expireMs);

  @override
  Future<bool> clearIfOurs(String nonce) => _api.clipboardClearIfOurs(nonce);
}
