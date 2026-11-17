// Galeria para conferir o desenho a olho: gera PNGs em tool/gallery/.
// Rode com `flutter test --update-goldens tool/pet_gallery_test.dart`.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:healthy_app/features/pet/pet_dna.dart';
import 'package:healthy_app/features/pet/pet_look.dart';
import 'package:healthy_app/features/pet/pet_painter.dart';

Widget _cell(PetDna dna, PetLook look, String label, {double size = 96}) =>
    SizedBox(
      width: size + 8,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          PetView(dna: dna, look: look, size: size),
          Text(label, style: const TextStyle(fontSize: 9, color: Colors.black87)),
        ],
      ),
    );

Future<void> _show(WidgetTester tester, Widget child, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: const Color(0xFFFFF4F1),
        body: Center(child: child),
      ),
    ),
  );
}

PetDna _dna(PetSpecies s, {int pal = 0, PetPattern? pattern}) {
  final base = PetDna.initial(s, seed: 7);
  final palette = petPalettes[pal];
  return base.copyWith(
    primaryColor: palette.primary,
    secondaryColor: palette.secondary,
    pattern: pattern,
  );
}

void main() {
  testWidgets('humores por espécie', (tester) async {
    await _show(
      tester,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final s in PetSpecies.values)
            Wrap(
              children: [
                for (final m in PetMood.values)
                  _cell(_dna(s, pal: s.index * 2), PetLook(mood: m), m.label, size: 100),
              ],
            ),
        ],
      ),
      const Size(900, 600),
    );
    await expectLater(
      find.byType(Column).first,
      matchesGoldenFile('gallery/moods.png'),
    );
  });

  testWidgets('volume x músculo (gato, lontra)', (tester) async {
    await _show(
      tester,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final s in [PetSpecies.cat, PetSpecies.dog, PetSpecies.otter])
            for (final mu in PetMuscle.values)
              Wrap(
                children: [
                  for (final v in PetVolume.values)
                    _cell(
                      _dna(s, pal: s.index * 3 + 1),
                      PetLook(volume: v, muscle: mu, mood: PetMood.happy),
                      'v${v.index} m${mu.index}',
                      size: 84,
                    ),
                ],
              ),
        ],
      ),
      const Size(520, 1500),
    );
    await expectLater(
      find.byType(Column).first,
      matchesGoldenFile('gallery/bodies_a.png'),
    );
  });

  testWidgets('volume x músculo (peixe, girafa) e estados', (tester) async {
    await _show(
      tester,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final s in [PetSpecies.fish, PetSpecies.giraffe])
            for (final mu in [PetMuscle.none, PetMuscle.strong, PetMuscle.buff])
              Wrap(
                children: [
                  for (final v in PetVolume.values)
                    _cell(
                      _dna(s, pal: s.index),
                      PetLook(volume: v, muscle: mu, mood: PetMood.calm),
                      'v${v.index} m${mu.index}',
                      size: 84,
                    ),
                ],
              ),
          Wrap(
            children: [
              _cell(_dna(PetSpecies.cat), const PetLook(mood: PetMood.sick, paleness: .8, volume: PetVolume.frail), 'frágil'),
              _cell(_dna(PetSpecies.cat), const PetLook(mood: PetMood.sleepy, inBed: true, paleness: .5), 'de cama'),
              _cell(_dna(PetSpecies.dog), const PetLook(mood: PetMood.sick, inBed: true, paleness: .5), 'de cama'),
              _cell(_dna(PetSpecies.otter).copyWith(accessory: PetAccessory.scarf), PetLook.normal, 'cachecol'),
              _cell(_dna(PetSpecies.dog).copyWith(accessory: PetAccessory.glasses, eyes: PetEyes.lashes), PetLook.normal, 'óculos'),
            ],
          ),
        ],
      ),
      const Size(520, 1500),
    );
    await expectLater(
      find.byType(Column).first,
      matchesGoldenFile('gallery/bodies_b.png'),
    );
  });

  testWidgets('corpos em tamanho grande', (tester) async {
    const combos = [
      (PetVolume.frail, PetMuscle.none),
      (PetVolume.medium, PetMuscle.none),
      (PetVolume.round, PetMuscle.none),
      (PetVolume.medium, PetMuscle.buff),
      (PetVolume.round, PetMuscle.strong),
    ];
    await _show(
      tester,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final s in [PetSpecies.cat, PetSpecies.dog, PetSpecies.otter])
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final c in combos)
                  _cell(
                    _dna(s, pal: s.index * 3 + 1),
                    PetLook(volume: c.$1, muscle: c.$2, mood: PetMood.calm),
                    'x',
                    size: 150,
                  ),
              ],
            ),
        ],
      ),
      const Size(800, 520),
    );
    await expectLater(
      find.byType(Column).first,
      matchesGoldenFile('gallery/bodies_big.png'),
    );
  });

  testWidgets('humores em tamanho grande', (tester) async {
    await _show(
      tester,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final s in [PetSpecies.cat, PetSpecies.otter])
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final m in [PetMood.sad, PetMood.sick, PetMood.tired, PetMood.dazzled, PetMood.proud])
                  _cell(_dna(s, pal: s.index * 3 + 1), PetLook(mood: m), 'x', size: 150),
              ],
            ),
        ],
      ),
      const Size(800, 360),
    );
    await expectLater(
      find.byType(Column).first,
      matchesGoldenFile('gallery/moods_big.png'),
    );
  });

  testWidgets('olhos e bocas', (tester) async {
    await _show(
      tester,
      Wrap(
        children: [
          for (final e in PetEyes.values)
            for (final m in PetMouth.values)
              _cell(
                _dna(PetSpecies.cat, pal: 4).copyWith(eyes: e, mouth: m),
                PetLook.normal,
                '${e.label}/${m.label}',
                size: 80,
              ),
        ],
      ),
      const Size(800, 400),
    );
    await expectLater(
      find.byType(Wrap).first,
      matchesGoldenFile('gallery/faces.png'),
    );
  });
}
