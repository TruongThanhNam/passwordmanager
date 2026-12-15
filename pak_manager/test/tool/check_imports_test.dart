import 'package:flutter_test/flutter_test.dart';

import '../../tool/check_imports.dart';

const _fixtures = 'test/fixtures/check_imports';

List<String> _locations(List<Violation> violations) => [
  for (final v in violations) '${v.path}:${v.line}',
];

void main() {
  group('checkTree trên fixture', () {
    test('ad02_clean_tree_has_no_violation', () {
      expect(checkTree('$_fixtures/clean'), isEmpty);
    });

    test('ad01_forbidden_ui_and_http_imports_all_reported', () {
      final violations = checkTree('$_fixtures/forbidden_ui');
      expect(_locations(violations), [
        'lib/services/forbidden.dart:1',
        'lib/services/forbidden.dart:2',
        'lib/services/forbidden.dart:3',
        'lib/services/forbidden.dart:4',
      ]);
      expect(violations[0].reason, contains('package:flutter/material.dart'));
      expect(violations[1].reason, contains('package:flutter/cupertino.dart'));
      expect(violations[2].reason, contains('material_ui'));
      expect(violations[3].reason, contains('package:http'));
    });

    test('ad02_features_cannot_import_core_internals_platform_or_dart_io', () {
      final violations = checkTree('$_fixtures/features_core');
      const file = 'lib/features/cards/card_list.dart';
      expect(_locations(violations), [
        '$file:1',
        '$file:2',
        '$file:3',
        '$file:4',
        '$file:5',
        '$file:6',
        '$file:9',
      ]);
      expect(violations[0].reason, contains('lib/core/crypto/kdf.dart'));
      expect(
        violations[1].reason,
        contains('lib/core/format/vault_file_codec.dart'),
      );
      expect(
        violations[2].reason,
        contains('lib/core/io/atomic_file_writer.dart'),
      );
      expect(violations[3].reason, contains('lib/core/ports/clock_port.dart'));
      expect(violations[4].reason, contains('lib/platform/'));
      expect(violations[5].reason, contains('dart:io'));
      // Đường dẫn tương đối được chuẩn hóa trước khi so.
      expect(violations[6].reason, contains('lib/core/crypto/kdf.dart'));
    });

    test('ad02_core_must_be_pure_dart', () {
      final violations = checkTree('$_fixtures/core_impure');
      const file = 'lib/core/model/card.dart';
      expect(_locations(violations), [
        '$file:1',
        '$file:2',
        '$file:3',
        '$file:4',
        '$file:5',
      ]);
      expect(violations[0].reason, contains('package:flutter'));
      expect(violations[1].reason, contains('dart:ui'));
      expect(violations[2].reason, contains('package:path'));
      expect(
        violations[3].reason,
        contains('lib/services/account_service.dart'),
      );
      expect(violations[4].reason, contains('lib/features/auth/login.dart'));
    });

    test('ad02_only_core_io_may_import_dart_io', () {
      final violations = checkTree('$_fixtures/core_dart_io');
      expect(_locations(violations), ['lib/core/model/a.dart:1']);
      expect(violations.single.reason, contains('lib/core/io/'));
    });

    test('ad12_ad16_forbidden_apis_reported_comments_ignored', () {
      final violations = checkTree('$_fixtures/forbidden_api');
      expect(_locations(violations), [
        'lib/services/net.dart:5',
        'lib/services/net.dart:6',
        'lib/services/net_alias.dart:4',
        'lib/services/net_alias.dart:5',
        'lib/services/net_alias.dart:7',
        'lib/services/rng.dart:4',
      ]);
      expect(violations[0].reason, contains('HttpClient'));
      expect(violations[1].reason, contains('Socket'));
      expect(violations[2].reason, contains('ServerSocket'));
      expect(violations[3].reason, contains('RawSocket'));
      expect(violations[4].reason, contains('stdout'));
      expect(violations[5].reason, contains('Random'));
    });

    test('ad02_only_main_may_import_platform_services_stay_above_core', () {
      final violations = checkTree('$_fixtures/platform_access');
      const platform = 'lib/platform/pigeon_ports.dart';
      const services = 'lib/services/storage.dart';
      // main.dart được import plugin và lib/platform/; lib/platform/ được
      // import plugin.
      expect(_locations(violations), [
        'lib/error_policy.dart:1',
        'lib/l10n/strings.dart:1',
        '$platform:3',
        '$platform:4',
        '$services:1',
        '$services:2',
        '$services:3',
        '$services:4',
        '$services:7',
      ]);
      expect(violations[0].reason, contains('lib/main.dart'));
      expect(violations[1].reason, contains('lib/main.dart'));
      expect(violations[2].reason, contains('lib/platform không được'));
      expect(violations[2].reason, contains('lib/services/'));
      expect(violations[3].reason, contains('lib/platform không được'));
      expect(violations[3].reason, contains('lib/features/'));
      expect(violations[4].reason, contains('lib/services'));
      expect(violations[4].reason, contains('lib/platform/'));
      expect(violations[5].reason, contains('lib/platform/'));
      expect(violations[6].reason, contains('lib/features/'));
      expect(violations[7].reason, contains('lib/features/'));
      expect(violations[8].reason, contains('package:path_provider'));
    });

    test('ad02_plugin_packages_only_in_platform_or_main', () {
      for (final package in ['path_provider', 'share_plus', 'file_selector']) {
        final source = "import 'package:$package/$package.dart';";
        expect(
          checkSource('lib/services/a.dart', source).single.reason,
          contains('package:$package'),
        );
        expect(checkSource('lib/platform/a.dart', source), isEmpty);
        expect(checkSource('lib/main.dart', source), isEmpty);
      }
    });

    test('ad02_project_lib_is_clean', () {
      expect(checkTree('.'), isEmpty);
    });
  });

  group('checkSource', () {
    test('ad02_files_outside_lib_are_not_checked', () {
      expect(
        checkSource('tool/x.dart', "import 'package:flutter/material.dart';"),
        isEmpty,
      );
    });

    test('ad02_windows_separators_are_normalized', () {
      final violations = checkSource(
        r'lib\features\auth\a.dart',
        "import '../../core/crypto/kdf.dart';",
      );
      expect(
        violations.single.toString(),
        startsWith('lib/features/auth/a.dart:1: '),
      );
    });

    test('ad02_commented_out_import_is_ignored', () {
      const source = '''
// import 'package:flutter/material.dart';
/* import 'package:http/http.dart'; */
''';
      expect(checkSource('lib/a.dart', source), isEmpty);
    });

    test('ad02_multiline_and_export_directives_are_checked', () {
      const source = '''
export 'package:flutter/material.dart'
    show Colors;
import
    'package:http/http.dart'
    as http;
''';
      expect(_locations(checkSource('lib/a.dart', source)), [
        'lib/a.dart:1',
        'lib/a.dart:3',
      ]);
    });

    test('ad02_conditional_import_checks_every_uri', () {
      const source =
          "import 'stub.dart' if (dart.library.io) 'package:http/http.dart';";
      expect(
        checkSource('lib/a.dart', source).single.reason,
        contains('package:http'),
      );
    });

    test('ad02_hide_combinator_is_not_api_use', () {
      expect(
        checkSource('lib/services/a.dart', "import 'dart:io' hide HttpClient;"),
        isEmpty,
      );
    });

    test('ad02_api_inside_string_interpolation_is_reported', () {
      const source = '''
import 'dart:io';
final s = 'x \${HttpClient()}';
''';
      expect(_locations(checkSource('lib/services/a.dart', source)), [
        'lib/services/a.dart:2',
      ]);
    });

    test('ad02_api_inside_plain_string_is_ignored', () {
      const source = '''
import 'dart:math';
const s = 'Random';
''';
      expect(checkSource('lib/services/a.dart', source), isEmpty);
    });

    test('ad12_every_socket_and_log_api_is_reported', () {
      const source = '''
import 'dart:io';
final a = WebSocket.connect('ws://x');
final b = SecureSocket.connect('x', 1);
final c = RawSynchronousSocket.connectSync('x', 1);
void d() => stderr.writeln('x');
''';
      final violations = checkSource('lib/services/a.dart', source);
      expect(_locations(violations), [
        'lib/services/a.dart:2',
        'lib/services/a.dart:3',
        'lib/services/a.dart:4',
        'lib/services/a.dart:5',
      ]);
      expect(violations[0].reason, contains('WebSocket'));
      expect(violations[1].reason, contains('SecureSocket'));
      expect(violations[2].reason, contains('RawSynchronousSocket'));
      expect(violations[3].reason, contains('stderr'));
    });

    test('ad12_flutter_network_apis_reported_without_dart_io', () {
      const source = '''
import 'package:cupertino_ui/cupertino_ui.dart';
final a = Image.network('https://x');
const b = NetworkImage('https://x');
final c = NetworkAssetBundle(Uri());
''';
      expect(_locations(checkSource('lib/features/a.dart', source)), [
        'lib/features/a.dart:2',
        'lib/features/a.dart:3',
        'lib/features/a.dart:4',
      ]);
    });

    test('ad17_clipboard_set_data_is_reported_anywhere_in_lib', () {
      const source = '''
import 'package:flutter/services.dart' as services;
import 'package:cupertino_ui/cupertino_ui.dart';
void a() => Clipboard.setData(const ClipboardData(text: 'x'));
void b() => services.Clipboard
    . setData(const services.ClipboardData(text: 'x'));
''';
      for (final path in [
        'lib/features/a.dart',
        'lib/services/a.dart',
        'lib/platform/a.dart',
        'lib/main.dart',
      ]) {
        final violations = checkSource(path, source);
        expect(_locations(violations), ['$path:3', '$path:4'], reason: path);
        expect(violations.first.reason, contains('ClipboardService (AD-17)'));
      }
    });

    test('ad17_clipboard_set_data_in_comment_or_string_is_ignored', () {
      const source = '''
import 'package:cupertino_ui/cupertino_ui.dart';
// Không dùng Clipboard.setData.
const method = 'Clipboard.setData';
void a() => Clipboard.getData('text/plain');
void b() => MyClipboard.setDataX();
''';
      expect(checkSource('lib/features/a.dart', source), isEmpty);
    });

    test('ad02_features_cannot_import_plugin_or_crypto_packages', () {
      const source = '''
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sodium/sodium_sumo.dart';
import 'package:path_provider/path_provider.dart';
''';
      final violations = checkSource('lib/features/a.dart', source);
      expect(_locations(violations), [
        'lib/features/a.dart:4',
        'lib/features/a.dart:5',
      ]);
      expect(violations[0].reason, contains('package:sodium'));
      expect(violations[1].reason, contains('package:path_provider'));
    });

    test('ad02_relative_uri_escaping_lib_is_unsupported', () {
      final violations = checkSource(
        'lib/features/a.dart',
        "import '../../../pak_manager/lib/core/crypto/kdf.dart';",
      );
      expect(violations.single.reason, contains('URI không hỗ trợ'));
    });

    test('ad02_raw_string_with_trailing_backslash_does_not_hide_api', () {
      const source = r'''
import 'dart:io';
final c = [r'\', HttpClient()];
''';
      expect(_locations(checkSource('lib/services/a.dart', source)), [
        'lib/services/a.dart:2',
      ]);
    });

    test('ad02_violation_format_is_path_line_reason', () {
      final v = checkSource(
        'lib/a.dart',
        "import 'package:flutter/cupertino.dart';",
      ).single;
      expect(v.toString(), matches(RegExp(r'^lib/a\.dart:1: .+')));
    });

    test('ad02_directive_without_space_before_uri_is_checked', () {
      const io = '''
import'dart:io';
final c = HttpClient();
''';
      final ioViolations = checkSource('lib/services/a.dart', io);
      expect(_locations(ioViolations), ['lib/services/a.dart:2']);
      expect(ioViolations.single.reason, contains('HttpClient'));

      final http = checkSource(
        'lib/services/a.dart',
        "import'package:http/http.dart';",
      );
      expect(http.single.reason, contains('package:http'));
    });

    test('ad12_ad16_export_of_dart_io_or_math_is_reported', () {
      final io = checkSource(
        'lib/services/a.dart',
        "export 'dart:io' show HttpClient;",
      );
      expect(io.single.reason, contains('export dart:io'));

      final math = checkSource('lib/core/a.dart', "export 'dart:math';");
      expect(math.single.reason, contains('export dart:math'));
    });

    test('ad12_other_dart_io_network_apis_are_reported', () {
      const source = '''
import 'dart:io';
final a = InternetAddress.loopbackIPv4;
''';
      final violations = checkSource('lib/services/a.dart', source);
      expect(_locations(violations), ['lib/services/a.dart:2']);
      expect(violations.single.reason, contains('InternetAddress'));
    });

    test('ad02_unsupported_uri_scheme_is_reported', () {
      final violations = checkSource(
        'lib/features/a.dart',
        "import 'file:///x/lib/core/crypto/kdf.dart';",
      );
      expect(violations.single.reason, contains('URI không hỗ trợ'));
    });

    test('ad16_prefixed_random_is_reported', () {
      const source = '''
import 'dart:math' as math;
final r = math.Random.secure();
''';
      final violations = checkSource('lib/services/a.dart', source);
      expect(_locations(violations), ['lib/services/a.dart:2']);
      expect(violations.single.reason, contains('Random'));
    });

    test('ad02_features_cannot_import_core_guard_or_generator', () {
      for (final dir in ['guard', 'generator']) {
        final violations = checkSource(
          'lib/features/auth/a.dart',
          "import '../../core/$dir/x.dart';",
        );
        expect(violations.single.reason, contains('lib/core/$dir/x.dart'));
      }
    });
  });

  group('run', () {
    test('ad02_clean_tree_exits_0_without_violations', () {
      final out = StringBuffer();
      final err = StringBuffer();
      expect(run(['$_fixtures/clean'], out: out, err: err), 0);
      expect(err.toString(), isEmpty);
    });

    test('ad02_dirty_tree_exits_1_and_lists_every_violation', () {
      final out = StringBuffer();
      final err = StringBuffer();
      expect(run(['$_fixtures/forbidden_ui'], out: out, err: err), 1);
      final lines = err.toString().trim().split('\n');
      expect(
        lines.where((l) => l.startsWith('lib/services/forbidden.dart:')),
        hasLength(4),
      );
    });

    test('ad02_missing_lib_exits_1', () {
      final err = StringBuffer();
      expect(
        run(['$_fixtures/does_not_exist'], out: StringBuffer(), err: err),
        1,
      );
      expect(err.toString(), contains('lib'));
    });

    test('ad02_empty_root_means_current_directory', () {
      final out = StringBuffer();
      expect(run([''], out: out, err: StringBuffer()), 0);
      expect(out.toString(), contains('check_imports: OK'));
    });
  });
}
