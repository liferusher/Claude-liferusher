import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/generated/app_localizations.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/util/note.dart';
import '../domain/frame_history.dart';
import '../domain/target_band.dart';
import 'analyzer_controller.dart';
import 'pitch_trace_painter.dart';
import 'vowel_chart_painter.dart';

class AnalyzerScreen extends ConsumerWidget {
  const AnalyzerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final state = ref.watch(analyzerProvider);
    final controller = ref.read(analyzerProvider.notifier);
    final history = ref.watch(frameHistoryProvider);
    final listening = state.status == AnalyzerStatus.listening;

    return Scaffold(
      appBar: AppBar(
        title: Text(l.analyzerTitle),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Chip(label: Text(l.testBuild)),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (state.status == AnalyzerStatus.denied ||
                  state.status == AnalyzerStatus.deniedForever)
                _PermissionCard(
                  forever: state.status == AnalyzerStatus.deniedForever,
                  onRetry: controller.start,
                  onSettings: controller.openSettings,
                ),
              if (state.status == AnalyzerStatus.error)
                _InfoCard(text: l.micError),
              _Readout(
                history: history,
                band: state.band,
                listening: listening,
              ),
              const SizedBox(height: 12),
              _SectionCard(
                title: l.pitchLabel,
                child: SizedBox(
                  height: 220,
                  child: _PitchTrace(history: history, band: state.band),
                ),
              ),
              const SizedBox(height: 12),
              _BandSelector(band: state.band, onChanged: controller.setBand),
              const SizedBox(height: 12),
              _SectionCard(
                title: l.resonanceLabel,
                child: _VowelChart(history: history),
              ),
              const SizedBox(height: 12),
              Text(
                l.privacyNote,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
      // Always reachable with the thumb, whatever is scrolled into view.
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: _StartStop(
            listening: listening,
            busy: state.status == AnalyzerStatus.starting,
            onStart: controller.start,
            onStop: controller.stop,
          ),
        ),
      ),
    );
  }
}

/// Big pitch number + note + in/out of range. Refreshes at 10 Hz (not per
/// frame) so the text is readable and the UI stays cheap.
class _Readout extends StatefulWidget {
  const _Readout({
    required this.history,
    required this.band,
    required this.listening,
  });
  final FrameHistory history;
  final TargetBand band;
  final bool listening;

  @override
  State<_Readout> createState() => _ReadoutState();
}

class _ReadoutState extends State<_Readout> {
  Timer? _timer;
  double? _hz;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 100), (_) {
      final hz = widget.history.latestVoiced()?.f0Hz;
      if (hz != _hz && mounted) setState(() => _hz = hz);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final hz = _hz;
    final pos = hz == null ? null : positionIn(widget.band, hz);
    final (posText, posColor) = switch (pos) {
      BandPosition.inside => (l.inRange, theme.colorScheme.primary),
      BandPosition.below => (l.belowRange, theme.colorScheme.secondary),
      BandPosition.above => (l.aboveRange, theme.colorScheme.secondary),
      null => (null, null),
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
        child: Column(
          children: [
            Semantics(
              liveRegion: true,
              child: Text(
                hz == null ? '—' : '${hz.round()} Hz',
                style: theme.textTheme.displayMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 4),
            AnimatedSwitcher(
              duration: kGentle,
              child: Text(
                hz == null
                    ? (widget.listening ? l.speakToStart : ' ')
                    : [?noteName(hz), ?posText].join(' · '),
                key: ValueKey('$hz$posText'),
                style: theme.textTheme.titleMedium?.copyWith(color: posColor),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PitchTrace extends StatelessWidget {
  const _PitchTrace({required this.history, required this.band});
  final FrameHistory history;
  final TargetBand band;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return RepaintBoundary(
      child: CustomPaint(
        size: Size.infinite,
        painter: PitchTracePainter(
          history: history,
          band: band,
          lineColor: scheme.primary,
          bandColor: AppColors.softPink.withValues(alpha: 0.35),
          gridColor: scheme.onSurface.withValues(alpha: 0.08),
          labelStyle: Theme.of(context).textTheme.labelSmall!
              .copyWith(color: scheme.onSurface.withValues(alpha: 0.6)),
        ),
      ),
    );
  }
}

class _VowelChart extends StatelessWidget {
  const _VowelChart({required this.history});
  final FrameHistory history;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AspectRatio(
          aspectRatio: 1.4,
          child: RepaintBoundary(
            child: CustomPaint(
              painter: VowelChartPainter(
                history: history,
                dotColor: scheme.secondary,
                frameColor: scheme.onSurface.withValues(alpha: 0.12),
                labelStyle: theme.textTheme.titleMedium!.copyWith(
                  color: scheme.onSurface.withValues(alpha: 0.35),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        ListenableBuilder(
          listenable: history,
          builder: (context, _) {
            final fm = history.recentFormants();
            // F1 is less precise at high pitch, so show both rounded to 10 Hz.
            int r10(double v) => (v / 10).round() * 10;
            return Text(
              fm == null ? ' ' : l.formantReadout(r10(fm.f1), r10(fm.f2)),
              style: theme.textTheme.bodyMedium,
            );
          },
        ),
        const SizedBox(height: 4),
        Text(l.resonanceHint, style: theme.textTheme.bodySmall),
      ],
    );
  }
}

class _BandSelector extends StatelessWidget {
  const _BandSelector({required this.band, required this.onChanged});
  final TargetBand band;
  final ValueChanged<TargetBand> onChanged;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final labels = {
      TargetBand.higher: l.bandHigher,
      TargetBand.middle: l.bandMiddle,
      TargetBand.lower: l.bandLower,
      TargetBand.off: l.bandOff,
    };
    return _SectionCard(
      title: l.targetLabel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final e in labels.entries)
                ChoiceChip(
                  label: Text(e.value),
                  selected: band == e.key,
                  onSelected: (_) => onChanged(e.key),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(l.targetHint, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _StartStop extends StatelessWidget {
  const _StartStop({
    required this.listening,
    required this.busy,
    required this.onStart,
    required this.onStop,
  });
  final bool listening, busy;
  final VoidCallback onStart, onStop;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (listening)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.fiber_manual_record,
                  color: Colors.redAccent,
                  size: 16,
                ),
                const SizedBox(width: 6),
                Text(l.micOn),
              ],
            ),
          ),
        FilledButton.icon(
          onPressed: busy ? null : (listening ? onStop : onStart),
          icon: Icon(listening ? Icons.stop_rounded : Icons.mic_rounded),
          label: Text(listening ? l.stopListening : l.startListening),
        ),
      ],
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Card(
      color: Theme.of(context).colorScheme.secondaryContainer,
      child: Padding(padding: const EdgeInsets.all(16), child: Text(text)),
    ),
  );
}

class _PermissionCard extends StatelessWidget {
  const _PermissionCard({
    required this.forever,
    required this.onRetry,
    required this.onSettings,
  });
  final bool forever;
  final VoidCallback onRetry, onSettings;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        color: theme.colorScheme.secondaryContainer,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l.micNeededTitle, style: theme.textTheme.titleMedium),
              const SizedBox(height: 6),
              Text(l.micNeededBody),
              const SizedBox(height: 12),
              forever
                  ? FilledButton.tonal(
                      onPressed: onSettings,
                      child: Text(l.openSettings),
                    )
                  : FilledButton.tonal(
                      onPressed: onRetry,
                      child: Text(l.tryAgain),
                    ),
            ],
          ),
        ),
      ),
    );
  }
}
