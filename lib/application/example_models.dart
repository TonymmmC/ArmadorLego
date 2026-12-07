/// Construcciones de ejemplo incluidas como assets, en el mismo formato
/// que guardar y abrir.
final class ExampleModel {
  const ExampleModel(this.id, this.name, this.asset);

  final String id;
  final String name;
  final String asset;

  static const List<ExampleModel> all = [
    ExampleModel('avion', 'Avión', 'assets/models/avion.json'),
    ExampleModel('casa', 'Casa', 'assets/models/casa.json'),
    ExampleModel('auto', 'Auto', 'assets/models/auto.json'),
    ExampleModel('ciudad', 'Ciudad', 'assets/models/ciudad.json'),
  ];
}
