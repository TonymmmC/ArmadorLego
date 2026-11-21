import 'package:flutter/foundation.dart';

import '../domain/assembly.dart';
import '../domain/brick_catalog.dart';
import '../domain/drag_group.dart';
import '../domain/edit_history.dart';
import '../domain/grid.dart';
import '../domain/placed_brick.dart';
import '../domain/placement_solver.dart';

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

  /// Placa base 32x32, como la pieza 3811.
  static const baseplateBox = GridBox(GridPos(-16, 0, -16), GridPos(16, 0, 16));

  final Assembly assembly;
  final EditHistory _history;
  late final PlacementSolver _solver;

  BrickType _selectedType = BrickCatalog.brick2x2;
  BrickColor _selectedColor = BrickPalette.red;
  DragSession? _drag;
  BrickId? _hovered;

  BrickType get selectedType => _selectedType;
  BrickColor get selectedColor => _selectedColor;
  DragSession? get drag => _drag;
  BrickId? get hovered => _hovered;
  bool get canUndo => _history.canUndo;
  bool get canRedo => _history.canRedo;

  Set<BrickId> get draggedIds => _drag?.group.ids ?? const {};

  /// Piezas a dibujar: las fijas mas la vista previa del arrastre.
  Iterable<PlacedBrick> get sceneBricks sync* {
    final dragged = draggedIds;
    yield* assembly.bricks.where((brick) => !dragged.contains(brick.id));
    final drag = _drag;
    if (drag != null && drag.isVisible) yield* drag.placement.group.members;
  }

  void selectType(BrickType type) => _update(() => _selectedType = type);

  void selectColor(BrickColor color) => _update(() => _selectedColor = color);

  void setHovered(BrickId? id) {
    if (id != _hovered) _update(() => _hovered = id);
  }

  /// Toma una pieza y todo lo que tiene encajado encima.
  void beginMove(BrickId id) {
    final members = [
      for (final stackId in assembly.stackFrom(id)) assembly.brickById(stackId)!,
    ];
    _update(() => _drag = DragSession(
          group: DragGroup(anchorId: id, members: members),
          isSpawn: false,
        ));
  }

  void beginSpawn() {
    final brick = PlacedBrick(
      id: assembly.allocateId(),
      type: _selectedType,
      color: _selectedColor,
      origin: GridPos.zero,
    );
    _update(() => _drag = DragSession(
          group: DragGroup(anchorId: brick.id, members: [brick]),
          isSpawn: true,
        ));
  }

  /// `anchorTarget` es el origen deseado del ancla; el solver fija la altura.
  void dragTo(GridPos anchorTarget) {
    final drag = _drag;
    if (drag == null) return;
    _update(() {
      drag.placement = _solver.solve(drag.group, anchorTarget);
      drag.group = drag.placement.group;
      drag.isVisible = true;
    });
  }

  void rotateDrag() {
    final drag = _drag;
    if (drag == null) return;
    final rotated = drag.group.rotatedQuarter();
    _update(() {
      drag.placement = _solver.solve(rotated, rotated.anchor.origin);
      drag.group = drag.placement.group;
    });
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
    notifyListeners();
  }

  void clearAll() {
    _commit(BuildEdit(removed: assembly.bricks.toList()));
    _hovered = null;
    notifyListeners();
  }

  void undo() => _replay(_history.undo());

  void redo() => _replay(_history.redo());

  void _replay(BuildEdit? edit) {
    if (edit == null || _drag != null) return;
    assembly.apply(edit);
    _hovered = null;
    notifyListeners();
  }

  void _commit(BuildEdit edit) {
    assembly.apply(edit);
    _history.record(edit);
  }

  List<PlacedBrick> _originals(DragGroup group) =>
      [for (final id in group.ids) assembly.brickById(id)!];

  void _update(VoidCallback change) {
    change();
    notifyListeners();
  }
}
