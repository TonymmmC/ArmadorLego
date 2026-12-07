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
