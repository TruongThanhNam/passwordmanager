import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/model/generator_model.dart';
import '../../core/model/settings.dart';
import '../../l10n/app_localizations.dart';
import '../../services/generator_service.dart';
import '../shared/content_column.dart';
import '../shared/copy_action.dart';
import '../shared/icons/history_icon.dart';
import '../shared/modal_presenter.dart';
import '../shared/pak_buttons.dart';
import '../shared/providers.dart';
import '../shared/secret_text.dart';
import '../shared/theme/pak_colors.dart';
import '../shared/theme/pak_spacing.dart';
import '../shared/theme/pak_text_styles.dart';
import 'length_picker.dart';

/// Từ đáy nav-bar tới đỉnh dòng mật khẩu đầu (tâm một dòng ở 80).
const double generatorPasswordTop = 65;

/// Từ đáy dòng mật khẩu cuối tới nút Copy.
const double generatorPasswordToButton = 69;

/// Cỡ icon refresh cạnh mật khẩu (UX-DR6).
const double generatorRefreshIconSize = 22;

/// Cỡ chevron của hàng Độ dài mật khẩu.
const double generatorChevronSize = 16;

/// Khe giá trị → chevron của hàng Độ dài mật khẩu.
const double generatorValueChevronGap = 2;

/// Đệm dọc quanh mật khẩu: một dòng (cao 30) thành vùng chạm 44 của refresh.
const double _passwordPadding = 7;

/// Lề phải của icon refresh trong vùng chạm; lề trái là
/// [PakSpacing.passwordRefreshGap].
const double _refreshPadRight =
    PakSpacing.touchIcon -
    PakSpacing.passwordRefreshGap -
    generatorRefreshIconSize;

/// Đệm dọc của nhãn hàng: một dòng (cao 22) vừa đúng [PakSpacing.rowHeight],
/// nhãn xuống dòng thì vẫn cách đường kẻ.
const double _rowLabelPadding = 11;

/// `CupertinoSwitch` rộng 59 quanh track 51: mỗi bên thừa 4.
const double _switchOverhang = 4;

/// S14 — tab Tạo mật khẩu (FR-27, UX-DR34): nav-bar `generator.title` với
/// icon lịch sử bên phải (chưa bấm được, story 4.4), không Back; cụm mật
/// khẩu tô màu + refresh căn giữa; nút Copy; list full-width hai nhóm. Không
/// có nhãn độ mạnh (FR-28).
///
/// - Mật khẩu đang hiện chỉ nằm trong State này (AD-22): tab sống offstage
///   nên đổi tab vẫn giữ; khóa thì mất cùng cây phiên.
/// - Sinh lại khi bấm refresh và mỗi lần tiêu chí đổi (FR-31). Tiêu chí chỉ
///   ghi qua [GeneratorService.updateScreen]; màn hiện đúng bộ tiêu chí đã
///   sinh ra mật khẩu đang hiện.
/// - S15 áp dụng số đang chọn khi đóng, đóng bằng cách nào cũng vậy; số không
///   đổi thì giữ nguyên mật khẩu.
/// - Không có [GeneratorService]: không mật khẩu, mọi điều khiển vô hiệu.
class GeneratorScreen extends ConsumerStatefulWidget {
  const GeneratorScreen({super.key});

  @override
  ConsumerState<GeneratorScreen> createState() => _GeneratorScreenState();
}

class _GeneratorScreenState extends ConsumerState<GeneratorScreen> {
  /// Mật khẩu đang hiện (bản rõ, AD-22); `null` khi không có service.
  String? _password;

  /// Tiêu chí đã sinh ra [_password].
  GenSettings _criteria = GenSettings.defaults;

  /// S15 đang mở: chặn bấm lặp.
  bool _pickerOpen = false;

  @override
  void initState() {
    super.initState();
    final service = ref.read(generatorServiceProvider);
    if (service != null) {
      _generate(service);
    }
  }

  void _generate(GeneratorService service) {
    _criteria = service.screenCriteria;
    _password = service.generate(_criteria);
  }

  void _refresh() {
    final service = ref.read(generatorServiceProvider);
    if (service != null) {
      setState(() => _generate(service));
    }
  }

  void _change({
    int? length,
    bool? upper,
    bool? lower,
    bool? digits,
    bool? special,
  }) {
    final service = ref.read(generatorServiceProvider);
    if (service == null) {
      return;
    }
    final updated = service.updateScreen(
      length: length,
      upper: upper,
      lower: lower,
      digits: digits,
      special: special,
    );
    if (updated) {
      setState(() => _generate(service));
    }
  }

  /// S15. Khóa lúc đang mở thì route bị gỡ mà không trả kết quả, nên không
  /// áp dụng gì.
  Future<void> _pickLength() async {
    if (_pickerOpen) {
      return;
    }
    _pickerOpen = true;
    final initial = _criteria.length;
    var selected = initial;
    try {
      await ref
          .read(modalPresenterProvider)
          .showPanel<void>(
            builder: (context, close) => LengthPicker(
              initial: initial,
              onChanged: (value) => selected = value,
              onDone: close,
            ),
          );
    } finally {
      _pickerOpen = false;
    }
    if (mounted && selected != initial) {
      _change(length: selected);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final password = _password;
    final enabled = password != null;
    final surface = CupertinoDynamicColor.resolve(
      PakColors.surfaceBase,
      context,
    );
    return CupertinoPageScaffold(
      backgroundColor: surface,
      navigationBar: CupertinoNavigationBar(
        middle: Text(l10n.generatorTitle),
        trailing: const HistoryIcon(),
        backgroundColor: surface,
        border: null,
        automaticallyImplyLeading: false,
        automaticBackgroundVisibility: false,
      ),
      child: ContentColumn(
        child: SingleChildScrollView(
          key: const ValueKey('generator.scroll'),
          padding: const EdgeInsets.only(
            top: generatorPasswordTop - _passwordPadding,
            bottom: PakSpacing.s5,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _PasswordCluster(
                password: password,
                refreshLabel: l10n.generatorRefresh,
                onRefresh: enabled ? _refresh : null,
              ),
              const SizedBox(
                height: generatorPasswordToButton - _passwordPadding,
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: PakSpacing.buttonInsetGenerator,
                ),
                child: PakPrimaryButton(
                  label: l10n.copy,
                  onPressed: enabled
                      ? () => unawaited(copyWithToast(ref, password))
                      : null,
                ),
              ),
              const SizedBox(height: PakSpacing.generatorButtonToList),
              _Group(
                children: [
                  _LengthRow(
                    label: l10n.generatorLength,
                    value: _criteria.length,
                    onPressed: enabled ? () => unawaited(_pickLength()) : null,
                  ),
                  _SwitchRow(
                    key: const ValueKey('generator.upper'),
                    label: l10n.generatorUpper,
                    value: _criteria.upper,
                    onChanged: enabled ? (v) => _change(upper: v) : null,
                  ),
                  _SwitchRow(
                    key: const ValueKey('generator.lower'),
                    label: l10n.generatorLower,
                    value: _criteria.lower,
                    onChanged: enabled ? (v) => _change(lower: v) : null,
                  ),
                  _SwitchRow(
                    key: const ValueKey('generator.digits'),
                    label: l10n.generatorDigits,
                    value: _criteria.digits,
                    onChanged: enabled ? (v) => _change(digits: v) : null,
                  ),
                ],
              ),
              const SizedBox(height: PakSpacing.sectionGap),
              _Group(
                children: [
                  _SwitchRow(
                    key: const ValueKey('generator.special'),
                    label: l10n.generatorSpecial,
                    value: _criteria.special,
                    onChanged: enabled ? (v) => _change(special: v) : null,
                  ),
                  const _Row(
                    padRight: PakSpacing.cellInset,
                    child: _RowLabel(genSpecialChars),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// password-display + refresh là một khối căn giữa ngang (UX-DR34). Mật khẩu
/// dài thì xuống dòng và khối cao lên. Vùng chạm refresh là
/// [PakSpacing.touchIcon]; phần thừa bên phải icon được bù ở bên trái để khối
/// nhìn thấy vẫn nằm giữa.
class _PasswordCluster extends StatelessWidget {
  const _PasswordCluster({
    required this.password,
    required this.refreshLabel,
    required this.onRefresh,
  });

  final String? password;
  final String refreshLabel;
  final VoidCallback? onRefresh;

  @override
  Widget build(BuildContext context) {
    final password = this.password;
    return Padding(
      padding: const EdgeInsets.only(
        left: PakSpacing.margin,
        right: PakSpacing.margin - _refreshPadRight,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (password != null)
            Flexible(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: _passwordPadding),
                child: DefaultTextStyle.merge(
                  textAlign: TextAlign.center,
                  child: SecretText.password(
                    password,
                    style: PakTextStyles.passwordDisplay,
                  ),
                ),
              ),
            ),
          Semantics(
            container: true,
            button: true,
            enabled: onRefresh != null,
            label: refreshLabel,
            onTap: onRefresh,
            excludeSemantics: true,
            child: CupertinoButton(
              key: const ValueKey('generator.refresh'),
              padding: const EdgeInsets.only(
                left: PakSpacing.passwordRefreshGap,
                right: _refreshPadRight,
              ),
              minimumSize: const Size.square(PakSpacing.touchIcon),
              onPressed: onRefresh,
              child: Icon(
                CupertinoIcons.arrow_2_circlepath,
                size: generatorRefreshIconSize,
                color: CupertinoDynamicColor.resolve(
                  onRefresh == null ? PakColors.inkDisabled : PakColors.accent,
                  context,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Nhóm hàng full-width (UX-DR22): separator đầu và cuối nhóm chạy hết bề
/// ngang, separator giữa hai hàng thụt [PakSpacing.cellInset].
class _Group extends StatelessWidget {
  const _Group({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    Widget hairline([double inset = 0]) => Padding(
      padding: EdgeInsets.only(left: inset),
      child: ColoredBox(
        color: CupertinoDynamicColor.resolve(PakColors.separator, context),
        child: SizedBox(height: 1 / MediaQuery.devicePixelRatioOf(context)),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        hairline(),
        for (final (index, child) in children.indexed) ...[
          if (index > 0) hairline(PakSpacing.cellInset),
          child,
        ],
        hairline(),
      ],
    );
  }
}

/// Khung một hàng: cao tối thiểu [PakSpacing.rowHeight] (cỡ chữ hệ thống lớn
/// thì cao lên), lề trái [PakSpacing.cellInset].
class _Row extends StatelessWidget {
  const _Row({required this.padRight, required this.child});

  final double padRight;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: PakSpacing.rowHeight),
      child: Padding(
        padding: EdgeInsets.only(left: PakSpacing.cellInset, right: padRight),
        child: Align(
          alignment: Alignment.centerLeft,
          heightFactor: 1,
          child: child,
        ),
      ),
    );
  }
}

class _RowLabel extends StatelessWidget {
  const _RowLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: _rowLabelPadding),
    child: Text(
      text,
      style: PakTextStyles.body.copyWith(
        color: CupertinoDynamicColor.resolve(PakColors.inkPrimary, context),
      ),
    ),
  );
}

/// Hàng "Độ dài mật khẩu": giá trị và chevron `ink-secondary`; bấm cả hàng.
class _LengthRow extends StatelessWidget {
  const _LengthRow({
    required this.label,
    required this.value,
    required this.onPressed,
  });

  final String label;
  final int value;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final secondary = CupertinoDynamicColor.resolve(
      PakColors.inkSecondary,
      context,
    );
    return Semantics(
      container: true,
      button: true,
      enabled: onPressed != null,
      label: label,
      value: '$value',
      onTap: onPressed,
      excludeSemantics: true,
      child: CupertinoButton(
        key: const ValueKey('generator.length'),
        padding: EdgeInsets.zero,
        minimumSize: Size.zero,
        onPressed: onPressed,
        child: _Row(
          padRight: PakSpacing.cellInset,
          child: Row(
            children: [
              Expanded(child: _RowLabel(label)),
              Text(
                '$value',
                style: PakTextStyles.body.copyWith(color: secondary),
              ),
              const SizedBox(width: generatorValueChevronGap),
              Icon(
                CupertinoIcons.chevron_forward,
                size: generatorChevronSize,
                color: secondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Hàng công tắc (UX-DR23): track cách mép [PakSpacing.switchInsetGenerator].
class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: _Row(
        padRight: PakSpacing.switchInsetGenerator - _switchOverhang,
        child: Row(
          children: [
            Expanded(child: _RowLabel(label)),
            CupertinoSwitch(
              value: value,
              onChanged: onChanged,
              activeTrackColor: CupertinoDynamicColor.resolve(
                PakColors.accent,
                context,
              ),
              inactiveTrackColor: CupertinoDynamicColor.resolve(
                PakColors.track,
                context,
              ),
              thumbColor: CupertinoDynamicColor.resolve(
                PakColors.thumb,
                context,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
