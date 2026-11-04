import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../health/health_providers.dart';
import 'widgets/exercise_card.dart';
import 'widgets/home_header.dart';
import 'widgets/medications_card.dart';
import 'widgets/water_card.dart';
import 'widgets/weight_card.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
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
                children: const [
                  HomeHeader(),
                  SizedBox(height: 24),
                  MedicationsCard(),
                  SizedBox(height: 24),
                  WaterCard(),
                  SizedBox(height: 24),
                  ExerciseCard(),
                  SizedBox(height: 24),
                  WeightCard(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
