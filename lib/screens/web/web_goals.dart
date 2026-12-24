import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/kaasi_store.dart';
import '../goals_screen.dart';
import 'web_kit.dart';

/// Goals: what you are saving up for.
class WebGoals extends StatelessWidget {
  const WebGoals({super.key});

  @override
  Widget build(BuildContext context) {
    final n = context.select<KaasiStore, int>((s) => s.goals.length);
    return WebPage(
      title: 'Goals',
      subtitle: n == 0 ? 'Save up for something' : '$n ${n == 1 ? 'goal' : 'goals'}',
      actions: [WebButton(label: 'Add goal', icon: 'add', onTap: () => showGoalEditor(context))],
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(constraints: BoxConstraints(maxWidth: 720), child: GoalsBody()),
      ),
    );
  }
}
