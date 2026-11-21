import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'ui/workspace_page.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // El clic derecho desplaza la camara; el menu del navegador estorba.
  if (kIsWeb) BrowserContextMenu.disableContextMenu();
  runApp(const BrickAssemblerApp());
}

final class BrickAssemblerApp extends StatelessWidget {
  const BrickAssemblerApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Armador LEGO 3D',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorSchemeSeed: const Color(0xFF1E5AA8),
          useMaterial3: true,
        ),
        home: const WorkspacePage(),
      );
}
