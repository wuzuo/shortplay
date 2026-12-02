import 'dart:async';

import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';
import '../../widgets/emoji/emoji_text.dart';
import '../../widgets/empty_state.dart';

import '../../models/plaza.dart';
import '../../services/api_client.dart';
import '../../services/app_services_scope.dart';
import '../../services/download_service.dart';
import '../../widgets/app_notice.dart';
import 'plaza_widgets.dart';
import 'post_detail_page.dart';

/// 消息：评论、回复、点赞、官方回复、状态变化。打开后全部标为已读。
class NotificationsPage extends StatefulWidget {
  const NotificationsPage(
      {super.key, required this.apiClient, this.downloadService});

  final ApiClient apiClient;
  final DownloadService? downloadService;

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  AppColors get _colors => AppColors.of(context);

  List<PlazaNotification>? _items;
  bool _more = false;
  int _page = 0;
  int _cursor = 0;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load(1));
  }

  Future<void> _load(int page) async {
    final plaza = AppServicesScope.maybeOf(context)?.plaza;
    if (plaza == null || _loading) return;
    setState(() => _loading = true);
    try {
      final result = await plaza.notifications(cursor: page == 1 ? 0 : _cursor);
      if (!mounted) return;
      setState(() {
        _items = page == 1
            ? result.items
            : [
                ...?_items,
                // 按 id 去重
                ...result.items.where((x) => !_items!.any((y) => y.id == x.id)),
              ];
        _page = page;
        _cursor = result.nextCursor;
        _more = result.more;
        _error = null;
      });
      // 看过就算已读（列表里的未读标记保留到下次打开）
      if (page == 1 && result.items.any((n) => !n.read)) {
        unawaited(plaza.markAllRead().catchError((Object _) {}));
      }
    } catch (e) {
      if (mounted) setState(() => _error = plazaErrorText(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _open(PlazaNotification n) {
    if (n.postDeleted) {
      showAppNotice(context, message: '帖子已被删除');
      return;
    }
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => PostDetailPage(
          postId: n.postId,
          // 评论、回复类消息打开后定位到那条评论
          highlightCommentId: n.commentId,
          apiClient: widget.apiClient,
          downloadService: widget.downloadService),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Scaffold(
      backgroundColor: _colors.page,
      appBar: AppBar(
        backgroundColor: _colors.surface,
        surfaceTintColor: Colors.transparent,
        title: const Text('消息'),
        centerTitle: true,
      ),
      body: items == null
          ? Center(
              child: _error != null
                  ? Text(_error!, style: TextStyle(color: _colors.secondary))
                  : const CircularProgressIndicator(strokeWidth: 2))
          : items.isEmpty
              ? const Center(
                  child: EmptyState(
                      caption: '还没有消息', detail: '有人评论、回复或点赞时会在这里提醒你'))
              : RefreshIndicator(
                  onRefresh: () => _load(1),
                  child: ListView.separated(
                    itemCount: items.length + (_more ? 1 : 0),
                    separatorBuilder: (_, __) => Divider(
                        height: 1,
                        thickness: 0.5,
                        indent: 68,
                        color: _colors.stroke),
                    itemBuilder: (_, index) {
                      if (index == items.length) {
                        // 滑到底部附近时自动加载下一页
                        if (!_loading && _error == null) {
                          WidgetsBinding.instance
                              .addPostFrameCallback((_) => _load(_page + 1));
                        }
                        return const _LoadingMore();
                      }
                      return _tile(items[index]);
                    },
                  ),
                ),
    );
  }

  Widget _tile(PlazaNotification n) {
    final showDetail =
        n.kind == 'comment' || n.kind == 'reply' || n.kind == 'official';
    return InkWell(
      onTap: () => _open(n),
      child: Container(
        color: n.read ? null : _colors.accentSoft,
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          PlazaAvatar(author: n.actor, size: 42, square: true),
          const SizedBox(width: 12),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text.rich(
                  TextSpan(children: [
                    TextSpan(
                        text: n.actor.name,
                        style: TextStyle(
                            color:
                                n.actor.official ? plazaAccent : _colors.link,
                            fontWeight: FontWeight.w600)),
                    if (n.actor.official)
                      const WidgetSpan(
                          alignment: PlaceholderAlignment.middle,
                          child: Padding(
                            padding: EdgeInsets.only(left: 3),
                            child: PlazaOfficialBadge(size: 14),
                          )),
                    TextSpan(text: ' ${n.action}'),
                  ]),
                  style: const TextStyle(fontSize: 15)),
              if (showDetail && n.detail.isNotEmpty) ...[
                const SizedBox(height: 4),
                EmojiText(n.detail,
                    maxLines: 3,
                    style: TextStyle(
                        fontSize: 14.5, height: 1.45, color: _colors.text)),
              ],
              const SizedBox(height: 6),
              Text(plazaTimeLabel(n.createdAt),
                  style: TextStyle(fontSize: 12, color: _colors.muted)),
            ]),
          ),
          const SizedBox(width: 10),
          Container(
            width: 56,
            height: 56,
            color: _colors.raised,
            padding: const EdgeInsets.all(5),
            alignment: Alignment.center,
            child: Text(n.postDeleted ? '帖子已删除' : n.postText,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 11, color: _colors.secondary, height: 1.3)),
          ),
        ]),
      ),
    );
  }
}

/// 列表底部的「加载中」
class _LoadingMore extends StatelessWidget {
  const _LoadingMore();

  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.symmetric(vertical: 18),
        child: Center(
          child: SizedBox.square(
              dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)),
        ),
      );
}
