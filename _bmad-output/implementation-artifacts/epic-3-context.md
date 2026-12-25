# Epic 3 Context: Lưu và dùng thông tin đăng nhập (card)

<!-- Compiled from planning artifacts. Edit freely. Regenerate with compile-epic-context if planning docs change. -->

## Goal

Biến vault rỗng của Epic 1–2 thành công cụ dùng hằng ngày: người dùng tạo, sửa, xóa card, tìm theo tiêu đề không phân biệt dấu, và copy tên đăng nhập/mật khẩu sang app khác với clipboard tự xóa. Phần còn lại của epic là bản nháp mã hóa tự lưu, để card đang gõ dở không mất khi app bị khóa hoặc bị hệ điều hành tắt.

## Stories

- Story 3.1: Tạo card mới và xem danh sách card (done)
- Story 3.2: Ẩn/hiện mật khẩu và đọc Ghi chú trên card (done)
- Story 3.3: Copy tên đăng nhập và mật khẩu với clipboard tự xóa (done)
- Story 3.4: Tìm card theo tiêu đề (done)
- Story 3.5: Sửa và xóa card (done)
- Story 3.6: Bản nháp tự lưu và khôi phục sau khi khóa

## Requirements & Constraints

- **Bản nháp:** khi tạo hoặc sửa card, tự lưu bản mã hóa sau mỗi thay đổi của bất kỳ field nào, im lặng, không chỉ báo. Cả app giữ tối đa **một** bản nháp. Sau khi khóa (Tự khóa, hết phiên, Khóa Vault) hoặc OS kill, lần đăng nhập sau cho làm tiếp.
- **Bản nháp bị hủy khi:** Lưu thành công, chủ động "Bỏ thay đổi" (S12) hoặc "Bỏ bản nháp" (S6), hoặc xóa dữ liệu. Đổi mật khẩu chính, import và export không đụng tới bản nháp.
- **Form:** Tiêu đề, Tên đăng nhập, Mật khẩu bắt buộc ("Lưu" vô hiệu khi thiếu); Ghi chú tùy chọn; cho phép trùng tiêu đề. Bản nháp có thể thiếu field bắt buộc.
- **Lưu lỗi** (ghi lỗi hoặc vượt trần kích thước): sheet không đóng, giữ dữ liệu, hiện `card.saveFailed`; "Lưu" bấm lại ghi cùng card, không tạo card trùng. Trong lúc ghi, "Hủy", "Lưu", vuốt xuống và Back bị chặn.
- **Danh sách:** `createdAt` giảm dần, hòa thì theo id; sửa giữ id và `createdAt` nên không đổi vị trí.
- **Bảo mật:** nội dung bản nháp chỉ xuống đĩa trong file mã hóa `draft`, không log. Khi khóa, mọi dữ liệu giải mã (gồm bản nháp), trạng thái form và từ khóa tìm kiếm biến khỏi cây UI và bộ nhớ.

## Technical Decisions

- **Chủ sở hữu (AD-3):** `VaultSession` giữ DEK, card và bản nháp giải mã, và là nơi duy nhất đọc/ghi `vault/`. Mọi thay đổi là method của nó, đi qua một hàng đợi I/O tuần tự; features chỉ nhận bản đọc bất biến qua provider phiên. Sau `lock()` mọi method trả `locked`, không I/O.
- **Ghi bản nháp (AD-3):** features gọi `updateDraft(d)` mỗi lần đổi; debounce ≤ 500 ms nằm **trong `VaultSession`**. Widget không bao giờ ghi bản nháp trong `dispose()`.
- **Trình tự khóa (AD-9):** flush bản nháp → chờ thao tác ghi đang chạy → hủy thao tác chưa ghi → `VaultSession.lock()` → xóa clipboard nếu khóa ở tiền cảnh → tăng epoch, thay cả cây UI. Flush phải xong trước khi hủy `SecureKey` và tính là thao tác ghi đang chạy theo FR-16, không bị bước "hủy chưa ghi" bỏ mất. OS kill = khóa; không dùng state restoration.
- **File và schema (AD-6, AD-20):** `vault/draft` = `{"v":1,"mode":"create"|"edit","cardId","title","username","password","note","updatedAt"}`. Mọi key bắt buộc; `updatedAt` là UTC epoch ms; `cardId` là UUIDv4 chữ thường, với `create` được cấp khi mở form (từ CSPRNG). Mã hóa XChaCha20-Poly1305 bằng DEK, nonce mới mỗi lần ghi, associated data `PAK-VAULT/draft/v1`. Thiếu file = không có bản nháp. Chỉ `vault_file_codec` encode/decode; sửa codec thì chạy lại generator fixture vault.
- **Ghi nguyên tử (AD-7):** mọi lần ghi qua `AtomicFileWriter`, writer không tạo thư mục cha. Mỗi thao tác nghiệp vụ commit một file dữ liệu; dọn dẹp đi sau phải idempotent.
- **Lưu card (AD-7):** upsert theo `draft.cardId` vào `cards`, **sau đó** xóa `draft`. Ghi `cards` dùng cùng trần kích thước với lần đọc lúc mở khóa ("ghi được thì mở được").
- **Lúc mở khóa (AD-7):** bỏ bản nháp không hỏi nếu `create` mà `cardId` đã có trong `cards`, hoặc `edit` mà `cardId` không còn trong `cards` hay nội dung giống hệt card. `draft` hỏng thì bỏ qua, vẫn mở khóa.
- **Bản rõ (AD-22):** bản nháp chỉ nằm trong `VaultSession` hoặc provider/`State` thuộc cây UI của phiên. `Uint8List` chứa bản rõ ghi đè 0 sau khi dùng; model bản nháp che `toString()`.
- **Modal (AD-23):** mọi sheet/dialog mở qua `ModalPresenter`, tối đa 2 tầng sheet (alert không tính); chính sách đóng: đóng được / hỏi khi có thay đổi / chặn khi đang ghi. Android Back dùng `PopScope`.
- **Kiểm thử:** codec có unit test; widget test xác nhận sau `lock()` không còn widget/provider của phiên, `SecretText` hay form cũ.

## UX & Interaction Patterns

- **S6 "Tiếp tục bản nháp?":** alert-dialog `draft.title` / `draft.body` ngay sau đăng nhập, **trước** khi danh sách hiện; nền là khung S7 chưa có danh sách. "Bỏ bản nháp" trái; "Tiếp tục" phải, đậm (ngoại lệ của quy tắc nút an toàn ở trái). Bấm ra ngoài không đóng. Back đóng dialog, **giữ** bản nháp và hỏi lại ở lần đăng nhập sau.
- **"Tiếp tục":** mở S9 (`create`) hoặc S10 (`edit`) với dữ liệu nháp; không khôi phục sheet tạo mật khẩu.
- **S9/S10:** page-sheet, "Hủy" trái, "Lưu" phải. Chưa thay đổi → "Hủy"/vuốt/Back đóng ngay; có thay đổi → không đóng, hiện S12. Lưu xong → đóng sheet, không toast.
- **S12 "Bỏ thay đổi?":** chỉ tiêu đề; "Tiếp tục sửa" trái đậm, "Bỏ thay đổi" phải → đóng form và hủy bản nháp.
- **Mở form khác khi đã có bản nháp** (ví dụ sau Back ở S6): không hỏi; bản nháp cũ chỉ bị thay khi form mới có thay đổi đầu tiên.
- **Từ khóa tìm kiếm:** giữ khi đổi tab/chuyển app, xóa khi khóa. Card vừa lưu từ S9 hoặc S10 có tiêu đề **không khớp** từ khóa → xóa từ khóa, hiện cả danh sách; khớp thì giữ. Đường lưu của form mở từ bản nháp phải theo cùng luật.
- **Quy ước UI:** chuỗi qua ARB vi/en theo key microcopy (`draft.*`, `discard.*`, `card.*`); key mới thêm vào bảng microcopy của EXPERIENCE.md trong cùng story. Màu token phải resolve, và màn thêm/sửa có test ở `Appearance.dark`.

## Cross-Story Dependencies

- **3.6 dựa vào:** form S9/S10 và luật S12 (3.1, 3.5), đường ghi `cards` (3.1), luật xóa từ khóa (3.5), hook flush bản nháp đã có chỗ trong `SessionController` (Epic 1).
- **Tồn đọng chạm tới 3.6:**
  - `DW-3.5-1` (medium, mở): lỗi `fsyncDirectory` sau `rename` bị báo là ghi `cards` thất bại dù đĩa đã mang bản mới, nên RAM và đĩa lệch nhau. Sau khi lưu lỗi rồi trả form về như cũ, sheet cũng đóng ngay mà không ghi lại. 3.6 thêm bước xóa `draft` sau khi lưu và luật bỏ bản nháp theo `cardId`, nên không được coi "lưu lỗi" là chắc chắn `cards` chưa đổi.
  - `createdAt` của card mới đang lấy lúc thao tác ghi chạy, không phải lúc bấm "Lưu"; review 3.1 giao 3.6 xem lại vì hàng đợi nay có thêm lần ghi bản nháp.
- **Tồn đọng khác của epic:**
  - Bấm tab đang chọn để cuộn về đầu (UX-DR29) và Android Back vào navigator riêng của tab (hoãn từ 1.6).
  - Vòng kiểm máy thật: `DW-3.1-5` (bàn phím che form sheet iPad), `DW-3.3-1` (cờ clipboard native), `DW-3.4-2` (gõ Telex/VNI ở ô tìm kiếm, Tiêu đề, Tên đăng nhập).
  - Tài liệu: `DW-3.3-3`, `DW-3.3-4` (AD-17/AD-22 lệch code: `ClipboardService` không giữ digest, đừng thêm lại), `DW-3.1-8` (nguồn microcopy).
- **Epic sau:** Epic 4 đặt sheet tạo mật khẩu chồng lên form (tầng sheet thứ hai); mật khẩu điền từ sheet đó cũng là thay đổi phải vào bản nháp. Epic 4 ghi `recent` (`DW-3.1-10`) và Epic 6 import (`DW-3.1-3`) phải dùng cùng trần ghi/đọc; Epic 6 đo encode `cards` lớn trên isolate UI (`DW-3.1-6`).
