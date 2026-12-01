import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

typedef _WeeouSign3C = Int32 Function(
  Pointer<Utf8> deviceIdHex,
  Pointer<Utf8> deviceKeyHex,
  Pointer<Utf8> method,
  Pointer<Utf8> path,
  Pointer<Utf8> query,
  Pointer<Utf8> body,
  Int32 bodyLen,
  Pointer<Utf8> outBuf,
  Int32 outLen,
  Int64 ts,
);
typedef _WeeouSign3Dart = int Function(
  Pointer<Utf8> deviceIdHex,
  Pointer<Utf8> deviceKeyHex,
  Pointer<Utf8> method,
  Pointer<Utf8> path,
  Pointer<Utf8> query,
  Pointer<Utf8> body,
  int bodyLen,
  Pointer<Utf8> outBuf,
  int outLen,
  int ts,
);

/// [SignNative.sign3] 的结果：两个请求头的值
class SignHeaders {
  const SignHeaders(this.dusa, this.peus);
  final String dusa;
  final String peus;
}

/// 原生签名库（libweeou_sign）。库里只导出 weeou_sign3：一次生成 X-Dusa 和 X-Peus。
class SignNative {
  SignNative._();
  static final SignNative instance = SignNative._();

  static const _symbol = 'weeou_sign3';

  static DynamicLibrary _library() => Platform.isIOS || Platform.isMacOS
      ? DynamicLibrary.process()
      : DynamicLibrary.open('libweeou_sign.so');

  /// 当前平台能不能签名。macOS app 静态链接了签名库；但 `flutter test` 等宿主进程
  /// 同样跑在 macOS 上却没有这个符号，所以按符号是否真实存在来判断。
  static bool get isSupported =>
      Platform.isAndroid || Platform.isIOS || _macOSHasSymbol;

  static final bool _macOSHasSymbol =
      Platform.isMacOS && DynamicLibrary.process().providesSymbol(_symbol);

  late final _WeeouSign3Dart? _sign3 = _load();

  _WeeouSign3Dart? _load() {
    if (!isSupported) return null;
    try {
      final lib = _library();
      if (!lib.providesSymbol(_symbol)) return null;
      return lib.lookupFunction<_WeeouSign3C, _WeeouSign3Dart>(_symbol);
    } catch (_) {
      return null;
    }
  }

  /// 原生库可用（能找到 weeou_sign3）
  bool get available => _sign3 != null;

  /// 生成两个签名头。[deviceIdHex] 为空时生成注册请求的签名；[ts] 为签名用的
  /// Unix 时间（秒），不传或 <= 0 时原生库用本机时间。失败返回 null
  SignHeaders? sign3({
    required String deviceIdHex,
    required String deviceKeyHex,
    required String method,
    required String path,
    required String query,
    required String body,
    int ts = 0,
  }) {
    final fn = _sign3;
    if (fn == null) return null;
    const outLen = 256;
    final pId = deviceIdHex.toNativeUtf8();
    final pKey = deviceKeyHex.toNativeUtf8();
    final pMethod = method.toNativeUtf8();
    final pPath = path.toNativeUtf8();
    final pQuery = query.toNativeUtf8();
    final pBody = body.toNativeUtf8();
    final pOut = calloc<Uint8>(outLen).cast<Utf8>();
    try {
      // body 长度须按 UTF-8 字节数传入，与 native 侧口径一致。Dart 的
      // body.length 是 UTF-16 码元数，含中文/《》的 body（如 /nove/share 的
      // 口令文本）会偏小导致校验失败；pBody.length 是写出的 UTF-8 字节数。
      final len = fn(pId, pKey, pMethod, pPath, pQuery, pBody, pBody.length,
          pOut, outLen, ts);
      if (len <= 0) return null;
      final parts = pOut.toDartString().split('\n');
      if (parts.length != 2 || parts[0].isEmpty || parts[1].isEmpty) {
        return null;
      }
      return SignHeaders(parts[0], parts[1]);
    } finally {
      for (final p in [pId, pKey, pMethod, pPath, pQuery, pBody, pOut]) {
        calloc.free(p);
      }
    }
  }
}
