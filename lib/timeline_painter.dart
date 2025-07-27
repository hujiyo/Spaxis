import 'package:flutter/material.dart';
import 'main.dart';

class TimelinePainter extends CustomPainter {
  final List<SpaxisEvent> events;
  final double offsetX;
  final Animation<double>? animation;

  TimelinePainter({
    required this.events,
    required this.offsetX,
    this.animation,
  }) : super(repaint: animation);

  @override
  void paint(Canvas canvas, Size size) {
    if (events.isEmpty) return;

    final paint = Paint()
      ..color = Colors.blue
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;

    final textPainter = TextPainter(
      textDirection: TextDirection.ltr,
    );

    for (final event in events) {
      final eventX = _calculateEventX(event.startTime.millisecondsSinceEpoch.toDouble(), size.width);
      
      // 绘制事件点
      canvas.drawCircle(
        Offset(eventX, size.height / 2),
        5.0,
        paint,
      );

      // 绘制事件标题
      textPainter.text = TextSpan(
        text: event.title,
        style: const TextStyle(
          color: Colors.black,
          fontSize: 12,
        ),
      );
      textPainter.layout();
      textPainter.paint(
        canvas,
        Offset(eventX - textPainter.width / 2, size.height / 2 + 10),
      );
    }
  }

  @override
  bool shouldRepaint(TimelinePainter oldDelegate) {
    return oldDelegate.offsetX != offsetX || 
           oldDelegate.events != events ||
           oldDelegate.animation != animation;
  }

  double _calculateEventX(double time, double canvasWidth) {
    if (events.isEmpty) return 0.0;
    
    final minTime = _calculateMinTime();
    final maxTime = _calculateMaxTime();
    final timeRange = maxTime - minTime;
    
    if (timeRange == 0) return canvasWidth / 2;
    
    final normalizedTime = (time - minTime) / timeRange;
    return normalizedTime * canvasWidth + offsetX;
  }

  double _calculateMaxTime() {
    if (events.isEmpty) return 0.0;
    return events.map((e) => e.startTime.millisecondsSinceEpoch.toDouble()).reduce((a, b) => a > b ? a : b);
  }

  double _calculateMinTime() {
    if (events.isEmpty) return 0.0;
    return events.map((e) => e.startTime.millisecondsSinceEpoch.toDouble()).reduce((a, b) => a < b ? a : b);
  }
}