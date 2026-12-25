import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/model/card_draft.dart';
import '../../core/model/vault_card.dart';
import '../../core/search/normalize.dart';
import '../../l10n/app_localizations.dart';
import '../../services/clipboard_service.dart';
import '../../services/vault_session.dart';
import '../shared/content_column.dart';
import '../shared/modal_presenter.dart';
import '../shared/pak_alert_dialog.dart';
import '../shared/popup_menu.dart';
import '../shared/providers.dart';
import '../shared/theme/pak_colors.dart';
import '../shared/theme/pak_elevation.dart';
import '../shared/theme/pak_spacing.dart';
import '../shared/theme/pak_text_styles.dart';
import '../shared/toast_host.dart';
import 'card_form_sheet.dart';
import 'card_search_bar.dart';
import 'card_tile.dart';

/// Khoảng từ đáy dải nav-bar + search-bar tới card đầu.
const double cardsListTop = PakSpacing.s4;

/// Lề ngang của empty-state.
const double cardsEmptyInset = PakSpacing.s6;

/// Số dòng tối đa của empty-state: từ khóa dài không tràn khỏi vùng nội dung.
const int cardsEmptyMaxLines = 6;

/// Cỡ dấu "+" của fab-new-card.
const double cardsFabGlyph = 26;

/// Độ dày nét dấu "+".
const double cardsFabStroke = 3;

/// Vị trí tab Quản lý mật khẩu trong khung 3 tab (`HomeShell`).
const int cardsTabIndex = 0;

/// Số ký tự tối đa của tiêu đề card trong S13; dài hơn thì cắt bằng "…" để
/// dialog không tràn màn hình.
const int cardDeleteTitleMaxChars = 60;

/// Tiêu đề card như hiện trong S13: một dòng liền, tối đa
/// [cardDeleteTitleMaxChars] ký tự (tính cả "…").
String cardTitleForDialog(String title) {
  final chars = title.trim().replaceAll(RegExp(r'\s+'), ' ').characters;
  return chars.length <= cardDeleteTitleMaxChars
      ? chars.string
      : '${chars.take(cardDeleteTitleMaxChars - 1).string.trimRight()}…';
}

/// Mục của menu S8.
enum _CardAction { edit, delete }

/// S7 — tab Quản lý mật khẩu (FR-17–FR-21): nav-bar `tab.cards` và search-bar
/// chung dải nền `surface-base`; danh sách credential-card theo thứ tự của
/// `VaultSession` (`createdAt` giảm dần, hòa theo id) hoặc empty-state
/// `empty.cards` căn giữa; fab-new-card tròn teal góc dưới phải luôn nổi trên
/// danh sách.
///
/// Chỉ đọc card qua `vaultSessionProvider` và dựng lại khi
/// `VaultSession.cardsChanged` phát.
///
/// Tìm kiếm (FR-19): lọc theo tiêu đề ở mỗi lần gõ, trên danh sách trong RAM,
/// giữ thứ tự; không khớp thì hiện `empty.search`. Từ khóa thuộc phạm vi
/// phiên: tab card sống offstage nên đổi tab hay chuyển app vẫn giữ, khóa thì
/// mất cùng cây UI. Card vừa lưu (S9, S10) không khớp từ khóa thì xóa từ
/// khóa, để card không biến mất ngay sau khi lưu (UX-DR46).
///
/// Nút ⋯ (FR-23) mở S8 "Sửa" / "Xóa": "Sửa" mở S10, "Xóa" hỏi S13 rồi gọi
/// `VaultSession.deleteCard`; ghi lỗi thì alert `card.deleteFailed`.
///
/// Bản nháp (FR-26, UX-DR44): phiên mở ra đã có bản nháp thì hỏi S6 trước khi
/// hiện danh sách (nền chỉ có khung, không danh sách, không empty-state).
/// "Tiếp tục" mở S9/S10 với dữ liệu nháp, "Bỏ bản nháp" xóa, Back giữ; sau
/// đó "Sửa" trên chính card của bản nháp mở lại bản nháp.
///
/// Copy (FR-64, FR-65) ghi qua `clipboardServiceProvider`; [Copied] thì hiện
/// toast `toast.copied` qua `toastProvider`, [CopyFailed] thì im lặng.
///
/// Giữ trạng thái hiện mật khẩu / mở rộng Ghi chú theo id card, chỉ trong
/// RAM (không ghi đĩa, không vào `VaultSession`). Trạng thái thuộc "lượt vào
/// tab": [tabs] rời [cardsTabIndex] là mọi mật khẩu về ẩn, mọi Ghi chú về
/// thu gọn ngay lúc rời (tab card vẫn sống offstage, không để bản rõ nằm
/// trong cây). Khóa thì `SessionGate` thay cả cây nên trạng thái mất theo.
class CardsScreen extends ConsumerStatefulWidget {
  const CardsScreen({super.key, required this.tabs});

  /// Controller của khung tab, để biết lúc rời tab card.
  final CupertinoTabController tabs;

  @override
  ConsumerState<CardsScreen> createState() => _CardsScreenState();
}

class _CardsScreenState extends ConsumerState<CardsScreen> {
  StreamSubscription<void>? _changes;

  /// Đang chạy một luồng modal của màn này (FAB hoặc ⋯, kể cả lúc đang ghi
  /// xóa): chặn bấm lặp.
  bool _flowActive = false;

  /// S6 chưa đóng: vùng danh sách để trống.
  bool _askingDraft = false;

  /// Id các card đang hiện mật khẩu.
  final Set<String> _revealed = {};

  /// Id các card đang mở rộng Ghi chú.
  final Set<String> _expandedNotes = {};

  /// Từ khóa tìm kiếm (bản rõ, AD-22): chỉ nằm trong State này.
  final TextEditingController _search = TextEditingController();

  /// Focus của ô tìm kiếm. Bỏ khi mở modal hoặc rời tab, để bàn phím không tự
  /// bật lại che danh sách lúc quay về; từ khóa vẫn giữ.
  final FocusNode _searchFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    widget.tabs.addListener(_onTabChanged);
    _changes = ref.read(vaultSessionProvider).cardsChanged.listen((_) {
      if (mounted) {
        setState(_pruneMissing);
      }
    });
    if (_currentDraft() case final draft?) {
      _askingDraft = true;
      // Navigator gốc chỉ nhận route sau khung hình đầu.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          unawaited(_runFlow(() => _askDraft(draft)));
        }
      });
    }
  }

  /// Bản nháp của phiên; `null` khi không có hoặc phiên đã khóa.
  CardDraft? _currentDraft() =>
      switch (ref.read(vaultSessionProvider).readDraft()) {
        SessionOk(:final value) => value,
        SessionLocked() => null,
      };

  @override
  void didUpdateWidget(CardsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tabs != widget.tabs) {
      oldWidget.tabs.removeListener(_onTabChanged);
      widget.tabs.addListener(_onTabChanged);
    }
  }

  @override
  void dispose() {
    widget.tabs.removeListener(_onTabChanged);
    unawaited(_changes?.cancel());
    _search
      ..clear()
      ..dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  /// Rời tab card: về ẩn/thu gọn hết, ô tìm kiếm mất focus.
  void _onTabChanged() {
    if (widget.tabs.index == cardsTabIndex) {
      return;
    }
    _searchFocus.unfocus();
    if (_revealed.isNotEmpty || _expandedNotes.isNotEmpty) {
      setState(() {
        _revealed.clear();
        _expandedNotes.clear();
      });
    }
  }

  /// Bỏ id của card không còn trong danh sách (đã xóa, hoặc phiên đã khóa).
  void _pruneMissing() {
    final ids = switch (ref.read(vaultSessionProvider).readCards()) {
      SessionOk(:final value) => {for (final card in value) card.id},
      SessionLocked() => const <String>{},
    };
    _revealed.retainAll(ids);
    _expandedNotes.retainAll(ids);
  }

  void _toggle(Set<String> ids, String id) {
    setState(() {
      if (!ids.remove(id)) {
        ids.add(id);
      }
    });
  }

  /// Lọc lại; kết quả mới luôn xem từ đầu danh sách.
  void _onSearchChanged(String _) {
    final scroll = PrimaryScrollController.maybeOf(context);
    if (scroll != null && scroll.hasClients) {
      scroll.jumpTo(0);
    }
    setState(() {});
  }

  Future<void> _copy(String value) async {
    final clipboard = ref.read(clipboardServiceProvider);
    if (clipboard == null) {
      return;
    }
    final toast = ref.read(toastProvider);
    final message = AppLocalizations.of(context).toastCopied;
    switch (await clipboard.copy(value)) {
      case Copied():
        toast.show(message);
      case CopyFailed():
        break;
    }
  }

  /// Chạy [flow] nếu không có luồng modal nào đang dở; bàn phím đóng trước.
  Future<void> _runFlow(Future<void> Function() flow) async {
    if (_flowActive) {
      return;
    }
    _flowActive = true;
    _searchFocus.unfocus();
    try {
      await flow();
    } finally {
      _flowActive = false;
    }
  }

  Future<void> _openNewCard() async {
    final id = ref.read(vaultSessionProvider).newCardId();
    if (id != null) {
      await _showForm(id);
    }
  }

  /// S6 "Tiếp tục bản nháp?", rồi S9/S10 khi chọn "Tiếp tục".
  Future<void> _askDraft(CardDraft draft) async {
    final resume = await ref
        .read(modalPresenterProvider)
        .showAlert<bool>(
          builder: (context) {
            final l10n = AppLocalizations.of(context);
            return PakAlertDialog(
              title: l10n.draftTitle,
              body: l10n.draftBody,
              actions: [
                PakAlertAction(
                  label: l10n.draftDiscard,
                  onPressed: () => Navigator.of(context).pop(false),
                ),
                PakAlertAction(
                  label: l10n.draftContinue,
                  emphasis: true,
                  onPressed: () => Navigator.of(context).pop(true),
                ),
              ],
            );
          },
        );
    if (!mounted) {
      return;
    }
    setState(() => _askingDraft = false);
    switch (resume) {
      case true:
        await _resumeDraft(draft);
      case false:
        unawaited(ref.read(vaultSessionProvider).discardDraft());
      case null:
        // Back: giữ bản nháp, lần đăng nhập sau hỏi lại.
        break;
    }
  }

  Future<void> _resumeDraft(CardDraft draft) async {
    final VaultCard? initial;
    switch (draft.mode) {
      case CardDraftMode.create:
        initial = null;
      case CardDraftMode.edit:
        final cards = switch (ref.read(vaultSessionProvider).readCards()) {
          SessionOk(:final value) => value,
          SessionLocked() => const <VaultCard>[],
        };
        initial = cards.where((c) => c.id == draft.cardId).firstOrNull;
        if (initial == null) {
          // `AccountService.unlock` đã lọc: chỉ tới đây khi phiên vừa khóa.
          return;
        }
    }
    await _showForm(draft.cardId, initial: initial, draft: draft);
  }

  /// S8 → S10 hoặc S13.
  Future<void> _openMenu(BuildContext anchor, VaultCard card) async {
    final l10n = AppLocalizations.of(context);
    final action = await ref
        .read(modalPresenterProvider)
        .showPopupMenu<_CardAction>(
          anchor: anchor,
          semanticsLabel: l10n.cardMore,
          items: [
            PakPopupMenuItem(value: _CardAction.edit, label: l10n.cardMenuEdit),
            PakPopupMenuItem(
              value: _CardAction.delete,
              label: l10n.cardMenuDelete,
            ),
          ],
        );
    if (!mounted) {
      return;
    }
    switch (action) {
      case _CardAction.edit:
        // Bản nháp sửa của chính card này (giữ lại sau Back ở S6): làm tiếp,
        // không để ký tự gõ đầu tiên đè mất nó.
        final kept = _currentDraft();
        final own =
            kept != null &&
            kept.mode == CardDraftMode.edit &&
            kept.cardId == card.id;
        await _showForm(card.id, initial: card, draft: own ? kept : null);
      case _CardAction.delete:
        await _deleteCard(card);
      case null:
        break;
    }
  }

  /// S9, hoặc S10 khi có [initial]; [draft] khác `null` thì điền sẵn bản nháp.
  Future<void> _showForm(
    String id, {
    VaultCard? initial,
    CardDraft? draft,
  }) async {
    final session = ref.read(vaultSessionProvider);
    // Bản nháp của form khác (sau Back ở S6): form này đóng mà chưa đổi gì thì
    // bản nháp đó phải còn.
    final untouched = draft == null ? _currentDraft() : null;
    final saved = await ref
        .read(modalPresenterProvider)
        .showSheet<VaultCard>(
          policy: draft == null
              ? ModalDismissPolicy.dismissible
              : ModalDismissPolicy.confirmIfDirty,
          builder: (context, handle) => CardFormSheet(
            cardId: id,
            handle: handle,
            initial: initial,
            draft: draft,
          ),
        );
    if (!mounted) {
      return;
    }
    if (saved == null) {
      if (!identical(_currentDraft(), untouched)) {
        unawaited(session.discardDraft());
      }
      return;
    }
    if (!titleMatcher(_search.text)(saved.title)) {
      _search.clear();
      _onSearchChanged('');
    }
  }

  /// S13, rồi một lần ghi `cards`.
  Future<void> _deleteCard(VaultCard card) async {
    final presenter = ref.read(modalPresenterProvider);
    final confirmed = await presenter.showAlert<bool>(
      builder: (context) {
        final l10n = AppLocalizations.of(context);
        return PakAlertDialog(
          title: l10n.cardDeleteTitle(cardTitleForDialog(card.title)),
          body: l10n.cardDeleteBody,
          actions: [
            PakAlertAction(
              label: l10n.commonCancel,
              emphasis: true,
              onPressed: () => Navigator.of(context).pop(false),
            ),
            PakAlertAction(
              label: l10n.cardDeleteConfirm,
              onPressed: () => Navigator.of(context).pop(true),
            ),
          ],
        );
      },
    );
    if (!mounted || confirmed != true) {
      return;
    }
    final result = await ref.read(vaultSessionProvider).deleteCard(card.id);
    if (!mounted) {
      return;
    }
    switch (result) {
      case SessionOk(value: CardDeleted()):
        // `cardsChanged` đã dựng lại danh sách và dọn trạng thái theo id.
        break;
      case SessionOk(value: CardDeleteFailed()):
        await presenter.showAlert<void>(
          builder: (context) {
            final l10n = AppLocalizations.of(context);
            return PakAlertDialog(
              title: l10n.cardDeleteFailed,
              actions: [
                PakAlertAction(
                  label: l10n.commonOk,
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            );
          },
        );
      case SessionLocked():
        // Phiên đã khóa: gate đang thay cả cây, không làm gì.
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final cards = switch (ref.watch(vaultSessionProvider).readCards()) {
      SessionOk(:final value) => value,
      SessionLocked() => const <VaultCard>[],
    };
    final query = _search.text.trim();
    final matches = titleMatcher(query);
    final visible = [
      for (final card in cards)
        if (matches(card.title)) card,
    ];
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return CupertinoPageScaffold(
      backgroundColor: CupertinoDynamicColor.resolve(
        PakColors.surfaceGrouped,
        context,
      ),
      navigationBar: CupertinoNavigationBar(
        middle: Text(l10n.tabCards),
        backgroundColor: CupertinoDynamicColor.resolve(
          PakColors.surfaceBase,
          context,
        ),
        border: null,
        automaticallyImplyLeading: false,
        automaticBackgroundVisibility: false,
      ),
      child: Column(
        children: [
          CardSearchBar(
            controller: _search,
            focusNode: _searchFocus,
            onChanged: _onSearchChanged,
          ),
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: _askingDraft
                      ? const SizedBox.shrink()
                      : visible.isEmpty
                      ? _EmptyState(
                          cards.isEmpty
                              ? l10n.emptyCards
                              : l10n.emptySearch(query),
                        )
                      : ContentColumn(
                          child: ListView.separated(
                            key: const ValueKey('cards.list'),
                            keyboardDismissBehavior:
                                ScrollViewKeyboardDismissBehavior.onDrag,
                            padding: const EdgeInsets.fromLTRB(
                              PakSpacing.margin,
                              cardsListTop,
                              PakSpacing.margin,
                              // Card cuối không nằm dưới FAB.
                              PakSpacing.fabSize + 2 * PakSpacing.margin,
                            ),
                            itemCount: visible.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: PakSpacing.cardGap),
                            itemBuilder: (context, index) {
                              final card = visible[index];
                              final id = card.id;
                              return CardTile(
                                key: ValueKey<String>(id),
                                card: card,
                                revealed: _revealed.contains(id),
                                noteExpanded: _expandedNotes.contains(id),
                                onToggleReveal: () => _toggle(_revealed, id),
                                onToggleNote: () => _toggle(_expandedNotes, id),
                                onCopyUsername: () =>
                                    unawaited(_copy(card.username)),
                                onCopyPassword: () =>
                                    unawaited(_copy(card.password)),
                                onMore: (anchor) => unawaited(
                                  _runFlow(() => _openMenu(anchor, card)),
                                ),
                              );
                            },
                          ),
                        ),
                ),
                Positioned(
                  right: PakSpacing.margin,
                  bottom: PakSpacing.margin + bottomInset,
                  child: NewCardButton(
                    label: l10n.cardNewTitle,
                    onPressed: () => unawaited(_runFlow(_openNewCard)),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// empty-state `empty.cards` / `empty.search`: chữ body `ink-secondary`
/// căn giữa vùng dưới search-bar, lề ngang [cardsEmptyInset].
class _EmptyState extends StatelessWidget {
  const _EmptyState(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: cardsEmptyInset),
        child: Text(
          message,
          textAlign: TextAlign.center,
          maxLines: cardsEmptyMaxLines,
          overflow: TextOverflow.ellipsis,
          style: PakTextStyles.body.copyWith(
            color: CupertinoDynamicColor.resolve(
              PakColors.inkSecondary,
              context,
            ),
          ),
        ),
      ),
    );
  }
}

/// fab-new-card: tròn [PakSpacing.fabSize], nền `accent`, dấu "+" nét dày
/// `on-accent`, bóng [PakElevation.fabShadow]. [label] là nhãn trợ năng.
class NewCardButton extends StatelessWidget {
  const NewCardButton({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final glyph = CupertinoDynamicColor.resolve(PakColors.onAccent, context);
    Widget bar(double width, double height) => DecoratedBox(
      decoration: BoxDecoration(
        color: glyph,
        borderRadius: BorderRadius.circular(cardsFabStroke / 2),
      ),
      child: SizedBox(width: width, height: height),
    );
    return Semantics(
      button: true,
      label: label,
      onTap: onPressed,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onPressed,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: CupertinoDynamicColor.resolve(PakColors.accent, context),
            shape: BoxShape.circle,
            boxShadow: PakElevation.fabShadow,
          ),
          child: SizedBox.square(
            dimension: PakSpacing.fabSize,
            child: Stack(
              alignment: Alignment.center,
              children: [
                bar(cardsFabGlyph, cardsFabStroke),
                bar(cardsFabStroke, cardsFabGlyph),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
