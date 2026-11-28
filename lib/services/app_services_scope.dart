import 'package:flutter/widgets.dart';

import 'account_service.dart';
import 'cloud_sync_service.dart';
import 'plaza_api.dart';

/// 账号、云同步、广场这几个全局服务，放在 App 根部供任意页面取用。
///
/// 其余服务仍按项目约定用构造函数传递；这几个要在很多入口（剧详情页、设置页、
/// 播放页等）用到，逐层传参改动面太大，所以集中放在这里。取不到时返回 null，
/// 页面应隐藏相关入口（单独测试某个页面时就是这种情况）。
class AppServicesScope extends InheritedWidget {
  const AppServicesScope({
    super.key,
    required this.account,
    required this.plaza,
    this.cloudSync,
    required super.child,
  });

  final AccountService account;
  final PlazaApi plaza;
  final CloudSyncService? cloudSync;

  static AppServicesScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppServicesScope>();

  @override
  bool updateShouldNotify(AppServicesScope oldWidget) =>
      account != oldWidget.account ||
      plaza != oldWidget.plaza ||
      cloudSync != oldWidget.cloudSync;
}
