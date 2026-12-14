import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/auth_controller.dart';
import '../../features/auth/forgot_password_screen.dart';
import '../../features/auth/login_screen.dart';
import '../../features/auth/register_screen.dart';
import '../../features/fasting/fasting_screen.dart';
import '../../features/home/home_screen.dart';
import '../../features/medications/dose_screen.dart';
import '../../features/medications/medications_screen.dart';
import '../../features/onboarding/onboarding_screen.dart';
import '../../features/pet/pet_screen.dart';
import '../../features/shop/shop_screen.dart';
import '../../features/profile/profile_screen.dart';
import '../../features/setup/setup_screen.dart';
import '../../features/statistics/statistics_screen.dart';
import '../../features/shell/app_shell.dart';
import 'app_routes.dart';

export 'app_routes.dart';

/// Decide para onde o usuário deve ir, dado o estado de autenticação.
/// Mesma regra do `_layout.tsx` do app React Native.
String? resolveRedirect(AuthState auth, String location) {
  final onAuthRoute = AppRoutes.publicRoutes.contains(location);
  final onSplash = location == AppRoutes.splash;
  final onOnboarding = location == AppRoutes.onboarding;

  switch (auth.status) {
    case AuthStatus.unknown:
      return onSplash ? null : AppRoutes.splash;
    case AuthStatus.unauthenticated:
      return onAuthRoute ? null : AppRoutes.login;
    case AuthStatus.authenticated:
      final done = auth.user!.hasCompletedOnboarding;
      if (!done) return onOnboarding ? null : AppRoutes.onboarding;
      // Logo depois de escolher o pet vem "O que acompanhar?" e "Sobre você".
      if (onOnboarding) {
        return auth.user!.profile.setupCompleted
            ? AppRoutes.home
            : '${AppRoutes.setup}?first=1';
      }
      if (onAuthRoute || onSplash) return AppRoutes.home;
      return null;
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  // Na web, telas abertas com push (cadastro, recuperação) passam a aparecer na URL.
  GoRouter.optionURLReflectsImperativeAPIs = true;

  final refresh = ValueNotifier<int>(0);
  // Só o que muda o redirecionamento atualiza a rota. Atualizar a cada mudança
  // do perfil desfazia o "voltar" de quem salva e fecha a própria tela.
  ref.listen(authControllerProvider, (previous, next) {
    if (previous?.status != next.status ||
        previous?.user?.hasCompletedOnboarding !=
            next.user?.hasCompletedOnboarding) {
      refresh.value++;
    }
  });
  ref.onDispose(refresh.dispose);

  return GoRouter(
    initialLocation: AppRoutes.splash,
    refreshListenable: refresh,
    redirect: (context, state) =>
        resolveRedirect(ref.read(authControllerProvider), state.matchedLocation),
    routes: [
      GoRoute(
        path: AppRoutes.splash,
        builder: (_, _) => const Scaffold(
          body: Center(child: CircularProgressIndicator()),
        ),
      ),
      GoRoute(path: AppRoutes.login, builder: (_, _) => const LoginScreen()),
      GoRoute(
        path: AppRoutes.register,
        builder: (_, _) => const RegisterScreen(),
      ),
      GoRoute(
        path: AppRoutes.forgotPassword,
        builder: (_, _) => const ForgotPasswordScreen(),
      ),
      GoRoute(
        path: AppRoutes.onboarding,
        builder: (_, _) => const OnboardingScreen(),
      ),
      GoRoute(
        path: AppRoutes.setup,
        builder: (_, state) => SetupScreen(
          firstTime: state.uri.queryParameters['first'] == '1',
        ),
      ),
      GoRoute(
        path: AppRoutes.medications,
        builder: (_, _) => const MedicationsScreen(),
      ),
      GoRoute(
        path: AppRoutes.dose,
        builder: (_, state) => DoseScreen(
          medicationId: state.uri.queryParameters['med'] ?? '',
          slot: state.uri.queryParameters['slot'] ?? '',
          title: state.uri.queryParameters['title'] ?? '',
        ),
      ),
      GoRoute(
        path: AppRoutes.fasting,
        builder: (_, state) =>
            FastingScreen(action: state.uri.queryParameters['do']),
      ),
      GoRoute(
        path: AppRoutes.shop,
        builder: (_, _) => const ShopScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => AppShell(shell: shell),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(
              path: AppRoutes.home,
              builder: (_, _) => const HomeScreen(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: AppRoutes.statistics,
              builder: (_, _) => const StatisticsScreen(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: AppRoutes.pet,
              builder: (_, _) => const PetScreen(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: AppRoutes.profile,
              builder: (_, _) => const ProfileScreen(),
            ),
          ]),
        ],
      ),
    ],
  );
});
