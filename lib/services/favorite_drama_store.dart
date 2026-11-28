import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/drama.dart';
import 'cloud_sync_journal.dart';

/// 本机短剧收藏，独立于播放记录与榜单保存。
class FavoriteDramaStore {
  static const preferenceKey = 'favorite_dramas_v1';
  static final revision = ValueNotifier<int>(0);
  static Future<void> _writes = Future<void>.value();

  static String keyOf(Drama drama) => '${drama.isTheaterResource}:${drama.id}';

  static const String syncKind = 'favorite';

  static Drama fromStoredJson(Map<String, dynamic> data) {
    final base = Drama.fromJson(data);
    return Drama(
      id: base.id,
      name: base.name,
      actors: base.actors,
      cover: base.cover,
      intro: base.intro,
      tags: base.tags,
      status: base.status,
      updateTime: base.updateTime,
      isTheaterResource: data['theater'] == true,
      score: data['score'] as String?,
      recText: data['rec_text'] as String?,
    );
  }

  static Map<String, dynamic> toStoredJson(Drama item) => {
        'id': item.id,
        'name': item.name,
        'actors': item.actors,
        'cover': item.cover,
        'intro': item.intro,
        'tags': item.tags,
        'status': item.status,
        'update_time': item.updateTime,
        'theater': item.isTheaterResource,
        'score': item.score,
        'rec_text': item.recText,
      };

  /// 上传用的内容：简介截短，保证单条不超过服务端 4KB 的上限
  static Map<String, dynamic> syncPayload(Drama drama) {
    final data = toStoredJson(drama);
    final intro = drama.intro;
    if (intro.length > 200) data['intro'] = intro.substring(0, 200);
    if (utf8.encode(jsonEncode(data)).length > 3500) {
      data['intro'] = '';
      data['actors'] = '';
    }
    return data;
  }

  static SyncChange _syncChange(Drama drama, {required bool saved}) =>
      SyncChange(
        kind: syncKind,
        key: keyOf(drama),
        updatedAtMs: DateTime.now().millisecondsSinceEpoch,
        deleted: !saved,
        payload: saved ? syncPayload(drama) : null,
      );

  /// 记录待同步的变更，不阻塞收藏本身的读写
  static void _journal(Future<void> write) {
    write.catchError((Object error) => debugPrint('记录收藏同步变更失败: $error'));
  }

  static List<Drama> _read(SharedPreferences prefs) {
    final raw = prefs.getString(preferenceKey);
    if (raw == null) return [];
    final decoded = jsonDecode(raw);
    if (decoded is! List) throw const FormatException('收藏数据格式异常');
    return decoded
        .whereType<Map>()
        .map((item) => fromStoredJson(Map<String, dynamic>.from(item)))
        .where((drama) => drama.id != 0)
        .toList();
  }

  static Future<List<Drama>> load() async {
    await _writes;
    return _read(await SharedPreferences.getInstance());
  }

  static Future<bool> contains(Drama drama) async =>
      (await load()).any((item) => keyOf(item) == keyOf(drama));

  static Future<bool> toggle(Drama drama) => _change(drama);

  static Future<void> remove(Drama drama) async {
    await _change(drama, saved: false);
  }

  static Future<bool> _change(Drama drama, {bool? saved}) {
    final operation = _writes.then((_) async {
      if (drama.id == 0) throw ArgumentError('缺少短剧信息');
      final prefs = await SharedPreferences.getInstance();
      final items = _read(prefs);
      final key = keyOf(drama);
      final added = saved ?? !items.any((item) => keyOf(item) == key);
      items.removeWhere((item) => keyOf(item) == key);
      if (added) items.insert(0, drama);
      await _save(prefs, items);
      _journal(CloudSyncJournal.record(_syncChange(drama, saved: added)));
      return added;
    });
    _writes =
        operation.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return operation;
  }

  static Future<void> removeMany(Iterable<String> keys) {
    final selected = keys.toSet();
    if (selected.isEmpty) return Future<void>.value();
    final operation = _writes.then((_) async {
      final prefs = await SharedPreferences.getInstance();
      final all = _read(prefs);
      final removed = all.where((item) => selected.contains(keyOf(item)));
      final changes = removed.map((d) => _syncChange(d, saved: false)).toList();
      final items = all..removeWhere((item) => selected.contains(keyOf(item)));
      await _save(prefs, items);
      _journal(CloudSyncJournal.recordAll(changes));
    });
    _writes =
        operation.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return operation;
  }

  static Future<void> _save(SharedPreferences prefs, List<Drama> items) async {
    final persisted = await prefs.setString(
        preferenceKey, jsonEncode(items.map(toStoredJson).toList()));
    if (!persisted) throw StateError('收藏保存失败');
    revision.value++;
  }

  /// 当前全部收藏，作为首次登录时上传的变更。时间记成最早，
  /// 云端已经有同一部剧的记录（包括已删除）时以云端为准。
  static Future<List<SyncChange>> snapshotChanges() async {
    final items = await load();
    return items
        .map((d) => SyncChange(
            kind: syncKind,
            key: keyOf(d),
            updatedAtMs: 1,
            payload: syncPayload(d)))
        .toList();
  }

  /// 应用云端下发的变更，不再记入待上传。新增的放在最前面。
  static Future<void> applyRemote(List<SyncChange> changes) {
    final list = changes.where((c) => c.kind == syncKind).toList();
    if (list.isEmpty) return Future<void>.value();
    final operation = _writes.then((_) async {
      final prefs = await SharedPreferences.getInstance();
      final items = _read(prefs);
      for (final change in list) {
        final index = items.indexWhere((item) => keyOf(item) == change.key);
        final payload = change.payload;
        if (change.deleted || payload == null) {
          if (index >= 0) items.removeAt(index);
          continue;
        }
        final drama = fromStoredJson(payload);
        if (drama.id == 0) continue;
        if (index >= 0) {
          items[index] = drama;
        } else {
          items.insert(0, drama);
        }
      }
      await _save(prefs, items);
    });
    _writes =
        operation.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return operation;
  }

  /// 换账号时清空本机收藏，不记入待上传。
  static Future<void> clearLocal() {
    final operation = _writes.then((_) async {
      await _save(await SharedPreferences.getInstance(), []);
    });
    _writes =
        operation.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return operation;
  }
}
