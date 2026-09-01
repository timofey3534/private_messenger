import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/preset.dart';
import '../services/preset_service.dart';
import '../services/storage_service.dart';
import '../services/websocket_service.dart';
import '../widgets/glass/glass_card.dart';
import '../widgets/glass/preset_bubble.dart';
import '../widgets/glass/glass_color_picker.dart';

class PresetEditorScreen extends StatefulWidget {
  final GlassPreset initial;
  const PresetEditorScreen({super.key, required this.initial});

  @override
  State<PresetEditorScreen> createState() => _PresetEditorScreenState();
}

class _PresetEditorScreenState extends State<PresetEditorScreen> {
  late GlassPreset preset;
  final presetService = PresetService();
  final storage = StorageService();

  @override
  void initState() {
    super.initState();
    preset = widget.initial;
  }

  @override
  Widget build(BuildContext context) {
    final perf = presetService.perfMode.value;
    return Scaffold(
      backgroundColor: preset.backgroundBottom,
      appBar: AppBar(
        backgroundColor: preset.surface.withOpacity(0.6),
        title: Text('Редактор: ${preset.name}', style: TextStyle(color: preset.textPrimary)),
        actions: [
          IconButton(icon: const Icon(Icons.share), onPressed: _sharePreset, tooltip: 'Поделиться в чате'),
          IconButton(icon: const Icon(Icons.save), onPressed: _save),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Preview — no fixed height, avoids overflow on narrow screens
          GlassCard(blur: preset.blur, radius: preset.radius, opacity: preset.opacity, surface: preset.surface, borderColor: preset.primary, child: Padding(padding: const EdgeInsets.all(12), child: PresetShareBubble(preset: preset, isMe: true, onApply: () {}))),
          const SizedBox(height: 16),
          _section('Цвета'),
          _colorPicker('Primary', preset.primary, (c) => setState(() => preset = preset.copyWith(primary: c))),
          _colorPicker('Secondary', preset.secondary, (c) => setState(() => preset = preset.copyWith(secondary: c))),
          _colorPicker('Фон верх', preset.backgroundTop, (c) => setState(() => preset = preset.copyWith(backgroundTop: c))),
          _colorPicker('Фон низ', preset.backgroundBottom, (c) => setState(() => preset = preset.copyWith(backgroundBottom: c))),
          _section('Glass'),
          _slider('Blur', preset.blur, 0, 30, (v) => setState(() => preset = preset.copyWith(blur: v))),
          _slider('Radius', preset.radius, 8, 32, (v) => setState(() => preset = preset.copyWith(radius: v))),
          _slider('Opacity', preset.opacity, 0.05, 0.9, (v) => setState(() => preset = preset.copyWith(opacity: v))),
          _slider('Saturation', preset.saturation, 0.5, 2.0, (v) => setState(() => preset = preset.copyWith(saturation: v))),
          _section('Типографика'),
          _slider('Density', preset.density, 0.8, 1.3, (v) => setState(() => preset = preset.copyWith(density: v))),
          _section('Эффекты'),
          SwitchListTile(title: Text('Тени', style: TextStyle(color: preset.textPrimary)), value: preset.shadows, onChanged: (v) => setState(() => preset = preset.copyWith(shadows: v))),
          SwitchListTile(title: Text('Glass border', style: TextStyle(color: preset.textPrimary)), value: preset.glassBorder, onChanged: (v) => setState(() => preset = preset.copyWith(glassBorder: v))),
          const SizedBox(height: 16),
          _section('Производительность'),
          _perfSelector(perf),
          const SizedBox(height: 24),
          Row(children: [
            Expanded(child: ElevatedButton(onPressed: _apply, style: ElevatedButton.styleFrom(backgroundColor: preset.primary), child: const Text('Применить', style: TextStyle(color: Colors.white)))),
            const SizedBox(width: 12),
            Expanded(child: OutlinedButton(onPressed: _sharePreset, child: const Text('Поделиться'))),
          ]),
        ],
      ),
    );
  }

  Widget _section(String t) => Padding(padding: const EdgeInsets.only(top: 12, bottom: 8), child: Text(t, style: TextStyle(color: preset.textPrimary.withOpacity(0.7), fontWeight: FontWeight.w700, fontSize: 13)));

  Widget _slider(String label, double value, double min, double max, ValueChanged<double> onChanged) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text(label, style: TextStyle(color: preset.textPrimary)), Text(value.toStringAsFixed(1), style: TextStyle(color: preset.textPrimary.withOpacity(0.7)))]),
      Slider(value: value, min: min, max: max, activeColor: preset.primary, onChanged: onChanged),
    ]);
  }

  Widget _colorPicker(String label, Color color, ValueChanged<Color> onChanged) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: () async {
          final picked = await GlassColorPicker.show(context, color);
          if (picked != null) onChanged(picked);
        },
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(color: preset.surface.withOpacity(0.08), borderRadius: BorderRadius.circular(12), border: Border.all(color: preset.textPrimary.withOpacity(0.12))),
          child: Row(
            children: [
              Container(width: 36, height: 36, decoration: BoxDecoration(color: color, shape: BoxShape.circle, border: Border.all(color: preset.textPrimary.withOpacity(0.12), width: 1))),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: TextStyle(color: preset.textPrimary, fontWeight: FontWeight.w600, fontSize: 13)),
                Text('#${color.value.toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}', style: TextStyle(color: preset.textPrimary.withOpacity(0.7), fontFamily: 'monospace', fontSize: 11)),
              ])),
              Icon(Icons.color_lens, color: color, size: 20),
              const SizedBox(width: 4),
              Icon(Icons.chevron_right, color: preset.textPrimary.withOpacity(0.3), size: 18),
            ],
          ),
        ),
      ),
    );
  }

  Widget _perfSelector(String current) {
    const modes = {'balanced': 'Баланс', 'performance': 'Производительность', 'beauty': 'Красота', 'high': '120Гц'};
    return Column(children: modes.entries.map((e) => RadioListTile<String>(title: Text(e.value, style: TextStyle(color: preset.textPrimary)), value: e.key, groupValue: current, onChanged: (v) { if (v != null) { presetService.setPerf(v); setState(() {}); } }, activeColor: preset.primary)).toList());
  }

  Future<void> _save() async {
    final id = preset.id.startsWith('custom_') ? preset.id : 'custom_${DateTime.now().millisecondsSinceEpoch}';
    final toSave = preset.copyWith(id: id, name: preset.name);
    await presetService.saveCustom(toSave);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Пресет сохранён')));
  }

  Future<void> _apply() async {
    await presetService.setCurrent(preset);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Пресет применён')));
    Navigator.pop(context);
  }

  Future<void> _sharePreset() async {
    final username = await storage.getUsername() ?? 'anon';
    final sharePreset = preset.copyWith(id: 'share_${DateTime.now().millisecondsSinceEpoch}');
    final shareStr = presetService.exportShare(sharePreset);
    // For now copy to clipboard and show dialog to send via chat
    await Clipboard.setData(ClipboardData(text: shareStr));
    if (!mounted) return;
    showDialog(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Пресет скопирован'),
      content: Text('Строка пресета скопирована в буфер.\n\nОтправь её в любой чат — получатель увидит превью и сможет применить.\n\n$shareStr', style: const TextStyle(fontSize: 12)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Ок')),
        TextButton(onPressed: () async {
          // Try to send via DM to self as demo — user should paste in chat input
          Navigator.pop(ctx);
        }, child: const Text('Понятно')),
      ],
    ));
  }
}
