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
- `core/generator/password_generator.dart`: `generatePassword`, `randomBelow`, `generatorEntropyBits`, `strengthForBits`. Mỗi lựa chọn đọc 1 byte và bỏ byte từ bội số lớn nhất của kích thước bộ trở lên. Buffer ngẫu nhiên và buffer ký tự được ghi đè bằng 0 (AD-22).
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
