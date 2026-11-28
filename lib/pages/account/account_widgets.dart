import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';
import 'package:flutter/services.dart';

import '../../widgets/app_icon.dart';

import '../../services/api_client.dart' show ApiException;

/// 账号页面通用的输入框、按钮和错误文案。
const Color accountAccent = Color(0xFFFF2442);

/// 关闭当前页面。登录成功后可能已经弹出了「换账号」的选择框，
/// 这时不能用 pop（会关掉选择框），只移除本页面。
void closeAccountRoute(BuildContext context) {
  final route = ModalRoute.of(context);
  if (route == null) return;
  if (route.isCurrent) {
    Navigator.of(context).pop();
  } else {
    Navigator.of(context).removeRoute(route);
  }
}

String accountErrorText(Object error) =>
    error is ApiException ? error.message : '操作失败，请稍后重试';

/// 一行输入：左边固定宽度的标题，右边输入框，下面一条细线（聚焦时变红）。
/// 密码框右侧带「显示 / 隐藏」按钮。
class AccountTextField extends StatefulWidget {
  const AccountTextField({
    super.key,
    required this.controller,
    required this.label,
    this.hint,
    this.obscure = false,
    this.autofocus = false,
    this.asciiOnly = false,
    this.textInputAction = TextInputAction.next,
    this.onSubmitted,
    this.autofillHints,
  });

  final TextEditingController controller;
  final String label;
  final String? hint;
  final bool obscure;
  final bool autofocus;

  /// 只能输入英文字母、数字和英文符号（用户名、密码）
  final bool asciiOnly;
  final TextInputAction textInputAction;
  final ValueChanged<String>? onSubmitted;
  final Iterable<String>? autofillHints;

  @override
  State<AccountTextField> createState() => _AccountTextFieldState();
}

class _AccountTextFieldState extends State<AccountTextField> {
  final _focus = FocusNode();
  late bool _hidden = widget.obscure;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onChanged);
    widget.controller.addListener(_onChanged);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onChanged);
    _focus.dispose();
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final focused = _focus.hasFocus;
    final hasText = widget.controller.text.isNotEmpty;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      height: 56,
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: focused ? accountAccent : c.stroke,
            width: focused ? 1 : 0.5,
          ),
        ),
      ),
      child: Row(children: [
        SizedBox(
          // 最长的标题是「确认新密码」（5 个字），留出和输入框之间的空隙
          width: 96,
          child:
              Text(widget.label, style: TextStyle(fontSize: 16, color: c.text)),
        ),
        Expanded(
          child: TextField(
            controller: widget.controller,
            focusNode: _focus,
            autofocus: widget.autofocus,
            obscureText: _hidden,
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: widget.textInputAction,
            onSubmitted: widget.onSubmitted,
            autofillHints: widget.autofillHints,
            cursorColor: accountAccent,
            style: TextStyle(fontSize: 16, color: c.text),
            keyboardType: widget.obscure
                ? TextInputType.visiblePassword
                : TextInputType.text,
            inputFormatters: widget.asciiOnly
                ? [FilteringTextInputFormatter.allow(RegExp(r'[\x21-\x7e]'))]
                : null,
            decoration: InputDecoration(
              hintText: widget.hint ?? '请输入${widget.label}',
              hintStyle: TextStyle(fontSize: 15, color: c.muted),
              border: InputBorder.none,
              isDense: true,
              contentPadding: EdgeInsets.zero,
            ),
          ),
        ),
        // 有内容时：密码框显示「眼睛」，普通框显示「清空」
        if (hasText && widget.obscure)
          _FieldIcon(
            icon: _hidden ? 'o_eye_off' : 'o_eye',
            tooltip: _hidden ? '显示密码' : '隐藏密码',
            onTap: () => setState(() => _hidden = !_hidden),
          )
        else if (hasText && focused)
          _FieldIcon(
            icon: 'close',
            tooltip: '清空',
            size: 16,
            onTap: widget.controller.clear,
          ),
      ]),
    );
  }
}

class _FieldIcon extends StatelessWidget {
  const _FieldIcon(
      {required this.icon,
      required this.tooltip,
      required this.onTap,
      this.size = 20});

  final String icon;
  final String tooltip;
  final VoidCallback onTap;
  final double size;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: SizedBox(
            width: 40,
            height: 40,
            child: Center(
              child: AppIcon(icon,
                  size: size, color: AppColors.of(context).secondary),
            ),
          ),
        ),
      );
}

/// 主按钮：红底白字，圆角 8；[enabled] 为 false 时变淡且不能点
class AccountPrimaryButton extends StatelessWidget {
  const AccountPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
    this.enabled = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final active = enabled && !busy;
    return SizedBox(
      height: 48,
      width: double.infinity,
      child: FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: accountAccent,
          disabledBackgroundColor: accountAccent.withAlpha(busy ? 255 : 90),
          foregroundColor: Colors.white,
          disabledForegroundColor: Colors.white.withAlpha(busy ? 255 : 220),
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        onPressed: active ? onPressed : null,
        child: busy
            ? const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: Colors.white))
            : Text(label,
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
      ),
    );
  }
}

class AccountErrorText extends StatelessWidget {
  const AccountErrorText(this.message, {super.key});

  final String? message;

  @override
  Widget build(BuildContext context) {
    final text = message;
    return AnimatedSize(
      duration: const Duration(milliseconds: 160),
      alignment: Alignment.topLeft,
      child: text == null
          ? const SizedBox(width: double.infinity, height: 28)
          : Padding(
              padding: const EdgeInsets.fromLTRB(0, 12, 0, 16),
              child:
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Padding(
                  padding: EdgeInsets.only(top: 1, right: 6),
                  child: AppIcon('alert', size: 15, color: kDangerRed),
                ),
                Expanded(
                  child: Text(text,
                      style: const TextStyle(
                          color: kDangerRed, fontSize: 13.5, height: 1.4)),
                ),
              ]),
            ),
    );
  }
}

/// 页面内容限宽居中，电视和平板上不会拉得太宽
class AccountPageBody extends StatelessWidget {
  const AccountPageBody({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(28, 8, 28, 32),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            children: children,
          ),
        ),
      ),
    );
  }
}
