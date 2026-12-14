import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:healthy_app/core/theme/app_theme.dart';
import 'package:healthy_app/features/goals/goals_repository.dart';
import 'package:healthy_app/features/health/health_models.dart';
import 'package:healthy_app/features/health/health_providers.dart';
import 'package:healthy_app/features/health/health_repository.dart';
import 'package:healthy_app/features/home/widgets/meals_card.dart';

class _FakeHealth extends HealthRepository {
  _FakeHealth() : super(Dio());

  final logs = <MealLog>[];
  final logged = <MealType>[];
  final removed = <String>[];
  bool fail = false;

  @override
  Future<List<MealLog>> mealsToday() async => [...logs];

  @override
  Future<void> logMeal(MealType type, {DateTime? at}) async {
    if (fail) throw Exception('sem rede');
    logged.add(type);
    logs.add(MealLog(id: 'm${logs.length}', type: type, loggedAt: DateTime.now()));
  }

  @override
  Future<void> removeMeal(String id) async {
    removed.add(id);
    logs.removeWhere((l) => l.id == id);
  }
}

void main() {
  group('modelos', () {
    test('lê a marcação e ignora tipo desconhecido', () {
      final log = MealLog.tryParse({
        'id': 'a',
        'mealType': 'LUNCH',
        'loggedAt': '2026-11-16T15:00:00.000Z',
      });
      expect(log!.type, MealType.lunch);
      expect(log.type.label, 'Almoço');
      expect(MealLog.tryParse({'id': 'a', 'mealType': 'PIZZA', 'loggedAt': '2026-11-16T15:00:00Z'}), isNull);
      expect(MealLog.tryParse({'id': 'a', 'mealType': 'LUNCH', 'loggedAt': 'x'}), isNull);
    });

    test('texto de status só fala do que foi marcado', () {
      expect(mealsStatusText(0), contains('Marque'));
      expect(mealsStatusText(2), '2 de 3 refeições marcadas.');
      expect(mealsStatusText(3), contains('Que bom cuidar de você'));
      expect(mealsStatusText(4), contains('Que bom cuidar de você'));
    });
  });

  group('MealsCard', () {
    late _FakeHealth health;

    Future<void> open(WidgetTester tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            healthRepositoryProvider.overrideWithValue(health),
            gamificationProvider.overrideWith(
              (ref) => throw UnimplementedError('não usado'),
            ),
            dailyGoalProvider.overrideWith(
              (ref) => throw UnimplementedError('não usado'),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light(useGoogleFonts: false),
            home: const Scaffold(body: SingleChildScrollView(child: MealsCard())),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    FilterChip chip(WidgetTester tester, MealType type) => tester.widget<FilterChip>(
      find.byKey(ValueKey('meal-${type.name}')),
    );

    setUp(() => health = _FakeHealth());

    testWidgets('mostra as quatro refeições e lembra que não conta calorias', (tester) async {
      await open(tester);
      for (final type in MealType.values) {
        expect(find.byKey(ValueKey('meal-${type.name}')), findsOneWidget);
        expect(chip(tester, type).selected, isFalse);
      }
      expect(find.textContaining('Sem contar calorias'), findsOneWidget);
      expect(find.text('Marque o que você já comeu hoje.'), findsOneWidget);
    });

    testWidgets('marca uma refeição e atualiza o status', (tester) async {
      await open(tester);
      await tester.tap(find.byKey(const ValueKey('meal-breakfast')));
      await tester.pumpAndSettle();
      expect(health.logged, [MealType.breakfast]);
      expect(chip(tester, MealType.breakfast).selected, isTrue);
      expect(find.text('1 de 3 refeições marcadas.'), findsOneWidget);
      expect(find.text('Café da manhã marcado!'), findsOneWidget);
    });

    testWidgets('tocar de novo desfaz a marcação', (tester) async {
      health.logs.add(
        MealLog(id: 'm0', type: MealType.lunch, loggedAt: DateTime.now()),
      );
      await open(tester);
      expect(chip(tester, MealType.lunch).selected, isTrue);

      await tester.tap(find.byKey(const ValueKey('meal-lunch')));
      await tester.pumpAndSettle();
      expect(health.removed, ['m0']);
      expect(chip(tester, MealType.lunch).selected, isFalse);
    });

    testWidgets('com três marcadas o dia fecha com uma mensagem gentil', (tester) async {
      for (final type in [MealType.breakfast, MealType.lunch, MealType.dinner]) {
        health.logs.add(
          MealLog(id: type.api, type: type, loggedAt: DateTime.now()),
        );
      }
      await open(tester);
      expect(find.textContaining('Que bom cuidar de você'), findsOneWidget);
    });

    testWidgets('falha ao marcar avisa e não marca', (tester) async {
      health.fail = true;
      await open(tester);
      await tester.tap(find.byKey(const ValueKey('meal-dinner')));
      await tester.pumpAndSettle();
      expect(find.text('Ops!'), findsOneWidget);
      expect(chip(tester, MealType.dinner).selected, isFalse);
    });
  });
}
