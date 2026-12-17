import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../pet/pet_providers.dart';
import '../weather_controller.dart';
import '../weather_format.dart';
import '../weather_models.dart';
import 'weather_sheet.dart';

/// Cor do destaque. A palavra do nível é sempre a da fonte.
Color alertColor(int emphasis) => switch (emphasis) {
  3 => AppColors.destructive,
  2 => AppColors.warning,
  _ => AppColors.brandPurpleDark,
};

/// O aviso mais grave que vale agora, quando é de destaque. Não aparece nada
/// se não houver.
class AlertBanner extends ConsumerWidget {
  const AlertBanner({super.key, this.padding = EdgeInsets.zero});

  /// Espaço em volta, só quando o aviso aparece.
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final report = ref.watch(weatherControllerProvider).report;
    if (report == null) return const SizedBox.shrink();
    final now = ref.read(petClockProvider)();
    final strong = [
      for (final alert in report.alertsAt(now))
        if (alert.emphasis >= 2) alert,
    ];
    if (strong.isEmpty) return const SizedBox.shrink();
    // Primeiro os que já estão valendo; entre eles, os mais graves.
    final alerts = [
      ...strong.where((a) => a.startsBy(now)),
      ...strong.where((a) => !a.startsBy(now)),
    ];
    return Padding(
      padding: padding,
      child: _Banner(
        alert: alerts.first,
        others: alerts.length - 1,
        upcoming: !alerts.first.startsBy(now),
        report: report,
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({
    required this.alert,
    required this.others,
    required this.upcoming,
    required this.report,
  });

  final OfficialAlert alert;
  final int others;

  /// Ainda não começou.
  final bool upcoming;
  final WeatherReport report;

  @override
  Widget build(BuildContext context) {
    final color = alertColor(alert.emphasis);
    final until = upcoming
        ? ' · a partir de ${dayAndClock(report.local(alert.startsAt!))}'
        : alert.endsAt == null
        ? ''
        : ' · até ${dayAndClock(report.local(alert.endsAt!))}';
    return Semantics(
      liveRegion: true,
      button: true,
      child: Material(
        key: const ValueKey('alert-banner'),
        color: Color.alphaBlend(color.withValues(alpha: .1), Colors.white),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: color, width: 1.5),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => showWeatherSheet(context),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.warning_amber_rounded, color: color, size: 28),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${alert.severity} · ${alert.event}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${alert.kindLabel}$until',
                        style: const TextStyle(fontSize: 13),
                      ),
                      if (others > 0)
                        Text(
                          others == 1
                              ? 'Há mais 1 em destaque.'
                              : 'Há mais $others em destaque.',
                          style: const TextStyle(fontSize: 13),
                        ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
