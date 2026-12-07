import 'dart:async';

import 'package:flutter/gestures.dart';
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
  Timer? _repeatTimer;
  int _repeatTicks = 0;
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_sync);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _normalizeText();
    });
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
    _stopRepeat();
    widget.controller.removeListener(_sync);
    super.dispose();
  }

  // Rebuild so the buttons turn inert at the bounds.
  void _sync() {
    if (!mounted) return;
    // Keep the resting value on the field's decimal scale, e.g. 1.0 not 1.
    if (!_focused) _normalizeText();
    setState(() {});
  }

  void _normalizeText() {
    final String text = widget.controller.text.trim();
    if (text.isEmpty) return;
    final double? value = double.tryParse(text);
    if (value == null) return;
    final String formatted = _format(value);
    if (formatted == widget.controller.text) return;
    widget.controller.value = TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }

  double get _current =>
      double.tryParse(widget.controller.text.trim()) ?? widget.min;

  bool _bump(int direction) {
    final double current = _current;
    final double next = (current + direction * widget.step).clamp(
      widget.min,
      widget.max,
    );
    if (next == current) return false;
    final String text = _format(next);
    widget.controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    return true;
  }

  // Holding a button keeps bumping, shortening the interval as the hold lasts.
  void _startRepeat(int direction) {
    _stopRepeat();
    if (!_bump(direction)) return;
    _scheduleRepeat(direction);
  }

  void _scheduleRepeat(int direction) {
    final int delay = _repeatTicks < 5
        ? 120
        : _repeatTicks < 12
        ? 80
        : 50;
    _repeatTimer = Timer(Duration(milliseconds: delay), () {
      if (!mounted || !widget.enabled) {
        _stopRepeat();
        return;
      }
      _repeatTicks++;
      if (!_bump(direction)) {
        _stopRepeat();
        return;
      }
      _scheduleRepeat(direction);
    });
  }

  void _stopRepeat() {
    _repeatTimer?.cancel();
    _repeatTimer = null;
    _repeatTicks = 0;
  }

  String _format(double value) {
    if (widget.decimals <= 0) return value.round().toString();
    // Fields with decimals always show them, so 1 reads as 1.0.
    return value.toStringAsFixed(widget.decimals);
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
          onHoldStart: () => _startRepeat(-1),
          onHoldEnd: _stopRepeat,
        ),
        SizedBox(
          width: widget.width,
          child: Focus(
            onFocusChange: (bool focused) {
              _focused = focused;
              if (!focused) {
                _normalizeText();
                if (mounted) setState(() {});
              }
            },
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
        ),
        _StepperButton(
          icon: AppGlyphs.add,
          enabled: canIncrease,
          onPressed: () => _bump(1),
          onHoldStart: () => _startRepeat(1),
          onHoldEnd: _stopRepeat,
        ),
      ],
    );
  }
}

class _StepperButton extends StatefulWidget {
  const _StepperButton({
    required this.icon,
    required this.enabled,
    required this.onPressed,
    required this.onHoldStart,
    required this.onHoldEnd,
  });

  final Glyph icon;
  final bool enabled;
  final VoidCallback onPressed;
  final VoidCallback onHoldStart;
  final VoidCallback onHoldEnd;

  @override
  State<_StepperButton> createState() => _StepperButtonState();
}

class _StepperButtonState extends State<_StepperButton> {
  Timer? _holdDelay;
  int? _pointer;
  Offset? _downPosition;
  bool _repeating = false;
  bool _suppressTap = false;

  @override
  void dispose() {
    _holdDelay?.cancel();
    super.dispose();
  }

  // Hold detection stays out of the gesture arena: PressSurface's own tap
  // recognizer would be rejected by a competing long-press and drop its
  // pressed highlight while the finger is still down.
  void _onPointerDown(PointerDownEvent event) {
    if (!widget.enabled || _pointer != null) return;
    _pointer = event.pointer;
    _downPosition = event.position;
    _suppressTap = false;
    _holdDelay = Timer(kLongPressTimeout, _beginRepeat);
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (event.pointer != _pointer) return;
    final Offset? down = _downPosition;
    if (down == null || (event.position - down).distance <= kTouchSlop) {
      return;
    }
    // A scroll or drag took over: hand the press back to the scrollable.
    _endHold();
  }

  void _onPointerUp(PointerUpEvent event) {
    if (event.pointer != _pointer) return;
    _endHold();
  }

  void _onPointerCancel(PointerCancelEvent event) {
    if (event.pointer != _pointer) return;
    _endHold();
  }

  void _beginRepeat() {
    _holdDelay = null;
    if (!mounted || !widget.enabled) return;
    _repeating = true;
    // The tap reported on release must not add another step.
    _suppressTap = true;
    widget.onHoldStart();
  }

  void _endHold() {
    _holdDelay?.cancel();
    _holdDelay = null;
    if (_repeating) {
      _repeating = false;
      widget.onHoldEnd();
    }
    _pointer = null;
    _downPosition = null;
  }

  void _handlePressed() {
    if (_suppressTap) {
      _suppressTap = false;
      return;
    }
    widget.onPressed();
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.of(context);
    return Listener(
      onPointerDown: _onPointerDown,
      onPointerMove: _onPointerMove,
      onPointerUp: _onPointerUp,
      onPointerCancel: _onPointerCancel,
      child: PressSurface(
        fill: const Color(0x00000000),
        shape: AppShape.all(AppRadii.pill),
        minimum: const BoxConstraints(minWidth: 32, minHeight: 32),
        padding: const EdgeInsets.all(6),
        onPressed: widget.enabled ? _handlePressed : null,
        child: GlyphIcon(
          widget.icon,
          size: 18,
          color: widget.enabled
              ? colors.primary
              : colors.onSurfaceVariant.withValues(alpha: 0.35),
        ),
      ),
    );
  }
}
