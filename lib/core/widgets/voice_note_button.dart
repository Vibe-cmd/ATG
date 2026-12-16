import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../services/media_service.dart';
import '../services/providers.dart';
import 'glass/glass.dart';

/// Play and stop for one voice note held in memory.
class VoiceNoteButton extends ConsumerStatefulWidget {
  const VoiceNoteButton({
    super.key,
    required this.bytes,
    required this.extension,
    this.label = 'Play voice note',
  });

  final Uint8List bytes;
  final String extension;
  final String label;

  @override
  ConsumerState<VoiceNoteButton> createState() => _VoiceNoteButtonState();
}

class _VoiceNoteButtonState extends ConsumerState<VoiceNoteButton> {
  VoicePlayer? _player;
  StreamSubscription<bool>? _sub;
  bool _playing = false;

  VoicePlayer _ensure() {
    final existing = _player;
    if (existing != null) return existing;
    final player = ref.read(voicePlayerFactoryProvider)();
    _player = player;
    _sub = player.playing.listen((p) {
      if (mounted) setState(() => _playing = p);
    });
    return player;
  }

  Future<void> _toggle() async {
    final player = _ensure();
    if (_playing) {
      await player.stop();
    } else {
      await player.play(widget.bytes, extension: widget.extension);
    }
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    unawaited(_player?.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GlassPill(
    label: _playing ? 'Stop' : widget.label,
    icon: _playing ? Icons.stop_rounded : Icons.play_arrow_rounded,
    onTap: _toggle,
  );
}
