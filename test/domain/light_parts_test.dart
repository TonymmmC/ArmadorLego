import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('cada pieza tiene su version liviana y pesa menos', () {
    final full = Directory('assets/parts')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.glb'));
    expect(full, isNotEmpty);
    var fullBytes = 0, lightBytes = 0;
    for (final file in full) {
      final name = file.uri.pathSegments.last;
      final light = File('assets/parts_lo/$name');
      expect(light.existsSync(), isTrue, reason: 'falta parts_lo/$name');
      fullBytes += file.lengthSync();
      lightBytes += light.lengthSync();
    }
    expect(lightBytes, lessThan(fullBytes));
  });
}
