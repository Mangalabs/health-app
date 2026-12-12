import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'mascot/mascot.dart';
import 'mascot/mascot_view.dart';
import 'pet_dna.dart';
import 'pet_cosmetics.dart';
import 'pet_draw.dart';
import 'pet_loadout.dart';
import 'pet_look.dart';

/// Desenha o pet por camadas, num quadrado de 100 x 100 unidades:
/// sombra, partes de trás, corpo, padrão, partes da frente, músculos, rosto,
/// enfeites do humor e acessório.
///
/// [PetDna] define quem o pet é (espécie, cores, olhos); [PetLook] define como
/// ele está agora (humor, volume do corpo, músculos, palidez, de cama).
class PetPainter extends CustomPainter {
  const PetPainter(
    this.dna, {
    this.look = PetLook.normal,
    this.loadout = PetLoadout.none,
  });

  final PetDna dna;
  final PetLook look;

  /// Itens da loja que o pet está usando (cabelo, roupa, pele, cenário).
  final PetLoadout loadout;

  @override
  void paint(Canvas canvas, Size size) {
    final side = math.min(size.width, size.height);
    if (side <= 0) return;
    canvas
      ..save()
      ..translate((size.width - side) / 2, (size.height - side) / 2)
      ..scale(side / 100);
    paintBackground(canvas, loadout.background);
    // A "pele" só troca as cores; o corpo continua sendo o do DNA e do humor.
    final skin = skinColors(loadout.skin);
    final effective = skin == null
        ? dna
        : dna.copyWith(
            primaryColor: _hex(skin.$1),
            secondaryColor: _hex(skin.$2),
          );
    _Scene(canvas, effective, look, loadout).paint();
    canvas.restore();
  }

  static String _hex(Color c) =>
      '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

  @override
  bool shouldRepaint(PetPainter oldDelegate) =>
      oldDelegate.dna != dna ||
      oldDelegate.look != look ||
      oldDelegate.loadout != loadout;
}

/// Pet pronto para usar em telas, com rótulo de acessibilidade.
///
/// Espécies com mascote ilustrado usam as imagens aprovadas, sem cores, itens
/// da loja nem mudança de corpo; as demais seguem desenhadas pelo [PetPainter].
class PetView extends StatelessWidget {
  const PetView({
    super.key,
    required this.dna,
    this.look = PetLook.normal,
    this.loadout = PetLoadout.none,
    this.size = 160,
    this.expression,
    this.outfit = MascotOutfit.casual,
  });

  final PetDna dna;
  final PetLook look;
  final PetLoadout loadout;
  final double size;

  /// Rosto do mascote; sem ele, vale o que combina com o humor de [look].
  final MascotExpression? expression;

  /// Roupa do mascote. Não muda sozinha com a rotina nem com o horário.
  final MascotOutfit outfit;

  /// Abaixo disto o mascote mostra só cabeça e ombros.
  static const portraitBelow = 120.0;

  @override
  Widget build(BuildContext context) {
    final mascot = Mascot.of(dna.species);
    if (mascot != null) {
      return MascotView(
        mascot: mascot,
        expression: expression ?? mascotExpressionFor(look.mood),
        outfit: outfit,
        framing: size < portraitBelow
            ? MascotFraming.portrait
            : MascotFraming.full,
        size: size,
      );
    }
    return Semantics(
      label: 'Pet: ${dna.species.label}, ${look.mood.label.toLowerCase()}',
      image: true,
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: PetPainter(dna, look: look, loadout: loadout),
        ),
      ),
    );
  }
}

/// Variações sutis e estáveis, sorteadas a partir da `seed` do DNA.
class _Tune {
  _Tune(math.Random r)
    : width = 1 + (r.nextDouble() - .5) * .06,
      height = 1 + (r.nextDouble() - .5) * .06,
      spread = (r.nextDouble() - .5) * 2,
      ear = 1 + (r.nextDouble() - .5) * .14;

  final double width;
  final double height;

  /// Entre -1 e 1: afasta ou aproxima os olhos.
  final double spread;
  final double ear;
}

/// Pontos de referência de uma silhueta, para rosto, músculos e acessórios.
class _Anchors {
  const _Anchors({
    required this.face,
    required this.headTop,
    required this.neck,
    required this.neckHalf,
    required this.lid,
    this.shoulders,
    this.abs,
    this.tongue = false,
    this.reach = 24,
  });

  final FaceSpec face;
  final Offset headTop;

  /// Centro da faixa do cachecol e sua meia-largura.
  final Offset neck;
  final double neckHalf;

  /// Cor ao redor dos olhos (a pálpebra cansada usa esta cor).
  final Color lid;
  final (Offset, Offset)? shoulders;
  final Offset? abs;
  final bool tongue;
  final double reach;
}

class _Scene {
  _Scene(this.canvas, this.dna, this.look, this.loadout)
    : tune = _Tune(math.Random(dna.seed)),
      p = look.tint(dna.primary),
      s = look.tint(dna.secondary),
      vx = look.volume.width,
      vy = look.volume.height {
    dark = shade(p, -.14);
  }

  final Canvas canvas;
  final PetDna dna;
  final PetLook look;
  final PetLoadout loadout;
  final _Tune tune;
  final Color p;
  final Color s;
  final double vx;
  final double vy;
  late final Color dark;

  void paint() {
    canvas.save();
    _posture();
    if (look.inBed) _pillow();
    if (!look.inBed) _shadow();
    final a = switch (dna.bodyType) {
      BodyType.sitting => _cat(),
      BodyType.standing => _dog(),
      BodyType.upright => _otter(),
      BodyType.fish => _fish(),
      BodyType.tall => _giraffe(),
      BodyType.bunny => _rabbit(),
    };
    _muscles(a);
    paintFace(canvas, dna, look, a.face, lid: a.lid, tongue: a.tongue);
    paintMoodOverlay(canvas, look, a.face, a.headTop, reach: a.reach);
    paintOutfit(
      canvas,
      loadout.outfit,
      a.neck,
      a.neckHalf,
      fish: dna.bodyType == BodyType.fish,
    );
    paintHair(canvas, loadout.hair, a.headTop, hairColor(dna.primary));
    _accessory(a);
    canvas.restore();
    if (look.inBed) _blanket(a);
  }

  /// Achata, estica ou inclina o pet conforme o humor, com o chão como eixo.
  void _posture() {
    final (sx, sy, rot) = switch (look.mood) {
      PetMood.sad => (1.02, .95, 0.0),
      PetMood.tired => (1.03, .93, 0.0),
      PetMood.sleepy => (1.02, .94, 0.0),
      PetMood.sick => (1.0, .97, .04),
      PetMood.proud => (.99, 1.03, 0.0),
      _ => (1.0, 1.0, 0.0),
    };
    canvas
      ..translate(50, 93)
      ..rotate(rot)
      ..scale(sx, sy)
      ..translate(-50, -93);
  }

  void _shadow() {
    canvas
      ..drawOval(
        Rect.fromCenter(center: const Offset(50, 93), width: 64, height: 9),
        fillPaint(Colors.black.withValues(alpha: .05)),
      )
      ..drawOval(
        Rect.fromCenter(center: const Offset(50, 93), width: 48, height: 6),
        fillPaint(Colors.black.withValues(alpha: .08)),
      );
  }

  // ----------------------------------------------------------- cama

  void _pillow() {
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(14, 30, 72, 34),
        const Radius.circular(16),
      ),
      fillPaint(const Color(0xFFEFE9FB)),
    );
  }

  void _blanket(_Anchors a) {
    final top = a.neck.dy + 9;
    final rect = Rect.fromLTRB(3, top, 97, 96);
    canvas
      ..drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(14)),
        fillPaint(const Color(0xFFB9A0E8)),
      )
      ..drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(3, top, 97, top + 9),
          const Radius.circular(8),
        ),
        fillPaint(const Color(0xFFDCCDF5)),
      );
    for (var i = 0; i < 4; i++) {
      canvas.drawCircle(
        Offset(18 + i * 21.0, top + 20 + (i.isOdd ? 6 : 0)),
        3,
        fillPaint(Colors.white.withValues(alpha: .35)),
      );
    }
  }

  // ---------------------------------------------------------------- corpo

  /// Peça de pelúcia: cor base, uma meia-lua mais escura embaixo à direita e um
  /// brilho macio no alto à esquerda. Dá volume sem precisar de contorno.
  void _plush(Path part, Color base, {double dim = .08, double glow = .3}) {
    final b = part.getBounds();
    canvas
      ..drawPath(part, fillPaint(base))
      ..save()
      ..clipPath(part)
      ..drawPath(
        Path.combine(
          PathOperation.difference,
          part,
          part.shift(Offset(-b.width * .07, -b.height * .09)),
        ),
        fillPaint(shade(base, -dim)),
      )
      ..drawOval(
        Rect.fromLTWH(
          b.left + b.width * .1,
          b.top + b.height * .07,
          b.width * .44,
          b.height * .27,
        ),
        fillPaint(Colors.white.withValues(alpha: glow * .45)),
      )
      ..drawOval(
        Rect.fromLTWH(
          b.left + b.width * .16,
          b.top + b.height * .11,
          b.width * .3,
          b.height * .15,
        ),
        fillPaint(Colors.white.withValues(alpha: glow * .8)),
      )
      ..restore();
  }

  void _drawBody(Path body) => _plush(body, p);

  /// Cauda ou perninha fina: um tubinho com a sombra por baixo e um brilho.
  void _plushTube(Path path, Color base, double width) {
    canvas
      ..drawPath(path, strokePaint(shade(base, -.09), width))
      ..drawPath(path.shift(Offset(-width * .1, -width * .1)), strokePaint(base, width * .78))
      ..drawPath(
        path.shift(Offset(-width * .2, -width * .22)),
        strokePaint(Colors.white.withValues(alpha: .22), width * .26),
      );
  }

  Path _rrect(Offset c, double w, double h, double r) => Path()
    ..addRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: c, width: w, height: h),
        Radius.circular(r),
      ),
    );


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
          fillPaint(s),
        );
      case PetPattern.spots:
        final spot = fillPaint(dark.withValues(alpha: .55));
        final placed = <(Offset, double)>[];
        for (var i = 0; i < 140 && placed.length < 7; i++) {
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
        final stripe = strokePaint(dark.withValues(alpha: .5), 4.6);
        final vertical = dna.bodyType == BodyType.fish;
        for (var i = 0; i < 4; i++) {
          final x = bounds.left + bounds.width * (.28 + i * .15);
          if (vertical) {
            canvas.drawLine(
              Offset(x, bounds.top),
              Offset(x - 3, bounds.bottom),
              stripe,
            );
          } else {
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

  // ------------------------------------------------------------- músculos

  void _muscles(_Anchors a) {
    final level = look.muscle.index;
    if (level == 0) return;
    final shoulders = a.shoulders;
    if (shoulders != null) {
      _arm(shoulders.$1, -1, level);
      _arm(shoulders.$2, 1, level);
    }
    final abs = a.abs;
    if (abs != null && level >= 2) {
      final line = strokePaint(dark.withValues(alpha: .38), 1.2);
      canvas
        ..drawLine(abs.translate(0, -5), abs.translate(0, 9), line)
        ..drawLine(abs.translate(-5.5, -1), abs.translate(5.5, -1), line)
        ..drawLine(abs.translate(-5.5, 4.5), abs.translate(5.5, 4.5), line);
      if (level >= 3) {
        canvas
          ..drawPath(
            Path()
              ..moveTo(abs.dx - 12, abs.dy - 9)
              ..quadraticBezierTo(abs.dx - 6, abs.dy - 4, abs.dx - .8, abs.dy - 8),
            line,
          )
          ..drawPath(
            Path()
              ..moveTo(abs.dx + 12, abs.dy - 9)
              ..quadraticBezierTo(abs.dx + 6, abs.dy - 4, abs.dx + .8, abs.dy - 8),
            line,
          );
      }
    }
  }

  void _arm(Offset shoulder, double dir, int level) {
    final arm = shade(p, -.04);
    final width = const [0.0, 6.5, 9.0, 11.0][level];
    Offset at(double dx, double dy) => shoulder.translate(dir * dx, dy);
    final (elbow, hand) = switch (level) {
      1 => (at(3, 7), at(4, 15)),
      2 => (at(5, 9), at(6, 19)),
      _ => (at(12, 3), at(13, -10)),
    };

    void limb(Color color, double extra) {
      final paint = strokePaint(color, width + extra);
      canvas
        ..drawLine(shoulder, elbow, paint)
        ..drawLine(elbow, hand, paint);
    }

    limb(dark, 1.8);
    limb(arm, 0);
    if (level >= 2) {
      final bump = level >= 3
          ? Offset.lerp(shoulder, elbow, .55)!.translate(0, -3)
          : Offset.lerp(shoulder, elbow, .6)!;
      canvas
        ..drawCircle(bump, width * .66 + .9, fillPaint(dark))
        ..drawCircle(bump, width * .66, fillPaint(arm));
    }
    canvas.drawCircle(hand, width * .55, fillPaint(s));
  }

  // -------------------------------------------------------------- gato

  _Anchors _cat() {
    final headRx = 27 + (vx - 1) * 7;
    final torso = ovalPath(50, 74, 21 * vx * tune.width, 19 * vy);
    final head = ovalPath(50, 41, headRx, 22 * tune.height);
    final body = Path.combine(PathOperation.union, torso, head);

    // atrás: cauda enrolada e orelhas
    final tx = 50 + 21 * vx - 2;
    _plushTube(
      Path()
        ..moveTo(tx, 86)
        ..cubicTo(tx + 22, 90, tx + 30, 64, tx + 16, 57),
      p,
      7,
    );
    _plush(ovalPath(tx + 16, 57, 3.8, 3.8), dark, dim: .06);
    _catEar(left: true, headRx: headRx);
    _catEar(left: false, headRx: headRx);

    _drawBody(body);
    _pattern(
      body,
      bellyCenter: const Offset(50, 80),
      bellySize: Offset(12 * vx, 11),
    );

    // frente: patinhas, focinho e bigodes
    for (final x in const [41.0, 59.0]) {
      _plush(ovalPath(x, 89, 7, 6), s, dim: .06);
    }
    canvas.drawPath(
      Path()
        ..moveTo(46.6, 46.8)
        ..lineTo(53.4, 46.8)
        ..lineTo(50, 50.4)
        ..close(),
      fillPaint(const Color(0xFFE58AA0)),
    );
    final whisker = strokePaint(petInk.withValues(alpha: .4), 1.1);
    for (final dy in const [-2.0, 2.0]) {
      canvas
        ..drawLine(Offset(34, 50 + dy / 2), Offset(17, 47 + dy * 2), whisker)
        ..drawLine(Offset(66, 50 + dy / 2), Offset(83, 47 + dy * 2), whisker);
    }

    return _Anchors(
      face: FaceSpec(
        eyes: [
          Offset(38.5 - tune.spread * 1.2, 41.5),
          Offset(61.5 + tune.spread * 1.2, 41.5),
        ],
        eyeRadius: 4.4,
        mouth: const Offset(50, 54),
        mouthWidth: 7,
        cheeks: const [Offset(29.5, 50), Offset(70.5, 50)],
      ),
      headTop: const Offset(50, 19),
      neck: const Offset(50, 62),
      neckHalf: 19 + (vx - 1) * 10,
      lid: p,
      shoulders: (
        Offset(50 - 20 * vx, 70),
        Offset(50 + 20 * vx, 70),
      ),
      abs: const Offset(50, 77),
    );
  }

  void _catEar({required bool left, required double headRx}) {
    final k = (tune.ear - 1) * 40;
    final out = headRx - 27;
    Offset m(double x, double y) =>
        Offset(left ? x - out * .5 : 100 - x + out * .5, y);
    _plush(
      Path()
        ..moveTo(m(23, 40).dx, 40)
        ..lineTo(m(27, 9 - k).dx, 9 - k)
        ..lineTo(m(47, 24).dx, 24)
        ..close(),
      p,
    );
    canvas.drawPath(
      Path()
        ..moveTo(m(29, 35).dx, 35)
        ..lineTo(m(30, 18 - k * .5).dx, 18 - k * .5)
        ..lineTo(m(40, 26).dx, 26)
        ..close(),
      fillPaint(petInner),
    );
  }

  // ----------------------------------------------------------- cachorro

  _Anchors _dog() {
    final headRx = 27 + (vx - 1) * 6;
    final torso = ovalPath(50, 72, 26 * vx * tune.width, 19 * vy);
    final head = ovalPath(50, 38, headRx, 23 * tune.height);
    final body = Path.combine(PathOperation.union, torso, head);

    // atrás: rabinho abanando e perninhas
    final tx = 50 + 25 * vx - 3;
    _plushTube(
      Path()
        ..moveTo(tx, 80)
        ..quadraticBezierTo(tx + 20, 82, tx + 14, 58),
      p,
      6.5,
    );
    final legX = 14 + (vx - 1) * 8;
    for (final x in [50 - legX, 50 + legX]) {
      _plush(_rrect(Offset(x, 85), 11, 16, 4.5), dark, dim: .06);
    }

    _drawBody(body);
    _pattern(
      body,
      bellyCenter: const Offset(50, 80),
      bellySize: Offset(15 * vx, 11),
    );

    // frente: patinhas, focinho, nariz e orelhas caídas
    for (final x in [50 - legX, 50 + legX]) {
      _plush(ovalPath(x, 92, 7, 4), s, dim: .06);
    }
    _plush(ovalPath(50, 50, 15, 10.5), s, dim: .06);
    canvas
      ..drawOval(
        Rect.fromCenter(center: const Offset(50, 43.5), width: 10, height: 7),
        fillPaint(petInk),
      )
      ..drawCircle(const Offset(48, 42.3), 1.2, fillPaint(Colors.white));
    for (final left in const [true, false]) {
      final at = Offset(left ? 50 - headRx + 2 : 50 + headRx - 2, 44);
      _plush(
        _rotated(
          ovalPath(at.dx, at.dy, 8.5, 16 * tune.ear),
          at,
          left ? .2 : -.2,
        ),
        dark,
      );
    }

    return _Anchors(
      face: FaceSpec(
        eyes: [
          Offset(38.5 - tune.spread * 1.2, 34.5),
          Offset(61.5 + tune.spread * 1.2, 34.5),
        ],
        eyeRadius: 4.3,
        mouth: const Offset(50, 53),
        mouthWidth: 9,
        cheeks: const [Offset(31, 45), Offset(69, 45)],
      ),
      headTop: const Offset(50, 15),
      neck: const Offset(50, 61),
      neckHalf: 21 + (vx - 1) * 10,
      lid: p,
      shoulders: (
        Offset(50 - 25 * vx, 68),
        Offset(50 + 25 * vx, 68),
      ),
      abs: const Offset(50, 76),
      tongue: true,
      reach: 26,
    );
  }

  // -------------------------------------------------------------- lontra

  _Anchors _otter() {
    final torso = ovalPath(50, 58, 24 * vx * tune.width, 36 * vy);

    // atrás: cauda grossa, pés e orelhinhas
    final tail = Offset(77 + (vx - 1) * 10, 89);
    _plush(_rotated(ovalPath(tail.dx, tail.dy, 16, 5.5), tail, -.32), dark);
    for (final x in const [37.0, 63.0]) {
      _plush(ovalPath(x, 92.5, 8.5, 4), dark, dim: .06);
    }
    for (final x in const [30.0, 70.0]) {
      _plush(ovalPath(x, 26 * tune.ear, 5.4, 5.4), dark, dim: .06);
      canvas.drawCircle(Offset(x, 26 * tune.ear), 2.6, fillPaint(petInner));
    }

    _drawBody(torso);
    _pattern(
      torso,
      bellyCenter: const Offset(50, 71),
      bellySize: Offset(15 * vx, 19),
    );

    // frente: focinho claro, nariz e a conchinha que a lontra segura
    _plush(ovalPath(50, 39, 18, 13.5), s, dim: .06);
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(50, 37.5), width: 9, height: 6),
      fillPaint(petInk),
    );
    final dots = fillPaint(petInk.withValues(alpha: .35));
    for (final dy in const [41.0, 43.5, 46.0]) {
      canvas
        ..drawCircle(Offset(41.5, dy), .9, dots)
        ..drawCircle(Offset(58.5, dy), .9, dots);
    }
    _shell(const Offset(50, 71));

    return _Anchors(
      face: FaceSpec(
        eyes: [
          Offset(41 - tune.spread, 32),
          Offset(59 + tune.spread, 32),
        ],
        eyeRadius: 3.9,
        mouth: const Offset(50, 43.5),
        mouthWidth: 6.5,
        cheeks: const [Offset(34, 40), Offset(66, 40)],
        cheekRadius: 4,
      ),
      headTop: const Offset(50, 22),
      neck: const Offset(50, 50),
      neckHalf: 18 + (vx - 1) * 10,
      lid: s,
      shoulders: (
        Offset(50 - 23 * vx, 56),
        Offset(50 + 23 * vx, 56),
      ),
    );
  }

  void _shell(Offset c) {
    canvas.drawPath(
      Path()
        ..moveTo(c.dx - 10, c.dy + 3)
        ..arcTo(
          Rect.fromCircle(center: c.translate(0, 3), radius: 10),
          math.pi,
          math.pi,
          false,
        )
        ..close(),
      fillPaint(const Color(0xFFFFB3C7)),
    );
    final rib = strokePaint(Colors.white.withValues(alpha: .6), .9);
    for (var i = 1; i < 5; i++) {
      final a = math.pi + i * math.pi / 5;
      canvas.drawLine(
        c.translate(0, 3),
        c.translate(10 * math.cos(a), 3 + 10 * math.sin(a)),
        rib,
      );
    }
    // mãozinhas segurando a concha
    for (final x in const [-9.0, 9.0]) {
      canvas.drawOval(
        Rect.fromCenter(center: c.translate(x, 2), width: 8, height: 8),
        fillPaint(dark),
      );
    }
  }

  // -------------------------------------------------------------- peixe

  _Anchors _fish() {
    final ry = 26 * (1 + (vx - 1) * 1.2) * tune.height;
    final rx = 34 * (1 + (vx - 1) * .35);
    const cy = 52.0;
    final top = cy - ry;
    final k = ry / 26;
    final body = ovalPath(47, cy, rx, ry);

    // atrás: cauda e nadadeira de cima
    final tailBase = 47 - rx + 6;
    _plush(
      Path()
        ..moveTo(tailBase, cy)
        ..lineTo(0, cy - 25 * k)
        ..quadraticBezierTo(10, cy, 0, cy + 25 * k)
        ..close(),
      dark,
    );
    _plush(
      Path()
        ..moveTo(34, top + 3)
        ..quadraticBezierTo(48, top - 22, 64, top + 4)
        ..close(),
      dark,
    );

    _drawBody(body);
    _pattern(
      body,
      bellyCenter: Offset(47, cy + 12 * k),
      bellySize: Offset(26 * rx / 34, 11 * k),
    );

    // frente: nadadeira lateral, que cresce com o músculo
    final m = look.muscle.index;
    final fin = Offset(44, cy + 8 * k);
    _plush(
      _rotated(
        ovalPath(fin.dx, fin.dy, (17 + 4.5 * m) / 2, (9 + 3.0 * m) / 2),
        fin,
        -.5,
      ),
      dark,
    );

    final bubble = strokePaint(Colors.white.withValues(alpha: .85), 1.4);
    canvas
      ..drawCircle(const Offset(86, 34), 3, bubble)
      ..drawCircle(const Offset(91, 24), 2, bubble);

    final eyeY = cy - ry * .23 - tune.spread;
    return _Anchors(
      face: FaceSpec(
        eyes: [Offset(47 + rx * .59, eyeY)],
        eyeRadius: 5,
        mouth: Offset(47 + rx * .82, cy + ry * .15),
        mouthWidth: 6,
        cheeks: [Offset(47 + rx * .44, cy + ry * .23)],
        cheekRadius: 4.5,
      ),
      headTop: Offset(47 + rx * .44, top + 2),
      neck: Offset(54, cy),
      neckHalf: ry * .85,
      lid: p,
      reach: 22,
    );
  }

  // ------------------------------------------------------------- girafa

  _Anchors _giraffe() {
    final h = tune.height;
    final bw = 27 * vx * tune.width;
    final neckHalf = 9 * (1 + (vx - 1) * .55);
    final bodyOval = ovalPath(50, 80, bw, 15 * vy);
    final neck = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(50 - neckHalf, 32, 50 + neckHalf, 84),
          Radius.circular(neckHalf),
        ),
      );
    final head = ovalPath(50, 29, 20, 16 * h);
    final body = Path.combine(
      PathOperation.union,
      Path.combine(PathOperation.union, bodyOval, neck),
      head,
    );

    // atrás: pernas, rabo, chifrinhos e orelhas
    final legX = 12.5 + (vx - 1) * 10;
    for (final x in [50 - legX, 50 + legX]) {
      _plush(_rrect(Offset(x, 91), 9, 10, 3), dark, dim: .06);
    }
    canvas.drawLine(
      Offset(50 + bw - 1, 78),
      Offset(50 + bw + 10, 90),
      strokePaint(p, 3),
    );
    _plush(ovalPath(50 + bw + 11, 91, 3, 3), dark, dim: .06);
    for (final left in const [true, false]) {
      final x = left ? 42.0 : 58.0;
      final dir = left ? -1.0 : 1.0;
      canvas.drawLine(
        Offset(x, 16),
        Offset(x + dir * 2, 6),
        strokePaint(dark, 3),
      );
      _plush(ovalPath(x + dir * 2, 5.5, 3, 3), dark, dim: .06);
      final ear = Offset(left ? 28 : 72, 26);
      _plush(
        _rotated(ovalPath(ear.dx, ear.dy, 5.5, 3.5), ear, left ? -.6 : .6),
        dark,
      );
    }

    _drawBody(body);
    _pattern(
      body,
      bellyCenter: const Offset(50, 88),
      bellySize: Offset(17 * vx, 8),
    );

    // frente: focinho e narinas
    final nostril = fillPaint(petInk.withValues(alpha: .55));
    _plush(ovalPath(50, 38, 12.5, 7.5), s, dim: .06);
    canvas
      ..drawCircle(const Offset(46, 37), 1.3, nostril)
      ..drawCircle(const Offset(54, 37), 1.3, nostril);

    return _Anchors(
      face: FaceSpec(
        eyes: [
          Offset(41 - tune.spread, 27),
          Offset(59 + tune.spread, 27),
        ],
        eyeRadius: 3.6,
        mouth: const Offset(50, 41.5),
        mouthWidth: 6,
        cheeks: const [Offset(35, 34), Offset(65, 34)],
        cheekRadius: 3.6,
      ),
      headTop: const Offset(50, 13),
      neck: const Offset(50, 62),
      neckHalf: neckHalf + 1,
      lid: p,
      shoulders: (Offset(50 - bw + 5, 76), Offset(50 + bw - 5, 76)),
      reach: 22,
    );
  }

  // ------------------------------------------------------------- coelho
  // Um bicho de pelúcia: cabeçona redonda, orelhas compridas que caem com o
  // humor, rabinho de algodão. Cada peça leva volume por [_plush].

  Path _rotated(Path path, Offset pivot, double angle) => path.transform(
    (Matrix4.identity()
          ..translateByDouble(pivot.dx, pivot.dy, 0, 1)
          ..rotateZ(angle)
          ..translateByDouble(-pivot.dx, -pivot.dy, 0, 1))
        .storage,
  );

  _Anchors _rabbit() {
    final rx = 19.8 * vx * tune.width;
    final ry = 18.0 + (vy - 1) * 10;
    final cy = 89 - ry;
    final headRx = 20.7 + (vx - 1) * 3;
    final headRy = 18 * tune.height;
    const headCy = 46.8;
    final torso = ovalPath(50, cy, rx, ry);
    final head = ovalPath(50, headCy, headRx, headRy);

    // atrás: rabinho de algodão e orelhas
    _plush(
      ovalPath(50 + rx * .88, 82.5, 5.4, 5.4),
      Color.lerp(p, s, .7)!,
      dim: .05,
    );
    final droop = switch (look.mood) {
      PetMood.sad || PetMood.tired || PetMood.sleepy => 1.0,
      PetMood.sick => 1.15,
      _ => 0.0,
    };
    final lift = switch (look.mood) {
      PetMood.happy || PetMood.proud => .05,
      PetMood.dazzled => .2,
      _ => .16,
    };
    for (final left in const [true, false]) {
      final dir = left ? -1.0 : 1.0;
      final angle = dir * (droop > 0 ? droop : lift + dir * -tune.spread * .04);
      final pivot = Offset(50 + dir * 10, 42);
      final len = tune.ear * (droop > 0 ? .9 : 1);
      Path ear(double w, double h, double up) => _rotated(
        ovalPath(pivot.dx, pivot.dy - up * len, w, h * len),
        pivot,
        angle,
      );
      _plush(ear(7.2, 17.5, 16.5), p);
      canvas.drawPath(ear(3.3, 11.5, 15), fillPaint(petInner));
    }

    // corpo, barriguinha, pezinhos e cabeça
    _drawBody(torso);
    _pattern(
      torso,
      bellyCenter: Offset(50, cy + 4),
      bellySize: Offset(rx * .58, ry * .62),
    );
    final footSpread = 10.5 + (vx - 1) * 6;
    for (final x in [50 - footSpread, 50 + footSpread]) {
      _plush(ovalPath(x, 88.2, 9, 4.6), shade(p, -.03), dim: .06);
    }
    _plush(head, p);
    // Manchas e listras ficam também na cabeça (a barriguinha só no corpo).
    if (dna.pattern != PetPattern.belly) _pattern(head);
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(50, 51.3), width: 4.2, height: 3),
      fillPaint(const Color(0xFFE58AA0)),
    );

    return _Anchors(
      face: FaceSpec(
        eyes: [
          Offset(41 - tune.spread, headCy),
          Offset(59 + tune.spread, headCy),
        ],
        eyeRadius: 3.3,
        mouth: const Offset(50, 54.6),
        mouthWidth: 6,
        cheeks: const [Offset(36, 53.6), Offset(64, 53.6)],
        cheekRadius: 3.8,
      ),
      headTop: const Offset(50, 28.8),
      neck: const Offset(50, 64),
      neckHalf: 15 + (vx - 1) * 8,
      lid: p,
      shoulders: (Offset(50 - rx, 68), Offset(50 + rx, 68)),
      abs: Offset(50, cy + 4),
      reach: 28,
    );
  }

  // --------------------------------------------------------- acessórios

  void _accessory(_Anchors a) {
    switch (dna.accessory) {
      case null:
        return;
      case PetAccessory.bow:
        final c = Offset(a.headTop.dx + 17, a.headTop.dy + 5);
        final color = fillPaint(petBlush);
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
          ..drawCircle(c, 3, fillPaint(shade(petBlush, -.12)));
      case PetAccessory.glasses:
        final ring = strokePaint(petInk, 1.8);
        final r = a.face.eyeRadius * 1.9;
        for (final e in a.face.eyes) {
          canvas.drawCircle(e, r, ring);
        }
        if (a.face.eyes.length == 2) {
          canvas.drawLine(
            a.face.eyes[0].translate(r, 0),
            a.face.eyes[1].translate(-r, 0),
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
            fillPaint(const Color(0xFF9D75CB)),
          )
          ..drawCircle(Offset(base.dx, base.dy - 20), 3.2, fillPaint(petBlush));
      case PetAccessory.scarf:
        final n = a.neck;
        final band = strokePaint(petBlush, 8);
        if (dna.bodyType == BodyType.fish) {
          canvas.drawLine(
            Offset(n.dx, n.dy - a.neckHalf),
            Offset(n.dx - 2, n.dy + a.neckHalf),
            band,
          );
        } else {
          final half = a.neckHalf;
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
              strokePaint(petBlush, 6),
            );
        }
    }
  }
}
