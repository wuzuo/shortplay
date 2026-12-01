import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/api_config.dart';
import 'server_clock.dart';
import 'sign_native.dart';

/// 签名 v2 的设备身份：设备 ID + 设备密钥（服务端注册时下发）。
@immutable
class SignDevice {
  const SignDevice(this.id, this.key);

  final String id;
  final String key;

  static final _hex = RegExp(r'^[0-9a-f]+$');

  static SignDevice? tryParse(Object? json) {
    if (json is! Map) return null;
    final id = json['id'] ?? json['device_id'];
    final key = json['key'] ?? json['device_key'];
    if (id is! String || key is! String) return null;
    if (id.length != 32 || key.length != 64) return null;
    if (!_hex.hasMatch(id) || !_hex.hasMatch(key)) return null;
    return SignDevice(id, key);
  }
}

/// 管理签名 v2 的设备身份：本地没有就去 api 注册一个。
///
/// - 注册只同时进行一次，失败后 5 分钟内不再重试（这段时间的请求不签名，会被服务端拒绝）。
/// - 注册先走 https，失败再退回 http：设备密钥不是用户凭证，但能加密就加密；
///   api 其他请求仍走 http，避免老设备不信任新证书链导致整个 App 用不了。
/// - 服务端说设备无效（40102）时调用 [invalidate]，下次请求重新注册。
class SignDeviceStore {
  SignDeviceStore._();
  static final SignDeviceStore instance = SignDeviceStore._();

  static const _prefsKey = 'sign_device_v2';
  static const _retryAfterFailure = Duration(minutes: 5);

  SignDevice? _device;
  bool _loaded = false;
  Future<SignDevice?>? _pending;
  DateTime? _failedAt;

  /// 拿到设备身份；没有就注册。注册失败返回 null（调用方不签名）
  Future<SignDevice?> ensure() {
    if (!SignNative.instance.available) return Future.value();
    final device = _device;
    if (device != null) return Future.value(device);
    return _pending ??= _loadOrRegister().whenComplete(() => _pending = null);
  }

  /// 服务端判定设备无效：清掉本地身份，下次请求重新注册
  Future<void> invalidate(String deviceId) async {
    if (_device?.id != deviceId) return;
    _device = null;
    _failedAt = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefsKey);
    } catch (error) {
      debugPrint('清除签名设备失败: $error');
    }
  }

  Future<SignDevice?> _loadOrRegister() async {
    if (!_loaded) {
      _loaded = true;
      try {
        final prefs = await SharedPreferences.getInstance();
        final raw = prefs.getString(_prefsKey);
        if (raw != null) _device = SignDevice.tryParse(jsonDecode(raw));
      } catch (error) {
        debugPrint('读取签名设备失败: $error');
      }
      if (_device != null) return _device;
    }
    final failedAt = _failedAt;
    if (failedAt != null &&
        DateTime.now().difference(failedAt) < _retryAfterFailure) {
      return null;
    }
    final device = await _register();
    if (device == null) {
      _failedAt = DateTime.now();
      return null;
    }
    _device = device;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
          _prefsKey, jsonEncode({'id': device.id, 'key': device.key}));
    } catch (error) {
      debugPrint('保存签名设备失败: $error');
    }
    return device;
  }

  Future<SignDevice?> _register() async {
    final base = Uri.parse(ApiConfig.noveBaseUrl);
    final candidates = <Uri>[
      if (base.scheme == 'http')
        base.replace(scheme: 'https', port: 443, path: ApiConfig.deviceKey),
      base.replace(path: ApiConfig.deviceKey),
    ];
    const body = '{}';
    final dio = Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 6),
      receiveTimeout: const Duration(seconds: 8),
      sendTimeout: const Duration(seconds: 8),
      contentType: Headers.jsonContentType,
      responseType: ResponseType.plain,
    ));
    try {
      for (final uri in candidates) {
        // 每个地址最多试两次：第一次失败时如果发现手机时间和服务器差得多，校正后再试一次
        for (var attempt = 0; attempt < 2; attempt++) {
          final both = SignNative.instance.sign3(
            deviceIdHex: '',
            deviceKeyHex: '',
            method: 'POST',
            path: ApiConfig.deviceKey,
            query: '',
            body: body,
            ts: ServerClock.nowSeconds(),
          );
          if (both == null) return null;
          try {
            final res = await dio.postUri<String>(uri,
                data: body,
                options: Options(headers: {
                  'X-Dusa': both.dusa,
                  'X-Peus': both.peus,
                }));
            ServerClock.observe(res.headers.value('date'));
            final json = jsonDecode(res.data ?? '');
            if (json is Map && json['code'] == 0) {
              final device = SignDevice.tryParse(json['data']);
              if (device != null) return device;
            }
            break;
          } on DioException catch (error) {
            debugPrint('注册签名设备失败（$uri）: $error');
            final clockChanged =
                ServerClock.observe(error.response?.headers.value('date'));
            if (!clockChanged) break;
          } catch (error) {
            debugPrint('注册签名设备失败（$uri）: $error');
            break;
          }
        }
      }
      return null;
    } finally {
      dio.close();
    }
  }

  @visibleForTesting
  void resetForTest() {
    _device = null;
    _loaded = false;
    _pending = null;
    _failedAt = null;
  }
}
