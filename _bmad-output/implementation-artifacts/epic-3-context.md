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

- **Danh sách:** mỗi card hiện đủ 4 field, hàng Ghi chú ẩn khi rỗng; mật khẩu mặc định ẩn (`••••••••`, 8 chấm cố định), Ghi chú tối đa 3 dòng + "…". Thứ tự: `createdAt` giảm dần, hòa thì theo id; sửa card không đổi vị trí. Chưa có card thì hiện `empty.cards`; nút tạo card nổi luôn hiển thị.
- **Form:** Tiêu đề, Tên đăng nhập, Mật khẩu bắt buộc ("Lưu" vô hiệu thay vì báo lỗi sau); Ghi chú tùy chọn; cho phép trùng tiêu đề. Epic này chỉ nhập tay/dán mật khẩu; nút "Tạo mật khẩu" và sheet S11 thuộc Epic 4. Xóa card phải qua hộp thoại xác nhận.
- **Lưu lỗi:** ghi lỗi hoặc vault vượt trần kích thước thì sheet không đóng, giữ dữ liệu, hiện `card.saveFailed` dưới ô Ghi chú; "Lưu" bấm lại được và ghi lại cùng card, không tạo card trùng. Trong lúc ghi, "Hủy", "Lưu", vuốt xuống và Back bị chặn.
- **Chống lộ:** mật khẩu và Ghi chú không chọn được, không kéo thả ra ngoài, bấm giữ không mở menu hệ thống; lấy mật khẩu chỉ bằng Copy (Copy chạy cả khi mật khẩu đang ẩn). Ô Mật khẩu/Ghi chú trong form dán được nhưng không Copy/Cut/kéo ra.
- **Clipboard:** mọi Copy áp dụng Tự xóa clipboard (mặc định 3 phút, đọc từ cài đặt `clipboardMin`); chỉ xóa nếu clipboard còn đúng giá trị app đã copy. Xóa khi tới hạn ở tiền cảnh, khi quay lại app đã quá hạn, khi khóa lúc tiền cảnh và khi xóa dữ liệu. Không thông báo khi xóa. Android không quay lại app thì clipboard có thể còn tới ~1 giờ: giới hạn nền tảng, rủi ro đã chấp nhận.
- **Tìm kiếm:** chỉ theo tiêu đề, khớp chuỗi con, không phân biệt hoa thường và dấu tiếng Việt (`đ` → `d`), cập nhật mỗi lần gõ, giữ thứ tự danh sách. Chạy trong RAM, không có chỉ mục trên đĩa; không tìm theo Ghi chú hay tên đăng nhập.
- **Bản nháp:** tự lưu mã hóa sau mỗi thay đổi, im lặng, tối đa một bản; khôi phục sau khóa hoặc OS kill; bị hủy khi Lưu, khi chủ động "Bỏ thay đổi", hoặc khi xóa dữ liệu.
- **Khi khóa:** mọi dữ liệu giải mã, từ khóa tìm kiếm, trạng thái form, toast và mọi `SecretText` biến khỏi cây UI và bộ nhớ.

## Technical Decisions

- **`VaultSession` (AD-3):** chủ duy nhất của card và bản nháp giải mã; mọi thay đổi (upsert, xóa card, bản nháp) là method của nó, đi qua một hàng đợi I/O tuần tự. Features chỉ nhận bản đọc bất biến qua provider phiên. Sau `lock()` mọi method trả `locked`, không I/O.
- **File và schema (AD-6, AD-20):** `cards` = `{"v":1,"cards":[{"id","title","username","password","note","createdAt"}]}`, Note rỗng là `""` không bao giờ `null`. `draft` = `{"v":1,"mode":"create"|"edit","cardId","title","username","password","note","updatedAt"}`, AD `PAK-VAULT/draft/v1`; thiếu file `draft` = không có bản nháp. Chỉ `vault_file_codec` được encode/decode. Id UUIDv4 chữ thường (cấp khi mở form, lấy từ CSPRNG, không dùng `dart:math`), thời gian UTC epoch ms.
- **Ghi nguyên tử (AD-7):** mỗi thao tác commit đúng một file qua `AtomicFileWriter`. Mọi lần ghi `cards` (thêm, sửa, xóa) dùng cùng trần kích thước với lần đọc lúc mở khóa: vượt trần thì từ chối, không ghi, RAM giữ nguyên ("ghi được thì mở được"). Lưu card = upsert theo `draft.cardId` vào `cards`, rồi xóa `draft` (idempotent, crash giữa hai bước không tạo card trùng). Lúc mở khóa, bỏ bản nháp không hỏi nếu `create` mà `cardId` đã có, hoặc `edit` mà `cardId` không còn.
- **Debounce bản nháp:** ≤ 500 ms, nằm trong `VaultSession`. `lock()` flush bản nháp trước khi hủy `SecureKey` (tính là thao tác ghi đang chạy theo FR-16). Widget không bao giờ ghi bản nháp trong `dispose()`.
- **`SecretField`/`SecretText` (AD-14):** ô mật khẩu card dùng `SecretField`; mọi chỗ hiển thị mật khẩu hoặc Ghi chú dùng `SecretText` trong `features/shared/`. Không dùng `CupertinoTextField` trực tiếp cho bí mật.
- **`ClipboardService` (AD-17, AD-22):** lối duy nhất ghi clipboard, cấm `Clipboard.setData` ở nơi khác. Không giữ bản rõ: chỉ nhãn nonce và hạn tính bằng `ClockPort.monotonicMs` (AD-17/AD-22 cho phép tối đa thêm digest BLAKE2b có khóa; story 3.3 không giữ digest vì quyền sở hữu đã kiểm bằng nonce/`changeCount`); `Timer` chỉ để đánh thức. Thêm nhóm clipboard vào API Pigeon duy nhất (AD-11): iOS hạn tự hết + `localOnly`, kiểm bằng `changeCount`; Android nhãn `ClipDescription` = nonce, `EXTRA_IS_SENSITIVE` từ API 33, kiểm bằng `getPrimaryClipDescription()` không đọc nội dung, xóa bằng `clearPrimaryClip` (API ≥ 28) hoặc clip rỗng (24–27). Sửa `pigeons/` phải chạy lại generator.
- **Thứ tự vòng đời (AD-9):** khi `resumed`, `ClipboardService.onResume()` chạy trước `SessionController.evaluate()`. Trình tự khóa: flush nháp → chờ ghi → hủy việc chưa ghi → `VaultSession.lock()` → `clearIfOurs()` nếu khóa ở tiền cảnh → tăng epoch, thay cả cây UI. `WipeCoordinator` gọi `clearIfOurs()` ở bước clipboard (AD-21).
- **`ModalPresenter` (AD-23):** mọi sheet/dialog/popup mở qua nó trên navigator gốc của cây sau đăng nhập; tối đa 2 tầng sheet (alert không tính); tablet dùng form sheet căn giữa; mỗi kiểu trình bày khai báo chính sách Back/vuốt (đóng được / hỏi khi có thay đổi / chặn khi đang ghi / chặn hẳn); Android Back qua `PopScope`. Toast host nằm trong `Overlay` trên mọi route, một toast mỗi lúc, bị xóa khi khóa. Component dùng chung chỉ có một bản trong `features/shared/`.
- **Tìm kiếm:** `core/search/normalize` (Dart thuần, unit test bắt buộc). Từ khóa thuộc phạm vi phiên; trạng thái hiện mật khẩu/mở Ghi chú thuộc phạm vi "lượt vào tab", không lưu.
- **Quy ước:** kết quả dự kiến trả sealed result; chuỗi UI qua ARB vi/en theo key microcopy (`card.*`, `toast.copied`, `empty.*`, `search.placeholder`, `discard.*`, `draft.*`); key mới phải thêm vào bảng microcopy của EXPERIENCE.md trong cùng story; model chứa bí mật che `toString()`; không log nội dung card.

## UX & Interaction Patterns

- S7: nav-bar `tab.cards` + search-bar chung dải nền; credential-card (hàng tiêu đề có ⋯; Tên đăng nhập → Copy; Mật khẩu → mắt rồi Copy bên phải; Ghi chú bấm để mở rộng/thu gọn, ≤ 3 dòng thì bấm không tác dụng); FAB tròn teal góc dưới phải.
- Icon mắt luôn thể hiện hành động kế tiếp (nhãn trợ năng `pw.reveal` / `pw.hide`); mật khẩu ẩn mang nhãn trợ năng `card.passwordHidden` để trình đọc màn hình không đọc chuỗi chấm. Mật khẩu hiện dạng password-inline tô màu theo loại ký tự (`pw-letter`/`pw-digit`/`pw-symbol`, có bản dark), xuống dòng theo ký tự, không ellipsis, font sans.
- S9/S10 page-sheet: "Hủy" trái, "Lưu" phải, nhãn trên ô, placeholder `card.required`. Chưa thay đổi → vuốt/Hủy đóng ngay; có thay đổi → S12 "Bỏ thay đổi?" ("Tiếp tục sửa" trái đậm, "Bỏ thay đổi" phải). Lưu → đóng sheet, không toast.
- S8 popup-menu iOS phẳng, dưới nút ⋯, căn phải, không scrim, "Sửa"/"Xóa" cùng màu; bấm ra ngoài đóng menu. S13 xác nhận xóa: "Hủy" trái đậm, "Xóa" phải, không dùng màu đỏ; Back = Hủy.
- Copy → toast `toast.copied` "Đã copy" (~1,5 giây, mờ dần, không bấm được, không chặn thao tác, hiện trên sheet). Không có vuốt-để-xóa, kéo-làm-mới, sắp xếp lại card.
- Tìm kiếm không kết quả → `empty.search`, giữ từ khóa và nút x, FAB vẫn hiện; từ khóa giữ khi đổi tab/chuyển app trong hạn, xóa khi khóa.
- S6 "Tiếp tục bản nháp?" hiện sau đăng nhập, trước danh sách: "Bỏ bản nháp" trái, "Tiếp tục" phải đậm → mở S9/S10 đúng loại (không khôi phục sheet tạo mật khẩu); Back đóng và giữ bản nháp. Bấm FAB khi đã có bản nháp thì bản nháp cũ bị thay.

## Cross-Story Dependencies

- **Đã có (3.1, 3.2 done):** `ModalPresenter`, form S9 và đường ghi `cards` (3.1); `SecretText` nhận `style` để Epic 4 truyền kiểu password-display (3.2). 3.3, 3.5, 3.6 dựa vào chúng. 3.3 dựng toast host và `ClipboardService` mà Epic 4 (Copy ở S14, Recent) dùng lại. 3.5 tái dùng form và luật "Bỏ thay đổi?" (S10 so với giá trị ban đầu), và xóa card phải dọn trạng thái hiện/mở rộng theo id; 3.6 bổ sung bản nháp cho cả S9 và S10 và xem lại `createdAt` (hiện lấy lúc thao tác ghi chạy, không lúc bấm Lưu).
- **Epic sau:** Epic 4 gắn "Tạo mật khẩu" + S11 chồng lên form (tầng sheet thứ hai) và đường ghi `recent` phải dùng cùng trần ghi/đọc (`DW-3.1-10`); Epic 5 thêm picker Tự xóa clipboard; Epic 6 import chèn card theo `createdAt` gốc, phải qua cùng trần (`DW-3.1-3`) và cần đo encode `cards` 10 000 card trên isolate UI (`DW-3.1-6`).
- **Việc tồn đọng giao cho epic này:**
  - 3.3: nối hook clipboard của `WipeCoordinator` vào `ClipboardService` (retro Epic 2, action item 21; phần `invalidateSession` chỉ khi có lối xóa từ trong phiên, không thuộc Epic 3).
  - 3.3: cửa sổ giữa `session.lock()` và lúc gate đổi cây khi hook clipboard chạy chậm (mục từ story 1.8 trong `deferred-work.md`). Phần controller đã sửa (fe4bcb9); còn mở phần UI: HomeShell còn hiện trong lúc hook chạy và nhánh reset `_lastInSession` của `SessionGate` chưa có test. Cho phép inject hook vào gate, test lock với hook chậm + pump một frame.
  - Bấm tab đang chọn cuộn danh sách về đầu (UX-DR29) và Android Back vào navigator riêng của tab (mục hoãn từ 1.6, chưa làm ở 3.1/3.2).
  - Lỗi resolve màu dark mode `DW-2.4-3` (retro Epic 2, item 16) còn mở: màn có UI mới phải resolve `PakColors.ink*` và có test `Brightness.dark`; khi sửa, đổi `card.saveFailed` sang `InlineMessage` dùng chung (`DW-3.1-4`).
  - Vòng kiểm máy thật nhỏ (retro Epic 2, item 19) còn mở; gộp thêm `DW-3.1-5` (form sheet iPad bị bàn phím che).
- **Đã đóng, không làm lại:** `DW-2.3-1`, `DW-2.3-2`, phần `cards` của `DW-2.5-2` (SHA 2c5bdee, story 3.1; action item 15 trong sprint-status còn ghi open nhưng đã xử lý), `DW-3.1-9` (SHA e6cc4cf, story 3.2). Rủi ro còn lại của `DW-2.3-2` nằm ở `DW-3.1-1` (đã chấp nhận).
