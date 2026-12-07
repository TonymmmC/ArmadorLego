import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../domain/assembly.dart';
import '../domain/brick_catalog.dart';
import '../domain/build_codec.dart';
import '../domain/drag_group.dart';
import '../domain/edit_history.dart';
import '../domain/fixed_piece.dart';
import '../domain/grid.dart';
import '../domain/ldraw_import.dart';
import '../domain/placed_brick.dart';
import '../domain/placement_solver.dart';
import 'build_reveal.dart';

/// Hechos que la UI puede querer comunicar (sonido, vibracion, analitica).
enum AssemblyEvent { picked, placed, rejected, rotated, removed, undone, redone }

/// Resultado de preparar una construccion para agregarla a la escena.
enum AddBuildStatus { ready, empty, tooBig }

final class AddBuildResult {
  const AddBuildResult(
    this.status, {
    this.bricks = 0,
    this.skipped = 0,
    this.widthStuds = 0,
    this.depthStuds = 0,
  });

  final AddBuildStatus status;

  /// Piezas listas para colocar.
  final int bricks;

  /// Piezas del archivo que no van en la cuadricula y no se agregan.
  final int skipped;

  /// Huella de la construccion, en studs.
  final int widthStuds;
  final int depthStuds;
}

/// Arrastre en curso. La construccion no cambia hasta soltar.
final class DragSession {
  DragSession({required this.group, required this.isSpawn})
      : placement = Placement(group, isValid: !isSpawn),
        isVisible = !isSpawn;

  final bool isSpawn;
  DragGroup group;
  Placement placement;

  /// Una pieza nueva aparece recien cuando el cursor entra a la escena.
  bool isVisible;
}

/// Casos de uso del armador: colocar, mover, rotar, quitar, deshacer.
///
/// Es la unica puerta para cambiar la construccion. La UI y la escena 3D
/// solo leen su estado y llaman a estos metodos.
final class AssemblyController extends ChangeNotifier {
  AssemblyController()
      : assembly = Assembly(baseplate: baseplateBox),
        _history = EditHistory() {
    _solver = PlacementSolver(assembly);
  }

  /// Placa base 32x32, como la pieza 3811. En medios studs.
  static const baseplateBox = GridBox(GridPos(-32, 0, -32), GridPos(32, 0, 32));

  BaseSpec _base = BaseSpec.standard;

  /// Ancho, fondo y color de la placa base.
  BaseSpec get base => _base;

  /// Lado mayor de la placa base en studs: sirve para encuadrar la camara.
  int get baseSize => math.max(_base.width, _base.depth);

  /// Menor ancho al que se puede achicar la base sin dejar piezas fuera.
  int get minBaseWidth => _minSide((b) => math.max(b.min.x.abs(), b.max.x.abs()));

  /// Menor fondo al que se puede achicar la base sin dejar piezas fuera.
  int get minBaseDepth => _minSide((b) => math.max(b.min.z.abs(), b.max.z.abs()));

  int _minSide(int Function(GridBox box) reach) {
    var half = 0;
    for (final brick in assembly.bricks) {
      half = math.max(half, reach(brick.bounds));
    }
    final studs = ((half + BasePlates.step - 1) ~/ BasePlates.step) * BasePlates.step;
    return math.max(BasePlates.minSide, studs);
  }

  final Assembly assembly;
  final EditHistory _history;
  late final PlacementSolver _solver;

  BrickType _selectedType = BrickCatalog.brick2x2;
  BrickColor _selectedColor = BrickPalette.red;
  DragSession? _drag;
  BrickId? _hovered;
  int _revision = 0;

  /// Oyente opcional de eventos (sonido). El controlador no sabe quien escucha.
  ValueChanged<AssemblyEvent>? onEvent;

  BrickType get selectedType => _selectedType;
  BrickColor get selectedColor => _selectedColor;
  DragSession? get drag => _drag;
  BrickId? get hovered => _hovered;
  bool get canUndo => _history.canUndo;
  bool get canRedo => _history.canRedo;

  /// Sube con cada cambio de la construccion (no con el arrastre ni el
  /// resaltado). El guardado automatico lo compara para saber si hay algo nuevo.
  int get revision => _revision;

  Set<BrickId> get draggedIds => _drag?.group.ids ?? const {};

  /// Piezas a dibujar: las fijas mas la vista previa del arrastre.
  Iterable<PlacedBrick> get sceneBricks sync* {
    final dragged = draggedIds;
    final reveal = _reveal;
    yield* assembly.bricks.where((brick) =>
        !dragged.contains(brick.id) &&
        (reveal == null || reveal.contains(brick.id)));
    final drag = _drag;
    if (drag != null && drag.isVisible) yield* drag.placement.group.members;
  }

  BuildReveal? _reveal;

  /// Hay un armado animado en curso: faltan piezas por aparecer.
  bool get revealing => _reveal != null;

  /// Avanza el armado animado `dt` segundos. Devuelve cuantas piezas
  /// aparecieron en este paso.
  int advanceReveal(double dt) {
    final reveal = _reveal;
    if (reveal == null) return 0;
    final shown = reveal.advance(dt);
    if (reveal.done) _reveal = null;
    if (shown.isNotEmpty || _reveal == null) notifyListeners();
    return shown.length;
  }

  /// Reproduce el armado de la construccion actual, de abajo hacia arriba.
  /// No toca las piezas, el historial ni la revision. Sin piezas no hace nada.
  void replayBuild({required double piecesPerSecond}) {
    if (assembly.brickCount == 0 || _drag != null) return;
    _reveal = BuildReveal(assembly.bricks, piecesPerSecond: piecesPerSecond);
    notifyListeners();
  }

  /// Termina el armado animado: todas las piezas quedan visibles.
  void skipReveal() {
    if (_reveal == null) return;
    _reveal = null;
    notifyListeners();
  }

  /// Elegir una pieza con color propio (vidrio, heno) cambia tambien el color.
  void selectType(BrickType type) => _update(() {
        _selectedType = type;
        final code = type.defaultColorCode;
        if (code != null) _selectedColor = BrickPalette.byCode(code);
      });

  void selectColor(BrickColor color) => _update(() => _selectedColor = color);

  /// Cambia el color de una pieza colocada. Es una edicion mas del historial:
  /// deshacer y rehacer la revierten. Sin efecto si la pieza no existe o ya
  /// tiene ese color. Devuelve true si cambio algo.
  bool recolor(BrickId id, BrickColor color) {
    final brick = assembly.brickById(id);
    if (brick == null || brick.color == color || _drag != null) return false;
    _commit(BuildEdit(removed: [brick], added: [brick.withColor(color)]));
    notifyListeners();
    return true;
  }

  void setHovered(BrickId? id) {
    if (id != _hovered) _update(() => _hovered = id);
  }

  /// Toma una pieza y lo que solo se sostiene a traves de ella. Con `single`
  /// toma solo la pieza.
  void beginMove(BrickId id, {bool single = false}) {
    // Tomar una pieza es una edicion: termina el armado animado.
    _reveal = null;
    final members = [
      for (final stackId in assembly.stackFrom(id, single: single))
        assembly.brickById(stackId)!,
    ];
    _update(() => _drag = DragSession(
          group: DragGroup(anchorId: id, members: members),
          isSpawn: false,
        ));
    _emit(AssemblyEvent.picked);
  }

  /// Pieza nueva del tipo y color elegidos. En el modo de colocacion
  /// continua nace girada como la anterior y sin sonido: es solo la guia.
  void beginSpawn({int quarterTurns = 0, bool silent = false}) {
    final brick = PlacedBrick(
      id: assembly.allocateId(),
      type: _selectedType,
      color: _selectedColor,
      origin: GridPos.zero,
      quarterTurns: quarterTurns,
    );
    _update(() => _drag = DragSession(
          group: DragGroup(anchorId: brick.id, members: [brick]),
          isSpawn: true,
        ));
    if (!silent) _emit(AssemblyEvent.picked);
  }

  /// `anchorTargets` son origenes candidatos del ancla, en orden de
  /// preferencia; el solver fija la altura y se queda con el primero valido.
  ///
  /// `exactTargets` se prueban antes y sin subir ni bajar: colgar bajo una
  /// pieza elevada.
  void dragTo(List<GridPos> anchorTargets,
      {List<GridPos> exactTargets = const []}) {
    final drag = _drag;
    if (drag == null || anchorTargets.isEmpty) return;
    _update(() {
      drag.placement = _solver.solveFirstValid(drag.group, anchorTargets,
          exact: exactTargets);
      drag.group = drag.placement.group;
      drag.isVisible = true;
    });
  }

  /// Prepara la construccion del texto (JSON guardado, `.ldr` o `.mpd`) como
  /// un grupo en el aire. Nada cambia hasta [confirmAdd]; el grupo se mueve
  /// con [dragTo] y se gira con [rotateDrag], igual que una pieza.
  ///
  /// Lanza [BuildFormatException] o [LdrawFormatException] si el texto no es
  /// valido. Si la huella no cabe en la placa actual devuelve `tooBig` y la
  /// escena queda intacta.
  AddBuildResult beginAddBuild(String source) {
    final List<PlacedBrick> loaded;
    final int skipped;
    if (source.trimLeft().startsWith('{')) {
      final spec = BuildCodec.readBase(source);
      loaded = BuildCodec.decode(source, baseplate: spec.box);
      skipped = BuildCodec.readFixed(source).length;
    } else {
      final result = LdrawImporter.import(source);
      loaded = result.bricks;
      skipped = result.fixed.length;
    }
    if (loaded.isEmpty) {
      return AddBuildResult(AddBuildStatus.empty, skipped: skipped);
    }
    var minX = loaded.first.bounds.min.x, maxX = loaded.first.bounds.max.x;
    var minZ = loaded.first.bounds.min.z, maxZ = loaded.first.bounds.max.z;
    for (final brick in loaded) {
      final box = brick.bounds;
      if (box.min.x < minX) minX = box.min.x;
      if (box.max.x > maxX) maxX = box.max.x;
      if (box.min.z < minZ) minZ = box.min.z;
      if (box.max.z > maxZ) maxZ = box.max.z;
    }
    final width = ((maxX - minX) / 2).ceil();
    final depth = ((maxZ - minZ) / 2).ceil();
    if (width > _base.width || depth > _base.depth) {
      return AddBuildResult(AddBuildStatus.tooBig,
          bricks: loaded.length,
          skipped: skipped,
          widthStuds: width,
          depthStuds: depth);
    }
    final lowest =
        loaded.map((b) => b.origin.y).reduce((a, b) => a < b ? a : b);
    final fresh = [
      for (final brick in loaded)
        PlacedBrick(
          id: assembly.allocateId(),
          type: brick.type,
          color: brick.color,
          origin: GridPos(brick.origin.x, brick.origin.y - lowest, brick.origin.z),
          quarterTurns: brick.quarterTurns,
        ),
    ];
    // El ancla es la pieza del nivel mas bajo mas cercana al centro del
    // grupo: el cursor lo sostiene por el medio.
    final cx = (minX + maxX) / 2, cz = (minZ + maxZ) / 2;
    final base = fresh.where((b) => b.origin.y == 0);
    final anchor = base.reduce((a, b) {
      double d(PlacedBrick k) =>
          ((k.bounds.min.x + k.bounds.max.x) / 2 - cx).abs() +
          ((k.bounds.min.z + k.bounds.max.z) / 2 - cz).abs();
      return d(a) <= d(b) ? a : b;
    });
    _hovered = null;
    _update(() => _drag = DragSession(
          group: DragGroup(anchorId: anchor.id, members: fresh),
          isSpawn: true,
        ));
    return AddBuildResult(AddBuildStatus.ready,
        bricks: fresh.length,
        skipped: skipped,
        widthStuds: width,
        depthStuds: depth);
  }

  /// Fija el grupo preparado con [beginAddBuild] si su lugar es valido. Una
  /// sola edicion: deshacer quita todo lo agregado. Si no es valido, el
  /// grupo sigue en el aire y devuelve false.
  bool confirmAdd() {
    final drag = _drag;
    if (drag == null || !drag.isSpawn) return false;
    if (!drag.isVisible || !drag.placement.isValid) {
      _emit(AssemblyEvent.rejected);
      return false;
    }
    _drag = null;
    _commit(BuildEdit(added: drag.placement.group.members));
    _emit(AssemblyEvent.placed);
    notifyListeners();
    return true;
  }

  void rotateDrag() {
    final drag = _drag;
    if (drag == null) return;
    final rotated = drag.group.rotatedQuarter();
    _update(() {
      drag.placement = _solver.solve(rotated, rotated.anchor.origin);
      drag.group = drag.placement.group;
    });
    _emit(AssemblyEvent.rotated);
  }

  void endDrag() {
    final drag = _drag;
    if (drag == null) return;
    _drag = null;
    if (drag.isVisible && drag.placement.isValid) {
      _commit(BuildEdit(
        removed: drag.isSpawn ? const [] : _originals(drag.group),
        added: drag.placement.group.members,
      ));
      _emit(AssemblyEvent.placed);
    } else if (drag.isVisible) {
      _emit(AssemblyEvent.rejected);
    }
    notifyListeners();
  }

  void cancelDrag() {
    if (_drag != null) _update(() => _drag = null);
  }

  /// Quita la pieza y lo que tiene encima. No deja piezas flotando.
  void removeStack(BrickId id) {
    final ids = assembly.stackFrom(id);
    _commit(BuildEdit(removed: [for (final i in ids) assembly.brickById(i)!]));
    _hovered = null;
    _emit(AssemblyEvent.removed);
    notifyListeners();
  }

  void rotateInPlace(BrickId id) {
    final ids = assembly.stackFrom(id);
    final original = DragGroup(
      anchorId: id,
      members: [for (final i in ids) assembly.brickById(i)!],
    );
    final rotated = original.rotatedQuarter();
    final placement = _solver.solve(rotated, rotated.anchor.origin);
    if (!placement.isValid) return;
    _commit(BuildEdit(
      removed: original.members,
      added: placement.group.members,
    ));
    _emit(AssemblyEvent.rotated);
    notifyListeners();
  }

  void clearAll() {
    _commit(BuildEdit(
        removed: assembly.bricks.toList(), removedFixed: assembly.fixed));
    _hovered = null;
    _emit(AssemblyEvent.removed);
    notifyListeners();
  }

  /// Serializa la construccion actual en el formato versionado.
  String exportJson() => BuildCodec.encode(assembly.bricks,
      base: _base, fixed: assembly.fixed);

  /// Cambia el ancho de la placa base (8 a 96, de a 8). Al achicar no borra
  /// nada: si hay piezas fuera del nuevo borde, no cambia y devuelve false.
  bool setBaseWidth(int studs) => _setBase(studs, _base.depth, _base.color);

  /// Cambia el fondo de la placa base. Mismas reglas que [setBaseWidth].
  bool setBaseDepth(int studs) => _setBase(_base.width, studs, _base.color);

  /// Cambia el color de la placa base.
  void setBaseColor(BrickColor color) {
    _setBase(_base.width, _base.depth, color);
  }

  bool _setBase(int width, int depth, BrickColor color) {
    if (!BasePlates.validSide(width) || !BasePlates.validSide(depth)) {
      return false;
    }
    final next = BaseSpec(width, depth, color);
    if (next == _base) return true;
    if (width < minBaseWidth || depth < minBaseDepth) return false;
    _drag = null;
    _hovered = null;
    _reveal = null;
    _applyBase(next);
    // Las ediciones anteriores se hicieron sobre otra placa.
    _history.clear();
    _revision++;
    notifyListeners();
    return true;
  }

  void _applyBase(BaseSpec spec) {
    _base = spec;
    assembly.baseplate = spec.box;
  }

  /// Reemplaza la construccion por la del texto. Si el texto no es valido
  /// lanza [BuildFormatException] y la escena queda intacta. Con
  /// `undoable` el reemplazo es una sola edicion que se puede deshacer;
  /// sin el, es el estado inicial (restaurar al abrir).
  ///
  /// Con `piecesPerSecond` las piezas aparecen de a poco, de abajo hacia
  /// arriba. El deshacer es el mismo: un solo paso hasta el estado anterior.
  void loadJson(String source,
      {bool undoable = true, double? piecesPerSecond}) {
    final spec = BuildCodec.readBase(source);
    final loaded = BuildCodec.decode(source, baseplate: spec.box);
    _replaceAll(spec, loaded, BuildCodec.readFixed(source),
        undoable: undoable, piecesPerSecond: piecesPerSecond);
  }

  /// Reemplaza la construccion por un modelo LDraw (`.ldr` o `.mpd`).
  /// Las piezas que caen en la cuadricula son piezas normales; el resto
  /// queda como pieza fija. Lanza [LdrawFormatException] si no se puede leer.
  LdrawImport importLdraw(String source) {
    final result = LdrawImporter.import(source);
    _replaceAll(BaseSpec(result.baseSize, result.baseSize, BrickPalette.green), result.bricks, result.fixed, undoable: true);
    return result;
  }

  void _replaceAll(BaseSpec spec, List<PlacedBrick> loaded, List<FixedPiece> fixed,
      {required bool undoable, double? piecesPerSecond}) {
    _reveal = null;
    final fresh = [
      for (final brick in loaded)
        PlacedBrick(
          id: assembly.allocateId(),
          type: brick.type,
          color: brick.color,
          origin: brick.origin,
          quarterTurns: brick.quarterTurns,
        ),
    ];
    _drag = null;
    _hovered = null;
    final edit = BuildEdit(
      removed: assembly.bricks.toList(),
      added: fresh,
      removedFixed: assembly.fixed,
      addedFixed: fixed,
    );
    if (spec != _base) {
      // Otra placa: el historial anterior ya no vale.
      _applyBase(spec);
      _history.clear();
      assembly.apply(edit);
      _revision++;
    } else if (undoable) {
      _commit(edit);
    } else {
      assembly.apply(edit);
      _revision++;
    }
    if (piecesPerSecond != null && assembly.brickCount > 0) {
      _reveal = BuildReveal(assembly.bricks, piecesPerSecond: piecesPerSecond);
    }
    _emit(AssemblyEvent.placed);
    notifyListeners();
  }

  void undo() {
    _reveal = null;
    if (_drag == null) _replay(_history.undo(), AssemblyEvent.undone);
  }

  void redo() {
    _reveal = null;
    if (_drag == null) _replay(_history.redo(), AssemblyEvent.redone);
  }

  void _replay(BuildEdit? edit, AssemblyEvent event) {
    if (edit == null) return;
    assembly.apply(edit);
    _revision++;
    _hovered = null;
    _emit(event);
    notifyListeners();
  }

  void _commit(BuildEdit edit) {
    _reveal = null;
    assembly.apply(edit);
    _history.record(edit);
    _revision++;
  }

  List<PlacedBrick> _originals(DragGroup group) =>
      [for (final id in group.ids) assembly.brickById(id)!];

  void _emit(AssemblyEvent event) => onEvent?.call(event);

  void _update(VoidCallback change) {
    change();
    notifyListeners();
  }
}
