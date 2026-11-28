import 'dart:convert';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/api_config.dart';
import 'api_client.dart' show ApiException;
import 'sign_interceptor.dart';

/// 当前登录的账号。
@immutable
class AccountUser {
  const AccountUser({
    required this.id,
    required this.username,
    required this.createdAt,
    this.nickname = '',
    this.avatarUrl = '',
  });

  final int id;

  /// 登录用的用户名，不能改
  final String username;
  final int createdAt;

  /// 显示用的昵称，可以改；没设置时为空
  final String nickname;

  /// 头像地址；没设置时为空
  final String avatarUrl;

  /// 页面上显示的名字：有昵称用昵称，否则用用户名
  String get displayName => nickname.isNotEmpty ? nickname : username;

  factory AccountUser.fromJson(Map<String, dynamic> json) => AccountUser(
        id: (json['id'] as num?)?.toInt() ?? 0,
        username: json['username']?.toString() ?? '',
        createdAt: (json['createdAt'] as num?)?.toInt() ?? 0,
        nickname: json['nickname']?.toString() ?? '',
        avatarUrl: json['avatarUrl']?.toString() ?? '',
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'username': username,
        'createdAt': createdAt,
        'nickname': nickname,
        'avatarUrl': avatarUrl,
      };
}

/// 账号：注册、登录、改密码，以及带登录态的请求。
///
/// 服务地址是独立的 [ApiConfig.userBaseUrl]（user.weeou.com），请求同样带 X-Dusa 签名。
/// token 存在 shared_preferences 里。
class AccountService extends ChangeNotifier {
  AccountService({Dio? dio, String? baseUrl})
      : _dio = dio ??
            Dio(BaseOptions(
              baseUrl: baseUrl ?? ApiConfig.userBaseUrl,
              connectTimeout: const Duration(seconds: 15),
              receiveTimeout: const Duration(seconds: 20),
              sendTimeout: const Duration(seconds: 20),
              contentType: Headers.jsonContentType,
            )) {
    if (_dio.options.baseUrl.isEmpty) {
      _dio.options.baseUrl = baseUrl ?? ApiConfig.userBaseUrl;
    }
    _dio.interceptors.insert(
        0,
        SignInterceptor(
            targetHost: Uri.parse(_dio.options.baseUrl).host, retryDio: _dio));
  }

  static const String _tokenKey = 'account_token_v1';
  static const String _userKey = 'account_user_v1';
  static const String _installIdKey = 'account_install_id_v1';

  final Dio _dio;
  String? _token;
  AccountUser? _user;
  String? _installId;
  bool _restored = false;

  AccountUser? get user => _user;
  bool get isLoggedIn => _token != null && _user != null;
  bool get restored => _restored;

  /// 启动时读取本机保存的登录态（不联网）。
  Future<void> restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _installId = prefs.getString(_installIdKey);
      if (_installId == null) {
        _installId = _newInstallId();
        await prefs.setString(_installIdKey, _installId!);
      }
      final token = prefs.getString(_tokenKey);
      final rawUser = prefs.getString(_userKey);
      if (token != null && token.isNotEmpty && rawUser != null) {
        final decoded = jsonDecode(rawUser);
        if (decoded is Map) {
          _token = token;
          _user = AccountUser.fromJson(decoded.cast<String, dynamic>());
        }
      }
    } catch (error) {
      debugPrint('读取登录状态失败: $error');
    } finally {
      _restored = true;
      notifyListeners();
    }
  }

  static String _newInstallId() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  /// 注册，成功后自动登录。
  Future<void> register(String username, String password) async {
    final data = await _post(ApiConfig.userRegister,
        {'username': username.trim(), 'password': password},
        authorized: false);
    await _startSession(data);
  }

  Future<void> login(String username, String password) async {
    final data = await _post(ApiConfig.userLogin,
        {'username': username.trim(), 'password': password},
        authorized: false);
    await _startSession(data);
  }

  /// 改密码；其他设备会被退出登录，本机换成新的登录态。
  Future<void> changePassword(String oldPassword, String newPassword) async {
    final data = await _post(ApiConfig.userPassword,
        {'oldPassword': oldPassword, 'newPassword': newPassword});
    await _startSession(data);
  }

  /// 修改昵称（2–12 个字，可以用中文）。
  Future<void> updateNickname(String nickname) async {
    final data =
        await _post(ApiConfig.userProfile, {'nickname': nickname.trim()});
    await _updateUser(data['user']);
  }

  /// 上传头像。服务端会裁成正方形并压缩，这里只需要传原图（建议先缩到 1024 以内）。
  Future<void> uploadAvatar(List<int> imageBytes) async {
    final data =
        await _post(ApiConfig.userAvatar, {'image': base64Encode(imageBytes)});
    await _updateUser(data['user']);
  }

  /// 从服务端刷新账号信息；登录失效时会自动退出。
  Future<void> refresh() async {
    if (!isLoggedIn) return;
    final data = await _post(ApiConfig.userMe, const {});
    await _updateUser(data['user']);
  }

  Future<void> logout() async {
    if (!isLoggedIn) return;
    try {
      await _post(ApiConfig.userLogout, const {});
    } catch (error) {
      // 服务端退出失败不影响本机退出，token 过期后自然失效
      debugPrint('服务端退出登录失败: $error');
    }
    await _clearSession();
  }

  /// 可选登录的请求（广场浏览）：登录了就带上登录态，没登录也照常请求。
  Future<Map<String, dynamic>> optionalPost(
          String path, Map<String, dynamic> body) =>
      _post(path, body, authorized: _token != null, clearOn401: false);

  /// 带登录态的请求，供云同步等使用。登录失效（401）时自动退出。
  Future<Map<String, dynamic>> authorizedPost(
          String path, Map<String, dynamic> body) =>
      _post(path, body);

  Future<void> _startSession(Map<String, dynamic> data) async {
    final token = data['token']?.toString() ?? '';
    final user = data['user'];
    if (token.isEmpty || user is! Map) {
      throw ApiException('服务器返回的数据不完整，请重试');
    }
    _token = token;
    _user = AccountUser.fromJson(user.cast<String, dynamic>());
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, token);
    await prefs.setString(_userKey, jsonEncode(_user!.toJson()));
    notifyListeners();
  }

  Future<void> _updateUser(Object? raw) async {
    if (raw is! Map || _token == null) return;
    _user = AccountUser.fromJson(raw.cast<String, dynamic>());
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_userKey, jsonEncode(_user!.toJson()));
    notifyListeners();
  }

  Future<void> _clearSession() async {
    _token = null;
    _user = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
    await prefs.remove(_userKey);
    notifyListeners();
  }

  Future<Map<String, dynamic>> _post(String path, Map<String, dynamic> body,
      {bool authorized = true, bool clearOn401 = true}) async {
    if (authorized && _token == null) throw ApiException('请先登录', code: 401);
    final headers = <String, String>{
      if (_installId != null) 'X-Install-Id': _installId!,
      if (authorized) 'Authorization': 'Bearer $_token',
    };
    try {
      final response = await _dio.post<Object?>(path,
          data: body, options: Options(headers: headers));
      final decoded = response.data is String
          ? jsonDecode(response.data as String)
          : response.data;
      if (decoded is! Map || decoded['code'] != 0 || decoded['data'] is! Map) {
        throw ApiException('服务器返回的数据异常，请稍后重试');
      }
      return (decoded['data'] as Map).cast<String, dynamic>();
    } on DioException catch (error) {
      final status = error.response?.statusCode;
      var data = error.response?.data;
      if (data is String) {
        try {
          data = jsonDecode(data);
        } catch (_) {}
      }
      final message = data is Map ? data['message']?.toString() : null;
      if (status == 401 && authorized && clearOn401) {
        await _clearSession();
        throw ApiException(message ?? '登录已失效，请重新登录', code: 401);
      }
      if (status == null) {
        throw ApiException('网络连接失败，请检查网络后重试', retryable: true);
      }
      throw ApiException(message ?? '请求失败（$status），请稍后重试',
          code: status, retryable: status >= 500);
    }
  }
}
