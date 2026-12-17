import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../mascot/mascot_view.dart';
import '../pet_painter.dart';

/// Cenários que ficam atrás do mascote. Quem escolhe qual aparece é
/// `features/weather/pet_context.dart`. As ilustrações são aprovadas: o app só
/// redimensiona na tela.
enum PetScene {
  sunnyDay('dia_ensolarado', 'Dia ensolarado', ground: .92),
  clearDay('dia_claro', 'Dia claro', ground: .92),
  cloudy('nublado', 'Nublado', ground: .92),
  rainy('chuva', 'Chuva', ground: .92),
  night('noite', 'Noite estrelada', ground: .92);

  const PetScene(this.file, this.label, {required this.ground});

  /// Nome do arquivo (sem extensão).
  final String file;
  final String label;

  /// Onde o mascote pisa, como fração da altura da ilustração.
  final double ground;

  String get asset => 'assets/scenes/$file.webp';

  /// Cenário de quando não há clima para consultar, durante o dia.
  static const standard = PetScene.sunnyDay;
}

/// O mascote de pé dentro do cenário, numa moldura deitada. A ilustração entra
/// em toda a altura; o que sobra é um corte pequeno e igual nas duas laterais.
class PetSceneStage extends StatelessWidget {
  const PetSceneStage({
    super.key,
    required this.builder,
    this.scene = PetScene.standard,
    this.maxHeight = double.infinity,
  });

  /// Monta o mascote no tamanho calculado para a moldura.
  final Widget Function(double petSize) builder;
  final PetScene scene;

  /// Em telas baixas a moldura encolhe inteira, sem cortar a mais.
  final double maxHeight;

  /// Proporção das ilustrações (2000 x 1125) e da moldura.
  static const imageRatio = 2000 / 1125;
  static const frameRatio = 1.6;

  /// Pés dos corpos, em pixels do arquivo: a mesma linha nos cinco mascotes.
  static const _feetLine = 1913.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = math.min(constraints.maxWidth, maxHeight * frameRatio);
      final height = width / frameRatio;
      final petSize = math.min(height * .75, 256.0);
      // Abaixo do limite o mascote viraria busto: monta no mínimo e a própria
      // imagem encolhe para caber.
      final drawSize = math.max(petSize, PetView.portraitBelow);

      final area = MascotFraming.full.area;
      final feet = (_feetLine - area.top) / area.longestSide;

      return Center(
        child: SizedBox(
          width: width,
          height: height,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Stack(
              children: [
                Positioned.fill(
                  child: Image.asset(
                    scene.asset,
                    key: const ValueKey('pet-scene'),
                    fit: BoxFit.cover,
                    filterQuality: FilterQuality.medium,
                    excludeFromSemantics: true,
                  ),
                ),
                Positioned(
                  left: (width - petSize) / 2,
                  top: scene.ground * height - petSize * feet,
                  width: petSize,
                  height: petSize,
                  child: builder(drawSize),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
