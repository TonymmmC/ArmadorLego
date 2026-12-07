import 'package:brick_assembler/domain/assembly.dart';
import 'package:brick_assembler/domain/brick_catalog.dart';
import 'package:brick_assembler/domain/build_codec.dart';
import 'package:brick_assembler/domain/grid.dart';
import 'package:brick_assembler/domain/ldraw_import.dart';
import 'package:brick_assembler/domain/placed_brick.dart';
import 'package:brick_assembler/rendering/part_library.dart';
import 'package:brick_assembler/ui/color_dot.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('la paleta tiene los seis vidrios LDraw en su propio grupo', () {
    expect([for (final c in BrickPalette.transparent) c.ldrawCode],
        [47, 43, 36, 46, 34, 40]);
    expect(BrickPalette.transparent.every((c) => c.transparent), isTrue);
    expect(BrickPalette.all.any((c) => c.transparent), isFalse);
    expect(BrickPalette.every.length,
        BrickPalette.all.length + BrickPalette.transparent.length);
  });

  test('los codigos no se repiten entre opacos y vidrios', () {
    final codes = [for (final c in BrickPalette.every) c.ldrawCode];
    expect(codes.toSet().length, codes.length);
  });

  test('un vidrio se guarda y se lee del JSON', () {
    final brick = PlacedBrick(
        id: 1,
        type: BrickCatalog.byId('3003'),
        color: BrickPalette.transLightBlue,
        origin: const GridPos(0, 0, 0));
    final json = BuildCodec.encode([brick]);
    expect(json, contains('"color":43'));
    final back = BuildCodec.decode(json,
        baseplate: BasePlates32.box);
    expect(back.single.color.transparent, isTrue);
    expect(back.single.color.ldrawCode, 43);
  });

  test('LDraw: un vidrio conocido llega como vidrio', () {
    expect(LdrawImporter.colorFor(47), BrickPalette.transClear);
    expect(LdrawImporter.colorFor(36), BrickPalette.transRed);
  });

  test('LDraw: un vidrio de otro tinte va al vidrio mas parecido', () {
    final color = LdrawImporter.colorFor(33);
    expect(color.transparent, isTrue);
  });

  test('LDraw: un color opaco desconocido sigue yendo a un opaco', () {
    expect(LdrawImporter.colorFor(5).transparent, isFalse);
  });

  test('el color de la base no admite vidrio', () {
    expect(
        () => BuildCodec.readBase('{"version":1,"baseColor":47,"bricks":[]}'),
        throwsA(isA<BuildFormatException>()));
  });

  test('el material de vidrio es parcial, sin profundidad y distinto del opaco',
      () {
    final materials = PlasticMaterials();
    final glass = materials.glass(BrickLook.normal);
    expect(glass.transparent, isTrue);
    expect(glass.opacity, closeTo(0.5, 0.06));
    expect(glass.depthWrite, isFalse);
    final solid = materials.of(0xFFFFFF, BrickLook.normal);
    expect(solid.transparent, isFalse);
    expect(solid.depthWrite, isTrue);
    expect(identical(glass, solid), isFalse);
  });

  test('el vidrio se rehace al cambiar a materiales simples', () {
    final materials = PlasticMaterials();
    final before = materials.glass(BrickLook.normal);
    materials.simple = true;
    expect(identical(materials.glass(BrickLook.normal), before), isFalse);
  });

  testWidgets('la muestra de vidrio lleva cuadros y la opaca no',
      (tester) async {
    Future<void> pump(BrickColor color) => tester.pumpWidget(Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
              child: SizedBox(
                  width: 24, height: 24, child: ColorDot(color: color))),
        ));
    await pump(BrickPalette.red);
    expect(find.descendant(
        of: find.byType(ColorDot), matching: find.byType(CustomPaint)),
        findsNothing);
    await pump(BrickPalette.transClear);
    expect(find.descendant(
        of: find.byType(ColorDot), matching: find.byType(CustomPaint)),
        findsOneWidget);
  });
}

/// Placa 32x32 de las pruebas.
abstract final class BasePlates32 {
  static final box = BasePlates.box(32);
}
