// Dọn thư mục tạm của test. Chỉ dùng `dart:io`, nên test core, service, UI
// lẫn test công cụ đều dùng được.

import 'dart:io';

/// Xóa [sandbox] và mọi thứ bên trong; đã mất thì thôi.
///
/// Windows thỉnh thoảng báo thư mục chưa rỗng (errno 145) ngay sau khi xóa
/// file bên trong (`DW-2.1-1`), nên thử lại vài lần. Vẫn lỗi ở lần cuối thì
/// ném: đó là handle bị bỏ quên, không phải trễ của hệ điều hành. Chờ đồng bộ
/// để chạy đúng cả trong vùng đồng hồ giả của `testWidgets`.
void deleteSandbox(Directory sandbox) {
  const attempts = 10;
  for (var attempt = 1; ; attempt++) {
    try {
      if (sandbox.existsSync()) {
        sandbox.deleteSync(recursive: true);
      }
      return;
    } on FileSystemException {
      if (attempt == attempts) {
        rethrow;
      }
      sleep(const Duration(milliseconds: 50));
    }
  }
}
