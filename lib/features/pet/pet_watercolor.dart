import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Pincéis de aquarela para o desenho do pet, num quadrado de 100 x 100.
///
/// A ideia é imitar livro ilustrado: contorno de tinta marrom com traço
/// vivo, cor em lavagens translúcidas com a borda mais escura (onde o pigmento
/// junta) e um pouco de grão de papel. Tudo é determinístico: a mesma `seed`
/// desenha sempre o mesmo pet, sem tremer a cada quadro.

/// Tinta sépia dos contornos e do rosto (no lugar do preto, mais quente).
const watercolorInk = Color(0xFF4A372B);

/// Cor de papel velho, usada no fundo.
const watercolorPaper = Color(0xFFF8EEDA);

/// Pigmentos apagados, como tinta de verdade seca no papel.
Color mute(Color color, {double saturation = .82, double lift = .02}) {
  final hsl = HSLColor.fromColor(color);
  return hsl
      .withSaturation((hsl.saturation * saturation).clamp(0.0, 1.0))
      .withLightness((hsl.lightness + lift).clamp(0.0, 1.0))
      .toColor();
}

Color _shade(Color color, double delta) {
  final hsl = HSLColor.fromColor(color);
  return hsl.withLightness((hsl.lightness + delta).clamp(0.0, 1.0)).toColor();
}

/// Ruído suave e repetível: soma de senos com fases tiradas da `seed`.
class _Noise {
  _Noise(int seed) {
    final r = math.Random(seed);
    _a = r.nextDouble() * math.pi * 2;
    _b = r.nextDouble() * math.pi * 2;
    _c = r.nextDouble() * math.pi * 2;
  }

  late final double _a;
  late final double _b;
  late final double _c;

  /// Valor entre -1 e 1 para a posição [t] ao longo do contorno.
  double at(double t) =>
      (math.sin(t * .31 + _a) * .5 +
          math.sin(t * .83 + _b) * .32 +
          math.sin(t * 1.9 + _c) * .18)
          .clamp(-1.0, 1.0);
}

/// Contorno "feito à mão": desloca cada ponto um pouquinho para o lado.
Path wobble(Path path, {required int seed, double amp = .55, double step = 2.4}) {
  final noise = _Noise(seed);
  final out = Path();
  var run = 0.0;
  for (final metric in path.computeMetrics()) {
    final length = metric.length;
    if (length < .5) continue;
    final count = math.max(6, (length / step).ceil());
    final points = <Offset>[];
    for (var i = 0; i < count; i++) {
      final t = length * i / count;
      final tangent = metric.getTangentForOffset(t);
      if (tangent == null) continue;
      final normal = Offset(-tangent.vector.dy, tangent.vector.dx);
      points.add(tangent.position + normal * (noise.at(run + t) * amp));
    }
    if (points.length < 3) continue;
    run += length;
    // Curva suave passando pelo meio dos pontos, em vez de uma linha quebrada.
    Offset mid(Offset a, Offset b) => Offset((a.dx + b.dx) / 2, (a.dy + b.dy) / 2);
    final first = mid(points.last, points.first);
    out.moveTo(first.dx, first.dy);
    for (var i = 0; i < points.length; i++) {
      final next = points[(i + 1) % points.length];
      final m = mid(points[i], next);
      out.quadraticBezierTo(points[i].dx, points[i].dy, m.dx, m.dy);
    }
    out.close();
  }
  return out;
}

/// Contorno de tinta com espessura e força que variam ao longo do traço.
void ink(
  Canvas canvas,
  Path path, {
  required int seed,
  double width = 1.0,
  double alpha = .85,
  Color color = watercolorInk,
  bool lite = false,
}) {
  final shaky = wobble(path, seed: seed, amp: .3, step: 2.8);
  final noise = _Noise(seed ^ 0x9e37);
  // O traço é uma faixa preenchida (e não vários riscos em sequência), assim a
  // espessura varia sem marcas onde os pedaços se encontrariam.
  final band = Path()..fillType = PathFillType.evenOdd;
  for (final metric in shaky.computeMetrics()) {
    final length = metric.length;
    if (length < 1) continue;
    final count = math.max(8, (length / 1.1).ceil());
    final steps = metric.isClosed ? count : count + 1;
    final left = <Offset>[];
    final right = <Offset>[];
    for (var i = 0; i < steps; i++) {
      final t = length * i / count;
      final tangent = metric.getTangentForOffset(t);
      if (tangent == null) continue;
      final normal = Offset(-tangent.vector.dy, tangent.vector.dx);
      final half = width * .78 * (.62 + .55 * (noise.at(t * 1.3) * .5 + .5)) / 2;
      left.add(tangent.position + normal * half);
      right.add(tangent.position - normal * half);
    }
    if (left.length < 3) continue;
    if (metric.isClosed) {
      band
        ..addPolygon(left, true)
        ..addPolygon(right, true);
    } else {
      band.addPolygon([...left, ...right.reversed], true);
    }
  }
  final paint = Paint()..color = color.withValues(alpha: alpha);
  if (!lite) paint.maskFilter = const MaskFilter.blur(BlurStyle.normal, .12);
  canvas.drawPath(band, paint);
}

/// Linha solta (bigode, fio de pelo, folhinha) com um leve tremor.
void inkLine(
  Canvas canvas,
  Offset from,
  Offset to, {
  required int seed,
  double width = .6,
  double alpha = .6,
  double bend = 1.2,
  Color color = watercolorInk,
}) {
  final r = math.Random(seed);
  final mid = Offset.lerp(from, to, .5)!;
  final dir = to - from;
  final normal = Offset(-dir.dy, dir.dx) / math.max(dir.distance, .001);
  final control = mid + normal * (bend * (r.nextDouble() - .3));
  canvas.drawPath(
    Path()
      ..moveTo(from.dx, from.dy)
      ..quadraticBezierTo(control.dx, control.dy, to.dx, to.dy),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = width
      ..color = color.withValues(alpha: alpha),
  );
}

/// Cor em aquarela: duas lavagens translúcidas, borda escura onde o pigmento
/// junta, um clarão onde o papel aparece e grãozinhos de pigmento.
///
/// No modo [lite] (bichinhos pequenos, como nas listas) não há nenhum
/// desfoque: o desfoque é o que mais pesa, e em 80 px ninguém vê a diferença.
void wash(
  Canvas canvas,
  Path path,
  Color color, {
  required int seed,
  double alpha = .78,
  double grain = 1,
  bool edge = true,
  bool opaque = true,
  bool lite = false,
}) {
  final tone = mute(color);
  final shape = wobble(path, seed: seed, amp: .5);
  final bounds = shape.getBounds();
  if (bounds.isEmpty) return;

  MaskFilter? soft(double sigma) =>
      lite ? null : MaskFilter.blur(BlurStyle.normal, sigma);

  canvas
    ..save()
    ..clipPath(shape);

  // Papel por baixo: sem ele, o que está atrás da forma apareceria por
  // transparência. Os retoques por cima (orelha por dentro, manchas) pedem
  // `opaque: false` para deixar o fundo aparecer.
  if (opaque) {
    canvas.drawPath(shape, Paint()..color = const Color(0xFFFBF4E4));
  }

  // 1ª lavagem: a cor-base, com a borda levemente borrada.
  canvas.drawPath(
    shape,
    Paint()
      ..color = tone.withValues(alpha: alpha)
      ..maskFilter = soft(.45),
  );

  // 2ª lavagem, deslocada: faz a cor ficar irregular como em tinta de verdade.
  final second = wobble(path, seed: seed + 31, amp: .9).shift(const Offset(.7, .9));
  canvas.drawPath(
    second,
    Paint()
      ..color = _shade(tone, -.04).withValues(alpha: alpha * .34)
      ..maskFilter = soft(.9),
  );

  // Manchas grandes e macias, mais claras ou mais escuras, como a água
  // espalhando o pigmento de forma desigual.
  if (!lite) {
    final br = math.Random(seed * 17 + 3);
    for (var i = 0; i < 3; i++) {
      final at = Offset(
        bounds.left + br.nextDouble() * bounds.width,
        bounds.top + br.nextDouble() * bounds.height,
      );
      final darker = br.nextBool();
      canvas.drawOval(
        Rect.fromCenter(
          center: at,
          width: bounds.width * (.35 + br.nextDouble() * .3),
          height: bounds.height * (.25 + br.nextDouble() * .25),
        ),
        Paint()
          ..color = _shade(tone, darker ? -.08 : .07).withValues(alpha: .22)
          ..maskFilter = MaskFilter.blur(
            BlurStyle.normal,
            math.max(1.4, bounds.shortestSide * .12),
          ),
      );
    }
  }

  // Sombra de forma: uma meia-lua mais escura embaixo, à direita.
  canvas.drawPath(
    Path.combine(
      PathOperation.difference,
      shape,
      shape.shift(Offset(-bounds.width * .06, -bounds.height * .08)),
    ),
    Paint()
      ..color = _shade(tone, -.1).withValues(alpha: .3)
      ..maskFilter = soft(1),
  );

  // Pigmento junta na borda: faixa mais escura por dentro do contorno.
  if (edge) {
    canvas.drawPath(
      shape,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..color = _shade(tone, -.13).withValues(alpha: .3)
        ..maskFilter = soft(.9),
    );
  }

  if (!lite) {
    // Onde o papel aparece (luz vinda do alto à esquerda).
    canvas.drawOval(
      Rect.fromLTWH(
        bounds.left + bounds.width * .1,
        bounds.top + bounds.height * .06,
        bounds.width * .45,
        bounds.height * .32,
      ),
      Paint()
        ..color = Colors.white.withValues(alpha: .26)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.6),
    );

    // Grão do papel: pontinhos de pigmento espalhados.
    if (grain > 0) {
      final r = math.Random(seed * 31 + 7);
      final dots = (bounds.width * bounds.height / 22 * grain).clamp(8, 80).toInt();
      final paint = Paint();
      for (var i = 0; i < dots; i++) {
        final at = Offset(
          bounds.left + r.nextDouble() * bounds.width,
          bounds.top + r.nextDouble() * bounds.height,
        );
        paint.color = _shade(tone, -.2).withValues(alpha: .08 + r.nextDouble() * .1);
        canvas.drawCircle(at, .25 + r.nextDouble() * .45, paint);
      }
    }
  }

  canvas.restore();
}

/// Lavagem + contorno de tinta, o gesto mais comum do desenho.
void paintShape(
  Canvas canvas,
  Path path,
  Color color, {
  required int seed,
  double line = 1.0,
  double alpha = .78,
  double grain = 1,
  bool edge = true,
  bool opaque = true,
  bool lite = false,
}) {
  wash(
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
  ink(canvas, path, seed: seed + 5, width: line, lite: lite);
}

/// Pinta o papel por trás do pet: mancha creme com borda desmaiada, um chão de
/// grama aguada e uns ramos de folha, como numa página de livro. Usa
/// gradientes (e não desfoque), então é barato em qualquer tamanho.
void paintPaperBackdrop(Canvas canvas, int seed) {
  final r = math.Random(seed);

  // Mancha de papel envelhecido, mais clara no meio e esmaecendo na borda.
  final blob = Path()
    ..addOval(Rect.fromCenter(center: const Offset(50, 56), width: 96, height: 88));
  canvas.drawPath(
    wobble(blob, seed: seed + 3, amp: 2.2, step: 5),
    Paint()
      ..shader = RadialGradient(
        colors: [
          watercolorPaper.withValues(alpha: .95),
          watercolorPaper.withValues(alpha: .9),
          const Color(0xFFE9D5AE).withValues(alpha: .35),
          const Color(0xFFE9D5AE).withValues(alpha: 0),
        ],
        stops: const [0, .55, .86, 1],
      ).createShader(Rect.fromCircle(center: const Offset(50, 56), radius: 46)),
  );

  // Chão: um toque de verde-sálvia aguado (círculo esticado até virar elipse).
  canvas
    ..save()
    ..translate(50, 92)
    ..scale(1, .16)
    ..drawCircle(
      Offset.zero,
      34,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFF9CB58B).withValues(alpha: .6),
            const Color(0xFF9CB58B).withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: Offset.zero, radius: 34)),
    )
    ..restore();

  // Ramos de folha nos cantos de baixo.
  void sprig(Offset base, double dir) {
    final stem = Path()
      ..moveTo(base.dx, base.dy)
      ..quadraticBezierTo(
        base.dx + dir * 4,
        base.dy - 9,
        base.dx + dir * 9 + (r.nextDouble() - .5) * 2,
        base.dy - 18,
      );
    canvas.drawPath(
      stem,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = .8
        ..color = const Color(0xFF5E7A4E).withValues(alpha: .8),
    );
    for (var i = 0; i < 3; i++) {
      final t = .3 + i * .25;
      final at = Offset(base.dx + dir * 9 * t, base.dy - 18 * t);
      final leaf = Path()
        ..moveTo(at.dx, at.dy)
        ..quadraticBezierTo(at.dx + dir * 5, at.dy - 4, at.dx + dir * 7, at.dy - 1)
        ..quadraticBezierTo(at.dx + dir * 4, at.dy + 1.5, at.dx, at.dy);
      wash(
        canvas,
        leaf,
        const Color(0xFF7FA46B),
        seed: seed + i * 7 + base.dx.toInt(),
        alpha: .7,
        grain: 0,
        opaque: false,
      );
    }
  }

  sprig(const Offset(12, 92), 1);
  sprig(const Offset(88, 92), -1);
}
