import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

import '../application/assembly_controller.dart';

/// Sonidos de las acciones del armador.
///
/// Colocar, levantar, rotar y quitar son grabaciones reales de ladrillos LEGO
/// (Freesound, CC0). Error y deshacer son de Kenney (CC0). Ver
/// `assets/sounds/CREDITS.md`. Escucha los eventos del controlador; el dominio
/// no sabe que hay audio.
final class SoundEffects {
  SoundEffects();

  static const Map<AssemblyEvent, List<String>> _files = {
    AssemblyEvent.placed: [
      'place_1.mp3', 'place_2.mp3', 'place_3.mp3', 'place_4.mp3',
    ],
    AssemblyEvent.picked: ['pickup.mp3'],
    AssemblyEvent.removed: ['remove.mp3'],
    AssemblyEvent.rotated: ['rotate.mp3'],
    AssemblyEvent.rejected: ['invalid.mp3'],
    AssemblyEvent.undone: ['undo.mp3'],
    AssemblyEvent.redone: ['undo.mp3'],
  };

  static const Map<AssemblyEvent, double> _volumes = {
    AssemblyEvent.placed: 0.9,
    AssemblyEvent.picked: 0.6,
    AssemblyEvent.removed: 0.5,
    AssemblyEvent.rotated: 0.9,
    AssemblyEvent.rejected: 0.4,
  };

  final ValueNotifier<bool> enabled = ValueNotifier(true);
  final Map<String, AudioPool> _pools = {};
  final math.Random _random = math.Random();

  Future<void> load() async {
    final names = {for (final list in _files.values) ...list};
    for (final name in names) {
      _pools[name] = await AudioPool.createFromAsset(
        path: 'sounds/$name',
        maxPlayers: 4,
      );
    }
  }

  /// Variantes al azar para que colocar muchas piezas no suene repetido.
  void play(AssemblyEvent event) {
    final options = _files[event];
    if (!enabled.value || options == null) return;
    final pool = _pools[options[_random.nextInt(options.length)]];
    pool?.start(volume: _volumes[event] ?? 0.7);
  }
}
