import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:three_js/three_js.dart' as three;

import '../application/assembly_controller.dart';
import '../audio/sound_effects.dart';
import '../interaction/camera_rig.dart';
import '../interaction/viewport_input.dart';
import '../rendering/brick_scene.dart';
import 'help_card.dart';
import 'panel.dart';
import 'parts_panel.dart';
import 'parts_sheet.dart';
import 'toolbar.dart';
import 'touch_controls.dart';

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
  late final three.ThreeJS _three;
  BrickScene? _scene;
  bool _showHelp = true;
  bool _compact = false;

  /// Ancho bajo el cual el catalogo pasa a barra inferior. Cubre celulares y
  /// tablets en vertical.
  static const double compactBreakpoint = 900;

  /// Celulares y tablets: dedo como entrada principal desde el inicio.
  static final bool _touchFirst = const {
    TargetPlatform.android,
    TargetPlatform.iOS,
    TargetPlatform.fuchsia,
  }.contains(defaultTargetPlatform);

  @override
  void initState() {
    super.initState();
    _input = ViewportInput(_controller, _rig, isOverTrash: _isOverTrash);
    _input.touchMode.value = _touchFirst;
    _showHelp = !_touchFirst;
    _controller.addListener(() => _scene?.sync());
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

  @override
  void dispose() {
    _input.dispose();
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
          _compact = constraints.maxWidth < compactBreakpoint || _touchFirst;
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
        ..._compact ? _compactLayers() : _desktopLayers(),
      ];

  /// Pantalla chica o tactil: catalogo en barra inferior, botones flotantes
  /// sobre ella y una barra superior minima.
  List<Widget> _compactLayers() {
    final inset = MediaQuery.paddingOf(context);
    final height = _input.viewport.height;
    return [
      Positioned(
        right: 12 + inset.right,
        top: 12 + inset.top,
        child: CompactBar(
          controller: _controller,
          soundEnabled: _sounds.enabled,
          onClaim: _input.claimUi,
          onToggleHelp: () => setState(() => _showHelp = !_showHelp),
        ),
      ),
      if (_showHelp)
        Positioned(
          left: 12 + inset.left,
          right: 12 + inset.right,
          top: 72 + inset.top,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: HelpCard(
                touch: true,
                width: double.infinity,
                onClaim: _input.claimUi,
                onClose: () => setState(() => _showHelp = false),
              ),
            ),
          ),
        ),
      Positioned(
        left: 0,
        right: 0,
        top: 72 + inset.top,
        child: IgnorePointer(
          child: Center(
            child: DragHint(
              controller: _controller,
              stamping: _input.stamping,
              touch: true,
            ),
          ),
        ),
      ),
      Positioned(
        left: 8 + inset.left,
        right: 8 + inset.right,
        bottom: 8 + inset.bottom,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
            child: TouchActions(controller: _controller, input: _input),
          ),
          PartsSheet(
            controller: _controller,
            input: _input,
            trashKey: _trashKey,
            startOpen: height >= 600,
          ),
        ]),
      ),
    ];
  }

  List<Widget> _desktopLayers() => [
        // Pantalla tactil grande con layout de escritorio: sin teclado, los
        // botones de rotar, quitar y deshacer aparecen al tocar.
        Positioned(
          left: 312,
          top: 16,
          width: 360,
          child: ValueListenableBuilder<bool>(
            valueListenable: _input.touchMode,
            builder: (context, touch, _) => touch
                ? TouchActions(controller: _controller, input: _input)
                : const SizedBox.shrink(),
          ),
        ),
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
            onToggleHelp: () => setState(() => _showHelp = !_showHelp),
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
