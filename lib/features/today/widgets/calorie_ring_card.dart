// lib/features/today/widgets/calorie_ring_card.dart
//
// 今日能量仪（合并原热量环 + 今日明细为紧凑单卡）。
//
// 设计约束（对应 AGENTS.md R10 / ADR-3）：
//   · 超预算用 calorieOver（橙），**绝不用红色** —— 红色只留给破坏性操作
//   · 数字必须来自 TdeeService / DailyEnergySummary，卡片内不做任何公式推导
//   · 无档案时给 EmptyState + 明确动作，不显示"0 kcal"
//   · 运动使用 exercise（湖蓝）、摄入使用 meal（麦芽金），不与易孕/超标撞色

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../core/widgets/charts/stat_ring.dart';
import '../../../core/widgets/feedback/empty_state.dart';
import '../../../core/widgets/feedback/skeleton_box.dart';
import '../../../core/widgets/surface/soft_card.dart';
import '../../weight_loss/models/weight_loss_models.dart';
import '../../weight_loss/providers/weight_loss_providers.dart';

class CalorieRingCard extends ConsumerWidget {
  const CalorieRingCard({
    super.key,
    this.onTapEmptyAction,
    this.onTapBudget,
    this.onTapIntake,
    this.onTapExercise,
  });

  /// 空态按钮的动作（跳到身体档案页）。为 null 时按钮不显示，
  /// 便于在测试里单独渲染卡片而不依赖路由。
  final VoidCallback? onTapEmptyAction;

  /// 点击明细指标的快捷跳转（可选）。
  final VoidCallback? onTapBudget;
  final VoidCallback? onTapIntake;
  final VoidCallback? onTapExercise;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final budgetAsync = ref.watch(calorieBudgetProvider);
    final energyAsync = ref.watch(todayEnergyProvider);

    final budget = budgetAsync.valueOrNull;
    if (budgetAsync.isLoading && !budgetAsync.hasValue) {
      return const _CardShell(child: _Skeleton());
    }

    if (budget == null) {
      return _CardShell(
        child: EmptyState(
          compact: true,
          icon: Icons.local_fire_department_outlined,
          title: '还没算你的每日热量',
          message: '填完身高体重和活动量，就能知道每天能吃多少',
          actionLabel: onTapEmptyAction == null ? null : '去填身体档案',
          onAction: onTapEmptyAction,
        ),
      );
    }

    final summary = energyAsync.valueOrNull;
    final intake = summary?.intakeKcal ?? 0;
    final burn = summary?.burnKcal ?? 0;
    final remain = summary?.remainKcal ?? budget.intakeTarget;

    return _CardShell(
      child: _EnergyHubBody(
        budget: budget,
        intake: intake,
        burn: burn,
        remain: remain,
        onTapBudget: onTapBudget,
        onTapIntake: onTapIntake,
        onTapExercise: onTapExercise,
      ),
    );
  }
}

class _EnergyHubBody extends StatelessWidget {
  const _EnergyHubBody({
    required this.budget,
    required this.intake,
    required this.burn,
    required this.remain,
    this.onTapBudget,
    this.onTapIntake,
    this.onTapExercise,
  });

  final CalorieBudget budget;
  final double intake;
  final double burn;
  final double remain;
  final VoidCallback? onTapBudget;
  final VoidCallback? onTapIntake;
  final VoidCallback? onTapExercise;

  bool get _isOver => remain < 0;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors = context.colors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              Icons.local_fire_department_outlined,
              size: 18,
              color: colors.brand,
            ),
            const SizedBox(width: AppTokens.spaceXs + 2),
            Text('今日能量', style: AppTokens.title),
            const Spacer(),
            if (burn > 0)
              _Pill(
                icon: Icons.directions_run,
                label: '运动 +${burn.round()}',
                color: colors.exercise,
              )
            else
              Text(
                '预算 − 摄入 + 运动',
                style: AppTokens.caption.copyWith(
                  color: scheme.onSurface.withAlpha(110),
                ),
              ),
          ],
        ),
        const SizedBox(height: AppTokens.spaceL),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // 左侧：双环热量仪 + 中心滚动余额大数字
            RepaintBoundary(
              child: StatRing(
                budget: budget.intakeTarget,
                intake: intake,
                burn: burn,
                size: 138,
                strokeWidth: 12,
                centerChild: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TweenAnimationBuilder<double>(
                      tween: Tween<double>(end: remain.abs()),
                      duration: AppTokens.durBase,
                      curve: AppTokens.curve,
                      builder: (context, v, _) => Text(
                        v.round().toString(),
                        style: AppTokens.display.copyWith(
                          fontSize: 26,
                          color: _isOver ? colors.calorieOver : scheme.onSurface,
                        ),
                      ),
                    ),
                    Text(
                      _isOver ? '已超 kcal' : '剩余 kcal',
                      style: AppTokens.caption.copyWith(
                        color: _isOver
                            ? colors.calorieOver
                            : scheme.onSurface.withAlpha(140),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: AppTokens.spaceL),
            // 右侧：三项明细指标，点击可直达对应记录流
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _MetricTile(
                    dotColor: colors.brand.withAlpha(160),
                    label: '预算',
                    value: '${budget.intakeTarget.round()}',
                    unit: 'kcal',
                    onTap: onTapBudget,
                  ),
                  const SizedBox(height: AppTokens.spaceS),
                  _MetricTile(
                    dotColor: _isOver ? colors.calorieOver : colors.meal,
                    label: '已摄入',
                    value: '${intake.round()}',
                    unit: 'kcal',
                    onTap: onTapIntake,
                  ),
                  const SizedBox(height: AppTokens.spaceS),
                  _MetricTile(
                    dotColor: colors.exercise,
                    label: '运动',
                    value: '${burn.round()}',
                    unit: 'kcal',
                    onTap: onTapExercise,
                  ),
                ],
              ),
            ),
          ],
        ),
        if (_isOver) ...[
          const SizedBox(height: AppTokens.spaceM),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.spaceM,
              vertical: AppTokens.spaceS,
            ),
            decoration: BoxDecoration(
              color: colors.calorieOver.withAlpha(24),
              borderRadius: AppTokens.borderM,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.wb_sunny_outlined,
                  size: 15,
                  color: colors.calorieOver,
                ),
                const SizedBox(width: AppTokens.spaceS),
                Expanded(
                  child: Text(
                    '今天超了 ${remain.abs().round()} kcal，一天的波动不会毁掉进度，明天回到预算内就行。',
                    style: AppTokens.caption.copyWith(
                      color: scheme.onSurface.withAlpha(185),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        // 触发安全下限时必须说明，否则用户会疑惑"为什么和我算的不一样"
        if (budget.isFloored) ...[
          const SizedBox(height: AppTokens.spaceM),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.shield_outlined,
                size: AppTokens.spaceL,
                color: scheme.onSurface.withAlpha(120),
              ),
              const SizedBox(width: AppTokens.spaceS),
              Expanded(
                child: Text(
                  '已按安全下限调整：不低于你的基础代谢 '
                  '${budget.bmr.round()} kcal',
                  style: AppTokens.caption.copyWith(
                    color: scheme.onSurface.withAlpha(140),
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.dotColor,
    required this.label,
    required this.value,
    required this.unit,
    this.onTap,
  });

  final Color dotColor;
  final String label;
  final String value;
  final String unit;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final row = Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppTokens.spaceS,
        vertical: AppTokens.spaceXs + 2,
      ),
      child: Row(
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
          ),
          const SizedBox(width: AppTokens.spaceS),
          Text(
            label,
            style: AppTokens.caption.copyWith(
              color: scheme.onSurface.withAlpha(150),
            ),
          ),
          const Spacer(),
          Text(
            '$value $unit',
            style: AppTokens.title.copyWith(
              fontSize: 14,
              fontFeatures: AppTokens.tabularFigures,
              color: scheme.onSurface,
            ),
          ),
          if (onTap != null) ...[
            const SizedBox(width: 2),
            Icon(
              Icons.chevron_right,
              size: 14,
              color: scheme.onSurface.withAlpha(90),
            ),
          ],
        ],
      ),
    );

    if (onTap == null) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.onSurface.withAlpha(8),
          borderRadius: AppTokens.borderM,
        ),
        child: row,
      );
    }

    return Material(
      color: scheme.onSurface.withAlpha(8),
      borderRadius: AppTokens.borderM,
      child: InkWell(
        borderRadius: AppTokens.borderM,
        onTap: () {
          HapticFeedback.selectionClick();
          onTap!();
        },
        child: row,
      ),
    );
  }
}

class _CardShell extends StatelessWidget {
  const _CardShell({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SoftCard(child: child);
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.label, required this.color});

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppTokens.spaceS,
        vertical: AppTokens.spaceXs,
      ),
      decoration: BoxDecoration(
        color: color.withAlpha(28),
        borderRadius: BorderRadius.circular(AppTokens.radiusPill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: AppTokens.spaceXs),
          Text(label, style: AppTokens.caption.copyWith(color: color)),
        ],
      ),
    );
  }
}

/// 首帧骨架：保持与真实卡片同高，避免内容加载完后页面跳一下。
class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) {
    return const SkeletonPulse(
      child: SizedBox(
        height: 184,
        child: Row(
          children: [
            SkeletonBox(width: 136, height: 136, radius: 999),
            SizedBox(width: AppTokens.spaceL),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SkeletonBox(height: 30, radius: AppTokens.radiusM),
                  SizedBox(height: AppTokens.spaceS),
                  SkeletonBox(height: 30, radius: AppTokens.radiusM),
                  SizedBox(height: AppTokens.spaceS),
                  SkeletonBox(height: 30, radius: AppTokens.radiusM),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
