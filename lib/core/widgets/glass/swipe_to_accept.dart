import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/tokens.dart';

/// Swipe-to-accept pill (replaces tiny buttons, DESIGN.md 4). The knob must be
/// dragged past [threshold] of the track; otherwise it springs back.
class SwipeToAccept extends StatefulWidget {
  const SwipeToAccept({
    super.key,
    required this.onAccepted,
    this.label = 'Swipe to accept',
    this.enabled = true,
    this.threshold = 0.85,
  });

  final VoidCallback onAccepted;
  final String label;
  final bool enabled;
  final double threshold;

  @override
  State<SwipeToAccept> createState() => _SwipeToAcceptState();
}

class _SwipeToAcceptState extends State<SwipeToAccept>
    with SingleTickerProviderStateMixin {
  static const double _height = 60;
  static const double _knob = 50;
  static const double _pad = 5;

  late final AnimationController _settle = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );
  double _progress = 0; // 0 to 1
  bool _done = false;
  Animation<double>? _anim;

  @override
  void initState() {
    super.initState();
    _settle.addListener(() {
      if (_anim != null) setState(() => _progress = _anim!.value);
    });
  }

  @override
  void dispose() {
    _settle.dispose();
    super.dispose();
  }

  void _animateTo(double target) {
    _anim = Tween<double>(
      begin: _progress,
      end: target,
    ).animate(CurvedAnimation(parent: _settle, curve: Curves.easeOut));
    _settle
      ..reset()
      ..forward();
  }

  void _accept() {
    if (_done) return;
    _done = true;
    HapticFeedback.mediumImpact();
    _animateTo(1);
    widget.onAccepted();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: widget.enabled && !_done,
      label: widget.label,
      onTap: widget.enabled ? _accept : null,
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final travel = constraints.maxWidth - _knob - _pad * 2;
            return Opacity(
              opacity: widget.enabled ? 1 : 0.5,
              child: GestureDetector(
                onHorizontalDragUpdate: widget.enabled && !_done
                    ? (d) => setState(() {
                        _settle.stop();
                        _progress = (_progress + d.delta.dx / travel).clamp(
                          0.0,
                          1.0,
                        );
                      })
                    : null,
                onHorizontalDragEnd: widget.enabled && !_done
                    ? (_) {
                        if (_progress >= widget.threshold) {
                          _accept();
                        } else {
                          _animateTo(0);
                        }
                      }
                    : null,
                child: Container(
                  // Fill the row even in a loose column; the drag distance is
                  // worked out from the full width, so the pill must be that wide.
                  width: double.infinity,
                  height: _height,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AtgRadii.pill),
                    color: AtgColors.azure.withValues(alpha: 0.12),
                    border: Border.all(
                      color: AtgColors.azure.withValues(alpha: 0.25),
                      width: 1.5,
                    ),
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Positioned.fill(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: FractionallySizedBox(
                            widthFactor:
                                (_pad + _knob + travel * _progress) /
                                constraints.maxWidth,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(
                                  AtgRadii.pill,
                                ),
                                gradient: LinearGradient(
                                  colors: [
                                    AtgColors.azure.withValues(alpha: 0.28),
                                    AtgColors.azure.withValues(alpha: 0.04),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Opacity(
                        opacity: (1 - _progress * 1.4).clamp(0.0, 1.0),
                        child: Text(
                          widget.label,
                          style: const TextStyle(
                            fontFamily: atgFontFamily,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: AtgColors.azure,
                          ),
                        ),
                      ),
                      Positioned(
                        left: _pad + travel * _progress,
                        top: _pad,
                        child: Container(
                          width: _knob,
                          height: _knob,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: const LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: AtgColors.ctaGradient,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: AtgColors.azure.withValues(alpha: 0.4),
                                blurRadius: 18,
                                offset: const Offset(0, 8),
                              ),
                            ],
                          ),
                          child: Icon(
                            _done
                                ? Icons.check_rounded
                                : Icons.arrow_forward_rounded,
                            color: Colors.white,
                            size: 22,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
