---
title: 'Story 3.3: Copy tên đăng nhập và mật khẩu với clipboard tự xóa'
type: 'feature'
created: '2026-12-15'
status: 'done'
route: 'dispatch'
review_loop_iteration: 0
baseline_commit: '561ec562045ca5ca0bb75c79f6e5f617b57f31ac'
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-3-context.md'
---

<frozen-after-approval reason="human-owned intent — do not modify unless human renegotiates">

## Intent

**Problem:** Card ở S7 chưa có Copy, nên người dùng muốn đăng nhập app khác thì phải hiện mật khẩu rồi gõ lại (UJ-1). Chưa có `ClipboardService`, nhóm clipboard trong Pigeon hay toast host. Hook clipboard của `SessionController` và `WipeCoordinator` vẫn rỗng. Trong lúc hook clipboard chạy, HomeShell còn hiện với phiên đã khóa (mục hoãn từ story 1.8).

**Approach:** Thêm nhóm clipboard vào API Pigeon duy nhất. Dựng `ClipboardService` trong `lib/services/`, giữ nonce và hạn (tính bằng `ClockPort`) chứ không giữ bản rõ. Thêm nút Copy ở hàng Tên đăng nhập và hàng Mật khẩu, kèm toast "Đã copy" trên mọi route. Nối service vào `onResume`, trình tự khóa và wipe. Gate đổi sang cây đăng nhập ngay sau `VaultSession.lock()`.

## Boundaries & Constraints

**Always:**
- `ClipboardService.copy(value)` là lối duy nhất ghi clipboard. `tool/check_imports.dart` cấm token `Clipboard.setData` trong `lib/`, kèm test âm.
- Service chỉ giữ nonce (16 byte từ `RandomSource`, hex) và hạn = `monotonicMs` lúc copy + `clipboardMin` của cài đặt hiện tại, chụp tại lúc copy. Không giữ bản rõ, không giữ digest. Lý do không giữ digest: quyền sở hữu clipboard đã kiểm bằng nonce/`changeCount`, và AD-17 chỉ đặt mức trần cho những gì service được giữ.
- Native nhận `(value, nonce, expireMs)` và trả `clearIfOurs(nonce) → bool`. Kiểm và xóa nằm trong cùng một lời gọi native.
  - iOS: `localOnly` + `expirationDate`; nhớ `changeCount` sau khi ghi.
  - Android: nhãn `ClipDescription` = nonce; từ API 33 gắn `EXTRA_IS_SENSITIVE`; kiểm bằng `getPrimaryClipDescription()`; xóa bằng `clearPrimaryClip` (API ≥ 28) hoặc clip rỗng.
- Copy mới thay bản ghi cũ và hẹn lại timer. Timer chỉ chạy khi app ở tiền cảnh: vào nền thì hủy timer. Khi `resumed`, `SessionGate` chờ `clipboard.onResume()` rồi mới gọi `evaluate`; lỗi của bước clipboard bị nuốt.
- Khóa ở tiền cảnh và wipe gọi `clearIfOurs()` bất kể hạn. Khóa ở nền giữ bản ghi; lần resume sau sẽ xóa nếu đã quá hạn.
- Không có thông báo khi xóa clipboard. Copy lỗi (native ném) trả sealed result `CopyFailed`, không hiện toast.
- Toast host bọc navigator gốc của `HomeShell` (nằm trên mọi route, kể cả sheet) và bị gỡ khi khóa:
  - Hình dạng: pill `toastBg`/`toastInk`, `subheadEmphasis`, đệm 8×16.
  - Vị trí: đáy = mép trên tab bar + 16.
  - Hành vi: ~1,5 giây rồi mờ dần, `IgnorePointer`, toast mới thay toast cũ.
- Nút Copy: icon `doc_on_doc` cỡ 22, màu `accent`, vùng chạm 44. Ở hàng Mật khẩu, nút Copy nằm phải nút mắt. Nhãn trợ năng là key `copy`. Toast dùng key `toast.copied`. Hai key đã có trong EXPERIENCE.md; chỉ thêm vào ARB.

**Never:**
- Không làm picker Tự xóa clipboard (Epic 5), Copy/Recent của S14 (Epic 4), `invalidateSession` của wipe.
- Không đọc nội dung clipboard trong `lib/`. Không thêm package. Không log giá trị copy.
- Không đổi thứ tự khóa của AD-9 (clipboard → epoch++).

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Copy mật khẩu đang ẩn | bấm Copy hàng Mật khẩu | port nhận mật khẩu gốc; toast "Đã copy"; mật khẩu vẫn ẩn | native ném → `CopyFailed`, không toast |
| Tới hạn ở tiền cảnh | copy, chờ `clipboardMin` | timer gọi `clearIfOurs(nonce)`; bản ghi bị bỏ | N/A |
| Người dùng copy thứ khác | native trả `false` | clipboard giữ nguyên; bản ghi bị bỏ | N/A |
| Resume sau hạn | copy, vào nền, clock vượt hạn, resume | xóa trước, rồi mới `evaluate` | lỗi clock/native bị nuốt, `evaluate` vẫn chạy |
| Resume trong hạn | clock chưa tới hạn | không xóa; timer hẹn phần còn lại | N/A |
| Khóa tiền cảnh / nền | Khóa Vault / hết phiên khi ở nền | tiền cảnh: `clearIfOurs`; nền: không gọi | N/A |
| Wipe | `WipeCoordinator.run` | bước `clearClipboard` gọi `clearIfOurs` | N/A |
| Hai toast liên tiếp | Copy hai lần trong 1 s | một toast, hẹn giờ tính lại | N/A |
| Hook clipboard chậm | lock, hook chưa xong, pump một frame | không còn `HomeShell`/`SecretText`; cây đăng nhập đã hiện | N/A |

**Quyết định của người dùng (2026-12-15):** giữ một spec dù vượt ngưỡng token (Copy + clipboard native + toast + sửa gate gỡ cây phiên sớm trong cùng PR).

</frozen-after-approval>

## Code Map

Mọi đường dẫn dưới `pak_manager/`.

- `pigeons/platform_api.dart` -- `@HostApi PlatformApi`, đồng bộ: thêm `clipboardCopy(String value, String nonce, int expireMs)` và `bool clipboardClearIfOurs(String nonce)`. Sửa header (đang ghi "AD-14", "Clipboard thêm ở Epic 3") thành AD-11. Chạy lại generator.
- `android/.../pakmanager/PlatformApiImpl.kt` -- `appContext` sẵn có; `ClipboardManager` qua `getSystemService`. minSdk 24, targetSdk 36.
- `ios/Runner/PlatformApiImpl.swift` -- target iOS 15; `UIPasteboard.general.setItems(_:options:)`. Lưu `lastNonce`/`lastChangeCount` trong RAM native. Giữ nguyên ràng buộc "không dùng required-reason API".
- `lib/core/ports/` -- thêm `clipboard_port.dart` (`abstract interface class ClipboardPort`). `lib/platform/pigeon_ports.dart` `PigeonPlatformPorts` implement thêm port này.
- `lib/services/session_controller.dart` -- trong `finally` của `_runLock` (L297-314): gọi `_notify()` ngay sau `session.lock()`, trước hook clipboard. Không đổi điều kiện tăng epoch ở L310.
- `lib/features/shared/session_gate.dart` -- `didChangeAppLifecycleState` L140-153: `hidden|paused` → `clipboard?.enteredBackground()`; `resumed` → `await onResume()` rồi `evaluate`. Nhánh `_lastInSession` ở L183 đã đổi key navigator: chỉ cần test.
- `lib/services/wipe_coordinator.dart` -- tham số `_clearClipboard` (L99) đã có; chỉ cần nối trong `main.dart`.
- `lib/main.dart` -- `_wireAccount` (L185-205) có `sodium`: dựng `ClipboardService(port, clock, SodiumRandomSource, limits: () => settings.current)` tại đây, trả trong `_AccountWiring`. Nối service vào `WipeCoordinator`, vào `SessionController(clearClipboardIfOurs:)` (L106) và vào override `clipboardServiceProvider`.
- `lib/features/shared/providers.dart` -- `clipboardServiceProvider` gốc, mặc định `null` như `accountServiceProvider`.
- `lib/features/shared/home_shell.dart` -- `_HomeShellState.build` L40: bọc `Navigator` trong toast host. Độ cao tab bar: `pakTabBarHeight`.
- `lib/features/shared/theme/` -- token `PakColors.toastBg`/`toastInk`, `PakTextStyles.subheadEmphasis` và `PakRadius.full` đã có.
- `lib/features/cards/card_tile.dart` -- `_FieldRow` (L181) nhận một `trailing`. Hàng Tên đăng nhập (L136) thêm Copy; hàng Mật khẩu (L141) thêm `Row[_RevealButton, _CopyButton]`. Mẫu nút: `_RevealButton`. Sửa doc L56.
- `test/support/port_fakes.dart` -- `FakeClock`, `FakeTimers` dùng lại; thêm `FakeClipboardPort` (ghi lại các lời gọi, đặt được kết quả `clearIfOurs`, ném lỗi được).
- `test/services/session_controller_test.dart`, `test/features/shared/session_gate_test.dart` (helper `pumpGateApp(controllerFactory:)` ở `test/support/account_fakes.dart` L169) -- chỗ thêm test khóa với hook chậm.
- `integration_test/platform_api_test.dart` -- CI chạy trên emulator API 34 và simulator iOS. Không đọc clipboard trên iOS, vì sẽ bật hộp thoại xin dán.

## Tasks & Acceptance

**Execution:**
- [x] `pigeons/platform_api.dart` + 3 file sinh -- thêm hai method; chạy `dart run pigeon --input pigeons/platform_api.dart` -- AD-11.
- [x] `PlatformApiImpl.kt`, `PlatformApiImpl.swift` -- cài copy/clearIfOurs theo Boundaries; lỗi hệ thống ném `FlutterError`/`PigeonError` -- AD-17.
- [x] `lib/core/ports/clipboard_port.dart`, `lib/platform/pigeon_ports.dart` -- port và adapter; test adapter trong `test/platform/pigeon_ports_test.dart`.
- [x] `lib/services/clipboard_service.dart` -- gồm `copy` → `Copied`/`CopyFailed`, `clearIfOurs`, `onResume`, `enteredBackground`, `dispose`. Bản ghi `{nonce, deadline}`. Timer qua `TimerFactory`, mọi hạn tính bằng `ClockPort`.
- [x] `lib/services/session_controller.dart` -- `_notify()` sau `session.lock()`; sửa doc trình tự.
- [x] `lib/main.dart`, `providers.dart`, `session_gate.dart` -- nối service như Code Map.
- [x] `lib/features/shared/toast_host.dart` (mới), `home_shell.dart` -- toast host + `ToastController`. Controller qua provider phạm vi phiên `toastProvider` (override trong `HomeShell` hoặc `SessionGate`, theo mẫu `modalPresenterProvider`). Bọc `Semantics(liveRegion: true)`.
- [x] `lib/features/cards/card_tile.dart`, `cards_screen.dart` -- nút Copy gọi `clipboardServiceProvider`; `Copied` thì gọi `toast.show(l10n.toastCopied)`.
- [x] `lib/l10n/app_vi.arb`, `app_en.arb` -- thêm `copy`, `toastCopied`; chạy `flutter gen-l10n`.
- [x] `tool/check_imports.dart` + test công cụ -- cấm `Clipboard.setData` trong `lib/`. Test âm tên `ad17_…`.
- [x] Test -- mỗi dòng của ma trận I/O:
  - `test/services/clipboard_service_test.dart`: FakeClock/FakeTimers/FakeClipboardPort.
  - Card + toast: widget test, gồm toast hiện trên sheet đang mở, toast biến mất sau khóa, `Brightness.dark` cho toast.
  - Gate: khóa với hook chậm (`HomeShell` findsNothing sau một frame), thứ tự `onResume` trước `evaluate`.
  - Wipe: hook được gọi ở bước `clearClipboard`.
- [x] `integration_test/platform_api_test.dart` -- `ad11_ad17_clipboard_copy_then_clear_if_ours`: nonce sai → `false`, nonce đúng → `true`, gọi lần hai → `false`.
- [x] `_bmad-output/implementation-artifacts/deferred-work.md` -- đóng phần UI của mục từ story 1.8 bằng SHA commit. Đóng DW-3.1-7 (context đã biên dịch lại).
- [x] `_bmad-output/implementation-artifacts/sprint-status.yaml` -- action item `epic-2-retro-item-21` → done (phần clipboard).

**Acceptance Criteria:**
- Given rà soát `lib/`, when chạy `dart run tool/check_imports.dart`, then không có `Clipboard.setData`, và `ClipboardService` không có field nào chứa giá trị đã copy.
- Given copy trên iOS/Android, when chạy integration test, then native ghi theo AD-17, và `clearIfOurs` chỉ xóa khi nonce còn là của app.
- Given toast đang hiện trên S9, when bấm vào vùng toast, then thao tác rơi xuống ô bên dưới (không chặn).

### Review Findings

Vòng 2 (2026-12-16), diff `main...HEAD` (c29d0ea, 842c93b), bỏ file sinh và `_bmad-output`. B = blind-hunter, E = edge-case-hunter, V = verification-gap, A = acceptance-auditor.

- [x] [Review][Patch] Integration test iOS không kiểm pasteboard thật sự được ghi rồi được xóa: bỏ `pasteboard.items = []` khỏi `clipboardClearIfOurs` (hoặc bỏ `setItems` khỏi `clipboardCopy`) thì `ad11_ad17_clipboard_copy_then_clear_if_ours` vẫn xanh, vì cả ba lần gọi chỉ kiểm giá trị trả về và `lastNonce` đã về nil. Thêm `expect(await Clipboard.hasStrings(), isTrue)` sau copy và `isFalse` sau lần xóa thành công; `hasStrings` không đọc nội dung nên không bật hộp thoại xin dán (V, medium) [pak_manager/integration_test/platform_api_test.dart:86]
- [x] [Review][Patch] Tên test mang sai id yêu cầu: `fr12_ad09_foreground_lock_clears_clipboard_if_ours` và `fr12_ad09_background_lock_keeps_clipboard_entry` kiểm việc xóa clipboard lúc khóa (FR-65, không phải FR-12 xóa dữ liệu); `fr14_ad09_background_during_pending_clipboard_resume_keeps_autolock` kiểm autolock nền (FR-15, không phải FR-14 giới hạn tuyệt đối). Đổi thành `fr65_…`, `fr65_…`, `fr15_…` (A, low) [pak_manager/test/features/shared/session_gate_test.dart:922]
- [x] [Review][Patch] Doc comment trên `didChangeAppLifecycleState` có một dòng ~120 ký tự chưa ngắt như phần còn lại của đoạn (B, low) [pak_manager/lib/features/shared/session_gate.dart:151]
- [x] [Review][Defer] Android split-screen/freeform: copy ở PAK rồi chạm sang pane kia thì PAK `inactive`, timer clipboard bị hủy tới khi PAK có lại focus, có thể không bao giờ; mật khẩu nằm trên clipboard vô thời hạn trong lúc PAK vẫn hiện trên màn hình. Rủi ro chấp nhận của AD-17 chỉ phủ "người dùng không quay lại app" (B, medium) [pak_manager/lib/features/shared/session_gate.dart:168] — deferred: giới hạn nền tảng Android 10+ (không đọc được `getPrimaryClipDescription()` khi mất focus), không sửa được mà không phá quy tắc "chỉ xóa khi còn của app"; cần ghi vào rủi ro chấp nhận của AD-17 trong spine (`DW-3.3-3`)
- [x] [Review][Defer] Spine lệch code: AD-17 còn ghi service "chỉ giữ digest có khóa (AD-22)" và "Từ API 33 gắn `EXTRA_IS_SENSITIVE`"; dòng ~331 còn liệt kê `ClipboardService` trong các service giữ digest. Code không giữ digest (theo Boundaries của spec này) và gắn cờ sensitive ở mọi API (triage vòng 1 #14). Story sau sửa `lib/services/` đọc AD-17 theo AGENTS.md sẽ thấy mâu thuẫn (B, low) [ARCHITECTURE-SPINE.md:246] — deferred: sửa tài liệu kiến trúc thuộc architect (`DW-3.3-4`)

**Rejected (vòng 2):**
- A1 Khóa tiền cảnh lúc `inactive` dồn lời gọi native sang `onResume`, cả trên iOS — low: cần khóa (giới hạn phiên) đúng lúc `inactive` rồi app không bao giờ resume; iOS vẫn xóa ở hạn gốc nhờ `expirationDate`; sửa phải thêm nhánh theo nền tảng trong service.
- A2 Code lệch khối frozen (hủy timer lúc `inactive`, `_backgroundAt ??=`, toast trên bàn phím, cờ sensitive mọi API) mà Spec Change Log trống — cách sửa là sửa spec; các thay đổi đã ghi ở triage vòng 1 (#1, #2, #14, #15).
- A3, E1 Khóa chen vào lúc copy đang ghi, native copy rồi ném lỗi → bản ghi cũ mất, mật khẩu cũ ở lại — low: cần native copy ném (hiếm) và khóa trong cùng vài ms; sửa phải thêm nhánh khôi phục.
- A4 AC2 chỉ kiểm nửa quyền sở hữu, chưa kiểm `localOnly`/`expirationDate`/sensitive — đã có `DW-3.3-1`.
- A5 AC1 vế "không field nào chứa giá trị" không có kiểm tự động — low: đúng khi đọc code (`_Entry{nonce, deadline}`); kiểm tự động cần reflection, test cũ đã bị xóa vì không kiểm gì (vòng 1 #13).
- E2, B2 Android mất focus giữa lúc Dart kiểm và lúc native chạy → native trả `false`, bản ghi bị bỏ — low: cửa sổ vài ms; sửa cần kết quả ba trạng thái trong Pigeon (thêm API).
- E3, B1 `onResume` treo chặn `evaluate` — false: `clipboardClearIfOurs` chạy đồng bộ trên main thread (`PlatformApiImpl.kt:75`, `PlatformApiImpl.swift:106`); treo ở đó thì lời gọi `clock.monotonicMs` của `evaluate` cũng treo, như trước thay đổi.
- E4, B4 Lần báo thứ hai sau hook dựng lại cây đăng nhập, mất chữ đang gõ — low: cửa sổ là một lời gọi native đồng bộ; Design Notes đã chấp nhận (vòng 1 #9).
- E5, B5 Toast cùng chữ copy lần hai không được đọc lại — low: cần hai lần copy trong ~1,75 s với trình đọc màn hình; phần "iOS không đọc live region" là false: doc Flutter ghi live region tạo thông báo trên cả Android và iOS.
- B6 Hai nút Copy cùng nhãn trợ năng; `Semantics.onTap` không có test — nhãn `copy` do spec quy định (sửa là sửa spec); `onTap` nối thẳng `onPressed` (`card_tile.dart:310`), low.
- B7 `check_imports` không cấm `Clipboard.getData` — low, như vòng 1 #11.
- B9 `_backgroundAt ??=` thiếu unit test riêng, `autolockMin` đổi giữa hai lần vào nền bị bỏ qua — vế `autolockMin` false: muốn đổi cài đặt phải `resumed`, và `evaluate` khi đó xóa mốc; hành vi đã được test gate phủ.
- B10 Android 13+ có hai xác nhận copy (overlay hệ thống + toast) — toast do spec quy định; sửa là sửa spec.
- B11 `ClipboardService.dispose()` không được gọi trong `lib/`; `TimerFactory` mượn từ `session_controller.dart` — không có tác hại cụ thể.
- B12 Integration test để lại chuỗi trên clipboard simulator — không có tác hại.

## Implementation Notes

- `ClipboardService.copy` đặt bản ghi mới trước lời gọi native, để `clearIfOurs` chen vào lúc đang ghi vẫn xóa đúng lần copy đó. Khóa hoặc wipe chen vào lúc đang chờ đồng hồ (`_clearGen` đổi) thì không ghi. Native lỗi thì giữ bản ghi cũ. Đồng hồ lỗi lúc thức dậy hoặc lúc resume thì xóa (fail closed).
- `_runLock` chỉ gọi `_notify()` sớm khi controller còn giữ phiên đang khóa; nếu `enter` đã chen vào thì báo thêm sẽ dựng lại cây của phiên mới.
- `SessionGate` có `_backgroundGen`: một `resumed` cũ còn chờ `onResume` không gọi `evaluate(resumed: true)` sau khi app đã vào nền lần nữa. `ToastController` dựng mỗi epoch cùng `ModalPresenter`, override `toastProvider` trong scope phiên.
- `runPakApp` nhận thêm `ClipboardPort clipboard`. `expireMs` = thời gian sống tính từ lúc ghi; Android bỏ qua.
- Test cũ cập nhật cho lời báo sớm (`fr49_ad09_lock_runs_steps_in_order`, `fr15_…keeps_session_limit`) và cho vị trí nút mắt nằm ngay trái Copy. Bỏ lời `_notify()` sớm thì `ad09_slow_clipboard_hook_removes_home_shell_in_one_frame` hỏng.
- Không biên dịch được Kotlin cục bộ (máy không có Android SDK); Swift và integration test chỉ kiểm trên CI.
- `deferred-work.md` ghi `SHA TODO-3.3` ở hai mục vừa đóng; thay bằng SHA thật khi commit.
- Không chạy `dart format` trên `test/fixtures/check_imports` hay file sinh.

## Spec Change Log

## Review Triage Log

Vòng 1 (2026-12-16), diff `561ec56..` worktree. B = blind-hunter, E = edge-case-hunter, V = verification-gap.

| # | Nguồn | Phát hiện | Verdict | Bằng chứng | Route |
|---|-------|-----------|---------|------------|-------|
| 1 | E1, E2, B1 | Android 10+ mất focus (`inactive`: split-screen, thanh thông báo) thì `getPrimaryClipDescription()` trả null, native trả `false`, `_clear` đã bỏ bản ghi → mật khẩu ở lại clipboard; cùng gốc: timer thức dậy rồi vào nền trong lúc chờ clock | high | Android Q+ chặn truy cập clipboard khi không có focus; Flutter báo mất focus là `inactive`, service chỉ hủy timer khi `hidden`/`paused`; luồng UJ-1 ở split-screen chạm đúng chỗ này | patch |
| 2 | V1, B2 | `_backgroundGen` của gate bỏ `evaluate` cũ, `_markBackground` lần sau ghi đè mốc nền → hạn autolock đã qua bị lùi; không có test | medium | Trước thay đổi `evaluate` chạy ngay khi resume; nay chờ `onResume`, nên vào nền lần nữa trong lúc chờ làm mất mốc t0 | patch |
| 3 | V2, B8 | `changeCount` iOS và nhãn Android khác nonce không được kiểm native | medium | Integration test chỉ có nonce sai/đúng; bỏ guard `changeCount` vẫn xanh | patch |
| 4 | V3, B8 | Cờ sensitive, `localOnly`, `expirationDate` không được kiểm | medium (chưa kiểm chứng) | Cần method Pigeon chỉ cho test hoặc máy thật | defer (`DW-3.3-1`) |
| 5 | V4 | Test nối `main.dart` kiểm `expireMs` bằng giá trị mặc định | low | Bỏ `limits:` thì service dùng `Settings.defaults`, test vẫn 180000 | patch |
| 6 | V-other, E7, B9 | `deferred-work.md` ghi `SHA TODO-3.3` | false | Cố ý chờ SHA commit, thay ở bước commit (như 3.2 #4) | reject |
| 7 | B9 | Mục cũ từ 1.8 đóng mà chưa có id | low | Quy ước AGENTS.md: mục cũ nhận id khi đóng; thêm `DW-1.8-1` | patch |
| 8 | E3 | `onResume` treo chặn `evaluate` | false | `evaluate` cũng await `clock.monotonicMs` trên cùng kênh Pigeon; kênh treo thì `evaluate` treo như trước | reject |
| 9 | E4 | Lần báo sau hook đổi key navigator đăng nhập, mất chữ đang gõ ở S3 | low | Hook chỉ là một lời gọi native vài ms; sửa phải thêm nhánh giữ key | reject |
| 10 | E5 | Toast cùng chữ trong 1,5 s không được đọc lại | low | Cần copy hai lần trong 1,5 s với trình đọc màn hình; sửa phải thêm bộ đếm | reject |
| 11 | E6, B5 | `check_imports` không bắt `SystemChannels…'Clipboard.setData'`, `Clipboard.getData` | low | Spec chỉ đòi token `Clipboard.setData`; lách bằng chuỗi kênh là cố ý; features không import được `core/ports` | reject |
| 12 | B3 | Bỏ digest lệch AD-17/AC/epic context mà không ghi lại | low | Spec ghi lý do trong Boundaries; `epic-3-context.md` còn ghi digest, sửa dòng đó | patch |
| 13 | B4 | `ad17_ad22_service_keeps_no_plaintext` không kiểm gì | low | `toString` mặc định luôn là `Instance of`; xóa test | patch |
| 14 | B6 | API 24–32 không gắn cờ sensitive | low | Khóa chuỗi `android.content.extra.IS_SENSITIVE` được bàn phím tôn trọng ở bản cũ; sửa trực tiếp | patch |
| 15 | B7 | Toast không tính bàn phím; không có nhánh "không tab bar" | low | Bàn phím: chạm ở 3.4 (search + Copy), sửa trực tiếp; nhánh không tab bar chưa có route nào chạm, reject phần đó | patch |
| 16 | B10 | `epic-2-retro-item-21` done dù còn `invalidateSession` | false | Task của spec quy định; comment YAML ghi phần còn lại | reject |
| 17 | B10 | Item 15 còn `open`; story `in-progress` khác spec `in-review` | low / false | Item 15 có từ trước → defer (`DW-3.3-2`); trạng thái story do bước trình bày đồng bộ | defer / reject |
| 18 | B11 | `copy` trả `Copied` khi `clearIfOurs` chen vào lúc ghi | false | Chỉ khóa/wipe gọi `clearIfOurs`; khóa gỡ cây nên toast host đã tách, không hiện toast | reject |
| 19 | B12 | Copy lỗi im lặng | false | Quyết định trong khối frozen; sửa nghĩa là sửa spec | reject |

## Design Notes

Gate rebuild sớm: `SessionGate.build` đã xét `session.isLocked` và đổi navigator key qua `_lastInSession`. Thiếu mỗi lời báo listener. Gọi `_notify()` sau `session.lock()` thì gate gỡ cây phiên ngay, rồi epoch++ sau hook clipboard thay cây đăng nhập một lần nữa. S3 dựng hai lần là vô hại: `SecretField` rỗng, và thời gian chạy hook rất ngắn.

Kiểm và xóa trong một lời gọi native: nếu tách thành hai lời gọi (kiểm rồi xóa), người dùng có thể copy thứ khác xen giữa hai lời gọi, và app sẽ xóa nhầm.

API 24–27 (xóa bằng clip rỗng) không có emulator trong CI: chấp nhận, ghi lại ở bước kiểm máy thật (retro Epic 2, item 19).

## Verification

**Commands:**
- `dart run pigeon --input pigeons/platform_api.dart` rồi `flutter gen-l10n` -- expected: `git status` không còn diff file sinh sau commit.
- `flutter analyze --fatal-infos --fatal-warnings` -- expected: sạch.
- `dart run tool/check_imports.dart` -- expected: không vi phạm.
- `flutter test` -- expected: xanh.
- `flutter build apk --flavor dev --debug` -- expected: Kotlin biên dịch được (Swift chỉ kiểm được trên CI macOS).

**Manual checks (if no CLI):**
- Máy thật: copy mật khẩu, dán sang app khác, đợi 3 phút ở tiền cảnh rồi dán lại: rỗng. Copy, sang app khác copy thứ khác, quay lại sau hạn: thứ kia còn nguyên.
