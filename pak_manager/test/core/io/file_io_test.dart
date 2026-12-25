import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pak_manager/core/io/file_io.dart';

import '../../support/sandbox.dart';

void main() {
  late Directory sandbox;
  late String path;

  setUp(() {
    sandbox = Directory.systemTemp.createTempSync('pak_file_io_');
    path = '${sandbox.path}${Platform.pathSeparator}f';
  });
  tearDown(() => deleteSandbox(sandbox));

  test('nfr11_read_capped_accepts_cap_and_rejects_one_byte_more', () async {
    File(path).writeAsBytesSync([1, 2, 3]);
    expect(await readCapped(path, 3), [1, 2, 3]);
    expect(await readCapped(path, 2), isNull);
  });

  test('nfr11_read_capped_missing_or_directory_is_null', () async {
    expect(await readCapped(path, 3), isNull);
    expect(await readCapped(sandbox.path, 3), isNull);
  });

  test('ad08_read_capped_can_refuse_symlink', () async {
    File(path).writeAsBytesSync([1]);
    final link = '$path.link';
    try {
      Link(link).createSync(path);
    } on FileSystemException {
      markTestSkipped('máy không cho tạo symlink');
      return;
    }
    expect(await readCapped(link, 3), [1]);
    expect(await readCapped(link, 3, followLinks: false), isNull);
  });

  test('nfr11_delete_quietly_removes_file_and_ignores_missing', () async {
    File(path).writeAsBytesSync([1]);
    await deleteQuietly(path);
    expect(File(path).existsSync(), isFalse);
    await deleteQuietly(path);
  });
}
