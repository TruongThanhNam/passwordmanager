import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pak_manager/core/format/guard_codec.dart';
import 'package:pak_manager/core/guard/guard_state.dart';
import 'package:pak_manager/core/io/atomic_file_writer.dart';
import 'package:pak_manager/services/account_service.dart';

import '../support/account_harness.dart';
import '../support/port_fakes.dart';

void main() {
  setUpAccountService();

  group('bootstrap', () {
    test('fr01_ad07_no_header_means_no_account', () async {
      final sync = RecordingFileSync();
      final s = service(writer: AtomicFileWriter(sync), fileSync: sync);

      expect(await s.bootstrap(), isA<BootstrapNoAccount>());

      // Cài mới: không xóa gì, không ghi gì.
      expect(sync.calls, isEmpty);
      expect(guardBytes(), isNull);
      expect(Directory(paths.vaultDir).existsSync(), isFalse);
    });

    test('fr01_ad07_header_means_has_account', () async {
      final sync = RecordingFileSync();
      final s = service(writer: AtomicFileWriter(sync), fileSync: sync);
      Directory(paths.vaultDir).createSync();
      File(paths.headerFile).writeAsBytesSync([9]);

      expect(await s.bootstrap(), isA<BootstrapHasAccount>());
      expect(File(paths.headerFile).readAsBytesSync(), [9]);
    });

    test('ad08_header_without_guard_recreates_guard_at_zero', () async {
      final sync = RecordingFileSync();
      final s = service(writer: AtomicFileWriter(sync), fileSync: sync);
      Directory(paths.vaultDir).createSync();
      File(paths.headerFile).writeAsBytesSync([9]);

      expect(await s.bootstrap(), isA<BootstrapHasAccount>());
      expect(guardBytes(), GuardCodec.encode(GuardState.initial));
      expect(s.attemptsLeft, 10);
      expect(sync.calls, [paths.pakDir]);
    });

    test('ad08_header_with_unreadable_guard_recreates_guard_at_zero', () async {
      final sync = RecordingFileSync();
      final s = service(writer: AtomicFileWriter(sync), fileSync: sync);
      Directory(paths.vaultDir).createSync();
      File(paths.headerFile).writeAsBytesSync([9]);
      File(paths.guardFile).writeAsBytesSync(utf8.encode('{"v":1}'));

      expect(await s.bootstrap(), isA<BootstrapHasAccount>());
      expect(guardBytes(), GuardCodec.encode(GuardState.initial));
      expect(s.attemptsLeft, 10);
    });

    test('ad08_guard_recreate_failure_keeps_zero_in_ram', () async {
      final sync = RecordingFileSync(failAlways: true);
      final s = service(writer: AtomicFileWriter(sync), fileSync: sync);
      Directory(paths.vaultDir).createSync();
      File(paths.headerFile).writeAsBytesSync([9]);
      File(paths.guardFile).writeAsBytesSync([0xff]);

      expect(await s.bootstrap(), isA<BootstrapHasAccount>());
      expect(s.attemptsLeft, 10);
    });

    test('fr04_fr06_bootstrap_loads_saved_count', () async {
      final sync = RecordingFileSync();
      final s = service(writer: AtomicFileWriter(sync), fileSync: sync);
      Directory(paths.vaultDir).createSync();
      File(paths.headerFile).writeAsBytesSync([9]);
      writeGuard(3);
      final before = guardBytes();

      expect(await s.bootstrap(), isA<BootstrapHasAccount>());
      expect(s.attemptsLeft, 7);
      expect(guardBytes(), before);
      expect(sync.calls, isEmpty);
    });

    test('ad26_fr12_wiping_flag_returns_wiping_without_deleting', () async {
      final sync = RecordingFileSync();
      final s = service(writer: AtomicFileWriter(sync), fileSync: sync);
      // Tắt giữa xóa: `header` đã mất, còn một phần file.
      Directory(paths.vaultDir).createSync();
      File(paths.cardsFile).writeAsBytesSync([1, 2, 3]);
      File(paths.draftFile).writeAsBytesSync([4]);
      File(paths.guardFile).writeAsBytesSync(
        GuardCodec.encode(const GuardState(failCount: 4, wiping: true)),
      );
      final before = guardBytes();

      expect(await s.bootstrap(), isA<BootstrapWiping>());

      // Chưa xóa gì, chưa ghi gì: S5 mới chạy `wipe()`.
      expect(vaultNames(), ['cards', 'draft']);
      expect(guardBytes(), before);
      expect(sync.calls, isEmpty);
    });

    test('ad26_fr04_exhausted_count_returns_bootstrap_wiping', () async {
      final sync = RecordingFileSync();
      final s = service(writer: AtomicFileWriter(sync), fileSync: sync);
      // Tắt app lúc kiểm lần 10: còn đủ file, có `header`.
      Directory(paths.vaultDir).createSync();
      File(paths.headerFile).writeAsBytesSync([9]);
      File(paths.cardsFile).writeAsBytesSync([1]);
      writeGuard(10);
      final before = guardBytes();

      expect(await s.bootstrap(), isA<BootstrapWiping>());

      expect(vaultNames(), ['cards', 'header']);
      expect(guardBytes(), before);
      expect(sync.calls, isEmpty);

      // Xóa nốt rồi mở lại: về S1.
      expect(await s.wipe(), isA<WipeDone>());
      expect(vaultNames(), isEmpty);
      expect(await s.bootstrap(), isA<BootstrapNoAccount>());
    });

    test('ad26_fr12_no_header_with_leftover_files_cleans_silently', () async {
      final sync = RecordingFileSync();
      final s = service(writer: AtomicFileWriter(sync), fileSync: sync);
      // Mất `header`, còn `cards`/`recent`/`draft`.
      Directory(paths.vaultDir).createSync();
      File(paths.cardsFile).writeAsBytesSync([1, 2, 3]);
      File(paths.recentFile).writeAsBytesSync([4, 5, 6]);
      File(paths.draftFile).writeAsBytesSync([7]);

      expect(await s.bootstrap(), isA<BootstrapNoAccount>());

      expect(Directory(paths.vaultDir).existsSync(), isFalse);
      expect(diskState(), GuardState.initial);
      expect(s.attemptsLeft, 10);
    });

    test('ad08_ad26_no_header_with_stale_guard_resets_guard', () async {
      final sync = RecordingFileSync();
      final s = service(writer: AtomicFileWriter(sync), fileSync: sync);
      writeGuard(6);

      expect(await s.bootstrap(), isA<BootstrapNoAccount>());

      expect(diskState(), GuardState.initial);
      expect(s.attemptsLeft, 10);
      expect(await s.lockoutRemaining(), Duration.zero);
    });

    test('ad26_ad07_header_listed_but_stat_missing_deletes_nothing', () async {
      final sync = RecordingFileSync();
      final s = service(
        writer: AtomicFileWriter(sync),
        fileSync: sync,
        entityType: blindToHeader,
      );
      Directory(paths.vaultDir).createSync();
      File(paths.headerFile).writeAsBytesSync([1, 2, 3]);
      File(paths.cardsFile).writeAsBytesSync([4]);
      writeGuard(2);
      final guardBefore = guardBytes();

      // Lần kiểm thứ hai (liệt kê `vault/`) thấy `header`: không dọn im lặng.
      expect(await s.bootstrap(), isA<BootstrapUnavailable>());

      expect(vaultNames(), ['cards', 'header']);
      expect(guardBytes(), guardBefore);
      expect(wipeSteps, isEmpty);
      expect(sync.calls, isEmpty);

      // `create()` cũng không dọn `vault/` khi danh sách còn `header`.
      expect(await s.create(accountPassword), isA<CreateFailure>());
      expect(vaultNames(), ['cards', 'header']);
      expect(File(paths.headerFile).readAsBytesSync(), [1, 2, 3]);
    });

    test('ad26_ad07_create_with_vault_stat_missing_deletes_nothing', () async {
      // `stat` báo nhầm `notFound` cho cả `vault/` lẫn `header`: lần kiểm
      // thứ hai vẫn liệt kê `vault/` nên `create()` không dọn (`DW-2.3-1`).
      final sync = RecordingFileSync();
      final s = service(
        writer: AtomicFileWriter(sync),
        fileSync: sync,
        entityType: (path) async =>
            path == paths.headerFile || path == paths.vaultDir
            ? FileSystemEntityType.notFound
            : FileSystemEntity.type(path, followLinks: false),
      );
      Directory(paths.vaultDir).createSync();
      File(paths.headerFile).writeAsBytesSync([1, 2, 3]);
      File(paths.cardsFile).writeAsBytesSync([4]);

      expect(await s.create(accountPassword), isA<CreateFailure>());

      expect(vaultNames(), ['cards', 'header']);
      expect(File(paths.headerFile).readAsBytesSync(), [1, 2, 3]);
    });

    test('ad26_cleanup_failure_is_bootstrap_unavailable', () async {
      final sync = RecordingFileSync(failAlways: true);
      final s = service(writer: AtomicFileWriter(sync), fileSync: sync);
      Directory(paths.vaultDir).createSync();
      File(paths.cardsFile).writeAsBytesSync([1]);

      // `markWiping` không ghi được `guard` nên chưa xóa gì.
      expect(await s.bootstrap(), isA<BootstrapUnavailable>());
      expect(vaultNames(), ['cards']);
    });
  });
}
