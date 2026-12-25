---
title: 'Story 4.2: Màn hình Tạo mật khẩu'
type: 'feature'
created: '2026-12-25'
status: 'done'
baseline_commit: '51499e6b202db753a46eceb270a2716dd42333a3'
route: 'dispatch'
review_loop_iteration: 0
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-4-context.md'
---

<frozen-after-approval reason="human-owned intent — do not modify unless human renegotiates">

## Intent

**Problem:** Tab Tạo mật khẩu còn trống, nên người dùng chưa tạo được mật khẩu mạnh để dán sang app khác (FR-27, FR-29, FR-30, FR-31, FR-33, UJ-2).

**Approach:** Dựng S14 trên `GeneratorService` của 4.1: mật khẩu tô màu kèm refresh, nút Copy, độ dài, 4 công tắc. Thêm S15 (wheel-picker 4–99) là panel đáy mở qua `ModalPresenter`. Bấm lại tab đang chọn thì cuộn về đầu.

## Boundaries & Constraints

**Always:**
- Mật khẩu đang hiện chỉ nằm trong `State` của cây phiên (AD-22): giữ khi đổi tab, mất khi khóa. Không log.
- Mật khẩu hiện qua `SecretText.password` với `passwordDisplay`, căn giữa, xuống dòng khi dài, không cắt.
- Copy đi qua `ClipboardService.copy`; chỉ `Copied` mới hiện toast.
- Tiêu chí chỉ ghi qua `GeneratorService.updateScreen`; mật khẩu luôn khớp tiêu chí đang hiện.
- Màu token phải resolve; có test ở `Appearance.dark`. Chuỗi qua ARB vi/en.

**Quyết định của người dùng (2026-12-25):**
- Mọi cách đóng S15 ("Xong", vuốt xuống, Back, chạm scrim) đều áp dụng số đang chọn.
- Đóng S15 mà độ dài không đổi thì giữ nguyên mật khẩu đang hiện (FR-31), thay cho câu "sinh lại" trong AC của `epics.md`.
- Các đường `ClipboardService` mất dấu lần copy (retro Epic 3, item 27): ghi mục DW ở story này, sửa ở PR riêng trước 4.4.

**Never:**
- Không sửa `ClipboardService` hay `SessionController`.
- Không ghi Recent, không mở S16 (4.4); không làm S11, không đồng bộ S14 khi S11 đổi tiêu chí (4.3, `DW-4.1-1`).
- Không nhãn độ mạnh, không nút Back, không đổi thuật toán sinh.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Mở tab | Tiêu chí đã lưu | Có sẵn mật khẩu đúng tiêu chí | Không có service: không mật khẩu, Copy vô hiệu, không crash |
| Refresh | Bấm icon | Mật khẩu mới, tiêu chí giữ nguyên | N/A |
| Đổi công tắc | Bật/tắt, kể cả tắt cả 4 | Sinh lại ngay, tiêu chí được lưu; tắt cả 4 thì chỉ chữ thường | N/A |
| Cuộn S15 | 16 → 20, chưa đóng | S14 vẫn 16, mật khẩu cũ | N/A |
| Đóng S15 | Số mới 20; "Xong", vuốt xuống, Back hoặc chạm scrim | S14 hiện 20, sinh lại, lưu | N/A |
| Đóng S15, không đổi số | Vẫn 16 | Mật khẩu giữ nguyên | N/A |
| "Xong" khi bánh xe còn quay | Đang lướt | Áp dụng số ở dải chọn lúc bấm | N/A |
| Lướt mạnh về 4 | Kéo quá đầu bánh xe | Panel không tự đóng | N/A |
| Copy lỗi | `CopyFailed` | Không toast, mật khẩu giữ nguyên | Im lặng như S7 |
| 99 ký tự | Màn hẹp | Cụm cao lên, đẩy nội dung xuống, màn cuộn được | N/A |
| Khóa khi S15 mở | Tự khóa | Panel và S14 bị gỡ, không áp dụng gì | N/A |

</frozen-after-approval>

## Code Map

Đường dẫn tính từ `pak_manager/`.

- `lib/features/shared/home_shell.dart` -- `_TabPage` tạm của tab 1 được thay. `CupertinoTabScaffold` gọi `tabBar.onTap` **sau khi** đã đổi `controller.index`, nên phải tự nhớ index trước đó.
- `lib/features/cards/cards_screen.dart` -- mẫu màn trong tab; `_copy` (gọi clipboard + toast) cần dùng chung. Danh sách dùng `PrimaryScrollController` của context.
- `lib/features/shared/modal_presenter.dart` -- chưa có panel đáy. `_SheetFrame._onScroll` coi kéo quá đầu vùng cuộn ≥ 80 là vuốt đóng: không dùng cho bánh xe. `showSheet` và `maxSheetDepth` giữ nguyên.
- `lib/services/generator_service.dart` -- dùng `screenCriteria`, `updateScreen`, `generate`; `generatorServiceProvider` trả `null` khi không nối được. Không sửa.
- `lib/core/model/generator_model.dart` -- `genSpecialChars` cho hàng chỉ đọc.
- `lib/features/shared/secret_text.dart` -- căn giữa được bằng `DefaultTextStyle` bọc ngoài; không sửa.
- `lib/features/shared/icons/tab_icons.dart` -- mẫu `CustomPainter`. Refresh dùng `CupertinoIcons`.
- `lib/features/shared/theme/pak_spacing.dart` -- đã đủ token: `buttonInsetGenerator` 30, `generatorButtonToList` 60, `passwordRefreshGap` 10, `switchInsetGenerator` 10, `sectionGap` 35.
- `cupertino_ui` -- `CupertinoSwitch` rộng 59, track 51: lề phải của khung là 6 để track cách mép 10. `CupertinoModalPopupRoute` có sẵn hiệu ứng trượt từ đáy.
- `test/support/account_fakes.dart` -- `pumpGateApp` chưa nhận `GeneratorService`; `card_copy_test.dart` là mẫu test Copy.
- UX: `mockups/generator.html`, `mockups/generator-extras.html`; `DESIGN.md` dòng 543, 603–608, 617.

## Tasks & Acceptance

**Execution:**
- [x] `lib/features/shared/modal_presenter.dart` -- thêm `showPanel<T>`: panel đáy trên scrim, bo trên `PakRadius.lg`, không grabber, rộng tối đa 672 căn giữa (cả tablet), không tính tầng sheet; kéo xuống ngoài bánh xe, Back, chạm scrim thì đóng -- AD-23, UX-DR18
- [x] `lib/features/generator/length_picker.dart` -- S15: panel ~302, thanh 44 chỉ có "Xong", bánh xe 4–99 hiện 7 giá trị, dải chọn 32 `surface-muted` -- UX-DR18
- [x] `lib/features/generator/generator_screen.dart` -- S14 theo nhịp dọc của mock: tâm mật khẩu một dòng ~80 dưới nav-bar, Copy cao 48 lề 30, cách list 60, hai nhóm cách 35 -- UX-DR34
- [x] `lib/features/shared/icons/history_icon.dart` -- icon lịch sử 24, `ink-primary`, nửa trái nét chấm; chưa bấm được tới 4.4 -- UX-DR6
- [x] `lib/features/shared/copy_action.dart`, `cards_screen.dart` -- gom Copy + toast dùng chung -- tránh bản thứ hai
- [x] `lib/features/shared/home_shell.dart` -- gắn S14; bấm lại tab đang chọn thì cuộn về đầu, chung cho cả ba tab -- UX-DR29
- [x] `lib/l10n/*.arb` -- `common.done`, `generator.length`, bốn nhãn công tắc, nhãn trợ năng refresh; chạy `flutter gen-l10n`; thêm key mới vào `EXPERIENCE.md`
- [x] `test/features/generator/*`, `test/features/shared/{modal_presenter,home_shell}_test.dart`, `test/support/account_fakes.dart` -- phủ I/O Matrix, chế độ tối, tablet
- [x] `_bmad-output/planning-artifacts/epics.md`, `EXPERIENCE.md` -- ghi hai quyết định về S15 vào AC 4.2 và dòng wheel-picker
- [x] `_bmad-output/implementation-artifacts/deferred-work.md` -- đóng phần cuộn-về-đầu của mục 1.6; ghi các mục `DW-4.2-n` cho bốn đường ở mục A5 của `epic-3-retro-2026-12-25.md`

**Acceptance Criteria:**
- Given tab Tạo mật khẩu, when S14 hiện, then nav-bar có `generator.title` và icon lịch sử bên phải, không Back, không nhãn độ mạnh; list đúng hai nhóm và thứ tự của UX-DR34.
- Given S14 đang hiện mật khẩu X, when đổi tab rồi quay lại, then vẫn là X; when khóa rồi đăng nhập lại, then X không còn trong cây và có mật khẩu mới.
- Given S14 hoặc S7 đang cuộn, when bấm lại chính tab đó, then nội dung cuộn về đầu; when chuyển từ tab khác sang, then vị trí cuộn giữ nguyên.
- Given `Appearance.dark`, when S14 và S15 hiện, then màu chữ là `darkColor` của token.

## Implementation Notes

- Nhánh `feat/4-2-man-hinh-tao-mat-khau` tách từ `main` @ `51499e6`.
- S14 hiện đúng bộ tiêu chí đã sinh ra mật khẩu đang hiện (`_criteria`), không đọc thẳng từ service khi vẽ. Khi S11 đổi tiêu chí dùng chung, 4.3 phải đồng bộ cả chỗ này (`DW-4.1-1`).
- Icon lịch sử vẽ theo ảnh mẫu (chấm từ 6 tới 9 giờ). Chưa bấm được và chưa có nhãn trợ năng tới 4.4.
- `showPanel` đóng khi kéo xuống từ 80 px, hoặc hất xuống từ 700 px/s; panel không chạy theo ngón tay. Gọi đóng lần nữa khi panel đang đóng thì không làm gì.
- S15 cao 302 khi lề đáy của máy tới 34; lề lớn hơn (thanh điều hướng 3 nút Android) thì cao thêm phần chênh.
- Sửa thêm dòng UX-DR18 trong `epics.md` cho khớp hai quyết định về S15.
- Kiểm cục bộ (Windows, 2026-12-25): `flutter analyze --fatal-infos --fatal-warnings` 0 issue, `check_imports` OK, `flutter gen-l10n` không lệch. `flutter test`: 1205 qua, 19 bỏ qua, 15 lỗi do thiếu libsodium (có từ 4.1), chờ CI. Chưa chạy trên thiết bị thật.

## Spec Change Log

## Review Triage Log

Vòng 1 (2026-12-25), diff worktree so với `51499e6` (không gồm spec), 3 lớp: edge-case-hunter (E), blind-hunter (B), verification-gap (V).

| # | Phát hiện | Verdict | Bằng chứng | Route |
|---|-----------|---------|------------|-------|
| E1 | Vuốt nhanh dưới 80 px trên thanh S15 không đóng panel | medium | Đúng: `_dragEnd` chỉ xét quãng kéo; vùng vuốt chỉ là thanh 44 và lề đáy, nên cú vuốt thường ngắn | patch |
| E2 | Icon lịch sử chỉ chấm phần dưới bên trái, UX-DR6 ghi "nửa trái" | false | Đúng với mẫu: `imports/password_generator.jpg` chấm từ 6 tới 9 giờ, phần trên bên trái là mũi tên và nét liền | reject |
| B1 | `_shown` là `late` nên đọc lần đầu sau khi index đã đổi | low | Đúng: `tab_scaffold.dart:379` đổi index trước `onTap`; lần bấm đầu luôn bị coi là bấm lại. Hiện vô hại vì tab đích chưa dựng | patch |
| B2 | Trình đọc màn hình không báo khi mật khẩu đổi | low | Đúng, nhưng `EXPERIENCE.md` nêu rõ không đặt yêu cầu trình đọc màn hình; sửa là thêm hành vi mới | reject |
| B3 | Không test cỡ chữ lớn | low | Đã chạy thử cỡ chữ 3× (app chặn ở 1,3) với 99 ký tự ở 320 và 390: không tràn, chữ bánh xe cao 29 trong ô 32 | reject |
| B4 | Không test màn quá thấp | low | Đã chạy thử màn cao 220: không tràn, "Xong" vẫn bấm được | reject |
| B5 | Vuốt đóng không theo ngón tay, bỏ qua vận tốc | medium | Phần vận tốc là E1. Phần không theo ngón tay: đúng nhưng low, giống form sheet tablet sẵn có | patch (phần vận tốc, gộp E1) |
| B6 | `close` bỏ kết quả khi panel không ở trên cùng | low | Đúng, nhưng S15 là nơi dùng duy nhất và không mở gì bên trên | reject |
| B7 | Icon lịch sử lệch thiết kế | false | Như E2 | reject |
| B8 | `DW-4.1-1` đã cũ | low | Đúng: mục còn ghi "Chưa có UI nào dùng" | patch |
| B9 | Mục 1.6 đóng một phần: SHA để trống, thiếu id, ghi "cả ba tab" dù Cài đặt chưa có gì cuộn | low | Đúng cả ba; SHA chỉ có sau commit | patch |
| B10 | Action item 27 của retro Epic 3 còn `open` | low | Đúng: đã ghi `DW-4.2-1`…`DW-4.2-4` và chọn hướng | patch |
| B11 | Comment hứa kiểm "một hàng bấm được" mà test chỉ đếm công tắc | low | Đúng | patch |
| B12 | Comment tả cử chỉ khác với test | low | Đúng: test chỉ kéo lên | patch (gộp V4) |
| B13 | Chưa kiểm trợ năng của S15, `hasTapAction`, bấm đúp hàng độ dài | medium | Đúng, xem V2, V6; bỏ `_pickerOpen` thì không test nào đỏ | patch |
| B14 | Hàng độ dài vô hiệu vẫn giữ màu thường | low | Đúng, nhưng không có service thì cũng không có phiên nào để vào S14 | reject |
| B15 | Số thứ tự tab viết cứng | low | Đúng, nhưng FR-45 cố định 3 tab; sửa là thêm cấu trúc | reject |
| V1 | Test "Copy lỗi" ở S14 không thấy được toast | medium | `pumpAndSettle` chạy hết 1,75 giây của toast trước khi kiểm; luôn hiện toast mà test vẫn xanh | patch |
| V2 | `onTap` trợ năng của refresh và hàng độ dài không được kiểm | medium | Xóa từng `onTap`, mọi test vẫn xanh | patch |
| V3 | Lề đáy trên 34 của S15 không được kiểm | medium | Bỏ `paddingOf`, mọi test vẫn xanh | patch |
| V4 | Hai lần kéo ngắn có thể cộng dồn | medium | Bỏ bước đặt lại `_drag`, mọi test vẫn xanh | patch |
| V5 | Không test khóa trong lúc đang copy | medium | Đọc `ref` sau `await` thì ném lỗi khi khóa chen vào, mọi test vẫn xanh | patch |
| V6 | Tên trợ năng của S15 không được kiểm | medium | Xóa `label`, mọi test vẫn xanh | patch |
| V7 | Lớp mờ có thể che số đang chọn mà test vẫn xanh | medium | Đặt alpha giữa bằng 0, mọi test vẫn xanh; repo chưa có test pixel | defer (`DW-4.2-5`) |
| V8 | Giới hạn cỡ chữ trong `LengthPicker` không bao giờ có tác dụng | low | Đúng: `PakApp` đã chặn cả app ở 1,3, dưới mức 1,45 | patch |

### Review Findings

Vòng 2 (2026-12-25), diff `51499e6..ba05163` (không gồm spec), 4 lớp: blind-hunter, edge-case-hunter, verification-gap, acceptance-auditor. 26 phát hiện. Đường dẫn code và test tính từ `pak_manager/`.

- [x] [Review][Patch] (medium) Kéo panel xuống rồi hất ngược lên để đổi ý vẫn đóng S15, áp dụng số mới và thay mật khẩu đang hiện; đã tái hiện bằng test tạm. Không đóng khi vận tốc nhả tay hướng lên từ 700 px/s, kèm test [lib/features/shared/modal_presenter.dart:609]
- [x] [Review][Patch] (medium) Hành động trợ năng của nút refresh chỉ được kiểm là có, không kiểm tác dụng: đổi `onTap` thành hàm rỗng mà mọi test vẫn xanh [test/features/generator/generator_screen_test.dart:398]
- [x] [Review][Patch] (medium) Đường kẻ giữa các hàng, màu đường kẻ ở chế độ tối và lề trái của hàng không được kiểm: ba đột biến đều sống [test/features/generator/generator_screen_test.dart:95]
- [x] [Review][Patch] (medium) Màn thấp: bỏ `Flexible` thì S15 tràn 42 px ở 390×260 mà mọi test vẫn xanh [test/features/generator/length_picker_test.dart]
- [x] [Review][Patch] (medium) Icon lịch sử không vẽ gì thì mọi test vẫn xanh; kiểm bằng matcher `paints` như `hold_confirm_button_test.dart` [test/features/generator/generator_screen_test.dart:471]
- [x] [Review][Patch] (medium) Action item 27 đánh dấu `done` nhưng chưa chọn hướng sửa, và không mục mở nào giữ hạn "trước 4.4"; mở lại mục này [_bmad-output/implementation-artifacts/sprint-status.yaml:296]
- [x] [Review][Patch] (low) Chevron của hàng độ dài không được kiểm, cả hình lẫn màu tối [test/features/generator/generator_screen_test.dart:428]
- [x] [Review][Patch] (low) Chữ xuống dòng trong hàng nằm sát đường kẻ vì hàng không có đệm dọc; xảy ra với hàng bộ ký tự ở màn rộng 320 và cỡ chữ tối đa 1,3 [lib/features/generator/generator_screen.dart:363]
- [x] [Review][Patch] (low) Không có test cỡ chữ 1,3 cho S14 và S15 (vòng 1 chỉ thử tay) [test/features/generator/]
- [x] [Review][Patch] (low) Comment của `_fade` ghi ~0,3 và ~0,14; đo pixel ra 0,34 và 0,21 (mock là 0,3 và 0,14) [lib/features/generator/length_picker.dart:145]
- [x] [Review][Patch] (low) Tên test chứa tiếng Việt (`xong`, `vuốt xuống`, `chạm scrim`), trái quy ước tên test viết tiếng Anh [test/features/generator/length_picker_test.dart:20]
- [x] [Review][Patch] (low) `tapTab` dùng chung nhưng nằm trong file hỗ trợ của generator, và doc comment nói nó chỉ mở tab Tạo mật khẩu [test/features/generator/generator_test_support.dart:30]
- [x] [Review][Patch] (low) `DW-1.6-1` chưa ghi story sẽ làm phần còn mở, và chưa ghi rằng cuộn về đầu chỉ tác động màn gốc của tab; cả hai cần khi 5.3 push S20 [_bmad-output/implementation-artifacts/deferred-work.md:125]
- [x] [Review][Patch] (low) UX-DR6 và `DESIGN.md` ghi icon lịch sử "nửa trái nét chấm", còn ảnh mẫu và code chỉ chấm từ 6 tới 9 giờ [_bmad-output/planning-artifacts/epics.md:227]
- [x] [Review][Patch] (low) Một dòng doc comment của `showPanel` dài quá 80 cột [lib/features/shared/modal_presenter.dart:143]
- [x] [Review][Defer] (low) `epic-4-context.md` còn ghi cách đóng S15 là chưa chốt, thiếu Back và scrim, và coi UX-DR29 là chưa làm [_bmad-output/implementation-artifacts/epic-4-context.md:44] — deferred: file ngữ cảnh cho agent, tạo lại trước khi build 4.3 (`DW-4.2-6`)

Đã sửa cả 15 mục patch (2026-12-25). Kiểm cục bộ trên Windows: `flutter analyze --fatal-infos --fatal-warnings` 0 issue, `check_imports` OK. `flutter test` chạy theo từng phần: 15 lỗi, đều ở test cần libsodium thật như trước, chờ CI. Cố ý làm hỏng 10 chỗ mà các test mới bảo vệ thì đều có test đỏ.

**Rejected**

- `false` — Chữ trên bánh xe bị cắt ở cỡ chữ 2× (edge-case-hunter): `PakApp` chặn cả app ở 1,3, chữ cao tối đa 28,6 trong ô 32.
- `false` — `_shown` sai khi có nơi khác đổi tab (blind-hunter): không chỗ nào trong `lib/` gán `controller.index`; `CardsScreen` chỉ đọc.
- `false` — Hằng số bố cục để public (blind-hunter): không nêu được tác hại; `modal_presenter.dart` và `home_shell.dart` cũng làm vậy.
- `low` — Scrim giữ màu cũ khi máy đổi sáng/tối lúc panel đang mở (edge-case-hunter): đúng, nhưng hiếm, mọi alert và form sheet cũng vậy; sửa phải thêm lớp route.
- `low` — Panel không chạy theo ngón tay (blind-hunter): đúng, đã nêu ở B5 và ghi trong Implementation Notes; vùng kéo chỉ là thanh 44 và lề đáy, sửa phải thêm hoạt ảnh.
- `low` — Trạng thái không có service chưa đồng bộ màu và lệch tâm (blind-hunter): như B14, không có service thì cũng không có phiên để vào S14.
- `low` — Icon lịch sử trông bấm được (blind-hunter): spec đã chốt "chưa bấm được tới 4.4"; sửa là đổi spec.

## Verification

**Commands** (từ `pak_manager/`):
- `flutter analyze --fatal-infos --fatal-warnings` -- expected: 0 issue
- `dart tool/check_imports.dart` -- expected: OK
- `NIX_SKIP_SODIUM_BUILD_HOOKS=1 flutter test` -- expected: chỉ còn lỗi của các test cần libsodium thật (15 lỗi trên máy Windows này, có từ 4.1)
- `flutter gen-l10n` rồi `git status` -- expected: file sinh khớp nguồn

**Manual checks:**
- So S14, S15 với mock ở sáng và tối; lướt mạnh bánh xe trên thiết bị thật (gộp vào 7.1).
