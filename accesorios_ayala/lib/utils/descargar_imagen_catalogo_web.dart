import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// Indica si la aplicación Web actual se ejecuta bajo HTTPS.
bool get esEntornoHttpsWeb =>
    web.window.location.protocol.toLowerCase() == 'https:';

/// Inicia la descarga de [bytes] en el navegador utilizando `Blob` y
/// `HTMLAnchorElement` con atributo `download`.
///
/// El elemento temporal se elimina inmediatamente del DOM tras `click()` y la
/// URL temporal `blob:` se revoca de forma diferida tras [retardoRevocacion]
/// para evitar interrumpir descargas en navegadores móviles o Safari.
Future<void> dispararDescargaBytesNavegador(
  Uint8List bytes,
  String nombreArchivo,
  String mimeType, {
  Duration retardoRevocacion = const Duration(seconds: 5),
}) async {
  final blob = web.Blob(
    <web.BlobPart>[bytes.toJS].toJS,
    web.BlobPropertyBag(type: mimeType),
  );
  final blobUrl = web.URL.createObjectURL(blob);

  final anchor = web.HTMLAnchorElement()
    ..href = blobUrl
    ..download = nombreArchivo
    ..style.display = 'none';

  final body = web.document.body;
  var revocacionProgramada = false;

  try {
    if (body != null) {
      body.append(anchor);
    }
    anchor.click();
    revocacionProgramada = true;
    Timer(retardoRevocacion, () {
      web.URL.revokeObjectURL(blobUrl);
    });
  } finally {
    anchor.remove();
    if (!revocacionProgramada) {
      web.URL.revokeObjectURL(blobUrl);
    }
  }
}
