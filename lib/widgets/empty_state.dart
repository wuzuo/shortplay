import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// 没有数据时的空状态：插图 + 说明文字 + 可选按钮。插图来自 im 项目（776×504，按 3 倍图显示）。
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.caption,
    this.detail,
    this.actionLabel,
    this.onAction,
    this.compact = false,
  });

  final String caption;

  /// 标题下面一行更浅的补充说明
  final String? detail;
  final String? actionLabel;
  final VoidCallback? onAction;

  /// 嵌在页面一小块区域里时用小一号的插图
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final width = compact ? 160.0 : 776 / 3;
    return Padding(
      padding:
          EdgeInsets.symmetric(horizontal: 24, vertical: compact ? 16 : 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 深色模式下插画调暗一些，不刺眼（同 im）
          Opacity(
            opacity: AppColors.of(context).isDark ? 0.5 : 1,
            child: Image.asset(
              'assets/images/empty.webp',
              width: width,
              height: width * 504 / 776,
              fit: BoxFit.contain,
              excludeFromSemantics: true,
            ),
          ),
          SizedBox(height: compact ? 12 : 20),
          Text(
            caption,
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: compact ? 13 : 15,
                height: 1.5,
                color: AppColors.of(context).secondary),
          ),
          if (detail != null) ...[
            const SizedBox(height: 4),
            Text(detail!,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 13,
                    height: 1.5,
                    color: AppColors.of(context).muted)),
          ],
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 14),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.of(context).body,
                side: BorderSide(color: AppColors.of(context).stroke),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18)),
              ),
              onPressed: onAction,
              child: Text(actionLabel!),
            ),
          ],
        ],
      ),
    );
  }
}
