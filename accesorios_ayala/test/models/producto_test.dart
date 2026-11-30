import 'package:accesorios_ayala/models/producto.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Producto.visibleCatalogo', () {
    test('un producto nuevo es visible por defecto', () {
      final producto = Producto(
        id: 'prod-1',
        nombre: 'Pulsera Dorada',
        descripcion: 'Acero inoxidable',
        precio: 250.0,
        imageUrl: 'https://ejemplo.com/pulsera.png',
      );

      expect(producto.visibleCatalogo, isTrue);
      expect(producto.id, 'prod-1');
      expect(producto.nombre, 'Pulsera Dorada');
      expect(producto.descripcion, 'Acero inoxidable');
      expect(producto.precio, 250.0);
      expect(producto.imageUrl, 'https://ejemplo.com/pulsera.png');
    });

    test('fromMap sin campo visibleCatalogo lo interpreta como true', () {
      final producto = Producto.fromMap({
        'id': 'prod-antiguo',
        'nombre': 'Collar Perla',
        'descripcion': 'Diseño clásico',
        'precio': 320,
        'imageUrl': null,
      });

      expect(producto.visibleCatalogo, isTrue);
      expect(producto.id, 'prod-antiguo');
      expect(producto.nombre, 'Collar Perla');
      expect(producto.descripcion, 'Diseño clásico');
      expect(producto.precio, 320.0);
      expect(producto.imageUrl, isNull);
    });

    test('fromMap interpreta correctamente visibleCatalogo: false', () {
      final producto = Producto.fromMap({
        'id': 'prod-oculto',
        'nombre': 'Llavero Grabado',
        'descripcion': 'Grabado láser',
        'precio': 150.0,
        'visibleCatalogo': false,
      });

      expect(producto.visibleCatalogo, isFalse);
      expect(producto.nombre, 'Llavero Grabado');
      expect(producto.precio, 150.0);
    });

    test('fromMap interpreta correctamente visibleCatalogo: true', () {
      final producto = Producto.fromMap({
        'id': 'prod-visible',
        'nombre': 'Aretes Sol',
        'descripcion': 'Baño de oro',
        'precio': 180.0,
        'visibleCatalogo': true,
      });

      expect(producto.visibleCatalogo, isTrue);
    });

    test('fromMap interpreta valores no booleanos como true', () {
      for (final valorInvalido in ['false', 0, 1, null, <String>[]]) {
        final producto = Producto.fromMap({
          'id': 'prod-invalido',
          'nombre': 'Caja Regalo',
          'descripcion': 'Edición especial',
          'precio': 400.0,
          'visibleCatalogo': valorInvalido,
        });

        expect(producto.visibleCatalogo, isTrue);
      }
    });

    test('toMap incluye visibleCatalogo y conserva los demás campos', () {
      final producto = Producto(
        id: 'prod-2',
        nombre: 'Placa Personalizada',
        descripcion: 'Acero con grabado láser',
        precio: 290.5,
        imageUrl: 'https://ejemplo.com/placa.jpg',
        visibleCatalogo: false,
      );

      final map = producto.toMap();

      expect(map, {
        'id': 'prod-2',
        'nombre': 'Placa Personalizada',
        'descripcion': 'Acero con grabado láser',
        'precio': 290.5,
        'imageUrl': 'https://ejemplo.com/placa.jpg',
        'imagenesAdicionales': <String>[],
        'imagenesOcultas': <String>[],
        'visibleCatalogo': false,
        'categoriaIds': <String>[],
      });
    });
  });

  group('Producto.categoriaIds', () {
    Map<String, dynamic> base([Map<String, dynamic> extra = const {}]) => {
      'id': 'prod-cat',
      'nombre': 'Pulsera Graduación',
      'descripcion': 'Acero grabado',
      'precio': 275.5,
      'imageUrl': 'https://ejemplo.com/grad.jpg',
      'visibleCatalogo': false,
      ...extra,
    };

    test('un producto nuevo no tiene categorías', () {
      final producto = Producto(
        id: 'p',
        nombre: 'n',
        descripcion: 'd',
        precio: 1,
      );
      expect(producto.categoriaIds, isEmpty);
      expect(producto.toMap()['categoriaIds'], <String>[]);
    });

    test('producto antiguo sin campo categoriaIds carga con lista vacía', () {
      final producto = Producto.fromMap(base());
      expect(producto.categoriaIds, isEmpty);
      expect(producto.nombre, 'Pulsera Graduación');
      expect(producto.precio, 275.5);
      expect(producto.visibleCatalogo, isFalse);
    });

    test('conserva varios IDs válidos en orden', () {
      final producto = Producto.fromMap(
        base({
          'categoriaIds': ['idPulseras', 'idGraduacion', 'idRegalos'],
        }),
      );
      expect(producto.categoriaIds, ['idPulseras', 'idGraduacion', 'idRegalos']);
    });

    test('ignora solo los elementos inválidos y conserva los válidos', () {
      final producto = Producto.fromMap(
        base({
          'categoriaIds': [1, 'idA', null, true, 'idB', 2.5, <String>[], {}],
        }),
      );
      expect(producto.categoriaIds, ['idA', 'idB']);
    });

    test('elimina IDs vacíos, recorta espacios y quita duplicados', () {
      final producto = Producto.fromMap(
        base({
          'categoriaIds': ['', '   ', ' idA ', 'idB', 'idA', '\tidB\n', 'idC'],
        }),
      );
      expect(producto.categoriaIds, ['idA', 'idB', 'idC']);
    });

    test('null o tipo incorrecto produce lista vacía', () {
      for (final valor in [null, 'idA', 5, true, {'a': 'b'}]) {
        final producto = Producto.fromMap(base({'categoriaIds': valor}));
        expect(producto.categoriaIds, isEmpty, reason: 'valor: $valor');
      }
    });

    test('toMap y fromMap son coherentes y conservan todos los campos', () {
      final original = Producto(
        id: 'prod-rt',
        nombre: 'Collar',
        descripcion: 'Plata',
        precio: 410.0,
        imageUrl: 'https://ejemplo.com/collar.jpg',
        visibleCatalogo: false,
        categoriaIds: ['idCollares', 'idMama'],
      );

      final map = original.toMap();
      expect(map, {
        'id': 'prod-rt',
        'nombre': 'Collar',
        'descripcion': 'Plata',
        'precio': 410.0,
        'imageUrl': 'https://ejemplo.com/collar.jpg',
        'imagenesAdicionales': <String>[],
        'imagenesOcultas': <String>[],
        'visibleCatalogo': false,
        'categoriaIds': ['idCollares', 'idMama'],
      });

      final copia = Producto.fromMap(map);
      expect(copia.id, original.id);
      expect(copia.nombre, original.nombre);
      expect(copia.descripcion, original.descripcion);
      expect(copia.precio, original.precio);
      expect(copia.imageUrl, original.imageUrl);
      expect(copia.visibleCatalogo, original.visibleCatalogo);
      expect(copia.categoriaIds, original.categoriaIds);
    });

    test('la lista está protegida contra modificaciones externas', () {
      final fuente = ['idA', 'idB'];
      final producto = Producto(
        id: 'p',
        nombre: 'n',
        descripcion: 'd',
        precio: 1,
        categoriaIds: fuente,
      );

      fuente.add('idC');
      fuente[0] = 'cambiado';
      expect(producto.categoriaIds, ['idA', 'idB']);

      expect(() => producto.categoriaIds.add('idX'), throwsUnsupportedError);
      expect(() => producto.categoriaIds.clear(), throwsUnsupportedError);

      final map = producto.toMap();
      (map['categoriaIds'] as List).add('idY');
      expect(producto.categoriaIds, ['idA', 'idB']);
    });
  });

  group('Producto.imagenesAdicionales y todasLasImagenes', () {
    Map<String, dynamic> base([Map<String, dynamic> extra = const {}]) => {
      'id': 'prod-album',
      'nombre': 'Pulsera Trenzada',
      'descripcion': 'Disponible en varios colores',
      'precio': 185.0,
      'imageUrl': 'https://ejemplo.com/pulsera-negra.jpg',
      'visibleCatalogo': true,
      'categoriaIds': ['idPulseras'],
      ...extra,
    };

    test('compatibilidad con producto antiguo sin campo imagenesAdicionales', () {
      final producto = Producto.fromMap(base());

      expect(producto.imageUrl, 'https://ejemplo.com/pulsera-negra.jpg');
      expect(producto.imagenesAdicionales, isEmpty);
      expect(producto.todasLasImagenes, [
        'https://ejemplo.com/pulsera-negra.jpg',
      ]);
      expect(producto.nombre, 'Pulsera Trenzada');
      expect(producto.precio, 185.0);
      expect(producto.categoriaIds, ['idPulseras']);
    });

    test('producto con una sola imagen principal', () {
      final producto = Producto(
        id: 'prod-1',
        nombre: 'Pulsera Negra',
        descripcion: 'Clásica',
        precio: 150.0,
        imageUrl: 'https://ejemplo.com/negra.jpg',
      );

      expect(producto.imagenesAdicionales, isEmpty);
      expect(producto.todasLasImagenes, ['https://ejemplo.com/negra.jpg']);
    });

    test('producto con múltiples imágenes conserva el orden correcto', () {
      final producto = Producto.fromMap(
        base({
          'imagenesAdicionales': [
            'https://ejemplo.com/pulsera-azul.jpg',
            'https://ejemplo.com/pulsera-roja.jpg',
            'https://ejemplo.com/pulsera-blanca.jpg',
          ],
        }),
      );

      expect(producto.imagenesAdicionales, [
        'https://ejemplo.com/pulsera-azul.jpg',
        'https://ejemplo.com/pulsera-roja.jpg',
        'https://ejemplo.com/pulsera-blanca.jpg',
      ]);
      expect(producto.todasLasImagenes, [
        'https://ejemplo.com/pulsera-negra.jpg',
        'https://ejemplo.com/pulsera-azul.jpg',
        'https://ejemplo.com/pulsera-roja.jpg',
        'https://ejemplo.com/pulsera-blanca.jpg',
      ]);
    });

    test('producto sin imágenes devuelve listas vacías', () {
      for (final principal in [null, '', '   ']) {
        final producto = Producto.fromMap(
          base({'imageUrl': principal, 'imagenesAdicionales': []}),
        );

        expect(producto.imagenesAdicionales, isEmpty);
        expect(producto.todasLasImagenes, isEmpty);
      }
    });

    test('producto sin imagen principal pero con imágenes adicionales', () {
      for (final principal in [null, '', '   ']) {
        final producto = Producto.fromMap(
          base({
            'imageUrl': principal,
            'imagenesAdicionales': [
              'https://ejemplo.com/pulsera-azul.jpg',
              'https://ejemplo.com/pulsera-roja.jpg',
            ],
          }),
        );

        expect(producto.imagenesAdicionales, [
          'https://ejemplo.com/pulsera-azul.jpg',
          'https://ejemplo.com/pulsera-roja.jpg',
        ]);
        expect(producto.todasLasImagenes, [
          'https://ejemplo.com/pulsera-azul.jpg',
          'https://ejemplo.com/pulsera-roja.jpg',
        ]);
      }
    });

    test('campo imagenesAdicionales nulo o con tipo incorrecto produce lista vacía', () {
      for (final valor in [
        null,
        'https://ejemplo.com/a.jpg',
        123,
        true,
        {'url': 'https://ejemplo.com/a.jpg'},
      ]) {
        final producto = Producto.fromMap(
          base({'imagenesAdicionales': valor}),
        );

        expect(producto.imagenesAdicionales, isEmpty, reason: 'valor: $valor');
        expect(producto.todasLasImagenes, [
          'https://ejemplo.com/pulsera-negra.jpg',
        ]);
      }
    });

    test('ignora elementos inválidos, recorta espacios y elimina vacíos y duplicados', () {
      final producto = Producto.fromMap(
        base({
          'imageUrl': '  https://ejemplo.com/pulsera-negra.jpg  ',
          'imagenesAdicionales': [
            1,
            null,
            true,
            '',
            '   ',
            ' https://ejemplo.com/pulsera-azul.jpg ',
            'https://ejemplo.com/pulsera-negra.jpg',
            'https://ejemplo.com/pulsera-roja.jpg',
            '\thttps://ejemplo.com/pulsera-azul.jpg\n',
            <String>[],
            {},
            'https://ejemplo.com/pulsera-blanca.jpg',
          ],
        }),
      );

      expect(producto.imagenesAdicionales, [
        'https://ejemplo.com/pulsera-azul.jpg',
        'https://ejemplo.com/pulsera-negra.jpg',
        'https://ejemplo.com/pulsera-roja.jpg',
        'https://ejemplo.com/pulsera-blanca.jpg',
      ]);
      expect(producto.todasLasImagenes, [
        'https://ejemplo.com/pulsera-negra.jpg',
        'https://ejemplo.com/pulsera-azul.jpg',
        'https://ejemplo.com/pulsera-roja.jpg',
        'https://ejemplo.com/pulsera-blanca.jpg',
      ]);
    });

    test('serialización toMap y deserialización fromMap conservan todos los campos', () {
      final original = Producto(
        id: 'prod-serial',
        nombre: 'Pulsera Acero',
        descripcion: 'Con dije',
        precio: 310.0,
        imageUrl: 'https://ejemplo.com/negra.jpg',
        imagenesAdicionales: [
          'https://ejemplo.com/azul.jpg',
          'https://ejemplo.com/roja.jpg',
        ],
        visibleCatalogo: false,
        categoriaIds: ['idPulseras', 'idRegalos'],
      );

      final map = original.toMap();
      expect(map, {
        'id': 'prod-serial',
        'nombre': 'Pulsera Acero',
        'descripcion': 'Con dije',
        'precio': 310.0,
        'imageUrl': 'https://ejemplo.com/negra.jpg',
        'imagenesAdicionales': [
          'https://ejemplo.com/azul.jpg',
          'https://ejemplo.com/roja.jpg',
        ],
        'imagenesOcultas': <String>[],
        'visibleCatalogo': false,
        'categoriaIds': ['idPulseras', 'idRegalos'],
      });

      final copia = Producto.fromMap(map);
      expect(copia.id, original.id);
      expect(copia.nombre, original.nombre);
      expect(copia.descripcion, original.descripcion);
      expect(copia.precio, original.precio);
      expect(copia.imageUrl, original.imageUrl);
      expect(copia.imagenesAdicionales, original.imagenesAdicionales);
      expect(copia.todasLasImagenes, original.todasLasImagenes);
      expect(copia.visibleCatalogo, original.visibleCatalogo);
      expect(copia.categoriaIds, original.categoriaIds);
    });

    test('imagenesAdicionales y todasLasImagenes son inmutables', () {
      final fuente = [
        'https://ejemplo.com/azul.jpg',
        'https://ejemplo.com/roja.jpg',
      ];
      final producto = Producto(
        id: 'prod-inm',
        nombre: 'Pulsera',
        descripcion: 'Test',
        precio: 100.0,
        imageUrl: 'https://ejemplo.com/negra.jpg',
        imagenesAdicionales: fuente,
      );

      fuente.add('https://ejemplo.com/verde.jpg');
      fuente[0] = 'https://ejemplo.com/modificada.jpg';
      expect(producto.imagenesAdicionales, [
        'https://ejemplo.com/azul.jpg',
        'https://ejemplo.com/roja.jpg',
      ]);

      expect(
        () => producto.imagenesAdicionales.add('https://ejemplo.com/x.jpg'),
        throwsUnsupportedError,
      );
      expect(
        () => producto.imagenesAdicionales.clear(),
        throwsUnsupportedError,
      );
      expect(
        () => producto.todasLasImagenes.add('https://ejemplo.com/x.jpg'),
        throwsUnsupportedError,
      );

      final map = producto.toMap();
      (map['imagenesAdicionales'] as List).add('https://ejemplo.com/y.jpg');
      expect(producto.imagenesAdicionales, [
        'https://ejemplo.com/azul.jpg',
        'https://ejemplo.com/roja.jpg',
      ]);
    });
  });

  group('Producto.imagenesOcultas y visibilidad individual (Etapa 5C.2)', () {
    const url1 =
        'https://firebasestorage.googleapis.com/v0/b/demo.appspot.com/o/productos%2Fp1%2Ff1.jpg?alt=media&token=AbC-1';
    const url2 =
        'https://firebasestorage.googleapis.com/v0/b/demo.appspot.com/o/productos%2Fp1%2Ff2.png?alt=media&token=DeF-2';
    const url3 =
        'https://firebasestorage.googleapis.com/v0/b/demo.appspot.com/o/productos%2Fp1%2Ff3.webp?alt=media&token=GhI-3';

    Map<String, dynamic> base([Map<String, dynamic> extra = const {}]) => {
      'id': 'prod-vis',
      'nombre': 'Pulsera Trenzada',
      'descripcion': 'Colores variados',
      'precio': 245.0,
      'imageUrl': url1,
      'imagenesAdicionales': [url2, url3],
      'visibleCatalogo': true,
      ...extra,
    };

    test('documentos antiguos sin imagenesOcultas mantienen todas visibles', () {
      final producto = Producto.fromMap(base());

      expect(producto.imagenesOcultas, isEmpty);
      expect(producto.todasLasImagenes, [url1, url2, url3]);
      expect(producto.imagenesVisibles, [url1, url2, url3]);
      expect(producto.imagenPortadaPublica, url1);
      expect(producto.tieneTodasLasImagenesOcultas, isFalse);
      expect(producto.esImagenOculta(url1), isFalse);
    });

    test('campo imagenesOcultas null o tipo inválido produce lista vacía', () {
      for (final valor in [null, url1, 42, true, {'url': url1}]) {
        final producto = Producto.fromMap(base({'imagenesOcultas': valor}));
        expect(producto.imagenesOcultas, isEmpty, reason: 'valor: $valor');
        expect(producto.imagenesVisibles, [url1, url2, url3]);
      }
    });

    test(
      'normaliza, deduplica, descarta URLs ajenas y conserva tokens intactos',
      () {
        final producto = Producto.fromMap(
          base({
            'imagenesOcultas': [
              123,
              null,
              true,
              '',
              '   ',
              '  $url2  ',
              url2,
              'https://ajena.ejemplo.com/otra.jpg',
              url3,
            ],
          }),
        );

        expect(producto.imagenesOcultas, [url2, url3]);
        expect(producto.todasLasImagenes, [url1, url2, url3]);
        expect(producto.imagenesVisibles, [url1]);
        expect(producto.imagenPortadaPublica, url1);
        expect(producto.esImagenOculta(url2), isTrue);
        expect(producto.esImagenOculta(' $url2 '), isTrue);
        expect(producto.esImagenOculta(url1), isFalse);
      },
    );

    test('ocultar la principal promueve la primera visible como portada sin alterar imageUrl', () {
      final producto = Producto(
        id: 'p1',
        nombre: 'Pulsera',
        descripcion: 'Desc',
        precio: 200.0,
        imageUrl: url1,
        imagenesAdicionales: const [url2, url3],
        imagenesOcultas: const [url1],
      );

      expect(producto.imageUrl, url1);
      expect(producto.todasLasImagenes, [url1, url2, url3]);
      expect(producto.imagenesVisibles, [url2, url3]);
      expect(producto.imagenPortadaPublica, url2);
      expect(producto.tieneTodasLasImagenesOcultas, isFalse);
    });

    test('ocultar todas las fotografías marca tieneTodasLasImagenesOcultas sin alterar visibleCatalogo', () {
      final producto = Producto(
        id: 'p1',
        nombre: 'Pulsera',
        descripcion: 'Desc',
        precio: 200.0,
        imageUrl: url1,
        imagenesAdicionales: const [url2, url3],
        imagenesOcultas: const [url1, url2, url3],
        visibleCatalogo: true,
      );

      expect(producto.visibleCatalogo, isTrue);
      expect(producto.todasLasImagenes, [url1, url2, url3]);
      expect(producto.imagenesVisibles, isEmpty);
      expect(producto.imagenPortadaPublica, isNull);
      expect(producto.tieneTodasLasImagenesOcultas, isTrue);
    });

    test('producto sin fotografías nunca marca tieneTodasLasImagenesOcultas', () {
      final producto = Producto(
        id: 'p-sin',
        nombre: 'Caja',
        descripcion: 'Sin fotos',
        precio: 100.0,
        imageUrl: null,
        imagenesOcultas: const [url1],
      );

      expect(producto.todasLasImagenes, isEmpty);
      expect(producto.imagenesOcultas, isEmpty);
      expect(producto.imagenesVisibles, isEmpty);
      expect(producto.imagenPortadaPublica, isNull);
      expect(producto.tieneTodasLasImagenesOcultas, isFalse);
    });

    test('serialización toMap/fromMap e inmutabilidad de imagenesOcultas e imagenesVisibles', () {
      final fuente = <String>[url2];
      final original = Producto(
        id: 'p-rt',
        nombre: 'Pulsera',
        descripcion: 'Desc',
        precio: 200.0,
        imageUrl: url1,
        imagenesAdicionales: const [url2, url3],
        imagenesOcultas: fuente,
      );

      fuente.add(url3);
      expect(original.imagenesOcultas, [url2]);
      expect(() => original.imagenesOcultas.add(url3), throwsUnsupportedError);
      expect(() => original.imagenesVisibles.add(url2), throwsUnsupportedError);

      final map = original.toMap();
      expect(map['imagenesOcultas'], [url2]);
      (map['imagenesOcultas'] as List).add(url3);
      expect(original.imagenesOcultas, [url2]);

      final copia = Producto.fromMap(original.toMap());
      expect(copia.imagenesOcultas, [url2]);
      expect(copia.imagenesVisibles, [url1, url3]);
    });
  });
}
