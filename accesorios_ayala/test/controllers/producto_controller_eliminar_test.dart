import 'dart:async';

import 'package:accesorios_ayala/controllers/producto_controller.dart';
import 'package:accesorios_ayala/models/producto.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_test/flutter_test.dart';

const _bucket = 'accesorios-ayala.appspot.com';

String _urlStorage(
  String fullPath, {
  String bucket = _bucket,
  String token = 'tok-1',
}) {
  final encoded = Uri.encodeComponent(fullPath);
  return 'https://firebasestorage.googleapis.com/v0/b/$bucket/o/$encoded?alt=media&token=$token';
}

ReferenciaStorageProducto _resolverUrlFake(String url) {
  final uri = Uri.parse(url);
  final segmentos = uri.pathSegments;
  // Formato: /v0/b/<bucket>/o/<encodedPath>
  if (segmentos.length < 5 || segmentos[1] != 'b' || segmentos[3] != 'o') {
    throw const FormatException('URL no válida de Storage');
  }
  final bucket = segmentos[2];
  final fullPath = Uri.decodeComponent(segmentos[4]);
  return ReferenciaStorageProducto(bucket: bucket, fullPath: fullPath);
}

EliminacionProductoDependencias _crearDeps({
  required Future<LecturaProductoServidor> Function(String id)
  obtenerProductoServidor,
  Future<List<Producto>> Function()? obtenerTodosLosProductosServidor,
  Future<void> Function(String id)? eliminarDocumentoFirestore,
  String bucket = _bucket,
  ReferenciaStorageProducto Function(String url)? resolverReferenciaDesdeUrl,
  Future<ListadoCarpetaStorage> Function(String prefijoCarpeta)?
  listarCarpetaProducto,
  Future<void> Function(ReferenciaStorageProducto ref)? eliminarArchivoStorage,
}) {
  return EliminacionProductoDependencias(
    obtenerProductoServidor: obtenerProductoServidor,
    obtenerTodosLosProductosServidor:
        obtenerTodosLosProductosServidor ?? () async => const [],
    eliminarDocumentoFirestore: eliminarDocumentoFirestore ?? (_) async {},
    obtenerBucketEsperado: () => bucket,
    resolverReferenciaDesdeUrl: resolverReferenciaDesdeUrl ?? _resolverUrlFake,
    listarCarpetaProducto:
        listarCarpetaProducto ?? (_) async => const ListadoCarpetaStorage(),
    eliminarArchivoStorage: eliminarArchivoStorage ?? (_) async {},
  );
}

void main() {
  group('ProductoController.eliminarProducto - Etapa 5B', () {
    test(
      'elimina producto con fotografía principal y 5 adicionales en el orden seguro (Firestore primero, Storage después)',
      () async {
        final eventos = <String>[];
        final rutas = List<String>.generate(
          6,
          (i) => 'productos/prod-1/foto_${i + 1}.jpg',
        );
        final producto = Producto(
          id: 'prod-1',
          nombre: 'Pulsera',
          descripcion: 'Desc',
          precio: 200,
          imageUrl: _urlStorage(rutas[0]),
          imagenesAdicionales: rutas.skip(1).map(_urlStorage).toList(),
        );

        final resultado = await ProductoController.eliminarProducto(
          'prod-1',
          dependencias: _crearDeps(
            obtenerProductoServidor: (_) async =>
                LecturaProductoServidor(producto: producto, existe: true),
            obtenerTodosLosProductosServidor: () async => [producto],
            listarCarpetaProducto: (prefijo) async {
              expect(prefijo, 'productos/prod-1');
              return ListadoCarpetaStorage(
                archivos: rutas
                    .map(
                      (r) => ReferenciaStorageProducto(
                        bucket: _bucket,
                        fullPath: r,
                      ),
                    )
                    .toList(),
              );
            },
            eliminarDocumentoFirestore: (id) async {
              eventos.add('firestore:$id');
            },
            eliminarArchivoStorage: (ref) async {
              eventos.add('storage:${ref.fullPath}');
            },
          ),
        );

        expect(resultado.documentoEliminado, isTrue);
        expect(resultado.limpiezaCompleta, isTrue);
        expect(resultado.fotografiasEliminadas, unorderedEquals(rutas));
        expect(eventos.first, 'firestore:prod-1');
        expect(eventos.length, 7);
      },
    );

    test(
      'elimina fotografías antiguas en raíz productos/ y nuevas en productos/{id}/ incluyendo archivos huérfanos previos y reporta subcarpetas inesperadas sin recorrerlas',
      () async {
        const rutaLegada = 'productos/legada_123.jpg';
        const rutaNueva = 'productos/prod-mix/actual.png';
        const rutaHuerfana = 'productos/prod-mix/anterior_reemplazada.webp';
        final eliminadas = <String>[];

        final producto = Producto(
          id: 'prod-mix',
          nombre: 'Collar',
          descripcion: 'Desc',
          precio: 300,
          imageUrl: _urlStorage(rutaLegada),
          imagenesAdicionales: [_urlStorage(rutaNueva)],
        );

        final resultado = await ProductoController.eliminarProducto(
          'prod-mix',
          dependencias: _crearDeps(
            obtenerProductoServidor: (_) async =>
                LecturaProductoServidor(producto: producto, existe: true),
            obtenerTodosLosProductosServidor: () async => [producto],
            listarCarpetaProducto: (prefijo) async {
              expect(prefijo, 'productos/prod-mix');
              return const ListadoCarpetaStorage(
                archivos: [
                  ReferenciaStorageProducto(
                    bucket: _bucket,
                    fullPath: rutaNueva,
                  ),
                  ReferenciaStorageProducto(
                    bucket: _bucket,
                    fullPath: rutaHuerfana,
                  ),
                ],
                subcarpetasInesperadas: ['productos/prod-mix/extra'],
              );
            },
            eliminarArchivoStorage: (ref) async => eliminadas.add(ref.fullPath),
          ),
        );

        expect(resultado.documentoEliminado, isTrue);
        expect(
          eliminadas,
          unorderedEquals([rutaLegada, rutaNueva, rutaHuerfana]),
        );
        expect(
          resultado.subcarpetasInesperadas,
          equals(['productos/prod-mix/extra']),
        );
        expect(resultado.limpiezaCompleta, isFalse);
        expect(resultado.tieneLimpiezaPendiente, isTrue);
      },
    );

    test(
      'protege fotografías compartidas en imageUrl o imagenesAdicionales de otros productos aunque tengan tokens distintos',
      () async {
        const compartidaPrincipal = 'productos/compartida_a.jpg';
        const compartidaAdicional = 'productos/compartida_b.png';
        const exclusiva = 'productos/prod-a/exclusiva.webp';
        final eliminadas = <String>[];

        final prodA = Producto(
          id: 'prod-a',
          nombre: 'A',
          descripcion: 'Desc',
          precio: 100,
          imageUrl: _urlStorage(compartidaPrincipal, token: 'tok-A1'),
          imagenesAdicionales: [
            _urlStorage(compartidaAdicional, token: 'tok-A2'),
            _urlStorage(exclusiva, token: 'tok-A3'),
          ],
        );
        final prodB = Producto(
          id: 'prod-b',
          nombre: 'B',
          descripcion: 'Desc',
          precio: 120,
          imageUrl: _urlStorage(compartidaPrincipal, token: 'tok-B1-DIFERENTE'),
          imagenesAdicionales: [
            _urlStorage(compartidaAdicional, token: 'tok-B2-DIFERENTE'),
          ],
        );

        final resultado = await ProductoController.eliminarProducto(
          'prod-a',
          dependencias: _crearDeps(
            obtenerProductoServidor: (_) async =>
                LecturaProductoServidor(producto: prodA, existe: true),
            obtenerTodosLosProductosServidor: () async => [prodA, prodB],
            eliminarArchivoStorage: (ref) async => eliminadas.add(ref.fullPath),
          ),
        );

        expect(resultado.documentoEliminado, isTrue);
        expect(eliminadas, equals([exclusiva]));
        expect(
          resultado.fotografiasConservadasCompartidas,
          unorderedEquals([compartidaPrincipal, compartidaAdicional]),
        );
        expect(resultado.limpiezaCompleta, isTrue);
      },
    );

    test(
      'deduplica URLs diferentes que apuntan al mismo objeto ejecutando una sola eliminación',
      () async {
        const ruta = 'productos/prod-dup/foto.jpg';
        final eliminadas = <String>[];

        final producto = Producto(
          id: 'prod-dup',
          nombre: 'Dup',
          descripcion: 'Desc',
          precio: 100,
          imageUrl: _urlStorage(ruta, token: 'tok-1'),
          imagenesAdicionales: [_urlStorage(ruta, token: 'tok-2')],
        );

        final resultado = await ProductoController.eliminarProducto(
          'prod-dup',
          dependencias: _crearDeps(
            obtenerProductoServidor: (_) async =>
                LecturaProductoServidor(producto: producto, existe: true),
            obtenerTodosLosProductosServidor: () async => [producto],
            listarCarpetaProducto: (_) async => const ListadoCarpetaStorage(
              archivos: [
                ReferenciaStorageProducto(bucket: _bucket, fullPath: ruta),
              ],
            ),
            eliminarArchivoStorage: (ref) async => eliminadas.add(ref.fullPath),
          ),
        );

        expect(resultado.limpiezaCompleta, isTrue);
        expect(eliminadas, equals([ruta]));
      },
    );

    test('elimina correctamente un producto sin fotografías', () async {
      var borradosStorage = 0;
      final producto = Producto(
        id: 'prod-sin-foto',
        nombre: 'Sin foto',
        descripcion: 'Desc',
        precio: 50,
        imageUrl: null,
      );

      final resultado = await ProductoController.eliminarProducto(
        'prod-sin-foto',
        dependencias: _crearDeps(
          obtenerProductoServidor: (_) async =>
              LecturaProductoServidor(producto: producto, existe: true),
          eliminarArchivoStorage: (_) async => borradosStorage++,
        ),
      );

      expect(resultado.documentoEliminado, isTrue);
      expect(resultado.limpiezaCompleta, isTrue);
      expect(borradosStorage, 0);
    });

    test('rechaza identificadores de producto inválidos sin tocar Firestore ni Storage', () async {
      for (final idInvalido in const ['', '   ', '../otro', 'a/b', r'a\b']) {
        await expectLater(
          ProductoController.eliminarProducto(
            idInvalido,
            dependencias: _crearDeps(
              obtenerProductoServidor: (_) async =>
                  fail('No debe consultar Firestore'),
            ),
          ),
          throwsArgumentError,
        );
      }
    });

    test(
      'omite por seguridad referencias de bucket incorrecto o carpetas de otros productos',
      () async {
        final eliminadas = <String>[];
        final producto = Producto(
          id: 'prod-seg',
          nombre: 'Seguro',
          descripcion: 'Desc',
          precio: 100,
          imageUrl: _urlStorage(
            'productos/prod-seg/propia.jpg',
            bucket: 'otro-bucket.appspot.com',
          ),
          imagenesAdicionales: [
            _urlStorage('productos/otro-producto/ajena.jpg'),
            _urlStorage('banner/imagen/portada.jpg'),
          ],
        );

        final resultado = await ProductoController.eliminarProducto(
          'prod-seg',
          dependencias: _crearDeps(
            obtenerProductoServidor: (_) async =>
                LecturaProductoServidor(producto: producto, existe: true),
            obtenerTodosLosProductosServidor: () async => [producto],
            eliminarArchivoStorage: (ref) async => eliminadas.add(ref.fullPath),
          ),
        );

        expect(resultado.documentoEliminado, isTrue);
        expect(eliminadas, isEmpty);
        expect(resultado.fotografiasOmitidasSeguridad, hasLength(3));
        expect(resultado.limpiezaCompleta, isFalse);
      },
    );

    test(
      'propaga error si falla la lectura desde servidor sin eliminar Firestore ni Storage',
      () async {
        var borradoFirestore = false;
        var borradoStorage = false;

        await expectLater(
          ProductoController.eliminarProducto(
            'prod-err-read',
            dependencias: _crearDeps(
              obtenerProductoServidor: (_) async =>
                  throw Exception('sin conexión'),
              eliminarDocumentoFirestore: (_) async => borradoFirestore = true,
              eliminarArchivoStorage: (_) async => borradoStorage = true,
            ),
          ),
          throwsA(isA<ExcepcionEliminacionProducto>()),
        );

        expect(borradoFirestore, isFalse);
        expect(borradoStorage, isFalse);
      },
    );

    test(
      'tolera fallo al listar Storage registrando advertencia y conserva limpieza de referencias verificadas',
      () async {
        const ruta = 'productos/prod-list-err/f1.jpg';
        final eliminadas = <String>[];
        final producto = Producto(
          id: 'prod-list-err',
          nombre: 'Lista',
          descripcion: 'Desc',
          precio: 90,
          imageUrl: _urlStorage(ruta),
        );

        final resultado = await ProductoController.eliminarProducto(
          'prod-list-err',
          dependencias: _crearDeps(
            obtenerProductoServidor: (_) async =>
                LecturaProductoServidor(producto: producto, existe: true),
            obtenerTodosLosProductosServidor: () async => [producto],
            listarCarpetaProducto: (_) async => throw FirebaseException(
              plugin: 'firebase_storage',
              code: 'unauthorized',
            ),
            eliminarArchivoStorage: (ref) async => eliminadas.add(ref.fullPath),
          ),
        );

        expect(resultado.documentoEliminado, isTrue);
        expect(eliminadas, equals([ruta]));
        expect(resultado.advertencias, isNotEmpty);
        expect(resultado.limpiezaCompleta, isFalse);
      },
    );

    test(
      'ante fallo confirmado o resultado incierto en Firestore NO elimina fotografías en Storage',
      () async {
        const ruta = 'productos/prod-fs/f1.jpg';
        final producto = Producto(
          id: 'prod-fs',
          nombre: 'FS',
          descripcion: 'Desc',
          precio: 150,
          imageUrl: _urlStorage(ruta),
        );
        var borradosStorage = 0;

        // Caso A: falla delete y verificación confirma que el documento aún existe.
        await expectLater(
          ProductoController.eliminarProducto(
            'prod-fs',
            dependencias: _crearDeps(
              obtenerProductoServidor: (_) async =>
                  LecturaProductoServidor(producto: producto, existe: true),
              obtenerTodosLosProductosServidor: () async => [producto],
              eliminarDocumentoFirestore: (_) async =>
                  throw Exception('permiso denegado'),
              eliminarArchivoStorage: (_) async => borradosStorage++,
            ),
          ),
          throwsA(
            isA<ExcepcionEliminacionProducto>().having(
              (e) => e.esResultadoIncierto,
              'esResultadoIncierto',
              isFalse,
            ),
          ),
        );
        expect(borradosStorage, 0);

        // Caso B: falla delete y falla también la verificación en servidor -> resultado incierto.
        var llamadasLectura = 0;
        await expectLater(
          ProductoController.eliminarProducto(
            'prod-fs',
            dependencias: _crearDeps(
              obtenerProductoServidor: (_) async {
                llamadasLectura++;
                if (llamadasLectura == 1) {
                  return LecturaProductoServidor(
                    producto: producto,
                    existe: true,
                  );
                }
                throw Exception('red caída');
              },
              obtenerTodosLosProductosServidor: () async => [producto],
              eliminarDocumentoFirestore: (_) async =>
                  throw Exception('timeout'),
              eliminarArchivoStorage: (_) async => borradosStorage++,
            ),
          ),
          throwsA(
            isA<ExcepcionEliminacionProducto>().having(
              (e) => e.esResultadoIncierto,
              'esResultadoIncierto',
              isTrue,
            ),
          ),
        );
        expect(borradosStorage, 0);
      },
    );

    test(
      'maneja fallos parciales y object-not-found en Storage conservando rutas fallidas (incluidas antiguas)',
      () async {
        const rutaOk = 'productos/prod-parcial/ok.jpg';
        const rutaNoExiste = 'productos/prod-parcial/ya_borrada.png';
        const rutaLegadaFallida = 'productos/legada_fallida.jpg';

        final producto = Producto(
          id: 'prod-parcial',
          nombre: 'Parcial',
          descripcion: 'Desc',
          precio: 200,
          imageUrl: _urlStorage(rutaLegadaFallida),
          imagenesAdicionales: [
            _urlStorage(rutaOk),
            _urlStorage(rutaNoExiste),
          ],
        );

        final resultado = await ProductoController.eliminarProducto(
          'prod-parcial',
          dependencias: _crearDeps(
            obtenerProductoServidor: (_) async =>
                LecturaProductoServidor(producto: producto, existe: true),
            obtenerTodosLosProductosServidor: () async => [producto],
            eliminarArchivoStorage: (ref) async {
              if (ref.fullPath == rutaNoExiste) {
                throw FirebaseException(
                  plugin: 'firebase_storage',
                  code: 'object-not-found',
                );
              }
              if (ref.fullPath == rutaLegadaFallida) {
                throw FirebaseException(
                  plugin: 'firebase_storage',
                  code: 'retry-limit-exceeded',
                );
              }
            },
          ),
        );

        expect(resultado.documentoEliminado, isTrue);
        expect(resultado.fotografiasEliminadas, equals([rutaOk]));
        expect(resultado.fotografiasNoEncontradas, equals([rutaNoExiste]));
        expect(resultado.fotografiasFallidas, equals([rutaLegadaFallida]));
        expect(resultado.limpiezaCompleta, isFalse);
        expect(resultado.tieneLimpiezaPendiente, isTrue);
      },
    );

    test('previene eliminaciones duplicadas simultáneas para el mismo producto', () async {
      final completer = Completer<void>();
      final producto = Producto(
        id: 'prod-dup-run',
        nombre: 'Concurrente',
        descripcion: 'Desc',
        precio: 100,
      );

      final primera = ProductoController.eliminarProducto(
        'prod-dup-run',
        dependencias: _crearDeps(
          obtenerProductoServidor: (_) async =>
              LecturaProductoServidor(producto: producto, existe: true),
          eliminarDocumentoFirestore: (_) => completer.future,
        ),
      );

      await expectLater(
        ProductoController.eliminarProducto(
          'prod-dup-run',
          dependencias: _crearDeps(
            obtenerProductoServidor: (_) async =>
                LecturaProductoServidor(producto: producto, existe: true),
          ),
        ),
        throwsStateError,
      );

      completer.complete();
      final res = await primera;
      expect(res.documentoEliminado, isTrue);
    });

    test(
      'protege de forma conservadora ante referencias ambiguas en otro producto sin eliminar archivos en Storage',
      () async {
        const ruta = 'productos/prod-amb/f1.jpg';
        var borradosStorage = 0;

        final prodA = Producto(
          id: 'prod-amb',
          nombre: 'A',
          descripcion: 'Desc',
          precio: 100,
          imageUrl: _urlStorage(ruta),
        );
        final prodConUrlRota = Producto(
          id: 'prod-otro',
          nombre: 'Otro',
          descripcion: 'Desc',
          precio: 100,
          imageUrl: 'https://externo.no-resoluble.ejemplo/foto.jpg',
        );

        final resultado = await ProductoController.eliminarProducto(
          'prod-amb',
          dependencias: _crearDeps(
            obtenerProductoServidor: (_) async =>
                LecturaProductoServidor(producto: prodA, existe: true),
            obtenerTodosLosProductosServidor: () async => [
              prodA,
              prodConUrlRota,
            ],
            eliminarArchivoStorage: (_) async => borradosStorage++,
          ),
        );

        expect(resultado.documentoEliminado, isTrue);
        expect(borradosStorage, 0);
        expect(resultado.fotografiasOmitidasSeguridad, equals([ruta]));
        expect(resultado.limpiezaCompleta, isFalse);
      },
    );

    test(
      'Etapa 5C.2: elimina fotografías ocultas del producto y protege fotografías compartidas aunque estén ocultas en otro producto',
      () async {
        const rutaPrincipalOculta = 'productos/prod-ocultas/principal.jpg';
        const rutaAdicionalOculta = 'productos/prod-ocultas/adicional.png';
        const rutaCompartidaOcultaEnOtro = 'productos/compartida_oculta.webp';
        final eliminadas = <String>[];

        final prodObjetivo = Producto(
          id: 'prod-ocultas',
          nombre: 'Objetivo',
          descripcion: 'Desc',
          precio: 200,
          imageUrl: _urlStorage(rutaPrincipalOculta),
          imagenesAdicionales: [
            _urlStorage(rutaAdicionalOculta),
            _urlStorage(rutaCompartidaOcultaEnOtro, token: 'tok-1'),
          ],
          imagenesOcultas: [
            _urlStorage(rutaPrincipalOculta),
            _urlStorage(rutaAdicionalOculta),
          ],
        );

        final otroProducto = Producto(
          id: 'prod-otro',
          nombre: 'Otro',
          descripcion: 'Desc',
          precio: 210,
          imageUrl: _urlStorage(rutaCompartidaOcultaEnOtro, token: 'tok-2'),
          imagenesOcultas: [
            _urlStorage(rutaCompartidaOcultaEnOtro, token: 'tok-2'),
          ],
        );

        final resultado = await ProductoController.eliminarProducto(
          'prod-ocultas',
          dependencias: _crearDeps(
            obtenerProductoServidor: (_) async =>
                LecturaProductoServidor(producto: prodObjetivo, existe: true),
            obtenerTodosLosProductosServidor: () async => [
              prodObjetivo,
              otroProducto,
            ],
            eliminarArchivoStorage: (ref) async => eliminadas.add(ref.fullPath),
          ),
        );

        expect(resultado.documentoEliminado, isTrue);
        expect(resultado.limpiezaCompleta, isTrue);
        expect(
          eliminadas,
          unorderedEquals([rutaPrincipalOculta, rutaAdicionalOculta]),
        );
        expect(
          resultado.fotografiasConservadasCompartidas,
          equals([rutaCompartidaOcultaEnOtro]),
        );
      },
    );
  });

  group('ProductoController.limpiarFotografiasRetiradasEdicion - Etapa 5D.2', () {
    test(
      'retira 1 o varias adicionales (incluidas ocultas) y reemplaza principal (visible u oculta) admitiendo rutas antiguas y nuevas, y deduplicando referencias',
      () async {
        const rutaLegadaPrincipal = 'productos/legada_principal.jpg';
        const rutaAd1Oculta = 'productos/p1/ad1_oculta.png';
        const rutaAd2 = 'productos/p1/ad2.webp';
        const rutaAdConservada = 'productos/p1/conservada.jpg';
        const rutaPrincipalNueva = 'productos/p1/principal_nueva.png';
        final eliminadas = <String>[];

        final original = Producto(
          id: 'p1',
          nombre: 'Pulsera',
          descripcion: 'Desc',
          precio: 200,
          imageUrl: _urlStorage(rutaLegadaPrincipal),
          imagenesAdicionales: [
            _urlStorage(rutaAd1Oculta),
            _urlStorage(rutaAd2, token: 't1'),
            _urlStorage(rutaAd2, token: 't2'),
            _urlStorage(rutaAdConservada),
          ],
          imagenesOcultas: [
            _urlStorage(rutaLegadaPrincipal),
            _urlStorage(rutaAd1Oculta),
          ],
        );

        final guardado = Producto(
          id: 'p1',
          nombre: 'Pulsera',
          descripcion: 'Desc',
          precio: 200,
          imageUrl: _urlStorage(rutaPrincipalNueva),
          imagenesAdicionales: [_urlStorage(rutaAdConservada)],
        );

        final resultado =
            await ProductoController.limpiarFotografiasRetiradasEdicion(
              productoOriginal: original,
              productoGuardado: guardado,
              dependencias: _crearDeps(
                obtenerProductoServidor: (_) async =>
                    LecturaProductoServidor(producto: guardado, existe: true),
                obtenerTodosLosProductosServidor: () async => [guardado],
                eliminarArchivoStorage: (ref) async =>
                    eliminadas.add(ref.fullPath),
              ),
            );

        expect(resultado.limpiezaCompleta, isTrue);
        expect(
          eliminadas,
          unorderedEquals([rutaLegadaPrincipal, rutaAd1Oculta, rutaAd2]),
        );
        expect(eliminadas, isNot(contains(rutaAdConservada)));
        expect(eliminadas, isNot(contains(rutaPrincipalNueva)));
      },
    );

    test(
      'cambio exclusivo de visibilidad o datos, distinto token del mismo archivo o cambio de posición ejecuta 0 eliminaciones y 0 consultas cuando las URLs no cambian',
      () async {
        const r1 = 'productos/p2/f1.jpg';
        const r2 = 'productos/p2/f2.png';
        var consultasServidor = 0;
        var borradosStorage = 0;

        final original = Producto(
          id: 'p2',
          nombre: 'Collar',
          descripcion: 'Desc',
          precio: 150,
          imageUrl: _urlStorage(r1, token: 'tok-A'),
          imagenesAdicionales: [_urlStorage(r2, token: 'tok-B')],
        );

        // 1) Solo cambio de visibilidad y nombre -> 0 consultas y 0 borrados.
        final soloVisibilidad = Producto(
          id: 'p2',
          nombre: 'Collar Editado',
          descripcion: 'Desc',
          precio: 180,
          imageUrl: _urlStorage(r1, token: 'tok-A'),
          imagenesAdicionales: [_urlStorage(r2, token: 'tok-B')],
          imagenesOcultas: [_urlStorage(r1, token: 'tok-A')],
          visibleCatalogo: false,
        );

        final resVis =
            await ProductoController.limpiarFotografiasRetiradasEdicion(
              productoOriginal: original,
              productoGuardado: soloVisibilidad,
              dependencias: _crearDeps(
                obtenerProductoServidor: (_) async {
                  consultasServidor++;
                  return LecturaProductoServidor(
                    producto: soloVisibilidad,
                    existe: true,
                  );
                },
                eliminarArchivoStorage: (_) async => borradosStorage++,
              ),
            );
        expect(resVis.limpiezaCompleta, isTrue);
        expect(consultasServidor, 0);
        expect(borradosStorage, 0);

        // 2) Mismo archivo con distinto token y reordenado a otra posición -> 0 borrados.
        final reordenadoConOtroToken = Producto(
          id: 'p2',
          nombre: 'Collar',
          descripcion: 'Desc',
          precio: 150,
          imageUrl: _urlStorage(r2, token: 'tok-B-NUEVO'),
          imagenesAdicionales: [_urlStorage(r1, token: 'tok-A-NUEVO')],
        );

        final resToken =
            await ProductoController.limpiarFotografiasRetiradasEdicion(
              productoOriginal: original,
              productoGuardado: reordenadoConOtroToken,
              dependencias: _crearDeps(
                obtenerProductoServidor: (_) async {
                  consultasServidor++;
                  return LecturaProductoServidor(
                    producto: reordenadoConOtroToken,
                    existe: true,
                  );
                },
                eliminarArchivoStorage: (_) async => borradosStorage++,
              ),
            );
        expect(resToken.limpiezaCompleta, isTrue);
        expect(consultasServidor, 0);
        expect(borradosStorage, 0);
      },
    );

    test(
      'protege bucket incorrecto, rutas ajenas, compartidas (principal o adicional oculta) y fotografías reincorporadas por edición concurrente',
      () async {
        const rutaBucketMal = 'productos/p3/mal_bucket.jpg';
        const rutaOtroProd = 'productos/otro_p/ajena.jpg';
        const rutaCompartidaPrincipal = 'productos/comp_p.jpg';
        const rutaCompartidaAdOculta = 'productos/comp_ad_oculta.png';
        const rutaReincorporada = 'productos/p3/reincorporada.webp';
        const rutaSegura = 'productos/p3/retirada_segura.jpg';
        const rutaConservada = 'productos/p3/conservada.jpg';
        final eliminadas = <String>[];

        final original = Producto(
          id: 'p3',
          nombre: 'P3',
          descripcion: 'Desc',
          precio: 100,
          imageUrl: _urlStorage(rutaConservada),
          imagenesAdicionales: [
            _urlStorage(rutaBucketMal, bucket: 'otro-bucket'),
            _urlStorage(rutaOtroProd),
            _urlStorage(rutaCompartidaPrincipal, token: 't1'),
            _urlStorage(rutaCompartidaAdOculta, token: 't2'),
            _urlStorage(rutaReincorporada),
            _urlStorage(rutaSegura),
          ],
        );

        final guardadoLocal = Producto(
          id: 'p3',
          nombre: 'P3',
          descripcion: 'Desc',
          precio: 100,
          imageUrl: _urlStorage(rutaConservada),
        );

        // En servidor otro admin reincorporó rutaReincorporada.
        final guardadoEnServidor = Producto(
          id: 'p3',
          nombre: 'P3',
          descripcion: 'Desc',
          precio: 100,
          imageUrl: _urlStorage(rutaConservada),
          imagenesAdicionales: [_urlStorage(rutaReincorporada)],
        );

        final otroProducto = Producto(
          id: 'p-otro',
          nombre: 'Otro',
          descripcion: 'Desc',
          precio: 100,
          imageUrl: _urlStorage(rutaCompartidaPrincipal, token: 't99'),
          imagenesAdicionales: [
            _urlStorage(rutaCompartidaAdOculta, token: 't88'),
          ],
          imagenesOcultas: [_urlStorage(rutaCompartidaAdOculta, token: 't88')],
        );

        final resultado =
            await ProductoController.limpiarFotografiasRetiradasEdicion(
              productoOriginal: original,
              productoGuardado: guardadoLocal,
              dependencias: _crearDeps(
                obtenerProductoServidor: (_) async => LecturaProductoServidor(
                  producto: guardadoEnServidor,
                  existe: true,
                ),
                obtenerTodosLosProductosServidor: () async => [
                  guardadoEnServidor,
                  otroProducto,
                ],
                eliminarArchivoStorage: (ref) async =>
                    eliminadas.add(ref.fullPath),
              ),
            );

        expect(eliminadas, equals([rutaSegura]));
        expect(
          resultado.fotografiasConservadasCompartidas,
          unorderedEquals([
            rutaReincorporada,
            rutaCompartidaPrincipal,
            rutaCompartidaAdOculta,
          ]),
        );
        expect(
          resultado.fotografiasOmitidasSeguridad,
          unorderedEquals([rutaBucketMal, rutaOtroProd]),
        );
      },
    );

    test(
      'rechaza caché, escrituras pendientes, lectura fallida y referencias ambiguas; tolera object-not-found y maneja fallos parciales',
      () async {
        const rutaOk = 'productos/p4/ok.jpg';
        const rutaNoExiste = 'productos/p4/no_existe.png';
        const rutaFalla = 'productos/p4/falla.webp';
        const rutaConservada = 'productos/p4/actual.jpg';

        final original = Producto(
          id: 'p4',
          nombre: 'P4',
          descripcion: 'Desc',
          precio: 100,
          imageUrl: _urlStorage(rutaConservada),
          imagenesAdicionales: [
            _urlStorage(rutaOk),
            _urlStorage(rutaNoExiste),
            _urlStorage(rutaFalla),
          ],
        );
        final guardado = Producto(
          id: 'p4',
          nombre: 'P4',
          descripcion: 'Desc',
          precio: 100,
          imageUrl: _urlStorage(rutaConservada),
        );

        // 1) Lectura con caché o escrituras pendientes -> 0 borrados.
        var borrados = 0;
        final resCache =
            await ProductoController.limpiarFotografiasRetiradasEdicion(
              productoOriginal: original,
              productoGuardado: guardado,
              dependencias: _crearDeps(
                obtenerProductoServidor: (_) async => LecturaProductoServidor(
                  producto: guardado,
                  existe: true,
                  provieneDeCache: true,
                ),
                eliminarArchivoStorage: (_) async => borrados++,
              ),
            );
        expect(borrados, 0);
        expect(resCache.tieneLimpiezaIncompleta, isTrue);

        final resPendiente =
            await ProductoController.limpiarFotografiasRetiradasEdicion(
              productoOriginal: original,
              productoGuardado: guardado,
              dependencias: _crearDeps(
                obtenerProductoServidor: (_) async => LecturaProductoServidor(
                  producto: guardado,
                  existe: true,
                  tieneEscriturasPendientes: true,
                ),
                eliminarArchivoStorage: (_) async => borrados++,
              ),
            );
        expect(borrados, 0);
        expect(resPendiente.tieneLimpiezaIncompleta, isTrue);

        // 2) Fallo de servidor y referencia ambigua en otro producto -> 0 borrados.
        final resErrServer =
            await ProductoController.limpiarFotografiasRetiradasEdicion(
              productoOriginal: original,
              productoGuardado: guardado,
              dependencias: _crearDeps(
                obtenerProductoServidor: (_) async =>
                    throw Exception('sin red'),
                eliminarArchivoStorage: (_) async => borrados++,
              ),
            );
        expect(borrados, 0);
        expect(resErrServer.tieneLimpiezaIncompleta, isTrue);

        final resAmbiguo =
            await ProductoController.limpiarFotografiasRetiradasEdicion(
              productoOriginal: original,
              productoGuardado: guardado,
              dependencias: _crearDeps(
                obtenerProductoServidor: (_) async =>
                    LecturaProductoServidor(producto: guardado, existe: true),
                obtenerTodosLosProductosServidor: () async => [
                  guardado,
                  Producto(
                    id: 'p-amb',
                    nombre: 'Amb',
                    descripcion: 'Desc',
                    precio: 10,
                    imageUrl: 'https://externa.ejemplo/sin-formato.jpg',
                  ),
                ],
                eliminarArchivoStorage: (_) async => borrados++,
              ),
            );
        expect(borrados, 0);
        expect(resAmbiguo.tieneLimpiezaIncompleta, isTrue);

        // 3) Fallo parcial + object-not-found.
        final resParcial =
            await ProductoController.limpiarFotografiasRetiradasEdicion(
              productoOriginal: original,
              productoGuardado: guardado,
              dependencias: _crearDeps(
                obtenerProductoServidor: (_) async =>
                    LecturaProductoServidor(producto: guardado, existe: true),
                obtenerTodosLosProductosServidor: () async => [guardado],
                eliminarArchivoStorage: (ref) async {
                  if (ref.fullPath == rutaNoExiste) {
                    throw FirebaseException(
                      plugin: 'firebase_storage',
                      code: 'object-not-found',
                    );
                  }
                  if (ref.fullPath == rutaFalla) {
                    throw FirebaseException(
                      plugin: 'firebase_storage',
                      code: 'retry-limit-exceeded',
                    );
                  }
                },
              ),
            );

        expect(resParcial.fotografiasEliminadas, equals([rutaOk]));
        expect(resParcial.fotografiasNoEncontradas, equals([rutaNoExiste]));
        expect(resParcial.fotografiasFallidas, equals([rutaFalla]));
        expect(resParcial.tieneLimpiezaIncompleta, isTrue);
      },
    );
  });
}
