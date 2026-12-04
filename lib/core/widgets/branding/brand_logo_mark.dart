// lib/core/widgets/branding/brand_logo_mark.dart
//
// 「月记」矢量品牌标识（与选定方案 1「星月珍珠 · 弯月女性形象」同源绘制）。
//
// 用途：
//   · 开屏轻过渡层（LaunchRevealOverlay）随 progress (0..1) 丝滑展开能量环、珍珠与星芒；
//   · 「我的」页顶部品牌徽章；
//   · 纯矢量 CustomPaint，零外部图片/Lottie 依赖，测试与真机表现完全一致。

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

class BrandLogoMark extends StatelessWidget {
  const BrandLogoMark({
    super.key,
    this.size = 96,
    this.progress = 1.0,
    this.color = Colors.white,
  });

  final double size;

  /// 动画展开进度 0.0–1.0（1.0 为完整静态态）。
  final double progress;

  final Color color;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _CrescentWomanMarkPainter(
            progress: progress.clamp(0.0, 1.0),
            color: color,
          ),
        ),
      ),
    );
  }
}

class _CrescentWomanMarkPainter extends CustomPainter {
  _CrescentWomanMarkPainter({
    required this.progress,
    required this.color,
  });

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final center = Offset(s * 0.5, s * 0.5);

    // 1) 柔和背光月晕
    canvas.drawCircle(
      center,
      s * 0.42 * progress,
      Paint()
        ..shader = ui.Gradient.radial(
          center,
          math.max(1.0, s * 0.42 * progress),
          [
            color.withValues(alpha: 0.22 * progress),
            color.withValues(alpha: 0.0),
          ],
        ),
    );

    // 2) 外围纤细星月能量环（随 progress 描边展开）
    final ringR = s * 0.42;
    final sweep = 1.66 * math.pi * progress;
    if (sweep > 0.01) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: ringR),
        -0.38,
        sweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = s * 0.026
          ..strokeCap = StrokeCap.round
          ..shader = ui.Gradient.sweep(
            center,
            [
              color.withValues(alpha: 0.88),
              color.withValues(alpha: 0.42),
              color.withValues(alpha: 0.92),
              color,
            ],
            const [0.0, 0.35, 0.75, 1.0],
          ),
      );
    }

    // 3) 弯月女性柔美侧面剪影 + 花瓣发丝层次
    final scale = 0.88 + 0.12 * progress;
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(scale);
    canvas.translate(-center.dx, -center.dy);

    final womanMoon = Path()
      ..moveTo(s * 0.49, s * 0.20)
      ..cubicTo(s * 0.27, s * 0.21, s * 0.16, s * 0.39, s * 0.19, s * 0.58)
      ..cubicTo(s * 0.22, s * 0.76, s * 0.40, s * 0.86, s * 0.60, s * 0.81)
      ..cubicTo(s * 0.69, s * 0.79, s * 0.77, s * 0.73, s * 0.81, s * 0.65)
      ..cubicTo(s * 0.72, s * 0.72, s * 0.59, s * 0.74, s * 0.48, s * 0.69)
      ..cubicTo(s * 0.41, s * 0.66, s * 0.38, s * 0.59, s * 0.40, s * 0.53)
      ..cubicTo(s * 0.41, s * 0.49, s * 0.45, s * 0.48, s * 0.49, s * 0.50)
      ..cubicTo(s * 0.53, s * 0.51, s * 0.55, s * 0.49, s * 0.56, s * 0.46)
      ..cubicTo(s * 0.57, s * 0.44, s * 0.59, s * 0.43, s * 0.61, s * 0.42)
      ..cubicTo(s * 0.58, s * 0.39, s * 0.57, s * 0.36, s * 0.58, s * 0.32)
      ..cubicTo(s * 0.60, s * 0.27, s * 0.56, s * 0.20, s * 0.49, s * 0.20)
      ..close();

    canvas.drawPath(
      womanMoon,
      Paint()..color = color.withValues(alpha: 0.35 + 0.65 * progress),
    );

    // 上层柔光花瓣发髻点缀，增加立体层次感
    final hairPetal = Path()
      ..moveTo(s * 0.50, s * 0.20)
      ..cubicTo(s * 0.32, s * 0.21, s * 0.23, s * 0.35, s * 0.24, s * 0.50)
      ..cubicTo(s * 0.33, s * 0.44, s * 0.47, s * 0.40, s * 0.55, s * 0.29)
      ..quadraticBezierTo(s * 0.56, s * 0.22, s * 0.50, s * 0.20)
      ..close();
    canvas.drawPath(
      hairPetal,
      Paint()..color = color.withValues(alpha: 0.45 * progress),
    );

    // 4) 下缘飘逸双丝带
    final ribbon1 = Path()
      ..moveTo(s * 0.16, s * 0.67)
      ..cubicTo(s * 0.32, s * 0.79, s * 0.56, s * 0.51, s * 0.84, s * 0.57);
    final ribbon2 = Path()
      ..moveTo(s * 0.19, s * 0.72)
      ..cubicTo(s * 0.36, s * 0.83, s * 0.59, s * 0.56, s * 0.82, s * 0.62);

    canvas.drawPath(
      ribbon1,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.024
        ..strokeCap = StrokeCap.round
        ..color = color.withValues(alpha: 0.86 * progress),
    );
    canvas.drawPath(
      ribbon2,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.015
        ..strokeCap = StrokeCap.round
        ..color = color.withValues(alpha: 0.58 * progress),
    );
    canvas.restore();

    // 5) 右上三颗立体珍珠周期节点 + 四角星芒
    final dotT = ((progress - 0.30) / 0.70).clamp(0.0, 1.0);
    if (dotT > 0) {
      const angles = [-1.18, -0.94, -0.70];
      final radii = [s * 0.025, s * 0.036, s * 0.029];
      for (var i = 0; i < 3; i++) {
        final c = Offset(
          center.dx + ringR * math.cos(angles[i]),
          center.dy + ringR * math.sin(angles[i]),
        );
        canvas.drawCircle(
          c,
          radii[i] * dotT,
          Paint()..color = color.withValues(alpha: dotT),
        );
      }

      _drawSparkle(canvas, Offset(s * 0.84, s * 0.70), s * 0.036 * dotT);
      _drawSparkle(canvas, Offset(s * 0.16, s * 0.60), s * 0.026 * dotT);
    }
  }

  void _drawSparkle(Canvas canvas, Offset c, double r) {
    if (r <= 0.2) return;
    final inner = r * 0.22;
    final path = Path()
      ..moveTo(c.dx, c.dy - r)
      ..quadraticBezierTo(c.dx + inner, c.dy - inner, c.dx + r, c.dy)
      ..quadraticBezierTo(c.dx + inner, c.dy + inner, c.dx, c.dy + r)
      ..quadraticBezierTo(c.dx - inner, c.dy + inner, c.dx - r, c.dy)
      ..quadraticBezierTo(c.dx - inner, c.dy - inner, c.dx, c.dy - r)
      ..close();
    canvas.drawPath(path, Paint()..color = color.withValues(alpha: 0.92));
  }

  @override
  bool shouldRepaint(covariant _CrescentWomanMarkPainter old) {
    return old.progress != progress || old.color != color;
  }
}
