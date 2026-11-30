import 'dart:math';
import 'dart:ui';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';

import '../models/producto.dart';
import '../models/categoria.dart';
import '../controllers/producto_controller.dart';
import '../controllers/categoria_controller.dart';

class _FormatoImagenDetectado {
  final String mimeType;
  final String extension;

  const _FormatoImagenDetectado({
    required this.mimeType,
    required this.extension,
  });
}

class _ImagenAlbumPendiente {
  final String idLocal;
  final Uint8List bytes;
  final String mimeType;
  final String extension;

  const _ImagenAlbumPendiente({
    required this.idLocal,
    required this.bytes,
    required this.mimeType,
    required this.extension,
  });
}

enum _EstadoRegistroSubidasIntento {
  abierto,
  subiendo,
  limpiando,
  cerradoTrasLimpieza,
  escrituraIniciadaOIncierta,
  escrituraConfirmada,
}

/// Registro aislado de rutas nuevas de Storage generadas durante un único
/// intento de guardado, asociado exclusivamente al formulario propietario y
/// protegido por un ciclo de vida explícito.
class RegistroSubidasIntento {
  final String productoId;
  final String intentoId;
  final Object _propietario;
  final List<String> _rutasRegistradas = <String>[];
  final Map<String, String> _urlsPorRuta = <String, String>{};
  _EstadoRegistroSubidasIntento _estado = _EstadoRegistroSubidasIntento.abierto;

  RegistroSubidasIntento._({
    required this.productoId,
    required this.intentoId,
    required Object propietario,
  }) : _propietario = propietario;

  List<String> get rutasRegistradas =>
      List<String>.unmodifiable(_rutasRegistradas);

  Map<String, String> get urlsPorRuta =>
      Map<String, String>.unmodifiable(_urlsPorRuta);

  bool get estaAbierto => _estado == _EstadoRegistroSubidasIntento.abierto;

  bool get subidaEnCurso => _estado == _EstadoRegistroSubidasIntento.subiendo;

  bool get limpiezaEnCurso =>
      _estado == _EstadoRegistroSubidasIntento.limpiando;

  bool get cerradoTrasLimpieza =>
      _estado == _EstadoRegistroSubidasIntento.cerradoTrasLimpieza;

  bool get escrituraIniciada =>
      _estado == _EstadoRegistroSubidasIntento.escrituraIniciadaOIncierta;

  bool get escrituraConfirmada =>
      _estado == _EstadoRegistroSubidasIntento.escrituraConfirmada;

  bool get escrituraIncierta =>
      _estado == _EstadoRegistroSubidasIntento.escrituraIniciadaOIncierta;

  bool get permiteSubidas => _estado == _EstadoRegistroSubidasIntento.abierto;

  bool get permiteLimpiezaCompensatoria =>
      _estado == _EstadoRegistroSubidasIntento.abierto;

  bool _perteneceA(Object propietario) => identical(_propietario, propietario);

  void _iniciarSubida() {
    if (_estado != _EstadoRegistroSubidasIntento.abierto) {
      throw StateError(
        'No se puede iniciar una subida en el estado actual del intento.',
      );
    }
    _estado = _EstadoRegistroSubidasIntento.subiendo;
  }

  void _finalizarSubida() {
    if (_estado == _EstadoRegistroSubidasIntento.subiendo) {
      _estado = _EstadoRegistroSubidasIntento.abierto;
    }
  }

  void _iniciarLimpieza() {
    if (_estado != _EstadoRegistroSubidasIntento.abierto) {
      throw StateError(
        'No se puede iniciar la limpieza en el estado actual del intento.',
      );
    }
    _estado = _EstadoRegistroSubidasIntento.limpiando;
  }

  void _finalizarLimpieza() {
    if (_estado == _EstadoRegistroSubidasIntento.limpiando) {
      _estado = _EstadoRegistroSubidasIntento.cerradoTrasLimpieza;
    }
  }

  void _registrarRutaAntesDeSubir(String ruta) {
    if (!_rutasRegistradas.contains(ruta)) {
      _rutasRegistradas.add(ruta);
    }
  }

  void _registrarUrlObtenida(String ruta, String url) {
    if (_rutasRegistradas.contains(ruta)) {
      _urlsPorRuta[ruta] = url;
    }
  }

  /// Transición explícita previa a iniciar la escritura en Firestore: bloquea
  /// nuevas subidas y cualquier limpieza compensatoria mientras el resultado
  /// sea incierto.
  void iniciarEscritura() {
    if (_estado != _EstadoRegistroSubidasIntento.abierto) {
      throw StateError(
        'No se puede iniciar la escritura en Firestore en el estado actual del intento.',
      );
    }
    _estado = _EstadoRegistroSubidasIntento.escrituraIniciadaOIncierta;
  }

  void marcarEscrituraConfirmada() {
    if (_estado == _EstadoRegistroSubidasIntento.escrituraConfirmada) {
      return;
    }
    if (_estado != _EstadoRegistroSubidasIntento.abierto &&
        _estado != _EstadoRegistroSubidasIntento.escrituraIniciadaOIncierta) {
      throw StateError(
        'No se puede confirmar la escritura en el estado actual del intento.',
      );
    }
    _estado = _EstadoRegistroSubidasIntento.escrituraConfirmada;
  }

  void marcarEscrituraIncierta() {
    if (_estado == _EstadoRegistroSubidasIntento.escrituraConfirmada) {
      return;
    }
    if (_estado != _EstadoRegistroSubidasIntento.abierto &&
        _estado != _EstadoRegistroSubidasIntento.escrituraIniciadaOIncierta) {
      throw StateError(
        'No se puede marcar escritura incierta en el estado actual del intento.',
      );
    }
    _estado = _EstadoRegistroSubidasIntento.escrituraIniciadaOIncierta;
  }
}

/// Resultado detallado de la limpieza compensatoria de un intento de guardado.
class ResultadoLimpiezaCompensatoria {
  final List<String> rutasEliminadas;
  final List<String> rutasOmitidasPorSeguridad;
  final Map<String, Object> erroresPorRuta;

  ResultadoLimpiezaCompensatoria({
    required List<String> rutasEliminadas,
    required List<String> rutasOmitidasPorSeguridad,
    required Map<String, Object> erroresPorRuta,
  }) : rutasEliminadas = List<String>.unmodifiable(rutasEliminadas),
       rutasOmitidasPorSeguridad = List<String>.unmodifiable(
         rutasOmitidasPorSeguridad,
       ),
       erroresPorRuta = Map<String, Object>.unmodifiable(erroresPorRuta);

  bool get tuvoErrores => erroresPorRuta.isNotEmpty;
}

class RegistrarProductoView extends StatefulWidget {
  static const int maxImagenesAdicionales = 5;
  static const int maxPesoImagenBytes = 5 * 1024 * 1024;
  static const double maxAnchoImagen = 1600;
  static const double maxAltoImagen = 1600;
  static const int calidadCompresionJpeg = 82;

  final Producto? producto;
  final bool integrado;
  final VoidCallback? onGuardado;
  final VoidCallback? onCancelar;

  /// Inyección opcional para pruebas. Si es `null` se usa
  /// [CategoriaController.cargarCategorias].
  final Future<List<Categoria>> Function()? cargarCategorias;

  /// Inyección opcional para pruebas. Si es `null` se usa
  /// [ProductoController.guardarProducto].
  final Future<void> Function(Producto producto)? guardarProducto;

  /// Inyección opcional para pruebas. Si es `null` se usa
  /// [ImagePicker.pickImage].
  final Future<XFile?> Function({
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
  })?
  seleccionarImagenPrincipal;

  /// Inyección opcional para pruebas. Si es `null` se usa
  /// [ImagePicker.pickMultiImage].
  final Future<List<XFile>> Function({
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    int? limit,
  })?
  seleccionarImagenesMultiples;

  /// Inyección opcional para pruebas. Si es `null` se usa
  /// [RegistrarProductoViewState.subirImagenStorage].
  final Future<String?> Function(
    Uint8List bytes, {
    required String extension,
    required String contentType,
  })?
  subirImagenPrincipal;

  /// Inyección opcional para pruebas de subida segura por ruta (`putData`).
  final Future<void> Function({
    required String ruta,
    required Uint8List bytes,
    required String contentType,
  })?
  subirBytesStorageConRuta;

  /// Inyección opcional para pruebas de obtención de URL (`getDownloadURL`).
  final Future<String> Function(String ruta)? obtenerUrlStoragePorRuta;

  /// Inyección opcional para pruebas de limpieza compensatoria (`delete`).
  final Future<void> Function(String ruta)? eliminarRutaStorage;

  /// Inyección opcional para pruebas de verificación directa al servidor.
  /// Si es `null` se usa [ProductoController.obtenerProductoServidor].
  final Future<LecturaProductoServidor> Function(String id)?
  obtenerProductoServidor;

  /// Inyección opcional para pruebas de limpieza definitiva de fotografías
  /// anteriores retiradas o reemplazadas tras confirmar la edición.
  /// Si es `null` se usa [ProductoController.limpiarFotografiasRetiradasEdicion].
  final Future<ResultadoLimpiezaFotografiasEdicion> Function({
    required Producto productoOriginal,
    required Producto productoGuardado,
  })?
  limpiarFotografiasRetiradas;

  const RegistrarProductoView({
    super.key,
    this.producto,
    this.integrado = false,
    this.onGuardado,
    this.onCancelar,
    this.cargarCategorias,
    this.guardarProducto,
    this.seleccionarImagenPrincipal,
    this.seleccionarImagenesMultiples,
    this.subirImagenPrincipal,
    this.subirBytesStorageConRuta,
    this.obtenerUrlStoragePorRuta,
    this.eliminarRutaStorage,
    this.obtenerProductoServidor,
    this.limpiarFotografiasRetiradas,
  });

  @override
  State<RegistrarProductoView> createState() => RegistrarProductoViewState();
}

class RegistrarProductoViewState extends State<RegistrarProductoView> {
  static const Color _rojoMarca = Color(0xFFD9232E);
  static const Color _rosaSuave = Color(0xFFFFF1F2);
  static const Color _fondoClaro = Color(0xFFFAFAFA);
  static const Color _negroElegante = Color(0xFF202020);
  static const Color _grisTexto = Color(0xFF6E6566);
  static const Color _bordeSuave = Color(0xFFF0DDE0);

  static final Random _randomSeguro = Random.secure();
  static int _contadorRutasStorage = 0;
  static final RegExp _patronSegmentoSeguro = RegExp(r'^[A-Za-z0-9_-]+$');
  static const Map<String, String> _mimePorExtensionPermitida = {
    'jpg': 'image/jpeg',
    'png': 'image/png',
    'webp': 'image/webp',
  };

  final nombreCtrl = TextEditingController();
  final descripcionCtrl = TextEditingController();
  final precioCtrl = TextEditingController();

  final Object _propietarioRegistros = Object();
  late final String _idProductoOperacion;
  Uint8List? imagenBytes;
  String? _imagenPrincipalMimeType;
  String? _imagenPrincipalExtension;
  bool _guardando = false;
  bool _seleccionandoImagenes = false;
  bool _escrituraInciertaActiva = false;
  bool _guardadoConfirmado = false;
  String? _mensajeProgresoGuardado;

  // Estado interno del álbum de imágenes adicionales y visibilidad individual.
  final List<String> _imagenesExistentes = <String>[];
  final List<_ImagenAlbumPendiente> _imagenesNuevas = <_ImagenAlbumPendiente>[];
  final List<String> _imagenesExistentesRetiradas = <String>[];
  bool _imagenPrincipalOculta = false;
  final Set<String> _urlsExistentesOcultas = <String>{};
  final Set<String> _idsNuevasOcultas = <String>{};
  int _contadorIdImagenLocal = 0;

  // Categorías: la selección parte SIEMPRE de las asignadas al producto y
  // nunca se filtra contra las categorías cargadas (preserva ocultas y no
  // disponibles). Solo cambia por acción explícita del administrador.
  final Set<String> _categoriasSeleccionadas = <String>{};
  List<Categoria> _categorias = const [];
  bool _cargandoCategorias = true;
  String? _errorCategorias;

  int get totalImagenesAdicionales =>
      _imagenesExistentes.length + _imagenesNuevas.length;

  bool get tieneFotografiaPrincipal =>
      imagenBytes != null ||
      (widget.producto?.imageUrl?.trim().isNotEmpty ?? false);

  bool get imagenPrincipalOculta =>
      tieneFotografiaPrincipal && _imagenPrincipalOculta;

  bool esImagenExistenteOculta(String url) =>
      _urlsExistentesOcultas.contains(url);

  bool esImagenNuevaOculta(String idLocal) =>
      _idsNuevasOcultas.contains(idLocal);

  int get totalFotografiasProducto =>
      (tieneFotografiaPrincipal ? 1 : 0) + totalImagenesAdicionales;

  int get totalFotografiasOcultas {
    var total = imagenPrincipalOculta ? 1 : 0;
    for (final url in _imagenesExistentes) {
      if (_urlsExistentesOcultas.contains(url)) total++;
    }
    for (final item in _imagenesNuevas) {
      if (_idsNuevasOcultas.contains(item.idLocal)) total++;
    }
    return total;
  }

  int get totalFotografiasVisibles =>
      totalFotografiasProducto - totalFotografiasOcultas;

  bool get todasLasFotografiasOcultas =>
      totalFotografiasProducto > 0 && totalFotografiasVisibles == 0;

  int get espaciosDisponiblesAlbum =>
      (RegistrarProductoView.maxImagenesAdicionales - totalImagenesAdicionales)
          .clamp(0, RegistrarProductoView.maxImagenesAdicionales);

  bool get _controlesEdicionBloqueados =>
      _guardando ||
      _seleccionandoImagenes ||
      _escrituraInciertaActiva ||
      _guardadoConfirmado;

  bool get puedeAgregarImagenesAlbum =>
      !_controlesEdicionBloqueados && espaciosDisponiblesAlbum > 0;

  bool get seleccionandoImagenes => _seleccionandoImagenes;

  bool get escrituraInciertaActiva => _escrituraInciertaActiva;

  bool get guardadoConfirmado => _guardadoConfirmado;

  String? get mensajeProgresoGuardado => _mensajeProgresoGuardado;

  bool get tieneCambiosPendientesAlbum =>
      _imagenesNuevas.isNotEmpty || _imagenesExistentesRetiradas.isNotEmpty;

  List<String> get imagenesExistentesAlbum =>
      List<String>.unmodifiable(_imagenesExistentes);

  List<String> get imagenesRetiradasAlbum =>
      List<String>.unmodifiable(_imagenesExistentesRetiradas);

  List<({String idLocal, Uint8List bytes, String mimeType, String extension})>
  get imagenesNuevasAlbum => List.unmodifiable(
    _imagenesNuevas.map(
      (item) => (
        idLocal: item.idLocal,
        bytes: item.bytes,
        mimeType: item.mimeType,
        extension: item.extension,
      ),
    ),
  );

  String? get imagenPrincipalMimeType => _imagenPrincipalMimeType;

  String? get imagenPrincipalExtension => _imagenPrincipalExtension;

  String get idProductoOperacion => _idProductoOperacion;

  bool get idProductoOperacionEsSeguroParaStorage =>
      esSegmentoRutaStorageSeguro(_idProductoOperacion);

  static String _generarEntropiaHex128() {
    final buffer = StringBuffer();
    // 16 bytes * 8 bits = 128 bits; nextInt(256) es seguro en Dart VM y Web/JS.
    for (var i = 0; i < 16; i++) {
      buffer.write(
        _randomSeguro.nextInt(256).toRadixString(16).padLeft(2, '0'),
      );
    }
    return buffer.toString();
  }

  static String _generarIdProductoNuevo() {
    _contadorRutasStorage = (_contadorRutasStorage + 1) % 1000000;
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final entropia = _generarEntropiaHex128();
    return 'prod_${timestamp}_${_contadorRutasStorage}_$entropia';
  }

  static bool esSegmentoRutaStorageSeguro(String segmento) {
    if (segmento.isEmpty || segmento == '.' || segmento == '..') {
      return false;
    }
    return _patronSegmentoSeguro.hasMatch(segmento);
  }

  /// Genera una ruta única en Firebase Storage bajo `productos/{productoId}/`
  /// combinando marca temporal, contador secuencial y 128 bits de entropía.
  static String generarRutaUnicaStorage(String productoId, String extension) {
    if (!esSegmentoRutaStorageSeguro(productoId)) {
      throw ArgumentError.value(
        productoId,
        'productoId',
        'El identificador del producto no es seguro para una ruta de Storage.',
      );
    }

    final ext = extension.trim().toLowerCase();
    if (!_mimePorExtensionPermitida.containsKey(ext)) {
      throw ArgumentError.value(
        extension,
        'extension',
        'Extensión de imagen no permitida. Usa únicamente jpg, png o webp.',
      );
    }

    _contadorRutasStorage = (_contadorRutasStorage + 1) % 1000000;
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final entropia = _generarEntropiaHex128();
    return 'productos/$productoId/${timestamp}_${_contadorRutasStorage}_$entropia.$ext';
  }

  static bool _esRutaValidaParaLimpieza(
    String ruta, {
    required String productoId,
  }) {
    if (!esSegmentoRutaStorageSeguro(productoId)) return false;

    final segmentos = ruta.split('/');
    if (segmentos.length != 3) return false;
    if (segmentos[0] != 'productos') return false;
    if (segmentos[1] != productoId) return false;

    final archivo = segmentos[2];
    if (archivo.isEmpty || archivo == '.' || archivo == '..') return false;
    if (archivo.contains('\\') || archivo.contains('..')) return false;

    final punto = archivo.lastIndexOf('.');
    if (punto <= 0 || punto == archivo.length - 1) return false;
    final nombreBase = archivo.substring(0, punto);
    final ext = archivo.substring(punto + 1).toLowerCase();
    return esSegmentoRutaStorageSeguro(nombreBase) &&
        _mimePorExtensionPermitida.containsKey(ext);
  }

  /// Crea un registro aislado para rastrear exclusivamente las rutas nuevas
  /// generadas en un intento de guardado perteneciente a este formulario.
  RegistroSubidasIntento crearRegistroIntentoSubida() {
    _contadorRutasStorage = (_contadorRutasStorage + 1) % 1000000;
    final intentoId =
        'intento_${DateTime.now().millisecondsSinceEpoch}_${_contadorRutasStorage}_${_generarEntropiaHex128()}';
    return RegistroSubidasIntento._(
      productoId: _idProductoOperacion,
      intentoId: intentoId,
      propietario: _propietarioRegistros,
    );
  }

  void _verificarPropiedadRegistro(
    RegistroSubidasIntento registroIntento, {
    String? productoIdEsperado,
  }) {
    if (!registroIntento._perteneceA(_propietarioRegistros)) {
      throw StateError(
        'El registro de subida pertenece a otra instancia del formulario.',
      );
    }
    if (registroIntento.productoId != _idProductoOperacion) {
      throw StateError(
        'El registro de subida no corresponde al producto de este formulario.',
      );
    }
    if (productoIdEsperado != null &&
        productoIdEsperado != registroIntento.productoId) {
      throw ArgumentError(
        'El registro del intento no corresponde al producto indicado.',
      );
    }
  }

  Future<void> _subirBytesPorDefecto({
    required String ruta,
    required Uint8List bytes,
    required String contentType,
  }) async {
    final ref = FirebaseStorage.instance.ref().child(ruta);
    await ref.putData(bytes, SettableMetadata(contentType: contentType));
  }

  Future<String> _obtenerUrlPorDefecto(String ruta) {
    return FirebaseStorage.instance.ref().child(ruta).getDownloadURL();
  }

  Future<void> _eliminarRutaPorDefecto(String ruta) {
    return FirebaseStorage.instance.ref().child(ruta).delete();
  }

  /// Valida el contenido real de la fotografía y la sube a una ruta única de
  /// Storage, registrando la ruta en [registroIntento] antes de `putData()`.
  Future<({String ruta, String url})> subirArchivoStorageConRuta({
    required String productoId,
    required Uint8List bytes,
    required String extension,
    required String mimeType,
    required RegistroSubidasIntento registroIntento,
  }) async {
    _verificarPropiedadRegistro(
      registroIntento,
      productoIdEsperado: productoId,
    );

    // Bloqueo síncrono ANTES del primer await para evitar condiciones de carrera.
    registroIntento._iniciarSubida();
    try {
      final ext = extension.trim().toLowerCase();
      final mimeEsperado = _mimePorExtensionPermitida[ext];
      final mime = mimeType.trim().toLowerCase();
      if (mimeEsperado == null || mime != mimeEsperado) {
        throw ArgumentError(
          'La extensión ($extension) y el tipo MIME ($mimeType) no corresponden a un formato permitido.',
        );
      }

      // Validación completa del contenido real (vacío, <= 5 MiB, bytes mágicos y decodificación).
      final validacion = await _validarImagenBytes(bytes);
      if (validacion.formato == null) {
        throw ArgumentError(
          validacion.error ?? 'La fotografía no es válida para subir.',
        );
      }
      if (validacion.formato!.extension != ext ||
          validacion.formato!.mimeType != mime) {
        throw ArgumentError(
          'El formato real de la fotografía (${validacion.formato!.mimeType}) no coincide con la extensión ($ext) o el tipo MIME ($mime).',
        );
      }

      final ruta = generarRutaUnicaStorage(productoId, ext);
      // Registrar la ruta ANTES de iniciar cualquier operación contra Storage.
      registroIntento._registrarRutaAntesDeSubir(ruta);

      final subirBytes =
          widget.subirBytesStorageConRuta ?? _subirBytesPorDefecto;
      await subirBytes(ruta: ruta, bytes: bytes, contentType: mime);

      final obtenerUrl =
          widget.obtenerUrlStoragePorRuta ?? _obtenerUrlPorDefecto;
      final url = (await obtenerUrl(ruta)).trim();
      if (url.isEmpty) {
        throw StateError(
          'No se obtuvo una URL válida tras subir la fotografía.',
        );
      }

      registroIntento._registrarUrlObtenida(ruta, url);
      return (ruta: ruta, url: url);
    } finally {
      registroIntento._finalizarSubida();
    }
  }

  /// Elimina de forma controlada únicamente las rutas nuevas registradas en
  /// [registroIntento], siempre que pertenezca a este formulario y no exista
  /// una operación activa ni una escritura iniciada, incierta o confirmada.
  Future<ResultadoLimpiezaCompensatoria> limpiarRutasCompensatorias(
    RegistroSubidasIntento registroIntento,
  ) async {
    _verificarPropiedadRegistro(registroIntento);

    if (registroIntento.subidaEnCurso || registroIntento.limpiezaEnCurso) {
      throw StateError(
        'No se puede ejecutar la limpieza mientras existe una operación activa en el intento.',
      );
    }

    final rutas = registroIntento.rutasRegistradas;
    if (!registroIntento.permiteLimpiezaCompensatoria) {
      return ResultadoLimpiezaCompensatoria(
        rutasEliminadas: const <String>[],
        rutasOmitidasPorSeguridad: rutas,
        erroresPorRuta: const <String, Object>{},
      );
    }

    // Bloqueo síncrono ANTES del primer await; el intento queda cerrado al finalizar.
    registroIntento._iniciarLimpieza();
    try {
      if (rutas.isEmpty) {
        return ResultadoLimpiezaCompensatoria(
          rutasEliminadas: const <String>[],
          rutasOmitidasPorSeguridad: const <String>[],
          erroresPorRuta: const <String, Object>{},
        );
      }

      final eliminadas = <String>[];
      final omitidas = <String>[];
      final errores = <String, Object>{};
      final eliminarRuta =
          widget.eliminarRutaStorage ?? _eliminarRutaPorDefecto;

      for (final ruta in rutas) {
        if (!_esRutaValidaParaLimpieza(
          ruta,
          productoId: registroIntento.productoId,
        )) {
          omitidas.add(ruta);
          continue;
        }

        try {
          await eliminarRuta(ruta);
          eliminadas.add(ruta);
        } on FirebaseException catch (e) {
          if (e.code == 'object-not-found') {
            eliminadas.add(ruta);
          } else {
            debugPrint(
              'Advertencia: error en limpieza compensatoria de $ruta: [${e.code}] ${e.message}',
            );
            errores[ruta] = e;
          }
        } catch (e) {
          debugPrint(
            'Advertencia: error en limpieza compensatoria de $ruta: $e',
          );
          errores[ruta] = e;
        }
      }

      return ResultadoLimpiezaCompensatoria(
        rutasEliminadas: eliminadas,
        rutasOmitidasPorSeguridad: omitidas,
        erroresPorRuta: errores,
      );
    } finally {
      registroIntento._finalizarLimpieza();
    }
  }

  Future<String?> subirImagenStorage(
    Uint8List bytes, {
    String extension = 'jpg',
    String contentType = 'image/jpeg',
  }) async {
    try {
      final fileName =
          'productos/${DateTime.now().millisecondsSinceEpoch}.$extension';

      final ref = FirebaseStorage.instance.ref().child(fileName);

      await ref.putData(bytes, SettableMetadata(contentType: contentType));

      final url = await ref.getDownloadURL();

      return url;
    } catch (e) {
      debugPrint('Error subiendo imagen: $e');
      return null;
    }
  }

  static _FormatoImagenDetectado? _detectarFormatoImagen(Uint8List bytes) {
    // JPEG: FF D8 FF
    if (bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF) {
      return const _FormatoImagenDetectado(
        mimeType: 'image/jpeg',
        extension: 'jpg',
      );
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
      return const _FormatoImagenDetectado(
        mimeType: 'image/png',
        extension: 'png',
      );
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
      return const _FormatoImagenDetectado(
        mimeType: 'image/webp',
        extension: 'webp',
      );
    }

    return null;
  }

  Future<({_FormatoImagenDetectado? formato, String? error})>
  _validarImagenBytes(Uint8List bytes) async {
    if (bytes.isEmpty) {
      return (formato: null, error: 'El archivo seleccionado está vacío.');
    }

    if (bytes.lengthInBytes > RegistrarProductoView.maxPesoImagenBytes) {
      return (
        formato: null,
        error: 'La fotografía supera el límite máximo de 5 MB.',
      );
    }

    final formato = _detectarFormatoImagen(bytes);
    if (formato == null) {
      return (
        formato: null,
        error:
            'Formato no permitido. Usa únicamente imágenes JPG, JPEG, PNG o WebP.',
      );
    }

    Codec? codec;
    FrameInfo? frame;
    try {
      codec = await instantiateImageCodec(bytes);
      frame = await codec.getNextFrame();
    } catch (_) {
      return (
        formato: null,
        error: 'El archivo no corresponde a una imagen válida.',
      );
    } finally {
      frame?.image.dispose();
      codec?.dispose();
    }

    return (formato: formato, error: null);
  }

  void _establecerSeleccionandoImagenes(bool valor) {
    if (_seleccionandoImagenes == valor) return;
    if (mounted) {
      setState(() {
        _seleccionandoImagenes = valor;
      });
    } else {
      _seleccionandoImagenes = valor;
    }
  }

  Future<bool> _superaPesoMaximoAntesDeLeer(XFile archivo) async {
    try {
      final longitud = await archivo.length();
      return longitud > RegistrarProductoView.maxPesoImagenBytes;
    } catch (_) {
      return false;
    }
  }

  Future<XFile?> _pickImagePorDefecto({
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
  }) {
    return ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: maxWidth,
      maxHeight: maxHeight,
      imageQuality: imageQuality,
    );
  }

  Future<List<XFile>> _pickMultiImagePorDefecto({
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    int? limit,
  }) {
    return ImagePicker().pickMultiImage(
      maxWidth: maxWidth,
      maxHeight: maxHeight,
      imageQuality: imageQuality,
      limit: limit,
    );
  }

  void _mostrarMensaje(String mensaje) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(mensaje)),
    );
  }

  @override
  void initState() {
    super.initState();

    _idProductoOperacion = widget.producto?.id ?? _generarIdProductoNuevo();

    if (widget.producto != null) {
      nombreCtrl.text = widget.producto!.nombre;
      descripcionCtrl.text = widget.producto!.descripcion;
      precioCtrl.text = widget.producto!.precio.toString();
    }

    _imagenesExistentes.addAll(
      widget.producto?.imagenesAdicionales ?? const <String>[],
    );
    if (widget.producto != null) {
      final urlPrincipalInicial = widget.producto!.imageUrl?.trim();
      if (urlPrincipalInicial != null && urlPrincipalInicial.isNotEmpty) {
        _imagenPrincipalOculta = widget.producto!.esImagenOculta(
          urlPrincipalInicial,
        );
      }
      for (final url in _imagenesExistentes) {
        if (widget.producto!.esImagenOculta(url)) {
          _urlsExistentesOcultas.add(url);
        }
      }
    }
    _categoriasSeleccionadas.addAll(
      widget.producto?.categoriaIds ?? const <String>[],
    );
    _cargarCategorias();
  }

  Future<void> _cargarCategorias() async {
    if (_errorCategorias != null || !_cargandoCategorias) {
      // Reintento: initState ya marcó la carga inicial sin setState.
      setState(() {
        _cargandoCategorias = true;
        _errorCategorias = null;
      });
    }

    try {
      final categorias = await (widget.cargarCategorias ??
          CategoriaController.cargarCategorias)();
      if (!mounted) return;
      setState(() {
        _categorias = categorias;
        _cargandoCategorias = false;
      });
    } catch (e) {
      debugPrint('Error cargando categorías: $e');
      if (!mounted) return;
      setState(() {
        _cargandoCategorias = false;
        _errorCategorias = 'No se pudieron cargar las categorías.';
      });
    }
  }

  void _alternarCategoria(String id, bool seleccionar) {
    if (_guardando) return;
    setState(() {
      if (seleccionar) {
        _categoriasSeleccionadas.add(id);
      } else {
        _categoriasSeleccionadas.remove(id);
      }
    });
  }

  Future<void> seleccionarImagen() async {
    if (_controlesEdicionBloqueados) {
      return;
    }

    _establecerSeleccionandoImagenes(true);
    try {
      final image = await (widget.seleccionarImagenPrincipal ??
          _pickImagePorDefecto)(
        imageQuality: RegistrarProductoView.calidadCompresionJpeg,
        maxWidth: RegistrarProductoView.maxAnchoImagen,
        maxHeight: RegistrarProductoView.maxAltoImagen,
      );

      if (!mounted || image == null) return;

      if (await _superaPesoMaximoAntesDeLeer(image)) {
        _mostrarMensaje('La fotografía supera el límite máximo de 5 MB.');
        return;
      }

      final bytes = await image.readAsBytes();
      if (!mounted) return;

      final validacion = await _validarImagenBytes(bytes);
      if (!mounted) return;

      if (validacion.formato == null) {
        _mostrarMensaje(
          validacion.error ?? 'La fotografía seleccionada no es válida.',
        );
        return;
      }

      setState(() {
        imagenBytes = bytes;
        _imagenPrincipalMimeType = validacion.formato!.mimeType;
        _imagenPrincipalExtension = validacion.formato!.extension;
        _imagenPrincipalOculta = false;
      });
    } catch (e) {
      debugPrint('Error seleccionando imagen principal: $e');
      _mostrarMensaje(
        'No se pudo seleccionar la fotografía. Intenta nuevamente.',
      );
    } finally {
      _establecerSeleccionandoImagenes(false);
    }
  }

  Future<void> seleccionarImagenesAdicionales() async {
    if (_controlesEdicionBloqueados) {
      return;
    }

    final disponibles = espaciosDisponiblesAlbum;
    if (disponibles <= 0) {
      _mostrarMensaje(
        'Ya alcanzaste el límite máximo de ${RegistrarProductoView.maxImagenesAdicionales} fotografías adicionales.',
      );
      return;
    }

    _establecerSeleccionandoImagenes(true);
    try {
      final List<XFile> seleccionados;
      if (disponibles >= 2) {
        seleccionados = await (widget.seleccionarImagenesMultiples ??
            _pickMultiImagePorDefecto)(
          imageQuality: RegistrarProductoView.calidadCompresionJpeg,
          maxWidth: RegistrarProductoView.maxAnchoImagen,
          maxHeight: RegistrarProductoView.maxAltoImagen,
          limit: disponibles,
        );
      } else {
        final unica = await (widget.seleccionarImagenPrincipal ??
            _pickImagePorDefecto)(
          imageQuality: RegistrarProductoView.calidadCompresionJpeg,
          maxWidth: RegistrarProductoView.maxAnchoImagen,
          maxHeight: RegistrarProductoView.maxAltoImagen,
        );
        seleccionados = unica == null ? const <XFile>[] : <XFile>[unica];
      }

      if (!mounted || seleccionados.isEmpty) return;

      final nuevasValidas = <_ImagenAlbumPendiente>[];
      int rechazadasInvalidas = 0;
      String? primerErrorValidacion;
      int descartadasPorLimite = 0;

      for (final archivo in seleccionados) {
        if (nuevasValidas.length >= disponibles) {
          descartadasPorLimite++;
          continue;
        }

        try {
          if (await _superaPesoMaximoAntesDeLeer(archivo)) {
            rechazadasInvalidas++;
            primerErrorValidacion ??=
                'La fotografía supera el límite máximo de 5 MB.';
            continue;
          }

          final bytes = await archivo.readAsBytes();
          if (!mounted) return;

          final validacion = await _validarImagenBytes(bytes);
          if (!mounted) return;

          if (validacion.formato == null) {
            rechazadasInvalidas++;
            primerErrorValidacion ??= validacion.error;
            continue;
          }

          _contadorIdImagenLocal++;
          nuevasValidas.add(
            _ImagenAlbumPendiente(
              idLocal: 'img_local_$_contadorIdImagenLocal',
              bytes: bytes,
              mimeType: validacion.formato!.mimeType,
              extension: validacion.formato!.extension,
            ),
          );
        } catch (e) {
          debugPrint('Error leyendo una fotografía adicional: $e');
          if (!mounted) return;
          rechazadasInvalidas++;
          primerErrorValidacion ??=
              'No se pudo leer una de las fotografías seleccionadas.';
        }
      }

      if (!mounted) return;

      if (nuevasValidas.isNotEmpty) {
        setState(() {
          _imagenesNuevas.addAll(nuevasValidas);
        });
      }

      final avisos = <String>[];
      if (rechazadasInvalidas == 1 && primerErrorValidacion != null) {
        avisos.add(primerErrorValidacion);
      } else if (rechazadasInvalidas > 1) {
        avisos.add(
          'Se rechazaron $rechazadasInvalidas fotografías por error de lectura, formato no permitido, archivo vacío o peso mayor a 5 MB.',
        );
      }

      if (descartadasPorLimite > 0) {
        avisos.add(
          'No se pudieron agregar $descartadasPorLimite ${descartadasPorLimite == 1 ? 'fotografía' : 'fotografías'} por el límite máximo de ${RegistrarProductoView.maxImagenesAdicionales} imágenes adicionales.',
        );
      }

      if (avisos.isNotEmpty) {
        _mostrarMensaje(avisos.join(' '));
      }
    } catch (e) {
      debugPrint('Error seleccionando imágenes adicionales: $e');
      _mostrarMensaje(
        'No se pudieron seleccionar las fotografías. Intenta nuevamente.',
      );
    } finally {
      _establecerSeleccionandoImagenes(false);
    }
  }

  void retirarImagenNueva(String idLocal) {
    if (_controlesEdicionBloqueados) {
      return;
    }
    final indice = _imagenesNuevas.indexWhere((e) => e.idLocal == idLocal);
    if (indice < 0) return;

    setState(() {
      _imagenesNuevas.removeAt(indice);
      _idsNuevasOcultas.remove(idLocal);
    });
  }

  void retirarImagenExistente(String url) {
    if (_controlesEdicionBloqueados) {
      return;
    }
    if (!_imagenesExistentes.contains(url)) return;

    setState(() {
      _imagenesExistentes.remove(url);
      _urlsExistentesOcultas.remove(url);
      if (!_imagenesExistentesRetiradas.contains(url)) {
        _imagenesExistentesRetiradas.add(url);
      }
    });
  }

  void alternarVisibilidadImagenPrincipal() {
    if (_controlesEdicionBloqueados || !mounted || !tieneFotografiaPrincipal) {
      return;
    }
    setState(() {
      _imagenPrincipalOculta = !_imagenPrincipalOculta;
    });
  }

  void alternarVisibilidadImagenExistente(String url) {
    if (_controlesEdicionBloqueados || !mounted) return;
    if (!_imagenesExistentes.contains(url)) return;
    setState(() {
      if (!_urlsExistentesOcultas.remove(url)) {
        _urlsExistentesOcultas.add(url);
      }
    });
  }

  void alternarVisibilidadImagenNueva(String idLocal) {
    if (_controlesEdicionBloqueados || !mounted) return;
    final existe = _imagenesNuevas.any((e) => e.idLocal == idLocal);
    if (!existe) return;
    setState(() {
      if (!_idsNuevasOcultas.remove(idLocal)) {
        _idsNuevasOcultas.add(idLocal);
      }
    });
  }

  void _actualizarProgresoGuardado(String? mensaje) {
    if (_mensajeProgresoGuardado == mensaje) return;
    if (mounted) {
      setState(() {
        _mensajeProgresoGuardado = mensaje;
      });
    } else {
      _mensajeProgresoGuardado = mensaje;
    }
  }

  void _establecerEscrituraInciertaActiva(bool valor) {
    if (_escrituraInciertaActiva == valor) return;
    if (mounted) {
      setState(() {
        _escrituraInciertaActiva = valor;
      });
    } else {
      _escrituraInciertaActiva = valor;
    }
  }

  void _establecerGuardadoConfirmado(bool valor) {
    if (_guardadoConfirmado == valor) return;
    if (mounted) {
      setState(() {
        _guardadoConfirmado = valor;
      });
    } else {
      _guardadoConfirmado = valor;
    }
  }

  static bool _listasIgualesEnOrden(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// Compara todos los campos persistidos de [esperado] frente al documento
  /// [remoto] leído directamente desde el servidor.
  static bool coincideProductoCompleto(Producto esperado, Producto remoto) {
    if (remoto.id != esperado.id) return false;
    if (remoto.nombre != esperado.nombre) return false;
    if (remoto.descripcion != esperado.descripcion) return false;
    if ((remoto.precio - esperado.precio).abs() > 0.0001) return false;
    if ((remoto.imageUrl?.trim() ?? '') != (esperado.imageUrl?.trim() ?? '')) {
      return false;
    }
    if (remoto.visibleCatalogo != esperado.visibleCatalogo) return false;
    if (!_listasIgualesEnOrden(
      remoto.imagenesAdicionales,
      esperado.imagenesAdicionales,
    )) {
      return false;
    }
    if (!_listasIgualesEnOrden(
      remoto.imagenesOcultas,
      esperado.imagenesOcultas,
    )) {
      return false;
    }
    if (!_listasIgualesEnOrden(remoto.categoriaIds, esperado.categoriaIds)) {
      return false;
    }
    return true;
  }

  Future<bool> _verificarEscrituraEnServidor(Producto esperado) async {
    try {
      final lectura = await (widget.obtenerProductoServidor ??
          ProductoController.obtenerProductoServidor)(esperado.id);
      if (!lectura.esConfirmacionConfiable || lectura.producto == null) {
        return false;
      }
      return coincideProductoCompleto(esperado, lectura.producto!);
    } catch (e) {
      debugPrint(
        'Advertencia: no se pudo verificar el producto ${esperado.id} en el servidor: $e',
      );
      return false;
    }
  }

  Future<void> guardar() async {
    if (_guardando || _seleccionandoImagenes || _guardadoConfirmado) return;

    if (_escrituraInciertaActiva) {
      _mostrarMensaje(
        'No se pudo confirmar el guardado anterior. Recarga el listado de productos antes de intentar guardar nuevamente.',
      );
      return;
    }

    final nombre = nombreCtrl.text.trim();
    final descripcion = descripcionCtrl.text.trim();
    final precioTexto = precioCtrl.text.trim();
    final esEdicion = widget.producto != null;
    final urlExistente = widget.producto?.imageUrl?.trim();
    final tieneUrlExistente = urlExistente != null && urlExistente.isNotEmpty;

    if (nombre.isEmpty || descripcion.isEmpty || precioTexto.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Complete todos los campos")),
      );
      return;
    }

    if (imagenBytes == null && (!esEdicion || !tieneUrlExistente)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Seleccione una fotografía para el producto"),
        ),
      );
      return;
    }

    final precio = double.tryParse(precioTexto);
    if (precio == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text("Precio inválido")));
      return;
    }

    // Copia estable de los datos del formulario antes del primer await.
    final existentesSnapshot = List<String>.of(_imagenesExistentes);
    final nuevasSnapshot = List<_ImagenAlbumPendiente>.of(_imagenesNuevas);

    // Validar límite de 5 imágenes adicionales sin truncar datos anteriores.
    final totalAdicionalesObjetivo =
        existentesSnapshot.length + nuevasSnapshot.length;
    if (totalAdicionalesObjetivo >
        RegistrarProductoView.maxImagenesAdicionales) {
      _mostrarMensaje(
        'El álbum supera el máximo de ${RegistrarProductoView.maxImagenesAdicionales} fotografías adicionales. Retira fotografías antes de guardar.',
      );
      return;
    }

    final productoId = _idProductoOperacion;
    final productoOriginalSnapshot = widget.producto;
    final principalBytesSnapshot = imagenBytes;
    final principalExtSnapshot = _imagenPrincipalExtension ?? 'jpg';
    final principalMimeSnapshot = _imagenPrincipalMimeType ?? 'image/jpeg';
    final categoriasSnapshot = _categoriasSeleccionadas.toList();
    final visibleCatalogoSnapshot = widget.producto?.visibleCatalogo ?? true;
    final principalOcultaSnapshot = _imagenPrincipalOculta;
    final urlsExistentesOcultasSnapshot = Set<String>.of(_urlsExistentesOcultas);
    final idsNuevasOcultasSnapshot = Set<String>.of(_idsNuevasOcultas);

    final requiereSubidaSeguraPrincipal =
        principalBytesSnapshot != null && widget.subirImagenPrincipal == null;
    if ((requiereSubidaSeguraPrincipal || nuevasSnapshot.isNotEmpty) &&
        !esSegmentoRutaStorageSeguro(productoId)) {
      _mostrarMensaje(
        'El identificador del producto no es compatible con Firebase Storage. No se pudieron subir las fotografías.',
      );
      return;
    }

    final totalSubidas =
        (principalBytesSnapshot != null ? 1 : 0) + nuevasSnapshot.length;

    setState(() {
      _guardando = true;
      _mensajeProgresoGuardado = totalSubidas > 0
          ? 'Preparando fotografías...'
          : 'Guardando producto...';
    });

    final registroIntento = crearRegistroIntentoSubida();

    try {
      // Fase 1: Subidas secuenciales a Firebase Storage antes de tocar Firestore.
      String imageUrlFinal;
      final urlsAdicionalesSubidas = <String>[];
      var indiceSubida = 0;

      try {
        if (principalBytesSnapshot != null) {
          indiceSubida++;
          _actualizarProgresoGuardado(
            'Subiendo fotografía $indiceSubida de $totalSubidas...',
          );

          if (widget.subirImagenPrincipal != null) {
            final imageUrlSubida = await widget.subirImagenPrincipal!(
              principalBytesSnapshot,
              extension: principalExtSnapshot,
              contentType: principalMimeSnapshot,
            );
            if (imageUrlSubida == null || imageUrlSubida.trim().isEmpty) {
              throw StateError('Error subiendo imagen');
            }
            imageUrlFinal = imageUrlSubida.trim();
          } else {
            final subidaPrincipal = await subirArchivoStorageConRuta(
              productoId: productoId,
              bytes: principalBytesSnapshot,
              extension: principalExtSnapshot,
              mimeType: principalMimeSnapshot,
              registroIntento: registroIntento,
            );
            imageUrlFinal = subidaPrincipal.url;
          }
        } else {
          imageUrlFinal = urlExistente!;
        }

        for (final nueva in nuevasSnapshot) {
          indiceSubida++;
          _actualizarProgresoGuardado(
            'Subiendo fotografía $indiceSubida de $totalSubidas...',
          );
          final subidaAdicional = await subirArchivoStorageConRuta(
            productoId: productoId,
            bytes: nueva.bytes,
            extension: nueva.extension,
            mimeType: nueva.mimeType,
            registroIntento: registroIntento,
          );
          urlsAdicionalesSubidas.add(subidaAdicional.url);
        }
      } catch (e) {
        debugPrint('Error subiendo fotografías del producto $productoId: $e');
        // Limpieza compensatoria incondicional (no depende de mounted) solo de
        // las rutas nuevas registradas en este intento antes de tocar Firestore.
        await limpiarRutasCompensatorias(registroIntento);
        if (!mounted) return;
        _mostrarMensaje(
          'Error al subir las fotografías. Conservamos tus datos; intenta nuevamente.',
        );
        return;
      }

      // Fase 2: Escritura única en Firestore con el Producto completo.
      final imagenesOcultasFinal = <String>[];
      if (principalOcultaSnapshot) {
        imagenesOcultasFinal.add(imageUrlFinal);
      }
      for (final url in existentesSnapshot) {
        if (urlsExistentesOcultasSnapshot.contains(url)) {
          imagenesOcultasFinal.add(url);
        }
      }
      for (var i = 0; i < nuevasSnapshot.length; i++) {
        if (idsNuevasOcultasSnapshot.contains(nuevasSnapshot[i].idLocal) &&
            i < urlsAdicionalesSubidas.length) {
          imagenesOcultasFinal.add(urlsAdicionalesSubidas[i]);
        }
      }

      final producto = Producto(
        id: productoId,
        nombre: nombre,
        descripcion: descripcion,
        precio: precio,
        imageUrl: imageUrlFinal,
        imagenesAdicionales: <String>[
          ...existentesSnapshot,
          ...urlsAdicionalesSubidas,
        ],
        imagenesOcultas: imagenesOcultasFinal,
        visibleCatalogo: visibleCatalogoSnapshot,
        categoriaIds: categoriasSnapshot,
      );

      _actualizarProgresoGuardado('Guardando producto...');
      // Bloquear nuevas subidas y cualquier limpieza compensatoria ANTES de escribir.
      registroIntento.iniciarEscritura();

      var escrituraConfirmada = false;
      try {
        await (widget.guardarProducto ?? ProductoController.guardarProducto)(
          producto,
        );
        registroIntento.marcarEscrituraConfirmada();
        escrituraConfirmada = true;
      } catch (e) {
        debugPrint(
          'Advertencia: resultado incierto al guardar producto $productoId en Firestore: $e',
        );
        // Mantener bloqueada la limpieza compensatoria y verificar desde el servidor.
        registroIntento.marcarEscrituraIncierta();

        final confirmadoDesdeServidor = await _verificarEscrituraEnServidor(
          producto,
        );
        if (confirmadoDesdeServidor) {
          registroIntento.marcarEscrituraConfirmada();
          escrituraConfirmada = true;
        }
      }

      if (!escrituraConfirmada) {
        // La incertidumbre persiste: NO eliminar archivos nuevos y bloquear
        // nuevos guardados desde esta instancia del formulario.
        _establecerEscrituraInciertaActiva(true);
        if (!mounted) return;
        _mostrarMensaje(
          'No se pudo confirmar si el producto se guardó en el servidor. Recarga la lista de productos para verificar antes de intentar nuevamente.',
        );
        return;
      }

      // Fase 2.5: Limpieza definitiva de fotografías anteriores retiradas o
      // reemplazadas, únicamente tras confirmar Firestore y sin depender de mounted.
      _establecerGuardadoConfirmado(true);
      final messenger = mounted ? ScaffoldMessenger.maybeOf(context) : null;

      var limpiezaAnteriorIncompleta = false;
      final hayFotosAnterioresRetiradas =
          productoOriginalSnapshot != null &&
          productoOriginalSnapshot.todasLasImagenes
              .toSet()
              .difference(producto.todasLasImagenes.toSet())
              .isNotEmpty;

      if (hayFotosAnterioresRetiradas) {
        _actualizarProgresoGuardado('Limpiando fotografías anteriores...');
        try {
          final resultadoLimpieza = widget.limpiarFotografiasRetiradas != null
              ? await widget.limpiarFotografiasRetiradas!(
                  productoOriginal: productoOriginalSnapshot,
                  productoGuardado: producto,
                )
              : await ProductoController.limpiarFotografiasRetiradasEdicion(
                  productoOriginal: productoOriginalSnapshot,
                  productoGuardado: producto,
                );
          if (resultadoLimpieza.tieneLimpiezaIncompleta) {
            limpiezaAnteriorIncompleta = true;
            if (resultadoLimpieza.fotografiasFallidas.isNotEmpty) {
              debugPrint(
                'Advertencia: limpieza fallida tras editar $productoId: ${resultadoLimpieza.fotografiasFallidas.join(', ')}',
              );
            }
            if (resultadoLimpieza.fotografiasOmitidasSeguridad.isNotEmpty) {
              debugPrint(
                'Advertencia: limpieza omitida por seguridad tras editar $productoId: ${resultadoLimpieza.fotografiasOmitidasSeguridad.join(', ')}',
              );
            }
          }
        } catch (e) {
          limpiezaAnteriorIncompleta = true;
          debugPrint(
            'Advertencia: el producto $productoId se guardó, pero falló la limpieza de fotografías anteriores (${e.runtimeType}).',
          );
        }
      }

      // Fase 3: Actualización de interfaz, navegación y callback onGuardado.
      // Separada del bloque de persistencia para que un error de UI jamás
      // marque la escritura confirmada como incierta ni repita el guardado.
      var falloActualizacionUi = false;
      if (mounted) {
        try {
          if (widget.integrado) {
            widget.onGuardado?.call();
          } else {
            Navigator.pop(context, true);
          }
        } catch (e) {
          falloActualizacionUi = true;
          debugPrint(
            'Advertencia: el producto $productoId se guardó correctamente, pero falló la actualización de la pantalla: $e',
          );
        }
      }

      if (messenger != null && messenger.mounted) {
        if (falloActualizacionUi && limpiezaAnteriorIncompleta) {
          messenger.clearSnackBars();
          messenger.showSnackBar(
            const SnackBar(
              content: Text(
                'El producto se guardó correctamente, pero no se pudo actualizar la pantalla y quedó pendiente la limpieza de algunas fotografías anteriores.',
              ),
              duration: Duration(seconds: 6),
            ),
          );
        } else if (falloActualizacionUi) {
          messenger.clearSnackBars();
          messenger.showSnackBar(
            const SnackBar(
              content: Text(
                'El producto fue guardado correctamente, pero no se pudo actualizar la pantalla. Vuelve al listado para ver los cambios.',
              ),
            ),
          );
        } else if (limpiezaAnteriorIncompleta) {
          messenger.clearSnackBars();
          messenger.showSnackBar(
            const SnackBar(
              content: Text(
                'El producto se guardó correctamente, pero quedó pendiente la limpieza de algunas fotografías anteriores.',
              ),
              duration: Duration(seconds: 6),
            ),
          );
        } else if (mounted) {
          _mostrarMensaje('Producto guardado correctamente.');
        }
      }
    } finally {
      if (mounted) {
        setState(() {
          _guardando = false;
          _mensajeProgresoGuardado = null;
        });
      } else {
        _guardando = false;
        _mensajeProgresoGuardado = null;
      }
    }
  }

  void _cancelar() {
    if (_guardando) return;

    if (widget.integrado) {
      widget.onCancelar?.call();
    } else {
      Navigator.pop(context);
    }
  }

  @override
  void dispose() {
    nombreCtrl.dispose();
    descripcionCtrl.dispose();
    precioCtrl.dispose();
    super.dispose();
  }

  InputDecoration _decoracionCampo({
    required String label,
    required String hint,
    required IconData icono,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icono, color: _grisTexto, size: 20),
      filled: true,
      fillColor: Colors.white,
      labelStyle: const TextStyle(color: _grisTexto, fontSize: 14),
      hintStyle: TextStyle(color: Colors.grey.shade500, fontSize: 14),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _bordeSuave, width: 1.2),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _rojoMarca, width: 1.8),
      ),
    );
  }

  Widget _construirSelectorImagen() {
    final urlExistente = widget.producto?.imageUrl?.trim();
    final tieneUrlExistente = urlExistente != null && urlExistente.isNotEmpty;
    final tieneVistaPrevia = imagenBytes != null || tieneUrlExistente;

    Widget contenidoImagen;
    if (imagenBytes != null) {
      contenidoImagen = Image.memory(
        imagenBytes!,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
      );
    } else if (tieneUrlExistente) {
      contenidoImagen = Image.network(
        urlExistente,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        errorBuilder: (_, __, ___) => _placeholderImagen(),
      );
    } else {
      contenidoImagen = _placeholderImagen();
    }

    final ocultaPrincipal = imagenPrincipalOculta;
    final contenidoVisual = ocultaPrincipal
        ? Opacity(opacity: 0.45, child: contenidoImagen)
        : contenidoImagen;

    return Center(
      child: Column(
        children: [
          InkWell(
            onTap: _controlesEdicionBloqueados ? null : seleccionarImagen,
            borderRadius: BorderRadius.circular(18),
            child: Container(
              width: 170,
              height: 170,
              decoration: BoxDecoration(
                color: _rosaSuave,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: _bordeSuave, width: 1.5),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    contenidoVisual,
                    if (ocultaPrincipal)
                      Positioned(
                        left: 8,
                        bottom: 8,
                        child: IgnorePointer(
                          child: Container(
                            key: const ValueKey('badge-oculta-principal'),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.amber.shade800,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              'Oculta',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              TextButton.icon(
                onPressed: _controlesEdicionBloqueados
                    ? null
                    : seleccionarImagen,
                icon: const Icon(Icons.photo_camera_outlined, size: 18),
                label: Text(
                  tieneVistaPrevia
                      ? 'Cambiar fotografía'
                      : 'Seleccionar fotografía',
                ),
                style: TextButton.styleFrom(
                  foregroundColor: _rojoMarca,
                  textStyle: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              if (tieneVistaPrevia)
                Tooltip(
                  message: ocultaPrincipal
                      ? 'Mostrar fotografía'
                      : 'Ocultar fotografía',
                  child: TextButton.icon(
                    key: const ValueKey('btn-visibilidad-principal'),
                    onPressed: _controlesEdicionBloqueados
                        ? null
                        : alternarVisibilidadImagenPrincipal,
                    icon: Icon(
                      ocultaPrincipal
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      size: 18,
                    ),
                    label: Text(
                      ocultaPrincipal
                          ? 'Mostrar fotografía'
                          : 'Ocultar fotografía',
                    ),
                    style: TextButton.styleFrom(
                      foregroundColor: ocultaPrincipal
                          ? Colors.amber.shade900
                          : _grisTexto,
                      textStyle: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _placeholderErrorMiniatura({double iconoSize = 26}) {
    return Container(
      color: _rosaSuave,
      alignment: Alignment.center,
      child: Icon(
        Icons.broken_image_outlined,
        size: iconoSize,
        color: _grisTexto,
      ),
    );
  }

  void _mostrarVistaPreviaImagen(
    BuildContext context, {
    String? url,
    Uint8List? bytes,
    required String etiqueta,
  }) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.78),
      builder: (dialogContext) {
        final tamano = MediaQuery.sizeOf(dialogContext);
        final maxAncho = (tamano.width * 0.92).clamp(240.0, 720.0);
        final maxAlto = (tamano.height * 0.85).clamp(240.0, 760.0);

        Widget imagenAmpliada;
        if (bytes != null) {
          imagenAmpliada = Image.memory(
            bytes,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => _construirErrorVistaPrevia(),
          );
        } else if (url != null && url.trim().isNotEmpty) {
          imagenAmpliada = Image.network(
            url.trim(),
            fit: BoxFit.contain,
            loadingBuilder: (context, child, loadingProgress) {
              if (loadingProgress == null) return child;
              return const Center(
                child: SizedBox(
                  width: 28,
                  height: 28,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: Colors.white,
                  ),
                ),
              );
            },
            errorBuilder: (_, __, ___) => _construirErrorVistaPrevia(),
          );
        } else {
          imagenAmpliada = _construirErrorVistaPrevia();
        }

        return Dialog(
          key: const ValueKey('dialog-vista-previa-album'),
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.all(16),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: maxAncho,
              maxHeight: maxAlto,
            ),
            child: Container(
              decoration: BoxDecoration(
                color: const Color(0xFF171717),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.14),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 8, 6),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: etiqueta == 'Nueva'
                                ? _rojoMarca
                                : Colors.white.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            etiqueta,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const Spacer(),
                        IconButton(
                          key: const ValueKey('btn-cerrar-vista-previa'),
                          onPressed: () => Navigator.pop(dialogContext),
                          icon: const Icon(Icons.close_rounded),
                          color: Colors.white,
                          tooltip: 'Cerrar',
                        ),
                      ],
                    ),
                  ),
                  Flexible(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Center(child: imagenAmpliada),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _construirErrorVistaPrevia() {
    return const Padding(
      padding: EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.broken_image_outlined,
            size: 46,
            color: Colors.white70,
          ),
          SizedBox(height: 10),
          Text(
            'No se pudo cargar la fotografía.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white70, fontSize: 13.5),
          ),
        ],
      ),
    );
  }

  Widget _construirMiniaturaAlbum({
    required Key tileKey,
    required Key removeKey,
    required Key visibilityKey,
    required double tamano,
    required Widget imagen,
    required String etiqueta,
    required bool esNueva,
    required bool oculta,
    required VoidCallback onVerPrevia,
    required VoidCallback onAlternarVisibilidad,
    required VoidCallback onRetirar,
  }) {
    final deshabilitado = _controlesEdicionBloqueados;

    return SizedBox(
      key: tileKey,
      width: tamano,
      height: tamano,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Material(
            color: _rosaSuave,
            borderRadius: BorderRadius.circular(12),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onVerPrevia,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: oculta
                        ? Colors.amber.shade700
                        : (esNueva
                            ? _rojoMarca.withValues(alpha: 0.45)
                            : _bordeSuave),
                    width: 1.2,
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(11),
                  child: oculta
                      ? Opacity(opacity: 0.45, child: imagen)
                      : imagen,
                ),
              ),
            ),
          ),
          Positioned(
            top: 4,
            left: 4,
            child: Tooltip(
              message: oculta ? 'Mostrar fotografía' : 'Ocultar fotografía',
              child: Material(
                color: deshabilitado
                    ? Colors.black.withValues(alpha: 0.30)
                    : (oculta
                        ? Colors.amber.shade800
                        : Colors.black.withValues(alpha: 0.68)),
                shape: const CircleBorder(),
                child: InkWell(
                  key: visibilityKey,
                  customBorder: const CircleBorder(),
                  onTap: deshabilitado ? null : onAlternarVisibilidad,
                  child: SizedBox(
                    width: 24,
                    height: 24,
                    child: Icon(
                      oculta
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      size: 14,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 5,
            bottom: 5,
            child: IgnorePointer(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: esNueva
                      ? _rojoMarca
                      : Colors.black.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  etiqueta,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    height: 1.1,
                  ),
                ),
              ),
            ),
          ),
          if (oculta)
            Positioned(
              right: 5,
              bottom: 5,
              child: IgnorePointer(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.amber.shade800,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text(
                    'Oculta',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      height: 1.1,
                    ),
                  ),
                ),
              ),
            ),
          Positioned(
            top: 4,
            right: 4,
            child: Tooltip(
              message: 'Quitar fotografía',
              child: Material(
                color: deshabilitado
                    ? Colors.black.withValues(alpha: 0.30)
                    : Colors.black.withValues(alpha: 0.68),
                shape: const CircleBorder(),
                child: InkWell(
                  key: removeKey,
                  customBorder: const CircleBorder(),
                  onTap: deshabilitado ? null : onRetirar,
                  child: const SizedBox(
                    width: 24,
                    height: 24,
                    child: Icon(
                      Icons.close_rounded,
                      size: 15,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _badgeResumenFotografias(
    String textoEtiqueta, {
    required Color fondo,
    required Color texto,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: _bordeSuave),
      ),
      child: Text(
        textoEtiqueta,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: texto,
        ),
      ),
    );
  }

  Widget _construirSeccionAlbum(BuildContext context) {
    final total = totalImagenesAdicionales;
    final maximo = RegistrarProductoView.maxImagenesAdicionales;

    return Container(
      key: const ValueKey('seccion-album-imagenes'),
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _bordeSuave, width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.photo_library_outlined,
                size: 20,
                color: _grisTexto,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Álbum de imágenes',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: _negroElegante,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                key: const ValueKey('contador-album-imagenes'),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: _rosaSuave,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: _bordeSuave),
                ),
                child: Text(
                  '$total / $maximo',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: _rojoMarca,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Agrega fotografías de los diferentes colores del mismo estilo. Todas comparten el mismo precio.',
            style: TextStyle(fontSize: 12.5, color: _grisTexto, height: 1.35),
          ),
          const SizedBox(height: 4),
          Text(
            'Máximo 5 fotografías adicionales. Formatos JPG, PNG y WebP. Hasta 5 MB por imagen.',
            style: TextStyle(
              fontSize: 11.5,
              color: _grisTexto.withValues(alpha: 0.85),
              height: 1.3,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            key: const ValueKey('resumen-visibilidad-fotografias'),
            spacing: 8,
            runSpacing: 6,
            children: [
              _badgeResumenFotografias(
                'Total: $totalFotografiasProducto',
                fondo: _rosaSuave,
                texto: _negroElegante,
              ),
              _badgeResumenFotografias(
                'Visibles: $totalFotografiasVisibles',
                fondo: Colors.green.shade50,
                texto: Colors.green.shade800,
              ),
              _badgeResumenFotografias(
                'Ocultas: $totalFotografiasOcultas',
                fondo: totalFotografiasOcultas > 0
                    ? Colors.amber.shade50
                    : Colors.grey.shade100,
                texto: totalFotografiasOcultas > 0
                    ? Colors.amber.shade900
                    : _grisTexto,
              ),
            ],
          ),
          if (todasLasFotografiasOcultas) ...[
            const SizedBox(height: 8),
            Container(
              key: const ValueKey('aviso-todas-fotografias-ocultas'),
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.amber.shade50,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.amber.shade300),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.visibility_off_outlined,
                    size: 18,
                    color: Colors.amber.shade900,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Todas las fotografías están ocultas. Este producto no aparecerá en el catálogo hasta que habilites al menos una fotografía.',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.amber.shade900,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          if (total == 0)
            const Text(
              'Aún no has agregado fotografías adicionales.',
              style: TextStyle(fontSize: 12.5, color: _grisTexto),
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final tamanoMiniatura = constraints.maxWidth < 310
                    ? 84.0
                    : 92.0;

                return Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (var i = 0; i < _imagenesExistentes.length; i++)
                      _construirMiniaturaAlbum(
                        tileKey: ValueKey('miniatura-existente-$i'),
                        removeKey: ValueKey('btn-retirar-existente-$i'),
                        visibilityKey: ValueKey('btn-visibilidad-existente-$i'),
                        tamano: tamanoMiniatura,
                        imagen: Image.network(
                          _imagenesExistentes[i],
                          fit: BoxFit.cover,
                          width: tamanoMiniatura,
                          height: tamanoMiniatura,
                          loadingBuilder: (context, child, loadingProgress) {
                            if (loadingProgress == null) return child;
                            return Container(
                              color: _rosaSuave,
                              alignment: Alignment.center,
                              child: const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: _rojoMarca,
                                ),
                              ),
                            );
                          },
                          errorBuilder: (_, __, ___) =>
                              _placeholderErrorMiniatura(),
                        ),
                        etiqueta: 'Guardada',
                        esNueva: false,
                        oculta: esImagenExistenteOculta(_imagenesExistentes[i]),
                        onVerPrevia: () => _mostrarVistaPreviaImagen(
                          context,
                          url: _imagenesExistentes[i],
                          etiqueta: 'Guardada',
                        ),
                        onAlternarVisibilidad: () =>
                            alternarVisibilidadImagenExistente(
                              _imagenesExistentes[i],
                            ),
                        onRetirar: () =>
                            retirarImagenExistente(_imagenesExistentes[i]),
                      ),
                    for (final item in _imagenesNuevas)
                      _construirMiniaturaAlbum(
                        tileKey: ValueKey('miniatura-nueva-${item.idLocal}'),
                        removeKey: ValueKey('btn-retirar-nueva-${item.idLocal}'),
                        visibilityKey: ValueKey(
                          'btn-visibilidad-nueva-${item.idLocal}',
                        ),
                        tamano: tamanoMiniatura,
                        imagen: Image.memory(
                          item.bytes,
                          fit: BoxFit.cover,
                          width: tamanoMiniatura,
                          height: tamanoMiniatura,
                          errorBuilder: (_, __, ___) =>
                              _placeholderErrorMiniatura(),
                        ),
                        etiqueta: 'Nueva',
                        esNueva: true,
                        oculta: esImagenNuevaOculta(item.idLocal),
                        onVerPrevia: () => _mostrarVistaPreviaImagen(
                          context,
                          bytes: item.bytes,
                          etiqueta: 'Nueva',
                        ),
                        onAlternarVisibilidad: () =>
                            alternarVisibilidadImagenNueva(item.idLocal),
                        onRetirar: () => retirarImagenNueva(item.idLocal),
                      ),
                  ],
                );
              },
            ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton(
                key: const ValueKey('btn-agregar-fotografias-album'),
                onPressed: puedeAgregarImagenesAlbum
                    ? seleccionarImagenesAdicionales
                    : null,
                style: OutlinedButton.styleFrom(
                  foregroundColor: _rojoMarca,
                  side: BorderSide(
                    color: puedeAgregarImagenesAlbum
                        ? _rojoMarca
                        : _bordeSuave,
                    width: 1.2,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  textStyle: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.add_photo_alternate_outlined, size: 18),
                    SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Agregar fotografías',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              if (seleccionandoImagenes)
                const Row(
                  key: ValueKey('indicador-procesando-album'),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: _rojoMarca,
                      ),
                    ),
                    SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Procesando fotografías...',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12.5, color: _grisTexto),
                      ),
                    ),
                  ],
                )
              else if (espaciosDisponiblesAlbum == 0)
                const Text(
                  'Límite de 5 fotografías alcanzado.',
                  style: TextStyle(
                    fontSize: 12,
                    color: _grisTexto,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _chipCategoria({
    required String id,
    required String etiqueta,
    String? insignia,
  }) {
    final seleccionada = _categoriasSeleccionadas.contains(id);
    return FilterChip(
      key: ValueKey('chip-categoria-$id'),
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(child: Text(etiqueta, overflow: TextOverflow.ellipsis)),
          if (insignia != null) ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: Colors.grey.shade200,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                insignia,
                style: const TextStyle(
                  fontSize: 11,
                  color: _grisTexto,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ],
      ),
      selected: seleccionada,
      onSelected: _guardando
          ? null
          : (valor) => _alternarCategoria(id, valor),
      showCheckmark: true,
      checkmarkColor: _rojoMarca,
      selectedColor: _rosaSuave,
      backgroundColor: Colors.white,
      side: BorderSide(
        color: seleccionada ? _rojoMarca : _bordeSuave,
        width: 1.2,
      ),
      labelStyle: TextStyle(
        color: seleccionada ? _rojoMarca : _negroElegante,
        fontWeight: seleccionada ? FontWeight.w700 : FontWeight.w500,
        fontSize: 13,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    );
  }

  Widget _construirSeccionCategorias() {
    final idsCargados = _categorias.map((c) => c.id).toSet();

    // Visibles: siempre ofrecidas. Ocultas: solo si ya estaban seleccionadas.
    final chips = <Widget>[
      for (final c in _categorias)
        if (c.visible || _categoriasSeleccionadas.contains(c.id))
          _chipCategoria(
            id: c.id,
            etiqueta: c.nombre,
            insignia: c.visible ? null : 'Oculta',
          ),
    ];

    // IDs asignados que no aparecen en la consulta: se conservan y se
    // muestran solo cuando la carga fue exitosa (si falló, no se sabe).
    final noDisponibles = (_cargandoCategorias || _errorCategorias != null)
        ? const <String>[]
        : _categoriasSeleccionadas
              .where((id) => !idsCargados.contains(id))
              .toList();
    for (final id in noDisponibles) {
      chips.add(
        _chipCategoria(
          id: id,
          etiqueta: 'Categoría no disponible',
          insignia: 'No encontrada',
        ),
      );
    }

    Widget contenido;
    if (_cargandoCategorias) {
      contenido = const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: _rojoMarca,
              ),
            ),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Cargando categorías...',
                style: TextStyle(fontSize: 13, color: _grisTexto),
              ),
            ),
          ],
        ),
      );
    } else if (_errorCategorias != null) {
      final asignadas = _categoriasSeleccionadas.length;
      contenido = Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 4,
        children: [
          const Icon(Icons.error_outline, size: 18, color: _rojoMarca),
          Text(
            asignadas > 0
                ? '$_errorCategorias Se conservarán las $asignadas asignadas.'
                : _errorCategorias!,
            style: const TextStyle(fontSize: 13, color: _grisTexto),
          ),
          TextButton.icon(
            key: const ValueKey('btn-reintentar-categorias'),
            onPressed: _guardando ? null : _cargarCategorias,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Reintentar'),
            style: TextButton.styleFrom(foregroundColor: _rojoMarca),
          ),
        ],
      );
    } else if (chips.isEmpty) {
      contenido = const Text(
        'No hay categorías activas disponibles.',
        style: TextStyle(fontSize: 13, color: _grisTexto),
      );
    } else {
      contenido = Wrap(spacing: 8, runSpacing: 8, children: chips);
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _bordeSuave, width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.sell_outlined, size: 20, color: _grisTexto),
              SizedBox(width: 8),
              Text(
                'Categorías',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: _negroElegante,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'Opcional. Puedes seleccionar varias.',
            style: TextStyle(fontSize: 12.5, color: _grisTexto),
          ),
          const SizedBox(height: 10),
          contenido,
        ],
      ),
    );
  }

  Widget _placeholderImagen() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: const [
        Icon(Icons.add_photo_alternate_outlined, size: 40, color: _rojoMarca),
        SizedBox(height: 8),
        Text(
          'Sin imagen',
          style: TextStyle(
            fontSize: 13,
            color: _grisTexto,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _construirFormulario(BuildContext context) {
    final esEdicion = widget.producto != null;
    final titulo = esEdicion ? 'Editar producto' : 'Registrar producto';
    final textoGuardar = esEdicion ? 'Actualizar producto' : 'Guardar producto';

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.85),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: _bordeSuave),
                boxShadow: [
                  BoxShadow(
                    color: _rojoMarca.withValues(alpha: 0.06),
                    blurRadius: 22,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.integrado) ...[
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: _guardando ? null : _cancelar,
                        icon: const Icon(Icons.arrow_back_rounded, size: 18),
                        label: const Text('Volver a Productos'),
                        style: TextButton.styleFrom(
                          foregroundColor: _grisTexto,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 6,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                  ],
                  Text(
                    titulo,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: _negroElegante,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    esEdicion
                        ? 'Actualiza los datos o cambia la fotografía del producto.'
                        : 'Completa la información y selecciona una fotografía para el catálogo.',
                    style: const TextStyle(
                      fontSize: 13.5,
                      color: _grisTexto,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 22),
                  _construirSelectorImagen(),
                  const SizedBox(height: 18),
                  _construirSeccionAlbum(context),
                  const SizedBox(height: 22),
                  TextField(
                    controller: nombreCtrl,
                    enabled: !_guardando,
                    textInputAction: TextInputAction.next,
                    decoration: _decoracionCampo(
                      label: 'Nombre',
                      hint: 'Ej. Pulsera de acero inoxidable',
                      icono: Icons.shopping_bag_outlined,
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: descripcionCtrl,
                    enabled: !_guardando,
                    minLines: 1,
                    maxLines: 3,
                    textInputAction: TextInputAction.next,
                    decoration: _decoracionCampo(
                      label: 'Descripción',
                      hint: 'Detalles, material o características',
                      icono: Icons.description_outlined,
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: precioCtrl,
                    enabled: !_guardando,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => guardar(),
                    decoration: _decoracionCampo(
                      label: 'Precio (L.)',
                      hint: '0.00',
                      icono: Icons.attach_money_rounded,
                    ),
                  ),
                  const SizedBox(height: 20),
                  _construirSeccionCategorias(),
                  if (_escrituraInciertaActiva) ...[
                    const SizedBox(height: 16),
                    Container(
                      key: const ValueKey('aviso-escritura-incierta'),
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: _rosaSuave,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: _rojoMarca.withValues(alpha: 0.40),
                        ),
                      ),
                      child: const Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.warning_amber_rounded,
                            size: 20,
                            color: _rojoMarca,
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'No se pudo confirmar si el guardado anterior se completó en el servidor. Recarga el listado de productos para verificar antes de intentar guardar nuevamente.',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: _negroElegante,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      OutlinedButton(
                        onPressed: _guardando ? null : _cancelar,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _grisTexto,
                          side: const BorderSide(color: _bordeSuave),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 14,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text('Cancelar'),
                      ),
                      ElevatedButton(
                        onPressed: _controlesEdicionBloqueados ? null : guardar,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _rojoMarca,
                          foregroundColor: Colors.white,
                          disabledBackgroundColor: _rojoMarca.withValues(
                            alpha: 0.6,
                          ),
                          disabledForegroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 22,
                            vertical: 14,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: _guardando
                            ? Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Flexible(
                                    child: Text(
                                      _mensajeProgresoGuardado ??
                                          'Guardando...',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              )
                            : Text(
                                textoGuardar,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.integrado) {
      return _construirFormulario(context);
    }

    final titulo = widget.producto == null
        ? 'Registrar producto'
        : 'Editar producto';

    return Scaffold(
      backgroundColor: _fondoClaro,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: _rojoMarca),
        shape: const Border(bottom: BorderSide(color: _bordeSuave, width: 1)),
        title: Text(
          titulo,
          style: const TextStyle(
            color: _rojoMarca,
            fontSize: 19,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      body: Stack(
        children: [
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Colors.white, _fondoClaro, _rosaSuave],
                stops: [0.0, 0.6, 1.0],
              ),
            ),
          ),
          SafeArea(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
              child: _construirFormulario(context),
            ),
          ),
        ],
      ),
    );
  }
}
