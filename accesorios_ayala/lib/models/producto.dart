class Producto {
  final String id;
  final String nombre;
  final String descripcion;
  final double precio;
  final String? imageUrl;

  /// URLs de imágenes adicionales del álbum del producto.
  /// Lista inmodificable; vacía por defecto.
  final List<String> imagenesAdicionales;

  /// URLs temporalmente ocultas del catálogo público (subconjunto de
  /// [todasLasImagenes]). Lista inmodificable; vacía por defecto.
  final List<String> imagenesOcultas;

  final bool visibleCatalogo;

  /// IDs de documentos de la colección `categorias` a los que pertenece el
  /// producto. Lista inmodificable; vacía por defecto.
  final List<String> categoriaIds;

  factory Producto({
    required String id,
    required String nombre,
    required String descripcion,
    required double precio,
    String? imageUrl,
    List<String> imagenesAdicionales = const [],
    List<String> imagenesOcultas = const [],
    bool visibleCatalogo = true,
    List<String> categoriaIds = const [],
  }) {
    final adicionalesNormalizadas = List<String>.unmodifiable(
      _leerImagenesAdicionales(imagenesAdicionales),
    );
    final permitidas = _calcularTodasLasImagenes(
      imageUrl,
      adicionalesNormalizadas,
    ).toSet();
    final ocultasNormalizadas = List<String>.unmodifiable(
      _filtrarImagenesOcultas(imagenesOcultas, permitidas),
    );

    return Producto._(
      id: id,
      nombre: nombre,
      descripcion: descripcion,
      precio: precio,
      imageUrl: imageUrl,
      imagenesAdicionales: adicionalesNormalizadas,
      imagenesOcultas: ocultasNormalizadas,
      visibleCatalogo: visibleCatalogo,
      categoriaIds: List<String>.unmodifiable(categoriaIds),
    );
  }

  Producto._({
    required this.id,
    required this.nombre,
    required this.descripcion,
    required this.precio,
    required this.imageUrl,
    required this.imagenesAdicionales,
    required this.imagenesOcultas,
    required this.visibleCatalogo,
    required this.categoriaIds,
  });

  /// Devuelve todas las URLs válidas del álbum del producto en orden:
  /// primero [imageUrl] (si no está vacía tras `trim()`) y luego
  /// [imagenesAdicionales], sin duplicados ni cadenas vacías.
  ///
  /// Incluye tanto fotografías visibles como ocultas para operaciones
  /// administrativas y eliminación definitiva.
  List<String> get todasLasImagenes =>
      List<String>.unmodifiable(
        _calcularTodasLasImagenes(imageUrl, imagenesAdicionales),
      );

  /// Indica si la fotografía identificada por [url] se encuentra oculta.
  bool esImagenOculta(String url) {
    final limpia = url.trim();
    if (limpia.isEmpty) return false;
    return imagenesOcultas.contains(limpia);
  }

  /// Devuelve únicamente las fotografías visibles en el catálogo público,
  /// conservando el orden original de [todasLasImagenes].
  List<String> get imagenesVisibles {
    if (imagenesOcultas.isEmpty) return todasLasImagenes;
    final ocultasSet = imagenesOcultas.toSet();
    return List<String>.unmodifiable(
      todasLasImagenes.where((url) => !ocultasSet.contains(url)),
    );
  }

  /// Devuelve la primera fotografía visible para portada pública, o `null` si
  /// no hay fotografías visibles.
  String? get imagenPortadaPublica {
    final visibles = imagenesVisibles;
    return visibles.isNotEmpty ? visibles.first : null;
  }

  /// Verdadero únicamente cuando el producto tiene fotografías almacenadas y
  /// todas están temporalmente ocultas.
  bool get tieneTodasLasImagenesOcultas =>
      todasLasImagenes.isNotEmpty && imagenesVisibles.isEmpty;

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'nombre': nombre,
      'descripcion': descripcion,
      'precio': precio,
      'imageUrl': imageUrl,
      'imagenesAdicionales': List<String>.of(imagenesAdicionales),
      'imagenesOcultas': List<String>.of(imagenesOcultas),
      'visibleCatalogo': visibleCatalogo,
      'categoriaIds': List<String>.of(categoriaIds),
    };
  }

  static List<String> _calcularTodasLasImagenes(
    String? imageUrl,
    List<String> imagenesAdicionales,
  ) {
    final vistos = <String>{};
    final resultado = <String>[];

    final principal = imageUrl?.trim();
    if (principal != null && principal.isNotEmpty && vistos.add(principal)) {
      resultado.add(principal);
    }

    for (final url in imagenesAdicionales) {
      final limpia = url.trim();
      if (limpia.isEmpty) continue;
      if (vistos.add(limpia)) resultado.add(limpia);
    }

    return resultado;
  }

  /// Normaliza el valor crudo de `imagenesAdicionales` leído desde Firestore:
  /// ignora elementos que no sean String o queden vacíos tras `trim()`,
  /// elimina duplicados y conserva el orden de aparición.
  static List<String> _leerImagenesAdicionales(dynamic raw) {
    if (raw is! List) return const [];

    final vistos = <String>{};
    final resultado = <String>[];
    for (final elemento in raw) {
      if (elemento is! String) continue;
      final limpio = elemento.trim();
      if (limpio.isEmpty) continue;
      if (vistos.add(limpio)) resultado.add(limpio);
    }
    return resultado;
  }

  /// Normaliza el valor crudo de `imagenesOcultas` leído desde Firestore antes
  /// de filtrarlo contra [todasLasImagenes].
  static List<String> _leerImagenesOcultasCrudas(dynamic raw) {
    if (raw is! List) return const [];

    final vistos = <String>{};
    final resultado = <String>[];
    for (final elemento in raw) {
      if (elemento is! String) continue;
      final limpio = elemento.trim();
      if (limpio.isEmpty) continue;
      if (vistos.add(limpio)) resultado.add(limpio);
    }
    return resultado;
  }

  /// Conserva únicamente las URLs ocultas que pertenecen a [permitidas], sin
  /// duplicados ni cadenas vacías y sin alterar tokens ni componentes.
  static List<String> _filtrarImagenesOcultas(
    List<String> ocultas,
    Set<String> permitidas,
  ) {
    if (ocultas.isEmpty || permitidas.isEmpty) return const [];

    final vistos = <String>{};
    final resultado = <String>[];
    for (final url in ocultas) {
      final limpia = url.trim();
      if (limpia.isEmpty) continue;
      if (!permitidas.contains(limpia)) continue;
      if (vistos.add(limpia)) resultado.add(limpia);
    }
    return resultado;
  }

  /// Normaliza el valor crudo de `categoriaIds` leído desde Firestore:
  /// ignora elementos que no sean String o queden vacíos tras `trim()`,
  /// elimina duplicados y conserva el orden de aparición.
  static List<String> _leerCategoriaIds(dynamic raw) {
    if (raw is! List) return const [];

    final vistos = <String>{};
    final resultado = <String>[];
    for (final elemento in raw) {
      if (elemento is! String) continue;
      final limpio = elemento.trim();
      if (limpio.isEmpty) continue;
      if (vistos.add(limpio)) resultado.add(limpio);
    }
    return resultado;
  }

  factory Producto.fromMap(Map<String, dynamic> map) {
    final visibleRaw = map['visibleCatalogo'];

    return Producto(
      id: map['id'] ?? '',
      nombre: map['nombre'] ?? '',
      descripcion: map['descripcion'] ?? '',
      precio: (map['precio'] ?? 0).toDouble(),
      imageUrl: map['imageUrl'],
      imagenesAdicionales: _leerImagenesAdicionales(map['imagenesAdicionales']),
      imagenesOcultas: _leerImagenesOcultasCrudas(map['imagenesOcultas']),
      visibleCatalogo: visibleRaw is bool ? visibleRaw : true,
      categoriaIds: _leerCategoriaIds(map['categoriaIds']),
    );
  }
}
