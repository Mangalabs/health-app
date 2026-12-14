import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../health/health_models.dart';
import 'medication_plan.dart';

/// O que dá para responder num aviso de remédio.
enum DoseAction { taken, skipped, snooze, skipAllToday }

/// Resposta dada no aviso, à espera de ir para o servidor.
class DoseReply {
  const DoseReply({
    required this.id,
    required this.medicationId,
    required this.slot,
    required this.status,
    required this.at,
    required this.owner,
  });

  final String id;
  final String medicationId;
  final String slot;
  final MedicationStatus status;
  final DateTime at;
  final String owner;

  static DoseReply? tryParse(Map<String, dynamic> json) {
    final status = MedicationStatus.parse(json['status'] as String?);
    final at = DateTime.tryParse((json['at'] as String?) ?? '');
    final id = json['id'] as String?;
    final medicationId = json['medicationId'] as String?;
    final slot = json['slot'] as String?;
    if (status == null || at == null || id == null) return null;
    if (medicationId == null || slot == null) return null;
    return DoseReply(
      id: id,
      medicationId: medicationId,
      slot: slot,
      status: status,
      at: at,
      owner: (json['owner'] as String?) ?? '',
    );
  }
}

/// Aviso em que a pessoa tocou.
class OpenedReminder {
  const OpenedReminder({
    required this.medicationId,
    this.slot,
    this.title = '',
  });

  final String medicationId;

  /// Nulo no aviso de "acabando".
  final String? slot;
  final String title;
}

/// Avisos de remédio que insistem até a resposta. Só o Android faz isso; nos
/// outros os remédios entram como lembretes comuns.
abstract class MedicationAlarms {
  bool get supported;

  /// Troca o que o aparelho tem agendado por [plan].
  Future<void> sync(MedicationPlan plan);

  /// Para todos os avisos. As respostas ainda não enviadas ficam.
  Future<void> clear();

  /// O mesmo que tocar num botão do aviso.
  Future<void> act(String medicationId, String slot, DoseAction action);

  /// Dose respondida dentro do app: só para de tocar.
  Future<void> answered(String medicationId, String slot);

  Future<List<DoseReply>> replies();
  Future<void> acknowledge(List<String> ids);

  /// O aviso em que a pessoa tocou, uma vez só.
  Future<OpenedReminder?> takeOpened();

  /// Avisa quando há resposta nova ou um aviso foi aberto com o app vivo.
  void listen({VoidCallback? onReplies, VoidCallback? onOpened});
}

class AndroidMedicationAlarms implements MedicationAlarms {
  static const _channel = MethodChannel('healthy/medication_alarms');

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
  Future<void> sync(MedicationPlan plan) =>
      _call<void>('sync', jsonEncode(plan.toJson()));

  @override
  Future<void> clear() => _call<void>('clear');

  @override
  Future<void> act(String medicationId, String slot, DoseAction action) =>
      _call<void>('act', {
        'medicationId': medicationId,
        'slot': slot,
        'action': action.name,
      });

  @override
  Future<void> answered(String medicationId, String slot) => _call<void>(
    'answered',
    {'medicationId': medicationId, 'slot': slot},
  );

  @override
  Future<List<DoseReply>> replies() async {
    final raw = await _call<String>('replies');
    if (raw == null) return const [];
    return [
      for (final item in jsonDecode(raw) as List)
        ?DoseReply.tryParse(Map<String, dynamic>.from(item as Map)),
    ];
  }

  @override
  Future<void> acknowledge(List<String> ids) =>
      _call<void>('acknowledge', ids);

  @override
  Future<OpenedReminder?> takeOpened() async {
    final data = await _call<Map<Object?, Object?>>('takeOpened');
    final medicationId = data?['medicationId'] as String?;
    if (medicationId == null) return null;
    return OpenedReminder(
      medicationId: medicationId,
      slot: data?['slot'] as String?,
      title: (data?['title'] as String?) ?? '',
    );
  }

  @override
  void listen({VoidCallback? onReplies, VoidCallback? onOpened}) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'changed') onReplies?.call();
      if (call.method == 'opened') onOpened?.call();
    });
  }
}

class NoMedicationAlarms implements MedicationAlarms {
  const NoMedicationAlarms();

  @override
  bool get supported => false;
  @override
  Future<void> sync(MedicationPlan plan) async {}
  @override
  Future<void> clear() async {}
  @override
  Future<void> act(String medicationId, String slot, DoseAction action) async {}
  @override
  Future<void> answered(String medicationId, String slot) async {}
  @override
  Future<List<DoseReply>> replies() async => const [];
  @override
  Future<void> acknowledge(List<String> ids) async {}
  @override
  Future<OpenedReminder?> takeOpened() async => null;
  @override
  void listen({VoidCallback? onReplies, VoidCallback? onOpened}) {}
}

final medicationAlarmsProvider = Provider<MedicationAlarms>(
  (ref) => !kIsWeb && defaultTargetPlatform == TargetPlatform.android
      ? AndroidMedicationAlarms()
      : const NoMedicationAlarms(),
);
