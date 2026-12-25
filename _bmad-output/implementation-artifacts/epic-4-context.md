# Epic 4 Context: Tạo mật khẩu mạnh và Recent

<!-- Compiled from planning artifacts. Edit freely. Regenerate with compile-epic-context if planning docs change. -->

## Goal

Cho người dùng tạo mật khẩu mạnh ở hai nơi: tab Tạo mật khẩu (để copy sang app khác) và sheet trong form card (để điền thẳng vào card). Mật khẩu copy từ tab được giữ mã hóa trong Recent 72 giờ, nên người vừa đăng ký ở app khác lấy lại được đúng mật khẩu đó để lưu vào card dù clipboard đã tự xóa.

## Stories

- Story 4.1: Bộ sinh mật khẩu an toàn và bộ tiêu chí dùng chung
- Story 4.2: Màn hình Tạo mật khẩu
- Story 4.3: Sheet tạo mật khẩu trong form card
- Story 4.4: Ghi mật khẩu vào Recent và lấy lại từ Recent
- Story 4.5: Recent tự hết hạn sau 72 giờ và Xóa hết

## Requirements & Constraints

- **Sinh mật khẩu:** dài 4–99. Mỗi loại đang bật có ít nhất một ký tự. Ký tự đặc biệt đúng bộ `~!@#$%^&*+-/.,\{}[]();:?<>"'_` (29 ký tự), dùng chung cho màn hình và sheet. Tắt hết các loại thì chỉ gồm chữ thường, không chặn.
- **Sinh lại:** mỗi lần đổi tiêu chí bất kỳ, và khi bấm refresh.
- **Tiêu chí dùng chung:** màn hình và sheet dùng một bộ, nhớ qua tắt app; lần đầu bật mọi loại, dài 16. Chip 123 ↔ `digits`, ABC ↔ `upper`, !@# ↔ `special`. Sheet luôn có chữ thường và không bao giờ đọc/ghi `lower`.
- **Độ mạnh:** entropy = độ dài × log₂(tổng số ký tự của các loại đang dùng); < 50 bit Low, 50 đến < 80 Medium, ≥ 80 High. Chỉ hiện ở sheet. Khác cách tính độ mạnh mật khẩu chính (`zxcvbnm`), không dùng lẫn.
- **Ghi Recent khi và chỉ khi** bấm Copy ở màn hình Tạo mật khẩu. "Use Password", Copy trong Recent và Copy trên card không đụng Recent.
- **Trùng:** copy lại mật khẩu đã có thì vẫn một mục; thời điểm, vị trí và hạn không đổi.
- **Hạn 72 giờ** tính riêng từng mục từ lúc ghi. Mới nhất ở trên. "Xóa hết" phải qua xác nhận.
- **Bảo mật:** Recent chỉ xuống đĩa trong file mã hóa của vault; không log mật khẩu; mật khẩu không cho chọn hay kéo thả.

## Technical Decisions

- **Phân lớp:** thuật toán sinh và độ mạnh nằm trong `core/generator` (Dart thuần); `services/generator_service` nối với settings; UI ở `features/generator`. Features không import được `core/generator` hay `core/crypto` (chỉ `core/model`, `core/policy`, `core/search`), nên đi qua service, đưa vào UI bằng provider viết tay.
- **Ngẫu nhiên (AD-16):** chỉ từ `RandomSource`; rejection sampling (không modulo thiên lệch), rồi xáo Fisher–Yates bằng cùng nguồn. Cấm `Random` của `dart:math`.
- **Lưu tiêu chí (AD-13, AD-20):** trường `gen` = `{length, upper, lower, digits, special}` của `settings`, chỉ ghi qua `SettingsStore`. Không lưu mật khẩu hay dữ liệu người dùng ở đây.
- **Mật khẩu đang hiện (AD-22):** ở màn hình là trạng thái phiên (giữ khi đổi tab, mất khi khóa, đăng nhập lại thì sinh mới); ở sheet là trạng thái route. Không để service sống lâu hơn phiên giữ bản rõ.
- **Recent (AD-3, AD-6):** `VaultSession` là chủ duy nhất, ghi bằng `recordRecent` qua hàng đợi I/O tuần tự; UI nhận bản đọc bất biến. Schema `{"v":1,"items":[{"password","recordedAt"}]}`, `recordedAt` là UTC epoch ms.
- **Xóa hết** = một lần ghi nguyên tử danh sách rỗng, **không xóa file**: có `header` mà thiếu `recent` bị coi là vault hỏng.
- **Hết hạn:** lọc khi đọc và khi mở sheet; mỗi lần ghi thì dọn mục hết hạn khỏi file. Sheet đang mở thì đặt một timer cho mục sắp hết hạn tiếp theo. `recordedAt` lớn hơn hiện tại quá 5 phút coi là đã hết hạn. Hạn này dựa vào giờ thực trong file, không dùng `ClockPort.monotonicMs` được vì phải sống qua khởi động lại máy.
- **Clipboard (AD-17):** mọi Copy qua `ClipboardService.copy`. Service không giữ bản rõ và cũng **không giữ digest**; spine còn ghi có digest là chưa cập nhật (`DW-3.3-4`), đừng thêm lại.
- **Modal (AD-23):** mọi sheet, panel, dialog qua `ModalPresenter`, tối đa 2 tầng sheet.
- **Kiểm thử:** generator bắt buộc có unit test với nguồn ngẫu nhiên giả. Ngưỡng 50/80 bit không đạt đúng được bằng tổ hợp loại × độ dài thật, nên ca biên phải kiểm trực tiếp phép xếp mức theo số bit. Widget test xác nhận sau khóa không còn `SecretText`.

## UX & Interaction Patterns

- **Màn Tạo mật khẩu (S14):** nav-bar có icon lịch sử bên phải (`CustomPainter`), không Back, không nhãn độ mạnh. Mật khẩu (24/600) và refresh là một cụm căn giữa, rồi nút Copy (lề 30), cách 60 tới list full-width hai nhóm: Độ dài · Chữ hoa · Chữ thường · Chữ số; Ký tự đặc biệt + hàng bộ ký tự chỉ đọc. Bấm tab đang chọn thì cuộn về đầu.
- **Chọn độ dài (S15):** wheel-picker trong panel đáy, không grabber, chỉ có "Xong". Cuộn không đổi S14; "Xong" hoặc vuốt đóng thì áp dụng, sinh lại và lưu.
- **Sheet tạo mật khẩu (S11):** bottom-sheet là tầng thứ hai trên form Card mới/Sửa card; từ trên xuống: refresh tròn góc phải, độ mạnh, mật khẩu, card viền (độ dài + slider + 3 chip), nút `sheet.use`. Slider: số chạy theo tay, mật khẩu chỉ sinh lại khi **thả**; không có +/−. Vuốt, scrim, Back đóng và giữ nguyên field Mật khẩu. Không có Copy, không mở sheet thứ ba.
- **Recent (S16):** page-sheet nền `surface-muted`, header 91, "Đóng" bên trái. Hàng gồm `dd/MM/yyyy HH:mm` (giờ máy, 24 giờ, cả hai ngôn ngữ) + mật khẩu luôn hiện rõ + Copy; nền xen kẽ; không vuốt-để-xóa. "Xóa hết" ở thanh đáy luôn hiện, vô hiệu khi trống; khi trống hiện `empty.recent`.
- **Xác nhận xóa (S17):** alert chỉ có tiêu đề; "Hủy" trái đậm, "Xóa hết" phải; Back = Hủy. Không dùng màu đỏ.
- **Hiển thị mật khẩu:** luôn qua `SecretText`, tô màu theo loại ký tự, sans (không monospace dù ảnh mẫu dùng), xuống dòng theo ký tự, không cắt. Copy thành công → toast "Đã copy".
- **Quy ước:** chuỗi qua ARB vi/en theo key microcopy (`generator.*`, `sheet.*`, `recent.*`, `empty.recent`); màu token phải resolve, mỗi màn có test ở `Appearance.dark`.
- **Tài liệu chưa chốt, cần quyết trong story:**
  - Hàng Recent ghi cao cố định 72 nhưng mật khẩu tới 99 ký tự phải xuống dòng, không cắt.
  - Chưa có microcopy hay hành vi khi ghi Recent hoặc "Xóa hết" bị lỗi (vượt trần, lỗi đĩa).
  - Back và bấm scrim ở wheel-picker: áp dụng giá trị hay bỏ.
  - Đổi tiêu chí ở sheet thì mật khẩu đang hiện ở tab có sinh lại không (tài liệu chỉ nói tiêu chí phải khớp).

## Cross-Story Dependencies

- **4.1 là nền** cho 4.2 và 4.3 (bộ sinh, độ mạnh, tiêu chí dùng chung). **4.2 trước 4.4:** 4.4 nối thêm việc ghi Recent vào nút Copy và mở S16 từ icon lịch sử mà 4.2 đã vẽ. 4.5 dựa vào S16 của 4.4.
- **4.3 với Epic 3:** mật khẩu điền từ sheet là một thay đổi của form, phải vào bản nháp và kích hoạt luật "Bỏ thay đổi?". Khôi phục bản nháp không mở lại sheet.
- **Tồn đọng chạm tới epic:**
  - `DW-3.1-10` (4.4): ghi `recent` phải dùng cùng trần kích thước với lúc mở khóa (`AccountService.maxDataFileBytes`), kèm test "ghi được thì mở được".
  - Retro Epic 3, item 27 (mở): các đường `ClipboardService` mất dấu lần copy, cần chọn hướng sửa trước khi thêm Copy mới (4.2). Item 28 (mở): đối chiếu AD-14, AD-17, AD-22 với code.
  - Retro Epic 3, C2 và C3: tách các lớp kết quả khỏi `vault_session.dart` khi thêm Recent; gom nút icon Copy dùng chung khi có màn thứ hai cần nó.
  - UX-DR29 (hoãn từ 1.6): bấm tab đang chọn để cuộn về đầu.
- **Epic sau:** import/export (Epic 6) không đụng Recent; Epic 5 sửa các cài đặt khác trong cùng `settings`.
