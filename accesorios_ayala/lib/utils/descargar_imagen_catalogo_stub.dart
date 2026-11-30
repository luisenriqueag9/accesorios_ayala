import 'dart:typed_data';

/// Indica si la aplicación corre en una página Web servida sobre HTTPS.
bool get esEntornoHttpsWeb => false;

/// Respaldo para plataformas sin `dart.library.js_interop`.
Future<void> dispararDescargaBytesNavegador(
  Uint8List bytes,
  String nombreArchivo,
  String mimeType, {
  Duration retardoRevocacion = const Duration(seconds: 5),
}) {
  throw UnsupportedError(
    'La descarga directa desde el navegador solo está disponible en Flutter Web.',
  );
}
