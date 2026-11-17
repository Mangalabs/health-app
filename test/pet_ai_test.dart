import 'package:flutter_test/flutter_test.dart';
import 'package:healthy_app/core/api/api_client.dart';
import 'package:healthy_app/features/pet/pet_ai.dart';
import 'package:healthy_app/features/pet/pet_dna.dart';

void main() {
  final base = PetDna.initial(PetSpecies.otter, seed: 7);

  Map<String, dynamic> response({Map<String, dynamic>? look, Object? name}) => {
    'look': {
      'primaryColor': '#f4a6b8',
      'secondaryColor': '#FCE3EA',
      'pattern': 'stripes',
      'eyeType': 'wink',
      'mouthType': 'kitty',
      ...?look,
    },
    'suggestedName': name ?? 'Algodão',
  };

  group('parsePetAiResponse', () {
    test('aplica a aparência mantendo espécie e seed da pessoa', () {
      final result = parsePetAiResponse(response(), base);
      expect(result.dna.species, PetSpecies.otter);
      expect(result.dna.seed, 7);
      expect(result.dna.primaryColor, '#F4A6B8');
      expect(result.dna.secondaryColor, '#FCE3EA');
      expect(result.dna.pattern, PetPattern.stripes);
      expect(result.dna.eyes, PetEyes.wink);
      expect(result.dna.mouth, PetMouth.kitty);
      expect(result.suggestedName, 'Algodão');
    });

    test('traço desconhecido mantém o que a pessoa já tinha', () {
      final result = parsePetAiResponse(
        response(look: {'pattern': 'glitter', 'eyeType': null}),
        base.copyWith(pattern: PetPattern.belly, eyes: PetEyes.dots),
      );
      expect(result.dna.pattern, PetPattern.belly);
      expect(result.dna.eyes, PetEyes.dots);
    });

    test('nome vazio ou ausente vira null', () {
      expect(
        parsePetAiResponse(response(name: '   '), base).suggestedName,
        isNull,
      );
      final noName = response()..remove('suggestedName');
      expect(parsePetAiResponse(noName, base).suggestedName, isNull);
    });

    test('cor inválida ou resposta torta viram erro amigável', () {
      for (final bad in <Object?>[
        response(look: {'primaryColor': 'rosa'}),
        response(look: {'secondaryColor': '#FFF'}),
        {'look': 'texto'},
        <String, dynamic>{},
        null,
        'oi',
      ]) {
        expect(
          () => parsePetAiResponse(bad, base),
          throwsA(isA<FriendlyException>()),
        );
      }
    });
  });
}
