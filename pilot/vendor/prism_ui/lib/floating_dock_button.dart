part of 'navigation_dock.dart';

/// A movable tool driven by the navigation dock's lift, drag and lens.
class FloatingDockButton extends StatefulWidget {
  const FloatingDockButton({
    super.key,
    required this.label,
    required this.glyph,
    required this.position,
    required this.onMoved,
    required this.onPressed,
  });

  static const extent = 60.0;
  final String label;
  final Glyph glyph;
  final Offset position;
  final ValueChanged<Offset> onMoved;
  final VoidCallback? onPressed;

  @override
  State<FloatingDockButton> createState() => _FloatingDockButtonState();
}

class _FloatingDockButtonState extends State<FloatingDockButton>
    with TickerProviderStateMixin {
  late final _x = _Spring(this, widget.position.dx, rest: .0001);
  late final _y = _Spring(this, widget.position.dy, rest: .0001);
  late final _lift = _Spring(this, 0);
  late final _motion = Listenable.merge([_x, _y, _lift]);
  Offset? _origin;

  @override
  void dispose() {
    _x.dispose();
    _y.dispose();
    _lift.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(FloatingDockButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_origin == null &&
        oldWidget.position != widget.position &&
        widget.position != Offset(_x.target, _y.target)) {
      _x.jumpTo(widget.position.dx);
      _y.jumpTo(widget.position.dy);
    }
  }

  void _move(Offset delta, Size travel) {
    final origin = _origin;
    if (origin == null) return;
    if (travel.width > 0) {
      _x.springTo(
        (origin.dx + delta.dx / travel.width).clamp(0.0, 1.0),
        _followSpring,
      );
    }
    if (travel.height > 0) {
      _y.springTo(
        (origin.dy + delta.dy / travel.height).clamp(0.0, 1.0),
        _followSpring,
      );
    }
  }

  void _finish() {
    if (_origin == null) return;
    _origin = null;
    final position = Offset(_x.target, _y.target);
    _x.springTo(position.dx, _travelSpring);
    _y.springTo(position.dy, _travelSpring);
    _lift.springTo(0, _liftSpring);
    if (position != widget.position) widget.onMoved(position);
  }

  @override
  Widget build(BuildContext context) {
    const side = FloatingDockButton.extent;
    const bounds = Rect.fromLTWH(0, 0, side, side);
    final glass = LiquidGlassScope.of(context);
    final ultra =
        LiquidGlassScope.qualityOf(context) == LiquidGlassQuality.ultra;
    final colors = context.colorScheme;
    final enabled = widget.onPressed != null;
    final foreground = enabled ? colors.onSurface : colors.onSurfaceVariant;
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < side || constraints.maxHeight < side) {
          return const SizedBox.shrink();
        }
        final travel = Size(
          constraints.maxWidth - side,
          constraints.maxHeight - side,
        );
        return AnimatedBuilder(
          animation: _motion,
          builder: (_, _) {
            final lift = _lift.value;
            final amount = lift.clamp(0.0, 1.0);
            final lifted = glass && amount > 0;
            final lens = bounds.deflate(_lensGrowth * (1 - amount) / 2);
            final icon = Center(
              child: GlyphIcon(
                widget.glyph,
                size: 25,
                color: lifted
                    ? Color.lerp(foreground, colors.primary, amount)
                    : foreground,
              ),
            );
            final pull = Offset(
              _rubberBand(
                (_x.target - _x.value) * travel.width,
                side * _pullLimit,
              ),
              _rubberBand(
                (_y.target - _y.value) * travel.height,
                side * _pullLimit,
              ),
            );
            final content = Stack(
              fit: StackFit.expand,
              clipBehavior: Clip.none,
              children: [
                if (lifted) ...[
                  _GlassLens(rect: lens, lift: amount),
                  _LensContent(
                    rect: lens,
                    lift: amount,
                    warp: ultra,
                    child: icon,
                  ),
                ] else
                  icon,
              ],
            );
            return Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: _x.value.clamp(0.0, 1.0) * travel.width,
                  top: _y.value.clamp(0.0, 1.0) * travel.height,
                  width: side,
                  height: side,
                  child: _PressTransform(
                    lift: lift,
                    pull: pull,
                    child: Semantics(
                      button: true,
                      enabled: enabled,
                      label: widget.label,
                      onTap: widget.onPressed,
                      child: RawGestureDetector(
                        behavior: HitTestBehavior.opaque,
                        excludeFromSemantics: true,
                        gestures: {
                          if (enabled) ...{
                            TapGestureRecognizer:
                                GestureRecognizerFactoryWithHandlers<
                                  TapGestureRecognizer
                                >(
                                  () => TapGestureRecognizer(debugOwner: this),
                                  (recognizer) =>
                                      recognizer.onTap = widget.onPressed,
                                ),
                            LongPressGestureRecognizer:
                                GestureRecognizerFactoryWithHandlers<
                                  LongPressGestureRecognizer
                                >(
                                  () => LongPressGestureRecognizer(
                                    debugOwner: this,
                                    duration: const Duration(milliseconds: 220),
                                  ),
                                  (recognizer) {
                                    recognizer.onLongPressStart = (_) {
                                      _origin = Offset(_x.value, _y.value);
                                      _lift.springTo(1, _liftSpring);
                                    };
                                    recognizer.onLongPressMoveUpdate =
                                        (details) => _move(
                                          details.offsetFromOrigin,
                                          travel,
                                        );
                                    recognizer.onLongPressEnd = (_) =>
                                        _finish();
                                    recognizer.onLongPressCancel = _finish;
                                  },
                                ),
                          },
                        },
                        child: glass
                            ? LiquidGlass(
                                style: LiquidGlassStyle.regular(
                                  colors,
                                ).scale(1 - .75 * amount),
                                shadows: dockShadows(colors),
                                pressed: _origin != null,
                                child: content,
                              )
                            : DecoratedBox(
                                decoration: ShapeDecoration(
                                  color: context.raisedSurfaceLevel.colorOf(
                                    colors,
                                  ),
                                  shape: AppShape.circle,
                                  shadows: dockShadows(colors),
                                ),
                                child: content,
                              ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
