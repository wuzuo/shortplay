import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/device_profile.dart';
import '../widgets/app_icon.dart';

/// 品牌红，浅色深色都一样
const Color kBrandRed = Color(0xFFFF2442);

/// 危险操作的红字（删除、退出）
const Color kDangerRed = Color(0xFFFA5151);

/// App 的中性色，分浅色和深色两套（参考 im 的暗黑配色，色相改成中性灰，配红色主色）。
///
/// 用法：`final c = AppColors.of(context);` 然后 `c.text`、`c.surface`……
/// 品牌色、橙色、绿色这类语义色两套一样，直接用常量。
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.page,
    required this.canvas,
    required this.surface,
    required this.raised,
    required this.stroke,
    required this.text,
    required this.body,
    required this.secondary,
    required this.muted,
    required this.icon,
    required this.accentSoft,
    required this.placeholder,
    required this.link,
  });

  /// 整页底色：浅色是白；深色是最暗的一层，上面的顶栏、列表组用 [surface] 浮起来（im 的层次感）
  final Color page;

  /// 分组之间的灰色间隔、灰底页面
  final Color canvas;

  /// 页面和卡片的底色（浅色是白）
  final Color surface;

  /// 输入框、浅灰卡片、评论块的底色
  final Color raised;

  /// 分割线、描边
  final Color stroke;

  /// 标题、正文主色
  final Color text;

  /// 长段正文（比标题稍浅）
  final Color body;

  /// 次要文字：时间、说明、右侧的值
  final Color secondary;

  /// 更淡的：箭头、占位提示
  final Color muted;

  /// 普通图标
  final Color icon;

  /// 浅红底（未读条、选中态、头像占位）
  final Color accentSoft;

  /// 图片加载前的占位灰
  final Color placeholder;

  /// 链接蓝（消息页里的名字）
  final Color link;

  bool get isDark => surface.computeLuminance() < 0.2;

  static const light = AppColors(
    page: Colors.white,
    canvas: Color(0xFFF6F6F7),
    surface: Colors.white,
    raised: Color(0xFFF5F5F7),
    stroke: Color(0xFFEDEDEF),
    text: Color(0xFF1A1A1A),
    body: Color(0xFF333336),
    secondary: Color(0xFF8A8A8F),
    muted: Color(0xFFC7C7CC),
    icon: Color(0xFF2B2B2B),
    accentSoft: Color(0xFFFFF1F3),
    placeholder: Color(0xFFE5E5EA),
    link: Color(0xFF576B95),
  );

  /// 直接用 im 的暗黑阶梯（带一点点绿调的深灰）：page/canvas < surface < raised < stroke，
  /// 文字对比度都在 4.5 以上
  static const dark = AppColors(
    page: Color(0xFF121714),
    canvas: Color(0xFF121714),
    surface: Color(0xFF1C231E),
    raised: Color(0xFF252E28),
    stroke: Color(0xFF354139),
    text: Color(0xFFE4EBE6),
    body: Color(0xFFCDD6CF),
    secondary: Color(0xFFA6B3AA),
    muted: Color(0xFF7D9083),
    icon: Color(0xFFD5DED8),
    accentSoft: Color(0xFF3B2226),
    placeholder: Color(0xFF252E28),
    link: Color(0xFF8FB5E8),
  );

  /// 没有挂主题扩展时（比如测试里直接 pump MaterialApp）按亮度兜底
  static AppColors of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<AppColors>() ??
        (theme.brightness == Brightness.dark ? dark : light);
  }

  @override
  AppColors copyWith() => this;

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppColors(
      page: l(page, other.page),
      canvas: l(canvas, other.canvas),
      surface: l(surface, other.surface),
      raised: l(raised, other.raised),
      stroke: l(stroke, other.stroke),
      text: l(text, other.text),
      body: l(body, other.body),
      secondary: l(secondary, other.secondary),
      muted: l(muted, other.muted),
      icon: l(icon, other.icon),
      accentSoft: l(accentSoft, other.accentSoft),
      placeholder: l(placeholder, other.placeholder),
      link: l(link, other.link),
    );
  }
}

/// 状态栏图标颜色跟着主题走（深色页面用白色图标）
/// 底部手势条区域也设成透明，让页面底色（底部导航）透出来，不再是一块黑
SystemUiOverlayStyle appSystemUiStyle(BuildContext context) =>
    appSystemUiStyleFor(dark: AppColors.of(context).isDark);

SystemUiOverlayStyle appSystemUiStyleFor({required bool dark}) =>
    (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarContrastEnforced: false,
      systemNavigationBarIconBrightness:
          dark ? Brightness.light : Brightness.dark,
    );

/// 整个 App 的 ThemeData；[dark] 为 true 时是深色模式
ThemeData buildAppTheme({required bool dark}) {
  final c = dark ? AppColors.dark : AppColors.light;
  final brightness = dark ? Brightness.dark : Brightness.light;
  final scheme = ColorScheme.fromSeed(
    seedColor: kBrandRed,
    brightness: brightness,
  ).copyWith(
    primary: kBrandRed,
    onPrimary: Colors.white,
    secondary: const Color(0xFFFFD93D),
    surface: dark ? c.surface : const Color(0xFFFBFBFB),
    onSurface: c.text,
    outline: c.stroke,
    outlineVariant: c.stroke,
  );
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    extensions: [c],
    scaffoldBackgroundColor: c.page,
    canvasColor: c.surface,
    dividerColor: c.stroke,
    dividerTheme: DividerThemeData(color: c.stroke),
    // 页面左上角自动生成的返回 / 关闭按钮也用统一风格的图标
    actionIconTheme: ActionIconThemeData(
      backButtonIconBuilder: (_) => const AppIcon('back', size: 22),
      closeButtonIconBuilder: (_) => const AppIcon('close', size: 22),
    ),
    iconTheme: IconThemeData(color: c.icon),
    // 安卓用淡入转场，避免预测性返回在 OPPO 等系统手势下侧滑后界面假死
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
      },
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: c.surface,
      foregroundColor: c.text,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      systemOverlayStyle: appSystemUiStyleFor(dark: dark),
    ),
    // 保留默认控件的方向键反馈，电视使用更柔和的底色。
    focusColor: DeviceProfile.usesFocusUi
        ? kBrandRed.withAlpha(DeviceProfile.isTv ? 28 : 70)
        : null,
    cardTheme: CardThemeData(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: dark ? c.stroke : Colors.grey.withAlpha(20)),
      ),
      color: c.surface,
    ),
    dialogTheme: DialogThemeData(
        backgroundColor: c.surface, surfaceTintColor: Colors.transparent),
    bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: c.surface, surfaceTintColor: Colors.transparent),
    inputDecorationTheme: InputDecorationTheme(fillColor: c.raised),
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: kBrandRed,
      selectionHandleColor: kBrandRed,
      selectionColor: Color(0x44FF2442),
    ),
    textTheme: ThemeData(brightness: brightness).textTheme.apply(
          bodyColor: dark ? c.text : const Color(0xFF1D1D1F),
          displayColor: dark ? c.text : const Color(0xFF1D1D1F),
        ),
  );
}

/// 深色模式设置：跟随系统 / 浅色 / 深色，存在本机
class AppThemeMode {
  AppThemeMode._();

  static const _key = 'app_theme_mode_v1';

  static final ValueNotifier<ThemeMode> mode =
      ValueNotifier<ThemeMode>(ThemeMode.system);

  static String label(ThemeMode m) => switch (m) {
        ThemeMode.system => '跟随系统',
        ThemeMode.light => '浅色',
        ThemeMode.dark => '深色',
      };

  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_key);
      mode.value = ThemeMode.values.where((m) => m.name == saved).firstOrNull ??
          ThemeMode.system;
    } catch (error) {
      debugPrint('读取深色模式设置失败：$error');
    }
  }

  static Future<void> set(ThemeMode value) async {
    mode.value = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, value.name);
  }
}
