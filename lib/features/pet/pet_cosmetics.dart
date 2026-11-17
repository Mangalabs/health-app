import 'dart:ui';

import 'pet_draw.dart';

/// Desenho dos itens da loja, no mesmo quadrado de 100 x 100 do pet.
/// Cada função ignora ids que não conhece.

/// Cores da "pele" (pelagem especial); null para ids desconhecidos.
(Color primary, Color secondary)? skinColors(String? id) => switch (id) {
  'skin_candy' => (const Color(0xFFF7B6D8), const Color(0xFFBFE3FF)),
  'skin_gold' => (const Color(0xFFF2C14E), const Color(0xFFFFF1C2)),
  'skin_galaxy' => (const Color(0xFF7E6BC9), const Color(0xFFD8CCFF)),
  _ => null,
};

/// Cor do cabelo: um tom mais escuro da pelagem, para combinar com qualquer pet.
Color hairColor(Color primary) => shade(primary, -.38);

// ----------------------------------------------------------------- cenário

void paintBackground(Canvas canvas, String? id) {
  final colors = switch (id) {
    'bg_clouds' => (const Color(0xFFCFE8FF), const Color(0xFFF4FAFF)),
    'bg_meadow' => (const Color(0xFFCDEBFF), const Color(0xFFEAF7FF)),
    'bg_sunset' => (const Color(0xFFB58CE0), const Color(0xFFFFB58A)),
    'bg_night' => (const Color(0xFF1F2147), const Color(0xFF3A3F7A)),
    _ => null,
  };
  if (colors == null) return;

  final frame = RRect.fromRectAndRadius(
    const Rect.fromLTWH(0, 0, 100, 100),
    const Radius.circular(16),
  );
  canvas
    ..save()
    ..clipRRect(frame)
    ..drawRect(
      const Rect.fromLTWH(0, 0, 100, 100),
      Paint()
        ..shader = Gradient.linear(
          const Offset(0, 0),
          const Offset(0, 100),
          [colors.$1, colors.$2],
        ),
    );

  switch (id) {
    case 'bg_clouds':
      for (final c in const [
        (Offset(24, 22), 1.0),
        (Offset(72, 14), .8),
        (Offset(82, 42), .65),
      ]) {
        _cloud(canvas, c.$1, c.$2);
      }
    case 'bg_meadow':
      final grass = Path()
        ..moveTo(0, 76)
        ..quadraticBezierTo(25, 68, 50, 76)
        ..quadraticBezierTo(75, 84, 100, 74)
        ..lineTo(100, 100)
        ..lineTo(0, 100)
        ..close();
      canvas.drawPath(grass, fillPaint(const Color(0xFFA8DDA0)));
      for (final f in const [
        Offset(14, 88),
        Offset(34, 93),
        Offset(70, 90),
        Offset(88, 84),
      ]) {
        canvas
          ..drawCircle(f, 2.6, fillPaint(const Color(0xFFFFFFFF)))
          ..drawCircle(f, 1.1, fillPaint(const Color(0xFFFFC94D)));
      }
      _cloud(canvas, const Offset(70, 20), .7);
    case 'bg_sunset':
      canvas
        ..drawCircle(const Offset(50, 72), 17, fillPaint(const Color(0xFFFFE2A6)))
        ..drawRect(
          const Rect.fromLTWH(0, 78, 100, 22),
          fillPaint(const Color(0xFFB36FB6).withAlpha(120)),
        );
    case 'bg_night':
      final star = fillPaint(const Color(0xFFFFFFFF));
      for (final s in const [
        Offset(14, 16),
        Offset(30, 34),
        Offset(52, 12),
        Offset(70, 30),
        Offset(88, 54),
        Offset(18, 60),
        Offset(40, 22),
      ]) {
        canvas.drawCircle(s, 1.1, star);
      }
      canvas
        ..drawCircle(const Offset(80, 18), 7, fillPaint(const Color(0xFFFFF1C2)))
        ..drawCircle(
          const Offset(83, 16),
          6,
          fillPaint(const Color(0xFF2A2C5C)),
        );
  }
  canvas.restore();
}

void _cloud(Canvas canvas, Offset c, double scale) {
  final paint = fillPaint(const Color(0xFFFFFFFF).withAlpha(235));
  canvas
    ..drawOval(
      Rect.fromCenter(center: c, width: 22 * scale, height: 10 * scale),
      paint,
    )
    ..drawCircle(c.translate(-4 * scale, -3 * scale), 5 * scale, paint)
    ..drawCircle(c.translate(3 * scale, -4 * scale), 6 * scale, paint);
}

// ------------------------------------------------------------------ cabelo

/// [top] é o ponto mais alto da cabeça; [reach] a meia-largura aproximada.
void paintHair(Canvas canvas, String? id, Offset top, Color color) {
  final fill = fillPaint(color);
  final line = strokePaint(color, 3.2);
  switch (id) {
    case 'hair_tuft':
      canvas.drawPath(
        Path()
          ..moveTo(top.dx - 6, top.dy + 4)
          ..quadraticBezierTo(top.dx - 7, top.dy - 10, top.dx + 1, top.dy - 12)
          ..quadraticBezierTo(top.dx - 1, top.dy - 5, top.dx + 3, top.dy - 2)
          ..quadraticBezierTo(top.dx + 6, top.dy - 9, top.dx + 10, top.dy - 7)
          ..quadraticBezierTo(top.dx + 8, top.dy, top.dx + 6, top.dy + 4)
          ..close(),
        fill,
      );
    case 'hair_bangs':
      canvas.drawPath(
        Path()
          ..moveTo(top.dx - 15, top.dy + 9)
          ..quadraticBezierTo(top.dx - 14, top.dy - 5, top.dx, top.dy - 5)
          ..quadraticBezierTo(top.dx + 14, top.dy - 5, top.dx + 15, top.dy + 9)
          ..quadraticBezierTo(top.dx + 7, top.dy + 3, top.dx + 1, top.dy + 10)
          ..quadraticBezierTo(top.dx - 4, top.dy + 3, top.dx - 15, top.dy + 9)
          ..close(),
        fill,
      );
    case 'hair_bun':
      canvas
        ..drawCircle(Offset(top.dx, top.dy - 7), 7.5, fill)
        ..drawPath(
          Path()
            ..moveTo(top.dx - 8, top.dy + 3)
            ..quadraticBezierTo(top.dx, top.dy - 6, top.dx + 8, top.dy + 3)
            ..quadraticBezierTo(top.dx, top.dy - 1, top.dx - 8, top.dy + 3),
          fill,
        );
    case 'hair_pigtails':
      for (final side in const [-1.0, 1.0]) {
        final base = Offset(top.dx + side * 15, top.dy + 8);
        canvas
          ..drawPath(
            Path()
              ..moveTo(base.dx, base.dy)
              ..quadraticBezierTo(
                base.dx + side * 9,
                base.dy + 4,
                base.dx + side * 7,
                base.dy + 16,
              ),
            line,
          )
          ..drawCircle(base, 4.2, fill)
          ..drawCircle(
            Offset(base.dx + side * 7, base.dy + 16),
            3.4,
            fill,
          )
          ..drawCircle(base.translate(side * -1.5, -1), 1.6,
              fillPaint(const Color(0xFFFF8BA7)));
      }
  }
}

// ------------------------------------------------------------------- roupa

/// [neck] e [half]: centro e meia-largura da região do pescoço. Peixes não têm
/// pescoço: a roupa vira uma faixa vertical atrás da cabeça.
void paintOutfit(
  Canvas canvas,
  String? id,
  Offset neck,
  double half, {
  required bool fish,
}) {
  final color = switch (id) {
    'outfit_bandana' => const Color(0xFF4FB3A9),
    'outfit_bowtie' => const Color(0xFFE5566D),
    'outfit_collar' => const Color(0xFFF2C14E),
    'outfit_cape' => const Color(0xFFD64550),
    _ => null,
  };
  if (color == null) return;

  if (fish) {
    canvas.drawLine(
      Offset(neck.dx, neck.dy - half),
      Offset(neck.dx - 2, neck.dy + half),
      strokePaint(color, id == 'outfit_collar' ? 9 : 7),
    );
    return;
  }

  switch (id) {
    case 'outfit_bandana':
      canvas.drawPath(
        Path()
          ..moveTo(neck.dx - half - 1, neck.dy - 1)
          ..quadraticBezierTo(neck.dx, neck.dy + 3, neck.dx + half + 1, neck.dy - 1)
          ..lineTo(neck.dx + 1, neck.dy + half * .9 + 6)
          ..close(),
        fillPaint(color),
      );
      for (final dot in [
        neck.translate(-half * .4, 2),
        neck.translate(half * .4, 2),
        neck.translate(0, half * .5 + 3),
      ]) {
        canvas.drawCircle(dot, 1.1, fillPaint(const Color(0xFFFFFFFF)));
      }
    case 'outfit_bowtie':
      final c = neck.translate(0, 2);
      final paint = fillPaint(color);
      canvas
        ..drawPath(
          Path()
            ..moveTo(c.dx, c.dy)
            ..lineTo(c.dx - 10, c.dy - 6)
            ..lineTo(c.dx - 10, c.dy + 6)
            ..close(),
          paint,
        )
        ..drawPath(
          Path()
            ..moveTo(c.dx, c.dy)
            ..lineTo(c.dx + 10, c.dy - 6)
            ..lineTo(c.dx + 10, c.dy + 6)
            ..close(),
          paint,
        )
        ..drawCircle(c, 3, fillPaint(shade(color, -.18)));
    case 'outfit_collar':
      final band = strokePaint(color, 9);
      canvas.drawPath(
        Path()
          ..moveTo(neck.dx - half, neck.dy)
          ..quadraticBezierTo(neck.dx, neck.dy + 7, neck.dx + half, neck.dy),
        band,
      );
      final rib = strokePaint(shade(color, -.18), 1);
      for (var i = -3; i <= 3; i++) {
        final x = neck.dx + i * (half / 3.4);
        canvas.drawLine(
          Offset(x, neck.dy + 1 + (3 - i.abs()) * .8),
          Offset(x, neck.dy + 6 + (3 - i.abs()) * .8),
          rib,
        );
      }
    case 'outfit_cape':
      canvas
        ..drawPath(
          Path()
            ..moveTo(neck.dx - half - 2, neck.dy - 1)
            ..quadraticBezierTo(
              neck.dx - half - 14,
              neck.dy + 14,
              neck.dx - half - 9,
              neck.dy + 30,
            )
            ..lineTo(neck.dx + half + 9, neck.dy + 30)
            ..quadraticBezierTo(
              neck.dx + half + 14,
              neck.dy + 14,
              neck.dx + half + 2,
              neck.dy - 1,
            )
            ..quadraticBezierTo(neck.dx, neck.dy + 6, neck.dx - half - 2, neck.dy - 1)
            ..close(),
          fillPaint(color),
        )
        ..drawCircle(
          neck.translate(0, 2),
          2.8,
          fillPaint(const Color(0xFFFFC94D)),
        );
  }
}
