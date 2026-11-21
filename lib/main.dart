import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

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
  Widget build(BuildContext context) => ShadApp.custom(
        theme: ShadThemeData(
          brightness: Brightness.light,
          colorScheme: const ShadZincColorScheme.light(),
          radius: BorderRadius.circular(8),
        ),
        appBuilder: (context) => MaterialApp(
          title: 'Armador LEGO 3D',
          debugShowCheckedModeBanner: false,
          theme: Theme.of(context),
          localizationsDelegates: const [GlobalShadLocalizations.delegate],
          builder: (context, child) => ShadAppBuilder(child: child!),
          home: const WorkspacePage(),
        ),
      );
}
