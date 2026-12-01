import 'package:PiliPlus/mx/design/weeko_style.dart';
import 'package:PiliPlus/utils/extension/num_ext.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

class SliderDialog extends StatefulWidget {
  const SliderDialog({
    super.key,
    required this.value,
    required this.title,
    required this.min,
    required this.max,
    this.divisions,
    this.suffix = '',
    this.precise = 1,
  });

  final double value;
  final Widget title;
  final double min;
  final double max;
  final int? divisions;
  final String suffix;
  final int precise;

  @override
  State<SliderDialog> createState() => _SliderDialogState();
}

class _SliderDialogState extends State<SliderDialog> {
  late double _tempValue;
  late final TextEditingController _controller;
  String? _errorText;

  String _format(double value) => value.toStringAsFixed(widget.precise);

  @override
  void initState() {
    super.initState();
    _tempValue = widget.value.clamp(widget.min, widget.max).toDouble();
    final initialText = _format(_tempValue);
    _controller = TextEditingController(text: initialText)
      ..selection = TextSelection(
        baseOffset: 0,
        extentOffset: initialText.length,
      );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onTextChanged(String raw) {
    final parsed = double.tryParse(raw.trim());
    if (parsed != null &&
        parsed >= widget.min - 1e-6 &&
        parsed <= widget.max + 1e-6) {
      setState(() {
        _tempValue = parsed
            .clamp(widget.min, widget.max)
            .toDouble()
            .toPrecision(widget.precise);
        _errorText = null;
      });
    } else if (_errorText != null) {
      setState(() => _errorText = null);
    }
  }

  void _submit() {
    final parsed = double.tryParse(_controller.text.trim());
    if (parsed == null) {
      setState(() => _errorText = '请输入有效数字');
      return;
    }
    if (parsed < widget.min - 1e-6 || parsed > widget.max + 1e-6) {
      setState(
        () => _errorText =
            '请输入 ${_format(widget.min)} ~ ${_format(widget.max)} 之间的数值',
      );
      return;
    }
    final result = parsed
        .clamp(widget.min, widget.max)
        .toDouble()
        .toPrecision(widget.precise);
    Navigator.pop(context, result);
  }

  @override
  Widget build(BuildContext context) {
    final allowDecimal = widget.precise > 0;
    final allowNegative = widget.min < 0;
    final pattern = switch ((allowDecimal, allowNegative)) {
      (true, true) => r'[0-9.\-]',
      (true, false) => r'[0-9.]',
      (false, true) => r'[0-9\-]',
      (false, false) => r'[0-9]',
    };
    return WeekoDialog(
      title: widget.title,
      contentPadding: const .only(top: 16, left: 8, right: 8, bottom: 8),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: .min,
          crossAxisAlignment: .stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
              child: TextField(
                controller: _controller,
                keyboardType: TextInputType.numberWithOptions(
                  decimal: allowDecimal,
                  signed: allowNegative,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(pattern)),
                ],
                textInputAction: TextInputAction.done,
                onChanged: _onTextChanged,
                onSubmitted: (_) => _submit(),
                decoration: WeekoStyle.field(context, '数值').copyWith(
                  suffixText: widget.suffix.isEmpty ? null : widget.suffix,
                  helperText:
                      '范围：${_format(widget.min)} ~ ${_format(widget.max)}${widget.suffix}',
                  errorText: _errorText,
                ),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 40,
              child: Slider(
                value: _tempValue.clamp(widget.min, widget.max).toDouble(),
                min: widget.min,
                max: widget.max,
                divisions: widget.divisions,
                label: '${_format(_tempValue)}${widget.suffix}',
                onChanged: (double value) {
                  final next = value.toPrecision(widget.precise);
                  final text = _format(next);
                  setState(() {
                    _tempValue = next;
                    _errorText = null;
                    _controller.value = TextEditingValue(
                      text: text,
                      selection: TextSelection.collapsed(offset: text.length),
                    );
                  });
                },
              ),
            ),
          ],
        ),
      ),
      actions: WeekoActionRow(
        onCancel: Navigator.of(context).pop,
        onConfirm: _submit,
      ),
    );
  }
}
