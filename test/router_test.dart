import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:healthy_app/core/models/app_user.dart';
import 'package:healthy_app/core/models/body_goal.dart';
import 'package:healthy_app/core/router/app_router.dart';
import 'package:healthy_app/features/auth/auth_controller.dart';
import 'package:healthy_app/features/profile/profile_repository.dart';
import 'package:healthy_app/features/setup/setup_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _profile = Profile(
  id: 'p1',
  name: 'Ana',
  petName: 'Mel',
  trackedModules: {TrackedModule.hydration},
  setupCompleted: true,
);

/// Publica o perfil novo na sessão, como o de verdade.
class _Auth extends AuthController {
  @override
  AuthState build() => const AuthState.authenticated(
    AppUser(id: 'u1', email: 'a@b.com', profile: _profile),
  );

  @override
  Future<void> updateProfile(Profile profile) async => state =
      AuthState.authenticated(state.user!.copyWith(profile: profile));
}

class _Profiles extends ProfileRepository {
  _Profiles() : super(Dio());
  @override
  Future<Profile> savePreferences({
    required Set<TrackedModule> modules,
    int? heightCm,
    BodyGoal? goal,
    double? targetWeightKg,
    bool? bodyMirror,
    int? dailyHydrationGoal,
  }) async => Profile(
    id: 'p1',
    name: 'Ana',
    petName: 'Mel',
    trackedModules: modules,
    setupCompleted: true,
  );
}

void main() {
  testWidgets('salvar os módulos pelo Perfil fecha a tela e volta', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(600, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(_Auth.new),
        profileRepositoryProvider.overrideWithValue(_Profiles()),
      ],
    );
    addTearDown(container.dispose);
    final GoRouter router = container.read(routerProvider);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    router.go('/profile');
    await tester.pump(const Duration(seconds: 1));
    router.push('/setup');
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Continuar'));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Pular por enquanto'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.byType(SetupScreen), findsNothing);
    expect(router.canPop(), isFalse);
    await tester.pump(const Duration(seconds: 10));
  });
}
