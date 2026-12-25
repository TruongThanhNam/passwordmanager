// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Vietnamese (`vi`).
class AppLocalizationsVi extends AppLocalizations {
  AppLocalizationsVi([String locale = 'vi']) : super(locale);

  @override
  String get appName => 'PAK Manager';

  @override
  String get tabCards => 'Quản lý mật khẩu';

  @override
  String get tabGenerator => 'Tạo mật khẩu';

  @override
  String get generatorTitle => 'Tạo mật khẩu';

  @override
  String get tabSettings => 'Cài đặt';

  @override
  String get loginCreate => 'Tạo tài khoản';

  @override
  String get loginSubmit => 'Đăng nhập';

  @override
  String get loginWrong => 'Sai mật khẩu.';

  @override
  String get loginCorrupt =>
      'Dữ liệu bị hỏng — Mật khẩu đúng nhưng không đọc được dữ liệu. Bạn có thể dùng \"Xóa & Tạo tài khoản mới\" rồi import lại từ file export.';

  @override
  String get loginRetry => 'Chưa kiểm tra được mật khẩu. Hãy thử lại.';

  @override
  String loginAttempts(int N) {
    return 'Còn $N lần thử trước khi dữ liệu bị xóa.';
  }

  @override
  String loginLockout(String time) {
    return 'Thử lại sau $time';
  }

  @override
  String get createWarning =>
      'Không có cách khôi phục mật khẩu chính. Nếu quên, bạn sẽ mất toàn bộ dữ liệu.';

  @override
  String get createFieldMain => 'Mật khẩu chính';

  @override
  String get createFieldConfirm => 'Nhập lại mật khẩu chính';

  @override
  String get pwNonAscii =>
      'Chỉ dùng chữ không dấu, số, ký hiệu và khoảng trắng. Chữ có dấu có thể bị bàn phím ghi khác đi và khiến bạn không đăng nhập được.';

  @override
  String pwStrength(String level) {
    return 'Độ mạnh: $level';
  }

  @override
  String get pwStrengthLow => 'Thấp';

  @override
  String get pwStrengthMedium => 'Trung bình';

  @override
  String get pwStrengthHigh => 'Cao';

  @override
  String pwTooShort(int n) {
    return 'Cần ít nhất 15 ký tự (hiện có $n).';
  }

  @override
  String get pwTooLong => 'Tối đa 128 ký tự.';

  @override
  String get pwCommon =>
      'Mật khẩu này quá phổ biến hoặc đã bị lộ. Hãy chọn mật khẩu khác.';

  @override
  String get pwPattern =>
      'Không dùng một ký tự lặp lại hoặc một dãy liên tiếp.';

  @override
  String get pwMismatch => 'Hai mật khẩu không khớp.';

  @override
  String get createUnavailable =>
      'Không mở được dữ liệu của app. Hãy khởi động lại app.';

  @override
  String get createFailed => 'Không tạo được tài khoản. Hãy thử lại.';

  @override
  String get pwReveal => 'Hiện mật khẩu';

  @override
  String get pwHide => 'Ẩn mật khẩu';

  @override
  String get settingsLockVault => 'Khóa Vault';

  @override
  String get wiping => 'Đang xóa dữ liệu…';

  @override
  String get loginErase => 'Xóa & Tạo tài khoản mới';

  @override
  String get eraseTitle => 'Xóa toàn bộ dữ liệu?';

  @override
  String get eraseBody =>
      'Mọi card, Recent và bản nháp sẽ bị xóa vĩnh viễn. Không thể khôi phục.';

  @override
  String get eraseHold => 'Giữ 3 giây để xóa';

  @override
  String get commonCancel => 'Hủy';

  @override
  String get commonSave => 'Lưu';

  @override
  String get commonOk => 'OK';

  @override
  String get commonDone => 'Xong';

  @override
  String get emptyCards =>
      'Chưa có card nào. Bấm + để lưu thông tin đăng nhập đầu tiên.';

  @override
  String emptySearch(String query) {
    return 'Không có card nào khớp \"$query\".';
  }

  @override
  String get searchPlaceholder => 'Tìm theo tiêu đề';

  @override
  String get searchClear => 'Xóa từ khóa';

  @override
  String get cardNewTitle => 'Card mới';

  @override
  String get cardEditTitle => 'Sửa card';

  @override
  String get cardMore => 'Thao tác khác';

  @override
  String get cardMenuEdit => 'Sửa';

  @override
  String get cardMenuDelete => 'Xóa';

  @override
  String get cardFieldTitle => 'Tiêu đề';

  @override
  String get cardFieldUsername => 'Tên đăng nhập';

  @override
  String get cardFieldPassword => 'Mật khẩu';

  @override
  String get cardFieldNote => 'Ghi chú';

  @override
  String get cardRequired => 'Bắt buộc';

  @override
  String get cardPasswordHidden => 'Mật khẩu đang ẩn';

  @override
  String get cardSaveFailed => 'Không lưu được card. Hãy thử lại.';

  @override
  String cardDeleteTitle(String title) {
    return 'Xóa card \"$title\"?';
  }

  @override
  String get cardDeleteBody => 'Không thể hoàn tác.';

  @override
  String get cardDeleteConfirm => 'Xóa';

  @override
  String get cardDeleteFailed => 'Không xóa được card. Hãy thử lại.';

  @override
  String get discardTitle => 'Bỏ thay đổi?';

  @override
  String get discardKeepEditing => 'Tiếp tục sửa';

  @override
  String get discardDiscard => 'Bỏ thay đổi';

  @override
  String get draftTitle => 'Tiếp tục bản nháp?';

  @override
  String get draftBody => 'Bạn có một card chưa lưu.';

  @override
  String get draftDiscard => 'Bỏ bản nháp';

  @override
  String get draftContinue => 'Tiếp tục';

  @override
  String get generatorLength => 'Độ dài mật khẩu';

  @override
  String get generatorUpper => 'Chữ hoa (A–Z)';

  @override
  String get generatorLower => 'Chữ thường (a–z)';

  @override
  String get generatorDigits => 'Chữ số (0–9)';

  @override
  String get generatorSpecial => 'Ký tự đặc biệt';

  @override
  String get generatorRefresh => 'Tạo mật khẩu khác';

  @override
  String get copy => 'Copy';

  @override
  String get toastCopied => 'Đã copy';
}
