import 'package:flutter/material.dart';
import '../../theme/preset.dart';
import '../../services/preset_service.dart';
import 'glass_card.dart';

class PresetShareBubble extends StatelessWidget {
  final GlassPreset preset;
  final bool isMe;
  final VoidCallback onApply;

  const PresetShareBubble({super.key, required this.preset, required this.isMe, required this.onApply});

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      blur: 16,
      radius: 20,
      opacity: 0.12,
      surface: Colors.white,
      borderColor: preset.primary,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(width: 32, height: 32, decoration: BoxDecoration(color: preset.primary, shape: BoxShape.circle, border: Border.all(color: Colors.white24)), child: Icon(Icons.palette, color: Colors.white, size: 18)),
              const SizedBox(width: 8),
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(preset.name, style: TextStyle(color: preset.textPrimary, fontWeight: FontWeight.w700, fontSize: 14)),
                Text('by ${preset.author}', style: TextStyle(color: preset.textPrimary.withOpacity(0.7), fontSize: 11)),
              ]),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            height: 56,
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: [preset.backgroundTop, preset.backgroundBottom], begin: Alignment.topLeft, end: Alignment.bottomRight),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white12),
            ),
            child: Row(children: [
              Expanded(child: Container(margin: const EdgeInsets.all(8), decoration: BoxDecoration(color: preset.surface.withOpacity(preset.opacity), borderRadius: BorderRadius.circular(8)))),
              Expanded(child: Container(margin: const EdgeInsets.all(8), decoration: BoxDecoration(color: preset.primary.withOpacity(0.8), borderRadius: BorderRadius.circular(8)))),
            ]),
          ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: Text('blur ${preset.blur.toInt()} • radius ${preset.radius.toInt()} • ${preset.brightness == Brightness.dark ? 'dark' : 'light'}', style: TextStyle(color: preset.textPrimary.withOpacity(0.7), fontSize: 11))),
            const SizedBox(width: 8),
            ElevatedButton(
              onPressed: onApply,
              style: ElevatedButton.styleFrom(backgroundColor: preset.primary, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
              child: const Text('Применить', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
            ),
          ]),
        ],
      ),
    );
  }
}
