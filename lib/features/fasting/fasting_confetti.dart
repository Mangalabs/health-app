import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

/// Chuva de confete, uma vez só, por cima do resumo.
class Confetti extends StatefulWidget {
  const Confetti({super.key});

  @override
  State<Confetti> createState() => _ConfettiState();
}

class _ConfettiState extends State<Confetti>
    with SingleTickerProviderStateMixin {
  late final _animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  )..forward();

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: AnimatedBuilder(
      animation: _animation,
      builder: (_, _) => CustomPaint(
        size: Size.infinite,
        painter: _ConfettiPainter(_animation.value),
      ),
    ),
  );
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.time);

  final double time;

  static const _colors = [
    AppColors.brandPink,
    AppColors.brandPurple,
    AppColors.brandLilac,
    AppColors.warning,
    AppColors.success,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (time >= 1) return;
    // Mesma semente a cada quadro: cada papelzinho segue o próprio caminho.
    final random = math.Random(7);
    final paint = Paint();
    for (var i = 0; i < 70; i++) {
      final x = random.nextDouble() * size.width;
      final delay = random.nextDouble() * .35;
      final speed = 1 + random.nextDouble() * .8;
      final spin = random.nextDouble() * 6;
      final t = time - delay;
      if (t <= 0) continue;
      final y = -20 + t * speed * size.height * 1.2;
      canvas
        ..save()
        ..translate(x + math.sin(t * 8 + spin) * 12, y)
        ..rotate(spin + t * 9)
        ..drawRect(
          const Rect.fromLTWH(-4, -7, 8, 14),
          paint..color = _colors[i % _colors.length],
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.time != time;
}
