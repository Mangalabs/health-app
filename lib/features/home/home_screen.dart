import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/body_goal.dart';
import '../auth/auth_controller.dart';
import '../fasting/fasting_card.dart';
import '../health/health_providers.dart';
import '../weather/weather_controller.dart';
import '../weather/widgets/alert_banner.dart';
import 'widgets/daily_goal_card.dart';
import 'widgets/exercise_card.dart';
import 'widgets/home_header.dart';
import 'widgets/meals_card.dart';
import 'widgets/medications_card.dart';
import 'widgets/setup_banner.dart';
import 'widgets/water_card.dart';
import 'widgets/weight_card.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(authControllerProvider).user?.profile;
    final tracks = profile?.activeModules ?? TrackedModule.legacyDefaults;

    // Cada card só aparece se a pessoa escolheu acompanhar aquilo.
    final cards = <Widget>[
      if (profile != null && !profile.setupCompleted) const SetupBanner(),
      const DailyGoalCard(),
      if (tracks.contains(TrackedModule.medication)) const MedicationsCard(),
      if (tracks.contains(TrackedModule.hydration)) const WaterCard(),
      if (tracks.contains(TrackedModule.fasting)) const FastingCard(),
      if (tracks.contains(TrackedModule.meals)) const MealsCard(),
      if (tracks.contains(TrackedModule.exercise)) const ExerciseCard(),
      if (tracks.contains(TrackedModule.weight)) const WeightCard(),
    ];

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            unawaited(ref.read(weatherControllerProvider.notifier).refresh());
            refreshHome(ref);
            // O indicador some quando o card mais pesado recarrega; erros aparecem no próprio card.
            try {
              await ref.read(medicationsTodayProvider.future);
            } catch (_) {}
          },
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 448),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 32, 16, 32),
                children: [
                  const HomeHeader(),
                  // Só aparece quando há aviso oficial em destaque.
                  const AlertBanner(padding: EdgeInsets.only(top: 24)),
                  for (final card in cards) ...[
                    const SizedBox(height: 24),
                    card,
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
