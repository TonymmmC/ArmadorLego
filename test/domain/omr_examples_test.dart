import 'dart:io';

import 'package:brick_assembler/application/example_models.dart';
import 'package:brick_assembler/domain/ldraw_import.dart';
import 'package:flutter_test/flutter_test.dart';

/// Modelos oficiales de la biblioteca OMR: piezas esperadas por archivo.
const _expected = {
  'dragon': 713,
  'fenix': 469,
  'serpiente': 469,
  'auto-blanco': 24,
};

void main() {
  group('ejemplos OMR', () {
    for (final entry in _expected.entries) {
      final model = ExampleModel.all.singleWhere((m) => m.id == entry.key);
      test('${model.name} importa completo', () {
        final result =
            LdrawImporter.import(File(model.asset).readAsStringSync());
        final ids = [
          for (final f in result.fixed)
            if (f.isBox) f.pose.toString(),
        ];
        expect(result.total, entry.value);
        expect(result.bricks.length + result.fixed.length, entry.value);
        expect(result.placeholders, 0, reason: 'cajas grises: $ids');
        // ignore: avoid_print
        print('${model.name}: ${result.total} piezas, '
            '${result.bricks.length} en la cuadricula, '
            '${result.fixed.length} fijas, base ${result.baseSize}');
      });
    }

    test('los archivos conservan autor y licencia', () {
      for (final id in _expected.keys) {
        final model = ExampleModel.all.singleWhere((m) => m.id == id);
        final head = File(model.asset).readAsStringSync().split('\n').take(12);
        expect(head.any((l) => l.contains('Author:')), isTrue, reason: id);
        expect(head.any((l) => l.contains('CC BY 4.0')), isTrue, reason: id);
      }
    });
  });
}
