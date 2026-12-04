// lib/core/widgets/feedback/skeleton_box.dart
//
// 轻量脉冲骨架屏：首帧读取本地库时保持页面轮廓，避免闪现裸露的 CircularProgressIndicator。

import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_tokens.dart';

class SkeletonPulse extends StatefulWidget {
  const SkeletonPulse({super.key, required this.child});

  final Widget child;

  @override
  State<SkeletonPulse> createState() => _SkeletonPulseState();
}

class _SkeletonPulseState extends State<SkeletonPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
      lowerBound: 0.45,
      upperBound: 1.0,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 0.75;
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(opacity: _controller, child: widget.child);
  }
}

class SkeletonBox extends StatelessWidget {
  const SkeletonBox({
    super.key,
    this.width,
    required this.height,
    this.radius = AppTokens.radiusM,
  });

  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: scheme.onSurface.withAlpha(18),
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

/// 今日页加载骨架：保持顶部渐变头 + 卡片轮廓，杜绝首屏跳动。
class TodaySkeletonView extends StatelessWidget {
  const TodaySkeletonView({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final topPad = MediaQuery.paddingOf(context).top;

    return SkeletonPulse(
      child: ListView(
        padding: EdgeInsets.zero,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          Container(
            height: topPad + 210,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [colors.heroStart, colors.heroEnd],
              ),
              borderRadius: AppTokens.borderBottomXxl,
            ),
            padding: EdgeInsets.fromLTRB(
              AppTokens.pagePadding,
              topPad + AppTokens.spaceL,
              AppTokens.pagePadding,
              AppTokens.spaceXl,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 110,
                  height: 22,
                  decoration: BoxDecoration(
                    color: Colors.white.withAlpha(55),
                    borderRadius: AppTokens.borderS,
                  ),
                ),
                const SizedBox(height: AppTokens.spaceXl),
                Container(
                  width: 72,
                  height: 22,
                  decoration: BoxDecoration(
                    color: Colors.white.withAlpha(55),
                    borderRadius: AppTokens.borderPill,
                  ),
                ),
                const SizedBox(height: AppTokens.spaceM),
                Container(
                  width: 190,
                  height: 30,
                  decoration: BoxDecoration(
                    color: Colors.white.withAlpha(65),
                    borderRadius: AppTokens.borderS,
                  ),
                ),
              ],
            ),
          ),
          Transform.translate(
            offset: const Offset(0, -(AppTokens.spaceXxl - 4)),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppTokens.pagePadding,
              ),
              child: Column(
                children: [
                  _SkeletonCard(height: 220, surface: colors.surface),
                  const SizedBox(height: AppTokens.cardGap),
                  _SkeletonCard(height: 190, surface: colors.surface),
                  const SizedBox(height: AppTokens.cardGap),
                  _SkeletonCard(height: 92, surface: colors.surface),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SkeletonCard extends StatelessWidget {
  const _SkeletonCard({required this.height, required this.surface});

  final double height;
  final Color surface;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      padding: const EdgeInsets.all(AppTokens.spaceL),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: AppTokens.borderXl,
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SkeletonBox(width: 100, height: 18),
          SizedBox(height: AppTokens.spaceL),
          Expanded(child: SkeletonBox(height: double.infinity, radius: AppTokens.radiusL)),
        ],
      ),
    );
  }
}
