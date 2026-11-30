import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';

import '../models/producto.dart';

/// Resultado de una lectura directa al servidor en Firestore para verificar
/// el estado real de un producto sin confiar en caché ni escrituras pendientes.
class LecturaProductoServidor {
  final Producto? producto;
  final bool existe;
  final bool tieneEscriturasPendientes;
  final bool provieneDeCache;

  const LecturaProductoServidor({
    required this.producto,
    required this.existe,
    this.tieneEscriturasPendientes = false,
    this.provieneDeCache = false,
  });

  bool get esConfirmacionConfiable =>
      existe &&
      producto != null &&
      !tieneEscriturasPendientes &&
      !provieneDeCache;
}

/// Referencia normalizada a un objeto en Firebase Storage identificada por
/// [bucket] y [fullPath] para deduplicación y comparación segura.
class ReferenciaStorageProducto {
  final String bucket;
  final String fullPath;

  const ReferenciaStorageProducto({
    required this.bucket,
    required this.fullPath,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ReferenciaStorageProducto &&
          bucket == other.bucket &&
          fullPath == other.fullPath;

  @override
  int get hashCode => Object.hash(bucket, fullPath);

  @override
  String toString() => 'ReferenciaStorageProducto($bucket/$fullPath)';
}

/// Resultado de listar una carpeta exclusiva `productos/{productoId}/` en
/// Firebase Storage sin recorrer subcarpetas inesperadas.
class ListadoCarpetaStorage {
  final List<ReferenciaStorageProducto> archivos;
  final List<String> subcarpetasInesperadas;

  const ListadoCarpetaStorage({
    this.archivos = const [],
    this.subcarpetasInesperadas = const [],
  });
}

/// Excepción estructurada para errores o resultados inciertos al eliminar un
/// producto en Firestore (antes de tocar Firebase Storage).
class ExcepcionEliminacionProducto implements Exception {
  final String mensajeUsuario;
  final bool esResultadoIncierto;

  const ExcepcionEliminacionProducto({
    required this.mensajeUsuario,
    this.esResultadoIncierto = false,
  });

  @override
  String toString() =>
      'ExcepcionEliminacionProducto(incierto=$esResultadoIncierto): $mensajeUsuario';
}

/// Resultado detallado de la eliminación definitiva de un producto y sus
/// fotografías exclusivas en Firebase Storage.
class ResultadoEliminacionProducto {
  final String productoId;
  final bool documentoEliminado;
  final List<String> fotografiasEliminadas;
  final List<String> fotografiasNoEncontradas;
  final List<String> fotografiasConservadasCompartidas;
  final List<String> fotografiasOmitidasSeguridad;
  final List<String> fotografiasFallidas;
  final List<String> subcarpetasInesperadas;
  final List<String> advertencias;

  ResultadoEliminacionProducto({
    required this.productoId,
    required this.documentoEliminado,
    List<String> fotografiasEliminadas = const [],
    List<String> fotografiasNoEncontradas = const [],
    List<String> fotografiasConservadasCompartidas = const [],
    List<String> fotografiasOmitidasSeguridad = const [],
    List<String> fotografiasFallidas = const [],
    List<String> subcarpetasInesperadas = const [],
    List<String> advertencias = const [],
  }) : fotografiasEliminadas = List<String>.unmodifiable(fotografiasEliminadas),
       fotografiasNoEncontradas = List<String>.unmodifiable(
         fotografiasNoEncontradas,
       ),
       fotografiasConservadasCompartidas = List<String>.unmodifiable(
         fotografiasConservadasCompartidas,
       ),
       fotografiasOmitidasSeguridad = List<String>.unmodifiable(
         fotografiasOmitidasSeguridad,
       ),
       fotografiasFallidas = List<String>.unmodifiable(fotografiasFallidas),
       subcarpetasInesperadas = List<String>.unmodifiable(
         subcarpetasInesperadas,
       ),
       advertencias = List<String>.unmodifiable(advertencias);

  /// `true` únicamente cuando el documento fue eliminado y no quedaron
  /// fotografías fallidas, omitidas por seguridad, subcarpetas inesperadas ni
  /// advertencias de limpieza pendiente.
  bool get limpiezaCompleta =>
      documentoEliminado &&
      fotografiasFallidas.isEmpty &&
      fotografiasOmitidasSeguridad.isEmpty &&
      subcarpetasInesperadas.isEmpty &&
      advertencias.isEmpty;

  /// `true` cuando el documento fue eliminado pero quedó algún pendiente o
  /// limitación durante la limpieza en Storage.
  bool get tieneLimpiezaPendiente => documentoEliminado && !limpiezaCompleta;
}

/// Resultado detallado de la limpieza definitiva de fotografías anteriores
/// retiradas o reemplazadas durante la edición de un producto.
class ResultadoLimpiezaFotografiasEdicion {
  final String productoId;
  final List<String> fotografiasEliminadas;
  final List<String> fotografiasNoEncontradas;
  final List<String> fotografiasConservadasCompartidas;
  final List<String> fotografiasOmitidasSeguridad;
  final List<String> fotografiasFallidas;
  final List<String> advertencias;

  ResultadoLimpiezaFotografiasEdicion({
    required this.productoId,
    List<String> fotografiasEliminadas = const [],
    List<String> fotografiasNoEncontradas = const [],
    List<String> fotografiasConservadasCompartidas = const [],
    List<String> fotografiasOmitidasSeguridad = const [],
    List<String> fotografiasFallidas = const [],
    List<String> advertencias = const [],
  }) : fotografiasEliminadas = List<String>.unmodifiable(fotografiasEliminadas),
       fotografiasNoEncontradas = List<String>.unmodifiable(
         fotografiasNoEncontradas,
       ),
       fotografiasConservadasCompartidas = List<String>.unmodifiable(
         fotografiasConservadasCompartidas,
       ),
       fotografiasOmitidasSeguridad = List<String>.unmodifiable(
         fotografiasOmitidasSeguridad,
       ),
       fotografiasFallidas = List<String>.unmodifiable(fotografiasFallidas),
       advertencias = List<String>.unmodifiable(advertencias);

  /// `true` cuando no quedaron fotografías fallidas, omitidas por seguridad ni
  /// advertencias. Conservar archivos legítimamente compartidos o tolerar
  /// `object-not-found` no se considera fallo.
  bool get limpiezaCompleta =>
      fotografiasFallidas.isEmpty &&
      fotografiasOmitidasSeguridad.isEmpty &&
      advertencias.isEmpty;

  bool get tieneLimpiezaIncompleta => !limpiezaCompleta;
}

/// Dependencias inyectables para [ProductoController.eliminarProducto],
/// permitiendo pruebas unitarias completas sin acceder a Firebase real.
class EliminacionProductoDependencias {
  final Future<LecturaProductoServidor> Function(String id)
  obtenerProductoServidor;
  final Future<List<Producto>> Function() obtenerTodosLosProductosServidor;
  final Future<void> Function(String id) eliminarDocumentoFirestore;
  final String Function() obtenerBucketEsperado;
  final ReferenciaStorageProducto Function(String url)
  resolverReferenciaDesdeUrl;
  final Future<ListadoCarpetaStorage> Function(String prefijoCarpeta)
  listarCarpetaProducto;
  final Future<void> Function(ReferenciaStorageProducto ref)
  eliminarArchivoStorage;

  const EliminacionProductoDependencias({
    required this.obtenerProductoServidor,
    required this.obtenerTodosLosProductosServidor,
    required this.eliminarDocumentoFirestore,
    required this.obtenerBucketEsperado,
    required this.resolverReferenciaDesdeUrl,
    required this.listarCarpetaProducto,
    required this.eliminarArchivoStorage,
  });
}

class ProductoController {
  static final _firestore = FirebaseFirestore.instance;
  static final _storage = FirebaseStorage.instance;

  static const String collection = 'productos';
  static final Set<String> _eliminacionesEnCurso = <String>{};

  static bool estaEliminandoProducto(String id) =>
      _eliminacionesEnCurso.contains(id.trim());

  static Future<void> guardarProducto(Producto producto) async {
    await _firestore
        .collection(collection)
        .doc(producto.id)
        .set(producto.toMap());
  }

  /// Lee el documento de un producto directamente desde el servidor
  /// (`Source.server`). Propaga cualquier error de lectura sin convertirlo en
  /// documento inexistente.
  static Future<LecturaProductoServidor> obtenerProductoServidor(
    String id, {
    FirebaseFirestore? firestore,
  }) async {
    final idLimpio = id.trim();
    if (idLimpio.isEmpty) {
      throw ArgumentError.value(
        id,
        'id',
        'El identificador del producto no puede estar vacío.',
      );
    }

    final db = firestore ?? _firestore;
    final snapshot = await db
        .collection(collection)
        .doc(idLimpio)
        .get(const GetOptions(source: Source.server));

    final data = snapshot.data();
    final existe = snapshot.exists && data != null;
    final producto = existe
        ? Producto.fromMap({'id': snapshot.id, ...data})
        : null;

    return LecturaProductoServidor(
      producto: producto,
      existe: existe,
      tieneEscriturasPendientes: snapshot.metadata.hasPendingWrites,
      provieneDeCache: snapshot.metadata.isFromCache,
    );
  }

  static Future<List<Producto>> cargarProductos() async {
    final snapshot = await _firestore.collection(collection).get();

    return snapshot.docs.map((doc) {
      return Producto.fromMap({'id': doc.id, ...doc.data()});
    }).toList();
  }

  static bool _esIdProductoValido(String id) {
    if (id.isEmpty) return false;
    if (id == '.' || id == '..') return false;
    if (id.contains('/') || id.contains('\\') || id.contains('..')) {
      return false;
    }
    if (id.contains('\x00')) return false;
    return true;
  }

  /// Valida que [ref] pertenezca al [bucketEsperado], resida dentro de
  /// `productos/`, no contenga segmentos peligrosos y pertenezca exclusivamente
  /// al producto [productoId] (o sea una ruta legada exacta `productos/<archivo>`
  /// cuando [permitirRutaLegadaRaiz] es `true`).
  static bool _esReferenciaValidaParaProducto({
    required ReferenciaStorageProducto ref,
    required String bucketEsperado,
    required String productoId,
    required bool permitirRutaLegadaRaiz,
  }) {
    if (bucketEsperado.isEmpty || ref.bucket != bucketEsperado) {
      return false;
    }

    final ruta = ref.fullPath;
    if (!ruta.startsWith('productos/') ||
        ruta.length <= 'productos/'.length ||
        ruta.contains('\\') ||
        ruta.contains('\x00')) {
      return false;
    }

    final segmentos = ruta.split('/');
    if (segmentos.any((s) => s.isEmpty || s == '.' || s == '..')) {
      return false;
    }

    // Ruta antigua: productos/<archivo> (solo válida si vino referenciada en el documento).
    if (segmentos.length == 2) {
      return permitirRutaLegadaRaiz;
    }

    // Ruta nueva: productos/<productoId>/<archivo> (nunca carpetas de otros productos).
    return segmentos[1] == productoId;
  }

  static EliminacionProductoDependencias _dependenciasPorDefecto() {
    return EliminacionProductoDependencias(
      obtenerProductoServidor: (id) => obtenerProductoServidor(id),
      obtenerTodosLosProductosServidor: () async {
        final snapshot = await _firestore
            .collection(collection)
            .get(const GetOptions(source: Source.server));
        if (snapshot.metadata.isFromCache ||
            snapshot.metadata.hasPendingWrites) {
          throw StateError(
            'La lectura de productos no proviene de una confirmación limpia del servidor.',
          );
        }
        return snapshot.docs
            .map((doc) => Producto.fromMap({'id': doc.id, ...doc.data()}))
            .toList();
      },
      eliminarDocumentoFirestore: (id) =>
          _firestore.collection(collection).doc(id).delete(),
      obtenerBucketEsperado: () => _storage.ref().bucket,
      resolverReferenciaDesdeUrl: (url) {
        final ref = _storage.refFromURL(url);
        return ReferenciaStorageProducto(
          bucket: ref.bucket,
          fullPath: ref.fullPath,
        );
      },
      listarCarpetaProducto: (prefijoCarpeta) async {
        final result = await _storage.ref().child(prefijoCarpeta).listAll();
        return ListadoCarpetaStorage(
          archivos: result.items
              .map(
                (item) => ReferenciaStorageProducto(
                  bucket: item.bucket,
                  fullPath: item.fullPath,
                ),
              )
              .toList(),
          subcarpetasInesperadas: result.prefixes
              .map((prefix) => prefix.fullPath)
              .toList(),
        );
      },
      eliminarArchivoStorage: (ref) =>
          _storage.ref().child(ref.fullPath).delete(),
    );
  }

  /// Elimina definitivamente el producto [id] en Firestore y todas las
  /// fotografías en Firebase Storage que le pertenezcan exclusivamente
  /// (principal, adicionales y archivos previos dentro de `productos/{id}/`).
  ///
  /// Orden seguro:
  /// 1. Valida el identificador y bloquea eliminaciones simultáneas del mismo ID.
  /// 2. Lee el producto y los demás productos desde el servidor (`Source.server`).
  /// 3. Prepara, valida y deduplica las referencias de Storage antes de borrar.
  /// 4. Elimina el documento en Firestore; si falla o queda incierto, no toca
  ///    Storage y lanza [ExcepcionEliminacionProducto].
  /// 5. Elimina las fotografías seguras una por una tolerando `object-not-found`
  ///    y reportando fallos parciales en [ResultadoEliminacionProducto].
  static Future<ResultadoEliminacionProducto> eliminarProducto(
    String id, {
    EliminacionProductoDependencias? dependencias,
  }) async {
    final idLimpio = id.trim();
    if (!_esIdProductoValido(idLimpio)) {
      throw ArgumentError.value(
        id,
        'id',
        'El identificador del producto no es válido para eliminación.',
      );
    }

    if (!_eliminacionesEnCurso.add(idLimpio)) {
      throw StateError(
        'Ya existe una eliminación en curso para el producto $idLimpio.',
      );
    }

    final deps = dependencias ?? _dependenciasPorDefecto();

    try {
      // 1. Leer el documento actualizado directamente desde el servidor.
      final LecturaProductoServidor lecturaObjetivo;
      try {
        lecturaObjetivo = await deps.obtenerProductoServidor(idLimpio);
      } catch (e) {
        throw const ExcepcionEliminacionProducto(
          mensajeUsuario:
              'No se pudo consultar el producto en el servidor. No se eliminó ningún dato.',
        );
      }

      if (lecturaObjetivo.provieneDeCache) {
        throw const ExcepcionEliminacionProducto(
          mensajeUsuario:
              'No se obtuvo una lectura directa desde el servidor. Verifica tu conexión e intenta nuevamente.',
        );
      }

      if (!lecturaObjetivo.existe || lecturaObjetivo.producto == null) {
        return ResultadoEliminacionProducto(
          productoId: idLimpio,
          documentoEliminado: false,
          advertencias: const [
            'El producto ya no existe en el servidor; no se realizaron eliminaciones.',
          ],
        );
      }

      final productoObjetivo = lecturaObjetivo.producto!;
      final bucketEsperado = deps.obtenerBucketEsperado().trim();

      final candidatas = <ReferenciaStorageProducto>{};
      final omitidasSeguridad = <String>[];
      final subcarpetasInesperadas = <String>[];
      final advertencias = <String>[];

      // 2a. Recopilar y validar URLs del documento (principal + adicionales).
      for (final url in productoObjetivo.todasLasImagenes) {
        try {
          final ref = deps.resolverReferenciaDesdeUrl(url);
          final esValida = _esReferenciaValidaParaProducto(
            ref: ref,
            bucketEsperado: bucketEsperado,
            productoId: idLimpio,
            permitirRutaLegadaRaiz: true,
          );
          if (esValida) {
            candidatas.add(ref);
          } else {
            omitidasSeguridad.add(ref.fullPath);
            advertencias.add(
              'Se omitió una referencia fuera del bucket o carpeta permitida (${ref.fullPath}).',
            );
          }
        } catch (_) {
          omitidasSeguridad.add('url-no-resoluble');
          advertencias.add(
            'Se omitió una URL de fotografía que no pudo resolverse en Firebase Storage.',
          );
        }
      }

      // 2b. Listar únicamente la carpeta exclusiva `productos/{productoId}`.
      try {
        final listado = await deps.listarCarpetaProducto('productos/$idLimpio');
        for (final subcarpeta in listado.subcarpetasInesperadas) {
          subcarpetasInesperadas.add(subcarpeta);
          advertencias.add(
            'Se detectó una subcarpeta inesperada ($subcarpeta); no se recorrió automáticamente.',
          );
        }
        for (final archivo in listado.archivos) {
          final esValida = _esReferenciaValidaParaProducto(
            ref: archivo,
            bucketEsperado: bucketEsperado,
            productoId: idLimpio,
            permitirRutaLegadaRaiz: false,
          );
          if (esValida) {
            candidatas.add(archivo);
          } else {
            omitidasSeguridad.add(archivo.fullPath);
            advertencias.add(
              'Se omitió un archivo fuera de la carpeta exclusiva del producto (${archivo.fullPath}).',
            );
          }
        }
      } on FirebaseException catch (e) {
        if (e.code != 'object-not-found') {
          advertencias.add(
            'No se pudo listar la carpeta exclusiva del producto en Storage (${e.code}).',
          );
        }
      } catch (_) {
        advertencias.add(
          'No se pudo listar la carpeta exclusiva del producto en Storage.',
        );
      }

      // 3. Verificar fotografías compartidas consultando todos los productos en servidor.
      final conservadasCompartidas = <String>[];
      final segurasParaEliminar = <ReferenciaStorageProducto>[];

      if (candidatas.isNotEmpty) {
        try {
          final todosLosProductos =
              await deps.obtenerTodosLosProductosServidor();
          final referenciasOtrosProductos = <ReferenciaStorageProducto>{};
          var hayReferenciaAmbigua = false;

          for (final otro in todosLosProductos) {
            if (otro.id == idLimpio) continue;
            for (final otraUrl in otro.todasLasImagenes) {
              try {
                referenciasOtrosProductos.add(
                  deps.resolverReferenciaDesdeUrl(otraUrl),
                );
              } catch (_) {
                hayReferenciaAmbigua = true;
              }
            }
          }

          if (hayReferenciaAmbigua) {
            for (final candidata in candidatas) {
              if (referenciasOtrosProductos.contains(candidata)) {
                conservadasCompartidas.add(candidata.fullPath);
              } else {
                omitidasSeguridad.add(candidata.fullPath);
              }
            }
            advertencias.add(
              'Se detectó una referencia ambigua en otro producto; se omitió la eliminación en Storage por seguridad.',
            );
          } else {
            for (final candidata in candidatas) {
              if (referenciasOtrosProductos.contains(candidata)) {
                conservadasCompartidas.add(candidata.fullPath);
              } else {
                segurasParaEliminar.add(candidata);
              }
            }
          }
        } catch (_) {
          for (final candidata in candidatas) {
            omitidasSeguridad.add(candidata.fullPath);
          }
          advertencias.add(
            'No se pudo verificar si otros productos comparten fotografías; se omitió la limpieza en Storage por seguridad.',
          );
        }
      }

      // 4. Eliminar primero el documento en Firestore. Si falla o es incierto,
      //    NO se elimina ninguna fotografía en Storage.
      try {
        await deps.eliminarDocumentoFirestore(idLimpio);
      } catch (_) {
        var esIncierto = true;
        try {
          final verificacion = await deps.obtenerProductoServidor(idLimpio);
          if (!verificacion.provieneDeCache && verificacion.existe) {
            esIncierto = false;
          }
        } catch (_) {
          esIncierto = true;
        }

        if (esIncierto) {
          throw const ExcepcionEliminacionProducto(
            mensajeUsuario:
                'No se pudo confirmar si el producto se eliminó en el servidor. No se eliminaron fotografías; recarga la lista para verificar.',
            esResultadoIncierto: true,
          );
        }

        throw const ExcepcionEliminacionProducto(
          mensajeUsuario:
              'No se pudo eliminar el producto en el servidor. Sus fotografías se conservaron intactas.',
          esResultadoIncierto: false,
        );
      }

      // 5. Eliminar en Storage únicamente tras confirmar Firestore.
      final eliminadas = <String>[];
      final noEncontradas = <String>[];
      final fallidas = <String>[];

      for (final ref in segurasParaEliminar) {
        try {
          await deps.eliminarArchivoStorage(ref);
          eliminadas.add(ref.fullPath);
        } on FirebaseException catch (e) {
          if (e.code == 'object-not-found') {
            noEncontradas.add(ref.fullPath);
          } else {
            fallidas.add(ref.fullPath);
            debugPrint(
              'Advertencia: el producto $idLimpio se eliminó de Firestore, pero falló la limpieza de ${ref.fullPath} en Storage: [${e.code}]',
            );
          }
        } catch (_) {
          fallidas.add(ref.fullPath);
          debugPrint(
            'Advertencia: el producto $idLimpio se eliminó de Firestore, pero ocurrió un error al limpiar ${ref.fullPath} en Storage.',
          );
        }
      }

      return ResultadoEliminacionProducto(
        productoId: idLimpio,
        documentoEliminado: true,
        fotografiasEliminadas: eliminadas,
        fotografiasNoEncontradas: noEncontradas,
        fotografiasConservadasCompartidas: conservadasCompartidas,
        fotografiasOmitidasSeguridad: omitidasSeguridad,
        fotografiasFallidas: fallidas,
        subcarpetasInesperadas: subcarpetasInesperadas,
        advertencias: advertencias,
      );
    } finally {
      _eliminacionesEnCurso.remove(idLimpio);
    }
  }

  /// Elimina definitivamente de Firebase Storage las fotografías anteriores que
  /// fueron retiradas o reemplazadas entre [productoOriginal] y
  /// [productoGuardado], únicamente después de confirmar la escritura en
  /// Firestore.
  ///
  /// Compara siempre `todasLasImagenes` (nunca `imagenesVisibles`), resuelve la
  /// identidad física por `(bucket, fullPath)`, reconfirma desde `Source.server`
  /// que ni el producto actual ni ningún otro producto referencien los archivos
  /// y nunca lista ni borra carpetas completas.
  ///
  /// Nota de concurrencia: Firestore y Firebase Storage no ofrecen atomicidad
  /// distribuida; existe una ventana mínima entre la lectura `Source.server` y
  /// `delete()` en Storage.
  static Future<ResultadoLimpiezaFotografiasEdicion>
  limpiarFotografiasRetiradasEdicion({
    required Producto productoOriginal,
    required Producto productoGuardado,
    EliminacionProductoDependencias? dependencias,
  }) async {
    final idOriginal = productoOriginal.id.trim();
    final idGuardado = productoGuardado.id.trim();
    if (!_esIdProductoValido(idOriginal) || idOriginal != idGuardado) {
      throw ArgumentError(
        'Los productos original y guardado deben compartir un identificador válido.',
      );
    }

    // Comprobación rápida sobre el conjunto completo de URLs almacenadas.
    // Cambios exclusivos de texto, precio, categorías o visibilidad retornan
    // sin consultas adicionales ni operaciones en Storage.
    final urlsOriginales = productoOriginal.todasLasImagenes.toSet();
    final urlsGuardadas = productoGuardado.todasLasImagenes.toSet();
    if (urlsOriginales.difference(urlsGuardadas).isEmpty) {
      return ResultadoLimpiezaFotografiasEdicion(productoId: idOriginal);
    }

    final deps = dependencias ?? _dependenciasPorDefecto();
    final bucketEsperado = deps.obtenerBucketEsperado().trim();
    final omitidasSeguridad = <String>[];
    final advertencias = <String>[];

    // 1. Resolver identidad física de las fotografías conservadas.
    final refsGuardadas = <ReferenciaStorageProducto>{};
    var guardadasAmbiguas = false;
    for (final url in productoGuardado.todasLasImagenes) {
      try {
        refsGuardadas.add(deps.resolverReferenciaDesdeUrl(url));
      } catch (_) {
        guardadasAmbiguas = true;
      }
    }

    // 2. Resolver identidad física de las fotografías originales y filtrar candidatas.
    final candidatas = <ReferenciaStorageProducto>{};
    for (final url in productoOriginal.todasLasImagenes) {
      try {
        final ref = deps.resolverReferenciaDesdeUrl(url);
        if (refsGuardadas.contains(ref)) {
          continue;
        }
        final esValida = _esReferenciaValidaParaProducto(
          ref: ref,
          bucketEsperado: bucketEsperado,
          productoId: idOriginal,
          permitirRutaLegadaRaiz: true,
        );
        if (esValida) {
          candidatas.add(ref);
        } else {
          omitidasSeguridad.add(ref.fullPath);
          advertencias.add(
            'Se omitió una referencia fuera del bucket o carpeta permitida (${ref.fullPath}).',
          );
        }
      } catch (_) {
        omitidasSeguridad.add('url-no-resoluble');
        advertencias.add(
          'Se omitió una URL anterior que no pudo resolverse en Firebase Storage.',
        );
      }
    }

    if (candidatas.isEmpty) {
      return ResultadoLimpiezaFotografiasEdicion(
        productoId: idOriginal,
        fotografiasOmitidasSeguridad: omitidasSeguridad,
        advertencias: advertencias,
      );
    }

    if (guardadasAmbiguas) {
      for (final ref in candidatas) {
        omitidasSeguridad.add(ref.fullPath);
      }
      advertencias.add(
        'No se pudieron resolver todas las fotografías conservadas; se omitió la limpieza por seguridad.',
      );
      return ResultadoLimpiezaFotografiasEdicion(
        productoId: idOriginal,
        fotografiasOmitidasSeguridad: omitidasSeguridad,
        advertencias: advertencias,
      );
    }

    final conservadasCompartidas = <String>[];
    final candidatasTrasProductoActual = <ReferenciaStorageProducto>[];

    // 3. Reconfirmar el producto actual desde Source.server (sin caché ni escrituras pendientes).
    try {
      final lecturaActual = await deps.obtenerProductoServidor(idOriginal);
      if (!lecturaActual.esConfirmacionConfiable ||
          lecturaActual.producto == null ||
          lecturaActual.producto!.id.trim() != idOriginal) {
        for (final ref in candidatas) {
          omitidasSeguridad.add(ref.fullPath);
        }
        advertencias.add(
          'No se obtuvo una lectura confiable del producto en el servidor; se omitió la limpieza en Storage.',
        );
        return ResultadoLimpiezaFotografiasEdicion(
          productoId: idOriginal,
          fotografiasOmitidasSeguridad: omitidasSeguridad,
          advertencias: advertencias,
        );
      }

      final refsActualesServidor = <ReferenciaStorageProducto>{};
      var actualAmbiguo = false;
      for (final url in lecturaActual.producto!.todasLasImagenes) {
        try {
          refsActualesServidor.add(deps.resolverReferenciaDesdeUrl(url));
        } catch (_) {
          actualAmbiguo = true;
        }
      }

      if (actualAmbiguo) {
        for (final ref in candidatas) {
          if (refsActualesServidor.contains(ref)) {
            conservadasCompartidas.add(ref.fullPath);
          } else {
            omitidasSeguridad.add(ref.fullPath);
          }
        }
        advertencias.add(
          'El producto actual en el servidor contiene una referencia ambigua; se omitió la limpieza por seguridad.',
        );
        return ResultadoLimpiezaFotografiasEdicion(
          productoId: idOriginal,
          fotografiasConservadasCompartidas: conservadasCompartidas,
          fotografiasOmitidasSeguridad: omitidasSeguridad,
          advertencias: advertencias,
        );
      }

      for (final ref in candidatas) {
        if (refsActualesServidor.contains(ref)) {
          conservadasCompartidas.add(ref.fullPath);
        } else {
          candidatasTrasProductoActual.add(ref);
        }
      }
    } catch (_) {
      for (final ref in candidatas) {
        omitidasSeguridad.add(ref.fullPath);
      }
      advertencias.add(
        'No se pudo verificar el estado actual del producto en el servidor; se omitió la limpieza por seguridad.',
      );
      return ResultadoLimpiezaFotografiasEdicion(
        productoId: idOriginal,
        fotografiasOmitidasSeguridad: omitidasSeguridad,
        advertencias: advertencias,
      );
    }

    if (candidatasTrasProductoActual.isEmpty) {
      return ResultadoLimpiezaFotografiasEdicion(
        productoId: idOriginal,
        fotografiasConservadasCompartidas: conservadasCompartidas,
        fotografiasOmitidasSeguridad: omitidasSeguridad,
        advertencias: advertencias,
      );
    }

    // 4. Verificar en toda la colección desde servidor (incluyendo nuevamente
    //    el producto actual para reducir la ventana de concurrencia).
    final segurasParaEliminar = <ReferenciaStorageProducto>[];
    try {
      final todosLosProductos = await deps.obtenerTodosLosProductosServidor();
      final refsEnColeccion = <ReferenciaStorageProducto>{};
      var hayAmbiguaEnColeccion = false;

      for (final prod in todosLosProductos) {
        for (final otraUrl in prod.todasLasImagenes) {
          try {
            refsEnColeccion.add(deps.resolverReferenciaDesdeUrl(otraUrl));
          } catch (_) {
            hayAmbiguaEnColeccion = true;
          }
        }
      }

      if (hayAmbiguaEnColeccion) {
        for (final ref in candidatasTrasProductoActual) {
          if (refsEnColeccion.contains(ref)) {
            conservadasCompartidas.add(ref.fullPath);
          } else {
            omitidasSeguridad.add(ref.fullPath);
          }
        }
        advertencias.add(
          'Se detectó una referencia ambigua al verificar la colección de productos; se omitió la limpieza en Storage por seguridad.',
        );
      } else {
        for (final ref in candidatasTrasProductoActual) {
          if (refsEnColeccion.contains(ref)) {
            conservadasCompartidas.add(ref.fullPath);
          } else {
            segurasParaEliminar.add(ref);
          }
        }
      }
    } catch (_) {
      for (final ref in candidatasTrasProductoActual) {
        omitidasSeguridad.add(ref.fullPath);
      }
      advertencias.add(
        'No se pudo verificar si otros productos comparten fotografías; se omitió la limpieza por seguridad.',
      );
    }

    // 5. Eliminar individualmente las referencias seguras.
    final eliminadas = <String>[];
    final noEncontradas = <String>[];
    final fallidas = <String>[];

    for (final ref in segurasParaEliminar) {
      try {
        await deps.eliminarArchivoStorage(ref);
        eliminadas.add(ref.fullPath);
      } on FirebaseException catch (e) {
        if (e.code == 'object-not-found') {
          noEncontradas.add(ref.fullPath);
        } else {
          fallidas.add(ref.fullPath);
          debugPrint(
            'Advertencia: producto $idOriginal guardado, pero falló la limpieza de ${ref.fullPath} en Storage: [${e.code}]',
          );
        }
      } catch (_) {
        fallidas.add(ref.fullPath);
        debugPrint(
          'Advertencia: producto $idOriginal guardado, pero ocurrió un error al limpiar ${ref.fullPath} en Storage.',
        );
      }
    }

    return ResultadoLimpiezaFotografiasEdicion(
      productoId: idOriginal,
      fotografiasEliminadas: eliminadas,
      fotografiasNoEncontradas: noEncontradas,
      fotografiasConservadasCompartidas: conservadasCompartidas,
      fotografiasOmitidasSeguridad: omitidasSeguridad,
      fotografiasFallidas: fallidas,
      advertencias: advertencias,
    );
  }
}
