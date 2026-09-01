import 'dart:ui';
import 'package:flutter/material.dart';
import '../../services/preset_service.dart';

/// Liquid Glass card — optimized for 120hz.
/// Uses RepaintBoundary + BackdropFilter only when blur>0 and performanceMode != performance.
class GlassCard extends StatelessWidget {
  final Widget child;
  final double blur;
  final double radius;
  final double opacity;
  final Color surface;
  final Color borderColor;
  final bool glassBorder;
  final bool shadows;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final VoidCallback? onTap;

  const GlassCard({
    super.key,
    required this.child,
    required this.blur,
    required this.radius,
    required this.opacity,
    required this.surface,
    required this.borderColor,
    this.glassBorder = true,
    this.shadows = true,
    this.padding,
    this.margin,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveBlur = PresetService().isHighPerf ? 0.0 : blur;
    final borderRadius = BorderRadius.circular(radius);
    final decorated = Container(
      decoration: BoxDecoration(
        color: surface.withOpacity(opacity),
        borderRadius: borderRadius,
        border: glassBorder ? Border.all(color: borderColor.withOpacity(0.12), width: 1) : null,
        boxShadow: shadows && !PresetService().isHighPerf
            ? [
                BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 16, offset: const Offset(0, 8)),
                BoxShadow(color: borderColor.withOpacity(0.08), blurRadius: 24, offset: const Offset(0, 12)),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: effectiveBlur > 0
            ? BackdropFilter(
                filter: ImageFilter.blur(sigmaX: effectiveBlur, sigmaY: effectiveBlur),
                child: Container(padding: padding, child: child),
              )
            : Container(padding: padding, child: child),
      ),
    );

    final withTap = onTap != null
        ? Material(
            color: Colors.transparent,
            child: InkWell(onTap: onTap, borderRadius: borderRadius, child: decorated),
          )
        : decorated;

    // RepaintBoundary isolates blur repaints — crucial for 120hz list
    return RepaintBoundary(
      child: Container(margin: margin, child: withTap),
    );
  }
}

/// Glass app bar
class GlassAppBar extends StatelessWidget implements PreferredSizeWidget {
  final Widget? title;
  final List<Widget>? actions;
  final Widget? leading;
  final double blur;
  final double opacity;
  final Color surface;

  const GlassAppBar({super.key, this.title, this.actions, this.leading, this.blur = 20, this.opacity = 0.6, required this.surface});

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: AppBar(
            backgroundColor: surface.withOpacity(opacity),
            elevation: 0,
            scrolledUnderElevation: 0,
            title: title,
            leading: leading,
            actions: actions,
          ),
        ),
      ),
    );
  }
}

/// Glass message bubble — liquid
class GlassBubble extends StatelessWidget {
  final Widget child;
  final bool isMe;
  final Color primary;
  final double blur;
  final double radius;
  final double opacity;

  const GlassBubble({super.key, required this.child, required this.isMe, required this.primary, this.blur = 16, this.radius = 20, this.opacity = 0.9});

  @override
  Widget build(BuildContext context) {
    final bg = isMe ? primary.withOpacity(opacity) : Colors.white.withOpacity(0.12);
    final border = isMe ? Colors.white.withOpacity(0.2) : Colors.white.withOpacity(0.08);
    return RepaintBoundary(
      child: Container(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(radius),
            topRight: Radius.circular(radius),
            bottomLeft: Radius.circular(isMe ? radius : 4),
            bottomRight: Radius.circular(isMe ? 4 : radius),
          ),
          border: Border.all(color: border, width: 1),
          boxShadow: isMe ? [BoxShadow(color: primary.withOpacity(0.3), blurRadius: 12, offset: const Offset(0, 4))] : null,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(radius),
            topRight: Radius.circular(radius),
            bottomLeft: Radius.circular(isMe ? radius : 4),
            bottomRight: Radius.circular(isMe ? 4 : radius),
          ),
          child: BackdropFilter(filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur), child: child),
        ),
      ),
    );
  }
}
