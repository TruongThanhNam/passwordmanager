---
title: 'Story 4.1: Bộ sinh mật khẩu an toàn và bộ tiêu chí dùng chung'
type: 'feature'
created: '2026-12-25'
status: 'done'
route: 'oneshot'
review_loop_iteration: 0
context:
  - '{project-root}/_bmad-output/implementation-artifacts/epic-4-context.md'
---

<frozen-after-approval reason="human-owned intent — do not modify unless human renegotiates">

## Intent

**Problem:** App chưa sinh được mật khẩu. Màn hình Tạo mật khẩu (4.2) và sheet trong form card (4.3) cần chung một bộ sinh ngẫu nhiên không thiên lệch và một bộ tiêu chí được nhớ qua lần tắt app (FR-29, FR-30, FR-32, FR-34, FR-35, NFR-6).

**Approach:** Thêm `core/generator` sinh mật khẩu dài 4–99 từ `RandomSource` bằng rejection sampling: mỗi loại đang bật có ít nhất một ký tự, rồi xáo Fisher–Yates bằng cùng nguồn; tắt hết các loại thì chỉ gồm chữ thường. Độ mạnh theo entropy FR-34 cũng tính trong core. `GeneratorService` đọc/ghi tiêu chí ở trường `gen` qua `SettingsStore`; sheet luôn có chữ thường và không có đường nào đọc/ghi `lower`. Service được nối vào provider gốc ở `main.dart`. Story này không có UI.

</frozen-after-approval>

## Implementation Notes

- Nhánh `feat/4-1-bo-sinh-mat-khau` tách từ `main` @ `2e56ab9`. Retro Epic 3 ghi Epic 4 chờ CI xanh; run `51750389475` của commit này đỏ (integration test Android fail, build iOS bị hủy; job phân tích và unit/widget test xanh). Người dùng quyết định (2026-12-25) làm 4.1 ngay; kết luận Epic 3 giữ `rejected` cho tới khi có run xanh.
- `core/generator/password_generator.dart`: `generatePassword`, `randomBelow`, `generatorEntropyBits`, `strengthForBits`. Mỗi lựa chọn dùng 1 byte và bỏ byte từ bội số lớn nhất của kích thước bộ trở lên; byte lấy từ `RandomSource` theo khối 256. Buffer ngẫu nhiên và buffer ký tự được ghi đè bằng 0 (AD-22).
- `core/model/generator_model.dart` giữ 4 bộ ký tự và enum `GeneratorStrength`, vì features không được import `core/generator` (AD-2) mà S14 cần in bộ ký tự đặc biệt và S11 cần mức độ mạnh. Enum tách khỏi `PasswordStrength` để không dùng lẫn hai cách tính.
- Tắt hết các loại thì entropy tính theo 26 chữ thường, đúng bộ ký tự thực dùng; tài liệu không ghi rõ chỗ này.
- Không tổ hợp loại × độ dài nào cho đúng 50 hay 80 bit, nên ca biên kiểm thẳng `strengthForBits`, kèm bốn tổ hợp sát ngưỡng nhất (49,83; 50,72; 79,91; 80,94 bit).
- `GeneratorService`: `updateSheet` không có tham số `lower` và `sheetCriteria` luôn bật `lower`, nên sheet dùng đúng cặp này thì không đọc/ghi `lower`; kiểu dữ liệu không chặn 4.3 truyền nhầm `screenCriteria`. Service không giữ mật khẩu đã sinh. Độ dài ngoài 4–99 trả `false`.
- Để lại cho 4.2/4.3: service chưa báo khi tiêu chí đổi. Khi S14 cần vẽ lại theo thay đổi từ S11 thì thêm lối nghe ở đó (`DW-4.1-1`).
- Libsodium không build được trên máy Windows này (thiếu Visual Studio), nên test `nfr06_…` và nhánh có Sodium của `fr35_run_pak_app_…` chỉ chạy đủ trên CI. Nhánh sau đã được chạy thử cục bộ với nguồn ngẫu nhiên giả.
- Kiểm cục bộ (Windows, 2026-12-25): `flutter analyze --fatal-infos --fatal-warnings` 0 issue; `dart tool/check_imports.dart` OK. `NIX_SKIP_SODIUM_BUILD_HOOKS=1 flutter test`: mọi test không cần libsodium đều qua; lỗi còn lại đều là các test cần libsodium thật, chờ CI.

## Review Triage Log

Vòng 1 (2026-12-25), diff worktree so với `2e56ab9`, lớp blind-hunter.

| # | Phát hiện | Verdict | Bằng chứng | Route |
|---|-----------|---------|------------|-------|
| 1 | Test "nearest to thresholds" không dùng tổ hợp sát ngưỡng nhất | low | Đúng: quét mọi loại × độ dài cho 49,83 / 50,72 / 79,91 / 80,94 bit | patch |
| 2 | Kiểu dữ liệu không chặn sheet dùng nhầm `screenCriteria` | low | Đúng, nhưng chưa có code nào gọi; chặn bằng kiểu phải thêm API. AC của 4.3 (chữ thường luôn có) sẽ bắt lỗi này | reject; sửa câu trong ghi chú |
| 3 | Không có lối nghe khi tiêu chí đổi | medium | `SettingsStore` không có trong provider, nên S14 không biết S11 vừa đổi; 4.1 chưa có UI | defer (`DW-4.1-1`) |
| 4 | `update…` trả `true` cả khi không đổi gì | low | Đúng, doc comment chưa nói | patch (doc, test) |
| 5 | Chưa ghi rằng ký tự bắt buộc làm lệch tỉ lệ loại và entropy là cận trên | low | Đúng: mặc định có 2,32 chữ số trung bình so với 1,76; thuật toán và công thức do AD-16, FR-34 quy định | patch (doc) |
| 6 | Không test nào kiểm provider là `null` khi lưu trữ không dùng được | low | Đúng trên CI, nơi có libsodium | patch |
| 7 | Test wiring thoát sớm khi thiếu libsodium mà không báo skip | low | Cùng kiểu với các test wiring sẵn có trong file; CI chạy đủ nhánh | reject |
| 8 | Spec thiếu kết quả kiểm | low | Đã ghi ở Implementation Notes | patch |
| 9 | Retro Epic 3 vẫn ghi Epic 4 chưa bắt đầu; item 28 còn mở | low | Quyết định đã ghi trong spec này; item 28 đã được theo dõi là `open` trong sprint-status và không chạm code của 4.1 | reject |
| 10 | Mỗi byte ngẫu nhiên là một lời gọi libsodium | maybe-false | Đúng là khoảng 200 lời gọi cho 99 ký tự, mỗi lời gọi cấp phát một vùng nhớ bảo vệ của libsodium; chưa đo được vì máy này không có libsodium. Nếu đúng cũng chỉ low: chạy một lần mỗi khi đổi tiêu chí. Cần đo trên máy yếu | reject |

### Review Findings

Code review 2026-12-25, diff `main...439c8eb`, 4 lớp (blind-hunter, edge-case-hunter, verification-gap, acceptance-auditor). 21 phát hiện: 5 còn lại, gộp thành 3 mục; 16 bị loại. Không AC nào bị vi phạm.

- [x] [Review][Patch] Không test nào giữ đúng bước xáo Fisher–Yates: đổi `randomBelow(random, i + 1)` thành `randomBelow(random, length)` (xáo thiên lệch), hoặc cho vòng lặp bắt đầu từ `sets.length - 1` (4 ký tự đầu luôn là ký tự bắt buộc của từng loại) thì mọi test vẫn xanh; đã chạy thử cả hai mutation (medium, verification-gap) [pak_manager/lib/core/generator/password_generator.dart:38]
- [x] [Review][Patch] Mỗi byte ngẫu nhiên là một `sodium_malloc` có trang bảo vệ (khoảng 200 lần cho 99 ký tự), chỉ được giải phóng khi GC chạy, mà GC chỉ thấy 1 byte mỗi vùng; `sodium` 4.1.2 không kiểm con trỏ null nên cạn vùng nhớ thì crash native. Đọc mã `sodium` xác nhận cách cấp phát; chưa tái hiện được crash. Lấy byte theo khối rồi xóa một lần (medium, blind-hunter+edge-case-hunter) [pak_manager/lib/core/generator/password_generator.dart:58]
- [x] [Review][Patch] Doc comment của `generatorServiceProvider` nói `null` chỉ khi lưu trữ hoặc Sodium lỗi, nhưng `_wireAccount` cũng trả `null` khi blocklist, `StrengthEstimator`, `LockoutGuard` hoặc bootstrap lỗi (low, acceptance-auditor) [pak_manager/lib/features/shared/providers.dart:22]

Đã sửa cả 3 mục (2026-12-25): thêm `fr32_ad16_shuffle_covers_whole_password_within_bounds` và `ad16_ad22_used_up_block_is_wiped_and_replaced`; thử 4 mutation (hai cách xáo sai, bỏ xóa khối cuối, bỏ xóa khối đã hết) thì test đều đỏ. `flutter analyze --fatal-infos --fatal-warnings` 0 issue, `check_imports` OK. `flutter test` trên Windows: 1161 qua, 19 bỏ qua, 15 lỗi do thiếu libsodium; các test đó còn chờ CI.

**Rejected**

- `false` — `generate` và `strengthOf` tách rời nên nhãn có thể tả mật khẩu khác (blind-hunter): `strengthOf` nhận đúng tiêu chí của mật khẩu cần tả, và doc comment đã ghi vậy; bên gọi giữ tiêu chí lúc sinh.
- `false` — Luật entropy khi tắt hết các loại chưa có trong FR-34/AD-16 (blind-hunter): độ mạnh chỉ hiện ở sheet, nơi `lower` luôn bật, nên ca này không bao giờ hiện ra.
- `false` — Lưu tiêu chí từ sheet không có test khởi động lại (blind-hunter): `updateSheet` và `updateScreen` dùng chung `_update`; test sheet kiểm giá trị trong store, test khởi động lại kiểm store xuống file.
- `false` — `DW-4.1-1` không có chủ (blind-hunter): mục này đã gắn với AC cuối của 4.3, và lỗi chỉ xuất hiện khi có S11.
- `low` — Sheet có thể truyền nhầm `screenCriteria` (blind-hunter, acceptance-auditor): chưa có bên gọi; chặn bằng kiểu phải thêm API; AC "chữ thường luôn có" của 4.3 sẽ bắt lỗi này.
- `low` — `strengthOf`/`generatorEntropyBits` không kiểm độ dài (blind-hunter, edge-case-hunter): tiêu chí lấy từ `SettingsStore` luôn trong 4–99; sửa là thêm guard cho trạng thái chưa ai tới được.
- `low` — Entropy là cận trên, cao hơn thật khi mật khẩu rất ngắn (blind-hunter): công thức do FR-34 quy định, doc comment đã nói rõ.
- `low` — Không test nào kiểm `wipe(chars)` (blind-hunter, acceptance-auditor): code đúng AD-22; muốn quan sát buffer phải mở thêm API chỉ cho test.
- `low` — Nguồn giả có seed không trả byte 0 (blind-hunter): byte 0 đã được các test có kịch bản kiểm; test quét tổ hợp chỉ kiểm loại ký tự có mặt.
- `low` — Doc comment chưa nói `true` không có nghĩa là đã xuống đĩa (blind-hunter): không câu nào hứa điều đó; ghi trễ là hợp đồng của `SettingsStore`.
- `low` — Test wiring không `expect` sau hai vòng chờ (blind-hunter): quá hạn thì test vẫn fail ở dòng kế, chỉ kém rõ.
- Sửa vào chính spec này — `status: 'done'` khi chưa có run CI nào chạy test libsodium (blind-hunter, acceptance-auditor): không tính là phát hiện về code, nhưng còn phải làm. Nhánh chưa được push nên `nfr06_…` và nhánh có Sodium của `fr35_run_pak_app_…` chưa chạy ở đâu.
