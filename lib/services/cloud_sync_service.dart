import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/api_config.dart';
import 'account_service.dart';
import 'cloud_sync_journal.dart';
import 'favorite_drama_store.dart';
import 'playback_history_store.dart';

/// 云同步：登录后把本机的播放记录和收藏同步到账号，多设备共用。
///
/// - 本机记录归属于某个账号后（[CloudSyncJournal.ownerKey]），每次改动记一笔，
///   同步时一次上传；云端下发的变更直接写回本机。
/// - 同一条记录谁的更新时间新用谁的（服务端判断）；游标用服务端序号，不依赖设备时间。
/// - 第一次登录：本机已有记录全部并入账号。
/// - 同一台设备换了另一个账号登录、本机还有上一个账号的记录：由 [confirmReplaceLocal]
///   让用户选择清空还是合并；没有设置时默认合并，不丢数据。
class CloudSyncService {
  CloudSyncService({
    required this.account,
    this.debounce = const Duration(seconds: 5),
    this.minInterval = const Duration(seconds: 60),
  }) {
    account.addListener(_onAccountChanged);
    CloudSyncJournal.revision.addListener(_onLocalChange);
    _lastUserId = account.user?.id;
  }

  static const String _cursorKey = 'cloud_sync_cursor_v1';

  final AccountService account;

  /// 本机改动后等多久再上传，把连续的改动攒成一批
  final Duration debounce;

  /// 自动同步的最小间隔：播放时每 10 秒保存一次进度，不能每次都联网
  final Duration minInterval;

  /// 换账号且本机有上一个账号的记录时调用：返回 true 清空本机换成新账号的记录，
  /// false 把本机记录合并进新账号。
  Future<bool> Function()? confirmReplaceLocal;

  /// 正在同步时为 true，设置页可以显示状态。
  final ValueNotifier<bool> syncing = ValueNotifier<bool>(false);

  /// 最近一次同步成功的时间。
  final ValueNotifier<DateTime?> lastSyncedAt = ValueNotifier<DateTime?>(null);

  /// 最近一次同步失败的原因；成功后清空。
  final ValueNotifier<String?> lastError = ValueNotifier<String?>(null);

  int? _lastUserId;
  Timer? _timer;
  Future<bool>? _running;
  Future<void>? _preparing;
  bool _again = false;
  bool _disposed = false;
  DateTime? _lastAttempt;

  void dispose() {
    _disposed = true;
    _timer?.cancel();
    account.removeListener(_onAccountChanged);
    CloudSyncJournal.revision.removeListener(_onLocalChange);
  }

  void _onAccountChanged() {
    final id = account.user?.id;
    if (id == _lastUserId) return;
    _lastUserId = id;
    if (id != null) {
      final preparing = _handleLogin(id);
      _preparing = preparing;
      // 准备完成后再同步（syncNow 会等 _preparing，不能在 _handleLogin 里面调用）
      unawaited(preparing.whenComplete(() {
        if (identical(_preparing, preparing)) _preparing = null;
      }).then((_) => syncNow()));
    }
  }

  void _onLocalChange() {
    if (!account.isLoggedIn || _disposed) return;
    _timer?.cancel();
    var delay = debounce;
    final last = _lastAttempt;
    if (last != null) {
      final wait = minInterval - DateTime.now().difference(last);
      if (wait > delay) delay = wait;
    }
    _timer = Timer(delay, () => unawaited(syncNow()));
  }

  /// 登录后：决定本机记录是并入账号，还是换成这个账号的云端记录。
  Future<void> _handleLogin(int userId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final owner = prefs.getInt(CloudSyncJournal.ownerKey);
      if (owner != userId) {
        final history = await PlaybackHistoryStore.snapshotChanges();
        final favorites = await FavoriteDramaStore.snapshotChanges();
        final hasLocal = history.isNotEmpty || favorites.isNotEmpty;
        var replace = false;
        if (owner != null && hasLocal) {
          replace = await (confirmReplaceLocal?.call() ?? Future.value(false));
        }
        // 用户选择期间账号又变了，放弃这次处理
        if (account.user?.id != userId) return;
        if (replace) {
          await CloudSyncJournal.clear();
          await PlaybackHistoryStore.clearLocal();
          await FavoriteDramaStore.clearLocal();
        } else {
          // 第一次登录或选择合并：本机记录全部上传；没上传的改动一并保留
          await CloudSyncJournal.recordAll([...history, ...favorites],
              force: true);
        }
        await prefs.setInt(_cursorKey, 0);
        await prefs.setInt(CloudSyncJournal.ownerKey, userId);
      }
    } catch (error) {
      debugPrint('登录后准备同步失败: $error');
    }
  }

  /// 立即同步，返回是否成功。已在同步时，等这一轮结束后再补一轮。
  Future<bool> syncNow() async {
    if (!account.isLoggedIn || _disposed) return false;
    final preparing = _preparing;
    // 登录后的准备（可能在等用户选择）完成前不同步，避免把上一个账号的记录传上去
    if (preparing != null) await preparing;
    _timer?.cancel();
    final running = _running;
    if (running != null) {
      _again = true;
      return running;
    }
    final future = _runLoop();
    _running = future;
    return future;
  }

  Future<bool> _runLoop() async {
    syncing.value = true;
    try {
      do {
        _again = false;
        _lastAttempt = DateTime.now();
        await _syncOnce();
      } while (_again && account.isLoggedIn && !_disposed);
      lastError.value = null;
      return true;
    } catch (error) {
      debugPrint('云同步失败: $error');
      lastError.value = error.toString();
      return false;
    } finally {
      _running = null;
      syncing.value = false;
    }
  }

  Future<void> _syncOnce() async {
    final userId = account.user?.id;
    if (userId == null) return;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getInt(CloudSyncJournal.ownerKey) != userId) return;
    var cursor = prefs.getInt(_cursorKey) ?? 0;
    final sent = (await CloudSyncJournal.pending()).take(1000).toList();
    final sentSet = sent.toSet();
    var upload = sent;
    var more = false;
    do {
      final data = await account.authorizedPost(ApiConfig.userSync, {
        'since': cursor,
        'changes': upload.map((c) => c.toJson()).toList(),
      });
      // 账号在同步途中变了（退出或换号），丢弃这次结果
      if (account.user?.id != userId) return;
      if (identical(upload, sent)) await CloudSyncJournal.acknowledge(sent);
      upload = const [];
      final remote = (data['changes'] as List? ?? const [])
          .map(SyncChange.fromJson)
          .whereType<SyncChange>()
          .toList();
      // 同步期间本机又改过的记录以本机为准，等下一轮上传；
      // 服务端回传的、刚由本机上传的同一版本不用再写一遍
      final pendingIds =
          (await CloudSyncJournal.pending()).map((c) => c.id).toSet();
      final apply = remote
          .where((c) => !pendingIds.contains(c.id) && !sentSet.contains(c))
          .toList();
      await PlaybackHistoryStore.applyRemote(apply);
      await FavoriteDramaStore.applyRemote(apply);
      cursor = (data['cursor'] as num?)?.toInt() ?? cursor;
      await prefs.setInt(_cursorKey, cursor);
      more = data['more'] == true;
    } while (more && account.user?.id == userId);
    // 超过一批的改动接着传；同步期间新产生的改动交给延迟的自动同步
    if (sent.length >= 1000) _again = true;
    lastSyncedAt.value = DateTime.now();
  }
}
