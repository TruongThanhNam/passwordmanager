import 'vault_session.dart';

/// Kết quả [AccountService.bootstrap].
sealed class BootstrapResult {
  const BootstrapResult();
}

/// Chưa có tài khoản đã commit (không có `vault/header`): hiện S1.
final class BootstrapNoAccount extends BootstrapResult {
  const BootstrapNoAccount();

  @override
  String toString() => 'BootstrapNoAccount()';
}

/// Có `vault/header`: hiện S3.
final class BootstrapHasAccount extends BootstrapResult {
  const BootstrapHasAccount();

  @override
  String toString() => 'BootstrapHasAccount()';
}

/// Đang xóa dở (`wiping` còn trên đĩa hoặc `failCount` đã tới giới hạn, AD-26):
/// chưa xóa gì; `SessionGate` hiện S5 và gọi [AccountService.wipe] để xóa
/// nốt, rồi về S1.
final class BootstrapWiping extends BootstrapResult {
  const BootstrapWiping();

  @override
  String toString() => 'BootstrapWiping()';
}

/// Lưu trữ, Sodium hoặc blocklist không dùng được (fail closed): không đọc/ghi
/// vault, không cho tạo tài khoản.
final class BootstrapUnavailable extends BootstrapResult {
  const BootstrapUnavailable();

  @override
  String toString() => 'BootstrapUnavailable()';
}

/// Kết quả [AccountService.create].
sealed class CreateResult {
  const CreateResult();
}

/// Tài khoản đã commit (`header` đã ghi); [session] là phiên mới, người gọi
/// sở hữu và phải `dispose`.
final class CreateSuccess extends CreateResult {
  const CreateSuccess(this.session);

  final VaultSession session;

  @override
  String toString() => 'CreateSuccess($session)';
}

/// Không tạo được tài khoản; không để lại `header`. Không kèm lý do (UI chỉ
/// hiện `create.failed`).
final class CreateFailure extends CreateResult {
  const CreateFailure();

  @override
  String toString() => 'CreateFailure()';
}

/// Kết quả [AccountService.unlock] (AD-5). UI ánh xạ sang microcopy.
sealed class UnlockResult {
  const UnlockResult();
}

/// Đúng mật khẩu, dữ liệu giải mã được; [session] là phiên mới, người gọi
/// sở hữu và phải `dispose`.
final class UnlockSuccess extends UnlockResult {
  const UnlockSuccess(this.session);

  final VaultSession session;

  @override
  String toString() => 'UnlockSuccess($session)';
}

/// `kcv` lệch: sai mật khẩu (`login.wrong`).
final class UnlockWrongPassword extends UnlockResult {
  const UnlockWrongPassword();

  @override
  String toString() => 'UnlockWrongPassword()';
}

/// Header hỏng/không đọc được/quá lớn, vault mới hơn app hỗ trợ (AD-25), hoặc
/// mật khẩu đúng nhưng dữ liệu không giải mã được hay quá lớn
/// (`login.corrupt`). Không file nào bị xóa, không bao giờ dẫn tới xóa.
final class UnlockCorrupt extends UnlockResult {
  const UnlockCorrupt();

  @override
  String toString() => 'UnlockCorrupt()';
}

/// Lỗi của app chứ không phải của mật khẩu hay dữ liệu (`login.retry`).
/// Người dùng bấm "Đăng nhập" lại ngay. Hai nhánh:
///
/// - KDF không chạy được (thiếu bộ nhớ Argon2, isolate lỗi, ném; FR-7,
///   TC-6): lần thử đã ghi trước KDF được hoàn lại
///   (`LockoutGuard.revertAttempt`), thường là số lần thử còn lại không đổi;
///   nếu ghi hoàn lượt lỗi thì lần thử vẫn tính (fail closed). Nhánh này
///   không bao giờ dẫn tới xóa.
/// - Mật khẩu đúng ở lần thứ 10 mà ghi `failCount` 0 xuống `guard` lỗi cả
///   hai lần (ghi lại một lần, `DW-2.3-2`): không mở phiên. RAM đã về 0 nên
///   lần nhập kế ghi `failCount` 1 đè số 10 trên đĩa trước KDF. Lần ghi đó
///   cũng lỗi thì vẫn là [UnlockRetry] (không phải [UnlockUnavailable] với
///   lời khuyên khởi động lại app), cho tới khi một lần ghi trước KDF thành
///   công. Nhánh này **có thể** dẫn tới xóa: tắt app khi đĩa còn số 10 thì
///   lần mở sau thấy 10 và xóa vault (`DW-3.1-1`, rủi ro đã chấp nhận).
final class UnlockRetry extends UnlockResult {
  const UnlockRetry();

  @override
  String toString() => 'UnlockRetry()';
}

/// Không được thử lúc này (AD-8): đang trong thời gian chờ 30 phút sau lần
/// sai thứ 5–9 (đếm ngược lấy từ [AccountService.lockoutRemaining]), hoặc
/// đã hết lượt (`failCount` = 10). Không ghi lần thử, không chạy KDF (có thể
/// ghi mốc chờ vừa neo lại, AD-8).
final class UnlockLockedOut extends UnlockResult {
  const UnlockLockedOut();

  @override
  String toString() => 'UnlockLockedOut()';
}

/// Không ghi được lần thử xuống `guard` trước KDF (AD-8): lần thử bị hủy,
/// không chạy KDF, số lần thử còn lại không đổi (`create.unavailable`).
/// Ngoại lệ: khi đĩa có thể còn `failCount` 10 của lần nhập đúng trước đó
/// thì là [UnlockRetry] (`DW-2.3-2`).
final class UnlockUnavailable extends UnlockResult {
  const UnlockUnavailable();

  @override
  String toString() => 'UnlockUnavailable()';
}

/// Sai ở lần thứ 10 (`kcv` lệch, `failCount` đã ghi 10 trước KDF): phải xóa
/// toàn bộ dữ liệu (FR-4). `unlock` chưa xóa gì; UI chuyển sang S5, nơi gọi
/// [AccountService.wipe]. Mật khẩu đúng ở lần thứ 10 vẫn đăng nhập thường.
final class UnlockWipeRequired extends UnlockResult {
  const UnlockWipeRequired();

  @override
  String toString() => 'UnlockWipeRequired()';
}

/// Một lần [AccountService.unlock] khác đang chạy: lần gọi này không làm gì
/// (không ghi `guard`, không chạy KDF).
final class UnlockBusy extends UnlockResult {
  const UnlockBusy();

  @override
  String toString() => 'UnlockBusy()';
}
