import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import '../application/app_settings.dart';
import '../application/autosave.dart';

JSObject get _document => globalContext.getProperty<JSObject>('document'.toJS);

JSObject get _url => globalContext.getProperty<JSObject>('URL'.toJS);

/// Ultima construccion en `localStorage`.
final class LocalBuildStore implements BuildStore {
  static const String _key = 'armador-lego-3d:construccion';

  JSObject? get _storage {
    try {
      return globalContext.getProperty<JSObject>('localStorage'.toJS);
    } catch (_) {
      return null;
    }
  }

  @override
  String? read() {
    try {
      return _storage
          ?.callMethod<JSString?>('getItem'.toJS, _key.toJS)
          ?.toDart;
    } catch (_) {
      return null;
    }
  }

  @override
  void write(String json) {
    try {
      _storage?.callMethod<JSAny?>('setItem'.toJS, _key.toJS, json.toJS);
    } catch (_) {
      // Cuota llena o almacenamiento bloqueado: se pierde solo este guardado.
    }
  }

  @override
  void onLeave(void Function() callback) {
    globalContext.callMethod<JSAny?>('addEventListener'.toJS, 'pagehide'.toJS,
        ((JSAny _) => callback()).toJS);
    _document.callMethod<JSAny?>('addEventListener'.toJS,
        'visibilitychange'.toJS, ((JSAny _) {
      final state =
          _document.getProperty<JSString>('visibilityState'.toJS).toDart;
      if (state == 'hidden') callback();
    }).toJS);
  }
}

/// Ajustes del usuario en `localStorage`.
final class LocalSettingsStore implements SettingsStore {
  JSObject? get _storage {
    try {
      return globalContext.getProperty<JSObject>('localStorage'.toJS);
    } catch (_) {
      return null;
    }
  }

  @override
  String? read(String key) {
    try {
      return _storage
          ?.callMethod<JSString?>('getItem'.toJS, key.toJS)
          ?.toDart;
    } catch (_) {
      return null;
    }
  }

  @override
  void write(String key, String value) {
    try {
      _storage?.callMethod<JSAny?>('setItem'.toJS, key.toJS, value.toJS);
    } catch (_) {
      // Almacenamiento bloqueado: la eleccion solo dura la sesion.
    }
  }
}

/// Recarga la pagina.
void reloadPage() {
  globalContext
      .getProperty<JSObject>('location'.toJS)
      .callMethod<JSAny?>('reload'.toJS);
}

/// Descarga `content` como archivo `.json`.
void downloadText(String fileName, String content) {
  final options = JSObject()..['type'] = 'application/json'.toJS;
  final blob = globalContext
      .getProperty<JSFunction>('Blob'.toJS)
      .callAsConstructor<JSObject>([content.toJS].toJS, options);
  final url = _url.callMethod<JSString>('createObjectURL'.toJS, blob);
  final anchor = _document.callMethod<JSObject>('createElement'.toJS, 'a'.toJS)
    ..['href'] = url
    ..['download'] = fileName.toJS;
  _document
      .getProperty<JSObject>('body'.toJS)
      .callMethod<JSAny?>('appendChild'.toJS, anchor);
  anchor.callMethod<JSAny?>('click'.toJS);
  anchor.callMethod<JSAny?>('remove'.toJS);
  _url.callMethod<JSAny?>('revokeObjectURL'.toJS, url);
}

/// Abre el selector de archivos y devuelve el texto elegido, o null si se
/// cancela.
Future<String?> pickTextFile({String accept = '.json,application/json'}) {
  final completer = Completer<String?>();
  final input =
      _document.callMethod<JSObject>('createElement'.toJS, 'input'.toJS)
        ..['type'] = 'file'.toJS
        ..['accept'] = accept.toJS;
  input.callMethod<JSAny?>('addEventListener'.toJS, 'cancel'.toJS,
      ((JSAny _) {
    if (!completer.isCompleted) completer.complete(null);
  }).toJS);
  input.callMethod<JSAny?>('addEventListener'.toJS, 'change'.toJS,
      ((JSAny _) {
    final files = input.getProperty<JSObject>('files'.toJS);
    final file = files.callMethod<JSObject?>('item'.toJS, 0.toJS);
    if (file == null) {
      if (!completer.isCompleted) completer.complete(null);
      return;
    }
    file.callMethod<JSPromise<JSString>>('text'.toJS).toDart.then(
          (text) => completer.complete(text.toDart),
          onError: (Object _) => completer.complete(null),
        );
  }).toJS);
  input.callMethod<JSAny?>('click'.toJS);
  return completer.future;
}
