// Fake tự viết cho test UI tài khoản (story 1.6): không gọi libsodium thật,
// nên chạy được cả trên máy thiếu build hook `sodium`. Chỉ dữ liệu giả.
// Fake port/timer/`SecureKey` dùng chung nằm ở `port_fakes.dart`.

import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pak_manager/core/model/card_draft.dart';
import 'package:pak_manager/core/model/settings.dart';
import 'package:pak_manager/core/model/vault_card.dart';
import 'package:pak_manager/core/policy/password_policy.dart';
import 'package:pak_manager/core/policy/strength_estimator.dart';
import 'package:pak_manager/features/shared/pak_app.dart';
import 'package:pak_manager/features/shared/pak_buttons.dart';
import 'package:pak_manager/features/shared/providers.dart';
import 'package:pak_manager/services/account_service.dart';
import 'package:pak_manager/services/clipboard_service.dart';
import 'package:pak_manager/services/generator_service.dart';
import 'package:pak_manager/services/session_controller.dart';
import 'package:pak_manager/services/settings_store.dart';
import 'package:pak_manager/services/vault_session.dart';
import 'package:sodium/sodium_sumo.dart';

import '../core/policy/policy_test_support.dart';
import 'port_fakes.dart';

/// Phiên giả có DEK giả; [cardStore] `null` = phiên không ghi được card.
VaultSession fakeSession([
  FakeSecureKey? dek,
  FakeCardStore? cardStore,
  List<VaultCard> cards = const [],
  CardDraft? draft,
]) => VaultSession(
  dek: dek ?? FakeSecureKey(),
  cards: cards,
  recent: const [],
  cardStore: cardStore,
  draft: draft,
);

/// `CardStorePort` giả: id UUIDv4 tất định, đồng hồ UTC đặt tay, ghi lại
/// từng lần `write`. Kết quả ghi lấy từ [result]; [hold] khác `null` thì
/// `write` treo tới khi test hoàn tất nó. [draftOnDisk] là nội dung `draft`
/// "trên đĩa"; [draftOk] và [draftHold] điều khiển lần ghi/xóa bản nháp.
final class FakeCardStore implements CardStorePort {
  FakeCardStore({this.now = 1762300800000});

  /// Giờ UTC epoch ms mà `nowUtcMs` trả.
  int now;

  /// Kết quả của lần `write` kế tiếp (và các lần sau).
  CardWriteResult result = const CardWriteSuccess();

  /// Khác `null` thì `write` chờ nó xong mới trả.
  Completer<void>? hold;

  /// Danh sách card của từng lần `write`, theo thứ tự.
  final List<List<VaultCard>> writes = [];

  /// Bản nháp "trên đĩa"; test đặt tay khi phiên mở ra đã có bản nháp.
  CardDraft? draftOnDisk;

  /// Kết quả của lần ghi/xóa bản nháp kế tiếp (và các lần sau).
  bool draftOk = true;

  /// Khác `null` thì ghi/xóa bản nháp chờ nó xong mới trả.
  Completer<void>? draftHold;

  /// Mọi lần chạm đĩa theo thứ tự: `cards`, `draft`, `draft:delete`.
  final List<String> log = [];

  int _ids = 0;

  @override
  String newId() {
    _ids++;
    return '00000000-0000-4000-8000-${_ids.toString().padLeft(12, '0')}';
  }

  @override
  int nowUtcMs() => now;

  @override
  Future<CardWriteResult> write(List<VaultCard> cards, SecureKey dek) async {
    writes.add(cards);
    log.add('cards');
    final gate = hold;
    if (gate != null) {
      await gate.future;
    }
    return result;
  }

  @override
  Future<bool> writeDraft(CardDraft draft, SecureKey dek) =>
      _changeDraft('draft', draft);

  @override
  Future<bool> deleteDraft() => _changeDraft('draft:delete', null);

  Future<bool> _changeDraft(String entry, CardDraft? next) async {
    log.add(entry);
    await draftHold?.future;
    if (draftOk) {
      draftOnDisk = next;
    }
    return draftOk;
  }
}

/// `AccountService` giả: `create`/`unlock`/`wipe` treo tới khi test gọi
/// [completeCreate]/[completeUnlock]/[completeWipe].
final class FakeAccountService implements AccountService {
  FakeAccountService({this.bootstrapResult = const BootstrapNoAccount()});

  final BootstrapResult bootstrapResult;

  /// Số lần thử còn lại; test đặt tay (ví dụ trước khi `completeUnlock`).
  @override
  int attemptsLeft = 10;

  /// Thời gian chờ còn lại mà `lockoutRemaining` trả; test đặt tay.
  Duration lockout = Duration.zero;

  /// Số lần gọi `lockoutRemaining`.
  int lockoutQueries = 0;

  /// Khác `null` thì `lockoutRemaining` treo tới khi test hoàn tất nó và trả
  /// giá trị của nó thay cho [lockout].
  Completer<Duration>? lockoutHold;

  @override
  Future<Duration> lockoutRemaining() async {
    lockoutQueries++;
    final hold = lockoutHold;
    if (hold != null) {
      return hold.future;
    }
    return lockout;
  }

  /// Mật khẩu của từng lần gọi `create`.
  final List<String> createCalls = [];

  final List<Completer<CreateResult>> _pending = [];

  @override
  Future<BootstrapResult> bootstrap() async => bootstrapResult;

  @override
  Future<CreateResult> create(String password) {
    createCalls.add(password);
    final completer = Completer<CreateResult>();
    _pending.add(completer);
    return completer.future;
  }

  /// Trả kết quả cho lần `create` cũ nhất còn treo.
  void completeCreate(CreateResult result) =>
      _pending.removeAt(0).complete(result);

  /// Mật khẩu của từng lần gọi `unlock`.
  final List<String> unlockCalls = [];

  final List<Completer<UnlockResult>> _pendingUnlock = [];

  @override
  Future<UnlockResult> unlock(String password) {
    unlockCalls.add(password);
    final completer = Completer<UnlockResult>();
    _pendingUnlock.add(completer);
    return completer.future;
  }

  /// Trả kết quả cho lần `unlock` cũ nhất còn treo.
  void completeUnlock(UnlockResult result) =>
      _pendingUnlock.removeAt(0).complete(result);

  /// Số lần gọi `wipe`.
  int wipeCalls = 0;

  final List<Completer<WipeResult>> _pendingWipe = [];

  @override
  Future<WipeResult> wipe() {
    wipeCalls++;
    final completer = Completer<WipeResult>();
    _pendingWipe.add(completer);
    return completer.future;
  }

  /// Trả kết quả cho lần `wipe` cũ nhất còn treo (mặc định xóa xong).
  void completeWipe([WipeResult result = const WipeDone()]) =>
      _pendingWipe.removeAt(0).complete(result);
}

/// Bộ ước lượng độ mạnh dùng chung (dựng từ điển một lần cho cả file test).
final sharedEstimator = StrengthEstimator();

/// Dựng app thật (`PakApp` → `SessionGate`) với provider giả. Mặc định: tiếng
/// Việt, sáng, chưa có tài khoản, luật với blocklist rỗng, không có
/// [ClipboardService] và [GeneratorService].
Future<void> pumpGateApp(
  WidgetTester tester, {
  BootstrapResult bootstrap = const BootstrapNoAccount(),
  AccountService? service,
  PasswordPolicy? policy,
  bool withPolicy = true,
  AppLanguage language = AppLanguage.vi,
  Appearance appearance = Appearance.light,
  SessionController Function()? controllerFactory,
  ClipboardService? clipboard,
  GeneratorService? generator,
}) async {
  final store = SettingsStore.inMemory(
    Settings.defaults.copyWith(language: language, appearance: appearance),
  );
  addTearDown(store.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        accountServiceProvider.overrideWithValue(service),
        passwordPolicyProvider.overrideWithValue(
          withPolicy ? (policy ?? PasswordPolicy(emptyFilter())) : null,
        ),
        strengthEstimatorProvider.overrideWithValue(sharedEstimator),
        bootstrapResultProvider.overrideWithValue(bootstrap),
        if (controllerFactory != null)
          sessionControllerFactoryProvider.overrideWithValue(controllerFactory),
        clipboardServiceProvider.overrideWithValue(clipboard),
        generatorServiceProvider.overrideWithValue(generator),
      ],
      child: PakApp(settings: store, androidSdkInt: 35),
    ),
  );
}

/// Bấm "Tạo tài khoản" ở S1 và chờ chuyển cảnh push xong.
Future<void> openCreateScreen(WidgetTester tester) async {
  await tester.tap(find.byType(PakPrimaryButton));
  await tester.pumpAndSettle();
}

/// Mật khẩu hợp lệ với blocklist rỗng (chỉ dữ liệu giả).
const validPassword = 'fake purple lantern 42 drift';

/// Từ S1: mở S2, tạo tài khoản với [session] (mặc định phiên giả) và chờ
/// khung 3 tab hiện.
Future<void> createAndEnterShell(
  WidgetTester tester,
  FakeAccountService service, [
  VaultSession? session,
]) async {
  await openCreateScreen(tester);
  await tester.enterText(
    find.byKey(const ValueKey('create.field.main')),
    validPassword,
  );
  await tester.enterText(
    find.byKey(const ValueKey('create.field.confirm')),
    validPassword,
  );
  await tester.pump();
  await tester.tap(find.byType(PakPrimaryButton));
  await tester.pump();
  service.completeCreate(CreateSuccess(session ?? fakeSession()));
  await tester.pumpAndSettle();
}

/// Màn điện thoại dọc 390×844 (shortestSide < 600): sheet là page-sheet.
void usePhoneView(WidgetTester tester) {
  tester.view
    ..physicalSize = const Size(1170, 2532)
    ..devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

/// Bấm tab có nhãn [label] trên tab bar (không phải tiêu đề nav trùng chữ).
Future<void> tapTab(WidgetTester tester, String label) async {
  await tester.tap(
    find.descendant(
      of: find.byType(CupertinoTabBar),
      matching: find.text(label),
    ),
  );
  await tester.pumpAndSettle();
}

/// Máy tính bảng 1024×1366 (shortestSide ≥ 600): sheet là form sheet.
void useTabletView(WidgetTester tester) {
  tester.view
    ..physicalSize = const Size(2048, 2732)
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
}
