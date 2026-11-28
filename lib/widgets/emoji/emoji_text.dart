import 'package:flutter/material.dart';

import 'emoji_catalog.dart';

final RegExp _token = RegExp(r'\[[^\[\]\n]{1,8}\]');

/// 把文字里的「[愉快]」换成表情图片，其余部分保持文字。
/// 认不出的方括号内容原样显示。
List<InlineSpan> emojiSpans(String text, {TextStyle? style, double? size}) {
  final spans = <InlineSpan>[];
  final side = size ?? ((style?.fontSize ?? 14) * 1.3);
  var last = 0;
  for (final match in _token.allMatches(text)) {
    final asset = appEmojiAssets[match.group(0)];
    if (asset == null) continue;
    if (match.start > last) {
      spans
          .add(TextSpan(text: text.substring(last, match.start), style: style));
    }
    spans.add(WidgetSpan(
      alignment: PlaceholderAlignment.middle,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 1),
        child: Image.asset(asset,
            width: side,
            height: side,
            semanticLabel: match.group(0),
            cacheWidth: (side * 3).round()),
      ),
    ));
    last = match.end;
  }
  if (last < text.length) {
    spans.add(TextSpan(text: text.substring(last), style: style));
  }
  return spans;
}

/// 文字里有没有表情
bool hasEmoji(String text) =>
    _token.allMatches(text).any((m) => appEmojiAssets.containsKey(m.group(0)));

/// 带表情的文字
class EmojiText extends StatelessWidget {
  const EmojiText(this.text,
      {super.key, this.style, this.maxLines, this.emojiSize});

  final String text;
  final TextStyle? style;
  final int? maxLines;
  final double? emojiSize;

  @override
  Widget build(BuildContext context) => Text.rich(
        TextSpan(children: emojiSpans(text, style: style, size: emojiSize)),
        style: style,
        maxLines: maxLines,
        overflow: maxLines == null ? null : TextOverflow.ellipsis,
      );
}

/// 退格：光标前是一个表情「[愉快]」时整个删掉，否则删一个字
void deleteBeforeCursor(TextEditingController controller) {
  final text = controller.text;
  final sel = controller.selection;
  final cursor = sel.isValid ? sel.start : text.length;
  final end = sel.isValid ? sel.end : cursor;
  if (end > cursor) {
    // 有选中的内容：直接删掉选中部分
    controller.value = TextEditingValue(
      text: text.replaceRange(cursor, end, ''),
      selection: TextSelection.collapsed(offset: cursor),
    );
    return;
  }
  if (cursor <= 0) return;
  for (final match in _token.allMatches(text)) {
    if (match.end == cursor && appEmojiAssets.containsKey(match.group(0))) {
      controller.value = TextEditingValue(
        text: text.replaceRange(match.start, match.end, ''),
        selection: TextSelection.collapsed(offset: match.start),
      );
      return;
    }
  }
  // 删一个完整的字（含 emoji 组合字符）
  var start = 0;
  for (final ch in text.characters) {
    final e = start + ch.length;
    if (e >= cursor) {
      controller.value = TextEditingValue(
        text: text.replaceRange(start, e, ''),
        selection: TextSelection.collapsed(offset: start),
      );
      return;
    }
    start = e;
  }
}

/// 在光标处插入一个表情；超过 [maxLength] 个字时不插入
void insertEmoji(TextEditingController controller, String name,
    {int? maxLength}) {
  final text = controller.text;
  if (maxLength != null && text.characters.length + name.length > maxLength) {
    return;
  }
  final sel = controller.selection;
  final start = sel.isValid ? sel.start : text.length;
  final end = sel.isValid ? sel.end : text.length;
  controller.value = TextEditingValue(
    text: text.replaceRange(start, end, name),
    selection: TextSelection.collapsed(offset: start + name.length),
  );
}
