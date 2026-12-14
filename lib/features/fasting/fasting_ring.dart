import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import 'fasting_stages.dart';

/// O anel do jejum: o quanto da meta já passou e as fases na volta.
class FastingRing extends StatelessWidget {
  const FastingRing({
    super.key,
    required this.targetHours,
    required this.elapsed,
    required this.child,
    this.over = false,
    this.onStage,
  });

  final int targetHours;

  /// null quando não há jejum em andamento.
  final Duration? elapsed;

  /// Passou do limite: o anel muda de cor.
  final bool over;
  final Widget child;
  final ValueChanged<FastingStage>? onStage;

  static const _stroke = 26.0;
  static const _badge = 34.0;

  @override
  Widget build(BuildContext context) {
    final passed = elapsed;
    final progress = passed == null
        ? 0.0
        : (passed.inSeconds / (targetHours * 3600)).clamp(0.0, 1.0);
    final current = passed == null ? null : stageAt(passed);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 340),
        child: AspectRatio(
          aspectRatio: 1,
          child: LayoutBuilder(
            builder: (context, box) {
              final size = box.maxWidth;
              final radius = (size - _badge) / 2;
              final stages = [
                for (final stage in fastingStages)
                  if (stage.hour < targetHours) stage,
              ];
              // No anel de 72 h as primeiras fases cairiam uma em cima da outra:
              // cada ícone fica pelo menos a um ícone de distância do anterior.
              final gap = (_badge + 2) / radius;
              var last = -gap;
              final angles = [
                for (final stage in stages)
                  last = math.max(
                    stage.hour / targetHours * 2 * math.pi,
                    last + gap,
                  ),
              ];
              return Stack(
                children: [
                  Positioned.fill(
                    child: Padding(
                      padding: const EdgeInsets.all((_badge - _stroke) / 2),
                      child: CustomPaint(
                        painter: RingPainter(progress, over: over),
                      ),
                    ),
                  ),
                  Center(
                    child: SizedBox(width: size * .66, child: child),
                  ),
                  for (final (i, stage) in stages.indexed)
                    _place(
                      size: size,
                      radius: radius,
                      angle: angles[i],
                      child: _StageBadge(
                        stage: stage,
                        current: stage == current,
                        reached: passed != null && passed.inHours >= stage.hour,
                        onTap: onStage == null ? null : () => onStage!(stage),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _place({
    required double size,
    required double radius,
    required double angle,
    required Widget child,
  }) => Positioned(
    left: size / 2 + radius * math.sin(angle) - _badge / 2,
    top: size / 2 - radius * math.cos(angle) - _badge / 2,
    width: _badge,
    height: _badge,
    child: child,
  );
}

class _StageBadge extends StatelessWidget {
  const _StageBadge({
    required this.stage,
    required this.current,
    required this.reached,
    required this.onTap,
  });

  final FastingStage stage;
  final bool current;
  final bool reached;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: stage.name,
      child: Material(
        color: current
            ? AppColors.surface
            : reached
            ? AppColors.brandLilac
            : AppColors.muted,
        shape: CircleBorder(
          side: current
              ? const BorderSide(color: AppColors.brandPurpleDark, width: 2.5)
              : const BorderSide(color: AppColors.border),
        ),
        child: InkWell(
          key: ValueKey('stage-${stage.hour}'),
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Icon(
            stage.icon,
            size: 18,
            color: current || reached
                ? AppColors.brandPurpleDark
                : AppColors.mutedForeground,
          ),
        ),
      ),
    );
  }
}

/// A trilha do anel e o arco percorrido, em degradê.
class RingPainter extends CustomPainter {
  const RingPainter(this.progress, {this.over = false});

  final double progress;
  final bool over;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = FastingRing._stroke;
    final rect = (Offset.zero & size).deflate(stroke / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 0, 2 * math.pi, false, paint..color = AppColors.muted);
    if (progress <= 0) return;
    paint
      ..color = Colors.black
      ..shader = SweepGradient(
        colors: over
            ? const [AppColors.destructive, AppColors.destructive]
            : const [
                AppColors.brandPurple,
                AppColors.brandPink,
                AppColors.brandPurple,
              ],
        transform: const GradientRotation(-math.pi / 2),
      ).createShader(rect);
    canvas.drawArc(rect, -math.pi / 2, 2 * math.pi * progress, false, paint);
  }

  @override
  bool shouldRepaint(RingPainter old) =>
      old.progress != progress || old.over != over;
}
