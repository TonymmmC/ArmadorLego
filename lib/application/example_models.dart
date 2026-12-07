/// Construcciones de ejemplo incluidas como assets, en el mismo formato
/// que guardar y abrir.
final class ExampleModel {
  const ExampleModel(this.id, this.name, this.asset);

  final String id;
  final String name;
  final String asset;

  /// Modelo LDraw (.mpd): se importa en vez de abrirse como JSON.
  bool get isLdraw => asset.endsWith('.mpd');

  static const List<ExampleModel> all = [
    ExampleModel('avion', 'Avión', 'assets/models/avion.json'),
    ExampleModel('casa', 'Casa', 'assets/models/casa.json'),
    ExampleModel('auto', 'Auto', 'assets/models/auto.json'),
    ExampleModel('ciudad', 'Ciudad', 'assets/models/ciudad.json'),
    ExampleModel('dragon', 'Dragón', 'assets/examples/dragon.mpd'),
    ExampleModel('fenix', 'Fénix', 'assets/examples/fenix.mpd'),
    ExampleModel('serpiente', 'Serpiente marina',
        'assets/examples/serpiente-marina.mpd'),
    ExampleModel('auto-blanco', 'Auto blanco', 'assets/examples/auto-blanco.mpd'),
  ];
}
