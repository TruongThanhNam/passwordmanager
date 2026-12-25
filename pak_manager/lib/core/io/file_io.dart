import 'dart:io';
import 'dart:typed_data';

/// Bytes của file, hoặc `null` khi không có file, không phải file thường,
/// lớn hơn [maxBytes] hay đọc lỗi. Chỉ đọc tối đa `maxBytes + 1` byte.
/// [followLinks] `false` thì symlink cũng là không phải file thường.
/// Không ném.
Future<Uint8List?> readCapped(
  String path,
  int maxBytes, {
  bool followLinks = true,
}) async {
  try {
    if (await FileSystemEntity.type(path, followLinks: followLinks) !=
        FileSystemEntityType.file) {
      return null;
    }
    final raf = await File(path).open();
    try {
      // Đọc dư một byte để phát hiện file vượt trần.
      final bytes = await raf.read(maxBytes + 1);
      return bytes.length > maxBytes ? null : bytes;
    } finally {
      await raf.close();
    }
  } on Object {
    return null;
  }
}

/// Xóa file nếu có; lỗi thì bỏ qua. Chỉ dùng khi file sót lại được dọn ở
/// bước sau (file tạm lúc khởi động, `vault/` ở lần tạo tài khoản kế).
Future<void> deleteQuietly(String path) async {
  try {
    final file = File(path);
    if (await file.exists()) {
      await file.delete();
    }
  } on Object {
    // Người gọi có bước dọn sau.
  }
}
