/// Chuẩn hóa chuỗi để tìm kiếm (FR-19): chữ thường, bỏ dấu tiếng Việt,
/// `đ` → `d`. Nhận cả chữ dựng sẵn (NFC) lẫn chữ tách dấu (NFD), vì bàn phím
/// và nguồn dán khác nhau cho ra dạng khác nhau.
///
/// Kết quả là bản rõ của tiêu đề (AD-22): chỉ dùng trong RAM, không lưu, không
/// log.
String normalizeForSearch(String value) {
  final out = StringBuffer();
  for (final unit in value.toLowerCase().codeUnits) {
    if (_combiningMarks.contains(unit)) {
      continue;
    }
    out.writeCharCode(_baseLetters[unit] ?? unit);
  }
  return out.toString();
}

/// Phép khớp tiêu đề với [query] (FR-19): `true` khi tiêu đề chứa [query] sau
/// khi chuẩn hóa cả hai. Khoảng trắng ở hai đầu [query] bị bỏ qua (bàn phím
/// hay tự thêm); [query] rỗng thì khớp mọi tiêu đề.
bool Function(String title) titleMatcher(String query) {
  final needle = normalizeForSearch(query.trim());
  return (title) => normalizeForSearch(title).contains(needle);
}

/// Dấu kết hợp của tiếng Việt: huyền, sắc, mũ, ngã, trăng, hỏi, móc, nặng.
const Set<int> _combiningMarks = {
  0x0300,
  0x0301,
  0x0302,
  0x0303,
  0x0306,
  0x0309,
  0x031B,
  0x0323,
};

/// Mã của chữ thường có dấu dựng sẵn → mã chữ gốc.
final Map<int, int> _baseLetters = {
  for (final MapEntry(key: base, value: letters) in const {
    'a': 'àáảãạăằắẳẵặâầấẩẫậ',
    'd': 'đ',
    'e': 'èéẻẽẹêềếểễệ',
    'i': 'ìíỉĩị',
    'o': 'òóỏõọôồốổỗộơờớởỡợ',
    'u': 'ùúủũụưừứửữự',
    'y': 'ỳýỷỹỵ',
  }.entries)
    for (final unit in letters.codeUnits) unit: base.codeUnitAt(0),
};
