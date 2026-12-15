import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Tells glass widgets whether to skip the expensive backdrop blur and use an
/// opaque translucent fill instead (the `reduceEffects` flag, DESIGN.md 4).
class GlassScope extends InheritedWidget {
  const GlassScope({
    super.key,
    required this.reduceEffects,
    required super.child,
  });

  final bool reduceEffects;

  /// False when no [GlassScope] is above (for example in a bare widget test).
  static bool reduceEffectsOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<GlassScope>()?.reduceEffects ??
      false;

  @override
  bool updateShouldNotify(GlassScope oldWidget) =>
      reduceEffects != oldWidget.reduceEffects;
}

class ReduceEffectsController extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool value) => state = value;
}

/// App-wide `reduceEffects` flag. Toggled from the gallery, the map spike and
/// the demo menu. Defaults to off; the Phase 1 phone test decides if it should
/// default to on.
final reduceEffectsProvider = NotifierProvider<ReduceEffectsController, bool>(
  ReduceEffectsController.new,
);
