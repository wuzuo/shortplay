import 'dart:convert';

import 'package:dio/dio.dart';

import '../config/api_config.dart';
import 'sign_device_store.dart';
import 'sign_native.dart';

/// 给自有后端（api / 账号服务）的请求加 X-Dusa 签名（原生库计算）。
///
/// 优先用 v2（设备绑定，设备身份见 [SignDeviceStore]）；还没有设备身份、
/// 注册失败或原生库是旧版时用 v1。服务端说设备无效（响应体 code=40102）时，
/// 清掉设备身份、重新注册后把请求重发一次。
/// 其他 host（如 fqnovel.com）的请求不签名。
class SignInterceptor extends Interceptor {
  SignInterceptor({String? targetHost, Dio? retryDio})
      : _targetHost = targetHost ?? Uri.parse(ApiConfig.noveBaseUrl).host,
        _retryDio = retryDio;

  final String _targetHost;
  final Dio? _retryDio;

  static const _deviceInvalidCode = 40102;
  static const _extraDevice = 'sign_v2_device';
  static const _extraRetried = 'sign_v2_retried';

  /// 等待注册的最长时间：超时就先用 v1，不让请求卡住
  static const _registerWait = Duration(seconds: 6);

  @override
  Future<void> onRequest(
      RequestOptions options, RequestInterceptorHandler handler) async {
    if (!SignNative.isSupported || options.uri.host != _targetHost) {
      handler.next(options);
      return;
    }
    final uri = options.uri;
    final method = options.method.toUpperCase();
    final path = uri.path.isEmpty ? '/' : uri.path;

    // Query: sort by key, then encode
    final sorted = Map.fromEntries(
      uri.queryParameters.entries.toList()
        ..sort((a, b) => a.key.compareTo(b.key)),
    );
    final query = sorted.entries
        .map((e) =>
            '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}')
        .join('&');

    // Body: for POST with JSON, serialize to string for signing
    String body = '';
    if (options.data != null) {
      if (options.data is Map || options.data is List) {
        body = jsonEncode(options.data);
      } else if (options.data is String) {
        body = options.data as String;
      }
    }

    String? sign;
    options.extra.remove(_extraDevice);
    if (SignNative.instance.supportsV2) {
      SignDevice? device;
      try {
        device = await SignDeviceStore.instance
            .ensure()
            .timeout(_registerWait, onTimeout: () => null);
      } catch (_) {
        device = null;
      }
      if (device != null) {
        sign = SignNative.instance.sign2(
          deviceIdHex: device.id,
          deviceKeyHex: device.key,
          method: method,
          path: path,
          query: query,
          body: body,
        );
        if (sign != null) options.extra[_extraDevice] = device.id;
      }
    }
    sign ??= SignNative.instance.sign(
      method: method,
      path: path,
      query: query,
      body: body,
    );

    if (sign != null) {
      options.headers['X-Dusa'] = sign;
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
      DioException err, ErrorInterceptorHandler handler) async {
    final options = err.requestOptions;
    final deviceId = options.extra[_extraDevice];
    final retryDio = _retryDio;
    if (retryDio == null ||
        deviceId is! String ||
        options.extra[_extraRetried] == true ||
        err.response?.statusCode != 401 ||
        _bodyCode(err.response?.data) != _deviceInvalidCode) {
      handler.next(err);
      return;
    }
    // 设备身份失效：重新注册后重发一次（onRequest 会用新身份重新签名）
    await SignDeviceStore.instance.invalidate(deviceId);
    options.extra[_extraRetried] = true;
    try {
      handler.resolve(await retryDio.fetch<dynamic>(options));
    } on DioException catch (retryError) {
      handler.next(retryError);
    }
  }

  static int? _bodyCode(Object? data) {
    Object? json = data;
    if (data is String) {
      try {
        json = jsonDecode(data);
      } catch (_) {
        return null;
      }
    }
    return json is Map ? (json['code'] as num?)?.toInt() : null;
  }
}
