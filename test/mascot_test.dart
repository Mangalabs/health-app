import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:healthy_app/features/pet/mascot/mascot.dart';
import 'package:healthy_app/features/pet/mascot/mascot_view.dart';
import 'package:healthy_app/features/pet/pet_dna.dart';
import 'package:healthy_app/features/pet/pet_look.dart';
import 'package:healthy_app/features/pet/pet_painter.dart';

Future<Size> _imageSize(String path) async {
  final codec = await ui.instantiateImageCodec(await File(path).readAsBytes());
  final image = (await codec.getNextFrame()).image;
  return Size(image.width.toDouble(), image.height.toDouble());
}

void main() {
  test('os cinco mascotes têm espécie própria no backend', () {
    expect(Mascot.values.map((m) => m.species.api), [
      'CAT',
      'BEAR',
      'FOX',
      'RABBIT',
      'DOG',
    ]);
    expect(Mascot.of(PetSpecies.otter), isNull);
    expect(Mascot.of(PetSpecies.fish), isNull);
    expect(Mascot.of(PetSpecies.giraffe), isNull);
  });

  testWidgets('todo arquivo existe e tem o tamanho que a composição assume', (
    tester,
  ) async {
    await tester.runAsync(() async {
      for (final mascot in Mascot.values) {
        for (final outfit in MascotOutfit.values) {
          expect(
            await _imageSize(mascot.bodyAsset(outfit)),
            MascotGeometry.bodySize,
            reason: mascot.bodyAsset(outfit),
          );
        }
        for (final expression in MascotExpression.values) {
          expect(
            await _imageSize(mascot.headAsset(expression)),
            MascotGeometry.headSize,
            reason: mascot.headAsset(expression),
          );
        }
      }
    });
  });

  test('toda pasta de assets está no pubspec', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    for (final mascot in Mascot.values) {
      for (final kind in ['expressions', 'bodies']) {
        expect(pubspec, contains('assets/mascots/${mascot.folder}/$kind/'));
      }
    }
  });

  test('humor de ausência ou meta não cumprida não vira cara de culpa', () {
    for (final mood in [PetMood.sad, PetMood.tired, PetMood.sick]) {
      expect(mascotExpressionFor(mood), MascotExpression.normal);
    }
    expect(mascotExpressionFor(PetMood.calm), MascotExpression.normal);
    expect(mascotExpressionFor(PetMood.proud), MascotExpression.happy);
    expect(mascotExpressionFor(PetMood.happy), MascotExpression.excited);
    expect(mascotExpressionFor(PetMood.sleepy), MascotExpression.sleeping);
  });

  group('MascotView', () {
    Future<void> show(WidgetTester tester, Widget child) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: Center(child: child)),
      ),
    );

    Rect rectOf(WidgetTester tester, String key) =>
        tester.getRect(find.byKey(ValueKey(key)));

    testWidgets('cabeça atrás do corpo, sem distorcer nenhum dos dois', (
      tester,
    ) async {
      for (final framing in MascotFraming.values) {
        await show(
          tester,
          MascotView(mascot: Mascot.cat, framing: framing, size: 300),
        );
        final stack = tester.widget<Stack>(
          find.descendant(
            of: find.byType(MascotView),
            matching: find.byType(Stack),
          ),
        );
        expect(
          stack.children.map((c) => ((c as Positioned).child as Image).key),
          const [ValueKey('mascot-head'), ValueKey('mascot-body')],
        );
        final head = rectOf(tester, 'mascot-head');
        final body = rectOf(tester, 'mascot-body');
        expect(
          head.width / head.height,
          closeTo(MascotGeometry.headSize.aspectRatio, 1e-6),
        );
        expect(
          body.width / body.height,
          closeTo(MascotGeometry.bodySize.aspectRatio, 1e-6),
        );
        // O pescoço continua centrado sobre a gola.
        expect(head.center.dx, closeTo(body.center.dx, 1e-6));
      }
    });

    testWidgets('cada roupa usa o corpo dela e a mesma cabeça', (tester) async {
      final heads = <MascotOutfit, Rect>{};
      for (final outfit in MascotOutfit.values) {
        await show(
          tester,
          MascotView(mascot: Mascot.rabbit, outfit: outfit, size: 300),
        );
        final body = tester.widget<Image>(
          find.byKey(const ValueKey('mascot-body')),
        );
        expect(
          (body.image as ResizeImage).imageProvider.toString(),
          contains('coelho/bodies/${outfit.file}.webp'),
        );
        heads[outfit] = rectOf(tester, 'mascot-head');
      }

      // A proporção aprovada não muda com a roupa: só a altura do encaixe.
      expect(
        heads.values.map((r) => r.width.toStringAsFixed(3)).toSet(),
        hasLength(1),
      );
      expect(heads[MascotOutfit.casual], heads[MascotOutfit.exercise]);
      expect(
        heads[MascotOutfit.pajamas]!.top,
        greaterThan(heads[MascotOutfit.casual]!.top),
      );
    });

    test('sem escolher, o mascote veste a roupa do dia a dia', () {
      expect(const MascotView(mascot: Mascot.cat).outfit, MascotOutfit.casual);
    });

    testWidgets('a composição escala junto com o tamanho pedido', (
      tester,
    ) async {
      await show(tester, const MascotView(mascot: Mascot.dog, size: 100));
      final small = rectOf(tester, 'mascot-head');
      await show(tester, const MascotView(mascot: Mascot.dog, size: 400));
      final large = rectOf(tester, 'mascot-head');
      expect(large.width / small.width, closeTo(4, 1e-6));
    });

    testWidgets('a expressão aparece no rótulo de acessibilidade', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await show(
        tester,
        const MascotView(
          mascot: Mascot.fox,
          expression: MascotExpression.curious,
        ),
      );
      expect(find.bySemanticsLabel('Pet: Raposa, curioso'), findsOneWidget);
      semantics.dispose();
    });
  });

  group('PetView', () {
    testWidgets('usa a ilustração nos cinco e o desenho nas demais', (
      tester,
    ) async {
      for (final species in PetSpecies.values) {
        await tester.pumpWidget(
          MaterialApp(home: PetView(dna: PetDna.initial(species))),
        );
        expect(
          find.byType(MascotView),
          Mascot.of(species) == null ? findsNothing : findsOneWidget,
          reason: species.api,
        );
      }
    });

    testWidgets('em espaço pequeno mostra cabeça e ombros', (tester) async {
      MascotFraming framing() =>
          tester.widget<MascotView>(find.byType(MascotView)).framing;
      final dna = PetDna.initial(PetSpecies.rabbit);

      await tester.pumpWidget(MaterialApp(home: PetView(dna: dna, size: 92)));
      expect(framing(), MascotFraming.portrait);
      await tester.pumpWidget(MaterialApp(home: PetView(dna: dna, size: 220)));
      expect(framing(), MascotFraming.full);
    });
  });
}
