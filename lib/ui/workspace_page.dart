import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:three_js/three_js.dart' as three;
import 'package:vector_math/vector_math_64.dart' as vm;

import '../application/app_settings.dart';
import '../application/assembly_controller.dart';
import '../application/autosave.dart';
import '../application/example_models.dart';
import '../audio/sound_effects.dart';
import '../domain/build_codec.dart';
import '../domain/grid.dart';
import '../domain/ldraw_import.dart';
import '../interaction/camera_rig.dart';
import '../interaction/viewport_input.dart';
import '../platform/browser_io.dart';
import '../rendering/brick_scene.dart';
import '../rendering/canvas_fit.dart';
import '../rendering/render_governor.dart';
import 'help_card.dart';
import 'panel.dart';
import 'parts_list_panel.dart';
import 'parts_panel.dart';
import 'parts_sheet.dart';
import 'toolbar.dart';
import 'ui_scale.dart';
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
  late final Autosave _autosave;
  late final three.ThreeJS _three;
  late final RenderGovernor _governor;
  late final AppSettings _settings;
  final Stopwatch _clock = Stopwatch()..start();

  /// Contador de FPS: `?fps=1` en la direccion.
  final ValueNotifier<String?> _stats = ValueNotifier(null);
  final bool _showStats = Uri.base.queryParameters['fps'] == '1';
  double _nextStats = 0;

  /// Milisegundos medios (promedio movil) del dibujo y de la logica por cuadro.
  double _drawMs = 0, _logicMs = 0;
  final Stopwatch _probe = Stopwatch();
  final Stopwatch _logicProbe = Stopwatch();
  BrickScene? _scene;
  bool _showHelp = true;
  bool _compact = false;
  bool _showParts = false;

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
    final forced = switch (Uri.base.queryParameters['q']) {
      'low' => RenderQuality.low,
      'high' => RenderQuality.high,
      _ => null,
    };
    _settings = AppSettings(LocalSettingsStore(), touchFirst: _touchFirst);
    _governor = RenderGovernor(
        touchFirst: _touchFirst,
        forced: forced,
        chosen: _qualityOf(_settings.quality))
      ..onQuality = _onQuality;
    _settings.addListener(_onQualityChoice);
    _input = ViewportInput(_controller, _rig, isOverTrash: _isOverTrash);
    _input.touchMode.value = _touchFirst;
    _showHelp = false;
    _controller.addListener(() => _scene?.sync());
    _autosave = Autosave(_controller, LocalBuildStore());
    if (_autosave.restore()) {
      // El encuadre necesita el tamano de la vista, que llega con el primer cuadro.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _frameBuild();
      });
    }
    _autosave.start();
    _three = three.ThreeJS(
      setup: _setupScene,
      onSetupComplete: () => setState(() {}),
      settings: three.Settings(
        clearColor: 0xF4F4F5,
        // El antialias se fija al crear el contexto: lo pide la calidad Alta.
        antialias: _governor.antialias,
        enableShadowMap: true,
        screenResolution: _governor.dprFor(
            WidgetsBinding.instance.platformDispatcher.views.first
                .devicePixelRatio),
      ),
    );
    _three.customRenderer = _renderIfNeeded;
  }

  /// Aplica la eleccion del menu. Si exige otra geometria o otro antialias
  /// que los del arranque, guarda la construccion y recarga la pagina.
  void _onQualityChoice() {
    final choice = _qualityOf(_settings.quality);
    if (_governor.needsReload(choice)) {
      _autosave.flush();
      reloadPage();
      return;
    }
    _governor.choose(choice);
  }

  static RenderQuality? _qualityOf(QualityChoice choice) => switch (choice) {
        QualityChoice.auto => null,
        QualityChoice.high => RenderQuality.high,
        QualityChoice.medium => RenderQuality.medium,
        QualityChoice.low => RenderQuality.low,
      };

  Future<void> _setupScene() async {
    final scene = BrickScene(_three, _controller, _governor);
    await Future.wait([scene.build(), _sounds.load()]);
    _controller.onEvent = _sounds.play;
    scene.placeCamera(_rig.eye, _rig.target);
    _three.addAnimationEvent((dt) {
      if (_showStats) _logicProbe..reset()..start();
      _rig.setBase(_controller.base.width, _controller.base.depth);
      _rig.update(dt);
      scene.placeCamera(_rig.eye, _rig.target);
      scene.tick(dt);
      _advanceReveal(dt);
      _input.flush();
      if (_showStats) {
        _logicMs += (_logicProbe.elapsedMicroseconds / 1000 - _logicMs) * 0.2;
      }
    });
    _input.scene = scene;
    _input.carrying.addListener(() => scene.carrying = _input.carrying.value);
    _input.erasing.addListener(() => scene.erasing = _input.erasing.value);
    scene.touchMode = _input.touchMode.value;
    _input.touchMode.addListener(() => scene.touchMode = _input.touchMode.value);
    _scene = scene;
  }

  /// Dibuja solo si algo cambio. Con la escena quieta no gasta bateria.
  Future<void> _renderIfNeeded(three.Scene scene, three.Camera camera,
      dynamic texture, [double? dt]) async {
    final now = _clock.elapsedMicroseconds / 1e6;
    if (!_governor.shouldRender(now)) return;
    if (_governor.updateScale(now)) await _applyScale();
    _scene?.prepareFrame();
    if (_showStats) _probe..reset()..start();
    await _three.render(scene, camera, texture, dt);
    if (_showStats) {
      _drawMs += (_probe.elapsedMicroseconds / 1000 - _drawMs) * 0.2;
    }
    _governor.rendered(now);
    if (_showStats && now >= _nextStats) {
      _nextStats = now + 0.5;
      final draw = _scene?.drawStats();
      _stats.value = 'FPS ${_governor.fps.round()}  '
          'nivel ${_governor.quality.name}  '
          'dpr ${_three.dpr.toStringAsFixed(2)}  '
          'aa ${_governor.antialias ? 'si' : 'no'}  '
          'escala ${_governor.renderScale.toStringAsFixed(2)}  '
          'piezas ${_controller.assembly.brickCount}'
          '${draw == null ? '' : '  llamadas ${draw.$1}  triangulos ${draw.$2}'}'
          '  dibujo ${_drawMs.toStringAsFixed(1)} ms'
          '  logica ${_logicMs.toStringAsFixed(2)} ms';
      // Salida para medir fuera de pantalla (consola del navegador).
      debugPrint('STATS ${_stats.value}');
    }
  }

  /// Un dedo en pantalla: se dibuja a menor escala hasta soltar.
  void _markGesture() {
    if (_touchFirst) _governor.markGesture(_clock.elapsedMicroseconds / 1e6);
  }

  /// Cambia la densidad del lienzo a la escala vigente, sin rehacer el arbol.
  Future<void> _applyScale() async {
    final size = _three.screenSize;
    final media = MediaQuery.maybeOf(context);
    if (size == null || media == null) return;
    await fitCanvas(
        _three, size, _governor.dprFor(media.devicePixelRatio));
    _governor.markScene();
  }

  /// La calidad bajo sola: cambia densidad, sombras y materiales.
  void _onQuality(RenderQuality quality) {
    // Antes de armar la escena el lienzo toma la calidad al crearse.
    if (_scene == null) return;
    _scene!.applyQuality();
    final media = MediaQuery.maybeOf(context);
    if (media != null) _fit(media.size, _governor.dprFor(media.devicePixelRatio));
  }

  bool _isOverTrash(Offset globalPosition) {
    final box = _trashKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return false;
    final local = box.globalToLocal(globalPosition);
    return box.paintBounds.contains(local);
  }

  /// Centra la camara en la construccion y aleja lo justo para verla entera.
  /// Boton Centrar: encuadra la construccion, o la base si esta vacia.
  void _recenter() {
    if (_controller.assembly.bricks.isEmpty) {
      _rig.frame(vm.Vector3.zero(), _controller.baseSize * 1.4 + 6);
    } else {
      _frameBuild();
    }
    _governor.markView();
  }

  void _frameBuild() {
    final bricks = _controller.assembly.bricks.toList();
    final fixed = _controller.assembly.fixed;
    if (bricks.isEmpty && fixed.isEmpty) return;
    final lo = vm.Vector3(1e9, 1e9, 1e9);
    final hi = vm.Vector3(-1e9, -1e9, -1e9);
    // Las piezas fijas cuentan por su posicion (LDU, y hacia abajo).
    for (final piece in fixed) {
      final x = piece.pose[0] / 20, y = -piece.pose[1] / 20, z = -piece.pose[2] / 20;
      lo.setValues(math.min(lo.x, x), math.min(lo.y, y), math.min(lo.z, z));
      hi.setValues(math.max(hi.x, x), math.max(hi.y, y), math.max(hi.z, z));
    }
    for (final box in bricks.map((brick) => brick.bounds)) {
      lo.setValues(math.min(lo.x, box.min.x / 2),
          math.min(lo.y, box.min.y * LegoUnits.plateHeight),
          math.min(lo.z, box.min.z / 2));
      hi.setValues(math.max(hi.x, box.max.x / 2),
          math.max(hi.y, box.max.y * LegoUnits.plateHeight),
          math.max(hi.z, box.max.z / 2));
    }
    // Una pieza fija se mide por su origen: se suma su tamano tipico.
    final radius = (hi - lo).length / 2 + (fixed.isEmpty ? 0 : 3);
    final (distance, lift) = _framing(radius);
    _rig.frame((lo + hi) * 0.5, distance, lift: lift);
  }

  /// Distancia y subida que dejan la construccion entera dentro de la zona
  /// libre. En pantalla chica la barra de arriba y el panel de abajo tapan
  /// una parte y el alto de la vista es mayor que el ancho.
  (double, double) _framing(double radius) {
    final size = _input.viewport.isEmpty
        ? MediaQuery.maybeSizeOf(context) ?? const Size(1280, 720)
        : _input.viewport;
    final compact = _compact || _touchFirst;
    const top = 0.07, bottom = 0.31;
    final free = compact ? 1 - top - bottom : 1.0;
    final fit = math.min(size.width / size.height, free);
    final distance = radius * 2 * (compact ? 1.2 : 1.0) / (0.768 * math.min(1.0, fit)) + 6;
    return (distance, compact ? (bottom - top) / 2 : 0.0);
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
  ///
  /// Con `animate` y el modo Animado activo, las piezas se arman de a poco.
  void _load(String source, {required String failure, bool animate = false}) {
    _input.stopStamping();
    try {
      _controller.loadJson(source,
          piecesPerSecond: animate && _settings.animateBuilds
              ? _settings.buildSpeed.piecesPerSecond
              : null);
    } on BuildFormatException catch (error) {
      _toast(failure, error.message);
      return;
    }
    _frameBuild();
  }

  /// Abre un archivo y reemplaza la construccion: JSON guardado o modelo
  /// LDraw (`.ldr`, `.mpd`, `.dat`).
  Future<void> _openFile() async {
    final text = await pickTextFile(accept: '.json,.ldr,.mpd,.dat,.txt');
    if (text == null || !mounted) return;
    if (text.trimLeft().startsWith('{')) {
      _load(text, failure: 'No se pudo abrir');
    } else {
      _importLdraw(text);
    }
  }

  void _downloadFile() => downloadText('construccion.json', _controller.exportJson());

  Future<void> _loadExample(ExampleModel model) async {
    final text = await rootBundle.loadString(model.asset);
    if (!mounted) return;
    if (model.isLdraw) {
      _importLdraw(text, quiet: true);
      return;
    }
    _load(text, failure: 'No se pudo cargar', animate: true);
  }

  /// Reproduce el armado de la construccion actual con la velocidad elegida.
  void _replayBuild() {
    if (!_settings.animateBuilds) return;
    _input.stopStamping();
    _controller.replayBuild(
        piecesPerSecond: _settings.buildSpeed.piecesPerSecond);
  }

  double _lastSnap = -1;

  /// Avanza el armado animado y suena el encaje a lo sumo 8 veces por segundo.
  void _advanceReveal(double dt) {
    if (!_controller.revealing) return;
    final shown = _controller.advanceReveal(dt);
    if (shown == 0) return;
    final now = _clock.elapsedMicroseconds / 1e6;
    if (now - _lastSnap >= 0.125) {
      _lastSnap = now;
      _sounds.play(AssemblyEvent.placed);
    }
  }

  /// Tras cambiar la base: la camara se ajusta a la nueva medida.
  void _onBaseChanged() {
    _input.stopStamping();
    _rig.frame(vm.Vector3.zero(), _controller.baseSize * 1.4 + 6);
  }

  /// Importa un modelo LDraw y lo encuadra. Con `quiet` (ejemplos) no avisa.
  void _importLdraw(String text, {bool quiet = false}) {
    _input.stopStamping();
    try {
      final result = _controller.importLdraw(text);
      _frameBuild();
      if (quiet) return;
      final omitted = result.placeholders;
      ShadToaster.of(context).show(ShadToast(
        title: const Text('Modelo importado'),
        description: Text(omitted == 0
            ? '${result.total} piezas'
            : '${result.total} piezas, $omitted omitidas'),
        alignment: Alignment.topCenter,
      ));
    } on LdrawFormatException catch (error) {
      _toast('No se pudo importar', error.message);
    }
  }

  /// Agrega una construccion guardada (JSON o LDraw) sin tocar lo que ya hay:
  /// queda en el aire para ubicarla en un lugar libre y confirmar.
  Future<void> _addBuild() async {
    final text = await pickTextFile(accept: '.json,.ldr,.mpd,.dat,.txt');
    if (text == null || !mounted) return;
    _input.stopStamping();
    try {
      final result = _controller.beginAddBuild(text);
      switch (result.status) {
        case AddBuildStatus.ready:
          _input.beginAdding();
          if (result.skipped > 0) {
            ShadToaster.of(context).show(ShadToast(
              title: Text('${result.skipped} piezas omitidas'),
              description: const Text('Fuera de la cuadricula'),
              alignment: Alignment.topCenter,
            ));
          }
        case AddBuildStatus.empty:
          _toast('No se pudo agregar', 'Sin piezas');
        case AddBuildStatus.tooBig:
          _toast('No cabe en la base',
              '${result.widthStuds}×${result.depthStuds} studs; la base es ${_controller.base.width}×${_controller.base.depth}');
      }
    } on BuildFormatException catch (error) {
      _toast('No se pudo agregar', error.message);
    } on LdrawFormatException catch (error) {
      _toast('No se pudo agregar', error.message);
    }
  }

  void _newBuild() {
    _input.stopStamping();
    _controller.clearAll();
  }

  @override
  void dispose() {
    _settings.removeListener(_onQualityChoice);
    _autosave.dispose();
    _stats.dispose();
    _input.dispose();
    _three.dispose();
    three.loading.clear();
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Ajusta el lienzo al nuevo tamano o densidad sin esperar al temporizador
  /// del paquete.
  Future<void> _fit(Size size, double dpr) async {
    if (_scene == null) return;
    await fitCanvas(_three, size, dpr);
    // Cambiar el tamano del lienzo lo deja en blanco.
    _governor.markScene();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _settings,
        builder: _buildObserved,
      );

  Widget _buildObserved(BuildContext context, Widget? _) => CanvasFitObserver(
        currentSize: () => _scene == null ? null : _three.screenSize,
        currentDpr: () => _three.dpr,
        effectiveDpr: _governor.dprFor,
        onFit: _fit,
        child: _buildViewport(context),
      );

  Widget _buildViewport(BuildContext context) => ColoredBox(
        color: const Color(0xFFF4F4F5),
        child: LayoutBuilder(builder: (context, constraints) {
          _input.viewport = constraints.biggest;
          final factor = _settings.uiSize.factor;
          // El ancho que ve la interfaz ya descuenta la escala elegida.
          _compact = constraints.maxWidth / factor < compactBreakpoint ||
              _touchFirst;
          return Focus(
            focusNode: _focus,
            autofocus: true,
            onKeyEvent: _input.onKey,
            child: Listener(
              onPointerDown: (event) {
                _markGesture();
                _focus.requestFocus();
                _input.onPointerDown(event);
              },
              onPointerMove: (event) {
                _markGesture();
                _input.onPointerMove(event);
              },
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
        // Todo lo que no es la escena va en un lienzo escalado por el tamano
        // de interfaz elegido en ajustes.
        Positioned.fill(
          child: UiScaleLayer(
            factor: _settings.uiSize.factor,
            child: Builder(
              builder: (context) => Stack(children: _overlay(context)),
            ),
          ),
        ),
      ];

  List<Widget> _overlay(BuildContext context) => [
        Positioned(
          left: 12,
          top: 12 + MediaQuery.paddingOf(context).top,
          child: ModeChip(input: _input),
        ),
        Positioned(
          left: 12,
          top: 12 + MediaQuery.paddingOf(context).top,
          child: SkipChip(controller: _controller),
        ),
        // Barra de pieza al pulgar: borde derecho, bajo la mitad de la altura.
        Positioned(
          right: 12,
          top: 0,
          bottom: 0,
          child: Align(
            alignment: const Alignment(0, 0.15),
            child: PieceBar(
                controller: _controller,
                input: _input,
                onRecenter: _recenter),
          ),
        ),
        if (_showStats)
          Positioned(
            left: 8,
            top: 64, // bajo los botones Omitir y modo
            child: IgnorePointer(
              child: ValueListenableBuilder<String?>(
                valueListenable: _stats,
                builder: (context, text, _) => Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  color: const Color(0xCC000000),
                  child: Text(text ?? 'FPS ...',
                      style: const TextStyle(
                          decoration: TextDecoration.none,
                          color: Color(0xFFFFFFFF),
                          fontSize: 12,
                          fontFamily: 'monospace')),
                ),
              ),
            ),
          ),
        if (_scene == null) const Positioned.fill(child: _LoadingCover()),
        ..._compact ? _compactLayers(context) : _desktopLayers(),
      ];

  /// Pantalla chica o tactil: catalogo en barra inferior, botones flotantes
  /// sobre ella y una barra superior minima.
  List<Widget> _compactLayers(BuildContext context) {
    final inset = MediaQuery.paddingOf(context);
    // Alto que ve la interfaz, sin la escala elegida.
    final height = _input.viewport.height / UiScale.of(context);
    return [
      Positioned(
        right: 12 + inset.right,
        top: 12 + inset.top,
        child: CompactBar(
          controller: _controller,
          soundEnabled: _sounds.enabled,
          partsOpen: _showParts,
          onClaim: _input.claimUi,
          // Ayuda y lista de piezas comparten el espacio bajo la barra.
          onToggleHelp: () => setState(() {
            _showHelp = !_showHelp;
            if (_showHelp) _showParts = false;
          }),
          onToggleParts: () => setState(() {
            _showParts = !_showParts;
            if (_showParts) _showHelp = false;
          }),
          onNew: _newBuild,
          onOpen: _openFile,
          onDownload: _downloadFile,
          onExample: _loadExample,
          onAddBuild: _addBuild,
          onReplay: _replayBuild,
          settings: _settings,
          onBaseChanged: _onBaseChanged,
        ),
      ),
      if (_showParts)
        Positioned(
          right: 12 + inset.right,
          top: 72 + inset.top,
          child: PartsListPanel(
            controller: _controller,
            onClaim: _input.claimUi,
            initiallyOpen: true,
            maxListHeight: math.max(96.0, height * 0.3),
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
              adding: _input.adding,
              touch: true,
            ),
          ),
        ),
      ),
      Positioned(
        left: 8 + inset.left,
        right: 8 + inset.right,
        // Con el teclado abierto la barra sube y los resultados quedan a la vista.
        bottom: 8 + math.max(inset.bottom, MediaQuery.viewInsetsOf(context).bottom),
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
            onNew: _newBuild,
            onOpen: _openFile,
            onDownload: _downloadFile,
            onExample: _loadExample,
            onAddBuild: _addBuild,
            onReplay: _replayBuild,
            onToggleHelp: () => setState(() => _showHelp = !_showHelp),
            erasing: _input.erasing,
            onToggleErase: _input.toggleErase,
            settings: _settings,
            onBaseChanged: _onBaseChanged,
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
            child: Center(
                child: DragHint(
                    controller: _controller,
                    stamping: _input.stamping,
                    adding: _input.adding)),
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
            Text('Cargando',
                style: theme.mutedText.copyWith(fontSize: 13)),
          ]),
        ),
      ),
    );
  }
}
