import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/widgets/glass/glass.dart';

/// Development readout for the map spike: average frame time and the share of
/// slow frames over the last 120 frames. Used to decide on the blur fallback
/// on the real demo phone. Use a profile or release build for honest numbers.
class FrameStatsPill extends StatefulWidget {
  const FrameStatsPill({super.key});

  @override
  State<FrameStatsPill> createState() => _FrameStatsPillState();
}

class _FrameStatsPillState extends State<FrameStatsPill> {
  static const _window = 120;
  static const _slowMs = 16.7;

  final _totalsMs = <double>[];
  String _text = 'measuring…';
  bool _bad = false;

  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
  }

  @override
  void dispose() {
    SchedulerBinding.instance.removeTimingsCallback(_onTimings);
    super.dispose();
  }

  void _onTimings(List<FrameTiming> timings) {
    for (final t in timings) {
      _totalsMs.add(t.totalSpan.inMicroseconds / 1000);
    }
    if (_totalsMs.length > _window) {
      _totalsMs.removeRange(0, _totalsMs.length - _window);
    }
    if (_totalsMs.length < 20 || !mounted) return;
    final avg = _totalsMs.reduce((a, b) => a + b) / _totalsMs.length;
    final slow = _totalsMs.where((m) => m > _slowMs).length;
    final pct = (slow * 100 / _totalsMs.length).round();
    setState(() {
      _text = '${avg.toStringAsFixed(1)} ms · $pct% slow';
      _bad = pct > 10;
    });
  }

  @override
  Widget build(BuildContext context) {
    return GlassPill(
      label: _text,
      icon: Icons.speed_rounded,
      iconColor: _bad ? AtgColors.red : AtgColors.ok,
      semanticLabel: 'Frame timing: $_text',
    );
  }
}
