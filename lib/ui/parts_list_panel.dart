import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../application/assembly_controller.dart';
import '../domain/parts_list.dart';
import 'brick_icon.dart';
import 'panel.dart';

/// Lista de piezas de la construccion: cantidad por tipo y color, y total.
/// Plegada por defecto: solo muestra el total.
final class PartsListPanel extends StatefulWidget {
  const PartsListPanel({
    super.key,
    required this.controller,
    required this.onClaim,
    this.initiallyOpen = false,
    this.maxListHeight = 280,
  });

  final AssemblyController controller;
  final VoidCallback onClaim;
  final bool initiallyOpen;
  final double maxListHeight;

  @override
  State<PartsListPanel> createState() => _PartsListPanelState();
}

final class _PartsListPanelState extends State<PartsListPanel> {
  late bool _open = widget.initiallyOpen;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final scheme = theme.colorScheme;
    return SizedBox(
      width: 248,
      child: FloatingPanel(
        onClaim: widget.onClaim,
        child: ListenableBuilder(
          listenable: widget.controller,
          builder: (context, _) {
            final lines = countParts(widget.controller.assembly.bricks);
            final total = widget.controller.assembly.brickCount;
            return Column(mainAxisSize: MainAxisSize.min, children: [
              MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _open = !_open),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
                    child: Row(children: [
                      const PanelLabel('Piezas'),
                      const SizedBox(width: 8),
                      Text('$total',
                          style: theme.mutedText.copyWith(
                            fontFamily: 'packages/shadcn_ui/GeistMono',
                            fontSize: 12,
                          )),
                      const Spacer(),
                      Icon(
                        _open ? LucideIcons.chevronUp : LucideIcons.chevronDown,
                        size: 16,
                        color: scheme.mutedForeground,
                      ),
                    ]),
                  ),
                ),
              ),
              if (_open) ...[
                Container(
                    height: 1,
                    width: double.infinity,
                    color: scheme.border),
                if (lines.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Text('Sin piezas',
                        style: theme.mutedText.copyWith(fontSize: 13)),
                  )
                else
                  ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: widget.maxListHeight),
                    child: ListView.builder(
                      shrinkWrap: true,
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      itemCount: lines.length,
                      itemBuilder: (context, index) => _Row(lines[index]),
                    ),
                  ),
              ],
            ]);
          },
        ),
      ),
    );
  }
}

final class _Row extends StatelessWidget {
  const _Row(this.line);

  final PartsLine line;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return ShadTooltip(
      builder: (_) => Text(line.color.name),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        child: Row(children: [
          SizedBox(
            width: 40,
            height: 22,
            child: BrickIcon(
              type: line.type,
              color: Color(line.color.argb),
              size: const Size(40, 22),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              line.type.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.small
                  .copyWith(fontSize: 12.5, fontWeight: FontWeight.w500),
            ),
          ),
          const SizedBox(width: 8),
          Text('${line.count}',
              style: theme.textTheme.small.copyWith(
                fontFamily: 'packages/shadcn_ui/GeistMono',
                fontSize: 12.5,
              )),
        ]),
      ),
    );
  }
}
