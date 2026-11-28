import 'dart:async';

import 'package:flutter/material.dart';
import '../../widgets/emoji/comment_input_bar.dart';
import '../../widgets/empty_state.dart';

import '../../widgets/app_icon.dart';
import 'package:flutter/services.dart';

import '../../models/plaza.dart';
import '../../services/api_client.dart';
import '../../services/app_services_scope.dart';
import '../../services/device_profile.dart';
import '../../services/download_service.dart';
import '../../services/plaza_api.dart';
import '../drama_detail_page.dart';
import '../../widgets/app_notice.dart';
import 'compose_post_page.dart';
import 'moment_item.dart';
import 'notifications_page.dart';
import '../../theme/app_colors.dart';
import 'plaza_widgets.dart';
import 'post_detail_page.dart';

/// 广场：好剧推荐、问题反馈。未登录也能浏览，发帖和互动需要登录。
///
/// 首页用 IndexedStack 会在启动时就建出这个页面，所以不在 initState 里联网，
/// 等第一次切到广场 tab 时由首页调用 [PlazaPageState.onShown] 再加载。
class PlazaPage extends StatefulWidget {
  const PlazaPage({super.key, required this.apiClient, this.downloadService});

  final ApiClient apiClient;
  final DownloadService? downloadService;

  @override
  State<PlazaPage> createState() => PlazaPageState();
}

class PlazaPageState extends State<PlazaPage> {
  AppColors get _colors => AppColors.of(context);

  static const _tabs = <PlazaPostType?>[
    null,
    PlazaPostType.recommend,
    PlazaPostType.feedback,
  ];

  PlazaPostType? _type;
  bool _hot = false;
  bool _activated = false;
  bool _loading = false;
  bool _more = false;
  int _page = 0;

  /// 最新：下一页的游标；最热：用 [_page] 按页码翻
  int _cursor = 0;
  String? _error;
  List<PlazaPost> _posts = const [];
  int _requestId = 0;
  final _scroll = ScrollController();
  PlazaApi? _plaza;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final plaza = AppServicesScope.maybeOf(context)?.plaza;
    if (plaza == _plaza) return;
    _plaza?.revision.removeListener(_onRevision);
    _plaza = plaza;
    plaza?.revision.addListener(_onRevision);
  }

  @override
  void dispose() {
    _plaza?.revision.removeListener(_onRevision);
    _scroll.dispose();
    super.dispose();
  }

  void _onRevision() {
    if (_activated) unawaited(_reload());
  }

  DateTime? _lastShownRefresh;

  /// 每次切到广场都在后台刷新最新数据（列表先保留旧内容，不会白屏）。
  /// [reselected] 为 true 表示已经在广场又点了一次：先滚回顶部。
  /// 3 秒内连续点只刷新一次，避免狂点产生大量请求。
  void onShown({bool reselected = false}) {
    if (reselected && _scroll.hasClients && _scroll.offset > 0) {
      unawaited(_scroll.animateTo(0,
          duration: const Duration(milliseconds: 300), curve: Curves.easeOut));
    }
    final now = DateTime.now();
    final last = _lastShownRefresh;
    if (_activated &&
        last != null &&
        now.difference(last) < const Duration(seconds: 3)) {
      return;
    }
    _activated = true;
    _lastShownRefresh = now;
    unawaited(_reload());
  }

  void _onScroll() {
    if (_scroll.position.extentAfter < 600 && _more && !_loading) {
      unawaited(_load(_page + 1));
    }
  }

  /// 追加下一页时按 id 去重（最热按页码翻，排序变化时可能有重复）
  List<PlazaPost> _merge(List<PlazaPost> old, List<PlazaPost> next) {
    final seen = {for (final p in old) p.id};
    return [...old, ...next.where((p) => seen.add(p.id))];
  }

  Future<void> _reload() {
    unawaited(_plaza?.refreshUnread());
    return _load(1);
  }

  Future<void> _openNotifications() async {
    if (!await ensurePlazaLogin(context) || !mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => NotificationsPage(
          apiClient: widget.apiClient, downloadService: widget.downloadService),
    ));
    if (mounted) unawaited(_reload());
  }

  /// 有未读消息时，筛选栏下面显示一条「N 条新消息」
  Widget _unreadBar() {
    final plaza = _plaza;
    if (plaza == null) return const SizedBox.shrink();
    return ValueListenableBuilder<int>(
      valueListenable: plaza.unread,
      builder: (_, count, __) => count <= 0
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
              child: Material(
                color: _colors.accentSoft,
                borderRadius: BorderRadius.circular(8),
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: _openNotifications,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    child: Row(children: [
                      const AppIcon('o_bell', size: 18, color: plazaAccent),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text('$count 条新消息',
                            style: const TextStyle(
                                color: plazaAccent, fontSize: 14)),
                      ),
                      const AppIcon('chevron_right',
                          size: 13, color: plazaAccent),
                    ]),
                  ),
                ),
              ),
            ),
    );
  }

  Future<void> _load(int page) async {
    final plaza = _plaza;
    if (plaza == null) return;
    final id = ++_requestId;
    setState(() {
      _loading = true;
      if (page == 1) _error = null;
    });
    try {
      final result = await plaza.list(
          type: _type, hot: _hot, page: page, cursor: page == 1 ? 0 : _cursor);
      if (!mounted || id != _requestId) return;
      setState(() {
        _posts = page == 1 ? result.items : _merge(_posts, result.items);
        _page = page;
        _cursor = result.nextCursor;
        _more = result.more;
      });
    } catch (e) {
      if (mounted && id == _requestId) {
        setState(() => _error = plazaErrorText(e));
      }
    } finally {
      if (mounted && id == _requestId) setState(() => _loading = false);
    }
  }

  void _select({PlazaPostType? type, bool? hot}) {
    setState(() {
      _type = type;
      _hot = hot ?? _hot;
      _posts = const [];
      _more = false;
    });
    unawaited(_reload());
  }

  Future<void> _openPost(PlazaPost post) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => PostDetailPage(
          postId: post.id,
          initial: post,
          apiClient: widget.apiClient,
          downloadService: widget.downloadService),
    ));
    if (mounted) unawaited(_reload());
  }

  void _openDrama(PlazaPost post) {
    final drama = post.drama;
    if (drama == null) return;
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => DramaDetailPage(
          drama: plazaDramaToDrama(drama),
          apiClient: widget.apiClient,
          downloadService: widget.downloadService),
    ));
  }

  Future<void> _compose() async {
    if (!await ensurePlazaLogin(context) || !mounted) return;
    final post = await Navigator.of(context).push<PlazaPost>(MaterialPageRoute(
      // 推荐好剧从剧的详情页或播放页发，这里只发反馈
      builder: (_) => const ComposePostPage(type: PlazaPostType.feedback),
    ));
    if (post != null && mounted) await _openPost(post);
  }

  void _replace(PlazaPost post) {
    setState(() {
      _posts = [for (final p in _posts) p.id == post.id ? post : p];
    });
  }

  /// 列表里直接点赞（朋友圈的「··」→「赞」）
  Future<void> _toggleLike(PlazaPost post) async {
    if (!await ensurePlazaLogin(context) || !mounted) return;
    try {
      _replace(await _plaza!.like(post.id, !post.liked));
    } catch (e) {
      if (mounted) {
        showAppNotice(context,
            message: plazaErrorText(e), kind: AppNoticeKind.error);
      }
    }
  }

  /// 列表里直接评论 / 回复，输入框从底部弹出
  Future<void> _comment(PlazaPost post, PlazaComment? replyTo) async {
    if (!await ensurePlazaLogin(context) || !mounted) return;
    final controller = TextEditingController();
    final text = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => Padding(
        padding: EdgeInsets.only(
            bottom: MediaQuery.of(sheetContext).viewInsets.bottom),
        child: CommentInputBar(
          controller: controller,
          autofocus: true,
          hint: replyTo == null ? '评论' : '回复 ${replyTo.author.name}',
          onSend: () => Navigator.of(sheetContext).pop(controller.text),
        ),
      ),
    );
    controller.dispose();
    final content = text?.trim() ?? '';
    if (content.isEmpty || !mounted) return;
    try {
      final pending = await _plaza!
          .comment(post.id, content, replyToUserId: replyTo?.author.id ?? 0);
      if (pending && mounted) {
        showAppNotice(context, message: '评论已发出，审核通过后其他人才能看到');
      }
      final updated = await _plaza!.detail(post.id);
      if (mounted) _replace(updated);
    } catch (e) {
      if (mounted) {
        showAppNotice(context,
            message: plazaErrorText(e), kind: AppNoticeKind.error);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tv = DeviceProfile.isTv;
    final scope = AppServicesScope.maybeOf(context);
    final canPost = !tv && scope != null;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: appSystemUiStyle(context),
      child: Scaffold(
        backgroundColor: _colors.page,
        body: scope == null
            ? const Center(child: Text('广场暂不可用'))
            : SafeArea(
                top: false,
                bottom: false,
                child: Column(children: [
                  // 顶栏和筛选是一整块浅色，深色模式下浮在更暗的页面底上
                  ColoredBox(
                    color: _colors.surface,
                    child: Column(children: [
                      SizedBox(height: MediaQuery.paddingOf(context).top),
                      _topBar(canPost),
                      _filterBar(),
                    ]),
                  ),
                  Divider(height: 0.5, thickness: 0.5, color: _colors.stroke),
                  Expanded(
                    child: RefreshIndicator(
                      onRefresh: _reload,
                      color: plazaAccent,
                      child: CustomScrollView(
                        controller: _scroll,
                        physics: const AlwaysScrollableScrollPhysics(),
                        slivers: [
                          SliverToBoxAdapter(child: _unreadBar()),
                          ..._listSlivers(),
                        ],
                      ),
                    ),
                  ),
                ]),
              ),
      ),
    );
  }

  /// 顶部：左边大标题「广场」，右边消息和发帖
  Widget _topBar(bool canPost) {
    final plaza = _plaza;
    return SizedBox(
      height: 56,
      child: Row(children: [
        const SizedBox(width: 20),
        Expanded(
          child: Text('广场',
              style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: _colors.text)),
        ),
        IconButton(
          tooltip: '消息',
          onPressed: _openNotifications,
          icon: Stack(clipBehavior: Clip.none, children: [
            AppIcon('o_bell', size: 24, color: _colors.icon),
            if (plaza != null)
              Positioned(
                right: -1,
                top: -1,
                child: ValueListenableBuilder<int>(
                  valueListenable: plaza.unread,
                  builder: (_, count, __) => count <= 0
                      ? const SizedBox.shrink()
                      : Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                              color: plazaAccent, shape: BoxShape.circle),
                        ),
                ),
              ),
          ]),
        ),
        if (canPost)
          IconButton(
            tooltip: '发帖',
            onPressed: _compose,
            icon: AppIcon('o_edit', size: 24, color: _colors.icon),
          ),
        const SizedBox(width: 8),
      ]),
    );
  }

  /// 筛选：全部 / 推荐 / 反馈，右边切换最新 / 最热
  Widget _filterBar() {
    return SizedBox(
      height: 44,
      child: Row(children: [
        const SizedBox(width: 10),
        for (final type in _tabs)
          _FilterTab(
            label: type?.label ?? '全部',
            selected: _type == type,
            onTap: () => _select(type: type),
          ),
        const Spacer(),
        _SortSwitch(
            hot: _hot, onChanged: (hot) => _select(type: _type, hot: hot)),
        const SizedBox(width: 16),
      ]),
    );
  }

  List<Widget> _listSlivers() {
    if (_posts.isEmpty) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Padding(
            padding: const EdgeInsets.only(top: 40),
            child: Column(children: [
              if (_loading || !_activated)
                const Padding(
                  padding: EdgeInsets.only(top: 40),
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                EmptyState(
                  caption: _error ?? '这里还没有内容，来发第一帖吧',
                  actionLabel: _error != null ? '重试' : null,
                  onAction: _error != null ? _reload : null,
                ),
            ]),
          ),
        ),
      ];
    }
    return [
      SliverList.separated(
        itemCount: _posts.length,
        separatorBuilder: (_, __) => ColoredBox(
            color: _colors.surface,
            child: Divider(
                height: 0.5,
                thickness: 0.5,
                indent: 68,
                color: _colors.stroke)),
        itemBuilder: (_, index) {
          final post = _posts[index];
          return MomentItem(
            key: ValueKey(post.id),
            post: post,
            onOpen: () => _openPost(post),
            onOpenDrama: () => _openDrama(post),
            onToggleLike: () => _toggleLike(post),
            onComment: (replyTo) => _comment(post, replyTo),
          );
        },
      ),
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
          child: Center(
            child: _loading
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : Text(_more ? '' : '没有更多了',
                    style: TextStyle(fontSize: 12, color: _colors.muted)),
          ),
        ),
      ),
    ];
  }
}

/// 筛选栏的一项：选中时黑色加粗，下面一条短红线
class _FilterTab extends StatelessWidget {
  const _FilterTab(
      {required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text(label,
              style: TextStyle(
                  fontSize: 15,
                  color: selected ? colors.text : colors.secondary,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400)),
          const SizedBox(height: 5),
          Container(
            width: 16,
            height: 3,
            decoration: BoxDecoration(
              color: selected ? plazaAccent : Colors.transparent,
              borderRadius: BorderRadius.circular(1.5),
            ),
          ),
        ]),
      ),
    );
  }
}

/// 「最新 | 最热」小开关
class _SortSwitch extends StatelessWidget {
  const _SortSwitch({required this.hot, required this.onChanged});

  final bool hot;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    Widget item(String label, bool on, bool value) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: on ? null : () => onChanged(value),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: on ? colors.surface : Colors.transparent,
              borderRadius: BorderRadius.circular(5),
            ),
            child: Text(label,
                style: TextStyle(
                    fontSize: 12.5,
                    color: on ? colors.text : colors.secondary,
                    fontWeight: on ? FontWeight.w600 : FontWeight.w400)),
          ),
        );
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: colors.raised,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        item('最新', !hot, false),
        item('最热', hot, true),
      ]),
    );
  }
}
