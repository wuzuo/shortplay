import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'pages/home_page.dart';
import 'services/account_service.dart';
import 'services/api_client.dart';
import 'services/app_route_observer.dart';
import 'services/app_services_scope.dart';
import 'services/app_update_service.dart';
import 'services/cloud_sync_service.dart';
import 'services/device_profile.dart';
import 'services/download_service.dart';
import 'services/playback_preferences.dart';
import 'services/plaza_api.dart';
import 'theme/app_colors.dart';
import 'widgets/app_dialog.dart';
import 'widgets/app_update_gate.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await DeviceProfile.init();
  await AppThemeMode.load();
  // 内容铺到状态栏和手势条下面，系统栏透明（颜色由各页面的底色决定）
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  try {
    await PlaybackPreferences.load();
  } catch (error) {
    debugPrint('读取默认清晰度失败，使用自动选档：$error');
  }
  final apiClient = ApiClient();
  apiClient.playbackPolicies.start();
  // 先建同步服务再恢复登录态：恢复后会触发一次启动同步
  final account = AccountService();
  final cloudSync = CloudSyncService(account: account);
  await account.restore();
  runApp(
    ShortPlayApp(
      apiClient: apiClient,
      downloadService: DownloadService(apiClient: apiClient),
      accountService: account,
      cloudSyncService: cloudSync,
    ),
  );
}

class ShortPlayApp extends StatefulWidget {
  const ShortPlayApp({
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

  /// 不传时内部创建（测试用），不会联网
  final AccountService? accountService;
  final CloudSyncService? cloudSyncService;

  @override
  State<ShortPlayApp> createState() => _ShortPlayAppState();
}

class _ShortPlayAppState extends State<ShortPlayApp>
    with WidgetsBindingObserver {
  late final AppUpdateService _updates =
      widget.appUpdateService ?? AppUpdateService(apiClient: widget.apiClient);
  late final AccountService _account =
      widget.accountService ?? AccountService();
  late final CloudSyncService _cloudSync =
      widget.cloudSyncService ?? CloudSyncService(account: _account);
  late final PlazaApi _plaza = PlazaApi(_account);
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();

  /// 换账号且本机还有上一个账号的记录时，让用户选择清空还是合并
  Future<bool> _confirmReplaceLocal() async {
    // 等登录页完成关闭 / 跳转后再弹，避免被登录页的关闭动作误关
    await Future<void>.delayed(const Duration(milliseconds: 600));
    final context = _navigatorKey.currentContext;
    if (context == null || !context.mounted) return false;
    return showAppConfirm(
      context,
      title: '本机有其他账号的记录',
      message: '这台设备上的播放记录和收藏属于之前登录的账号。\n'
          '「换成当前账号」会清空本机记录，换成当前账号云端的记录（之前的账号重新登录可以找回）；'
          '「合并」会把本机记录并入当前账号。',
      cancelLabel: '合并',
      confirmLabel: '换成当前账号',
      barrierDismissible: false,
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    DeviceProfile.revision.addListener(_onDeviceProfileChanged);
    _cloudSync.confirmReplaceLocal = _confirmReplaceLocal;
    // 登录状态变化（含启动时恢复登录）后刷新未读消息
    _account.addListener(_onAccountChanged);
    unawaited(_plaza.refreshUnread());
    // 前台定时查未读消息（退到后台停止）
    _plaza.startPolling();
  }

  int? _lastUserId;

  void _onAccountChanged() {
    final id = _account.user?.id;
    if (id == _lastUserId) return;
    _lastUserId = id;
    unawaited(_plaza.refreshUnread());
  }

  void _onDeviceProfileChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _plaza.stopPolling();
    DeviceProfile.revision.removeListener(_onDeviceProfileChanged);
    _account.removeListener(_onAccountChanged);
    if (widget.appUpdateService == null) _updates.dispose();
    if (widget.cloudSyncService == null) _cloudSync.dispose();
    if (widget.accountService == null) _account.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 回到前台拉取别的设备的改动；退到后台前把本机改动传上去
    if (state == AppLifecycleState.resumed ||
        state == AppLifecycleState.paused) {
      unawaited(_cloudSync.syncNow());
    }
    if (state == AppLifecycleState.resumed) {
      _plaza.startPolling();
      unawaited(_plaza.refreshUnread());
    }
    // 退到后台就不再定时查未读，回到前台再开始
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _plaza.stopPolling();
    }
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      // 生命周期回调无法 await，捕获保存错误以免成为未处理的 Future。
      unawaited(widget.downloadService.saveState().catchError((Object error) {
        debugPrint('后台保存缓存失败: $error');
      }));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: AppThemeMode.mode,
      builder: (context, themeMode, _) => _app(themeMode),
    );
  }

  Widget _app(ThemeMode themeMode) {
    return MaterialApp(
      navigatorKey: _navigatorKey,
      // 识别到遥控器后切换为电视模式，整棵界面按电视布局重新创建
      key: ValueKey(DeviceProfile.revision.value),
      title: 'ShortPlay',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(dark: false),
      darkTheme: buildAppTheme(dark: true),
      // 电视界面的配色是按浅色调的，先固定浅色
      themeMode: DeviceProfile.isTv ? ThemeMode.light : themeMode,
      navigatorObservers: [appRouteObserver],
      builder: (_, child) => AppServicesScope(
        account: _account,
        plaza: _plaza,
        cloudSync: _cloudSync,
        child: AppUpdateGate(
          service: _updates,
          child: child ?? const SizedBox.shrink(),
        ),
      ),
      home: HomePage(
        apiClient: widget.apiClient,
        downloadService: widget.downloadService,
        appUpdateService: _updates,
        accountService: _account,
        cloudSyncService: _cloudSync,
      ),
    );
  }
}
