import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api_client.dart';
import '../../core/router/app_routes.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_input.dart';
import '../../widgets/app_toast.dart';
import 'auth_controller.dart';
import 'auth_scaffold.dart';
import 'auth_validators.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _loading = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_loading) return;
    final email = _email.text.trim();
    final password = _password.text;
    if (!isValidEmail(email) || password.isEmpty) {
      AppToast.show(
        context,
        title: 'Ops!',
        message: 'Informe um e-mail válido e a senha.',
        type: ToastType.error,
      );
      return;
    }

    setState(() => _loading = true);
    try {
      await ref.read(authControllerProvider.notifier).login(email, password);
    } catch (error) {
      if (!mounted) return;
      AppToast.show(
        context,
        title: 'Não foi possível entrar',
        message: apiErrorMessage(error),
        type: ToastType.error,
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      subtitle: 'Entre para cuidar de você e do seu pet.',
      children: [
        AppInput(
          controller: _email,
          label: 'E-mail',
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.email],
          enabled: !_loading,
        ),
        const SizedBox(height: 16),
        AppInput(
          controller: _password,
          label: 'Senha',
          obscureText: true,
          textInputAction: TextInputAction.done,
          autofillHints: const [AutofillHints.password],
          onSubmitted: (_) => _submit(),
          enabled: !_loading,
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed:
                _loading ? null : () => context.push(AppRoutes.forgotPassword),
            child: const Text('Esqueci minha senha'),
          ),
        ),
        const SizedBox(height: 8),
        AppButton(label: 'Entrar', loading: _loading, onPressed: _submit),
        const SizedBox(height: 16),
        TextButton(
          onPressed: _loading ? null : () => context.push(AppRoutes.register),
          child: const Text('Não tem conta? Cadastre-se'),
        ),
      ],
    );
  }
}
