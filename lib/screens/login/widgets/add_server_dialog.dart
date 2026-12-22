import 'package:flutter/material.dart';

import 'package:kinos/screens/shared/outlined_text_field.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/widgets/shared/kinos_window.dart';

Future<String?> showAddServerDialog(BuildContext context) {
  return showKinosWindow<String>(
    context,
    builder: (context) => const _AddServerDialog(),
  );
}

class _AddServerDialog extends StatefulWidget {
  const _AddServerDialog();

  @override
  State<_AddServerDialog> createState() => _AddServerDialogState();
}

class _AddServerDialogState extends State<_AddServerDialog> {
  final TextEditingController _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final value = _controller.text.trim();
    if (value.isEmpty) {
      setState(() => _error = context.localized.serverAddressRequired);
      return;
    }
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    return KinosWindow(
      title: context.localized.addServerTitle,
      kind: context.localized.addServerDescription,
      scrolls: true,
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.localized.cancel),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(context.localized.connect),
        ),
      ],
      child: OutlinedTextField(
        controller: _controller,
        autoFocus: true,
        autoFillHints: const [AutofillHints.url],
        autocorrect: false,
        keyboardType: TextInputType.url,
        textInputAction: TextInputAction.go,
        label: context.localized.serverAddress,
        placeHolder: context.localized.serverAddressHint,
        errorText: _error,
        onChanged: (_) {
          if (_error != null) {
            setState(() => _error = null);
          }
        },
        onSubmitted: (_) => _submit(),
      ),
    );
  }
}
