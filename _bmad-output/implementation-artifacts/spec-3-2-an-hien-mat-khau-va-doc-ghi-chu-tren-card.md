---
title: 'Story 3.2: Ẩn/hiện mật khẩu và đọc Ghi chú trên card'
type: 'feature'
created: '2026-12-08'
status: 'done'
route: 'dispatch'
review_loop_iteration: 0
baseline_commit: '90b2fafac0248001e858cc1654a5b6951258aca5'
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-3-context.md'
---

<frozen-after-approval reason="human-owned intent — do not modify unless human renegotiates">

## Intent

**Problem:** Card ở S7 luôn hiện `••••••••` và cắt Ghi chú ở 3 dòng: người dùng không xem được mật khẩu hay đọc hết Ghi chú. Chưa có `SecretText` dùng chung (AD-14) mà 3.3 và Epic 4 sẽ dùng lại, và trình đọc màn hình đọc mật khẩu ẩn thành chuỗi dấu chấm (`DW-3.1-9`).

**Approach:** Dựng `SecretText` trong `features/shared/` (không chọn, không kéo, không menu; biến thể mật khẩu tô màu theo loại ký tự, xuống dòng theo ký tự). Gắn nút mắt vào hàng Mật khẩu và bấm-để-mở-rộng vào Ghi chú. Trạng thái hiện/mở rộng giữ trong `CardsScreen` theo id card và bị xóa khi rời tab card. Khi khóa, `SessionGate` thay cả cây nên state này mất theo.

## Boundaries & Constraints

**Always:**
- Mọi chỗ hiển thị mật khẩu hoặc Ghi chú trên card dùng `SecretText`. Không dùng `SelectableText`/`EditableText`. Bọc trong `SelectionContainer.disabled` để `SelectionArea` tổ tiên cũng không chọn được.
- Phân loại ký tự theo rune: chữ số ASCII `0-9` → `pw-digit`; chữ cái Unicode (`\p{L}`, gồm cả chữ có dấu) → `pw-letter`; mọi thứ khác (ký hiệu, khoảng trắng) → `pw-symbol`. Font `PakTextStyles.passwordInline` (sans, không monospace). Chèn U+200B giữa các ký tự để xuống dòng theo ký tự, không ellipsis. Nhãn semantics là chuỗi gốc, không có U+200B.
- Icon mắt 22, vùng chạm `touchIcon` 44, màu `accent`, đứng ở mép phải hàng Mật khẩu (3.3 đặt Copy bên phải nó). Đang ẩn → `eye`, đang hiện → `eye_slash`. Nhãn trợ năng dùng lại `pwReveal`/`pwHide`.
- Mật khẩu ẩn mang nhãn trợ năng key mới `card.passwordHidden` ("Mật khẩu đang ẩn" / "Password hidden").
- Ghi chú chỉ nhận bấm khi thật sự vượt 3 dòng ở bề rộng hiện tại (đo bằng `TextPainter.didExceedMaxLines`). Ghi chú ≤ 3 dòng thì không có `onTap` và không có semantics nút.
- Rời tab card (index ≠ 0) thì mọi mật khẩu về ẩn và mọi Ghi chú về thu gọn. Màu resolve bằng `CupertinoDynamicColor.resolve` và có test `Brightness.dark`.

**Never:**
- Không làm Copy/toast/`ClipboardService` (3.3), search (3.4), menu ⋯ (3.5), password-display 24/600 của S14/S11 (Epic 4). `SecretText` chỉ cần nhận `style` để Epic 4 truyền `passwordDisplay`.
- Không lưu trạng thái hiện/mở rộng ra đĩa hay vào `VaultSession`. Không thêm package, không log nội dung card.
- Không sửa các chỗ dark mode cũ của `DW-2.4-3`, không làm cuộn-về-đầu khi bấm lại tab (mục hoãn từ 1.6).

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Hiện một card | 2 card, bấm mắt card A | A hiện password-inline tô màu, icon `eye_slash`; B vẫn `••••••••` | N/A |
| Ẩn lại | A đang hiện, bấm mắt | về `••••••••`, icon `eye` | N/A |
| Mật khẩu dài | 80 ký tự không khoảng trắng hay có `-` | xuống dòng theo ký tự, không `…`, chiều cao hàng giãn | N/A |
| Ký tự có dấu / khoảng trắng | `Pá 9!` | `P`,`á` letter; `9` digit; ` `,`!` symbol | N/A |
| Ghi chú dài | 5 dòng, bấm, bấm lại | mở hết 5 dòng; thu về 3 dòng + "…" | N/A |
| Ghi chú ngắn | 2 dòng, bấm | không đổi gì | N/A |
| Đổi tab | A hiện + Ghi chú mở, sang tab Cài đặt rồi về | A ẩn, Ghi chú thu gọn | N/A |
| Khóa | A đang hiện | không còn `SecretText` nào trong cây; mở khóa lại thấy A ẩn | N/A |
| Thêm card khi A đang hiện | lưu card mới qua S9 | A vẫn hiện (khóa state theo id) | N/A |

**Quyết định của người dùng (2026-12-08):** giữ một spec dù vượt ngưỡng token (`SecretText` + mắt + Ghi chú mở rộng trong cùng PR).

</frozen-after-approval>

## Code Map

Mọi đường dẫn dưới `pak_manager/`.

- `lib/features/cards/card_tile.dart` -- `CardTile` stateless; hàng Mật khẩu `Text(cardHiddenPassword)` L102-105, Ghi chú `Text` maxLines 3 L106-117; `_FieldRow` (nhãn trên, giá trị dưới) dùng lại. Thêm tham số `revealed`, `noteExpanded`, `onToggleReveal`, `onToggleNote`.
- `lib/features/cards/cards_screen.dart` -- `_CardsScreenState`: nơi giữ `Set<String>` id đã hiện / đã mở rộng; `itemBuilder` L127. Bỏ id không còn trong danh sách khi `cardsChanged`.
- `lib/features/shared/home_shell.dart` -- `_TabShell` L52-96, `CupertinoTabController` `_tabs`; tab 0 → `CardsScreen` L89. Truyền controller (hoặc `ValueListenable<int>`) cho `CardsScreen` để biết lúc rời tab.
- `lib/features/shared/secret_field.dart` -- mẫu nút mắt + `Semantics(container, button, excludeSemantics)` L138-158; không sửa.
- `lib/features/shared/theme/pak_colors.dart` -- `pwLetter`/`pwDigit`/`pwSymbol` L122-133 đã có cặp sáng/tối. `pak_text_styles.dart` `passwordInline` L95.
- `lib/l10n/app_vi.arb`, `app_en.arb` -- `pwReveal`/`pwHide` (L30-31) dùng lại; thêm `cardPasswordHidden`.
- `test/features/cards/cards_screen_test.dart` -- helper `_enter`, `_card`; test `fr17_ux_dr26_…` L86 kiểm `••••••••` (vẫn đúng). Khóa trong test: `tester.state<SessionGateState>(…).controller.lock()` (xem `card_form_sheet_test.dart` L474).
- `tool/check_imports.dart` -- features chỉ import `core/model|policy|search`: bộ phân loại ký tự đặt trong `features/shared/secret_text.dart`.

## Tasks & Acceptance

**Execution:**
- [x] `lib/features/shared/secret_text.dart` -- `SecretText` (chữ thường, `maxLines` tùy chọn + ellipsis) và `SecretText.password` (tô màu, U+200B, nhận `style`); hàm thuần `passwordCharKind(String rune)` → enum `{letter, digit, symbol}`; chặn chọn/kéo/menu -- AD-14, UX-DR25.
- [x] `lib/features/cards/card_tile.dart` -- hàng Mật khẩu: giá trị (ẩn: `SecretText('••••••••')` có nhãn `cardPasswordHidden`; hiện: `SecretText.password`) + nút mắt bên phải; Ghi chú `SecretText`, đo vượt 3 dòng bằng `LayoutBuilder` + `TextPainter`, bấm để mở/thu. Sửa doc class.
- [x] `lib/features/cards/cards_screen.dart` -- giữ state hiện/mở rộng theo id; nghe tab controller, xóa state khi index ≠ 0.
- [x] `lib/features/shared/home_shell.dart` -- truyền `_tabs` cho `CardsScreen`.
- [x] `lib/l10n/app_vi.arb`, `app_en.arb` -- `cardPasswordHidden`; chạy `flutter gen-l10n`.
- [x] `_bmad-output/planning-artifacts/ux-designs/ux-passwordmanager-2026-10-26/EXPERIENCE.md` -- thêm hàng microcopy `card.passwordHidden` nguồn `[A]`.
- [x] `test/features/shared/secret_text_test.dart` -- phân loại ký tự (ASCII, có dấu, khoảng trắng, emoji), màu sáng/tối từng loại, không `SelectableRegion`/`EditableText`, long-press không mở menu, semantics không chứa U+200B, xuống dòng không ellipsis.
- [x] `test/features/cards/cards_screen_test.dart` -- mỗi dòng của ma trận I/O, kể cả "khóa → `find.byType(SecretText)` findsNothing", icon + nhãn trợ năng, `Brightness.dark` cho mật khẩu đang hiện.
- [ ] `_bmad-output/implementation-artifacts/deferred-work.md` -- đóng `DW-3.1-9` bằng SHA commit.

**Acceptance Criteria:**
- Given card đang ẩn, when bấm mắt, then chỉ card đó hiện password-inline tô màu `pw-letter`/`pw-digit`/`pw-symbol` (đúng bản tối khi `Brightness.dark`) và icon đổi thành mắt gạch chéo.
- Given mật khẩu hoặc Ghi chú hiển thị qua `SecretText`, when bấm giữ hoặc kéo, then không có vùng chọn, không menu hệ thống, không kéo ra được.
- Given card có mật khẩu đang hiện, when app bị khóa, then cây UI không còn `SecretText` nào (AD-22).

## Implementation Notes

- Chèn U+200B và phân loại theo grapheme (`characters`), loại của grapheme là loại của rune đầu: không tách dấu kết hợp hay emoji ghép. Với chữ dựng sẵn thì kết quả trùng với phân loại theo rune.
- Nhãn trợ năng của mật khẩu ẩn gộp với nhãn hàng ("Mật khẩu / Mật khẩu đang ẩn") vì nhãn và giá trị chung một node.
- Ghi chú bấm được dùng `Semantics(button, expanded)` bên ngoài và `GestureDetector(excludeFromSemantics: true)`, vì để hai `onTap` thì node bị tách và mất cờ nút.
- `cardsTabIndex` khai báo trong `cards_screen.dart`, `home_shell.dart` dùng lại.

## Spec Change Log

## Review Triage Log

Vòng 1 (2026-12-08), diff `90b2faf..` worktree. B = blind-hunter, E = edge-case-hunter, V = verification-gap.

| # | Nguồn | Phát hiện | Verdict | Bằng chứng | Route |
|---|-------|-----------|---------|------------|-------|
| 1 | V1 | Đo vượt 3 dòng theo `textScaler`/`boldText` không có test; bỏ hai dòng đó vẫn xanh | medium | Lớp V đã kiểm (đột biến); app kẹp cỡ chữ tới 1.3 nên là trường hợp thật | patch |
| 2 | V-other | `didUpdateWidget` đổi controller và `_pruneMissing` không có test | low | Controller trong `_HomeShellState` không đổi; chưa có đường xóa card trước 3.5 | reject |
| 3 | V-other | Comment test long-press nói quá điều test chứng minh | low | Không có `SelectionArea` tổ tiên thì `Text` không bao giờ mở toolbar; sửa chữ là đủ | patch |
| 4 | B1 | `DW-3.1-9` chưa đóng | false | Task cố ý chờ SHA commit, đóng ở bước commit như 3.1 | reject |
| 5 | B2 | spec `in-review`, sprint-status `in-progress` | false | Bước trình bày của workflow đồng bộ sprint-status | reject |
| 6 | B3, E3 | `find.text(a.password)` sau khóa không bao giờ hỏng vì bản hiện chèn U+200B | low | `Text.rich` có plain text chứa U+200B nên không khớp chuỗi gốc; vẫn còn kiểm `SecretText` findsNothing | patch |
| 7 | B4 | Trình đọc màn hình đọc mật khẩu đang hiện như từ, không đánh vần | low | EXPERIENCE.md:325-333 không đặt sàn trợ năng; sửa cần `attributedLabel` (thêm nhánh) | reject |
| 8 | B5, E2 | Emoji keycap `1️⃣` tô `pw-digit` | low | Lấy loại theo rune đầu của grapheme; emoji trong mật khẩu hiếm, sửa phải thêm nhánh | reject |
| 9 | B6 | `SecretText.password(style: null)` mất font mặc định | low | Không nơi gọi nào truyền `null`; Epic 4 truyền `passwordDisplay` | reject |
| 10 | B7 | Test có U+200B và dấu kết hợp vô hình; `RegExp(a.password)` không escape | low | Sửa trực tiếp bằng `secretTextBreak`, `'́'`, `RegExp.escape` | patch |
| 11 | B8 | Không test bỏ id card đã xóa | low | Trùng #2 | reject |
| 12 | B9 | Vào nền trong thời gian chờ khóa thì mật khẩu vẫn hiện, lộ ở ảnh đa nhiệm | false | NFR-10 chấp nhận rủi ro ảnh đa nhiệm; AC chỉ đòi reset khi đổi tab hoặc khóa | reject |
| 13 | B10 | `cardsTabIndex` đặt ở `cards_screen.dart`, shell vẫn dùng `1`/`_` | low | `home_shell.dart` dùng chính hằng đó nên không lệch; không nêu được nơi sẽ hỏng | reject |
| 14 | B11 | Tên test thiếu id (`fr33`, `ux_dr12`, `ad14`) | low | Quy ước AGENTS.md; đổi tên trực tiếp | patch |
| 15 | B12 | Không có test FR-64 ở mức card (bấm giữ mật khẩu/Ghi chú trên `CardTile`) | low | AC 2 viết cho card; Ghi chú bọc `GestureDetector` riêng | patch |
| 16 | E1 | Ghi chú có dòng trống cuối (`a\nb\nc\n`) bị coi là vượt 3 dòng; mở rộng không thêm gì | low | `TextPainter` đếm dòng rỗng cuối; người dùng dễ bấm Enter cuối Ghi chú; sửa bằng `trimRight()` | patch |

Đã sửa (vòng 1): `_NoteText` đo và hiện `note.trimRight()`; thêm `onLongPress` rỗng cho vùng bấm Ghi chú, vì test FR-64 mới cho thấy bấm giữ rồi thả vẫn mở rộng Ghi chú. Test mới: `fr17_ux_dr26_trailing_blank_lines_do_not_make_note_tappable`, `fr17_ux_dr26_note_overflow_respects_text_scale`, `fr64_ad14_card_long_press_on_secrets_has_no_selection_or_menu`, và `fr17_ux_dr26_note_overflow_respects_bold_text` (file riêng `card_note_bold_text_test.dart`, nạp Roboto từ cache SDK vì font thử mặc định rộng như nhau ở mọi độ đậm). Mỗi test được kiểm bằng đột biến: bỏ dòng sửa tương ứng thì test hỏng. Đã sửa finder của test khóa, bỏ ký tự vô hình, thêm `RegExp.escape` và đổi tên test cho đủ id.

## Design Notes

Đặt state ở `CardsScreen` thay vì `StatefulWidget` của từng tile: một nơi xóa khi rời tab, và state không phụ thuộc việc `ListView` gỡ tile khi cuộn khuất. `CupertinoTabScaffold` giữ tab 0 sống (offstage) khi sang tab khác, nên phải xóa lúc *rời* tab chứ không đợi lúc quay lại. Cách này cũng không để bản rõ nằm trong cây offstage.

U+200B: Flutter chỉ ngắt dòng ở ranh giới từ, nên `Fake-Pass-2` sẽ ngắt ở `-`. Chèn U+200B giữa mọi ký tự thì mỗi ký tự đều là điểm ngắt, giống hành vi "xuống dòng theo ký tự" của UX.

## Verification

**Commands:**
- `flutter gen-l10n` (từ `pak_manager/`) -- expected: không còn diff sau commit.
- `flutter analyze --fatal-infos --fatal-warnings` -- expected: không lỗi.
- `dart run tool/check_imports.dart` -- expected: không vi phạm.
- `flutter test` -- expected: xanh toàn bộ.

**Manual checks (if no CLI):**
- Nếu có thiết bị: `flutter run --flavor dev`, hiện mật khẩu một card, đổi tab rồi quay lại: đã ẩn.
