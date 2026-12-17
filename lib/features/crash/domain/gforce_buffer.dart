/// One accelerometer reading for the live graph.
class GSample {
  const GSample(this.at, this.g);

  final DateTime at;
  final double g;
}

/// The last few seconds of readings, for the live graph on the settings
/// screen. Old readings fall off the back; a cap keeps memory flat when the
/// sensor runs fast.
class GForceBuffer {
  GForceBuffer({
    this.window = const Duration(seconds: 12),
    this.maxSamples = 400,
  });

  final Duration window;
  final int maxSamples;
  final List<GSample> _samples = [];

  List<GSample> get samples => List.unmodifiable(_samples);

  /// The largest reading held, or 0 when empty.
  double get peak {
    var p = 0.0;
    for (final s in _samples) {
      if (s.g > p) p = s.g;
    }
    return p;
  }

  void add(DateTime at, double g) {
    _samples.add(GSample(at, g));
    final cutoff = at.subtract(window);
    while (_samples.isNotEmpty && _samples.first.at.isBefore(cutoff)) {
      _samples.removeAt(0);
    }
    // Thin out by dropping every second reading when over the cap, keeping
    // the shape of the trace.
    if (_samples.length > maxSamples) {
      final kept = <GSample>[];
      for (var i = 0; i < _samples.length; i++) {
        if (i.isEven || i == _samples.length - 1) kept.add(_samples[i]);
      }
      _samples
        ..clear()
        ..addAll(kept);
    }
  }

  /// (seconds before the newest reading, g): the newest is at 0, older ones
  /// are negative.
  List<(double, double)> get points {
    if (_samples.isEmpty) return const [];
    final newest = _samples.last.at;
    return [
      for (final s in _samples)
        (-newest.difference(s.at).inMilliseconds / 1000, s.g),
    ];
  }

  void clear() => _samples.clear();
}
