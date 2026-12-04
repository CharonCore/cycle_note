// lib/features/trends/widgets/trend_line_chart.dart
//
// 通用单序列折线图（2026-12 交互与视觉升级）：
//   · 平滑三次贝塞尔曲线 + 纵向淡渐变面积填充
//   · 支持水平虚线参考线（平均周期 / 每日预算 / 参考均值）
//   · 支持点击或横向拖动查值（Scrubbing Tooltip + 竖向虚线 + 触觉反馈）
//   · 保留三条防崩纪律：空序列不画、单点画标记不崩、极值撑 15% 跨度不压扁
//   · 保留完整 Semantics（图名 + 数据摘要）

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme/app_tokens.dart';

/// 折线图的数据点。[label] 用于无障碍摘要与查值气泡（如 "11-20"）。
class TrendDatum {
  const TrendDatum({required this.value, this.label});
  final double value;
  final String? label;
}

class TrendLineChart extends StatefulWidget {
  const TrendLineChart({
    super.key,
    required this.data,
    required this.unit,
    required this.semanticName,
    this.height = 210,
    this.valueFormatter,
    this.lineColor,
    this.referenceValue,
    this.referenceLabel,
    this.animate = true,
  });

  final List<TrendDatum> data;

  /// 数值单位，用于轴标签、查值气泡与无障碍摘要（kcal / kg / 天）。
  final String unit;

  /// 无障碍朗读里的图名（如 "体重趋势图"）。
  final String semanticName;

  /// 数值格式化（轴标签用）。默认保留整数。
  final String Function(double)? valueFormatter;

  final double height;
  final Color? lineColor;

  /// 可选水平虚线参考值（例如每日预算或平均周期）。
  final double? referenceValue;
  final String? referenceLabel;

  final bool animate;

  @override
  State<TrendLineChart> createState() => _TrendLineChartState();
}

class _TrendLineChartState extends State<TrendLineChart> {
  int? _selectedIndex;

  String _fmt(double v) => widget.valueFormatter?.call(v) ?? v.round().toString();

  @override
  void didUpdateWidget(covariant TrendLineChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.data != widget.data) {
      _selectedIndex = null;
    }
  }

  void _updateSelection(Offset localPos, double width) {
    final n = widget.data.length;
    if (n == 0) return;
    const leftPad = _LinePainter.leftPad;
    const rightPad = _LinePainter.rightPad;
    final plotWidth = math.max(1.0, width - leftPad - rightPad);

    final int nextIndex;
    if (n == 1) {
      nextIndex = 0;
    } else {
      final ratio = ((localPos.dx - leftPad) / plotWidth).clamp(0.0, 1.0);
      nextIndex = (ratio * (n - 1)).round().clamp(0, n - 1);
    }

    if (nextIndex != _selectedIndex) {
      HapticFeedback.selectionClick();
      setState(() => _selectedIndex = nextIndex);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (widget.data.isEmpty) return SizedBox(height: widget.height);

    final effectiveColor = widget.lineColor ?? scheme.primary;
    final selected = (_selectedIndex != null && _selectedIndex! < widget.data.length)
        ? widget.data[_selectedIndex!]
        : null;

    return Semantics(
      label: widget.semanticName,
      value: _semanticSummary,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 顶部查值反馈条（固定高度 24，点选/拖动时无跳动）
          SizedBox(
            height: 24,
            child: AnimatedSwitcher(
              duration: AppTokens.durFast,
              child: selected != null
                  ? Align(
                      key: ValueKey(_selectedIndex),
                      alignment: Alignment.centerLeft,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppTokens.spaceS + 2,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: effectiveColor.withAlpha(24),
                          borderRadius: AppTokens.borderPill,
                        ),
                        child: Text(
                          '${selected.label != null ? '${selected.label} · ' : ''}'
                          '${_fmt(selected.value)} ${widget.unit}',
                          style: AppTokens.caption.copyWith(
                            color: effectiveColor,
                            fontWeight: FontWeight.w700,
                            fontFeatures: AppTokens.tabularFigures,
                          ),
                        ),
                      ),
                    )
                  : Align(
                      key: const ValueKey('hint'),
                      alignment: Alignment.centerLeft,
                      child: Text(
                        widget.referenceLabel != null &&
                                widget.referenceValue != null
                            ? '${widget.referenceLabel} ${_fmt(widget.referenceValue!)} ${widget.unit} · 点按曲线查明细'
                            : '点按或拖动曲线查看具体日期数值',
                        style: AppTokens.chartAxis.copyWith(
                          color: scheme.onSurface.withAlpha(110),
                        ),
                      ),
                    ),
            ),
          ),
          const SizedBox(height: AppTokens.spaceXs),
          LayoutBuilder(
            builder: (context, constraints) {
              final chartWidth = constraints.maxWidth;
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (d) => _updateSelection(d.localPosition, chartWidth),
                onHorizontalDragStart: (d) =>
                    _updateSelection(d.localPosition, chartWidth),
                onHorizontalDragUpdate: (d) =>
                    _updateSelection(d.localPosition, chartWidth),
                onHorizontalDragEnd: (_) => setState(() => _selectedIndex = null),
                child: RepaintBoundary(
                  child: SizedBox(
                    width: double.infinity,
                    height: widget.height - 28,
                    child: widget.animate
                        ? TweenAnimationBuilder<double>(
                            key: ValueKey('${widget.semanticName}-${widget.data.length}'),
                            tween: Tween<double>(begin: 0, end: 1),
                            duration: const Duration(milliseconds: 320),
                            curve: AppTokens.curve,
                            builder: (context, t, _) => _buildCanvas(
                              scheme: scheme,
                              lineColor: effectiveColor,
                              progress: t,
                            ),
                          )
                        : _buildCanvas(
                            scheme: scheme,
                            lineColor: effectiveColor,
                            progress: 1.0,
                          ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildCanvas({
    required ColorScheme scheme,
    required Color lineColor,
    required double progress,
  }) {
    return CustomPaint(
      size: Size.infinite,
      painter: _LinePainter(
        data: widget.data,
        lineColor: lineColor,
        gridColor: scheme.onSurface.withAlpha(18),
        labelColor: scheme.onSurface.withAlpha(125),
        surfaceColor: scheme.surface,
        format: _fmt,
        unit: widget.unit,
        referenceValue: widget.referenceValue,
        selectedIndex: _selectedIndex,
        progress: progress,
      ),
    );
  }

  String get _semanticSummary {
    final values = widget.data.map((d) => d.value).toList();
    final avg = values.fold(0.0, (s, v) => s + v) / values.length;
    final first = values.first;
    final last = values.last;
    final diff = last - first;
    final dir = diff.abs() < 0.01 ? '持平' : (diff < 0 ? '下降' : '上升');
    return '共 ${widget.data.length} 条，'
        '${_fmt(first)} 到 ${_fmt(last)} ${widget.unit}，$dir '
        '${_fmt(diff.abs())} ${widget.unit}，平均 ${_fmt(avg)} ${widget.unit}';
  }
}

class _LinePainter extends CustomPainter {
  _LinePainter({
    required this.data,
    required this.lineColor,
    required this.gridColor,
    required this.labelColor,
    required this.surfaceColor,
    required this.format,
    required this.unit,
    required this.progress,
    this.referenceValue,
    this.selectedIndex,
  });

  final List<TrendDatum> data;
  final Color lineColor;
  final Color gridColor;
  final Color labelColor;
  final Color surfaceColor;
  final String Function(double) format;
  final String unit;
  final double progress;
  final double? referenceValue;
  final int? selectedIndex;

  static const double leftPad = 42;
  static const double rightPad = 10;
  static const double topPad = 10;
  static const double bottomPad = 22;

  @override
  void paint(Canvas canvas, Size size) {
    if (data.isEmpty) return;
    final n = data.length;

    final plot = Rect.fromLTWH(
      leftPad,
      topPad,
      math.max(0, size.width - leftPad - rightPad),
      math.max(0, size.height - topPad - bottomPad),
    );
    if (plot.width <= 0 || plot.height <= 0) return;

    // Y 轴：至少撑出 15% 跨度 + 10% 上下边距，纳入参考线范围
    var lo = data.map((d) => d.value).reduce(math.min);
    var hi = data.map((d) => d.value).reduce(math.max);
    if (referenceValue != null) {
      lo = math.min(lo, referenceValue!);
      hi = math.max(hi, referenceValue!);
    }
    if (n == 1 && lo == hi) {
      lo -= 1;
      hi += 1;
    } else if (hi - lo < (hi + lo).abs() * 0.15 + 0.01) {
      final mid = (hi + lo) / 2;
      final span = math.max((hi + lo).abs() * 0.15, 1.0);
      lo = mid - span;
      hi = mid + span;
    }
    final padY = (hi - lo) * 0.1;
    lo -= padY;
    hi += padY;

    Offset pos(int i, double v) => Offset(
          n == 1 ? plot.center.dx : plot.left + plot.width * i / (n - 1),
          plot.bottom - plot.height * ((v - lo) / (hi - lo)),
        );

    final pts = [for (var i = 0; i < n; i++) pos(i, data[i].value)];

    // 1) 水平网格 + 轴标签
    final gridPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = gridColor;
    for (var i = 0; i < 3; i++) {
      final t = i / 2;
      final y = plot.top + plot.height * t;
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), gridPaint);
      _drawLabel(
        canvas,
        format(hi - (hi - lo) * t),
        Offset(leftPad - 4, y),
        alignRight: true,
      );
    }

    // 2) 可选水平虚线参考线
    if (referenceValue != null) {
      final refY =
          plot.bottom - plot.height * ((referenceValue! - lo) / (hi - lo));
      if (refY >= plot.top && refY <= plot.bottom) {
        _drawDashedLine(
          canvas,
          Offset(plot.left, refY),
          Offset(plot.right, refY),
          lineColor.withAlpha(95),
          dash: 5,
          gap: 4,
        );
      }
    }

    // 3) 平滑曲线 + 柔和渐变面积填充（按 progress 从左向右展开）
    if (n >= 2) {
      final linePath = _buildSmoothPath(pts);
      final areaPath = Path.from(linePath)
        ..lineTo(pts.last.dx, plot.bottom)
        ..lineTo(pts.first.dx, plot.bottom)
        ..close();

      canvas.save();
      canvas.clipRect(
        Rect.fromLTWH(
          plot.left - 4,
          plot.top - 6,
          (plot.width + 8) * progress,
          plot.height + 12,
        ),
      );

      canvas.drawPath(
        areaPath,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(0, plot.top),
            Offset(0, plot.bottom),
            [lineColor.withAlpha(54), lineColor.withAlpha(0)],
          ),
      );

      canvas.drawPath(
        linePath,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = lineColor,
      );
      canvas.restore();
    }

    // 4) 选中点竖向虚线指示器
    if (selectedIndex != null && selectedIndex! < n) {
      final sp = pts[selectedIndex!];
      _drawDashedLine(
        canvas,
        Offset(sp.dx, plot.top),
        Offset(sp.dx, plot.bottom),
        lineColor.withAlpha(115),
        dash: 3,
        gap: 3,
      );
    }

    // 5) 数据点与最新/选中点高亮
    final dotPaint = Paint()..color = lineColor.withAlpha(140);
    for (var i = 0; i < n; i++) {
      if (n <= 16 || i == n - 1 || i == selectedIndex) {
        canvas.drawCircle(pts[i], 2.5, dotPaint);
      }
    }

    final focusIdx = selectedIndex ?? (n - 1);
    final focusPos = pts[focusIdx];
    canvas.drawCircle(focusPos, 8.5, Paint()..color = lineColor.withAlpha(36));
    canvas.drawCircle(focusPos, 4.5, Paint()..color = lineColor);
    canvas.drawCircle(
      focusPos,
      4.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = surfaceColor,
    );

    // 6) 首尾 X 标签
    if (n >= 2 && data.first.label != null) {
      _drawLabel(canvas, data.first.label!, Offset(plot.left, size.height - 16));
    }
    if (data.last.label != null) {
      _drawLabel(
        canvas,
        data.last.label!,
        Offset(plot.right - 38, size.height - 16),
      );
    }
  }

  /// 生成自然平滑的水平切线三次贝塞尔路径（防过冲、不超出极值）。
  static Path _buildSmoothPath(List<Offset> pts) {
    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (var i = 0; i < pts.length - 1; i++) {
      final p0 = pts[i];
      final p1 = pts[i + 1];
      final midX = (p0.dx + p1.dx) / 2;
      path.cubicTo(midX, p0.dy, midX, p1.dy, p1.dx, p1.dy);
    }
    return path;
  }

  static void _drawDashedLine(
    Canvas canvas,
    Offset start,
    Offset end,
    Color color, {
    required double dash,
    required double gap,
  }) {
    final total = (end - start).distance;
    if (total <= 0) return;
    final dir = (end - start) / total;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = color;
    var dist = 0.0;
    while (dist < total) {
      final next = math.min(dist + dash, total);
      canvas.drawLine(start + dir * dist, start + dir * next, paint);
      dist += dash + gap;
    }
  }

  void _drawLabel(
    Canvas canvas,
    String text,
    Offset anchor, {
    bool alignRight = false,
  }) {
    final builder = ui.ParagraphBuilder(
      ui.ParagraphStyle(
        fontSize: 10,
        textAlign: alignRight ? TextAlign.right : TextAlign.left,
      ),
    )
      ..pushStyle(ui.TextStyle(color: labelColor, fontSize: 10))
      ..addText(text);
    final p = builder.build()..layout(const ui.ParagraphConstraints(width: 38));
    canvas.drawParagraph(
      p,
      Offset(alignRight ? anchor.dx - 38 : anchor.dx, anchor.dy - 6),
    );
  }

  @override
  bool shouldRepaint(covariant _LinePainter old) {
    return old.data != data ||
        old.lineColor != lineColor ||
        old.gridColor != gridColor ||
        old.labelColor != labelColor ||
        old.surfaceColor != surfaceColor ||
        old.referenceValue != referenceValue ||
        old.selectedIndex != selectedIndex ||
        old.progress != progress;
  }
}
