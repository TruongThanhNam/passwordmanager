import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pak_manager/core/model/vault_card.dart';
import 'package:pak_manager/features/cards/card_tile.dart';
import 'package:pak_manager/features/shared/theme/pak_spacing.dart';
import 'package:pak_manager/features/shared/theme/pak_text_styles.dart';

import '../../support/account_fakes.dart';

// File riêng vì nạp font thật cho family `CupertinoSystemText` trong cả
// process test: font thử mặc định của flutter_test có mọi ký tự rộng bằng
// nhau ở mọi độ đậm, nên chữ đậm hệ thống không đổi số dòng và không kiểm
// được phép đo Ghi chú. Roboto 2.137 (Apache 2.0, `roboto_license.txt`) chép
// vào `test/fixtures/fonts/` từ artifact `material_fonts` của Flutter SDK:
// app đặt `uses-material-design: false` nên CI không tải artifact đó.

/// Bề rộng vùng chữ Ghi chú trên điện thoại 390: lề danh sách và đệm hàng.
const double _noteWidth =
    390 - 2 * PakSpacing.margin - 2 * PakSpacing.cellInset;

Future<ByteData> _font(String name) async =>
    ByteData.sublistView(await File('test/fixtures/fonts/$name').readAsBytes());

int _lines(String text, FontWeight weight) {
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: PakTextStyles.subhead.copyWith(fontWeight: weight),
    ),
    textDirection: TextDirection.ltr,
  )..layout(maxWidth: _noteWidth);
  final lines = painter.computeLineMetrics().length;
  painter.dispose();
  return lines;
}

void main() {
  setUpAll(() async {
    final loader = FontLoader('CupertinoSystemText')
      ..addFont(_font('roboto-regular.ttf'))
      ..addFont(_font('roboto-bold.ttf'));
    await loader.load();
  });

  testWidgets('fr17_ux_dr26_note_overflow_respects_bold_text', (tester) async {
    // Ghi chú dài nhất còn vừa 3 dòng chữ thường; tiền đề: chữ đậm gãy ≥ 4.
    var note = 'i';
    while (_lines('${note}i', FontWeight.w400) <= cardNoteMaxLines) {
      note = '${note}i';
    }
    expect(_lines(note, FontWeight.w400), cardNoteMaxLines);
    expect(_lines(note, FontWeight.bold), greaterThan(cardNoteMaxLines));

    usePhoneView(tester);
    final service = FakeAccountService();
    final card = VaultCard(
      id: 'cccccccc-0000-4000-8000-000000000001',
      title: 'Thẻ 1',
      username: 'user1@example.com',
      password: 'Fake-Pass-1',
      note: note,
      createdAt: 1000,
    );
    await pumpGateApp(tester, service: service);
    await createAndEnterShell(
      tester,
      service,
      fakeSession(null, FakeCardStore(), [card]),
    );
    final noteTap = find.byKey(const ValueKey('card.note'));
    expect(find.text(note), findsOneWidget);
    expect(noteTap, findsNothing);

    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(boldText: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpAndSettle();

    expect(noteTap, findsOneWidget);
    expect(tester.widget<Text>(find.text(note)).maxLines, cardNoteMaxLines);
    await tester.tap(noteTap);
    await tester.pump();
    expect(tester.widget<Text>(find.text(note)).maxLines, isNull);
  });
}
