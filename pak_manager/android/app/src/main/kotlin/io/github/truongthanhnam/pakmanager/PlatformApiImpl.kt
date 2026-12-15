package io.github.truongthanhnam.pakmanager

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.os.Build
import android.os.PersistableBundle
import android.os.SystemClock
import android.provider.Settings
import android.system.Os
import android.system.OsConstants

/**
 * Cài API Pigeon `PlatformApi` cho Android (AD-11): đồng hồ, backup, fsync thư mục,
 * API level, clipboard (AD-17).
 * Không lưu bất kỳ dữ liệu hay bí mật nào (FR-11); không đọc nội dung clipboard.
 */
class PlatformApiImpl(context: Context) : PlatformApi {
  private val appContext = context.applicationContext

  /** `Settings.Global.BOOT_COUNT`; không đọc được thì trả `""` (AD-8). */
  override fun bootId(): String =
    try {
      Settings.Global.getInt(appContext.contentResolver, Settings.Global.BOOT_COUNT).toString()
    } catch (e: Exception) {
      ""
    }

  /** Đồng hồ đơn điệu tính cả lúc máy ngủ. */
  override fun monotonicMs(): Long = SystemClock.elapsedRealtime()

  /**
   * No-op: manifest đặt `allowBackup=false`, `dataExtractionRules` và
   * `fullBackupContent` loại mọi domain (AD-11).
   */
  override fun excludeFromBackup(dirPath: String) {}

  /** `open(O_RDONLY)` + `fsync` + `close`; lỗi ném `ErrnoException` về Dart. */
  override fun fsyncDirectory(dirPath: String) {
    val fd = Os.open(dirPath, OsConstants.O_RDONLY, 0)
    try {
      Os.fsync(fd)
    } finally {
      Os.close(fd)
    }
  }

  /** API level của máy; Dart chọn style thanh điều hướng theo giá trị này. */
  override fun androidSdkInt(): Long = Build.VERSION.SDK_INT.toLong()

  /** Android không có cờ backup theo thư mục; manifest đã loại mọi domain (AD-11). */
  override fun isExcludedFromBackup(dirPath: String): Boolean = false

  /**
   * Ghi [value] với nhãn `ClipDescription` = [nonce] (AD-17). Gắn cờ nhạy cảm
   * ở mọi API level bằng khóa chuỗi [EXTRA_IS_SENSITIVE] (cùng giá trị
   * `ClipDescription.EXTRA_IS_SENSITIVE` của API 33): API 33+ che nội dung
   * trong bản xem trước clipboard; bản cũ hơn OS không che, nhưng cờ vẫn đi
   * kèm clip cho app nào biết đọc. [expireMs] không dùng: Android không có hạn tự hết,
   * Dart xóa bằng [clipboardClearIfOurs]. Không log [value].
   */
  override fun clipboardCopy(value: String, nonce: String, expireMs: Long) {
    val clip = ClipData.newPlainText(nonce, value)
    clip.description.extras = PersistableBundle().apply {
      putBoolean(EXTRA_IS_SENSITIVE, true)
    }
    clipboard().setPrimaryClip(clip)
  }

  /**
   * Kiểm và xóa trong cùng một lời gọi: nhãn của `getPrimaryClipDescription()`
   * (không đọc nội dung clip) khác [nonce] thì giữ nguyên và trả `false`.
   * Xóa bằng `clearPrimaryClip` (API ≥ 28) hoặc clip rỗng (API 24–27).
   */
  override fun clipboardClearIfOurs(nonce: String): Boolean {
    val manager = clipboard()
    val label = manager.primaryClipDescription?.label?.toString() ?: return false
    if (label != nonce) {
      return false
    }
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
      manager.clearPrimaryClip()
    } else {
      manager.setPrimaryClip(ClipData.newPlainText("", ""))
    }
    return true
  }

  private companion object {
    /** Giá trị của `ClipDescription.EXTRA_IS_SENSITIVE` (hằng chỉ có từ API 33). */
    const val EXTRA_IS_SENSITIVE = "android.content.extra.IS_SENSITIVE"
  }

  private fun clipboard(): ClipboardManager =
    appContext.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager
      ?: throw FlutterError("clipboard", "ClipboardManager không có", null)
}
