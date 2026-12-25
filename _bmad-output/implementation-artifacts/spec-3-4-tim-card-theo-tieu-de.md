---
title: 'Story 3.4: Tìm card theo tiêu đề'
type: 'feature'
created: '2026-12-25'
status: 'done'
route: 'oneshot'
review_loop_iteration: 0
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-3-context.md'
---

<frozen-after-approval reason="human-owned intent — do not modify unless human renegotiates">

## Intent

**Problem:** Tab Quản lý mật khẩu (S7) chưa có tìm kiếm, nên người dùng phải cuộn cả danh sách để thấy card "Facebook" hay "Ngân hàng" (FR-19, UJ-1).

**Approach:** Thêm `core/search/normalize` (chữ thường, bỏ dấu tiếng Việt, `đ` → `d`) và search-bar dưới nav-bar, chung dải nền `surface-base` (UX-DR27). Mỗi lần gõ, danh sách lọc trong RAM theo chuỗi con trên tiêu đề đã chuẩn hóa, giữ thứ tự FR-18; không khớp thì hiện `empty.search`, search-bar giữ từ khóa và nút x, FAB vẫn hiện (UX-DR46). Từ khóa thuộc phạm vi phiên: giữ khi đổi tab hoặc chuyển app, mất khi khóa. Không tìm theo Ghi chú hay tên đăng nhập, không có chỉ mục trên đĩa.

</frozen-after-approval>

## Implementation Notes

- Nhánh `feat/3-4-tim-card-theo-tieu-de` tách từ `feat/epic-2-dark-mode-ink` (PR #34, chưa merge) theo quyết định của người dùng, để có helper `renderedTextColor`. PR 3.4 merge sau PR #34.
- `core/search/normalize.dart`: `normalizeForSearch` xử lý cả chữ dựng sẵn (NFC) lẫn tách dấu (NFD); `titleMatcher(query)` bỏ khoảng trắng hai đầu từ khóa, vì bàn phím hay tự thêm dấu cách. Chỉ bỏ dấu tiếng Việt, không đụng chữ có dấu của ngôn ngữ khác.
- `features/cards/card_search_bar.dart` dùng `CupertinoTextField` thay cho `CupertinoSearchTextField`, vì widget kia không cho tắt gợi ý bàn phím (từ khóa là bản rõ, AD-22).
- Nav-bar S7 đổi nền từ `surface-grouped` sang `surface-base` để chung dải với search-bar.
- Từ khóa nằm trong `TextEditingController` của `_CardsScreenState`, được xóa trong `dispose()`. Tab card sống offstage nên đổi tab vẫn giữ; khóa thay cả cây nên mất.
- Hành vi tự chọn: kết quả mới luôn cuộn về đầu danh sách (qua `PrimaryScrollController`, để bấm thanh trạng thái iOS vẫn cuộn về đầu); kéo danh sách thì đóng bàn phím; lưu card mới không xóa từ khóa; card đang hiện mật khẩu bị lọc ra rồi quay lại vẫn hiện, vì trạng thái đó thuộc lượt vào tab.
- Key mới `search.clear` ("Xóa từ khóa" / "Clear search") là nhãn trợ năng của nút x, đã thêm vào bảng microcopy của EXPERIENCE.md.
- Ngoài phạm vi, vẫn hoãn từ story 1.6: bấm tab đang chọn để cuộn về đầu (UX-DR29).
- Kiểm cục bộ (Windows, 2026-12-25): `flutter analyze --fatal-infos --fatal-warnings` 0 issue; `check_imports` OK; `flutter gen-l10n` chỉ thêm 3 key mới. `NIX_SKIP_SODIUM_BUILD_HOOKS=1 flutter test`: 1028 pass, 18 skip, 9 lỗi đều ở các file cần libsodium thật (`kdf`, `kdf_calibration`, `random_source`, `header_codec`, `vault_file_codec`, `account_service`, `lockout_guard`, `wipe_coordinator`), chờ CI.

## Review Triage Log

Vòng 1 (2026-12-25), diff worktree so với `93c7851`, lớp blind-hunter.

| # | Phát hiện | Verdict | Bằng chứng | Route |
|---|-----------|---------|------------|-------|
| 1 | Lưu card mới không khớp từ khóa thì card không hiện, dễ tưởng lưu lỗi | medium | Đúng: `visible` lọc cả card mới; UX-DR46 chỉ cho xóa từ khóa khi khóa, nên đổi hành vi là quyết định UX | defer (`DW-3.4-1`) |
| 2 | `empty.search` in từ khóa không giới hạn | medium | `Text` không có `maxLines`; dán chuỗi dài là tràn vùng nội dung | patch (`cardsEmptyMaxLines`, test với bàn phím mở) |
| 3 | Mật khẩu đang hiện quay lại sau khi lọc ra | false | Spine quy định trạng thái này thuộc "lượt vào tab", chỉ reset khi đổi tab | reject |
| 4 | Ô tìm kiếm còn menu ngữ cảnh hệ thống | low | Từ khóa do người dùng tự gõ, không phải mật khẩu; ô Tiêu đề và Tên đăng nhập cũng vậy; AD-22 nói về vòng đời trong RAM, FR-64 chỉ cấm với Mật khẩu/Ghi chú | reject |
| 5 | Không gộp khoảng trắng ở giữa | low | FR-19 là khớp chuỗi con; hiếm gặp, thêm luật ngoài đặc tả | reject |
| 6 | Nút x thiếu kiểm bàn phím còn mở | low | Sửa trực tiếp | patch |
| 7 | Không test nào chạy với `viewInsets` | medium | S7 giờ thường mở bàn phím; vị trí FAB chưa được kiểm | patch |
| 8 | Không có kết quả thì kéo không đóng được bàn phím | low | Phím Tìm trên bàn phím vẫn đóng được; sửa phải thêm lớp nhận cử chỉ | reject |
| 9 | Chuỗi tiếng Anh không test trong UI | low | `arb_test` kiểm hai ARB cùng key; code do gen-l10n sinh | reject |
| 10 | Gõ dấu cách cuối cũng cuộn về đầu | low | Vô hại; sửa phải giữ thêm trạng thái | reject |
| 11 | Doc comment ngắt dòng lệch | low | Đúng ở `cards_screen.dart`, `normalize.dart` | patch |
| 12 | Tên `_EmptyCards`, `navBottom` không còn đúng | low | Đổi thành `_EmptyState`, `bandBottom` | patch |
| 13 | Spec thiếu kết quả kiểm | low | Đã ghi ở Implementation Notes | patch |

### Review Findings

Vòng 2 (2026-12-25), diff `93c7851..a12c726`. B = blind-hunter, E = edge-case-hunter, V = verification-gap, A = acceptance-auditor.

- [x] [Review][Patch] Bàn phím tự bật lại khi quay về S7 — đang focus ô tìm kiếm mà bấm FAB rồi đóng form, hoặc đổi tab rồi quay lại, thì focus được khôi phục và bàn phím che danh sách. Đã xác nhận bằng widget test tạm (`testTextInput.isVisible` là `true` ở cả hai đường). Quyết định của người dùng (2026-12-25): bỏ focus ô tìm kiếm khi mở form hoặc rời tab, giữ từ khóa và kết quả lọc (B+E, medium) [pak_manager/lib/features/cards/cards_screen.dart:119]
- [x] [Review][Patch] Hành vi giữ trạng thái hiện mật khẩu qua lần lọc không có test: đổi `_onSearchChanged` thành `setState(_revealed.clear)` thì không test nào đỏ. Thêm test hiện mật khẩu một card, lọc ra, xóa từ khóa, kiểm chỉ card đó còn hiện (V, medium) [pak_manager/test/features/cards/card_search_test.dart]
- [x] [Review][Patch] Hành động trợ năng của nút x không được gọi trong test: `Semantics.onTap` là lối duy nhất cho VoiceOver/TalkBack, nhưng đổi thành `() {}` vẫn xanh. Kích hoạt nút qua semantics rồi kiểm từ khóa rỗng, danh sách đủ (V, medium) [pak_manager/test/features/cards/card_search_test.dart:163]
- [x] [Review][Patch] Test từ khóa dài không bắt được việc bỏ `maxLines`/`overflow` của `empty.search` (bản sửa #2 vòng 1): khung chữ đã bị vùng nội dung giới hạn sẵn. Kiểm `RenderParagraph.maxLines` và `didExceedMaxLines` (V, low) [pak_manager/test/features/cards/card_search_test.dart:222]
- [x] [Review][Patch] Cột tối đa 672 của search-bar trên tablet không có test: thay `ContentColumn` bằng `SafeArea` vẫn xanh. Thêm test `useTabletView` so mép ô với mép card, dải nền rộng hết màn (V, low) [pak_manager/lib/features/cards/card_search_bar.dart:108]
- [x] [Review][Defer] `enableSuggestions: false` trên Android đặt `TYPE_TEXT_VARIATION_VISIBLE_PASSWORD`, một số bàn phím có thể tắt ghép Telex/VNI ở ô tìm kiếm và ô Tiêu đề (B, maybe-false, nếu đúng thì medium) [pak_manager/lib/features/cards/card_search_bar.dart:55] — deferred: cần thử Gboard và Laban Key trên máy Android thật (`DW-3.4-2`)

**Rejected (vòng 2):**
- B2, A1 Chữ có dấu ngoài tiếng Việt chuẩn hóa khác nhau giữa NFC và NFD (`ñ`) — low: có thật (đã chạy thử), nhưng cần tiêu đề ngoại ngữ dán ở dạng NFD; FR-19 chỉ nói dấu tiếng Việt; sửa phải thêm luật.
- B3 Ghi chú "không đụng chữ có dấu của ngôn ngữ khác" chưa chính xác — cách sửa là sửa spec.
- B5 Không có kết quả thì kéo không đóng được bàn phím — low, như vòng 1 #8; đã chạy thử, phím Tìm đóng được bàn phím.
- B6 Lọc lại ở mỗi lần build — low: đo bản AOT trên máy tính, 10 000 tiêu đề mất khoảng 10 ms; vault nhập tay nhỏ hơn nhiều; sửa phải thêm cache.
- B7, A2 `status: done` trong spec lệch `review` trong sprint-status; B8 bằng chứng test cục bộ khó đối chiếu — cách sửa là sửa spec; trạng thái được đồng bộ khi kết thúc review.
- B9 `empty.search` bị cắt mất phần cuối câu khi từ khóa rất dài — low: chỉ gặp khi dán chuỗi dài; sửa phải cắt từ khóa theo grapheme.
- B10 `empty.search` không phải live region — low: UX không yêu cầu; thêm vào thì trình đọc màn hình đọc lại ở mỗi lần gõ.
- B11 Vùng chạm nút x cao 36, dưới `touch-icon` 44 — low: DESIGN quy định ô cao 36 và nút nằm trong ô; nới ra phải đổi cấu trúc dải.
- E1 Cỡ chữ hệ thống lớn làm chữ bị cắt trong ô 36 — false: `pak_app.dart:165` kẹp cỡ chữ, trần 1,3 theo epics; dòng cao nhất 22 × 1,3 = 28,6.
- E2 Dấu cách không ngắt (U+00A0) trong tiêu đề không khớp dấu cách thường — low: có thật (đã chạy thử), nhưng chỉ gặp khi dán từ nguồn có ký tự này; sửa phải thêm luật chuẩn hóa.
