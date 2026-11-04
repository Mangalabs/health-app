import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api_client.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_input.dart';
import '../../widgets/app_toast.dart';
import 'auth_repository.dart';
import 'auth_scaffold.dart';
import 'auth_validators.dart';

/// Duas etapas: pede o e-mail e, em seguida, o código recebido + nova senha.
class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _email = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  bool _loading = false;
  bool _codeSent = false;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  void _error(String message) => AppToast.show(
        context,
        title: 'Ops!',
        message: message,
        type: ToastType.error,
      );

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _loading = true);
    try {
      await action();
    } catch (error) {
      if (mounted) _error(apiErrorMessage(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _sendCode() async {
    if (_loading) return;
    final email = _email.text.trim();
    if (!isValidEmail(email)) return _error('Informe um e-mail válido.');

    await _run(() async {
      await ref.read(authRepositoryProvider).forgotPassword(email);
      if (!mounted) return;
      setState(() => _codeSent = true);
      AppToast.show(
        context,
        title: 'Código enviado',
        message: 'Se o e-mail estiver cadastrado, você receberá um código.',
        type: ToastType.success,
      );
    });
  }

  Future<void> _reset() async {
    if (_loading) return;
    final code = _code.text.trim();
    if (code.isEmpty) return _error('Informe o código recebido.');
    final passwordError = validatePassword(_password.text);
    if (passwordError != null) return _error(passwordError);

    await _run(() async {
      await ref
          .read(authRepositoryProvider)
          .resetPassword(_email.text.trim(), code, _password.text);
      if (!mounted) return;
      AppToast.show(
        context,
        title: 'Senha redefinida',
        message: 'Entre com a nova senha.',
        type: ToastType.success,
      );
      context.pop();
    });
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      showBack: true,
      subtitle: _codeSent
          ? 'Digite o código que enviamos e escolha a nova senha.'
          : 'Informe seu e-mail para receber um código de redefinição.',
      children: [
        AppInput(
          controller: _email,
          label: 'E-mail',
          keyboardType: TextInputType.emailAddress,
          textInputAction:
              _codeSent ? TextInputAction.next : TextInputAction.done,
          onSubmitted: (_) => _codeSent ? null : _sendCode(),
          enabled: !_loading && !_codeSent,
        ),
        if (_codeSent) ...[
          const SizedBox(height: 16),
          AppInput(
            controller: _code,
            label: 'Código',
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.next,
            enabled: !_loading,
          ),
          const SizedBox(height: 16),
          AppInput(
            controller: _password,
            label: 'Nova senha',
            obscureText: true,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _reset(),
            enabled: !_loading,
          ),
        ],
        const SizedBox(height: 24),
        AppButton(
          label: _codeSent ? 'Redefinir senha' : 'Enviar código',
          loading: _loading,
          onPressed: _codeSent ? _reset : _sendCode,
        ),
        if (_codeSent)
          TextButton(
            onPressed: _loading ? null : () => setState(() => _codeSent = false),
            child: const Text('Usar outro e-mail'),
          ),
      ],
    );
  }
}
