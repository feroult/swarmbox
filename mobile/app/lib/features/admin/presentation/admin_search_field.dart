import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/platform/adaptive.dart';

/// The search field under a screen's navigation bar, in the platform's idiom: iOS's rounded search field with its
/// clear button, or Android's filled search bar. Search starts as the person types; the keyboard's key is Search.
class AdminSearchField extends StatelessWidget {
  const AdminSearchField({super.key, required this.controller, required this.placeholder, required this.onChanged});

  final TextEditingController controller;
  final String placeholder;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final style = SbTheme.sans(fontSize: 16, height: 22 / 16, color: c.text);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: isCupertino(context)
          ? CupertinoSearchTextField(
              key: const Key('admin-search'),
              controller: controller,
              placeholder: placeholder,
              style: style,
              placeholderStyle: SbTheme.sans(fontSize: 16, height: 22 / 16, color: c.textDim),
              backgroundColor: c.surfaceRaised,
              itemColor: c.textMuted,
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: const Icon(Icons.cancel_rounded),
              onChanged: onChanged,
              onSuffixTap: () {
                controller.clear();
                onChanged('');
              },
            )
          : ListenableBuilder(
              listenable: controller,
              builder: (context, _) => TextField(
                key: const Key('admin-search'),
                controller: controller,
                onChanged: onChanged,
                textInputAction: TextInputAction.search,
                autocorrect: false,
                style: style,
                decoration: InputDecoration(
                  hintText: placeholder,
                  hintStyle: SbTheme.sans(fontSize: 16, height: 22 / 16, color: c.textDim),
                  filled: true,
                  fillColor: c.surfaceRaised,
                  prefixIcon: Icon(Icons.search_rounded, color: c.textMuted),
                  suffixIcon: controller.text.isEmpty
                      ? null
                      : IconButton(
                          icon: Icon(Icons.close_rounded, color: c.textMuted),
                          onPressed: () {
                            controller.clear();
                            onChanged('');
                          },
                        ),
                  contentPadding: const EdgeInsets.symmetric(vertical: 13),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(28), borderSide: BorderSide.none),
                ),
              ),
            ),
    );
  }
}
