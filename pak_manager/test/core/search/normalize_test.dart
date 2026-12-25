import 'package:flutter_test/flutter_test.dart';
import 'package:pak_manager/core/search/normalize.dart';

// FR-19: chữ thường, bỏ dấu tiếng Việt, đ → d; khớp chuỗi con.
void main() {
  test('fr19_every_vietnamese_letter_maps_to_its_base_letter', () {
    const letters = {
      'a': 'àáảãạăằắẳẵặâầấẩẫậÀÁẢÃẠĂẰẮẲẴẶÂẦẤẨẪẬ',
      'd': 'đĐ',
      'e': 'èéẻẽẹêềếểễệÈÉẺẼẸÊỀẾỂỄỆ',
      'i': 'ìíỉĩịÌÍỈĨỊ',
      'o': 'òóỏõọôồốổỗộơờớởỡợÒÓỎÕỌÔỒỐỔỖỘƠỜỚỞỠỢ',
      'u': 'ùúủũụưừứửữựÙÚỦŨỤƯỪỨỬỮỰ',
      'y': 'ỳýỷỹỵỲÝỶỸỴ',
    };
    letters.forEach((base, all) {
      expect(normalizeForSearch(all), base * all.length, reason: base);
    });
  });

  test('fr19_decomposed_marks_normalize_like_precomposed', () {
    // "Ngân hàng", "Điện thoại", "ưỡ" ở dạng tách dấu.
    expect(normalizeForSearch('Nga\u0302n ha\u0300ng'), 'ngan hang');
    expect(normalizeForSearch('Đie\u0323\u0302n thoa\u0323i'), 'dien thoai');
    expect(
      normalizeForSearch('u\u031Bo\u031B\u0303a\u0306\u0301\u0309'),
      'uoa',
    );
  });

  test('fr19_other_characters_are_kept', () {
    expect(normalizeForSearch(''), '');
    expect(normalizeForSearch('Wi-Fi 5G (nhà) 😀 日本'), 'wi-fi 5g (nha) 😀 日本');
  });

  test('fr19_query_matches_substring_ignoring_case_and_marks', () {
    for (final (query, title) in [
      ('ngan hang', 'Ngân hàng'),
      ('NGÂN HÀNG', 'ngan hang'),
      ('d', 'đ'),
      ('đ', 'd'),
      ('GMAIL', 'Tài khoản Gmail'),
      ('n ha', 'Ngân hàng'),
      ('ha\u0300ng', 'Ngân hàng'),
    ]) {
      expect(titleMatcher(query)(title), isTrue, reason: '$query / $title');
    }
    expect(titleMatcher('nganhang')('Ngân hàng'), isFalse);
    expect(titleMatcher('zalo')('Facebook'), isFalse);
  });

  test('fr19_query_edges_are_trimmed_and_blank_matches_all', () {
    expect(titleMatcher(' face ')('Facebook'), isTrue);
    expect(titleMatcher('')('Facebook'), isTrue);
    expect(titleMatcher('   ')('Facebook'), isTrue);
  });
}
