import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../models/mechanic.dart';
import '../theme/atg_theme.dart';
import '../theme/tokens.dart';
import 'glass/glass.dart';

Color verificationColor(Verification v) => switch (v) {
  Verification.approved => AtgColors.ok,
  Verification.pending => AtgColors.azure,
  Verification.rejected => AtgColors.warn,
  Verification.suspended => AtgColors.red,
};

IconData verificationIcon(Verification v) => switch (v) {
  Verification.approved => Icons.verified_rounded,
  Verification.pending => Icons.hourglass_top_rounded,
  Verification.rejected => Icons.edit_note_rounded,
  Verification.suspended => Icons.block_rounded,
};

Color reviewColor(ReviewStatus s) => switch (s) {
  ReviewStatus.approved => AtgColors.ok,
  ReviewStatus.pending => AtgColors.azure,
  ReviewStatus.rejected => AtgColors.red,
};

class VerificationChip extends StatelessWidget {
  const VerificationChip({super.key, required this.verification});

  final Verification verification;

  @override
  Widget build(BuildContext context) => StatusChip(
    label: verification.label,
    color: verificationColor(verification),
    dot: verification == Verification.approved,
  );
}

/// Shows a document image: a signed link, or an icon when there is none (for
/// example the file could not be loaded).
class DocumentPreview extends StatelessWidget {
  const DocumentPreview({
    super.key,
    required this.url,
    this.bytes,
    this.height = 150,
  });

  final String? url;

  /// A just-picked image that is not uploaded yet.
  final List<int>? bytes;
  final double height;

  @override
  Widget build(BuildContext context) {
    Widget placeholder() => Center(
      child: Icon(
        Icons.image_not_supported_outlined,
        color: AtgColors.mute.withValues(alpha: 0.7),
        size: 32,
      ),
    );

    Widget child;
    if (bytes != null) {
      child = Image.memory(
        bytes! is Uint8List ? bytes! as Uint8List : Uint8List.fromList(bytes!),
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => placeholder(),
      );
    } else if (url != null && url!.isNotEmpty) {
      child = Image.network(
        url!,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => placeholder(),
        loadingBuilder: (context, img, progress) => progress == null
            ? img
            : const Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: AtgColors.azure,
                  ),
                ),
              ),
      );
    } else {
      child = placeholder();
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(AtgRadii.tile),
      child: Container(
        height: height,
        width: double.infinity,
        color: Colors.white.withValues(alpha: 0.7),
        child: child,
      ),
    );
  }
}

/// A line of text with an icon, used in status cards.
class InfoLine extends StatelessWidget {
  const InfoLine({super.key, required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(icon, size: 16, color: AtgColors.azure),
      const SizedBox(width: 8),
      Expanded(child: Text(text, style: AtgText.body(size: 13))),
    ],
  );
}
