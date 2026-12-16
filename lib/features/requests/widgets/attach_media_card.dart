import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/services/document_image_source.dart';
import '../../../core/services/media_service.dart';
import '../../../core/services/providers.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/glass/glass.dart';
import '../../../core/widgets/voice_note_button.dart';

String _clock(Duration d) {
  final s = d.inSeconds;
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

/// Optional photo and voice note for a request. The mechanic sees them only
/// after accepting, which the card says plainly.
class AttachMediaCard extends ConsumerStatefulWidget {
  const AttachMediaCard({
    super.key,
    required this.photo,
    required this.voice,
    required this.onPhoto,
    required this.onVoice,
    this.enabled = true,
  });

  final PickedImage? photo;
  final RecordedAudio? voice;
  final ValueChanged<PickedImage?> onPhoto;
  final ValueChanged<RecordedAudio?> onVoice;
  final bool enabled;

  @override
  ConsumerState<AttachMediaCard> createState() => _AttachMediaCardState();
}

class _AttachMediaCardState extends ConsumerState<AttachMediaCard> {
  VoiceRecorder? _recorder;
  Timer? _tick;
  Duration _elapsed = Duration.zero;
  bool _recording = false;
  String? _message;

  VoiceRecorder get _rec =>
      _recorder ??= ref.read(voiceRecorderFactoryProvider)();

  Future<void> _pickPhoto(ImageOrigin origin) async {
    try {
      final picked = await ref.read(photoPickerProvider).pick(origin);
      if (picked != null) widget.onPhoto(picked);
      if (mounted) setState(() => _message = null);
    } on Object {
      // The picker throws when the camera or gallery is refused.
      if (mounted) {
        setState(
          () => _message =
              'We could not open the photo. Check the app’s '
              'camera and photo permissions.',
        );
      }
    }
  }

  Future<void> _startRecording() async {
    final ok = await _rec.start();
    if (!mounted) return;
    if (!ok) {
      setState(
        () => _message =
            'The microphone is off for this app. You can still '
            'send a photo or write a note.',
      );
      return;
    }
    setState(() {
      _recording = true;
      _elapsed = Duration.zero;
      _message = null;
    });
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _elapsed += const Duration(seconds: 1));
      if (_elapsed >= maxVoiceNote) unawaited(_stopRecording());
    });
  }

  Future<void> _stopRecording() async {
    _tick?.cancel();
    final note = await _rec.stop();
    if (!mounted) return;
    setState(() => _recording = false);
    if (note != null) widget.onVoice(note);
  }

  @override
  void dispose() {
    _tick?.cancel();
    final r = _recorder;
    if (r != null) {
      unawaited(r.cancel().then((_) => r.dispose()));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final origins = ref.watch(photoPickerProvider).origins;
    final photo = widget.photo;
    final voice = widget.voice;
    return GlassCard(
      key: const ValueKey('attach-media'),
      radius: AtgRadii.cardLg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('ADD A PHOTO OR VOICE NOTE (OPTIONAL)', style: AtgText.label()),
          const SizedBox(height: 4),
          Text(
            'Only the mechanic who accepts your request can see or hear these.',
            style: AtgText.caption(size: 12.5),
          ),
          const SizedBox(height: 12),
          if (photo != null)
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(AtgRadii.tile),
                  child: Image.memory(
                    photo.bytes,
                    key: const ValueKey('attached-photo'),
                    width: 72,
                    height: 54,
                    fit: BoxFit.cover,
                    semanticLabel: 'The photo you added',
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(child: Text('Photo added')),
                GlassPill(
                  label: 'Remove',
                  onTap: widget.enabled ? () => widget.onPhoto(null) : null,
                ),
              ],
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final o in origins)
                  GlassPill(
                    label: switch (o) {
                      ImageOrigin.camera => 'Take a photo',
                      ImageOrigin.gallery => 'Choose a photo',
                      ImageOrigin.sample => 'Add a photo',
                    },
                    icon: o == ImageOrigin.gallery
                        ? Icons.photo_library_rounded
                        : Icons.photo_camera_rounded,
                    onTap: widget.enabled ? () => _pickPhoto(o) : null,
                  ),
              ],
            ),
          const SizedBox(height: 12),
          if (_recording)
            Row(
              children: [
                const Icon(Icons.fiber_manual_record, color: AtgColors.red),
                const SizedBox(width: 8),
                Expanded(
                  child: Semantics(
                    liveRegion: true,
                    child: Text('Recording ${_clock(_elapsed)}'),
                  ),
                ),
                GlassPill(
                  label: 'Stop',
                  icon: Icons.stop_rounded,
                  onTap: _stopRecording,
                ),
              ],
            )
          else if (voice != null)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                VoiceNoteButton(
                  bytes: voice.bytes,
                  extension: voice.extension,
                  label: 'Voice note ${_clock(voice.duration)}',
                ),
                GlassPill(
                  label: 'Remove',
                  onTap: widget.enabled ? () => widget.onVoice(null) : null,
                ),
              ],
            )
          else
            Align(
              alignment: Alignment.centerLeft,
              child: GlassPill(
                label: 'Record a voice note',
                icon: Icons.mic_rounded,
                onTap: widget.enabled ? _startRecording : null,
              ),
            ),
          if (_message != null) ...[
            const SizedBox(height: 10),
            Text(
              _message!,
              style: AtgText.body(size: 12.5, color: AtgColors.red),
            ),
          ],
        ],
      ),
    );
  }
}
