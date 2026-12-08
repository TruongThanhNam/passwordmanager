import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pak_manager/features/shared/secret_text.dart';
import 'package:pak_manager/features/shared/theme/pak_colors.dart';
import 'package:pak_manager/features/shared/theme/pak_text_styles.dart';

/// Host tối giản; [brightness] chọn sáng/tối, [width] giới hạn bề rộng.
Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  Brightness brightness = Brightness.light,
  double width = 300,
}) => tester.pumpWidget(
  CupertinoApp(
    theme: CupertinoThemeData(brightness: brightness),
    home: CupertinoPageScaffold(
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(width: width, child: child),
      ),
    ),
  ),
);

Finder get _rich => find.descendant(
  of: find.byType(SecretText),
  matching: find.byType(RichText),
);

/// Từng ký tự hiển thị (bỏ U+200B) kèm màu của span chứa nó.
List<(String, int?)> _coloredChars(WidgetTester tester) {
  final out = <(String, int?)>[];
  tester.widget<RichText>(_rich).text.visitChildren((span) {
    if (span is TextSpan && span.text != null) {
      for (final rune in span.text!.runes) {
        final char = String.fromCharCode(rune);
        if (char != secretTextBreak) {
          out.add((char, span.style?.color?.toARGB32()));
        }
      }
    }
    return true;
  });
  return out;
}

void main() {
  test('fr33_ux_dr25_password_char_kind_classifies_runes', () {
    for (final letter in ['a', 'Z', 'á', 'đ', 'Ư', 'ñ', 'ж', '中']) {
      expect(passwordCharKind(letter), PasswordCharKind.letter, reason: letter);
    }
    for (final digit in ['0', '5', '9']) {
      expect(passwordCharKind(digit), PasswordCharKind.digit, reason: digit);
    }
    for (final symbol in [
      ' ',
      '!',
      '-',
      '#',
      '\t',
      '😀',
      '\u0301', // dấu sắc kết hợp
      '٣', // chữ số Ả Rập-Ấn: không phải 0-9 ASCII, không phải chữ cái
    ]) {
      expect(passwordCharKind(symbol), PasswordCharKind.symbol, reason: symbol);
    }
  });

  for (final (brightness, pick) in [
    (Brightness.light, (CupertinoDynamicColor c) => c.color),
    (Brightness.dark, (CupertinoDynamicColor c) => c.darkColor),
  ]) {
    testWidgets(
      'fr33_ux_dr25_password_colors_each_char_by_kind_${brightness.name}',
      (tester) async {
        await _pump(
          tester,
          const SecretText.password('Pá 9!😀'),
          brightness: brightness,
        );

        final letter = pick(PakColors.pwLetter).toARGB32();
        final digit = pick(PakColors.pwDigit).toARGB32();
        final symbol = pick(PakColors.pwSymbol).toARGB32();
        expect(_coloredChars(tester), [
          ('P', letter),
          ('á', letter),
          (' ', symbol),
          ('9', digit),
          ('!', symbol),
          ('😀', symbol),
        ]);
        // Font sans của password-inline, không monospace.
        final root = tester.widget<RichText>(_rich).text as TextSpan;
        final style = (root.children!.single as TextSpan).style!;
        expect(style.fontFamily, PakTextStyles.passwordInline.fontFamily);
        expect(style.fontSize, PakTextStyles.passwordInline.fontSize);
        expect(style.fontFamily, isNot(contains('mono')));
      },
    );
  }

  testWidgets('fr33_ux_dr25_password_breaks_between_graphemes_not_inside', (
    tester,
  ) async {
    // `á` tổ hợp (a + dấu sắc kết hợp), emoji ghép ZWJ, cờ: mỗi cụm là một
    // ký tự, không chèn U+200B vào giữa cụm, cả cụm một màu theo rune đầu.
    const decomposed = 'á';
    const family = '👨‍👩‍👧';
    const flag = '🇻🇳';
    await _pump(
      tester,
      const SecretText.password('$decomposed${family}1$flag'),
    );

    final plain = tester.widget<RichText>(_rich).text.toPlainText();
    expect(plain.split(secretTextBreak), [decomposed, family, '1', flag]);
    final letter = PakColors.pwLetter.color.toARGB32();
    final digit = PakColors.pwDigit.color.toARGB32();
    final symbol = PakColors.pwSymbol.color.toARGB32();
    expect(_coloredChars(tester), [
      ('a', letter),
      ('́', letter),
      ('👨', symbol),
      ('‍', symbol),
      ('👩', symbol),
      ('‍', symbol),
      ('👧', symbol),
      ('1', digit),
      ('🇻', symbol),
      ('🇳', symbol),
    ]);
  });

  testWidgets('ux_dr25_password_accepts_display_style', (tester) async {
    await _pump(
      tester,
      const SecretText.password('ab1', style: PakTextStyles.passwordDisplay),
    );
    final root = tester.widget<RichText>(_rich).text as TextSpan;
    expect(
      (root.children!.single as TextSpan).style!.fontSize,
      PakTextStyles.passwordDisplay.fontSize,
    );
  });

  testWidgets('ux_dr25_password_wraps_per_char_without_ellipsis', (
    tester,
  ) async {
    // Font thử của flutter_test: mỗi ký tự rộng đúng fontSize (17), nên bề
    // rộng 120 chứa 7 ký tự mỗi dòng.
    const password =
        'Fake-Pass-2-Fake-Pass-2-Fake-Pass-2-Fake-Pass-2-'
        'Fake-Pass-2-Fake-Pass-2-Fake-Pass-2-Fake-Pass-2';
    await _pump(tester, const SecretText.password(password), width: 120);

    final rich = tester.widget<RichText>(_rich);
    expect(rich.maxLines, isNull);
    expect(rich.overflow, isNot(TextOverflow.ellipsis));
    expect(rich.softWrap, isTrue);
    final paragraph = tester.renderObject<RenderParagraph>(_rich);
    expect(paragraph.didExceedMaxLines, isFalse);
    final lineHeight =
        PakTextStyles.passwordInline.fontSize! *
        PakTextStyles.passwordInline.height!;
    final lines = (paragraph.size.height / lineHeight).round();
    expect(lines, (password.length / 7).ceil());
    // Dòng đầu là 7 ký tự "Fake-Pa": không ngắt ở dấu "-".
    final text = paragraph.text.toPlainText();
    final endOfFirst = paragraph.getPositionForOffset(
      Offset(paragraph.size.width, lineHeight / 2),
    );
    expect(
      text.substring(0, endOfFirst.offset).replaceAll(secretTextBreak, ''),
      'Fake-Pa',
    );
  });

  testWidgets('ad14_secret_text_semantics_label_has_no_zero_width_space', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pump(
      tester,
      const Column(
        children: [
          SecretText.password('Fake-Pass-2'),
          SecretText('••••••••', semanticsLabel: 'Mật khẩu đang ẩn'),
          SecretText('ghi chú giả'),
        ],
      ),
    );

    expect(find.bySemanticsLabel('Fake-Pass-2'), findsOneWidget);
    expect(find.bySemanticsLabel('Mật khẩu đang ẩn'), findsOneWidget);
    expect(find.bySemanticsLabel('ghi chú giả'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(secretTextBreak)), findsNothing);
    expect(find.bySemanticsLabel(RegExp('•')), findsNothing);
    handle.dispose();
  });

  testWidgets('ad14_fr17_secret_text_max_lines_ellipsis_only_when_given', (
    tester,
  ) async {
    await _pump(
      tester,
      const Column(
        children: [
          SecretText('a\nb\nc\nd\ne', maxLines: 3, key: ValueKey('cut')),
          SecretText('a\nb\nc\nd\ne', key: ValueKey('full')),
        ],
      ),
    );
    Text text(String key) => tester.widget<Text>(
      find.descendant(
        of: find.byKey(ValueKey(key)),
        matching: find.byType(Text),
      ),
    );
    expect(text('cut').maxLines, 3);
    expect(text('cut').overflow, TextOverflow.ellipsis);
    expect(text('full').maxLines, isNull);
    expect(text('full').overflow, isNot(TextOverflow.ellipsis));
  });

  testWidgets('ad14_fr64_secret_text_long_press_opens_no_menu', (tester) async {
    // Canh hồi quy: SecretText không tự dựng EditableText/SelectableRegion
    // (vd đổi sang SelectableText). Chữ thường không có vùng chọn tổ tiên vốn
    // không mở toolbar khi bấm giữ, nên phần bấm giữ chỉ bắt được hồi quy đó;
    // việc loại khỏi vùng chọn tổ tiên do test kế tiếp kiểm.
    await _pump(
      tester,
      const Column(
        children: [
          SecretText.password('FakePassword', key: ValueKey('pw')),
          SecretText('ghichugia ghichugia', key: ValueKey('note')),
        ],
      ),
    );

    for (final type in [EditableText, SelectableRegion]) {
      expect(
        find.descendant(
          of: find.byType(SecretText),
          matching: find.byType(type),
        ),
        findsNothing,
      );
    }
    for (final key in ['pw', 'note']) {
      await tester.longPress(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      expect(
        find.byType(CupertinoAdaptiveTextSelectionToolbar),
        findsNothing,
        reason: key,
      );
      expect(find.byType(CupertinoTextSelectionToolbar), findsNothing);
      expect(find.text('Copy'), findsNothing);
    }
  });

  testWidgets('ad14_fr64_secret_text_excluded_from_ancestor_selection', (
    tester,
  ) async {
    SelectedContent? selected;
    // Phần chữ thấy được của vùng chọn (bỏ khoảng trắng nối giữa các khối).
    String visible() =>
        (selected?.plainText ?? '').replaceAll(RegExp(r'\s'), '');
    final region = GlobalKey<SelectableRegionState>();
    await tester.pumpWidget(
      CupertinoApp(
        home: CupertinoPageScaffold(
          // SelectableRegion tổ tiên: chữ thường (đối chứng) chọn được,
          // SecretText thì không.
          child: SelectableRegion(
            key: region,
            selectionControls: cupertinoTextSelectionHandleControls,
            onSelectionChanged: (content) => selected = content,
            contextMenuBuilder: (context, state) => const SizedBox.shrink(),
            child: const Padding(
              padding: EdgeInsets.only(top: 100),
              child: Column(
                children: [
                  SecretText.password('FakePassword', key: ValueKey('pw')),
                  SecretText('ghichugia ghichugia', key: ValueKey('note')),
                  Text('doichung doichung', key: ValueKey('control')),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    Future<void> mouseDrag(String key) async {
      final rect = tester.getRect(find.byKey(ValueKey(key)));
      final gesture = await tester.startGesture(
        rect.centerLeft + const Offset(1, 0),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump();
      await gesture.moveTo(rect.centerRight - const Offset(1, 0));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();
    }

    for (final key in ['pw', 'note']) {
      // Bấm giữ hoặc kéo ngang qua chữ: không chọn được gì của bí mật.
      await tester.longPress(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      expect(visible(), isEmpty, reason: key);
      await mouseDrag(key);
      expect(visible(), isEmpty, reason: key);
    }

    // Chọn tất cả: chỉ có chữ thường.
    region.currentState!.selectAll();
    await tester.pumpAndSettle();
    expect(visible(), 'doichungdoichung');

    // Đối chứng: kéo trên chữ thường thì chọn được.
    region.currentState!.clearSelection();
    await mouseDrag('control');
    expect(visible(), isNotEmpty);
  });
}
