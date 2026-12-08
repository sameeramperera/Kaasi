import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/kasi_store.dart';
import '../capture_screens.dart';
import '../templates_screen.dart';
import 'web_kit.dart';

enum _Part { templates, links, rules }

/// Templates, linked accounts and rules, one tab each.
class WebSmartCapture extends StatefulWidget {
  const WebSmartCapture({super.key});

  @override
  State<WebSmartCapture> createState() => _WebSmartCaptureState();
}

class _WebSmartCaptureState extends State<WebSmartCapture> {
  _Part _part = _Part.templates;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KasiStore>();
    final n = store.templates.length;
    return WebPage(
      title: 'Smart capture',
      subtitle: 'Templates, linked accounts and rules',
      actions: [
        WebButton(label: 'Test a message', icon: 'science', onTap: () => openTemplateTester(context)),
        switch (_part) {
          _Part.templates => WebButton(label: 'Add template', icon: 'add', onTap: () => openTemplateEditor(context)),
          _Part.links => WebButton(label: 'Link a number', icon: 'add', onTap: () => showAccountLinkSheet(context)),
          _Part.rules => WebButton(label: 'Add rule', icon: 'add', onTap: () => showRuleSheet(context)),
        },
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          WebTabs<_Part>(
            options: const {_Part.templates: 'Templates', _Part.links: 'Linked accounts', _Part.rules: 'Rules'},
            value: _part,
            onChanged: (p) => setState(() => _part = p),
          ),
          const SizedBox(height: 16),
          switch (_part) {
            _Part.templates => WebCard(
              padding: EdgeInsets.symmetric(vertical: n == 0 ? 0 : 8),
              child: n == 0 ? const TemplatesEmpty() : Column(children: [for (final t in store.templates) TemplateRow(template: t)]),
            ),
            _Part.links => const WebCard(child: AccountLinksBody()),
            _Part.rules => const WebCard(child: RulesBody()),
          },
        ],
      ),
    );
  }
}
