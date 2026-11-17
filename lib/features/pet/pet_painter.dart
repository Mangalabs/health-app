import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'pet_dna.dart';

/// Desenha o pet por camadas, num quadrado de 100 x 100 unidades:
/// sombra, partes de trás, corpo, padrão, partes da frente, rosto, acessório.
///
/// O mesmo desenho serve ao onboarding e à aba Pet; expressões e animações
/// (Fases G e H) entram como parâmetros novos, sem refazer as camadas.
class PetPainter extends CustomPainter {
  const PetPainter(this.dna);

  final PetDna dna;

  @override
  void paint(Canvas canvas, Size size) {
    final side = math.min(size.width, size.height);
    if (side <= 0) return;
    canvas
      ..save()
      ..translate((size.width - side) / 2, (size.height - side) / 2)
      ..scale(side / 100);
    _Scene(canvas, dna).paint();
    canvas.restore();
  }

  @override
  bool shouldRepaint(PetPainter oldDelegate) => oldDelegate.dna != dna;
}

/// Pet pronto para usar em telas, com rótulo de acessibilidade.
class PetView extends StatelessWidget {
  const PetView({super.key, required this.dna, this.size = 160});

  final PetDna dna;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Pet: ${dna.species.label}',
      image: true,
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: PetPainter(dna)),
      ),
    );
  }
}

Color _shade(Color color, double delta) {
  final hsl = HSLColor.fromColor(color);
  return hsl.withLightness((hsl.lightness + delta).clamp(0.0, 1.0)).toColor();
}

Path _oval(double cx, double cy, double rx, double ry) => Path()
  ..addOval(
    Rect.fromCenter(center: Offset(cx, cy), width: rx * 2, height: ry * 2),
  );

/// Variações sutis e estáveis, sorteadas a partir da `seed` do DNA.
class _Tune {
  _Tune(math.Random r)
    : width = 1 + (r.nextDouble() - .5) * .08,
      height = 1 + (r.nextDouble() - .5) * .08,
      spread = (r.nextDouble() - .5) * 2,
      ear = 1 + (r.nextDouble() - .5) * .14;

  final double width;
  final double height;

  /// Entre -1 e 1: afasta ou aproxima os olhos.
  final double spread;
  final double ear;
}

/// Onde ficam os olhos e o pescoço, para o rosto e os acessórios se alinharem.
class _Anchors {
  const _Anchors({
    required this.eyes,
    required this.eyeRadius,
    required this.headTop,
    required this.neck,
  });

  final List<Offset> eyes;
  final double eyeRadius;
  final Offset headTop;

  /// Centro e meia-largura (dx) da faixa do cachecol.
  final Offset neck;
}

const _ink = Color(0xFF2D2A3A);
const _blush = Color(0xFFFF8BA7);
const _inner = Color(0xFFF5B5C5);

class _Scene {
  _Scene(this.canvas, this.dna)
    : tune = _Tune(math.Random(dna.seed)),
      p = dna.primary,
      s = dna.secondary,
      dark = _shade(dna.primary, -.14);

  final Canvas canvas;
  final PetDna dna;
  final _Tune tune;
  final Color p;
  final Color s;
  final Color dark;

  Paint _fill(Color c) => Paint()..color = c;

  Paint _stroke(Color c, double w) => Paint()
    ..color = c
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  void paint() {
    _shadow();
    final anchors = switch (dna.species.bodyType) {
      BodyType.blob => _blob(),
      BodyType.fish => _fish(),
      BodyType.tall => _giraffe(),
    };
    _accessory(anchors);
  }

  void _shadow() {
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(50, 93), width: 54, height: 7),
      _fill(Colors.black.withValues(alpha: .09)),
    );
  }

  // ---------------------------------------------------------------- corpo

  void _drawBody(Path body) {
    canvas.drawPath(body, _fill(p));
    // Brilho suave no alto, dá volume sem contorno.
    canvas
      ..save()
      ..clipPath(body)
      ..drawOval(
        body.getBounds().deflate(3).translate(-4, -6).inflate(-4),
        _fill(Colors.white.withValues(alpha: .13)),
      )
      ..restore();
  }

  void _pattern(Path body, {Offset? bellyCenter, Offset? bellySize}) {
    if (dna.pattern == PetPattern.none) return;
    final rnd = math.Random(dna.seed ^ 0x5bd1e995);
    final bounds = body.getBounds();

    canvas
      ..save()
      ..clipPath(body);
    switch (dna.pattern) {
      case PetPattern.none:
        break;
      case PetPattern.belly:
        final c =
            bellyCenter ?? bounds.center.translate(0, bounds.height * .22);
        final sz = bellySize ?? Offset(bounds.width * .32, bounds.height * .27);
        canvas.drawOval(
          Rect.fromCenter(center: c, width: sz.dx * 2, height: sz.dy * 2),
          _fill(s),
        );
      case PetPattern.spots:
        final spot = _fill(dark.withValues(alpha: .55));
        final placed = <(Offset, double)>[];
        for (var i = 0; i < 120 && placed.length < 7; i++) {
          final at = Offset(
            bounds.left + rnd.nextDouble() * bounds.width,
            bounds.top + rnd.nextDouble() * bounds.height,
          );
          final r = 2.6 + rnd.nextDouble() * 3.4;
          // Só dentro do corpo, longe da borda, e sem encostar em outra mancha.
          final inside =
              body.contains(at) &&
              body.contains(at.translate(r, 0)) &&
              body.contains(at.translate(-r, 0)) &&
              body.contains(at.translate(0, r)) &&
              body.contains(at.translate(0, -r));
          final overlaps = placed.any(
            (o) => (o.$1 - at).distance < o.$2 + r + 2,
          );
          if (inside && !overlaps) {
            canvas.drawCircle(at, r, spot);
            placed.add((at, r));
          }
        }
      case PetPattern.stripes:
        final stripe = _stroke(dark.withValues(alpha: .5), 4.6);
        final vertical = dna.bodyType == BodyType.fish;
        for (var i = 0; i < 4; i++) {
          if (vertical) {
            final x = bounds.left + bounds.width * (.28 + i * .15);
            canvas.drawLine(
              Offset(x, bounds.top),
              Offset(x - 3, bounds.bottom),
              stripe,
            );
          } else {
            final x = bounds.left + bounds.width * (.28 + i * .15);
            canvas.drawLine(
              Offset(x, bounds.top),
              Offset(x + 3, bounds.top + bounds.height * .34),
              stripe,
            );
          }
        }
    }
    canvas.restore();
  }

  // ------------------------------------------------------------- rosto

  void _eyes(List<Offset> centers, double r) {
    for (final c in centers) {
      switch (dna.eyes) {
        case PetEyes.round:
          canvas
            ..drawCircle(c, r, _fill(_ink))
            ..drawCircle(
              c.translate(-r * .3, -r * .32),
              r * .34,
              _fill(Colors.white),
            );
        case PetEyes.happy:
          canvas.drawPath(
            Path()
              ..moveTo(c.dx - r, c.dy + r * .45)
              ..quadraticBezierTo(
                c.dx,
                c.dy - r * 1.25,
                c.dx + r,
                c.dy + r * .45,
              ),
            _stroke(_ink, 2.4),
          );
        case PetEyes.sparkle:
          canvas
            ..drawCircle(c, r * 1.2, _fill(_ink))
            ..drawCircle(
              c.translate(-r * .38, -r * .4),
              r * .48,
              _fill(Colors.white),
            )
            ..drawCircle(
              c.translate(r * .42, r * .42),
              r * .24,
              _fill(Colors.white),
            );
      }
    }
  }

  void _smile(Offset at, {double width = 8}) {
    canvas.drawPath(
      Path()
        ..moveTo(at.dx - width / 2, at.dy)
        ..quadraticBezierTo(
          at.dx,
          at.dy + width * .55,
          at.dx + width / 2,
          at.dy,
        ),
      _stroke(_ink, 1.9),
    );
  }

  void _cheeks(Offset left, Offset right, double r) {
    final paint = _fill(_blush.withValues(alpha: .35));
    canvas
      ..drawOval(
        Rect.fromCenter(center: left, width: r * 2, height: r * 1.3),
        paint,
      )
      ..drawOval(
        Rect.fromCenter(center: right, width: r * 2, height: r * 1.3),
        paint,
      );
  }

  // ------------------------------------------------------- blob (gato...)

  _Anchors _blob() {
    final w = tune.width;
    final h = tune.height;
    final body = _oval(50, 58, 35 * w, 32 * h);
    final eyeY = 52.0;
    final eyes = [
      Offset(38 - tune.spread * 1.5, eyeY),
      Offset(62 + tune.spread * 1.5, eyeY),
    ];

    switch (dna.species) {
      case PetSpecies.cat:
        // atrás: cauda e orelhas
        canvas.drawPath(
          Path()
            ..moveTo(82, 82)
            ..quadraticBezierTo(100, 80, 95, 56),
          _stroke(p, 7),
        );
        _catEar(left: true);
        _catEar(left: false);
        _drawBody(body);
        _pattern(body);
      case PetSpecies.dog:
        canvas.drawOval(
          Rect.fromCenter(center: const Offset(87, 74), width: 9, height: 18),
          _fill(dark),
        );
        _drawBody(body);
        _pattern(body);
        // frente: focinho e orelhas caídas
        canvas.drawOval(
          Rect.fromCenter(center: const Offset(50, 63), width: 30, height: 22),
          _fill(s),
        );
        _floppyEar(left: true);
        _floppyEar(left: false);
      case PetSpecies.otter:
        canvas
          ..save()
          ..translate(88, 78)
          ..rotate(-.45)
          ..drawOval(
            Rect.fromCenter(center: Offset.zero, width: 30, height: 12),
            _fill(dark),
          )
          ..restore();
        for (final x in const [27.0, 73.0]) {
          canvas
            ..drawCircle(Offset(x, 30 * tune.ear), 7.5, _fill(dark))
            ..drawCircle(Offset(x, 30 * tune.ear), 3.6, _fill(_inner));
        }
        _drawBody(body);
        _pattern(body);
        canvas.drawOval(
          Rect.fromCenter(center: const Offset(50, 62), width: 34, height: 22),
          _fill(s),
        );
        final dots = _fill(_ink.withValues(alpha: .35));
        for (final dy in const [59.0, 62.0, 65.0]) {
          canvas
            ..drawCircle(Offset(41, dy), .9, dots)
            ..drawCircle(Offset(59, dy), .9, dots);
        }
      default:
        _drawBody(body);
        _pattern(body);
    }

    // rosto
    _eyes(eyes, 4.4);
    _cheeks(const Offset(29, 61), const Offset(71, 61), 5);
    switch (dna.species) {
      case PetSpecies.cat:
        canvas.drawPath(
          Path()
            ..moveTo(46.6, 57.5)
            ..lineTo(53.4, 57.5)
            ..lineTo(50, 61.2)
            ..close(),
          _fill(const Color(0xFFE58AA0)),
        );
        final whisker = _stroke(_ink.withValues(alpha: .4), 1.1);
        for (final dy in const [-2.0, 2.0]) {
          canvas
            ..drawLine(
              Offset(34, 62 + dy / 2),
              Offset(17, 60 + dy * 2),
              whisker,
            )
            ..drawLine(
              Offset(66, 62 + dy / 2),
              Offset(83, 60 + dy * 2),
              whisker,
            );
        }
        _smile(const Offset(50, 64.5), width: 7);
      case PetSpecies.dog:
        canvas.drawOval(
          Rect.fromCenter(center: const Offset(50, 57), width: 10, height: 7),
          _fill(_ink),
        );
        canvas.drawCircle(const Offset(48, 55.8), 1.2, _fill(Colors.white));
        _smile(const Offset(50, 64), width: 9);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(47.4, 66, 5.2, 6),
            const Radius.circular(2.6),
          ),
          _fill(const Color(0xFFF08AA0)),
        );
      case PetSpecies.otter:
        canvas.drawOval(
          Rect.fromCenter(center: const Offset(50, 56.5), width: 9, height: 6),
          _fill(_ink),
        );
        _smile(const Offset(50, 64.5), width: 7);
      default:
        _smile(const Offset(50, 64.5));
    }

    return _Anchors(
      eyes: eyes,
      eyeRadius: 4.4,
      headTop: const Offset(50, 27),
      neck: const Offset(50, 80),
    );
  }

  void _catEar({required bool left}) {
    final k = tune.ear;
    Offset m(double x, double y) => Offset(left ? x : 100 - x, y);
    canvas
      ..drawPath(
        Path()
          ..moveTo(m(22, 42).dx, 42)
          ..lineTo(m(26, 14 - (k - 1) * 40).dx, 14 - (k - 1) * 40)
          ..lineTo(m(47, 28).dx, 28)
          ..close(),
        _fill(p),
      )
      ..drawPath(
        Path()
          ..moveTo(m(28, 38).dx, 38)
          ..lineTo(m(29, 22).dx, 22)
          ..lineTo(m(40, 30).dx, 30)
          ..close(),
        _fill(_inner),
      );
  }

  void _floppyEar({required bool left}) {
    canvas
      ..save()
      ..translate(left ? 21 : 79, 48)
      ..rotate(left ? .22 : -.22)
      ..drawOval(
        Rect.fromCenter(center: Offset.zero, width: 17, height: 32 * tune.ear),
        _fill(dark),
      )
      ..restore();
  }

  // -------------------------------------------------------------- peixe

  _Anchors _fish() {
    final w = tune.width;
    final h = tune.height;
    final body = _oval(47, 52, 34 * w, 26 * h);

    // atrás: cauda e nadadeira de cima
    canvas
      ..drawPath(
        Path()
          ..moveTo(20, 52)
          ..lineTo(0, 27)
          ..quadraticBezierTo(10, 52, 0, 77)
          ..close(),
        _fill(dark),
      )
      ..drawPath(
        Path()
          ..moveTo(34, 31)
          ..quadraticBezierTo(48, 8, 64, 30)
          ..close(),
        _fill(dark),
      );

    _drawBody(body);
    _pattern(
      body,
      bellyCenter: const Offset(47, 64),
      bellySize: const Offset(26, 11),
    );

    // frente: nadadeira lateral
    canvas
      ..save()
      ..translate(44, 60)
      ..rotate(-.5)
      ..drawOval(
        Rect.fromCenter(center: Offset.zero, width: 17, height: 9),
        _fill(dark),
      )
      ..restore();

    final eye = Offset(67, 46 - tune.spread);
    _eyes([eye], 5);
    _cheeks(const Offset(62, 58), const Offset(62, 58), 4.5);
    _smile(const Offset(75, 56), width: 6);

    final bubble = _stroke(Colors.white.withValues(alpha: .85), 1.4);
    canvas
      ..drawCircle(const Offset(86, 34), 3, bubble)
      ..drawCircle(const Offset(91, 24), 2, bubble);

    return _Anchors(
      eyes: [eye],
      eyeRadius: 5,
      headTop: const Offset(62, 28),
      neck: const Offset(54, 52),
    );
  }

  // ------------------------------------------------------------- girafa

  _Anchors _giraffe() {
    final w = tune.width;
    final h = tune.height;
    final bodyOval = _oval(50, 80, 27 * w, 15);
    final neck = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTRB(41, 32, 59, 84),
          const Radius.circular(9),
        ),
      );
    final head = _oval(50, 29, 20, 16 * h);
    final body = Path.combine(
      PathOperation.union,
      Path.combine(PathOperation.union, bodyOval, neck),
      head,
    );

    // atrás: pernas, rabo, chifrinhos e orelhas
    final legs = _fill(dark);
    canvas
      ..drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(33, 86, 9, 10),
          const Radius.circular(3),
        ),
        legs,
      )
      ..drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(58, 86, 9, 10),
          const Radius.circular(3),
        ),
        legs,
      )
      ..drawLine(const Offset(76, 78), const Offset(87, 90), _stroke(p, 3))
      ..drawCircle(const Offset(88, 91), 3, _fill(dark));
    for (final left in const [true, false]) {
      final x = left ? 42.0 : 58.0;
      final dir = left ? -1.0 : 1.0;
      canvas
        ..drawLine(Offset(x, 16), Offset(x + dir * 2, 6), _stroke(dark, 3))
        ..drawCircle(Offset(x + dir * 2, 5.5), 3, _fill(dark));
      canvas
        ..save()
        ..translate(left ? 28 : 72, 26)
        ..rotate(left ? -.6 : .6)
        ..drawOval(
          Rect.fromCenter(center: Offset.zero, width: 11, height: 7),
          _fill(dark),
        )
        ..restore();
    }

    _drawBody(body);
    _pattern(
      body,
      bellyCenter: const Offset(50, 88),
      bellySize: const Offset(17, 8),
    );

    // frente: focinho
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(50, 38), width: 25, height: 15),
      _fill(s),
    );
    final eyes = [Offset(41 - tune.spread, 27), Offset(59 + tune.spread, 27)];
    _eyes(eyes, 3.6);
    final nostril = _fill(_ink.withValues(alpha: .55));
    canvas
      ..drawCircle(const Offset(46, 37), 1.3, nostril)
      ..drawCircle(const Offset(54, 37), 1.3, nostril);
    _smile(const Offset(50, 41.5), width: 6);
    _cheeks(const Offset(35, 34), const Offset(65, 34), 3.6);

    return _Anchors(
      eyes: eyes,
      eyeRadius: 3.6,
      headTop: const Offset(50, 13),
      neck: const Offset(50, 62),
    );
  }

  // --------------------------------------------------------- acessórios

  void _accessory(_Anchors a) {
    switch (dna.accessory) {
      case null:
        return;
      case PetAccessory.bow:
        final c = Offset(a.headTop.dx + 17, a.headTop.dy + 5);
        final color = _fill(_blush);
        canvas
          ..drawPath(
            Path()
              ..moveTo(c.dx, c.dy)
              ..lineTo(c.dx - 9, c.dy - 6)
              ..lineTo(c.dx - 9, c.dy + 6)
              ..close(),
            color,
          )
          ..drawPath(
            Path()
              ..moveTo(c.dx, c.dy)
              ..lineTo(c.dx + 9, c.dy - 6)
              ..lineTo(c.dx + 9, c.dy + 6)
              ..close(),
            color,
          )
          ..drawCircle(c, 3, _fill(_shade(_blush, -.12)));
      case PetAccessory.glasses:
        final ring = _stroke(_ink, 1.8);
        final r = a.eyeRadius * 1.9;
        for (final e in a.eyes) {
          canvas.drawCircle(e, r, ring);
        }
        if (a.eyes.length == 2) {
          canvas.drawLine(
            a.eyes[0].translate(r, 0),
            a.eyes[1].translate(-r, 0),
            ring,
          );
        }
      case PetAccessory.hat:
        final base = a.headTop;
        canvas
          ..drawPath(
            Path()
              ..moveTo(base.dx - 11, base.dy + 4)
              ..lineTo(base.dx, base.dy - 20)
              ..lineTo(base.dx + 11, base.dy + 4)
              ..close(),
            _fill(const Color(0xFF9D75CB)),
          )
          ..drawCircle(Offset(base.dx, base.dy - 20), 3.2, _fill(_blush));
      case PetAccessory.scarf:
        final n = a.neck;
        final band = _stroke(const Color(0xFFFF8BA7), 8);
        if (dna.bodyType == BodyType.fish) {
          canvas.drawLine(
            Offset(n.dx, n.dy - 22),
            Offset(n.dx - 2, n.dy + 22),
            band,
          );
        } else {
          final half = dna.bodyType == BodyType.tall ? 10.0 : 26.0;
          canvas
            ..drawPath(
              Path()
                ..moveTo(n.dx - half, n.dy)
                ..quadraticBezierTo(n.dx, n.dy + 8, n.dx + half, n.dy),
              band,
            )
            ..drawLine(
              Offset(n.dx + half - 6, n.dy + 4),
              Offset(n.dx + half - 4, n.dy + 16),
              _stroke(const Color(0xFFFF8BA7), 6),
            );
        }
    }
  }
}
