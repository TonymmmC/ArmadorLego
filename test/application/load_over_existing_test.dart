import 'package:brick_assembler/application/assembly_controller.dart';
import 'package:brick_assembler/domain/brick_catalog.dart';
import 'package:brick_assembler/domain/build_codec.dart';
import 'package:brick_assembler/domain/grid.dart';
import 'package:brick_assembler/domain/placed_brick.dart';
import 'package:brick_assembler/interaction/camera_rig.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math_64.dart' as vm;

PlacedBrick _brick(int id, int x) => PlacedBrick(
      id: id,
      type: BrickCatalog.byId('3003'),
      color: BrickPalette.red,
      origin: GridPos(x, 0, 0),
    );

void main() {
  test('cargar un ejemplo sobre piezas existentes se deshace de una vez', () {
    final c = AssemblyController()..loadJson(BuildCodec.encode([_brick(1, 0)]));
    final before = c.assembly.bricks.map((b) => b.origin).toList();
    c.loadJson(BuildCodec.encode([_brick(1, 8), _brick(2, 12), _brick(3, 16)]));
    expect(c.assembly.brickCount, 3);
    c.undo();
    expect(c.assembly.bricks.map((b) => b.origin).toList(), before);
    expect(c.canUndo, isTrue);
  });

  test('la subida del encuadre acerca el objetivo a la camara sin bajarlo',
      () {
    final flat = CameraRig()..frame(vm.Vector3(0, 5, 0), 40);
    final lifted = CameraRig()..frame(vm.Vector3(0, 5, 0), 40, lift: 0.12);
    for (var i = 0; i < 200; i++) {
      flat.update(0.05);
      lifted.update(0.05);
    }
    expect(lifted.target.y, closeTo(5, 1e-6));
    expect((lifted.target - flat.target).length, greaterThan(1));
    // El objetivo queda del lado de la camara.
    final toEye = lifted.eye - flat.target;
    expect((lifted.target - flat.target).dot(toEye), greaterThan(0));
  });
}
