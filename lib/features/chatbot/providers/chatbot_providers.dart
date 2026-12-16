import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/chatbot_flows.dart';

/// Where the decision tree lives (DESIGN.md section 6, "Chatbot design").
const chatbotAsset = 'assets/chatbot/flows.json';

/// The parsed flows. Reads the bundled file once; a broken file shows the
/// screen's calm error card instead of crashing (the file is checked by tests).
final chatbotFlowsProvider = FutureProvider<ChatbotFlows>((ref) async {
  final source = await rootBundle.loadString(chatbotAsset);
  return ChatbotFlows.parse(source);
});
