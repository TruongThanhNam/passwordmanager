import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';

import '../../l10n/app_localizations.dart';
import '../cards/cards_screen.dart';
import '../generator/generator_screen.dart';
import '../settings/settings_screen.dart';
import 'icons/tab_icons.dart';
import 'theme/pak_colors.dart';
import 'theme/pak_spacing.dart';
import 'toast_host.dart';

/// Chiều cao tab bar, không tính home indicator (UX-DR29).
const double pakTabBarHeight = PakSpacing.toolbarHeight;

/// Thời gian cuộn về đầu khi bấm lại tab đang chọn.
const Duration scrollToTopDuration = Duration(milliseconds: 300);

/// Cây UI sau đăng nhập (AD-23, FR-45): navigator gốc của phiên (nơi
/// `ModalPresenter` mở mọi sheet/dialog) chứa `CupertinoTabScaffold`
/// 3 tab, mỗi tab một `CupertinoTabView` (navigator riêng). Tab mặc định là
/// Quản lý mật khẩu. [ToastHost] bọc navigator gốc nên toast nằm trên mọi
/// route, kể cả sheet.
///
/// `SessionGate` bọc cây này trong `KeyedSubtree` theo epoch: khóa = thay cả
/// cây, mọi state của phiên bị gỡ.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, this.navigatorKey});

  /// Key của navigator gốc, để `SessionGate` chuyển nút Back hệ thống.
  final GlobalKey<NavigatorState>? navigatorKey;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  final _tabs = CupertinoTabController();

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ToastHost(
      tabBarHeight: pakTabBarHeight,
      child: Navigator(
        key: widget.navigatorKey,
        onGenerateRoute: (settings) => PageRouteBuilder<void>(
          settings: settings,
          pageBuilder: (context, _, _) => _TabShell(controller: _tabs),
        ),
      ),
    );
  }
}

class _TabShell extends StatefulWidget {
  const _TabShell({required this.controller});

  final CupertinoTabController controller;

  @override
  State<_TabShell> createState() => _TabShellState();
}

class _TabShellState extends State<_TabShell> {
  static const int _tabCount = 3;

  /// Tab đang hiện trước cú bấm: `CupertinoTabScaffold` đổi
  /// `controller.index` rồi mới gọi `onTap`, nên phải tự nhớ. Chỉ tab bar đổi
  /// tab trong app này.
  late int _shown;

  /// Gốc nội dung của từng tab, để tìm vùng cuộn chính của tab đó.
  final List<GlobalKey> _roots = List.generate(_tabCount, (_) => GlobalKey());

  @override
  void initState() {
    super.initState();
    // Đọc ngay: khởi tạo trễ sẽ chạy trong `_onTap`, khi index đã đổi.
    _shown = widget.controller.index;
  }

  /// Bấm lại tab đang chọn thì cuộn về đầu (UX-DR29); chuyển từ tab khác
  /// sang thì giữ nguyên vị trí cuộn.
  void _onTap(int index) {
    final reselected = index == _shown;
    _shown = index;
    if (reselected) {
      _scrollToTop(index);
    }
  }

  /// Mỗi route có `PrimaryScrollController` riêng và danh sách của màn trong
  /// tab dùng nó; tab không có gì để cuộn thì không làm gì.
  void _scrollToTop(int index) {
    final root = _roots[index].currentContext;
    if (root == null) {
      return;
    }
    final scroll = PrimaryScrollController.maybeOf(root);
    if (scroll != null && scroll.hasClients) {
      unawaited(
        scroll.animateTo(
          0,
          duration: scrollToTopDuration,
          curve: Curves.easeOutCubic,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return CupertinoTabScaffold(
      controller: widget.controller,
      backgroundColor: PakColors.surfaceBase,
      tabBar: CupertinoTabBar(
        height: pakTabBarHeight,
        iconSize: pakTabIconSize,
        backgroundColor: PakColors.surfaceToolbar,
        activeColor: PakColors.accent,
        inactiveColor: PakColors.inkTabInactive,
        border: const Border(
          top: BorderSide(color: PakColors.separator, width: 0),
        ),
        onTap: _onTap,
        items: [
          BottomNavigationBarItem(
            icon: const PakTabIcon(PakTabGlyph.key),
            label: l10n.tabCards,
          ),
          BottomNavigationBarItem(
            icon: const PakTabIcon(PakTabGlyph.wand),
            label: l10n.tabGenerator,
          ),
          BottomNavigationBarItem(
            icon: const PakTabIcon(PakTabGlyph.dial),
            label: l10n.tabSettings,
          ),
        ],
      ),
      tabBuilder: (context, index) => CupertinoTabView(
        builder: (context) => KeyedSubtree(
          key: _roots[index],
          child: switch (index) {
            cardsTabIndex => CardsScreen(tabs: widget.controller),
            1 => const GeneratorScreen(),
            _ => const SettingsScreen(),
          },
        ),
      ),
    );
  }
}
