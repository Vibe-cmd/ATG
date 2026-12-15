import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/mechanic.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/services/mechanic_providers.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/result.dart';
import '../../../core/widgets/glass/glass.dart';
import '../../../core/widgets/verification_widgets.dart';
import '../../auth/widgets/auth_scaffold.dart' show ErrorCard;
import '../../mechanic/widgets/application_summary.dart';
import '../widgets/reason_sheet.dart';

/// `/a/mechanic/:id`: one application. Review each document, then approve,
/// reject, suspend or reinstate the mechanic. Every decision is written to
/// `admin_actions` by the database.
class AdminMechanicScreen extends ConsumerStatefulWidget {
  const AdminMechanicScreen({super.key, required this.mechanicId});

  final String mechanicId;

  @override
  ConsumerState<AdminMechanicScreen> createState() =>
      _AdminMechanicScreenState();
}

class _AdminMechanicScreenState extends ConsumerState<AdminMechanicScreen> {
  bool _busy = false;
  String? _error;
  String? _message;

  AdminMechanicController get _controller =>
      ref.read(adminMechanicProvider(widget.mechanicId).notifier);

  Future<void> _run(Future<Result<void>> Function() action, String done) async {
    setState(() {
      _busy = true;
      _error = null;
      _message = null;
    });
    final result = await action();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = result.failureOrNull?.message;
      _message = result.failureOrNull == null ? done : null;
    });
  }

  Future<void> _rejectDocument(MechanicDocument doc) async {
    final reason = await showReasonSheet(
      context,
      title: 'Reject ${doc.docType.label.toLowerCase()}',
      hint: 'For example: the photo is blurry',
      confirmLabel: 'Reject document',
    );
    if (reason == null) return;
    await _run(
      () => _controller.reviewDocument(
        doc.id,
        ReviewStatus.rejected,
        note: reason,
      ),
      '${doc.docType.label} rejected.',
    );
  }

  Future<void> _decide(
    Verification verification, {
    required String title,
    required String hint,
    required String confirm,
    required String done,
  }) async {
    final reason = await showReasonSheet(
      context,
      title: title,
      hint: hint,
      confirmLabel: confirm,
    );
    if (reason == null) return;
    await _run(() => _controller.decide(verification, reason: reason), done);
  }

  @override
  Widget build(BuildContext context) {
    final view = ref.watch(adminMechanicProvider(widget.mechanicId));

    return Scaffold(
      body: OrbBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
            children: [
              Row(
                children: [
                  GlassPill(
                    label: 'Back',
                    icon: Icons.arrow_back_rounded,
                    onTap: () => context.canPop()
                        ? context.pop()
                        : context.go(AppRoutes.adminQueue),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              view.when(
                loading: () => const Padding(
                  padding: EdgeInsets.symmetric(vertical: 60),
                  child: Center(
                    child: CircularProgressIndicator(color: AtgColors.azure),
                  ),
                ),
                error: (_, _) => ErrorCard(
                  message: 'Could not load this mechanic.',
                  onRetry: () =>
                      ref.invalidate(adminMechanicProvider(widget.mechanicId)),
                ),
                data: _buildBody,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody(AdminMechanicView data) {
    final m = data.mechanic;
    final v = m.verification;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(m.workshopName, style: AtgText.headline(28))),
            VerificationChip(verification: v),
          ],
        ),
        const SizedBox(height: 14),
        GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('OWNER', style: AtgText.label()),
              const SizedBox(height: 4),
              Text(m.ownerName ?? 'Unknown', style: AtgText.title(size: 16)),
              if (m.ownerPhone != null)
                Text(m.ownerPhone!, style: AtgText.caption(size: 13)),
              if (m.ownerEmail != null)
                Text(m.ownerEmail!, style: AtgText.caption(size: 13)),
              const SizedBox(height: 14),
              ApplicationSummary(mechanic: m),
            ],
          ),
        ),
        if ((m.rejectReason ?? '').isNotEmpty &&
            v != Verification.approved) ...[
          const SizedBox(height: 12),
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  v == Verification.suspended
                      ? 'SUSPENDED BECAUSE'
                      : 'SENT BACK BECAUSE',
                  style: AtgText.label(),
                ),
                const SizedBox(height: 4),
                Text(m.rejectReason!, style: AtgText.body(size: 14)),
              ],
            ),
          ),
        ],
        const SizedBox(height: 18),
        Text('Documents', style: AtgText.title(size: 18)),
        const SizedBox(height: 10),
        if (data.documents.isEmpty)
          const GlassCard(child: Text('No documents have been sent yet.'))
        else
          for (final d in data.documents)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _DocumentCard(
                doc: d,
                canReview:
                    !_busy &&
                    (v == Verification.pending || v == Verification.rejected),
                onApprove: () => _run(
                  () => _controller.reviewDocument(d.id, ReviewStatus.approved),
                  '${d.docType.label} approved.',
                ),
                onReject: () => _rejectDocument(d),
                onOpen: () => _openPreview(d),
              ),
            ),
        const SizedBox(height: 8),
        if (_error != null) ...[
          ErrorCard(message: _error!),
          const SizedBox(height: 12),
        ],
        if (_message != null) ...[
          Semantics(
            liveRegion: true,
            child: Text(_message!, style: AtgText.body(color: AtgColors.ok)),
          ),
          const SizedBox(height: 12),
        ],
        Text('Decision', style: AtgText.title(size: 18)),
        const SizedBox(height: 10),
        _DecisionPanel(
          verification: v,
          requiredDocsApproved: data.requiredDocsApproved,
          busy: _busy,
          onApprove: () => _run(
            () => _controller.decide(Verification.approved),
            'Approved. The mechanic can go online.',
          ),
          onReject: () => _decide(
            Verification.rejected,
            title: 'Send back to the mechanic',
            hint: 'What should they fix?',
            confirm: 'Reject application',
            done: 'Application rejected.',
          ),
          onSuspend: () => _decide(
            Verification.suspended,
            title: 'Suspend this mechanic',
            hint: 'Why is the account being suspended?',
            confirm: 'Suspend',
            done: 'Mechanic suspended and taken offline.',
          ),
        ),
      ],
    );
  }

  void _openPreview(MechanicDocument doc) {
    showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            InteractiveViewer(
              child: DocumentPreview(url: doc.signedUrl, height: 420),
            ),
            const SizedBox(height: 10),
            GlassPill(
              label: 'Close',
              icon: Icons.close_rounded,
              onTap: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }
}

class _DocumentCard extends StatelessWidget {
  const _DocumentCard({
    required this.doc,
    required this.canReview,
    required this.onApprove,
    required this.onReject,
    required this.onOpen,
  });

  final MechanicDocument doc;
  final bool canReview;
  final VoidCallback onApprove;
  final VoidCallback onReject;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(doc.docType.label, style: AtgText.title(size: 16)),
              ),
              StatusChip(
                label: doc.reviewStatus.label,
                color: reviewColor(doc.reviewStatus),
              ),
            ],
          ),
          const SizedBox(height: 10),
          GestureDetector(
            onTap: onOpen,
            child: Semantics(
              button: true,
              label: 'Open ${doc.docType.label} full size',
              child: DocumentPreview(url: doc.signedUrl, height: 150),
            ),
          ),
          if ((doc.note ?? '').isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              doc.note!,
              style: AtgText.caption(size: 12.5, color: AtgColors.red),
            ),
          ],
          if (canReview) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                if (doc.reviewStatus != ReviewStatus.approved)
                  GlassPill(
                    label: 'Approve',
                    icon: Icons.check_rounded,
                    color: AtgColors.ok,
                    iconColor: AtgColors.ok,
                    onTap: onApprove,
                  ),
                if (doc.reviewStatus == ReviewStatus.pending)
                  const SizedBox(width: 8),
                if (doc.reviewStatus != ReviewStatus.rejected)
                  GlassPill(
                    label: 'Reject',
                    icon: Icons.close_rounded,
                    color: AtgColors.red,
                    iconColor: AtgColors.red,
                    onTap: onReject,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _DecisionPanel extends StatelessWidget {
  const _DecisionPanel({
    required this.verification,
    required this.requiredDocsApproved,
    required this.busy,
    required this.onApprove,
    required this.onReject,
    required this.onSuspend,
  });

  final Verification verification;
  final bool requiredDocsApproved;
  final bool busy;
  final VoidCallback onApprove;
  final VoidCallback onReject;
  final VoidCallback onSuspend;

  @override
  Widget build(BuildContext context) {
    final canApprove =
        requiredDocsApproved && verification != Verification.approved && !busy;
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (verification != Verification.approved) ...[
            PrimaryCta(
              label: verification == Verification.suspended
                  ? 'Reinstate mechanic'
                  : 'Approve mechanic',
              icon: Icons.verified_rounded,
              loading: busy,
              onPressed: canApprove ? onApprove : null,
            ),
            if (!requiredDocsApproved)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Approve the government ID, trade certificate and selfie '
                  'first.',
                  style: AtgText.caption(size: 12.5),
                ),
              ),
          ],
          if (verification == Verification.pending) ...[
            const SizedBox(height: 14),
            GlassPill(
              label: 'Reject application',
              icon: Icons.undo_rounded,
              color: AtgColors.red,
              iconColor: AtgColors.red,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
              onTap: busy ? null : onReject,
            ),
          ],
          if (verification == Verification.approved)
            GlassPill(
              label: 'Suspend mechanic',
              icon: Icons.block_rounded,
              color: AtgColors.red,
              iconColor: AtgColors.red,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
              onTap: busy ? null : onSuspend,
            ),
          if (verification == Verification.rejected)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                'Sent back to the mechanic. It returns to this queue when '
                'they resubmit.',
                style: AtgText.caption(size: 12.5),
              ),
            ),
        ],
      ),
    );
  }
}
