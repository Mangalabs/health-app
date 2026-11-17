import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

/// Uma barra do gráfico: [value] de 0 a 1 (null = sem dado naquele dia).
class DayBar {
  const DayBar({required this.label, required this.value, this.done = false});

  final String label;
  final double? value;
  final bool done;
}

/// Barras por dia, feitas com widgets (acessíveis e fáceis de testar).
class DayBars extends StatelessWidget {
  const DayBars({
    super.key,
    required this.bars,
    this.height = 90,
    this.color = AppColors.brandPurple,
    this.doneColor = AppColors.success,
  });

  final List<DayBar> bars;
  final double height;
  final Color color;
  final Color doneColor;

  @override
  Widget build(BuildContext context) {
    final dense = bars.length > 14;
    return SizedBox(
      height: height + 18,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < bars.length; i++)
            Expanded(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: dense ? 1 : 3),
                child: _Bar(bar: bars[i], height: height, color: color, doneColor: doneColor),
              ),
            ),
        ],
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({
    required this.bar,
    required this.height,
    required this.color,
    required this.doneColor,
  });

  final DayBar bar;
  final double height;
  final Color color;
  final Color doneColor;

  @override
  Widget build(BuildContext context) {
    final value = bar.value;
    final filled = value == null ? 0.0 : value.clamp(0, 1).toDouble();
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Container(
          height: height,
          alignment: Alignment.bottomCenter,
          decoration: BoxDecoration(
            color: AppColors.muted,
            borderRadius: BorderRadius.circular(6),
          ),
          child: FractionallySizedBox(
            heightFactor: filled == 0 ? 0 : filled.clamp(.06, 1),
            widthFactor: 1,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: bar.done ? doneColor : color,
                borderRadius: BorderRadius.circular(6),
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        SizedBox(
          height: 14,
          child: Text(
            bar.label,
            maxLines: 1,
            overflow: TextOverflow.clip,
            style: const TextStyle(fontSize: 10, color: AppColors.mutedForeground),
          ),
        ),
      ],
    );
  }
}

/// Um ponto da linha do tempo de peso.
class WeightPointData {
  const WeightPointData(this.at, this.kg);
  final DateTime at;
  final double kg;
}

/// Linha do peso ao longo do tempo, com a meta tracejada. O gráfico é neutro
/// de propósito: sem cores de "bom" ou "ruim" para subir ou descer.
class WeightLineChart extends StatelessWidget {
  const WeightLineChart({
    super.key,
    required this.points,
    this.target,
    this.height = 150,
  });

  final List<WeightPointData> points;
  final double? target;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(painter: _WeightPainter(points, target)),
    );
  }
}

class _WeightPainter extends CustomPainter {
  _WeightPainter(this.points, this.target);

  final List<WeightPointData> points;
  final double? target;

  static const _left = 40.0;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    final values = [for (final p in points) p.kg, ?target];
    var low = values.reduce((a, b) => a < b ? a : b);
    var high = values.reduce((a, b) => a > b ? a : b);
    if (high - low < 1) {
      low -= .5;
      high += .5;
    }
    final pad = (high - low) * .12;
    low -= pad;
    high += pad;

    final plot = Rect.fromLTWH(_left, 8, size.width - _left - 8, size.height - 24);
    double y(double kg) => plot.bottom - (kg - low) / (high - low) * plot.height;

    final first = points.first.at;
    final span = points.last.at.difference(first).inMinutes;
    double x(DateTime at) => points.length == 1 || span == 0
        ? plot.center.dx
        : plot.left + at.difference(first).inMinutes / span * plot.width;

    // Linhas de apoio e rótulos.
    final grid = Paint()
      ..color = AppColors.border
      ..strokeWidth = 1;
    for (final kg in [low + pad, (low + high) / 2, high - pad]) {
      canvas.drawLine(Offset(plot.left, y(kg)), Offset(plot.right, y(kg)), grid);
      _text(canvas, _label(kg), Offset(0, y(kg) - 6), AppColors.mutedForeground);
    }

    if (target != null) {
      final dash = Paint()
        ..color = AppColors.brandPink
        ..strokeWidth = 1.5;
      final ty = y(target!);
      for (var dx = plot.left; dx < plot.right; dx += 10) {
        canvas.drawLine(Offset(dx, ty), Offset(dx + 5, ty), dash);
      }
      _text(canvas, 'meta', Offset(plot.right - 28, ty - 14), AppColors.brandPink);
    }

    final offsets = [for (final p in points) Offset(x(p.at), y(p.kg))];
    if (offsets.length > 1) {
      final path = Path()..moveTo(offsets.first.dx, offsets.first.dy);
      for (final o in offsets.skip(1)) {
        path.lineTo(o.dx, o.dy);
      }
      final fill = Path.from(path)
        ..lineTo(offsets.last.dx, plot.bottom)
        ..lineTo(offsets.first.dx, plot.bottom)
        ..close();
      canvas.drawPath(
        fill,
        Paint()..color = AppColors.brandLilac.withValues(alpha: .25),
      );
      canvas.drawPath(
        path,
        Paint()
          ..color = AppColors.brandPurple
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round,
      );
    }
    for (final o in offsets) {
      canvas.drawCircle(o, 4, Paint()..color = Colors.white);
      canvas.drawCircle(o, 3, Paint()..color = AppColors.brandPurpleDark);
    }
  }

  String _label(double kg) => kg.toStringAsFixed(1).replaceAll('.', ',');

  void _text(Canvas canvas, String text, Offset at, Color color) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: TextStyle(fontSize: 10, color: color)),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(canvas, at);
  }

  @override
  bool shouldRepaint(_WeightPainter old) =>
      old.points != points || old.target != target;
}
