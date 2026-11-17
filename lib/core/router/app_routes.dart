abstract final class AppRoutes {
  static const splash = '/splash';
  static const login = '/login';
  static const register = '/register';
  static const forgotPassword = '/forgot-password';
  static const onboarding = '/onboarding';
  static const setup = '/setup';
  static const home = '/';
  static const statistics = '/statistics';
  static const pet = '/pet';
  static const profile = '/profile';
  static const medications = '/medications';
  static const shop = '/shop';

  /// Telas acessíveis sem sessão.
  static const publicRoutes = {login, register, forgotPassword};
}
