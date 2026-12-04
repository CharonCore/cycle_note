// lib/core/widgets/branding/launch_reveal_overlay.dart
//
// 轻盈开屏品牌过渡层（总时长 520ms，完成后自动卸载）。
//
// 设计原则：
//   · 不阻塞首帧与数据库初始化：下方页面同步加载，本层仅做柔和的视觉衔接；
//   · 动画完成即彻底移出组件树，零内存/重绘残留；
//   · 遵循系统「减少动态效果」(MediaQuery.disableAnimations) 自动跳过。

import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_tokens.dart';
import 'brand_logo_mark.dart';

class LaunchRevealOverlay extends StatefulWidget {
  const LaunchRevealOverlay({
    super.key,
    required this.child,
    this.enabled = true,
  });

  final Widget child;
  final bool enabled;

  @override
  State<LaunchRevealOverlay> createState() => _LaunchRevealOverlayState();
}

class _LaunchRevealOverlayState extends State<LaunchRevealOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _dismissed = false;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          setState(() => _dismissed = true);
        }
      });

    if (!widget.enabled) {
      _dismissed = true;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started || _dismissed) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _dismissed = true;
      return;
    }
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_dismissed) return widget.child;

    final colors = context.colors;
    final markProgress = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.62, curve: Curves.easeOutCubic),
    );
    final fadeOut = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.56, 1.0, curve: Curves.easeOut),
    );

    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        IgnorePointer(
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final opacity = (1.0 - fadeOut.value).clamp(0.0, 1.0);
              final scale = 1.0 + 0.04 * fadeOut.value;
              return Opacity(
                opacity: opacity,
                child: Transform.scale(
                  scale: scale,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [colors.heroStart, colors.heroEnd],
                      ),
                    ),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          BrandLogoMark(
                            size: 92,
                            progress: markProgress.value,
                            color: Colors.white,
                          ),
                          const SizedBox(height: AppTokens.spaceM),
                          Opacity(
                            opacity: markProgress.value,
                            child: Text(
                              '月记',
                              style: AppTokens.headline.copyWith(
                                color: Colors.white,
                                letterSpacing: 4,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
