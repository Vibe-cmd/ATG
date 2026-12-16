import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/job_models.dart';
import '../../../core/models/request_models.dart';
import '../../../core/services/job_providers.dart';
import '../../../core/services/request_providers.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/invoice.dart';
import '../../../core/widgets/glass/glass.dart';
import '../../auth/widgets/auth_scaffold.dart' show ErrorCard;
import '../domain/quote_draft.dart';

class _Line {
  _Line(String label, this.qty, String price)
    : label = TextEditingController(text: label),
      price = TextEditingController(text: price);

  final TextEditingController label;
  final TextEditingController price;
  int qty;

  void dispose() {
    label.dispose();
    price.dispose();
  }

  QuoteItem get item => QuoteItem(
    label: label.text.trim(),
    qty: qty,
    price: parseQuotePrice(price.text) ?? 0,
  );
}

String _plain(double v) =>
    v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(2);

/// `/m/job/:id/quote`: the mechanic builds the price: lines with a quantity
/// and a price, a running total, then sends it. The client accepts or
/// declines. An unanswered quote can be edited and sent again.
class QuoteBuilderScreen extends ConsumerStatefulWidget {
  const QuoteBuilderScreen({super.key, required this.requestId});

  final String requestId;

  @override
  ConsumerState<QuoteBuilderScreen> createState() => _QuoteBuilderScreenState();
}

class _QuoteBuilderScreenState extends ConsumerState<QuoteBuilderScreen> {
  final _lines = <_Line>[];
  bool _seeded = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final l in _lines) {
      l.dispose();
    }
    super.dispose();
  }

  /// Starts from the quote already sent (to edit it), else from the problem's
  /// first preset line.
  void _seed(Quote? existing) {
    if (_seeded) return;
    _seeded = true;
    final problem = ref
        .read(requestByIdProvider(widget.requestId))
        .value
        ?.problem;
    final start = existing != null && existing.isProposed
        ? existing.items
        : [presetsFor(problem ?? _fallbackProblem).first];
    for (final i in start) {
      _lines.add(_Line(i.label, i.qty, _plain(i.price)));
    }
  }

  List<QuoteItem> get _items => [for (final l in _lines) l.item];

  void _add(QuoteItem preset) {
    if (_lines.length >= maxQuoteLines) return;
    setState(
      () => _lines.add(_Line(preset.label, preset.qty, _plain(preset.price))),
    );
  }

  void _remove(int i) => setState(() => _lines.removeAt(i).dispose());

  Future<void> _send() async {
    final problem = validateQuoteItems(_items);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await ref
        .read(jobRepositoryProvider)
        .proposeQuote(widget.requestId, _items);
    if (!mounted) return;
    final failure = result.failureOrNull;
    if (failure == null) {
      context.canPop()
          ? context.pop()
          : context.go('/m/job/${widget.requestId}');
    } else {
      setState(() {
        _busy = false;
        _error = failure.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final quoteAsync = ref.watch(quoteProvider(widget.requestId));
    final request = ref.watch(requestByIdProvider(widget.requestId)).value;
    if (quoteAsync.isLoading) {
      return const Scaffold(
        body: OrbBackground(
          child: Center(
            child: CircularProgressIndicator(color: AtgColors.azure),
          ),
        ),
      );
    }
    _seed(quoteAsync.value);
    final total = quoteTotal(_items);
    final presets = presetsFor(request?.problem ?? _fallbackProblem);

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
                    onTap: _busy
                        ? null
                        : () => context.canPop()
                              ? context.pop()
                              : context.go('/m/job/${widget.requestId}'),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text('Send a quote', style: AtgText.headline(30)),
              const SizedBox(height: 6),
              Text(
                'List what you will charge. The client sees this and accepts '
                'or declines before you finish.',
                style: AtgText.caption(size: 13.5),
              ),
              const SizedBox(height: 16),
              for (final (i, l) in _lines.indexed) ...[
                _LineEditor(
                  key: ObjectKey(l),
                  index: i,
                  line: l,
                  canRemove: _lines.length > 1,
                  onChanged: () => setState(() => _error = null),
                  onRemove: () => _remove(i),
                ),
                const SizedBox(height: 10),
              ],
              if (_lines.length < maxQuoteLines) ...[
                Text('ADD A LINE', style: AtgText.label()),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final p in presets)
                      QuickReplyChip(
                        label: '${p.label} · ${rupeeText(p.price)}',
                        onTap: () => _add(p),
                      ),
                    QuickReplyChip(
                      label: '+ Other',
                      onTap: () =>
                          _add(const QuoteItem(label: '', qty: 1, price: 0)),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 18),
              GlassCard(
                radius: AtgRadii.cardLg,
                child: Row(
                  children: [
                    Expanded(
                      child: Text('Total', style: AtgText.title(size: 18)),
                    ),
                    Text(
                      rupeeText(total),
                      key: const ValueKey('quote-builder-total'),
                      style: AtgText.headline(26, color: AtgColors.azure),
                    ),
                  ],
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                ErrorCard(message: _error!),
              ],
              const SizedBox(height: 14),
              PrimaryCta(
                label: _busy ? 'Sending…' : 'Send quote',
                icon: Icons.send_rounded,
                loading: _busy,
                onPressed: _busy ? null : _send,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

const _fallbackProblem = Problem.other;

class _LineEditor extends StatelessWidget {
  const _LineEditor({
    super.key,
    required this.index,
    required this.line,
    required this.canRemove,
    required this.onChanged,
    required this.onRemove,
  });

  final int index;
  final _Line line;
  final bool canRemove;
  final VoidCallback onChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final n = index + 1;
    return GlassCard(
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 12),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: line.label,
                  maxLength: maxLabelLength,
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: (_) => onChanged(),
                  decoration: InputDecoration(
                    labelText: 'Line $n',
                    counterText: '',
                  ),
                ),
              ),
              if (canRemove)
                IconButton(
                  tooltip: 'Remove line $n',
                  onPressed: onRemove,
                  icon: const Icon(Icons.delete_outline_rounded),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _Stepper(
                value: line.qty,
                label: 'Quantity, line $n',
                onChanged: (v) {
                  line.qty = v;
                  onChanged();
                },
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: line.price,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                  ],
                  onChanged: (_) => onChanged(),
                  decoration: InputDecoration(
                    labelText: 'Price each (₹)',
                    prefixText: '₹ ',
                    counterText: '',
                    semanticCounterText: 'Price for line $n',
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Stepper extends StatefulWidget {
  const _Stepper({
    required this.value,
    required this.label,
    required this.onChanged,
  });

  final int value;
  final String label;
  final ValueChanged<int> onChanged;

  @override
  State<_Stepper> createState() => _StepperState();
}

class _StepperState extends State<_Stepper> {
  late int _v = widget.value;

  void _set(int v) {
    final next = v.clamp(1, maxQuoteQty);
    setState(() => _v = next);
    widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '${widget.label}: $_v',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Fewer',
            onPressed: _v > 1 ? () => _set(_v - 1) : null,
            icon: const Icon(Icons.remove_circle_outline_rounded),
          ),
          SizedBox(
            width: 26,
            child: Text(
              '$_v',
              textAlign: TextAlign.center,
              style: AtgText.title(size: 17),
            ),
          ),
          IconButton(
            tooltip: 'More',
            onPressed: _v < maxQuoteQty ? () => _set(_v + 1) : null,
            icon: const Icon(Icons.add_circle_outline_rounded),
          ),
        ],
      ),
    );
  }
}
