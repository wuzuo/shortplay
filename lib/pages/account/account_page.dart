import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';
import '../../widgets/app_dialog.dart';
import '../../widgets/app_icon.dart';
import 'package:image_picker/image_picker.dart';

import '../../services/account_service.dart';
import '../../services/api_client.dart' show ApiException;
import '../../services/device_profile.dart';
import '../../widgets/account_avatar.dart';
import '../../services/cloud_sync_service.dart';
import '../../widgets/app_notice.dart';
import 'account_login_page.dart';
import 'account_widgets.dart';

/// 账号管理：头像、昵称、同步状态、改密码、退出登录。
class AccountPage extends StatefulWidget {
  const AccountPage({super.key, required this.account, this.cloudSync});

  final AccountService account;
  final CloudSyncService? cloudSync;

  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    widget.account.addListener(_onAccountChanged);
    // 刷新昵称、头像等信息；失败不打扰用户
    widget.account.refresh().catchError((Object _) {});
  }

  @override
  void dispose() {
    widget.account.removeListener(_onAccountChanged);
    super.dispose();
  }

  void _onAccountChanged() {
    if (!mounted) return;
    if (!widget.account.isLoggedIn) {
      Navigator.of(context).maybePop();
      return;
    }
    setState(() {});
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      if (mounted) {
        showAppNotice(context,
            message: accountErrorText(e), kind: AppNoticeKind.error);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _syncNow() => _run(() async {
        final ok = await widget.cloudSync?.syncNow() ?? false;
        if (!mounted) return;
        showAppNotice(context,
            message: ok ? '同步完成' : '同步失败，请检查网络后重试',
            kind: ok ? AppNoticeKind.success : AppNoticeKind.error);
      });

  /// 从相册选图片换头像（电视上没有相册，不提供）
  Future<void> _changeAvatar() async {
    if (_busy || DeviceProfile.isTv) return;
    final XFile? picked;
    try {
      // 先在本机缩到 1024 以内，上传更快；服务端再裁成正方形
      picked = await ImagePicker().pickImage(
          source: ImageSource.gallery,
          maxWidth: 1024,
          maxHeight: 1024,
          imageQuality: 90);
    } catch (e) {
      if (mounted) {
        showAppNotice(context,
            message: '打不开相册，请在系统设置里允许访问照片', kind: AppNoticeKind.error);
      }
      return;
    }
    if (picked == null || !mounted) return;
    await _run(() async {
      final bytes = await picked!.readAsBytes();
      if (bytes.length > 2 * 1024 * 1024) {
        throw ApiException('图片太大，请换一张');
      }
      await widget.account.uploadAvatar(bytes);
      if (mounted) {
        showAppNotice(context, message: '头像已更新', kind: AppNoticeKind.success);
      }
    });
  }

  Future<void> _changeNickname() async {
    final user = widget.account.user;
    if (user == null) return;
    final value = await showAppInputDialog(
      context,
      title: '修改昵称',
      message: '显示在广场上，每天最多改 3 次',
      hint: '2–12 个字，可以用中文',
      initialValue: user.nickname,
      maxLength: 12,
      confirmLabel: '保存',
    );
    final nickname = value?.trim();
    if (nickname == null || nickname == user.nickname || !mounted) return;
    if (nickname.characters.length < 2) {
      showAppNotice(context, message: '昵称至少 2 个字', kind: AppNoticeKind.error);
      return;
    }
    await _run(() async {
      await widget.account.updateNickname(nickname);
      if (mounted) {
        showAppNotice(context, message: '昵称已修改', kind: AppNoticeKind.success);
      }
    });
  }

  Future<void> _changePassword() async {
    final result = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => _ChangePasswordPage(account: widget.account),
    ));
    if (result == true && mounted) {
      showAppNotice(context,
          message: '密码已修改，其他设备需要重新登录', kind: AppNoticeKind.success);
    }
  }

  Future<void> _logout() async {
    final ok = await showAppConfirm(
      context,
      title: '退出登录',
      message: '退出后本机的播放记录和收藏会保留，但不再同步。',
      confirmLabel: '退出',
      destructive: true,
      autofocusCancel: DeviceProfile.usesFocusUi,
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    // 退出前把还没上传的改动同步上去；失败时让用户决定
    final synced = await widget.cloudSync?.syncNow() ?? true;
    if (!mounted) return;
    setState(() => _busy = false);
    if (!synced) {
      final force = await showAppConfirm(
        context,
        title: '还有改动没同步',
        message: '最近的播放记录或收藏改动还没传到云端。'
            '仍然退出的话，下次登录这个账号时会继续上传。',
        cancelLabel: '先不退出',
        confirmLabel: '仍然退出',
        destructive: true,
        autofocusCancel: DeviceProfile.usesFocusUi,
      );
      if (!force || !mounted) return;
    }
    await _run(widget.account.logout);
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.account.user;
    final sync = widget.cloudSync;
    final canPickAvatar = !DeviceProfile.isTv;
    return Scaffold(
      backgroundColor: AppColors.of(context).canvas,
      appBar: AppBar(
        backgroundColor: AppColors.of(context).canvas,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        title: Text('账号与安全',
            style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: AppColors.of(context).text)),
        centerTitle: true,
      ),
      body: user == null
          ? const SizedBox.shrink()
          : ListView(
              padding: const EdgeInsets.only(top: 4, bottom: 32),
              children: [
                _Group(children: [
                  _InfoRow(
                    title: '头像',
                    height: 80,
                    onTap: canPickAvatar && !_busy ? _changeAvatar : null,
                    trailing: _AvatarThumb(user: user, busy: _busy),
                  ),
                  _InfoRow(
                    title: '昵称',
                    value: user.nickname.isEmpty ? '未设置' : user.nickname,
                    onTap: _busy ? null : _changeNickname,
                  ),
                  _InfoRow(title: '用户名', value: user.username, last: true),
                ]),
                if (sync != null) ...[
                  const SizedBox(height: 10),
                  _Group(children: [
                    _InfoRow(
                      title: '云同步',
                      trailing: _SyncStatus(sync: sync),
                      onTap: _busy ? null : _syncNow,
                      last: true,
                    ),
                  ]),
                  const _Footnote('播放记录和收藏会自动同步，点一下可以立即同步'),
                ] else
                  const SizedBox(height: 10),
                _Group(children: [
                  _InfoRow(
                    title: '修改密码',
                    onTap: _busy ? null : _changePassword,
                    last: true,
                  ),
                ]),
                const SizedBox(height: 10),
                _Group(children: [
                  _PlainButtonRow(
                    label: '退出登录',
                    onTap: _busy ? null : _logout,
                  ),
                ]),
              ],
            ),
    );
  }
}

/// 一组白底的行
class _Group extends StatelessWidget {
  const _Group({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Material(
        color: AppColors.of(context).surface,
        child: Column(children: children),
      );
}

/// 组下方的灰色小字说明
class _Footnote extends StatelessWidget {
  const _Footnote(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 18),
        child: Text(text,
            style: TextStyle(
                fontSize: 12.5,
                height: 1.45,
                color: AppColors.of(context).secondary)),
      );
}

/// 一行：左边标题，右边灰色的值或自定义内容，可点时带箭头
class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.title,
    this.value,
    this.trailing,
    this.onTap,
    this.height = 54,
    this.last = false,
  });

  final String title;
  final String? value;
  final Widget? trailing;
  final VoidCallback? onTap;
  final double height;

  /// 最后一行下面不画分割线
  final bool last;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.only(left: 20),
        child: Container(
          height: height,
          padding: EdgeInsets.only(right: onTap == null ? 20 : 16),
          decoration: BoxDecoration(
            border: last
                ? null
                : Border(
                    bottom: BorderSide(
                        color: AppColors.of(context).stroke, width: 0.5)),
          ),
          child: Row(children: [
            Text(title,
                style: TextStyle(
                    fontSize: 15.5, color: AppColors.of(context).text)),
            const SizedBox(width: 16),
            Expanded(
              child: Align(
                alignment: Alignment.centerRight,
                child: trailing ??
                    (value == null
                        ? const SizedBox.shrink()
                        : Text(value!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 15,
                                color: AppColors.of(context).secondary))),
              ),
            ),
            if (onTap != null) ...[
              const SizedBox(width: 6),
              AppIcon('chevron_right',
                  color: AppColors.of(context).muted, size: 14),
            ],
          ]),
        ),
      ),
    );
  }
}

/// 居中的一行文字按钮（退出登录）
class _PlainButtonRow extends StatelessWidget {
  const _PlainButtonRow({required this.label, this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 54,
          width: double.infinity,
          child: Center(
            child: Text(label,
                style:
                    TextStyle(fontSize: 16, color: AppColors.of(context).text)),
          ),
        ),
      );
}

class _SyncStatus extends StatelessWidget {
  const _SyncStatus({required this.sync});

  final CloudSyncService sync;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: sync.syncing,
      builder: (_, syncing, __) => ValueListenableBuilder<DateTime?>(
        valueListenable: sync.lastSyncedAt,
        builder: (_, last, __) {
          if (syncing) {
            return Row(mainAxisSize: MainAxisSize.min, children: [
              SizedBox.square(
                dimension: 13,
                child: CircularProgressIndicator(
                    strokeWidth: 1.5, color: AppColors.of(context).secondary),
              ),
              SizedBox(width: 6),
              Text('正在同步',
                  style: TextStyle(
                      fontSize: 15, color: AppColors.of(context).secondary)),
            ]);
          }
          return Text(last == null ? '已开启' : _syncTimeText(last),
              style: TextStyle(
                  fontSize: 15, color: AppColors.of(context).secondary));
        },
      ),
    );
  }
}

String _syncTimeText(DateTime last) {
  final now = DateTime.now();
  final diff = now.difference(last);
  if (diff.inMinutes < 1) return '刚刚同步';
  String two(int v) => v.toString().padLeft(2, '0');
  final time = '${two(last.hour)}:${two(last.minute)}';
  final sameDay =
      now.year == last.year && now.month == last.month && now.day == last.day;
  return sameDay ? '$time 已同步' : '${last.month}月${last.day}日 已同步';
}

class _ChangePasswordPage extends StatefulWidget {
  const _ChangePasswordPage({required this.account});

  final AccountService account;

  @override
  State<_ChangePasswordPage> createState() => _ChangePasswordPageState();
}

class _ChangePasswordPageState extends State<_ChangePasswordPage> {
  final _old = TextEditingController();
  final _new = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _old.dispose();
    _new.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final error = _old.text.isEmpty
        ? '请输入当前密码'
        : validateAccountPassword(_new.text,
                username: widget.account.user?.username) ??
            (_new.text != _confirm.text ? '两次输入的新密码不一致' : null);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.account.changePassword(_old.text, _new.text);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => _error = accountErrorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.of(context).page,
      appBar: AppBar(
        backgroundColor: AppColors.of(context).surface,
        surfaceTintColor: Colors.transparent,
        title: const Text('修改密码'),
        centerTitle: true,
      ),
      body: AccountPageBody(children: [
        AccountTextField(
            controller: _old,
            label: '当前密码',
            obscure: true,
            autofocus: true,
            asciiOnly: true),
        AccountTextField(
            controller: _new,
            label: '新密码',
            hint: '8–32 位，包含字母和数字',
            obscure: true,
            asciiOnly: true),
        AccountTextField(
          controller: _confirm,
          label: '确认新密码',
          obscure: true,
          asciiOnly: true,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _submit(),
        ),
        AccountErrorText(_error),
        AccountPrimaryButton(label: '确认修改', busy: _busy, onPressed: _submit),
      ]),
    );
  }
}

/// 头像行右侧的小头像；上传中盖一层转圈
class _AvatarThumb extends StatelessWidget {
  const _AvatarThumb({required this.user, required this.busy});

  final AccountUser user;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: 56,
      child: Stack(children: [
        AccountAvatar(user: user, size: 56, square: true),
        if (busy)
          Positioned.fill(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(56 / 6.4),
              child: const ColoredBox(
                color: Color(0x66000000),
                child: Center(
                  child: SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  ),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}
