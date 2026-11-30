import 'dart:async';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../models/producto.dart';
import 'descargar_imagen_catalogo_stub.dart'
    if (dart.library.js_interop) 'descargar_imagen_catalogo_web.dart'
    as plataforma;

/// Límite defensivo máximo por fotografía descargada (20 MiB).
const int limiteBytesDescargaImagenCatalogo = 20 * 1024 * 1024;

/// Tiempo máximo razonable permitido para completar la descarga HTTP.
const Duration tiempoMaximoDescargaImagenCatalogo = Duration(seconds: 25);

/// Longitud máxima del segmento sanitizado del nombre del producto.
const int longitudMaximaNombreProductoArchivo = 50;

/// Códigos estructurados de error para la descarga individual de fotografías.
enum CodigoErrorDescargaImagen {
  urlNoPerteneceAlProducto,
  urlInvalida,
  protocoloInseguroEnHttps,
  errorHttp,
  errorRedOCors,
  tiempoExcedido,
  respuestaVacia,
  tamanoExcedido,
  formatoNoAdmitido,
  plataformaNoSoportada,
}

/// Excepción controlada para errores de descarga de fotografías del catálogo.
///
/// Nunca expone URLs completas ni tokens en [mensajeUsuario] ni en [toString].
class ExcepcionDescargaImagen implements Exception {
  final CodigoErrorDescargaImagen codigo;
  final String mensajeUsuario;

  const ExcepcionDescargaImagen(this.codigo, this.mensajeUsuario);

  @override
  String toString() =>
      'ExcepcionDescargaImagen(${codigo.name}): $mensajeUsuario';
}

/// Formato de imagen admitido identificado a partir de la cabecera binaria.
class FormatoImagenDetectado {
  final String mimeType;
  final String extension;

  const FormatoImagenDetectado({
    required this.mimeType,
    required this.extension,
  });
}

/// Resultado retornado al iniciar correctamente la descarga de una fotografía.
class ResultadoDescargaImagen {
  final String nombreArchivo;
  final String mimeType;
  final int tamanoBytes;

  const ResultadoDescargaImagen({
    required this.nombreArchivo,
    required this.mimeType,
    required this.tamanoBytes,
  });
}

/// Callback para disparar la descarga de bytes ya validados.
typedef DisparadorDescargaBytes = Future<void> Function(
  Uint8List bytes,
  String nombreArchivo,
  String mimeType,
);

const Map<String, String> _mapaReemplazoAcentos = {
  'á': 'a',
  'à': 'a',
  'ä': 'a',
  'â': 'a',
  'ã': 'a',
  'é': 'e',
  'è': 'e',
  'ë': 'e',
  'ê': 'e',
  'í': 'i',
  'ì': 'i',
  'ï': 'i',
  'î': 'i',
  'ó': 'o',
  'ò': 'o',
  'ö': 'o',
  'ô': 'o',
  'õ': 'o',
  'ú': 'u',
  'ù': 'u',
  'ü': 'u',
  'û': 'u',
  'ñ': 'n',
  'ç': 'c',
};

/// Sanitiza el nombre del producto para uso seguro como parte del nombre de
/// archivo: minúsculas, sin acentos ni `ñ`, solo `[a-z0-9_]`, sin guiones bajos
/// repetidos ni en los extremos, longitud acotada y respaldo `producto`.
String sanitizarNombreProductoArchivo(
  String nombreProducto, {
  int longitudMaxima = longitudMaximaNombreProductoArchivo,
}) {
  final enMinusculas = nombreProducto.trim().toLowerCase();
  if (enMinusculas.isEmpty) return 'producto';

  final buffer = StringBuffer();
  for (final rune in enMinusculas.runes) {
    final caracter = String.fromCharCode(rune);
    final reemplazado = _mapaReemplazoAcentos[caracter] ?? caracter;
    if (reemplazado.length == 1) {
      final code = reemplazado.codeUnitAt(0);
      final esLetra = code >= 0x61 && code <= 0x7A;
      final esDigito = code >= 0x30 && code <= 0x39;
      if (esLetra || esDigito) {
        buffer.write(reemplazado);
      } else {
        buffer.write('_');
      }
    } else {
      buffer.write('_');
    }
  }

  var limpio = buffer
      .toString()
      .replaceAll(RegExp(r'_+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');

  if (limpio.length > longitudMaxima) {
    limpio = limpio
        .substring(0, longitudMaxima)
        .replaceAll(RegExp(r'_+$'), '');
  }

  return limpio.isEmpty ? 'producto' : limpio;
}

/// Construye el nombre descriptivo y seguro del archivo descargado siguiendo el
/// patrón `accesorios_ayala_<nombre>_foto_<NN>.<ext>`.
String construirNombreArchivoFotoProducto({
  required String nombreProducto,
  required int indiceFoto,
  required String extension,
}) {
  final nombreSeguro = sanitizarNombreProductoArchivo(nombreProducto);
  final numeroFoto = ((indiceFoto < 0 ? 0 : indiceFoto) + 1)
      .toString()
      .padLeft(2, '0');
  final extLimpia = extension
      .trim()
      .toLowerCase()
      .replaceFirst(RegExp(r'^\.+'), '');

  return 'accesorios_ayala_${nombreSeguro}_foto_$numeroFoto.$extLimpia';
}

/// Extrae una extensión admitida (`jpg`, `jpeg`, `png`, `webp`) desde el path
/// decodificado de [uri], ignorando query parameters y tokens.
String? extraerExtensionDesdeUrl(Uri uri) {
  final rutaDecodificada = Uri.decodeComponent(uri.path);
  final ultimoSegmento = rutaDecodificada.split('/').last.trim().toLowerCase();
  final punto = ultimoSegmento.lastIndexOf('.');
  if (punto <= 0 || punto == ultimoSegmento.length - 1) return null;

  final ext = ultimoSegmento.substring(punto + 1);
  if (ext == 'jpg' || ext == 'jpeg' || ext == 'png' || ext == 'webp') {
    return ext;
  }
  return null;
}

/// Identifica el formato admitido (`jpg`, `jpeg`, `png` o `webp`) verificando
/// primero la firma binaria de cabecera y luego su coherencia con
/// [contentTypeHeader].
///
/// Nota: la firma binaria valida la cabecera inicial del archivo y no garantiza
/// por sí sola la integridad completa de todos los frames o bloques de la
/// imagen.
FormatoImagenDetectado? detectarFormatoImagenSeguro({
  required Uint8List bytes,
  String? contentTypeHeader,
  Uri? uri,
}) {
  final tipoPorFirma = _detectarMimePorFirmaBinaria(bytes);
  if (tipoPorFirma == null) return null;

  final mimeHeader = _normalizarContentType(contentTypeHeader);
  final headerCompatible = _esContentTypeCoherente(
    mimePorFirma: tipoPorFirma,
    mimeHeader: mimeHeader,
  );
  if (!headerCompatible) return null;

  switch (tipoPorFirma) {
    case 'image/jpeg':
      final extUrl = uri != null ? extraerExtensionDesdeUrl(uri) : null;
      return FormatoImagenDetectado(
        mimeType: 'image/jpeg',
        extension: extUrl == 'jpeg' ? 'jpeg' : 'jpg',
      );
    case 'image/png':
      return const FormatoImagenDetectado(
        mimeType: 'image/png',
        extension: 'png',
      );
    case 'image/webp':
      return const FormatoImagenDetectado(
        mimeType: 'image/webp',
        extension: 'webp',
      );
    default:
      return null;
  }
}

String? _detectarMimePorFirmaBinaria(Uint8List bytes) {
  // JPEG: FF D8 FF
  if (bytes.length >= 3 &&
      bytes[0] == 0xFF &&
      bytes[1] == 0xD8 &&
      bytes[2] == 0xFF) {
    return 'image/jpeg';
  }

  // PNG: 89 50 4E 47 0D 0A 1A 0A
  if (bytes.length >= 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47 &&
      bytes[4] == 0x0D &&
      bytes[5] == 0x0A &&
      bytes[6] == 0x1A &&
      bytes[7] == 0x0A) {
    return 'image/png';
  }

  // WebP: RIFF....WEBP
  if (bytes.length >= 12 &&
      bytes[0] == 0x52 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x46 &&
      bytes[8] == 0x57 &&
      bytes[9] == 0x45 &&
      bytes[10] == 0x42 &&
      bytes[11] == 0x50) {
    return 'image/webp';
  }

  return null;
}

String? _normalizarContentType(String? contentTypeHeader) {
  if (contentTypeHeader == null) return null;
  final principal = contentTypeHeader.split(';').first.trim().toLowerCase();
  return principal.isEmpty ? null : principal;
}

bool _esContentTypeCoherente({
  required String mimePorFirma,
  required String? mimeHeader,
}) {
  if (mimeHeader == null || mimeHeader == 'application/octet-stream') {
    return true;
  }
  if (mimePorFirma == 'image/jpeg') {
    return mimeHeader == 'image/jpeg' || mimeHeader == 'image/jpg';
  }
  return mimeHeader == mimePorFirma;
}

/// Valida que [urlSeleccionada] pertenezca a `producto.imagenesVisibles`, sea
/// una URL `http`/`https` válida y no use `http` inseguro cuando la app corre
/// en HTTPS, conservando intactos parámetros, mayúsculas y tokens.
Uri validarUrlFotografiaProducto({
  required Producto producto,
  required String? urlSeleccionada,
  bool? entornoHttps,
}) {
  final urlLimpia = urlSeleccionada?.trim();
  if (urlLimpia == null || urlLimpia.isEmpty) {
    throw const ExcepcionDescargaImagen(
      CodigoErrorDescargaImagen.urlNoPerteneceAlProducto,
      'No hay una fotografía válida seleccionada para descargar.',
    );
  }

  final perteneceAlProductoVisible = producto.imagenesVisibles.contains(
    urlLimpia,
  );
  if (!perteneceAlProductoVisible) {
    throw const ExcepcionDescargaImagen(
      CodigoErrorDescargaImagen.urlNoPerteneceAlProducto,
      'La fotografía solicitada no está disponible para descargar.',
    );
  }

  final uri = Uri.tryParse(urlLimpia);
  final esquema = uri?.scheme.toLowerCase();
  if (uri == null ||
      uri.host.isEmpty ||
      (esquema != 'http' && esquema != 'https')) {
    throw const ExcepcionDescargaImagen(
      CodigoErrorDescargaImagen.urlInvalida,
      'La dirección de la fotografía no es válida para descargar.',
    );
  }

  final enHttps = entornoHttps ?? plataforma.esEntornoHttpsWeb;
  if (enHttps && esquema != 'https') {
    throw const ExcepcionDescargaImagen(
      CodigoErrorDescargaImagen.protocoloInseguroEnHttps,
      'Por seguridad, no se pueden descargar fotografías por HTTP desde una página HTTPS.',
    );
  }

  return uri;
}

/// Descarga los bytes originales de la fotografía seleccionada de [producto],
/// valida tamaño, respuesta HTTP y formato binario admitido, e inicia la
/// descarga en el navegador sin alterar los bytes ni el objeto [Producto].
Future<ResultadoDescargaImagen> descargarFotografiaProducto({
  required Producto producto,
  required String? urlSeleccionada,
  required int indiceFoto,
  http.Client Function()? crearClienteHttp,
  DisparadorDescargaBytes? dispararDescarga,
  bool? entornoHttps,
  int limiteBytes = limiteBytesDescargaImagenCatalogo,
  Duration tiempoMaximo = tiempoMaximoDescargaImagenCatalogo,
}) async {
  final uri = validarUrlFotografiaProducto(
    producto: producto,
    urlSeleccionada: urlSeleccionada,
    entornoHttps: entornoHttps,
  );

  final cliente = (crearClienteHttp ?? http.Client.new)();
  try {
    final cronometro = Stopwatch()..start();
    final solicitud = http.Request('GET', uri);

    final http.StreamedResponse respuesta;
    try {
      respuesta = await cliente.send(solicitud).timeout(tiempoMaximo);
    } on TimeoutException {
      throw const ExcepcionDescargaImagen(
        CodigoErrorDescargaImagen.tiempoExcedido,
        'La descarga tardó demasiado tiempo. Intenta nuevamente.',
      );
    } on http.ClientException {
      throw const ExcepcionDescargaImagen(
        CodigoErrorDescargaImagen.errorRedOCors,
        'No se pudo acceder a la fotografía por un problema de conexión o permisos del navegador.',
      );
    }

    if (respuesta.statusCode < 200 || respuesta.statusCode >= 300) {
      throw ExcepcionDescargaImagen(
        CodigoErrorDescargaImagen.errorHttp,
        'No se pudo descargar la fotografía (código ${respuesta.statusCode}).',
      );
    }

    final contentLength = respuesta.contentLength;
    if (contentLength != null && contentLength > limiteBytes) {
      throw const ExcepcionDescargaImagen(
        CodigoErrorDescargaImagen.tamanoExcedido,
        'La fotografía supera el límite máximo permitido de 20 MB.',
      );
    }

    final bytes = await _leerBytesConLimites(
      stream: respuesta.stream,
      limiteBytes: limiteBytes,
      tiempoMaximo: tiempoMaximo,
      cronometro: cronometro,
    );

    if (bytes.isEmpty) {
      throw const ExcepcionDescargaImagen(
        CodigoErrorDescargaImagen.respuestaVacia,
        'La fotografía descargada está vacía.',
      );
    }

    final formato = detectarFormatoImagenSeguro(
      bytes: bytes,
      contentTypeHeader: respuesta.headers['content-type'],
      uri: uri,
    );
    if (formato == null) {
      throw const ExcepcionDescargaImagen(
        CodigoErrorDescargaImagen.formatoNoAdmitido,
        'El archivo recibido no corresponde a una imagen JPG, PNG o WebP válida.',
      );
    }

    final nombreArchivo = construirNombreArchivoFotoProducto(
      nombreProducto: producto.nombre,
      indiceFoto: indiceFoto,
      extension: formato.extension,
    );

    final disparador =
        dispararDescarga ?? plataforma.dispararDescargaBytesNavegador;
    try {
      await disparador(bytes, nombreArchivo, formato.mimeType);
    } on UnsupportedError {
      throw const ExcepcionDescargaImagen(
        CodigoErrorDescargaImagen.plataformaNoSoportada,
        'La descarga directa solo está disponible desde el navegador Web.',
      );
    }

    return ResultadoDescargaImagen(
      nombreArchivo: nombreArchivo,
      mimeType: formato.mimeType,
      tamanoBytes: bytes.length,
    );
  } finally {
    cliente.close();
  }
}

Future<Uint8List> _leerBytesConLimites({
  required http.ByteStream stream,
  required int limiteBytes,
  required Duration tiempoMaximo,
  required Stopwatch cronometro,
}) async {
  final builder = BytesBuilder(copy: false);
  var totalLeido = 0;

  final completer = Completer<Uint8List>();
  late final StreamSubscription<List<int>> suscripcion;
  Timer? temporizador;

  void finalizarConError(Object error) {
    if (completer.isCompleted) return;
    temporizador?.cancel();
    unawaited(suscripcion.cancel());
    completer.completeError(error);
  }

  final tiempoRestante = tiempoMaximo - cronometro.elapsed;
  if (tiempoRestante <= Duration.zero) {
    throw const ExcepcionDescargaImagen(
      CodigoErrorDescargaImagen.tiempoExcedido,
      'La descarga tardó demasiado tiempo. Intenta nuevamente.',
    );
  }

  temporizador = Timer(tiempoRestante, () {
    finalizarConError(
      const ExcepcionDescargaImagen(
        CodigoErrorDescargaImagen.tiempoExcedido,
        'La descarga tardó demasiado tiempo. Intenta nuevamente.',
      ),
    );
  });

  suscripcion = stream.listen(
    (fragmento) {
      if (completer.isCompleted) return;
      totalLeido += fragmento.length;
      if (totalLeido > limiteBytes) {
        finalizarConError(
          const ExcepcionDescargaImagen(
            CodigoErrorDescargaImagen.tamanoExcedido,
            'La fotografía supera el límite máximo permitido de 20 MB.',
          ),
        );
        return;
      }
      builder.add(fragmento);
    },
    onError: (Object error, StackTrace _) {
      if (error is ExcepcionDescargaImagen) {
        finalizarConError(error);
      } else if (error is TimeoutException) {
        finalizarConError(
          const ExcepcionDescargaImagen(
            CodigoErrorDescargaImagen.tiempoExcedido,
            'La descarga tardó demasiado tiempo. Intenta nuevamente.',
          ),
        );
      } else {
        finalizarConError(
          const ExcepcionDescargaImagen(
            CodigoErrorDescargaImagen.errorRedOCors,
            'No se pudo completar la descarga de la fotografía.',
          ),
        );
      }
    },
    onDone: () {
      if (completer.isCompleted) return;
      temporizador?.cancel();
      completer.complete(builder.takeBytes());
    },
    cancelOnError: true,
  );

  return completer.future;
}
