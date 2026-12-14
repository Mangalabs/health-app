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

  /// A dose de um aviso de remédio.
  static const dose = '/dose';
  static const shop = '/shop';
  static const fasting = '/fasting';

  /// Telas acessíveis sem sessão.
  static const publicRoutes = {login, register, forgotPassword};
}
