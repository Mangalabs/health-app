/// Clima e avisos. Todos os dados aqui são FICTÍCIOS, no formato que o
/// servidor devolve; nenhum é um aviso real.
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:healthy_app/core/api/api_client.dart';
import 'package:healthy_app/core/models/app_user.dart';
import 'package:healthy_app/core/theme/app_theme.dart';
import 'package:healthy_app/features/auth/auth_controller.dart';
import 'package:healthy_app/features/goals/goals_models.dart';
import 'package:healthy_app/features/goals/goals_repository.dart';
import 'package:healthy_app/features/health/health_models.dart';
import 'package:healthy_app/features/health/health_providers.dart';
import 'package:healthy_app/features/pet/mascot/mascot.dart';
import 'package:healthy_app/features/pet/pet_look.dart';
import 'package:healthy_app/features/pet/pet_providers.dart';
import 'package:healthy_app/features/pet/pet_screen.dart';
import 'package:healthy_app/features/pet/pet_state.dart';
import 'package:healthy_app/features/pet/scene/pet_scene.dart';
import 'package:healthy_app/features/weather/location_service.dart';
import 'package:healthy_app/features/weather/pet_context.dart';
import 'package:healthy_app/features/weather/weather_models.dart';
import 'package:healthy_app/features/weather/weather_repository.dart';
import 'package:healthy_app/features/weather/widgets/weather_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

DateTime at(String clock, {String day = '2026-12-16'}) =>
    DateTime.parse('${day}T$clock:00');

/// Data e hora no fuso desta máquina, como o servidor mandaria.
String iso(String clock, {String day = '2026-12-16'}) {
  final offset = at(clock, day: day).timeZoneOffset;
  final total = offset.inMinutes.abs();
  final hours = '${total ~/ 60}'.padLeft(2, '0');
  final minutes = '${total % 60}'.padLeft(2, '0');
  return '${day}T$clock:00${offset.isNegative ? '-' : '+'}$hours:$minutes';
}

final noon = at('12:00');

Map<String, dynamic> alertJson({
  String id = 'idap:ficticio-1',
  String source = 'DEFESA_CIVIL',
  String kind = 'civil_defense_alert',
  String severity = 'Severa',
  int emphasis = 3,
  String? starts,
  String? ends,
}) => {
  'id': id,
  'source': source,
  'kind': kind,
  'issuer': 'Defesa Civil (exemplo fictício)',
  'event': 'ALAGAMENTOS',
  'severity': severity,
  'emphasis': emphasis,
  'issuedAt': iso('09:00'),
  'startsAt': starts ?? iso('09:00'),
  'endsAt': ends ?? iso('20:00'),
  'description': 'Descrição fictícia do aviso.',
  'instructions': ['Evite áreas alagadas.'],
  'area': 'Belém/PA',
  'match': 'municipality',
  'url': 'https://exemplo.invalid/aviso',
  'checkedAt': iso('11:55'),
};

Map<String, dynamic> reportJson({
  String sky = 'clear',
  String rain = 'none',
  String label = 'Céu limpo',
  bool thunder = false,
  bool storm = false,
  double feels = 28,
  bool hot = false,
  String? observed,
  List<Map<String, dynamic>> alerts = const [],
  Set<String> down = const {},
  bool noCurrent = false,
}) => {
  'place': {
    'ibge': '1501402',
    'name': 'Belém',
    'uf': 'PA',
    'lat': -1.46,
    'lon': -48.49,
    'source': 'manual',
    'approximate': false,
  },
  'timezone': 'America/Belem',
  'utcOffsetSeconds': at('12:00').timeZoneOffset.inSeconds,
  'current': noCurrent
      ? null
      : {
          'observedAt': observed ?? iso('12:00'),
          'label': label,
          'sky': sky,
          'rain': rain,
          'thunder': thunder,
          'storm': storm,
          'temperature': 27,
          'apparentTemperature': feels,
          'humidity': 70,
          'windSpeed': 9,
          'windDirection': 90,
          'uvIndex': null,
          'hot': hot,
          'cold': false,
          'dryAir': false,
          'windy': false,
        },
  'hourly': [
    {
      'time': iso('13:00'),
      'label': 'Poucas nuvens',
      'sky': 'clear',
      'rain': 'none',
      'temperature': 28,
      'precipitationProbability': 10,
    },
  ],
  'daily': [
    {
      'date': '2026-12-16',
      'label': label,
      'sky': sky,
      'rain': rain,
      'min': 24,
      'max': 32,
      'precipitationProbability': 40,
      'sunrise': iso('06:03'),
      'sunset': iso('18:15'),
    },
  ],
  'official': [
    {
      'date': '2026-12-16',
      'periods': [
        {'period': 'tarde', 'summary': 'Muitas nuvens'},
      ],
    },
  ],
  'alerts': alerts,
  'advisories': [],
  'sources': [
    for (final (id, name) in const [
      ('openmeteo', 'Open-Meteo'),
      ('inmet_alerts', 'INMET - avisos meteorológicos'),
      ('idap', 'Defesa Civil (IDAP)'),
      ('cemaden', 'Cemaden'),
    ])
      {
        'id': id,
        'name': name,
        'url': 'https://exemplo.invalid',
        'ok': !down.contains(id),
        'updatedAt': down.contains(id) ? null : iso('11:55'),
      },
  ],
  'generatedAt': iso('12:00'),
};

PetState petState({
  PetMood mood = PetMood.calm,
  PetVitality vitality = PetVitality.normal,
  bool inBed = false,
  String message = 'Oi! Estou por aqui. O que vamos fazer hoje?',
}) => PetState(
  look: PetLook(mood: mood, inBed: inBed),
  vitality: vitality,
  message: message,
);

PetPresentation present(
  Map<String, dynamic>? json, {
  DateTime? now,
  PetState? pet,
  bool exercised = false,
}) => presentPet(
  now: now ?? noon,
  pet: pet ?? petState(),
  report: json == null ? null : WeatherReport.fromJson(json),
  exercisedToday: exercised,
);

// ------------------------------------------------------------------- tela

class _Auth extends AuthController {
  @override
  AuthState build() => const AuthState.authenticated(
    AppUser(
      id: 'u1',
      email: 'a@b.com',
      profile: Profile(
        id: 'p1',
        name: 'Ana',
        petName: 'Mel',
        petSpecies: 'RABBIT',
        petDna: {'v': 1},
        trackedModules: {},
        setupCompleted: true,
      ),
    ),
  );
}

class FakeWeather implements WeatherRepository {
  FakeWeather({this.answer});

  /// O que o servidor responde; nulo simula servidor fora do ar.
  Map<String, dynamic>? answer;
  final queries = <Map<String, dynamic>>[];

  @override
  Future<List<City>> cities(String query) async => const [
    City(ibge: '1501402', name: 'Belém', uf: 'PA'),
  ];

  @override
  Future<Map<String, dynamic>> report(Map<String, dynamic> query) async {
    queries.add(query);
    final value = answer;
    if (value == null) {
      throw const FriendlyException('Sem conexão com o servidor.');
    }
    return value;
  }
}

class _NoLocation extends LocationService {
  const _NoLocation();

  @override
  Future<bool> allowed() async => false;

  @override
  Future<Point> current() async => throw const FriendlyException(
    'Sem a permissão, escolha a cidade na lista.',
  );
}

/// Estado guardado no celular, como o app grava.
Map<String, Object> saved(
  Map<String, dynamic> report, {
  String? fetched,
}) => {
  'weather': jsonEncode({
    'user': 'u1',
    'place': report['place'],
    'report': report,
    'fetchedAt': fetched ?? iso('11:59'),
  }),
};

Future<void> open(
  WidgetTester tester,
  FakeWeather weather, {
  Map<String, Object> stored = const {},
  DateTime? now,
}) async {
  SharedPreferences.setMockInitialValues(stored);
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(() {
    tester.view.reset();
    tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
  });
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authControllerProvider.overrideWith(_Auth.new),
        petClockProvider.overrideWithValue(() => now ?? noon),
        petStateProvider.overrideWith((ref) async => petState()),
        gamificationProvider.overrideWith(
          (ref) async => const GamificationStatus(
            totalXp: 0,
            level: 1,
            xpIntoLevel: 0,
            nextLevelGoal: 100,
            progressPercentage: 0,
            streakDays: 0,
            maxStreakDays: 0,
            coins: 0,
          ),
        ),
        dailyGoalProvider.overrideWith(
          (ref) async => const DailyGoal(
            dayKey: '2026-12-16',
            tasks: [],
            complete: false,
            minimumMet: false,
            restDay: false,
            restDayAvailable: false,
            xpToday: 0,
            xpCap: 150,
            coinsToday: 0,
            coins: 0,
            streakDays: 0,
          ),
        ),
        weatherRepositoryProvider.overrideWithValue(weather),
        locationServiceProvider.overrideWithValue(const _NoLocation()),
      ],
      child: MaterialApp(
        theme: AppTheme.light(useGoogleFonts: false),
        home: const PetScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder speech(String text) => find.descendant(
  of: find.byKey(const ValueKey('pet-speech')),
  matching: find.text(text),
);

String sceneShown(WidgetTester tester) =>
    (tester.widget<Image>(find.byKey(const ValueKey('pet-scene'))).image
            as AssetImage)
        .assetName;

Future<void> tapRow(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

void main() {
  group('mascote conforme o momento', () {
    test('sol: cenário ensolarado, jardineira e rosto alegre', () {
      final p = present(reportJson());
      expect(p.scene, PetScene.sunnyDay);
      expect(p.outfit, MascotOutfit.casual);
      expect(p.expression, MascotExpression.happy);
      expect(p.message, contains('voltinha'));
      expect(p.alertFirst, isFalse);
    });

    test('de manhã cedo, tempo bom anima para sair', () {
      final p = present(
        reportJson(observed: iso('07:30')),
        now: at('07:30'),
      );
      expect(p.expression, MascotExpression.excited);
    });

    test('nublado e parcialmente nublado', () {
      expect(present(reportJson(sky: 'partly_cloudy')).scene, PetScene.clearDay);
      final cloudy = present(reportJson(sky: 'cloudy'));
      expect(cloudy.scene, PetScene.cloudy);
      expect(cloudy.expression, isNull);
      expect(present(reportJson(sky: 'fog')).scene, PetScene.cloudy);
    });

    test('chuva: cenário de chuva, sem sol e sem tristeza', () {
      final p = present(reportJson(sky: 'cloudy', rain: 'moderate'));
      expect(p.scene, PetScene.rainy);
      expect(p.expression, MascotExpression.curious);
      expect(p.message, contains('guarda-chuva'));
    });

    test('tempestade: surpreso e fala calma', () {
      final p = present(
        reportJson(sky: 'cloudy', rain: 'heavy', thunder: true, storm: true),
      );
      expect(p.scene, PetScene.rainy);
      expect(p.expression, MascotExpression.surprised);
      expect(p.message, contains('lugar seguro'));
    });

    test('noite: depois do pôr do sol o céu é de noite', () {
      final json = reportJson(observed: iso('19:00'));
      final evening = present(json, now: at('19:00'));
      expect(evening.scene, PetScene.night);
      expect(evening.outfit, MascotOutfit.casual);

      final late = present(
        reportJson(observed: iso('23:00')),
        now: at('23:00'),
        exercised: true,
      );
      expect(late.scene, PetScene.night);
      expect(late.outfit, MascotOutfit.pajamas);
      expect(late.expression, MascotExpression.sleeping);
    });

    test('chuva à noite: chove na cena e o pet está de pijama', () {
      final p = present(
        reportJson(
          rain: 'light',
          observed: iso('23:00'),
        ),
        now: at('23:00'),
      );
      expect(p.scene, PetScene.rainy);
      expect(p.outfit, MascotOutfit.pajamas);
      expect(p.expression, MascotExpression.sleeping);
    });

    test('calor intenso: cansado e lembra da água sem cobrar', () {
      final p = present(reportJson(feels: 41, hot: true));
      expect(p.expression, MascotExpression.tired);
      expect(p.message, 'Que calorão! Um copo de água cai bem.');
    });

    test('treino registrado hoje veste o uniforme', () {
      expect(
        present(reportJson(), exercised: true).outfit,
        MascotOutfit.exercise,
      );
      expect(present(null, exercised: true).outfit, MascotOutfit.exercise);
    });

    test('aviso meteorológico ativo: nível decide o destaque', () {
      Map<String, dynamic> warning(String severity, int emphasis) => reportJson(
        alerts: [
          alertJson(
            id: 'inmet:1',
            source: 'INMET',
            kind: 'meteorological_warning',
            severity: severity,
            emphasis: emphasis,
          ),
        ],
      );
      final low = present(warning('Perigo Potencial', 1));
      expect(low.alertFirst, isFalse);
      expect(low.expression, MascotExpression.happy);
      final medium = present(warning('Perigo', 2));
      expect(medium.alertFirst, isTrue);
      expect(medium.message, alertLine);
      expect(medium.expression, MascotExpression.surprised);
      expect(
        present(warning('Grande Perigo', 3)).expression,
        MascotExpression.worried,
      );
    });

    test('alerta da Defesa Civil vem antes até da hora de dormir', () {
      final p = present(
        reportJson(
          alerts: [alertJson(ends: iso('08:00', day: '2026-12-17'))],
          observed: iso('23:00'),
        ),
        now: at('23:00'),
        pet: petState(mood: PetMood.sleepy, message: 'Zzz...'),
      );
      expect(p.alertFirst, isTrue);
      expect(p.message, alertLine);
      expect(p.expression, MascotExpression.worried);
      expect(p.outfit, MascotOutfit.pajamas);
    });

    test('aviso para daqui a dias aparece, mas não preocupa o pet hoje', () {
      final p = present(
        reportJson(
          alerts: [
            alertJson(
              starts: iso('00:01', day: '2026-12-19'),
              ends: iso('23:00', day: '2026-12-19'),
            ),
          ],
        ),
      );
      expect(p.alertFirst, isFalse);
      expect(p.expression, MascotExpression.happy);
    });

    test('aviso vencido não conta', () {
      final p = present(
        reportJson(alerts: [alertJson(ends: iso('11:00'))]),
      );
      expect(p.alertFirst, isFalse);
    });

    test('dado antigo não vale como o tempo de agora', () {
      final p = present(
        reportJson(rain: 'heavy', observed: iso('08:00')),
      );
      expect(p.scene, PetScene.sunnyDay);
      expect(p.expression, isNull);
      expect(p.message, petState().message);
    });

    test('sem clima: sol de dia, estrelas à noite', () {
      expect(
        present(null, now: DateTime(2026, 12, 16, 12)).scene,
        PetScene.sunnyDay,
      );
      final night = present(null, now: DateTime(2026, 12, 16, 23));
      expect(night.scene, PetScene.night);
      expect(night.outfit, MascotOutfit.pajamas);
    });

    test('a fala da rotina continua quando há o que comemorar', () {
      final p = present(
        reportJson(rain: 'moderate'),
        pet: petState(mood: PetMood.proud, message: 'Meta cumprida!'),
      );
      expect(p.message, 'Meta cumprida!');
    });

    test('nenhum tempo deixa o mascote triste, bravo ou assustado', () {
      const negative = {
        MascotExpression.sad,
        MascotExpression.crying,
        MascotExpression.angry,
        MascotExpression.furious,
        MascotExpression.scared,
        MascotExpression.annoyed,
      };
      for (final json in [
        reportJson(),
        reportJson(sky: 'cloudy'),
        reportJson(rain: 'heavy', thunder: true, storm: true),
        reportJson(hot: true, feels: 42),
        reportJson(alerts: [alertJson()]),
      ]) {
        for (final hour in ['08:00', '14:00', '23:00']) {
          expect(
            negative.contains(present(json, now: at(hour)).expression),
            isFalse,
          );
        }
      }
    });

    test('de cama, o clima não mexe no rosto', () {
      final p = present(
        reportJson(alerts: [alertJson()]),
        pet: petState(
          mood: PetMood.sick,
          vitality: PetVitality.bedridden,
          inBed: true,
        ),
      );
      expect(p.expression, isNull);
    });
  });

  group('dados', () {
    test('fonte fora do ar não apaga o aviso que ainda vale', () {
      final before = WeatherReport.fromJson(
        reportJson(alerts: [alertJson()]),
      );
      final merged = WeatherReport.fromJson(
        WeatherReport.keepingAlerts(reportJson(down: {'idap'}), before, noon),
      );
      expect(merged.alerts.map((a) => a.id), ['idap:ficticio-1']);
      // Com a fonte no ar e sem o aviso, ele foi encerrado.
      final cleared = WeatherReport.fromJson(
        WeatherReport.keepingAlerts(reportJson(), before, noon),
      );
      expect(cleared.alerts, isEmpty);
    });

    test('campo que não veio fica sem valor', () {
      final report = WeatherReport.fromJson(reportJson());
      expect(report.current!.uvIndex, isNull);
      expect(report.current!.windGusts, isNull);
      expect(WeatherReport.fromJson(reportJson(noCurrent: true)).current, isNull);
    });

    test('a posição é arredondada para cerca de 1 km', () {
      expect(LocationService.coarse(-1.455789), -1.46);
      expect(LocationService.coarse(-48.490123), -48.49);
    });
  });

  group('na tela do pet', () {
    testWidgets('sem cidade, oferece ativar e não consulta nada', (
      tester,
    ) async {
      final weather = FakeWeather(answer: reportJson());
      await open(tester, weather);
      expect(find.text('Clima na sua cidade'), findsOneWidget);
      expect(weather.queries, isEmpty);
      expect(find.byKey(const ValueKey('alert-banner')), findsNothing);
    });

    testWidgets('sem localização, a pessoa escolhe a cidade', (tester) async {
      final weather = FakeWeather(answer: reportJson());
      await open(tester, weather);
      await tapRow(tester, 'weather-setup');
      await tester.tap(find.byKey(const ValueKey('weather-use-location')));
      await tester.pumpAndSettle();
      expect(
        find.text('Sem a permissão, escolha a cidade na lista.'),
        findsOneWidget,
      );
      expect(weather.queries, isEmpty);

      await tester.enterText(
        find.byKey(const ValueKey('weather-city-field')),
        'bel',
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('weather-city-1501402')));
      await tester.pumpAndSettle();
      expect(weather.queries.single, {'ibge': '1501402', 'source': 'manual'});
      expect(find.text('27° · Céu limpo'), findsOneWidget);
      expect(find.textContaining('Belém/PA'), findsOneWidget);
    });

    testWidgets('sem avisos: mostra o tempo e diz que não há', (tester) async {
      await open(tester, FakeWeather(), stored: saved(reportJson()));
      expect(sceneShown(tester), PetScene.sunnyDay.asset);
      await tapRow(tester, 'weather-row');
      expect(find.byKey(const ValueKey('weather-no-alerts')), findsOneWidget);
      expect(find.text('Agora'), findsOneWidget);
      expect(find.text('sem dado'), findsWidgets);
      expect(find.textContaining('INMET: tarde: muitas nuvens'), findsOneWidget);
      expect(find.text(emergencyNote), findsOneWidget);
    });

    testWidgets('alerta da Defesa Civil: destaque, detalhes e pet calmo', (
      tester,
    ) async {
      await open(
        tester,
        FakeWeather(),
        stored: saved(
          reportJson(
            sky: 'cloudy',
            rain: 'heavy',
            alerts: [alertJson()],
          ),
        ),
      );
      expect(find.byKey(const ValueKey('alert-banner')), findsOneWidget);
      expect(find.text('Severa · ALAGAMENTOS'), findsOneWidget);
      expect(speech(alertLine), findsOneWidget);
      expect(sceneShown(tester), PetScene.rainy.asset);

      // Brincar não esconde o aviso.
      await tester.tap(find.byKey(const ValueKey('pet-stage')));
      await tester.pumpAndSettle();
      expect(speech(alertLine), findsOneWidget);

      await tapRow(tester, 'alert-banner');
      expect(
        find.textContaining('Alerta da Defesa Civil · Defesa Civil'),
        findsOneWidget,
      );
      expect(find.text('• Evite áreas alagadas.'), findsOneWidget);
      expect(find.textContaining('De 16/12 09:00 até 16/12 20:00'), findsOneWidget);
      expect(find.text('Ver na fonte'), findsOneWidget);
    });

    testWidgets('aviso que ainda vai começar diz a partir de quando', (
      tester,
    ) async {
      await open(
        tester,
        FakeWeather(),
        stored: saved(
          reportJson(
            alerts: [
              alertJson(
                starts: iso('00:01', day: '2026-12-19'),
                ends: iso('23:00', day: '2026-12-19'),
              ),
            ],
          ),
        ),
      );
      expect(
        find.textContaining('a partir de 19/12 00:01'),
        findsOneWidget,
      );
      expect(speech(alertLine), findsNothing);
    });

    testWidgets('aviso discreto só marca a linha do clima', (tester) async {
      await open(
        tester,
        FakeWeather(),
        stored: saved(
          reportJson(
            alerts: [alertJson(severity: 'Perigo Potencial', emphasis: 1)],
          ),
        ),
      );
      expect(find.byKey(const ValueKey('alert-banner')), findsNothing);
      expect(find.text('1 aviso'), findsOneWidget);
    });

    testWidgets('servidor fora do ar: mantém o que tinha e avisa', (
      tester,
    ) async {
      await open(
        tester,
        FakeWeather(),
        stored: saved(
          reportJson(
            observed: iso('09:00'),
            alerts: [alertJson()],
          ),
          fetched: iso('09:05'),
        ),
      );
      expect(find.text('Não consegui atualizar agora.'), findsOneWidget);
      expect(find.text('Última leitura: 27° Céu limpo'), findsOneWidget);
      expect(find.textContaining('pode estar desatualizada'), findsOneWidget);
      expect(find.byKey(const ValueKey('alert-banner')), findsOneWidget);
    });

    testWidgets('fonte de avisos fora: não afirma que não há aviso', (
      tester,
    ) async {
      await open(
        tester,
        FakeWeather(),
        stored: saved(reportJson(down: {'idap'})),
      );
      await tapRow(tester, 'weather-row');
      expect(
        find.byKey(const ValueKey('weather-alerts-unknown')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('weather-no-alerts')), findsNothing);
    });

    testWidgets('sem previsão, não inventa temperatura', (tester) async {
      await open(
        tester,
        FakeWeather(),
        stored: saved(reportJson(noCurrent: true, down: {'openmeteo'})),
      );
      expect(find.text('Clima indisponível agora'), findsOneWidget);
      expect(find.textContaining('27°'), findsNothing);
    });

    testWidgets('outra conta não vê a cidade guardada', (tester) async {
      final other = saved(reportJson());
      other['weather'] = (other['weather']! as String).replaceFirst(
        '"user":"u1"',
        '"user":"outra"',
      );
      await open(tester, FakeWeather(), stored: other);
      expect(find.byKey(const ValueKey('weather-setup')), findsOneWidget);
    });

    testWidgets('desligar apaga o que estava guardado', (tester) async {
      await open(tester, FakeWeather(), stored: saved(reportJson()));
      await tapRow(tester, 'weather-row');
      await tester.ensureVisible(find.byKey(const ValueKey('weather-off')));
      await tester.tap(find.byKey(const ValueKey('weather-off')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('weather-setup')), findsOneWidget);
      final store = await SharedPreferences.getInstance();
      expect(store.getString('weather'), isNull);
    });
  });
}
