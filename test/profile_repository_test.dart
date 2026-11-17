import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:healthy_app/core/utils/device_timezone.dart';
import 'package:healthy_app/features/pet/pet_dna.dart';
import 'package:healthy_app/features/profile/profile_repository.dart';

/// Responde as chamadas na ordem, guardando o corpo enviado.
class _Adapter implements HttpClientAdapter {
  _Adapter(this.replies);

  final List<(int, Object)> replies;
  final bodies = <Map<String, dynamic>>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    bodies.add(Map<String, dynamic>.from(options.data as Map));
    final (status, body) = replies[bodies.length - 1];
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

const _profileJson = {
  'data': {
    'id': 'p1',
    'name': 'Ana',
    'petName': 'Mel',
    'petSpecies': 'CAT',
    'petDna': {'v': 1},
  },
};

void main() {
  final dna = PetDna.initial(PetSpecies.cat, seed: 3);

  Dio dioWith(_Adapter adapter) =>
      Dio(BaseOptions(baseUrl: 'http://x'))..httpClientAdapter = adapter;

  group('ProfileRepository.saveOnboarding', () {
    test('envia nome, espécie, DNA e fuso, e lê o perfil devolvido', () async {
      final adapter = _Adapter([(200, _profileJson)]);
      final repo = ProfileRepository(dioWith(adapter));

      final profile = await repo.saveOnboarding(
        petName: 'Mel',
        dna: dna,
        timezone: 'America/Sao_Paulo',
      );

      expect(adapter.bodies.single, {
        'petName': 'Mel',
        'petSpecies': 'CAT',
        'petDna': dna.toJson(),
        'timezone': 'America/Sao_Paulo',
      });
      expect(profile.petName, 'Mel');
      expect(profile.petDna, isNotNull);
    });

    test('sem fuso, não manda o campo', () async {
      final adapter = _Adapter([(200, _profileJson)]);
      await ProfileRepository(dioWith(adapter))
          .saveOnboarding(petName: 'Mel', dna: dna);
      expect(adapter.bodies.single.containsKey('timezone'), isFalse);
    });

    test('se o servidor recusar o fuso, tenta de novo sem ele', () async {
      final adapter = _Adapter([
        (400, {'error': 'Fuso horário inválido.'}),
        (200, _profileJson),
      ]);
      final profile = await ProfileRepository(dioWith(adapter))
          .saveOnboarding(petName: 'Mel', dna: dna, timezone: 'Etc/Estranho');

      expect(adapter.bodies, hasLength(2));
      expect(adapter.bodies.first['timezone'], 'Etc/Estranho');
      expect(adapter.bodies.last.containsKey('timezone'), isFalse);
      expect(profile.petName, 'Mel');
    });

    test('outros erros não são repetidos', () async {
      final adapter = _Adapter([
        (500, {'error': 'Falha'}),
      ]);
      await expectLater(
        ProfileRepository(dioWith(adapter))
            .saveOnboarding(petName: 'Mel', dna: dna, timezone: 'America/Recife'),
        throwsA(isA<DioException>()),
      );
      expect(adapter.bodies, hasLength(1));
    });

    test('400 sem fuso enviado é repassado como está', () async {
      final adapter = _Adapter([
        (400, {'error': 'Nome inválido.'}),
      ]);
      await expectLater(
        ProfileRepository(dioWith(adapter)).saveOnboarding(petName: '', dna: dna),
        throwsA(isA<DioException>()),
      );
      expect(adapter.bodies, hasLength(1));
    });
  });

  group('deviceTimezone', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('flutter_timezone');

    void answer(Object? Function() reply) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (_) async => reply());
    }

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('devolve o nome IANA informado pelo aparelho', () async {
      answer(() => 'America/Sao_Paulo');
      expect(await deviceTimezone(), 'America/Sao_Paulo');
    });

    test('aceita UTC', () async {
      answer(() => 'UTC');
      expect(await deviceTimezone(), 'UTC');
    });

    test('ignora nomes que o servidor não aceitaria', () async {
      answer(() => 'Etc/Unknown');
      expect(await deviceTimezone(), isNull);
      answer(() => 'GMT+3');
      expect(await deviceTimezone(), isNull);
    });

    test('falha da plataforma vira null em vez de quebrar', () async {
      answer(() => throw PlatformException(code: 'x'));
      expect(await deviceTimezone(), isNull);
    });
  });
}
