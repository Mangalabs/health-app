import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import 'mascot.dart';

/// Medidas da composição, em pixels do arquivo do corpo (1500 x 2000). Valem
/// para as cinco espécies: cada roupa tem a gola no mesmo lugar em todas, e
/// todas as cabeças têm a ponta do pescoço no mesmo ponto do arquivo.
abstract final class MascotGeometry {
  static const bodySize = Size(1500, 2000);
  static const headSize = Size(440, 492);

  /// Ponta do pescoço dentro do arquivo da cabeça.
  static const headNeck = Offset(220, 480);

  /// Onde essa ponta encaixa no corpo. A gola redonda termina mais alto que o
  /// V do pijama: nela a cabeça sobe para o queixo não sumir atrás do tecido.
  static Offset bodyNeck(MascotOutfit outfit) => switch (outfit) {
    MascotOutfit.casual || MascotOutfit.exercise => const Offset(750, 920),
    MascotOutfit.pajamas => const Offset(750, 965),
  };

  /// Só a exibição é ampliada; o arquivo da cabeça não muda. É o que define a
  /// proporção entre cabeça e corpo, igual para as cinco espécies.
  static const headScale = 1.955;

  static Rect get body => Offset.zero & bodySize;

  static Rect head(MascotOutfit outfit) =>
      (bodyNeck(outfit) - headNeck * headScale) & (headSize * headScale);
}

/// Que parte da composição aparece.
enum MascotFraming {
  /// Corpo inteiro, com folga para as orelhas mais altas e a cauda mais larga.
  full(Rect.fromLTRB(100, -110, 1400, 1930)),

  /// Cabeça e ombros numa moldura, para os espaços pequenos.
  portrait(Rect.fromLTRB(120, 0, 1380, 1260));

  const MascotFraming(this.area);
  final Rect area;
}

/// O mascote num quadrado de [size]: o corpo vestido por cima da cabeça, para o
/// pescoço entrar na gola.
class MascotView extends StatelessWidget {
  const MascotView({
    super.key,
    required this.mascot,
    this.expression = MascotExpression.normal,
    this.outfit = MascotOutfit.casual,
    this.framing = MascotFraming.full,
    this.size = 160,
  });

  final Mascot mascot;
  final MascotExpression expression;
  final MascotOutfit outfit;
  final MascotFraming framing;
  final double size;

  @override
  Widget build(BuildContext context) {
    final area = framing.area;
    final scale = size / area.longestSide;
    final origin =
        Offset(
          (size - area.width * scale) / 2,
          (size - area.height * scale) / 2,
        ) -
        area.topLeft * scale;
    final pixelRatio = MediaQuery.devicePixelRatioOf(context);

    Widget layer(Key key, String asset, Rect rect) {
      final width = rect.width * scale;
      return Positioned.fromRect(
        rect: origin + rect.topLeft * scale & rect.size * scale,
        child: Image.asset(
          asset,
          key: key,
          fit: BoxFit.fill,
          // Decodifica perto do tamanho em tela, sem passar do original.
          cacheWidth: (width * pixelRatio).ceil().clamp(1, 1500),
          filterQuality: FilterQuality.medium,
          // Mantém a expressão anterior até a nova carregar, sem piscar.
          gaplessPlayback: true,
          excludeFromSemantics: true,
        ),
      );
    }

    final composition = Stack(
      clipBehavior: Clip.none,
      children: [
        layer(
          const ValueKey('mascot-head'),
          mascot.headAsset(expression),
          MascotGeometry.head(outfit),
        ),
        layer(
          const ValueKey('mascot-body'),
          mascot.bodyAsset(outfit),
          MascotGeometry.body,
        ),
      ],
    );

    return Semantics(
      label: 'Pet: ${mascot.species.label}, ${expression.label.toLowerCase()}',
      image: true,
      // Com menos espaço que [size], encolhe inteiro em vez de ser cortado.
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: SizedBox.square(
          dimension: size,
          child: switch (framing) {
            MascotFraming.full => ClipRect(child: composition),
            // O busto termina na borda da moldura, não solto no ar.
            MascotFraming.portrait => ClipRRect(
              borderRadius: BorderRadius.circular(size * .22),
              child: ColoredBox(
                color: AppColors.brandLilac.withValues(alpha: .25),
                child: composition,
              ),
            ),
          },
        ),
      ),
    );
  }
}
