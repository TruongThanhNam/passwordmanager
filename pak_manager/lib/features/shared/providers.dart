import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/policy/password_policy.dart';
import '../../core/policy/strength_estimator.dart';
import '../../services/account_service.dart';
import '../../services/clipboard_service.dart';
import '../../services/generator_service.dart';
import '../../services/session_controller.dart';
import '../../services/vault_session.dart';

// Provider gốc của app (Riverpod viết tay, không codegen). `main.dart` nối
// giá trị thật bằng `overrideWithValue`. Giá trị mặc định là fail closed: khi
// không override, app coi như dữ liệu không dùng được.

/// Dịch vụ tài khoản; `null` khi lưu trữ hoặc Sodium không dùng được.
final accountServiceProvider = Provider<AccountService?>((ref) => null);

/// Lối duy nhất ghi clipboard (AD-17); `null` khi lưu trữ hoặc Sodium không
/// dùng được (khi đó cũng không có phiên nào để copy).
final clipboardServiceProvider = Provider<ClipboardService?>((ref) => null);

/// Sinh mật khẩu và bộ tiêu chí dùng chung (FR-35); `null` khi `main.dart`
/// không nối được tài khoản: lưu trữ, Sodium, blocklist, `StrengthEstimator`,
/// `LockoutGuard` hoặc bootstrap lỗi (khi đó cũng không có phiên nào).
final generatorServiceProvider = Provider<GeneratorService?>((ref) => null);

/// Luật mật khẩu chính; `null` khi `assets/blocklist.bloom` không đọc được
/// (không bao giờ âm thầm bỏ luật "phổ biến").
final passwordPolicyProvider = Provider<PasswordPolicy?>((ref) => null);

/// Ước lượng độ mạnh. `main.dart` dựng sớm để làm nóng từ điển `zxcvbnm`.
final strengthEstimatorProvider = Provider<StrengthEstimator>(
  (ref) => StrengthEstimator(),
);

/// Trạng thái tài khoản lúc khởi động, tính trước `runApp`.
final bootstrapResultProvider = Provider<BootstrapResult>(
  (ref) => const BootstrapUnavailable(),
);

/// Cách dựng [SessionController] cho `SessionGate`. Mặc định không có đồng
/// hồ = không tự khóa; `main.dart` nối `ClockPort` và cài đặt hiện tại
/// (features không import `core/ports`).
final sessionControllerFactoryProvider = Provider<SessionController Function()>(
  (ref) => SessionController.new,
);

/// Bộ điều khiển phiên (AD-9). Chỉ có trong `ProviderScope` của phiên do
/// `SessionGate` dựng; ngoài scope đó thì ném lỗi.
final sessionControllerProvider = Provider<SessionController>(
  (ref) => throw UnimplementedError('sessionControllerProvider ngoài phiên'),
);

/// Phiên đang mở. Chỉ có trong `ProviderScope` của phiên; khóa là gỡ scope.
final vaultSessionProvider = Provider<VaultSession>(
  (ref) => throw UnimplementedError('vaultSessionProvider ngoài phiên'),
);
