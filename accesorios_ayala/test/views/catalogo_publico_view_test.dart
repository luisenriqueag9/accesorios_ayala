import 'dart:async';

import 'package:accesorios_ayala/models/banner_config.dart';
import 'package:accesorios_ayala/models/categoria.dart';
import 'package:accesorios_ayala/models/producto.dart';
import 'package:accesorios_ayala/utils/descargar_imagen_catalogo.dart';
import 'package:accesorios_ayala/views/catalogo_publico_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:video_player/video_player.dart';

Producto _p(
  String id,
  String nombre, {
  String descripcion = 'Detalle artesanal',
  bool visible = true,
  List<String> categoriaIds = const [],
}) => Producto(
  id: id,
  nombre: nombre,
  descripcion: descripcion,
  precio: 100,
  visibleCatalogo: visible,
  categoriaIds: categoriaIds,
);

final _productos = <Producto>[
  _p(
    'p1',
    'Pulsera Dorada',
    descripcion: 'Acero inoxidable',
    categoriaIds: ['idPulseras'],
  ),
  _p('p2', 'Collar Perla', descripcion: 'Diseño clásico con PERLAS'),
  _p('p3', 'Llavero Secreto', visible: false),
  _p('p4', 'Taza Grabada', descripcion: 'Grabado láser personalizado'),
];

Categoria _c(
  String id,
  String nombre, {
  int orden = 0,
  bool visible = true,
}) => Categoria(id: id, nombre: nombre, orden: orden, visible: visible);

final _categorias = <Categoria>[
  _c('c3', 'Tazas', orden: 3),
  _c('c_oculta', 'Oculta', orden: 0, visible: false),
  _c('c1', 'Pulseras', orden: 1),
  _c('c2b', 'Collares', orden: 2),
  _c('c2a', 'Aretes', orden: 2),
];

Future<void> _montar(
  WidgetTester tester,
  Future<List<Producto>> Function() cargar, {
  Future<List<Categoria>> Function()? cargarCategorias,
  Future<BannerConfig> Function()? cargarBanner,
  VideoPlayerController Function(Uri uri)? crearControladorVideo,
  Widget Function(VideoPlayerController controller)? construirVistaVideo,
  Future<bool> Function(Uri url)? lanzarUrlWhatsApp,
  Future<ResultadoDescargaImagen> Function({
    required Producto producto,
    required String? urlSeleccionada,
    required int indiceFoto,
  })?
  descargarFotografia,
  Size tamano = const Size(1400, 3200),
}) async {
  tester.view.physicalSize = tamano;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      home: CatalogoPublicoView(
        cargarProductos: cargar,
        cargarCategorias: cargarCategorias ?? () async => const [],
        cargarBanner: cargarBanner ?? () async => BannerConfig.inicial(),
        crearControladorVideo: crearControladorVideo,
        construirVistaVideo: construirVistaVideo,
        lanzarUrlWhatsApp: lanzarUrlWhatsApp,
        descargarFotografia: descargarFotografia,
      ),
    ),
  );
  // Evita pumpAndSettle por posibles animaciones continuas del diseño.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

Future<void> _buscar(WidgetTester tester, String texto) async {
  await tester.enterText(find.byType(TextField), texto);
  await tester.pump();
}

void main() {
  group('filtrarProductosCatalogo', () {
    test('excluye ocultos, conserva orden y no modifica la lista original', () {
      final original = List<Producto>.of(_productos);
      final r = filtrarProductosCatalogo(_productos, '');
      expect(r.map((p) => p.id), ['p1', 'p2', 'p4']);
      expect(_productos.map((p) => p.id), original.map((p) => p.id));
    });

    test('busca por nombre o descripción sin distinguir mayúsculas', () {
      expect(
        filtrarProductosCatalogo(_productos, '  pULSERA ').map((p) => p.id),
        ['p1'],
      );
      expect(
        filtrarProductosCatalogo(_productos, 'perlas').map((p) => p.id),
        ['p2'],
      );
      expect(filtrarProductosCatalogo(_productos, 'secreto'), isEmpty);
    });

    test('filtra por categoriaId y combina con búsqueda sin duplicar', () {
      final lista = <Producto>[
        _p('a', 'Pulsera Mix', categoriaIds: ['c1', 'c2a']),
        _p(
          'b',
          'Collar Oro',
          descripcion: 'Con dije de corazón',
          categoriaIds: ['c2b'],
        ),
        _p('c', 'Sin Categoría'),
        _p('d', 'Oculto En Cat', visible: false, categoriaIds: ['c1']),
      ];

      expect(
        filtrarProductosCatalogo(lista, '', categoriaId: null).map((p) => p.id),
        ['a', 'b', 'c'],
      );
      expect(
        filtrarProductosCatalogo(lista, '', categoriaId: 'c1').map((p) => p.id),
        ['a'],
      );
      expect(
        filtrarProductosCatalogo(lista, '', categoriaId: 'c2a').map((p) => p.id),
        ['a'],
      );
      expect(
        filtrarProductosCatalogo(
          lista,
          'corazón',
          categoriaId: 'c2b',
        ).map((p) => p.id),
        ['b'],
      );
      expect(
        filtrarProductosCatalogo(lista, 'corazón', categoriaId: 'c1'),
        isEmpty,
      );
    });
  });

  group('CatalogoPublicoView - visibilidad y búsqueda', () {
    testWidgets('muestra productos visibles y excluye ocultos', (tester) async {
      await _montar(tester, () async => _productos);

      expect(find.text('Pulsera Dorada'), findsOneWidget);
      expect(find.text('Collar Perla'), findsOneWidget);
      expect(find.text('Taza Grabada'), findsOneWidget);
      expect(find.text('Llavero Secreto'), findsNothing);
      expect(find.text('3 creaciones'), findsOneWidget);
    });

    testWidgets('los productos antiguos sin categorías siguen apareciendo', (
      tester,
    ) async {
      final antiguo = Producto.fromMap({
        'id': 'antiguo',
        'nombre': 'Aretes Antiguos',
        'descripcion': 'Sin categorías',
        'precio': 90,
      });
      await _montar(tester, () async => [antiguo]);

      expect(antiguo.categoriaIds, isEmpty);
      expect(find.text('Aretes Antiguos'), findsOneWidget);
    });

    testWidgets('busca por nombre', (tester) async {
      await _montar(tester, () async => _productos);
      await _buscar(tester, 'Collar');

      expect(find.text('Collar Perla'), findsOneWidget);
      expect(find.text('Pulsera Dorada'), findsNothing);
      expect(find.text('Taza Grabada'), findsNothing);
    });

    testWidgets('busca por descripción', (tester) async {
      await _montar(tester, () async => _productos);
      await _buscar(tester, 'láser');

      expect(find.text('Taza Grabada'), findsOneWidget);
      expect(find.text('Pulsera Dorada'), findsNothing);
    });

    testWidgets('la búsqueda no distingue mayúsculas', (tester) async {
      await _montar(tester, () async => _productos);
      await _buscar(tester, 'ACERO');

      expect(find.text('Pulsera Dorada'), findsOneWidget);
      expect(find.text('Collar Perla'), findsNothing);
    });

    testWidgets('la búsqueda no revela productos ocultos', (tester) async {
      await _montar(tester, () async => _productos);
      await _buscar(tester, 'Llavero');

      expect(find.text('Llavero Secreto'), findsNothing);
      expect(
        find.text('No encontramos productos que coincidan'),
        findsOneWidget,
      );
    });

    testWidgets('si todos están ocultos muestra el estado de catálogo vacío', (
      tester,
    ) async {
      await _montar(
        tester,
        () async => [
          _p('o1', 'Oculto Uno', visible: false),
          _p('o2', 'Oculto Dos', visible: false),
        ],
      );

      expect(find.text('Aún no hay productos disponibles'), findsOneWidget);
      expect(find.text('No encontramos productos que coincidan'), findsNothing);
      expect(find.text('Oculto Uno'), findsNothing);
    });

    testWidgets('sin coincidencias muestra el mensaje de búsqueda', (
      tester,
    ) async {
      await _montar(tester, () async => _productos);
      await _buscar(tester, 'zzz-inexistente');

      expect(
        find.text('No encontramos productos que coincidan'),
        findsOneWidget,
      );
      expect(find.text('Aún no hay productos disponibles'), findsNothing);
    });

    testWidgets('una carga fallida muestra el estado de error', (
      tester,
    ) async {
      await _montar(tester, () => Future.error(Exception('sin conexión')));

      expect(
        find.text('No se pudieron cargar los productos en este momento.'),
        findsOneWidget,
      );
      expect(find.text('Reintentar'), findsOneWidget);
    });

    testWidgets(
      'cambiar y limpiar la búsqueda no altera los productos originales',
      (tester) async {
        final fuente = List<Producto>.of(_productos);
        await _montar(tester, () async => fuente);

        await _buscar(tester, 'Collar');
        expect(find.text('1 creación'), findsOneWidget);

        await _buscar(tester, '');
        expect(find.text('3 creaciones'), findsOneWidget);
        expect(find.text('Pulsera Dorada'), findsOneWidget);
        expect(find.text('Taza Grabada'), findsOneWidget);
        expect(find.text('Llavero Secreto'), findsNothing);
        expect(fuente.map((p) => p.id), ['p1', 'p2', 'p3', 'p4']);
      },
    );
  });

  group('prepararCategoriasCatalogo', () {
    test(
      'excluye ocultas, respeta orden administrativo y no modifica la lista original',
      () {
        final original = List<Categoria>.of(_categorias);
        final resultado = prepararCategoriasCatalogo(_categorias);

        expect(resultado.map((c) => c.id), ['c1', 'c2a', 'c2b', 'c3']);
        expect(_categorias.map((c) => c.id), original.map((c) => c.id));
      },
    );
  });

  group('CatalogoPublicoView - carga independiente de categorías', () {
    testWidgets(
      'carga categorías sin alterar productos, búsqueda, visibilidad ni carrito',
      (tester) async {
        var llamadasCategorias = 0;
        await _montar(
          tester,
          () async => _productos,
          cargarCategorias: () async {
            llamadasCategorias++;
            return _categorias;
          },
        );

        expect(llamadasCategorias, 1);
        expect(find.text('Pulsera Dorada'), findsOneWidget);
        expect(find.text('Collar Perla'), findsOneWidget);
        expect(find.text('Taza Grabada'), findsOneWidget);
        expect(find.text('Llavero Secreto'), findsNothing);

        await tester.tap(find.byIcon(Icons.add_shopping_cart_rounded).first);
        await tester.pump();
        expect(
          find.text('"Pulsera Dorada" se agregó al carrito.'),
          findsOneWidget,
        );

        await _buscar(tester, 'perlas');
        expect(find.text('Collar Perla'), findsOneWidget);
        expect(find.text('Pulsera Dorada'), findsNothing);
      },
    );

    testWidgets(
      'muestra los productos normalmente aunque falle la carga de categorías',
      (tester) async {
        await _montar(
          tester,
          () async => _productos,
          cargarCategorias: () => Future.error(Exception('error categorías')),
        );

        expect(find.text('Pulsera Dorada'), findsOneWidget);
        expect(find.text('Collar Perla'), findsOneWidget);
        expect(find.text('Taza Grabada'), findsOneWidget);
        expect(find.text('Llavero Secreto'), findsNothing);
        expect(find.text('3 creaciones'), findsOneWidget);
      },
    );

    testWidgets(
      'ejecuta la carga de categorías aunque falle la carga de productos',
      (tester) async {
        var llamadasCategorias = 0;
        await _montar(
          tester,
          () => Future.error(Exception('error productos')),
          cargarCategorias: () async {
            llamadasCategorias++;
            return _categorias;
          },
        );

        expect(llamadasCategorias, 1);
        expect(
          find.text('No se pudieron cargar los productos en este momento.'),
          findsOneWidget,
        );
        expect(find.text('Reintentar'), findsOneWidget);
      },
    );
  });

  group('CatalogoPublicoView - filtros visuales por categoría (Etapa 4D)', () {
    final productos4D = <Producto>[
      _p(
        'p1',
        'Pulsera Mixta',
        descripcion: 'Acero y perlas',
        categoriaIds: ['c1', 'c2a'],
      ),
      _p(
        'p2',
        'Collar Clásico',
        descripcion: 'Baño de oro',
        categoriaIds: ['c2b'],
      ),
      _p('p3', 'Detalle Libre', descripcion: 'Sin categoría asignada'),
      _p(
        'p4',
        'Producto Oculto',
        visible: false,
        categoriaIds: ['c1', 'c3'],
      ),
    ];

    testWidgets(
      'muestra "Todos" seleccionado inicialmente y chips visibles ordenados',
      (tester) async {
        await _montar(
          tester,
          () async => productos4D,
          cargarCategorias: () async => _categorias,
        );

        expect(find.text('Todos'), findsOneWidget);
        expect(find.text('Pulseras'), findsOneWidget);
        expect(find.text('Aretes'), findsOneWidget);
        expect(find.text('Collares'), findsOneWidget);
        expect(find.text('Tazas'), findsOneWidget);
        expect(find.text('Oculta'), findsNothing);

        // Verifica orden administrativo: Pulseras (1), Aretes (2), Collares (2), Tazas (3).
        final xTodos = tester.getTopLeft(find.text('Todos')).dx;
        final xPulseras = tester.getTopLeft(find.text('Pulseras')).dx;
        final xAretes = tester.getTopLeft(find.text('Aretes')).dx;
        final xCollares = tester.getTopLeft(find.text('Collares')).dx;
        final xTazas = tester.getTopLeft(find.text('Tazas')).dx;
        expect(xTodos < xPulseras, isTrue);
        expect(xPulseras < xAretes, isTrue);
        expect(xAretes < xCollares, isTrue);
        expect(xCollares < xTazas, isTrue);

        // "Todos" muestra todos los productos visibles, incluso sin categorías.
        expect(find.text('Pulsera Mixta'), findsOneWidget);
        expect(find.text('Collar Clásico'), findsOneWidget);
        expect(find.text('Detalle Libre'), findsOneWidget);
        expect(find.text('Producto Oculto'), findsNothing);
        expect(find.text('3 creaciones'), findsOneWidget);
      },
    );

    testWidgets(
      'filtra por categoría, permite múltiples categorías sin duplicar y combina con búsqueda',
      (tester) async {
        await _montar(
          tester,
          () async => productos4D,
          cargarCategorias: () async => _categorias,
        );

        await tester.tap(find.text('Pulseras'));
        await tester.pump();

        expect(find.text('Pulsera Mixta'), findsOneWidget);
        expect(find.text('Collar Clásico'), findsNothing);
        expect(find.text('Detalle Libre'), findsNothing);
        expect(find.text('Producto Oculto'), findsNothing);
        expect(find.text('1 creación'), findsOneWidget);

        // El mismo producto en otra categoría asignada aparece sin duplicados.
        await tester.tap(find.text('Aretes'));
        await tester.pump();
        expect(find.text('Pulsera Mixta'), findsOneWidget);
        expect(find.text('1 creación'), findsOneWidget);

        // Combina categoría con búsqueda por nombre o descripción.
        await tester.tap(find.text('Collares'));
        await tester.pump();
        expect(find.text('Collar Clásico'), findsOneWidget);

        await _buscar(tester, 'oro');
        expect(find.text('Collar Clásico'), findsOneWidget);
        expect(find.text('1 creación'), findsOneWidget);

        await _buscar(tester, 'acero');
        expect(find.text('Collar Clásico'), findsNothing);
        expect(
          find.text('No encontramos productos que coincidan en esta categoría'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'categoría sin productos muestra mensaje adecuado y permite volver a "Todos"',
      (tester) async {
        await _montar(
          tester,
          () async => productos4D,
          cargarCategorias: () async => _categorias,
        );

        await tester.tap(find.text('Tazas'));
        await tester.pump();

        expect(find.text('No hay productos en esta categoría'), findsOneWidget);
        expect(find.text('Volver a Todos'), findsOneWidget);

        await tester.tap(find.text('Volver a Todos'));
        await tester.pump();

        expect(find.text('Pulsera Mixta'), findsOneWidget);
        expect(find.text('Collar Clásico'), findsOneWidget);
        expect(find.text('Detalle Libre'), findsOneWidget);
        expect(find.text('3 creaciones'), findsOneWidget);
      },
    );

    testWidgets(
      'conserva el contenido del carrito al cambiar de categoría y buscar',
      (tester) async {
        await _montar(
          tester,
          () async => productos4D,
          cargarCategorias: () async => _categorias,
        );

        await tester.tap(find.byIcon(Icons.add_shopping_cart_rounded).first);
        await tester.pump();

        await tester.tap(find.text('Collares'));
        await tester.pump();
        await _buscar(tester, 'oro');

        await tester.tap(find.byIcon(Icons.shopping_bag_outlined).first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.text('Total del carrito'), findsOneWidget);
        expect(find.text('1 unidad agregada'), findsOneWidget);
        expect(find.text('Pulsera Mixta'), findsOneWidget);
      },
    );

    testWidgets(
      'si falla la carga de categorías mantiene "Todos", productos y permite reintentar',
      (tester) async {
        var intento = 0;
        await _montar(
          tester,
          () async => productos4D,
          cargarCategorias: () async {
            intento++;
            if (intento == 1) {
              throw Exception('sin conexión categorías');
            }
            return _categorias;
          },
        );

        expect(find.text('Todos'), findsOneWidget);
        expect(find.text('Pulsera Mixta'), findsOneWidget);
        expect(find.text('Collar Clásico'), findsOneWidget);
        expect(find.text('Detalle Libre'), findsOneWidget);
        expect(
          find.text('No se pudieron cargar las categorías.'),
          findsOneWidget,
        );
        expect(find.text('Reintentar'), findsOneWidget);

        await tester.tap(find.text('Reintentar'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(intento, 2);
        expect(
          find.text('No se pudieron cargar las categorías.'),
          findsNothing,
        );
        expect(find.text('Pulseras'), findsOneWidget);
        expect(find.text('Collares'), findsOneWidget);
      },
    );
  });

  group('CatalogoPublicoView - carrusel de banner (Etapa 5D.5.4.2)', () {
    final configCarrusel3 = BannerConfig(
      activo: true,
      modo: ModoBannerCatalogo.carrusel,
      intervaloSegundos: 2,
      carrusel: const [
        BannerCarruselItem(
          id: 'c2',
          url: 'https://cdn.ejemplo.com/banner-2.jpg',
          orden: 2,
        ),
        BannerCarruselItem(
          id: 'c1',
          url: 'https://cdn.ejemplo.com/banner-1.jpg',
          orden: 1,
        ),
        BannerCarruselItem(
          id: 'c3',
          url: 'https://cdn.ejemplo.com/banner-3.jpg',
          orden: 3,
        ),
      ],
    );

    testWidgets(
      'muestra PageView con varias imágenes, rota según intervalo y regresa a la primera',
      (tester) async {
        await _montar(
          tester,
          () async => _productos,
          cargarBanner: () async => configCarrusel3,
        );

        final pageViewFinder = find.byType(PageView);
        expect(pageViewFinder, findsOneWidget);

        final pageView = tester.widget<PageView>(pageViewFinder);
        final controller = pageView.controller!;
        expect(controller.page?.round(), 0);

        // Verifica que la primera diapositiva corresponde a orden 1.
        expect(
          find.descendant(
            of: pageViewFinder,
            matching: find.byWidgetPredicate(
              (w) =>
                  w is Image &&
                  w.image is NetworkImage &&
                  (w.image as NetworkImage).url ==
                      'https://cdn.ejemplo.com/banner-1.jpg',
            ),
          ),
          findsOneWidget,
        );

        // Avanza al índice 1 tras 2 segundos.
        await tester.pump(const Duration(seconds: 2));
        await tester.pump(const Duration(milliseconds: 600));
        expect(controller.page?.round(), 1);

        // Avanza al índice 2 tras otros 2 segundos.
        await tester.pump(const Duration(seconds: 2));
        await tester.pump(const Duration(milliseconds: 600));
        expect(controller.page?.round(), 2);

        // Regresa al índice 0 después de la última imagen.
        await tester.pump(const Duration(seconds: 2));
        await tester.pump(const Duration(milliseconds: 600));
        expect(controller.page?.round(), 0);

        // Desmonta para verificar que el temporizador se cancele limpiamente.
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets('carrusel con una sola imagen no rota automáticamente', (
      tester,
    ) async {
      await _montar(
        tester,
        () async => _productos,
        cargarBanner: () async => BannerConfig(
          activo: true,
          modo: ModoBannerCatalogo.carrusel,
          intervaloSegundos: 2,
          carrusel: const [
            BannerCarruselItem(
              id: 'unica',
              url: 'https://cdn.ejemplo.com/unica.jpg',
              orden: 0,
            ),
          ],
        ),
      );

      final pageViewFinder = find.byType(PageView);
      expect(pageViewFinder, findsOneWidget);
      final controller = tester.widget<PageView>(pageViewFinder).controller!;
      expect(controller.page?.round(), 0);

      await tester.pump(const Duration(seconds: 6));
      await tester.pump(const Duration(milliseconds: 600));
      expect(controller.page?.round(), 0);
    });

    testWidgets(
      'carrusel desactivado o sin imágenes válidas muestra el respaldo estático',
      (tester) async {
        await _montar(
          tester,
          () async => _productos,
          cargarBanner: () async => BannerConfig(
            activo: false,
            modo: ModoBannerCatalogo.carrusel,
            carrusel: configCarrusel3.carrusel,
          ),
        );

        expect(find.byType(PageView), findsNothing);
        expect(
          find.byWidgetPredicate(
            (w) =>
                w is Image &&
                w.image is AssetImage &&
                (w.image as AssetImage).assetName ==
                    'assets/images/banner_pulsera_premium.png',
          ),
          findsOneWidget,
        );

        await _montar(
          tester,
          () async => _productos,
          cargarBanner: () async => BannerConfig(
            activo: true,
            modo: ModoBannerCatalogo.carrusel,
            carrusel: const [],
          ),
        );

        expect(find.byType(PageView), findsNothing);
        expect(
          find.byWidgetPredicate(
            (w) =>
                w is Image &&
                w.image is AssetImage &&
                (w.image as AssetImage).assetName ==
                    'assets/images/banner_pulsera_premium.png',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets('cancela el temporizador del carrusel al desmontar la vista', (
      tester,
    ) async {
      await _montar(
        tester,
        () async => _productos,
        cargarBanner: () async => configCarrusel3,
      );

      expect(find.byType(PageView), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 5));
    });
  });

  group('CatalogoPublicoView - video de banner (Etapa 5D.5.5.2)', () {
    const urlVideoValida = 'https://cdn.ejemplo.com/promo-banner.mp4';
    const keyVideoWidget = ValueKey('video_banner_simulado');

    bool esImagenRespaldo(Widget w) =>
        w is Image &&
        w.image is AssetImage &&
        (w.image as AssetImage).assetName ==
            'assets/images/banner_pulsera_premium.png';

    testWidgets(
      'video activo con URL válida inicializa en orden, silencia, activa bucle y reproduce',
      (tester) async {
        _FakeVideoPlayerController? fakeCtrl;

        await _montar(
          tester,
          () async => _productos,
          cargarBanner: () async => BannerConfig(
            activo: true,
            modo: ModoBannerCatalogo.video,
            videoUrl: urlVideoValida,
          ),
          crearControladorVideo: (uri) {
            fakeCtrl = _FakeVideoPlayerController();
            return fakeCtrl!;
          },
          construirVistaVideo: (_) => const SizedBox.expand(key: keyVideoWidget),
        );

        expect(fakeCtrl, isNotNull);
        expect(fakeCtrl!.llamadas, [
          'initialize',
          'setVolume:0.0',
          'setLooping:true',
          'play',
        ]);
        expect(find.byKey(keyVideoWidget), findsOneWidget);
        expect(find.byWidgetPredicate(esImagenRespaldo), findsNothing);
      },
    );

    testWidgets(
      'video desactivado muestra respaldo estático sin inicializar controlador',
      (tester) async {
        var invocaciones = 0;

        await _montar(
          tester,
          () async => _productos,
          cargarBanner: () async => BannerConfig(
            activo: false,
            modo: ModoBannerCatalogo.video,
            videoUrl: urlVideoValida,
          ),
          crearControladorVideo: (_) {
            invocaciones++;
            return _FakeVideoPlayerController();
          },
          construirVistaVideo: (_) => const SizedBox.expand(key: keyVideoWidget),
        );

        expect(invocaciones, 0);
        expect(find.byKey(keyVideoWidget), findsNothing);
        expect(find.byWidgetPredicate(esImagenRespaldo), findsOneWidget);
      },
    );

    testWidgets(
      'URL inválida o ausente muestra respaldo estático sin inicializar video',
      (tester) async {
        var invocaciones = 0;

        await _montar(
          tester,
          () async => _productos,
          cargarBanner: () async => BannerConfig(
            activo: true,
            modo: ModoBannerCatalogo.video,
            videoUrl: '/ruta-relativa-invalida.mp4',
          ),
          crearControladorVideo: (_) {
            invocaciones++;
            return _FakeVideoPlayerController();
          },
          construirVistaVideo: (_) => const SizedBox.expand(key: keyVideoWidget),
        );

        expect(invocaciones, 0);
        expect(find.byKey(keyVideoWidget), findsNothing);
        expect(find.byWidgetPredicate(esImagenRespaldo), findsOneWidget);
      },
    );

    testWidgets(
      'error de inicialización mantiene el respaldo estático y libera el controlador',
      (tester) async {
        _FakeVideoPlayerController? fakeCtrl;

        await _montar(
          tester,
          () async => _productos,
          cargarBanner: () async => BannerConfig(
            activo: true,
            modo: ModoBannerCatalogo.video,
            videoUrl: urlVideoValida,
          ),
          crearControladorVideo: (_) {
            fakeCtrl = _FakeVideoPlayerController(fallarInitialize: true);
            return fakeCtrl!;
          },
          construirVistaVideo: (_) => const SizedBox.expand(key: keyVideoWidget),
        );

        expect(fakeCtrl, isNotNull);
        expect(fakeCtrl!.disposed, isTrue);
        expect(find.byKey(keyVideoWidget), findsNothing);
        expect(find.byWidgetPredicate(esImagenRespaldo), findsOneWidget);
      },
    );

    testWidgets(
      'fallo de reproducción automática mantiene el respaldo estático y libera el controlador',
      (tester) async {
        _FakeVideoPlayerController? fakeCtrl;

        await _montar(
          tester,
          () async => _productos,
          cargarBanner: () async => BannerConfig(
            activo: true,
            modo: ModoBannerCatalogo.video,
            videoUrl: urlVideoValida,
          ),
          crearControladorVideo: (_) {
            fakeCtrl = _FakeVideoPlayerController(fallarPlay: true);
            return fakeCtrl!;
          },
          construirVistaVideo: (_) => const SizedBox.expand(key: keyVideoWidget),
        );

        expect(fakeCtrl, isNotNull);
        expect(fakeCtrl!.disposed, isTrue);
        expect(find.byKey(keyVideoWidget), findsNothing);
        expect(find.byWidgetPredicate(esImagenRespaldo), findsOneWidget);
      },
    );

    testWidgets(
      'modos Imagen fija y Carrusel no inicializan el controlador de video',
      (tester) async {
        var invocaciones = 0;

        await _montar(
          tester,
          () async => _productos,
          cargarBanner: () async => BannerConfig(
            activo: true,
            modo: ModoBannerCatalogo.imagen,
            imagenUrl: 'https://cdn.ejemplo.com/banner.jpg',
            videoUrl: urlVideoValida,
          ),
          crearControladorVideo: (_) {
            invocaciones++;
            return _FakeVideoPlayerController();
          },
        );
        expect(invocaciones, 0);

        await _montar(
          tester,
          () async => _productos,
          cargarBanner: () async => BannerConfig(
            activo: true,
            modo: ModoBannerCatalogo.carrusel,
            videoUrl: urlVideoValida,
            carrusel: const [
              BannerCarruselItem(
                id: 'c1',
                url: 'https://cdn.ejemplo.com/1.jpg',
                orden: 0,
              ),
            ],
          ),
          crearControladorVideo: (_) {
            invocaciones++;
            return _FakeVideoPlayerController();
          },
        );
        expect(invocaciones, 0);
      },
    );

    testWidgets(
      'libera el controlador de video al desmontar la vista',
      (tester) async {
        _FakeVideoPlayerController? fakeCtrl;

        await _montar(
          tester,
          () async => _productos,
          cargarBanner: () async => BannerConfig(
            activo: true,
            modo: ModoBannerCatalogo.video,
            videoUrl: urlVideoValida,
          ),
          crearControladorVideo: (_) {
            fakeCtrl = _FakeVideoPlayerController();
            return fakeCtrl!;
          },
          construirVistaVideo: (_) => const SizedBox.expand(key: keyVideoWidget),
        );

        expect(fakeCtrl, isNotNull);
        expect(fakeCtrl!.disposed, isFalse);

        await tester.pumpWidget(const SizedBox.shrink());
        expect(fakeCtrl!.disposed, isTrue);
      },
    );
  });

  group('CatalogoPublicoView - modal de detalle de producto', () {
    testWidgets(
      'abre diálogo en escritorio con nombre, precio, disponibilidad y cierra con Cerrar',
      (tester) async {
        await _montar(
          tester,
          () async => _productos,
          tamano: const Size(1280, 850),
        );

        final scrollablePrincipal = find
            .descendant(
              of: find.byType(CustomScrollView),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.text('Pulsera Dorada'),
          250,
          scrollable: scrollablePrincipal,
        );
        await tester.pump();

        await tester.tap(find.text('Pulsera Dorada'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        final dialogFinder = find.byType(Dialog);
        expect(dialogFinder, findsOneWidget);
        expect(
          find.descendant(
            of: dialogFinder,
            matching: find.text('Pulsera Dorada'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(of: dialogFinder, matching: find.text('100.00')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: dialogFinder, matching: find.text('Disponible')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: dialogFinder,
            matching: find.text('Acero inoxidable'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: dialogFinder,
            matching: find.text('Agregar al carrito'),
          ),
          findsOneWidget,
        );

        await tester.tap(find.byTooltip('Cerrar'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.byType(Dialog), findsNothing);
      },
    );

    testWidgets(
      'visualización en móvil con descripción larga sin desbordamientos y agrega al carrito',
      (tester) async {
        final productoLargo = _p(
          'p_largo',
          'Collar Artesanal Largo',
          descripcion: List.filled(
            18,
            'Detalle artesanal elaborado a mano con acabado premium.',
          ).join(' '),
        );

        await _montar(
          tester,
          () async => [productoLargo],
          tamano: const Size(390, 720),
        );

        final scrollablePrincipal = find
            .descendant(
              of: find.byType(CustomScrollView),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.text('Collar Artesanal Largo'),
          250,
          scrollable: scrollablePrincipal,
        );
        await tester.pump();

        await tester.tap(find.text('Collar Artesanal Largo'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        final dialogFinder = find.byType(Dialog);
        expect(dialogFinder, findsOneWidget);
        expect(
          find.descendant(
            of: dialogFinder,
            matching: find.text('Collar Artesanal Largo'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(of: dialogFinder, matching: find.text('100.00')),
          findsOneWidget,
        );

        final botonAgregar = find.descendant(
          of: dialogFinder,
          matching: find.text('Agregar al carrito'),
        );
        expect(botonAgregar, findsOneWidget);

        await tester.tap(botonAgregar);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        expect(find.byType(Dialog), findsNothing);
        expect(
          find.text('"Collar Artesanal Largo" se agregó al carrito.'),
          findsOneWidget,
        );
      },
    );
  });

  group('CatalogoPublicoView - Etapa 3B carrusel público de fotografías', () {
    Producto productoConAlbum({
      String id = 'p_album',
      String nombre = 'Pulsera Colores',
      String descripcion = 'Pulsera trenzada en varios colores.',
      double precio = 245.0,
      String? imageUrl = 'https://ejemplo.com/principal.jpg',
      List<String> adicionales = const [
        'https://ejemplo.com/color2.jpg',
        'https://ejemplo.com/color3.jpg',
        'https://ejemplo.com/color4.jpg',
        'https://ejemplo.com/color5.jpg',
        'https://ejemplo.com/color6.jpg',
      ],
    }) => Producto(
      id: id,
      nombre: nombre,
      descripcion: descripcion,
      precio: precio,
      imageUrl: imageUrl,
      imagenesAdicionales: adicionales,
    );

    Future<void> abrirDetalle(WidgetTester tester, String nombre) async {
      final scrollablePrincipal = find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text(nombre),
        250,
        scrollable: scrollablePrincipal,
      );
      await tester.pump();
      await tester.tap(find.text(nombre));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
    }

    testWidgets(
      'producto sin fotografías y producto con una sola fotografía no muestran controles del carrusel',
      (tester) async {
        final sinFotos = productoConAlbum(
          id: 'sin_fotos',
          nombre: 'Anillo Sin Foto',
          imageUrl: null,
          adicionales: const [],
        );
        final unaFoto = productoConAlbum(
          id: 'una_foto',
          nombre: 'Aretes Únicos',
          imageUrl: 'https://ejemplo.com/unica.jpg',
          adicionales: const [],
        );

        await _montar(
          tester,
          () async => [sinFotos, unaFoto],
          tamano: const Size(1280, 850),
        );

        // 1. Producto sin fotografías.
        await abrirDetalle(tester, 'Anillo Sin Foto');
        expect(find.byType(Dialog), findsOneWidget);
        expect(
          find.byKey(const ValueKey('carrusel-detalle-pageview')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('carrusel-detalle-contador')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('carrusel-btn-anterior')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('carrusel-btn-siguiente')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('carrusel-detalle-indicadores')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('carrusel-detalle-miniaturas')),
          findsNothing,
        );

        await tester.tap(find.byTooltip('Cerrar'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        // 2. Producto con una sola fotografía.
        await abrirDetalle(tester, 'Aretes Únicos');
        expect(find.byType(Dialog), findsOneWidget);
        expect(
          find.byKey(const ValueKey('carrusel-detalle-pageview')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('carrusel-detalle-contador')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('carrusel-detalle-miniaturas')),
          findsNothing,
        );
      },
    );

    testWidgets(
      'escritorio: muestra principal primero, navega con flechas, miniaturas y gesto, sincroniza contador y deshabilita extremos',
      (tester) async {
        final p = productoConAlbum();
        await _montar(
          tester,
          () async => [p],
          tamano: const Size(1280, 850),
        );

        await abrirDetalle(tester, 'Pulsera Colores');

        expect(
          find.byKey(const ValueKey('carrusel-detalle-pageview')),
          findsOneWidget,
        );
        expect(find.text('1 / 6'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('carrusel-detalle-indicadores')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('carrusel-detalle-miniaturas')),
          findsOneWidget,
        );

        // En el inicio: flecha anterior deshabilitada, siguiente habilitada.
        final btnAnterior = find.byKey(const ValueKey('carrusel-btn-anterior'));
        final btnSiguiente = find.byKey(
          const ValueKey('carrusel-btn-siguiente'),
        );
        expect(tester.widget<IconButton>(btnAnterior).onPressed, isNull);
        expect(tester.widget<IconButton>(btnSiguiente).onPressed, isNotNull);

        // Navegación con flecha siguiente.
        await tester.tap(btnSiguiente);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('2 / 6'), findsOneWidget);
        expect(tester.widget<IconButton>(btnAnterior).onPressed, isNotNull);

        // Selección mediante miniatura (última foto: índice 5 -> 6 / 6).
        await tester.tap(find.byKey(const ValueKey('carrusel-miniatura-5')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('6 / 6'), findsOneWidget);
        // En el extremo final: flecha siguiente deshabilitada.
        expect(tester.widget<IconButton>(btnSiguiente).onPressed, isNull);
        expect(tester.widget<IconButton>(btnAnterior).onPressed, isNotNull);

        // Navegación con flecha anterior.
        await tester.tap(btnAnterior);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('5 / 6'), findsOneWidget);

        // Navegación mediante gesto horizontal (arrastre hacia la derecha -> foto 4).
        await tester.drag(
          find.byKey(const ValueKey('carrusel-detalle-pageview')),
          const Offset(300, 0),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('4 / 6'), findsOneWidget);
      },
    );

    testWidgets(
      'reinicia al cerrar y reabrir o al abrir otro producto, y cierra sin error durante animación',
      (tester) async {
        final p1 = productoConAlbum(id: 'p_a', nombre: 'Pulsera A');
        final p2 = productoConAlbum(
          id: 'p_b',
          nombre: 'Pulsera B',
          adicionales: const [
            'https://ejemplo.com/b2.jpg',
            'https://ejemplo.com/b3.jpg',
          ],
        );

        await _montar(
          tester,
          () async => [p1, p2],
          tamano: const Size(1280, 850),
        );

        await abrirDetalle(tester, 'Pulsera A');
        expect(find.text('1 / 6'), findsOneWidget);

        // Iniciar animación hacia foto 4 y cerrar inmediatamente a mitad de animación.
        await tester.tap(find.byKey(const ValueKey('carrusel-miniatura-3')));
        await tester.pump(const Duration(milliseconds: 40));
        await tester.tap(find.byTooltip('Cerrar'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byType(Dialog), findsNothing);
        expect(tester.takeException(), isNull);

        // Volver a abrir el mismo producto debe reiniciar en 1 / 6.
        await abrirDetalle(tester, 'Pulsera A');
        expect(find.text('1 / 6'), findsOneWidget);
        await tester.tap(find.byTooltip('Cerrar'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        // Abrir otro producto debe iniciar en 1 / 3.
        await abrirDetalle(tester, 'Pulsera B');
        expect(find.text('1 / 3'), findsOneWidget);
      },
    );

    testWidgets(
      'maneja errores de carga de imágenes sin bloquear navegación y agrega al carrito conservando producto y precio',
      (tester) async {
        // En testWidgets todas las peticiones HTTP retornan 400 -> ejercita errorBuilder.
        final p = productoConAlbum(
          id: 'p_err',
          nombre: 'Collar Variantes',
          precio: 375.50,
          adicionales: const [
            'https://ejemplo.com/foto2.jpg',
            'https://ejemplo.com/foto3.jpg',
          ],
        );

        await _montar(
          tester,
          () async => [p],
          tamano: const Size(1280, 850),
        );

        await abrirDetalle(tester, 'Collar Variantes');
        expect(find.text('1 / 3'), findsOneWidget);

        // Navega a la foto 3 aun cuando las imágenes fallen al cargar.
        await tester.tap(find.byKey(const ValueKey('carrusel-miniatura-2')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('3 / 3'), findsOneWidget);

        // Agregar al carrito conserva el producto y precio originales.
        await tester.tap(
          find.descendant(
            of: find.byType(Dialog),
            matching: find.text('Agregar al carrito'),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        expect(find.byType(Dialog), findsNothing);
        expect(
          find.text('"Collar Variantes" se agregó al carrito.'),
          findsOneWidget,
        );
        // Abrir carrito y verificar precio original intacto.
        await tester.tap(find.text('Mi carrito'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.text('L. 375.50'), findsOneWidget);
      },
    );

    testWidgets(
      'diseño responsivo sin overflow con 6 fotografías y descripción extensa en 360x640, 390x720, tablet y escritorio',
      (tester) async {
        final pExtenso = productoConAlbum(
          id: 'p_extenso',
          nombre: 'Pulsera Artesanal Colección Completa',
          descripcion: List.filled(
            20,
            'Accesorio elaborado a mano disponible en seis colores distintos con grabado láser.',
          ).join(' '),
        );

        final tamanos = <Size>[
          const Size(360, 640),
          const Size(390, 720),
          const Size(768, 1024),
          const Size(1280, 850),
        ];

        for (final tamano in tamanos) {
          await _montar(
            tester,
            () async => [pExtenso],
            tamano: tamano,
          );

          await abrirDetalle(tester, 'Pulsera Artesanal Colección Completa');

          expect(
            tester.takeException(),
            isNull,
            reason: 'Overflow inesperado en tamaño $tamano',
          );
          expect(find.byType(Dialog), findsOneWidget);
          expect(find.text('1 / 6'), findsOneWidget);
          expect(
            find.descendant(
              of: find.byType(Dialog),
              matching: find.text('Agregar al carrito'),
            ),
            findsOneWidget,
          );
          expect(find.byTooltip('Cerrar'), findsOneWidget);

          await tester.tap(find.byTooltip('Cerrar'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));
        }
      },
    );
  });

  group(
    'CatalogoPublicoView - Etapa 3C.2 variantes visuales en el carrito',
    () {
      const urlFoto1 =
          'https://firebasestorage.googleapis.com/v0/b/accesorios-ayala.firebasestorage.app/o/productos%2Fp1%2Ffoto1.jpg?alt=media&token=AAA-111';
      const urlFoto2 =
          'https://firebasestorage.googleapis.com/v0/b/accesorios-ayala.firebasestorage.app/o/productos%2Fp1%2Ffoto2.png?alt=media&token=BBB-222&ref=a%2Fb';
      const urlFoto3 =
          'https://firebasestorage.googleapis.com/v0/b/accesorios-ayala.firebasestorage.app/o/productos%2Fp1%2Ffoto3.webp?alt=media&token=CCC-333';

      Producto productoVariantes() => Producto(
        id: 'p_var',
        nombre: 'Pulsera Trenzada',
        descripcion: 'Disponible en varios colores',
        precio: 245.0,
        imageUrl: urlFoto1,
        imagenesAdicionales: const [urlFoto2, urlFoto3],
      );

      Future<void> abrirDetalleProducto(
        WidgetTester tester,
        String nombre,
      ) async {
        final scrollablePrincipal = find
            .descendant(
              of: find.byType(CustomScrollView),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.text(nombre),
          250,
          scrollable: scrollablePrincipal,
        );
        await tester.pump();
        await tester.tap(find.text(nombre));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
      }

      testWidgets(
        'principal agregada desde tarjeta y desde detalle acumula en una misma línea y no modifica el Producto original',
        (tester) async {
          final original = productoVariantes();
          await _montar(
            tester,
            () async => [original],
            tamano: const Size(1280, 850),
          );

          // 1. Agregar desde tarjeta (foto principal).
          final scrollablePrincipal = find
              .descendant(
                of: find.byType(CustomScrollView),
                matching: find.byType(Scrollable),
              )
              .first;
          await tester.scrollUntilVisible(
            find.text('Pulsera Trenzada'),
            250,
            scrollable: scrollablePrincipal,
          );
          await tester.pump();
          await tester.tap(find.byTooltip('Agregar al carrito').first);
          await tester.pump();

          // 2. Abrir detalle (foto 1 seleccionada inicialmente) y agregar nuevamente.
          await abrirDetalleProducto(tester, 'Pulsera Trenzada');
          expect(find.text('Seleccionada: Foto 1 de 3'), findsOneWidget);

          await tester.tap(
            find.descendant(
              of: find.byType(Dialog),
              matching: find.text('Agregar al carrito'),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));

          // Abrir carrito: debe existir 1 sola línea con cantidad 2 y subtotal L. 490.00.
          await tester.tap(find.text('Mi carrito'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));

          expect(
            find.byKey(const ValueKey('carrito-linea-p_var-0')),
            findsOneWidget,
          );
          expect(find.text('Foto 1 de 3'), findsOneWidget);
          expect(find.text('2 unidades agregadas'), findsOneWidget);
          expect(find.text('Subtotal: L. 490.00'), findsOneWidget);

          // Producto original intacto.
          expect(original.id, 'p_var');
          expect(original.imageUrl, urlFoto1);
          expect(original.precio, 245.0);
        },
      );

      testWidgets(
        'fotografías 2 y 3 generan líneas independientes, repiten variante correctamente, manejan +/-/eliminar y generan WhatsApp con URLs y tokens intactos',
        (tester) async {
          Uri? uriWhatsAppCapturada;
          final p = productoVariantes();

          await _montar(
            tester,
            () async => [p],
            tamano: const Size(1280, 850),
            lanzarUrlWhatsApp: (uri) async {
              uriWhatsAppCapturada = uri;
              return true;
            },
          );

          // Agregar Foto 2 (vía flecha siguiente).
          await abrirDetalleProducto(tester, 'Pulsera Trenzada');
          await tester.tap(
            find.byKey(const ValueKey('carrusel-btn-siguiente')),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
          expect(find.text('Seleccionada: Foto 2 de 3'), findsOneWidget);

          await tester.tap(
            find.descendant(
              of: find.byType(Dialog),
              matching: find.text('Agregar al carrito'),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));

          // Reabrir detalle: debe reiniciar en Foto 1; navegar a Foto 2 por miniatura y volver a agregar.
          await abrirDetalleProducto(tester, 'Pulsera Trenzada');
          expect(find.text('Seleccionada: Foto 1 de 3'), findsOneWidget);
          await tester.tap(find.byKey(const ValueKey('carrusel-miniatura-1')));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
          await tester.tap(
            find.descendant(
              of: find.byType(Dialog),
              matching: find.text('Agregar al carrito'),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));

          // Reabrir detalle y navegar a Foto 3 por gesto horizontal (drag hacia la izquierda x2).
          await abrirDetalleProducto(tester, 'Pulsera Trenzada');
          final pageViewFinder = find.byKey(
            const ValueKey('carrusel-detalle-pageview'),
          );
          await tester.drag(pageViewFinder, const Offset(-400, 0));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
          await tester.drag(pageViewFinder, const Offset(-400, 0));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
          expect(find.text('Seleccionada: Foto 3 de 3'), findsOneWidget);
          await tester.tap(
            find.descendant(
              of: find.byType(Dialog),
              matching: find.text('Agregar al carrito'),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));

          // Abrir carrito y verificar 2 líneas independientes con sus miniaturas y subtotales.
          await tester.tap(find.text('Mi carrito'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));

          final linea2 = find.byKey(const ValueKey('carrito-linea-p_var-1'));
          final linea3 = find.byKey(const ValueKey('carrito-linea-p_var-2'));
          expect(linea2, findsOneWidget);
          expect(linea3, findsOneWidget);
          expect(find.text('3 unidades agregadas'), findsOneWidget);
          expect(find.text('Foto 2 de 3'), findsOneWidget);
          expect(find.text('Foto 3 de 3'), findsOneWidget);
          expect(find.text('Subtotal: L. 490.00'), findsOneWidget);
          expect(find.text('Subtotal: L. 245.00'), findsOneWidget);
          expect(find.text('L. 735.00'), findsOneWidget);

          // Verificar que las miniaturas corresponden a urlFoto2 y urlFoto3.
          final imgLinea2 = tester.widget<Image>(
            find.descendant(of: linea2, matching: find.byType(Image)),
          );
          final imgLinea3 = tester.widget<Image>(
            find.descendant(of: linea3, matching: find.byType(Image)),
          );
          expect((imgLinea2.image as NetworkImage).url, urlFoto2);
          expect((imgLinea3.image as NetworkImage).url, urlFoto3);

          // Enviar solicitud por WhatsApp y verificar codificación/decodificación exacta.
          await tester.tap(find.text('Solicitar por WhatsApp'));
          await tester.pump();

          expect(uriWhatsAppCapturada, isNotNull);
          expect(uriWhatsAppCapturada!.host, 'wa.me');
          expect(uriWhatsAppCapturada!.path, '/50499127141');
          final textoDecodificado = uriWhatsAppCapturada!.queryParameters['text']!;
          expect(textoDecodificado, contains('• Pulsera Trenzada (Foto 2 de 3)'));
          expect(textoDecodificado, contains('  Foto: $urlFoto2'));
          expect(textoDecodificado, contains('• Pulsera Trenzada (Foto 3 de 3)'));
          expect(textoDecodificado, contains('  Foto: $urlFoto3'));
          expect(textoDecodificado, contains('Total estimado: L. 735.00'));

          // Disminuir y eliminar Foto 3 no afecta a Foto 2.
          await tester.tap(
            find.descendant(of: linea3, matching: find.text('−')),
          );
          await tester.pump();
          expect(linea3, findsNothing);
          expect(linea2, findsOneWidget);
          expect(find.text('2 unidades agregadas'), findsOneWidget);
          expect(find.text('L. 490.00'), findsOneWidget);
        },
      );

      testWidgets(
        'bloquea temporalmente Agregar al carrito durante transición animada y soporta pulsaciones rápidas',
        (tester) async {
          await _montar(
            tester,
            () async => [productoVariantes()],
            tamano: const Size(1280, 850),
          );

          await abrirDetalleProducto(tester, 'Pulsera Trenzada');

          // Pulsaciones rápidas: foto 2 y luego foto 3 antes de terminar animación.
          await tester.tap(find.byKey(const ValueKey('carrusel-miniatura-1')));
          await tester.pump(const Duration(milliseconds: 30));

          final botonAgregarFinder = find.ancestor(
            of: find.descendant(
              of: find.byType(Dialog),
              matching: find.text('Agregar al carrito'),
            ),
            matching: find.bySubtype<ButtonStyleButton>(),
          );
          // Durante la transición, el botón Agregar al carrito está deshabilitado.
          expect(
            tester.widget<ButtonStyleButton>(botonAgregarFinder).onPressed,
            isNull,
          );

          await tester.tap(find.byKey(const ValueKey('carrusel-miniatura-2')));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 350));

          // Al finalizar, el botón vuelve a habilitarse con Foto 3 seleccionada.
          expect(
            tester.widget<ButtonStyleButton>(botonAgregarFinder).onPressed,
            isNotNull,
          );
          expect(find.text('Seleccionada: Foto 3 de 3'), findsOneWidget);
        },
      );

      testWidgets(
        'productos sin fotos y de una sola foto funcionan sin etiqueta de variante, y el carrito multi-variante no hace overflow en 360x640',
        (tester) async {
          final sinFoto = Producto(
            id: 'p_sin',
            nombre: 'Caja Regalo',
            descripcion: 'Sin foto',
            precio: 120.0,
            imageUrl: null,
          );
          final unaFoto = Producto(
            id: 'p_una',
            nombre: 'Dije Estrella',
            descripcion: 'Una foto',
            precio: 150.0,
            imageUrl: urlFoto1,
          );
          final multi = productoVariantes();

          await _montar(
            tester,
            () async => [sinFoto, unaFoto, multi],
            tamano: const Size(360, 640),
          );

          // Agregar producto sin foto.
          await abrirDetalleProducto(tester, 'Caja Regalo');
          expect(
            find.byKey(const ValueKey('detalle-foto-seleccionada')),
            findsNothing,
          );
          await tester.tap(
            find.descendant(
              of: find.byType(Dialog),
              matching: find.text('Agregar al carrito'),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));

          // Agregar producto con 1 sola foto.
          await abrirDetalleProducto(tester, 'Dije Estrella');
          expect(
            find.byKey(const ValueKey('detalle-foto-seleccionada')),
            findsNothing,
          );
          await tester.tap(
            find.descendant(
              of: find.byType(Dialog),
              matching: find.text('Agregar al carrito'),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));

          // Agregar Foto 2 del producto multi-variante.
          await abrirDetalleProducto(tester, 'Pulsera Trenzada');
          await tester.tap(find.byKey(const ValueKey('carrusel-miniatura-1')));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
          await tester.tap(
            find.descendant(
              of: find.byType(Dialog),
              matching: find.text('Agregar al carrito'),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));

          // Abrir carrito en móvil pequeño 360x640 sin overflow.
          await tester.tap(find.text('Mi carrito'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));

          expect(tester.takeException(), isNull);
          expect(find.text('3 unidades agregadas'), findsOneWidget);
          expect(find.text('L. 515.00'), findsOneWidget);
          await tester.scrollUntilVisible(
            find.text('Foto 2 de 3'),
            150,
            scrollable: find
                .descendant(
                  of: find.byType(ListView),
                  matching: find.byType(Scrollable),
                )
                .last,
          );
          expect(find.text('Foto 2 de 3'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    },
  );

  group('CatalogoPublicoView - Etapa 4B descarga individual de fotografías', () {
    const urlFoto1 =
        'https://firebasestorage.googleapis.com/v0/b/demo.appspot.com/o/productos%2Fp_dl%2Ffoto1.jpg?alt=media&token=Tok1';
    const urlFoto2 =
        'https://firebasestorage.googleapis.com/v0/b/demo.appspot.com/o/productos%2Fp_dl%2Ffoto2.png?alt=media&token=Tok2';
    const urlFoto3 =
        'https://firebasestorage.googleapis.com/v0/b/demo.appspot.com/o/productos%2Fp_dl%2Ffoto3.webp?alt=media&token=Tok3';

    Producto productoMulti() => Producto(
      id: 'p_dl',
      nombre: 'Pulsera Trenzada',
      descripcion: 'Pulsera artesanal con acabado fino para regalo.',
      precio: 245.0,
      imageUrl: urlFoto1,
      imagenesAdicionales: const [urlFoto2, urlFoto3],
    );

    Future<void> abrirDetalle(WidgetTester tester, String nombre) async {
      final scrollablePrincipal = find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text(nombre),
        250,
        scrollable: scrollablePrincipal,
      );
      await tester.pump();
      await tester.tap(find.text(nombre).first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
    }

    testWidgets(
      'oculta el botón en productos sin fotos y permite descargar en producto de una sola foto',
      (tester) async {
        final sinFoto = Producto(
          id: 'p_sin',
          nombre: 'Caja Regalo',
          descripcion: 'Sin fotografía',
          precio: 100.0,
          imageUrl: null,
        );
        final unaFoto = Producto(
          id: 'p_una',
          nombre: 'Dije Sol',
          descripcion: 'Una fotografía',
          precio: 150.0,
          imageUrl: urlFoto1,
        );
        final descargas = <({String? url, int indice})>[];

        await _montar(
          tester,
          () async => [sinFoto, unaFoto],
          tamano: const Size(1280, 850),
          descargarFotografia: ({
            required producto,
            required urlSeleccionada,
            required indiceFoto,
          }) async {
            descargas.add((url: urlSeleccionada, indice: indiceFoto));
            return const ResultadoDescargaImagen(
              nombreArchivo: 'accesorios_ayala_dije_sol_foto_01.jpg',
              mimeType: 'image/jpeg',
              tamanoBytes: 128,
            );
          },
        );

        await abrirDetalle(tester, 'Caja Regalo');
        expect(
          find.byKey(const ValueKey('btn-descargar-foto-modal')),
          findsNothing,
        );
        await tester.tap(find.byTooltip('Cerrar'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        await abrirDetalle(tester, 'Dije Sol');
        final btnDescargar = find.byKey(
          const ValueKey('btn-descargar-foto-modal'),
        );
        expect(btnDescargar, findsOneWidget);
        expect(find.text('Descargar foto'), findsOneWidget);

        await tester.tap(btnDescargar);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(descargas, hasLength(1));
        expect(descargas.first.url, urlFoto1);
        expect(descargas.first.indice, 0);
        expect(
          find.text('Descarga iniciada: accesorios_ayala_dije_sol_foto_01.jpg'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'descarga la foto seleccionada mediante flechas, miniaturas y gestos sin alterar selección ni carrito',
      (tester) async {
        final p = productoMulti();
        final descargas = <({String? url, int indice})>[];

        await _montar(
          tester,
          () async => [p],
          tamano: const Size(1280, 850),
          descargarFotografia: ({
            required producto,
            required urlSeleccionada,
            required indiceFoto,
          }) async {
            descargas.add((url: urlSeleccionada, indice: indiceFoto));
            return ResultadoDescargaImagen(
              nombreArchivo:
                  'accesorios_ayala_pulsera_trenzada_foto_0${indiceFoto + 1}.png',
              mimeType: 'image/png',
              tamanoBytes: 256,
            );
          },
        );

        // Agregar Foto 1 al carrito primero para verificar conservación del carrito.
        final scrollablePrincipal = find
            .descendant(
              of: find.byType(CustomScrollView),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.text('Pulsera Trenzada'),
          250,
          scrollable: scrollablePrincipal,
        );
        await tester.pump();
        await tester.tap(find.byTooltip('Agregar al carrito').first);
        await tester.pump();

        await abrirDetalle(tester, 'Pulsera Trenzada');

        // 1) Flecha siguiente -> Foto 2
        await tester.tap(find.byKey(const ValueKey('carrusel-btn-siguiente')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.byKey(const ValueKey('btn-descargar-foto-modal')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        // 2) Miniatura 3 -> Foto 3
        await tester.tap(find.byKey(const ValueKey('carrusel-miniatura-2')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.byKey(const ValueKey('btn-descargar-foto-modal')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        // 3) Gesto horizontal hacia la derecha -> Foto 2
        await tester.drag(
          find.byKey(const ValueKey('carrusel-detalle-pageview')),
          const Offset(400, 0),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.byKey(const ValueKey('btn-descargar-foto-modal')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(descargas, hasLength(3));
        expect(descargas[0], (url: urlFoto2, indice: 1));
        expect(descargas[1], (url: urlFoto3, indice: 2));
        expect(descargas[2], (url: urlFoto2, indice: 1));
        expect(find.text('Seleccionada: Foto 2 de 3'), findsOneWidget);

        // El carrito conserva exactamente la 1 unidad previa sin alterarse.
        await tester.tap(find.byTooltip('Cerrar'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        await tester.tap(find.text('Mi carrito'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.text('1 unidad agregada'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('carrito-linea-p_dl-0')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'bloquea durante transición, impide descargas simultáneas (pulsaciones repetidas y cierre/reapertura), captura foto inicial y soporta cierre en curso',
      (tester) async {
        final p = productoMulti();
        final completer = Completer<ResultadoDescargaImagen>();
        final llamadas = <({String? url, int indice})>[];

        await _montar(
          tester,
          () async => [p],
          tamano: const Size(1280, 850),
          descargarFotografia: ({
            required producto,
            required urlSeleccionada,
            required indiceFoto,
          }) {
            llamadas.add((url: urlSeleccionada, indice: indiceFoto));
            return completer.future;
          },
        );

        await abrirDetalle(tester, 'Pulsera Trenzada');

        // Durante transición del carrusel, el botón Descargar foto queda deshabilitado.
        await tester.tap(find.byKey(const ValueKey('carrusel-miniatura-1')));
        await tester.pump(const Duration(milliseconds: 30));

        final btnFinder = find.byKey(const ValueKey('btn-descargar-foto-modal'));
        expect(
          tester.widget<ButtonStyleButton>(btnFinder).onPressed,
          isNull,
        );

        await tester.pump(const Duration(milliseconds: 320));
        expect(
          tester.widget<ButtonStyleButton>(btnFinder).onPressed,
          isNotNull,
        );

        // Iniciar descarga sobre Foto 2 y pulsar repetidamente.
        await tester.tap(btnFinder);
        await tester.pump();
        expect(find.text('Descargando...'), findsOneWidget);
        expect(
          tester.widget<ButtonStyleButton>(btnFinder).onPressed,
          isNull,
        );
        await tester.tap(btnFinder, warnIfMissed: false);
        await tester.pump();
        expect(llamadas, hasLength(1));

        // Cambiar de fotografía a Foto 3 durante la descarga no cambia la foto capturada.
        await tester.tap(find.byKey(const ValueKey('carrusel-miniatura-2')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('Seleccionada: Foto 3 de 3'), findsOneWidget);
        expect(llamadas.single, (url: urlFoto2, indice: 1));

        // Cerrar y reabrir el detalle mientras la descarga sigue activa: sigue bloqueado.
        await tester.tap(find.byTooltip('Cerrar'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        await abrirDetalle(tester, 'Pulsera Trenzada');
        expect(find.text('Descargando...'), findsOneWidget);
        expect(
          tester.widget<ButtonStyleButton>(btnFinder).onPressed,
          isNull,
        );

        // Cerrar el diálogo antes de completar la descarga no produce error de setState tras dispose.
        await tester.tap(find.byTooltip('Cerrar'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        completer.complete(
          const ResultadoDescargaImagen(
            nombreArchivo: 'accesorios_ayala_pulsera_trenzada_foto_02.png',
            mimeType: 'image/png',
            tamanoBytes: 512,
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(tester.takeException(), isNull);
        expect(
          find.text(
            'Descarga iniciada: accesorios_ayala_pulsera_trenzada_foto_02.png',
          ),
          findsOneWidget,
        );

        // Al reabrir, el botón recuperó su estado habilitado normal.
        await abrirDetalle(tester, 'Pulsera Trenzada');
        expect(find.text('Descargar foto'), findsOneWidget);
        expect(
          tester.widget<ButtonStyleButton>(btnFinder).onPressed,
          isNotNull,
        );
      },
    );

    testWidgets(
      'maneja errores de descarga recuperando el botón y responde sin overflow en 360x640, 390x720, tableta y escritorio',
      (tester) async {
        final p = productoMulti();

        await _montar(
          tester,
          () async => [p],
          tamano: const Size(1280, 850),
          descargarFotografia: ({
            required producto,
            required urlSeleccionada,
            required indiceFoto,
          }) async {
            throw const ExcepcionDescargaImagen(
              CodigoErrorDescargaImagen.errorRedOCors,
              'No se pudo acceder a la fotografía por un problema de conexión o permisos del navegador.',
            );
          },
        );

        await abrirDetalle(tester, 'Pulsera Trenzada');
        final btnFinder = find.byKey(const ValueKey('btn-descargar-foto-modal'));
        await tester.tap(btnFinder);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(
          find.text(
            'No se pudo acceder a la fotografía por un problema de conexión o permisos del navegador.',
          ),
          findsOneWidget,
        );
        // El botón se recupera y el diálogo sigue abierto en Foto 1.
        expect(find.text('Descargar foto'), findsOneWidget);
        expect(
          tester.widget<ButtonStyleButton>(btnFinder).onPressed,
          isNotNull,
        );
        expect(find.text('Seleccionada: Foto 1 de 3'), findsOneWidget);
        await tester.tap(find.byTooltip('Cerrar'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        // Responsividad sin overflow en 360x640, 390x720, tableta y escritorio.
        for (final tamano in const [
          Size(360, 640),
          Size(390, 720),
          Size(768, 1024),
          Size(1280, 850),
        ]) {
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump();
          await _montar(
            tester,
            () async => [p],
            tamano: tamano,
          );
          await abrirDetalle(tester, 'Pulsera Trenzada');
          expect(
            find.byKey(const ValueKey('btn-descargar-foto-modal')),
            findsOneWidget,
            reason: 'Falta botón Descargar foto en $tamano',
          );
          expect(
            tester.takeException(),
            isNull,
            reason: 'Overflow detectado en $tamano',
          );
        }
      },
    );
  });

  group('CatalogoPublicoView - Etapa 5C.4 visibilidad individual en el catálogo público', () {
    const url1 =
        'https://firebasestorage.googleapis.com/v0/b/demo.appspot.com/o/productos%2Fp5c4%2Ff1.jpg?alt=media&token=T1';
    const url2 =
        'https://firebasestorage.googleapis.com/v0/b/demo.appspot.com/o/productos%2Fp5c4%2Ff2.png?alt=media&token=T2';
    const url3 =
        'https://firebasestorage.googleapis.com/v0/b/demo.appspot.com/o/productos%2Fp5c4%2Ff3.webp?alt=media&token=T3';
    const url4 =
        'https://firebasestorage.googleapis.com/v0/b/demo.appspot.com/o/productos%2Fp5c4%2Ff4.jpg?alt=media&token=T4';

    test(
      'filtrarProductosCatalogo y resolverVarianteCarritoCatalogo respetan visibilidad individual, búsquedas, categorías y rechazan variantes ocultas sin sustituirlas',
      () {
        final antiguo = Producto.fromMap({
          'id': 'p_ant',
          'nombre': 'Pulsera Clásica',
          'descripcion': 'Sin campo ocultas',
          'precio': 180.0,
          'imageUrl': url1,
          'categoriaIds': ['c1'],
        });
        final parcialmenteOculto = Producto(
          id: 'p_parc',
          nombre: 'Pulsera Colores',
          descripcion: 'Varios tonos',
          precio: 245.0,
          imageUrl: url1,
          imagenesAdicionales: const [url2, url3, url4],
          imagenesOcultas: const [url1, url3],
          categoriaIds: const ['c1'],
        );
        final todasOcultas = Producto(
          id: 'p_all_hid',
          nombre: 'Pulsera Agotada',
          descripcion: 'Todos los colores ocultos',
          precio: 245.0,
          imageUrl: url1,
          imagenesAdicionales: const [url2],
          imagenesOcultas: const [url1, url2],
          visibleCatalogo: true,
          categoriaIds: const ['c1'],
        );
        final sinFotos = Producto(
          id: 'p_sin',
          nombre: 'Caja Regalo',
          descripcion: 'Sin fotografías',
          precio: 90.0,
          imageUrl: null,
          categoriaIds: const ['c1'],
        );
        final ocultoGeneral = Producto(
          id: 'p_vis_false',
          nombre: 'Pulsera Oculta General',
          descripcion: 'No visible',
          precio: 200.0,
          imageUrl: url1,
          visibleCatalogo: false,
          categoriaIds: const ['c1'],
        );

        final filtrados = filtrarProductosCatalogo(
          [antiguo, parcialmenteOculto, todasOcultas, sinFotos, ocultoGeneral],
          '',
          categoriaId: 'c1',
        );
        expect(filtrados.map((p) => p.id), ['p_ant', 'p_parc', 'p_sin']);

        // Búsqueda también excluye el producto con todas sus fotos ocultas.
        final busqueda = filtrarProductosCatalogo(
          [parcialmenteOculto, todasOcultas],
          'Pulsera',
        );
        expect(busqueda.map((p) => p.id), ['p_parc']);

        // Reactivación de una foto hace que reaparezca.
        final reactivado = Producto(
          id: 'p_all_hid',
          nombre: 'Pulsera Agotada',
          descripcion: 'Todos los colores ocultos',
          precio: 245.0,
          imageUrl: url1,
          imagenesAdicionales: const [url2],
          imagenesOcultas: const [url1],
          visibleCatalogo: true,
          categoriaIds: const ['c1'],
        );
        expect(
          filtrarProductosCatalogo([reactivado], 'Agotada').map((p) => p.id),
          ['p_all_hid'],
        );

        // Rechazo estricto de variante oculta sin sustitución silenciosa.
        final rechazoOculta = resolverVarianteCarritoCatalogo(
          parcialmenteOculto,
          imagenSeleccionada: url1,
        );
        expect(rechazoOculta.valido, isFalse);
        expect(rechazoOculta.urlNormalizada, isNull);

        // Rechazo de producto con todas las fotografías ocultas.
        final rechazoTodasOcultas = resolverVarianteCarritoCatalogo(
          todasOcultas,
        );
        expect(rechazoTodasOcultas.valido, isFalse);

        // Agregar desde tarjeta usa primera visible (url2) y detalle usa visible seleccionada (url4).
        final desdeTarjeta = resolverVarianteCarritoCatalogo(
          parcialmenteOculto,
        );
        expect(desdeTarjeta.valido, isTrue);
        expect(desdeTarjeta.urlNormalizada, url2);
        expect(desdeTarjeta.indiceResuelto, 0);
        expect(desdeTarjeta.totalVisibles, 2);

        final desdeDetalle = resolverVarianteCarritoCatalogo(
          parcialmenteOculto,
          imagenSeleccionada: url4,
        );
        expect(desdeDetalle.valido, isTrue);
        expect(desdeDetalle.urlNormalizada, url4);
        expect(desdeDetalle.indiceResuelto, 1);
        expect(desdeDetalle.totalVisibles, 2);
      },
    );

    testWidgets(
      'usa portada alternativa al ocultar la principal, filtra carrusel/miniaturas/contador, agrega variantes visibles al carrito/WhatsApp y descarga solo visibles',
      (tester) async {
        final parcial = Producto(
          id: 'p_5c4',
          nombre: 'Pulsera Colores',
          descripcion: 'Colores disponibles',
          precio: 250.0,
          imageUrl: url1,
          imagenesAdicionales: const [url2, url3, url4],
          imagenesOcultas: const [url1, url3],
        );
        final unaVisible = Producto(
          id: 'p_una_vis',
          nombre: 'Dije Único',
          descripcion: 'Solo 1 color activo',
          precio: 160.0,
          imageUrl: url1,
          imagenesAdicionales: const [url2],
          imagenesOcultas: const [url1],
        );
        final todasOcultas = Producto(
          id: 'p_oculto_todo',
          nombre: 'Anillo Agotado',
          descripcion: 'No debe mostrarse',
          precio: 300.0,
          imageUrl: url1,
          imagenesOcultas: const [url1],
        );

        Uri? uriWhatsApp;
        final descargas = <({String? url, int indice})>[];

        await _montar(
          tester,
          () async => [parcial, unaVisible, todasOcultas],
          tamano: const Size(1280, 850),
          lanzarUrlWhatsApp: (uri) async {
            uriWhatsApp = uri;
            return true;
          },
          descargarFotografia: ({
            required producto,
            required urlSeleccionada,
            required indiceFoto,
          }) async {
            descargas.add((url: urlSeleccionada, indice: indiceFoto));
            return const ResultadoDescargaImagen(
              nombreArchivo: 'accesorios_ayala_pulsera_colores_foto_02.jpg',
              mimeType: 'image/jpeg',
              tamanoBytes: 128,
            );
          },
        );

        // El producto con todas las fotos ocultas NO aparece en el catálogo.
        expect(find.text('Anillo Agotado'), findsNothing);
        expect(find.text('Pulsera Colores'), findsOneWidget);
        expect(find.text('Dije Único'), findsOneWidget);

        // Portada de la tarjeta de Pulsera Colores debe usar url2 (primera visible).
        final scrollablePrincipal = find
            .descendant(
              of: find.byType(CustomScrollView),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.text('Pulsera Colores'),
          250,
          scrollable: scrollablePrincipal,
        );
        await tester.pump();

        // Agregar desde tarjeta -> agrega primera visible (url2).
        await tester.tap(find.byTooltip('Agregar al carrito').first);
        await tester.pump();

        // Abrir detalle de Pulsera Colores: solo 2 fotos visibles (url2 y url4).
        await tester.tap(find.text('Pulsera Colores'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        expect(find.text('1 / 2'), findsOneWidget);
        expect(find.text('Seleccionada: Foto 1 de 2'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('carrusel-miniatura-0')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('carrusel-miniatura-1')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('carrusel-miniatura-2')),
          findsNothing,
        );

        // Navegar a la 2da visible (url4), descargarla y agregarla al carrito.
        await tester.tap(find.byKey(const ValueKey('carrusel-miniatura-1')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('Seleccionada: Foto 2 de 2'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('btn-descargar-foto-modal')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(descargas.single, (url: url4, indice: 1));

        await tester.tap(
          find.descendant(
            of: find.byType(Dialog),
            matching: find.text('Agregar al carrito'),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        // Producto con una única foto visible no muestra controles de carrusel.
        await tester.scrollUntilVisible(
          find.text('Dije Único'),
          250,
          scrollable: scrollablePrincipal,
        );
        await tester.pump();
        await tester.tap(find.text('Dije Único'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(
          find.byKey(const ValueKey('carrusel-detalle-contador')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('carrusel-detalle-miniaturas')),
          findsNothing,
        );
        await tester.tap(find.byTooltip('Cerrar'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        // Verificar carrito y WhatsApp con las 2 líneas visibles (url2 y url4) y cero URLs ocultas.
        await tester.tap(find.text('Mi carrito'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.text('2 unidades agregadas'), findsOneWidget);
        expect(find.text('Foto 1 de 2'), findsOneWidget);
        expect(find.text('Foto 2 de 2'), findsOneWidget);

        await tester.tap(find.text('Solicitar por WhatsApp'));
        await tester.pump();
        final texto = uriWhatsApp!.queryParameters['text']!;
        expect(texto, contains('Foto: $url2'));
        expect(texto, contains('Foto: $url4'));
        expect(texto, isNot(contains(url1)));
        expect(texto, isNot(contains(url3)));
      },
    );

    testWidgets(
      'mantiene diseño adaptable sin overflow en 360x640 con fotografías parcialmente ocultas',
      (tester) async {
        final parcial = Producto(
          id: 'p_mob',
          nombre: 'Pulsera Móvil',
          descripcion: 'Con colores ocultos',
          precio: 199.0,
          imageUrl: url1,
          imagenesAdicionales: const [url2, url3],
          imagenesOcultas: const [url1],
        );

        await _montar(
          tester,
          () async => [parcial],
          tamano: const Size(360, 640),
        );

        final scrollablePrincipal = find
            .descendant(
              of: find.byType(CustomScrollView),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.text('Pulsera Móvil'),
          250,
          scrollable: scrollablePrincipal,
        );
        await tester.pump();
        await tester.tap(find.text('Pulsera Móvil'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        expect(find.text('1 / 2'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}

class _FakeVideoPlayerController extends ValueNotifier<VideoPlayerValue>
    implements VideoPlayerController {
  final bool fallarInitialize;
  final bool fallarPlay;
  final List<String> llamadas = [];
  bool disposed = false;

  _FakeVideoPlayerController({
    this.fallarInitialize = false,
    this.fallarPlay = false,
  }) : super(const VideoPlayerValue.uninitialized());

  @override
  Future<void> initialize() async {
    llamadas.add('initialize');
    if (fallarInitialize) {
      throw Exception('error initialize');
    }
    value = value.copyWith(
      isInitialized: true,
      duration: const Duration(seconds: 5),
      size: const Size(1280, 720),
    );
  }

  @override
  Future<void> setVolume(double volume) async {
    llamadas.add('setVolume:$volume');
    value = value.copyWith(volume: volume);
  }

  @override
  Future<void> setLooping(bool looping) async {
    llamadas.add('setLooping:$looping');
    value = value.copyWith(isLooping: looping);
  }

  @override
  Future<void> play() async {
    llamadas.add('play');
    if (fallarPlay) {
      throw Exception('error play');
    }
    value = value.copyWith(isPlaying: true);
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    super.dispose();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
