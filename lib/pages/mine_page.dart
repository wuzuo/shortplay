import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/account_service.dart';
import '../services/api_client.dart';
import '../services/app_info.dart';
import '../services/app_services_scope.dart';
import '../services/app_update_service.dart';
import '../services/cloud_sync_service.dart';
import '../services/device_profile.dart';
import '../services/download_service.dart';
import '../services/favorite_drama_store.dart';
import '../services/playback_preferences.dart';
import '../theme/app_colors.dart';
import '../widgets/account_avatar.dart';
import '../widgets/app_notice.dart';
import '../widgets/app_dialog.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_update_dialog.dart';
import 'account/account_login_page.dart';
import 'account/account_page.dart';
import 'cache_page.dart';
import 'favorite_dramas_page.dart';
import 'plaza/my_posts_page.dart';
import 'plaza/notifications_page.dart';
import 'plaza/plaza_widgets.dart' show ensurePlazaLogin;
import 'share_link_page.dart';
import 'tv_share_link_page.dart';

/// 「我的」：账号、收藏、常用入口。观看历史在底部「历史」，这里不重复；
/// 清晰度、电视模式、检查更新这些低频设置收在「设置」子页面里。
class MinePage extends StatefulWidget {
  const MinePage({
    super.key,
    required this.apiClient,
    this.downloadService,
    this.appUpdateService,
    this.onHomeModeChanged,
    this.accountService,
    this.cloudSyncService,
  });

  final ApiClient apiClient;
  final DownloadService? downloadService;
  final AppUpdateService? appUpdateService;
  final VoidCallback? onHomeModeChanged;

  /// 为空时不显示账号（部分测试）
  final AccountService? accountService;
  final CloudSyncService? cloudSyncService;

  @override
  State<MinePage> createState() => _MinePageState();
}

class _MinePageState extends State<MinePage> {
  AppColors get _colors => AppColors.of(context);

  /// 收藏部数，显示在「我的收藏」右边
  int? _favoriteCount;

  @override
  void initState() {
    super.initState();
    FavoriteDramaStore.revision.addListener(_loadFavoriteCount);
    _loadFavoriteCount();
  }

  Future<void> _loadFavoriteCount() async {
    try {
      final items = await FavoriteDramaStore.load();
      if (mounted) setState(() => _favoriteCount = items.length);
    } catch (_) {}
  }

  late final Future<String> _appVersion = loadAppVersion();
  late final AppUpdateService _updates =
      widget.appUpdateService ?? AppUpdateService(apiClient: widget.apiClient);
  final CancelToken _checkCancelToken = CancelToken();
  bool _checking = false;
  bool _savingQuality = false;

  Future<void> _chooseDefaultQuality() async {
    if (_savingQuality) return;
    final selected = await showAppChoiceSheet<String>(
      context,
      title: '默认清晰度',
      message: '视频没有所选清晰度时，使用可用档位。本地缓存和仅提供一个地址的视频按原画质播放。',
      selected: PlaybackPreferences.defaultDefinition.value,
      options: [
        for (final value in PlaybackPreferences.definitions)
          AppSheetAction(PlaybackPreferences.label(value), value),
      ],
    );
    if (selected == null || !mounted) return;
    setState(() => _savingQuality = true);
    try {
      await PlaybackPreferences.save(selected);
    } catch (_) {
      if (mounted) {
        showAppNotice(context,
            message: '保存默认清晰度失败，请重试', kind: AppNoticeKind.error);
      }
    } finally {
      if (mounted) setState(() => _savingQuality = false);
    }
  }

  Future<void> _chooseTvMode() async {
    final current = DeviceProfile.tvMode.value;
    final auto = DeviceProfile.autoDetectedTv ? '电视' : '手机';
    final selected = await showAppChoiceSheet<TvModeSetting>(
      context,
      title: '电视模式',
      message: '电视打开后仍是手机界面时选「开启」；手机被误识别成电视时选「关闭」。切换后会回到首页。',
      selected: current,
      options: [
        AppSheetAction('自动', TvModeSetting.auto, subtitle: '当前识别为$auto'),
        const AppSheetAction('开启', TvModeSetting.on, subtitle: '遥控器操作的电视界面'),
        const AppSheetAction('关闭', TvModeSetting.off, subtitle: '触屏操作的手机界面'),
      ],
    );
    if (selected == null || selected == current || !mounted) return;
    try {
      await DeviceProfile.setTvMode(selected);
    } catch (_) {
      if (mounted) {
        showAppNotice(context,
            message: '保存电视模式失败，请重试', kind: AppNoticeKind.error);
      }
    }
  }

  Future<void> _chooseThemeMode() async {
    final current = AppThemeMode.mode.value;
    final selected = await showAppChoiceSheet<ThemeMode>(
      context,
      title: '深色模式',
      selected: current,
      options: [
        for (final m in [ThemeMode.system, ThemeMode.light, ThemeMode.dark])
          AppSheetAction(AppThemeMode.label(m), m,
              subtitle: m == ThemeMode.system ? '跟手机的深色模式一起切换' : null),
      ],
    );
    if (selected == null || selected == current || !mounted) return;
    try {
      await AppThemeMode.set(selected);
    } catch (_) {
      if (mounted) {
        showAppNotice(context,
            message: '保存深色模式失败，请重试', kind: AppNoticeKind.error);
      }
    }
  }

  @override
  void dispose() {
    FavoriteDramaStore.revision.removeListener(_loadFavoriteCount);
    _checkCancelToken.cancel('关闭设置页面');
    super.dispose();
  }

  Future<void> _openShareRecognition() async {
    final changed = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => ShareLinkPage(
          apiClient: widget.apiClient, downloadService: widget.downloadService),
    ));
    if (changed == true && mounted) widget.onHomeModeChanged?.call();
  }

  Future<void> _checkForUpdates() async {
    if (_checking) return;
    setState(() => _checking = true);
    try {
      final update = await _updates.check(cancelToken: _checkCancelToken);
      if (!mounted) return;
      setState(() => _checking = false);
      if (update == null) {
        showAppNotice(context, message: '当前已是最新版本');
        return;
      }
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => AppUpdateDialog(update: update, service: _updates),
      );
    } catch (error) {
      if (mounted) {
        showAppNotice(context,
            message: '检查更新失败',
            detail: appUpdateError(error),
            kind: AppNoticeKind.error);
      }
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  void _push(Widget page) =>
      Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => page));

  void _openAccount() {
    final account = widget.accountService;
    if (account == null) return;
    _push(account.isLoggedIn
        ? AccountPage(account: account, cloudSync: widget.cloudSyncService)
        : AccountLoginPage(account: account));
  }

  void _openFavorites() => _push(FavoriteDramasPage(
      apiClient: widget.apiClient, downloadService: widget.downloadService));

  void _openCache() {
    final downloads = widget.downloadService;
    if (downloads == null) return;
    _push(CachePage(downloadService: downloads, apiClient: widget.apiClient));
  }

  Future<void> _openMyPosts() async {
    if (!await ensurePlazaLogin(context) || !mounted) return;
    _push(MyPostsPage(
        apiClient: widget.apiClient, downloadService: widget.downloadService));
  }

  Future<void> _openNotifications() async {
    if (!await ensurePlazaLogin(context) || !mounted) return;
    _push(NotificationsPage(
        apiClient: widget.apiClient, downloadService: widget.downloadService));
  }

  /// 电视上没法粘贴链接，用手机扫码投递
  void _openTvScan() => _push(TvShareLinkPage(
      apiClient: widget.apiClient, downloadService: widget.downloadService));

  @override
  Widget build(BuildContext context) {
    final tv = DeviceProfile.isTv;
    final hasAccount = widget.accountService != null && !tv;
    final plaza = AppServicesScope.maybeOf(context)?.plaza;
    final downloads = widget.downloadService;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: appSystemUiStyle(context),
      child: Scaffold(
        backgroundColor: _colors.page,
        // 顶部不留安全区：头部的浅色块一直延伸到状态栏下面
        body: SafeArea(
          top: false,
          bottom: false,
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: ListView(
                padding: const EdgeInsets.only(bottom: 32),
                children: [
                  // 头部和常用入口是一整块浅色（深色模式下浮在更暗的页面底上）
                  ColoredBox(
                    color: _colors.surface,
                    child: Column(children: [
                      SizedBox(height: MediaQuery.paddingOf(context).top),
                      _MineHeader(
                          account: widget.accountService, onTap: _openAccount),
                      // 常用入口：一排细线图标
                      Padding(
                        padding: const EdgeInsets.fromLTRB(8, 0, 8, 14),
                        child: Row(children: [
                          if (downloads != null)
                            Expanded(
                              child: ListenableBuilder(
                                listenable: downloads,
                                builder: (_, __) => _Entry(
                                  icon: 'o_download',
                                  label: '缓存',
                                  dot: downloads.groups.values
                                      .any((g) => !g.isAllCompleted),
                                  onTap: _openCache,
                                ),
                              ),
                            ),
                          Expanded(
                            child: tv
                                ? _Entry(
                                    icon: 'o_qr',
                                    label: '扫码播放',
                                    onTap: _openTvScan)
                                : _Entry(
                                    icon: 'o_link',
                                    label: '识别',
                                    onTap: _openShareRecognition),
                          ),
                          if (hasAccount) ...[
                            Expanded(
                              child: _Entry(
                                  icon: 'o_article',
                                  label: '帖子',
                                  onTap: _openMyPosts),
                            ),
                            Expanded(
                              child: plaza == null
                                  ? _Entry(
                                      icon: 'o_bell',
                                      label: '消息',
                                      onTap: _openNotifications)
                                  : ValueListenableBuilder<int>(
                                      valueListenable: plaza.unread,
                                      builder: (_, count, __) => _Entry(
                                        icon: 'o_bell',
                                        label: '消息',
                                        dot: count > 0,
                                        onTap: _openNotifications,
                                      ),
                                    ),
                            ),
                          ],
                        ]),
                      ),
                    ]),
                  ),
                  const _Gap(),
                  // 收藏只占一行，点进去看全部（观看历史在「历史」里，这里不重复）
                  _SettingsRow(
                    icon: 'o_star',
                    title: '我的收藏',
                    value:
                        (_favoriteCount ?? 0) > 0 ? '$_favoriteCount 部' : null,
                    onTap: _openFavorites,
                    last: true,
                  ),
                  const _Gap(),
                  // 设置项（im 列表风格）
                  if (defaultTargetPlatform == TargetPlatform.android)
                    ValueListenableBuilder<TvModeSetting>(
                      valueListenable: DeviceProfile.tvMode,
                      builder: (_, mode, __) => _SettingsRow(
                        icon: 'o_tv',
                        title: '电视模式',
                        value: mode.label,
                        onTap: _chooseTvMode,
                      ),
                    ),
                  ValueListenableBuilder<String>(
                    valueListenable: PlaybackPreferences.defaultDefinition,
                    builder: (_, value, __) => _SettingsRow(
                      icon: 'o_tune',
                      title: '默认清晰度',
                      value: PlaybackPreferences.label(value),
                      onTap: _savingQuality ? null : _chooseDefaultQuality,
                    ),
                  ),
                  // 电视界面固定浅色，不提供
                  if (!DeviceProfile.isTv)
                    ValueListenableBuilder<ThemeMode>(
                      valueListenable: AppThemeMode.mode,
                      builder: (_, mode, __) => _SettingsRow(
                        icon: 'o_moon',
                        title: '深色模式',
                        value: AppThemeMode.label(mode),
                        onTap: _chooseThemeMode,
                      ),
                    ),
                  ListenableBuilder(
                    listenable: _updates,
                    builder: (_, __) => FutureBuilder<String>(
                      future: _appVersion,
                      builder: (_, snapshot) {
                        final available = _updates.availableUpdate;
                        return _SettingsRow(
                          last: true,
                          icon: 'o_refresh',
                          title: _checking ? '正在检查更新…' : '检查更新',
                          value: available != null
                              ? '新版本 ${available.version}'
                              : snapshot.hasData
                                  ? '当前 ${snapshot.data}'
                                  : null,
                          dot: available != null,
                          onTap: _checking ? null : _checkForUpdates,
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 顶部：头像、名字、用户名，点进账号页
class _MineHeader extends StatelessWidget {
  const _MineHeader({this.account, this.onTap});

  final AccountService? account;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final account = this.account;
    if (account == null) return _content(context, null);
    return ListenableBuilder(
        listenable: account, builder: (_, __) => _content(context, account));
  }

  Widget _content(BuildContext context, AccountService? account) {
    final user = account?.user;
    final String title;
    final String subtitle;
    if (account == null) {
      title = '龙龙短剧';
      subtitle = '免费好剧，随时开追';
    } else if (user == null) {
      title = '登录 / 注册';
      subtitle = '登录后播放记录和收藏多设备同步';
    } else {
      title = user.displayName;
      subtitle = '用户名 ${user.username}';
    }
    return InkWell(
      onTap: account == null ? null : onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 28, 16, 24),
        child: Row(children: [
          ExcludeSemantics(
            child: user != null
                ? AccountAvatar(user: user, size: 64)
                : ClipOval(
                    child: Image.asset('assets/icons/app_logo.png',
                        width: 64,
                        height: 64,
                        fit: BoxFit.cover,
                        filterQuality: FilterQuality.medium),
                  ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w600,
                      color: AppColors.of(context).text)),
              const SizedBox(height: 6),
              Text(subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 13.5, color: AppColors.of(context).secondary)),
            ]),
          ),
          if (account != null)
            AppIcon('chevron_right',
                color: AppColors.of(context).muted, size: 16),
        ]),
      ),
    );
  }
}

/// 一个常用入口：细线图标 + 文字，可带小红点
class _Entry extends StatelessWidget {
  const _Entry(
      {required this.icon, required this.label, this.dot = false, this.onTap});

  final String icon;
  final String label;
  final bool dot;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Stack(clipBehavior: Clip.none, children: [
            AppIcon(icon, size: 24, color: AppColors.of(context).icon),
            if (dot)
              Positioned(
                right: -3,
                top: -1,
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                      color: Color(0xFFFA5151), shape: BoxShape.circle),
                ),
              ),
          ]),
          const SizedBox(height: 7),
          Text(label,
              style: TextStyle(
                  fontSize: 12,
                  height: 1.2,
                  color: AppColors.of(context).secondary)),
        ]),
      ),
    );
  }
}

/// 分区之间的浅灰色窄条
class _Gap extends StatelessWidget {
  const _Gap();

  @override
  Widget build(BuildContext context) =>
      Container(height: 8, color: AppColors.of(context).canvas);
}

/// 一行设置：细线图标、标题、右侧灰色的值、箭头；行之间是从文字处开始的细线
class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.icon,
    required this.title,
    this.value,
    this.onTap,
    this.last = false,
    this.dot = false,
  });

  /// 值前面显示一个小红点（比如有新版本）
  final bool dot;

  /// assets/icons/app/ 里的细线图标名（o_ 开头）
  final String icon;
  final String title;
  final String? value;
  final VoidCallback? onTap;

  /// 最后一行下面不画分割线
  final bool last;

  @override
  Widget build(BuildContext context) {
    // 每一行自带浅色底，几行连在一起就是一组浮在页面底上的块
    return Material(
      color: AppColors.of(context).surface,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.only(left: 20),
          child: Row(children: [
            AppIcon(icon, size: 22, color: AppColors.of(context).icon),
            const SizedBox(width: 14),
            Expanded(
              child: Container(
                height: 54,
                padding: const EdgeInsets.only(right: 16),
                decoration: BoxDecoration(
                  border: last
                      ? null
                      : Border(
                          bottom: BorderSide(
                              color: AppColors.of(context).stroke, width: 0.5)),
                ),
                child: Row(children: [
                  Expanded(
                    child: Text(title,
                        style: TextStyle(
                            fontSize: 15.5, color: AppColors.of(context).text)),
                  ),
                  if (dot)
                    Container(
                      width: 7,
                      height: 7,
                      decoration: const BoxDecoration(
                          color: Color(0xFFFF2442), shape: BoxShape.circle),
                    ),
                  if (value != null)
                    Padding(
                      padding: const EdgeInsets.only(left: 8, right: 4),
                      child: Text(value!,
                          style: TextStyle(
                              fontSize: 14,
                              color: AppColors.of(context).secondary)),
                    ),
                  if (onTap != null)
                    AppIcon('chevron_right',
                        color: AppColors.of(context).muted, size: 14),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
