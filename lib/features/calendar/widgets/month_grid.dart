// lib/features/calendar/widgets/month_grid.dart
//
// 月历网格。**纯展示组件**：阶段判定通过 phaseOfDay 回调注入，
// 组件本身不碰 Provider / 数据库（AGENTS.md §3）。
//
// 2026-12 视觉升级：
//   · 连续已记录经期 / 易孕期增加柔和横向连接带，一眼看清持续天数；
//   · 预测经期使用真·虚线圆环（_DashedCirclePainter），与今天环/选中环彻底区分；
//   · 点击日期附带轻触觉反馈。

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_tokens.dart';
import '../../period/services/period_prediction_service.dart';
import '../utils/month_matrix.dart';

class MonthGrid extends StatelessWidget {
  const MonthGrid({
    super.key,
    required this.month,
    required this.phaseOfDay,
    this.isRecorded,
    this.onTapDay,
    this.isEnabled,
    this.selected,
    this.today,
    this.cellHeight = 44,
  });

  /// 该月任意一天（取年月）。
  final DateTime month;

  /// 某天处于哪个阶段。
  final CyclePhase Function(DateTime day) phaseOfDay;

  /// 该天的经期是否**已记录**（false = 只是预测）。
  final bool Function(DateTime day)? isRecorded;

  final ValueChanged<DateTime>? onTapDay;

  /// 该天是否可点。返回 false 时格子变淡且不可点（不参与命中测试）。
  final bool Function(DateTime day)? isEnabled;

  /// 被选中的那一天（画一圈描边）。
  final DateTime? selected;

  /// 今天（可注入，便于测试与截图）。
  final DateTime? today;

  final double cellHeight;

  static const List<String> _weekdayLabels = ['一', '二', '三', '四', '五', '六', '日'];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final matrix = buildMonthMatrix(month.year, month.month);
    final now = today ?? DateTime.now();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 星期表头
        Row(
          children: [
            for (final label in _weekdayLabels)
              Expanded(
                child: Center(
                  child: Text(
                    label,
                    style: AppTokens.caption.copyWith(
                      color: scheme.onSurface.withAlpha(120),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: AppTokens.spaceXs),
        // 6 行日期
        for (final row in matrix)
          Row(
            children: [
              for (var col = 0; col < row.length; col++)
                Expanded(
                  child: SizedBox(
                    height: cellHeight,
                    child: row[col] == null
                        ? const SizedBox.shrink()
                        : _buildCell(
                            row: row,
                            col: col,
                            now: now,
                          ),
                  ),
                ),
            ],
          ),
      ],
    );
  }

  Widget _buildCell({
    required List<DateTime?> row,
    required int col,
    required DateTime now,
  }) {
    final day = row[col]!;
    final phase = phaseOfDay(day);
    final recorded = isRecorded?.call(day) ?? true;

    bool sameRange(DateTime? neighbor) {
      if (neighbor == null) return false;
      final nPhase = phaseOfDay(neighbor);
      if (nPhase != phase) return false;
      if (phase == CyclePhase.menstrual) {
        return (isRecorded?.call(neighbor) ?? true) == recorded;
      }
      return phase == CyclePhase.fertile;
    }

    final hasRangeConnector =
        (phase == CyclePhase.menstrual && recorded) || phase == CyclePhase.fertile;
    final connectLeft = hasRangeConnector && col > 0 && sameRange(row[col - 1]);
    final connectRight =
        hasRangeConnector && col + 1 < row.length && sameRange(row[col + 1]);

    return _DayCell(
      day: day,
      phase: phase,
      recorded: recorded,
      isToday: isSameDay(day, now),
      enabled: isEnabled?.call(day) ?? true,
      selected: selected != null && isSameDay(day, selected!),
      connectLeft: connectLeft,
      connectRight: connectRight,
      onTap: onTapDay,
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.phase,
    required this.recorded,
    required this.isToday,
    this.enabled = true,
    this.selected = false,
    this.connectLeft = false,
    this.connectRight = false,
    this.onTap,
  });

  final DateTime day;
  final CyclePhase phase;
  final bool recorded;
  final bool isToday;
  final bool enabled;
  final bool selected;
  final bool connectLeft;
  final bool connectRight;
  final ValueChanged<DateTime>? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors = context.colors;

    final bool filled = recorded && phase == CyclePhase.menstrual;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final periodSoft = colors.period.withAlpha(isDark ? 40 : 26);

    final Color background = switch (phase) {
      CyclePhase.menstrual => filled ? colors.period : periodSoft,
      CyclePhase.ovulation => colors.ovulation,
      CyclePhase.fertile => colors.fertile,
      CyclePhase.normal => Colors.transparent,
    };
    final Color foreground = switch (phase) {
      CyclePhase.menstrual => filled ? Colors.white : colors.period,
      CyclePhase.ovulation => Colors.white,
      CyclePhase.fertile => Colors.white,
      CyclePhase.normal => scheme.onSurface.withAlpha(200),
    };
    final bool predictedDashed = phase == CyclePhase.menstrual && !filled;

    final isWeekend = day.weekday >= DateTime.saturday;
    final Color todayRing = filled
        ? scheme.onSurface.withAlpha(200)
        : colors.brand;

    final bool tappable = enabled && onTap != null;
    final double opacity = enabled ? 1.0 : 0.32;

    final Color? connectorColor = (connectLeft || connectRight)
        ? (phase == CyclePhase.menstrual ? colors.period : colors.fertile)
            .withAlpha(isDark ? 48 : 34)
        : null;

    Widget circle = Container(
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: background,
        border: selected
            ? Border.all(color: colors.brand, width: 2.5)
            : isToday
                ? Border.all(color: todayRing, width: 2)
                : null,
      ),
      child: Text(
        '${day.day}',
        style: AppTokens.label.copyWith(
          color: phase == CyclePhase.normal && isWeekend
              ? foreground.withAlpha(150)
              : foreground,
          fontWeight: (isToday || filled || selected)
              ? FontWeight.w700
              : FontWeight.w600,
          fontFeatures: AppTokens.tabularFigures,
        ),
      ),
    );

    if (predictedDashed) {
      circle = CustomPaint(
        painter: _DashedCirclePainter(
          color: colors.period,
          strokeWidth: 1.5,
        ),
        child: circle,
      );
    }

    return Stack(
      alignment: Alignment.center,
      children: [
        if (connectorColor != null)
          Positioned.fill(
            child: IgnorePointer(
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      height: 36,
                      color: connectLeft ? connectorColor : Colors.transparent,
                    ),
                  ),
                  Expanded(
                    child: Container(
                      height: 36,
                      color: connectRight ? connectorColor : Colors.transparent,
                    ),
                  ),
                ],
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.all(2),
          child: Center(
            child: SizedBox(
              width: 40,
              height: 40,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: tappable
                    ? () {
                        HapticFeedback.selectionClick();
                        onTap!(day);
                      }
                    : null,
                child: Opacity(opacity: opacity, child: circle),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// 预测经期的虚线圆环绘制器：与实心经期、实线今天环彻底拉开辨识度。
class _DashedCirclePainter extends CustomPainter {
  const _DashedCirclePainter({
    required this.color,
    required this.strokeWidth,
  });

  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = (size.shortestSide - strokeWidth) / 2;
    if (radius <= 0) return;
    final rect = Rect.fromCircle(
      center: Offset(size.width / 2, size.height / 2),
      radius: radius,
    );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..color = color;

    const int dashes = 12;
    const double step = (2 * math.pi) / dashes;
    const double sweep = step * 0.52;
    for (var i = 0; i < dashes; i++) {
      canvas.drawArc(rect, i * step, sweep, false, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _DashedCirclePainter old) =>
      old.color != color || old.strokeWidth != strokeWidth;
}

/// 图例条：和网格色块一一对应。
class PhaseLegend extends StatelessWidget {
  const PhaseLegend({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Wrap(
      spacing: AppTokens.spaceL,
      runSpacing: AppTokens.spaceS,
      alignment: WrapAlignment.center,
      children: [
        _LegendItem(color: colors.period, label: '经期'),
        _LegendItem(color: colors.period, label: '预测经期', dashed: true),
        _LegendItem(color: colors.fertile, label: '易孕期'),
        _LegendItem(color: colors.ovulation, label: '排卵日'),
      ],
    );
  }
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({
    required this.color,
    required this.label,
    this.dashed = false,
  });

  final Color color;
  final String label;
  final bool dashed;

  @override
  Widget build(BuildContext context) {
    final dot = Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(
        color: dashed ? color.withAlpha(32) : color,
        shape: BoxShape.circle,
      ),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        dashed
            ? CustomPaint(
                painter: _DashedCirclePainter(color: color, strokeWidth: 1.2),
                child: dot,
              )
            : dot,
        const SizedBox(width: AppTokens.spaceXs + 2),
        Text(
          label,
          style: AppTokens.caption.copyWith(
            color: Theme.of(context).colorScheme.onSurface.withAlpha(155),
          ),
        ),
      ],
    );
  }
}
