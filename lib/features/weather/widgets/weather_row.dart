import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../pet/pet_providers.dart';
import '../pet_context.dart';
import '../weather_controller.dart';
import '../weather_format.dart';
import '../weather_models.dart';
import 'city_picker.dart';
import 'weather_sheet.dart';

/// Uma linha com o tempo de agora, embaixo do mascote. Tocar abre os detalhes.
class WeatherRow extends ConsumerStatefulWidget {
  const WeatherRow({super.key});

  @override
  ConsumerState<WeatherRow> createState() => _WeatherRowState();
}

class _WeatherRowState extends ConsumerState<WeatherRow> {
  @override
  void initState() {
    super.initState();
    // Voltar para a tela do pet já confere se o clima está em dia.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(ref.read(weatherControllerProvider.notifier).refreshIfOld());
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(weatherControllerProvider);
    if (!state.loaded) return const SizedBox(height: 56);

    final place = state.place;
    if (place == null) {
      return _Line(
        key: const ValueKey('weather-setup'),
        icon: Icons.wb_cloudy_outlined,
        title: 'Clima na sua cidade',
        detail: 'Tempo e avisos oficiais. Toque para ativar.',
        onTap: () => showCityPicker(context),
      );
    }

    final report = state.report;
    final now = ref.read(petClockProvider)();
    if (report == null || report.current == null) {
      final alerts = _quiet(report, now);
      return _Line(
        key: const ValueKey('weather-row'),
        icon: Icons.cloud_off_rounded,
        title: state.busy
            ? 'Buscando o clima...'
            : 'Clima indisponível agora',
        detail: place.title,
        badge: _badge(alerts),
        onTap: () => showWeatherSheet(context),
      );
    }

    final current = report.current!;
    final fresh = report.currentAt(now) != null;
    final time = clock(report.local(current.observedAt));
    final alerts = _quiet(report, now);
    final feels = current.apparentTemperature == null
        ? ''
        : 'sensação ${degrees(current.apparentTemperature)} · ';

    return _Line(
      key: const ValueKey('weather-row'),
      icon: weatherIcon(
        current.sky,
        current.rain,
        thunder: current.thunder,
        night: isNightAt(now, report),
      ),
      muted: !fresh,
      title: fresh
          ? '${degrees(current.temperature)} · ${current.label}'
          : 'Última leitura: ${degrees(current.temperature)} ${current.label}',
      detail: fresh
          ? '$feels${place.title} · $time'
          : '${place.title} · ${dayAndClock(report.local(current.observedAt))} · '
                'pode estar desatualizada',
      warning: state.error != null ? 'Não consegui atualizar agora.' : null,
      badge: _badge(alerts),
      onTap: () => showWeatherSheet(context),
    );
  }

  /// Os de destaque já estão na faixa acima: o selo conta só os discretos.
  static int _quiet(WeatherReport? report, DateTime now) =>
      report?.alertsAt(now).where((a) => a.emphasis < 2).length ?? 0;

  static String? _badge(int alerts) => switch (alerts) {
    0 => null,
    1 => '1 aviso',
    _ => '$alerts avisos',
  };
}

class _Line extends StatelessWidget {
  const _Line({
    super.key,
    required this.icon,
    required this.title,
    required this.detail,
    required this.onTap,
    this.warning,
    this.badge,
    this.muted = false,
  });

  final IconData icon;
  final String title;
  final String detail;
  final VoidCallback onTap;
  final String? warning;
  final String? badge;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surfaceSecondary,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
          child: Row(
            children: [
              Icon(
                icon,
                color: muted
                    ? AppColors.mutedForeground
                    : AppColors.brandPurpleDark,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: muted
                            ? AppColors.mutedForeground
                            : AppColors.foreground,
                      ),
                    ),
                    Text(
                      detail,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.mutedForeground,
                      ),
                    ),
                    if (warning != null)
                      Text(
                        warning!,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.destructive,
                        ),
                      ),
                  ],
                ),
              ),
              if (badge != null) ...[
                const SizedBox(width: 8),
                Container(
                  key: const ValueKey('weather-badge'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.brandLilac.withValues(alpha: .45),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    badge!,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.brandPurpleDark,
                    ),
                  ),
                ),
              ],
              const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.mutedForeground,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
