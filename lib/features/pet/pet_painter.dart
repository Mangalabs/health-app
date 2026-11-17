import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'pet_dna.dart';
import 'pet_cosmetics.dart';
import 'pet_draw.dart';
import 'pet_loadout.dart';
import 'pet_look.dart';
import 'pet_watercolor.dart';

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
    if (dna.bodyType == BodyType.bunny && loadout.background == null) {
      paintPaperBackdrop(canvas, dna.seed & 0xffff);
    }
    // A "pele" só troca as cores; o corpo continua sendo o do DNA e do humor.
    final skin = skinColors(loadout.skin);
    final effective = skin == null
        ? dna
        : dna.copyWith(
            primaryColor: _hex(skin.$1),
            secondaryColor: _hex(skin.$2),
          );
    _Scene(canvas, effective, look, loadout, lite: side < 150).paint();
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
class PetView extends StatelessWidget {
  const PetView({
    super.key,
    required this.dna,
    this.look = PetLook.normal,
    this.loadout = PetLoadout.none,
    this.size = 160,
  });

  final PetDna dna;
  final PetLook look;
  final PetLoadout loadout;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Pet: ${dna.species.label}, ${look.mood.label.toLowerCase()}',
      image: true,
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          // O desenho é caro e raramente muda: pede para guardar o resultado.
          isComplex: true,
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
  _Scene(this.canvas, this.dna, this.look, this.loadout, {this.lite = false})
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

  /// Bichinho pequeno (listas, cartões): o desenho em aquarela dispensa os
  /// desfoques, que são o que mais pesa.
  final bool lite;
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
    if (!look.inBed && !_paper) _shadow();
    final a = switch (dna.bodyType) {
      BodyType.sitting => _cat(),
      BodyType.standing => _dog(),
      BodyType.upright => _otter(),
      BodyType.fish => _fish(),
      BodyType.tall => _giraffe(),
      BodyType.bunny => _rabbit(),
    };
    _muscles(a);
    paintFace(
      canvas,
      dna,
      look,
      a.face,
      lid: a.lid,
      tongue: a.tongue,
      lineColor: dna.bodyType == BodyType.bunny ? watercolorInk : petInk,
    );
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
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(50, 93), width: 54, height: 7),
      fillPaint(Colors.black.withValues(alpha: .09)),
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

  void _drawBody(Path body) {
    canvas.drawPath(body, fillPaint(p));
    // Brilho suave no alto, dá volume sem contorno.
    canvas
      ..save()
      ..clipPath(body)
      ..drawOval(
        body.getBounds().deflate(3).translate(-4, -6).inflate(-4),
        fillPaint(Colors.white.withValues(alpha: .13)),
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
    canvas
      ..drawPath(
        Path()
          ..moveTo(tx, 86)
          ..cubicTo(tx + 22, 90, tx + 30, 64, tx + 16, 57),
        strokePaint(p, 7),
      )
      ..drawCircle(Offset(tx + 16, 57), 3.8, fillPaint(dark));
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
      canvas.drawOval(
        Rect.fromCenter(center: Offset(x, 89), width: 14, height: 12),
        fillPaint(s),
      );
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
    canvas
      ..drawPath(
        Path()
          ..moveTo(m(23, 40).dx, 40)
          ..lineTo(m(27, 9 - k).dx, 9 - k)
          ..lineTo(m(47, 24).dx, 24)
          ..close(),
        fillPaint(p),
      )
      ..drawPath(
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
    canvas.drawPath(
      Path()
        ..moveTo(tx, 80)
        ..quadraticBezierTo(tx + 20, 82, tx + 14, 58),
      strokePaint(p, 6.5),
    );
    final legX = 14 + (vx - 1) * 8;
    for (final x in [50 - legX, 50 + legX]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(x, 85), width: 11, height: 16),
          const Radius.circular(4.5),
        ),
        fillPaint(dark),
      );
    }

    _drawBody(body);
    _pattern(
      body,
      bellyCenter: const Offset(50, 80),
      bellySize: Offset(15 * vx, 11),
    );

    // frente: patinhas, focinho, nariz e orelhas caídas
    for (final x in [50 - legX, 50 + legX]) {
      canvas.drawOval(
        Rect.fromCenter(center: Offset(x, 92), width: 14, height: 8),
        fillPaint(s),
      );
    }
    canvas
      ..drawOval(
        Rect.fromCenter(center: const Offset(50, 50), width: 30, height: 21),
        fillPaint(s),
      )
      ..drawOval(
        Rect.fromCenter(center: const Offset(50, 43.5), width: 10, height: 7),
        fillPaint(petInk),
      )
      ..drawCircle(const Offset(48, 42.3), 1.2, fillPaint(Colors.white));
    for (final left in const [true, false]) {
      canvas
        ..save()
        ..translate(left ? 50 - headRx + 2 : 50 + headRx - 2, 44)
        ..rotate(left ? .2 : -.2)
        ..drawOval(
          Rect.fromCenter(center: Offset.zero, width: 17, height: 32 * tune.ear),
          fillPaint(dark),
        )
        ..restore();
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
    canvas
      ..save()
      ..translate(77 + (vx - 1) * 10, 89)
      ..rotate(-.32)
      ..drawOval(
        Rect.fromCenter(center: Offset.zero, width: 32, height: 11),
        fillPaint(dark),
      )
      ..restore();
    for (final x in const [37.0, 63.0]) {
      canvas.drawOval(
        Rect.fromCenter(center: Offset(x, 92.5), width: 17, height: 8),
        fillPaint(dark),
      );
    }
    for (final x in const [30.0, 70.0]) {
      canvas
        ..drawCircle(Offset(x, 26 * tune.ear), 5.4, fillPaint(dark))
        ..drawCircle(Offset(x, 26 * tune.ear), 2.6, fillPaint(petInner));
    }

    _drawBody(torso);
    _pattern(
      torso,
      bellyCenter: const Offset(50, 71),
      bellySize: Offset(15 * vx, 19),
    );

    // frente: focinho claro, nariz e a conchinha que a lontra segura
    canvas
      ..drawOval(
        Rect.fromCenter(center: const Offset(50, 39), width: 36, height: 27),
        fillPaint(s),
      )
      ..drawOval(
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
    canvas
      ..drawPath(
        Path()
          ..moveTo(tailBase, cy)
          ..lineTo(0, cy - 25 * k)
          ..quadraticBezierTo(10, cy, 0, cy + 25 * k)
          ..close(),
        fillPaint(dark),
      )
      ..drawPath(
        Path()
          ..moveTo(34, top + 3)
          ..quadraticBezierTo(48, top - 22, 64, top + 4)
          ..close(),
        fillPaint(dark),
      );

    _drawBody(body);
    _pattern(
      body,
      bellyCenter: Offset(47, cy + 12 * k),
      bellySize: Offset(26 * rx / 34, 11 * k),
    );

    // frente: nadadeira lateral, que cresce com o músculo
    final m = look.muscle.index;
    canvas
      ..save()
      ..translate(44, cy + 8 * k)
      ..rotate(-.5)
      ..drawOval(
        Rect.fromCenter(center: Offset.zero, width: 17 + 4.5 * m, height: 9 + 3.0 * m),
        fillPaint(dark),
      )
      ..restore();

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
    final legs = fillPaint(dark);
    final legX = 12.5 + (vx - 1) * 10;
    for (final x in [50 - legX, 50 + legX]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(x, 91), width: 9, height: 10),
          const Radius.circular(3),
        ),
        legs,
      );
    }
    canvas
      ..drawLine(Offset(50 + bw - 1, 78), Offset(50 + bw + 10, 90), strokePaint(p, 3))
      ..drawCircle(Offset(50 + bw + 11, 91), 3, fillPaint(dark));
    for (final left in const [true, false]) {
      final x = left ? 42.0 : 58.0;
      final dir = left ? -1.0 : 1.0;
      canvas
        ..drawLine(Offset(x, 16), Offset(x + dir * 2, 6), strokePaint(dark, 3))
        ..drawCircle(Offset(x + dir * 2, 5.5), 3, fillPaint(dark))
        ..save()
        ..translate(left ? 28 : 72, 26)
        ..rotate(left ? -.6 : .6)
        ..drawOval(
          Rect.fromCenter(center: Offset.zero, width: 11, height: 7),
          fillPaint(dark),
        )
        ..restore();
    }

    _drawBody(body);
    _pattern(
      body,
      bellyCenter: const Offset(50, 88),
      bellySize: Offset(17 * vx, 8),
    );

    // frente: focinho e narinas
    final nostril = fillPaint(petInk.withValues(alpha: .55));
    canvas
      ..drawOval(
        Rect.fromCenter(center: const Offset(50, 38), width: 25, height: 15),
        fillPaint(s),
      )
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
  // Protótipo em aquarela: contorno de tinta sépia, cor em lavagens e uma
  // jaquetinha azul. Os pincéis ficam em pet_watercolor.dart.

  void _shape(
    Canvas canvas,
    Path path,
    Color color, {
    required int seed,
    double line = 1.0,
    double alpha = .78,
    double grain = 1,
    bool edge = true,
    bool opaque = true,
  }) => paintShape(
    canvas,
    path,
    color,
    seed: seed,
    line: line,
    alpha: alpha,
    grain: grain,
    edge: edge,
    opaque: opaque,
    lite: lite,
  );

  void _wash(
    Canvas canvas,
    Path path,
    Color color, {
    required int seed,
    double alpha = .78,
    double grain = 1,
    bool edge = true,
    bool opaque = true,
  }) => wash(
    canvas,
    path,
    color,
    seed: seed,
    alpha: alpha,
    grain: grain,
    edge: edge,
    opaque: opaque,
    lite: lite,
  );

  /// Com papel de fundo próprio, a menos que um cenário da loja esteja ligado.
  bool get _paper =>
      dna.bodyType == BodyType.bunny && loadout.background == null;

  Path _rotated(Path path, Offset center, double angle) => path.transform(
    (Matrix4.identity()
          ..translateByDouble(center.dx, center.dy, 0, 1)
          ..rotateZ(angle)
          ..translateByDouble(-center.dx, -center.dy, 0, 1))
        .storage,
  );

  /// Orelha em forma de folha, com a base na origem e a ponta para cima.
  Path _earShape(double length, double width) => Path()
    ..moveTo(-width * .5, 0)
    ..cubicTo(-width * .95, -length * .35, -width * .55, -length * .9, 0, -length)
    ..cubicTo(width * .55, -length * .9, width * .95, -length * .35, width * .5, 0)
    ..close();

  _Anchors _rabbit() {
    final k = dna.seed & 0xffff;
    final rx = 19.5 * vx * tune.width;
    final ry = 20.0 + (vy - 1) * 10;
    final cy = 91 - ry;
    final headRx = 16.5 + (vx - 1) * 3;
    final headRy = 13.5 * tune.height;
    final torso = ovalPath(50, cy, rx, ry);
    final head = ovalPath(50, 38, headRx, headRy);
    final bellyColor = Color.lerp(p, s, dna.pattern == PetPattern.none ? .4 : 1)!;
    final foot = Color.lerp(p, s, .35)!;
    const jacketBlue = Color(0xFF5E8FCB);
    const brass = Color(0xFFC9A24B);

    // atrás: rabinho de algodão e orelhas
    _shape(
      canvas,
      ovalPath(50 + rx * .92, 85, 5.4, 5),
      s,
      seed: k + 1,
      line: .9,
    );

    final droop = switch (look.mood) {
      PetMood.sad || PetMood.tired || PetMood.sleepy => 1.2,
      PetMood.sick => 1.3,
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
      final length = 24 * tune.ear * (droop > 0 ? .88 : 1);
      final base = Offset(50 + dir * 8.2, 29);
      final outer = _rotated(_earShape(length, 9.5).shift(base), base, angle);
      final inner = _rotated(
        _earShape(length * .78, 4.8).shift(base.translate(0, -length * .06)),
        base,
        angle,
      );
      _shape(canvas, outer, p, seed: k + (left ? 2 : 3), line: 1.05);
      _wash(
        canvas,
        inner,
        const Color(0xFFE9A9A0),
        seed: k + (left ? 4 : 5),
        alpha: .6,
        grain: 0,
        edge: false,
        opaque: false,
      );
    }

    // corpo e pezinhos
    _shape(canvas, torso, p, seed: k + 6, line: 1.1);
    final footSpread = 8 + (vx - 1) * 5;
    for (final x in [50 - footSpread, 50 + footSpread]) {
      _shape(
        canvas,
        ovalPath(x, 89.6, 8, 3.8),
        foot,
        seed: k + 7 + x.toInt(),
        line: .95,
      );
      for (final dx in const [-2.4, 2.4]) {
        inkLine(
          canvas,
          Offset(x + dx, 90.6),
          Offset(x + dx * 1.05, 92.9),
          seed: k + 11 + x.toInt() + dx.toInt(),
          width: .55,
          alpha: .5,
          bend: .6,
        );
      }
    }

    // jaquetinha azul aberta na frente, mostrando a barriguinha
    final jacket = Path.combine(
      PathOperation.intersect,
      torso,
      Path()..addRect(const Rect.fromLTRB(0, 54, 100, 86.5)),
    );
    _shape(canvas, jacket, jacketBlue, seed: k + 20, line: 1.1, alpha: .82);
    final gapHalf = 4.0 + (vx - 1) * 2;
    _shape(
      canvas,
      Path()
        ..moveTo(50 - gapHalf, 54)
        ..quadraticBezierTo(50 - gapHalf - 1.2, 70, 50 - gapHalf, 86.5)
        ..lineTo(50 + gapHalf, 86.5)
        ..quadraticBezierTo(50 + gapHalf + 1.2, 70, 50 + gapHalf, 54)
        ..close(),
      bellyColor,
      seed: k + 21,
      line: .85,
      alpha: .92,
      grain: .5,
    );
    for (final dir in const [-1.0, 1.0]) {
      final edge = 50 + dir * gapHalf;
      _shape(
        canvas,
        Path()
          ..moveTo(edge - dir * .4, 53.6)
          ..lineTo(edge + dir * 6.4, 56.6)
          ..lineTo(edge + dir * .7, 64)
          ..close(),
        shade(jacketBlue, -.07),
        seed: k + (dir < 0 ? 22 : 23),
        line: .85,
        alpha: .85,
        grain: .4,
      );
    }
    final button = Paint()..color = brass.withValues(alpha: .92);
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .45
      ..color = watercolorInk.withValues(alpha: .7);
    for (final y in const [67.0, 74.5, 81.5]) {
      final at = Offset(50 + gapHalf + 3.4, y);
      canvas
        ..drawCircle(at, 1.2, button)
        ..drawCircle(at, 1.2, ring);
    }

    // mangas caídas e patinhas
    for (final left in const [true, false]) {
      final dir = left ? -1.0 : 1.0;
      final sx = 50 + dir * (rx + 1.2);
      final sleeve = _rotated(
        ovalPath(sx, 70, 4.8, 12.6),
        Offset(sx, 70),
        -dir * .1,
      );
      _shape(
        canvas,
        sleeve,
        jacketBlue,
        seed: k + (left ? 24 : 25),
        line: 1.0,
        alpha: .84,
      );
      _shape(
        canvas,
        ovalPath(sx + dir * 1.4, 83.8, 3.3, 3.1),
        p,
        seed: k + (left ? 26 : 27),
        line: .9,
      );
    }

    // cabeça, focinho e as marcas do padrão
    _shape(canvas, head, p, seed: k + 30, line: 1.15);
    _bunnyMarks(head, k);
    _wash(
      canvas,
      ovalPath(50, 44, 8.6, 6.2),
      s,
      seed: k + 31,
      alpha: .75,
      grain: 0,
      edge: false,
      opaque: false,
    );
    _shape(
      canvas,
      ovalPath(50, 41.6, 2.3, 1.6),
      const Color(0xFFE08C9A),
      seed: k + 32,
      line: .6,
      alpha: .9,
      grain: 0,
      edge: false,
      opaque: false,
    );
    inkLine(
      canvas,
      const Offset(50, 43.1),
      const Offset(50, 44.8),
      seed: k + 33,
      width: .5,
      alpha: .6,
      bend: .3,
    );
    // bigodes finos, de tinta, e uns fios de pelo nas bochechas
    var n = 0;
    for (final dir in const [-1.0, 1.0]) {
      for (final (dy, tip) in const [(-1.0, -4.0), (.8, .0), (2.6, 4.2)]) {
        inkLine(
          canvas,
          Offset(50 + dir * 6.5, 44 + dy),
          Offset(50 + dir * 23, 41 + dy + tip),
          seed: k + 40 + n++,
          width: .5,
          alpha: .55,
          bend: 1.8,
        );
      }
      for (final dy in const [0.0, 2.2, 4.4]) {
        inkLine(
          canvas,
          Offset(50 + dir * 13.4, 39 + dy),
          Offset(50 + dir * 15.6, 41.8 + dy),
          seed: k + 50 + n++,
          width: .45,
          alpha: .3,
          bend: .5,
        );
      }
    }

    return _Anchors(
      face: FaceSpec(
        eyes: [
          Offset(42.5 - tune.spread, 37),
          Offset(57.5 + tune.spread, 37),
        ],
        eyeRadius: 2.6,
        mouth: const Offset(50, 46.2),
        mouthWidth: 5.6,
        cheeks: const [Offset(37.8, 43.4), Offset(62.2, 43.4)],
        cheekRadius: 3.4,
      ),
      headTop: const Offset(50, 24),
      neck: const Offset(50, 54),
      neckHalf: 12 + (vx - 1) * 8,
      lid: p,
      reach: 30,
    );
  }

  /// Manchas e listras do coelho: ficam na cabeça, porque o corpo está de
  /// jaqueta. As listras são traços de tinta na testa, como num gato rajado.
  void _bunnyMarks(Path head, int k) {
    final bounds = head.getBounds();
    final tint = shade(p, -.2);
    canvas
      ..save()
      ..clipPath(head);
    switch (dna.pattern) {
      case PetPattern.none || PetPattern.belly:
        break;
      case PetPattern.spots:
        final rnd = math.Random(dna.seed ^ 0x2a2a);
        for (final at in [
          Offset(bounds.left + bounds.width * .22, bounds.top + bounds.height * .3),
          Offset(bounds.left + bounds.width * .78, bounds.top + bounds.height * .22),
          Offset(bounds.left + bounds.width * .62, bounds.top + bounds.height * .78),
        ]) {
          _wash(
            canvas,
            ovalPath(at.dx, at.dy, 3 + rnd.nextDouble() * 1.4, 2.6 + rnd.nextDouble()),
            tint,
            seed: k + at.dx.toInt(),
            alpha: .5,
            grain: 0,
            edge: false,
            opaque: false,
          );
        }
      case PetPattern.stripes:
        for (var i = -1; i <= 1; i++) {
          _wash(
            canvas,
            Path()
              ..moveTo(50 + i * 5 - 1.2, bounds.top)
              ..lineTo(50 + i * 5 + 1.2, bounds.top)
              ..lineTo(50 + i * 4.4 + .8, bounds.top + 8)
              ..lineTo(50 + i * 4.4 - .8, bounds.top + 8)
              ..close(),
            tint,
            seed: k + 60 + i,
            alpha: .5,
            grain: 0,
            edge: false,
            opaque: false,
          );
        }
    }
    canvas.restore();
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
