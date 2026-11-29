class Producto {
  final String id;
  final String nombre;
  final String descripcion;
  final double precio;
  final String? imageUrl;

  /// URLs de imágenes adicionales del álbum del producto.
  /// Lista inmodificable; vacía por defecto.
  final List<String> imagenesAdicionales;

  final bool visibleCatalogo;

  /// IDs de documentos de la colección `categorias` a los que pertenece el
  /// producto. Lista inmodificable; vacía por defecto.
  final List<String> categoriaIds;

  Producto({
    required this.id,
    required this.nombre,
    required this.descripcion,
    required this.precio,
    this.imageUrl,
    List<String> imagenesAdicionales = const [],
    this.visibleCatalogo = true,
    List<String> categoriaIds = const [],
  }) : imagenesAdicionales = List<String>.unmodifiable(
         _leerImagenesAdicionales(imagenesAdicionales),
       ),
       categoriaIds = List<String>.unmodifiable(categoriaIds);

  /// Devuelve todas las URLs válidas del álbum del producto en orden:
  /// primero [imageUrl] (si no está vacía tras `trim()`) y luego
  /// [imagenesAdicionales], sin duplicados ni cadenas vacías.
  List<String> get todasLasImagenes {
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

    return List<String>.unmodifiable(resultado);
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'nombre': nombre,
      'descripcion': descripcion,
      'precio': precio,
      'imageUrl': imageUrl,
      'imagenesAdicionales': List<String>.of(imagenesAdicionales),
      'visibleCatalogo': visibleCatalogo,
      'categoriaIds': List<String>.of(categoriaIds),
    };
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
      visibleCatalogo: visibleRaw is bool ? visibleRaw : true,
      categoriaIds: _leerCategoriaIds(map['categoriaIds']),
    );
  }
}
