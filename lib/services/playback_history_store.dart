import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/playback_record.dart';
import 'cloud_sync_journal.dart';

class PlaybackHistoryStore {
  static const String _key = 'playback_history_v1';
  static const int _maxItems = 50;

  /// 每次写入后自增。首页“继续观看”、历史页、详情页监听它来刷新，
  /// 不用等页面返回时再手动重载（退出播放页时的保存晚于路由返回）。
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  static Future<void> _writes = Future<void>.value();

  static Future<void> _enqueue(Future<void> Function() action) {
    final operation = _writes.then((_) => action());
    _writes =
        operation.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return operation;
  }

  static const String syncKind = 'history';

  static SyncChange? _syncChange(PlaybackRecord record) => record.dramaId == 0
      ? null
      : SyncChange(
          kind: syncKind,
          key: recordKey(record),
          updatedAtMs: record.updatedAtMs,
          payload: record.toJson(),
        );

  static SyncChange? _syncDeletion(PlaybackRecord record) => record.dramaId == 0
      ? null
      : SyncChange(
          kind: syncKind,
          key: recordKey(record),
          updatedAtMs: DateTime.now().millisecondsSinceEpoch,
          deleted: true,
        );

  /// 记录待同步的变更，不阻塞播放记录本身的读写
  static void _journal(Future<void> write) {
    write.catchError((Object error) => debugPrint('记录播放记录同步变更失败: $error'));
  }

  static void _recordDeletions(Iterable<PlaybackRecord> removed) =>
      _journal(CloudSyncJournal.recordAll(
          removed.map(_syncDeletion).whereType<SyncChange>()));

  static String recordKey(PlaybackRecord record) => record.dramaId != 0
      ? 'drama:${record.dramaId}'
      : 'record:${record.dramaName}:${record.episodeIndex}:${record.updatedAtMs}';

  static Future<List<PlaybackRecord>> load() async {
    await _writes;
    return _read();
  }

  static Future<List<PlaybackRecord>> _read() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null || raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final items = <PlaybackRecord>[];
      for (final item in decoded) {
        if (item is Map) {
          items.add(PlaybackRecord.fromJson(item.cast<String, dynamic>()));
        }
      }
      items.sort((a, b) => b.updatedAtMs.compareTo(a.updatedAtMs));
      return items;
    } catch (_) {
      return const [];
    }
  }

  static Future<void> upsert(PlaybackRecord record) => _enqueue(() async {
        final items = (await _read()).toList(growable: true);
        final existing = items
            .where((r) => r.dramaId != 0 && r.dramaId == record.dramaId)
            .firstOrNull;
        items.removeWhere((r) => r.dramaId != 0 && r.dramaId == record.dramaId);
        final merged = PlaybackRecord(
          dramaId: record.dramaId,
          dramaName: record.dramaName == '分享短剧' && existing != null
              ? existing.dramaName
              : record.dramaName,
          cover: record.cover.isEmpty ? existing?.cover ?? '' : record.cover,
          episodeIndex: record.episodeIndex,
          episodeNumber: record.episodeNumber,
          positionMs: record.positionMs,
          updatedAtMs: record.updatedAtMs,
          // 同一集内的保存沿用已知的时长 / 集数
          durationMs: record.durationMs ??
              (existing?.episodeIndex == record.episodeIndex
                  ? existing?.durationMs
                  : null),
          episodeCount: record.episodeCount ?? existing?.episodeCount,
          // 视频编号只在同一集内沿用，换集后旧编号不能用
          videoId: record.videoId ??
              (existing?.episodeIndex == record.episodeIndex
                  ? existing?.videoId
                  : null),
        );
        items.insert(0, merged);
        if (items.length > _maxItems) {
          items.removeRange(_maxItems, items.length);
        }
        await _save(items);
        final change = _syncChange(merged);
        if (change != null) _journal(CloudSyncJournal.record(change));
      });

  static Future<void> removeByDramaId(int dramaId) => _enqueue(() async {
        final items = (await _read()).toList(growable: true);
        final removed = items.where((r) => r.dramaId == dramaId).toList();
        items.removeWhere((r) => r.dramaId == dramaId);
        await _save(items);
        _recordDeletions(removed);
      });

  static Future<void> removeByKey(int dramaId) => _enqueue(() async {
        final items = (await _read()).toList(growable: true);
        final removed =
            items.where((r) => dramaId != 0 && r.dramaId == dramaId).toList();
        items.removeWhere((r) => dramaId != 0 && r.dramaId == dramaId);
        await _save(items);
        _recordDeletions(removed);
      });

  static Future<void> removeRecords(Iterable<String> recordKeys) {
    final keys = recordKeys.toSet();
    return _enqueue(() async {
      final all = await _read();
      final items =
          all.where((item) => !keys.contains(recordKey(item))).toList();
      await _save(items);
      _recordDeletions(all.where((item) => keys.contains(recordKey(item))));
    });
  }

  static Future<void> clear() => _enqueue(() async {
        final removed = await _read();
        final prefs = await SharedPreferences.getInstance();
        if (!await prefs.remove(_key)) throw StateError('播放记录清空失败');
        revision.value++;
        _recordDeletions(removed);
      });

  /// 当前全部播放记录，作为首次登录时上传的变更。
  static Future<List<SyncChange>> snapshotChanges() async =>
      (await load()).map(_syncChange).whereType<SyncChange>().toList();

  /// 应用云端下发的变更，不再记入待上传；同一部剧保留更新时间更新的那条。
  static Future<void> applyRemote(List<SyncChange> changes) {
    final list = changes.where((c) => c.kind == syncKind).toList();
    if (list.isEmpty) return Future<void>.value();
    return _enqueue(() async {
      final items = (await _read()).toList(growable: true);
      for (final change in list) {
        final index = items.indexWhere((r) => recordKey(r) == change.key);
        final payload = change.payload;
        if (change.deleted || payload == null) {
          if (index >= 0 && items[index].updatedAtMs <= change.updatedAtMs) {
            items.removeAt(index);
          }
          continue;
        }
        final record = PlaybackRecord.fromJson(payload);
        if (record.dramaId == 0 || recordKey(record) != change.key) continue;
        if (index >= 0) {
          if (items[index].updatedAtMs > record.updatedAtMs) continue;
          items[index] = record;
        } else {
          items.add(record);
        }
      }
      items.sort((a, b) => b.updatedAtMs.compareTo(a.updatedAtMs));
      if (items.length > _maxItems) items.removeRange(_maxItems, items.length);
      await _save(items);
    });
  }

  /// 换账号时清空本机播放记录，不记入待上传。
  static Future<void> clearLocal() => _enqueue(() async {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove(_key);
        revision.value++;
      });

  static Future<void> _save(List<PlaybackRecord> items) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = jsonEncode(
      items.map((e) => e.toJson()).toList(growable: false),
    );
    if (!await prefs.setString(_key, raw)) throw StateError('播放记录保存失败');
    revision.value++;
  }
}
