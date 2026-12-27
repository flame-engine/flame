import 'package:flame_devtools/material.dart';

/// A text field that shows the latest [value] while it isn't being edited, and
/// sends edits through [onChanged] one at a time.
///
/// Edits that are made while an earlier edit is being sent are merged, so only
/// the latest of them is sent next.
class const LiveTextFormField({
  required final String value,
  required final Future<void> Function(String) onChanged,

  /// Whether the field goes back to [value] when [onChanged] completes and it
  /// isn't being edited, also if it is the same as before, since the game can
  /// reject or adjust the text that it is given.
  ///
  /// The [value] has to be read again before [onChanged] completes.
  final bool showsValueAfterSending = false,

  /// Returns why a text isn't valid, or null if it is.
  ///
  /// A text that isn't valid is shown with the error, and isn't sent.
  final String? Function(String text)? validator,
  super.key,
}) extends StatefulWidget {
  @override
  State<LiveTextFormField> createState() => _LiveTextFormFieldState();
}

class _LiveTextFormFieldState() extends State<LiveTextFormField> {
  late final _controller = TextEditingController(text: widget.value);
  late final _focusNode = FocusNode()..addListener(_onFocusChange);

  String? _errorText;
  String? _pendingText;
  var _isSending = false;

  @override
  void didUpdateWidget(covariant LiveTextFormField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value && !_focusNode.hasFocus) {
      _controller.text = widget.value;
    }
  }

  void _onFocusChange() {
    if (!_focusNode.hasFocus && !_isSending) {
      _showValue();
    }
  }

  void _showValue() {
    setState(() => _controller.text = widget.value);
  }

  void _onChanged(String text) {
    // The validation error depends on the text.
    setState(() {});
    if (widget.validator?.call(text) == null) {
      _send(text);
    }
  }

  Future<void> _send(String text) async {
    _pendingText = text;
    if (_isSending) {
      return;
    }
    _isSending = true;
    String? errorText;
    while (_pendingText != null) {
      final next = _pendingText!;
      _pendingText = null;
      try {
        await widget.onChanged(next);
        errorText = null;
      } on Object {
        errorText = 'Could not set the text';
      }
    }
    _isSending = false;
    if (mounted) {
      setState(() => _errorText = errorText);
    }
    if (widget.showsValueAfterSending) {
      // The widget gets the value that was read again in the next frame.
      await WidgetsBinding.instance.endOfFrame;
      if (mounted && !_isSending && !_focusNode.hasFocus) {
        _showValue();
      }
    }
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      decoration: InputDecoration(
        errorText: widget.validator?.call(_controller.text) ?? _errorText,
      ),
      controller: _controller,
      focusNode: _focusNode,
      onChanged: _onChanged,
      onSubmitted: (_) => _focusNode.unfocus(),
      onTapOutside: (_) => _focusNode.unfocus(),
    );
  }
}
