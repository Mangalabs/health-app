import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_input.dart';
import '../../widgets/app_toast.dart';
import 'auth_controller.dart';
import 'auth_scaffold.dart';
import 'auth_validators.dart';

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _loading = false;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  void _error(String message) => AppToast.show(
        context,
        title: 'Ops!',
        message: message,
        type: ToastType.error,
      );

  Future<void> _submit() async {
    if (_loading) return;
    final name = _name.text.trim();
    final email = _email.text.trim();

    if (name.isEmpty) return _error('Informe seu nome.');
    if (!isValidEmail(email)) return _error('Informe um e-mail válido.');
    final passwordError = validatePassword(_password.text);
    if (passwordError != null) return _error(passwordError);
    if (_password.text != _confirm.text) return _error('As senhas não conferem.');

    setState(() => _loading = true);
    try {
      // O redirect do router leva ao onboarding após o cadastro.
      await ref
          .read(authControllerProvider.notifier)
          .register(name, email, _password.text);
    } catch (error) {
      if (!mounted) return;
      AppToast.show(
        context,
        title: 'Não foi possível cadastrar',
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
      showBack: true,
      subtitle: 'Crie sua conta e adote seu pet.',
      children: [
        AppInput(
          controller: _name,
          label: 'Nome',
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.name],
          enabled: !_loading,
        ),
        const SizedBox(height: 16),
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
          hint: 'Mínimo de $minPasswordLength caracteres',
          obscureText: true,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.newPassword],
          enabled: !_loading,
        ),
        const SizedBox(height: 16),
        AppInput(
          controller: _confirm,
          label: 'Confirmar senha',
          obscureText: true,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _submit(),
          enabled: !_loading,
        ),
        const SizedBox(height: 24),
        AppButton(label: 'Criar conta', loading: _loading, onPressed: _submit),
      ],
    );
  }
}
