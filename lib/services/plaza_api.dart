import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../config/api_config.dart';
import '../models/plaza.dart';
import 'account_service.dart';
import 'api_client.dart' show ApiException;
import 'app_info.dart';
import 'device_profile.dart';

/// 广场接口。浏览不需要登录；发帖、评论、点赞、举报、屏蔽需要登录。
class PlazaApi {
  PlazaApi(this.account);

  final AccountService account;

  /// 发帖、删帖等之后 +1，广场列表据此刷新。
  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  /// 未读消息数：底部「广场」红点和广场里的「N 条新消息」
  final ValueNotifier<int> unread = ValueNotifier<int>(0);

  /// 刷新未读数；没登录时清零。失败不打扰用户。
  /// 手动刷新（回到前台、刷新广场等）会把定时查询的间隔重置为最短。
  Future<void> refreshUnread() => _refreshUnread(fromPoll: false);

  Future<void> _refreshUnread({required bool fromPoll}) async {
    if (!fromPoll && _polling) {
      _pollInterval = pollMin;
      _schedulePoll();
    }
    if (!account.isLoggedIn) {
      unread.value = 0;
      return;
    }
    try {
      final data =
          await account.authorizedPost(ApiConfig.plazaUnread, const {});
      unread.value = (data['count'] as num?)?.toInt() ?? 0;
    } catch (error) {
      debugPrint('刷新未读消息失败: $error');
    }
  }

  // ---------- 前台定时查未读 ----------
  // 服务端没有长连接推送（PHP-FPM 扛不住），改为前台轮询：默认 60 秒查一次，
  // 连续没有变化就把间隔翻倍，最长 5 分钟；有新消息或手动刷新时重置为 60 秒。
  // 退到后台停止，电视上不查。服务端未读数走 Redis 缓存，一次请求只读一次缓存。

  static const pollMin = Duration(seconds: 60);
  static const pollMax = Duration(minutes: 5);

  Timer? _pollTimer;
  Duration _pollInterval = pollMin;
  bool _polling = false;

  /// App 在前台时调用（启动、回到前台）
  void startPolling() {
    if (_polling) return;
    _polling = true;
    _pollInterval = pollMin;
    _schedulePoll();
  }

  /// App 退到后台或关闭时调用
  void stopPolling() {
    _polling = false;
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  void _schedulePoll() {
    _pollTimer?.cancel();
    if (!_polling) return;
    _pollTimer = Timer(_pollInterval, _pollOnce);
  }

  Future<void> _pollOnce() async {
    if (!_polling) return;
    final before = unread.value;
    if (!DeviceProfile.isTv && account.isLoggedIn) {
      await _refreshUnread(fromPoll: true);
    }
    if (!_polling) return;
    final doubled = _pollInterval * 2;
    _pollInterval = unread.value != before
        ? pollMin
        : (doubled > pollMax ? pollMax : doubled);
    _schedulePoll();
  }

  /// 消息列表；[cursor] 传上一页的 nextCursor，第一页传 0
  Future<PlazaResultPage<PlazaNotification>> notifications(
      {int cursor = 0}) async {
    final data = await account
        .authorizedPost(ApiConfig.plazaNotifications, {'cursor': cursor});
    unread.value = (data['unread'] as num?)?.toInt() ?? unread.value;
    return PlazaResultPage(
      items: (data['items'] as List? ?? const [])
          .map(PlazaNotification.fromJson)
          .whereType<PlazaNotification>()
          .toList(),
      more: data['more'] == true,
      nextCursor: (data['nextCursor'] as num?)?.toInt() ?? 0,
    );
  }

  Future<void> markAllRead() async {
    await account.authorizedPost(ApiConfig.plazaNotificationsRead, const {});
    unread.value = 0;
  }

  PlazaResultPage<PlazaPost> _posts(Map<String, dynamic> data) =>
      PlazaResultPage(
        items: (data['items'] as List? ?? const [])
            .map(PlazaPost.fromJson)
            .whereType<PlazaPost>()
            .toList(),
        more: data['more'] == true,
        nextCursor: (data['nextCursor'] as num?)?.toInt() ?? 0,
      );

  PlazaPost _post(Map<String, dynamic> data) {
    final post = PlazaPost.fromJson(data['post']);
    if (post == null) throw StateError('帖子数据异常');
    return post;
  }

  /// 广场列表。最新按游标翻页（[cursor] 传上一页的 nextCursor，第一页传 0），
  /// 中途有人发帖也不会重复；最热的排序一直在变，按页码 [page] 翻页，调用方按 id 去重。
  Future<PlazaResultPage<PlazaPost>> list(
          {PlazaPostType? type,
          bool hot = false,
          int page = 1,
          int cursor = 0}) async =>
      _posts(await account.optionalPost(ApiConfig.plazaList, {
        'type': type?.value ?? '',
        'sort': hot ? 'hot' : 'new',
        if (hot) 'page': page else 'cursor': cursor,
      }));

  Future<PlazaResultPage<PlazaPost>> mine({int cursor = 0}) async => _posts(
      await account.authorizedPost(ApiConfig.plazaMine, {'cursor': cursor}));

  Future<PlazaPost> detail(int id) async =>
      _post(await account.optionalPost(ApiConfig.plazaDetail, {'id': id}));

  Future<PlazaResultPage<PlazaComment>> comments(int id,
      {int cursor = 0}) async {
    final data = await account
        .optionalPost(ApiConfig.plazaComments, {'id': id, 'cursor': cursor});
    return PlazaResultPage(
      items: (data['items'] as List? ?? const [])
          .map(PlazaComment.fromJson)
          .whereType<PlazaComment>()
          .toList(),
      more: data['more'] == true,
      nextCursor: (data['nextCursor'] as num?)?.toInt() ?? 0,
    );
  }

  /// 上传一张截图（已在本机压缩过的 JPEG / PNG），返回图片地址；发帖时带上这些地址
  Future<String> uploadImage(List<int> bytes) async {
    final data = await account.authorizedPost(
        ApiConfig.plazaUploadImage, {'image': base64Encode(bytes)});
    final url = data['url']?.toString() ?? '';
    if (url.isEmpty) throw ApiException('图片上传失败，请重试');
    return url;
  }

  /// 发帖。问题帖自动带上设备信息（只给后台看）。
  Future<PlazaPost> create({
    required PlazaPostType type,
    String title = '',
    required String content,
    PlazaDrama? drama,
    List<String> images = const [],
  }) async {
    final body = <String, dynamic>{
      'type': type.value,
      'title': title.trim(),
      'content': content.trim(),
      if (drama != null) 'drama': drama.toJson(),
      if (images.isNotEmpty) 'images': images,
      if (type == PlazaPostType.feedback) 'device': await deviceInfo(),
    };
    final post = _post(await account.authorizedPost(ApiConfig.plazaPost, body));
    revision.value++;
    return post;
  }

  static Future<Map<String, String>> deviceInfo() async => {
        'platform': defaultTargetPlatform.name,
        'appVersion': await loadAppVersion(),
        'tvMode': DeviceProfile.isTv ? '电视' : '否',
      };

  Future<void> delete(int id) async {
    await account.authorizedPost(ApiConfig.plazaDelete, {'id': id});
    revision.value++;
  }

  /// 发评论，返回是否进入了审核（只有自己可见）
  Future<bool> comment(int postId, String content,
      {int replyToUserId = 0}) async {
    final data = await account.authorizedPost(ApiConfig.plazaComment, {
      'id': postId,
      'content': content.trim(),
      'replyToUserId': replyToUserId,
    });
    return data['pending'] == true;
  }

  Future<void> deleteComment(int id) =>
      account.authorizedPost(ApiConfig.plazaCommentDelete, {'id': id});

  Future<PlazaPost> like(int id, bool on) async => _post(
      await account.authorizedPost(ApiConfig.plazaLike, {'id': id, 'on': on}));

  Future<PlazaPost> metoo(int id, bool on) async => _post(
      await account.authorizedPost(ApiConfig.plazaMetoo, {'id': id, 'on': on}));

  Future<void> report(String targetType, int targetId, String reason) =>
      account.authorizedPost(ApiConfig.plazaReport,
          {'targetType': targetType, 'targetId': targetId, 'reason': reason});

  Future<void> block(int userId, bool on) async {
    await account
        .authorizedPost(ApiConfig.plazaBlock, {'userId': userId, 'on': on});
    revision.value++;
  }
}
