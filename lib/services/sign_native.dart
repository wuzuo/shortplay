import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

typedef _WeeouSignC = Int32 Function(
  Pointer<Utf8> method,
  Pointer<Utf8> path,
  Pointer<Utf8> query,
  Pointer<Utf8> body,
  Int32 bodyLen,
  Pointer<Utf8> outBuf,
);
typedef _WeeouSignDart = int Function(
  Pointer<Utf8> method,
  Pointer<Utf8> path,
  Pointer<Utf8> query,
  Pointer<Utf8> body,
  int bodyLen,
  Pointer<Utf8> outBuf,
);

typedef _WeeouSign2C = Int32 Function(
  Pointer<Utf8> deviceIdHex,
  Pointer<Utf8> deviceKeyHex,
  Pointer<Utf8> method,
  Pointer<Utf8> path,
  Pointer<Utf8> query,
  Pointer<Utf8> body,
  Int32 bodyLen,
  Pointer<Utf8> outBuf,
);
typedef _WeeouSign2Dart = int Function(
  Pointer<Utf8> deviceIdHex,
  Pointer<Utf8> deviceKeyHex,
  Pointer<Utf8> method,
  Pointer<Utf8> path,
  Pointer<Utf8> query,
  Pointer<Utf8> body,
  int bodyLen,
  Pointer<Utf8> outBuf,
);

class SignNative {
  SignNative._();
  static final SignNative instance = SignNative._();

  DynamicLibrary _library() => Platform.isIOS || Platform.isMacOS
      ? DynamicLibrary.process()
      : DynamicLibrary.open('libweeou_sign.so');

  /// 原生库里有没有 v2（设备绑定）签名函数；旧库或不支持的平台为 false，此时只用 v1
  late final _WeeouSign2Dart? _sign2 = _loadSign2();

  _WeeouSign2Dart? _loadSign2() {
    if (!isSupported) return null;
    try {
      final lib = _library();
      if (!lib.providesSymbol('weeou_sign2')) return null;
      return lib.lookupFunction<_WeeouSign2C, _WeeouSign2Dart>('weeou_sign2');
    } catch (_) {
      return null;
    }
  }

  bool get supportsV2 => _sign2 != null;

  /// v2 签名：[deviceIdHex] 为空时生成注册请求的签名。失败返回 null
  String? sign2({
    required String deviceIdHex,
    required String deviceKeyHex,
    required String method,
    required String path,
    required String query,
    required String body,
  }) {
    final fn = _sign2;
    if (fn == null) return null;
    final pId = deviceIdHex.toNativeUtf8();
    final pKey = deviceKeyHex.toNativeUtf8();
    final pMethod = method.toNativeUtf8();
    final pPath = path.toNativeUtf8();
    final pQuery = query.toNativeUtf8();
    final pBody = body.toNativeUtf8();
    final pOut = calloc<Uint8>(128).cast<Utf8>();
    try {
      // body 长度按 UTF-8 字节数传入（见 [sign] 的说明）
      final len =
          fn(pId, pKey, pMethod, pPath, pQuery, pBody, pBody.length, pOut);
      if (len <= 0) return null;
      return pOut.toDartString();
    } finally {
      for (final p in [pId, pKey, pMethod, pPath, pQuery, pBody, pOut]) {
        calloc.free(p);
      }
    }
  }

  static bool get isSupported =>
      Platform.isAndroid || Platform.isIOS || _macOSHasSymbol;

  // macOS app 静态链接了签名库；但 `flutter test` 等宿主进程同样跑在 macOS
  // 上却没有这个符号，所以按符号是否真实存在来判断。
  static final bool _macOSHasSymbol =
      Platform.isMacOS && DynamicLibrary.process().providesSymbol('weeou_sign');

  late final _WeeouSignDart _sign = _load();

  _WeeouSignDart _load() {
    final DynamicLibrary lib;
    if (Platform.isIOS || Platform.isMacOS) {
      lib = DynamicLibrary.process();
    } else {
      lib = DynamicLibrary.open('libweeou_sign.so');
    }
    return lib.lookupFunction<_WeeouSignC, _WeeouSignDart>('weeou_sign');
  }

  /// 为请求各部分生成签名，失败返回 null。
  String? sign({
    required String method,
    required String path,
    required String query,
    required String body,
  }) {
    final pMethod = method.toNativeUtf8();
    final pPath = path.toNativeUtf8();
    final pQuery = query.toNativeUtf8();
    final pBody = body.toNativeUtf8();
    final pOut = calloc<Uint8>(64).cast<Utf8>();

    try {
      // body 长度须按 UTF-8 字节数传入，与 native 侧口径一致。Dart 的
      // body.length 是 UTF-16 码元数，纯 ASCII 时恰好相等，但含中文/《》的
      // body（如 /nove/share 的口令文本）会偏小导致校验失败。pBody.length
      // 是 toNativeUtf8 写出的 UTF-8 字节数（不含结尾 \0）。
      final bodyByteLen = pBody.length;
      final len = _sign(pMethod, pPath, pQuery, pBody, bodyByteLen, pOut);
      if (len <= 0) return null;
      return pOut.toDartString();
    } finally {
      calloc.free(pMethod);
      calloc.free(pPath);
      calloc.free(pQuery);
      calloc.free(pBody);
      calloc.free(pOut);
    }
  }
}
