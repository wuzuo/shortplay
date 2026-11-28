import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// App 内统一风格的图标（实心、圆角，参考 im 项目），资源在 assets/icons/app/。
///
/// 颜色不传时跟随所在位置的 IconTheme（ListTile、IconButton 等会自动设置），
/// 所以大多数地方可以直接替换原来的 Icon。
class AppIcon extends StatelessWidget {
  const AppIcon(this.name,
      {super.key, this.size, this.color, this.semanticLabel, this.shadows});

  /// 文件名（不含 .svg），例如 home、settings、heart_outline
  final String name;
  final double? size;
  final Color? color;
  final String? semanticLabel;

  /// 阴影（SVG 不支持文字阴影，用模糊的同形状图标垫在下面实现）
  final List<Shadow>? shadows;

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final dimension = size ?? theme.size ?? 24;
    Widget picture(Color c) => SvgPicture.asset(
          'assets/icons/app/$name.svg',
          width: dimension,
          height: dimension,
          semanticsLabel: semanticLabel,
          excludeFromSemantics: semanticLabel == null,
          colorFilter: ColorFilter.mode(c, BlendMode.srcIn),
        );
    final main = picture(color ?? theme.color ?? const Color(0xFF222222));
    final list = shadows;
    if (list == null || list.isEmpty) return main;
    return Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          for (final shadow in list)
            Transform.translate(
              offset: shadow.offset,
              child: ImageFiltered(
                imageFilter: ImageFilter.blur(
                    sigmaX: shadow.blurRadius / 2,
                    sigmaY: shadow.blurRadius / 2),
                child: picture(shadow.color),
              ),
            ),
          main,
        ]);
  }
}
