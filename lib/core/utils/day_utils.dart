import 'package:intl/intl.dart';

final _keyFormat = DateFormat('yyyy-MM-dd');

/// Chave do dia (`yyyy-MM-dd`) no fuso do dispositivo.
/// O backend usa essa chave como "dia local" nas rotas `/daily`.
String dayKey(DateTime date) => _keyFormat.format(date.toLocal());

DateTime startOfDay(DateTime date) {
  final local = date.toLocal();
  return DateTime(local.year, local.month, local.day);
}

bool isSameLocalDay(DateTime a, DateTime b) => dayKey(a) == dayKey(b);

String greetingFor(DateTime now) {
  if (now.hour < 12) return 'Bom dia';
  if (now.hour < 18) return 'Boa tarde';
  return 'Boa noite';
}
