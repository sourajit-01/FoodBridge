import 'package:material_ui/material_ui.dart';

Future<String?> ask(
  BuildContext context,
  String title,
  String label, {
  bool numeric = false,
  int minimum = 1,
  int maximum = 500,
}) async {
  final controller = TextEditingController();
  final form = GlobalKey<FormState>();
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Form(
        key: form,
        child: TextFormField(
          controller: controller,
          autofocus: true,
          maxLength: maximum,
          keyboardType: numeric
              ? const TextInputType.numberWithOptions(decimal: true)
              : TextInputType.multiline,
          maxLines: numeric ? 1 : 3,
          decoration: InputDecoration(labelText: label),
          validator: (v) =>
              (v?.trim().length ?? 0) < minimum ||
                  numeric && num.tryParse(v!.trim()) == null
              ? 'Enter a valid value'
              : null,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (form.currentState!.validate()) {
              Navigator.pop(context, controller.text.trim());
            }
          },
          child: const Text('Confirm'),
        ),
      ],
    ),
  ).whenComplete(
    () => Future<void>.delayed(
      const Duration(milliseconds: 250),
      controller.dispose,
    ),
  );
}

Future<bool> confirm(BuildContext context, String title, String body) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Back'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    ) ??
    false;
