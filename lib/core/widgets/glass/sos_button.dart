import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/tokens.dart';

/// The SOS button: hold for 1.5 s, a progress ring fills, then [onTriggered]
/// fires once. Releasing early cancels. Screen readers get a single
/// "activate" action so the hold is not required.
class SosButton extends StatefulWidget {
  const SosButton({
    super.key,
    required this.onTriggered,
    this.holdDuration = AtgDurations.sosHold,
    this.enabled = true,
    this.size = 250,
  });

  final VoidCallback onTriggered;
  final Duration holdDuration;
  final bool enabled;
  final double size;

  @override
  State<SosButton> createState() => _SosButtonState();
}

class _SosButtonState extends State<SosButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _hold = AnimationController(
    vsync: this,
    duration: widget.holdDuration,
  )..addStatusListener(_onStatus);

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      HapticFeedback.heavyImpact();
      widget.onTriggered();
      // Let the full ring show for a moment, then reset.
      Future<void>.delayed(const Duration(milliseconds: 250), () {
        if (mounted) _hold.reverse();
      });
    }
  }

  void _start() {
    if (!widget.enabled) return;
    if (_hold.status == AnimationStatus.completed) return; // still resetting
    HapticFeedback.selectionClick();
    _hold.forward();
  }

  void _cancel() {
    if (_hold.status == AnimationStatus.forward) {
      _hold.animateBack(0, duration: const Duration(milliseconds: 200));
    }
  }

  Offset? _downAt;

  /// Dragging the finger away (for example to scroll) cancels the hold.
  static const _slop = 48.0;

  void _onMove(PointerMoveEvent e) {
    final start = _downAt;
    if (start != null && (e.position - start).distance > _slop) _cancel();
  }

  @override
  void dispose() {
    _hold.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scale = widget.size / 250;
    final core = 164 * scale;
    return Semantics(
      button: true,
      enabled: widget.enabled,
      label: 'SOS. Hold for 1.5 seconds to send an emergency request.',
      onTap: widget.enabled ? widget.onTriggered : null,
      child: ExcludeSemantics(
        child: SizedBox(
          width: widget.size,
          height: widget.size,
          // A raw pointer listener starts the hold the instant the finger
          // lands, so it takes exactly 1.5 s (a tap recogniser adds ~100 ms).
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (e) {
              _downAt = e.position;
              _start();
            },
            onPointerMove: _onMove,
            onPointerUp: (_) => _cancel(),
            onPointerCancel: (_) => _cancel(),
            child: AnimatedBuilder(
              animation: _hold,
              builder: (context, _) {
                final pressed = _hold.value > 0;
                return Stack(
                  alignment: Alignment.center,
                  children: [
                    _Ring(
                      inset: 0,
                      color: AtgColors.azure.withValues(alpha: 0.25),
                    ),
                    _Ring(
                      inset: 26 * scale,
                      color: AtgColors.red.withValues(alpha: 0.22),
                    ),
                    AnimatedScale(
                      scale: pressed ? 0.96 : 1,
                      duration: AtgDurations.quick,
                      child: Opacity(
                        opacity: widget.enabled ? 1 : 0.5,
                        child: Container(
                          width: core,
                          height: core,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: const RadialGradient(
                              center: Alignment(-0.3, -0.45),
                              radius: 0.95,
                              colors: AtgColors.sosGradient,
                              stops: [0, 0.55, 1],
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: AtgColors.red.withValues(alpha: 0.45),
                                blurRadius: 50,
                                offset: const Offset(0, 20),
                              ),
                            ],
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                'SOS',
                                style: TextStyle(
                                  fontFamily: atgFontFamily,
                                  fontSize: 44 * scale,
                                  height: 1,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -1.5,
                                  color: Colors.white,
                                ),
                              ),
                              SizedBox(height: 6 * scale),
                              Text(
                                'HOLD 1.5 SEC',
                                style: TextStyle(
                                  fontFamily: atgFontFamily,
                                  fontSize: 11.5 * scale,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 1.4,
                                  color: Colors.white.withValues(alpha: 0.95),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (pressed)
                      CustomPaint(
                        size: Size.square(core + 22 * scale),
                        painter: _ProgressRingPainter(_hold.value),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _Ring extends StatelessWidget {
  const _Ring({required this.inset, required this.color});

  final double inset;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: Padding(
        padding: EdgeInsets.all(inset),
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: color, width: 1.5),
            gradient: RadialGradient(
              colors: [
                AtgColors.azure.withValues(alpha: 0.06),
                AtgColors.azure.withValues(alpha: 0),
              ],
              stops: const [0, 0.7],
            ),
          ),
        ),
      ),
    );
  }
}

class _ProgressRingPainter extends CustomPainter {
  _ProgressRingPainter(this.progress);

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..color = Colors.white.withValues(alpha: 0.5);
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round
      ..color = AtgColors.redDark;
    final inner = rect.deflate(3);
    canvas.drawArc(inner, 0, math.pi * 2, false, track);
    canvas.drawArc(inner, -math.pi / 2, math.pi * 2 * progress, false, arc);
  }

  @override
  bool shouldRepaint(_ProgressRingPainter old) => old.progress != progress;
}
