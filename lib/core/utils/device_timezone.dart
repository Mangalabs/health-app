import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_timezone/flutter_timezone.dart';

final _ianaName = RegExp(r'^(UTC|[A-Za-z_]+(/[A-Za-z0-9_+\-]+)+)$');

/// Nome IANA do fuso do aparelho (ex.: `America/Sao_Paulo`), ou null se o
/// sistema não informar algo que o servidor aceite.
Future<String?> deviceTimezone() async {
  try {
    final id = (await FlutterTimezone.getLocalTimezone()).identifier;
    return _ianaName.hasMatch(id) && !id.endsWith('/Unknown') ? id : null;
  } catch (_) {
    return null;
  }
}

/// Provider só para os testes poderem trocar a leitura do aparelho.
final deviceTimezoneProvider =
    Provider<Future<String?> Function()>((ref) => deviceTimezone);
