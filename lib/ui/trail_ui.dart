import 'package:flutter/material.dart';

/// Shared field UI: high contrast, tactile edges and no rounded-card look.
class TrailColors {
  static const ink = Color(0xFF101713);
  static const surface = Color(0xFF17221C);
  static const moss = Color(0xFF7EA06A);
  static const lime = Color(0xFFC9F36B);
  static const mist = Color(0xFFEAF1E4);
  static const sand = Color(0xFFD9C6A2);
  static const danger = Color(0xFFFF684D);
  static const line = Color(0xFF385044);
}

class TrailCutClipper extends CustomClipper<Path> {
  const TrailCutClipper({this.cut = 18});
  final double cut;

  @override
  Path getClip(Size size) => Path()
    ..moveTo(0, 0)
    ..lineTo(size.width - cut, 0)
    ..lineTo(size.width, cut)
    ..lineTo(size.width, size.height)
    ..lineTo(cut, size.height)
    ..lineTo(0, size.height - cut)
    ..close();

  @override
  bool shouldReclip(TrailCutClipper oldClipper) => oldClipper.cut != cut;
}

class TrailPanel extends StatelessWidget {
  const TrailPanel({
    super.key,
    required this.child,
    this.color = TrailColors.surface,
    this.borderColor = TrailColors.line,
    this.padding = const EdgeInsets.all(18),
  });

  final Widget child;
  final Color color;
  final Color borderColor;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return ClipPath(
      clipper: const TrailCutClipper(),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color,
          border: Border.all(color: borderColor),
        ),
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

class TrailTapPanel extends StatelessWidget {
  const TrailTapPanel({
    super.key,
    required this.child,
    required this.onTap,
    this.color = TrailColors.surface,
    this.borderColor = TrailColors.line,
  });

  final Widget child;
  final VoidCallback onTap;
  final Color color;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    return ClipPath(
      clipper: const TrailCutClipper(),
      child: Material(
        color: color,
        child: InkWell(
          onTap: onTap,
          splashColor: TrailColors.lime.withValues(alpha: .14),
          highlightColor: Colors.transparent,
          child: DecoratedBox(
            decoration: BoxDecoration(border: Border.all(color: borderColor)),
            child: child,
          ),
        ),
      ),
    );
  }
}

class TrailSectionLabel extends StatelessWidget {
  const TrailSectionLabel(this.label, {super.key, this.icon});
  final String label;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      if (icon != null) ...[
        Icon(icon, size: 15, color: TrailColors.lime),
        const SizedBox(width: 8),
      ],
      Text(label.toUpperCase(), style: Theme.of(context).textTheme.labelLarge),
    ],
  );
}
