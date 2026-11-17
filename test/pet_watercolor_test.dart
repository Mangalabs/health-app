import 'dart:ui';

import 'package:flutter/painting.dart' show HSLColor, Path;
import 'package:flutter_test/flutter_test.dart';
import 'package:healthy_app/features/pet/pet_dna.dart';
import 'package:healthy_app/features/pet/pet_loadout.dart';
import 'package:healthy_app/features/pet/pet_look.dart';
import 'package:healthy_app/features/pet/pet_painter.dart';
import 'package:healthy_app/features/pet/pet_watercolor.dart';

void main() {
  group('pincéis de aquarela', () {
    final oval = Path()..addOval(const Rect.fromLTWH(20, 20, 60, 40));

    test('o contorno tremido é estável para a mesma seed', () {
      expect(
        wobble(oval, seed: 3).getBounds(),
        wobble(oval, seed: 3).getBounds(),
      );
    });

    test('seeds diferentes dão traços diferentes', () {
      expect(
        wobble(oval, seed: 3).getBounds(),
        isNot(wobble(oval, seed: 99).getBounds()),
      );
    });

    test('o tremor não deforma a figura além do combinado', () {
      final original = oval.getBounds();
      for (var seed = 0; seed < 20; seed++) {
        final bounds = wobble(oval, seed: seed, amp: .5).getBounds();
        expect(bounds.left, closeTo(original.left, 1.5));
        expect(bounds.right, closeTo(original.right, 1.5));
        expect(bounds.top, closeTo(original.top, 1.5));
        expect(bounds.bottom, closeTo(original.bottom, 1.5));
      }
    });

    test('pigmento apagado continua sendo a mesma cor, só mais suave', () {
      const color = Color(0xFFE8A55C);
      final muted = mute(color);
      expect(HSLColor.fromColor(muted).saturation,
          lessThan(HSLColor.fromColor(color).saturation));
      expect(muted.a, 1);
    });
  });

  group('coelho', () {
    test('é uma espécie do app e usa o molde "coelhinho"', () {
      expect(PetSpecies.fromApi('RABBIT'), PetSpecies.rabbit);
      expect(PetSpecies.rabbit.api, 'RABBIT');
      expect(PetSpecies.rabbit.bodyType, BodyType.bunny);
      final json = PetDna.initial(PetSpecies.rabbit, seed: 5).toJson();
      expect(json['bodyType'], 'bunny');
      expect(json['earType'], 'long');
    });

    test('desenha em tamanho grande (completo) e pequeno (leve)', () {
      var count = 0;
      for (final size in const [90.0, 220.0]) {
        for (final mood in PetMood.values) {
          for (final volume in PetVolume.values) {
            for (final muscle in PetMuscle.values) {
              final dna = PetDna.initial(PetSpecies.rabbit, seed: count).copyWith(
                pattern: PetPattern.values[count % PetPattern.values.length],
                accessory: PetAccessory.values[count % PetAccessory.values.length],
              );
              final recorder = PictureRecorder();
              PetPainter(
                dna,
                look: PetLook(mood: mood, volume: volume, muscle: muscle),
              ).paint(Canvas(recorder), Size(size, size));
              recorder.endRecording().dispose();
              count++;
            }
          }
        }
      }
      expect(count, 2 * 8 * 5 * 4);
    });

    test('desenha de cama e com cenário e roupas da loja', () {
      final dna = PetDna.initial(PetSpecies.rabbit, seed: 11);
      for (final loadout in const [
        PetLoadout(background: 'bg_night', outfit: 'outfit_cape'),
        PetLoadout(hair: 'hair_bun', skin: 'skin_gold', outfit: 'outfit_bowtie'),
      ]) {
        for (final inBed in [false, true]) {
          final recorder = PictureRecorder();
          PetPainter(
            dna,
            look: PetLook(inBed: inBed, mood: PetMood.sick),
            loadout: loadout,
          ).paint(Canvas(recorder), const Size(200, 200));
          recorder.endRecording().dispose();
        }
      }
    });
  });
}
