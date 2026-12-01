import 'dart:convert';

import 'package:dio/dio.dart';

import '../config/api_config.dart';
import 'server_clock.dart';
import 'sign_device_store.dart';
import 'sign_native.dart';

/// 给自有后端（api / 账号服务）的请求加 X-Dusa、X-Peus 两个签名头（原生库 weeou_sign3 计算）。
///
/// 签名绑定设备身份（见 [SignDeviceStore]）；还没有设备身份（注册失败、超时）时不签名，
/// 请求会被服务端拒绝，下次请求再尝试注册。服务端说设备无效（响应体 code=40102）时，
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

  /// 等待注册的最长时间：超时就不签名直接发出，不让请求一直卡住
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
    String? peus;
    options.extra.remove(_extraDevice);
    options.headers.remove('X-Peus');
    if (SignNative.instance.available) {
      SignDevice? device;
      try {
        device = await SignDeviceStore.instance
            .ensure()
            .timeout(_registerWait, onTimeout: () => null);
      } catch (_) {
        device = null;
      }
      if (device != null) {
        final both = SignNative.instance.sign3(
          deviceIdHex: device.id,
          deviceKeyHex: device.key,
          method: method,
          path: path,
          query: query,
          body: body,
          ts: ServerClock.nowSeconds(),
        );
        sign = both?.dusa;
        peus = both?.peus;
        if (sign != null) options.extra[_extraDevice] = device.id;
      }
    }
    // 没有设备身份（注册失败、超时）时不签名，服务端会拒绝；下次请求会再尝试注册

    if (sign != null) {
      options.headers['X-Dusa'] = sign;
    }
    if (peus != null) {
      options.headers['X-Peus'] = peus;
    }
    handler.next(options);
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    if (response.requestOptions.uri.host == _targetHost) {
      ServerClock.observe(response.headers.value('date'));
    }
    handler.next(response);
  }

  @override
  Future<void> onError(
      DioException err, ErrorInterceptorHandler handler) async {
    final options = err.requestOptions;
    final response = err.response;
    // 先用响应头更新时间差：手机时间不准导致签名过期时，校正后重签重发一次
    final clockChanged = options.uri.host == _targetHost &&
        ServerClock.observe(response?.headers.value('date'));
    final deviceId = options.extra[_extraDevice];
    final retryDio = _retryDio;
    if (retryDio == null ||
        options.extra[_extraRetried] == true ||
        response?.statusCode != 401) {
      handler.next(err);
      return;
    }
    final deviceInvalid =
        deviceId is String && _bodyCode(response?.data) == _deviceInvalidCode;
    if (!deviceInvalid && !clockChanged) {
      handler.next(err);
      return;
    }
    // 设备身份失效：重新注册后重发一次（onRequest 会用新身份、新时间重新签名）
    if (deviceInvalid) await SignDeviceStore.instance.invalidate(deviceId);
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
