import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:healthy_app/features/pet/mascot/mascot.dart';
import 'package:healthy_app/features/pet/mascot/mascot_view.dart';
import 'package:healthy_app/features/pet/pet_dna.dart';
import 'package:healthy_app/features/pet/pet_painter.dart';
import 'package:healthy_app/features/pet/scene/pet_scene.dart';

void main() {
  testWidgets('a ilustração do cenário é a original e está no pubspec', (
    tester,
  ) async {
    expect(
      File('pubspec.yaml').readAsStringSync(),
      contains('assets/scenes/'),
    );
    await tester.runAsync(() async {
      for (final scene in PetScene.values) {
        final codec = await ui.instantiateImageCodec(
          await File(scene.asset).readAsBytes(),
        );
        final image = (await codec.getNextFrame()).image;
        expect(image.width / image.height, closeTo(PetSceneStage.imageRatio, 1e-6));
      }
    });
  });

  Future<void> show(
    WidgetTester tester,
    Mascot mascot, {
    required double width,
    double maxHeight = double.infinity,
  }) => tester.pumpWidget(
    MaterialApp(
      home: Center(
        child: SizedBox(
          width: width,
          child: PetSceneStage(
            maxHeight: maxHeight,
            builder: (size) =>
                PetView(dna: PetDna.initial(mascot.species), size: size),
          ),
        ),
      ),
    ),
  );

  testWidgets('os cinco mascotes ficam inteiros e centralizados no cenário', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    for (final mascot in Mascot.values) {
      for (final (width, maxHeight) in const [
        (256.0, double.infinity), // celular pequeno
        (348.0, double.infinity), // celular comum
        (416.0, double.infinity), // tela larga
        (348.0, 150.0), // tela baixa: a moldura encolhe
      ]) {
        await show(tester, mascot, width: width, maxHeight: maxHeight);
        final reason = '${mascot.folder} em $width x $maxHeight';
        final scene = tester.getRect(find.byKey(const ValueKey('pet-scene')));
        final pet = tester.getRect(find.byType(MascotView));

        expect(
          scene.width / scene.height,
          closeTo(PetSceneStage.frameRatio, 1e-6),
          reason: reason,
        );
        expect(scene.height, lessThanOrEqualTo(maxHeight), reason: reason);
        expect(pet.center.dx, closeTo(scene.center.dx, 1e-6), reason: reason);
        expect(pet.left, greaterThanOrEqualTo(scene.left), reason: reason);
        expect(pet.right, lessThanOrEqualTo(scene.right), reason: reason);
        expect(pet.top, greaterThan(scene.top), reason: reason);
        expect(pet.bottom, lessThan(scene.bottom), reason: reason);
        // Corpo inteiro, nunca o busto de moldura.
        expect(
          tester.widget<MascotView>(find.byType(MascotView)).framing,
          MascotFraming.full,
          reason: reason,
        );
      }
    }
  });

  testWidgets('o cenário fica atrás do mascote', (tester) async {
    await show(tester, Mascot.cat, width: 348);
    final stack = tester.widget<Stack>(
      find
          .ancestor(
            of: find.byType(MascotView),
            matching: find.byType(Stack),
          )
          .first,
    );
    expect(stack.children.first, isA<Positioned>());
    expect((stack.children.first as Positioned).child, isA<Image>());
  });
}
