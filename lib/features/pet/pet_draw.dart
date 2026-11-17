import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'pet_dna.dart';
import 'pet_look.dart';

/// Peças de desenho compartilhadas pelas silhuetas: tintas, formas, rosto e
/// enfeites de humor. Tudo em coordenadas de um quadrado de 100 x 100.

const petInk = Color(0xFF2D2A3A);
const petBlush = Color(0xFFFF8BA7);
const petInner = Color(0xFFF5B5C5);
const _gold = Color(0xFFFFC94D);
const _tear = Color(0xFF8CC8F2);

Paint fillPaint(Color c) => Paint()..color = c;

Paint strokePaint(Color c, double w) => Paint()
  ..color = c
  ..style = PaintingStyle.stroke
  ..strokeWidth = w
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

Color shade(Color color, double delta) {
  final hsl = HSLColor.fromColor(color);
  return hsl.withLightness((hsl.lightness + delta).clamp(0.0, 1.0)).toColor();
}

Path ovalPath(double cx, double cy, double rx, double ry) => Path()
  ..addOval(
    Rect.fromCenter(center: Offset(cx, cy), width: rx * 2, height: ry * 2),
  );

Path starPath(Offset c, double outer, double inner, {int points = 5}) {
  final path = Path();
  for (var i = 0; i < points * 2; i++) {
    final r = i.isEven ? outer : inner;
    final a = -math.pi / 2 + i * math.pi / points;
    final at = Offset(c.dx + r * math.cos(a), c.dy + r * math.sin(a));
    if (i == 0) {
      path.moveTo(at.dx, at.dy);
    } else {
      path.lineTo(at.dx, at.dy);
    }
  }
  return path..close();
}

Path heartPath(Offset c, double s) => Path()
  ..moveTo(c.dx, c.dy + s * .9)
  ..cubicTo(
    c.dx - s * 1.6,
    c.dy - s * .1,
    c.dx - s * .7,
    c.dy - s * 1.3,
    c.dx,
    c.dy - s * .4,
  )
  ..cubicTo(
    c.dx + s * .7,
    c.dy - s * 1.3,
    c.dx + s * 1.6,
    c.dy - s * .1,
    c.dx,
    c.dy + s * .9,
  );

Path dropPath(Offset c, double s) => Path()
  ..moveTo(c.dx, c.dy - s)
  ..quadraticBezierTo(c.dx + s * .95, c.dy + s * .25, c.dx, c.dy + s)
  ..quadraticBezierTo(c.dx - s * .95, c.dy + s * .25, c.dx, c.dy - s);

/// Onde ficam os olhos, a boca e as bochechas de uma silhueta.
class FaceSpec {
  const FaceSpec({
    required this.eyes,
    required this.eyeRadius,
    required this.mouth,
    this.mouthWidth = 8,
    this.cheeks = const [],
    this.cheekRadius = 5,
  });

  final List<Offset> eyes;
  final double eyeRadius;
  final Offset mouth;
  final double mouthWidth;
  final List<Offset> cheeks;
  final double cheekRadius;
}

/// Rosto completo: olhos e boca conforme o humor (ou o DNA, quando calmo).
void paintFace(
  Canvas canvas,
  PetDna dna,
  PetLook look,
  FaceSpec f, {
  required Color lid,
  bool tongue = false,
  Color lineColor = petInk,
}) {
  _cheeks(canvas, look, f);
  for (var i = 0; i < f.eyes.length; i++) {
    _eye(
      canvas,
      f.eyes[i],
      f.eyeRadius,
      dna.eyes,
      look.mood,
      lid,
      i,
      f.eyes.length,
      lineColor,
    );
  }
  _mouth(
    canvas,
    dna.mouth,
    look.mood,
    f.mouth,
    f.mouthWidth,
    tongue: tongue,
    lineColor: lineColor,
  );
}

void _cheeks(Canvas canvas, PetLook look, FaceSpec f) {
  final color = switch (look.mood) {
    PetMood.happy || PetMood.dazzled || PetMood.proud => petBlush.withValues(
      alpha: .5,
    ),
    PetMood.sad => petBlush.withValues(alpha: .15),
    PetMood.sick => const Color(0xFF9BCB8A).withValues(alpha: .5),
    _ => petBlush.withValues(alpha: .35),
  };
  // Duas camadas, uma mais larga e fraca por baixo: bochecha macia.
  for (final c in f.cheeks) {
    canvas
      ..drawOval(
        Rect.fromCenter(
          center: c,
          width: f.cheekRadius * 2.3,
          height: f.cheekRadius * 1.65,
        ),
        fillPaint(color.withValues(alpha: color.a * .45)),
      )
      ..drawOval(
        Rect.fromCenter(
          center: c,
          width: f.cheekRadius * 1.7,
          height: f.cheekRadius * 1.15,
        ),
        fillPaint(color),
      );
  }
}

void _roundEye(
  Canvas canvas,
  Offset c,
  double r,
  Color lineColor, {
  double shine = .34,
}) {
  canvas
    ..drawCircle(c, r, fillPaint(lineColor))
    ..drawCircle(c.translate(-r * .3, -r * .32), r * shine, fillPaint(Colors.white))
    ..drawCircle(
      c.translate(r * .36, r * .4),
      r * shine * .42,
      fillPaint(Colors.white.withValues(alpha: .85)),
    );
}

void _arcEye(
  Canvas canvas,
  Offset c,
  double r,
  Color lineColor, {
  bool up = true,
}) {
  final bend = up ? -1.25 : 1.25;
  canvas.drawPath(
    Path()
      ..moveTo(c.dx - r, c.dy + (up ? r * .45 : -r * .1))
      ..quadraticBezierTo(
        c.dx,
        c.dy + r * bend,
        c.dx + r,
        c.dy + (up ? r * .45 : -r * .1),
      ),
    strokePaint(lineColor, 2.4),
  );
}

void _eye(
  Canvas canvas,
  Offset c,
  double r,
  PetEyes style,
  PetMood mood,
  Color lid,
  int index,
  int count,
  Color lineColor,
) {
  final isLeft = index == 0;
  switch (mood) {
    case PetMood.sleepy:
      _arcEye(canvas, c, r, lineColor, up: false);
      return;
    case PetMood.happy:
      _arcEye(canvas, c, r, lineColor);
      return;
    case PetMood.dazzled:
      canvas
        ..drawPath(starPath(c, r * 1.5, r * .68), fillPaint(_gold))
        ..drawCircle(c.translate(-r * .25, -r * .2), r * .22, fillPaint(Colors.white));
      return;
    case PetMood.sick:
      final spiral = Path();
      const turns = 2.6 * math.pi;
      for (var t = 0.0; t <= turns; t += .25) {
        final rad = r * (.12 + .95 * t / turns);
        final at = Offset(c.dx + rad * math.cos(t), c.dy + rad * math.sin(t));
        if (t == 0) {
          spiral.moveTo(at.dx, at.dy);
        } else {
          spiral.lineTo(at.dx, at.dy);
        }
      }
      canvas.drawPath(spiral, strokePaint(lineColor, 1.5));
      return;
    case PetMood.sad:
      _roundEye(canvas, c, r, lineColor, shine: .46);
      final dir = isLeft ? 1.0 : -1.0;
      canvas.drawLine(
        c.translate(-dir * r * 1.1, -r * 1.35),
        c.translate(dir * r * 1.1, -r * 2.05),
        strokePaint(lineColor, 1.6),
      );
      return;
    case PetMood.tired:
      _roundEye(canvas, c, r, lineColor);
      canvas
        ..drawArc(
          Rect.fromCenter(center: c, width: r * 2.5, height: r * 2.5),
          math.pi,
          math.pi,
          true,
          fillPaint(lid),
        )
        ..drawLine(
          c.translate(-r * 1.15, 0),
          c.translate(r * 1.15, 0),
          strokePaint(lineColor, 1.8),
        )
        ..drawPath(
          Path()
            ..moveTo(c.dx - r * .9, c.dy + r * 1.55)
            ..quadraticBezierTo(c.dx, c.dy + r * 2, c.dx + r * .9, c.dy + r * 1.55),
          strokePaint(lineColor.withValues(alpha: .25), 1.2),
        );
      return;
    case PetMood.proud:
      _roundEye(canvas, c, r, lineColor, shine: .4);
      canvas.drawPath(
        Path()
          ..moveTo(c.dx - r * 1.1, c.dy - r * 1.55)
          ..quadraticBezierTo(c.dx, c.dy - r * 2.3, c.dx + r * 1.1, c.dy - r * 1.55),
        strokePaint(lineColor, 1.6),
      );
      return;
    case PetMood.calm:
      break;
  }

  switch (style) {
    case PetEyes.round:
      _roundEye(canvas, c, r, lineColor);
    case PetEyes.happy:
      _arcEye(canvas, c, r, lineColor);
    case PetEyes.sparkle:
      canvas
        ..drawCircle(c, r * 1.2, fillPaint(lineColor))
        ..drawCircle(c.translate(-r * .38, -r * .4), r * .48, fillPaint(Colors.white))
        ..drawCircle(c.translate(r * .42, r * .42), r * .24, fillPaint(Colors.white));
    case PetEyes.lashes:
      _roundEye(canvas, c, r, lineColor);
      final dir = isLeft ? -1.0 : 1.0;
      final lash = strokePaint(lineColor, 1.5);
      for (final a in const [-.15, .35, .85]) {
        final from = c.translate(dir * r * math.cos(a + .3), -r * math.sin(a + .3));
        canvas.drawLine(
          from,
          from.translate(dir * r * .8 * math.cos(a), -r * .8 * math.sin(a) - r * .1),
          lash,
        );
      }
    case PetEyes.dots:
      canvas.drawCircle(c, r * .74, fillPaint(lineColor));
    case PetEyes.wink:
      if (count == 2 && index == 1) {
        _arcEye(canvas, c, r, lineColor);
      } else {
        _roundEye(canvas, c, r, lineColor);
      }
  }
}

void _mouth(
  Canvas canvas,
  PetMouth style,
  PetMood mood,
  Offset at,
  double w, {
  required bool tongue,
  required Color lineColor,
}) {
  final line = strokePaint(lineColor, 1.9);
  void smile(double depth) => canvas.drawPath(
    Path()
      ..moveTo(at.dx - w / 2, at.dy)
      ..quadraticBezierTo(at.dx, at.dy + w * depth, at.dx + w / 2, at.dy),
    line,
  );

  void openMouth(double scale) {
    final half = w * .55 * scale;
    final path = Path()
      ..moveTo(at.dx - half, at.dy - 1)
      ..quadraticBezierTo(at.dx, at.dy + w * .55 * scale + 2, at.dx + half, at.dy - 1)
      ..close();
    canvas
      ..drawPath(path, fillPaint(lineColor))
      ..save()
      ..clipPath(path)
      ..drawOval(
        Rect.fromCenter(center: at.translate(0, w * .42 * scale), width: half * 1.3, height: w * .4),
        fillPaint(const Color(0xFFF08AA0)),
      )
      ..restore();
  }

  switch (mood) {
    case PetMood.happy:
    case PetMood.dazzled:
      openMouth(1.1);
    case PetMood.proud:
      canvas.drawPath(
        Path()
          ..moveTo(at.dx - w * .5, at.dy + 1)
          ..quadraticBezierTo(at.dx + w * .1, at.dy + w * .5, at.dx + w * .55, at.dy - w * .15),
        line,
      );
    case PetMood.sad:
      canvas.drawPath(
        Path()
          ..moveTo(at.dx - w * .4, at.dy + 2.6)
          ..quadraticBezierTo(at.dx, at.dy - w * .35, at.dx + w * .4, at.dy + 2.6),
        line,
      );
    case PetMood.sick:
      canvas.drawPath(
        Path()
          ..moveTo(at.dx - w * .5, at.dy + 1)
          ..quadraticBezierTo(at.dx - w * .25, at.dy - 2, at.dx, at.dy + 1)
          ..quadraticBezierTo(at.dx + w * .25, at.dy + 4, at.dx + w * .5, at.dy + 1),
        line,
      );
    case PetMood.tired:
    case PetMood.sleepy:
      canvas.drawOval(
        Rect.fromCenter(center: at.translate(0, 1.5), width: w * .42, height: w * .5),
        fillPaint(lineColor.withValues(alpha: .75)),
      );
    case PetMood.calm:
      switch (style) {
        case PetMouth.smile:
          smile(.55);
          if (tongue) {
            canvas.drawRRect(
              RRect.fromRectAndRadius(
                Rect.fromLTWH(at.dx - 2.6, at.dy + 2.2, 5.2, 6),
                const Radius.circular(2.6),
              ),
              fillPaint(const Color(0xFFF08AA0)),
            );
          }
        case PetMouth.open:
          openMouth(1);
        case PetMouth.kitty:
          final half = w * .28;
          canvas.drawPath(
            Path()
              ..moveTo(at.dx - half * 2, at.dy)
              ..quadraticBezierTo(at.dx - half, at.dy + w * .5, at.dx, at.dy)
              ..quadraticBezierTo(at.dx + half, at.dy + w * .5, at.dx + half * 2, at.dy),
            line,
          );
      }
  }
}

/// Enfeites do humor: lágrima, suor, termômetro, estrelinhas, coraçõezinhos, Zzz.
void paintMoodOverlay(
  Canvas canvas,
  PetLook look,
  FaceSpec f,
  Offset headTop, {
  double reach = 24,
}) {
  final left = Offset(headTop.dx - reach, headTop.dy + 6);
  final right = Offset(headTop.dx + reach, headTop.dy + 6);
  switch (look.mood) {
    case PetMood.calm:
      return;
    case PetMood.happy:
      canvas
        ..drawPath(starPath(right.translate(2, -4), 3.4, 1.5), fillPaint(_gold))
        ..drawPath(starPath(left.translate(-2, 2), 2.4, 1.1), fillPaint(_gold));
    case PetMood.proud:
      canvas
        ..drawPath(starPath(right.translate(4, -6), 4.4, 1.9), fillPaint(_gold))
        ..drawPath(starPath(left.translate(-4, -2), 3, 1.3), fillPaint(_gold))
        ..drawPath(starPath(right.translate(-2, 12), 2.2, 1), fillPaint(_gold));
    case PetMood.dazzled:
      canvas
        ..drawPath(heartPath(right.translate(3, -6), 3.4), fillPaint(petBlush))
        ..drawPath(heartPath(left.translate(-3, -2), 2.7), fillPaint(petBlush))
        ..drawPath(starPath(right.translate(-1, 14), 2.4, 1.1), fillPaint(_gold));
    case PetMood.sad:
      if (f.eyes.isNotEmpty) {
        final e = f.eyes.first;
        canvas.drawPath(
          dropPath(e.translate(-.5, f.eyeRadius * 2.7), 2.7),
          fillPaint(_tear),
        );
      }
    case PetMood.sick:
      canvas.drawPath(dropPath(right.translate(-3, 2), 2.9), fillPaint(_tear));
      // termômetro de lado, saindo da boca
      canvas
        ..save()
        ..translate(f.mouth.dx + f.mouthWidth * .55, f.mouth.dy + 1.5)
        ..rotate(.55)
        ..drawRRect(
          RRect.fromRectAndRadius(const Rect.fromLTWH(0, -1.6, 16, 3.2), const Radius.circular(1.6)),
          fillPaint(Colors.white),
        )
        ..drawRRect(
          RRect.fromRectAndRadius(const Rect.fromLTWH(10, -1.6, 6, 3.2), const Radius.circular(1.6)),
          fillPaint(const Color(0xFFE5566D)),
        )
        ..restore();
    case PetMood.tired:
      canvas.drawPath(dropPath(right.translate(-3, 6), 2.4), fillPaint(_tear));
    case PetMood.sleepy:
      final z = strokePaint(const Color(0xFF7A78D6), 2);
      void zed(Offset o, double s) => canvas.drawPath(
        Path()
          ..moveTo(o.dx, o.dy)
          ..lineTo(o.dx + s, o.dy)
          ..lineTo(o.dx, o.dy + s)
          ..lineTo(o.dx + s, o.dy + s),
        z,
      );
      zed(right.translate(-2, -4), 7);
      zed(right.translate(8, -12), 5);
  }
}
