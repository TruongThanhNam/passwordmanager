import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:sodium/sodium_sumo.dart';

import '../core/crypto/kdf.dart';
import '../core/crypto/kdf_calibration.dart';
import '../core/crypto/random_source.dart';
import '../core/crypto/wipe.dart' as zero;
import '../core/format/header_codec.dart';
import '../core/format/vault_file_codec.dart';
import '../core/guard/guard_state.dart' show maxAttempts;
import '../core/io/atomic_file_writer.dart';
import '../core/io/pak_paths.dart';
import '../core/model/card_draft.dart';
import '../core/model/recent_entry.dart';
import '../core/model/vault_card.dart';
import '../core/ports/file_sync_port.dart';
import 'lockout_guard.dart';
import 'vault_session.dart';
import 'wipe_coordinator.dart';

// UI chỉ cần kết quả của [AccountService.wipe], không cần coordinator.
export 'wipe_coordinator.dart' show WipeDone, WipeFailed, WipeResult;

/// Kết quả [AccountService.bootstrap].
sealed class BootstrapResult {
  const BootstrapResult();
}

/// Chưa có tài khoản đã commit (không có `vault/header`): hiện S1.
final class BootstrapNoAccount extends BootstrapResult {
  const BootstrapNoAccount();

  @override
  String toString() => 'BootstrapNoAccount()';
}

/// Có `vault/header`: hiện S3.
final class BootstrapHasAccount extends BootstrapResult {
  const BootstrapHasAccount();

  @override
  String toString() => 'BootstrapHasAccount()';
}

/// Đang xóa dở (`wiping` còn trên đĩa hoặc `failCount` đã tới giới hạn, AD-26):
/// chưa xóa gì; `SessionGate` hiện S5 và gọi [AccountService.wipe] để xóa
/// nốt, rồi về S1.
final class BootstrapWiping extends BootstrapResult {
  const BootstrapWiping();

  @override
  String toString() => 'BootstrapWiping()';
}

/// Lưu trữ, Sodium hoặc blocklist không dùng được (fail closed): không đọc/ghi
/// vault, không cho tạo tài khoản.
final class BootstrapUnavailable extends BootstrapResult {
  const BootstrapUnavailable();

  @override
  String toString() => 'BootstrapUnavailable()';
}

/// Kết quả [AccountService.create].
sealed class CreateResult {
  const CreateResult();
}

/// Tài khoản đã commit (`header` đã ghi); [session] là phiên mới, người gọi
/// sở hữu và phải `dispose`.
final class CreateSuccess extends CreateResult {
  const CreateSuccess(this.session);

  final VaultSession session;

  @override
  String toString() => 'CreateSuccess($session)';
}

/// Không tạo được tài khoản; không để lại `header`. Không kèm lý do (UI chỉ
/// hiện `create.failed`).
final class CreateFailure extends CreateResult {
  const CreateFailure();

  @override
  String toString() => 'CreateFailure()';
}

/// Kết quả [AccountService.unlock] (AD-5). UI ánh xạ sang microcopy.
sealed class UnlockResult {
  const UnlockResult();
}

/// Đúng mật khẩu, dữ liệu giải mã được; [session] là phiên mới, người gọi
/// sở hữu và phải `dispose`.
final class UnlockSuccess extends UnlockResult {
  const UnlockSuccess(this.session);

  final VaultSession session;

  @override
  String toString() => 'UnlockSuccess($session)';
}

/// `kcv` lệch: sai mật khẩu (`login.wrong`).
final class UnlockWrongPassword extends UnlockResult {
  const UnlockWrongPassword();

  @override
  String toString() => 'UnlockWrongPassword()';
}

/// Header hỏng/không đọc được/quá lớn, vault mới hơn app hỗ trợ (AD-25), hoặc
/// mật khẩu đúng nhưng dữ liệu không giải mã được hay quá lớn
/// (`login.corrupt`). Không file nào bị xóa, không bao giờ dẫn tới xóa.
final class UnlockCorrupt extends UnlockResult {
  const UnlockCorrupt();

  @override
  String toString() => 'UnlockCorrupt()';
}

/// Lỗi của app chứ không phải của mật khẩu hay dữ liệu (`login.retry`).
/// Người dùng bấm "Đăng nhập" lại ngay. Hai nhánh:
///
/// - KDF không chạy được (thiếu bộ nhớ Argon2, isolate lỗi, ném; FR-7,
///   TC-6): lần thử đã ghi trước KDF được hoàn lại
///   (`LockoutGuard.revertAttempt`), thường là số lần thử còn lại không đổi;
///   nếu ghi hoàn lượt lỗi thì lần thử vẫn tính (fail closed). Nhánh này
///   không bao giờ dẫn tới xóa.
/// - Mật khẩu đúng ở lần thứ 10 mà ghi `failCount` 0 xuống `guard` lỗi cả
///   hai lần (ghi lại một lần, `DW-2.3-2`): không mở phiên. RAM đã về 0 nên
///   lần nhập kế ghi `failCount` 1 đè số 10 trên đĩa trước KDF. Lần ghi đó
///   cũng lỗi thì vẫn là [UnlockRetry] (không phải [UnlockUnavailable] với
///   lời khuyên khởi động lại app), cho tới khi một lần ghi trước KDF thành
///   công. Nhánh này **có thể** dẫn tới xóa: tắt app khi đĩa còn số 10 thì
///   lần mở sau thấy 10 và xóa vault (`DW-3.1-1`, rủi ro đã chấp nhận).
final class UnlockRetry extends UnlockResult {
  const UnlockRetry();

  @override
  String toString() => 'UnlockRetry()';
}

/// Không được thử lúc này (AD-8): đang trong thời gian chờ 30 phút sau lần
/// sai thứ 5–9 (đếm ngược lấy từ [AccountService.lockoutRemaining]), hoặc
/// đã hết lượt (`failCount` = 10). Không ghi lần thử, không chạy KDF (có thể
/// ghi mốc chờ vừa neo lại, AD-8).
final class UnlockLockedOut extends UnlockResult {
  const UnlockLockedOut();

  @override
  String toString() => 'UnlockLockedOut()';
}

/// Không ghi được lần thử xuống `guard` trước KDF (AD-8): lần thử bị hủy,
/// không chạy KDF, số lần thử còn lại không đổi (`create.unavailable`).
/// Ngoại lệ: khi đĩa có thể còn `failCount` 10 của lần nhập đúng trước đó
/// thì là [UnlockRetry] (`DW-2.3-2`).
final class UnlockUnavailable extends UnlockResult {
  const UnlockUnavailable();

  @override
  String toString() => 'UnlockUnavailable()';
}

/// Sai ở lần thứ 10 (`kcv` lệch, `failCount` đã ghi 10 trước KDF): phải xóa
/// toàn bộ dữ liệu (FR-4). `unlock` chưa xóa gì; UI chuyển sang S5, nơi gọi
/// [AccountService.wipe]. Mật khẩu đúng ở lần thứ 10 vẫn đăng nhập thường.
final class UnlockWipeRequired extends UnlockResult {
  const UnlockWipeRequired();

  @override
  String toString() => 'UnlockWipeRequired()';
}

/// Một lần [AccountService.unlock] khác đang chạy: lần gọi này không làm gì
/// (không ghi `guard`, không chạy KDF).
final class UnlockBusy extends UnlockResult {
  const UnlockBusy();

  @override
  String toString() => 'UnlockBusy()';
}

/// Lối vào duy nhất cho vòng đời tài khoản (AD-6): [bootstrap], [create],
/// [unlock]. `verify()` thêm ở story đổi mật khẩu/export.
///
/// Không method nào ném qua ranh giới lớp: mọi lỗi thành kết quả sealed.
class AccountService {
  AccountService({
    required SodiumSumo sodium,
    required this._random,
    required this._writer,
    required this._fileSync,
    required this._paths,
    required this._guard,
    required this._wipe,
    KekDeriver? deriveKek,
    this._nowMs,
    int Function()? nowUtcMs,
    this._dataFileCap = maxDataFileBytes,
    Future<FileSystemEntityType> Function(String path)? entityType,
  }) : _sodium = sodium,
       _deriveKek = deriveKek ?? kekDeriver(sodium),
       _nowUtcMs = nowUtcMs ?? _systemUtcMs,
       _entityType = entityType ?? _lstat;

  /// Trần kích thước `cards`/`recent`/`draft` (16 MiB), cùng một số cho cả hai
  /// chiều: mở khóa không đọc file lớn hơn ([UnlockCorrupt], không đọc cả
  /// file vào RAM), và `VaultSession.upsertCard` không ghi file lớn hơn
  /// (`DW-2.5-2`), nên file nào ghi được thì mở được. `draft` vượt trần thì
  /// không được ghi, và bị bỏ qua lúc mở khóa.
  static const maxDataFileBytes = 16 * 1024 * 1024;

  final SodiumSumo _sodium;
  final RandomSource _random;
  final AtomicFileWriter _writer;
  final FileSyncPort _fileSync;
  final PakPaths _paths;
  final LockoutGuard _guard;
  final WipeCoordinator _wipe;
  final KekDeriver _deriveKek;

  /// Đồng hồ của hiệu chỉnh KDF; `null` = `Stopwatch` mặc định.
  final int Function()? _nowMs;

  /// Giờ UTC epoch ms cho `createdAt` của card: mốc thời gian để sắp xếp,
  /// không phải hạn (hạn đo bằng đồng hồ đơn điệu, AD-9).
  final int Function() _nowUtcMs;

  /// Trần đọc và ghi của `cards`/`recent`/`draft` ([maxDataFileBytes]; test tiêm số
  /// nhỏ).
  final int _dataFileCap;

  /// `FileSystemEntity.type` không theo symlink; test tiêm để mô phỏng
  /// `stat` báo nhầm `notFound` (`DW-2.3-1`).
  final Future<FileSystemEntityType> Function(String path) _entityType;

  bool _creating = false;

  /// Có một lần [unlock] đang chạy; gọi chồng thì trả [UnlockBusy].
  bool _unlocking = false;

  /// Mật khẩu đúng ở lần thứ 10 nhưng ghi `failCount` 0 lỗi cả hai lần: đĩa
  /// có thể còn số 10 dù RAM đã về 0 (`DW-2.3-2`). Hết khi một lần ghi
  /// trước KDF thành công (đè số 10).
  bool _staleExhaustedOnDisk = false;

  /// Số lần thử còn lại trước khi bị chặn (FR-4), đọc từ RAM của
  /// [LockoutGuard]. Nguồn số {N} của `login.attempts`.
  int get attemptsLeft => _guard.state.attemptsLeft;

  /// Thời gian chờ còn lại trước khi được thử tiếp (FR-4, FR-6), trong
  /// `[0, 30 phút]`; `Duration.zero` = không phải chờ. Nguồn duy nhất của
  /// đếm ngược `login.lockout`. Đo bằng đồng hồ đơn điệu và `bootId` (AD-9);
  /// đọc đồng hồ lỗi thì trả đủ 30 phút (fail closed). Không ném.
  Future<Duration> lockoutRemaining() => _guard.waitRemaining();

  /// Trạng thái tài khoản lúc khởi động, chạy trước `runApp` (không có màn
  /// chờ, UX-DR30), theo thứ tự (AD-26): kiểm `vault/header` có tồn tại hay
  /// không → `WipeCoordinator.resumeIfNeeded` (nạp `guard` rồi quyết định
  /// xóa) → `LockoutGuard.normalize`. Không đọc vault.
  ///
  /// - `wiping` còn trên đĩa hoặc `failCount` ≥ 10 → [BootstrapWiping]: chưa
  ///   xóa gì, S5 gọi [wipe] để xóa nốt; không gọi `normalize`.
  /// - Không có `header` mà `vault/` còn entry hoặc `guard` sót → xóa im
  ///   lặng rồi [BootstrapNoAccount]; xóa lỗi → [BootstrapUnavailable].
  ///   Riêng khi liệt kê `vault/` lại thấy `header` (lần kiểm đầu báo nhầm,
  ///   `DW-2.3-1`) → [BootstrapUnavailable], không xóa gì.
  /// - Còn lại: chỉ ghi `guard` khi có `header` mà `guard` thiếu hoặc không
  ///   đọc được hay mốc chờ cần neo lại (AD-8).
  ///
  /// Thiếu `header` nghĩa là chưa có tài khoản đã commit (AD-7).
  Future<BootstrapResult> bootstrap() async {
    final bool hasAccount;
    try {
      final type = await _entityType(_paths.headerFile);
      hasAccount = type != FileSystemEntityType.notFound;
    } on Object {
      return const BootstrapUnavailable();
    }
    switch (await _wipe.resumeIfNeeded(hasAccount: hasAccount)) {
      case WipeResume.pending:
        return const BootstrapWiping();
      case WipeResume.failed:
        return const BootstrapUnavailable();
      case WipeResume.cleaned:
        return const BootstrapNoAccount();
      case WipeResume.notNeeded:
        break;
    }
    await _guard.normalize(hasAccount: hasAccount);
    return hasAccount
        ? const BootstrapHasAccount()
        : const BootstrapNoAccount();
  }

  /// Xóa toàn bộ dữ liệu (FR-12, AD-21): lối duy nhất để UI gọi xóa (lần sai
  /// thứ 10, xóa nốt khi khởi động, story 2.4). Không ném.
  Future<WipeResult> wipe() => _wipe.run();

  /// Tạo tài khoản với mật khẩu chính [password] (đã qua `PasswordPolicy`,
  /// AD-7):
  ///
  /// `ascii.encode` → salt 16 byte → hiệu chỉnh KDF (KEK của lần chạy cuối
  /// dùng thẳng) → DEK 32 byte → header → xóa `vault/` cũ → tạo `vault/` →
  /// fsync `pak/` → ghi `cards` rỗng → ghi `recent` rỗng → ghi `header`
  /// **cuối cùng** (điểm commit).
  ///
  /// Lỗi ở bất kỳ bước nào → [CreateFailure], không để lại `header`. Có
  /// `header` sẵn (tài khoản đã commit, theo `stat` hoặc theo danh sách
  /// `vault/`) thì từ chối, không xóa gì. Bản
  /// `Uint8List` của mật khẩu luôn bị wipe; KEK luôn bị hủy; DEK bị hủy trừ
  /// khi đã chuyển cho [VaultSession].
  Future<CreateResult> create(String password) async {
    if (_creating) {
      return const CreateFailure();
    }
    _creating = true;
    Uint8List? pw;
    SecureKey? kek;
    SecureKey? dek;
    try {
      pw = ascii.encode(password);
      final salt = _random.bytes(kdfSaltBytes);
      if (salt.length != kdfSaltBytes) {
        return const CreateFailure();
      }
      final calibrated = await calibrateVaultKdf(
        password: pw,
        salt: salt,
        derive: _deriveKek,
        nowMs: _nowMs,
      );
      if (calibrated == null) {
        return const CreateFailure();
      }
      kek = calibrated.kek;
      dek = _newDek();

      final header = HeaderCodec(_sodium).create(
        kek: kek,
        dek: dek,
        salt: salt,
        params: calibrated.params,
        random: _random,
      );
      if (header == null) {
        return const CreateFailure();
      }
      final headerBytes = HeaderCodec(_sodium).encode(header);
      final files = VaultFileCodec(_sodium, _random);
      final cards = files.encodeCards(const [], dek);
      final recent = files.encodeRecent(const [], dek);
      if (cards == null || recent == null) {
        return const CreateFailure();
      }

      if (!await _prepareVaultDir()) {
        return const CreateFailure();
      }
      if (await _writer.write(_paths.cardsFile, cards) is! AtomicWriteSuccess ||
          await _writer.write(_paths.recentFile, recent)
              is! AtomicWriteSuccess) {
        return const CreateFailure();
      }
      if (await _writer.write(_paths.headerFile, headerBytes)
          is! AtomicWriteSuccess) {
        // Lỗi sau rename (fsync thư mục) để lại `header` mới mà độ bền chưa
        // chắc: xóa để kết quả khớp với [CreateFailure], rồi fsync `vault/`
        // để lần xóa cũng bền (best-effort).
        await _deleteQuietly(_paths.headerFile);
        try {
          await _fileSync.fsyncDirectory(_paths.vaultDir);
        } on Object {
          // Lần tạo sau dọn cả `vault/`.
        }
        return const CreateFailure();
      }

      final session = VaultSession(
        dek: dek,
        cards: const [],
        recent: const [],
        cardStore: _cardStore(),
      );
      dek = null; // Đã chuyển quyền sở hữu cho phiên.
      return CreateSuccess(session);
    } on Object {
      return const CreateFailure();
    } finally {
      if (pw != null) {
        zero.wipe(pw);
      }
      _disposeQuietly(kek);
      _disposeQuietly(dek);
      _creating = false;
    }
  }

  /// Mở khóa bằng mật khẩu chính [password] (AD-4, AD-5, AD-8):
  ///
  /// đọc `header` → `HeaderCodec.decode` (hỏng → [UnlockCorrupt], không chạm
  /// `guard`, không chạy KDF) → `ascii.encode` → trùng chuỗi sai ngay trước
  /// → [UnlockWrongPassword] (không đếm, không KDF) → hết lượt hoặc đang chờ
  /// ([lockoutRemaining] > 0) → [UnlockLockedOut] (không ghi lần thử, không
  /// KDF; có thể ghi mốc chờ vừa neo lại) →
  /// ghi `failCount + 1` (cùng mốc chờ khi giá trị mới là 5–9) xuống `guard`
  /// (ghi hoặc đọc đồng hồ lỗi → [UnlockUnavailable], không KDF) → KDF → so
  /// `kcv` (lệch → nhớ digest, [UnlockWrongPassword]) → khớp:
  /// `recordSuccess()` → mở bọc DEK → giải mã `cards`/`recent`. Mọi lỗi khác
  /// → [UnlockCorrupt]. KDF lỗi (trả `null` hoặc ném) → hoàn lần thử đã ghi
  /// trước (`revertAttempt`) rồi [UnlockRetry], không bao giờ [UnlockCorrupt].
  /// `header` đọc tối đa `HeaderCodec.length + 1` byte, `cards`/`recent` tối
  /// đa [maxDataFileBytes] (hoặc trần tiêm qua constructor); vượt trần là
  /// [UnlockCorrupt].
  ///
  /// Lần sai thứ 10 (`kcv` lệch khi `failCount` đã là 10) → [UnlockWipeRequired];
  /// `unlock` không xóa gì. Mật khẩu đúng ở lần thứ 10 mà `recordSuccess`
  /// ghi lỗi → ghi lại đúng một lần; vẫn lỗi thì [UnlockRetry] và không mở
  /// phiên (`DW-2.3-2`): RAM đã về 0, lần nhập kế ghi `failCount` 1 đè số 10
  /// trên đĩa. Tới khi đè được, ghi trước KDF lỗi cũng là [UnlockRetry]
  /// chứ không phải [UnlockUnavailable]: lời khuyên khởi động lại app sẽ dẫn
  /// tới lần mở thấy 10 và xóa vault.
  ///
  /// `draft` không bao giờ dẫn tới [UnlockCorrupt] (ngoại lệ của AD-20): file
  /// thiếu, hỏng hay vượt trần là không có bản nháp, và file được để nguyên.
  /// Bản nháp thừa ([CardDraft.isRedundantFor], AD-7) bị xóa qua hàng đợi của
  /// phiên mới; xóa lỗi thì lần mở khóa sau lọc lại.
  ///
  /// Ngoài bản nháp thừa đó, chỉ ghi `guard`, không ghi hay xóa file vault
  /// nào. Bản `Uint8List` của mật khẩu luôn bị wipe; KEK luôn bị hủy; DEK bị
  /// hủy trừ khi đã chuyển cho [VaultSession]. Gọi chồng khi lần trước chưa
  /// xong thì trả [UnlockBusy] ngay: chỉ người gọi đầu nhận phiên.
  Future<UnlockResult> unlock(String password) async {
    // Kiểm và đặt cờ trước `await` đầu tiên: lần gọi chồng luôn thấy cờ.
    if (_unlocking) {
      return const UnlockBusy();
    }
    _unlocking = true;
    try {
      return await _unlock(password);
    } finally {
      _unlocking = false;
    }
  }

  Future<UnlockResult> _unlock(String password) async {
    Uint8List? pw;
    SecureKey? kek;
    SecureKey? dek;
    try {
      // Đọc tối đa `HeaderCodec.length + 1` byte: header dài hơn là hỏng,
      // không đọc cả file vào RAM.
      final headerBytes = await _readCapped(
        _paths.headerFile,
        HeaderCodec.length,
      );
      if (headerBytes == null) {
        return const UnlockCorrupt();
      }
      final codec = HeaderCodec(_sodium);
      final header = switch (codec.decode(headerBytes)) {
        HeaderOk(:final header) => header,
        HeaderCorrupt() => null,
      };
      if (header == null) {
        return const UnlockCorrupt();
      }
      pw = ascii.encode(password);
      if (_guard.isRepeatOfLastWrong(pw)) {
        return const UnlockWrongPassword();
      }
      if (_guard.state.exhausted) {
        return const UnlockLockedOut();
      }
      // Đang chờ sau lần sai thứ 5–9 (FR-4): từ chối trước khi đếm.
      if (await _guard.waitRemaining() > Duration.zero) {
        return const UnlockLockedOut();
      }
      // Ghi trước KDF: tắt app giữa chừng thì lần thử vẫn tính (FR-5).
      if (!await _guard.recordAttempt()) {
        // Đĩa có thể còn số 10 của người vừa nhập đúng: không khuyên khởi
        // động lại app (`DW-2.3-2`).
        return _staleExhaustedOnDisk
            ? const UnlockRetry()
            : const UnlockUnavailable();
      }
      _staleExhaustedOnDisk = false;
      try {
        kek = await _deriveKek(pw, header.salt, header.kdf);
      } on Object {
        kek = null;
      }
      if (kek == null) {
        // Lỗi của app, không phải của mật khẩu hay dữ liệu: hoàn lần thử đã
        // ghi trước KDF. Hoàn lỗi thì RAM vẫn giữ lần thử đã tính (fail
        // closed); đĩa có thể đã hoàn nếu lỗi sau rename.
        await _guard.revertAttempt();
        return const UnlockRetry();
      }
      if (!codec.kcvMatches(header, kek)) {
        _guard.rememberWrong(pw);
        if (_guard.state.failCount >= maxAttempts) {
          return const UnlockWipeRequired();
        }
        return const UnlockWrongPassword();
      }
      // Mật khẩu đúng: đặt lại bộ đếm trước mọi bước sau, kể cả khi dữ liệu
      // hỏng (AD-4).
      final wasLastAttempt = _guard.state.failCount >= maxAttempts;
      if (!await _guard.recordSuccess() && wasLastAttempt) {
        // Đĩa còn `failCount` 10 thì lần mở sau xóa vault của người vừa nhập
        // đúng: ghi lại một lần. Vẫn lỗi thì không mở phiên; RAM đã về 0 nên
        // lần nhập kế ghi 1 đè số 10 trước KDF (`DW-2.3-2`).
        if (!await _guard.recordSuccess()) {
          _staleExhaustedOnDisk = true;
          return const UnlockRetry();
        }
      }
      dek = codec.unwrapDek(header, kek);
      if (dek == null) {
        return const UnlockCorrupt();
      }
      final files = VaultFileCodec(_sodium, _random);
      final cardsBytes = await _readCapped(_paths.cardsFile, _dataFileCap);
      final recentBytes = await _readCapped(_paths.recentFile, _dataFileCap);
      if (cardsBytes == null || recentBytes == null) {
        return const UnlockCorrupt();
      }
      final cards = files.decodeCards(cardsBytes, dek);
      final recent = files.decodeRecent(recentBytes, dek);
      if (cards is! VaultFileOk<List<VaultCard>> ||
          recent is! VaultFileOk<List<RecentEntry>>) {
        return const UnlockCorrupt();
      }
      final draftBytes = await _readCapped(_paths.draftFile, _dataFileCap);
      final draft = switch (draftBytes) {
        null => null,
        final bytes => switch (files.decodeDraft(bytes, dek)) {
          VaultFileOk(:final value) => value,
          VaultFileCorrupt() => null,
        },
      };
      final session = VaultSession(
        dek: dek,
        cards: cards.value,
        recent: recent.value,
        cardStore: _cardStore(),
        draft: draft,
      );
      dek = null; // Đã chuyển quyền sở hữu cho phiên.
      if (draft != null && draft.isRedundantFor(cards.value)) {
        await session.discardDraft();
      }
      return UnlockSuccess(session);
    } on Object {
      return const UnlockCorrupt();
    } finally {
      if (pw != null) {
        zero.wipe(pw);
      }
      _disposeQuietly(kek);
      _disposeQuietly(dek);
    }
  }

  /// Đường ghi `vault/cards` và `vault/draft` của một phiên (AD-7, `DW-2.5-2`).
  CardStorePort _cardStore() => _VaultCardStore(
    codec: VaultFileCodec(_sodium, _random),
    random: _random,
    writer: _writer,
    fileSync: _fileSync,
    paths: _paths,
    nowUtcMs: _nowUtcMs,
    maxBytes: _dataFileCap,
  );

  /// DEK 32 byte từ [RandomSource], chép vào `SecureKey`; bản tạm trên heap
  /// Dart bị ghi đè 0 ngay sau đó.
  SecureKey _newDek() {
    final raw = _random.bytes(dekBytes);
    try {
      if (raw.length != dekBytes) {
        throw StateError('DEK sai độ dài');
      }
      return _sodium.secureCopy(raw);
    } finally {
      zero.wipe(raw);
    }
  }

  /// Xóa `vault/` cũ nếu có (không theo symlink), tạo lại thư mục rỗng rồi
  /// fsync `pak/`. Từ chối (`false`) khi đã có `header`, theo `stat` hoặc
  /// theo danh sách `vault/` (`stat` có thể báo nhầm `notFound`,
  /// `DW-2.3-1`). `pak/` do `StorageBootstrap` tạo; ở đây không tạo thư mục
  /// cha.
  Future<bool> _prepareVaultDir() async {
    final headerType = await _entityType(_paths.headerFile);
    if (headerType != FileSystemEntityType.notFound) {
      return false;
    }
    if (await vaultListsHeader(_paths, entityType: _entityType)) {
      return false;
    }
    final vault = _paths.vaultDir;
    switch (await FileSystemEntity.type(vault, followLinks: false)) {
      case FileSystemEntityType.directory:
        await Directory(vault).delete(recursive: true);
      case FileSystemEntityType.link:
        await Link(vault).delete();
      case FileSystemEntityType.notFound:
        break;
      default:
        await File(vault).delete();
    }
    await Directory(vault).create();
    await _fileSync.fsyncDirectory(_paths.pakDir);
    return true;
  }
}

/// [CardStorePort] của phiên: `VaultFileCodec.encodeCards` → kiểm trần →
/// `AtomicFileWriter` vào `vault/cards`; `vault/draft` cùng đường, cùng trần.
final class _VaultCardStore implements CardStorePort {
  _VaultCardStore({
    required this._codec,
    required this._random,
    required this._writer,
    required this._fileSync,
    required this._paths,
    required this._nowUtcMs,
    required this._maxBytes,
  });

  final VaultFileCodec _codec;
  final RandomSource _random;
  final AtomicFileWriter _writer;
  final FileSyncPort _fileSync;
  final PakPaths _paths;
  final int Function() _nowUtcMs;
  final int _maxBytes;

  @override
  String newId() => uuidV4(_random);

  @override
  int nowUtcMs() => _nowUtcMs();

  @override
  Future<CardWriteResult> write(List<VaultCard> cards, SecureKey dek) async {
    try {
      final bytes = _codec.encodeCards(cards, dek);
      if (bytes == null) {
        return const CardWriteFailure();
      }
      // Trần ghi = trần đọc của lần mở khóa (`DW-2.5-2`).
      if (bytes.length > _maxBytes) {
        return const CardWriteTooLarge();
      }
      return switch (await _writer.write(_paths.cardsFile, bytes)) {
        AtomicWriteSuccess() => const CardWriteSuccess(),
        AtomicWriteFailure(error: AtomicWriteError.notDurable) =>
          await _commitRenamed(),
        AtomicWriteFailure() => const CardWriteFailure(),
      };
    } on Object {
      return const CardWriteFailure();
    }
  }

  /// `cards` mới đã nằm ở file đích nhưng fsync `vault/` lỗi: là đã commit
  /// (AD-7), để RAM không lệch với đĩa (`DW-3.5-1`). fsync lại một lần cho
  /// lần đổi tên bền; vẫn lỗi thì chỉ mất điện ngay lúc này mới có thể đưa
  /// file về bản cũ, vẫn nguyên vẹn.
  Future<CardWriteResult> _commitRenamed() async {
    try {
      await _fileSync.fsyncDirectory(_paths.vaultDir);
    } on Object {
      // Lần ghi hay xóa kế tiếp trong `vault/` fsync lại thư mục.
    }
    return const CardWriteSuccess();
  }

  @override
  Future<bool> writeDraft(CardDraft draft, SecureKey dek) async {
    try {
      final bytes = _codec.encodeDraft(draft, dek);
      if (bytes == null || bytes.length > _maxBytes) {
        return false;
      }
      return await _writer.write(_paths.draftFile, bytes) is AtomicWriteSuccess;
    } on Object {
      return false;
    }
  }

  /// Xóa rồi fsync `vault/` để lần xóa bền qua mất điện. fsync lỗi là chưa
  /// xong: lần thử lại chạy tiếp dù file đã mất.
  @override
  Future<bool> deleteDraft() async {
    try {
      final file = File(_paths.draftFile);
      if (await file.exists()) {
        await file.delete();
      }
      await _fileSync.fsyncDirectory(_paths.vaultDir);
      return true;
    } on Object {
      return false;
    }
  }
}

int _systemUtcMs() => DateTime.now().toUtc().millisecondsSinceEpoch;

Future<FileSystemEntityType> _lstat(String path) =>
    FileSystemEntity.type(path, followLinks: false);

Future<void> _deleteQuietly(String path) async {
  try {
    final file = File(path);
    if (await file.exists()) {
      await file.delete();
    }
  } on Object {
    // Lần tạo sau dọn cả `vault/`.
  }
}

/// Bytes của file, hoặc `null` khi không có file, không phải file thường,
/// lớn hơn [maxBytes] hay đọc lỗi. Chỉ đọc tối đa `maxBytes + 1` byte.
Future<Uint8List?> _readCapped(String path, int maxBytes) async {
  try {
    if (await FileSystemEntity.type(path) != FileSystemEntityType.file) {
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

void _disposeQuietly(SecureKey? key) {
  try {
    key?.dispose();
  } on Object {
    // Khóa đã hủy.
  }
}
