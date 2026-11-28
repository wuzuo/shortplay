import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';
import '../../widgets/empty_state.dart';

import '../../models/plaza.dart';
import '../../services/api_client.dart';
import '../../services/app_services_scope.dart';
import '../../services/download_service.dart';
import 'moment_item.dart';
import 'plaza_widgets.dart';
import 'post_detail_page.dart';

/// 我发的帖子，包括审核中和已隐藏的
class MyPostsPage extends StatefulWidget {
  const MyPostsPage({super.key, required this.apiClient, this.downloadService});

  final ApiClient apiClient;
  final DownloadService? downloadService;

  @override
  State<MyPostsPage> createState() => _MyPostsPageState();
}

class _MyPostsPageState extends State<MyPostsPage> {
  AppColors get _colors => AppColors.of(context);

  List<PlazaPost>? _posts;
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
      final result = await plaza.mine(cursor: page == 1 ? 0 : _cursor);
      if (!mounted) return;
      setState(() {
        _posts = page == 1
            ? result.items
            : [
                ...?_posts,
                // 按 id 去重
                ...result.items.where((x) => !_posts!.any((y) => y.id == x.id)),
              ];
        _page = page;
        _cursor = result.nextCursor;
        _more = result.more;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = plazaErrorText(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final posts = _posts;
    return Scaffold(
      backgroundColor: _colors.page,
      appBar: AppBar(
        backgroundColor: _colors.surface,
        surfaceTintColor: Colors.transparent,
        title: const Text('我的帖子'),
        centerTitle: true,
      ),
      body: posts == null
          ? Center(
              child: _error != null
                  ? Text(_error!, style: TextStyle(color: _colors.secondary))
                  : const CircularProgressIndicator(strokeWidth: 2))
          : posts.isEmpty
              ? const Center(child: EmptyState(caption: '还没有发过帖子'))
              : RefreshIndicator(
                  onRefresh: () => _load(1),
                  child: ListView.separated(
                    itemCount: posts.length + (_more ? 1 : 0),
                    separatorBuilder: (_, __) => ColoredBox(
                        color: _colors.surface,
                        child: Divider(
                            height: 1, thickness: 0.5, color: _colors.stroke)),
                    itemBuilder: (_, index) {
                      if (index == posts.length) {
                        // 滑到底部附近时自动加载下一页
                        if (!_loading && _error == null) {
                          WidgetsBinding.instance
                              .addPostFrameCallback((_) => _load(_page + 1));
                        }
                        return const _LoadingMore();
                      }
                      final post = posts[index];
                      return MomentItem(
                        post: post,
                        onOpen: () async {
                          await Navigator.of(context).push(MaterialPageRoute(
                            builder: (_) => PostDetailPage(
                                postId: post.id,
                                initial: post,
                                apiClient: widget.apiClient,
                                downloadService: widget.downloadService),
                          ));
                          if (mounted) await _load(1);
                        },
                      );
                    },
                  ),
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
