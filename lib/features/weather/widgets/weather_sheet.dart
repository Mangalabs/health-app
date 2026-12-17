import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../pet/pet_providers.dart';
import '../weather_controller.dart';
import '../weather_format.dart';
import '../weather_models.dart';
import 'alert_banner.dart';
import 'city_picker.dart';
import 'open_link.dart';

/// Detalhes do clima: avisos oficiais primeiro, depois o tempo e as fontes.
Future<void> showWeatherSheet(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => const _WeatherSheet(),
    );

const _muted = TextStyle(color: AppColors.mutedForeground, fontSize: 13);

const emergencyNote =
    'Este app não substitui os alertas que a Defesa Civil envia direto ao '
    'celular. Em emergência, ligue 199 (Defesa Civil) ou 193 (Bombeiros).';

class _WeatherSheet extends ConsumerWidget {
  const _WeatherSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(weatherControllerProvider);
    final controller = ref.read(weatherControllerProvider.notifier);
    final place = state.place;
    final report = state.report;
    final now = ref.read(petClockProvider)();

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * .88,
      ),
      child: SingleChildScrollView(
        key: const ValueKey('weather-sheet'),
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (place != null) ...[
              Text(
                place.title,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: AppColors.brandPurple,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                [
                  place.fromGps
                      ? 'pela sua localização aproximada'
                      : 'cidade escolhida',
                  if (place.approximate) 'ponto no centro do município',
                  if (report != null && state.fetchedAt != null)
                    'consultado às ${clock(report.local(state.fetchedAt!))}',
                ].join(' · '),
                style: _muted,
              ),
            ],
            if (state.busy) ...[
              const SizedBox(height: 8),
              const LinearProgressIndicator(),
            ],
            if (state.error != null) ...[
              const SizedBox(height: 8),
              Text(
                '${state.error} O que aparece aqui é da última consulta que '
                'deu certo.',
                key: const ValueKey('weather-error'),
                style: const TextStyle(color: AppColors.destructive),
              ),
            ],
            if (report != null) ...[
              ..._alerts(context, report, now),
              ..._current(context, report, now),
              ..._advisories(context, report),
              ..._hours(context, report, now),
              ..._days(context, report, now),
              ..._sources(context, report),
            ],
            const SizedBox(height: 16),
            const Text(emergencyNote, style: _muted),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                OutlinedButton.icon(
                  key: const ValueKey('weather-refresh'),
                  onPressed: state.busy
                      ? null
                      : () => unawaited(controller.refresh()),
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Atualizar'),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('weather-change'),
                  onPressed: () => showCityPicker(context),
                  icon: const Icon(Icons.edit_location_alt_rounded),
                  label: const Text('Trocar cidade'),
                ),
                TextButton(
                  key: const ValueKey('weather-off'),
                  onPressed: () {
                    unawaited(controller.turnOff());
                    Navigator.of(context).pop();
                  },
                  child: const Text('Desligar o clima'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static Widget _title(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 8),
    child: Text(
      text,
      style: Theme.of(context).textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w700,
        color: AppColors.brandPurpleDark,
      ),
    ),
  );

  List<Widget> _alerts(
    BuildContext context,
    WeatherReport report,
    DateTime now,
  ) {
    final alerts = report.alertsAt(now);
    // Sem consultar todas as fontes, não dá para dizer que não há aviso.
    final failed = [
      for (final source in report.sources)
        if (!source.ok && source.alertSource != null) source.name,
    ];
    return [
      _title(context, 'Avisos e alertas oficiais'),
      if (failed.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            'Não consegui consultar: ${failed.join('; ')}. Pode haver avisos '
            'que não aparecem aqui.',
            key: const ValueKey('weather-alerts-unknown'),
            style: const TextStyle(color: AppColors.destructive),
          ),
        ),
      if (alerts.isEmpty && failed.isEmpty)
        const Text(
          'Nenhum aviso ou alerta vigente encontrado para o município nas '
          'fontes consultadas.',
          key: ValueKey('weather-no-alerts'),
        ),
      for (final alert in alerts) _AlertCard(alert: alert, report: report),
    ];
  }

  List<Widget> _current(
    BuildContext context,
    WeatherReport report,
    DateTime now,
  ) {
    final current = report.current;
    if (current == null) {
      return [
        _title(context, 'Agora'),
        const Text('Sem dados do tempo agora.'),
      ];
    }
    final fresh = report.currentAt(now) != null;
    final wind = current.windSpeed == null
        ? null
        : '${current.windSpeed!.round()} km/h'
              '${current.windDirection == null ? '' : ' de ${compass(current.windDirection!)}'}';
    final values = <(String, String?)>[
      ('Temperatura', _value(current.temperature, '°C')),
      ('Sensação', _value(current.apparentTemperature, '°C')),
      ('Umidade', _value(current.humidity, '%')),
      ('Vento', wind),
      ('Rajadas', _value(current.windGusts, ' km/h')),
      ('Índice UV', _value(current.uvIndex, '')),
      ('Chuva', current.rain.label),
    ];
    return [
      _title(context, fresh ? 'Agora' : 'Última leitura'),
      Text(
        '${current.label} · ${dayAndClock(report.local(current.observedAt))}'
        '${fresh ? '' : ' · pode estar desatualizada'}',
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (label, value) in values)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.surfaceSecondary,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(label, style: _muted),
                  Text(
                    value ?? 'sem dado',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
        ],
      ),
    ];
  }

  static String? _value(double? value, String unit) =>
      value == null ? null : '${value.round()}$unit';

  List<Widget> _advisories(BuildContext context, WeatherReport report) {
    if (report.advisories.isEmpty) return const [];
    return [
      _title(context, 'Atenção para hoje'),
      const Text(
        'Calculado pelo app a partir da previsão. Não é aviso oficial.',
        style: _muted,
      ),
      for (final item in report.advisories)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text('${item.title}. ${item.detail}'),
        ),
    ];
  }

  List<Widget> _hours(
    BuildContext context,
    WeatherReport report,
    DateTime now,
  ) {
    final hours = [
      for (final hour in report.hourly)
        if (hour.time.isAfter(now.subtract(const Duration(hours: 1)))) hour,
    ].take(12).toList();
    if (hours.isEmpty) return const [];
    return [
      _title(context, 'Próximas horas'),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final hour in hours)
              Padding(
                padding: const EdgeInsets.only(right: 18),
                child: Column(
                  children: [
                    Text(clock(report.local(hour.time)), style: _muted),
                    const SizedBox(height: 4),
                    Icon(
                      weatherIcon(hour.sky, hour.rain, thunder: hour.thunder),
                      size: 22,
                      color: AppColors.brandPurpleDark,
                      semanticLabel: hour.label,
                    ),
                    Text(
                      degrees(hour.temperature),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    if (hour.precipitationProbability != null)
                      Text(
                        '${hour.precipitationProbability!.round()}%',
                        style: _muted,
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
      const Text('A porcentagem é a chance de chuva.', style: _muted),
    ];
  }

  List<Widget> _days(
    BuildContext context,
    WeatherReport report,
    DateTime now,
  ) {
    if (report.daily.isEmpty && report.official.isEmpty) return const [];
    final localNow = report.local(now);
    final official = {for (final day in report.official) day.date: day};
    final dates = {
      for (final day in report.daily) day.date,
      ...official.keys,
    }.toList()..sort();
    final model = {for (final day in report.daily) day.date: day};
    final today =
        '${localNow.year.toString().padLeft(4, '0')}-'
        '${localNow.month.toString().padLeft(2, '0')}-'
        '${localNow.day.toString().padLeft(2, '0')}';
    return [
      _title(context, 'Próximos dias'),
      for (final date in dates.where((d) => d.compareTo(today) >= 0).take(5))
        _DayRow(
          name: dayName(date, localNow),
          model: model[date],
          official: official[date],
        ),
    ];
  }

  List<Widget> _sources(BuildContext context, WeatherReport report) => [
    _title(context, 'Fontes'),
    for (final source in report.sources)
      InkWell(
        onTap: () => openSourceLink(context, source.url),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Text(
            '${source.name}: '
            '${source.updatedAt == null ? 'sem resposta' : 'lida em ${dayAndClock(report.local(source.updatedAt!))}'}'
            '${!source.ok && source.updatedAt != null ? ' (falhou depois disso)' : ''}',
            style: _muted,
          ),
        ),
      ),
    const Text('Dados de previsão: Open-Meteo.com (CC BY 4.0).', style: _muted),
  ];
}

class _DayRow extends StatelessWidget {
  const _DayRow({required this.name, this.model, this.official});

  final String name;
  final DayWeather? model;
  final OfficialDay? official;

  @override
  Widget build(BuildContext context) {
    final day = model;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(
                width: 84,
                child: Text(
                  name,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              if (day != null) ...[
                Icon(
                  weatherIcon(day.sky, day.rain, thunder: day.thunder),
                  size: 20,
                  color: AppColors.brandPurpleDark,
                ),
                const SizedBox(width: 8),
                Expanded(child: Text(day.label)),
                Text('${degrees(day.min)} / ${degrees(day.max)}'),
              ],
            ],
          ),
          if (day?.precipitationProbability != null)
            Text(
              'Chance de chuva: ${day!.precipitationProbability!.round()}%',
              style: _muted,
            ),
          if (official != null)
            Text(
              'INMET: ${[
                for (final p in official!.periods)
                  if (p.summary.isNotEmpty) '${p.label}: ${p.summary.toLowerCase()}',
              ].join('; ')}',
              style: _muted,
            ),
        ],
      ),
    );
  }
}

/// Um aviso inteiro, como a fonte publicou.
class _AlertCard extends StatelessWidget {
  const _AlertCard({required this.alert, required this.report});

  final OfficialAlert alert;
  final WeatherReport report;

  String _at(DateTime time) => dayAndClock(report.local(time));

  @override
  Widget build(BuildContext context) {
    final color = alertColor(alert.emphasis);
    return Container(
      key: ValueKey('alert-${alert.id}'),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .07),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withValues(alpha: .6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${alert.severity} · ${alert.event}',
            style: const TextStyle(fontWeight: FontWeight.w700, height: 1.25),
          ),
          const SizedBox(height: 2),
          Text('${alert.kindLabel} · ${alert.issuer}', style: _muted),
          if (alert.startsAt != null || alert.endsAt != null)
            Text(
              [
                if (alert.startsAt != null) 'De ${_at(alert.startsAt!)}',
                if (alert.endsAt != null) 'até ${_at(alert.endsAt!)}',
              ].join(' '),
              style: _muted,
            ),
          Text(
            [
              if (alert.issuedAt != null) 'Emitido em ${_at(alert.issuedAt!)}',
              'consultado em ${_at(alert.checkedAt)}',
            ].join(' · '),
            style: _muted,
          ),
          if (alert.area.isNotEmpty)
            Text('Área: ${alert.area}', style: _muted),
          if (alert.match == 'partial')
            const Text(
              'A área do aviso pega parte do município.',
              style: _muted,
            ),
          if (alert.description.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(alert.description, style: const TextStyle(height: 1.35)),
          ],
          if (alert.instructions.isNotEmpty) ...[
            const SizedBox(height: 8),
            const Text(
              'Orientações',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            for (final line in alert.instructions)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text('• $line', style: const TextStyle(height: 1.35)),
              ),
          ],
          TextButton.icon(
            onPressed: () => openSourceLink(context, alert.url),
            icon: const Icon(Icons.open_in_new_rounded, size: 18),
            label: const Text('Ver na fonte'),
          ),
        ],
      ),
    );
  }
}
