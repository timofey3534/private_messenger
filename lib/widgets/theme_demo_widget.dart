import 'package:flutter/material.dart';

class ThemeDemoWidget extends StatelessWidget {
  final String presetName;
  final String preset;

  const ThemeDemoWidget({
    super.key,
    required this.presetName,
    required this.preset,
  });

  @override
  Widget build(BuildContext context) {
    // Temporarily set the theme to show preview
    final colors = _getPresetColors(preset);
    
    return Container(
      height: 300,
      margin: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          colors: colors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: colors.first.withOpacity(0.3),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Stack(
          children: [
            // Background pattern
            Positioned.fill(
              child: CustomPaint(
                painter: _DemoPatternPainter(colors.first),
              ),
            ),
            
            // Content
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header
                  Row(
                    children: [
                      Container(
                        width: 12,
                        height: 12,
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.7),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.5),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        presetName,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                    ],
                  ),
                  
                  const SizedBox(height: 24),
                  
                  // Chat bubbles simulation
                  _buildChatBubble(
                    'Hello! How are you?',
                    isOwn: false,
                    colors: colors,
                  ),
                  
                  const SizedBox(height: 8),
                  
                  _buildChatBubble(
                    'I\'m doing great! This theme looks amazing 🎨',
                    isOwn: true,
                    colors: colors,
                  ),
                  
                  const Spacer(),
                  
                  // Bottom elements
                  Row(
                    children: [
                      // Input field simulation
                      Expanded(
                        child: Container(
                          height: 40,
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.2),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: Colors.white.withOpacity(0.3),
                            ),
                          ),
                          child: const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 16),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                'Type a message...',
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      
                      const SizedBox(width: 12),
                      
                      // Send button simulation
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.9),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.send,
                          color: colors.first,
                          size: 20,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChatBubble(String text, {required bool isOwn, required List<Color> colors}) {
    return Align(
      alignment: isOwn ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 200),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: isOwn 
            ? Colors.white.withOpacity(0.9)
            : Colors.white.withOpacity(0.2),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          text,
          style: TextStyle(
            color: isOwn ? colors.first : Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }

  List<Color> _getPresetColors(String preset) {
    switch (preset) {
      case 'aurora': return [const Color(0xFF64B5F6), const Color(0xFF1976D2), const Color(0xFF0D47A1)];
      case 'ocean': return [const Color(0xFF00ACC1), const Color(0xFF00838F), const Color(0xFF006064)];
      case 'sunset': return [const Color(0xFFFF7043), const Color(0xFFFF5722), const Color(0xFFD84315)];
      case 'forest': return [const Color(0xFF66BB6A), const Color(0xFF4CAF50), const Color(0xFF388E3C)];
      case 'purple_haze': return [const Color(0xFF9C27B0), const Color(0xFF7B1FA2), const Color(0xFF4A148C)];
      case 'cosmic': return [const Color(0xFF5C6BC0), const Color(0xFF3949AB), const Color(0xFF1A237E)];
      case 'cherry_blossom': return [const Color(0xFFE91E63), const Color(0xFFC2185B), const Color(0xFF880E4F)];
      case 'midnight': return [const Color(0xFF1976D2), const Color(0xFF0D47A1), const Color(0xFF000051)];
      case 'golden_hour': return [const Color(0xFFFFB300), const Color(0xFFFF8F00), const Color(0xFFE65100)];
      case 'mint_fresh': return [const Color(0xFF4DB6AC), const Color(0xFF26A69A), const Color(0xFF00695C)];
      case 'rose_gold': return [const Color(0xFFAD7A99), const Color(0xFF8E4A73), const Color(0xFF6F1E51)];
      case 'cyberpunk': return [const Color(0xFF00E676), const Color(0xFF00C853), const Color(0xFF1B5E20)];
      default: return [const Color(0xFF64B5F6), const Color(0xFF1976D2), const Color(0xFF0D47A1)];
    }
  }
}

class _DemoPatternPainter extends CustomPainter {
  final Color color;

  _DemoPatternPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withOpacity(0.05)
      ..style = PaintingStyle.fill;

    // Draw decorative circles
    canvas.drawCircle(
      Offset(size.width * 0.85, size.height * 0.15),
      30,
      paint,
    );
    
    canvas.drawCircle(
      Offset(size.width * 0.15, size.height * 0.85),
      20,
      paint,
    );

    canvas.drawCircle(
      Offset(size.width * 0.75, size.height * 0.75),
      15,
      paint,
    );

    // Draw decorative lines
    final linePaint = Paint()
      ..color = Colors.white.withOpacity(0.08)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;

    // Diagonal lines
    canvas.drawLine(
      Offset(0, size.height * 0.3),
      Offset(size.width * 0.4, 0),
      linePaint,
    );

    canvas.drawLine(
      Offset(size.width * 0.6, size.height),
      Offset(size.width, size.height * 0.7),
      linePaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
} 