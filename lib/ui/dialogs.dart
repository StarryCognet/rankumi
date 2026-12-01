import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

Future<String?> promptText(
  BuildContext context, {
  required String title,
  String initial = '',
  String? hint,
  String? label,
  String confirm = '保存',
  bool obscure = false,
}) {
  return showFloatingDialog<String>(
    context: context,
    child: _TextPromptDialog(
      title: title,
      initial: initial,
      hint: hint,
      label: label,
      confirm: confirm,
      obscure: obscure,
    ),
  );
}

Future<String?> promptLongText(
  BuildContext context, {
  required String title,
  String initial = '',
  String? hint,
  String confirm = '保存',
  int maxLines = 5,
}) {
  return showFloatingDialog<String>(
    context: context,
    child: _LongTextDialog(
      title: title,
      initial: initial,
      hint: hint,
      confirm: confirm,
      maxLines: maxLines,
    ),
  );
}

Future<(String, String)?> promptTitleAndSubtitle(
  BuildContext context, {
  required String title,
  required String initialTitle,
  String initialSubtitle = '',
}) {
  return showFloatingDialog<(String, String)>(
    context: context,
    child: _TitleDialog(
      title: title,
      initialTitle: initialTitle,
      initialSubtitle: initialSubtitle,
    ),
  );
}

Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  String? message,
  String confirm = '确定',
  String cancel = '取消',
  bool destructive = false,
}) async {
  final result = await showFloatingDialog<bool>(
    context: context,
    child: AlertDialog(
      title: title,
      destructive: destructive,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(cancel),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(confirm),
        ),
      ],
      child: message == null ? null : Text(message),
    ),
  );
  return result ?? false;
}

Future<void> showMessage(
  BuildContext context, {
  required String title,
  String? message,
}) {
  return showFloatingDialog<void>(
    context: context,
    child: AlertDialog(
      title: title,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('好'),
        ),
      ],
      child: message == null ? null : Text(message),
    ),
  );
}

const List<int> kTierPalette = [
  0xFFFF6B6B,
  0xFFFF922B,
  0xFFFFC857,
  0xFF69DB7C,
  0xFF38D9A9,
  0xFF4DABF7,
  0xFF9775FA,
  0xFFF06595,
  0xFF868E96,
];

Future<int?> pickTierColor(
  BuildContext context, {
  required String title,
  int initial = 0xFF868E96,
}) {
  return showFloatingDialog<int>(
    context: context,
    child: _ColorDialog(title: title, initial: initial),
  );
}

Future<String?> showCaptchaDialog(BuildContext context, Uint8List image) {
  return showFloatingDialog<String>(
    context: context,
    child: _CaptchaDialog(image: image),
  );
}

class _CaptchaDialog extends StatefulWidget {
  const _CaptchaDialog({required this.image});

  final Uint8List image;

  @override
  State<_CaptchaDialog> createState() => _CaptchaDialogState();
}

class _CaptchaDialogState extends State<_CaptchaDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: '输入验证码',
      hasFields: true,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
          child: const Text('确定'),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.memory(
              widget.image,
              width: 180,
              height: 68,
              fit: BoxFit.contain,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            autofocus: true,
            decoration: const InputDecoration(hintText: '图片里的字符'),
            onSubmitted: (value) => Navigator.of(context).pop(value.trim()),
          ),
        ],
      ),
    );
  }
}

class _TextPromptDialog extends StatefulWidget {
  const _TextPromptDialog({
    required this.title,
    required this.initial,
    required this.confirm,
    this.hint,
    this.label,
    this.obscure = false,
  });

  final String title;
  final String initial;
  final String confirm;
  final String? hint;
  final String? label;
  final bool obscure;

  @override
  State<_TextPromptDialog> createState() => _TextPromptDialogState();
}

class _TextPromptDialogState extends State<_TextPromptDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: widget.title,
      hasFields: true,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
          child: Text(widget.confirm),
        ),
      ],
      child: TextField(
        controller: _controller,
        autofocus: true,
        obscureText: widget.obscure,
        decoration: InputDecoration(hintText: widget.hint),
        onSubmitted: (value) => Navigator.of(context).pop(value.trim()),
      ),
    );
  }
}

class _TitleDialog extends StatefulWidget {
  const _TitleDialog({
    required this.title,
    required this.initialTitle,
    required this.initialSubtitle,
  });

  final String title;
  final String initialTitle;
  final String initialSubtitle;

  @override
  State<_TitleDialog> createState() => _TitleDialogState();
}

class _TitleDialogState extends State<_TitleDialog> {
  late final TextEditingController _title = TextEditingController(
    text: widget.initialTitle,
  );
  late final TextEditingController _subtitle = TextEditingController(
    text: widget.initialSubtitle,
  );

  @override
  void dispose() {
    _title.dispose();
    _subtitle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: widget.title,
      hasFields: true,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        TextButton(
          onPressed: () =>
              Navigator.of(context)
                  .pop((_title.text.trim(), _subtitle.text.trim())),
          child: const Text('保存'),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _title,
            autofocus: true,
            decoration: const InputDecoration(hintText: '标题'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _subtitle,
            decoration: const InputDecoration(hintText: '例如：2026 年我看过的番'),
          ),
        ],
      ),
    );
  }
}

class _LongTextDialog extends StatefulWidget {
  const _LongTextDialog({
    required this.title,
    required this.initial,
    required this.confirm,
    required this.maxLines,
    this.hint,
  });

  final String title;
  final String initial;
  final String confirm;
  final int maxLines;
  final String? hint;

  @override
  State<_LongTextDialog> createState() => _LongTextDialogState();
}

class _LongTextDialogState extends State<_LongTextDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: widget.title,
      hasFields: true,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
          child: Text(widget.confirm),
        ),
      ],
      child: TextField(
        controller: _controller,
        autofocus: true,
        minLines: 2,
        maxLines: widget.maxLines,
        decoration: InputDecoration(hintText: widget.hint),
      ),
    );
  }
}

class _ColorDialog extends StatefulWidget {
  const _ColorDialog({required this.title, required this.initial});

  final String title;
  final int initial;

  @override
  State<_ColorDialog> createState() => _ColorDialogState();
}

class _ColorDialogState extends State<_ColorDialog> {
  late int _selected = widget.initial;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return AlertDialog(
      title: widget.title,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(_selected),
          child: const Text('保存'),
        ),
      ],
      child: Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final value in kTierPalette)
            GestureDetector(
              onTap: () => setState(() => _selected = value),
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: Color(value),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: _selected == value
                        ? scheme.onSurface
                        : const Color(0x00000000),
                    width: 2.5,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
