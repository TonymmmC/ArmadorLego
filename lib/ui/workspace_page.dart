import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:three_js/three_js.dart' as three;
import 'package:vector_math/vector_math_64.dart' as vm;

import '../application/assembly_controller.dart';
import '../application/autosave.dart';
import '../application/example_models.dart';
import '../audio/sound_effects.dart';
import '../domain/build_codec.dart';
import '../domain/grid.dart';
import '../interaction/camera_rig.dart';
import '../interaction/viewport_input.dart';
import '../platform/browser_io.dart';
import '../rendering/brick_scene.dart';
import 'help_card.dart';
import 'panel.dart';
import 'parts_list_panel.dart';
import 'parts_panel.dart';
import 'toolbar.dart';

/// Pantalla de trabajo: escena 3D a pantalla completa y paneles flotantes.
final class WorkspacePage extends StatefulWidget {
  const WorkspacePage({super.key});

  @override
  State<WorkspacePage> createState() => _WorkspacePageState();
}

final class _WorkspacePageState extends State<WorkspacePage> {
  final AssemblyController _controller = AssemblyController();
  final CameraRig _rig = CameraRig();
  final SoundEffects _sounds = SoundEffects();
  final GlobalKey _trashKey = GlobalKey();
  final FocusNode _focus = FocusNode(debugLabel: 'viewport');
  late final ViewportInput _input;
  late final Autosave _autosave;
  late final three.ThreeJS _three;
  BrickScene? _scene;
  bool _showHelp = true;

  @override
  void initState() {
    super.initState();
    _input = ViewportInput(_controller, _rig, isOverTrash: _isOverTrash);
    _controller.addListener(() => _scene?.sync());
    _autosave = Autosave(_controller, LocalBuildStore());
    if (_autosave.restore()) _frameBuild();
    _autosave.start();
    _three = three.ThreeJS(
      setup: _setupScene,
      onSetupComplete: () => setState(() {}),
      settings: three.Settings(
        clearColor: 0xF4F4F5,
        antialias: true,
        enableShadowMap: true,
      ),
    );
  }

  Future<void> _setupScene() async {
    final scene = BrickScene(_three, _controller);
    await Future.wait([scene.build(), _sounds.load()]);
    _controller.onEvent = _sounds.play;
    scene.placeCamera(_rig.eye, _rig.target);
    _three.addAnimationEvent((dt) {
      _rig.update(dt);
      scene.placeCamera(_rig.eye, _rig.target);
      scene.tick(dt);
    });
    _input.scene = scene;
    _scene = scene;
  }

  bool _isOverTrash(Offset globalPosition) {
    final box = _trashKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return false;
    final local = box.globalToLocal(globalPosition);
    return box.paintBounds.contains(local);
  }

  /// Centra la camara en la construccion y aleja lo justo para verla entera.
  void _frameBuild() {
    final bricks = _controller.assembly.bricks.toList();
    if (bricks.isEmpty) return;
    final lo = vm.Vector3(1e9, 1e9, 1e9);
    final hi = vm.Vector3(-1e9, -1e9, -1e9);
    for (final box in bricks.map((brick) => brick.bounds)) {
      lo.setValues(math.min(lo.x, box.min.x / 2),
          math.min(lo.y, box.min.y * LegoUnits.plateHeight),
          math.min(lo.z, box.min.z / 2));
      hi.setValues(math.max(hi.x, box.max.x / 2),
          math.max(hi.y, box.max.y * LegoUnits.plateHeight),
          math.max(hi.z, box.max.z / 2));
    }
    final radius = (hi - lo).length / 2;
    _rig.frame((lo + hi) * 0.5, radius * 2.6 + 6);
  }

  void _toast(String title, String detail) => ShadToaster.of(context).show(
        ShadToast.destructive(
          title: Text(title),
          description: Text(detail),
          alignment: Alignment.topCenter,
        ),
      );

  /// Reemplaza la escena por el texto (deshacible). Si no es valido, avisa y
  /// la escena actual queda intacta.
  void _load(String source, {required String failure}) {
    _input.stopStamping();
    try {
      _controller.loadJson(source);
    } on BuildFormatException catch (error) {
      _toast(failure, error.message);
      return;
    }
    _frameBuild();
  }

  Future<void> _importFile() async {
    final text = await pickTextFile();
    if (text == null || !mounted) return;
    _load(text, failure: 'No se pudo importar');
  }

  void _exportFile() => downloadText('construccion.json', _controller.exportJson());

  Future<void> _loadExample(ExampleModel model) async {
    final text = await rootBundle.loadString(model.asset);
    if (!mounted) return;
    _load(text, failure: 'No se pudo cargar');
  }

  void _newBuild() {
    _input.stopStamping();
    _controller.clearAll();
  }

  @override
  void dispose() {
    _autosave.dispose();
    _three.dispose();
    three.loading.clear();
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: const Color(0xFFF4F4F5),
        child: LayoutBuilder(builder: (context, constraints) {
          _input.viewport = constraints.biggest;
          return Focus(
            focusNode: _focus,
            autofocus: true,
            onKeyEvent: _input.onKey,
            child: Listener(
              onPointerDown: (event) {
                _focus.requestFocus();
                _input.onPointerDown(event);
              },
              onPointerMove: _input.onPointerMove,
              onPointerHover: _input.onPointerHover,
              onPointerUp: _input.onPointerUp,
              onPointerCancel: _input.onPointerCancel,
              onPointerSignal: _input.onPointerSignal,
              child: Stack(children: _layers()),
            ),
          );
        }),
      );

  List<Widget> _layers() => [
        Positioned.fill(child: _three.build()),
        if (_scene == null) const Positioned.fill(child: _LoadingCover()),
        Positioned(
          left: 16,
          top: 16,
          bottom: 16,
          child: PartsPanel(
            controller: _controller,
            input: _input,
            trashKey: _trashKey,
          ),
        ),
        Positioned(
          right: 16,
          top: 16,
          child: Toolbar(
            controller: _controller,
            soundEnabled: _sounds.enabled,
            helpVisible: _showHelp,
            onClaim: _input.claimUi,
            onDone: _focus.requestFocus,
            onNew: _newBuild,
            onImport: _importFile,
            onExport: _exportFile,
            onExample: _loadExample,
            onToggleHelp: () => setState(() => _showHelp = !_showHelp),
          ),
        ),
        Positioned(
          right: 16,
          top: 72,
          child: PartsListPanel(
            controller: _controller,
            onClaim: _input.claimUi,
          ),
        ),
        if (_showHelp)
          Positioned(
            right: 16,
            bottom: 16,
            child: HelpCard(
              onClaim: _input.claimUi,
              onClose: () {
                setState(() => _showHelp = false);
                _focus.requestFocus();
              },
            ),
          ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 20,
          child: IgnorePointer(
            child: Center(child: DragHint(controller: _controller, stamping: _input.stamping)),
          ),
        ),
      ];
}

final class _LoadingCover extends StatelessWidget {
  const _LoadingCover();

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return ColoredBox(
      color: const Color(0xFFF4F4F5),
      child: Center(
        child: SizedBox(
          width: 200,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const ShadProgress(minHeight: 4),
            const SizedBox(height: 14),
            Text('Cargando piezas LDraw...',
                style: theme.mutedText.copyWith(fontSize: 13)),
          ]),
        ),
      ),
    );
  }
}
