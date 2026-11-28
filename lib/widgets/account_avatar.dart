import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../services/account_service.dart';
import 'default_avatar.dart';

/// 账号头像：有头像图片时显示图片，没有时显示灰色人像默认头像。
class AccountAvatar extends StatelessWidget {
  const AccountAvatar(
      {super.key, required this.user, this.size = 56, this.square = false});

  final AccountUser user;
  final double size;

  /// 圆角方形（设置页，同 im 风格）；默认圆形
  final bool square;

  @override
  Widget build(BuildContext context) {
    // 没有头像时用灰色人像默认头像（同 im）
    const fallback = DefaultAvatar();
    final image = SizedBox.square(
        dimension: size,
        child: user.avatarUrl.isEmpty
            ? fallback
            : CachedNetworkImage(
                imageUrl: user.avatarUrl,
                fit: BoxFit.cover,
                placeholder: (_, __) => fallback,
                errorWidget: (_, __, ___) => fallback,
              ));
    return square
        ? ClipRRect(
            borderRadius: BorderRadius.circular(size / 6.4), child: image)
        : ClipOval(child: image);
  }
}
