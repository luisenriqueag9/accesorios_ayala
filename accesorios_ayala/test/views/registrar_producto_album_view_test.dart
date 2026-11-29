import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:accesorios_ayala/models/categoria.dart';
import 'package:accesorios_ayala/models/producto.dart';
import 'package:accesorios_ayala/views/registrar_producto_view.dart';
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
  Future<XFile?> Function()? onPickSingle,
  Future<List<XFile>> Function()? onPickMulti,
}) async {
  tester.view.physicalSize = const Size(1200, 2400);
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
}
