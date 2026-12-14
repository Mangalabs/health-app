import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'care_plan.dart';

/// Registro feito num botão de aviso, à espera de ir para o servidor.
class CareReply {
  const CareReply({
    required this.id,
    required this.type,
    required this.value,
    required this.at,
    required this.owner,
  });

  final String id;

  /// `water`, `meal`, `exercise` ou `fastStart`.
  final String type;
  final String value;
  final DateTime at;
  final String owner;

  static CareReply? tryParse(Map<String, dynamic> json) {
    final id = json['id'] as String?;
    final type = json['type'] as String?;
    final at = DateTime.tryParse((json['at'] as String?) ?? '');
    if (id == null || type == null || at == null) return null;
    return CareReply(
      id: id,
      type: type,
      value: (json['value'] as String?) ?? '',
      at: at,
      owner: (json['owner'] as String?) ?? '',
    );
  }
}

/// Avisos com botões (água, refeições, treino, peso, jejum e pet). Só o Android;
/// nos outros aparelhos ficam os lembretes comuns.
abstract class CareAlarms {
  bool get supported;

  /// Troca o que o aparelho tem agendado por [plan].
  Future<void> sync(CarePlan plan);

  /// Para todos os avisos. Os registros ainda não enviados ficam.
  Future<void> clear();

  Future<List<CareReply>> replies();
  Future<void> acknowledge(List<String> ids);

  /// Para onde o aviso tocado quer levar, uma vez só.
  Future<String?> takeOpened();

  void listen({VoidCallback? onReplies, VoidCallback? onOpened});
}

class AndroidCareAlarms implements CareAlarms {
  static const _channel = MethodChannel('healthy/care_alarms');

  @override
  bool get supported => true;

  Future<T?> _call<T>(String method, [Object? arguments]) async {
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on MissingPluginException {
      // Nos testes não há o lado do Android.
      return null;
    }
  }

  @override
  Future<void> sync(CarePlan plan) =>
      _call<void>('sync', jsonEncode(plan.toJson()));

  @override
  Future<void> clear() => _call<void>('clear');

  @override
  Future<List<CareReply>> replies() async {
    final raw = await _call<String>('replies');
    if (raw == null) return const [];
    return [
      for (final item in jsonDecode(raw) as List)
        ?CareReply.tryParse(Map<String, dynamic>.from(item as Map)),
    ];
  }

  @override
  Future<void> acknowledge(List<String> ids) =>
      _call<void>('acknowledge', ids);

  @override
  Future<String?> takeOpened() => _call<String>('takeOpened');

  @override
  void listen({VoidCallback? onReplies, VoidCallback? onOpened}) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'changed') onReplies?.call();
      if (call.method == 'opened') onOpened?.call();
    });
  }
}

class NoCareAlarms implements CareAlarms {
  const NoCareAlarms();

  @override
  bool get supported => false;
  @override
  Future<void> sync(CarePlan plan) async {}
  @override
  Future<void> clear() async {}
  @override
  Future<List<CareReply>> replies() async => const [];
  @override
  Future<void> acknowledge(List<String> ids) async {}
  @override
  Future<String?> takeOpened() async => null;
  @override
  void listen({VoidCallback? onReplies, VoidCallback? onOpened}) {}
}

final careAlarmsProvider = Provider<CareAlarms>(
  (ref) => !kIsWeb && defaultTargetPlatform == TargetPlatform.android
      ? AndroidCareAlarms()
      : const NoCareAlarms(),
);
