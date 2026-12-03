import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_strings.dart';
import 'game_theme.dart';

/// A full-screen page. Content runs edge to edge; [SafeArea] keeps it clear
/// of the status bar, and the bottom slab pads itself with [bottomInset].
class SlabSurface extends StatelessWidget {
  const SlabSurface({
    super.key,
    required this.background,
    required this.child,
    this.overlay = SystemUiOverlayStyle.light,
  });

  final Color background;
  final SystemUiOverlayStyle overlay;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: overlay,
        child: Scaffold(
          backgroundColor: background,
          body: SafeArea(bottom: false, child: child),
        ),
      );
}

/// Space for the home indicator under the bottom slab.
double bottomInset(BuildContext context) =>
    max(16, MediaQuery.paddingOf(context).bottom);

/// Uppercase Anton, the voice of every headline and slab.
class Display extends StatelessWidget {
  const Display(
    this.text, {
    super.key,
    required this.size,
    this.color = SlabColors.text,
    this.textAlign,
    this.maxLines,
    this.strike = false,
  });

  final String text;
  final double size;
  final Color color;
  final TextAlign? textAlign;
  final int? maxLines;
  final bool strike;

  @override
  Widget build(BuildContext context) => Text(
        text.toUpperCase(),
        textAlign: textAlign,
        maxLines: maxLines,
        overflow: maxLines == null ? null : TextOverflow.ellipsis,
        style: SlabText.display.copyWith(
          fontSize: size,
          color: color,
          decoration: strike ? TextDecoration.lineThrough : null,
          decorationThickness: 3,
        ),
      );
}

/// A small uppercase label.
class Label extends StatelessWidget {
  const Label(this.text, {super.key, this.color = SlabColors.muted});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Text(
        text.toUpperCase(),
        style: SlabText.label.copyWith(color: color),
      );
}

/// Round info on the left, then settings and leave.
class TopRow extends StatelessWidget {
  const TopRow({
    super.key,
    required this.label,
    required this.strings,
    required this.onSettings,
    this.onLeave,
    this.color = SlabColors.text,
    this.chip,
    this.leaveLabel = 'Leave game',
  });

  final String label;
  final AppStrings strings;
  final VoidCallback onSettings;
  final VoidCallback? onLeave;
  final Color color;
  final Widget? chip;
  final String leaveLabel;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(left: 20, right: 4),
        child: Row(
          children: [
            Expanded(child: Label(label, color: color)),
            if (chip != null) chip!,
            IconButton(
              icon: const Icon(Icons.settings_outlined),
              color: color,
              tooltip: strings('Settings'),
              onPressed: onSettings,
            ),
            if (onLeave != null)
              IconButton(
                icon: const Icon(Icons.close_rounded),
                color: color,
                tooltip: strings(leaveLabel),
                onPressed: onLeave,
              ),
          ],
        ),
      );
}

/// Black tag on a coloured slab.
class Tag extends StatelessWidget {
  const Tag(
    this.text, {
    super.key,
    this.background = SlabColors.ink,
    this.foreground = SlabColors.text,
  });

  final String text;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(
          text.toUpperCase(),
          style: SlabText.label.copyWith(color: foreground),
        ),
      );
}

/// A full-width block that is the button: [caption] on top, a huge [label]
/// underneath.
class SlabButton extends StatelessWidget {
  const SlabButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.caption,
    this.color = SlabColors.hot,
    this.foreground = SlabColors.ink,
    this.size = 72,
    this.height,
    this.alignment = Alignment.bottomLeft,
    this.padBottom = false,
  });

  final String label;
  final String? caption;
  final VoidCallback? onPressed;
  final Color color;
  final Color foreground;
  final double size;
  final double? height;
  final Alignment alignment;

  /// Whether this slab sits on the bottom edge and must clear the home
  /// indicator.
  final bool padBottom;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final fg = enabled ? foreground : SlabColors.faint;
    return SizedBox(
      height: height,
      width: double.infinity,
      child: FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: color,
          foregroundColor: foreground,
          disabledBackgroundColor: SlabColors.raised,
          disabledForegroundColor: SlabColors.faint,
          shape: const RoundedRectangleBorder(),
          alignment: alignment,
          padding: EdgeInsets.fromLTRB(
            20,
            16,
            20,
            padBottom ? bottomInset(context) : 16,
          ),
        ),
        onPressed: onPressed,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (caption != null) Label(caption!, color: fg),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Display(label, size: size, color: fg),
            ),
          ],
        ),
      ),
    );
  }
}

/// Everyone in seat order as a row of coloured cells along the bottom edge.
class PlayerStrip extends StatelessWidget {
  const PlayerStrip({
    super.key,
    required this.roster,
    required this.out,
    required this.strings,
    this.holder,
    this.local,
  });

  final List<String> roster;
  final List<String> out;
  final AppStrings strings;
  final String? holder;
  final String? local;

  @override
  Widget build(BuildContext context) {
    final inset = bottomInset(context);
    return SizedBox(
      height: 64 + inset,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final name in roster)
            if (out.contains(name))
              Container(
                width: 44,
                color: SlabColors.surface,
                padding: EdgeInsets.only(bottom: inset),
                alignment: Alignment.center,
                child: Display(
                  name.characters.first,
                  size: 18,
                  color: SlabColors.faint,
                  strike: true,
                ),
              )
            else
              Expanded(
                child: Container(
                  padding: EdgeInsets.only(bottom: inset),
                  decoration: BoxDecoration(
                    color: name == holder
                        ? SlabColors.ink
                        : SlabColors.player(roster, name),
                    border: name == local
                        ? const Border(
                            bottom: BorderSide(color: SlabColors.ink, width: 6),
                          )
                        : null,
                  ),
                  alignment: Alignment.center,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Display(
                        name == local ? strings('you') : _short(name),
                        size: 22,
                        color: name == holder
                            ? SlabColors.player(roster, name)
                            : SlabColors.ink,
                      ),
                    ),
                  ),
                ),
              ),
        ],
      ),
    );
  }

  static String _short(String name) {
    final letters = name.characters;
    return letters.length <= 4 ? name : letters.take(3).toString();
  }
}

/// Diagonal stripes for a slab that is locked for a moment.
class Stripes extends CustomPainter {
  const Stripes(this.color, this.dark);

  final Color color;
  final Color dark;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = color);
    final paint = Paint()
      ..color = dark
      ..strokeWidth = 16;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    for (var x = -size.height; x < size.width + size.height; x += 32) {
      canvas.drawLine(
        Offset(x, size.height),
        Offset(x + size.height, 0),
        paint,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(Stripes old) => old.color != color || old.dark != dark;
}

/// A round bomb with a lit fuse.
class BombPainter extends CustomPainter {
  const BombPainter(
      {required this.body, this.spark = SlabColors.text, this.ring = false});

  final Color body;
  final Color spark;
  final bool ring;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 120);
    final fill = Paint()..color = body;
    if (ring) {
      canvas.drawCircle(
        const Offset(56, 68),
        50,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..color = body.withValues(alpha: 0.3),
      );
    }
    canvas.drawCircle(const Offset(56, 68), 38, fill);
    canvas.drawPath(
      Path()
        ..moveTo(78, 34)
        ..quadraticBezierTo(86, 16, 106, 18),
      Paint()
        ..color = body
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(const Offset(108, 16), 8, Paint()..color = spark);
  }

  @override
  bool shouldRepaint(BombPainter old) =>
      old.body != body || old.spark != spark || old.ring != ring;
}

class ErrorBanner extends StatelessWidget {
  const ErrorBanner({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        color: SlabColors.errorSurface,
        child: Text(
          message,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: SlabColors.error,
          ),
        ),
      );
}
