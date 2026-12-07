import '../application/app_settings.dart';
import '../application/autosave.dart';

/// Version sin navegador: guarda en memoria.
final class LocalBuildStore implements BuildStore {
  String? _saved;

  @override
  String? read() => _saved;

  @override
  void write(String json) => _saved = json;

  @override
  void onLeave(void Function() callback) {}
}

void downloadText(String fileName, String content) {}

Future<String?> pickTextFile({String accept = ''}) async => null;

/// Version sin navegador: ajustes en memoria.
final class LocalSettingsStore implements SettingsStore {
  static final Map<String, String> _values = {};

  @override
  String? read(String key) => _values[key];

  @override
  void write(String key, String value) => _values[key] = value;
}

/// Recarga la pagina. Fuera del navegador no hace nada.
void reloadPage() {}
