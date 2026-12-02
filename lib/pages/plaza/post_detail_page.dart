import 'dart:async';

import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';
import '../../widgets/empty_state.dart';

import '../../widgets/app_icon.dart';

import '../../models/plaza.dart';
import '../../services/api_client.dart';
import '../../services/app_services_scope.dart';
import '../../services/device_profile.dart';
import '../../services/download_service.dart';
import '../../services/plaza_api.dart';
import '../../widgets/app_dialog.dart';
import '../../widgets/emoji/comment_input_bar.dart';
import '../../widgets/emoji/emoji_text.dart';
import '../../widgets/app_notice.dart';
import '../drama_detail_page.dart';
import 'plaza_widgets.dart';

/// 帖子详情：正文、剧卡片、点赞 / 我也遇到了、评论、举报、屏蔽、删除。
class PostDetailPage extends StatefulWidget {
  const PostDetailPage({
    super.key,
    required this.postId,
    required this.apiClient,
    this.initial,
    this.downloadService,
    this.highlightCommentId = 0,
  });

  final int postId;

  /// 从消息进来时要定位并高亮的评论；0 表示不定位
  final int highlightCommentId;
  final PlazaPost? initial;
  final ApiClient apiClient;
  final DownloadService? downloadService;

  @override
  State<PostDetailPage> createState() => _PostDetailPageState();
}

class _PostDetailPageState extends State<PostDetailPage> {
  AppColors get _colors => AppColors.of(context);

  PlazaPost? _post;
  String? _error;
  List<PlazaComment> _comments = const [];
  bool _moreComments = false;
  int _commentPage = 0;
  int _commentCursor = 0;
  bool _loadingComments = false;
  bool _busy = false;
  final _input = TextEditingController();
  final _inputFocus = FocusNode();
  PlazaComment? _replyTo;

  /// 正在高亮的评论（定位完成后约 2 秒取消高亮）
  int? _highlightId;
  bool _revealed = false;

  /// 定位期间临时让列表把所有评论都排好版，这样才能滚到还没出现的评论
  bool _layoutAll = false;
  final _highlightKey = GlobalKey();
  Future<void>? _commentsInFlight;
  Timer? _highlightTimer;

  @override
  void initState() {
    super.initState();
    _post = widget.initial;
    if (widget.highlightCommentId > 0) _highlightId = widget.highlightCommentId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_refresh());
    });
  }

  @override
  void dispose() {
    _highlightTimer?.cancel();
    _input.dispose();
    _inputFocus.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    final plaza = AppServicesScope.maybeOf(context)?.plaza;
    if (plaza == null) return;
    try {
      final post = await plaza.detail(widget.postId);
      if (mounted) setState(() => _post = post);
    } catch (e) {
      if (mounted) setState(() => _error = plazaErrorText(e));
      return;
    }
    await _loadComments(1);
    await _revealHighlight();
  }

  /// 同一时间只加载一页；正在加载时返回进行中的那次
  Future<void> _loadComments(int page) => _commentsInFlight ??=
      _fetchComments(page).whenComplete(() => _commentsInFlight = null);

  /// 滚到消息对应的评论并高亮；评论可能不在第一页，往后翻页找（最多 10 页）
  Future<void> _revealHighlight() async {
    final id = _highlightId;
    if (id == null || _revealed) return;
    _revealed = true;
    bool found() => _comments.any((c) => c.id == id);
    for (var i = 0; i < 10 && !found() && _moreComments; i++) {
      await _loadComments(_commentPage + 1);
      if (!mounted) return;
    }
    if (!found()) {
      setState(() => _highlightId = null);
      showAppNotice(context, message: '这条评论已被删除或暂时不可见');
      return;
    }
    setState(() => _layoutAll = true);
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    final target = _highlightKey.currentContext;
    if (target != null && target.mounted) {
      await Scrollable.ensureVisible(target,
          alignment: 0.3,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOutCubic);
    }
    if (!mounted) return;
    setState(() => _layoutAll = false);
    _highlightTimer = Timer(const Duration(milliseconds: 2200), () {
      if (mounted) setState(() => _highlightId = null);
    });
  }

  Future<void> _fetchComments(int page) async {
    final plaza = AppServicesScope.maybeOf(context)?.plaza;
    if (plaza == null) return;
    setState(() => _loadingComments = true);
    try {
      final result = await plaza.comments(widget.postId,
          cursor: page == 1 ? 0 : _commentCursor);
      if (!mounted) return;
      setState(() {
        _comments = page == 1
            ? result.items
            : [
                ..._comments,
                // 按 id 去重
                ...result.items
                    .where((x) => !_comments.any((y) => y.id == x.id)),
              ];
        _commentPage = page;
        _commentCursor = result.nextCursor;
        _moreComments = result.more;
      });
    } catch (e) {
      // 加载下一页失败时先停掉自动加载，下拉刷新后再继续，避免一直重试、一直弹提示
      if (mounted && page > 1) setState(() => _moreComments = false);
      if (mounted) {
        showAppNotice(context,
            message: plazaErrorText(e), kind: AppNoticeKind.error);
      }
    } finally {
      if (mounted) setState(() => _loadingComments = false);
    }
  }

  Future<void> _run(Future<void> Function() action,
      {bool needLogin = true}) async {
    if (_busy) return;
    if (needLogin && !await ensurePlazaLogin(context)) return;
    if (!mounted) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      if (mounted) {
        showAppNotice(context,
            message: plazaErrorText(e), kind: AppNoticeKind.error);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  PlazaApi get _plaza => AppServicesScope.maybeOf(context)!.plaza;

  void _toggleLike() => _run(() async {
        final post = _post!;
        final updated = await _plaza.like(post.id, !post.liked);
        if (mounted) setState(() => _post = updated);
      });

  void _toggleMetoo() => _run(() async {
        final post = _post!;
        final updated = await _plaza.metoo(post.id, !post.metoo);
        if (mounted) setState(() => _post = updated);
      });

  void _sendComment() => _run(() async {
        final text = _input.text.trim();
        if (text.isEmpty) return;
        final pending = await _plaza.comment(widget.postId, text,
            replyToUserId: _replyTo?.author.id ?? 0);
        if (!mounted) return;
        _input.clear();
        _inputFocus.unfocus();
        setState(() => _replyTo = null);
        showAppNotice(context,
            message: pending ? '评论已发出，审核通过后其他人才能看到' : '评论成功',
            kind: AppNoticeKind.success);
        await _refresh();
      });

  Future<String?> _askReason() => showAppActionSheet<String>(
        context,
        title: '选择举报原因',
        actions: [
          for (final reason in ['广告引流', '色情低俗', '辱骂攻击', '违法违规', '其他'])
            AppSheetAction(reason, reason),
        ],
      );

  Future<void> _report(String targetType, int targetId) async {
    if (!await ensurePlazaLogin(context) || !mounted) return;
    final reason = await _askReason();
    if (reason == null || !mounted) return;
    await _run(() async {
      await _plaza.report(targetType, targetId, reason);
      if (mounted) {
        showAppNotice(context,
            message: '已收到举报，我们会尽快处理', kind: AppNoticeKind.success);
      }
    });
  }

  Future<void> _block(PlazaAuthor author) async {
    if (!await ensurePlazaLogin(context) || !mounted) return;
    final ok = await showAppConfirm(
      context,
      title: '屏蔽「${author.name}」',
      message: '屏蔽后你将看不到对方的帖子和评论。',
      confirmLabel: '屏蔽',
      destructive: true,
    );
    if (!ok || !mounted) return;
    await _run(() async {
      await _plaza.block(author.id, true);
      if (!mounted) return;
      showAppNotice(context, message: '已屏蔽');
      if (_post?.author.id == author.id) {
        Navigator.of(context).pop();
      } else {
        await _loadComments(1);
      }
    });
  }

  Future<void> _deletePost() async {
    final ok = await showAppConfirm(
      context,
      title: '删除这个帖子？',
      message: '删除后不能恢复。',
      confirmLabel: '删除',
      destructive: true,
    );
    if (!ok || !mounted) return;
    await _run(() async {
      await _plaza.delete(widget.postId);
      if (mounted) Navigator.of(context).pop();
    });
  }

  Future<void> _postMenu() async {
    final post = _post;
    if (post == null) return;
    final action = await showAppActionSheet<String>(
      context,
      actions: [
        if (post.mine)
          const AppSheetAction('删除帖子', 'delete', destructive: true),
        if (!post.mine) ...[
          const AppSheetAction('举报帖子', 'report'),
          if (post.author.id > 0)
            AppSheetAction('屏蔽「${post.author.name}」', 'block',
                destructive: true),
        ],
      ],
    );
    if (!mounted) return;
    switch (action) {
      case 'delete':
        await _deletePost();
      case 'report':
        await _report('post', post.id);
      case 'block':
        await _block(post.author);
    }
  }

  Future<void> _commentMenu(PlazaComment comment) async {
    final action = await showAppActionSheet<String>(
      context,
      title: '${comment.author.name}：${comment.content}',
      actions: [
        if (!DeviceProfile.isTv && !comment.author.official)
          const AppSheetAction('回复', 'reply'),
        if (comment.mine)
          const AppSheetAction('删除评论', 'delete', destructive: true),
        if (!comment.mine && !comment.author.official) ...[
          const AppSheetAction('举报评论', 'report'),
          if (comment.author.id > 0)
            AppSheetAction('屏蔽「${comment.author.name}」', 'block',
                destructive: true),
        ],
      ],
    );
    if (!mounted) return;
    switch (action) {
      case 'reply':
        setState(() => _replyTo = comment);
        _inputFocus.requestFocus();
      case 'delete':
        await _run(() async {
          await _plaza.deleteComment(comment.id);
          await _refresh();
        });
      case 'report':
        await _report('comment', comment.id);
      case 'block':
        await _block(comment.author);
    }
  }

  void _openDrama() {
    final drama = _post?.drama;
    if (drama == null) return;
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => DramaDetailPage(
          drama: plazaDramaToDrama(drama),
          apiClient: widget.apiClient,
          downloadService: widget.downloadService),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final post = _post;
    return Scaffold(
      backgroundColor: _colors.page,
      appBar: AppBar(
        backgroundColor: _colors.surface,
        surfaceTintColor: Colors.transparent,
        title: Text(post == null ? '帖子' : post.type.label),
        centerTitle: true,
        actions: [
          if (post != null)
            IconButton(
                tooltip: '更多',
                onPressed: _postMenu,
                icon: const AppIcon('more')),
        ],
      ),
      body: post == null
          ? Center(
              child: _error != null
                  ? Text(_error!, style: TextStyle(color: _colors.secondary))
                  : const CircularProgressIndicator(strokeWidth: 2))
          : Column(children: [
              Expanded(
                child: RefreshIndicator(
                  onRefresh: _refresh,
                  child: ListView(
                    padding: const EdgeInsets.only(bottom: 16),
                    // 定位评论时把屏幕外的评论也排好版，平时用默认值
                    cacheExtent: _layoutAll ? 100000 : null,
                    children: [
                      _header(post),
                      Divider(height: 1, thickness: 8, color: _colors.canvas),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                        child: Text('评论 ${post.commentCount}',
                            style: const TextStyle(
                                fontSize: 15, fontWeight: FontWeight.w600)),
                      ),
                      if (_comments.isEmpty && !_loadingComments)
                        const Center(
                            child: EmptyState(
                                caption: '还没有评论，来说两句吧', compact: true)),
                      for (final c in _comments) _commentTile(c),
                      // 滑到评论底部附近时自动加载下一页（列表是懒加载的，出现时才会 build）
                      if (_moreComments)
                        _LoadMoreTrigger(
                          onVisible: () => _loadComments(_commentPage + 1),
                        ),
                    ],
                  ),
                ),
              ),
              if (!DeviceProfile.isTv && post.reviewState.isEmpty) _inputBar(),
            ]),
    );
  }

  Widget _header(PlazaPost post) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          PlazaAvatar(author: post.author, size: 40),
          const SizedBox(width: 10),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(
                  child: Text(post.author.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w600)),
                ),
                if (post.author.official) ...[
                  const SizedBox(width: 4),
                  const PlazaOfficialBadge(size: 16),
                ],
              ]),
              Text(plazaPostMeta(post),
                  style: TextStyle(fontSize: 12, color: _colors.muted)),
            ]),
          ),
        ]),
        const SizedBox(height: 12),
        Wrap(runSpacing: 4, children: [
          if (post.pinned) const PlazaTag('置顶'),
          if (post.featured) const PlazaTag('精选', color: Color(0xFFFF8A00)),
          if (post.statusLabel.isNotEmpty)
            PlazaTag(post.statusLabel,
                color: post.status == 'resolved'
                    ? const Color(0xFF16A34A)
                    : _colors.secondary),
          if (post.reviewState == 'pending')
            const PlazaTag('审核中，仅自己可见', color: Color(0xFFFF8A00)),
          if (post.reviewState == 'hidden')
            PlazaTag('已被隐藏', color: _colors.secondary),
        ]),
        if (post.content.isNotEmpty) ...[
          const SizedBox(height: 8),
          hasEmoji(post.content)
              ? EmojiText(post.content,
                  style: TextStyle(
                      fontSize: 15, height: 1.65, color: _colors.body))
              : SelectableText(post.content,
                  style: TextStyle(
                      fontSize: 15, height: 1.65, color: _colors.body)),
        ],
        if (post.images.isNotEmpty) ...[
          const SizedBox(height: 12),
          PlazaImageGrid(images: post.images, maxWidth: 360),
        ],
        if (post.drama != null) ...[
          const SizedBox(height: 12),
          PlazaDramaCard(drama: post.drama!, onTap: _openDrama),
        ],
        const SizedBox(height: 14),
        Row(children: [
          _actionButton(
            icon: post.liked ? 'heart' : 'heart_outline',
            color: post.liked ? plazaAccent : _colors.secondary,
            label: post.likeCount > 0 ? '${post.likeCount}' : '点赞',
            onTap: post.reviewState.isEmpty ? _toggleLike : null,
          ),
          if (post.type == PlazaPostType.feedback) ...[
            const SizedBox(width: 12),
            _actionButton(
              icon: post.metoo ? 'check_circle' : 'person',
              color: post.metoo ? plazaAccent : _colors.secondary,
              label: '我也遇到了${post.metooCount > 0 ? ' ${post.metooCount}' : ''}',
              onTap: post.reviewState.isEmpty ? _toggleMetoo : null,
            ),
          ],
        ]),
      ]),
    );
  }

  Widget _actionButton({
    required String icon,
    required Color color,
    required String label,
    VoidCallback? onTap,
  }) =>
      OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          foregroundColor: color,
          side: BorderSide(color: _colors.stroke),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        ),
        onPressed: _busy ? null : onTap,
        icon: AppIcon(icon, size: 18, color: color),
        label: Text(label),
      );

  Widget _commentTile(PlazaComment c) {
    final target = c.id == widget.highlightCommentId;
    return AnimatedContainer(
      key: target ? _highlightKey : null,
      duration: const Duration(milliseconds: 600),
      color: c.id == _highlightId ? _colors.accentSoft : Colors.transparent,
      child: InkWell(
        onTap: () => _commentMenu(c),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            PlazaAvatar(author: c.author, size: 32),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Flexible(
                        child: Text(c.author.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: c.author.official
                                    ? plazaAccent
                                    : _colors.secondary)),
                      ),
                      if (c.author.official) ...[
                        const SizedBox(width: 4),
                        const PlazaOfficialBadge(size: 14),
                      ],
                      if (c.pending)
                        const PlazaTag('审核中', color: Color(0xFFFF8A00)),
                    ]),
                    const SizedBox(height: 4),
                    Text.rich(
                        TextSpan(children: [
                          if (c.replyTo != null)
                            TextSpan(
                                text: '回复 ${c.replyTo}：',
                                style: TextStyle(color: _colors.secondary)),
                          ...emojiSpans(c.content, size: 20),
                        ]),
                        style: TextStyle(
                            fontSize: 14, height: 1.5, color: _colors.text)),
                    const SizedBox(height: 4),
                    Text(plazaTimeLabel(c.createdAt),
                        style: TextStyle(fontSize: 11, color: _colors.muted)),
                  ]),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _inputBar() {
    return CommentInputBar(
      controller: _input,
      focusNode: _inputFocus,
      busy: _busy,
      onSend: _sendComment,
      hint: _replyTo == null ? '说点什么…' : '回复 ${_replyTo!.author.name}',
      trailing: _replyTo == null
          ? null
          : IconButton(
              tooltip: '取消回复',
              icon: const AppIcon('close', size: 18),
              onPressed: () => setState(() => _replyTo = null)),
    );
  }
}

/// 列表底部的「加载中」：第一次显示出来时触发 [onVisible]
class _LoadMoreTrigger extends StatelessWidget {
  const _LoadMoreTrigger({required this.onVisible});

  final VoidCallback onVisible;

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => onVisible());
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 18),
      child: Center(
        child: SizedBox.square(
            dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)),
      ),
    );
  }
}
