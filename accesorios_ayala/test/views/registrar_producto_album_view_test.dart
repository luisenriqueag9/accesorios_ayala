import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:accesorios_ayala/models/categoria.dart';
import 'package:accesorios_ayala/models/producto.dart';
import 'package:accesorios_ayala/views/registrar_producto_view.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';

// Imágenes reales mínimas de 1x1 píxel para validar cabecera y decodificación.
final Uint8List _pngValido = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

final Uint8List _jpegValido = base64Decode(
  '/9j/4AAQSkZJRgABAQEASABIAAD/2wBDAAMCAgMCAgMDAwMEAwMEBQgFBQQEBQoHBwYIDAoMDAsKCwsNDhIQDQ4RDgsLEBYQERMUFRUVDA8XGBYUGBIUFRT/wAALCAABAAEBAREA/8QAFAABAAAAAAAAAAAAAAAAAAAACf/EABQQAQAAAAAAAAAAAAAAAAAAAAD/2gAIAQEAAD8AKp//2Q==',
);

final Uint8List _webpValido = base64Decode(
  'UklGRhoAAABXRUJQVlA4TA0AAAAvAAAAEAcQERGIiP4HAA==',
);

final Uint8List _gifNoPermitido = Uint8List.fromList(
  utf8.encode('GIF89a\x01\x00\x01\x00\x80\x00\x00\x00\x00\x00\xff\xff\xff!\xf9\x04\x01\x00\x00\x00\x00,\x00\x00\x00\x00\x01\x00\x01\x00\x00\x02\x02D\x01\x00;'),
);

final Uint8List _pngCorrupto = Uint8List.fromList(<int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
  0x00, 0x01, 0x02, 0x03, 0x04, 0x05,
]);

// Cabecera JPEG válida (SOI + APP0) seguida de datos truncados/corruptos.
final Uint8List _jpegCorrupto = Uint8List.fromList(<int>[
  0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, 0x4A, 0x46,
  0x49, 0x46, 0x00, 0x01, 0x01, 0x00, 0x00, 0x01,
  0x00, 0x01, 0x00, 0x00, 0xFF, 0xDA, 0x00, 0x02,
]);

class _XFileConErrorLectura extends XFile {
  _XFileConErrorLectura() : super('');

  @override
  Future<int> length() async => 100;

  @override
  Future<Uint8List> readAsBytes() async {
    throw Exception('error simulado de lectura');
  }
}

XFile _xFileDeBytes(
  Uint8List bytes, {
  String name = 'foto.jpg',
  String? mimeType,
}) {
  return XFile.fromData(bytes, name: name, mimeType: mimeType);
}

Producto _productoBase({List<String> imagenesAdicionales = const []}) {
  return Producto(
    id: 'prod-album-1',
    nombre: 'Pulsera Trenzada',
    descripcion: 'Disponible en varios colores',
    precio: 220.0,
    imageUrl: 'https://ejemplo.com/principal.jpg',
    imagenesAdicionales: imagenesAdicionales,
    visibleCatalogo: true,
    categoriaIds: const ['cat-1'],
  );
}

class _ArnesAlbum {
  final List<Producto> guardados = <Producto>[];
  final List<({String extension, String contentType, int bytesLength})>
  subidasPrincipal =
      <({String extension, String contentType, int bytesLength})>[];
  int llamadasPickSingle = 0;
  int llamadasPickMulti = 0;
  ({double? maxWidth, double? maxHeight, int? imageQuality})? ultimoPickSingle;
  ({double? maxWidth, double? maxHeight, int? imageQuality, int? limit})?
  ultimoPickMulti;
}

Future<({_ArnesAlbum arnes, RegistrarProductoViewState state})> _montarFormulario(
  WidgetTester tester, {
  Producto? producto,
  bool? mostrarInterfazAlbumExperimental,
  Size tamanoPantalla = const Size(1200, 2400),
  VoidCallback? onCancelar,
  Future<XFile?> Function()? onPickSingle,
  Future<List<XFile>> Function()? onPickMulti,
  Future<void> Function({
    required String ruta,
    required Uint8List bytes,
    required String contentType,
  })?
  onSubirBytesStorageConRuta,
  Future<String> Function(String ruta)? onObtenerUrlStoragePorRuta,
  Future<void> Function(String ruta)? onEliminarRutaStorage,
}) async {
  tester.view.physicalSize = tamanoPantalla;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final arnes = _ArnesAlbum();

  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: RegistrarProductoView(
            key: UniqueKey(),
            producto: producto,
            integrado: true,
            onGuardado: () {},
            onCancelar: onCancelar,
            mostrarInterfazAlbumExperimental: mostrarInterfazAlbumExperimental,
            cargarCategorias: () async => <Categoria>[
              Categoria(id: 'cat-1', nombre: 'Pulseras', orden: 1),
            ],
            guardarProducto: (p) async => arnes.guardados.add(p),
            seleccionarImagenPrincipal: ({maxWidth, maxHeight, imageQuality}) {
              arnes.llamadasPickSingle++;
              arnes.ultimoPickSingle = (
                maxWidth: maxWidth,
                maxHeight: maxHeight,
                imageQuality: imageQuality,
              );
              return onPickSingle?.call() ?? Future<XFile?>.value(null);
            },
            seleccionarImagenesMultiples:
                ({maxWidth, maxHeight, imageQuality, limit}) {
                  arnes.llamadasPickMulti++;
                  arnes.ultimoPickMulti = (
                    maxWidth: maxWidth,
                    maxHeight: maxHeight,
                    imageQuality: imageQuality,
                    limit: limit,
                  );
                  return onPickMulti?.call() ??
                      Future<List<XFile>>.value(const <XFile>[]);
                },
            subirImagenPrincipal:
                (bytes, {required extension, required contentType}) async {
                  arnes.subidasPrincipal.add((
                    extension: extension,
                    contentType: contentType,
                    bytesLength: bytes.lengthInBytes,
                  ));
                  return 'https://ejemplo.com/nueva-principal.$extension';
                },
            subirBytesStorageConRuta: onSubirBytesStorageConRuta,
            obtenerUrlStoragePorRuta: onObtenerUrlStoragePorRuta,
            eliminarRutaStorage: onEliminarRutaStorage,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();

  final state = tester.state<RegistrarProductoViewState>(
    find.byType(RegistrarProductoView),
  );
  return (arnes: arnes, state: state);
}

void main() {
  group('RegistrarProductoView - Etapa 2B estado y selección del álbum', () {
    testWidgets('inicializa vacío para un producto nuevo', (tester) async {
      final ctx = await _montarFormulario(tester);

      expect(ctx.state.imagenesExistentesAlbum, isEmpty);
      expect(ctx.state.imagenesNuevasAlbum, isEmpty);
      expect(ctx.state.imagenesRetiradasAlbum, isEmpty);
      expect(ctx.state.totalImagenesAdicionales, 0);
      expect(
        ctx.state.espaciosDisponiblesAlbum,
        RegistrarProductoView.maxImagenesAdicionales,
      );
      expect(ctx.state.puedeAgregarImagenesAlbum, isTrue);
    });

    testWidgets(
      'inicializa con fotografías existentes en copia independiente sin mutar el Producto',
      (tester) async {
        final producto = _productoBase(
          imagenesAdicionales: const [
            'https://ejemplo.com/azul.jpg',
            'https://ejemplo.com/roja.jpg',
          ],
        );
        final ctx = await _montarFormulario(tester, producto: producto);

        expect(ctx.state.imagenesExistentesAlbum, const [
          'https://ejemplo.com/azul.jpg',
          'https://ejemplo.com/roja.jpg',
        ]);
        expect(ctx.state.totalImagenesAdicionales, 2);
        expect(ctx.state.espaciosDisponiblesAlbum, 3);

        ctx.state.retirarImagenExistente('https://ejemplo.com/azul.jpg');
        await tester.pump();

        expect(ctx.state.imagenesExistentesAlbum, const [
          'https://ejemplo.com/roja.jpg',
        ]);
        expect(ctx.state.imagenesRetiradasAlbum, const [
          'https://ejemplo.com/azul.jpg',
        ]);
        // El objeto Producto original no debe alterarse.
        expect(producto.imagenesAdicionales, const [
          'https://ejemplo.com/azul.jpg',
          'https://ejemplo.com/roja.jpg',
        ]);
      },
    );

    testWidgets(
      'selección múltiple usa pickMultiImage, detecta formatos reales y conserva el orden',
      (tester) async {
        final ctx = await _montarFormulario(
          tester,
          producto: _productoBase(
            imagenesAdicionales: const ['https://ejemplo.com/existente.jpg'],
          ),
          onPickMulti: () async => <XFile>[
            // Aunque el nombre diga .jpg, el formato real se detecta por bytes (PNG).
            _xFileDeBytes(_pngValido, name: 'falso.jpg', mimeType: 'image/jpeg'),
            _xFileDeBytes(_jpegValido, name: 'color2.jpeg'),
            _xFileDeBytes(_webpValido, name: 'color3.webp'),
          ],
        );

        await tester.runAsync(
          () => ctx.state.seleccionarImagenesAdicionales(),
        );
        await tester.pump();

        expect(ctx.arnes.llamadasPickMulti, 1);
        expect(ctx.arnes.llamadasPickSingle, 0);
        expect(
          ctx.arnes.ultimoPickMulti?.maxWidth,
          RegistrarProductoView.maxAnchoImagen,
        );
        expect(
          ctx.arnes.ultimoPickMulti?.maxHeight,
          RegistrarProductoView.maxAltoImagen,
        );
        expect(
          ctx.arnes.ultimoPickMulti?.imageQuality,
          RegistrarProductoView.calidadCompresionJpeg,
        );
        expect(ctx.arnes.ultimoPickMulti?.limit, 4);

        final nuevas = ctx.state.imagenesNuevasAlbum;
        expect(nuevas, hasLength(3));
        expect(nuevas[0].mimeType, 'image/png');
        expect(nuevas[0].extension, 'png');
        expect(nuevas[1].mimeType, 'image/jpeg');
        expect(nuevas[1].extension, 'jpg');
        expect(nuevas[2].mimeType, 'image/webp');
        expect(nuevas[2].extension, 'webp');
        expect(nuevas[0].idLocal, isNot(nuevas[1].idLocal));
        expect(ctx.state.totalImagenesAdicionales, 4);
        expect(ctx.state.espaciosDisponiblesAlbum, 1);
      },
    );

    testWidgets(
      'cuando queda un único espacio usa pickImage en lugar de pickMultiImage',
      (tester) async {
        final ctx = await _montarFormulario(
          tester,
          producto: _productoBase(
            imagenesAdicionales: const [
              'https://ejemplo.com/1.jpg',
              'https://ejemplo.com/2.jpg',
              'https://ejemplo.com/3.jpg',
              'https://ejemplo.com/4.jpg',
            ],
          ),
          onPickSingle: () async => _xFileDeBytes(_pngValido, name: 'quinta.png'),
        );

        expect(ctx.state.espaciosDisponiblesAlbum, 1);

        await tester.runAsync(
          () => ctx.state.seleccionarImagenesAdicionales(),
        );
        await tester.pump();

        expect(ctx.arnes.llamadasPickSingle, 1);
        expect(ctx.arnes.llamadasPickMulti, 0);
        expect(ctx.state.imagenesNuevasAlbum, hasLength(1));
        expect(ctx.state.totalImagenesAdicionales, 5);
        expect(ctx.state.espaciosDisponiblesAlbum, 0);
        expect(ctx.state.puedeAgregarImagenesAlbum, isFalse);
      },
    );

    testWidgets('cuando no quedan espacios impide abrir el selector', (
      tester,
    ) async {
      final ctx = await _montarFormulario(
        tester,
        producto: _productoBase(
          imagenesAdicionales: const [
            'https://ejemplo.com/1.jpg',
            'https://ejemplo.com/2.jpg',
            'https://ejemplo.com/3.jpg',
            'https://ejemplo.com/4.jpg',
            'https://ejemplo.com/5.jpg',
          ],
        ),
      );

      expect(ctx.state.espaciosDisponiblesAlbum, 0);
      expect(ctx.state.puedeAgregarImagenesAlbum, isFalse);

      await tester.runAsync(
        () => ctx.state.seleccionarImagenesAdicionales(),
      );
      await tester.pump();

      expect(ctx.arnes.llamadasPickMulti, 0);
      expect(ctx.arnes.llamadasPickSingle, 0);
      expect(find.textContaining('límite máximo de 5'), findsOneWidget);
    });

    testWidgets(
      'si se seleccionan más fotografías que los espacios disponibles agrega solo las que caben e informa cuántas quedaron fuera',
      (tester) async {
        final ctx = await _montarFormulario(
          tester,
          producto: _productoBase(
            imagenesAdicionales: const [
              'https://ejemplo.com/1.jpg',
              'https://ejemplo.com/2.jpg',
              'https://ejemplo.com/3.jpg',
            ],
          ),
          onPickMulti: () async => <XFile>[
            _xFileDeBytes(_pngValido, name: 'a.png'),
            _xFileDeBytes(_jpegValido, name: 'b.jpg'),
            _xFileDeBytes(_webpValido, name: 'c.webp'),
            _xFileDeBytes(_pngValido, name: 'd.png'),
          ],
        );

        await tester.runAsync(
          () => ctx.state.seleccionarImagenesAdicionales(),
        );
        await tester.pump();

        expect(ctx.state.imagenesExistentesAlbum, hasLength(3));
        expect(ctx.state.imagenesNuevasAlbum, hasLength(2));
        expect(ctx.state.imagenesNuevasAlbum[0].extension, 'png');
        expect(ctx.state.imagenesNuevasAlbum[1].extension, 'jpg');
        expect(ctx.state.totalImagenesAdicionales, 5);
        expect(
          find.textContaining('No se pudieron agregar 2 fotografías'),
          findsOneWidget,
        );
      },
    );

    testWidgets('cancelar el selector no modifica el estado del álbum', (
      tester,
    ) async {
      final ctx = await _montarFormulario(
        tester,
        producto: _productoBase(
          imagenesAdicionales: const ['https://ejemplo.com/1.jpg'],
        ),
        onPickMulti: () async => const <XFile>[],
      );

      await tester.runAsync(
        () => ctx.state.seleccionarImagenesAdicionales(),
      );
      await tester.pump();

      expect(ctx.state.imagenesExistentesAlbum, const [
        'https://ejemplo.com/1.jpg',
      ]);
      expect(ctx.state.imagenesNuevasAlbum, isEmpty);
      expect(ctx.state.imagenesRetiradasAlbum, isEmpty);
    });

    testWidgets(
      'rechaza archivos vacíos, mayores a 5 MB, formatos no permitidos y corruptos sin bloquear válidos',
      (tester) async {
        final archivoGrande = Uint8List(
          RegistrarProductoView.maxPesoImagenBytes + 1,
        );
        archivoGrande[0] = 0xFF;
        archivoGrande[1] = 0xD8;
        archivoGrande[2] = 0xFF;

        final ctx = await _montarFormulario(
          tester,
          onPickMulti: () async => <XFile>[
            _xFileDeBytes(Uint8List(0), name: 'vacio.jpg'),
            _xFileDeBytes(archivoGrande, name: 'grande.jpg'),
            _xFileDeBytes(_gifNoPermitido, name: 'animado.gif'),
            _xFileDeBytes(_pngCorrupto, name: 'corrupto.png'),
            _xFileDeBytes(_webpValido, name: 'valido.webp'),
          ],
        );

        await tester.runAsync(
          () => ctx.state.seleccionarImagenesAdicionales(),
        );
        await tester.pump();

        expect(ctx.state.imagenesNuevasAlbum, hasLength(1));
        expect(ctx.state.imagenesNuevasAlbum.single.mimeType, 'image/webp');
        expect(ctx.state.imagenesNuevasAlbum.single.extension, 'webp');
        expect(find.textContaining('Se rechazaron 4 fotografías'), findsOneWidget);
      },
    );

    testWidgets(
      'permite retirar fotografías nuevas y existentes solo en memoria sin escribir en Firebase',
      (tester) async {
        final ctx = await _montarFormulario(
          tester,
          producto: _productoBase(
            imagenesAdicionales: const [
              'https://ejemplo.com/1.jpg',
              'https://ejemplo.com/2.jpg',
            ],
          ),
          onPickMulti: () async => <XFile>[
            _xFileDeBytes(_pngValido, name: 'nueva.png'),
          ],
        );

        await tester.runAsync(
          () => ctx.state.seleccionarImagenesAdicionales(),
        );
        await tester.pump();

        final idNueva = ctx.state.imagenesNuevasAlbum.single.idLocal;
        ctx.state.retirarImagenNueva(idNueva);
        ctx.state.retirarImagenExistente('https://ejemplo.com/1.jpg');
        await tester.pump();

        expect(ctx.state.imagenesNuevasAlbum, isEmpty);
        expect(ctx.state.imagenesExistentesAlbum, const [
          'https://ejemplo.com/2.jpg',
        ]);
        expect(ctx.state.imagenesRetiradasAlbum, const [
          'https://ejemplo.com/1.jpg',
        ]);
        expect(ctx.state.totalImagenesAdicionales, 1);
        expect(ctx.state.espaciosDisponiblesAlbum, 4);
        expect(ctx.arnes.guardados, isEmpty);
        expect(ctx.arnes.subidasPrincipal, isEmpty);
      },
    );

    testWidgets(
      'guardar conserva las fotografías adicionales originales del producto sin persistir cambios locales',
      (tester) async {
        final originales = const [
          'https://ejemplo.com/color-azul.jpg',
          'https://ejemplo.com/color-rojo.jpg',
        ];
        final ctx = await _montarFormulario(
          tester,
          producto: _productoBase(imagenesAdicionales: originales),
          onPickMulti: () async => <XFile>[
            _xFileDeBytes(_pngValido, name: 'color-verde.png'),
          ],
        );

        await tester.runAsync(
          () => ctx.state.seleccionarImagenesAdicionales(),
        );
        ctx.state.retirarImagenExistente('https://ejemplo.com/color-azul.jpg');
        await tester.pump();

        await tester.tap(find.text('Actualizar producto'));
        await tester.pumpAndSettle();

        expect(ctx.arnes.guardados, hasLength(1));
        expect(ctx.arnes.guardados.single.imagenesAdicionales, originales);
        expect(ctx.arnes.subidasPrincipal, isEmpty);
      },
    );

    testWidgets(
      'selector de imagen principal aplica calidad 82 y 1600x1600, valida formato/peso y etiqueta correctamente PNG',
      (tester) async {
        XFile? respuestaPicker = _xFileDeBytes(_gifNoPermitido, name: 'malo.gif');

        final ctx = await _montarFormulario(
          tester,
          producto: _productoBase(),
          onPickSingle: () async => respuestaPicker,
        );

        // 1. Formato inválido es rechazado sin modificar imagenBytes.
        await tester.tap(find.text('Cambiar fotografía'));
        await tester.pumpAndSettle();

        expect(
          ctx.arnes.ultimoPickSingle?.maxWidth,
          RegistrarProductoView.maxAnchoImagen,
        );
        expect(
          ctx.arnes.ultimoPickSingle?.maxHeight,
          RegistrarProductoView.maxAltoImagen,
        );
        expect(
          ctx.arnes.ultimoPickSingle?.imageQuality,
          RegistrarProductoView.calidadCompresionJpeg,
        );
        expect(ctx.state.imagenBytes, isNull);
        expect(find.textContaining('Formato no permitido'), findsOneWidget);

        // 2. PNG válido es aceptado y al guardar sube con extension png y image/png.
        respuestaPicker = _xFileDeBytes(
          _pngValido,
          name: 'principal.png',
          mimeType: 'image/png',
        );
        await tester.runAsync(() async {
          await ctx.state.seleccionarImagen();
        });
        await tester.pumpAndSettle();

        expect(ctx.state.imagenBytes, isNotNull);
        expect(ctx.state.imagenPrincipalMimeType, 'image/png');
        expect(ctx.state.imagenPrincipalExtension, 'png');

        await tester.tap(find.text('Actualizar producto'));
        await tester.pumpAndSettle();

        expect(ctx.arnes.subidasPrincipal, hasLength(1));
        expect(ctx.arnes.subidasPrincipal.single.extension, 'png');
        expect(ctx.arnes.subidasPrincipal.single.contentType, 'image/png');
        expect(
          ctx.arnes.guardados.single.imageUrl,
          'https://ejemplo.com/nueva-principal.png',
        );
      },
    );

    testWidgets(
      'captura excepción del selector de imagen principal, conserva la previa y restablece estado',
      (tester) async {
        bool lanzarError = false;
        final ctx = await _montarFormulario(
          tester,
          producto: _productoBase(),
          onPickSingle: () async {
            if (lanzarError) {
              throw Exception('fallo del selector principal');
            }
            return _xFileDeBytes(_pngValido, name: 'inicial.png');
          },
        );

        // Primero selecciona una imagen principal válida.
        await tester.runAsync(() => ctx.state.seleccionarImagen());
        await tester.pump();
        expect(ctx.state.imagenBytes, equals(_pngValido));

        // Luego el selector lanza una excepción.
        lanzarError = true;
        await tester.runAsync(() => ctx.state.seleccionarImagen());
        await tester.pump();

        expect(ctx.state.imagenBytes, equals(_pngValido));
        expect(ctx.state.seleccionandoImagenes, isFalse);
        expect(ctx.state.puedeAgregarImagenesAlbum, isTrue);
        expect(
          find.textContaining('No se pudo seleccionar la fotografía'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'captura excepción del selector múltiple, conserva álbum previo y permite reintentar',
      (tester) async {
        bool lanzarError = true;
        final ctx = await _montarFormulario(
          tester,
          producto: _productoBase(
            imagenesAdicionales: const ['https://ejemplo.com/existente.jpg'],
          ),
          onPickMulti: () async {
            if (lanzarError) {
              throw Exception('fallo del selector múltiple');
            }
            return <XFile>[_xFileDeBytes(_webpValido, name: 'recuperada.webp')];
          },
        );

        await tester.runAsync(
          () => ctx.state.seleccionarImagenesAdicionales(),
        );
        await tester.pump();

        expect(ctx.state.imagenesExistentesAlbum, const [
          'https://ejemplo.com/existente.jpg',
        ]);
        expect(ctx.state.imagenesNuevasAlbum, isEmpty);
        expect(ctx.state.seleccionandoImagenes, isFalse);
        expect(ctx.state.puedeAgregarImagenesAlbum, isTrue);
        expect(
          find.textContaining('No se pudieron seleccionar las fotografías'),
          findsOneWidget,
        );

        // Tras restablecer el estado, una nueva selección funciona correctamente.
        lanzarError = false;
        await tester.runAsync(
          () => ctx.state.seleccionarImagenesAdicionales(),
        );
        await tester.pump();

        expect(ctx.state.imagenesNuevasAlbum, hasLength(1));
        expect(ctx.state.imagenesNuevasAlbum.single.extension, 'webp');
        expect(ctx.state.seleccionandoImagenes, isFalse);
      },
    );

    testWidgets(
      'fallo de lectura de un archivo individual no descarta las demás fotografías válidas',
      (tester) async {
        final ctx = await _montarFormulario(
          tester,
          onPickMulti: () async => <XFile>[
            _xFileDeBytes(_pngValido, name: 'valida1.png'),
            _XFileConErrorLectura(),
            _xFileDeBytes(_jpegValido, name: 'valida2.jpg'),
          ],
        );

        await tester.runAsync(
          () => ctx.state.seleccionarImagenesAdicionales(),
        );
        await tester.pump();

        expect(ctx.state.imagenesNuevasAlbum, hasLength(2));
        expect(ctx.state.imagenesNuevasAlbum[0].extension, 'png');
        expect(ctx.state.imagenesNuevasAlbum[1].extension, 'jpg');
        expect(ctx.state.seleccionandoImagenes, isFalse);
        expect(
          find.textContaining('No se pudo leer una de las fotografías'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'bloquea el guardado y selecciones simultáneas mientras existe una selección activa',
      (tester) async {
        final completer = Completer<List<XFile>>();
        final ctx = await _montarFormulario(
          tester,
          producto: _productoBase(),
          onPickMulti: () => completer.future,
        );

        final seleccionEnCurso = ctx.state.seleccionarImagenesAdicionales();
        await tester.pump();

        expect(ctx.state.seleccionandoImagenes, isTrue);
        expect(ctx.state.puedeAgregarImagenesAlbum, isFalse);

        // Intento de selección simultánea: debe ignorarse.
        await ctx.state.seleccionarImagenesAdicionales();
        expect(ctx.arnes.llamadasPickMulti, 1);

        // Intento de guardado durante selección activa: debe bloquearse.
        await ctx.state.guardar();
        await tester.pump();
        expect(ctx.arnes.guardados, isEmpty);

        // Finalizar la selección restablece el estado y permite guardar.
        await tester.runAsync(() async {
          completer.complete(<XFile>[_xFileDeBytes(_pngValido, name: 'ok.png')]);
          await seleccionEnCurso;
        });
        await tester.pump();

        expect(ctx.state.seleccionandoImagenes, isFalse);
        expect(ctx.state.puedeAgregarImagenesAlbum, isTrue);
        expect(ctx.state.imagenesNuevasAlbum, hasLength(1));

        await ctx.state.guardar();
        await tester.pumpAndSettle();
        expect(ctx.arnes.guardados, hasLength(1));
      },
    );

    testWidgets(
      'rechaza imágenes corruptas con cabecera JPEG o PNG válida mediante decodificación de fotograma',
      (tester) async {
        final ctx = await _montarFormulario(
          tester,
          onPickMulti: () async => <XFile>[
            _xFileDeBytes(_jpegCorrupto, name: 'corrupto.jpg'),
            _xFileDeBytes(_pngCorrupto, name: 'corrupto.png'),
          ],
        );

        await tester.runAsync(
          () => ctx.state.seleccionarImagenesAdicionales(),
        );
        await tester.pump();

        expect(ctx.state.imagenesNuevasAlbum, isEmpty);
        expect(ctx.state.seleccionandoImagenes, isFalse);
        expect(find.textContaining('Se rechazaron 2 fotografías'), findsOneWidget);
      },
    );
  });

  group('RegistrarProductoView - Etapa 2C interfaz visual del álbum', () {
    testWidgets('oculta la sección del álbum en el funcionamiento normal', (
      tester,
    ) async {
      await _montarFormulario(tester, producto: _productoBase());

      expect(find.byKey(const ValueKey('seccion-album-imagenes')), findsNothing);
      expect(find.text('Álbum de imágenes'), findsNothing);
      expect(find.text('Agregar fotografías'), findsNothing);
    });

    testWidgets(
      'muestra la sección del álbum, textos explicativos y contador 0 / 5 al habilitar la bandera',
      (tester) async {
        await _montarFormulario(
          tester,
          producto: _productoBase(),
          mostrarInterfazAlbumExperimental: true,
        );

        expect(
          find.byKey(const ValueKey('seccion-album-imagenes')),
          findsOneWidget,
        );
        expect(find.text('Álbum de imágenes'), findsOneWidget);
        expect(
          find.text(
            'Agrega fotografías de los diferentes colores del mismo estilo. Todas comparten el mismo precio.',
          ),
          findsOneWidget,
        );
        expect(
          find.text(
            'Máximo 5 fotografías adicionales. Formatos JPG, PNG y WebP. Hasta 5 MB por imagen.',
          ),
          findsOneWidget,
        );
        // La imagen principal no se cuenta en el contador del álbum.
        expect(find.text('0 / 5'), findsOneWidget);
      },
    );

    testWidgets(
      'renderiza fotografías existentes, permite agregar nuevas desde el botón y actualiza el contador',
      (tester) async {
        final ctx = await _montarFormulario(
          tester,
          producto: _productoBase(
            imagenesAdicionales: const [
              'https://ejemplo.com/color-azul.jpg',
              'https://ejemplo.com/color-rojo.jpg',
            ],
          ),
          mostrarInterfazAlbumExperimental: true,
          onPickMulti: () async => <XFile>[
            _xFileDeBytes(_pngValido, name: 'verde.png'),
            _xFileDeBytes(_webpValido, name: 'blanco.webp'),
          ],
        );

        expect(find.text('2 / 5'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('miniatura-existente-0')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('miniatura-existente-1')),
          findsOneWidget,
        );
        expect(find.text('Guardada'), findsNWidgets(2));
        expect(find.text('Nueva'), findsNothing);

        final botonAgregar = find.byKey(
          const ValueKey('btn-agregar-fotografias-album'),
        );
        expect(tester.widget<OutlinedButton>(botonAgregar).onPressed, isNotNull);

        await tester.runAsync(() async {
          await tester.tap(botonAgregar);
          await Future<void>.delayed(const Duration(milliseconds: 50));
        });
        await tester.pump();

        expect(find.text('4 / 5'), findsOneWidget);
        expect(find.text('Nueva'), findsNWidgets(2));
        expect(
          find.byKey(
            ValueKey('miniatura-nueva-${ctx.state.imagenesNuevasAlbum[0].idLocal}'),
          ),
          findsOneWidget,
        );
        expect(
          find.byKey(
            ValueKey('miniatura-nueva-${ctx.state.imagenesNuevasAlbum[1].idLocal}'),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets('deshabilita Agregar fotografías al alcanzar el máximo de 5', (
      tester,
    ) async {
      await _montarFormulario(
        tester,
        producto: _productoBase(
          imagenesAdicionales: const [
            'https://ejemplo.com/1.jpg',
            'https://ejemplo.com/2.jpg',
            'https://ejemplo.com/3.jpg',
            'https://ejemplo.com/4.jpg',
            'https://ejemplo.com/5.jpg',
          ],
        ),
        mostrarInterfazAlbumExperimental: true,
      );

      expect(find.text('5 / 5'), findsOneWidget);
      final botonAgregar = tester.widget<OutlinedButton>(
        find.byKey(const ValueKey('btn-agregar-fotografias-album')),
      );
      expect(botonAgregar.onPressed, isNull);
    });

    testWidgets(
      'deshabilita botón de agregar y controles de retirada durante selección activa y muestra progreso',
      (tester) async {
        final completer = Completer<List<XFile>>();
        final ctx = await _montarFormulario(
          tester,
          producto: _productoBase(
            imagenesAdicionales: const ['https://ejemplo.com/1.jpg'],
          ),
          mostrarInterfazAlbumExperimental: true,
          onPickMulti: () => completer.future,
        );

        final seleccion = ctx.state.seleccionarImagenesAdicionales();
        await tester.pump();

        expect(
          find.byKey(const ValueKey('indicador-procesando-album')),
          findsOneWidget,
        );
        final botonAgregar = tester.widget<OutlinedButton>(
          find.byKey(const ValueKey('btn-agregar-fotografias-album')),
        );
        expect(botonAgregar.onPressed, isNull);

        final botonRetirarExistente = tester.widget<InkWell>(
          find.byKey(const ValueKey('btn-retirar-existente-0')),
        );
        expect(botonRetirarExistente.onTap, isNull);

        await tester.runAsync(() async {
          completer.complete(const <XFile>[]);
          await seleccion;
        });
        await tester.pump();

        expect(
          find.byKey(const ValueKey('indicador-procesando-album')),
          findsNothing,
        );
      },
    );

    testWidgets(
      'permite retirar fotografías existentes y nuevas desde sus miniaturas y actualiza contador',
      (tester) async {
        final ctx = await _montarFormulario(
          tester,
          producto: _productoBase(
            imagenesAdicionales: const ['https://ejemplo.com/1.jpg'],
          ),
          mostrarInterfazAlbumExperimental: true,
          onPickMulti: () async => <XFile>[
            _xFileDeBytes(_pngValido, name: 'nueva.png'),
          ],
        );

        await tester.runAsync(
          () => ctx.state.seleccionarImagenesAdicionales(),
        );
        await tester.pump();
        expect(find.text('2 / 5'), findsOneWidget);

        final idNueva = ctx.state.imagenesNuevasAlbum.single.idLocal;
        await tester.tap(find.byKey(ValueKey('btn-retirar-nueva-$idNueva')));
        await tester.pump();

        expect(find.text('1 / 5'), findsOneWidget);
        expect(ctx.state.imagenesNuevasAlbum, isEmpty);

        await tester.tap(find.byKey(const ValueKey('btn-retirar-existente-0')));
        await tester.pump();

        expect(find.text('0 / 5'), findsOneWidget);
        expect(ctx.state.imagenesExistentesAlbum, isEmpty);
        expect(ctx.state.imagenesRetiradasAlbum, const [
          'https://ejemplo.com/1.jpg',
        ]);
        expect(ctx.arnes.guardados, isEmpty);
      },
    );

    testWidgets(
      'abre vista previa ampliada para fotografías existentes y nuevas y permite cerrarla',
      (tester) async {
        final ctx = await _montarFormulario(
          tester,
          producto: _productoBase(
            imagenesAdicionales: const ['https://ejemplo.com/1.jpg'],
          ),
          mostrarInterfazAlbumExperimental: true,
          onPickMulti: () async => <XFile>[
            _xFileDeBytes(_pngValido, name: 'nueva.png'),
          ],
        );

        await tester.runAsync(
          () => ctx.state.seleccionarImagenesAdicionales(),
        );
        await tester.pump();

        // Vista previa de fotografía existente.
        await tester.tap(find.byKey(const ValueKey('miniatura-existente-0')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('dialog-vista-previa-album')),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const ValueKey('btn-cerrar-vista-previa')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('dialog-vista-previa-album')),
          findsNothing,
        );

        // Vista previa de fotografía nueva.
        final idNueva = ctx.state.imagenesNuevasAlbum.single.idLocal;
        await tester.tap(find.byKey(ValueKey('miniatura-nueva-$idNueva')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('dialog-vista-previa-album')),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const ValueKey('btn-cerrar-vista-previa')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('dialog-vista-previa-album')),
          findsNothing,
        );
      },
    );

    testWidgets(
      'bloquea guardado con cambios pendientes en el álbum, permite cancelar y guarda normalmente sin cambios',
      (tester) async {
        var cancelado = false;
        final ctxSinCambios = await _montarFormulario(
          tester,
          producto: _productoBase(
            imagenesAdicionales: const ['https://ejemplo.com/1.jpg'],
          ),
          mostrarInterfazAlbumExperimental: true,
          onCancelar: () => cancelado = true,
        );

        // Sin cambios en el álbum, el guardado funciona normalmente.
        expect(
          find.byKey(const ValueKey('aviso-guardado-album-pendiente')),
          findsNothing,
        );
        await tester.tap(find.text('Actualizar producto'));
        await tester.pumpAndSettle();
        expect(ctxSinCambios.arnes.guardados, hasLength(1));

        // Con una fotografía retirada, se bloquea botón y método guardar().
        await tester.tap(find.byKey(const ValueKey('btn-retirar-existente-0')));
        await tester.pump();

        expect(
          find.byKey(const ValueKey('aviso-guardado-album-pendiente')),
          findsOneWidget,
        );
        final botonGuardar = tester.widget<ElevatedButton>(
          find.widgetWithText(ElevatedButton, 'Actualizar producto'),
        );
        expect(botonGuardar.onPressed, isNull);

        await ctxSinCambios.state.guardar();
        await tester.pump();
        expect(ctxSinCambios.arnes.guardados, hasLength(1));

        // Cancelar sigue funcionando sin modificar el producto.
        await tester.tap(find.text('Cancelar'));
        await tester.pump();
        expect(cancelado, isTrue);
      },
    );

    testWidgets(
      'diseño responsivo sin errores de overflow en móvil, tablet y escritorio',
      (tester) async {
        final tamanos = <Size>[
          const Size(360, 800),
          const Size(390, 844),
          const Size(768, 1024),
          const Size(1280, 900),
        ];

        for (final size in tamanos) {
          await _montarFormulario(
            tester,
            producto: _productoBase(
              imagenesAdicionales: const [
                'https://ejemplo.com/1.jpg',
                'https://ejemplo.com/2.jpg',
                'https://ejemplo.com/3.jpg',
              ],
            ),
            mostrarInterfazAlbumExperimental: true,
            tamanoPantalla: size,
          );

          expect(
            tester.takeException(),
            isNull,
            reason: 'Overflow inesperado en tamaño $size',
          );
          expect(
            find.byKey(const ValueKey('seccion-album-imagenes')),
            findsOneWidget,
          );
          expect(find.text('3 / 5'), findsOneWidget);
        }
      },
    );
  });

  group(
    'RegistrarProductoView - Etapa 2D.2 infraestructura de subida segura',
    () {
      testWidgets(
        'identificador estable: conserva ID existente, genera único en nuevos y lo reutiliza en reintentos',
        (tester) async {
          final ctxExistente = await _montarFormulario(
            tester,
            producto: _productoBase(),
          );
          expect(ctxExistente.state.idProductoOperacion, 'prod-album-1');
          expect(ctxExistente.state.idProductoOperacionEsSeguroParaStorage, isTrue);

          final ctxNuevo1 = await _montarFormulario(tester);
          final idNuevo1 = ctxNuevo1.state.idProductoOperacion;
          expect(idNuevo1, isNotEmpty);
          expect(
            RegistrarProductoViewState.esSegmentoRutaStorageSeguro(idNuevo1),
            isTrue,
          );

          // Dos intentos del mismo formulario reutilizan el mismo ID de producto.
          final intento1 = ctxNuevo1.state.crearRegistroIntentoSubida();
          final intento2 = ctxNuevo1.state.crearRegistroIntentoSubida();
          expect(intento1.productoId, idNuevo1);
          expect(intento2.productoId, idNuevo1);
          expect(intento1.intentoId, isNot(intento2.intentoId));

          // Un segundo formulario nuevo genera un identificador distinto.
          final ctxNuevo2 = await _montarFormulario(tester);
          expect(ctxNuevo2.state.idProductoOperacion, isNot(idNuevo1));
        },
      );

      testWidgets(
        'identificadores inválidos son detectados y no generan rutas peligrosas',
        (tester) async {
          final productoInvalido = Producto(
            id: '../malicioso/id',
            nombre: 'Test',
            descripcion: 'Test',
            precio: 10,
            imageUrl: 'https://ejemplo.com/p.jpg',
          );
          final ctx = await _montarFormulario(
            tester,
            producto: productoInvalido,
          );

          // Conserva exactamente el ID original sin modificarlo silenciosamente.
          expect(ctx.state.idProductoOperacion, '../malicioso/id');
          expect(ctx.state.idProductoOperacionEsSeguroParaStorage, isFalse);

          for (final idPeligroso in [
            '',
            '.',
            '..',
            '../otro',
            'a/b',
            r'a\b',
            'prod?x=1',
            'prod con espacio',
          ]) {
            expect(
              () => RegistrarProductoViewState.generarRutaUnicaStorage(
                idPeligroso,
                'jpg',
              ),
              throwsArgumentError,
              reason: 'Debe rechazar id peligroso: "$idPeligroso"',
            );
          }
        },
      );

      test('rutas de Storage: estructura, unicidad y validación de extensiones', () {
        final rutaJpg = RegistrarProductoViewState.generarRutaUnicaStorage(
          'prod-001',
          'jpg',
        );
        final rutaPng = RegistrarProductoViewState.generarRutaUnicaStorage(
          'prod-001',
          'png',
        );
        final rutaWebp = RegistrarProductoViewState.generarRutaUnicaStorage(
          'prod-001',
          'webp',
        );

        final patron = RegExp(
          r'^productos/prod-001/\d+_\d+_[0-9a-f]{32}\.(jpg|png|webp)$',
        );
        expect(patron.hasMatch(rutaJpg), isTrue);
        expect(patron.hasMatch(rutaPng), isTrue);
        expect(patron.hasMatch(rutaWebp), isTrue);
        expect(rutaJpg.endsWith('.jpg'), isTrue);
        expect(rutaPng.endsWith('.png'), isTrue);
        expect(rutaWebp.endsWith('.webp'), isTrue);
        expect(<String>{rutaJpg, rutaPng, rutaWebp}, hasLength(3));

        for (final extInvalida in ['', 'gif', 'svg', 'jpeg', '../jpg', 'exe']) {
          expect(
            () => RegistrarProductoViewState.generarRutaUnicaStorage(
              'prod-001',
              extInvalida,
            ),
            throwsArgumentError,
            reason: 'Debe rechazar extensión: "$extInvalida"',
          );
        }
      });

      testWidgets(
        'subida segura registra ruta antes de putData, envía bytes/MIME exactos y rechaza inconsistencias',
        (tester) async {
          late RegistroSubidasIntento intento;
          var rutaYaRegistradaAntesDePutData = false;
          Uint8List? bytesRecibidos;
          String? mimeRecibido;

          final ctx = await _montarFormulario(
            tester,
            producto: _productoBase(),
            onSubirBytesStorageConRuta: ({
              required ruta,
              required bytes,
              required contentType,
            }) async {
              rutaYaRegistradaAntesDePutData =
                  intento.rutasRegistradas.contains(ruta);
              bytesRecibidos = bytes;
              mimeRecibido = contentType;
            },
            onObtenerUrlStoragePorRuta: (ruta) async =>
                'https://storage.test/$ruta',
          );

          intento = ctx.state.crearRegistroIntentoSubida();
          final resultado = (await tester.runAsync(
            () => ctx.state.subirArchivoStorageConRuta(
              productoId: ctx.state.idProductoOperacion,
              bytes: _pngValido,
              extension: 'png',
              mimeType: 'image/png',
              registroIntento: intento,
            ),
          ))!;

          expect(rutaYaRegistradaAntesDePutData, isTrue);
          expect(bytesRecibidos, equals(_pngValido));
          expect(mimeRecibido, 'image/png');
          expect(resultado.ruta, startsWith('productos/prod-album-1/'));
          expect(resultado.ruta, endsWith('.png'));
          expect(resultado.url, 'https://storage.test/${resultado.ruta}');
          expect(intento.rutasRegistradas, contains(resultado.ruta));
          expect(intento.urlsPorRuta[resultado.ruta], resultado.url);
          expect(
            () => intento.rutasRegistradas.add('productos/otro/x.jpg'),
            throwsUnsupportedError,
          );

          // Rechaza correspondencia inválida extensión/MIME (ej. PNG como JPEG).
          await expectLater(
            ctx.state.subirArchivoStorageConRuta(
              productoId: ctx.state.idProductoOperacion,
              bytes: _pngValido,
              extension: 'png',
              mimeType: 'image/jpeg',
              registroIntento: intento,
            ),
            throwsArgumentError,
          );
        },
      );

      testWidgets(
        'errores en putData y getDownloadURL propagan la excepción pero conservan la ruta registrada',
        (tester) async {
          var fallarEnPutData = true;
          final ctx = await _montarFormulario(
            tester,
            producto: _productoBase(),
            onSubirBytesStorageConRuta: ({
              required ruta,
              required bytes,
              required contentType,
            }) async {
              if (fallarEnPutData) {
                throw Exception('fallo putData');
              }
            },
            onObtenerUrlStoragePorRuta: (ruta) async {
              throw Exception('fallo getDownloadURL');
            },
          );

          final intentoPut = ctx.state.crearRegistroIntentoSubida();
          await tester.runAsync(() async {
            await expectLater(
              ctx.state.subirArchivoStorageConRuta(
                productoId: ctx.state.idProductoOperacion,
                bytes: _jpegValido,
                extension: 'jpg',
                mimeType: 'image/jpeg',
                registroIntento: intentoPut,
              ),
              throwsException,
            );
          });
          expect(intentoPut.rutasRegistradas, hasLength(1));
          expect(intentoPut.urlsPorRuta, isEmpty);

          fallarEnPutData = false;
          final intentoUrl = ctx.state.crearRegistroIntentoSubida();
          await tester.runAsync(() async {
            await expectLater(
              ctx.state.subirArchivoStorageConRuta(
                productoId: ctx.state.idProductoOperacion,
                bytes: _webpValido,
                extension: 'webp',
                mimeType: 'image/webp',
                registroIntento: intentoUrl,
              ),
              throwsException,
            );
          });
          expect(intentoUrl.rutasRegistradas, hasLength(1));
          expect(intentoUrl.urlsPorRuta, isEmpty);
          expect(
            intentoUrl.rutasRegistradas.single,
            isNot(intentoPut.rutasRegistradas.single),
          );
        },
      );

      testWidgets(
        'limpieza compensatoria solo elimina rutas del intento actual, tolera object-not-found y reporta fallos individuales',
        (tester) async {
          final rutasEliminadasLlamadas = <String>[];
          String? rutaQueFalla;
          String? rutaNoEncontrada;

          final ctx = await _montarFormulario(
            tester,
            producto: _productoBase(
              imagenesAdicionales: const ['https://ejemplo.com/existente.jpg'],
            ),
            onSubirBytesStorageConRuta: ({
              required ruta,
              required bytes,
              required contentType,
            }) async {},
            onObtenerUrlStoragePorRuta: (ruta) async =>
                'https://storage.test/$ruta',
            onEliminarRutaStorage: (ruta) async {
              rutasEliminadasLlamadas.add(ruta);
              if (ruta == rutaQueFalla) {
                throw Exception('permiso temporal');
              }
              if (ruta == rutaNoEncontrada) {
                throw FirebaseException(
                  plugin: 'firebase_storage',
                  code: 'object-not-found',
                );
              }
            },
          );

          // Registro vacío no ejecuta operaciones.
          final intentoVacio = ctx.state.crearRegistroIntentoSubida();
          final resVacio = await ctx.state.limpiarRutasCompensatorias(
            intentoVacio,
          );
          expect(resVacio.rutasEliminadas, isEmpty);
          expect(resVacio.tuvoErrores, isFalse);
          expect(rutasEliminadasLlamadas, isEmpty);

          // Intento 1 (no debe tocarse al limpiar intento 2).
          final intento1 = ctx.state.crearRegistroIntentoSubida();
          final subida1 = (await tester.runAsync(
            () => ctx.state.subirArchivoStorageConRuta(
              productoId: ctx.state.idProductoOperacion,
              bytes: _pngValido,
              extension: 'png',
              mimeType: 'image/png',
              registroIntento: intento1,
            ),
          ))!;

          // Intento 2 con 3 archivos: 1 ok, 1 falla, 1 object-not-found.
          final intento2 = ctx.state.crearRegistroIntentoSubida();
          final s2a = (await tester.runAsync(
            () => ctx.state.subirArchivoStorageConRuta(
              productoId: ctx.state.idProductoOperacion,
              bytes: _pngValido,
              extension: 'png',
              mimeType: 'image/png',
              registroIntento: intento2,
            ),
          ))!;
          final s2b = (await tester.runAsync(
            () => ctx.state.subirArchivoStorageConRuta(
              productoId: ctx.state.idProductoOperacion,
              bytes: _jpegValido,
              extension: 'jpg',
              mimeType: 'image/jpeg',
              registroIntento: intento2,
            ),
          ))!;
          final s2c = (await tester.runAsync(
            () => ctx.state.subirArchivoStorageConRuta(
              productoId: ctx.state.idProductoOperacion,
              bytes: _webpValido,
              extension: 'webp',
              mimeType: 'image/webp',
              registroIntento: intento2,
            ),
          ))!;

          rutaQueFalla = s2b.ruta;
          rutaNoEncontrada = s2c.ruta;

          final resLimpieza = await ctx.state.limpiarRutasCompensatorias(
            intento2,
          );

          expect(rutasEliminadasLlamadas, [s2a.ruta, s2b.ruta, s2c.ruta]);
          expect(rutasEliminadasLlamadas, isNot(contains(subida1.ruta)));
          expect(resLimpieza.rutasEliminadas, [s2a.ruta, s2c.ruta]);
          expect(resLimpieza.tuvoErrores, isTrue);
          expect(resLimpieza.erroresPorRuta.keys, [s2b.ruta]);
          expect(resLimpieza.rutasOmitidasPorSeguridad, isEmpty);

          // Si el intento está marcado como incierto o confirmado, NO elimina nada.
          rutasEliminadasLlamadas.clear();
          intento1.marcarEscrituraIncierta();
          final resIncierto = await ctx.state.limpiarRutasCompensatorias(
            intento1,
          );
          expect(rutasEliminadasLlamadas, isEmpty);
          expect(resIncierto.rutasEliminadas, isEmpty);
          expect(resIncierto.rutasOmitidasPorSeguridad, [subida1.ruta]);
        },
      );
    },
  );

  group(
    'RegistrarProductoView - Etapa 2D.2.1 refuerzo preventivo de seguridad',
    () {
      testWidgets(
        'valida contenido real antes de registrar ruta o llamar a Storage (JPG, PNG, WebP vs inválidos)',
        (tester) async {
          var llamadasPutData = 0;
          var llamadasGetUrl = 0;

          final ctx = await _montarFormulario(
            tester,
            producto: _productoBase(),
            onSubirBytesStorageConRuta: ({
              required ruta,
              required bytes,
              required contentType,
            }) async {
              llamadasPutData++;
            },
            onObtenerUrlStoragePorRuta: (ruta) async {
              llamadasGetUrl++;
              return 'https://storage.test/$ruta';
            },
          );

          final intento = ctx.state.crearRegistroIntentoSubida();

          final archivoGrande = Uint8List(
            RegistrarProductoView.maxPesoImagenBytes + 1,
          );
          archivoGrande[0] = 0xFF;
          archivoGrande[1] = 0xD8;
          archivoGrande[2] = 0xFF;

          final casosInvalidos =
              <({String nombre, Uint8List bytes, String ext, String mime})>[
                (
                  nombre: 'PNG declarado como JPEG',
                  bytes: _pngValido,
                  ext: 'jpg',
                  mime: 'image/jpeg',
                ),
                (
                  nombre: 'JPEG declarado como PNG',
                  bytes: _jpegValido,
                  ext: 'png',
                  mime: 'image/png',
                ),
                (
                  nombre: 'Bytes vacíos',
                  bytes: Uint8List(0),
                  ext: 'jpg',
                  mime: 'image/jpeg',
                ),
                (
                  nombre: 'PNG corrupto',
                  bytes: _pngCorrupto,
                  ext: 'png',
                  mime: 'image/png',
                ),
                (
                  nombre: 'JPEG corrupto',
                  bytes: _jpegCorrupto,
                  ext: 'jpg',
                  mime: 'image/jpeg',
                ),
                (
                  nombre: 'Archivo mayor a 5 MiB',
                  bytes: archivoGrande,
                  ext: 'jpg',
                  mime: 'image/jpeg',
                ),
              ];

          for (final caso in casosInvalidos) {
            await tester.runAsync(() async {
              await expectLater(
                ctx.state.subirArchivoStorageConRuta(
                  productoId: ctx.state.idProductoOperacion,
                  bytes: caso.bytes,
                  extension: caso.ext,
                  mimeType: caso.mime,
                  registroIntento: intento,
                ),
                throwsArgumentError,
                reason: 'Debe rechazar: ${caso.nombre}',
              );
            });
            expect(
              intento.estaAbierto,
              isTrue,
              reason: 'No debe quedar bloqueado tras rechazar ${caso.nombre}',
            );
          }

          expect(llamadasPutData, 0);
          expect(llamadasGetUrl, 0);
          expect(intento.rutasRegistradas, isEmpty);

          // Ahora JPG, PNG y WebP válidos se aceptan correctamente.
          final resJpg = (await tester.runAsync(
            () => ctx.state.subirArchivoStorageConRuta(
              productoId: ctx.state.idProductoOperacion,
              bytes: _jpegValido,
              extension: 'jpg',
              mimeType: 'image/jpeg',
              registroIntento: intento,
            ),
          ))!;
          final resPng = (await tester.runAsync(
            () => ctx.state.subirArchivoStorageConRuta(
              productoId: ctx.state.idProductoOperacion,
              bytes: _pngValido,
              extension: 'png',
              mimeType: 'image/png',
              registroIntento: intento,
            ),
          ))!;
          final resWebp = (await tester.runAsync(
            () => ctx.state.subirArchivoStorageConRuta(
              productoId: ctx.state.idProductoOperacion,
              bytes: _webpValido,
              extension: 'webp',
              mimeType: 'image/webp',
              registroIntento: intento,
            ),
          ))!;

          expect(llamadasPutData, 3);
          expect(llamadasGetUrl, 3);
          expect(intento.rutasRegistradas, [
            resJpg.ruta,
            resPng.ruta,
            resWebp.ruta,
          ]);
        },
      );

      testWidgets(
        'aislamiento entre formularios: impide uso cruzado incluso editando el mismo producto',
        (tester) async {
          final keyA = GlobalKey<RegistrarProductoViewState>();
          final keyB = GlobalKey<RegistrarProductoViewState>();
          var llamadasStorage = 0;

          tester.view.physicalSize = const Size(1200, 2400);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          final mismoProducto = _productoBase();
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: SingleChildScrollView(
                  child: Column(
                    children: [
                      RegistrarProductoView(
                        key: keyA,
                        producto: mismoProducto,
                        integrado: true,
                        cargarCategorias: () async => const <Categoria>[],
                        subirBytesStorageConRuta: ({
                          required ruta,
                          required bytes,
                          required contentType,
                        }) async {
                          llamadasStorage++;
                        },
                        obtenerUrlStoragePorRuta: (ruta) async =>
                            'https://storage.test/$ruta',
                        eliminarRutaStorage: (ruta) async {
                          llamadasStorage++;
                        },
                      ),
                      RegistrarProductoView(
                        key: keyB,
                        producto: mismoProducto,
                        integrado: true,
                        cargarCategorias: () async => const <Categoria>[],
                        subirBytesStorageConRuta: ({
                          required ruta,
                          required bytes,
                          required contentType,
                        }) async {
                          llamadasStorage++;
                        },
                        obtenerUrlStoragePorRuta: (ruta) async =>
                            'https://storage.test/$ruta',
                        eliminarRutaStorage: (ruta) async {
                          llamadasStorage++;
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          final stateA = keyA.currentState!;
          final stateB = keyB.currentState!;
          expect(stateA.idProductoOperacion, stateB.idProductoOperacion);

          final registroA = stateA.crearRegistroIntentoSubida();
          final registroB = stateB.crearRegistroIntentoSubida();
          expect(registroA.intentoId, isNot(registroB.intentoId));

          // Formulario B no puede subir usando el registro de Formulario A.
          await tester.runAsync(() async {
            await expectLater(
              stateB.subirArchivoStorageConRuta(
                productoId: stateB.idProductoOperacion,
                bytes: _pngValido,
                extension: 'png',
                mimeType: 'image/png',
                registroIntento: registroA,
              ),
              throwsStateError,
            );
          });

          // Formulario B no puede limpiar usando el registro de Formulario A.
          await expectLater(
            stateB.limpiarRutasCompensatorias(registroA),
            throwsStateError,
          );

          expect(llamadasStorage, 0);
          expect(registroA.rutasRegistradas, isEmpty);
        },
      );

      testWidgets(
        'ciclo de vida: escritura iniciada, incierta y confirmada bloquean subidas y limpieza',
        (tester) async {
          var llamadasEliminar = 0;
          final ctx = await _montarFormulario(
            tester,
            producto: _productoBase(),
            onSubirBytesStorageConRuta: ({
              required ruta,
              required bytes,
              required contentType,
            }) async {},
            onObtenerUrlStoragePorRuta: (ruta) async =>
                'https://storage.test/$ruta',
            onEliminarRutaStorage: (ruta) async {
              llamadasEliminar++;
            },
          );

          // 1. Escritura iniciada bloquea limpieza y nuevas subidas.
          final regIniciada = ctx.state.crearRegistroIntentoSubida();
          await tester.runAsync(
            () => ctx.state.subirArchivoStorageConRuta(
              productoId: ctx.state.idProductoOperacion,
              bytes: _pngValido,
              extension: 'png',
              mimeType: 'image/png',
              registroIntento: regIniciada,
            ),
          );
          regIniciada.iniciarEscritura();
          expect(regIniciada.escrituraIniciada, isTrue);
          expect(regIniciada.permiteLimpiezaCompensatoria, isFalse);
          expect(regIniciada.permiteSubidas, isFalse);

          final resIniciada = await ctx.state.limpiarRutasCompensatorias(
            regIniciada,
          );
          expect(resIniciada.rutasEliminadas, isEmpty);
          expect(resIniciada.rutasOmitidasPorSeguridad, hasLength(1));
          await tester.runAsync(() async {
            await expectLater(
              ctx.state.subirArchivoStorageConRuta(
                productoId: ctx.state.idProductoOperacion,
                bytes: _jpegValido,
                extension: 'jpg',
                mimeType: 'image/jpeg',
                registroIntento: regIniciada,
              ),
              throwsStateError,
            );
          });

          // 2. Escritura confirmada bloquea limpieza, subidas y no puede revertirse.
          regIniciada.marcarEscrituraConfirmada();
          expect(regIniciada.escrituraConfirmada, isTrue);
          regIniciada.marcarEscrituraIncierta();
          expect(regIniciada.escrituraConfirmada, isTrue);
          expect(regIniciada.permiteLimpiezaCompensatoria, isFalse);

          final resConfirmada = await ctx.state.limpiarRutasCompensatorias(
            regIniciada,
          );
          expect(resConfirmada.rutasEliminadas, isEmpty);
          expect(resConfirmada.rutasOmitidasPorSeguridad, hasLength(1));
          expect(llamadasEliminar, 0);
        },
      );

      testWidgets(
        'ciclo de vida: subida activa y limpieza activa bloquean operaciones simultáneas y el cierre impide nuevas subidas',
        (tester) async {
          final completerSubida = Completer<void>.sync();
          final completerLimpieza = Completer<void>.sync();
          var fallarLimpieza = false;

          final ctx = await _montarFormulario(
            tester,
            producto: _productoBase(),
            onSubirBytesStorageConRuta: ({
              required ruta,
              required bytes,
              required contentType,
            }) => completerSubida.future,
            onObtenerUrlStoragePorRuta: (ruta) async =>
                'https://storage.test/$ruta',
            onEliminarRutaStorage: (ruta) async {
              await completerLimpieza.future;
              if (fallarLimpieza) {
                throw Exception('fallo simulado al eliminar');
              }
            },
          );

          final intento = ctx.state.crearRegistroIntentoSubida();

          // Iniciar subida activa con Completer.
          late Future<({String ruta, String url})> subidaEnCurso;
          await tester.runAsync(() async {
            subidaEnCurso = ctx.state.subirArchivoStorageConRuta(
              productoId: ctx.state.idProductoOperacion,
              bytes: _pngValido,
              extension: 'png',
              mimeType: 'image/png',
              registroIntento: intento,
            );
            // Permitir que llegue hasta completerSubida.future.
            await Future<void>.delayed(const Duration(milliseconds: 30));

            expect(intento.subidaEnCurso, isTrue);
            expect(intento.permiteSubidas, isFalse);

            // Subida simultánea sobre el mismo intento: rechazada.
            await expectLater(
              ctx.state.subirArchivoStorageConRuta(
                productoId: ctx.state.idProductoOperacion,
                bytes: _jpegValido,
                extension: 'jpg',
                mimeType: 'image/jpeg',
                registroIntento: intento,
              ),
              throwsStateError,
            );

            // Limpieza durante subida activa: rechazada.
            await expectLater(
              ctx.state.limpiarRutasCompensatorias(intento),
              throwsStateError,
            );

            // Iniciar escritura durante subida activa: rechazado.
            expect(() => intento.iniciarEscritura(), throwsStateError);

            completerSubida.complete();
            await subidaEnCurso;
            expect(intento.estaAbierto, isTrue);
          });

          // Iniciar limpieza activa con Completer (simulando fallo individual).
          fallarLimpieza = true;
          await tester.runAsync(() async {
            final limpiezaEnCurso = ctx.state.limpiarRutasCompensatorias(
              intento,
            );
            expect(intento.limpiezaEnCurso, isTrue);

            // Nueva subida durante limpieza activa: rechazada.
            await expectLater(
              ctx.state.subirArchivoStorageConRuta(
                productoId: ctx.state.idProductoOperacion,
                bytes: _webpValido,
                extension: 'webp',
                mimeType: 'image/webp',
                registroIntento: intento,
              ),
              throwsStateError,
            );

            // Iniciar escritura durante limpieza activa: rechazado.
            expect(() => intento.iniciarEscritura(), throwsStateError);

            completerLimpieza.complete();
            final resLimpieza = await limpiezaEnCurso;
            expect(resLimpieza.tuvoErrores, isTrue);
            expect(intento.cerradoTrasLimpieza, isTrue);

            // Intento cerrado tras limpieza no acepta nuevas subidas ni escritura.
            await expectLater(
              ctx.state.subirArchivoStorageConRuta(
                productoId: ctx.state.idProductoOperacion,
                bytes: _pngValido,
                extension: 'png',
                mimeType: 'image/png',
                registroIntento: intento,
              ),
              throwsStateError,
            );
            expect(() => intento.iniciarEscritura(), throwsStateError);
          });
        },
      );
    },
  );
}
