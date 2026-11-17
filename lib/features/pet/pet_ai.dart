import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import 'pet_dna.dart';

/// Resultado da criação com IA: o DNA já combinado com a base da pessoa e,
/// quando veio um nome aproveitável, a sugestão de nome.
class PetAiResult {
  const PetAiResult({required this.dna, this.suggestedName});

  final PetDna dna;
  final String? suggestedName;
}

final _hexColor = RegExp(r'^#[0-9a-fA-F]{6}$');

/// Aplica a resposta do servidor sobre [base]. A espécie (e o seed) continuam
/// os da pessoa; o app não confia cegamente no formato: cor inválida é erro, e
/// traço desconhecido mantém o que a pessoa já tinha.
PetAiResult parsePetAiResponse(Object? data, PetDna base) {
  const unexpected = FriendlyException(
    'A resposta da IA veio incompleta. Tente de novo.',
  );
  if (data is! Map || data['look'] is! Map) throw unexpected;
  final look = Map<String, dynamic>.from(data['look'] as Map);

  final primary = look['primaryColor'];
  final secondary = look['secondaryColor'];
  if (primary is! String || !_hexColor.hasMatch(primary)) throw unexpected;
  if (secondary is! String || !_hexColor.hasMatch(secondary)) throw unexpected;

  T pick<T extends Enum>(List<T> values, Object? name, T fallback) {
    for (final v in values) {
      if (v.name == name) return v;
    }
    return fallback;
  }

  final name = data['suggestedName'];
  return PetAiResult(
    dna: base.copyWith(
      primaryColor: primary.toUpperCase(),
      secondaryColor: secondary.toUpperCase(),
      pattern: pick(PetPattern.values, look['pattern'], base.pattern),
      eyes: pick(PetEyes.values, look['eyeType'], base.eyes),
      mouth: pick(PetMouth.values, look['mouthType'], base.mouth),
    ),
    suggestedName: name is String && name.trim().isNotEmpty
        ? name.trim()
        : null,
  );
}

class PetAiRepository {
  PetAiRepository(this._dio);

  final Dio _dio;

  /// O servidor só liga a opção quando tem a chave da IA configurada.
  Future<bool> isAvailable() async {
    final response = await _dio.get('/pets/capabilities');
    final data = unwrap(response.data);
    return data is Map && data['aiGeneration'] == true;
  }

  Future<PetAiResult> generate({
    required PetDna base,
    required String description,
  }) async {
    final response = await _dio.post(
      '/pets/generate',
      data: {'species': base.species.api, 'description': description.trim()},
      // O modelo pode levar alguns segundos; o padrão de 10s cortaria antes.
      options: Options(receiveTimeout: const Duration(seconds: 45)),
    );
    return parsePetAiResponse(unwrap(response.data), base);
  }
}

final petAiRepositoryProvider = Provider<PetAiRepository>(
  (ref) => PetAiRepository(ref.watch(dioProvider)),
);

/// `false` também quando a consulta falha: a IA é um extra, nunca bloqueia o
/// onboarding.
final petAiAvailableProvider = FutureProvider.autoDispose<bool>((ref) async {
  try {
    return await ref.read(petAiRepositoryProvider).isAvailable();
  } catch (_) {
    return false;
  }
});
