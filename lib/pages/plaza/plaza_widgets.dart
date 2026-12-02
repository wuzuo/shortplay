import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/app_colors.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/default_avatar.dart';

import '../../models/drama.dart';
import '../../models/plaza.dart';
import '../../services/api_client.dart' show ApiException;
import '../../services/app_services_scope.dart';
import '../account/account_login_page.dart';

const Color plazaAccent = Color(0xFFFF2442);

String plazaErrorText(Object error) =>
    error is ApiException ? error.message : '操作失败，请稍后重试';

/// 需要登录的操作前调用：没登录时打开登录页，返回登录后是否已登录。
Future<bool> ensurePlazaLogin(BuildContext context) async {
  final scope = AppServicesScope.maybeOf(context);
  if (scope == null) return false;
  if (scope.account.isLoggedIn) return true;
  await Navigator.of(context).push(MaterialPageRoute(
    builder: (_) => AccountLoginPage(account: scope.account),
  ));
  return scope.account.isLoggedIn;
}

/// 推荐帖的剧卡片转成详情页要用的 Drama
Drama plazaDramaToDrama(PlazaDrama d) => Drama(
      id: d.id,
      name: d.name,
      actors: '',
      cover: d.cover,
      intro: '',
      tags: d.tags,
      status: d.status,
      updateTime: '',
      score: d.score.isEmpty ? null : d.score,
      isTheaterResource: d.theater,
    );

class PlazaAvatar extends StatelessWidget {
  const PlazaAvatar(
      {super.key, required this.author, this.size = 36, this.square = false});

  final PlazaAuthor author;
  final double size;

  /// 朋友圈样式用圆角方形，其余地方用圆形
  final bool square;

  @override
  Widget build(BuildContext context) {
    // 官方账号：红底白勾；普通用户没头像时用灰色人像默认头像（同 im）
    final Widget fallback = author.official
        ? Container(
            width: size,
            height: size,
            color: plazaAccent,
            alignment: Alignment.center,
            child:
                AppIcon('check_circle', size: size * 0.6, color: Colors.white),
          )
        : const DefaultAvatar();
    final image = SizedBox.square(
        dimension: size,
        child: author.avatarUrl.isEmpty
            ? fallback
            : CachedNetworkImage(
                imageUrl: author.avatarUrl,
                fit: BoxFit.cover,
                placeholder: (_, __) => fallback,
                errorWidget: (_, __, ___) => fallback,
              ));
    return square
        ? ClipRRect(borderRadius: BorderRadius.circular(size / 8), child: image)
        : ClipOval(child: image);
  }
}

/// 剧封面小图，加载失败时显示灰底
class PlazaDramaCover extends StatelessWidget {
  const PlazaDramaCover({super.key, required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    final placeholder = ColoredBox(color: AppColors.of(context).placeholder);
    return url.isEmpty
        ? placeholder
        : CachedNetworkImage(
            imageUrl: url,
            fit: BoxFit.cover,
            errorWidget: (_, __, ___) => placeholder,
          );
  }
}

class PlazaTag extends StatelessWidget {
  const PlazaTag(this.text, {super.key, this.color = plazaAccent});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(right: 6),
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: color.withAlpha(24),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(text,
            style: TextStyle(
                fontSize: 11, color: color, fontWeight: FontWeight.w600)),
      );
}

/// 推荐帖里的剧卡片，点击进入详情页
class PlazaDramaCard extends StatelessWidget {
  const PlazaDramaCard({super.key, required this.drama, this.onTap});

  final PlazaDrama drama;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Material(
      color: colors.raised,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: SizedBox(
                width: 48,
                height: 64,
                child: PlazaDramaCover(url: drama.cover),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(drama.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: colors.text)),
                  const SizedBox(height: 4),
                  Text(
                    [
                      if (drama.score.isNotEmpty) '${drama.score}分',
                      ...drama.tags.take(3),
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: colors.secondary),
                  ),
                ],
              ),
            ),
            const AppIcon('play', color: plazaAccent, size: 30),
          ]),
        ),
      ),
    );
  }
}

/// 帖子里的截图：1 张时显示大一点的方图，多张时三列小方格；点开看大图
class PlazaImageGrid extends StatelessWidget {
  const PlazaImageGrid({super.key, required this.images, this.maxWidth = 280});

  final List<String> images;

  /// 整块最宽多少（列表里窄一些，详情页宽一些）
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    if (images.isEmpty) return const SizedBox.shrink();
    const gap = 4.0;
    return LayoutBuilder(builder: (context, constraints) {
      final width = math.min(constraints.maxWidth, maxWidth);
      final single = images.length == 1;
      final side = single ? width * 0.62 : (width - gap * 2) / 3;
      return Wrap(spacing: gap, runSpacing: gap, children: [
        for (var i = 0; i < images.length; i++)
          GestureDetector(
            onTap: () => Navigator.of(context).push(PageRouteBuilder(
              opaque: false,
              barrierColor: Colors.black,
              pageBuilder: (_, __, ___) =>
                  PlazaImageViewer(images: images, initialIndex: i),
              transitionsBuilder: (_, animation, __, child) =>
                  FadeTransition(opacity: animation, child: child),
            )),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: SizedBox.square(
                dimension: side,
                child: CachedNetworkImage(
                  imageUrl: images[i],
                  fit: BoxFit.cover,
                  memCacheWidth: (side * 3).round(),
                  placeholder: (_, __) =>
                      ColoredBox(color: AppColors.of(context).placeholder),
                  errorWidget: (_, __, ___) =>
                      ColoredBox(color: AppColors.of(context).placeholder),
                ),
              ),
            ),
          ),
      ]);
    });
  }
}

/// 全屏看大图：左右滑切换，双指缩放，点一下关闭
class PlazaImageViewer extends StatefulWidget {
  const PlazaImageViewer(
      {super.key, required this.images, this.initialIndex = 0});

  final List<String> images;
  final int initialIndex;

  @override
  State<PlazaImageViewer> createState() => _PlazaImageViewerState();
}

class _PlazaImageViewerState extends State<PlazaImageViewer> {
  late final _controller = PageController(initialPage: widget.initialIndex);
  late int _index = widget.initialIndex;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(children: [
          PageView.builder(
            controller: _controller,
            itemCount: widget.images.length,
            onPageChanged: (i) => setState(() => _index = i),
            itemBuilder: (_, i) => GestureDetector(
              onTap: () => Navigator.of(context).pop(),
              child: InteractiveViewer(
                maxScale: 4,
                child: Center(
                  child: CachedNetworkImage(
                    imageUrl: widget.images[i],
                    fit: BoxFit.contain,
                    placeholder: (_, __) => const Center(
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white54)),
                    errorWidget: (_, __, ___) => const Center(
                        child: Text('图片加载失败',
                            style: TextStyle(color: Colors.white54))),
                  ),
                ),
              ),
            ),
          ),
          if (widget.images.length > 1)
            Positioned(
              left: 0,
              right: 0,
              bottom: MediaQuery.paddingOf(context).bottom + 24,
              child: Center(
                child: Text('${_index + 1} / ${widget.images.length}',
                    style:
                        const TextStyle(color: Colors.white70, fontSize: 14)),
              ),
            ),
        ]),
      ),
    );
  }
}

/// 官方认证标：品牌红的花瓣形徽章 + 白色对勾，跟在官方账号名字后面
class PlazaOfficialBadge extends StatelessWidget {
  const PlazaOfficialBadge({super.key, this.size = 15});

  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
        label: '官方认证',
        child: SizedBox.square(
            dimension: size,
            child: const CustomPaint(painter: _OfficialBadgePainter())),
      );
}

class _OfficialBadgePainter extends CustomPainter {
  const _OfficialBadgePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final center = Offset(s / 2, s / 2);
    // 十二瓣的圆润花边：半径随角度轻微起伏
    final seal = Path();
    const steps = 120;
    for (var i = 0; i <= steps; i++) {
      final t = i / steps * 2 * math.pi;
      final r = s / 2 * (0.92 + 0.08 * math.cos(12 * t));
      final p = center + Offset(math.cos(t) * r, math.sin(t) * r);
      i == 0 ? seal.moveTo(p.dx, p.dy) : seal.lineTo(p.dx, p.dy);
    }
    seal.close();
    canvas.drawPath(
        seal,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFFF5A6E), plazaAccent],
          ).createShader(Offset.zero & Size.square(s)));
    final check = Path()
      ..moveTo(s * 0.29, s * 0.51)
      ..lineTo(s * 0.44, s * 0.66)
      ..lineTo(s * 0.72, s * 0.37);
    canvas.drawPath(
        check,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = s * 0.12
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round);
  }

  @override
  bool shouldRepaint(_OfficialBadgePainter oldDelegate) => false;
}

/// 帖子时间后面的「来自 小米」
String plazaPostMeta(PlazaPost post) => post.device.isEmpty
    ? plazaTimeLabel(post.createdAt)
    : '${plazaTimeLabel(post.createdAt)} · 来自${post.device}';
