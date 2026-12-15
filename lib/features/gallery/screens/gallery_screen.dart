import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/glass_scope.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/atg_logo.dart';
import '../../../core/widgets/glass/glass.dart';

/// Development screen: every Glass Haven widget in one place (`/gallery`).
class GalleryScreen extends ConsumerStatefulWidget {
  const GalleryScreen({super.key});

  @override
  ConsumerState<GalleryScreen> createState() => _GalleryScreenState();
}

class _GalleryScreenState extends ConsumerState<GalleryScreen> {
  String _chip = 'Won’t start';
  int _step = 2;
  int _acceptKey = 0;
  String _log = 'Nothing triggered yet';

  void _note(String text) => setState(() => _log = text);

  @override
  Widget build(BuildContext context) {
    final reduce = ref.watch(reduceEffectsProvider);
    return Scaffold(
      body: OrbBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            children: [
              Row(
                children: [
                  GlassPill(
                    label: 'Back',
                    icon: Icons.arrow_back_rounded,
                    onTap: () =>
                        context.canPop() ? context.pop() : context.go('/'),
                  ),
                  const Spacer(),
                  const AtgLogo(size: 32),
                ],
              ),
              const SizedBox(height: 18),
              Text('Component gallery', style: AtgText.headline(32)),
              const SizedBox(height: 6),
              Text(
                'Glass Haven widgets, as used across the app.',
                style: AtgText.caption(size: 14),
              ),
              const SizedBox(height: 16),
              GlassCard(
                radius: AtgRadii.cardSm,
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Reduce effects',
                            style: AtgText.title(size: 16),
                          ),
                          Text(
                            'Swaps the backdrop blur for an opaque fill. '
                            'Use it if the map or scrolling stutters.',
                            style: AtgText.caption(size: 12),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: reduce,
                      onChanged: ref.read(reduceEffectsProvider.notifier).set,
                    ),
                  ],
                ),
              ),
              const _Section('GlassCard and GlassPill'),
              const GlassCard(
                child: Text(
                  'A frosted card: 62% white, 22 px blur, hairline border, '
                  'soft shadow and an inner highlight.',
                  style: TextStyle(
                    fontFamily: atgFontFamily,
                    fontWeight: FontWeight.w600,
                    color: AtgColors.ink,
                    height: 1.4,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              const Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  GlassPill(
                    label: 'Baner Road · live',
                    icon: Icons.place_rounded,
                  ),
                  GlassPill(label: '3 verified nearby', color: AtgColors.ok),
                  GlassPill(label: '6 min'),
                  StatusChip(label: 'Live', dot: true),
                  StatusChip(
                    label: 'Likely dead battery',
                    color: AtgColors.red,
                  ),
                ],
              ),
              const _Section('PrimaryCta'),
              PrimaryCta(
                label: 'Send request to Rahul',
                icon: Icons.send_rounded,
                onPressed: () => _note('Primary CTA tapped'),
              ),
              const SizedBox(height: 10),
              const PrimaryCta(label: 'Disabled', onPressed: null),
              const _Section('SosButton (hold 1.5 s)'),
              Center(
                child: SosButton(
                  onTriggered: () => _note('SOS triggered after a 1.5 s hold'),
                ),
              ),
              const _Section('SwipeToAccept'),
              SwipeToAccept(
                key: ValueKey(_acceptKey),
                onAccepted: () {
                  _note('Swipe accepted');
                  Future<void>.delayed(const Duration(seconds: 2), () {
                    if (mounted) setState(() => _acceptKey++);
                  });
                },
              ),
              const _Section('QuickReplyChip'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final label in const [
                    'Won’t start',
                    'Flat tyre',
                    'Out of fuel',
                    'Accident',
                    'Warning light',
                  ])
                    QuickReplyChip(
                      label: label,
                      selected: _chip == label,
                      onTap: () => setState(() => _chip = label),
                    ),
                ],
              ),
              const _Section('KvTile'),
              const Row(
                children: [
                  Expanded(
                    child: KvTile(label: 'Arrives', value: '6 min'),
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: KvTile(label: 'Rating', value: '★ 4.9'),
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: KvTile(label: 'Experience', value: '9 yrs'),
                  ),
                ],
              ),
              const _Section('AvatarBadge'),
              const Row(
                children: [
                  AvatarBadge(name: 'Aarav', size: 60),
                  SizedBox(width: 12),
                  AvatarBadge(name: 'Imran S.', size: 40, online: true),
                  SizedBox(width: 12),
                  AvatarBadge(name: 'Suresh K.', size: 40),
                ],
              ),
              const _Section('StatusTimeline'),
              GlassCard(
                child: StatusTimeline(
                  currentIndex: _step,
                  steps: const [
                    TimelineStep(
                      'Searching',
                      subtitle: 'Finding mechanics near you',
                    ),
                    TimelineStep('Accepted', subtitle: 'Rahul is on the way'),
                    TimelineStep('En route', subtitle: '6 min away'),
                    TimelineStep('Arrived'),
                    TimelineStep('In service'),
                    TimelineStep('Completed'),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                children: [
                  GlassPill(
                    label: 'Previous step',
                    onTap: () =>
                        setState(() => _step = (_step - 1).clamp(0, 6)),
                  ),
                  GlassPill(
                    label: 'Next step',
                    onTap: () =>
                        setState(() => _step = (_step + 1).clamp(0, 6)),
                  ),
                ],
              ),
              const _Section('Last action'),
              Semantics(
                liveRegion: true,
                child: Text(_log, style: AtgText.body()),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 26, bottom: 10),
    child: Text(title.toUpperCase(), style: AtgText.label()),
  );
}
