import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_timezone/flutter_timezone.dart';

final _ianaName = RegExp(r'^(UTC|[A-Za-z_]+(/[A-Za-z0-9_+\-]+)+)$');

/// Nome do fuso como o aparelho informa (o emulador, por exemplo, diz `GMT`).
Future<String?> rawDeviceTimezone() async {
  try {
    return (await FlutterTimezone.getLocalTimezone()).identifier;
  } catch (_) {
    return null;
  }
}

/// Nome IANA do fuso do aparelho (ex.: `America/Sao_Paulo`), ou null se o
/// sistema não informar algo que o servidor aceite.
Future<String?> deviceTimezone() async {
  final id = await rawDeviceTimezone();
  if (id == null) return null;
  return _ianaName.hasMatch(id) && !id.endsWith('/Unknown') ? id : null;
}

/// Provider só para os testes poderem trocar a leitura do aparelho.
final deviceTimezoneProvider =
    Provider<Future<String?> Function()>((ref) => deviceTimezone);
