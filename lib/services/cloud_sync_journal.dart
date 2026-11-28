import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 一条待上传的本地变更：新增 / 修改带 [payload]，删除时 [deleted] 为 true。
@immutable
class SyncChange {
  const SyncChange({
    required this.kind,
    required this.key,
    required this.updatedAtMs,
    this.deleted = false,
    this.payload,
  });

  /// `history`（播放记录）或 `favorite`（收藏）
  final String kind;
  final String key;
  final int updatedAtMs;
  final bool deleted;
  final Map<String, dynamic>? payload;

  String get id => '$kind|$key';

  Map<String, dynamic> toJson() => {
        'kind': kind,
        'key': key,
        'updatedAtMs': updatedAtMs,
        'deleted': deleted,
        if (!deleted) 'payload': payload,
      };

  static SyncChange? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final kind = raw['kind'];
    final key = raw['key'];
    final updated = raw['updatedAtMs'];
    if (kind is! String || key is! String || updated is! int) return null;
    final payload = raw['payload'];
    return SyncChange(
      kind: kind,
      key: key,
      updatedAtMs: updated,
      deleted: raw['deleted'] == true,
      payload: payload is Map ? payload.cast<String, dynamic>() : null,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is SyncChange &&
      other.id == id &&
      other.updatedAtMs == updatedAtMs &&
      other.deleted == deleted;

  @override
  int get hashCode => Object.hash(id, updatedAtMs, deleted);
}

/// 本地待上传的变更。收藏和播放记录每次改动都记一笔（同一条只留最新的），
/// 由云同步统一上传。
///
/// 只有本机记录已经归属某个账号（[ownerKey] 有值）时才记录：从没登录过的用户
/// 不会积累记录；退出登录后仍属于原账号，改动照常记录，重新登录时补传。
class CloudSyncJournal {
  CloudSyncJournal._();

  static const String preferenceKey = 'cloud_sync_pending_v1';

  /// 本机播放记录和收藏属于哪个账号（用户 id），由云同步在登录时写入
  static const String ownerKey = 'cloud_sync_owner_v1';
  static const int _maxPending = 2000;

  /// 有新变更时 +1，云同步据此延迟触发上传。
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  static Future<void> _writes = Future<void>.value();

  static Future<T> _enqueue<T>(Future<T> Function() action) {
    final operation = _writes.then((_) => action());
    _writes =
        operation.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return operation;
  }

  static Map<String, SyncChange> _read(SharedPreferences prefs) {
    final raw = prefs.getString(preferenceKey);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return {};
      final result = <String, SyncChange>{};
      for (final item in decoded) {
        final change = SyncChange.fromJson(item);
        if (change != null) result[change.id] = change;
      }
      return result;
    } catch (_) {
      return {};
    }
  }

  static Future<void> _save(
      SharedPreferences prefs, Map<String, SyncChange> items) async {
    var values = items.values.toList();
    if (values.length > _maxPending) {
      values.sort((a, b) => b.updatedAtMs.compareTo(a.updatedAtMs));
      values = values.sublist(0, _maxPending);
    }
    final ok = await prefs.setString(
        preferenceKey, jsonEncode(values.map((e) => e.toJson()).toList()));
    if (!ok) throw StateError('同步记录保存失败');
  }

  static Future<void> record(SyncChange change) => recordAll([change]);

  /// [force] 为 true 时不检查归属（登录时把本机记录并入账号用）
  static Future<void> recordAll(Iterable<SyncChange> changes,
      {bool force = false}) {
    final list = changes.where((c) => c.updatedAtMs > 0).toList();
    if (list.isEmpty) return Future<void>.value();
    return _enqueue(() async {
      final prefs = await SharedPreferences.getInstance();
      if (!force && prefs.getInt(ownerKey) == null) return;
      final items = _read(prefs);
      for (final change in list) {
        items[change.id] = change;
      }
      await _save(prefs, items);
      revision.value++;
    });
  }

  static Future<List<SyncChange>> pending() => _enqueue(() async {
        return _read(await SharedPreferences.getInstance()).values.toList();
      });

  /// 上传成功后删掉已上传的；上传期间又被改过的保留，等下次再传。
  static Future<void> acknowledge(Iterable<SyncChange> sent) {
    final list = sent.toList();
    if (list.isEmpty) return Future<void>.value();
    return _enqueue(() async {
      final prefs = await SharedPreferences.getInstance();
      final items = _read(prefs);
      for (final change in list) {
        if (items[change.id] == change) items.remove(change.id);
      }
      await _save(prefs, items);
    });
  }

  static Future<void> clear() => _enqueue(() async {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove(preferenceKey);
      });
}
