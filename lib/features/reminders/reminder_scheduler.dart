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

  /// Troca todos os lembretes agendados por [specs].
  Future<void> replaceAll(List<ReminderSpec> specs);

  Future<void> cancelAll();

  /// Mostra uma notificação agora, para a pessoa testar.
  Future<void> showTest(String title, String body);
}

const _channelId = 'healthy_reminders';
const _channelName = 'Lembretes';
const _channelDescription = 'Lembretes gentis de água, remédios e refeições';

class LocalNotificationsScheduler implements ReminderScheduler {
  LocalNotificationsScheduler({
    FlutterLocalNotificationsPlugin? plugin,
    Future<String?> Function()? timezoneName,
  }) : _plugin = plugin ?? FlutterLocalNotificationsPlugin(),
       _timezoneName = timezoneName ?? deviceTimezone;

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
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
  }

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: _channelDescription,
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
    ),
    iOS: DarwinNotificationDetails(),
  );

  @override
  Future<bool> requestPermission() async {
    await _ensureReady();
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android != null) {
      return await android.requestNotificationsPermission() ?? false;
    }
    final ios = _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    if (ios != null) {
      return await ios.requestPermissions(alert: true, sound: true) ?? false;
    }
    return false;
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
    await _plugin.cancelAll();
    final now = tz.TZDateTime.now(tz.local);
    for (final spec in specs) {
      await _plugin.zonedSchedule(
        id: spec.id,
        title: spec.title,
        body: spec.body,
        scheduledDate: nextOccurrence(now, spec.hour, spec.minute),
        notificationDetails: _details,
        // Aproximado: não pede a permissão de alarme exato e gasta menos bateria.
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.time,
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
      notificationDetails: _details,
    );
  }
}

final reminderSchedulerProvider = Provider<ReminderScheduler>(
  (ref) => LocalNotificationsScheduler(),
);
