import 'dart:math' as math;

import 'package:flutter/material.dart'
    as material
    show
        CalendarDatePicker,
        ColorScheme,
        Material,
        MaterialType,
        Theme,
        ThemeData;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import 'ledger.dart';
import 'ledger_colors.dart';
import 'ledger_icons.dart';
import 'upstream/scaffold.dart' as upstream;

const plusGlyph = LedgerIcons.plus;
const calendarGlyph = LedgerIcons.calendar;

class HeaderLabel extends StatelessWidget {
  const HeaderLabel({
    super.key,
    required this.title,
    required this.glyph,
    this.status = '',
    this.statusGlyph,
    this.statusColor,
    this.statusGlyphColor,
    this.onStatusTap,
  });

  final String title;
  final Glyph glyph;
  final String status;
  final Glyph? statusGlyph;
  final Color? statusColor;
  final Color? statusGlyphColor;
  final VoidCallback? onStatusTap;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 9,
    children: [
      GlyphIcon(glyph, size: 22, fill: 0),
      Flexible(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: TextStyle(fontSize: status.isEmpty ? 20 : 16)),
            if (status.isNotEmpty)
              GestureDetector(
                onTap: onStatusTap,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 3,
                  children: [
                    if (statusGlyph case final glyph?)
                      GlyphIcon(
                        glyph,
                        size: 13,
                        fill: 0,
                        color: statusGlyphColor,
                      ),
                    Flexible(
                      child: Text(
                        status,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color:
                              statusColor ??
                              prism.Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ],
  );
}

Color cardFill(BuildContext context) =>
    prism.SurfaceLevel.card.colorOf(prism.Theme.of(context).colorScheme);

Widget amountTextWidget(BuildContext context, int cents, {String? type}) =>
    Text(moneyText(cents), style: TextStyle(color: amountColor(context, type)));

Widget rowAction({
  required String title,
  String? subtitle,
  Widget? leading,
  Widget? trailing,
  VoidCallback? onTap,
}) {
  final row = prism.ListRow(
    leading: leading,
    title: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
    subtitle: subtitle == null ? null : rowSubtitle(subtitle),
    trailing:
        trailing ??
        (onTap == null ? null : const GlyphIcon(LedgerIcons.right, size: 14)),
  );
  return onTap == null
      ? row
      : prism.PressRegion(
          onTap: onTap,
          overlay: prism.PressRegion.pressOverlay,
          child: row,
        );
}

Widget rowSubtitle(String text, {int maxLines = 2}) => Builder(
  builder: (context) => Text(
    text,
    maxLines: maxLines,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(
      fontSize: 12,
      height: 1.3,
      color: Color.lerp(
        prism.Theme.of(context).colorScheme.onSurfaceVariant,
        cardFill(context),
        .20,
      ),
    ),
  ),
);

Widget roundedGroup(BuildContext context, List<Widget> rows) =>
    ClipRSuperellipse(
      borderRadius: BorderRadius.circular(22),
      child: ColoredBox(
        color: cardFill(context),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < rows.length; i++)
              RowLine(show: i > 0, child: rows[i]),
          ],
        ),
      ),
    );

/// Paints a hairline at the top of a row without adding layout height.
///
/// The old `Padding + Divider` pair inserted a 16px band between rows, so the
/// visible region was 72px tall while the row itself was 56px. Painting the
/// line into the row keeps both numbers equal.
class RowLine extends StatelessWidget {
  const RowLine({
    super.key,
    required this.child,
    this.show = true,
    this.inset = 14,
  });

  final Widget child;
  final bool show;
  final double inset;

  @override
  Widget build(BuildContext context) => CustomPaint(
    foregroundPainter: show
        ? _InsetLinePainter(color: prism.Divider.colorOf(context), inset: inset)
        : null,
    child: child,
  );
}

class _InsetLinePainter extends CustomPainter {
  const _InsetLinePainter({required this.color, required this.inset});

  final Color color;
  final double inset;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= inset * 2) return;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    canvas.drawLine(Offset(inset, 0.5), Offset(size.width - inset, 0.5), paint);
  }

  @override
  bool shouldRepaint(_InsetLinePainter old) =>
      old.color != color || old.inset != inset;
}

Widget section(
  BuildContext context,
  String title,
  List<Widget> rows, {
  Widget? headingAction,
}) {
  final heading = Text(
    title,
    style: TextStyle(
      color: prism.Theme.of(context).colorScheme.onSurfaceVariant,
      fontWeight: FontWeight.w600,
    ),
  );
  return Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 4, 6, 8),
          child: headingAction == null
              ? heading
              : Row(
                  spacing: 4,
                  children: [
                    Flexible(child: heading),
                    headingAction,
                  ],
                ),
        ),
        roundedGroup(context, rows),
      ],
    ),
  );
}

Widget swipeRemove(
  BuildContext context, {
  required Key key,
  required Widget child,
  required Future<void> Function()? remove,
  (String, VoidCallback)? startAction,
  int? startProgress,
}) => _SwipeRow(
  key: key,
  remove: remove,
  startAction: startAction,
  startProgress: startProgress,
  fill: cardFill(context),
  child: child,
);

/// Reveals row actions for a separate tap.
class _SwipeRow extends StatefulWidget {
  const _SwipeRow({
    super.key,
    required this.remove,
    this.startAction,
    this.startProgress,
    required this.fill,
    required this.child,
  });

  final Future<void> Function()? remove;
  final (String, VoidCallback)? startAction;
  final int? startProgress;
  final Color fill;
  final Widget child;

  @override
  State<_SwipeRow> createState() => _SwipeRowState();
}

class _SwipeRowState extends State<_SwipeRow>
    with SingleTickerProviderStateMixin {
  static const _actionWidth = 88.0;
  static const _revealThreshold = .65;

  late final AnimationController _slide = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
    lowerBound: -1,
    value: 0,
  );
  var _removing = false;

  @override
  void dispose() {
    _slide.dispose();
    super.dispose();
  }

  void _drag(DragUpdateDetails details) {
    _slide.value = (_slide.value + (details.primaryDelta ?? 0) / _actionWidth)
        .clamp(
          widget.remove == null ? 0.0 : -1.0,
          widget.startAction == null ? 0.0 : 1.0,
        );
  }

  void _settle(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    final value = _slide.value;
    final dual = widget.remove != null && widget.startAction != null;
    final deleting = dual
        ? value <= -_revealThreshold
        : (value < -.28 || velocity < -420) && velocity <= 420;
    final open = deleting && widget.remove != null
        ? -1.0
        : value >= _revealThreshold && widget.startAction != null
        ? 1.0
        : 0.0;
    _slide.animateTo(open, curve: Curves.easeOutCubic);
  }

  Future<void> _remove() async {
    if (_removing) return;
    setState(() => _removing = true);
    try {
      await widget.remove?.call();
    } finally {
      if (mounted) {
        setState(() => _removing = false);
        _slide.value = 0;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = prism.Theme.of(context).colorScheme;
    final enabled = widget.remove != null || widget.startAction != null;
    return GestureDetector(
      onHorizontalDragUpdate: enabled ? _drag : null,
      onHorizontalDragEnd: enabled ? _settle : null,
      onHorizontalDragCancel: enabled
          ? () => _slide.animateTo(0, curve: Curves.easeOutCubic)
          : null,
      child: AnimatedBuilder(
        animation: _slide,
        builder: (context, _) {
          final open = _slide.value.abs() >= .02;
          final deleting = _slide.value <= 0;
          final start = widget.startAction;
          final progress = deleting ? null : widget.startProgress;
          final foreground = deleting
              ? color.onErrorContainer
              : color.onPrimaryContainer;
          return Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              Positioned.fill(
                child: ColoredBox(
                  color: deleting
                      ? color.errorContainer
                      : color.primaryContainer,
                  child: Align(
                    alignment: deleting
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    child: SizedBox(
                      width: _actionWidth,
                      child: IgnorePointer(
                        ignoring: !open,
                        child: ExcludeSemantics(
                          excluding: !open,
                          child: prism.PressRegion(
                            onTap: deleting
                                ? _remove
                                : start == null
                                ? null
                                : () {
                                    _slide.animateTo(
                                      0,
                                      curve: Curves.easeOutCubic,
                                    );
                                    start.$2();
                                  },
                            overlay: prism.PressRegion.pressOverlay,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              spacing: 3,
                              children: [
                                if (progress == null)
                                  GlyphIcon(
                                    deleting
                                        ? LedgerIcons.trash
                                        : LedgerIcons.check,
                                    size: 19,
                                    color: foreground,
                                  ),
                                if (progress != null)
                                  Text(
                                    '$progress%',
                                    style: TextStyle(
                                      color: foreground,
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                Text(
                                  deleting ? '删除' : start?.$1 ?? '',
                                  style: TextStyle(
                                    color: foreground,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Transform.translate(
                offset: Offset(_actionWidth * _slide.value, 0),
                child: ColoredBox(color: widget.fill, child: widget.child),
              ),
            ],
          );
        },
      ),
    );
  }
}

void notice(
  BuildContext context,
  String title, {
  VoidCallback? action,
  bool error = false,
}) {
  prism.BannerHost.maybeOf(context)?.show(
    title,
    level: error ? prism.BannerLevel.error : prism.BannerLevel.info,
    onTap: action,
  );
}

Future<void> removeWithUndo(
  BuildContext context,
  LedgerSession session,
  String operation,
  Object data,
  String label,
) async {
  // The disappearing row may unmount. The app-wide banner host survives it.
  final banner = prism.BannerHost.maybeOf(context);
  try {
    final next = await session.mutate(operation, data);
    if (next?.changed != true) return;
    noticeUndo(banner, session, next!, label);
  } catch (error) {
    banner?.show(errorText(error), level: prism.BannerLevel.error);
  }
}

void noticeUndo(
  prism.BannerHostState? banner,
  LedgerSession session,
  Ledger result,
  String label,
) {
  banner?.show(
    '$label · 点击撤销',
    onTap: () async {
      try {
        final restored = await session.mutate('undo', result.undoToken);
        if (restored != null) banner.show(restored.changed ? '已撤销' : '无法撤销此操作');
      } catch (error) {
        banner.show(errorText(error), level: prism.BannerLevel.error);
      }
    },
  );
}

class DetailPage extends StatelessWidget {
  const DetailPage({
    super.key,
    required this.title,
    required this.children,
    this.action,
  });
  final String title;
  final List<Widget> children;
  final prism.IconButtonData? action;

  @override
  Widget build(BuildContext context) => upstream.Scaffold(
    title: title,
    toolbarHeight: 72,
    centerTitle: true,
    backGlyph: LedgerIcons.left,
    backAction: () => Navigator.of(context).maybePop(),
    primaryAction: action,
    body: prism.AppBarClearance(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: children,
      ),
    ),
  );
}

PageRoute<T> editorRoute<T>(BuildContext context, WidgetBuilder builder) =>
    prism.ViewScope.isMobileOf(context)
    ? prism.CardPageRoute<T>(builder: builder)
    : prism.FadePageRoute<T>(builder: builder);

class EditorPage extends StatelessWidget {
  const EditorPage({
    super.key,
    required this.title,
    required this.children,
    required this.submit,
    this.label = '保存',
    this.saving = false,
    this.saved = false,
    this.destructive = false,
  });

  final String title;
  final List<Widget> children;
  final VoidCallback submit;
  final String label;
  final bool saving;
  final bool saved;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !saving,
      child: upstream.Scaffold(
        title: title,
        toolbarHeight: 72,
        centerTitle: true,
        backGlyph: LedgerIcons.left,
        backAction: () => Navigator.of(context).maybePop(),
        body: prism.AppBarClearance(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ListView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
                  children: children,
                ),
              ),
              SafeArea(
                top: false,
                minimum: const EdgeInsets.fromLTRB(18, 8, 18, 12),
                child: SaveMorphButton(
                  label: label,
                  saving: saving,
                  saved: saved,
                  destructive: destructive,
                  onPressed: submit,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The primary action of an editor, with a liquid collapse after saving.
///
/// The button keeps its full width while saving, then pulls into a circle and
/// releases a check. It is driven by [saved], so a failure leaves the label in
/// place and only a completed save plays the morph.
class SaveMorphButton extends StatefulWidget {
  const SaveMorphButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.saving = false,
    this.saved = false,
    this.destructive = false,
  });

  final String label;
  final VoidCallback onPressed;
  final bool saving;
  final bool saved;
  final bool destructive;

  @override
  State<SaveMorphButton> createState() => _SaveMorphButtonState();
}

class _SaveMorphButtonState extends State<SaveMorphButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _morph = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );

  @override
  void didUpdateWidget(SaveMorphButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.saved && !oldWidget.saved) {
      _morph.forward(from: 0);
    } else if (!widget.saved && oldWidget.saved) {
      _morph.value = 0;
    }
  }

  @override
  void dispose() {
    _morph.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = prism.Theme.of(context).colorScheme;
    final background = widget.destructive ? color.error : color.primary;
    final foreground = widget.destructive ? color.onError : color.onPrimary;
    final enabled = !widget.saving && !widget.saved && !_morph.isAnimating;
    return LayoutBuilder(
      builder: (context, constraints) => AnimatedBuilder(
        animation: _morph,
        builder: (context, _) {
          final p = Curves.easeInOutCubic.transform(_morph.value);
          final width = constraints.maxWidth + (56 - constraints.maxWidth) * p;
          final settle = Curves.elasticOut.transform(
            ((_morph.value - .30) / .70).clamp(0, 1),
          );
          // A little vertical squash makes the collapse read as a liquid
          // droplet instead of a plain width animation.
          final squash = math.sin(_morph.value * math.pi);
          return Align(
            alignment: Alignment.center,
            child: Transform(
              alignment: Alignment.center,
              transform: Matrix4.diagonal3Values(
                1 + .035 * squash,
                1 - .07 * squash,
                1,
              ),
              child: SizedBox(
                width: width,
                height: 56,
                child: prism.PressRegion(
                  onTap: enabled ? widget.onPressed : null,
                  shape: const StadiumBorder(),
                  fill: background,
                  overlay: prism.PressRegion.pressOverlay,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Opacity(
                        opacity: 1 - p,
                        child: Text(
                          widget.saving ? '保存中' : widget.label,
                          style: TextStyle(
                            color: foreground,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Opacity(
                        opacity: p,
                        child: Transform.scale(
                          scale: settle,
                          child: GlyphIcon(
                            LedgerIcons.check,
                            color: foreground,
                            size: 28,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

Future<Object?> showEditor(
  BuildContext context, {
  required String title,
  String label = '保存',
  required Widget Function(BuildContext, VoidCallback) fields,
  required Future<Object?> Function() save,
  VoidCallback? dispose,
}) {
  final route = editorRoute<Object?>(
    context,
    (_) => _Editor(title: title, label: label, fields: fields, save: save),
  );
  final opened = Navigator.of(context).push(route);
  if (dispose != null) route.completed.whenComplete(dispose);
  return opened;
}

class _Editor extends StatefulWidget {
  const _Editor({
    required this.title,
    required this.label,
    required this.fields,
    required this.save,
  });
  final String title;
  final String label;
  final Widget Function(BuildContext, VoidCallback) fields;
  final Future<Object?> Function() save;

  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  bool saving = false;
  bool saved = false;
  String? error;

  Future<void> submit() async {
    if (saving) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final result = await widget.save();
      if (result == null) throw StateError('另一项账本操作正在进行');
      if (mounted) {
        FocusScope.of(context).unfocus();
        setState(() => saved = true);
        await Future<void>.delayed(const Duration(milliseconds: 460));
        if (mounted) Navigator.of(context).pop(result);
      }
    } catch (failure) {
      if (mounted) {
        setState(() {
          saving = false;
          error = errorText(failure);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => EditorPage(
    title: widget.title,
    label: widget.label,
    saving: saving,
    saved: saved,
    submit: submit,
    children: [
      AbsorbPointer(
        absorbing: saving,
        child: widget.fields(context, () {
          if (mounted) setState(() => error = null);
        }),
      ),
      if (error case final String text)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Semantics(
            liveRegion: true,
            child: Text(
              text,
              style: TextStyle(
                color: prism.Theme.of(context).colorScheme.error,
              ),
            ),
          ),
        ),
    ],
  );
}

Widget field(
  String label,
  TextEditingController controller, {
  bool amount = false,
  int lines = 1,
  int limit = 40,
}) => Padding(
  padding: const EdgeInsets.only(bottom: 8),
  child: Semantics(
    label: label,
    child: prism.TextField(
      controller: controller,
      minLines: lines,
      maxLines: lines,
      keyboardType: amount
          ? const TextInputType.numberWithOptions(decimal: true, signed: true)
          : null,
      decoration: prism.InputDecoration(
        labelText: label,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
      inputFormatters: [LengthLimitingTextInputFormatter(limit)],
    ),
  ),
);

Widget compactFormField(
  String label,
  TextEditingController controller, {
  Key? key,
  bool amount = false,
  bool readOnly = false,
  bool floatingLabel = true,
  int limit = 40,
  Widget? action,
  ValueChanged<String>? onChanged,
}) => Semantics(
  label: label,
  child: prism.TextField(
    key: key,
    controller: controller,
    readOnly: readOnly,
    keyboardType: amount
        ? const TextInputType.numberWithOptions(decimal: true)
        : null,
    inputFormatters: [
      if (amount) FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
      LengthLimitingTextInputFormatter(amount ? 12 : limit),
    ],
    style: amount ? const TextStyle(fontWeight: FontWeight.w600) : null,
    onChanged: onChanged,
    decoration: prism.InputDecoration(
      labelText: floatingLabel ? label : null,
      hintText: floatingLabel ? null : label,
      prefixText: amount ? '¥ ' : null,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      constraints: const BoxConstraints(minHeight: 48),
      suffixIconConstraints: const BoxConstraints(minWidth: 44, minHeight: 44),
      suffixIcon: action == null
          ? null
          : Padding(
              padding: const EdgeInsetsDirectional.only(end: 4),
              child: Align(widthFactor: 1, heightFactor: 1, child: action),
            ),
    ),
  ),
);

Widget optionMenu({
  required Glyph glyph,
  required List<prism.PopupMenuItem> Function() items,
  String? label,
  String? tooltip,
  bool enabled = true,
  prism.PopupPlacement placement = prism.PopupPlacement.overAnchorEnd,
}) => prism.PopupAnchor(
  placement: placement,
  onOpen: () {
    final focus = FocusManager.instance.primaryFocus;
    if (focus?.context?.findAncestorWidgetOfExactType<EditableText>() != null) {
      focus!.unfocus();
    }
  },
  targetBuilder: (open) {
    final onPressed = enabled ? open : null;
    return prism.TonalButtonGroup(
      size: prism.TonalButtonSize.section,
      children: [
        if (label != null)
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 72, maxWidth: 156),
            child: prism.FilledButton.icon(
              icon: GlyphIcon(glyph, fill: 1),
              label: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w400),
              ),
              onPressed: onPressed,
            ),
          )
        else
          prism.IconButton(
            style: const prism.ButtonStyle(fixedSize: Size(60, 36)),
            tooltip: tooltip,
            icon: GlyphIcon(glyph, size: 19, fill: 0),
            onPressed: onPressed,
          ),
      ],
    );
  },
  popupBuilder: (_) => prism.PopupMenu(items: items()),
);

Widget choice(
  String label,
  String value,
  List<(String, String)> options,
  ValueChanged<String> change, {
  Glyph? glyph,
  double glyphSize = 18,
  Glyph Function(String)? optionGlyph,
}) {
  final selected = options.where((item) => item.$1 == value).firstOrNull;
  return rowAction(
    title: label,
    leading: glyph == null ? null : GlyphIcon(glyph, size: glyphSize),
    trailing: Semantics(
      label: label,
      child: optionMenu(
        label: selected?.$2 ?? '选择',
        glyph: LedgerIcons.down,
        enabled: options.isNotEmpty,
        items: () => [
          for (final (key, name) in options)
            prism.PopupMenuItem(
              label: name,
              glyph: optionGlyph?.call(key),
              checked: key == value,
              onPressed: () => change(key),
            ),
        ],
      ),
    ),
  );
}

Future<bool?> confirm(
  BuildContext context,
  String title,
  String detail,
  String label, {
  bool destructive = false,
}) => Navigator.of(context).push(
  editorRoute<bool>(
    context,
    (page) => EditorPage(
      title: title,
      label: label,
      destructive: destructive,
      submit: () => Navigator.of(page).pop(true),
      children: [
        Padding(padding: const EdgeInsets.all(8), child: Text(detail)),
      ],
    ),
  ),
);

Future<T?> chooseAction<T>(
  BuildContext context, {
  required String title,
  required String detail,
  required List<(T, String)> actions,
  bool destructive = false,
}) => prism.showFloatingDialog<T>(
  context: context,
  child: Builder(
    builder: (dialog) => prism.AlertDialog(
      title: title,
      child: Text(detail, textAlign: TextAlign.center),
      destructive: destructive,
      actions: [
        for (final (value, label) in actions)
          prism.TextButton(
            onPressed: () => Navigator.of(dialog).pop(value),
            child: Text(label),
          ),
      ],
    ),
  ),
);

Future<String?> chooseDay(BuildContext context, String day) {
  FocusScope.of(context).unfocus();
  var selected = DateTime.parse(day);
  final color = prism.Theme.of(context).colorScheme;
  return Navigator.of(context).push(
    editorRoute<String>(
      context,
      (page) => EditorPage(
        title: '日期',
        label: '确定',
        submit: () => Navigator.of(page).pop(dateKey(selected)),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: material.Theme(
                data: material.ThemeData(
                  colorScheme: material.ColorScheme.fromSeed(
                    seedColor: color.primary,
                    brightness: color.brightness,
                  ),
                ),
                child: material.Material(
                  type: material.MaterialType.transparency,
                  child: material.CalendarDatePicker(
                    initialDate: selected,
                    firstDate: DateTime(1),
                    lastDate: DateTime(9999, 12, 31),
                    onDateChanged: (date) => selected = date,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
