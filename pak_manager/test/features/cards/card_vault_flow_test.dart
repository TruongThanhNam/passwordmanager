// Luồng card qua UI thật, `AccountService` thật và vault trên đĩa (retro Epic
// 3, B1): test khác chỉ chạy từng nửa với dịch vụ hoặc UI giả. KDF giả; cần
// libsodium thật như `test/services/account_service_*_test.dart`.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pak_manager/core/io/atomic_file_writer.dart';
import 'package:pak_manager/features/auth/login_screen.dart';
import 'package:pak_manager/features/cards/card_form_sheet.dart';
import 'package:pak_manager/features/cards/card_tile.dart';
import 'package:pak_manager/features/cards/cards_screen.dart';
import 'package:pak_manager/features/shared/pak_buttons.dart';
import 'package:pak_manager/features/shared/session_gate.dart';

import '../../support/account_fakes.dart';
import '../../support/account_harness.dart';
import '../../support/port_fakes.dart';

const _s6 = 'Tiếp tục bản nháp?';

/// I/O thật xen kẽ việc trong FakeAsync: chờ async thật rồi pump, tới khi
/// [done].
Future<void> _until(WidgetTester tester, bool Function() done) async {
  for (var i = 0; i < 250 && !done(); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(done(), isTrue);
  await tester.pumpAndSettle();
}

bool _shown(Finder finder) => finder.evaluate().isNotEmpty;

Future<void> _login(WidgetTester tester) async {
  await tester.enterText(
    find.byKey(const ValueKey('login.field')),
    validPassword,
  );
  await tester.pump();
  await tester.tap(find.byType(PakPrimaryButton));
  await _until(tester, () => !_shown(find.byType(LoginScreen)));
}

Future<void> _lock(WidgetTester tester) async {
  final gate = tester.state<SessionGateState>(find.byType(SessionGate));
  unawaited(gate.controller.lock());
  await _until(
    tester,
    () =>
        gate.controller.session == null &&
        _shown(find.byKey(const ValueKey('login.field'))),
  );
  expect(find.byType(CardFormSheet), findsNothing);
}

Future<void> _type(WidgetTester tester, String field, String text) async {
  await tester.enterText(
    find.descendant(
      of: find.byKey(ValueKey('card.field.$field')),
      matching: find.byType(EditableText),
    ),
    text,
  );
  await tester.pump();
}

Future<void> _save(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('card.form.save')));
  await _until(tester, () => !_shown(find.byType(CardFormSheet)));
}

Future<void> _openNew(WidgetTester tester) async {
  await tester.tap(find.byType(NewCardButton));
  await tester.pumpAndSettle();
}

void main() {
  setUpAccountService();

  testWidgets('fr21_fr26_ad07_card_and_draft_survive_lock_on_real_vault', (
    tester,
  ) async {
    usePhoneView(tester);
    final sync = RecordingFileSync();
    await pumpGateApp(
      tester,
      service: service(writer: AtomicFileWriter(sync), fileSync: sync),
    );
    await openCreateScreen(tester);
    for (final field in ['main', 'confirm']) {
      await tester.enterText(
        find.byKey(ValueKey('create.field.$field')),
        validPassword,
      );
    }
    await tester.pump();
    await tester.tap(find.byType(PakPrimaryButton));
    await _until(tester, () => _shown(find.byType(NewCardButton)));

    // Gõ dở card mới rồi khóa trước hạn debounce.
    await _openNew(tester);
    await _type(tester, 'title', 'Diễn đàn');
    await _type(tester, 'username', 'carol');
    await _type(tester, 'password', 'Fake-Pass-9');
    await _lock(tester);
    expect(vaultNames(), ['cards', 'draft', 'header', 'recent']);
    final onDisk = latin1.decode(File(paths.draftFile).readAsBytesSync());
    expect(onDisk, isNot(contains('carol')));

    // "Tiếp tục" rồi Lưu: đúng một card, bản nháp biến mất.
    await _login(tester);
    expect(find.text(_s6), findsOneWidget);
    expect(find.byType(CardTile), findsNothing);
    await tester.tap(find.text('Tiếp tục'));
    await tester.pumpAndSettle();
    await _save(tester);
    expect(find.text('Diễn đàn'), findsOneWidget);
    expect(vaultNames(), ['cards', 'header', 'recent']);

    // Sửa dở, khóa, khôi phục, lưu: vẫn một card, nội dung mới.
    await tester.tap(find.byKey(const ValueKey('card.more')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sửa'));
    await tester.pumpAndSettle();
    await _type(tester, 'title', 'Diễn đàn 2');
    await _lock(tester);
    await _login(tester);
    await tester.tap(find.text('Tiếp tục'));
    await tester.pumpAndSettle();
    expect(find.text('Sửa card'), findsOneWidget);
    await _save(tester);

    await _lock(tester);
    await _login(tester);
    expect(find.text(_s6), findsNothing);
    final card = tester.widget<CardTile>(find.byType(CardTile)).card;
    expect(card.title, 'Diễn đàn 2');
    expect(card.password, 'Fake-Pass-9');
    await _lock(tester);
  });
}
