import 'package:atg/core/widgets/glass/glass.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('a call to action inside a glass card stays its own button', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GlassCard(
            child: Column(
              children: [
                const Text('Quote for your approval'),
                PrimaryCta(label: 'Accept quote', onPressed: () {}),
              ],
            ),
          ),
        ),
      ),
    );
    final node = tester.getSemantics(find.bySemanticsLabel('Accept quote'));
    expect(node.label, contains('Accept quote'));
    expect(node.label, isNot(contains('Quote for your approval')));
    handle.dispose();
  });
}
