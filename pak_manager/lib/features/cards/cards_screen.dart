import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/model/vault_card.dart';
import '../../l10n/app_localizations.dart';
import '../../services/vault_session.dart';
import '../shared/content_column.dart';
import '../shared/modal_presenter.dart';
import '../shared/providers.dart';
import '../shared/theme/pak_colors.dart';
import '../shared/theme/pak_elevation.dart';
import '../shared/theme/pak_spacing.dart';
import '../shared/theme/pak_text_styles.dart';
import 'card_form_sheet.dart';
import 'card_tile.dart';

/// Khoảng từ đỉnh vùng nội dung (dưới nav-bar) tới card đầu.
const double cardsListTop = PakSpacing.s4;

/// Lề ngang của empty-state.
const double cardsEmptyInset = PakSpacing.s6;

/// Cỡ dấu "+" của fab-new-card.
const double cardsFabGlyph = 26;

/// Độ dày nét dấu "+".
const double cardsFabStroke = 3;

/// S7 — tab Quản lý mật khẩu (FR-17, FR-18, FR-20, FR-21): nav-bar
/// `tab.cards`; danh sách credential-card theo thứ tự của `VaultSession`
/// (`createdAt` giảm dần, hòa theo id) hoặc empty-state `empty.cards` căn
/// giữa; fab-new-card tròn teal góc dưới phải luôn nổi trên danh sách.
///
/// Chỉ đọc card qua `vaultSessionProvider` và dựng lại khi
/// `VaultSession.cardsChanged` phát. Search-bar thuộc story 3.4.
class CardsScreen extends ConsumerStatefulWidget {
  const CardsScreen({super.key});

  @override
  ConsumerState<CardsScreen> createState() => _CardsScreenState();
}

class _CardsScreenState extends ConsumerState<CardsScreen> {
  StreamSubscription<void>? _changes;

  /// Đang có S9 mở từ màn này: chặn bấm FAB lặp.
  bool _formOpen = false;

  @override
  void initState() {
    super.initState();
    _changes = ref.read(vaultSessionProvider).cardsChanged.listen((_) {
      if (mounted) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    unawaited(_changes?.cancel());
    super.dispose();
  }

  Future<void> _openNewCard() async {
    if (_formOpen) {
      return;
    }
    final id = ref.read(vaultSessionProvider).newCardId();
    if (id == null) {
      return;
    }
    _formOpen = true;
    try {
      await ref
          .read(modalPresenterProvider)
          .showSheet<void>(
            builder: (context, handle) =>
                CardFormSheet(cardId: id, handle: handle),
          );
    } finally {
      _formOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final cards = switch (ref.watch(vaultSessionProvider).readCards()) {
      SessionOk(:final value) => value,
      SessionLocked() => const <VaultCard>[],
    };
    final background = CupertinoDynamicColor.resolve(
      PakColors.surfaceGrouped,
      context,
    );
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return CupertinoPageScaffold(
      backgroundColor: background,
      navigationBar: CupertinoNavigationBar(
        middle: Text(l10n.tabCards),
        backgroundColor: background,
        border: null,
        automaticallyImplyLeading: false,
        automaticBackgroundVisibility: false,
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: cards.isEmpty
                ? const _EmptyCards()
                : ContentColumn(
                    child: ListView.separated(
                      key: const ValueKey('cards.list'),
                      padding: const EdgeInsets.fromLTRB(
                        PakSpacing.margin,
                        cardsListTop,
                        PakSpacing.margin,
                        // Card cuối không nằm dưới FAB.
                        PakSpacing.fabSize + 2 * PakSpacing.margin,
                      ),
                      itemCount: cards.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: PakSpacing.cardGap),
                      itemBuilder: (context, index) => CardTile(
                        key: ValueKey<String>(cards[index].id),
                        card: cards[index],
                      ),
                    ),
                  ),
          ),
          Positioned(
            right: PakSpacing.margin,
            bottom: PakSpacing.margin + bottomInset,
            child: NewCardButton(
              label: l10n.cardNewTitle,
              onPressed: () => unawaited(_openNewCard()),
            ),
          ),
        ],
      ),
    );
  }
}

/// empty-state `empty.cards`: chữ body `ink-secondary` căn giữa vùng nội
/// dung, lề ngang [cardsEmptyInset].
class _EmptyCards extends StatelessWidget {
  const _EmptyCards();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: cardsEmptyInset),
        child: Text(
          AppLocalizations.of(context).emptyCards,
          textAlign: TextAlign.center,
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
