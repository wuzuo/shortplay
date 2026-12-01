import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/account_service.dart';
import '../services/api_client.dart';
import '../services/app_services_scope.dart';
import '../services/app_update_service.dart';
import '../services/cloud_sync_service.dart';
import '../services/device_profile.dart';
import '../services/download_service.dart';
import '../services/hidden_feed_access.dart';
import '../theme/app_colors.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_notice.dart';
import '../widgets/tv_tap.dart';
import 'home/continue_watching_bar.dart';
import 'home/home_feed_page.dart';
import 'play_history_page.dart';
import 'plaza/plaza_page.dart';
import 'mine_page.dart';
import 'twixive/twixive_home_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.apiClient,
    required this.downloadService,
    this.appUpdateService,
    this.accountService,
    this.cloudSyncService,
  });

  final ApiClient apiClient;
  final DownloadService downloadService;
  final AppUpdateService? appUpdateService;
  final AccountService? accountService;
  final CloudSyncService? cloudSyncService;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _currentIndex = 0;
  bool _tvTopBarFocused = false;
  final _feedAccess = HiddenFeedAccess();
  bool _feedModeReady = false;
  final _homeFeedKey = GlobalKey<HomeFeedPageState>();

  late final List<Widget> _pages;

  // GlobalKey用于访问PlayHistoryPage的state，实现tab切换时刷新
  final _playHistoryKey = GlobalKey<PlayHistoryPageState>();

  // 广场第一次切过去时才加载，避免 App 启动时多一次联网
  final _plazaKey = GlobalKey<PlazaPageState>();

  @override
  void initState() {
    super.initState();
    _pages = [
      _buildHomeFeed(),
      PlayHistoryPage(
        key: _playHistoryKey,
        apiClient: widget.apiClient,
        downloadService: widget.downloadService,
      ),
      PlazaPage(
        key: _plazaKey,
        apiClient: widget.apiClient,
        downloadService: widget.downloadService,
      ),
      MinePage(
        apiClient: widget.apiClient,
        downloadService: widget.downloadService,
        appUpdateService: widget.appUpdateService,
        accountService: widget.accountService,
        cloudSyncService: widget.cloudSyncService,
        onHomeModeChanged: DeviceProfile.isTv ? null : _onHomeModeChanged,
      ),
    ];
    if (DeviceProfile.isTv) {
      _feedModeReady = true;
    } else {
      unawaited(_loadFeedMode());
    }
  }

  Widget _buildHomeFeed() {
    if (!DeviceProfile.isTv && _feedAccess.enabled) {
      return TwixiveHomePage(apiClient: widget.apiClient);
    }
    return HomeFeedPage(
      key: _homeFeedKey,
      onTvTopBarFocusChanged: (focused) {
        if (mounted && focused != _tvTopBarFocused) {
          setState(() => _tvTopBarFocused = focused);
        }
      },
      apiClient: widget.apiClient,
      downloadService: widget.downloadService,
    );
  }

  Future<void> _loadFeedMode() async {
    try {
      await _feedAccess.load();
    } catch (error) {
      debugPrint('读取首页模式失败：$error');
    }
    if (!mounted) return;
    setState(() {
      _pages[0] = _buildHomeFeed();
      _feedModeReady = true;
    });
  }

  void _onHomeModeChanged() {
    unawaited(_reloadHomeMode());
  }

  Future<void> _reloadHomeMode() async {
    try {
      await _feedAccess.load();
      if (!mounted) return;
      setState(() {
        _pages[0] = _buildHomeFeed();
        _currentIndex = 0;
      });
      showAppNotice(context,
          message: _feedAccess.enabled ? '已切换首页' : '已恢复短剧首页');
    } catch (_) {
      if (mounted) {
        showAppNotice(context,
            message: '读取首页模式失败，请重试', kind: AppNoticeKind.error);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_feedModeReady) {
      return const Scaffold(
          body: Center(child: CircularProgressIndicator(strokeWidth: 2)));
    }
    return PopScope(
      canPop: !DeviceProfile.isTv || _currentIndex != 0 || _tvTopBarFocused,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && DeviceProfile.isTv && _currentIndex == 0) {
          _homeFeedKey.currentState?.focusCurrentTvTab();
        }
      },
      child: _buildScaffold(),
    );
  }

  Widget _buildScaffold() {
    final c = AppColors.of(context);
    // 底部手势条区域透明，底部导航的底色一直铺到屏幕最下面
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: appSystemUiStyle(context),
      child: Scaffold(
        backgroundColor: DeviceProfile.isTv ? const Color(0xFFF4F5F8) : c.page,
        body: Stack(
          children: [
            IndexedStack(
              index: _currentIndex,
              children: _pages.indexed
                  .map((entry) => ExcludeFocus(
                        excluding: entry.$1 != _currentIndex,
                        child: entry.$2,
                      ))
                  .toList(),
            ),
            // 电视端不显示，避免打乱遥控器的焦点顺序。
            if (!DeviceProfile.isTv && !_feedAccess.enabled)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: ContinueWatchingBar(
                  apiClient: widget.apiClient,
                  downloadService: widget.downloadService,
                  active: _currentIndex == 0,
                ),
              ),
          ],
        ),
        bottomNavigationBar: DeviceProfile.isTv
            ? _buildTvNavigation()
            : DecoratedBox(
                // 顶部一条细线，和页面内容分开
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: c.stroke, width: 0.5)),
                ),
                child: Theme(
                  // 沿用当前主题（深色模式），只去掉点击水波纹
                  data: Theme.of(context).copyWith(
                    splashColor: Colors.transparent,
                    highlightColor: Colors.transparent,
                  ),
                  child: BottomNavigationBar(
                    currentIndex: _currentIndex,
                    onTap: _selectPage,
                    type: BottomNavigationBarType.fixed,
                    backgroundColor: c.surface,
                    elevation: 0,
                    selectedItemColor: c.text,
                    unselectedItemColor: c.secondary,
                    selectedFontSize: 10,
                    unselectedFontSize: 10,
                    showSelectedLabels: true,
                    showUnselectedLabels: true,
                    items: [
                      _navItem('home', '首页'),
                      _navItem('history', '历史'),
                      _navItem('plaza', '广场', unreadBadge: true),
                      _navItem('person', '我的', updateBadge: true),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  /// 底部导航图标（统一风格的实心图标，没选中浅灰、选中品牌红）
  BottomNavigationBarItem _navItem(String icon, String label,
      {bool unreadBadge = false, bool updateBadge = false}) {
    Widget build(Color color) {
      final child = AppIcon(icon, size: 26, color: color);
      if (unreadBadge) return _withUnreadBadge(child);
      if (updateBadge) return _withUpdateDot(child);
      return child;
    }

    return BottomNavigationBarItem(
      icon: build(AppColors.of(context).muted),
      activeIcon: build(const Color(0xFFFF2442)),
      label: label,
    );
  }

  /// 广场图标上的未读红点
  Widget _withUnreadBadge(Widget icon) {
    final plaza = AppServicesScope.maybeOf(context)?.plaza;
    if (plaza == null) return icon;
    return ValueListenableBuilder<int>(
      valueListenable: plaza.unread,
      builder: (_, count, child) => Badge(
        isLabelVisible: count > 0,
        label: Text(count > 99 ? '99+' : '$count'),
        backgroundColor: const Color(0xFFFF2442),
        child: child,
      ),
      child: icon,
    );
  }

  /// 「我的」图标上的新版本小红点（不带数字）
  Widget _withUpdateDot(Widget icon) {
    final updates = widget.appUpdateService;
    if (updates == null) return icon;
    return ListenableBuilder(
      listenable: updates,
      builder: (_, child) => Badge(
        isLabelVisible: updates.availableUpdate != null,
        smallSize: 8,
        backgroundColor: const Color(0xFFFF2442),
        child: child,
      ),
      child: icon,
    );
  }

  void _selectPage(int index) {
    final reselected = index == _currentIndex;
    setState(() => _currentIndex = index);
    // 切换到播放记录 tab 时刷新，显示最新的播放记录
    if (index == 1) _playHistoryKey.currentState?.refresh();
    // 每次点广场都刷新；已经在广场再点一次会先回到顶部
    if (index == 2) _plazaKey.currentState?.onShown(reselected: reselected);
  }

  Widget _buildTvNavigation() {
    const labels = ['首页', '历史', '广场', '我的'];
    const icons = ['home', 'history', 'plaza', 'person'];
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(24, 10, 24, 14),
      child: Center(
        heightFactor: 1,
        child: Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: const Color(0xFFE6E9EF)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: List.generate(labels.length, (index) {
              final selected = index == _currentIndex;
              final color =
                  selected ? const Color(0xFFFF2442) : const Color(0xFF747B88);
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: TvTap(
                  borderRadius: 16,
                  focusScale: 1,
                  onTap: () => _selectPage(index),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: 112,
                    height: 42,
                    decoration: BoxDecoration(
                      color: selected
                          ? const Color(0xFFFFF0F3)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        index == 3
                            ? _withUpdateDot(
                                AppIcon(icons[index], color: color, size: 21))
                            : AppIcon(icons[index], color: color, size: 21),
                        const SizedBox(width: 8),
                        Text(labels[index],
                            style: TextStyle(
                              color: color,
                              fontSize: 14,
                              fontWeight:
                                  selected ? FontWeight.w600 : FontWeight.w500,
                            )),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}
