import 'package:cupertino_ui/cupertino_ui.dart';

import 'theme/pak_colors.dart';
import 'theme/pak_radius.dart';
import 'theme/pak_spacing.dart';
import 'theme/pak_text_styles.dart';

/// Khoảng từ nhãn tới ô của form (DESIGN.md › Layout, form trong page-sheet).
const double formLabelToField = 6;

/// Đệm trên của nhãn field đầu tiên trong form.
const double formFirstLabelTop = PakSpacing.s2;

/// Đệm trên của nhãn từ field thứ hai trở đi.
const double formLabelTop = PakSpacing.s4;

/// Nhãn phía trên một ô form (UX-DR, text-field form: S9, S10, S20, S22,
/// S25): footnote `ink-secondary`, không viết hoa, thụt [PakSpacing.cellInset]
/// so với mép ô (ô đã có lề `margin` của form), cách ô [formLabelToField].
class FormFieldLabel extends StatelessWidget {
  const FormFieldLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        PakSpacing.cellInset,
        0,
        PakSpacing.cellInset,
        formLabelToField,
      ),
      child: Text(
        text,
        style: PakTextStyles.footnote.copyWith(
          color: CupertinoDynamicColor.resolve(PakColors.inkSecondary, context),
        ),
      ),
    );
  }
}

/// Nền ô form trong page-sheet: `surface-sheet-cell`, bo [PakRadius.md],
/// không viền. Màu đã resolve (ô khóa của `CupertinoTextField` không tự
/// resolve màu nền).
BoxDecoration formCellDecoration(BuildContext context) => BoxDecoration(
  color: CupertinoDynamicColor.resolve(PakColors.surfaceSheetCell, context),
  borderRadius: BorderRadius.circular(PakRadius.md),
);

/// Ô có nhãn của form: [FormFieldLabel] rồi [field].
class LabeledFormField extends StatelessWidget {
  const LabeledFormField({super.key, required this.label, required this.field});

  final String label;
  final Widget field;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [FormFieldLabel(label), field],
    );
  }
}
