import 'dart:async';

import 'package:flutter/material.dart';

import '../theme.dart';
import 'tokens.dart';

/// v4-ui: reusable MotionAI widgets built on the design tokens.
///
/// Everything here is self-contained (no editor state), so screens can adopt
/// them one at a time: [MButton], [MPanel], [MTabs], [MTooltip], [MSlider],
/// [MChip], [MKbd], [MEmptyState] and [MToast].

// ---------------------------------------------------------------- tooltip

/// A tooltip with an optional keyboard shortcut hint, e.g. "Split  S".
class MTooltip extends StatelessWidget {
  final String message;
  final String? shortcut;
  final Widget child;
  final bool preferBelow;
  const MTooltip({super.key, required this.message, required this.child, this.shortcut, this.preferBelow = true});

  @override
  Widget build(BuildContext context) {
    final keys = shortcut;
    return Tooltip(
      preferBelow: preferBelow,
      richMessage: TextSpan(
        style: const TextStyle(fontFamily: MA.fontFamily, fontSize: 11.5, color: MA.text),
        children: [
          TextSpan(text: message),
          if (keys != null && keys.isNotEmpty)
            TextSpan(text: '   $keys', style: const TextStyle(color: MA.accentHi, fontWeight: FontWeight.w700)),
        ],
      ),
      child: child,
    );
  }
}

// ----------------------------------------------------------------- keycap

/// A keycap chip for shortcut hints ("Ctrl+K").
class MKbd extends StatelessWidget {
  final String keys;
  const MKbd(this.keys, {super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: MA.surface3,
        borderRadius: BorderRadius.circular(MRadius.xs),
        border: Border.all(color: MA.strokeHi),
      ),
      child: Text(keys, style: MType.key),
    );
  }
}

// ----------------------------------------------------------------- button

enum MButtonKind { primary, ghost, icon }

/// The app button. `primary` = the one gold action of a view, `ghost` =
/// everything else, `icon` = square icon-only button (toolbars).
class MButton extends StatefulWidget {
  final String? label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final MButtonKind kind;
  final String? tooltip;
  final String? shortcut;

  /// Toggled-on look (ghost and icon kinds).
  final bool selected;

  /// Smaller height for dense toolbars.
  final bool dense;

  const MButton({
    super.key,
    this.label,
    this.icon,
    this.onPressed,
    this.kind = MButtonKind.ghost,
    this.tooltip,
    this.shortcut,
    this.selected = false,
    this.dense = false,
  });

  const MButton.primary({super.key, required String this.label, this.icon, this.onPressed, this.tooltip, this.shortcut, this.dense = false})
      : kind = MButtonKind.primary,
        selected = false;

  const MButton.ghost({super.key, required String this.label, this.icon, this.onPressed, this.tooltip, this.shortcut, this.selected = false, this.dense = false})
      : kind = MButtonKind.ghost;

  const MButton.icon({super.key, required IconData this.icon, this.onPressed, this.tooltip, this.shortcut, this.selected = false, this.dense = false})
      : kind = MButtonKind.icon,
        label = null;

  @override
  State<MButton> createState() => _MButtonState();
}

class _MButtonState extends State<MButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final primary = widget.kind == MButtonKind.primary;
    final iconOnly = widget.kind == MButtonKind.icon || widget.label == null;
    final double h = widget.dense ? 28.0 : 34.0;
    final hot = _hover && enabled;

    final Color fg = primary ? MA.onAccent : (widget.selected ? MA.accentHi : (iconOnly && !hot ? MA.textDim : MA.text));
    final Color bg = widget.selected ? MA.accent.withValues(alpha: 0.16) : (hot ? MA.surface3 : (iconOnly ? Colors.transparent : MA.surface2));
    final Color line = widget.selected ? MA.accent.withValues(alpha: 0.5) : (iconOnly ? Colors.transparent : (hot ? MA.strokeHi : MA.stroke));
    final radius = BorderRadius.circular(MRadius.md);

    final label = widget.label;
    final icon = widget.icon;
    final content = Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
      if (icon != null) Icon(icon, size: widget.dense ? 16.0 : 18.0, color: fg),
      if (icon != null && !iconOnly) const SizedBox(width: 6),
      if (!iconOnly && label != null)
        Text(label, style: TextStyle(fontFamily: MA.fontFamily, fontSize: 12.5, fontWeight: primary ? FontWeight.w800 : FontWeight.w600, color: fg, letterSpacing: 0.2)),
    ]);

    Widget core = AnimatedContainer(
      duration: MMotion.fast,
      curve: MMotion.standard,
      height: h,
      width: iconOnly ? h : null,
      decoration: BoxDecoration(
        gradient: primary ? MA.gradient : null,
        color: primary ? null : bg,
        borderRadius: radius,
        border: primary ? null : Border.all(color: line),
        boxShadow: primary && hot ? MShadow.gold : MShadow.none,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: radius,
          onTap: widget.onPressed,
          onHover: (v) {
            if (v != _hover) setState(() => _hover = v);
          },
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: iconOnly ? 0.0 : (widget.dense ? 10.0 : 14.0)),
            child: Center(widthFactor: 1, child: content),
          ),
        ),
      ),
    );
    if (!enabled) core = Opacity(opacity: 0.45, child: core);
    final tip = widget.tooltip;
    if (tip != null) core = MTooltip(message: tip, shortcut: widget.shortcut, child: core);
    return core;
  }
}

// ------------------------------------------------------------------ panel

/// A titled panel on an elevation-1 surface. With [collapsible] the header
/// folds the body away. With [expand] the body fills the remaining height
/// (use inside a bounded parent, e.g. a side column).
class MPanel extends StatefulWidget {
  final String title;
  final Widget child;
  final IconData? icon;
  final List<Widget> actions;
  final bool collapsible;
  final bool initiallyCollapsed;
  final bool expand;
  final EdgeInsetsGeometry padding;
  final ValueChanged<bool>? onCollapsedChanged;

  const MPanel({
    super.key,
    required this.title,
    required this.child,
    this.icon,
    this.actions = const [],
    this.collapsible = false,
    this.initiallyCollapsed = false,
    this.expand = false,
    this.padding = const EdgeInsets.fromLTRB(MSpace.md, 0, MSpace.md, MSpace.md),
    this.onCollapsedChanged,
  });

  @override
  State<MPanel> createState() => _MPanelState();
}

class _MPanelState extends State<MPanel> {
  late bool _collapsed = widget.collapsible && widget.initiallyCollapsed;

  void _toggle() {
    setState(() => _collapsed = !_collapsed);
    widget.onCollapsedChanged?.call(_collapsed);
  }

  @override
  Widget build(BuildContext context) {
    final icon = widget.icon;
    final header = Padding(
      padding: const EdgeInsets.fromLTRB(MSpace.md, MSpace.sm, MSpace.xs, MSpace.sm),
      child: Row(children: [
        if (icon != null) ...[Icon(icon, size: 15, color: MA.accent), const SizedBox(width: MSpace.sm)],
        Expanded(child: Text(widget.title.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis, style: MType.overline)),
        ...widget.actions,
        if (widget.collapsible)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: MSpace.xs),
            child: AnimatedRotation(
              turns: _collapsed ? -0.25 : 0,
              duration: MMotion.base,
              curve: MMotion.standard,
              child: const Icon(Icons.expand_more_rounded, size: 18, color: MA.textDim),
            ),
          )
        else
          const SizedBox(width: MSpace.sm, height: 18),
      ]),
    );
    final body = Padding(padding: widget.padding, child: widget.child);
    return Container(
      decoration: MA.panel(radius: MRadius.lg),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: widget.expand && !_collapsed ? MainAxisSize.max : MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            type: MaterialType.transparency,
            child: InkWell(onTap: widget.collapsible ? _toggle : null, child: header),
          ),
          if (widget.expand && !_collapsed) Expanded(child: body),
          if (!widget.expand)
            AnimatedSize(
              duration: MMotion.base,
              curve: MMotion.standard,
              alignment: Alignment.topCenter,
              child: _collapsed ? const SizedBox(width: double.infinity) : body,
            ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------- tabs

/// A compact segmented tab strip (the selected tab is a raised chip with a
/// champagne hairline).
class MTabs extends StatelessWidget {
  final List<String> tabs;
  final List<IconData>? icons;
  final int index;
  final ValueChanged<int> onChanged;
  const MTabs({super.key, required this.tabs, required this.index, required this.onChanged, this.icons});

  @override
  Widget build(BuildContext context) {
    final ic = icons;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: MA.surface2, borderRadius: BorderRadius.circular(MRadius.md), border: Border.all(color: MA.stroke)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        for (int i = 0; i < tabs.length; i++)
          _MTab(
            label: tabs[i],
            icon: ic != null && i < ic.length ? ic[i] : null,
            selected: i == index,
            onTap: () => onChanged(i),
          ),
      ]),
    );
  }
}

class _MTab extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool selected;
  final VoidCallback onTap;
  const _MTab({required this.label, required this.selected, required this.onTap, this.icon});

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(MRadius.sm + 1);
    final ic = icon;
    return AnimatedContainer(
      duration: MMotion.fast,
      curve: MMotion.standard,
      decoration: BoxDecoration(
        color: selected ? MA.surface4 : Colors.transparent,
        borderRadius: radius,
        border: Border.all(color: selected ? MA.accent.withValues(alpha: 0.45) : Colors.transparent),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: MSpace.md, vertical: 6),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (ic != null) ...[Icon(ic, size: 15, color: selected ? MA.accentHi : MA.textDim), const SizedBox(width: 6)],
              Text(
                label,
                style: TextStyle(
                  fontFamily: MA.fontFamily,
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? MA.text : MA.textDim,
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

// ----------------------------------------------------------------- slider

/// A labelled slider with a tabular value read-out.
class MSlider extends StatelessWidget {
  final String? label;
  final double value;
  final double min;
  final double max;
  final int? divisions;
  final ValueChanged<double>? onChanged;
  final ValueChanged<double>? onChangeStart;
  final ValueChanged<double>? onChangeEnd;

  /// Formats the read-out (default: one decimal, or none for whole numbers).
  final String Function(double value)? format;

  const MSlider({
    super.key,
    required this.value,
    required this.onChanged,
    this.label,
    this.min = 0,
    this.max = 1,
    this.divisions,
    this.onChangeStart,
    this.onChangeEnd,
    this.format,
  });

  @override
  Widget build(BuildContext context) {
    final double hi = max > min ? max : min + 1;
    final double v = value.clamp(min, hi).toDouble();
    final f = format;
    final text = f != null ? f(v) : (v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(1));
    final l = label;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        if (l != null) Expanded(child: Text(l, maxLines: 1, overflow: TextOverflow.ellipsis, style: MType.caption)) else const Spacer(),
        Text(text, style: MType.value),
      ]),
      SizedBox(
        height: 26,
        child: Slider(
          value: v,
          min: min,
          max: hi,
          divisions: divisions,
          onChanged: onChanged,
          onChangeStart: onChangeStart,
          onChangeEnd: onChangeEnd,
        ),
      ),
    ]);
  }
}

// ------------------------------------------------------------------- chip

/// A small pill: a filter, a tag or a status. [color] tints the dot / icon.
class MChip extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool selected;
  final VoidCallback? onTap;
  final Color? color;
  const MChip({super.key, required this.label, this.icon, this.selected = false, this.onTap, this.color});

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(MRadius.pill);
    final tint = color ?? (selected ? MA.accentHi : MA.textDim);
    final ic = icon;
    return AnimatedContainer(
      duration: MMotion.fast,
      curve: MMotion.standard,
      decoration: BoxDecoration(
        color: selected ? MA.accent.withValues(alpha: 0.16) : MA.surface2,
        borderRadius: radius,
        border: Border.all(color: selected ? MA.accent.withValues(alpha: 0.5) : MA.stroke),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (ic != null)
                Icon(ic, size: 14, color: tint)
              else if (color != null)
                Container(width: 7, height: 7, decoration: BoxDecoration(color: tint, shape: BoxShape.circle)),
              if (ic != null || color != null) const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontFamily: MA.fontFamily,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: selected ? MA.accentHi : MA.text,
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------ empty state

/// What a panel shows when it has nothing to show: an icon, one line that
/// says why, one line that says what to do, and (optionally) the action.
class MEmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final String? shortcut;

  /// Smaller icon and tighter spacing for narrow side panels.
  final bool compact;

  const MEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.actionLabel,
    this.onAction,
    this.shortcut,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final double ring = compact ? 40.0 : 56.0;
    final msg = message;
    final action = actionLabel;
    final keys = shortcut;
    return Center(
      child: Padding(
        padding: EdgeInsets.all(compact ? MSpace.md : MSpace.xl),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: ring,
            height: ring,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: MA.accent.withValues(alpha: 0.08),
              border: Border.all(color: MA.accent.withValues(alpha: 0.28)),
            ),
            child: Icon(icon, size: compact ? 20.0 : 26.0, color: MA.accent),
          ),
          SizedBox(height: compact ? MSpace.sm : MSpace.md),
          Text(title, textAlign: TextAlign.center, style: compact ? MType.label : MType.heading),
          if (msg != null) ...[
            const SizedBox(height: MSpace.xs),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Text(msg, textAlign: TextAlign.center, style: compact ? MType.caption : MType.bodyDim),
            ),
          ],
          if (keys != null && keys.isNotEmpty) ...[
            const SizedBox(height: MSpace.sm),
            MKbd(keys),
          ],
          if (action != null) ...[
            SizedBox(height: compact ? MSpace.sm : MSpace.lg),
            MButton.primary(label: action, onPressed: onAction, dense: compact),
          ],
        ]),
      ),
    );
  }
}

// ------------------------------------------------------------------ toast

enum MToastKind { info, success, warning, error }

/// A short message that floats above the bottom edge and leaves by itself.
/// One toast at a time: a new one replaces the old one.
class MToast {
  static OverlayEntry? _entry;
  static Timer? _timer;

  static void show(
    BuildContext context,
    String message, {
    MToastKind kind = MToastKind.info,
    Duration duration = const Duration(milliseconds: 2600),
  }) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    dismiss();
    final entry = OverlayEntry(builder: (_) => _MToastView(message: message, kind: kind));
    _entry = entry;
    overlay.insert(entry);
    _timer = Timer(duration, dismiss);
  }

  /// Removes the toast on screen, if any.
  static void dismiss() {
    _timer?.cancel();
    _timer = null;
    final e = _entry;
    _entry = null;
    if (e != null && e.mounted) e.remove();
  }
}

class _MToastView extends StatelessWidget {
  final String message;
  final MToastKind kind;
  const _MToastView({required this.message, required this.kind});

  @override
  Widget build(BuildContext context) {
    final (IconData icon, Color tint) = switch (kind) {
      MToastKind.info => (Icons.info_outline_rounded, MA.info),
      MToastKind.success => (Icons.check_circle_outline_rounded, MA.success),
      MToastKind.warning => (Icons.warning_amber_rounded, MA.warning),
      MToastKind.error => (Icons.error_outline_rounded, MA.danger),
    };
    return Positioned(
      left: MSpace.lg,
      right: MSpace.lg,
      bottom: 44,
      child: IgnorePointer(
        child: Center(
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0, end: 1),
            duration: MMotion.base,
            curve: MMotion.standard,
            builder: (_, t, child) => Opacity(
              opacity: t,
              child: Transform.translate(offset: Offset(0, (1 - t) * 8), child: child),
            ),
            child: Material(
              type: MaterialType.transparency,
              child: Container(
                constraints: const BoxConstraints(maxWidth: 520),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: MA.surface4,
                  borderRadius: BorderRadius.circular(MRadius.md),
                  border: Border.all(color: MA.strokeHi),
                  boxShadow: MShadow.high,
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(icon, size: 17, color: tint),
                  const SizedBox(width: MSpace.sm),
                  Flexible(child: Text(message, maxLines: 3, overflow: TextOverflow.ellipsis, style: MType.body)),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
