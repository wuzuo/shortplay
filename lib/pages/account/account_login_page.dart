import 'dart:async';

import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';

import '../../services/account_service.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/app_notice.dart';
import 'account_widgets.dart';

/// 用户名 + 密码登录 / 注册。
class AccountLoginPage extends StatefulWidget {
  const AccountLoginPage(
      {super.key, required this.account, this.startWithRegister = false});

  final AccountService account;
  final bool startWithRegister;

  @override
  State<AccountLoginPage> createState() => _AccountLoginPageState();
}

/// 与服务端规则一致，提前在本地提示
String? validateAccountUsername(String value) {
  if (!RegExp(r'^[A-Za-z0-9_]{4,16}$').hasMatch(value)) {
    return '用户名为 4–16 位字母、数字或下划线';
  }
  return null;
}

String? validateAccountPassword(String value, {String? username}) {
  if (value.length < 8 || value.length > 32) return '密码长度为 8–32 位';
  if (!RegExp(r'[A-Za-z]').hasMatch(value) ||
      !RegExp(r'[0-9]').hasMatch(value)) {
    return '密码需要同时包含字母和数字';
  }
  if (username != null && value.toLowerCase() == username.toLowerCase()) {
    return '密码不能和用户名相同';
  }
  return null;
}

class _AccountLoginPageState extends State<AccountLoginPage> {
  late bool _register = widget.startWithRegister;
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    // 输入变化时刷新按钮的可点状态
    for (final c in [_username, _password, _confirm]) {
      c.addListener(_onInput);
    }
  }

  void _onInput() {
    if (mounted) setState(() {});
  }

  /// 必填的都填了才能点
  bool get _filled =>
      _username.text.trim().isNotEmpty &&
      _password.text.isNotEmpty &&
      (!_register || _confirm.text.isNotEmpty);

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final username = _username.text.trim();
    final password = _password.text;
    String? error;
    if (username.isEmpty || password.isEmpty) {
      error = '请输入用户名和密码';
    } else if (_register) {
      error = validateAccountUsername(username) ??
          validateAccountPassword(password, username: username) ??
          (password != _confirm.text ? '两次输入的密码不一致' : null);
    }
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_register) {
        await widget.account.register(username, password);
        if (!mounted) return;
        showAppNotice(context, message: '注册成功', kind: AppNoticeKind.success);
        Navigator.of(context).pop();
      } else {
        await widget.account.login(username, password);
        if (!mounted) return;
        showAppNotice(context, message: '登录成功', kind: AppNoticeKind.success);
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) setState(() => _error = accountErrorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toggleMode() {
    setState(() {
      _register = !_register;
      _error = null;
      _confirm.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Scaffold(
      backgroundColor: c.surface,
      appBar: AppBar(
        backgroundColor: c.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      body: AutofillGroup(
        child: AccountPageBody(children: [
          // 大标题 + 一句说明
          Text(
            _register ? '注册账号' : '登录',
            style: TextStyle(
                fontSize: 28,
                height: 1.2,
                fontWeight: FontWeight.w700,
                color: c.text),
          ),
          const SizedBox(height: 10),
          Text(
            _register ? '只要用户名和密码，不需要手机号' : '登录后，播放记录和收藏在多台设备同步',
            style: TextStyle(fontSize: 14.5, color: c.secondary),
          ),
          const SizedBox(height: 40),
          AccountTextField(
            controller: _username,
            label: '用户名',
            hint: _register ? '4–16 位字母、数字或下划线' : '请输入用户名',
            autofocus: true,
            asciiOnly: true,
            autofillHints: const [AutofillHints.username],
          ),
          AccountTextField(
            controller: _password,
            label: '密码',
            hint: _register ? '8–32 位，含字母和数字' : '请输入密码',
            obscure: true,
            asciiOnly: true,
            autofillHints: [
              _register ? AutofillHints.newPassword : AutofillHints.password
            ],
            textInputAction:
                _register ? TextInputAction.next : TextInputAction.done,
            onSubmitted: _register ? null : (_) => _submit(),
          ),
          if (_register)
            AccountTextField(
              controller: _confirm,
              label: '确认密码',
              hint: '再输入一次密码',
              obscure: true,
              asciiOnly: true,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
            ),
          AccountErrorText(_error),
          AccountPrimaryButton(
            label: _register ? '注册并登录' : '登录',
            busy: _busy,
            enabled: _filled,
            onPressed: _submit,
          ),
          const SizedBox(height: 20),
          // 切换登录 / 注册
          Center(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _busy ? null : _toggleMode,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(
                        text: _register ? '已有账号？' : '还没有账号？',
                        style: TextStyle(color: c.secondary)),
                    TextSpan(
                        text: _register ? '去登录' : '立即注册',
                        style: const TextStyle(
                            color: accountAccent, fontWeight: FontWeight.w600)),
                  ]),
                  style: const TextStyle(fontSize: 14.5),
                ),
              ),
            ),
          ),
          if (_register) ...[
            const SizedBox(height: 28),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(
                padding: const EdgeInsets.only(top: 1, right: 6),
                child: AppIcon('o_info', size: 15, color: c.muted),
              ),
              Expanded(
                child: Text('没有找回密码的功能，请记好你的密码',
                    style: TextStyle(
                        fontSize: 12.5, height: 1.5, color: c.secondary)),
              ),
            ]),
          ],
        ]),
      ),
    );
  }
}
