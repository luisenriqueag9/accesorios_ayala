import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:accesorios_ayala/models/producto.dart';
import 'package:accesorios_ayala/utils/descargar_imagen_catalogo.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

Uint8List _bytesJpeg() =>
    Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, 0x4A, 0x46, 0x49]);

Uint8List _bytesPng() => Uint8List.fromList([
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
]);

Uint8List _bytesWebp() => Uint8List.fromList([
  0x52,
  0x49,
  0x46,
  0x46,
  0x24,
  0x00,
  0x00,
  0x00,
  0x57,
  0x45,
  0x42,
  0x50,
  0x56,
  0x50,
  0x38,
]);

class _FakeHttpClient extends http.BaseClient {
  final Future<http.StreamedResponse> Function(http.BaseRequest request)
  manejador;
  bool cerrado = false;
  Uri? ultimaUriSolicitada;

  _FakeHttpClient(this.manejador);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    ultimaUriSolicitada = request.url;
    return manejador(request);
  }

  @override
  void close() {
    cerrado = true;
    super.close();
  }
}

void main() {
  const urlPngConToken =
      'https://firebasestorage.googleapis.com/v0/b/accesorios-ayala.appspot.com/o/productos%2Fp1%2Ffoto_2.PNG?alt=media&token=AbC-123_XyZ';
  const urlJpegConToken =
      'https://firebasestorage.googleapis.com/v0/b/accesorios-ayala.appspot.com/o/productos%2Fp1%2Fdetalle.jpeg?alt=media&token=ToKeN-999';
  const urlWebpConToken =
      'https://firebasestorage.googleapis.com/v0/b/accesorios-ayala.appspot.com/o/productos%2Fp1%2Fvista.webp?alt=media&token=WeBp-777';

  Producto crearProductoPrueba({
    String nombre = 'Pulsera Trenzada',
    String? imageUrl = urlJpegConToken,
    List<String> imagenesAdicionales = const [urlPngConToken, urlWebpConToken],
  }) {
    return Producto(
      id: 'p1',
      nombre: nombre,
      descripcion: 'Descripción',
      precio: 245.0,
      imageUrl: imageUrl,
      imagenesAdicionales: imagenesAdicionales,
    );
  }

  group('sanitizarNombreProductoArchivo y construirNombreArchivoFotoProducto', () {
    test(
      'sanitiza acentos, ñ, símbolos incompatibles, espacios y limita longitud',
      () {
        expect(
          sanitizarNombreProductoArchivo('Pulsera Trenzada — Ñandú & Ónix!'),
          'pulsera_trenzada_nandu_onix',
        );
        expect(
          sanitizarNombreProductoArchivo('   ***///:::   '),
          'producto',
        );
        expect(sanitizarNombreProductoArchivo(''), 'producto');

        final muyLargo = sanitizarNombreProductoArchivo(
          'Collar Artesanal Muy Extenso Con Perlas Naturales Y Baño De Oro 18 Kilates Edición Especial',
        );
        expect(muyLargo.length, lessThanOrEqualTo(50));
        expect(muyLargo.endsWith('_'), isFalse);
      },
    );

    test('construye nombre con numeración desde 01 y extensión real', () {
      expect(
        construirNombreArchivoFotoProducto(
          nombreProducto: 'Pulsera Trenzada',
          indiceFoto: 1,
          extension: 'png',
        ),
        'accesorios_ayala_pulsera_trenzada_foto_02.png',
      );
      expect(
        construirNombreArchivoFotoProducto(
          nombreProducto: 'Arete Único',
          indiceFoto: 0,
          extension: '.WEBP',
        ),
        'accesorios_ayala_arete_unico_foto_01.webp',
      );
    });
  });

  group('detectarFormatoImagenSeguro', () {
    test('detecta JPG, JPEG, PNG y WebP conservando extensión adecuada', () {
      final jpg = detectarFormatoImagenSeguro(
        bytes: _bytesJpeg(),
        contentTypeHeader: 'image/jpeg; charset=binary',
        uri: Uri.parse('https://cdn.ejemplo.com/foto.jpg'),
      );
      expect(jpg?.mimeType, 'image/jpeg');
      expect(jpg?.extension, 'jpg');

      final jpeg = detectarFormatoImagenSeguro(
        bytes: _bytesJpeg(),
        contentTypeHeader: 'image/jpeg',
        uri: Uri.parse(urlJpegConToken),
      );
      expect(jpeg?.mimeType, 'image/jpeg');
      expect(jpeg?.extension, 'jpeg');

      final png = detectarFormatoImagenSeguro(
        bytes: _bytesPng(),
        contentTypeHeader: 'image/png',
        uri: Uri.parse(urlPngConToken),
      );
      expect(png?.mimeType, 'image/png');
      expect(png?.extension, 'png');

      final webp = detectarFormatoImagenSeguro(
        bytes: _bytesWebp(),
        contentTypeHeader: 'image/webp',
        uri: Uri.parse(urlWebpConToken),
      );
      expect(webp?.mimeType, 'image/webp');
      expect(webp?.extension, 'webp');
    });

    test(
      'admite application/octet-stream o ausencia de Content-Type solo si la firma binaria es válida',
      () {
        final pngSinHeader = detectarFormatoImagenSeguro(
          bytes: _bytesPng(),
          contentTypeHeader: null,
        );
        expect(pngSinHeader?.extension, 'png');

        final webpOctet = detectarFormatoImagenSeguro(
          bytes: _bytesWebp(),
          contentTypeHeader: 'application/octet-stream',
        );
        expect(webpOctet?.extension, 'webp');

        final htmlOctet = detectarFormatoImagenSeguro(
          bytes: Uint8List.fromList(utf8.encode('<html>error</html>')),
          contentTypeHeader: 'application/octet-stream',
        );
        expect(htmlOctet, isNull);
      },
    );

    test('rechaza HTML, JSON y Content-Type incoherente con la firma', () {
      expect(
        detectarFormatoImagenSeguro(
          bytes: _bytesPng(),
          contentTypeHeader: 'text/html',
        ),
        isNull,
      );
      expect(
        detectarFormatoImagenSeguro(
          bytes: _bytesPng(),
          contentTypeHeader: 'application/json',
        ),
        isNull,
      );
      expect(
        detectarFormatoImagenSeguro(
          bytes: _bytesPng(),
          contentTypeHeader: 'image/jpeg',
        ),
        isNull,
      );
    });
  });

  group('descargarFotografiaProducto', () {
    test(
      'conserva exactamente los bytes originales, URL con tokens y cierra cliente HTTP',
      () async {
        final producto = crearProductoPrueba();
        final bytesOriginales = _bytesPng();
        late _FakeHttpClient cliente;
        Uint8List? bytesEntregados;
        String? nombreEntregado;
        String? mimeEntregado;

        final resultado = await descargarFotografiaProducto(
          producto: producto,
          urlSeleccionada: urlPngConToken,
          indiceFoto: 1,
          entornoHttps: true,
          crearClienteHttp: () {
            cliente = _FakeHttpClient((_) async {
              return http.StreamedResponse(
                Stream.value(bytesOriginales),
                200,
                contentLength: bytesOriginales.length,
                headers: {'content-type': 'image/png'},
              );
            });
            return cliente;
          },
          dispararDescarga: (bytes, nombre, mime) async {
            bytesEntregados = bytes;
            nombreEntregado = nombre;
            mimeEntregado = mime;
          },
        );

        expect(cliente.cerrado, isTrue);
        expect(cliente.ultimaUriSolicitada.toString(), urlPngConToken);
        expect(bytesEntregados, orderedEquals(bytesOriginales));
        expect(nombreEntregado, 'accesorios_ayala_pulsera_trenzada_foto_02.png');
        expect(mimeEntregado, 'image/png');
        expect(resultado.nombreArchivo, nombreEntregado);
        expect(resultado.mimeType, 'image/png');
        expect(resultado.tamanoBytes, bytesOriginales.length);
      },
    );

    test('rechaza URL ajena al producto, esquemas inválidos y HTTP en HTTPS', () async {
      final producto = crearProductoPrueba(
        imageUrl: 'http://inseguro.ejemplo.com/foto.jpg',
        imagenesAdicionales: const ['javascript:alert(1)', 'ftp://host/a.png'],
      );

      await expectLater(
        descargarFotografiaProducto(
          producto: producto,
          urlSeleccionada: 'https://externo.com/otra.png',
          indiceFoto: 0,
        ),
        throwsA(
          isA<ExcepcionDescargaImagen>().having(
            (e) => e.codigo,
            'codigo',
            CodigoErrorDescargaImagen.urlNoPerteneceAlProducto,
          ),
        ),
      );

      await expectLater(
        descargarFotografiaProducto(
          producto: producto,
          urlSeleccionada: 'javascript:alert(1)',
          indiceFoto: 1,
        ),
        throwsA(
          isA<ExcepcionDescargaImagen>().having(
            (e) => e.codigo,
            'codigo',
            CodigoErrorDescargaImagen.urlInvalida,
          ),
        ),
      );

      await expectLater(
        descargarFotografiaProducto(
          producto: producto,
          urlSeleccionada: 'http://inseguro.ejemplo.com/foto.jpg',
          indiceFoto: 0,
          entornoHttps: true,
        ),
        throwsA(
          isA<ExcepcionDescargaImagen>().having(
            (e) => e.codigo,
            'codigo',
            CodigoErrorDescargaImagen.protocoloInseguroEnHttps,
          ),
        ),
      );
    });

    test(
      'maneja errores HTTP, respuestas vacías y contenido incompatible sin exponer tokens y cerrando cliente',
      () async {
        final producto = crearProductoPrueba();

        // HTTP 403
        late _FakeHttpClient cliente403;
        try {
          await descargarFotografiaProducto(
            producto: producto,
            urlSeleccionada: urlPngConToken,
            indiceFoto: 1,
            crearClienteHttp: () {
              cliente403 = _FakeHttpClient(
                (_) async => http.StreamedResponse(const Stream.empty(), 403),
              );
              return cliente403;
            },
          );
          fail('Debía lanzar ExcepcionDescargaImagen');
        } on ExcepcionDescargaImagen catch (e) {
          expect(e.codigo, CodigoErrorDescargaImagen.errorHttp);
          expect(e.mensajeUsuario, isNot(contains('AbC-123_XyZ')));
          expect(e.toString(), isNot(contains('AbC-123_XyZ')));
        }
        expect(cliente403.cerrado, isTrue);

        // Respuesta vacía
        late _FakeHttpClient clienteVacio;
        await expectLater(
          descargarFotografiaProducto(
            producto: producto,
            urlSeleccionada: urlPngConToken,
            indiceFoto: 1,
            crearClienteHttp: () {
              clienteVacio = _FakeHttpClient(
                (_) async => http.StreamedResponse(
                  const Stream.empty(),
                  200,
                  headers: {'content-type': 'image/png'},
                ),
              );
              return clienteVacio;
            },
          ),
          throwsA(
            isA<ExcepcionDescargaImagen>().having(
              (e) => e.codigo,
              'codigo',
              CodigoErrorDescargaImagen.respuestaVacia,
            ),
          ),
        );
        expect(clienteVacio.cerrado, isTrue);

        // Contenido HTML incompatible
        late _FakeHttpClient clienteHtml;
        await expectLater(
          descargarFotografiaProducto(
            producto: producto,
            urlSeleccionada: urlPngConToken,
            indiceFoto: 1,
            crearClienteHttp: () {
              clienteHtml = _FakeHttpClient(
                (_) async => http.StreamedResponse(
                  Stream.value(utf8.encode('<html>No encontrado</html>')),
                  200,
                  headers: {'content-type': 'text/html'},
                ),
              );
              return clienteHtml;
            },
          ),
          throwsA(
            isA<ExcepcionDescargaImagen>().having(
              (e) => e.codigo,
              'codigo',
              CodigoErrorDescargaImagen.formatoNoAdmitido,
            ),
          ),
        );
        expect(clienteHtml.cerrado, isTrue);
      },
    );

    test(
      'interrumpe descargas que exceden el límite por Content-Length o streaming y cierra cliente',
      () async {
        final producto = crearProductoPrueba();

        // Exceso detectado por Content-Length
        late _FakeHttpClient clientePorHeader;
        await expectLater(
          descargarFotografiaProducto(
            producto: producto,
            urlSeleccionada: urlPngConToken,
            indiceFoto: 1,
            limiteBytes: 100,
            crearClienteHttp: () {
              clientePorHeader = _FakeHttpClient(
                (_) async => http.StreamedResponse(
                  Stream.value(_bytesPng()),
                  200,
                  contentLength: 101,
                  headers: {'content-type': 'image/png'},
                ),
              );
              return clientePorHeader;
            },
          ),
          throwsA(
            isA<ExcepcionDescargaImagen>().having(
              (e) => e.codigo,
              'codigo',
              CodigoErrorDescargaImagen.tamanoExcedido,
            ),
          ),
        );
        expect(clientePorHeader.cerrado, isTrue);

        // Exceso detectado por bytes acumulados sin Content-Length
        late _FakeHttpClient clientePorStream;
        var fragmentosEmitidos = 0;
        await expectLater(
          descargarFotografiaProducto(
            producto: producto,
            urlSeleccionada: urlPngConToken,
            indiceFoto: 1,
            limiteBytes: 10,
            crearClienteHttp: () {
              clientePorStream = _FakeHttpClient((_) async {
                final stream = () async* {
                  fragmentosEmitidos++;
                  yield Uint8List(6);
                  fragmentosEmitidos++;
                  yield Uint8List(6);
                  fragmentosEmitidos++;
                  yield Uint8List(6);
                }();
                return http.StreamedResponse(
                  stream,
                  200,
                  headers: {'content-type': 'image/png'},
                );
              });
              return clientePorStream;
            },
          ),
          throwsA(
            isA<ExcepcionDescargaImagen>().having(
              (e) => e.codigo,
              'codigo',
              CodigoErrorDescargaImagen.tamanoExcedido,
            ),
          ),
        );
        expect(clientePorStream.cerrado, isTrue);
        expect(fragmentosEmitidos, lessThanOrEqualTo(2));
      },
    );

    test(
      'aplica tiempo máximo de descarga y libera el cliente HTTP ante timeout o error de red/CORS',
      () async {
        final producto = crearProductoPrueba();

        late _FakeHttpClient clienteTimeout;
        await expectLater(
          descargarFotografiaProducto(
            producto: producto,
            urlSeleccionada: urlPngConToken,
            indiceFoto: 1,
            tiempoMaximo: const Duration(milliseconds: 40),
            crearClienteHttp: () {
              clienteTimeout = _FakeHttpClient((_) async {
                final controller = StreamController<List<int>>();
                return http.StreamedResponse(
                  controller.stream,
                  200,
                  headers: {'content-type': 'image/png'},
                );
              });
              return clienteTimeout;
            },
          ),
          throwsA(
            isA<ExcepcionDescargaImagen>().having(
              (e) => e.codigo,
              'codigo',
              CodigoErrorDescargaImagen.tiempoExcedido,
            ),
          ),
        );
        expect(clienteTimeout.cerrado, isTrue);

        late _FakeHttpClient clienteCors;
        await expectLater(
          descargarFotografiaProducto(
            producto: producto,
            urlSeleccionada: urlPngConToken,
            indiceFoto: 1,
            crearClienteHttp: () {
              clienteCors = _FakeHttpClient(
                (_) async => throw http.ClientException('XMLHttpRequest error'),
              );
              return clienteCors;
            },
          ),
          throwsA(
            isA<ExcepcionDescargaImagen>().having(
              (e) => e.codigo,
              'codigo',
              CodigoErrorDescargaImagen.errorRedOCors,
            ),
          ),
        );
        expect(clienteCors.cerrado, isTrue);
      },
    );

    test(
      'Etapa 5C.4: rechaza descarga de fotografía oculta sin iniciar solicitud HTTP y permite descargar fotografía visible',
      () async {
        var solicitudesHttp = 0;
        final producto = Producto(
          id: 'p-vis-dl',
          nombre: 'Pulsera Colores',
          descripcion: 'Desc',
          precio: 245.0,
          imageUrl: urlJpegConToken,
          imagenesAdicionales: const [urlPngConToken, urlWebpConToken],
          imagenesOcultas: const [urlPngConToken],
        );

        await expectLater(
          descargarFotografiaProducto(
            producto: producto,
            urlSeleccionada: urlPngConToken,
            indiceFoto: 1,
            crearClienteHttp: () {
              solicitudesHttp++;
              return _FakeHttpClient(
                (_) async => http.StreamedResponse(const Stream.empty(), 200),
              );
            },
          ),
          throwsA(
            isA<ExcepcionDescargaImagen>().having(
              (e) => e.codigo,
              'codigo',
              CodigoErrorDescargaImagen.urlNoPerteneceAlProducto,
            ),
          ),
        );
        expect(solicitudesHttp, 0);

        // Fotografía visible del mismo producto sí descarga normalmente.
        final resultado = await descargarFotografiaProducto(
          producto: producto,
          urlSeleccionada: urlWebpConToken,
          indiceFoto: 1,
          entornoHttps: true,
          crearClienteHttp: () => _FakeHttpClient(
            (_) async => http.StreamedResponse(
              Stream.value(_bytesWebp()),
              200,
              contentLength: _bytesWebp().length,
              headers: {'content-type': 'image/webp'},
            ),
          ),
          dispararDescarga: (_, __, ___) async {},
        );
        expect(
          resultado.nombreArchivo,
          'accesorios_ayala_pulsera_colores_foto_02.webp',
        );
      },
    );
  });
}
