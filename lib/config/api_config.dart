class ApiConfig {
  // Nove API配置
  static const String noveBaseUrl = String.fromEnvironment(
    'SHORTPLAY_API_BASE_URL',
    defaultValue: 'http://api.weeou.com',
  );
  // 账号与云同步服务（独立项目 shortplay-server），必须 HTTPS
  static const String userBaseUrl = String.fromEnvironment(
    'SHORTPLAY_USER_API_BASE_URL',
    defaultValue: 'https://user.weeou.com',
  );

  /// 签名 v2：设备注册，换设备 ID 和设备密钥（在 api 上）
  static const String deviceKey = '/device/key';

  static const String userRegister = '/user/register';
  static const String userLogin = '/user/login';
  static const String userLogout = '/user/logout';
  static const String userMe = '/user/me';
  static const String userPassword = '/user/password';
  static const String userSync = '/user/sync';
  static const String userProfile = '/user/profile';
  static const String userAvatar = '/user/avatar';

  // 广场（同一个账号服务）
  static const String plazaList = '/plaza/list';
  static const String plazaDetail = '/plaza/detail';
  static const String plazaComments = '/plaza/comments';
  static const String plazaPost = '/plaza/post';
  static const String plazaUploadImage = '/plaza/upload-image';
  static const String plazaDelete = '/plaza/delete';
  static const String plazaComment = '/plaza/comment';
  static const String plazaCommentDelete = '/plaza/comment-delete';
  static const String plazaLike = '/plaza/like';
  static const String plazaMetoo = '/plaza/metoo';
  static const String plazaReport = '/plaza/report';
  static const String plazaBlock = '/plaza/block';
  static const String plazaMine = '/plaza/mine';
  static const String plazaNotifications = '/plaza/notifications';
  static const String plazaUnread = '/plaza/unread';
  static const String plazaNotificationsRead = '/plaza/notifications-read';

  static const String noveSearch = '/nove/search';
  static const String noveSearchSuggest = '/nove/search/suggest';
  static const String noveSearchSeason = '/nove/search/season';
  static const String noveHome = '/nove/home';
  static const String noveRank = '/nove/rank';
  static const String noveDirectory = '/nove/directory';
  static const String noveSeasons = '/nove/seasons';
  static const String noveDanmaku = '/nove/danmaku';
  static const String notice = '/notice';
  static const String noveShare = '/nove/share';
  static const String appUpdate = '/update/check';

  // 服务端下发请求规则，客户端执行上游请求并回传响应。
  static const String algorithmVideo = '/algorithm/video';
  static const String algorithmPlaybackPolicy = '/algorithm/playbackpolicy';
  static const Duration videoResolutionTimeout = Duration(seconds: 30);
  static const String algorithmSpade = '/algorithm/spade';

  static const String twixiveAccess = '/twixive/access';
  static const String twixiveHome = '/twixive';
  static const String twixiveNew = '/twixive/new';
  static const String twixiveRanking = '/twixive/ranking';
  static const String twixiveTrendVideos = '/twixive/trendvideos';
  static const String twixiveTrendUsers = '/twixive/trendusers';
  static const String twixiveUserVideos = '/twixive/uservideos';

  // 超时配置
  static const Duration connectTimeout = Duration(seconds: 30);
  static const Duration receiveTimeout = Duration(seconds: 30);
  static const Duration sendTimeout = Duration(seconds: 30);

  // 搜索配置
  static const int searchPageSize = 20;
  static const int maxHistoryItems = 50;
}
