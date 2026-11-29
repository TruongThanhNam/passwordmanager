# Epic 3 Context: Lưu và dùng thông tin đăng nhập (card)

<!-- Compiled from planning artifacts. Edit freely. Regenerate with compile-epic-context if planning docs change. -->

## Goal

Biến vault rỗng của Epic 1–2 thành công cụ dùng hằng ngày: người dùng tạo, sửa, xóa card (Tiêu đề, Tên đăng nhập, Mật khẩu, Ghi chú), tìm theo tiêu đề không phân biệt dấu, và copy tên đăng nhập/mật khẩu để dán sang app khác mà không phải nhìn mật khẩu, với clipboard tự xóa. Bản nháp mã hóa tự lưu nên card đang tạo dở không mất khi app bị khóa. Epic hoàn thành hành trình cốt lõi UJ-1 (đăng nhập Facebook bằng card đã lưu) và phần clipboard của quy trình xóa dữ liệu. Đây là epic đầu tiên ghi dữ liệu thật của người dùng vào `cards`, và dựng ba nền UI dùng chung cho các epic sau: `ModalPresenter` (3.1), `SecretText` (3.2), toast host (3.3).

## Stories

- Story 3.1: Tạo card mới và xem danh sách card
- Story 3.2: Ẩn/hiện mật khẩu và đọc Ghi chú trên card
- Story 3.3: Copy tên đăng nhập và mật khẩu với clipboard tự xóa
- Story 3.4: Tìm card theo tiêu đề
- Story 3.5: Sửa và xóa card
- Story 3.6: Bản nháp tự lưu và khôi phục sau khi khóa

## Requirements & Constraints

- **Danh sách:** mỗi card hiện đủ 4 field, hàng Ghi chú ẩn khi rỗng; mật khẩu mặc định ẩn (`••••••••`, 8 chấm cố định), Ghi chú tối đa 3 dòng + "…". Thứ tự: `createdAt` giảm dần, hòa thì theo id; sửa card không đổi vị trí. Chưa có card thì hiện hướng dẫn (`empty.cards`); nút tạo card nổi luôn hiển thị.
- **Form:** Tiêu đề, Tên đăng nhập, Mật khẩu bắt buộc ("Lưu" vô hiệu thay vì báo lỗi sau); Ghi chú tùy chọn; cho phép trùng tiêu đề. Epic này chỉ nhập tay/dán mật khẩu; nút "Tạo mật khẩu" và sheet S11 thuộc Epic 4. Xóa card phải qua hộp thoại xác nhận.
- **Chống lộ:** mật khẩu và Ghi chú không chọn được, không kéo thả ra ngoài, bấm giữ không mở menu hệ thống; lấy mật khẩu chỉ bằng Copy. Ô Mật khẩu/Ghi chú trong form dán được nhưng không Copy/Cut/kéo ra.
- **Clipboard:** mọi Copy áp dụng Tự xóa clipboard (mặc định 3 phút, đọc từ cài đặt `clipboardMin`); chỉ xóa nếu clipboard còn đúng giá trị app đã copy. Xóa khi tới hạn ở tiền cảnh, khi quay lại app đã quá hạn, khi khóa lúc tiền cảnh và khi xóa dữ liệu. Không thông báo khi xóa.
- **Tìm kiếm:** chỉ theo tiêu đề, khớp chuỗi con, không phân biệt hoa thường và dấu tiếng Việt (`đ` → `d`), cập nhật mỗi lần gõ, giữ thứ tự danh sách. Chạy trong RAM, không có chỉ mục trên đĩa; không tìm theo Ghi chú hay tên đăng nhập.
- **Bản nháp:** tự lưu mã hóa sau mỗi thay đổi, im lặng, tối đa một bản; khôi phục sau khóa hoặc OS kill; bị hủy khi Lưu, khi chủ động "Bỏ thay đổi", hoặc khi xóa dữ liệu.
- **Khi khóa:** mọi dữ liệu giải mã, từ khóa tìm kiếm, trạng thái form và mọi `SecretText` biến khỏi cây UI và bộ nhớ.

## Technical Decisions

- **`VaultSession` (AD-3):** chủ duy nhất của card và bản nháp giải mã; mọi thay đổi (upsert, xóa card, bản nháp) là method của nó, đi qua một hàng đợi I/O tuần tự. Features chỉ nhận bản đọc bất biến qua provider phiên. Sau `lock()` mọi method trả `locked`, không I/O.
- **File và schema (AD-6, AD-20):** `cards` = `{"v":1,"cards":[{"id","title","username","password","note","createdAt"}]}`, Note rỗng là `""` không bao giờ `null`. `draft` = `{"v":1,"mode":"create"|"edit","cardId","title","username","password","note","updatedAt"}`, AD `PAK-VAULT/draft/v1`; thiếu file `draft` = không có bản nháp. Chỉ `vault_file_codec` được encode/decode. Id UUIDv4 chữ thường (cấp khi mở form, lấy từ CSPRNG, không dùng `dart:math`), thời gian UTC epoch ms.
- **Ghi nguyên tử (AD-7):** mỗi thao tác commit đúng một file qua `AtomicFileWriter`. Lưu card = upsert theo `draft.cardId` vào `cards`, rồi xóa `draft` (idempotent, crash giữa hai bước không tạo card trùng). Lúc mở khóa, bỏ bản nháp không hỏi nếu `create` mà `cardId` đã có, hoặc `edit` mà `cardId` không còn.
- **Debounce bản nháp:** ≤ 500 ms, nằm trong `VaultSession`. `lock()` flush bản nháp trước khi hủy `SecureKey` (tính là thao tác ghi đang chạy theo FR-16). Widget không bao giờ ghi bản nháp trong `dispose()`.
- **`SecretField`/`SecretText` (AD-14):** ô mật khẩu card dùng `SecretField` sẵn có; mọi chỗ hiển thị mật khẩu hoặc Ghi chú dùng `SecretText` mới trong `features/shared/`. Không dùng `CupertinoTextField` trực tiếp cho bí mật.
- **`ClipboardService` (AD-17, AD-22):** lối duy nhất ghi clipboard, cấm `Clipboard.setData` ở nơi khác. Không giữ bản rõ: chỉ digest BLAKE2b có khóa (khóa RAM sinh khi mở process), nhãn nonce và hạn tính bằng `ClockPort.monotonicMs`; `Timer` chỉ để đánh thức. Thêm nhóm clipboard vào API Pigeon duy nhất (AD-11): iOS hạn tự hết + `localOnly`, kiểm bằng `changeCount`; Android nhãn `ClipDescription` = nonce, `EXTRA_IS_SENSITIVE` từ API 33, kiểm bằng `getPrimaryClipDescription()` không đọc nội dung, xóa bằng `clearPrimaryClip` (API ≥ 28) hoặc clip rỗng (24–27). Sửa `pigeons/` phải chạy lại generator.
- **Thứ tự vòng đời (AD-9):** khi `resumed`, `ClipboardService.onResume()` chạy trước `SessionController.evaluate()`. Trình tự khóa: flush nháp → chờ ghi → hủy việc chưa ghi → `VaultSession.lock()` → `clearIfOurs()` nếu khóa ở tiền cảnh → tăng epoch, thay cả cây UI. `WipeCoordinator` gọi `clearIfOurs()` ở bước clipboard (AD-21).
- **`ModalPresenter` (AD-23):** mọi sheet/dialog/popup mở qua nó trên navigator gốc của cây sau đăng nhập; tối đa 2 tầng sheet (alert không tính); tablet dùng form sheet căn giữa; mỗi kiểu trình bày khai báo chính sách Back/vuốt (đóng được / hỏi khi có thay đổi / chặn khi đang ghi / chặn hẳn); Android Back qua `PopScope`. Toast host nằm trong `Overlay` trên mọi route, một toast mỗi lúc, bị xóa khi khóa. Component dùng chung chỉ có một bản trong `features/shared/`.
- **Tìm kiếm:** `core/search/normalize` (Dart thuần, unit test bắt buộc). Từ khóa thuộc phạm vi phiên; trạng thái hiện mật khẩu/mở Ghi chú thuộc phạm vi "lượt vào tab", không lưu.
- **Quy ước:** kết quả dự kiến trả sealed result; chuỗi UI qua ARB vi/en (key microcopy, ví dụ `card.*`, `empty.*`, `search.placeholder`, `discard.title`, `draft.*`); model chứa bí mật che `toString()`; không log nội dung card.

## UX & Interaction Patterns

- S7: nav-bar `tab.cards` + search-bar chung dải nền; credential-card (hàng tiêu đề có ⋯; Tên đăng nhập → Copy; Mật khẩu → mắt rồi Copy; Ghi chú bấm để mở rộng/thu gọn, ≤ 3 dòng thì bấm không tác dụng); FAB tròn teal góc dưới phải.
- Icon mắt luôn thể hiện hành động kế tiếp; mật khẩu hiện dạng password-inline tô màu theo loại ký tự (`pw-letter`/`pw-digit`/`pw-symbol`, có bản dark), xuống dòng theo ký tự, không ellipsis, font sans.
- S9/S10 page-sheet: "Hủy" trái, "Lưu" phải, nhãn trên ô, placeholder `card.required`. Chưa thay đổi → vuốt/Hủy đóng ngay; có thay đổi → S12 "Bỏ thay đổi?" ("Tiếp tục sửa" trái đậm, "Bỏ thay đổi" phải). Lưu → đóng sheet, không toast.
- S8 popup-menu iOS phẳng, dưới nút ⋯, căn phải, không scrim, "Sửa"/"Xóa" cùng màu. S13 xác nhận xóa: "Hủy" trái đậm, "Xóa" phải, không dùng màu đỏ; Back = Hủy.
- Copy → toast "Đã copy" (~1,5 giây, mờ dần, không chặn thao tác, hiện trên sheet). Không có vuốt-để-xóa, kéo-làm-mới, sắp xếp lại card.
- Tìm kiếm không kết quả → `empty.search`, giữ từ khóa và nút x, FAB vẫn hiện; từ khóa giữ khi đổi tab/chuyển app, xóa khi khóa.
- S6 "Tiếp tục bản nháp?" hiện sau đăng nhập, trước danh sách: "Bỏ bản nháp" trái, "Tiếp tục" phải đậm → mở S9/S10 đúng loại; Back đóng và giữ bản nháp. Bấm FAB khi đã có bản nháp thì bản nháp cũ bị thay.

## Cross-Story Dependencies

- 3.1 dựng `ModalPresenter`, form và đường ghi `cards`; 3.2, 3.3, 3.5, 3.6 dựa vào nó. 3.2 dựng `SecretText` mà 3.3 và Epic 4 dùng lại. 3.3 dựng toast host và `ClipboardService` mà Epic 4 (Copy ở S14, Recent) dùng lại. 3.5 tái dùng form và luật "Bỏ thay đổi?" của 3.1; 3.6 bổ sung bản nháp cho cả S9 và S10.
- Epic 4 sẽ gắn nút "Tạo mật khẩu" + sheet S11 chồng lên form (tầng sheet thứ hai); Epic 5 thêm picker cho thời gian Tự xóa clipboard; Epic 6 import chèn card theo `createdAt` gốc.
- Việc tồn đọng phải xử lý trong epic này: nối hook `_clearClipboard` của `WipeCoordinator` khi có `ClipboardService` (retro Epic 2); 3.3 xử lý nốt cửa sổ UI giữa `session.lock()` và lúc gate đổi cây khi hook clipboard chạy chậm (`deferred-work.md`, mục từ story 1.8); đường ghi `cards` phải chặn vượt trần đọc `maxDataFileBytes` hoặc nâng trần có căn cứ, kèm test "ghi được thì mở được" (`DW-2.5-2`); cuộn về đầu khi bấm tab đang chọn và Back trong tab (mục hoãn từ 1.6).
- Còn mở trước khi ghi `cards` thật (retro Epic 2): quyết định hướng sửa `DW-2.3-1`/`DW-2.3-2`, vòng kiểm máy thật nhỏ, và sửa resolve màu dark mode kèm test `Brightness.dark` cho mọi story có UI.
