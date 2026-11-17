import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:healthy_app/core/models/app_user.dart';
import 'package:healthy_app/features/pet/pet_dna.dart';
import 'package:healthy_app/features/pet/pet_look.dart';
import 'package:healthy_app/features/pet/pet_painter.dart';

void main() {
  petLookTests();
  group('PetSpecies', () {
    test('cada valor mapeia para o código do backend', () {
      expect(PetSpecies.cat.api, 'CAT');
      expect(PetSpecies.giraffe.api, 'GIRAFFE');
      expect(PetSpecies.fromApi('FISH'), PetSpecies.fish);
    });

    test('espécie desconhecida ou ausente vira gato', () {
      expect(PetSpecies.fromApi('HAMSTER'), PetSpecies.cat);
      expect(PetSpecies.fromApi(null), PetSpecies.cat);
    });

    test('o molde do corpo vem da espécie', () {
      expect(PetSpecies.cat.bodyType, BodyType.sitting);
      expect(PetSpecies.dog.bodyType, BodyType.standing);
      expect(PetSpecies.otter.bodyType, BodyType.upright);
      expect(PetSpecies.fish.bodyType, BodyType.fish);
      expect(PetSpecies.giraffe.bodyType, BodyType.tall);
      expect(PetSpecies.rabbit.bodyType, BodyType.bunny);
    });

    test('o coelho tem código, molde e orelhas próprios', () {
      expect(PetSpecies.fromApi('RABBIT'), PetSpecies.rabbit);
      expect(PetSpecies.rabbit.api, 'RABBIT');
      final json = PetDna.initial(PetSpecies.rabbit, seed: 5).toJson();
      expect(json['bodyType'], 'bunny');
      expect(json['earType'], 'long');
    });
  });

  group('PetDna', () {
    test('toJson segue o formato do plano', () {
      final json = PetDna.initial(PetSpecies.dog, seed: 9).toJson();
      expect(json['v'], 1);
      expect(json['bodyType'], 'standing');
      expect(json['mouthType'], 'smile');
      expect(json['earType'], 'floppy');
      expect(json['seed'], 9);
      expect(json['accessory'], isNull);
      expect(json['primaryColor'], matches(RegExp(r'^#[0-9A-F]{6}$')));
    });

    test('ida e volta pelo JSON não perde nada', () {
      final dna = PetDna.initial(PetSpecies.otter, seed: 123).copyWith(
        primaryColor: petPalettes[5].primary,
        secondaryColor: petPalettes[5].secondary,
        pattern: PetPattern.stripes,
        eyes: PetEyes.sparkle,
        accessory: PetAccessory.hat,
      );
      final back = PetDna.fromJson(dna.toJson(), species: PetSpecies.otter);
      expect(back, dna);
    });

    test('lê com tolerância JSON ausente, incompleto ou desconhecido', () {
      expect(PetDna.fromJson(null, species: PetSpecies.fish).species,
          PetSpecies.fish);

      final dna = PetDna.fromJson({
        'pattern': 'xadrez',
        'eyeType': 42,
        'primaryColor': 'azul',
        'accessory': 'coroa',
      });
      expect(dna.pattern, PetDna.initial(PetSpecies.cat).pattern);
      expect(dna.eyes, PetEyes.round);
      expect(dna.accessory, isNull);
      // Cor inválida não derruba o desenho.
      expect(dna.primary, isA<Color>());
    });

    test('girafa já nasce com manchas', () {
      expect(PetDna.initial(PetSpecies.giraffe).pattern, PetPattern.spots);
    });

    test('"Surpreenda-me" é estável para o mesmo sorteio', () {
      final a = PetDna.random(PetSpecies.cat, math.Random(5));
      final b = PetDna.random(PetSpecies.cat, math.Random(5));
      expect(a, b);
      expect(a.species, PetSpecies.cat);
    });

    test('parseHexColor aceita #RRGGBB e recusa o resto', () {
      expect(parseHexColor('#FF0000'), const Color(0xFFFF0000));
      expect(parseHexColor('00FF00'), const Color(0xFF00FF00));
      const fallback = Color(0xFF123456);
      expect(parseHexColor('#FFF', fallback: fallback), fallback);
      expect(parseHexColor('#GGGGGG', fallback: fallback), fallback);
      expect(parseHexColor(null, fallback: fallback), fallback);
    });

    test('toda paleta tem cores válidas', () {
      for (final p in petPalettes) {
        expect(parseHexColor(p.primary, fallback: const Color(0x00000000)),
            isNot(const Color(0x00000000)));
        expect(parseHexColor(p.secondary, fallback: const Color(0x00000000)),
            isNot(const Color(0x00000000)));
      }
    });
  });

  group('PetAccessory', () {
    test('bloqueia por nível', () {
      expect(PetAccessory.bow.isUnlocked(level: 1, streakDays: 0), isFalse);
      expect(PetAccessory.bow.isUnlocked(level: 2, streakDays: 0), isTrue);
    });

    test('bloqueia por sequência', () {
      expect(PetAccessory.scarf.isUnlocked(level: 9, streakDays: 6), isFalse);
      expect(PetAccessory.scarf.isUnlocked(level: 1, streakDays: 7), isTrue);
    });

    test('mostra o requisito em português', () {
      expect(PetAccessory.glasses.requirement, 'Nível 3');
      expect(PetAccessory.scarf.requirement, '7 dias seguidos');
    });
  });

  group('desenho', () {
    test('todas as combinações desenham sem erro', () {
      var count = 0;
      for (final species in PetSpecies.values) {
        for (final pattern in PetPattern.values) {
          for (final eyes in PetEyes.values) {
            for (final accessory in <PetAccessory?>[null, ...PetAccessory.values]) {
              final dna = PetDna.initial(species, seed: count * 31).copyWith(
                pattern: pattern,
                eyes: eyes,
                mouth: PetMouth.values[count % PetMouth.values.length],
                accessory: accessory,
              );
              final recorder = PictureRecorder();
              PetPainter(dna).paint(Canvas(recorder), const Size(120, 120));
              recorder.endRecording().dispose();
              count++;
            }
          }
        }
      }
      expect(count, PetSpecies.values.length * 4 * 6 * 5);
    });

    test('humores, corpos, músculos e cama desenham sem erro', () {
      var count = 0;
      for (final species in PetSpecies.values) {
        for (final mood in PetMood.values) {
          for (final volume in PetVolume.values) {
            for (final muscle in PetMuscle.values) {
              for (final inBed in [false, true]) {
                final dna = PetDna.initial(species, seed: count);
                final look = PetLook(
                  mood: mood,
                  volume: volume,
                  muscle: muscle,
                  paleness: inBed ? .7 : 0,
                  inBed: inBed,
                );
                final recorder = PictureRecorder();
                PetPainter(dna, look: look)
                    .paint(Canvas(recorder), const Size(120, 120));
                recorder.endRecording().dispose();
                count++;
              }
            }
          }
        }
      }
      expect(count, PetSpecies.values.length * 8 * 5 * 4 * 2);
    });

    test('repinta quando o humor ou o corpo mudam', () {
      final dna = PetDna.initial(PetSpecies.cat, seed: 1);
      final base = PetPainter(dna);
      expect(base.shouldRepaint(PetPainter(dna)), isFalse);
      expect(
        base.shouldRepaint(PetPainter(dna, look: const PetLook(mood: PetMood.sad))),
        isTrue,
      );
      expect(
        base.shouldRepaint(
          PetPainter(dna, look: const PetLook(volume: PetVolume.round)),
        ),
        isTrue,
      );
    });

    test('só repinta quando o DNA muda', () {
      final a = PetPainter(PetDna.initial(PetSpecies.cat, seed: 1));
      final same = PetPainter(PetDna.initial(PetSpecies.cat, seed: 1));
      final other = PetPainter(PetDna.initial(PetSpecies.cat, seed: 2));
      expect(a.shouldRepaint(same), isFalse);
      expect(a.shouldRepaint(other), isTrue);
    });

    test('tamanho vazio não quebra', () {
      final recorder = PictureRecorder();
      PetPainter(PetDna.initial(PetSpecies.cat))
          .paint(Canvas(recorder), Size.zero);
      recorder.endRecording().dispose();
    });
  });

  group('onboarding concluído', () {
    AppUser user({String petName = 'Nix', Map<String, dynamic>? dna}) => AppUser(
          id: 'u',
          email: 'a@b.c',
          profile: Profile(id: 'p', name: 'Ana', petName: petName, petDna: dna),
        );

    test('conta nova (Nix, sem DNA) ainda precisa do onboarding', () {
      expect(user().hasCompletedOnboarding, isFalse);
      expect(user(petName: '').hasCompletedOnboarding, isFalse);
    });

    test('DNA salvo conclui, mesmo que o pet se chame Nix', () {
      expect(user(dna: {'v': 1}).hasCompletedOnboarding, isTrue);
    });

    test('conta antiga com nome próprio continua concluída', () {
      expect(user(petName: 'Mel').hasCompletedOnboarding, isTrue);
    });
  });
}

void petLookTests() {
  group('PetLook', () {
    test('cor normal não muda sem palidez nem doença', () {
      const color = Color(0xFFE8A55C);
      expect(PetLook.normal.tint(color), color);
    });

    test('palidez desbota e doença esverdeia', () {
      const color = Color(0xFFE8A55C);
      final pale = const PetLook(paleness: 1).tint(color);
      final sick = const PetLook(mood: PetMood.sick).tint(color);
      expect(pale, isNot(color));
      expect(sick, isNot(color));
      expect(sick.g, greaterThan(color.g));
    });

    test('volume cresce de magrinho a gordinho', () {
      final widths = PetVolume.values.map((v) => v.width).toList();
      for (var i = 1; i < widths.length; i++) {
        expect(widths[i], greaterThan(widths[i - 1]));
      }
      expect(PetVolume.medium.width, 1.0);
    });

    test('boca entra e sai do JSON do DNA', () {
      final dna = PetDna.initial(PetSpecies.dog).copyWith(mouth: PetMouth.kitty);
      expect(dna.toJson()['mouthType'], 'kitty');
      expect(PetDna.fromJson(dna.toJson(), species: PetSpecies.dog).mouth, PetMouth.kitty);
      expect(PetDna.fromJson({'mouthType': 'xyz'}).mouth, PetMouth.smile);
    });
  });
}
