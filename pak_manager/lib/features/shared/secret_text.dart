import 'package:cupertino_ui/cupertino_ui.dart';

import 'theme/pak_colors.dart';
import 'theme/pak_text_styles.dart';

/// Loại ký tự của mật khẩu, quyết định màu khi hiện (FR-33, UX-DR25).
enum PasswordCharKind { letter, digit, symbol }

/// Ký tự rộng 0 chèn giữa các ký tự mật khẩu: mỗi ký tự thành một điểm ngắt
/// dòng, nên mật khẩu dài xuống dòng theo ký tự thay vì theo "từ" (Flutter
/// chỉ ngắt ở ranh giới từ, `Fake-Pass-2` sẽ ngắt ở `-`).
const String secretTextBreak = '\u200B';

final RegExp _letter = RegExp(r'^\p{L}$', unicode: true);

/// Phân loại một rune (một code point Unicode, dạng chuỗi): chữ số ASCII
/// `0-9` → [PasswordCharKind.digit]; chữ cái Unicode (`\p{L}`, gồm cả chữ có
/// dấu dựng sẵn) → [PasswordCharKind.letter]; còn lại (ký hiệu, khoảng
/// trắng, emoji, dấu kết hợp) → [PasswordCharKind.symbol].
PasswordCharKind passwordCharKind(String rune) {
  if (rune.length == 1) {
    final unit = rune.codeUnitAt(0);
    if (unit >= 0x30 && unit <= 0x39) {
      return PasswordCharKind.digit;
    }
  }
  return _letter.hasMatch(rune)
      ? PasswordCharKind.letter
      : PasswordCharKind.symbol;
}

/// Màu token của [kind]: `pw-letter`/`pw-digit`/`pw-symbol`.
CupertinoDynamicColor passwordCharColor(PasswordCharKind kind) =>
    switch (kind) {
      PasswordCharKind.letter => PakColors.pwLetter,
      PasswordCharKind.digit => PakColors.pwDigit,
      PasswordCharKind.symbol => PakColors.pwSymbol,
    };

/// Hiển thị bí mật duy nhất của app (AD-14, FR-64, UX-DR25): mọi chỗ hiện
/// mật khẩu hoặc Ghi chú dùng widget này, không dùng `SelectableText` hay
/// `EditableText`.
///
/// - Chữ là `Text` thường bọc trong [SelectionContainer.disabled]: không chọn
///   được, kể cả khi có `SelectionArea` tổ tiên; bấm giữ không mở menu hệ
///   thống; không kéo thả ra ngoài được.
/// - [SecretText] (mặc định): chữ thường theo [style], [maxLines] tùy chọn
///   kèm "…" khi bị cắt (Ghi chú thu gọn).
/// - [SecretText.password]: password-inline (mặc định
///   [PakTextStyles.passwordInline], sans, không monospace; Epic 4 truyền
///   `passwordDisplay`), mỗi ký tự tô theo [passwordCharKind] với màu đã
///   resolve sáng/tối; chèn [secretTextBreak] giữa các ký tự để xuống dòng
///   theo ký tự, không bao giờ cắt hay "…".
///
/// Nhãn trợ năng là [semanticsLabel] nếu có, không thì chính [text] (không
/// chứa [secretTextBreak]).
class SecretText extends StatelessWidget {
  const SecretText(
    this.text, {
    super.key,
    this.style,
    this.maxLines,
    this.semanticsLabel,
  }) : password = false;

  const SecretText.password(
    this.text, {
    super.key,
    this.style = PakTextStyles.passwordInline,
    this.semanticsLabel,
  }) : password = true,
       maxLines = null;

  final String text;

  /// Kiểu chữ; với [SecretText.password] màu trong [style] bị thay bằng màu
  /// theo loại ký tự.
  final TextStyle? style;

  /// Số dòng tối đa (kèm "…"); `null` = không giới hạn. Luôn `null` với
  /// [SecretText.password].
  final int? maxLines;

  /// Nhãn trợ năng thay cho [text] (vd mật khẩu đang ẩn).
  final String? semanticsLabel;

  /// `true` = biến thể password-inline tô màu.
  final bool password;

  @override
  Widget build(BuildContext context) {
    final Widget child;
    if (password) {
      child = Text.rich(
        TextSpan(style: style, children: _passwordSpans(context)),
        semanticsLabel: semanticsLabel ?? text,
        softWrap: true,
        overflow: TextOverflow.clip,
      );
    } else {
      child = Text(
        text,
        style: style,
        maxLines: maxLines,
        softWrap: true,
        overflow: maxLines == null ? TextOverflow.clip : TextOverflow.ellipsis,
        semanticsLabel: semanticsLabel,
      );
    }
    return SelectionContainer.disabled(child: child);
  }

  /// Gộp các ký tự liền nhau cùng loại vào một span cùng màu; mọi ký tự
  /// (theo grapheme, để không tách dấu kết hợp hay emoji ghép) cách nhau bởi
  /// [secretTextBreak]. Loại của grapheme là loại của rune đầu.
  List<InlineSpan> _passwordSpans(BuildContext context) {
    final colors = {
      for (final kind in PasswordCharKind.values)
        kind: CupertinoDynamicColor.resolve(passwordCharColor(kind), context),
    };
    final spans = <InlineSpan>[];
    final run = StringBuffer();
    PasswordCharKind? current;
    void flush() {
      if (current != null && run.isNotEmpty) {
        spans.add(
          TextSpan(
            text: run.toString(),
            style: TextStyle(color: colors[current]),
          ),
        );
      }
      run.clear();
    }

    var first = true;
    for (final grapheme in text.characters) {
      final kind = passwordCharKind(String.fromCharCode(grapheme.runes.first));
      if (kind != current) {
        flush();
        current = kind;
      }
      if (!first) {
        run.write(secretTextBreak);
      }
      run.write(grapheme);
      first = false;
    }
    flush();
    return spans;
  }
}
