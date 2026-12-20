import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../providers/macro_providers.dart';
import '../../utils/haptics.dart';
import '../../utils/icon_catalog.dart';
import '../../widgets/ir_hardware_banner.dart';

/// Führt ein Makro aus und zeigt den Fortschritt mit Stopp-Schaltfläche.
class MacroRunScreen extends ConsumerStatefulWidget {
  final String macroId;

  const MacroRunScreen({super.key, required this.macroId});

  @override
  ConsumerState<MacroRunScreen> createState() => _MacroRunScreenState();
}

class _MacroRunScreenState extends ConsumerState<MacroRunScreen> {
  late final MacroRunController _controller;

  @override
  void initState() {
    super.initState();
    _controller = ref.read(macroRunProvider.notifier);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _controller.start(widget.macroId);
    });
  }

  @override
  void dispose() {
    _controller.stop();
    super.dispose();
  }

  Future<void> _restart() async {
    Haptics.press();
    await _controller.start(widget.macroId);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(macroRunProvider);
    final entry = ref.watch(macroWithStepsProvider(widget.macroId)).value;
    final scheme = Theme.of(context).colorScheme;
    final belongsHere = state.macroId == widget.macroId;
    final name = (belongsHere ? state.macroName : null) ??
        entry?.macro.name ??
        'Makro';
    final icon = IconCatalog.macroIcon(entry?.macro.iconKey);
    final total = belongsHere ? state.totalSteps : 0;
    final running = belongsHere && state.running;
    final finished = belongsHere && state.finished && !state.running;
    final progress = total == 0
        ? 0.0
        : running
            ? state.currentIndex / total
            : state.hasError
                ? (state.currentIndex + 1) / total
                : 1.0;

    return Scaffold(
      appBar: AppBar(title: const Text('Makro ausführen')),
      body: Column(
        children: <Widget>[
          const IrHardwareBanner(),
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Column(
                    children: <Widget>[
                      SizedBox(
                        width: 148,
                        height: 148,
                        child: Stack(
                          alignment: Alignment.center,
                          children: <Widget>[
                            SizedBox(
                              width: 148,
                              height: 148,
                              child: CircularProgressIndicator(
                                value: running ? progress : null,
                                strokeWidth: 7,
                                backgroundColor: scheme.surfaceContainerHighest,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  state.hasError && finished ? scheme.error : scheme.primary,
                                ),
                              ),
                            ),
                            Container(
                              width: 104,
                              height: 104,
                              decoration: BoxDecoration(
                                color: running
                                    ? scheme.primaryContainer
                                    : scheme.surfaceContainerHigh,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                running ? icon : (state.hasError ? Icons.error_outline : Icons.check_rounded),
                                size: 46,
                                color: running
                                    ? scheme.onPrimaryContainer
                                    : (state.hasError ? scheme.error : scheme.primary),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 22),
                      Text(
                        name,
                        textAlign: TextAlign.center,
                        style: Theme.of(context)
                            .textTheme
                            .headlineSmall
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 10),
                      if (running)
                        Text(
                          'Schritt ${state.currentIndex + 1} von $total: ${state.currentLabel ?? ''}',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleMedium,
                        )
                      else if (finished)
                        Text(
                          state.message ?? 'Makro abgeschlossen.',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                color: state.hasError
                                    ? scheme.error
                                    : state.cancelled
                                        ? scheme.onSurfaceVariant
                                        : scheme.primary,
                                fontWeight: FontWeight.w700,
                              ),
                        )
                      else
                        Text(
                          'Makro wird gestartet …',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      if (total > 0) ...<Widget>[
                        const SizedBox(height: 18),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(
                            value: progress.clamp(0.0, 1.0),
                            minHeight: 8,
                            backgroundColor: scheme.surfaceContainerHighest,
                          ),
                        ),
                      ],
                      if (running && entry != null) ...<Widget>[
                        const SizedBox(height: 18),
                        Text(
                          'Gesamtdauer inkl. Pausen: ca. ${_duration(entry.estimatedDurationMs)}',
                          style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
                        ),
                      ],
                      const SizedBox(height: 28),
                      if (running)
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: scheme.error,
                              foregroundColor: scheme.onError,
                              minimumSize: const Size(48, 54),
                            ),
                            onPressed: () {
                              Haptics.heavy();
                              _controller.stop();
                            },
                            icon: const Icon(Icons.stop_rounded, size: 26),
                            label: const Text('Stopp'),
                          ),
                        )
                      else if (finished) ...<Widget>[
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: _restart,
                            icon: const Icon(Icons.replay),
                            label: const Text('Erneut ausführen'),
                          ),
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: () => context.pop(),
                            icon: const Icon(Icons.arrow_back),
                            label: const Text('Zurück'),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static String _duration(int ms) {
    final seconds = ms / 1000;
    if (seconds == seconds.roundToDouble()) return '${seconds.round()} s';
    return '${seconds.toStringAsFixed(1).replaceAll('.', ',')} s';
  }
}
