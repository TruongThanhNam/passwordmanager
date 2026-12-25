---
title: 'Story 3.6: Bản nháp tự lưu và khôi phục sau khi khóa'
type: 'feature'
created: '2026-12-25'
status: 'done'
baseline_commit: 'c2503696be5e1b69a8d6a96853dd74321d15632c'
route: 'dispatch'
review_loop_iteration: 0
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-3-context.md'
---

<frozen-after-approval reason="human-owned intent — do not modify unless human renegotiates">

## Intent

**Problem:** Đang gõ dở form card mà app bị khóa hoặc bị OS tắt thì mất hết những gì đã gõ (FR-26).

**Approach:** Mỗi thay đổi ở S9/S10 được `VaultSession` tự lưu vào `vault/draft` đã mã hóa. Lần đăng nhập sau hỏi S6 trước khi hiện danh sách, "Tiếp tục" mở lại đúng form với dữ liệu nháp.

## Boundaries & Constraints

**Always:**
- Schema và associated data đúng AD-20, chỉ `VaultFileCodec` encode/decode. Mọi lần ghi, xóa `draft` chạy trong hàng đợi của phiên, cùng trần kích thước với `cards`.
- Tối đa một bản nháp. Đĩa có nội dung mới nhất chậm nhất 500 ms sau thay đổi, kể cả khi gõ liên tục.
- Khóa: flush (ghi hoặc xóa đang chờ) xong rồi mới hủy DEK. Widget không ghi hay hủy bản nháp trong `dispose()`.
- Lưu và hủy bản nháp đều im lặng; ghi nháp lỗi không báo, không chặn form hay việc khóa.
- S6 theo UX-DR44: "Bỏ bản nháp" trái, "Tiếp tục" phải đậm; nền là khung S7 chưa có danh sách lẫn empty-state.
- Bản nháp là bản rõ (AD-22): che `toString()`, bỏ tham chiếu khi khóa.
- Quyết định của người dùng (2026-12-25): file `draft` hỏng thì bỏ qua, vào vault bình thường (ngoại lệ của AD-20); bản nháp cũ chỉ bị thay khi form mới có thay đổi đầu tiên.

**Never:** khôi phục sheet tạo mật khẩu (Epic 4), chỉ báo "đã lưu nháp", nhiều bản nháp, đổi schema `cards`, sửa `DW-3.5-1`.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|----------|--------------|---------------------------|----------------|
| Gõ trong form | Field khác giá trị ban đầu | Ghi `draft` trong ≤ 500 ms, gộp các lần gõ | Ghi lỗi: thử lại ở thay đổi kế hoặc lúc khóa |
| Trả form về giá trị ban đầu | Có bản nháp của form | Bản nháp bị hủy | N/A |
| Khóa khi chưa flush | Tự khóa, hết phiên, Khóa Vault | `draft` mang nội dung cuối, rồi mới khóa | Lỗi: vẫn khóa |
| Lưu thành công | `create` hoặc `edit` | Ghi `cards`, rồi xóa `draft` trong cùng thao tác | Xóa lỗi: vẫn là đã lưu |
| Lưu lỗi | `cards` không ghi được | Form giữ dữ liệu, bản nháp còn | Như 3.1 |
| Bỏ thay đổi ở S12 | Form có thay đổi | Xóa bản nháp, kể cả khi khóa ngay sau đó | N/A |
| Đăng nhập có bản nháp | Bản nháp hợp lệ | S6; "Tiếp tục" mở S9 hoặc S10 có dữ liệu nháp, form tính là đã thay đổi | N/A |
| Bỏ hoặc Back ở S6 | S6 đang mở | "Bỏ bản nháp" xóa. Back giữ, lần đăng nhập sau hỏi lại. Cả hai: hiện danh sách | N/A |
| Bản nháp thừa | `create` mà card đã có; `edit` mà card không còn hoặc nội dung giống hệt card | Không hỏi, xóa `draft` | N/A |
| Nháp hỏng | `draft` không giải mã được, vượt trần, `v` lạ | Mở khóa thành công, không hỏi; file để nguyên tới khi bản nháp mới ghi đè | Không bao giờ `corrupt` |
| Back ở S6 rồi mở form khác | Đóng form khi chưa đổi gì | Bản nháp cũ còn. Đổi field đầu tiên thì bị thay | N/A |
| Khóa khi S6 đang mở | Bản nháp còn | S6 biến mất, đăng nhập lại thì hỏi lại | N/A |

</frozen-after-approval>

## Code Map

Đường dẫn tính từ `pak_manager/`.

- `lib/services/vault_session.dart` -- hàng đợi `run`, `upsertCard`, `CardStorePort`, `lock`; thêm trạng thái bản nháp ở đây
- `lib/services/session_controller.dart` -- `_runLock` gọi hook `flushDraft` trước `holdQueue`; hook chưa nhận phiên nên chưa nối được
- `lib/services/account_service.dart` -- `_unlock` (đọc file bằng `_readCapped`, dựng phiên), `_VaultCardStore` (trần, writer)
- `lib/core/format/vault_file_codec.dart` -- `_encrypt`/`_decrypt` đang gắn với dạng danh sách
- `lib/core/io/pak_paths.dart` -- `draftFile` đã có; không sửa
- `lib/features/cards/card_form_sheet.dart` -- `_changed`, `_dirty` (so với `initial`)
- `lib/features/cards/cards_screen.dart` -- `_showForm`, `_runFlow`, vùng danh sách; giữ luật xóa từ khóa khi card vừa lưu không khớp
- `lib/features/shared/modal_presenter.dart`, `pak_alert_dialog.dart` -- `showAlert`: Back trả `null`; dùng nguyên
- `tool/fixtures/gen_vault_v1.dart`, `test/core/vault_fixture.dart` -- fixture vault
- `test/support/account_fakes.dart` -- `FakeCardStore`, `fakeSession`, `pumpGateApp`

## Tasks & Acceptance

**Execution:**
- [x] `lib/core/model/card_draft.dart` (mới) -- `CardDraft` bất biến, `mode` create/edit, che `toString()`
- [x] `lib/core/format/vault_file_codec.dart` -- `encodeDraft`/`decodeDraft`, cùng luật id, thời gian, không ném
- [x] `tool/fixtures/gen_vault_v1.dart`, `test/fixtures/vault/v1/`, codec test -- thêm fixture `draft`, golden hai chiều; các file fixture cũ giữ nguyên byte
- [x] `lib/services/vault_session.dart` -- `updateDraft`, `discardDraft`, `readDraft`, `flushDraft`; debounce không lùi hạn khi gõ tiếp; `upsertCard` xóa bản nháp cùng `cardId` sau khi ghi xong
- [x] `lib/services/account_service.dart` -- cổng ghi/xóa `draft`; đọc và lọc bản nháp thừa khi mở khóa
- [x] `lib/services/session_controller.dart` -- hook `flushDraft` nhận phiên, mặc định gọi `VaultSession.flushDraft`
- [x] `lib/l10n/app_vi.arb`, `app_en.arb` -- `draft.*` theo EXPERIENCE.md; chạy `flutter gen-l10n`
- [x] `lib/features/cards/card_form_sheet.dart`, `cards_screen.dart` -- báo thay đổi cho phiên, nhận bản nháp để điền sẵn, luồng S6, ẩn vùng danh sách tới khi S6 đóng, hủy bản nháp khi form đóng mà không lưu
- [x] `test/services/`, `test/features/cards/card_draft_test.dart` (mới) -- phủ ma trận; S6 có test `Appearance.dark`; cập nhật fake
- [x] `_bmad-output/` -- ghi quyết định vào spine, `epics.md`, EXPERIENCE.md; đóng `DW-3.5-2`

**Acceptance Criteria:**
- Given form đang gõ dở, when khóa rồi đăng nhập lại và chọn "Tiếp tục" rồi "Lưu", then có đúng một card với nội dung đã gõ và lần đăng nhập sau không hỏi S6.
- Given app chết giữa lúc ghi `cards` và xóa `draft`, when đăng nhập lại, then không có card trùng và không hỏi S6.
- Given phiên đã khóa, when gọi các method bản nháp, then không có I/O và không ném.

## Implementation Notes

- Debounce 300 ms tính từ thay đổi đầu tiên chưa ghi; phần còn lại của 500 ms dành cho lần ghi.
- `upsertCard` ghi bản nháp đang chờ trước `cards`. Không có bước này, app chết giữa ghi `cards` và xóa `draft` khi sửa card sẽ để lại bản nháp cũ hơn card, và S6 vẫn hỏi.
- `updateDraft` nhận từng field thay vì `CardDraft`: `updatedAt` do phiên đóng dấu, features không có đồng hồ.
- `DW-3.5-2` ghi "chờ SHA commit", vì AGENTS.md đòi SHA để chuyển `done`.
- Nhánh `feat/3-6-ban-nhap-tu-luu` tách từ `origin/feat/3-5-sua-xoa-card` (chưa merge) theo quyết định của người dùng; PR 3.6 merge sau PR 3.5.
- Sau review: vào nền thì flush bản nháp; xóa card thì xóa luôn bản nháp cùng `cardId`.
- Kiểm cục bộ (Windows, 2026-12-25): analyze 0 issue; `check_imports` OK; `flutter test` 1125 pass, 18 skip, 9 lỗi đều ở các file cần libsodium thật (có từ trước). Golden `draft`, test mở khóa thật (gồm hai dòng "Bản nháp thừa", "Nháp hỏng" của ma trận) và việc script tái tạo fixture chờ CI. Chưa thử trên máy thật.

## Spec Change Log

## Review Triage Log

Vòng 1 (2026-12-25), diff worktree so với `c250369` (không gồm spec). B = blind-hunter, E = edge-case-hunter, V = verification-gap.

| # | Phát hiện | Verdict | Bằng chứng | Route |
|---|-----------|---------|------------|-------|
| B1, E1 | Lưu card mới báo lỗi nhưng `cards` đã lên đĩa, gõ tiếp rồi khóa: bản nháp mới hơn bị bỏ không hỏi | medium | Đúng: `isRedundantFor` với `create` chỉ xét id. Gốc là `DW-3.5-1` (có từ 3.1); luật bỏ nháp theo AD-7 và ma trận | defer (`DW-3.6-1`) |
| B2, E2, E5 | Ghi nháp trước `cards` lỗi, `cards` ghi được, rồi app chết: nháp cũ hơn còn trên đĩa | low | Đúng, nhưng cần ghi lỗi rồi app chết ngay trong cùng thao tác; sửa phải thêm nhánh. Chữ "luôn" ở AD-7 nói quá | patch (chỉ câu chữ) |
| B3 | Ghi nháp lỗi hoặc vượt trần thì nháp cũ còn trên đĩa | low | Đúng khi đĩa lỗi tới tận lúc khóa hoặc nháp trên 16 MiB; ghi lỗi im lặng là quyết định của spec | reject |
| B4 | Không có timer thử lại sau khi ghi lỗi | false | Đúng thiết kế: ma trận ghi "thử lại ở thay đổi kế hoặc lúc khóa" | reject |
| B5, E4 | Vào nền không flush, OS dừng app trước hạn 300 ms thì mất chữ cuối | low | Đúng: `flushDraft` chỉ chạy lúc khóa. Cửa sổ hẹp nhưng đúng mục tiêu FR-26 và sửa bằng một lời gọi | patch |
| B6, E3 | Xóa card không xóa bản nháp sửa của nó | low | Đúng: sau Back ở S6 rồi xóa card, nội dung card còn (mã hóa) trong `vault/draft` tới lần mở khóa sau | patch |
| B7 | Chưa xem lại thời điểm lấy `createdAt` | low | Op chỉ chờ sau tối đa một lần ghi nháp, lệch vài ms, không đổi thứ tự card. Giữ nguyên | reject |
| B8 | `epics.md` thiếu thứ tự ghi mới | low | Đúng: dòng AD-7 chưa có | patch |
| B9 | `updateDraft` có lời gọi có thể ném | false | `nowUtcMs` là `DateTime.now()`, không ném | reject |
| B10 | Không có test cửa sổ crash với file thật | low | `fr26_ad07_redundant_draft_*` dựng đúng trạng thái đĩa đó rồi `unlock` thật; phần I/O lỗi gộp vào V2 | reject |
| B11 | Test từ khóa tìm kiếm dựng trạng thái người dùng không tới được | low | Đúng: từ khóa luôn rỗng khi S6 hiện; luật đã có test ở S9, S10 | patch (bỏ test) |
| B12 | Thay nháp cũ qua "Sửa" chưa có test | low | Đúng | patch |
| B13 | Mã hóa nháp chạy trên UI isolate | low | Chỉ đáng kể với Ghi chú cỡ MB; `DW-3.1-6` đã theo dõi cùng loại | reject |
| V1 | Tiếp tục nháp sửa chưa test với nhiều card | medium | Mutant `cards.firstOrNull` sống | patch |
| V2 | Nhánh I/O lỗi của cổng `draft` thật chưa có test (gồm tham số `writer` thừa) | medium | Test thử lại chỉ dùng fake | patch |
| V3 | Giới hạn số lượt flush chưa có test | medium | Mutant bỏ giới hạn sống | patch |

### Review Findings

Code review 2026-12-25, diff `c250369..3d6a7f0` (không gồm spec), 4 lớp. B = blind-hunter, E = edge-case-hunter, V = verification-gap, A = acceptance-auditor. Đọc code, chưa chạy test.

- [x] [Review][Patch] (medium, V1) Test trần đọc `draft` không chứng minh trần: 401 byte rác đằng nào cũng không giải mã được, nên bỏ trần vẫn xanh. Cần bản nháp hợp lệ nhưng lớn hơn trần [pak_manager/test/services/account_service_test.dart:1075]
- [x] [Review][Patch] (low, B6+A2) Spine và `epics.md` chưa ghi hai luật thêm sau review: xóa card thì xóa bản nháp cùng `cardId`; vào nền thì flush bản nháp [ARCHITECTURE-SPINE.md:67]
- [x] [Review][Patch] (low, A1) Câu "file để nguyên tới khi bản nháp mới ghi đè" chưa đúng hẳn: gõ rồi trả về như cũ hoặc bỏ thay đổi trước khi kịp ghi thì `discardDraft` xóa luôn file hỏng. Sửa câu chữ ở AD-20 và `epics.md` [pak_manager/lib/services/vault_session.dart:389]
- [x] [Review][Patch] (low, B12) Doc comment của `unlock` và `CardStorePort` ngắt dòng hỏng sau khi sửa [pak_manager/lib/services/account_service.dart:435]
- [x] [Review][Defer] (medium, E3) Xóa card báo lỗi nhưng `cards` đã lên đĩa, người dùng sửa tiếp card đó rồi app khóa: lần mở khóa sau bỏ bản nháp sửa không hỏi (`DW-3.6-2`) [pak_manager/lib/core/model/card_draft.dart:61] — deferred: gốc là `DW-3.5-1`, có từ trước
- [x] [Review][Defer] (low, B7) `epic-3-context.md` thiếu bước ghi nháp trước `cards`, luật hủy nháp khi xóa card, và còn ghi việc xem lại `createdAt` là đang mở (`DW-3.6-3`) — deferred: file ngữ cảnh cho agent, biên dịch lại khi cần

**Rejected**

- B1 (false) Form không mở được làm mất nháp: S6 đã đóng, chưa có sheet nào và navigator đang sống, nên `showSheet` không trả `null` sớm.
- B2, E2 (low) Nháp cũ còn trên đĩa khi ghi lỗi hoặc vượt 16 MiB: cần đĩa lỗi tới lúc khóa hoặc nháp cực lớn; ghi lỗi im lặng là quyết định của spec, sửa phải thêm nhánh.
- B3 (low) Flush không có hạn thời gian: AD-9 yêu cầu chờ ghi xong, và trình tự khóa vốn đã chờ op đang chạy không hạn.
- B4, E1 (low) Phím gõ sau lần flush cuối bị mất: cửa sổ rất ngắn ngay trước khi cây UI bị thay; sửa phải thêm trạng thái đóng băng form.
- B5 (low) Trả về giá trị ban đầu thì xóa ngay, không qua debounce: đúng ma trận; chỉ mất nếu app chết trong vài trăm ms.
- B8 (false) Không ghi kết quả xem lại `createdAt`: đã ghi ở dòng B7, vòng 1 của Review Triage Log.
- B9 (low) Chưa test mở khóa với `v` lạ: codec có test, `unlock` xử lý mọi `VaultFileCorrupt` bằng cùng một nhánh đã có test.
- B10 (low) Chưa test vòng đời app tới flush qua `SessionGate`: hai nửa (gate gọi `enteredBackground`, controller flush) đều đã có test.
- B11 (low) S6 chưa test trên tablet và tiếng Anh: dùng chung `ModalPresenter`, không có hành vi riêng.
- A3 (spec) Spec ghi `done` khi CI chưa xác nhận: cách sửa là sửa spec đang review. Golden `draft` và test mở khóa thật vẫn cần CI xanh.

## Design Notes

Phiên giữ bản nháp mong muốn (có thể là "không có") và cờ "đĩa chưa khớp". Một thao tác đồng bộ duy nhất đưa đĩa về đúng trạng thái đó: ghi, hoặc xóa file. Timer và `flushDraft` cùng gọi nó, nên lần hủy ngay trước khi khóa không bị mất. Thay đổi đến trong lúc đang ghi giữ cờ bật.

## Verification

**Commands** (từ `pak_manager/`):
- `flutter gen-l10n` -- expected: diff chỉ gồm key mới
- `flutter analyze --fatal-infos --fatal-warnings` -- expected: 0 issue
- `dart run tool/check_imports.dart` -- expected: exit 0
- `NIX_SKIP_SODIUM_BUILD_HOOKS=1 flutter test` -- expected: chỉ lỗi ở các file cần libsodium thật (có từ trước); golden `draft` và test mở khóa thật chờ CI

Libsodium không build được trên máy Windows này nên `gen_vault_v1.dart` không chạy cục bộ. Sửa script, rồi tính byte của `draft` bằng libsodium khác (`uv run --with pynacl`), sau khi cách đó tái tạo đúng từng byte `cards` và `recent` hiện có. Script vẫn là nguồn; CI chạy lại để xác nhận.
