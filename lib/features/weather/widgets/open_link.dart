import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../widgets/app_toast.dart';

/// Abre a página da fonte no navegador. Os endereços vêm de fora, então só
/// http e https; se não abrir, o link fica copiado.
Future<void> openSourceLink(BuildContext context, String url) async {
  final uri = Uri.tryParse(url);
  if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) return;
  var opened = false;
  try {
    opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {}
  if (opened) return;
  await Clipboard.setData(ClipboardData(text: url));
  if (context.mounted) {
    AppToast.show(context, title: 'Link copiado', message: url);
  }
}
