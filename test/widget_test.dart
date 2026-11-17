import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:healthy_app/core/api/api_client.dart';
import 'package:healthy_app/core/models/app_user.dart';
import 'package:healthy_app/core/router/app_router.dart';
import 'package:healthy_app/core/theme/app_theme.dart';
import 'package:healthy_app/features/auth/auth_controller.dart';
import 'package:healthy_app/features/auth/auth_validators.dart';
import 'package:healthy_app/widgets/app_button.dart';

AppUser _user({String petName = 'Mel', bool setup = true}) => AppUser(
      id: 'u1',
      email: 'a@b.com',
      profile: Profile(
        id: 'p1',
        name: 'Ana',
        petName: petName,
        setupCompleted: setup,
      ),
    );

void main() {
  group('resolveRedirect', () {
    test('mantém a splash enquanto restaura a sessão', () {
      const auth = AuthState.unknown();
      expect(resolveRedirect(auth, AppRoutes.home), AppRoutes.splash);
      expect(resolveRedirect(auth, AppRoutes.splash), isNull);
    });

    test('manda para o login quando não autenticado', () {
      const auth = AuthState.unauthenticated();
      expect(resolveRedirect(auth, AppRoutes.home), AppRoutes.login);
      expect(resolveRedirect(auth, AppRoutes.login), isNull);
    });

    test('deixa cadastro e recuperação de senha abertos sem sessão', () {
      const auth = AuthState.unauthenticated();
      expect(resolveRedirect(auth, AppRoutes.register), isNull);
      expect(resolveRedirect(auth, AppRoutes.forgotPassword), isNull);
    });

    test('tira o usuário logado do cadastro', () {
      final auth = AuthState.authenticated(_user());
      expect(resolveRedirect(auth, AppRoutes.register), AppRoutes.home);
    });

    test('manda para o onboarding enquanto o pet é o padrão "Nix"', () {
      final auth = AuthState.authenticated(_user(petName: 'Nix'));
      expect(resolveRedirect(auth, AppRoutes.home), AppRoutes.onboarding);
      expect(resolveRedirect(auth, AppRoutes.onboarding), isNull);
    });

    test('tira o usuário completo das telas de entrada', () {
      final auth = AuthState.authenticated(_user());
      expect(resolveRedirect(auth, AppRoutes.login), AppRoutes.home);
      expect(resolveRedirect(auth, AppRoutes.onboarding), AppRoutes.home);
      expect(resolveRedirect(auth, AppRoutes.pet), isNull);
    });
  });

  group('apiErrorMessage', () {
    DioException failure(Object? body, {DioExceptionType? type}) {
      final options = RequestOptions(path: '/auth/login');
      return DioException(
        requestOptions: options,
        type: type ?? DioExceptionType.badResponse,
        response: body == null
            ? null
            : Response(requestOptions: options, statusCode: 401, data: body),
      );
    }

    test('lê a mensagem do campo `error` do backend', () {
      expect(
        apiErrorMessage(failure({'statusCode': 401, 'error': 'Credenciais inválidas.'})),
        'Credenciais inválidas.',
      );
    });

    test('usa a primeira mensagem de uma lista de validação', () {
      expect(
        apiErrorMessage(failure({'error': ['E-mail inválido.', 'Outra']})),
        'E-mail inválido.',
      );
    });

    test('aceita o formato padrão `message` do Nest', () {
      expect(apiErrorMessage(failure({'message': 'Falhou'})), 'Falhou');
    });

    test('avisa quando o servidor não responde', () {
      expect(
        apiErrorMessage(failure(null, type: DioExceptionType.connectionError)),
        'Sem conexão com o servidor.',
      );
    });
  });

  group('validadores de auth', () {
    test('valida e-mail', () {
      expect(isValidEmail('ana@exemplo.com'), isTrue);
      expect(isValidEmail(' ana@exemplo.com '), isTrue);
      expect(isValidEmail('ana@exemplo'), isFalse);
      expect(isValidEmail('ana exemplo@a.com'), isFalse);
      expect(isValidEmail(''), isFalse);
    });

    test('exige senha de 8 caracteres, como o backend', () {
      expect(validatePassword('1234567'), isNotNull);
      expect(validatePassword('12345678'), isNull);
    });
  });

  group('AppUser', () {
    test('lê a resposta de login do backend', () {
      final user = AppUser.fromJson({
        'id': 'u1',
        'email': 'a@b.com',
        'profile': {
          'id': 'p1',
          'name': 'Ana',
          'streakDays': 3,
          'currentXp': 120,
          'dailyHydrationGoal': 2500,
          'timezone': 'America/Sao_Paulo',
          'petName': 'Mel',
          'petSpecies': 'OTTER',
          'petDna': {'primaryColor': '#FFAA00'},
        },
      });
      expect(user.profile.petSpecies, 'OTTER');
      expect(user.profile.petDna?['primaryColor'], '#FFAA00');
      expect(user.hasCompletedOnboarding, isTrue);
    });

    test('usa padrões quando faltam campos novos', () {
      final profile = Profile.fromJson({'id': 'p1', 'name': 'Ana'});
      expect(profile.dailyHydrationGoal, 2000);
      expect(profile.petSpecies, 'CAT');
      expect(profile.petDna, isNull);
    });
  });

  testWidgets('AppButton mostra o rótulo e dispara o toque', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(useGoogleFonts: false),
        home: Scaffold(
          body: AppButton(label: 'Entrar', onPressed: () => taps++),
        ),
      ),
    );

    await tester.tap(find.text('Entrar'));
    expect(taps, 1);
  });

  testWidgets('AppButton em carregamento não dispara o toque', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(useGoogleFonts: false),
        home: Scaffold(
          body: AppButton(label: 'Entrar', loading: true, onPressed: () => taps++),
        ),
      ),
    );

    await tester.tap(find.byType(FilledButton));
    expect(taps, 0);
  });
}
