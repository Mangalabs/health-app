import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../../core/api/api_client.dart';

typedef Point = ({double lat, double lon});

/// Localização aproximada do aparelho, lida uma vez quando o app precisa. Não
/// há acompanhamento contínuo.
class LocationService {
  const LocationService();

  /// Cerca de 1 km: suficiente para achar o município e a previsão.
  static double coarse(double value) => (value * 100).roundToDouble() / 100;

  /// Verdadeiro se já há permissão, sem perguntar nada.
  Future<bool> allowed() async {
    try {
      final permission = await Geolocator.checkPermission();
      return permission == LocationPermission.always ||
          permission == LocationPermission.whileInUse;
    } catch (_) {
      return false;
    }
  }

  /// Pede a permissão, se preciso, e lê a posição. Os erros já vêm com a
  /// frase para mostrar à pessoa.
  Future<Point> current() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const FriendlyException(
        'A localização do aparelho está desligada. Ligue-a ou escolha a '
        'cidade.',
      );
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.deniedForever) {
      throw const FriendlyException(
        'A permissão de localização está bloqueada. Libere nos ajustes do '
        'aparelho ou escolha a cidade.',
      );
    }
    if (permission == LocationPermission.denied) {
      throw const FriendlyException(
        'Sem a permissão, escolha a cidade na lista.',
      );
    }
    Position? position;
    try {
      position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.low,
          timeLimit: Duration(seconds: 15),
        ),
      );
    } catch (_) {
      position = await Geolocator.getLastKnownPosition();
    }
    if (position == null) {
      throw const FriendlyException(
        'Não consegui achar sua localização agora. Tente de novo ou escolha a '
        'cidade.',
      );
    }
    return (lat: coarse(position.latitude), lon: coarse(position.longitude));
  }
}

final locationServiceProvider = Provider<LocationService>(
  (ref) => const LocationService(),
);
