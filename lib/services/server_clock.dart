import 'dart:io' show HttpDate;

/// 按服务器时间校正手机时钟，签名用的时间戳取校正后的值。
///
/// 签名里带时间戳，和服务器相差超过几分钟就会被判过期；有的手机系统时间不准，
/// 所有请求（包括注册）都会失败。每个响应都带 `Date` 头，据此算出时间差：
/// 差值不到 [_ignoreBelow] 时当作没有偏差，避免秒级抖动。
class ServerClock {
  ServerClock._();

  static const _ignoreBelow = 60;

  static int _offset = 0;

  /// 服务器时间减本机时间（秒）
  static int get offsetSeconds => _offset;

  /// 当前的服务器时间（Unix 秒）
  static int nowSeconds({DateTime? now}) =>
      (now ?? DateTime.now()).millisecondsSinceEpoch ~/ 1000 + _offset;

  /// 用响应头 `Date` 更新时间差。返回 true 表示时间差有明显变化（之前按错的时间签过名，
  /// 值得用新时间重签重试一次）。
  static bool observe(String? dateHeader, {DateTime? now}) {
    if (dateHeader == null || dateHeader.isEmpty) return false;
    final DateTime server;
    try {
      server = HttpDate.parse(dateHeader);
    } catch (_) {
      return false;
    }
    final local = (now ?? DateTime.now()).millisecondsSinceEpoch ~/ 1000;
    final diff = server.millisecondsSinceEpoch ~/ 1000 - local;
    final next = diff.abs() >= _ignoreBelow ? diff : 0;
    final changed = (next - _offset).abs() >= _ignoreBelow;
    _offset = next;
    return changed;
  }

  /// 测试用：清除时间差
  static void resetForTest() => _offset = 0;
}
