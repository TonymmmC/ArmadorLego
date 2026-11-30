// Acceso al navegador: almacenamiento local, descarga y selector de archivo.
// Fuera de la web (pruebas en la VM) se usa una version en memoria.
export 'browser_io_stub.dart'
    if (dart.library.js_interop) 'browser_io_web.dart';
