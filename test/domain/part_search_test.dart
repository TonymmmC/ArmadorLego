import 'package:brick_assembler/domain/brick_catalog.dart';
import 'package:brick_assembler/domain/part_search.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final search = PartSearch.catalog;
  List<String> ids(String query) =>
      [for (final type in search.search(query)) type.id];

  test('por nombre en espanol, en todas las categorias', () {
    final found = search.search('ventana');
    expect(found, isNotEmpty);
    expect(found.every((t) => t.name.toLowerCase().contains('ventana')),
        isTrue);
    final categories = search.search('arco').map((t) => t.category).toSet();
    expect(categories.length, greaterThan(1));
  });

  test('por numero LDraw, con la pieza exacta primero', () {
    expect(ids('3001').first, '3001');
    expect(search.search('3001').first.name, 'Ladrillo 2x4');
  });

  test('medidas con x y con ×, y en cualquier orden', () {
    final withX = ids('ladrillo 2x4');
    expect(withX, contains('3001'));
    expect(ids('ladrillo 2×4'), withX);
    expect(ids('ladrillo 4x2'), withX);
    expect(ids('ladrillo 2 x 4'), withX);
  });

  test('ignora mayusculas y tildes', () {
    expect(ids('PENDIENTE'), ids('pendiente'));
    expect(ids('vehiculo'), ids('vehículo'));
    expect(ids('señal'), ids('senal'));
    expect(ids('Pendiente 45 2x2'), isNotEmpty);
  });

  test('varias palabras deben cumplirse todas', () {
    final found = search.search('ladrillo redondo 2x2');
    expect(found, isNotEmpty);
    expect(
        found.every((t) =>
            t.name.toLowerCase().contains('redondo') &&
            t.name.contains('2x2')),
        isTrue);
  });

  test('sin resultados y consulta vacia', () {
    expect(search.search('zzzxyz'), isEmpty);
    expect(search.search('   '), isEmpty);
    expect(search.search(''), isEmpty);
  });

  test('un termino no cambia entre dos busquedas', () {
    expect(identical(PartSearch.catalog, PartSearch.catalog), isTrue);
    expect(ids('plano'), ids('plano'));
    expect(BrickCatalog.all, isNotEmpty);
  });
}
