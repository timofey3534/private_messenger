import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../services/preset_service.dart';
import '../theme/preset.dart';
import '../widgets/glass/glass_card.dart';
import 'auth_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with TickerProviderStateMixin {
  late final AnimationController _rotCtrl = AnimationController(vsync: this, duration: const Duration(seconds: 3))..repeat();
  late final AnimationController _scaleCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..forward();
  late final AnimationController _fadeCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 800))..forward();
  late final Animation<double> _scale = CurvedAnimation(parent: _scaleCtrl, curve: Curves.elasticOut);
  late final Animation<double> _fade = CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeIn);

  @override
  void initState() {
    super.initState();
    Timer(const Duration(seconds: 2), () {
      if (!mounted) return;
      Navigator.pushReplacement(context, PageRouteBuilder(
        pageBuilder: (_, __, ___) => const AuthScreen(),
        transitionDuration: const Duration(milliseconds: 600),
        transitionsBuilder: (_, a, __, c) => FadeTransition(opacity: a, child: c),
      ));
    });
  }

  @override
  void dispose() {
    _rotCtrl.dispose();
    _scaleCtrl.dispose();
    _fadeCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<GlassPreset>(
      valueListenable: PresetService().current,
      builder: (context, preset, _) {
        final isWide = MediaQuery.of(context).size.width >= 700;
        return Scaffold(
          body: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [preset.backgroundTop, preset.backgroundBottom, preset.primary.withOpacity(0.6)],
              ),
            ),
            child: Center(
              child: FadeTransition(
                opacity: _fade,
                child: isWide ? _buildWide(preset) : _buildNarrow(preset),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildNarrow(GlassPreset p) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _logo(p),
          const SizedBox(height: 32),
          Text('Private Messenger', style: TextStyle(color: p.textPrimary, fontSize: 32, fontWeight: FontWeight.w800, letterSpacing: 0.5)),
          const SizedBox(height: 12),
          GlassCard(blur: p.blur, radius: 16, opacity: 0.12, surface: Colors.white, borderColor: p.primary, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8), child: Text('E2E • Liquid Glass • 120Hz', style: TextStyle(color: p.textPrimary.withOpacity(0.85), fontSize: 13, fontWeight: FontWeight.w600)))),
        ],
      ),
    );
  }

  Widget _buildWide(GlassPreset p) {
    return GlassCard(
      blur: p.blur,
      radius: 28,
      opacity: 0.10,
      surface: Colors.white,
      borderColor: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 48, vertical: 36),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _logo(p),
          const SizedBox(width: 36),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Private Messenger', style: TextStyle(color: p.textPrimary, fontSize: 36, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Text('Secure E2E Encrypted Chat', style: TextStyle(color: p.textPrimary.withOpacity(0.7), fontSize: 14)),
              const SizedBox(height: 12),
              Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), decoration: BoxDecoration(color: p.primary.withOpacity(0.9), borderRadius: BorderRadius.circular(20)), child: const Text('Quantum-Safe • Liquid Glass', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700))),
            ],
          ),
        ],
      ),
    );
  }

  Widget _logo(GlassPreset p) {
    return ScaleTransition(
      scale: _scale,
      child: RotationTransition(
        turns: Tween(begin: 0.0, end: 0.08).animate(CurvedAnimation(parent: _rotCtrl, curve: Curves.easeInOut)),
        child: Container(
          width: 110,
          height: 110,
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [p.primary, p.secondary], begin: Alignment.topLeft, end: Alignment.bottomRight),
            borderRadius: BorderRadius.circular(28),
            boxShadow: [BoxShadow(color: p.primary.withOpacity(0.4), blurRadius: 24, offset: const Offset(0, 12))],
          ),
          child: const Icon(Icons.shield_rounded, size: 56, color: Colors.white),
        ),
      ),
    );
  }
}
