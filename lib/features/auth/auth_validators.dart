final _emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

const minPasswordLength = 8;

bool isValidEmail(String value) => _emailRegex.hasMatch(value.trim());

/// Retorna a mensagem de erro, ou null se o valor é válido.
String? validatePassword(String value) => value.length < minPasswordLength
    ? 'A senha deve ter no mínimo $minPasswordLength caracteres.'
    : null;
