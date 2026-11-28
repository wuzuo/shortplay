import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'app_icon.dart';

/// 统一的弹窗和底部菜单（微信 / iOS 风格）：
/// - [showAppConfirm] 确认框：标题居中，底部按钮左右平分，危险操作红字
/// - [showAppActionSheet] 底部操作菜单：居中的选项 + 单独的「取消」
/// - [showAppChoiceSheet] 底部单选：当前项打勾
/// - [showAppInputDialog] 带输入框的确认框（密码、昵称）
const Color _kDanger = kDangerRed;
const Color _kAccent = kBrandRed;

/// 确认框，返回是否点了确认
Future<bool> showAppConfirm(
  BuildContext context, {
  required String title,
  String? message,
  String confirmLabel = '确定',
  String cancelLabel = '取消',
  bool destructive = false,
  bool barrierDismissible = true,

  /// 电视 / 桌面上默认把焦点放在「取消」，避免遥控器一按就执行危险操作
  bool autofocusCancel = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: barrierDismissible,
    builder: (dialogContext) => _AppDialogFrame(
      title: title,
      message: message,
      actions: [
        _DialogAction(
            label: cancelLabel,
            autofocus: autofocusCancel,
            onTap: () => Navigator.of(dialogContext).pop(false)),
        _DialogAction(
            label: confirmLabel,
            color: destructive ? _kDanger : _kAccent,
            bold: true,
            onTap: () => Navigator.of(dialogContext).pop(true)),
      ],
    ),
  );
  return result ?? false;
}

/// 带输入框的确认框；取消返回 null
Future<String?> showAppInputDialog(
  BuildContext context, {
  required String title,
  String? message,
  String? hint,
  String initialValue = '',
  bool obscure = false,
  int? maxLength,
  String confirmLabel = '确定',
  bool destructive = false,
}) async {
  final controller = TextEditingController(text: initialValue);
  try {
    return await showDialog<String>(
      context: context,
      builder: (dialogContext) => _AppDialogFrame(
        title: title,
        message: message,
        content: Builder(builder: (context) {
          final c = AppColors.of(context);
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 18),
            child: TextField(
              controller: controller,
              autofocus: true,
              obscureText: obscure,
              maxLength: maxLength,
              style: TextStyle(fontSize: 15.5, color: c.text),
              onSubmitted: (v) => Navigator.of(dialogContext).pop(v),
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: TextStyle(color: c.muted),
                counterText: '',
                isDense: true,
                filled: true,
                fillColor: c.raised,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide.none),
              ),
            ),
          );
        }),
        actions: [
          _DialogAction(
              label: '取消', onTap: () => Navigator.of(dialogContext).pop()),
          _DialogAction(
              label: confirmLabel,
              color: destructive ? _kDanger : _kAccent,
              bold: true,
              onTap: () => Navigator.of(dialogContext).pop(controller.text)),
        ],
      ),
    );
  } finally {
    controller.dispose();
  }
}

/// 底部菜单里的一项
class AppSheetAction<T> {
  const AppSheetAction(this.label, this.value,
      {this.destructive = false, this.subtitle});

  final String label;
  final T value;
  final bool destructive;
  final String? subtitle;
}

/// 底部操作菜单：选项居中排列，最下面单独一个「取消」；取消返回 null
Future<T?> showAppActionSheet<T>(
  BuildContext context, {
  String? title,
  required List<AppSheetAction<T>> actions,
}) {
  return showModalBottomSheet<T>(
    context: context,
    backgroundColor: Colors.transparent,
    elevation: 0,
    builder: (sheetContext) {
      final c = AppColors.of(sheetContext);
      return _SheetFrame(
        children: [
          if (title != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 14),
              child: Text(title,
                  textAlign: TextAlign.center,
                  style:
                      TextStyle(fontSize: 13, height: 1.5, color: c.secondary)),
            ),
          for (var i = 0; i < actions.length; i++) ...[
            if (i > 0 || title != null)
              Divider(height: 0.5, thickness: 0.5, color: c.stroke),
            _SheetRow(
              onTap: () => Navigator.of(sheetContext).pop(actions[i].value),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(actions[i].label,
                    style: TextStyle(
                        fontSize: 16.5,
                        color: actions[i].destructive ? _kDanger : c.text)),
                if (actions[i].subtitle != null) ...[
                  const SizedBox(height: 3),
                  Text(actions[i].subtitle!,
                      style: TextStyle(fontSize: 12, color: c.secondary)),
                ],
              ]),
            ),
          ],
        ],
        onCancel: () => Navigator.of(sheetContext).pop(),
      );
    },
  );
}

/// 底部单选：当前选中的一项后面打勾；取消返回 null
Future<T?> showAppChoiceSheet<T>(
  BuildContext context, {
  required String title,
  String? message,
  required List<AppSheetAction<T>> options,
  T? selected,
}) {
  return showModalBottomSheet<T>(
    context: context,
    backgroundColor: Colors.transparent,
    elevation: 0,
    isScrollControlled: true,
    builder: (sheetContext) {
      final c = AppColors.of(sheetContext);
      return _SheetFrame(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 18, 24, 14),
            child: Column(children: [
              Text(title,
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: c.text)),
              if (message != null) ...[
                const SizedBox(height: 6),
                Text(message,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 12.5, height: 1.5, color: c.secondary)),
              ],
            ]),
          ),
          for (final option in options) ...[
            Divider(height: 0.5, thickness: 0.5, color: c.stroke),
            _SheetRow(
              onTap: () => Navigator.of(sheetContext).pop(option.value),
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Row(children: [
                  Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(option.label,
                              style: TextStyle(
                                  fontSize: 16,
                                  color: option.value == selected
                                      ? _kAccent
                                      : c.text)),
                          if (option.subtitle != null) ...[
                            const SizedBox(height: 3),
                            Text(option.subtitle!,
                                style: TextStyle(
                                    fontSize: 12, color: c.secondary)),
                          ],
                        ]),
                  ),
                  if (option.value == selected)
                    const AppIcon('check', size: 18, color: _kAccent),
                ]),
              ),
            ),
          ],
        ],
        onCancel: () => Navigator.of(sheetContext).pop(),
      );
    },
  );
}

// ---------- 内部组件 ----------

class _AppDialogFrame extends StatelessWidget {
  const _AppDialogFrame({
    required this.title,
    this.message,
    this.content,
    required this.actions,
  });

  final String title;
  final String? message;
  final Widget? content;
  final List<_DialogAction> actions;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Dialog(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 48),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 320),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
                24, 24, 24, message == null && content == null ? 22 : 8),
            child: Text(title,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 17, fontWeight: FontWeight.w600, color: c.text)),
          ),
          if (message != null)
            Padding(
              padding:
                  EdgeInsets.fromLTRB(24, 0, 24, content == null ? 22 : 14),
              child: Text(message!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 14.5, height: 1.55, color: c.secondary)),
            ),
          if (content != null) content!,
          Divider(height: 0.5, thickness: 0.5, color: c.stroke),
          SizedBox(
            height: 52,
            child: Row(children: [
              for (var i = 0; i < actions.length; i++) ...[
                if (i > 0)
                  VerticalDivider(width: 0.5, thickness: 0.5, color: c.stroke),
                Expanded(child: actions[i]),
              ],
            ]),
          ),
        ]),
      ),
    );
  }
}

class _DialogAction extends StatelessWidget {
  const _DialogAction(
      {required this.label,
      required this.onTap,
      this.color,
      this.bold = false,
      this.autofocus = false});

  final String label;
  final VoidCallback onTap;

  /// 不传时用正文色
  final Color? color;
  final bool bold;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => InkWell(
        autofocus: autofocus,
        onTap: onTap,
        child: Center(
          child: Text(label,
              style: TextStyle(
                  fontSize: 16.5,
                  color: color ?? AppColors.of(context).text,
                  fontWeight: bold ? FontWeight.w600 : FontWeight.w400)),
        ),
      );
}

/// 底部菜单外框：白色圆角顶部 + 灰色间隔 + 「取消」
class _SheetFrame extends StatelessWidget {
  const _SheetFrame({required this.children, required this.onCancel});

  final List<Widget> children;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.sizeOf(context).height * 0.8;
    final c = AppColors.of(context);
    return Container(
      constraints: BoxConstraints(maxHeight: maxHeight),
      decoration: BoxDecoration(
        color: c.canvas,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
      ),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Flexible(
            child: ColoredBox(
              color: c.surface,
              child: SingleChildScrollView(
                child:
                    Column(mainAxisSize: MainAxisSize.min, children: children),
              ),
            ),
          ),
          const SizedBox(height: 8),
          ColoredBox(
            color: c.surface,
            child: _SheetRow(
              onTap: onCancel,
              child:
                  Text('取消', style: TextStyle(fontSize: 16.5, color: c.text)),
            ),
          ),
        ]),
      ),
    );
  }
}

class _SheetRow extends StatelessWidget {
  const _SheetRow(
      {required this.child,
      required this.onTap,
      this.alignment = Alignment.center});

  final Widget child;
  final VoidCallback onTap;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          alignment: alignment,
          padding: const EdgeInsets.symmetric(vertical: 10),
          width: double.infinity,
          child: child,
        ),
      );
}
