import 'package:flutter/material.dart';

/// 没有头像时的默认头像：浅灰底 + 灰色人像（和 im 的默认头像一样，用代码画，不需要图片）。
/// 外面套 ClipOval / ClipRRect 决定圆形还是圆角方形。
class DefaultAvatar extends StatelessWidget {
  const DefaultAvatar({super.key});

  @override
  Widget build(BuildContext context) =>
      const CustomPaint(painter: _DefaultAvatarPainter(), size: Size.infinite);
}

class _DefaultAvatarPainter extends CustomPainter {
  const _DefaultAvatarPainter();

  /// 人像轮廓，坐标按 300×300 画布
  static final Path person = Path()
    ..moveTo(50.00, 229.50)
    ..lineTo(50.16, 226.50)
    ..lineTo(51.11, 222.50)
    ..lineTo(52.31, 219.50)
    ..lineTo(54.91, 215.50)
    ..lineTo(57.72, 212.50)
    ..lineTo(60.50, 210.11)
    ..lineTo(63.50, 208.21)
    ..lineTo(98.50, 192.82)
    ..lineTo(99.50, 192.16)
    ..lineTo(106.50, 189.07)
    ..lineTo(108.50, 188.61)
    ..lineTo(115.50, 185.69)
    ..lineTo(118.50, 183.96)
    ..lineTo(120.93, 181.50)
    ..lineTo(121.82, 178.50)
    ..lineTo(122.00, 175.50)
    ..lineTo(121.72, 172.50)
    ..lineTo(120.88, 169.50)
    ..lineTo(109.16, 150.50)
    ..lineTo(104.07, 140.50)
    ..lineTo(100.21, 130.50)
    ..lineTo(98.21, 122.50)
    ..lineTo(97.82, 118.50)
    ..lineTo(97.82, 110.50)
    ..lineTo(98.46, 103.50)
    ..lineTo(100.11, 95.50)
    ..lineTo(102.31, 88.50)
    ..lineTo(106.46, 79.50)
    ..lineTo(110.11, 73.50)
    ..lineTo(113.08, 69.50)
    ..lineTo(118.91, 63.50)
    ..lineTo(125.50, 58.31)
    ..lineTo(129.50, 56.00)
    ..lineTo(133.50, 54.16)
    ..lineTo(139.50, 52.16)
    ..lineTo(143.50, 51.61)
    ..lineTo(144.50, 51.21)
    ..lineTo(154.50, 51.16)
    ..lineTo(160.50, 52.31)
    ..lineTo(166.50, 54.31)
    ..lineTo(170.50, 56.21)
    ..lineTo(175.50, 59.31)
    ..lineTo(180.50, 63.31)
    ..lineTo(186.50, 69.74)
    ..lineTo(190.69, 75.50)
    ..lineTo(192.54, 78.50)
    ..lineTo(195.54, 84.50)
    ..lineTo(197.93, 90.50)
    ..lineTo(199.69, 96.50)
    ..lineTo(200.89, 102.50)
    ..lineTo(201.79, 109.50)
    ..lineTo(201.84, 118.50)
    ..lineTo(201.18, 121.50)
    ..lineTo(200.84, 124.50)
    ..lineTo(199.79, 128.50)
    ..lineTo(196.79, 136.50)
    ..lineTo(194.93, 140.50)
    ..lineTo(188.79, 151.50)
    ..lineTo(180.18, 164.50)
    ..lineTo(177.93, 168.50)
    ..lineTo(177.12, 170.50)
    ..lineTo(176.18, 174.50)
    ..lineTo(176.18, 180.50)
    ..lineTo(177.09, 182.50)
    ..lineTo(178.50, 183.88)
    ..lineTo(185.50, 187.93)
    ..lineTo(234.50, 207.07)
    ..lineTo(238.50, 209.16)
    ..lineTo(242.50, 212.31)
    ..lineTo(245.50, 215.93)
    ..lineTo(247.69, 219.50)
    ..lineTo(248.89, 222.50)
    ..lineTo(249.84, 226.50)
    ..lineTo(250.00, 229.50)
    ..lineTo(249.84, 235.50)
    ..lineTo(248.89, 239.50)
    ..lineTo(246.84, 243.50)
    ..lineTo(243.50, 246.89)
    ..lineTo(240.50, 248.69)
    ..lineTo(237.50, 249.97)
    ..lineTo(234.50, 250.69)
    ..lineTo(231.50, 251.00)
    ..lineTo(66.50, 250.84)
    ..lineTo(62.50, 249.97)
    ..lineTo(59.50, 248.69)
    ..lineTo(56.50, 246.89)
    ..lineTo(53.16, 243.50)
    ..lineTo(51.11, 239.50)
    ..lineTo(50.61, 237.50)
    ..lineTo(50.16, 235.50)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 300, size.height / 300);
    canvas.drawRect(const Rect.fromLTWH(0, 0, 300, 300),
        Paint()..color = const Color(0xFFEEEEEE));
    canvas.drawPath(person, Paint()..color = const Color(0xFFBCBCBC));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_DefaultAvatarPainter oldDelegate) => false;
}
