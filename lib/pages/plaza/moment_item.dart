import 'package:flutter/material.dart';

import '../../widgets/app_icon.dart';

import '../../models/plaza.dart';
import '../../services/device_profile.dart';
import '../../theme/app_colors.dart';
import '../../widgets/emoji/emoji_text.dart';
import 'plaza_widgets.dart';

/// 广场里的一条帖子：左边头像；右边名字 + 类型、正文、剧卡片、
/// 底部一行「时间 · 赞 · 评论」，最下面是最近几条评论。
class MomentItem extends StatelessWidget {
  const MomentItem({
    super.key,
    required this.post,
    required this.onOpen,
    this.onOpenDrama,
    this.onToggleLike,
    this.onComment,
  });

  final PlazaPost post;

  /// 打开帖子详情（点正文、点「查看全部评论」）
  final VoidCallback onOpen;
  final VoidCallback? onOpenDrama;
  final VoidCallback? onToggleLike;

  /// 评论；回复某条评论时传入那条评论
  final void Function(PlazaComment? replyTo)? onComment;

  @override
  Widget build(BuildContext context) {
    final title = switch (post.type) {
      PlazaPostType.recommend => '',
      PlazaPostType.feedback => post.title,
    };
    final colors = AppColors.of(context);
    return Material(
      color: colors.surface,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            PlazaAvatar(author: post.author, size: 40, square: true),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _header(colors),
                    if (title.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(title,
                          style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w600,
                              height: 1.45,
                              color: colors.text)),
                    ],
                    if (post.content.isNotEmpty) ...[
                      SizedBox(height: title.isEmpty ? 6 : 3),
                      EmojiText(post.content,
                          maxLines: 5,
                          style: TextStyle(
                              fontSize: 15, height: 1.55, color: colors.body)),
                    ],
                    if (post.images.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      PlazaImageGrid(images: post.images),
                    ],
                    if (post.drama != null) ...[
                      const SizedBox(height: 10),
                      _MomentDramaLink(drama: post.drama!, onTap: onOpenDrama),
                    ],
                    if (post.reviewState.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                          post.reviewState == 'pending'
                              ? '审核中，仅自己可见'
                              : '已被隐藏，仅自己可见',
                          style: const TextStyle(
                              fontSize: 12, color: Color(0xFFFF8A00))),
                    ],
                    const SizedBox(height: 6),
                    _footer(colors),
                    if (post.previewComments.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      _comments(colors),
                    ],
                  ]),
            ),
          ]),
        ),
      ),
    );
  }

  /// 名字 + 类型标签（置顶 / 精选 / 状态）
  Widget _header(AppColors colors) {
    return Row(children: [
      Flexible(
        child: Text(post.author.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                fontSize: 15, fontWeight: FontWeight.w600, color: colors.text)),
      ),
      const SizedBox(width: 8),
      if (post.pinned) const _Tag('置顶', color: plazaAccent),
      if (post.featured) const _Tag('精选', color: Color(0xFFFF8A00)),
      _Tag(post.type.label, color: _typeColor(post.type)),
      if (post.statusLabel.isNotEmpty)
        _Tag(post.statusLabel, color: const Color(0xFF07C160)),
    ]);
  }

  static Color _typeColor(PlazaPostType type) => switch (type) {
        PlazaPostType.recommend => plazaAccent,
        PlazaPostType.feedback => const Color(0xFF5B7DB1),
      };

  /// 时间 + 赞 + 评论
  Widget _footer(AppColors colors) {
    final canInteract = post.reviewState.isEmpty;
    final canComment = onComment != null && !DeviceProfile.isTv && canInteract;
    return SizedBox(
      height: 32,
      child: Row(children: [
        Expanded(
          child: Text(plazaTimeLabel(post.createdAt),
              style: TextStyle(fontSize: 12.5, color: colors.secondary)),
        ),
        if (canInteract)
          _ActionButton(
            icon: post.liked ? 'heart' : 'o_heart',
            color: post.liked ? plazaAccent : colors.secondary,
            label: post.likeCount > 0 ? '${post.likeCount}' : '赞',
            semantics: post.liked ? '取消赞' : '赞',
            onTap: onToggleLike,
          ),
        if (canComment)
          _ActionButton(
            icon: 'o_comment',
            color: colors.secondary,
            label: post.commentCount > 0 ? '${post.commentCount}' : '评论',
            semantics: '评论',
            onTap: () => onComment?.call(null),
          ),
      ]),
    );
  }

  /// 浅灰底的最近评论
  Widget _comments(AppColors colors) {
    final more = post.commentCount - post.previewComments.length;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: colors.raised,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final c in post.previewComments) _commentLine(c, colors),
        if (more > 0)
          InkWell(
            onTap: onOpen,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 3, 10, 3),
              child: Text('查看全部 ${post.commentCount} 条评论',
                  style: TextStyle(fontSize: 13.5, color: colors.secondary)),
            ),
          ),
      ]),
    );
  }

  Widget _commentLine(PlazaComment c, AppColors colors) {
    final canReply = onComment != null &&
        !DeviceProfile.isTv &&
        !c.author.official &&
        !c.mine;
    final name = TextStyle(color: colors.text, fontWeight: FontWeight.w600);
    return InkWell(
      onTap: canReply ? () => onComment?.call(c) : onOpen,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 2, 10, 2),
        child: Text.rich(
          TextSpan(children: [
            TextSpan(text: c.author.name, style: name),
            if (c.author.official)
              const TextSpan(
                  text: '（官方）',
                  style: TextStyle(
                      color: plazaAccent, fontWeight: FontWeight.w600)),
            if (c.replyTo != null) ...[
              TextSpan(text: ' 回复 ', style: TextStyle(color: colors.secondary)),
              TextSpan(text: c.replyTo, style: name),
            ],
            const TextSpan(text: '：'),
            ...emojiSpans(c.content, size: 18),
            if (c.pending)
              const TextSpan(
                  text: '（审核中）',
                  style: TextStyle(color: Color(0xFFFF8A00), fontSize: 12)),
          ]),
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 13.5, height: 1.55, color: colors.body),
        ),
      ),
    );
  }
}

/// 名字后面的小标签：浅色底 + 同色字
class _Tag extends StatelessWidget {
  const _Tag(this.text, {required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(right: 5),
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
        decoration: BoxDecoration(
          color: color.withAlpha(22),
          borderRadius: BorderRadius.circular(3),
        ),
        child: Text(text,
            style: TextStyle(fontSize: 11, height: 1.4, color: color)),
      );
}

/// 底部的「赞」「评论」按钮：细线图标 + 数字
class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.color,
    required this.label,
    required this.semantics,
    this.onTap,
  });

  final String icon;
  final Color color;
  final String label;
  final String semantics;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: semantics,
        excludeSemantics: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              AppIcon(icon, size: 18, color: color),
              const SizedBox(width: 4),
              Text(label, style: TextStyle(fontSize: 13, color: color)),
            ]),
          ),
        ),
      );
}

/// 推荐的剧：浅灰圆角卡片，左边小封面、右边剧名和评分
class _MomentDramaLink extends StatelessWidget {
  const _MomentDramaLink({required this.drama, this.onTap});

  final PlazaDrama drama;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Material(
      color: colors.raised,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: SizedBox(
                width: 42,
                height: 56,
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
                            fontSize: 14.5,
                            fontWeight: FontWeight.w500,
                            color: colors.text)),
                    const SizedBox(height: 4),
                    Text(
                      [
                        if (drama.score.isNotEmpty) '${drama.score}分',
                        ...drama.tags.take(2)
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: colors.secondary),
                    ),
                  ]),
            ),
            const SizedBox(width: 8),
            const AppIcon('play_circle', size: 24, color: plazaAccent),
          ]),
        ),
      ),
    );
  }
}
