---
title: 'Story 3.5: Sửa và xóa card'
type: 'feature'
created: '2026-12-25'
status: 'done'
baseline_commit: 'ef1cf0e5a07d684bd7bf81b6c12eb33a0fd0a99d'
route: 'dispatch'
review_loop_iteration: 0
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-3-context.md'
---

<frozen-after-approval reason="human-owned intent — do not modify unless human renegotiates">

## Intent

**Problem:** Nút ⋯ trên card chưa làm gì, nên người dùng không sửa được thông tin sai và không xóa được card cũ (FR-23, FR-24, FR-25).

**Approach:** ⋯ mở popup-menu S8 "Sửa" / "Xóa". "Sửa" mở S10, dùng lại form S9 với dữ liệu điền sẵn. "Xóa" hỏi S13 rồi gỡ card bằng một lần ghi `cards`.

## Boundaries & Constraints

**Always:**
- Menu, sheet, dialog đều mở qua `ModalPresenter` (AD-23). S8 theo UX-DR15: phẳng, viền 1px `border`, bo 10, rộng 220, hàng 44, chỉ chữ, không scrim, hai mục cùng màu `ink-primary`.
- Sửa giữ nguyên id và `createdAt`. Xóa là method của `VaultSession`, chạy trong hàng đợi, trả sealed result; RAM chỉ đổi sau khi ghi đĩa xong (AD-3, AD-7).
- Quyết định của người dùng (2026-12-25): xóa lỗi thì báo bằng alert "Không xóa được card. Hãy thử lại."; card vừa lưu không khớp từ khóa thì xóa từ khóa (thay đổi UX-DR46, đóng `DW-3.4-1`).
- Không dùng màu đỏ. UI mới có test `Appearance.dark` so màu chữ.

**Never:** bản nháp (3.6), "Tạo mật khẩu" (Epic 4), dấu ✓ trong menu (Epic 5), vuốt để xóa, hoàn tác, toast khi lưu hay xóa.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Mở S8 | Bấm ⋯ | Menu ngay dưới nút, mép phải trùng mép phải card | Không đủ chỗ phía dưới: mở phía trên nút |
| Đóng S8 | Bấm ra ngoài hoặc Back | Chỉ đóng menu; cú bấm không lọt xuống dưới | N/A |
| Mở S8 khi bàn phím mở | Ô tìm kiếm đang focus | Bàn phím đóng và không tự bật lại; menu vẫn sát nút | N/A |
| Sửa rồi Lưu | Đổi field, đủ 3 ô bắt buộc | Một lần ghi, sheet đóng, card giữ vị trí | Như S9: `card.saveFailed`, giữ dữ liệu, Lưu lại được |
| Lưu khi không đổi gì | S10 vừa mở | Đóng sheet, không ghi đĩa | N/A |
| Lưu khi đang tìm (S9, S10) | Tiêu đề vừa lưu không khớp từ khóa | Xóa từ khóa, hiện cả danh sách; khớp thì giữ từ khóa | N/A |
| Hủy, vuốt, Back ở S10 | So với giá trị ban đầu | Giống: đóng ngay. Khác: hiện S12 | N/A |
| Xác nhận xóa | "Xóa" ở S13 | Một lần ghi, card biến mất, dọn trạng thái hiện/mở rộng | Ghi lỗi: card còn nguyên, alert một nút "OK" `card.deleteFailed` |
| Hủy xóa | "Hủy" hoặc Back ở S13 | Dialog đóng, không ghi | N/A |
| Bấm lặp khi luồng ⋯ chưa xong | ⋯ hoặc FAB | Bỏ qua, không mở modal thứ hai | N/A |
| Khóa giữa chừng | S8, S10 hoặc S13 đang mở | Mọi modal biến mất, không ghi | `SessionLocked`, không I/O |

</frozen-after-approval>

## Code Map

Đường dẫn tính từ `pak_manager/`.

- `lib/services/vault_session.dart` -- `upsertCard` đã giữ `createdAt` khi trùng id: dùng nguyên cho S10. Thêm `deleteCard(id)` cạnh nó, cùng mẫu với `run`, `store.write`, `isLocked`, `cardsChanged`.
- `lib/features/cards/card_form_sheet.dart` -- form S9; `_dirty` đang so với rỗng, tiêu đề cứng `cardNewTitle`.
- `lib/features/cards/card_tile.dart` -- nút `card.more` đang bọc `ExcludeSemantics`, `_openMenu` rỗng.
- `lib/features/cards/cards_screen.dart` -- `_openNewCard`, `_formOpen`, `_searchFocus`; `_pruneMissing` đã dọn id của card bị xóa.
- `lib/features/shared/modal_presenter.dart` -- `showSheet`, `showAlert` (`dismissible`: Back trả `null`); chưa có popup. Không đổi hành vi hiện có.
- `lib/features/shared/pak_alert_dialog.dart` -- dùng nguyên cho S13.
- `test/support/account_fakes.dart` (`FakeCardStore`), `test/support/text_colors.dart` (`renderedTextColor`) -- dùng lại.

## Tasks & Acceptance

**Execution:**
- [x] `lib/services/vault_session.dart` -- thêm `deleteCard` và `CardDeleteResult` (đã xóa / lỗi); id không còn thì coi như đã xóa, không ghi -- một lần ghi, không ném
- [x] `lib/l10n/app_vi.arb`, `app_en.arb` -- thêm menu Sửa/Xóa, `cardEditTitle`, `cardDeleteTitle(title)`, `cardDeleteBody`, nút Xóa, `cardDeleteFailed` (EN "Couldn't delete the card. Please try again."), nút OK, nhãn trợ năng của ⋯ (`card.more`: "Thao tác khác" / "More actions"); chạy `flutter gen-l10n`
- [x] `lib/features/shared/popup_menu.dart` (mới), `modal_presenter.dart` -- widget popup-menu dùng chung và `showPopupMenu`; không tính tầng sheet -- Epic 5 dùng lại cho S19
- [x] `lib/features/cards/card_form_sheet.dart` -- nhận card ban đầu tùy chọn: điền sẵn, tiêu đề S10, `_dirty` so với giá trị ban đầu
- [x] `lib/features/cards/card_tile.dart` -- `onMore` kèm vị trí nút; nút có node trợ năng riêng như nút mắt
- [x] `lib/features/cards/cards_screen.dart` -- luồng S8 → S10 / S13 → `deleteCard`, một cờ chặn chung với FAB; xóa từ khóa khi card vừa lưu không khớp; tiêu đề quá dài trong S13 cắt bằng "…" để dialog không tràn
- [x] `test/services/vault_session_test.dart`, `account_service_test.dart` -- xóa: một lần ghi, ghi lỗi, sau khóa, khóa lúc đang ghi, mở khóa lại không còn card
- [x] `test/features/shared/modal_presenter_test.dart`, `test/features/cards/card_menu_test.dart` (mới), `card_form_sheet_test.dart` -- phủ ma trận, hình học và màu tối của S8, S10, S13
- [x] `EXPERIENCE.md`, `epics.md`, `deferred-work.md` -- thêm key microcopy và alert mới; sửa UX-DR46 theo quyết định; đóng `DW-3.4-1`

**Acceptance Criteria:**
- Given card đang hiện, when mở S8, then có "Sửa" trên "Xóa" cùng màu chữ, trình đọc màn hình kích hoạt được ⋯ và cả hai mục.
- Given S8, when chọn "Xóa", then S13 có tiêu đề `card.delete.title` kèm tên card, thân `card.delete.body`, "Hủy" trái đậm, "Xóa" phải, cả hai màu accent.

## Implementation Notes

- Nhánh `feat/3-5-sua-xoa-card` tách từ `feat/3-4-tim-card-theo-tieu-de` (chưa merge) theo quyết định của người dùng; PR 3.5 merge sau PR 3.4.
- Menu S8 đọc lại vị trí nút sau mỗi khung hình, nên vẫn bám nút khi bàn phím đóng làm danh sách giãn ra.
- S10 lưu lỗi rồi gõ lại như cũ và bấm "Lưu" thì vẫn ghi, vì không chắc file trên đĩa còn là bản cũ (`DW-3.5-1`).
- Xóa từ khóa sau khi lưu thì danh sách về đầu; card cũ vừa sửa có thể nằm ngoài màn hình nếu danh sách dài.
- Kiểm cục bộ (Windows, 2026-12-25): analyze 0 issue; `check_imports` OK; `flutter test` 1076 pass, 18 skip, 9 lỗi đều ở các file cần libsodium thật (đã có từ trước). `fr25_ad07_deleted_card_is_gone_after_unlock` nằm trong nhóm này, chờ CI. Chưa thử trên máy thật.

## Spec Change Log

## Review Triage Log

Vòng 1 (2026-12-25), diff worktree so với `ef1cf0e` (không gồm spec). B = blind-hunter, E = edge-case-hunter, V = verification-gap.

| # | Phát hiện | Verdict | Bằng chứng | Route |
|---|-----------|---------|------------|-------|
| B1, V5 | Sửa tiêu đề làm mất khớp: từ khóa bị xóa và danh sách về đầu, card cũ có thể nằm ngoài màn hình | low | Đúng: `_onSearchChanged` gọi `jumpTo(0)`. Ma trận chỉ đòi "hiện cả danh sách"; cần vault dài và vừa đổi tên card đang lọc. Cuộn tới card trong danh sách lazy có chiều cao khác nhau cần thêm cơ chế | reject |
| B2, E2 | Lưu lỗi rồi Hủy: nếu lỗi xảy ra sau `rename` thì bản sửa đã bỏ lại hiện ra ở lần mở khóa sau | medium | Đúng theo `AtomicWriteError.io`: lỗi sau `rename` thì file đích đã mang bytes mới; `_VaultCardStore.write` gộp thành `CardWriteFailure`. Có từ story 3.1 (S9 cũng vậy) | defer (`DW-3.5-1`) |
| B3, E1 | Xóa báo lỗi nhưng card biến mất ở lần mở khóa sau | low | Cùng nguyên nhân với B2; người dùng vốn muốn xóa | defer (`DW-3.5-1`) |
| B4 | Menu không tính vùng an toàn ngang, doc comment nói có | low | Điện thoại khóa dọc, menu căn theo card nên không chạm mép; chỉ comment sai | patch (comment) |
| B5 | Mọi nút ⋯ cùng nhãn trợ năng | low | Cùng quy ước với nút mắt và Copy; S13 nêu tên card trước khi xóa; nhãn đã duyệt trong spec | reject |
| B6 | Mật khẩu đang hiện vẫn hiện sau khi sửa | false | Spine: trạng thái hiện thuộc "lượt vào tab", chỉ mất khi rời tab hoặc khóa; người dùng đã tự bật | reject |
| B7 | Không có phản hồi trong lúc ghi xóa | low | Một lần ghi file nhỏ; thêm trạng thái bận là phức tạp thừa | reject |
| B8 | Test bấm đúp quá lỏng | low | Chấp nhận 0 menu rồi tự mở lại | patch |
| B9, V2 | Xóa card khi đang tìm, và xóa card cuối cùng, chưa có test | medium | Mutant xóa từ khóa sau khi xóa card vẫn xanh | patch |
| B10 | Khóa khi đang ghi xóa chưa test ở UI | medium | Chỉ có test ở service | patch |
| B11 | EXPERIENCE thiếu "mở phía trên nút" và cắt tiêu đề S13 | low | Đúng; popup-menu sẽ dùng lại ở S19 | patch |
| B12 | S13 mơ hồ khi hai card trùng tên | low | Tiêu đề và thân đúng `card.delete.*` trong epics; người dùng vừa bấm ⋯ trên chính card đó | reject |
| B13 | Diff thiếu spec, trạng thái lệch | false | Spec cố ý không đưa vào diff review; trạng thái đồng bộ ở bước cuối | reject |
| V1 | Vùng an toàn dưới và kẹp trong màn hình của menu không có test | medium | Hai mutant sống | patch |
| V3 | Tên menu cho trình đọc màn hình không có test | medium | Mutant sống | patch |
| V4 | Hairline giữa hai mục không có test | low | Mutant sống | patch |
| V6 | Test nói "hoặc Hủy" nhưng không bấm Hủy | low | Đúng ở `card_menu_test.dart` | patch |

## Verification

**Commands** (từ `pak_manager/`):
- `flutter gen-l10n` -- expected: diff chỉ gồm key mới
- `flutter analyze --fatal-infos --fatal-warnings` -- expected: 0 issue
- `dart run tool/check_imports.dart` -- expected: exit 0
- `NIX_SKIP_SODIUM_BUILD_HOOKS=1 flutter test` -- expected: chỉ lỗi ở các file cần libsodium thật (đã có từ 3.4), chờ CI

### Review Findings

Vòng 2 (2026-12-25), diff `ef1cf0e..49f7d6f` (không gồm spec). 4 lớp: blind-hunter, edge-case-hunter, verification-gap, acceptance-auditor; 21 phát hiện. Không có vi phạm AC.

- [x] [Review][Patch] (medium, verification-gap) Chưa có test cho việc danh sách về đầu khi từ khóa bị xóa sau lúc lưu card mới: thay `_onSearchChanged('')` bằng `setState(() {})` thì mọi test vẫn xanh, còn card mới nằm ngoài màn hình (triệu chứng của `DW-3.4-1`) [pak_manager/lib/features/cards/cards_screen.dart:265]
- [x] [Review][Patch] (low, acceptance-auditor) Test xóa card không kiểm việc dọn trạng thái mở rộng Ghi chú: card trong test có `note` rỗng, bỏ `_expandedNotes.retainAll(ids)` vẫn xanh [pak_manager/test/features/cards/card_menu_test.dart:550]
- [x] [Review][Patch] (low, acceptance-auditor) "Back = OK" ở alert `card.deleteFailed` (EXPERIENCE.md) chưa có test [pak_manager/test/features/cards/card_menu_test.dart:606]
- [x] [Review][Patch] (low, blind-hunter) Test menu bám nút khi bàn phím đóng chấp nhận cả phía trên lẫn phía dưới nút, nên không bắt được cú nhảy mà comment `viewPadding` nói là tránh [pak_manager/test/features/cards/card_menu_test.dart:353]
- [x] [Review][Patch] (low, blind-hunter) UX-DR15 chỉ ghi "mở ngay dưới nút/hàng", thiếu trường hợp mở phía trên mà EXPERIENCE.md và test `ux_dr15_menu_opens_above_button…` đã có [_bmad-output/planning-artifacts/epics.md:239]
- [x] [Review][Patch] (low, blind-hunter) Test chép lại `_listPosition` và `_screen` đã có trong cùng file [pak_manager/test/features/cards/card_menu_test.dart:332]
- [x] [Review][Defer] (medium, blind-hunter) Sau khi lưu lỗi, trả nội dung về như cũ rồi bấm Hủy thì form đóng ngay, không ghi lại; tài liệu cũng nói "card còn nguyên" cả khi lỗi xảy ra sau `rename` [pak_manager/lib/features/cards/card_form_sheet.dart:104] — deferred: cùng nguyên nhân với `DW-3.5-1`, có từ story 3.1
- [x] [Review][Defer] (low, acceptance-auditor) Luật xóa từ khóa khi card vừa lưu không khớp chưa có trong ngữ cảnh epic 3 [_bmad-output/implementation-artifacts/epic-3-context.md] — deferred: file ngữ cảnh cho agent, cập nhật trước story 3.6 (`DW-3.5-2`)

Rejected:

- low (blind-hunter, edge-case-hunter) Card cũ vừa sửa có thể nằm ngoài màn hình sau khi xóa từ khóa: đã xét ở B1/V5; cuộn tới card trong danh sách lazy cần thêm cơ chế.
- low (edge-case-hunter) Kích hoạt một mục S8 hai lần trước khung hình kế tiếp thì pop nhầm route: route đang đóng bỏ qua sự kiện từ khung hình kế tiếp (`IgnorePointer`), nên cần hai lần kích hoạt trong một khung hình qua trình đọc màn hình hoặc bàn phím; sửa phải thêm guard.
- low (edge-case-hunter) Như trên với nút S13: cùng lý do.
- low (blind-hunter) S13 không phân biệt hai card trùng tên: đã xét ở B12; chữ đúng theo đặc tả.
- low (blind-hunter) Mọi nút ⋯ cùng nhãn trợ năng: đã xét ở B5; nhãn đã duyệt trong spec.
- low (blind-hunter) Không có phản hồi trong lúc ghi xóa: đã xét ở B7; một lần ghi file nhỏ.
- low (blind-hunter) Thiếu test khóa khi S10 có thay đổi kèm S12, và khi đang ghi sửa: khóa thay cả cây UI; việc gỡ sheet và alert đã có test với S10, S13, còn khóa lúc đang ghi `upsertCard` đã có test ở service.
- false (blind-hunter) Popup-menu tràn màn hình: S8 cao khoảng 90, S19 bốn hàng khoảng 180, cỡ chữ bị chặn ở 1.3; không màn hình điện thoại nào thiếu chỗ.
- false (blind-hunter) S13 tràn khi cỡ chữ lớn: `PakApp` chặn cỡ chữ ở 1.3, 60 ký tự rộng nhất chiếm khoảng 6 dòng, dưới 200 pt.
- false (blind-hunter) `deleteCard` mất lý do vượt trần: trần ghi bằng trần đọc lúc mở khóa, danh sách bớt một card luôn nhỏ hơn danh sách đã đọc hoặc đã ghi được.
- low (acceptance-auditor) Trạng thái spec `done` lệch với sprint-status `review`: việc sổ sách, đồng bộ ở bước cuối của review.

Đã sửa cả 6 mục patch (2026-12-25), chỉ đụng test và `epics.md`: thêm 4 test (`fr19_fr21_ux_dr46_cleared_query_shows_new_card_at_top`, `ux_dr15_menu_stays_below_button_while_keyboard_closes`, `fr17_fr25_delete_forgets_expanded_note`, `fr25_ux_dr50_back_closes_delete_failed_alert`). Ba mutant (bỏ `jumpTo(0)`, bỏ `_expandedNotes.retainAll`, tính bàn phím vào chỗ trống của menu) đều bị test mới bắt. Kiểm cục bộ (Windows): analyze 0 issue; `flutter test` 1080 pass, 18 skip, 9 lỗi ở các file cần libsodium thật như trước. Chưa xác nhận CI.
