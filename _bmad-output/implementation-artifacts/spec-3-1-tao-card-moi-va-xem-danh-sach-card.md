---
title: 'Story 3.1: Tạo card mới và xem danh sách card'
type: 'feature'
created: '2026-11-28'
status: 'done'
route: 'dispatch'
review_loop_iteration: 0
baseline_commit: '907d210fffbee2c20c706f45a444dc0c6ed499bf'
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-3-context.md'
---

<frozen-after-approval reason="human-owned intent — do not modify unless human renegotiates">

## Intent

**Problem:** Tab Quản lý mật khẩu còn là placeholder: người dùng chưa tạo hay xem được card, và `VaultSession` chưa có đường ghi `cards`. Trước khi ghi dữ liệu thật, hai đường mất vault còn mở từ retro Epic 2 (`DW-2.3-1`, `DW-2.3-2`) và trần ghi `cards` (`DW-2.5-2`) phải được đóng.

**Approach:** Dựng `ModalPresenter` dùng chung, sheet S9 "Card mới" và danh sách credential-card; thêm `VaultSession.upsertCard` ghi `cards` nguyên tử qua hàng đợi tuần tự, có trần ghi bằng trần đọc. Gộp vào story này (quyết định của người dùng): sửa `DW-2.3-1` bằng lần kiểm thứ hai trước khi dọn im lặng, và sửa `DW-2.3-2`.

## Boundaries & Constraints

**Always:**
- Mọi sheet/dialog mới mở qua `ModalPresenter` trên navigator gốc của `HomeShell`; Android Back qua `PopScope`.
- Id card = `uuidV4(RandomSource)` cấp khi mở S9; `createdAt` = UTC epoch ms lúc bấm Lưu. Chỉ `VaultFileCodec.encodeCards` encode; mỗi lần Lưu đúng một lần ghi `AtomicFileWriter` vào `vault/cards`.
- `_cards` trong RAM chỉ đổi sau khi ghi đĩa thành công; danh sách sắp `createdAt` giảm dần, hòa thì id tăng dần.
- Màu dùng qua `CupertinoDynamicColor.resolve`; mỗi màn mới có test `Brightness.dark`. Chuỗi UI mới thêm vào cả `app_vi.arb` và `app_en.arb` rồi chạy `flutter gen-l10n`.
- Ô Mật khẩu và Ghi chú trong form dán được, không Copy/Cut (dùng lại `secretFieldMenuTypes` và chặn `CopySelectionTextIntent`).

**Never:**
- Không làm search-bar (3.4), nút mắt/mở rộng Ghi chú trên card (3.2), Copy/toast/`ClipboardService` (3.3), menu S8 và sửa/xóa (3.5), bản nháp/S6 (3.6), nút "Tạo mật khẩu" (Epic 4). Nút ⋯ hiện trên card nhưng chưa làm gì cho tới 3.5.
- Không thêm package (không `uuid`); không `dart:math`; features không import `core/crypto`/`core/format`.
- Không sửa 5 chỗ dark mode cũ của `DW-2.4-3` (retro item 16, việc riêng).
- Không log nội dung card; `toString` của model chứa bí mật vẫn che.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Lưu card mới | S9 đủ 3 ô bắt buộc, bấm Lưu | ghi `cards` một lần, sheet đóng, không toast, card ở đầu danh sách | N/A |
| Ghi `cards` lỗi | `AtomicFileWriter` trả `AtomicWriteFailure` | `_cards` giữ nguyên, sheet không đóng, giữ dữ liệu đã nhập | inline-message `card.saveFailed`; Lưu bấm lại được |
| Vượt trần | bytes đã encode > `maxDataFileBytes` | không ghi, `_cards` giữ nguyên | như ghi lỗi |
| Lưu lúc vừa khóa | `VaultSession` đã `lock()` | `SessionLocked`, không I/O | cây UI đã bị thay |
| `DW-2.3-1` | `bootstrap` thấy `header` notFound nhưng liệt kê `vault/` có mục `header` | `resumeIfNeeded` trả `failed` → `BootstrapUnavailable`, không xóa gì; `create()` cũng từ chối dọn `vault/` | S1 hiện `create.unavailable` |
| `DW-2.3-2` | mật khẩu đúng ở lần 10, `recordSuccess` ghi lỗi | thử ghi lại một lần; vẫn lỗi thì trả `UnlockRetry` (`login.retry`), RAM `failCount` 0; lần nhập kế `recordAttempt` ghi 1 đè số 10 trên đĩa | không trả `UnlockUnavailable` ("Khởi động lại app") ở nhánh này |

**Quyết định của người dùng (2026-11-28):**
- Giữ một spec dù vượt ngưỡng token: card + `ModalPresenter` + `DW-2.3-1`/`DW-2.3-2`/`DW-2.5-2` trong cùng PR.
- Lưu card thất bại (ghi lỗi hoặc vượt trần): sheet giữ dữ liệu, hiện inline-message key mới `card.saveFailed` ("Không lưu được card. Hãy thử lại." / "Couldn't save the card. Please try again."), Lưu bấm lại được.
- `DW-2.3-2`: ghi lại `recordSuccess` một lần, vẫn lỗi thì `UnlockRetry`. Rủi ro còn lại (tắt app ngay khi đĩa vẫn lỗi) chấp nhận và ghi trong `deferred-work.md`.

</frozen-after-approval>

## Code Map

Mọi đường dẫn dưới `pak_manager/`.

- `lib/services/vault_session.dart` -- `VaultSession`: `run()` (L92) là hàng đợi FIFO trao DEK; `lock()` (L154); `readCards()`; chưa có method ghi. Dart thuần, không import Flutter.
- `lib/core/model/vault_card.dart` -- `VaultCard` bất biến, `toString` che (L41). Dùng lại.
- `lib/core/format/vault_file_codec.dart` -- `encodeCards(cards, dek)` (L62) trả `Uint8List?` (null khi id/createdAt sai). Dùng lại, không sửa.
- `lib/core/io/atomic_file_writer.dart` -- `write(path, bytes)` → `AtomicWriteSuccess|AtomicWriteFailure`; `PakPaths.cardsFile`.
- `lib/core/crypto/random_source.dart` -- `uuidV4(RandomSource)` (L27) có sẵn.
- `lib/services/account_service.dart` -- tạo `VaultSession` ở `create` (L348) và `_unlock` (L485); `maxDataFileBytes` (L197); `unlock` nhánh mật khẩu đúng L460-465 (`DW-2.3-2`); `_prepareVaultDir` L520-542 (`DW-2.3-1`); `UnlockRetry` doc L125-136.
- `lib/services/wipe_coordinator.dart` -- `resumeIfNeeded` L136-153, `_vaultHasLeftovers` L198-213 (đã liệt kê `vault/`).
- `lib/services/lockout_guard.dart` -- `recordSuccess` L240-247 (đặt RAM trước khi ghi).
- `lib/features/shared/home_shell.dart` -- root `Navigator` L41; tab 0 là `_TabPage` placeholder L88, L100-118.
- `lib/features/shared/session_gate.dart` -- `ProviderScope` phiên L182-193: nơi override provider của presenter.
- `lib/features/shared/providers.dart` -- `vaultSessionProvider` L44.
- `lib/features/shared/secret_field.dart` -- `SecretField` một dòng, `secretFieldMenuTypes` L10, chặn copy qua `Actions`.
- `lib/features/auth/erase_dialog.dart` -- mẫu dialog hiện có (`showGeneralDialog`, `PopScope`); không chuyển sang presenter trong story này.
- `lib/features/shared/theme/` -- `PakColors` (`accent`, `inkDisabled`, `surfaceSheet`…), `PakTextStyles.bodyEmphasis`, `PakSpacing.fabSize/cardGap/contentMaxTablet`.
- `lib/main.dart` `_wireAccount` L146-212 -- composition root.
- `test/support/account_fakes.dart` -- `fakeSession`, `pumpGateApp`, `createAndEnterShell`; `test/support/port_fakes.dart` -- `RecordingFileSync`, `CountingRandom`.
- Test ghim hành vi phải đổi: `account_service_test.dart` `fr04_ad08_tenth_correct_with_failed_reset_is_unavailable` (L935).

## Tasks & Acceptance

**Execution:**
- [x] `lib/services/vault_session.dart` -- thêm `CardStorePort` (`String newId()`, `int nowUtcMs()`, `Future<CardWriteResult> write(List<VaultCard>, SecureKey)`), tham số constructor tùy chọn; `String? newCardId()`; `Future<SessionResult<CardSaveResult>> upsertCard({id,title,username,password,note})` chạy trong `run()`, card mới lấy `createdAt` = `nowUtcMs()`, id đã có giữ `createdAt` cũ; sealed `CardSaveResult` (`CardSaved`, `CardSaveFailed`, `CardSaveTooLarge`); `Stream<void> cardsChanged` (broadcast, đóng khi `lock()`); `readCards` trả danh sách đã sắp -- AD-3, nguồn duy nhất.
- [x] `lib/services/account_service.dart` -- cài `CardStorePort` bằng codec + writer + `paths.cardsFile`, chặn `bytes.length > maxDataFileBytes`; truyền vào cả hai chỗ tạo `VaultSession`; `nowUtcMs` tiêm qua constructor (mặc định `DateTime.now().toUtc()`, đây là mốc thời gian, không phải hạn theo AD-9); sửa `DW-2.3-2` (ghi lại một lần rồi `UnlockRetry`, cập nhật doc `UnlockRetry` L125-136); `_prepareVaultDir` từ chối khi `vault/` có `header`.
- [x] `lib/services/wipe_coordinator.dart` -- `DW-2.3-1`: khi `!hasAccount` mà liệt kê `vault/` thấy mục `header`, trả `failed` thay vì dọn.
- [x] `lib/features/shared/modal_presenter.dart` -- `ModalPresenter` + provider phiên: `showSheet` (page-sheet `CupertinoSheetRoute` trên điện thoại, form sheet căn giữa rộng ≤ `contentMaxTablet` khi `shortestSide ≥ 600`), `showAlert`; `ModalDismissPolicy { dismissible, confirmIfDirty, blockWhileBusy, blocked }`; tầng sheet thứ 3 bị từ chối (assert + trả null); alert không tính tầng.
- [x] `lib/features/shared/secret_field.dart` -- thêm biến thể nhiều dòng tự giãn, không che ký tự, cùng chặn Copy/Cut, dùng cho Ghi chú; `SecretField` nhận nhãn trên ô cho form.
- [x] `lib/features/cards/cards_screen.dart`, `card_tile.dart`, `card_form_sheet.dart` -- S7 (nav-bar `tab.cards`, `empty.cards` căn giữa, danh sách, FAB teal 56 góc dưới phải luôn nổi), credential-card (tiêu đề + ⋯, Tên đăng nhập, `••••••••`, Ghi chú ≤ 3 dòng + "…", ẩn khi rỗng), S9 (Hủy/Lưu, 4 ô có nhãn, placeholder `card.required`, Lưu `inkDisabled` khi thiếu, S12 `discard.*` khi bẩn). Nối vào tab 0 trong `home_shell.dart`.
- [x] `lib/l10n/app_vi.arb`, `app_en.arb` -- `empty.cards`, `card.new.title`, `card.field.*`, `card.required`, `common.save`, `discard.title`, `discard.keepEditing`, `discard.discard`, `card.saveFailed`; chạy `flutter gen-l10n`.
- [x] `_bmad-output/planning-artifacts/ux-designs/ux-passwordmanager-2026-10-26/EXPERIENCE.md` -- thêm hàng microcopy `card.saveFailed`; ghi `UnlockRetry` cũng dùng khi lần 10 đúng mà ghi guard lỗi (retro Epic 2 item 20).
- [x] `test/services/vault_session_test.dart`, `account_service_test.dart`, `wipe_coordinator_test.dart` -- test ma trận I/O, gồm "ghi được thì mở được" (ghi qua `upsertCard` rồi `unlock` thật đọc lại) và vượt trần (trần tiêm nhỏ trong test); viết lại test L935.
- [x] `test/features/shared/modal_presenter_test.dart`, `test/features/cards/*_test.dart` -- tầng sheet, tablet, chính sách Back/vuốt, các AC dưới, `Brightness.dark`.
- [x] `_bmad-output/implementation-artifacts/deferred-work.md` -- đóng `DW-2.3-1`, `DW-2.3-2`, `DW-2.5-2` (phần `cards`; phần import để Epic 6) bằng SHA commit; thêm `DW-3.1-1` cho rủi ro còn lại của `DW-2.3-2`.

**Acceptance Criteria:**
- Given vault chưa có card, when mở tab Quản lý mật khẩu, then thấy nav-bar `tab.cards`, `empty.cards` căn giữa và FAB tròn teal góc dưới phải.
- Given bấm FAB, when S9 mở, then có 4 ô có nhãn trên ô; 3 ô bắt buộc mang placeholder `card.required`; Lưu vô hiệu tới khi đủ 3 ô (ô chỉ có khoảng trắng tính là trống); tiêu đề trùng vẫn lưu được.
- Given S9 chưa thay đổi, when Hủy hoặc vuốt xuống, then sheet đóng ngay; given đã thay đổi, when Hủy/vuốt/Android Back, then S12 hiện với "Tiếp tục sửa" (trái, đậm) và "Bỏ thay đổi" (phải), "Bỏ thay đổi" đóng sheet không ghi gì.
- Given ô Mật khẩu hoặc Ghi chú trong S9, when mở menu ngữ cảnh, then có Dán nhưng không có Copy/Cut, và phím tắt copy/cut không chạy.
- Given nhiều card, when hiển thị, then thứ tự `createdAt` giảm dần, hòa theo id; FAB vẫn nổi khi cuộn.
- Given `ModalPresenter` đã có 2 sheet, when mở sheet thứ 3, then bị từ chối; alert vẫn mở được.

### Review Findings

Vòng 2 (2026-11-28), diff `origin/main...HEAD` (`2c5bdee`, `d617ad2`). Lớp: B = blind-hunter, E = edge-case-hunter, V = verification-gap, A = acceptance-auditor.

- [x] [Review][Patch] Sau `UnlockRetry` ở lần 10, nếu lần nhập kế cũng ghi `guard` lỗi thì S3 bảo "Hãy khởi động lại app", và khởi động lại thì vault bị xóa (E, medium). Ở lần nhập kế, `recordAttempt` ghi lỗi nên trả `UnlockUnavailable` → `createUnavailable` ("Không mở được dữ liệu của app. Hãy khởi động lại app."). Đĩa vẫn còn `failCount` 10 nên lần mở sau `bootstrap` trả `BootstrapWiping` và xóa vault. Như vậy app tự dẫn người dùng vào đúng rủi ro mà `DW-3.1-1` mô tả là "tắt app ngay lúc đó". Quyết định của người dùng (2026-11-28, hướng 1): nhớ rằng đĩa còn số 10 sau khi ghi về 0 thất bại; `recordAttempt` lỗi trong trạng thái đó thì trả `UnlockRetry`, không trả `UnlockUnavailable`. Đã sửa: cờ `_staleExhaustedOnDisk` trong `AccountService` (hết khi một lần ghi trước KDF thành công), test `fr04_ad08_failed_overwrite_after_reset_retry_is_retry_not_unavailable`, cập nhật doc `UnlockRetry`/`UnlockUnavailable` và `DW-3.1-1`. [`pak_manager/lib/services/account_service.dart:468`]
- [x] [Review][Patch] `vaultListsHeader` không có chỗ tiêm `stat`, nên không test nào hỏng khi quay lại kiểm `type != directory`, đúng lỗi #1 của vòng 1 (V, medium). Thêm tham số `stat` tùy chọn (`AccountService` truyền `_entityType`) và test `stat` báo `notFound` cho `vault/` còn sống có `header` → `true`, `WipeResume.failed`, không xóa gì. [`pak_manager/lib/services/wipe_coordinator.dart:273`]
- [x] [Review][Patch] Kéo bằng trackpad iPad ở đầu form để lại `_pull` ≥ 80 vì cử chỉ kết thúc bằng `PointerPanZoomEnd`, không phải `PointerUp`, nên lần chạm kế tiếp mở S12 hoặc đóng sheet sạch (E, low). Xử lý `onPointerPanZoomEnd` như `_up`. [`pak_manager/lib/features/shared/modal_presenter.dart:424`]
- [x] [Review][Patch] `_headerName = 'header'` chép tay tên file thay vì lấy từ `PakPaths.headerFile`; đổi tên hay chỗ `header` thì lần kiểm thứ hai của `DW-2.3-1` âm thầm mất tác dụng (B, low). [`pak_manager/lib/services/wipe_coordinator.dart:289`]
- [x] [Review][Patch] ~~Ô form S9 không có tên trợ năng~~ — không cần sửa: test semantics thăm dò trên code chưa sửa cho thấy node của ô đã mang nhãn (`Tiêu đề
Bắt buộc`, ô Ghi chú là `Ghi chú`), vì nhãn `Text` gộp vào node của ô. Chuyển thành rejected (false). Gốc:: `FormFieldLabel` là node `Text` riêng, nên VoiceOver/TalkBack đọc ô là "Bắt buộc, text field" (riêng Ghi chú không có tên nào). Gộp nhãn vào ô (ví dụ `MergeSemantics` trong `LabeledFormField` và nhãn của `SecretField`/`SecretNoteField`), thêm test semantics (B, low). [`pak_manager/lib/features/shared/form_field_label.dart:53`]
- [x] [Review][Patch] `DW-2.5-2` gồm cả `cards` lẫn `recent`, nhưng chỉ phần import được tách sang `DW-3.1-3`; đường ghi `recent` (Epic 4) không còn mục nào đòi trần ghi kèm test "ghi được thì mở được" (B, low). Thêm mục mới hoặc mở rộng `DW-3.1-3`. [`_bmad-output/implementation-artifacts/deferred-work.md:297`]
- [x] [Review][Patch] Test `ux_dr01_form_and_s12_resolve_dark_colors` mang tên S12 nhưng không mở S12 (S12 tối đã có ở `modal_presenter_test` `ux_dr01_s12_resolves_dark_colors`). Comment "kể cả khi khóa" nói về trạng thái đang ghi mà test không tạo ra (B, V, low). Đổi tên, sửa comment, hoặc dựng trạng thái `_busy` thật. [`pak_manager/test/features/cards/card_form_sheet_test.dart:583`]
- [x] [Review][Defer] `encodeCards` (JSON + AEAD cả danh sách, tối đa 16 MiB) chạy đồng bộ trên isolate UI mỗi lần Lưu [`pak_manager/lib/services/account_service.dart:618`] — deferred: medium chưa kiểm chứng; cần đo thời gian `encodeCards` với 10 000 card trên máy thật (Epic 6), `DW-3.1-6`.
- [x] [Review][Defer] `epic-3-context.md` vẫn ghi `DW-2.3-1`/`DW-2.3-2`/`DW-2.5-2` là việc còn mở [`_bmad-output/implementation-artifacts/epic-3-context.md`] — deferred: tài liệu ngữ cảnh epic (agent-context), cập nhật khi biên dịch lại context, `DW-3.1-7`.
- [x] [Review][Defer] EXPERIENCE.md ghi nguồn `card.saveFailed` là `memlog` và `login.retry` là `[A]` ("đã ghi memlog") nhưng `.memlog.md` không có mục nào [`_bmad-output/planning-artifacts/ux-designs/ux-passwordmanager-2026-10-26/EXPERIENCE.md:173`] — deferred: sửa tài liệu UX (spec khác), `DW-3.1-8`.
- [x] [Review][Defer] Mật khẩu ẩn `••••••••` trên card không có nhãn trợ năng, trình đọc màn hình đọc thành chuỗi dấu chấm [`pak_manager/lib/features/cards/card_tile.dart:104`] — deferred: story 3.2 thay hàng này bằng `SecretText` (che + nút mắt), nhãn trợ năng thuộc phạm vi đó, `DW-3.1-9`.

**Rejected** (vòng 2):
- A1 false: `upsertCard` trả `CardSaved` khi khóa giữa lúc ghi là đúng, vì file đã commit. Ô "Lưu lúc vừa khóa" trong ma trận nói về phiên đã khóa trước khi gọi (`run()` trả `SessionLocked`). Trình tự khóa AD-9 cũng chờ `idle()` trước `lock()`.
- A2 low: `createdAt` lấy lúc op chạy chứ không lúc bấm Lưu. Hàng đợi hiện chỉ có card nên chênh lệch chỉ vài ms; sửa phải thêm tham số. Story 3.6 xem lại khi có ghi bản nháp.
- A3 false: `CupertinoTextField` tự resolve màu `style`, `placeholderStyle` và `cursorColor` (`cupertino_ui-1.1.4/lib/src/text_field.dart:1574-1593`), nên chữ mật khẩu S9 vẫn đúng màu tối. Mục `secret_field.dart:135` trong `DW-2.4-3` có thể chính nó là báo nhầm.
- A4, B1 low: spec ghi `done` còn sprint-status ghi `review`. Bước 6 của workflow này đồng bộ lại.
- A5 false: S9 tạo mới bắt đầu với form trống, nên "chưa thay đổi" = mọi ô rỗng là đúng. S10 (3.5) cần so với giá trị ban đầu, nhưng đó là phạm vi của 3.5.
- B5 false: tab bar mờ đục (`surfaceToolbar` alpha FF), nên `CupertinoTabScaffold` đã tiêu `padding.bottom`; trên màn card `paddingOf(context).bottom` = 0, đệm dưới của danh sách và vị trí FAB khớp nhau. Test `fr20_ux_dr30_ux_dr27_…` ghim `fab.bottom = tabTop − margin`.
- B8 low: chưa giới hạn độ dài ô; trần 64 KiB của import thuộc Epic 6, người dùng khó gõ hay dán > 64 KiB, và sửa cần quyết định giới hạn.
- B11 false: `ModalSheetHandle` không rò: listener được gỡ ở `_PageSheetRoute.dispose` và `ListenableBuilder`; route đóng thì handle không còn tham chiếu.
- B13 false: ở điện thoại, form bẩn đặt `detect = true`, nên `ux_dr45_fr64_long_press_drag_in_note_does_not_ask_s12` đã chạy đúng đường `GestureDetector` của tablet.
- B14 false: op của `upsertCard` bọc mọi bước trong `try … on Object`, nên `Future` không bao giờ hoàn thành bằng lỗi và `_save` không kẹt `_busy`.
- B15 low: `vault/` hay `header` là symlink chỉ xảy ra khi có người can thiệp vào sandbox; khi đó dọn chỉ gỡ liên kết.
- E3 false: `vault/` là pipe hay socket thì liệt kê ném và người gọi không dọn gì. Đó là fail closed đúng như doc, và trạng thái này không xảy ra trong sandbox.
- E4 low: surrogate lẻ khi dán là hiếm; sửa phải thêm nhánh kiểm.
- E5 low: ký tự zero-width ở ô bắt buộc là hiếm; spec chỉ đòi coi khoảng trắng là trống.
- B6 false (phát hiện khi sửa): node semantics của mỗi ô S9 đã mang nhãn của ô; không đổi code.

Đã sửa (vòng 2): cờ `_staleExhaustedOnDisk` (`account_service.dart`); tham số `entityType` cho `vaultListsHeader`/`WipeCoordinator`, tên `header` lấy từ `PakPaths`; `onPointerPanZoomEnd` trong `_SheetFrame`; test mới `ad26_ad07_vault_stat_not_found_still_lists_header`, `ad26_ad07_create_with_vault_stat_missing_deletes_nothing`, `ux_dr45_trackpad_pull_does_not_leave_swipe_for_next_tap`, `fr04_ad08_failed_overwrite_after_reset_retry_is_retry_not_unavailable` (đều kiểm bằng đột biến: hỏng khi bỏ bản sửa); đổi tên `ux_dr01_form_resolves_dark_colors`; `DW-3.1-10`.

## Implementation Notes

- `CardStorePort` nằm trong `vault_session.dart`, cài bởi `_VaultCardStore` trong `account_service.dart`; `nowUtcMs`, trần đọc/ghi và `entityType` tiêm được qua constructor `AccountService` cho test.
- Kéo-đóng của `CupertinoSheetRoute` gọi thẳng `Navigator.pop`, không qua `PopScope`: presenter tắt kéo của route khi chính sách khác `dismissible` (`changedInternalState`) và `_SheetFrame` tự bắt vuốt.
- `card.saveFailed` không dùng `InlineMessage` dùng chung vì widget đó còn lỗi màu tối (`DW-2.4-3`).
- `modalPresenterProvider` khai báo trong `modal_presenter.dart`, override trong `ProviderScope` phiên của `SessionGate`.

## Spec Change Log

## Review Triage Log

Vòng 1 (2026-11-28), diff `907d210..` worktree. B = blind-hunter, E = edge-case-hunter, V = verification-gap.

| # | Nguồn | Phát hiện | Verdict | Bằng chứng | Route |
|---|-------|-----------|---------|------------|-------|
| 1 | B1, E1 | `vaultListsHeader` tin `stat` của `vault/`; `stat` lỗi → `notFound` → bỏ lần kiểm thứ hai, `guard` khác initial vẫn `run()` xóa im lặng | medium | `wipe_coordinator.dart` `vaultListsHeader` trả `false` khi type ≠ directory; cùng họ lỗi `DW-2.3-1` | patch |
| 2 | B2 | Không test nhánh liệt kê `vault/` lỗi | low | Cần tiêm lỗi liệt kê (thêm tham số); khó gặp | reject |
| 3 | B3 | Doc `UnlockRetry` vẫn ghi "Không bao giờ dẫn tới xóa" trong khi `DW-3.1-1` nói có thể | low | `account_service.dart` doc `UnlockRetry`; sửa chữ trực tiếp | patch |
| 4 | B4 | S3 nhảy từ 1 lên 10 lần còn lại ở nhánh lần 10 | false | Người dùng vừa nhập đúng; RAM 0 là đúng, EXPERIENCE chỉ đòi "không giảm" | reject |
| 5 | B5, E8, V-other | `deferred-work.md` đóng 3 mục với placeholder SHA | low | Ba dòng `SHA: điền sau khi commit`; điền SHA khi commit ở step 5 | patch |
| 6 | B6 | `DW-2.5-2` ghi done dù phần import còn mở | low | Mục tự ghi "Phần import (Epic 6) còn mở"; tách phần import thành mục mới | patch |
| 7 | B7 | spec `in-review` mà sprint-status `in-progress` | false | Workflow đồng bộ sprint-status ở bước trình bày | reject |
| 8 | B8 | Cuộn về đầu khi bấm lại tab chưa làm, chưa ghi hoãn | false | Đã có mục mở `deferred-work.md:122` | reject |
| 9 | B9, E3 | `_SheetFrame` dùng `Listener` thô: kéo chọn chữ ≥ 80 px hiện S12 (form bẩn) hoặc đóng form sheet tablet | medium | `modal_presenter.dart` `_up` không xét gesture arena; subagent triển khai tự ghi nhận | patch |
| 10 | E2 | `_onScroll` nhận thông báo của Scrollable lồng (ô Ghi chú) nên `_atTop` sai | low | Không lọc `notification.depth`; sửa một dòng | patch |
| 11 | B10 | `card.saveFailed` chép tay thay `InlineMessage` | low | Do `DW-2.4-3` (spec cấm sửa ở story này); hai bản sẽ lệch | defer |
| 12 | B11 | Lưu lỗi không báo cho VoiceOver/TalkBack | low | `Text` không `liveRegion`; sửa trực tiếp | patch |
| 13 | B12 | Nút ⋯ không có nhãn trợ năng, bấm không làm gì | low | `card_tile.dart` `CupertinoButton` + `Icon` trần | patch |
| 14 | B13 | `upsertCard` không tự kiểm ô bắt buộc | low | Chỉ UI kiểm; thêm nhánh/biến thể mới, người gọi hiện tại duy nhất là S9 | reject |
| 15 | B14 | Test khóa không kiểm ô Ghi chú bị xóa | low | `fr49_ux_dr43_lock_removes_open_form_and_clears_fields` bỏ sót controller Ghi chú | patch |
| 16 | B15 | Form sheet tablet có thể bị bàn phím che | maybe-false | Route không đệm `viewInsets`; cần thử iPad ngang có bàn phím | defer (medium, chưa kiểm) |
| 17 | V1 | Không test lưu card từ phiên `unlock`; bỏ `cardStore:` ở `_unlock` vẫn xanh | medium | Mọi test ghi dùng phiên từ `create()` | patch |
| 18 | V2 | Không test mở sheet ở phiên thứ hai sau khóa | medium | Mọi test sheet chỉ trong một phiên | patch |
| 19 | V3 | Nhánh release từ chối sheet thứ 3 chỉ được kiểm qua assert | low | Cần hook test mới; khó hồi quy | reject |
| 20 | E4 | Ô Tiêu đề/Tên đăng nhập không tắt smart dashes/quotes trên iOS | medium | `_PlainField` thiếu `smartDashesType`/`smartQuotesType`; `o'brien` thành `o’brien` | patch |
| 21 | E5 | `newCardId` ném thì lỗi async không bắt | low | `uuidV4` qua sodium gần như không ném; thêm try là thêm nhánh | reject |
| 22 | E6 | Đồng hồ lùi thì card mới không ở đầu | low | Đúng spec (`createdAt` = lúc lưu); giá trị âm không thực tế | reject |
| 23 | E7 | Id trùng trên đĩa thì upsert ghi đè mọi bản trùng | false | App không bao giờ ghi id trùng; import cấp id mới (spine) | reject |

## Design Notes

`upsertCard` đi qua `run()` nên tự tuần tự với mọi thao tác phiên khác và tự trả `SessionLocked` sau `lock()`. Thứ tự trong op: dựng danh sách mới (thay theo id hoặc chèn) → `encodeCards` → kiểm trần → ghi → chỉ khi `AtomicWriteSuccess` mới gán `_cards` và phát `cardsChanged`. `id` cấp lúc mở form nên bấm Lưu hai lần (hoặc ghi lại sau lỗi) là upsert cùng id, không sinh card trùng; nút Lưu bị khóa trong lúc ghi (`blockWhileBusy`).

Vuốt xuống khi form bẩn: `CupertinoSheetRoute` phải không đóng mà hiện S12. Nếu cơ chế kéo của route không gọi `PopScope.onPopInvokedWithResult`, tắt kéo-đóng khi bẩn và chặn bằng `PopScope`; widget test phải phủ cả hai đường.

## Verification

**Commands:**
- `flutter gen-l10n` (từ `pak_manager/`) -- expected: không còn diff sau khi commit.
- `flutter analyze --fatal-infos --fatal-warnings` -- expected: không lỗi.
- `dart run tool/check_imports.dart` -- expected: không vi phạm.
- `flutter test` -- expected: xanh toàn bộ.

**Manual checks (if no CLI):**
- Nếu có thiết bị: `flutter run --flavor dev`, tạo 2 card, khóa rồi mở lại, card còn đúng thứ tự.
