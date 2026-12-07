/// Como se dibuja el piso (la placa base) segun su medida y la calidad.
enum GroundStyle {
  /// Placas reales con studs en relieve: solo cuadradas de 32 o 48.
  plates,

  /// Caja lisa con un grupo instanciado de studs en relieve, uno por stud.
  studs,

  /// Caja con los studs pintados en una textura. Solo en calidad Baja
  /// (mallas livianas): ahorra cientos de miles de triangulos en celulares.
  painted,
}

/// Decision pura del estilo del piso, sin motor 3D.
abstract final class BaseGround {
  static GroundStyle styleFor(int width, int depth, {required bool light}) {
    if (light) return GroundStyle.painted;
    if (width == depth && (width == 32 || width == 48)) {
      return GroundStyle.plates;
    }
    return GroundStyle.studs;
  }

  /// La base se dibuja solo con el ojo sobre el piso: desde abajo taparia
  /// la construccion.
  static bool visibleFrom(double eyeY) => eyeY >= 0;

  /// Centros de los studs del piso, como pares x, z, centrado en el origen.
  static List<double> studCenters(int width, int depth) {
    final out = List<double>.filled(width * depth * 2, 0);
    var i = 0;
    for (var ix = 0; ix < width; ix++) {
      for (var iz = 0; iz < depth; iz++) {
        out[i++] = ix - width / 2 + 0.5;
        out[i++] = iz - depth / 2 + 0.5;
      }
    }
    return out;
  }
}
