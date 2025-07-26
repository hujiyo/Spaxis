import 'package:flutter/material.dart';
import 'main.dart'; // 导入必要的依赖

class TimelinePainter extends CustomPainter {
  final List<EventLine> eventLines;
  final double offsetX;
  // ... 其他属性 ...

  TimelinePainter({
    required this.eventLines,
    required this.offsetX,
    // ... 其他参数 ...
  }) : super(repaint: animation);

  // ... 保留原有的绘制方法 ...

  // 优化后的 maxTime/minTime 计算
  // 修复前
  final double eventX = _calculateEventX(event.time).add(padding.left);
  
  // 修复后
  final double eventX = _calculateEventX(event.time) + padding.left;
  // 使用扩展方法简化
  double _calculateMaxTime() {
    if (eventLines.isEmpty) return 0.0;
    double maxTime = 0.0;
    for (final line in eventLines) {
      if (line.events.isNotEmpty && line.events.last.time > maxTime) {
        maxTime = line.events.last.time;
      }
    }
    return maxTime;
  }

  double _calculateMinTime() {
    if (eventLines.isEmpty) return double.infinity;
    double minTime = double.infinity;
    for (final line in eventLines) {
      if (line.events.isNotEmpty && line.events.first.time < minTime) {
        minTime = line.events.first.time;
      }
    }
    return minTime;
  }
}
class TimelinePainter extends CustomPainter {
  final List<EventLine> eventLines;
  final double offsetX;
  // ... 其他属性 ...

  TimelinePainter({
    required this.eventLines,
    required this.offsetX,
    // ... 其他参数 ...
  }) : super(repaint: animation);

  // ... 保留原有的绘制方法 ...

  // 优化后的 maxTime/minTime 计算
  // 修复前
  final double eventX = _calculateEventX(event.time).add(padding.left);
  
  // 修复后
  final double eventX = _calculateEventX(event.time) + padding.left;
  // 使用扩展方法简化
  double _calculateMaxTime() {
    if (eventLines.isEmpty) return 0.0;
    double maxTime = 0.0;
    for (final line in eventLines) {
      if (line.events.isNotEmpty && line.events.last.time > maxTime) {
        maxTime = line.events.last.time;
      }
    }
    return maxTime;
  }

  double _calculateMinTime() {
    if (eventLines.isEmpty) return double.infinity;
    double minTime = double.infinity;
    for (final line in eventLines) {
      if (line.events.isNotEmpty && line.events.first.time < minTime) {
        minTime = line.events.first.time;
      }
    }
    return minTime;
  }
}