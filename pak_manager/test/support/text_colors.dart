import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// Màu ARGB mà dòng chữ [text] thật sự được vẽ (đọc từ `RenderParagraph`,
/// sau khi trộn style kế thừa). `CupertinoDynamicColor` chưa `resolve` cho
/// ra biến thể sáng, nên so với `darkColor` ở `Brightness.dark` bắt được lỗi
/// quên resolve.
int? renderedTextColor(WidgetTester tester, String text) => tester
    .renderObject<RenderParagraph>(
      find.descendant(of: find.text(text), matching: find.byType(RichText)),
    )
    .text
    .style
    ?.color
    ?.toARGB32();
