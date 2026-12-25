/// Bộ ký tự của generator (FR-27, FR-30), dùng chung cho màn hình Tạo mật
/// khẩu và sheet trong form card.
const String genLowerChars = 'abcdefghijklmnopqrstuvwxyz';
const String genUpperChars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';
const String genDigitChars = '0123456789';
const String genSpecialChars = r'''~!@#$%^&*+-/.,\{}[]();:?<>"'_''';

/// Độ mạnh của mật khẩu do generator sinh, theo entropy (FR-34). Khác
/// `PasswordStrength` của mật khẩu chính (theo mẫu dễ đoán, FR-2): hai cách
/// tính không thay cho nhau được.
enum GeneratorStrength { low, medium, high }
