import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../services/request_providers.dart';
import '../theme/atg_theme.dart';
import '../theme/tokens.dart';
import '../utils/result.dart';
import 'glass/glass.dart';
import 'voice_note_button.dart';

/// The photo and voice note a client added to a request. Show it only to the
/// client and, after accept, the assigned mechanic: the storage policy refuses
/// anyone else, and this widget shows a calm message if it is refused.
class RequestMediaView extends ConsumerWidget {
  const RequestMediaView({super.key, this.photoPath, this.voicePath});

  final String? photoPath;
  final String? voicePath;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final photo = photoPath;
    final voice = voicePath;
    if (photo == null && voice == null) return const SizedBox.shrink();
    return GlassCard(
      key: const ValueKey('request-media'),
      radius: AtgRadii.cardLg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('FROM THE CLIENT', style: AtgText.label()),
          if (photo != null) ...[
            const SizedBox(height: 10),
            _Photo(path: photo),
          ],
          if (voice != null) ...[
            const SizedBox(height: 10),
            _Voice(path: voice),
          ],
        ],
      ),
    );
  }
}

class _Photo extends ConsumerWidget {
  const _Photo({required this.path});

  final String path;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final file = ref.watch(requestMediaProvider(path));
    return file.when(
      loading: () => const SizedBox(
        height: 160,
        child: Center(child: CircularProgressIndicator(color: AtgColors.azure)),
      ),
      error: (_, _) => const _Unavailable('photo'),
      data: (r) => switch (r) {
        Ok(:final value) => Semantics(
          label: 'Photo from the client',
          image: true,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AtgRadii.tile),
            child: Image.memory(
              value,
              key: const ValueKey('request-photo'),
              height: 200,
              width: double.infinity,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const _Unavailable('photo'),
            ),
          ),
        ),
        Err() => const _Unavailable('photo'),
      },
    );
  }
}

class _Voice extends ConsumerWidget {
  const _Voice({required this.path});

  final String path;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final file = ref.watch(requestMediaProvider(path));
    return file.when(
      loading: () => const LinearProgressIndicator(color: AtgColors.azure),
      error: (_, _) => const _Unavailable('voice note'),
      data: (r) => switch (r) {
        Ok(:final value) => Align(
          alignment: Alignment.centerLeft,
          child: VoiceNoteButton(
            key: const ValueKey('request-voice'),
            bytes: value,
            extension: path.split('.').last,
          ),
        ),
        Err() => const _Unavailable('voice note'),
      },
    );
  }
}

class _Unavailable extends StatelessWidget {
  const _Unavailable(this.what);

  final String what;

  @override
  Widget build(BuildContext context) => Text(
    'The $what could not be loaded.',
    style: AtgText.caption(size: 12.5),
  );
}
