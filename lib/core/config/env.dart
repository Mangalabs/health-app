import 'package:flutter/foundation.dart';

abstract final class Env {
  /// Sobrescreva com `--dart-define=API_URL=https://...`.
  static const _override = String.fromEnvironment('API_URL');

  static String get apiUrl {
    if (_override.isNotEmpty) return _override;
    // 10.0.2.2 é o localhost do emulador Android.
    if (kIsWeb) return 'http://localhost:3000/api/v1';
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => 'http://10.0.2.2:3000/api/v1',
      _ => 'http://localhost:3000/api/v1',
    };
  }
}
