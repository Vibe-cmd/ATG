import 'package:material_ui/material_ui.dart';

import '../../theme/atg_theme.dart';
import '../../theme/tokens.dart';

class TimelineStep {
  const TimelineStep(this.label, {this.subtitle});

  final String label;
  final String? subtitle;
}

/// Vertical job timeline: done steps are green ticks, the current step is an
/// azure ring, upcoming steps are muted. Used for the request lifecycle
/// (searching, accepted, en route, arrived, in service, completed).
class StatusTimeline extends StatelessWidget {
  const StatusTimeline({
    super.key,
    required this.steps,
    required this.currentIndex,
  });

  final List<TimelineStep> steps;

  /// Index of the active step. Steps before it are done. A value equal to
  /// `steps.length` means every step is done.
  final int currentIndex;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < steps.length; i++)
          _Row(
            step: steps[i],
            state: i < currentIndex
                ? _StepState.done
                : i == currentIndex
                ? _StepState.active
                : _StepState.todo,
            isLast: i == steps.length - 1,
          ),
      ],
    );
  }
}

enum _StepState { done, active, todo }

class _Row extends StatelessWidget {
  const _Row({required this.step, required this.state, required this.isLast});

  final TimelineStep step;
  final _StepState state;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final done = state == _StepState.done;
    final active = state == _StepState.active;
    final color = done
        ? AtgColors.ok
        : active
        ? AtgColors.azure
        : AtgColors.mute.withValues(alpha: 0.45);
    final stateLabel = switch (state) {
      _StepState.done => 'done',
      _StepState.active => 'current step',
      _StepState.todo => 'upcoming',
    };
    return Semantics(
      container: true,
      label:
          '${step.label}, $stateLabel'
          '${step.subtitle == null ? '' : '. ${step.subtitle}'}',
      child: ExcludeSemantics(child: _visual(done, active, color)),
    );
  }

  Widget _visual(bool done, bool active, Color color) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 28,
            child: Column(
              children: [
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: done ? AtgColors.ok : Colors.white,
                    border: Border.all(color: color, width: active ? 6 : 2),
                  ),
                  child: done
                      ? const Icon(
                          Icons.check_rounded,
                          size: 14,
                          color: Colors.white,
                        )
                      : null,
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 2),
                      color: done ? AtgColors.ok : color,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    step.label,
                    style:
                        AtgText.body(
                          size: 14.5,
                          color: state == _StepState.todo
                              ? AtgColors.mute
                              : AtgColors.navy,
                        ).copyWith(
                          fontWeight: active
                              ? FontWeight.w800
                              : FontWeight.w700,
                        ),
                  ),
                  if (step.subtitle != null)
                    Text(step.subtitle!, style: AtgText.caption()),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
