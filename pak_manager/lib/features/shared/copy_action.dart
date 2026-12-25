import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/app_localizations.dart';
import '../../services/clipboard_service.dart';
import 'providers.dart';
import 'toast_host.dart';

/// Copy [value] qua `clipboardServiceProvider` (FR-64, FR-65): [Copied] thì
/// hiện toast `toast.copied`; [CopyFailed] hoặc không có service thì im lặng.
/// [ref] là của màn trong cây phiên. Không giữ [value] sau lời gọi.
Future<void> copyWithToast(WidgetRef ref, String value) async {
  final clipboard = ref.read(clipboardServiceProvider);
  if (clipboard == null) {
    return;
  }
  // Đọc trước khi chờ: màn có thể đã bị gỡ khi native trả về.
  final toast = ref.read(toastProvider);
  final message = AppLocalizations.of(ref.context).toastCopied;
  switch (await clipboard.copy(value)) {
    case Copied():
      toast.show(message);
    case CopyFailed():
      break;
  }
}
