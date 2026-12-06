import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../../../core/ui/app_glyphs.dart';
import '../../../../core/ui/design/design.dart';

/// A compact number field with minus/plus buttons, so common values are set
/// without opening the keyboard. Typing into the middle field still works.
class NumberStepper extends StatefulWidget {
  const NumberStepper({
    super.key,
    required this.controller,
    this.enabled = true,
    this.min = 0,
    this.max = 999999,
    this.step = 1,
    this.decimals = 0,
    this.width = 56,
    this.hintText = '0',
  });

  final TextEditingController controller;
  final bool enabled;
  final double min;
  final double max;
  final double step;
  final int decimals;
  final double width;
  final String hintText;

  @override
  State<NumberStepper> createState() => _NumberStepperState();
}

class _NumberStepperState extends State<NumberStepper> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_sync);
  }

  @override
  void didUpdateWidget(NumberStepper oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_sync);
      widget.controller.addListener(_sync);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_sync);
    super.dispose();
  }

  // Rebuild so the buttons turn inert at the bounds.
  void _sync() {
    if (mounted) setState(() {});
  }

  double get _current =>
      double.tryParse(widget.controller.text.trim()) ?? widget.min;

  void _bump(int direction) {
    final double next =
        (_current + direction * widget.step).clamp(widget.min, widget.max);
    final String text = _format(next);
    widget.controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  String _format(double value) {
    if (widget.decimals <= 0) return value.round().toString();
    String text = value.toStringAsFixed(widget.decimals);
    text = text.replaceFirst(RegExp(r'0+$'), '');
    text = text.replaceFirst(RegExp(r'\.$'), '');
    return text.isEmpty ? '0' : text;
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    final bool canDecrease = widget.enabled && _current > widget.min;
    final bool canIncrease = widget.enabled && _current < widget.max;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        _StepperButton(
          icon: AppGlyphs.remove,
          enabled: canDecrease,
          onPressed: () => _bump(-1),
        ),
        SizedBox(
          width: widget.width,
          child: TextField(
            controller: widget.controller,
            enabled: widget.enabled,
            textAlign: TextAlign.center,
            textInputAction: TextInputAction.done,
            keyboardType: widget.decimals > 0
                ? const TextInputType.numberWithOptions(decimal: true)
                : TextInputType.number,
            inputFormatters: <TextInputFormatter>[
              if (widget.decimals > 0)
                FilteringTextInputFormatter.allow(
                  RegExp('^\\d*\\.?\\d{0,${widget.decimals}}'),
                )
              else
                FilteringTextInputFormatter.digitsOnly,
            ],
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: colors.onSurface,
            ),
            decoration: InputDecoration(
              hintText: widget.hintText,
              isDense: true,
              filled: false,
              border: const NoInputBorder(),
              enabledBorder: const NoInputBorder(),
              focusedBorder: const NoInputBorder(),
              contentPadding: const EdgeInsets.symmetric(vertical: 4),
            ),
          ),
        ),
        _StepperButton(
          icon: AppGlyphs.add,
          enabled: canIncrease,
          onPressed: () => _bump(1),
        ),
      ],
    );
  }
}

class _StepperButton extends StatelessWidget {
  const _StepperButton({
    required this.icon,
    required this.enabled,
    required this.onPressed,
  });

  final Glyph icon;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return PressSurface(
      fill: const Color(0x00000000),
      shape: AppShape.all(AppRadii.pill),
      minimum: const BoxConstraints(minWidth: 32, minHeight: 32),
      padding: const EdgeInsets.all(6),
      onPressed: enabled ? onPressed : null,
      child: GlyphIcon(
        icon,
        size: 18,
        color: enabled
            ? colors.primary
            : colors.onSurfaceVariant.withValues(alpha: 0.35),
      ),
    );
  }
}
