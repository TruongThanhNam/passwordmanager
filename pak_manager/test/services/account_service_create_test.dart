import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pak_manager/core/crypto/kdf.dart';
import 'package:pak_manager/core/format/header_codec.dart';
import 'package:pak_manager/core/format/vault_file_codec.dart';
import 'package:pak_manager/core/io/atomic_file_writer.dart';
import 'package:pak_manager/services/account_service.dart';
import 'package:pak_manager/services/vault_session.dart';

import '../support/account_harness.dart';
import '../support/port_fakes.dart';

void main() {
  setUpAccountService();

  group('create', () {
    test('ad07_create_commits_cards_then_recent_then_header_last', () async {
      final sync = RecordingFileSync();
      final commits = <String>[];
      final random = CountingRandom();
      final s = service(
        writer: recordingWriter(sync, commits),
        fileSync: sync,
        random: random,
      );

      final result = await s.create(accountPassword);

      expect(result, isA<CreateSuccess>());
      expect(commits, ['cards', 'recent', 'header']);
      // KEK chỉ dùng để bọc DEK: hủy ngay cả khi thành công.
      expectKeksDisposed();
      expect(vaultNames(), ['cards', 'header', 'recent']);
      // fsync `pak/` sau khi tạo `vault/`, rồi `vault/` sau mỗi lần ghi.
      expect(sync.calls, [
        paths.pakDir,
        paths.vaultDir,
        paths.vaultDir,
        paths.vaultDir,
      ]);
      // salt → DEK → nonce bọc DEK → nonce `cards` → nonce `recent`.
      expect(random.requested, [16, 32, 24, 24, 24]);

      // Header đọc lại được, khóa đúng KEK, mở bọc ra DEK mở được hai file.
      final codec = HeaderCodec(sodium);
      final decoded = codec.decode(File(paths.headerFile).readAsBytesSync());
      expect(decoded, isA<HeaderOk>());
      final header = (decoded as HeaderOk).header;
      expect(header.kdf, KdfParams.start);
      final kek = sodium.secureCopy(accountKekBytes());
      addTearDown(kek.dispose);
      expect(codec.kcvMatches(header, kek), isTrue);
      final dek = codec.unwrapDek(header, kek)!;
      addTearDown(dek.dispose);
      final files = VaultFileCodec(sodium, random);
      expect(
        files.decodeCards(File(paths.cardsFile).readAsBytesSync(), dek),
        isA<VaultFileOk<List<Object?>>>().having(
          (r) => r.value,
          'value',
          isEmpty,
        ),
      );
      expect(
        files.decodeRecent(File(paths.recentFile).readAsBytesSync(), dek),
        isA<VaultFileOk<List<Object?>>>().having(
          (r) => r.value,
          'value',
          isEmpty,
        ),
      );

      final session = (result as CreateSuccess).session;
      expect(session.isLocked, isFalse);
      expect((session.readCards() as SessionOk).value, isEmpty);
      expect((session.readRecent() as SessionOk).value, isEmpty);
      session.lock();
      expect(await s.bootstrap(), isA<BootstrapHasAccount>());
    });

    test('ad07_create_cleans_partial_vault_first', () async {
      Directory('${paths.vaultDir}${Platform.pathSeparator}junk')
          .createSync(recursive: true);
      File(paths.cardsFile).writeAsBytesSync([1]);
      File(paths.recentFile).writeAsBytesSync([2]);
      File(paths.draftFile).writeAsBytesSync([3]);
      final sync = RecordingFileSync();
      final s = service(writer: AtomicFileWriter(sync), fileSync: sync);

      final result = await s.create(accountPassword);

      expect(result, isA<CreateSuccess>());
      expect(vaultNames(), ['cards', 'header', 'recent']);
      expect(File(paths.cardsFile).readAsBytesSync(), isNot([1]));
      (result as CreateSuccess).session.lock();
    });

    // Mỗi trường hợp một sandbox mới: tạo hai lần trong cùng thư mục thì
    // lần hai phải xóa `vault/` vừa ghi, dễ vấp lỗi khóa file trên Windows.
    for (final existing in [null, 4]) {
      test(
        'ad08_create_never_reads_or_writes_guard_${existing ?? 'none'}',
        () async {
          if (existing != null) {
            writeGuard(existing);
          }
          final before = guardBytes();
          final sync = RecordingFileSync();
          final s = service(writer: AtomicFileWriter(sync), fileSync: sync);

          final result = await s.create(accountPassword);

          expect(result, isA<CreateSuccess>());
          expect(guardBytes(), before);
          // `create` không nạp `guard`: RAM vẫn là trạng thái ban đầu.
          expect(s.attemptsLeft, 10);
          (result as CreateSuccess).session.lock();
        },
      );
    }

    test('ad07_create_refuses_when_header_exists', () async {
      Directory(paths.vaultDir).createSync();
      File(paths.headerFile).writeAsBytesSync([7, 7]);
      File(paths.cardsFile).writeAsBytesSync([8]);
      final sync = RecordingFileSync();
      final s = service(writer: AtomicFileWriter(sync), fileSync: sync);

      expect(await s.create(accountPassword), isA<CreateFailure>());
      // KDF chạy trước bước kiểm `header`: KEK đã sinh thì phải bị hủy.
      expectKeksDisposed();
      // Tài khoản đã commit: không xóa, không ghi gì.
      expect(File(paths.headerFile).readAsBytesSync(), [7, 7]);
      expect(File(paths.cardsFile).readAsBytesSync(), [8]);
      expect(sync.calls, isEmpty);
    });

    test('ad07_kdf_failure_creates_nothing', () async {
      final sync = RecordingFileSync();
      final s = service(
        writer: AtomicFileWriter(sync),
        fileSync: sync,
        derive: (_, _, _) async => null,
      );

      expect(await s.create(accountPassword), isA<CreateFailure>());
      expect(Directory(paths.vaultDir).existsSync(), isFalse);
      expect(sync.calls, isEmpty);
    });

    for (final failFile in ['cards', 'recent', 'header']) {
      test(
        'ad07_nfr11_write_failure_on_${failFile}_leaves_no_header',
        () async {
          final sync = RecordingFileSync();
          final commits = <String>[];
          final s = service(
            writer: recordingWriter(sync, commits, failFile: failFile),
            fileSync: sync,
          );

          expect(await s.create(accountPassword), isA<CreateFailure>());
          expectKeksDisposed();
          expect(File(paths.headerFile).existsSync(), isFalse);
          expect(commits, isNot(contains('header')));
          expect(vaultNames().where((n) => n.endsWith('.tmp')), isEmpty);
          expect(await s.bootstrap(), isA<BootstrapNoAccount>());
        },
      );
    }

    test('ad07_fsync_failure_after_header_rename_removes_header', () async {
      // Lần fsync thứ 4 là `vault/` sau khi rename `header`.
      final sync = RecordingFileSync(failAt: 4);
      final s = service(writer: AtomicFileWriter(sync), fileSync: sync);

      expect(await s.create(accountPassword), isA<CreateFailure>());
      expect(File(paths.headerFile).existsSync(), isFalse);
      expectKeksDisposed();
      // Sau khi xóa `header`, fsync `vault/` lần nữa để lần xóa bền.
      expect(sync.calls, hasLength(5));
      expect(sync.calls.last, paths.vaultDir);
      expect(await s.bootstrap(), isA<BootstrapNoAccount>());
    });

    test('ad07_missing_pak_dir_is_a_failure_not_a_throw', () async {
      Directory(paths.pakDir).deleteSync(recursive: true);
      final sync = RecordingFileSync();
      final s = service(writer: AtomicFileWriter(sync), fileSync: sync);

      expect(await s.create(accountPassword), isA<CreateFailure>());
      // Không tạo thư mục cha `pak/`.
      expect(Directory(paths.pakDir).existsSync(), isFalse);
    });

    test(
      'ad22accountPassword_bytes_are_wiped_on_success_and_failure',
      () async {
        for (final ok in [true, false]) {
          Uint8List? seen;
          final sync = RecordingFileSync();
          final s = service(
            writer: AtomicFileWriter(sync),
            fileSync: sync,
            derive: (password, _, _) async {
              seen = password;
              expect(password, isNot(everyElement(0)));
              return ok ? sodium.secureCopy(accountKekBytes()) : null;
            },
          );

          final result = await s.create(accountPassword);

          expect(result, ok ? isA<CreateSuccess>() : isA<CreateFailure>());
          expect(seen, hasLength(accountPassword.length));
          expect(seen, everyElement(0));
          if (result is CreateSuccess) {
            result.session.lock();
          }
          if (Directory(paths.vaultDir).existsSync()) {
            Directory(paths.vaultDir).deleteSync(recursive: true);
          }
        }
      },
    );

    test('ux_dr10_concurrent_create_runs_once', () async {
      final gate = Completer<void>();
      var derives = 0;
      final sync = RecordingFileSync();
      final s = service(
        writer: AtomicFileWriter(sync),
        fileSync: sync,
        derive: (_, _, _) async {
          derives++;
          await gate.future;
          return sodium.secureCopy(accountKekBytes());
        },
      );

      final first = s.create(accountPassword);
      final second = await s.create(accountPassword);
      gate.complete();

      expect(second, isA<CreateFailure>());
      final result = await first;
      expect(result, isA<CreateSuccess>());
      expect(derives, 1);
      (result as CreateSuccess).session.lock();
    });
  });
}
