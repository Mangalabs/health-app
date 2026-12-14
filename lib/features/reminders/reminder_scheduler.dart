import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../../core/utils/device_timezone.dart';
import 'reminder_models.dart';

/// Agenda os lembretes no aparelho. A versão real usa notificações locais;
/// nos testes entra uma versão de mentirinha.
abstract class ReminderScheduler {
  /// Pede permissão para notificar. Devolve true se foi concedida.
  Future<bool> requestPermission();

  /// Se o aparelho deixa o app notificar, sem perguntar nada.
  Future<bool> notificationsAllowed();

  /// Se dá para agendar na hora exata; sem isso o Android pode atrasar o aviso.
  Future<bool> canScheduleExact();

  /// Abre o ajuste do sistema para permitir a hora exata.
  Future<void> requestExact();

  /// Troca todos os lembretes agendados por [specs].
  Future<void> replaceAll(List<ReminderSpec> specs);

  /// Apaga os agendados e os que já estão na barra de notificações.
  Future<void> cancelAll();

  /// Mostra uma notificação agora, para a pessoa testar.
  Future<void> showTest(String title, String body);
}

class LocalNotificationsScheduler implements ReminderScheduler {
  LocalNotificationsScheduler({
    FlutterLocalNotificationsPlugin? plugin,
    Future<String?> Function()? timezoneName,
  }) : _plugin = plugin ?? FlutterLocalNotificationsPlugin(),
       // O nome cru: trocar `GMT` por outro fuso faria o aviso tocar fora de hora.
       _timezoneName = timezoneName ?? rawDeviceTimezone;

  final FlutterLocalNotificationsPlugin _plugin;
  final Future<String?> Function() _timezoneName;
  Future<void>? _ready;

  Future<void> _ensureReady() => _ready ??= _init();

  Future<void> _init() async {
    tzdata.initializeTimeZones();
    final name = await _timezoneName() ?? 'America/Sao_Paulo';
    try {
      tz.setLocalLocation(tz.getLocation(name));
    } catch (_) {
      tz.setLocalLocation(tz.getLocation('America/Sao_Paulo'));
    }
    await _plugin.initialize(
      settings: const InitializationSettings(
        // Ícone branco próprio; o do app viraria um quadrado na barra.
        android: AndroidInitializationSettings('ic_notification'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
  }

  static const _gentle = NotificationDetails(
    android: AndroidNotificationDetails(
      'healthy_reminders',
      'Lembretes',
      channelDescription: 'Lembretes gentis de água, refeições, jejum e pet',
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
    ),
    iOS: DarwinNotificationDetails(),
  );

  /// Canal à parte: o aviso de remédio salta na tela, e a pessoa pode ajustar
  /// o som dele sem mexer nos outros.
  static const _medication = NotificationDetails(
    android: AndroidNotificationDetails(
      'healthy_medication',
      'Remédios',
      channelDescription: 'Aviso no horário de cada remédio',
      importance: Importance.high,
      priority: Priority.high,
      category: AndroidNotificationCategory.reminder,
    ),
    iOS: DarwinNotificationDetails(),
  );

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  IOSFlutterLocalNotificationsPlugin? get _ios => _plugin
      .resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin
      >();

  @override
  Future<bool> requestPermission() async {
    await _ensureReady();
    final android = _android;
    if (android != null) {
      return await android.requestNotificationsPermission() ?? false;
    }
    return await _ios?.requestPermissions(alert: true, sound: true) ?? false;
  }

  @override
  Future<bool> notificationsAllowed() async {
    await _ensureReady();
    final android = _android;
    if (android != null) {
      return await android.areNotificationsEnabled() ?? false;
    }
    return (await _ios?.checkPermissions())?.isEnabled ?? false;
  }

  @override
  Future<bool> canScheduleExact() async {
    await _ensureReady();
    final android = _android;
    if (android == null) return true;
    return await android.canScheduleExactNotifications() ?? false;
  }

  @override
  Future<void> requestExact() async {
    await _ensureReady();
    await _android?.requestExactAlarmsPermission();
  }

  /// Próxima vez que der [hour]:[minute] no fuso do aparelho.
  @visibleForTesting
  static tz.TZDateTime nextOccurrence(tz.TZDateTime now, int hour, int minute) {
    var next = tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
    if (!next.isAfter(now)) {
      next = tz.TZDateTime(tz.local, now.year, now.month, now.day + 1, hour, minute);
    }
    return next;
  }

  @override
  Future<void> replaceAll(List<ReminderSpec> specs) async {
    await _ensureReady();
    // Só os agendados: um aviso que já tocou fica até a pessoa dispensar.
    await _plugin.cancelAllPendingNotifications();
    final mode = await canScheduleExact()
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;
    final now = tz.TZDateTime.now(tz.local);
    for (final spec in specs) {
      await _plugin.zonedSchedule(
        id: spec.id,
        title: spec.title,
        body: spec.body,
        scheduledDate: spec.at == null
            ? nextOccurrence(now, spec.hour, spec.minute)
            : tz.TZDateTime.from(spec.at!, tz.local),
        notificationDetails: spec.kind == ReminderKind.medication
            ? _medication
            : _gentle,
        androidScheduleMode: mode,
        matchDateTimeComponents: spec.once ? null : DateTimeComponents.time,
      );
    }
  }

  @override
  Future<void> cancelAll() async {
    await _ensureReady();
    await _plugin.cancelAll();
  }

  @override
  Future<void> showTest(String title, String body) async {
    await _ensureReady();
    await _plugin.show(
      id: 9000,
      title: title,
      body: body,
      notificationDetails: _gentle,
    );
  }
}

final reminderSchedulerProvider = Provider<ReminderScheduler>(
  (ref) => LocalNotificationsScheduler(),
);
