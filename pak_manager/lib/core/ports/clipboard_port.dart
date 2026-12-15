/// Clipboard của hệ thống (AD-17). Chỉ `ClipboardService` dùng port này;
/// không có hàm đọc nội dung clipboard.
abstract interface class ClipboardPort {
  /// Ghi [value] lên clipboard, gắn nhãn [nonce] của lần copy. [expireMs] là
  /// thời gian sống (ms) tính từ lúc ghi: iOS đặt hạn tự hết, Android bỏ qua.
  /// Lỗi hệ thống thì ném.
  Future<void> copy(
    String value, {
    required String nonce,
    required int expireMs,
  });

  /// Xóa clipboard nếu nó vẫn là lần copy mang [nonce]; kiểm và xóa trong
  /// cùng một lời gọi native. `true` khi đã xóa; `false` khi clipboard đã
  /// đổi (người dùng copy thứ khác) hoặc [nonce] không còn là của app.
  Future<bool> clearIfOurs(String nonce);
}
