import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';
import '../app_icon.dart';
import 'emoji_catalog.dart';
import 'emoji_text.dart';

/// 评论输入条：输入框 + 表情按钮 + 发送；点表情按钮收起键盘、展开表情面板，
/// 再点输入框回到键盘（和微信 / im 一样）。
class CommentInputBar extends StatefulWidget {
  const CommentInputBar({
    super.key,
    required this.controller,
    required this.onSend,
    this.focusNode,
    this.hint = '说点什么…',
    this.busy = false,
    this.autofocus = false,
    this.maxLength = 300,
    this.trailing,
  });

  final TextEditingController controller;
  final VoidCallback onSend;
  final FocusNode? focusNode;
  final String hint;
  final bool busy;
  final bool autofocus;
  final int maxLength;

  /// 输入框里右侧的小按钮（比如「取消回复」）
  final Widget? trailing;

  @override
  State<CommentInputBar> createState() => _CommentInputBarState();
}

class _CommentInputBarState extends State<CommentInputBar> {
  late final FocusNode _focus = widget.focusNode ?? FocusNode();
  bool _emoji = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
    widget.controller.addListener(_onText);
  }

  @override
  void dispose() {
    _focus.removeListener(_onFocus);
    widget.controller.removeListener(_onText);
    if (widget.focusNode == null) _focus.dispose();
    super.dispose();
  }

  void _onFocus() {
    // 键盘弹出时收起表情面板
    if (_focus.hasFocus && _emoji) setState(() => _emoji = false);
  }

  void _onText() {
    if (mounted) setState(() {});
  }

  void _toggleEmoji() {
    if (_emoji) {
      setState(() => _emoji = false);
      _focus.requestFocus();
    } else {
      _focus.unfocus();
      setState(() => _emoji = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final canSend = widget.controller.text.trim().isNotEmpty && !widget.busy;
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(top: BorderSide(color: c.stroke, width: 0.5)),
      ),
      child: SafeArea(
        top: false,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(
                child: TextField(
                  controller: widget.controller,
                  focusNode: _focus,
                  autofocus: widget.autofocus,
                  maxLength: widget.maxLength,
                  minLines: 1,
                  maxLines: 4,
                  style: TextStyle(fontSize: 15, color: c.text),
                  onTap: () {
                    if (_emoji) setState(() => _emoji = false);
                  },
                  decoration: InputDecoration(
                    counterText: '',
                    hintText: widget.hint,
                    hintStyle: TextStyle(color: c.muted),
                    isDense: true,
                    filled: true,
                    fillColor: c.raised,
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(18),
                        borderSide: BorderSide.none),
                    suffixIcon: widget.trailing,
                  ),
                ),
              ),
              IconButton(
                tooltip: _emoji ? '键盘' : '表情',
                onPressed: _toggleEmoji,
                icon: AppIcon(_emoji ? 'o_keyboard' : 'o_smile',
                    size: 26, color: c.icon),
              ),
              SizedBox(
                height: 38,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: kBrandRed,
                    disabledBackgroundColor: kBrandRed.withAlpha(90),
                    disabledForegroundColor: Colors.white,
                    minimumSize: const Size(60, 38),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(19)),
                  ),
                  onPressed: canSend ? widget.onSend : null,
                  child: const Text('发送'),
                ),
              ),
            ]),
          ),
          if (_emoji)
            EmojiPanel(
              onPick: (name) => insertEmoji(widget.controller, name,
                  maxLength: widget.maxLength),
              onDelete: () => deleteBeforeCursor(widget.controller),
            ),
        ]),
      ),
    );
  }
}

/// 表情面板：8 列网格，右下角一个退格键
class EmojiPanel extends StatelessWidget {
  const EmojiPanel({super.key, required this.onPick, required this.onDelete});

  final ValueChanged<String> onPick;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      height: 260,
      color: c.raised,
      child: Stack(children: [
        GridView.builder(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 64),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 8, mainAxisSpacing: 6, crossAxisSpacing: 4),
          itemCount: appEmojis.length,
          itemBuilder: (_, i) {
            final e = appEmojis[i];
            return InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => onPick(e.name),
              child: Padding(
                padding: const EdgeInsets.all(5),
                child:
                    Image.asset(e.asset, semanticLabel: e.name, cacheWidth: 96),
              ),
            );
          },
        ),
        Positioned(
          right: 14,
          bottom: 14,
          child: Material(
            color: c.surface,
            borderRadius: BorderRadius.circular(8),
            elevation: 1,
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: onDelete,
              child: SizedBox(
                width: 54,
                height: 38,
                child: Center(
                    child: AppIcon('backspace', size: 22, color: c.icon)),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}
