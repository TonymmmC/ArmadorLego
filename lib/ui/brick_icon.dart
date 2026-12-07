import 'package:flutter/widgets.dart';

import '../domain/brick_catalog.dart';

/// Miniatura isometrica 3/4 de una pieza, con luz y sombra.
///
/// Los PNG de `assets/thumbs` son grises con alfa (`tools/ldraw2glb/thumbs.mjs`)
/// y se tiñen con el color de la pieza: lo claro toma el color pleno y lo
/// sombreado lo oscurece.
final class BrickIcon extends StatelessWidget {
  const BrickIcon({
    super.key,
    required this.type,
    required this.color,
    this.size = const Size(96, 72),
  });

  final BrickType type;
  final Color color;
  final Size size;

  /// Ruta de la miniatura de un tipo.
  static String assetOf(BrickType type) => 'assets/thumbs/${type.id}.png';

  @override
  Widget build(BuildContext context) {
    return SizedBox.fromSize(
      size: size,
      child: ColorFiltered(
        colorFilter: ColorFilter.mode(color, BlendMode.modulate),
        child: Image.asset(
          assetOf(type),
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
          gaplessPlayback: true,
          semanticLabel: type.name,
        ),
      ),
    );
  }
}
