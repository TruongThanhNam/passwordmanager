import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/model/card_draft.dart';
import '../../core/model/vault_card.dart';
import '../../l10n/app_localizations.dart';
import '../../services/vault_session.dart';
import '../shared/form_field_label.dart';
import '../shared/inline_message.dart';
import '../shared/modal_presenter.dart';
import '../shared/pak_buttons.dart';
import '../shared/providers.dart';
import '../shared/secret_field.dart';
import '../shared/theme/pak_colors.dart';
import '../shared/theme/pak_spacing.dart';
import '../shared/theme/pak_text_styles.dart';

/// Chiều cao header của page-sheet dạng form (DESIGN.md › page-sheet).
const double cardFormHeaderHeight = 56;

/// `true` khi [text] chỉ có khoảng trắng hoặc rỗng: ô bắt buộc coi là trống
/// (FR-22).
bool isBlank(String text) => text.trim().isEmpty;

/// S9 "Card mới" và S10 "Sửa card" (FR-21, FR-22, FR-24, UX-DR): page-sheet
/// mở qua `ModalPresenter`. Có [initial] là S10: các ô điền sẵn giá trị của
/// card, và "thay đổi" là khác giá trị đó. Có [draft] (FR-26): các ô điền
/// sẵn bản nháp, "thay đổi" vẫn so với [initial], nên người mở form đặt
/// chính sách đóng ban đầu là [ModalDismissPolicy.confirmIfDirty].
///
/// - Header: "Hủy" trái, `card.new.title` / `card.edit.title` giữa,
///   "Lưu" phải (body-emphasis, `ink-disabled` khi vô hiệu).
/// - 4 ô có nhãn phía trên: Tiêu đề, Tên đăng nhập, Mật khẩu ([SecretField]),
///   Ghi chú ([SecretNoteField], tùy chọn). Ba ô bắt buộc mang placeholder
///   `card.required`; "Lưu" vô hiệu tới khi cả ba có chữ khác khoảng trắng.
/// - Chính sách đóng ([ModalSheetHandle.policy]): chưa thay đổi → đóng
///   ngay; đã thay đổi → S12; đang ghi → chặn.
/// - Lưu: `VaultSession.upsertCard` với [cardId] cấp lúc mở form (bấm lại
///   sau lỗi là upsert cùng id). Thành công → đóng sheet với card đã lưu,
///   không toast. S10 chưa đổi gì → đóng sheet, không ghi. Lỗi
///   hoặc vượt trần → giữ dữ liệu, inline-message `card.saveFailed`, "Lưu"
///   bấm lại được.
/// - Bản nháp (FR-26): mỗi thay đổi báo cho `VaultSession.updateDraft`, trả
///   mọi ô về giá trị ban đầu thì `discardDraft`; im lặng. Ghi ra đĩa là việc
///   của phiên, `dispose()` không đụng tới bản nháp.
/// - Các ô dựng hết một lần, không dùng danh sách lazy: [SecretField] bị hủy
///   khi cuộn xa sẽ xóa mật khẩu trong controller (AD-14). Vùng cuộn kết thúc
///   ở mép trên bàn phím, nên con trỏ đang gõ không nằm sau bàn phím.
class CardFormSheet extends ConsumerStatefulWidget {
  const CardFormSheet({
    super.key,
    required this.cardId,
    required this.handle,
    this.initial,
    this.draft,
  });

  /// Id của card sắp tạo (`VaultSession.newCardId`) hoặc đang sửa.
  final String cardId;

  /// Đóng với card vừa ghi xong; `null` khi không ghi gì.
  final ModalSheetHandle<VaultCard> handle;

  /// Card đang sửa (S10); `null` = card mới (S9).
  final VaultCard? initial;

  /// Bản nháp đang làm tiếp; `null` = form mở bình thường.
  final CardDraft? draft;

  @override
  ConsumerState<CardFormSheet> createState() => _CardFormSheetState();
}

class _CardFormSheetState extends ConsumerState<CardFormSheet> {
  late final _title = TextEditingController(
    text: widget.draft?.title ?? widget.initial?.title,
  );
  late final _username = TextEditingController(
    text: widget.draft?.username ?? widget.initial?.username,
  );
  late final _password = TextEditingController(
    text: widget.draft?.password ?? widget.initial?.password,
  );
  late final _note = TextEditingController(
    text: widget.draft?.note ?? widget.initial?.note,
  );
  final _usernameFocus = FocusNode();
  final _passwordFocus = FocusNode();
  final _noteFocus = FocusNode();

  /// Đang ghi `cards`.
  bool _busy = false;

  /// Lần Lưu gần nhất không ghi được.
  bool _failed = false;

  /// Thông báo `card.saveFailed`, để cuộn tới khi nó hiện.
  final _failedMessage = GlobalKey();

  List<TextEditingController> get _fields => [
    _title,
    _username,
    _password,
    _note,
  ];

  /// Có ô khác giá trị ban đầu (S9 bắt đầu trống).
  bool get _dirty {
    final initial = widget.initial;
    return _title.text != (initial?.title ?? '') ||
        _username.text != (initial?.username ?? '') ||
        _password.text != (initial?.password ?? '') ||
        _note.text != (initial?.note ?? '');
  }

  bool get _canSave =>
      !_busy &&
      !isBlank(_title.text) &&
      !isBlank(_username.text) &&
      !isBlank(_password.text);

  /// Form này đã thay bản nháp của phiên (hoặc mở từ chính nó). Trước đó
  /// không được đụng tới bản nháp cũ của form khác.
  late bool _ownsDraft = widget.draft != null;

  void _changed() {
    setState(() {});
    _syncPolicy();
    _reportDraft();
  }

  void _reportDraft() {
    // Sheet đã đóng, còn đang chạy chuyển cảnh: phím gõ muộn không được dựng
    // lại bản nháp vừa bỏ.
    if (!(ModalRoute.of(context)?.isActive ?? true)) {
      return;
    }
    final session = ref.read(vaultSessionProvider);
    if (_dirty) {
      _ownsDraft = true;
      session.updateDraft(
        mode: widget.initial == null
            ? CardDraftMode.create
            : CardDraftMode.edit,
        cardId: widget.cardId,
        title: _title.text,
        username: _username.text,
        password: _password.text,
        note: _note.text,
      );
    } else if (_ownsDraft) {
      unawaited(session.discardDraft());
    }
  }

  void _syncPolicy() {
    widget.handle.policy = _busy
        ? ModalDismissPolicy.blockWhileBusy
        : _dirty
        ? ModalDismissPolicy.confirmIfDirty
        : ModalDismissPolicy.dismissible;
  }

  Future<void> _save() async {
    if (!_canSave) {
      return;
    }
    // Không đổi gì: khỏi ghi. Sau một lần ghi lỗi thì vẫn ghi, vì không chắc
    // file trên đĩa còn là bản cũ.
    if (!_dirty && !_failed) {
      widget.handle.close();
      return;
    }
    setState(() {
      _busy = true;
      _failed = false;
    });
    _syncPolicy();
    final result = await ref
        .read(vaultSessionProvider)
        .upsertCard(
          id: widget.cardId,
          title: _title.text,
          username: _username.text,
          password: _password.text,
          note: _note.text,
        );
    if (!mounted) {
      return;
    }
    switch (result) {
      case SessionOk(value: CardSaved(:final card)):
        widget.handle.close(card);
      case SessionOk(value: CardSaveFailed() || CardSaveTooLarge()):
        setState(() {
          _busy = false;
          _failed = true;
        });
        _syncPolicy();
        _revealFailure();
      case SessionLocked():
        // Phiên đã khóa: gate đang thay cả cây, không làm gì.
        break;
    }
  }

  /// Thông báo nằm dưới ô Ghi chú: Ghi chú dài thì nó ở ngoài màn hình.
  void _revealFailure() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final message = _failedMessage.currentContext;
      if (message != null) {
        unawaited(
          Scrollable.ensureVisible(
            message,
            duration: const Duration(milliseconds: 200),
            alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
          ),
        );
      }
    });
  }

  @override
  void dispose() {
    for (final controller in _fields) {
      controller
        ..clear()
        ..dispose();
    }
    _usernameFocus.dispose();
    _passwordFocus.dispose();
    _noteFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final inkPrimary = CupertinoDynamicColor.resolve(
      PakColors.inkPrimary,
      context,
    );
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return ColoredBox(
      color: CupertinoDynamicColor.resolve(
        PakColors.surfaceSheetGrouped,
        context,
      ),
      child: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: cardFormHeaderHeight,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: PakSpacing.margin,
                ),
                child: NavigationToolbar(
                  leading: PakTextButton(
                    key: const ValueKey('card.form.cancel'),
                    label: l10n.commonCancel,
                    onPressed: _busy
                        ? null
                        : () => unawaited(widget.handle.requestDismiss()),
                  ),
                  middle: Text(
                    widget.initial == null
                        ? l10n.cardNewTitle
                        : l10n.cardEditTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: PakTextStyles.navTitle.copyWith(color: inkPrimary),
                  ),
                  trailing: PakTextButton(
                    key: const ValueKey('card.form.save'),
                    label: l10n.commonSave,
                    emphasis: true,
                    onPressed: _canSave ? () => unawaited(_save()) : null,
                  ),
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(bottom: bottomInset),
                child: SingleChildScrollView(
                  // Form ngắn vẫn kéo được: vuốt xuống để đóng dựa vào thông
                  // báo cuộn.
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(
                    PakSpacing.margin,
                    formFirstLabelTop,
                    PakSpacing.margin,
                    PakSpacing.s5,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LabeledFormField(
                        label: l10n.cardFieldTitle,
                        field: _PlainField(
                          key: const ValueKey('card.field.title'),
                          controller: _title,
                          placeholder: l10n.cardRequired,
                          enabled: !_busy,
                          onChanged: (_) => _changed(),
                          onSubmitted: (_) => _usernameFocus.requestFocus(),
                        ),
                      ),
                      const SizedBox(height: formLabelTop),
                      LabeledFormField(
                        label: l10n.cardFieldUsername,
                        field: _PlainField(
                          key: const ValueKey('card.field.username'),
                          controller: _username,
                          focusNode: _usernameFocus,
                          placeholder: l10n.cardRequired,
                          enabled: !_busy,
                          onChanged: (_) => _changed(),
                          onSubmitted: (_) => _passwordFocus.requestFocus(),
                        ),
                      ),
                      const SizedBox(height: formLabelTop),
                      SecretField(
                        key: const ValueKey('card.field.password'),
                        controller: _password,
                        focusNode: _passwordFocus,
                        label: l10n.cardFieldPassword,
                        placeholder: l10n.cardRequired,
                        enabled: !_busy,
                        textInputAction: TextInputAction.next,
                        revealLabel: l10n.pwReveal,
                        hideLabel: l10n.pwHide,
                        onChanged: (_) => _changed(),
                        onSubmitted: (_) => _noteFocus.requestFocus(),
                      ),
                      const SizedBox(height: formLabelTop),
                      SecretNoteField(
                        key: const ValueKey('card.field.note'),
                        controller: _note,
                        focusNode: _noteFocus,
                        label: l10n.cardFieldNote,
                        enabled: !_busy,
                        onChanged: (_) => _changed(),
                      ),
                      if (_failed)
                        // Live region: VoiceOver/TalkBack đọc ngay khi hiện.
                        Semantics(
                          key: _failedMessage,
                          liveRegion: true,
                          child: InlineMessage(
                            l10n.cardSaveFailed,
                            inset: PakSpacing.cellInset,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Ô chữ thường của form (Tiêu đề, Tên đăng nhập): dáng ô form, cao
/// [PakSpacing.rowHeight], không autofill/gợi ý (dữ liệu vault không đi vào
/// bộ học của bàn phím), không dấu câu thông minh của iOS.
class _PlainField extends StatelessWidget {
  const _PlainField({
    super.key,
    required this.controller,
    required this.placeholder,
    required this.enabled,
    required this.onChanged,
    required this.onSubmitted,
    this.focusNode,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;
  final String placeholder;
  final bool enabled;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: PakSpacing.rowHeight,
      child: CupertinoTextField(
        controller: controller,
        focusNode: focusNode,
        enabled: enabled,
        autocorrect: false,
        enableSuggestions: false,
        enableIMEPersonalizedLearning: false,
        autofillHints: null,
        // Lưu đúng ký tự đã gõ: không đổi ' thành ’ hay -- thành —.
        smartDashesType: SmartDashesType.disabled,
        smartQuotesType: SmartQuotesType.disabled,
        textInputAction: TextInputAction.next,
        onChanged: onChanged,
        onSubmitted: onSubmitted,
        maxLines: 1,
        placeholder: placeholder,
        placeholderStyle: PakTextStyles.body.copyWith(
          color: CupertinoDynamicColor.resolve(PakColors.inkDisabled, context),
        ),
        style: PakTextStyles.body.copyWith(
          color: CupertinoDynamicColor.resolve(PakColors.inkPrimary, context),
        ),
        cursorColor: CupertinoDynamicColor.resolve(PakColors.accent, context),
        padding: const EdgeInsets.symmetric(horizontal: PakSpacing.cellInset),
        decoration: formCellDecoration(context),
      ),
    );
  }
}
