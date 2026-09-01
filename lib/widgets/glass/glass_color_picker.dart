import 'package:flutter/material.dart';

/// Liquid Glass color picker — matches screenshot: SV area + hue + opacity + HEX + presets
class GlassColorPicker extends StatefulWidget {
  final Color initial;
  final ValueChanged<Color> onConfirm;
  const GlassColorPicker({super.key, required this.initial, required this.onConfirm});

  static Future<Color?> show(BuildContext context, Color initial) {
    return showDialog<Color>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => Dialog(
        backgroundColor: const Color(0xFFF5F5F5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: GlassColorPicker(initial: initial, onConfirm: (c) => Navigator.pop(_, c)),
        ),
      ),
    );
  }

  @override
  State<GlassColorPicker> createState() => _GlassColorPickerState();
}

class _GlassColorPickerState extends State<GlassColorPicker> {
  late HSVColor _hsv;
  late double _opacity;
  late TextEditingController _hexCtrl;
  final List<Color> _presets = const [
    Color(0xFFE53935), Color(0xFFD81B60), Color(0xFF8E24AA), Color(0xFF5E35B1), Color(0xFF3949AB), Color(0xFF1E88E5), Color(0xFF039BE5), Color(0xFF00ACC1), Color(0xFF00897B),
    Color(0xFF43A047), Color(0xFF7CB342), Color(0xFFC0CA33), Color(0xFFFDD835), Color(0xFFFFB300), Color(0xFFFB8C00), Color(0xFFE64A19), Color(0xFF6D4C41), Color(0xFF757575),
  ];

  @override
  void initState() {
    super.initState();
    _hsv = HSVColor.fromColor(widget.initial);
    _opacity = widget.initial.opacity;
    _hexCtrl = TextEditingController(text: '#${widget.initial.value.toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}');
    _hexCtrl.addListener(_onHexChanged);
  }

  void _onHexChanged() {
    final text = _hexCtrl.text.trim();
    final hex = text.startsWith('#') ? text.substring(1) : text;
    if (hex.length != 6 && hex.length != 8) return;
    try {
      final val = int.parse(hex.length == 6 ? 'FF$hex' : hex, radix: 16);
      final c = Color(val);
      final hsv = HSVColor.fromColor(c);
      setState(() {
        _hsv = hsv;
        _opacity = c.opacity;
      });
    } catch (_) {}
  }

  Color get _current => _hsv.toColor().withOpacity(_opacity);

  void _updateHex() {
    final hex = '#${_current.value.toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';
    _hexCtrl.removeListener(_onHexChanged);
    _hexCtrl.text = hex;
    _hexCtrl.addListener(_onHexChanged);
  }

  @override
  void dispose() {
    _hexCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // SV area
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
          child: AspectRatio(
            aspectRatio: 1.6,
            child: LayoutBuilder(builder: (context, constraints) {
              return GestureDetector(
                onPanUpdate: (d) => _onSVPan(d.localPosition, constraints.biggest),
                onTapDown: (d) => _onSVPan(d.localPosition, constraints.biggest),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Colors.white, _hsv.withSaturation(1).withValue(1).toColor()]),
                  ),
                  child: Stack(
                    children: [
                      // Value gradient (black overlay)
                      Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Colors.black]),
                        ),
                      ),
                      // Saturation gradient (white to hue)
                      Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          gradient: LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, colors: [Colors.white, Colors.transparent]),
                        ),
                      ),
                      // Thumb
                      Positioned(
                        left: _hsv.saturation * constraints.maxWidth - 10,
                        top: (1 - _hsv.value) * constraints.maxHeight - 10,
                        child: Container(
                          width: 20, height: 20,
                          decoration: BoxDecoration(
                            color: _current,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                            boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 4)],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ),
        ),
        // Hue + opacity sliders + preview
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              // Eyedropper + preview
              const Icon(Icons.colorize_outlined, size: 20, color: Colors.black54),
              const SizedBox(width: 8),
              Container(width: 36, height: 36, decoration: BoxDecoration(color: _current, shape: BoxShape.circle, border: Border.all(color: Colors.black12))),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  children: [
                    // Hue
                    SizedBox(
                      height: 18,
                      child: LayoutBuilder(builder: (context, c) {
                        return GestureDetector(
                          onPanUpdate: (d) => _onHuePan(d.localPosition.dx, c.maxWidth),
                          onTapDown: (d) => _onHuePan(d.localPosition.dx, c.maxWidth),
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(9),
                              gradient: const LinearGradient(colors: [Color(0xFFFF0000), Color(0xFFFF00FF), Color(0xFF0000FF), Color(0xFF00FFFF), Color(0xFF00FF00), Color(0xFFFFFF00), Color(0xFFFF0000)]),
                            ),
                            child: Stack(children: [
                              Positioned(left: _hsv.hue / 360 * c.maxWidth - 8, child: Container(width: 16, height: 16, margin: const EdgeInsets.only(top: 1), decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: Colors.black26)))),
                            ]),
                          ),
                        );
                      }),
                    ),
                    const SizedBox(height: 8),
                    // Opacity (checker + gradient)
                    SizedBox(
                      height: 18,
                      child: LayoutBuilder(builder: (context, c) {
                        return GestureDetector(
                          onPanUpdate: (d) => _onOpacityPan(d.localPosition.dx, c.maxWidth),
                          onTapDown: (d) => _onOpacityPan(d.localPosition.dx, c.maxWidth),
                          child: Stack(children: [
                            CustomPaint(painter: _CheckerPainter(), size: Size.infinite),
                            Container(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(9),
                                gradient: LinearGradient(colors: [_hsv.toColor().withOpacity(0), _hsv.toColor().withOpacity(1)]),
                              ),
                            ),
                            Positioned(left: _opacity * c.maxWidth - 8, child: Container(width: 16, height: 16, margin: const EdgeInsets.only(top: 1), decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: Colors.black26)))),
                          ]),
                        );
                      }),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // HEX input
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: _hexCtrl,
                textAlign: TextAlign.center,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 14, fontWeight: FontWeight.w600),
                decoration: InputDecoration(
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  suffixIcon: IconButton(icon: const Icon(Icons.unfold_more, size: 18), onPressed: () {}),
                ),
              ),
            ),
          ]),
        ),
        const Center(child: Padding(padding: EdgeInsets.only(top: 4), child: Text('HEX', style: TextStyle(fontSize: 11, color: Colors.black54)))),
        const Divider(height: 16),
        // Presets grid
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Wrap(
            spacing: 10, runSpacing: 10,
            children: _presets.map((c) => GestureDetector(
              onTap: () {
                final hsv = HSVColor.fromColor(c);
                setState(() { _hsv = hsv; _opacity = 1.0; _updateHex(); });
              },
              child: Container(width: 28, height: 28, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(4), border: Border.all(color: c == _current.withOpacity(1) ? Colors.black : Colors.transparent, width: 2))),
            )).toList(),
          ),
        ),
        const SizedBox(height: 16),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
          child: Row(children: [
            Expanded(child: OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel', style: TextStyle(color: Colors.black87)))),
            const SizedBox(width: 12),
            Expanded(child: ElevatedButton(onPressed: () => widget.onConfirm(_current), style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2196F3), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))), child: const Text('Confirm', style: TextStyle(color: Colors.white)))),
          ]),
        ),
      ],
    );
  }

  void _onSVPan(Offset pos, Size size) {
    final s = (pos.dx / size.width).clamp(0.0, 1.0);
    final v = (1 - pos.dy / size.height).clamp(0.0, 1.0);
    setState(() { _hsv = _hsv.withSaturation(s).withValue(v); _updateHex(); });
  }

  void _onHuePan(double dx, double width) {
    final h = (dx / width * 360).clamp(0.0, 360.0);
    setState(() { _hsv = _hsv.withHue(h); _updateHex(); });
  }

  void _onOpacityPan(double dx, double width) {
    final o = (dx / width).clamp(0.0, 1.0);
    setState(() { _opacity = o; _updateHex(); });
  }
}

class _CheckerPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0xFFE0E0E0);
    const s = 6.0;
    for (double y = 0; y < size.height; y += s) {
      for (double x = 0; x < size.width; x += s) {
        if (((x / s).floor() + (y / s).floor()) % 2 == 0) {
          canvas.drawRect(Rect.fromLTWH(x, y, s, s), paint);
        }
      }
    }
  }
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
