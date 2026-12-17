import 'dart:async';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../providers/crash_controller.dart';

/// The last seconds of accelerometer readings with the impact threshold drawn
/// as a dashed line. Redraws ten times a second from the controller's buffer.
class GForceChart extends ConsumerStatefulWidget {
  const GForceChart({super.key, required this.thresholdG});

  final double thresholdG;

  @override
  ConsumerState<GForceChart> createState() => _GForceChartState();
}

class _GForceChartState extends ConsumerState<GForceChart> {
  Timer? _redraw;

  @override
  void initState() {
    super.initState();
    _redraw = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _redraw?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = ref.read(crashControllerProvider.notifier);
    final points = controller.buffer.points;
    final peak = controller.buffer.peak;
    final top = [
      widget.thresholdG + 1,
      peak + 0.5,
      3.0,
    ].reduce((a, b) => a > b ? a : b);
    final spots = [for (final p in points) FlSpot(p.$1, p.$2)];
    final step = top > 6 ? 2.0 : 1.0;

    return Semantics(
      label:
          'Live accelerometer graph. Now ${controller.lastG.toStringAsFixed(2)} g. '
          'Impact threshold ${widget.thresholdG.toStringAsFixed(1)} g.',
      child: ExcludeSemantics(
        child: SizedBox(
          height: 150,
          child: LineChart(
            LineChartData(
              minX: -12,
              maxX: 0,
              minY: 0,
              maxY: top,
              clipData: const FlClipData.all(),
              gridData: FlGridData(
                drawVerticalLine: false,
                horizontalInterval: step,
                getDrawingHorizontalLine: (_) => FlLine(
                  color: AtgColors.mute.withValues(alpha: 0.18),
                  strokeWidth: 1,
                ),
              ),
              borderData: FlBorderData(show: false),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(),
                rightTitles: const AxisTitles(),
                bottomTitles: const AxisTitles(),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 34,
                    interval: step,
                    getTitlesWidget: (value, meta) => Text(
                      '${value.toStringAsFixed(0)} g',
                      style: AtgText.caption(size: 10.5),
                    ),
                  ),
                ),
              ),
              extraLinesData: ExtraLinesData(
                horizontalLines: [
                  HorizontalLine(
                    y: widget.thresholdG,
                    color: AtgColors.red,
                    strokeWidth: 2,
                    dashArray: const [6, 4],
                  ),
                ],
              ),
              lineTouchData: const LineTouchData(enabled: false),
              lineBarsData: [
                LineChartBarData(
                  spots: spots.isEmpty ? [const FlSpot(0, 1)] : spots,
                  isCurved: false,
                  barWidth: 2.5,
                  color: AtgColors.azure,
                  dotData: const FlDotData(show: false),
                ),
              ],
            ),
            duration: Duration.zero,
          ),
        ),
      ),
    );
  }
}
