import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../services/job_providers.dart';
import '../theme/atg_theme.dart';
import '../theme/tokens.dart';
import 'glass/glass.dart';

/// Asks the client to rate a finished job. Returns true once the review is
/// saved, null if the sheet was dismissed.
Future<bool?> showReviewSheet(
  BuildContext context, {
  required String requestId,
  required String mechanicName,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (context) =>
        _ReviewSheet(requestId: requestId, mechanicName: mechanicName),
  );
}

class _ReviewSheet extends ConsumerStatefulWidget {
  const _ReviewSheet({required this.requestId, required this.mechanicName});

  final String requestId;
  final String mechanicName;

  @override
  ConsumerState<_ReviewSheet> createState() => _ReviewSheetState();
}

class _ReviewSheetState extends ConsumerState<_ReviewSheet> {
  final _comment = TextEditingController();
  int _rating = 0;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_rating == 0) {
      setState(() => _error = 'Tap a star to rate.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await ref
        .read(jobRepositoryProvider)
        .submitReview(widget.requestId, _rating, _comment.text);
    if (!mounted) return;
    final failure = result.failureOrNull;
    if (failure == null) {
      ref.invalidate(reviewRatingProvider(widget.requestId));
      ref.invalidate(historyProvider);
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _busy = false;
        _error = failure.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedPadding(
      duration: AtgDurations.quick,
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          child: GlassCard(
            radius: AtgRadii.cardLg,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'How was ${widget.mechanicName}?',
                  style: AtgText.title(size: 20),
                ),
                const SizedBox(height: 4),
                Text(
                  'Your rating helps other drivers choose.',
                  style: AtgText.caption(size: 13),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 1; i <= 5; i++)
                      Semantics(
                        button: true,
                        selected: _rating >= i,
                        label: '$i ${i == 1 ? 'star' : 'stars'}',
                        child: InkResponse(
                          onTap: _busy
                              ? null
                              : () => setState(() => _rating = i),
                          radius: 26,
                          child: Padding(
                            padding: const EdgeInsets.all(5),
                            child: Icon(
                              _rating >= i
                                  ? Icons.star_rounded
                                  : Icons.star_outline_rounded,
                              key: ValueKey('star-$i'),
                              size: 40,
                              color: _rating >= i
                                  ? AtgColors.warn
                                  : AtgColors.mute,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _comment,
                  maxLines: 3,
                  maxLength: 500,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    hintText: 'Add a comment (optional)',
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    _error!,
                    style: AtgText.body(size: 13, color: AtgColors.red),
                  ),
                ],
                const SizedBox(height: 10),
                PrimaryCta(
                  label: _busy ? 'Sending…' : 'Send review',
                  loading: _busy,
                  onPressed: _busy ? null : _submit,
                ),
                const SizedBox(height: 6),
                Center(
                  child: TextButton(
                    onPressed: _busy ? null : () => Navigator.of(context).pop(),
                    child: const Text('Not now'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
