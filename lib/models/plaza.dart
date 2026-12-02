/// 广场的数据结构，对应账号服务 /plaza/* 接口。
enum PlazaPostType {
  feedback('feedback', '反馈'),
  recommend('recommend', '推荐');

  const PlazaPostType(this.value, this.label);

  final String value;
  final String label;

  static PlazaPostType? from(Object? value) {
    for (final type in values) {
      if (type.value == value) return type;
    }
    return null;
  }
}

class PlazaAuthor {
  const PlazaAuthor(
      {required this.id,
      required this.name,
      this.avatarUrl = '',
      this.official = false});

  final int id;
  final String name;
  final String avatarUrl;
  final bool official;

  factory PlazaAuthor.fromJson(Object? raw) {
    final json = raw is Map ? raw : const {};
    return PlazaAuthor(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name']?.toString() ?? '',
      avatarUrl: json['avatarUrl']?.toString() ?? '',
      official: json['official'] == true,
    );
  }
}

/// 推荐帖里的剧卡片快照
class PlazaDrama {
  const PlazaDrama({
    required this.id,
    required this.name,
    this.cover = '',
    this.theater = false,
    this.tags = const [],
    this.score = '',
    this.status = '',
  });

  final int id;
  final String name;
  final String cover;
  final bool theater;
  final List<String> tags;
  final String score;
  final String status;

  factory PlazaDrama.fromJson(Map json) => PlazaDrama(
        id: (json['id'] as num?)?.toInt() ?? 0,
        name: json['name']?.toString() ?? '',
        cover: json['cover']?.toString() ?? '',
        theater: json['theater'] == true,
        tags: (json['tags'] as List? ?? const [])
            .map((e) => e.toString())
            .toList(),
        score: json['score']?.toString() ?? '',
        status: json['status']?.toString() ?? '',
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'cover': cover,
        'theater': theater,
        'tags': tags,
        'score': score,
        'status': status,
      };
}

class PlazaPost {
  const PlazaPost({
    required this.id,
    required this.type,
    required this.title,
    required this.content,
    required this.author,
    required this.createdAt,
    this.drama,
    this.images = const [],
    this.status = '',
    this.pinned = false,
    this.featured = false,
    this.likeCount = 0,
    this.commentCount = 0,
    this.metooCount = 0,
    this.liked = false,
    this.metoo = false,
    this.mine = false,
    this.reviewState = '',
    this.likers = const [],
    this.previewComments = const [],
    this.device = '',
  });

  final int id;
  final PlazaPostType type;
  final String title;
  final String content;
  final PlazaAuthor author;
  final DateTime createdAt;
  final PlazaDrama? drama;

  /// 问题帖的截图地址（最多 4 张）
  final List<String> images;

  /// 反馈：open / processing / resolved；推荐没有状态
  final String status;
  final bool pinned;
  final bool featured;
  final int likeCount;
  final int commentCount;
  final int metooCount;
  final bool liked;
  final bool metoo;
  final bool mine;

  /// 只有作者自己能看到：pending 审核中，hidden 已隐藏
  final String reviewState;

  /// 朋友圈样式：点赞的人（最多 20 个）
  final List<PlazaAuthor> likers;

  /// 朋友圈样式：最近几条评论（最多 2 条）
  final List<PlazaComment> previewComments;

  /// 发帖设备的品牌，如「小米」「iPhone」；旧帖子可能为空
  final String device;

  String get statusLabel => type != PlazaPostType.feedback
      ? ''
      : switch (status) {
          'open' => '待处理',
          'processing' => '处理中',
          'resolved' => '已解决',
          _ => '',
        };

  static PlazaPost? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final type = PlazaPostType.from(raw['type']);
    if (type == null) return null;
    final drama = raw['drama'];
    return PlazaPost(
      id: (raw['id'] as num?)?.toInt() ?? 0,
      type: type,
      title: raw['title']?.toString() ?? '',
      content: raw['content']?.toString() ?? '',
      author: PlazaAuthor.fromJson(raw['author']),
      createdAt: DateTime.fromMillisecondsSinceEpoch(
          ((raw['createdAt'] as num?)?.toInt() ?? 0) * 1000),
      drama: drama is Map ? PlazaDrama.fromJson(drama) : null,
      images: (raw['images'] as List? ?? const [])
          .whereType<String>()
          .where((u) => u.startsWith('http'))
          .take(4)
          .toList(),
      status: raw['status']?.toString() ?? '',
      device: raw['device']?.toString() ?? '',
      pinned: raw['pinned'] == true,
      featured: raw['featured'] == true,
      likeCount: (raw['likeCount'] as num?)?.toInt() ?? 0,
      commentCount: (raw['commentCount'] as num?)?.toInt() ?? 0,
      metooCount: (raw['metooCount'] as num?)?.toInt() ?? 0,
      liked: raw['liked'] == true,
      metoo: raw['metoo'] == true,
      mine: raw['mine'] == true,
      reviewState: raw['reviewState']?.toString() ?? '',
      likers: (raw['likers'] as List? ?? const [])
          .map(PlazaAuthor.fromJson)
          .toList(),
      previewComments: (raw['previewComments'] as List? ?? const [])
          .map(PlazaComment.fromJson)
          .whereType<PlazaComment>()
          .toList(),
    );
  }
}

class PlazaComment {
  const PlazaComment({
    required this.id,
    required this.content,
    required this.author,
    required this.createdAt,
    this.replyTo,
    this.mine = false,
    this.pending = false,
  });

  final int id;
  final String content;
  final PlazaAuthor author;
  final DateTime createdAt;
  final String? replyTo;
  final bool mine;
  final bool pending;

  static PlazaComment? fromJson(Object? raw) {
    if (raw is! Map) return null;
    return PlazaComment(
      id: (raw['id'] as num?)?.toInt() ?? 0,
      content: raw['content']?.toString() ?? '',
      author: PlazaAuthor.fromJson(raw['author']),
      createdAt: DateTime.fromMillisecondsSinceEpoch(
          ((raw['createdAt'] as num?)?.toInt() ?? 0) * 1000),
      replyTo: raw['replyTo']?.toString(),
      mine: raw['mine'] == true,
      pending: raw['reviewState'] == 'pending',
    );
  }
}

/// 消息提醒
class PlazaNotification {
  const PlazaNotification({
    required this.id,
    required this.kind,
    required this.actor,
    required this.postId,
    required this.postText,
    required this.createdAt,
    this.commentId = 0,
    this.postDeleted = false,
    this.detail = '',
    this.read = false,
  });

  final int id;

  /// comment / reply / like / official / status
  final String kind;
  final PlazaAuthor actor;
  final int postId;

  /// 评论、回复、官方回复对应的评论 id（点赞、状态变化为 0）
  final int commentId;

  /// 帖子的标题或摘要
  final String postText;
  final bool postDeleted;

  /// 评论内容，或者新的状态（已解决、已找到…）
  final String detail;
  final bool read;
  final DateTime createdAt;

  /// 「评论了你」「赞了你的帖子」这类说明
  String get action => switch (kind) {
        'comment' => '评论了你',
        'reply' => '回复了你',
        'like' => '赞了你的帖子',
        'official' => '回复了你的帖子',
        'status' => '把你的帖子标记为「$detail」',
        _ => '与你互动',
      };

  static PlazaNotification? fromJson(Object? raw) {
    if (raw is! Map) return null;
    return PlazaNotification(
      id: (raw['id'] as num?)?.toInt() ?? 0,
      kind: raw['kind']?.toString() ?? '',
      actor: PlazaAuthor.fromJson(raw['actor']),
      postId: (raw['postId'] as num?)?.toInt() ?? 0,
      commentId: (raw['commentId'] as num?)?.toInt() ?? 0,
      postText: raw['postText']?.toString() ?? '',
      postDeleted: raw['postDeleted'] == true,
      detail: raw['detail']?.toString() ?? '',
      read: raw['read'] == true,
      createdAt: DateTime.fromMillisecondsSinceEpoch(
          ((raw['createdAt'] as num?)?.toInt() ?? 0) * 1000),
    );
  }
}

/// 一页数据
class PlazaResultPage<T> {
  const PlazaResultPage(
      {required this.items, required this.more, this.nextCursor = 0});

  final List<T> items;
  final bool more;

  /// 下一页的游标（这一页最后一条的 id），取下一页时原样传回
  final int nextCursor;
}

/// 「刚刚」「3 分钟前」「昨天」这类相对时间
String plazaTimeLabel(DateTime time, {DateTime? now}) {
  final current = now ?? DateTime.now();
  final diff = current.difference(time);
  if (diff.inMinutes < 1) return '刚刚';
  if (diff.inHours < 1) return '${diff.inMinutes} 分钟前';
  if (diff.inDays < 1) return '${diff.inHours} 小时前';
  if (diff.inDays < 2) return '昨天';
  if (time.year == current.year) return '${time.month}月${time.day}日';
  return '${time.year}年${time.month}月${time.day}日';
}
