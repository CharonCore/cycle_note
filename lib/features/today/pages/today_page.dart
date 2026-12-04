// lib/features/today/pages/today_page.dart
//
// 「今日」—— 唯一 daily hub（经期节律 + 轻盈减脂双轨首屏）。
//
// 结构（2026-12 视觉与交互升级）：
//   1. 阶段氛围渐变头：随经期 / 易孕 / 排卵 / 普通期柔和换色 + 内嵌一键经期操作胶囊
//   2. 经量快记卡（仅经期中置顶出现，补齐 U4 未选提示与水滴图标）
//   3. 今日能量仪（合并热量环 + 预算/摄入/运动三项明细为紧凑单卡，点击直达）
//   4. 今天吃什么（四餐卡 + 清晰「+ 记X餐」胶囊 + 餐单直达）
//   5. 快捷记录（记体重 / 记运动 / 记饮食 / 经期，带实时状态微提示）
//   6. 今日洞察条

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../core/widgets/feedback/empty_state.dart';
import '../../../core/widgets/feedback/skeleton_box.dart';
import '../../../core/widgets/input/quick_action_grid.dart';
import '../../../core/widgets/input/quick_action_sheet.dart';
import '../../../core/widgets/surface/gradient_header.dart';
import '../../../core/widgets/surface/soft_card.dart';
import '../../period/data/period_tables.dart';
import '../../period/providers/period_providers.dart';
import '../../period/services/period_prediction_service.dart';
import '../../weight_loss/pages/food_log_page.dart' show recordMealFlow;
import '../../weight_loss/providers/weight_loss_providers.dart';
import '../../weight_loss/widgets/weight_input.dart';
import '../widgets/calorie_ring_card.dart';
import '../widgets/insight_bar.dart';
import '../widgets/meal_slots_card.dart';

class TodayPage extends ConsumerWidget {
  const TodayPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cyclesAsync = ref.watch(cyclesProvider);
    final phase = ref.watch(todayPhaseProvider);
    final prediction = ref.watch(predictionProvider);
    final periodDay = ref.watch(currentPeriodDayProvider);
    final todayRecord = ref.watch(todayRecordProvider).valueOrNull;
    final latestWeight = ref.watch(latestWeightProvider).valueOrNull;
    final energy = ref.watch(todayEnergyProvider).valueOrNull;

    final inPeriod = periodDay != null;

    // 「今天已经点过结束」的判定：最近一段经期的 endDate == 今天。
    final now = DateTime.now();
    final today0 = DateTime(now.year, now.month, now.day);
    final endedToday = cyclesAsync.valueOrNull?.any((c) {
          if (c.end == null) return false;
          final e = c.end!;
          return DateTime(e.year, e.month, e.day) == today0;
        }) ??
        false;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final headerGradient = _phaseGradient(
      phase: inPeriod ? CyclePhase.menstrual : phase,
      colors: context.colors,
      isDark: isDark,
    );

    return Scaffold(
      // 渐变头自己承担顶部安全区，所以不要 AppBar，也不给 body 加 padding
      body: cyclesAsync.when(
        loading: () => const TodaySkeletonView(),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(AppTokens.spaceL),
            child: Text('读取失败，请重试\n$e', textAlign: TextAlign.center),
          ),
        ),
        data: (cycles) => ListView(
          padding: EdgeInsets.zero,
          children: [
            GradientHeader(
              gradientColors: headerGradient,
              child: _Header(
                phase: inPeriod ? CyclePhase.menstrual : phase,
                prediction: prediction,
                periodDay: periodDay,
                hasCycles: cycles.isNotEmpty,
                endedToday: endedToday,
                onPrimaryAction: () {
                  HapticFeedback.mediumImpact();
                  if (endedToday) {
                    _undoEnd(context, ref);
                  } else {
                    _onToggle(context, ref, inPeriod: inPeriod);
                  }
                },
              ),
            ),
            // 卡片上移，压住渐变下缘 —— "卡片浮在头图上"的视觉层次
            Transform.translate(
              offset: const Offset(0, -(AppTokens.spaceXxl - 4)),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppTokens.pagePadding,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (inPeriod) ...[
                      _FlowSelector(
                        // 未记录时**不预选任何一档**：预选"无"会让用户以为
                        // 自己已经记过"今天没有经量"，这是数据失真。
                        current: todayRecord?.flowLevel == null
                            ? null
                            : FlowLevel.fromValue(todayRecord!.flowLevel),
                        onSelected: (v) async {
                          HapticFeedback.selectionClick();
                          await ref
                              .read(periodRepositoryProvider)
                              .updateDailyIntensity(
                                DateTime.now(),
                                flowLevel: v,
                              );
                          ref.invalidate(todayRecordProvider);
                          ref.invalidate(cyclesProvider);
                        },
                      ),
                      const SizedBox(height: AppTokens.cardGap),
                    ],
                    CalorieRingCard(
                      onTapEmptyAction: () => context.push('/me/body-profile'),
                      onTapBudget: () => context.push('/me/body-profile'),
                      onTapIntake: () => recordMealFlow(context, ref),
                      onTapExercise: () => context.push('/me/exercise'),
                    ),
                    const SizedBox(height: AppTokens.cardGap),
                    const MealSlotsCard(),
                    const SizedBox(height: AppTokens.cardGap),
                    _QuickActions(
                      inPeriod: inPeriod,
                      endedToday: endedToday,
                      latestWeightKg: latestWeight,
                      burnKcal: energy?.burnKcal,
                      intakeKcal: energy?.intakeKcal,
                      onUndoEnd: () => _undoEnd(context, ref),
                      onWeight: () => _openWeightSheet(context),
                      onPeriod: () =>
                          _onToggle(context, ref, inPeriod: inPeriod),
                    ),
                    const SizedBox(height: AppTokens.cardGap),
                    const InsightBar(),
                    if (cycles.isEmpty) ...[
                      const SizedBox(height: AppTokens.cardGap),
                      const SoftCard(
                        child: EmptyState(
                          compact: true,
                          icon: Icons.edit_calendar_outlined,
                          title: '今天还没有经期记录',
                          message: '点击上方「今天来经期了」即可开始记录你的周期',
                        ),
                      ),
                    ],
                    const SizedBox(height: AppTokens.spaceXxl),
                    // 给底部导航留出空间：最后一屏的内容不该被导航条盖住
                    const SizedBox(height: AppTokens.spaceXxl * 2),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 按生理周期阶段返回柔和氛围渐变（浅色明快温润、深色低饱和护眼）。
  static List<Color> _phaseGradient({
    required CyclePhase phase,
    required AppColors colors,
    required bool isDark,
  }) {
    if (isDark) {
      return switch (phase) {
        CyclePhase.menstrual => [colors.heroStart, colors.heroEnd],
        CyclePhase.fertile => const [Color(0xFF1D4D37), Color(0xFF123023)],
        CyclePhase.ovulation => const [Color(0xFF3E2D6E), Color(0xFF251A47)],
        CyclePhase.normal => const [Color(0xFF5E2B36), Color(0xFF391922)],
      };
    }
    return switch (phase) {
      CyclePhase.menstrual => [colors.heroStart, colors.heroEnd],
      CyclePhase.fertile => const [Color(0xFF5AC493), Color(0xFF2FA36B)],
      CyclePhase.ovulation => const [Color(0xFF9F84E8), Color(0xFF7B5BD6)],
      CyclePhase.normal => const [Color(0xFFFB96A5), Color(0xFFE36378)],
    };
  }

  void _openWeightSheet(BuildContext context) {
    showQuickActionSheet(
      context,
      title: '记录',
      initialIndex: 0,
      tabs: [
        QuickActionTab(
          label: '体重',
          icon: Icons.monitor_weight_outlined,
          builder: (_) => const WeightQuickInput(),
        ),
      ],
    );
  }

  Future<void> _undoEnd(BuildContext context, WidgetRef ref) async {
    final repo = ref.read(periodRepositoryProvider);
    final open = await repo.openCycle();
    if (open == null) return;

    final result = await repo.clearPeriodEnd(open.startDate);
    ref.invalidate(cyclesProvider);
    ref.invalidate(inPeriodProvider);
    ref.invalidate(todayRecordProvider);

    if (!context.mounted) return;
    _showToast(
      context,
      result.ok ? '已撤销结束，这段经期恢复为进行中' : (result.error ?? '撤销失败'),
      icon: result.ok ? Icons.undo : Icons.error_outline,
    );
  }

  Future<void> _onToggle(
    BuildContext context,
    WidgetRef ref, {
    required bool inPeriod,
  }) async {
    final repo = ref.read(periodRepositoryProvider);
    final now = DateTime.now();

    String message;
    if (inPeriod) {
      final ok = await repo.endPeriod(now);
      message = ok ? '已记录经期结束' : '当前没有进行中的经期';
    } else {
      final started = await repo.startPeriod(now);
      message = started != null ? '已记录经期开始' : '今天已经记录过经期了';
    }

    // 让所有依赖 cycles 的 Provider 重算
    ref.invalidate(cyclesProvider);
    ref.invalidate(inPeriodProvider);
    ref.invalidate(todayRecordProvider);

    if (!context.mounted) return;
    _showToast(context, message, icon: Icons.check_circle_outline);
  }

  void _showToast(BuildContext context, String message, {required IconData icon}) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Row(
            children: [
              Icon(icon, size: 18, color: Theme.of(context).colorScheme.onInverseSurface),
              const SizedBox(width: AppTokens.spaceS),
              Expanded(child: Text(message)),
            ],
          ),
        ),
      );
  }
}

/// 渐变头内容：日期 + 阶段结论 + 预测依据 + 首屏直达经期操作胶囊。
class _Header extends StatelessWidget {
  const _Header({
    required this.phase,
    required this.prediction,
    required this.periodDay,
    required this.hasCycles,
    required this.endedToday,
    required this.onPrimaryAction,
  });

  final CyclePhase phase;
  final PeriodPrediction? prediction;
  final int? periodDay;
  final bool hasCycles;

  /// 今天是否刚点过「经期结束了」（endDate == 今天）。
  final bool endedToday;

  final VoidCallback onPrimaryAction;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();

    // 有效完整周期 < 2 时预测服务返回 null，页面绝不输出具体日期（D4）。
    final headline = endedToday
        ? '经期已在今天结束'
        : periodDay != null
            ? '经期第 $periodDay 天'
            : prediction == null
                ? (hasCycles ? '数据不足，暂不预测' : '开始记录你的周期')
                : '距下次经期 ${_daysUntil(prediction!)} 天';

    final detail = endedToday
        ? '记录已保存 · 误点结束可随时撤销'
        : prediction == null
            ? (periodDay != null
                ? '数据不足，暂不预测 · 记满 2 个完整周期后开启预测'
                : hasCycles
                    ? '记录满 2 个完整周期后，这里会出现下次预测'
                    : '数据不足，暂不预测 · 记录满 2 个完整周期后会出现下次预测')
            : '预测 ${_m(prediction!.periodStart)} 开始 · '
                '置信度 ${prediction!.confidence}% · '
                '基于 ${prediction!.basedOnCycles} 个周期';

    final actionLabel = endedToday
        ? '撤销结束'
        : (periodDay != null ? '经期结束了' : '今天来经期了');
    final actionIcon = endedToday
        ? Icons.undo
        : (periodDay != null
            ? Icons.check_circle_outline
            : Icons.water_drop_outlined);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${now.month} 月 ${now.day} 日',
                    style: AppTokens.headline.copyWith(
                      color: Colors.white,
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${_weekday(now)} · ${_greeting(now)}',
                    style: AppTokens.caption.copyWith(
                      color: Colors.white.withAlpha(205),
                    ),
                  ),
                ],
              ),
            ),
            _CircleIconButton(
              icon: Icons.calendar_month_outlined,
              onTap: () {
                HapticFeedback.selectionClick();
                context.go('/calendar');
              },
              tooltip: '打开日历',
            ),
          ],
        ),
        const SizedBox(height: AppTokens.spaceL),
        // 阶段胶囊：白底 + 语义色文字，在任意阶段渐变上都清晰可读
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.spaceM,
            vertical: AppTokens.spaceXs,
          ),
          decoration: BoxDecoration(
            color: Colors.white.withAlpha(232),
            borderRadius: AppTokens.borderPill,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: _phaseColor(context),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: AppTokens.spaceXs + 2),
              Text(
                phase.label,
                style: AppTokens.caption.copyWith(
                  color: _phaseColor(context),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppTokens.spaceM),
        AnimatedSwitcher(
          duration: AppTokens.durBase,
          switchInCurve: AppTokens.curve,
          child: Align(
            key: ValueKey(headline),
            alignment: Alignment.centerLeft,
            child: Text(
              headline,
              style: AppTokens.display.copyWith(
                color: Colors.white,
                fontSize: 28,
                height: 1.18,
              ),
            ),
          ),
        ),
        const SizedBox(height: AppTokens.spaceXs),
        Text(
          detail,
          style: AppTokens.caption.copyWith(color: Colors.white.withAlpha(212)),
        ),
        const SizedBox(height: AppTokens.spaceM),
        // 首屏一键经期操作胶囊：打开 App 即可一键记录/结束/撤销，无需滑到页底
        Material(
          color: Colors.white.withAlpha(46),
          borderRadius: AppTokens.borderPill,
          child: InkWell(
            onTap: onPrimaryAction,
            borderRadius: AppTokens.borderPill,
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppTokens.spaceL,
                vertical: AppTokens.spaceS + 2,
              ),
              decoration: BoxDecoration(
                borderRadius: AppTokens.borderPill,
                border: Border.all(color: Colors.white.withAlpha(90), width: 1),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(actionIcon, size: 17, color: Colors.white),
                  const SizedBox(width: AppTokens.spaceS),
                  Text(
                    actionLabel,
                    style: AppTokens.label.copyWith(
                      color: Colors.white,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Color _phaseColor(BuildContext context) {
    final c = context.colors;
    switch (phase) {
      case CyclePhase.menstrual:
        return c.period;
      case CyclePhase.ovulation:
        return c.ovulation;
      case CyclePhase.fertile:
        return c.fertile;
      case CyclePhase.normal:
        return c.brand;
    }
  }

  static int _daysUntil(PeriodPrediction p) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return p.periodStart.difference(today).inDays;
  }
}

class _CircleIconButton extends StatelessWidget {
  const _CircleIconButton({
    required this.icon,
    required this.onTap,
    this.tooltip,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final button = Material(
      color: Colors.white.withAlpha(40),
      shape: const CircleBorder(),
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: 40,
          height: 40,
          child: Icon(icon, size: 20, color: Colors.white),
        ),
      ),
    );
    return tooltip == null ? button : Tooltip(message: tooltip!, child: button);
  }
}

class _QuickActions extends ConsumerWidget {
  const _QuickActions({
    required this.inPeriod,
    required this.endedToday,
    required this.onUndoEnd,
    required this.onWeight,
    required this.onPeriod,
    this.latestWeightKg,
    this.burnKcal,
    this.intakeKcal,
  });

  final bool inPeriod;
  final bool endedToday;
  final VoidCallback onUndoEnd;
  final VoidCallback onWeight;
  final VoidCallback onPeriod;
  final double? latestWeightKg;
  final double? burnKcal;
  final double? intakeKcal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;

    return Semantics(
      container: false,
      label: '快捷记录：体重、运动、饮食、经期',
      child: SoftCard(
        padding: const EdgeInsets.symmetric(
          horizontal: AppTokens.spaceS,
          vertical: AppTokens.spaceS,
        ),
        child: QuickActionGrid(
          actions: [
            QuickAction(
              icon: Icons.monitor_weight_outlined,
              label: '记体重',
              subtitle: latestWeightKg != null
                  ? '${latestWeightKg!.toStringAsFixed(1)} kg'
                  : null,
              onTap: onWeight,
              tint: colors.brand,
            ),
            QuickAction(
              icon: Icons.directions_run,
              label: '记运动',
              subtitle: (burnKcal != null && burnKcal! > 0)
                  ? '${burnKcal!.round()} kcal'
                  : null,
              onTap: () => context.push('/me/exercise'),
              tint: colors.exercise,
            ),
            QuickAction(
              icon: Icons.restaurant_outlined,
              label: '记饮食',
              subtitle: (intakeKcal != null && intakeKcal! > 0)
                  ? '${intakeKcal!.round()} kcal'
                  : null,
              onTap: () => recordMealFlow(context, ref),
              tint: colors.meal,
            ),
            QuickAction(
              icon: endedToday
                  ? Icons.undo
                  : (inPeriod
                      ? Icons.check_circle_outline
                      : Icons.water_drop_outlined),
              label: endedToday ? '撤销结束' : (inPeriod ? '结束经期' : '来经期'),
              subtitle: endedToday ? '今日已结' : (inPeriod ? '进行中' : null),
              onTap: endedToday ? onUndoEnd : onPeriod,
              tint: colors.period,
            ),
          ],
        ),
      ),
    );
  }
}

/// 经量选择。只在经期中出现，含清晰操作引导（U4）。
class _FlowSelector extends StatelessWidget {
  const _FlowSelector({required this.current, required this.onSelected});

  /// null = 今天还没记经量（所有 chip 都不选中）。
  final FlowLevel? current;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors = context.colors;

    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.water_drop_outlined, size: 17, color: colors.period),
              const SizedBox(width: AppTokens.spaceS),
              Text('今天的经量', style: AppTokens.title),
              const Spacer(),
              Text(
                current == null ? '未记录' : '已记：${current!.label}',
                style: AppTokens.caption.copyWith(
                  color: current == null
                      ? scheme.onSurface.withAlpha(115)
                      : colors.period,
                  fontWeight:
                      current == null ? FontWeight.w500 : FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppTokens.spaceXs),
          Text(
            current == null
                ? '点一下下方任意一档就算记录，方便日后看规律'
                : '点其他档位可随时修改今天记录',
            style: AppTokens.caption.copyWith(
              color: scheme.onSurface.withAlpha(125),
            ),
          ),
          const SizedBox(height: AppTokens.spaceM),
          Wrap(
            spacing: AppTokens.spaceS,
            runSpacing: AppTokens.spaceS,
            children: [
              for (final f in FlowLevel.values)
                ChoiceChip(
                  avatar: Icon(
                    f == FlowLevel.none
                        ? Icons.radio_button_unchecked
                        : Icons.water_drop,
                    size: 14,
                    color: f == current ? Colors.white : colors.period,
                  ),
                  label: Text(f.label),
                  selected: f == current,
                  onSelected: (_) => onSelected(f.value),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

String _weekday(DateTime d) =>
    const ['周一', '周二', '周三', '周四', '周五', '周六', '周日'][d.weekday - 1];

String _greeting(DateTime d) {
  final h = d.hour;
  if (h < 6) return '夜深了';
  if (h < 11) return '早上好';
  if (h < 14) return '中午好';
  if (h < 18) return '下午好';
  return '晚上好';
}

String _m(DateTime d) => '${d.month} 月 ${d.day} 日';
