import 'dart:io';

import 'package:brick_assembler/application/assembly_controller.dart';
import 'package:brick_assembler/domain/build_codec.dart';
import 'package:brick_assembler/domain/grid.dart';
import 'package:flutter_test/flutter_test.dart';

extension on AssemblyController {
  String get json => exportJson();
}

AssemblyController _withTower() {
  final source = AssemblyController()
    ..beginSpawn()
    ..dragTo([GridPos.zero])
    ..endDrag();
  source
    ..beginSpawn()
    ..dragTo([GridPos.zero])
    ..endDrag();
  return source;
}

void main() {
  final saved = _withTower().json;

  test('prepara el grupo sin tocar la escena', () {
    final c = AssemblyController();
    final result = c.beginAddBuild(saved);
    expect(result.status, AddBuildStatus.ready);
    expect(result.bricks, 2);
    expect(c.assembly.brickCount, 0);
    expect(c.drag, isNotNull);
    expect(c.drag!.group.members, hasLength(2));
  });

  test('confirmar agrega todo en una edicion y deshacer lo quita', () {
    final c = AssemblyController();
    // Una pieza previa que no debe tocarse.
    c
      ..beginSpawn()
      ..dragTo([const GridPos(20, 0, 20)])
      ..endDrag();
    expect(c.assembly.brickCount, 1);
    final before = c.assembly.bricks.single;

    c.beginAddBuild(saved);
    c.dragTo([const GridPos(-20, 0, -20)]);
    expect(c.drag!.placement.isValid, isTrue);
    expect(c.confirmAdd(), isTrue);
    expect(c.drag, isNull);
    expect(c.assembly.brickCount, 3);
    expect(c.assembly.brickById(before.id)!.origin, before.origin);

    c.undo();
    expect(c.assembly.brickCount, 1);
    expect(c.assembly.bricks.single.origin, before.origin);
    c.redo();
    expect(c.assembly.brickCount, 3);
  });

  test('sobre piezas existentes el grupo se apila', () {
    final c = AssemblyController()
      ..beginSpawn()
      ..dragTo([GridPos.zero])
      ..endDrag();
    c.beginAddBuild(saved);
    // En el mismo lugar el solver sube el grupo: queda apilado y valido.
    c.dragTo([GridPos.zero]);
    final group = c.drag!.group;
    expect(group.lowestLevel, greaterThan(0));
    expect(c.drag!.placement.isValid, isTrue);
  });

  test('cancelar no deja nada', () {
    final c = AssemblyController()..beginAddBuild(saved);
    c.cancelDrag();
    expect(c.drag, isNull);
    expect(c.assembly.brickCount, 0);
    expect(c.canUndo, isFalse);
  });

  test('sin lugar elegido no se confirma', () {
    final c = AssemblyController()..beginAddBuild(saved);
    expect(c.confirmAdd(), isFalse);
    expect(c.assembly.brickCount, 0);
  });

  test('avisa cuando no cabe en la base', () {
    final big = File('assets/models/ciudad.json').readAsStringSync();
    final c = AssemblyController();
    final result = c.beginAddBuild(big);
    expect(result.status, AddBuildStatus.tooBig);
    expect(result.widthStuds, greaterThan(c.baseSize));
    expect(c.drag, isNull);
    expect(c.assembly.brickCount, 0);
  });

  test('una construccion grande entra si la base es mayor', () {
    final big = File('assets/models/ciudad.json').readAsStringSync();
    final c = AssemblyController()..setBaseWidth(48)..setBaseDepth(48);
    final result = c.beginAddBuild(big);
    expect(result.status, AddBuildStatus.ready);
    expect(result.bricks, greaterThan(400));
  });

  test('un archivo vacio o invalido no cambia la escena', () {
    final c = AssemblyController();
    final empty = c.beginAddBuild(
        BuildCodec.encode(const []));
    expect(empty.status, AddBuildStatus.empty);
    expect(() => c.beginAddBuild('no es json'), throwsA(anything));
    expect(c.drag, isNull);
  });

  test('lee un modelo LDraw', () {
    const ldr = '''
0 prueba
1 4 0 0 0 1 0 0 0 1 0 0 0 1 3001.dat
1 1 0 -24 0 1 0 0 0 1 0 0 0 1 3001.dat
''';
    final c = AssemblyController();
    final result = c.beginAddBuild(ldr);
    expect(result.status, AddBuildStatus.ready);
    expect(result.bricks, 2);
    c.dragTo([GridPos.zero]);
    expect(c.confirmAdd(), isTrue);
    expect(c.assembly.brickCount, 2);
  });

  test('girar el grupo conserva la cantidad de piezas', () {
    final c = AssemblyController()..beginAddBuild(saved);
    c.rotateDrag();
    expect(c.drag!.group.members, hasLength(2));
  });
}
