import Darwin
import Foundation
import UIKit
import UniformTypeIdentifiers

/// Cài API Pigeon `PlatformApi` cho iOS (AD-11): đồng hồ, backup, fsync thư mục,
/// API level Android (luôn 0), clipboard (AD-17).
///
/// Không dùng API "required reason" (`stat`/`fstat`, `creationDate`,
/// `systemUptime`, `mach_absolute_time`…) và không lưu bí mật nào (FR-11).
/// Không đọc nội dung clipboard (đọc sẽ bật hộp thoại xin dán).
final class PlatformApiImpl: PlatformApi {
  /// Nonce của lần copy gần nhất và `changeCount` ngay sau khi ghi; chỉ trong
  /// RAM, không giữ giá trị đã copy.
  private var lastNonce: String?
  private var lastChangeCount: Int?

  /// `kern.bootsessionuuid`; không đọc được thì trả `""` (AD-8).
  func bootId() throws -> String {
    var size = 0
    guard sysctlbyname("kern.bootsessionuuid", nil, &size, nil, 0) == 0, size > 0 else {
      return ""
    }
    var buffer = [CChar](repeating: 0, count: size)
    guard sysctlbyname("kern.bootsessionuuid", &buffer, &size, nil, 0) == 0 else {
      return ""
    }
    let bytes = buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
    return String(decoding: bytes, as: UTF8.self)
  }

  /// `mach_continuous_time` (tính cả lúc máy ngủ) đổi sang ms theo timebase.
  func monotonicMs() throws -> Int64 {
    var timebase = mach_timebase_info_data_t()
    guard mach_timebase_info(&timebase) == KERN_SUCCESS, timebase.denom != 0 else {
      throw PigeonError(code: "clock", message: "mach_timebase_info", details: nil)
    }
    let ticks = mach_continuous_time()
    let numer = UInt64(timebase.numer)
    let denom = UInt64(timebase.denom)
    // Chia trước rồi nhân để không tràn UInt64.
    let nanos = (ticks / denom) * numer + (ticks % denom) * numer / denom
    return Int64(nanos / 1_000_000)
  }

  /// Đặt `isExcludedFromBackup` cho thư mục rồi đọc lại để chắc cờ đã có (AD-11).
  func excludeFromBackup(dirPath: String) throws {
    var url = URL(fileURLWithPath: dirPath, isDirectory: true)
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try url.setResourceValues(values)

    url.removeAllCachedResourceValues()
    let check = try url.resourceValues(forKeys: [.isExcludedFromBackupKey])
    guard check.isExcludedFromBackup == true else {
      throw PigeonError(code: "backup", message: "isExcludedFromBackup chưa được đặt", details: nil)
    }
  }

  /// `open(O_RDONLY)` + `fcntl(F_FULLFSYNC)` + `close` trên thư mục (AD-13).
  /// Trên Darwin `fsync` không xả cache của ổ đĩa, nên dùng `F_FULLFSYNC`;
  /// chỉ khi `F_FULLFSYNC` trả -1 mới lùi về `fsync`. Cả hai lỗi thì ném.
  func fsyncDirectory(dirPath: String) throws {
    let fd = open(dirPath, O_RDONLY)
    guard fd >= 0 else {
      throw PigeonError(code: "io", message: "open errno \(errno)", details: nil)
    }
    defer { close(fd) }
    if fcntl(fd, F_FULLFSYNC) == -1 {
      guard fsync(fd) == 0 else {
        throw PigeonError(code: "io", message: "fsync errno \(errno)", details: nil)
      }
    }
  }

  /// Không phải Android: luôn `0`.
  func androidSdkInt() throws -> Int64 {
    return 0
  }

  /// Chỉ đọc cờ `isExcludedFromBackup` của thư mục, bỏ cache trước (AD-11).
  func isExcludedFromBackup(dirPath: String) throws -> Bool {
    var url = URL(fileURLWithPath: dirPath, isDirectory: true)
    url.removeAllCachedResourceValues()
    let values = try url.resourceValues(forKeys: [.isExcludedFromBackupKey])
    return values.isExcludedFromBackup == true
  }

  /// Ghi [value] với `localOnly` (không Universal Clipboard) và
  /// `expirationDate` = bây giờ + [expireMs] (AD-17); nhớ [nonce] và
  /// `changeCount` sau khi ghi. Không log [value].
  func clipboardCopy(value: String, nonce: String, expireMs: Int64) throws {
    let pasteboard = UIPasteboard.general
    let expiry = Date().addingTimeInterval(TimeInterval(max(expireMs, 0)) / 1000)
    pasteboard.setItems(
      [[UTType.utf8PlainText.identifier: value]],
      options: [.localOnly: true, .expirationDate: expiry]
    )
    lastNonce = nonce
    lastChangeCount = pasteboard.changeCount
  }

  /// Kiểm và xóa trong cùng một lời gọi: chỉ xóa khi [nonce] là nonce đã nhớ
  /// và `changeCount` chưa đổi kể từ lần ghi (không ai ghi đè). Không đọc
  /// nội dung clipboard.
  func clipboardClearIfOurs(nonce: String) throws -> Bool {
    let pasteboard = UIPasteboard.general
    guard let last = lastNonce, last == nonce else {
      return false
    }
    lastNonce = nil
    let count = lastChangeCount
    lastChangeCount = nil
    guard pasteboard.changeCount == count else {
      return false
    }
    pasteboard.items = []
    return true
  }
}
