import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/app_user.dart';
import 'auth_repository.dart';

enum AuthStatus { unknown, unauthenticated, authenticated }

class AuthState {
  const AuthState(this.status, [this.user, this.expired = false]);

  const AuthState.unknown() : this(AuthStatus.unknown);
  const AuthState.unauthenticated() : this(AuthStatus.unauthenticated);
  const AuthState.sessionExpired()
      : this(AuthStatus.unauthenticated, null, true);
  const AuthState.authenticated(AppUser user)
      : this(AuthStatus.authenticated, user);

  final AuthStatus status;
  final AppUser? user;

  /// A sessão venceu sozinha, sem a pessoa pedir para sair.
  final bool expired;
}

class AuthController extends Notifier<AuthState> {
  @override
  AuthState build() {
    Future.microtask(_restore);
    return const AuthState.unknown();
  }

  AuthRepository get _repo => ref.read(authRepositoryProvider);

  Future<void> _restore() async {
    final user = await _repo.restoreSession();
    state = user == null
        ? const AuthState.unauthenticated()
        : AuthState.authenticated(user);
  }

  /// Lança em caso de falha; a tela decide como mostrar o erro.
  Future<void> login(String email, String password) async {
    state = AuthState.authenticated(await _repo.login(email, password));
  }

  Future<void> register(String name, String email, String password) async {
    state =
        AuthState.authenticated(await _repo.register(name, email, password));
  }

  /// Troca o perfil da sessão (e do armazenamento) por uma versão mais nova.
  Future<void> updateProfile(Profile profile) async {
    final current = state.user;
    if (current == null) return;
    final updated = current.copyWith(profile: profile);
    state = AuthState.authenticated(updated);
    await _repo.saveUser(updated);
  }

  Future<void> signOut() async {
    await _repo.logout();
    state = const AuthState.unauthenticated();
  }

  /// O servidor não aceita mais a sessão. O aparelho continua sendo o da
  /// pessoa, então os lembretes (principalmente de remédio) seguem agendados.
  Future<void> sessionExpired() async {
    await _repo.logout();
    state = const AuthState.sessionExpired();
  }
}

final authControllerProvider =
    NotifierProvider<AuthController, AuthState>(AuthController.new);
