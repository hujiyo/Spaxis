import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

void main() {
  runApp(SpaxisApp());
}

class SpaxisApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '事间轴 Spaxis',
      theme: ThemeData(
        primarySwatch: Colors.blue,
        visualDensity: VisualDensity.adaptivePlatformDensity,
      ),
      home: SpaxisHomePage(),
    );
  }
}

// 数据模型
class SpaxisEvent {
  final String id;
  String title;
  DateTime startTime;
  DateTime? endTime;
  String description;
  List<String> tags;
  int priority;
  Color color;
  double minZoomLevel;

  SpaxisEvent({
    required this.id,
    required this.title,
    required this.startTime,
    this.endTime,
    this.description = '',
    this.tags = const [],
    this.priority = 1,
    this.color = Colors.blue,
    this.minZoomLevel = 1.0,
  });

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'start_time': startTime.toIso8601String(),
      'end_time': endTime?.toIso8601String(),
      'description': description,
      'tags': tags,
      'priority': priority,
      'color': color.value,
      'min_zoom_level': minZoomLevel,
    };
  }

  factory SpaxisEvent.fromJson(Map<String, dynamic> json) {
    return SpaxisEvent(
      id: json['id'],
      title: json['title'],
      startTime: DateTime.parse(json['start_time']),
      endTime:
          json['end_time'] != null ? DateTime.parse(json['end_time']) : null,
      description: json['description'] ?? '',
      tags: List<String>.from(json['tags'] ?? []),
      priority: json['priority'] ?? 1,
      color: Color(json['color'] ?? Colors.blue.value),
      minZoomLevel: (json['min_zoom_level'] ?? 1.0).toDouble(),
    );
  }
}

class SpaxisManager extends ChangeNotifier {
  List<SpaxisEvent> _events = [];
  DateTime _viewportStart = DateTime.now().subtract(Duration(days: 365));
  DateTime _viewportEnd = DateTime.now().add(Duration(days: 365));
  double _zoomLevel = 1.0;
  SpaxisEvent? _selectedEvent;

  List<SpaxisEvent> get events => _events;
  DateTime get viewportStart => _viewportStart;
  DateTime get viewportEnd => _viewportEnd;
  double get zoomLevel => _zoomLevel;
  SpaxisEvent? get selectedEvent => _selectedEvent;

  // 获取当前视口的总时间跨度（毫秒）
  int get viewportDurationMs =>
      _viewportEnd.difference(_viewportStart).inMilliseconds;

  void addEvent(SpaxisEvent event) {
    _events.add(event);
    _saveToFile();
    notifyListeners();
  }

  void updateEvent(SpaxisEvent event) {
    final index = _events.indexWhere((e) => e.id == event.id);
    if (index != -1) {
      _events[index] = event;
      _saveToFile();
      notifyListeners();
    }
  }

  void removeEvent(String eventId) {
    _events.removeWhere((e) => e.id == eventId);
    _saveToFile();
    notifyListeners();
  }

  void setViewport(DateTime start, DateTime end) {
    _viewportStart = start;
    _viewportEnd = end;
    _saveToFile(); // 立即保存
    notifyListeners();
  }

  void setZoomLevel(double zoom) {
    // 严格限制缩放范围，防止数值溢出
    const minZoom = 0.01; // 最小缩放（约27年视图）
    const maxZoom = 525600.0; // 最大缩放（约1分钟视图）

    // 应用强阻力效果
    if (zoom < minZoom) {
      // 当超出最小缩放时，应用指数衰减阻力
      final overflow = minZoom - zoom;
      final resistance = math.exp(-overflow * 10) * 0.001;
      _zoomLevel = minZoom - resistance;
    } else if (zoom > maxZoom) {
      // 当超出最大缩放时，应用指数衰减阻力
      final overflow = zoom - maxZoom;
      final resistance = math.exp(-overflow / maxZoom * 10) * 1000;
      _zoomLevel = maxZoom + resistance;
    } else {
      _zoomLevel = zoom;
    }

    // 确保数值不会变成无穷大或NaN
    if (!_zoomLevel.isFinite || _zoomLevel <= 0) {
      _zoomLevel = 1.0;
    }

    notifyListeners();
    _saveToFile(); // 立即保存
  }

  void panViewport(double deltaX, double canvasWidth) {
    if (canvasWidth <= 0) return;

    final totalDuration = viewportDurationMs;
    if (totalDuration <= 0) return;

    final deltaTime = (deltaX / canvasWidth) * totalDuration;
    final deltaTimeMs = deltaTime.round();

    try {
      final newStart = _viewportStart.add(Duration(milliseconds: deltaTimeMs));
      final newEnd = _viewportEnd.add(Duration(milliseconds: deltaTimeMs));

      // 验证新的时间范围是否合理
      if (newStart.isAfter(DateTime(1900)) && newEnd.isBefore(DateTime(2200))) {
        _viewportStart = newStart;
        _viewportEnd = newEnd;
        notifyListeners();
        _saveToFile(); // 立即保存
      }
    } catch (e) {
      // 如果时间计算出错，重置到合理范围
      print('平移时间计算错误: $e');
      _resetToSafeRange();
    }
  }

  void zoomViewport(double scaleFactor, double centerX, double canvasWidth) {
    if (canvasWidth <= 0 || scaleFactor <= 0 || !scaleFactor.isFinite) return;

    // 限制缩放因子范围，防止极端操作
    scaleFactor = math.max(0.1, math.min(10.0, scaleFactor));

    final centerRatio = 0.5; // 视口中心比例，表示视口中心在画布上的相对位置
    final currentDuration = viewportDurationMs;

    if (currentDuration <= 0) return;

    try {
      final newDuration = (currentDuration / scaleFactor).round();

      // 防止视口时间跨度过小或过大
      if (newDuration < 60000) return; // 最小1分钟
      if (newDuration > 3153600000000) return; // 最大100年

      final centerTime = _viewportStart
          .add(Duration(milliseconds: (currentDuration * centerRatio).round()));
      final halfNewDuration = (newDuration / 2).round();

      final newStart =
          centerTime.subtract(Duration(milliseconds: halfNewDuration));
      final newEnd = centerTime.add(Duration(milliseconds: halfNewDuration));

      // 验证新的时间范围
      if (newStart.isAfter(DateTime(1900)) && newEnd.isBefore(DateTime(2200))) {
        _viewportStart = newStart;
        _viewportEnd = newEnd;
        // 更新缩放级别
        setZoomLevel(_zoomLevel * scaleFactor);
        _saveToFile(); // 立即保存
      }
    } catch (e) {
      print('缩放时间计算错误: $e');
      _resetToSafeRange();
    }
  }

  void _resetToSafeRange() {
    _viewportStart = DateTime.now().subtract(Duration(days: 365));
    _viewportEnd = DateTime.now().add(Duration(days: 365));
    _zoomLevel = 1.0;
    notifyListeners();
  }

  // 获取当前时间单位配置
  TimeUnitConfig get currentTimeUnit =>
      TimeUnitConfig.getCurrentUnit(_zoomLevel);

  void selectEvent(SpaxisEvent? event) {
    _selectedEvent = event;
    notifyListeners();
  }

  // 将时间转换为画布坐标
  double timeToX(DateTime time, double canvasWidth) {
    if (canvasWidth <= 0) return 0;

    final totalDuration = viewportDurationMs;
    if (totalDuration <= 0) return 0;

    final timeFromStart = time.difference(_viewportStart).inMilliseconds;
    return (timeFromStart / totalDuration) * canvasWidth;
  }

  // 将画布坐标转换为时间
  DateTime xToTime(double x, double canvasWidth) {
    if (canvasWidth <= 0) return _viewportStart;

    final totalDuration = viewportDurationMs;
    final ratio = (x / canvasWidth).clamp(0.0, 1.0);
    final timeOffset = (totalDuration * ratio).round();
    return _viewportStart.add(Duration(milliseconds: timeOffset));
  }

  // 获取在当前缩放级别下应该显示的事件
  List<SpaxisEvent> getVisibleEvents() {
    return _events
        .where((event) =>
            (event.endTime == null
                ? event.startTime
                        .isAfter(_viewportStart.subtract(Duration(days: 1))) &&
                    event.startTime
                        .isBefore(_viewportEnd.add(Duration(days: 1)))
                : event.startTime.isBefore(_viewportEnd) &&
                    event.endTime!.isAfter(_viewportStart)))
        .toList();
  }

  Future<void> _saveToFile() async {
    try {
      final directory = await getApplicationDocumentsDirectory();
      final file = File('${directory.path}/spaxis_data.jsonl');
      final lines = _events.map((event) => jsonEncode(event.toJson())).toList();
      await file.writeAsString(lines.join('\n'));
    } catch (e) {
      print('保存文件失败: $e');
    }
  }

  Future<void> loadFromFile() async {
    try {
      final directory = await getApplicationDocumentsDirectory();
      final file = File('${directory.path}/spaxis_data.jsonl');

      if (await file.exists()) {
        final content = await file.readAsString();
        final lines =
            content.split('\n').where((line) => line.trim().isNotEmpty);

        _events = lines.map((line) {
          final json = jsonDecode(line);
          return SpaxisEvent.fromJson(json);
        }).toList();

        notifyListeners();
      } else {
        // 创建示例数据
        _createSampleData();
      }
    } catch (e) {
      print('加载文件失败: $e');
      _createSampleData();
    }
  }

  void _createSampleData() {
    final now = DateTime.now();
    _events = [
      SpaxisEvent(
        id: '1',
        title: '学习Flutter',
        startTime: now.subtract(Duration(days: 30)),
        endTime: now.add(Duration(days: 30)),
        description: '深入学习Flutter开发',
        color: Colors.blue,
        minZoomLevel: 0.5,
      ),
      SpaxisEvent(
        id: '2',
        title: '生日',
        startTime: DateTime(now.year, 6, 15),
        description: '我的生日',
        color: Colors.pink,
        minZoomLevel: 2.0,
      ),
      SpaxisEvent(
        id: '3',
        title: '大学四年',
        startTime: DateTime(2020, 9, 1),
        endTime: DateTime(2024, 6, 30),
        description: '大学生涯',
        color: Colors.green,
        minZoomLevel: 0.1,
      ),
      SpaxisEvent(
        id: '4',
        title: '今天',
        startTime: now,
        description: '今天的标记',
        color: Colors.red,
        minZoomLevel: 1.0,
      ),
    ];
    notifyListeners();
  }
}

class SpaxisHomePage extends StatefulWidget {
  @override
  _SpaxisHomePageState createState() => _SpaxisHomePageState();
}

class _SpaxisHomePageState extends State<SpaxisHomePage> {
  late SpaxisManager _manager;
  bool _isEditMode = false;
  int _selectedTab = 0;
  int _trackCount = 1; // 轨道数，默认1

  @override
  void initState() {
    super.initState();
    _manager = SpaxisManager();
    _manager.loadFromFile();
  }

  @override
  Widget build(BuildContext context) {
    // 统一背景色
    const bgColor = Color(0xFFF5F5F5); // 与设置页、用户页一致的浅灰色
    return Scaffold(
      backgroundColor: bgColor,
      body: IndexedStack(
        index: _selectedTab,
        children: [
          // spaxis 时间轴界面
          Container(
            color: bgColor,
            child: Column(
              children: [
                _buildInfoPanel(),
                Expanded(
                  child: AnimatedBuilder(
                    animation: _manager,
                    builder: (context, child) {
                      return TimelineCanvas(
                        manager: _manager,
                        isEditMode: _isEditMode,
                        onEventTap: _showEventDetails,
                        onLongPress: _showContextMenu,
                        trackCount: _trackCount,
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          // set 设置界面
          Container(
            color: bgColor,
            child: _buildSettingsPage(),
          ),
          // user 空白界面
          Container(
            color: bgColor,
            child: Center(child: Text('')),
          ),
        ],
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _selectedTab,
        onTap: (index) {
          setState(() {
            _selectedTab = index;
          });
        },
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.event), // 更换为event图标
            label: 'spaxis',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.settings),
            label: 'set',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.person),
            label: 'user',
          ),
        ],
      ),
      // 移除原有AppBar和按钮
    );
  }

  Widget _buildInfoPanel() {
    return AnimatedBuilder(
      animation: _manager,
      builder: (context, child) {
        return Align(
          alignment: Alignment.topLeft,
          child: Padding(
            padding: const EdgeInsets.only(left: 12, top: 8),
            child: Text(
              '缩放: ${_manager.zoomLevel.toStringAsFixed(1)}x  |  事件数: ${_manager.events.length}  |  可见: ${_manager.getVisibleEvents().length}',
              style: TextStyle(
                color: Colors.grey[600],
                fontSize: 12,
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildSettingsPage() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text('轨道数',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(5, (i) { // 改为1-5
              final value = i + 1;
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8.0),
                child: ChoiceChip(
                  label: Text('$value'),
                  selected: _trackCount == value,
                  onSelected: (selected) {
                    setState(() {
                      _trackCount = value;
                    });
                  },
                ),
              );
            }),
          ),
          SizedBox(height: 8),
          Text('（1-5，事件采用先来抢占机制，若轨道满则占最低轨道，默认1）',
              style: TextStyle(fontSize: 13, color: Colors.grey[600])),
        ],
      ),
    );
  }

  void _showEventDetails(SpaxisEvent event) {
    showDialog(
      context: context,
      builder: (context) => EventDetailsDialog(
        event: event,
        manager: _manager,
      ),
    );
  }

  void _showContextMenu(Offset position) {
    final renderBox = context.findRenderObject() as RenderBox;
    final time = _manager.xToTime(position.dx, renderBox.size.width);
    showMenu(
      context: context,
      position: RelativeRect.fromLTRB(
        position.dx,
        position.dy,
        position.dx + 1,
        position.dy + 1,
      ),
      items: [
        PopupMenuItem(
          child: Text('在此时间添加事件'),
          value: 'add',
        ),
      ],
    ).then((value) {
      if (value == 'add') {
        showDialog(
          context: context,
          builder: (context) => EventEditDialog(
            manager: _manager,
            initialTime: time,
          ),
        );
      }
    });
  }
}

// 命中事件结构体，供点击判定用
class _HitEvent {
  final SpaxisEvent event;
  final double alpha;
  _HitEvent(this.event, this.alpha);
}

class TimelineCanvas extends StatefulWidget {
  final SpaxisManager manager;
  final bool isEditMode;
  final Function(SpaxisEvent) onEventTap;
  final Function(Offset) onLongPress;
  final int trackCount;

  const TimelineCanvas({
    Key? key,
    required this.manager,
    required this.isEditMode,
    required this.onEventTap,
    required this.onLongPress,
    this.trackCount = 1,
  }) : super(key: key);

  @override
  _TimelineCanvasState createState() => _TimelineCanvasState();
}

// 改进的手势处理，在TimelineCanvas中替换现有的手势检测
class _TimelineCanvasState extends State<TimelineCanvas> {
  double _lastPanX = 0;
  double _lastScale = 1.0;
  bool _isPanning = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onScaleStart: (details) {
        _lastScale = 1.0;
        _lastPanX = details.localFocalPoint.dx;
        _isPanning = false;
      },
      onScaleUpdate: (details) {
        // 缩放处理 - 以屏幕中心为基准
        if ((details.scale - _lastScale).abs() > 0.01) {
          final scaleFactor = details.scale / _lastScale;
          // 使用屏幕中心作为缩放基准点
          widget.manager.zoomViewport(
            scaleFactor,
            context.size!.width / 2, // 固定为屏幕中心
            context.size!.width,
          );
          _lastScale = details.scale;
          _isPanning = false;
        }

        // 平移处理 - 只在非缩放状态下进行
        if (!_isPanning && details.scale == 1.0) {
          _isPanning = true;
        }

        if (_isPanning && details.scale == 1.0) {
          final deltaX = _lastPanX - details.localFocalPoint.dx;
          if (deltaX.abs() > 1.0) {
            widget.manager.panViewport(deltaX, context.size!.width);
            _lastPanX = details.localFocalPoint.dx;
          }
        }
      },
      onTapDown: (details) {
        // 使用真实点击位置
        _handleTap(details.localPosition, context.size!);
      },
      onLongPressStart: (details) {
        widget.onLongPress(details.localPosition);
        HapticFeedback.mediumImpact();
      },
      child: CustomPaint(
        painter: TimelinePainter(
          manager: widget.manager,
          isEditMode: widget.isEditMode,
          onEventTap: widget.onEventTap,
          trackCount: widget.trackCount,
        ),
        size: Size.infinite,
      ),
    );
  }

  void _handleTap(Offset position, Size size) {
    final tapOffset = position;
    final visibleEvents = widget.manager.getVisibleEvents();
    final trackAssignments = TimelinePainter(
      manager: widget.manager,
      isEditMode: widget.isEditMode,
      onEventTap: widget.onEventTap,
      trackCount: widget.trackCount, // 修正：传递正确的轨道数
    )._assignEventTracks(visibleEvents, size.width);

    // 收集所有命中的事件及其alpha
    final List<_HitEvent> hitEvents = [];
    for (final event in visibleEvents) {
      if (event.endTime != null) {
        // 时间段事件，原有逻辑
        final track = trackAssignments[event.id] ?? 0;
        final startX = widget.manager.timeToX(event.startTime, size.width);
        final endX = widget.manager.timeToX(event.endTime!, size.width);
        final trackHeight = TimelineCanvasStateHelper.calcTrackHeight(size.height, widget.trackCount);
        final y = TimelineCanvasStateHelper.calcTrackY(size.height, track, widget.trackCount);
        if (y < -90000) continue; // 不可见
        final rect = Rect.fromLTRB(
          startX,
          y,
          endX,
          y + trackHeight,
        );
        if (rect.contains(tapOffset)) {
          final alpha = TimelinePainter(
            manager: widget.manager,
            isEditMode: widget.isEditMode,
            onEventTap: widget.onEventTap,
            trackCount: widget.trackCount,
          )._calculateEventAlpha(event, size);
          hitEvents.add(_HitEvent(event, alpha));
        }
      } else {
        // 时间点事件，判定圆点
        final x = widget.manager.timeToX(event.startTime, size.width);
        final centerY = size.height / 2;
        final distanceFromAxis = 60.0;
        final dotY = centerY + distanceFromAxis + size.height / 30 / 2 + 2;
        final diameter = size.height / 30;
        final dotRect = Rect.fromCircle(center: Offset(x, dotY), radius: diameter / 2 + 6); // 适当扩大判定
        if (dotRect.contains(tapOffset)) {
          hitEvents.add(_HitEvent(event, 1.0));
        }
      }
    }
    // 选出alpha最大的事件
    if (hitEvents.isNotEmpty) {
      hitEvents.sort((a, b) => b.alpha.compareTo(a.alpha));
      widget.onEventTap(hitEvents.first.event);
      return;
    }
    widget.manager.selectEvent(null);
  }
}

// TimelineCanvasStateHelper 用于静态方法复用
class TimelineCanvasStateHelper {
  static double calcTrackHeight(double canvasHeight, int trackCount) {
    final trackCountForHeight = trackCount.clamp(1, 5);
    switch (trackCountForHeight) {
      case 1:
        return canvasHeight / 10;
      case 2:
        return canvasHeight / 11;
      case 3:
        return canvasHeight / 12;
      case 4:
        return canvasHeight / 13;
      case 5:
        return canvasHeight / 14;
      default:
        return canvasHeight / 10;
    }
  }
  static double calcTrackY(double canvasHeight, int track, int trackCount) {
    final trackHeight = calcTrackHeight(canvasHeight, trackCount);
    final trackSpacing = trackHeight + 5;
    final maxVisibleTracks = ((canvasHeight * 0.6) / trackSpacing).floor();
    if (track >= maxVisibleTracks) return -99999;
    final centerY = canvasHeight / 2;
    final distanceFromAxis = 50.0;
    return centerY - distanceFromAxis - trackHeight - (track * trackSpacing);
  }
}

// 时间单位枚举
enum TimeUnit {
  decade, // 10年
  year, // 1年
  month, // 月
  day, // 日
  hour, // 时
  minute, // 分
}

// 时间单位配置
class TimeUnitConfig {
  final TimeUnit unit;
  final Duration duration;
  final String label;
  final double minZoomLevel;
  final double maxZoomLevel;

  const TimeUnitConfig({
    required this.unit,
    required this.duration,
    required this.label,
    required this.minZoomLevel,
    required this.maxZoomLevel,
  });

  static const List<TimeUnitConfig> configs = [
    TimeUnitConfig(
      unit: TimeUnit.decade,
      duration: Duration(days: 3652), // 约10年
      label: '年',
      minZoomLevel: 0.01,
      maxZoomLevel: 0.1,
    ),
    TimeUnitConfig(
      unit: TimeUnit.year,
      duration: Duration(days: 365),
      label: '年',
      minZoomLevel: 0.1,
      maxZoomLevel: 1.0,
    ),
    TimeUnitConfig(
      unit: TimeUnit.month,
      duration: Duration(days: 30),
      label: '月',
      minZoomLevel: 1.0,
      maxZoomLevel: 12.0,
    ),
    TimeUnitConfig(
      unit: TimeUnit.day,
      duration: Duration(days: 1),
      label: '日',
      minZoomLevel: 12.0,
      maxZoomLevel: 365.0,
    ),
    TimeUnitConfig(
      unit: TimeUnit.hour,
      duration: Duration(hours: 1),
      label: '时',
      minZoomLevel: 365.0,
      maxZoomLevel: 8760.0,
    ),
    TimeUnitConfig(
      unit: TimeUnit.minute,
      duration: Duration(minutes: 1),
      label: '分',
      minZoomLevel: 8760.0,
      maxZoomLevel: 525600.0,
    ),
  ];

  static TimeUnitConfig getCurrentUnit(double zoomLevel) {
    for (final config in configs) {
      if (zoomLevel >= config.minZoomLevel &&
          zoomLevel <= config.maxZoomLevel) {
        return config;
      }
    }
    // 如果超出范围，返回最接近的
    if (zoomLevel < configs.first.minZoomLevel) {
      return configs.first;
    }
    return configs.last;
  }
}

class TimelinePainter extends CustomPainter {
  final SpaxisManager manager;
  final bool isEditMode;
  final Function(SpaxisEvent) onEventTap;
  final int trackCount;

  TimelinePainter({
    required this.manager,
    required this.isEditMode,
    required this.onEventTap,
    this.trackCount = 1,
  });

  /// 为事件分配轨道，避免重叠，返回事件ID到轨道号的映射
  Map<String, int> _assignEventTracks(List<SpaxisEvent> events, double canvasWidth) {
    // 按开始时间排序
    final sorted = List<SpaxisEvent>.from(events)
      ..sort((a, b) => a.startTime.compareTo(b.startTime));
    final List<DateTime?> trackEndTimes = List.filled(trackCount, null);
    final Map<String, int> assignments = {};
    for (final event in sorted) {
      int assignedTrack = 0;
      for (int t = 0; t < trackCount; t++) {
        if (trackEndTimes[t] == null ||
            event.startTime.isAfter(trackEndTimes[t]!)) {
          assignedTrack = t;
          break;
        }
      }
      assignments[event.id] = assignedTrack;
      if (event.endTime != null) {
        trackEndTimes[assignedTrack] = event.endTime;
      } else {
        // 时间点事件，假设占用极短时间
        trackEndTimes[assignedTrack] = event.startTime.add(Duration(minutes: 1));
      }
    }
    return assignments;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();

    // 绘制背景渐变
    final gradient = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Colors.grey[50]!, Colors.white, Colors.grey[50]!],
    );

    paint.shader =
        gradient.createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height), paint);

    // 绘制主时间轴
    _drawMainAxis(canvas, size);

    // 绘制时间刻度
    _drawTimeMarkers(canvas, size);

    // 绘制事件
    _drawEvents(canvas, size);

    // 绘制当前时间指示器
    _drawCurrentTimeIndicator(canvas, size);
  }

  void _drawMainAxis(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.grey[600]!
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;

    final y = size.height / 2;

    // 绘制无限延伸的带状轴
    final path = Path();
    path.moveTo(-50, y);
    path.lineTo(size.width + 50, y);
    canvas.drawPath(path, paint);

    // 绘制轴的延伸效果
    final gradientPaint = Paint()
      ..shader = LinearGradient(
        colors: [
          Colors.grey[300]!,
          Colors.grey[500]!,
          Colors.grey[500]!,
          Colors.grey[300]!
        ],
        stops: [0.0, 0.1, 0.9, 1.0],
      ).createShader(Rect.fromLTWH(-50, y - 2, size.width + 100, 4));

    canvas.drawRect(
        Rect.fromLTWH(-50, y - 2, size.width + 100, 4), gradientPaint);
  }

  void _drawTimeMarkers(Canvas canvas, Size size) {
    final currentUnit = manager.currentTimeUnit;

    // 根据缩放级别调整刻度密度
    final tickDensity = _calculateTickDensity(manager.zoomLevel, size.width);
    final baseInterval = _getBaseInterval(currentUnit);
    final majorInterval =
        _calculateOptimalInterval(baseInterval, size.width, tickDensity);

    // 计算起始时间，对齐到刻度
    final alignedStart =
        _alignTimeToInterval(manager.viewportStart, majorInterval, currentUnit);

    // 绘制时间上下文（左下角的大字前缀）
    _drawTimeContext(canvas, size, currentUnit);

    // 绘制主刻度和标签
    _drawMajorMarkers(canvas, size, alignedStart, majorInterval, currentUnit);

    // 绘制次刻度
    if (manager.zoomLevel > 1) {
      _drawMinorMarkers(canvas, size, alignedStart, majorInterval, currentUnit);
    }
  }

// 新增：绘制时间上下文（左下角的淡化大字）
  void _drawTimeContext(Canvas canvas, Size size, TimeUnitConfig unit) {
    // 获取屏幕中央对应的时间
    final centerTime = manager.xToTime(size.width / 2, size.width);
    final contextInfo = _getTimeContextInfo(centerTime, unit);

    if (contextInfo.isEmpty) return;

    final contextStyle = TextStyle(
      color: Colors.grey[400]!.withOpacity(0.6),
      fontSize: _getContextFontSize(unit),
      fontWeight: FontWeight.bold, // 加粗
      height: 1.2,
    );

    final textPainter = TextPainter(
      text: TextSpan(text: contextInfo, style: contextStyle),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.left,
    );

    textPainter.layout();

    // 绘制在左下角，留出适当边距
    final contextPosition = Offset(20, size.height - textPainter.height - 20);

    textPainter.paint(canvas, contextPosition);
  }

// 获取时间上下文信息
  String _getTimeContextInfo(DateTime centerTime, TimeUnitConfig unit) {
    switch (unit.unit) {
      case TimeUnit.decade:
        final century = ((centerTime.year - 1) ~/ 100) + 1;
        return '${century}世纪';

      case TimeUnit.year:
        final decade = (centerTime.year ~/ 10) * 10;
        return '${decade}年代';

      case TimeUnit.month:
        return '${centerTime.year}年';

      case TimeUnit.day:
        return '${centerTime.year}年\n${centerTime.month}月';

      case TimeUnit.hour:
        return '${centerTime.year}.${centerTime.month}.${centerTime.day}';

      case TimeUnit.minute:
        return '${centerTime.year}.${centerTime.month}.${centerTime.day}\n${centerTime.hour}时';
    }
  }

// 获取上下文字体大小
  double _getContextFontSize(TimeUnitConfig unit) {
    switch (unit.unit) {
      case TimeUnit.decade:
        return 48;
      case TimeUnit.year:
        return 42;
      case TimeUnit.month:
        return 36;
      case TimeUnit.day:
        return 32;
      case TimeUnit.hour:
        return 28;
      case TimeUnit.minute:
        return 24;
    }
  }

  // 计算刻度密度
  double _calculateTickDensity(double zoomLevel, double canvasWidth) {
    // 根据缩放级别动态调整刻度密度
    if (zoomLevel < 0.5) return 0.5; // 低缩放，少刻度
    if (zoomLevel < 2) return 1.0; // 正常密度
    if (zoomLevel < 10) return 1.5; // 中等密度
    return 2.0; // 高缩放，多刻度
  }

  Duration _getBaseInterval(TimeUnitConfig unit) {
    switch (unit.unit) {
      case TimeUnit.decade:
        return Duration(days: 3652); // 10年
      case TimeUnit.year:
        return Duration(days: 365); // 1年
      case TimeUnit.month:
        return Duration(days: 30); // 1月
      case TimeUnit.day:
        return Duration(days: 1); // 1日
      case TimeUnit.hour:
        return Duration(hours: 1); // 1时
      case TimeUnit.minute:
        return Duration(minutes: 1); // 1分
    }
  }

  Duration _calculateOptimalInterval(
      Duration baseInterval, double canvasWidth, double density) {
    // 只允许标准单位，不允许倍数
    return baseInterval;
  }

  DateTime _alignTimeToInterval(
      DateTime time, Duration interval, TimeUnitConfig unit) {
    switch (unit.unit) {
      case TimeUnit.decade:
        final year = (time.year ~/ 10) * 10;
        return DateTime(year, 1, 1);

      case TimeUnit.year:
        final years = interval.inDays ~/ 365;
        final alignedYear = (time.year ~/ years) * years;
        return DateTime(alignedYear, 1, 1);

      case TimeUnit.month:
        return DateTime(time.year, time.month, 1);

      case TimeUnit.day:
        return DateTime(time.year, time.month, time.day);

      case TimeUnit.hour:
        return DateTime(time.year, time.month, time.day, time.hour);

      case TimeUnit.minute:
        return DateTime(
            time.year, time.month, time.day, time.hour, time.minute);
    }
  }

  // 修改主刻度绘制，去掉重复的前缀
  void _drawMajorMarkers(Canvas canvas, Size size, DateTime startTime,
      Duration interval, TimeUnitConfig unit) {
    final paint = Paint()
      ..color = Colors.grey[700]!
      ..strokeWidth = 2;

    final textStyle = TextStyle(
      color: Colors.grey[800],
      fontSize: 13,
      fontWeight: FontWeight.w500,
    );

    DateTime current = startTime;
    final endTime = manager.viewportEnd.add(interval);

    // 防止无限循环
    int iterations = 0;
    const maxIterations = 100;

    while (current.isBefore(endTime) && iterations < maxIterations) {
      final x = manager.timeToX(current, size.width);

      if (x >= -100 && x <= size.width + 100) {
        // 绘制主刻度线
        canvas.drawLine(
          Offset(x, size.height / 2 - 25),
          Offset(x, size.height / 2 + 25),
          paint,
        );

        // 绘制简化的时间标签（去掉前缀）
        final label = _formatSimplifiedTimeLabel(current, unit);
        final textPainter = TextPainter(
          text: TextSpan(text: label, style: textStyle),
          textDirection: TextDirection.ltr,
        );
        textPainter.layout();

        // 绘制标签背景
        final labelRect = Rect.fromCenter(
          center: Offset(x, size.height / 2 + 40),
          width: textPainter.width + 12,
          height: textPainter.height + 6,
        );

        final bgPaint = Paint()
          ..color = Colors.white.withOpacity(0.95)
          ..style = PaintingStyle.fill;

        final borderPaint = Paint()
          ..color = Colors.grey[300]!
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1;

        canvas.drawRRect(
          RRect.fromRectAndRadius(labelRect, Radius.circular(6)),
          bgPaint,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(labelRect, Radius.circular(6)),
          borderPaint,
        );

        textPainter.paint(
          canvas,
          Offset(x - textPainter.width / 2, size.height / 2 + 32),
        );
      }

      current = _addInterval(current, interval, unit);
      iterations++;
    }
  }

// 新的简化时间标签格式化（去掉重复前缀）
  String _formatSimplifiedTimeLabel(DateTime time, TimeUnitConfig unit) {
    switch (unit.unit) {
      case TimeUnit.decade:
        return '${time.year}'; // 只显示年份

      case TimeUnit.year:
        return '${time.year}'; // 只显示年份

      case TimeUnit.month:
        return '${time.month}月'; // 只显示月份

      case TimeUnit.day:
        return '${time.day}日'; // 只显示日期

      case TimeUnit.hour:
        return '${time.hour}时'; // 只显示小时

      case TimeUnit.minute:
        return '${time.minute.toString().padLeft(2, '0')}分'; // 只显示分钟
    }
  }

  void _drawMinorMarkers(Canvas canvas, Size size, DateTime startTime,
      Duration interval, TimeUnitConfig unit) {
    final paint = Paint()
      ..color = Colors.grey[400]!
      ..strokeWidth = 1;

    // 计算次刻度数量
    final minorCount = _getMinorTickCount(unit);
    final minorInterval =
        Duration(milliseconds: interval.inMilliseconds ~/ minorCount);

    DateTime current = startTime;
    final endTime = manager.viewportEnd.add(interval);

    int iterations = 0;
    const maxIterations = 500;

    while (current.isBefore(endTime) && iterations < maxIterations) {
      for (int i = 1; i < minorCount; i++) {
        final minorTime = current
            .add(Duration(milliseconds: minorInterval.inMilliseconds * i));
        final x = manager.timeToX(minorTime, size.width);

        if (x >= 0 && x <= size.width) {
          canvas.drawLine(
            Offset(x, size.height / 2 - 12),
            Offset(x, size.height / 2 + 12),
            paint,
          );
        }
      }
      current = _addInterval(current, interval, unit);
      iterations++;
    }
  }

  int _getMinorTickCount(TimeUnitConfig unit) {
    switch (unit.unit) {
      case TimeUnit.decade:
      case TimeUnit.year:
        return 5;
      case TimeUnit.month:
        return 4;
      case TimeUnit.day:
        return 6;
      case TimeUnit.hour:
        return 4;
      case TimeUnit.minute:
        return 6;
    }
  }

  DateTime _addInterval(DateTime time, Duration interval, TimeUnitConfig unit) {
    switch (unit.unit) {
      case TimeUnit.decade:
      case TimeUnit.year:
        final years = math.max(1, interval.inDays ~/ 365);
        return DateTime(time.year + years, time.month, time.day);

      case TimeUnit.month:
        final months = math.max(1, interval.inDays ~/ 30);
        var newMonth = time.month + months;
        var newYear = time.year;
        while (newMonth > 12) {
          newMonth -= 12;
          newYear++;
        }
        return DateTime(newYear, newMonth, time.day);

      default:
        return time.add(interval);
    }
  }

  void _drawEvents(Canvas canvas, Size size) {
    final visibleEvents = manager.getVisibleEvents();

    // 分为时间段事件和时间点事件
    final List<SpaxisEvent> rangeEvents = [];
    final List<SpaxisEvent> pointEvents = [];
    for (final event in visibleEvents) {
      if (event.endTime != null) {
        rangeEvents.add(event);
      } else {
        pointEvents.add(event);
      }
    }

    // 时间段事件：按优先级和时间排序，分配轨道
    rangeEvents.sort((a, b) {
      final priorityCompare = b.priority.compareTo(a.priority);
      if (priorityCompare != 0) return priorityCompare;
      return a.startTime.compareTo(b.startTime);
    });
    final trackAssignments = _assignEventTracks(rangeEvents, size.width);
    for (int i = 0; i < rangeEvents.length; i++) {
      final event = rangeEvents[i];
      final track = trackAssignments[event.id] ?? 0;
      _drawEvent(canvas, size, event, track);
    }

    // 时间点事件：全部绘制为圆点，不分轨道
    for (final event in pointEvents) {
      _drawPointEvent(canvas, size, event);
    }
  }

  // 新增：统一的事件透明度计算
  double _calculateEventAlpha(SpaxisEvent event, Size size) {
    final startX = manager.timeToX(event.startTime, size.width);
    final endX = event.endTime != null
        ? manager.timeToX(event.endTime!, size.width)
        : startX + math.max(20, 80 * manager.zoomLevel);
    final width = (endX - startX).abs();
    final ratio = width / size.width;
    const minRatio = 0.2;
    const maxRatio = 1.0;
    const centerRatio = 1.0 / 3.0;
    const minAlpha = 0.7;
    const maxAlpha = 1.0;
    double alpha;
    if (ratio < minRatio) {
      // 区间左侧骤降，线性外推，斜率大
      alpha = minAlpha - (minRatio - ratio) * 3.0; // 0.2外每减少0.01，alpha降0.04
    } else if (ratio > maxRatio) {
      // 区间右侧骤降，线性外推，斜率大
      alpha = minAlpha - (ratio - maxRatio) * 2.5;
    } else if (ratio < centerRatio) {
      // 左半区间线性递增
      alpha = minAlpha + (maxAlpha - minAlpha) * (ratio - minRatio) / (centerRatio - minRatio);
    } else {
      // 右半区间线性递减
      alpha = maxAlpha - (maxAlpha - minAlpha) * (ratio - centerRatio) / (maxRatio - centerRatio);
    }
    if (alpha < 0.01) return 0.0;
    return alpha.clamp(0.0, 1.0);
  }

  // 新增：绘制时间点事件为圆点
  void _drawPointEvent(Canvas canvas, Size size, SpaxisEvent event) {
    final x = manager.timeToX(event.startTime, size.width);
    final centerY = size.height / 2;
    final distanceFromAxis = 60.0;
    final dotY = centerY + distanceFromAxis + size.height / 30 / 2 + 2;
    final diameter = size.height / 30;
    // 时间点事件始终完全显示，不参与模糊机制
    final double alpha = 1.0;
    final paint = Paint()
      ..color = event.color.withOpacity(alpha * 0.85)
      ..style = PaintingStyle.fill;
    final strokePaint = Paint()
      ..color = event.color.withOpacity(alpha * 1.0)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;
    canvas.drawCircle(Offset(x, dotY), diameter / 2, paint);
    canvas.drawCircle(Offset(x, dotY), diameter / 2, strokePaint);
    // 基于缩放级别和距离动态显示标题
    if (manager.zoomLevel > 5 && alpha > 0.6) {
      final textStyle = TextStyle(
        color: Color(0xFF8B4513).withOpacity(alpha), // 棕色字体
        fontSize: 10,
        fontWeight: FontWeight.w600,
        shadows: [Shadow(color: Colors.black26, blurRadius: 1)],
      );
      final textPainter = TextPainter(
        text: TextSpan(text: event.title, style: textStyle),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      );
      textPainter.layout(maxWidth: diameter * 3);
      textPainter.paint(
        canvas,
        Offset(x - textPainter.width / 2, dotY + diameter / 2 + 2),
      );
    }
  }

  // 改进的事件绘制方法
  void _drawEvent(Canvas canvas, Size size, SpaxisEvent event, int track) {
    // 计算事件透明度
    final double alpha = _calculateEventAlpha(event, size);
    if (alpha < 0.01) return; // 完全透明则不绘制
    final startX = manager.timeToX(event.startTime, size.width);
    final endX = event.endTime != null
        ? manager.timeToX(event.endTime!, size.width)
        : startX + math.max(20, 80 * manager.zoomLevel);
    // 动态轨道高度和位置（只和轨道数有关）
    final trackCountForHeight = trackCount.clamp(1, 5); // 1-5
    double trackHeight;
    switch (trackCountForHeight) {
      case 1:
        trackHeight = size.height / 10;
        break;
      case 2:
        trackHeight = size.height / 11;
        break;
      case 3:
        trackHeight = size.height / 12;
        break;
      case 4:
        trackHeight = size.height / 13;
        break;
      case 5:
        trackHeight = size.height / 14;
        break;
      default:
        trackHeight = size.height / 10;
    }
    final trackSpacing = trackHeight + 5;
    final maxVisibleTracks = ((size.height * 0.6) / trackSpacing).floor();
    final trackLevel = track;
    if (trackLevel >= maxVisibleTracks) return;
    final centerY = size.height / 2;
    final distanceFromAxis = 50.0;
    final y = centerY - distanceFromAxis - trackHeight - (trackLevel * trackSpacing);
    final viewportCenterTime = manager.xToTime(size.width / 2, size.width);
    final eventCenterTime = event.endTime != null
        ? event.startTime.add(event.endTime!.difference(event.startTime) ~/ 2)
        : event.startTime;
    final distanceMs = (eventCenterTime.millisecondsSinceEpoch - viewportCenterTime.millisecondsSinceEpoch).abs();
    final viewportDurationMs = manager.viewportDurationMs;
    final fadeThreshold = (viewportDurationMs * 0.5).toInt();
    double distanceAlpha = 1.0;
    if (distanceMs >= fadeThreshold) {
      distanceAlpha = 0.0;
    } else {
      distanceAlpha = 1.0 - (distanceMs / fadeThreshold);
      distanceAlpha = distanceAlpha.clamp(0.0, 1.0);
    }
    final eventColor = event.color.withOpacity(alpha * 0.85);
    final paint = Paint()
      ..color = eventColor
      ..style = PaintingStyle.fill;
    final strokePaint = Paint()
      ..color = event.color.withOpacity(math.min(1.0, alpha + 0.2))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.0;
    final leftBound = math.max(-50, startX);
    final rightBound = math.min(size.width + 50, endX);
    final rect = Rect.fromLTRB(
      leftBound.toDouble(),
      y,
      rightBound.toDouble(),
      y + trackHeight,
    );
    if (rect.right < 0 || rect.left > size.width) {
      return;
    }
    if (rightBound > leftBound && rightBound - leftBound > 5) {
      final cornerRadius =
          math.max(4.0, 8.0 * math.sqrt(manager.zoomLevel).clamp(0.5, 2.0));
      final rrect =
          RRect.fromRectAndRadius(rect, Radius.circular(cornerRadius));
      final shadowPaint = Paint()
        ..color = Colors.black.withOpacity(0.1 * alpha)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 2);
      canvas.drawRRect(rrect.shift(Offset(2, 2)), shadowPaint);
      canvas.drawRRect(rrect, paint);
      canvas.drawRRect(rrect, strokePaint);
      // 动态显示事件标题和描述
      final minWidthForText = 30;
      if (rect.width > minWidthForText) {
        // 基于透明度和缩放级别调整字体大小
        final fontSize = math.max(
          9.0, 
          12.0 * math.sqrt(manager.zoomLevel).clamp(0.7, 1.5) * alpha
        );
        final textStyle = TextStyle(
          color: _getContrastColor(eventColor).withOpacity(alpha),
          fontSize: fontSize,
          fontWeight: FontWeight.w600,
          shadows: [Shadow(color: Colors.black26, blurRadius: 1)],
        );
        // 当事件框足够宽且透明度足够高时才显示标题
        if (rect.width > 50 && alpha > 0.4) {
          final textPainter = TextPainter(
            text: TextSpan(text: event.title, style: textStyle),
            textDirection: TextDirection.ltr,
            maxLines: 1,
            ellipsis: '...',
          );
          final maxTextWidth = rect.width - 12;
          textPainter.layout(maxWidth: maxTextWidth);
          final visibleLeft = math.max(rect.left, 0.0);
          final visibleRight = math.min(rect.right, size.width);
          final visibleWidth = visibleRight - visibleLeft;
          double centerX;
          if (visibleWidth >= textPainter.width + 8) {
            centerX = (visibleLeft + visibleRight) / 2;
          } else {
            centerX = rect.left + rect.width / 2;
          }
          final textY = rect.top + (rect.height - textPainter.height) / 2;
          textPainter.paint(
            canvas,
            Offset(centerX - textPainter.width / 2, textY),
          );
        }
        // 当缩放级别足够高且事件框足够大时才显示描述
        if (manager.zoomLevel > 8 && rect.height > 40 && rect.width > 100 && alpha > 0.6) {
          _drawEventDetails(canvas, rect, event, alpha);
        }
      }
    }
  }

  // 改进的事件详情绘制
  void _drawEventDetails(Canvas canvas, Rect rect, SpaxisEvent event, double alpha) {
    if (event.description.isEmpty) return;
    final detailStyle = TextStyle(
      color: _getContrastColor(event.color).withOpacity(alpha * 0.8),
      fontSize: 9 * math.min(1.2, manager.zoomLevel / 10),
      fontWeight: FontWeight.normal,
    );
    final detailPainter = TextPainter(
      text: TextSpan(text: event.description, style: detailStyle),
      textDirection: TextDirection.ltr,
      maxLines: 2,
      ellipsis: '...',
    );
    detailPainter.layout(maxWidth: rect.width - 12);
    detailPainter.paint(
      canvas,
      Offset(rect.left + 6, rect.bottom - detailPainter.height - 4),
    );
  }

  void _drawCurrentTimeIndicator(Canvas canvas, Size size) {
    final now = DateTime.now();
    final x = manager.timeToX(now, size.width);

    if (x >= -10 && x <= size.width + 10) {
      // 绘制主指示线
      final paint = Paint()
        ..color = Colors.red[600]!
        ..strokeWidth = 3;

      canvas.drawLine(
        Offset(x, 0),
        Offset(x, size.height),
        paint,
      );

      // 绘制顶部标记
      final trianglePaint = Paint()
        ..color = Colors.red[600]!
        ..style = PaintingStyle.fill;

      final trianglePath = Path();
      trianglePath.moveTo(x, 0);
      trianglePath.lineTo(x - 8, 16);
      trianglePath.lineTo(x + 8, 16);
      trianglePath.close();

      canvas.drawPath(trianglePath, trianglePaint);

      // 绘制"现在"标签
      final textStyle = TextStyle(
        color: Colors.red[700],
        fontSize: 12,
        fontWeight: FontWeight.bold,
      );

      final textPainter = TextPainter(
        text: TextSpan(text: '现在', style: textStyle),
        textDirection: TextDirection.ltr,
      );
      textPainter.layout();

      // 标签背景
      final labelRect = Rect.fromCenter(
        center: Offset(x, 30),
        width: textPainter.width + 8,
        height: textPainter.height + 4,
      );

      final bgPaint = Paint()
        ..color = Colors.white.withOpacity(0.9)
        ..style = PaintingStyle.fill;

      canvas.drawRRect(
        RRect.fromRectAndRadius(labelRect, Radius.circular(4)),
        bgPaint,
      );

      textPainter.paint(
        canvas,
        Offset(x - textPainter.width / 2, 22),
      );
    }
  }

  // 获取对比色
  Color _getContrastColor(Color backgroundColor) {
    final luminance = backgroundColor.computeLuminance();
    return luminance > 0.5 ? Colors.black87 : Colors.white;
  }

  @override
  bool shouldRepaint(TimelinePainter oldDelegate) {
    return true;
  }
}

class EventEditDialog extends StatefulWidget {
  final SpaxisManager manager;
  final DateTime initialTime;
  final SpaxisEvent? event;

  const EventEditDialog({
    Key? key,
    required this.manager,
    required this.initialTime,
    this.event,
  }) : super(key: key);

  @override
  _EventEditDialogState createState() => _EventEditDialogState();
}

class _EventEditDialogState extends State<EventEditDialog> {
  late TextEditingController _titleController;
  late TextEditingController _descriptionController;
  late DateTime _startTime;
  DateTime? _endTime;
  Color _selectedColor = Colors.blue;
  bool _isPointEvent = false; // 默认时间段

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.event?.title ?? '');
    _descriptionController =
        TextEditingController(text: widget.event?.description ?? '');
    _startTime = widget.event?.startTime ?? widget.initialTime;
    _endTime = widget.event?.endTime ?? _startTime.add(Duration(days: 1)); // 默认1天
    _selectedColor = widget.event?.color ?? Colors.blue;
    _isPointEvent = widget.event?.endTime == null ? false : false; // 新建默认时间段
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.event == null ? '添加事件' : '编辑事件'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _titleController,
              decoration: InputDecoration(labelText: '事件标题'),
            ),
            SizedBox(height: 16),
            TextField(
              controller: _descriptionController,
              decoration: InputDecoration(labelText: '描述'),
              maxLines: 3,
            ),
            SizedBox(height: 16),
            Row(
              children: [
                Text('事件类型: '),
                Switch(
                  value: !_isPointEvent,
                  onChanged: (value) {
                    setState(() {
                      _isPointEvent = !value;
                      if (_isPointEvent) {
                        _endTime = null;
                      } else {
                        _endTime = _startTime.add(Duration(days: 1));
                      }
                    });
                  },
                ),
                Text(_isPointEvent ? '时间点' : '时间段'),
              ],
            ),
            SizedBox(height: 16),
            ListTile(
              title: Text('开始时间'),
              subtitle: Text(
                  '${_startTime.year}/${_startTime.month}/${_startTime.day}'),
              trailing: Icon(Icons.calendar_today),
              onTap: () async {
                final date = await showDatePicker(
                  context: context,
                  initialDate: _startTime,
                  firstDate: DateTime(2000),
                  lastDate: DateTime(2100),
                );
                if (date != null) {
                  setState(() {
                    _startTime = date;
                  });
                }
              },
            ),
            if (!_isPointEvent)
              ListTile(
                title: Text('结束时间'),
                subtitle: Text(_endTime != null
                    ? '${_endTime!.year}/${_endTime!.month}/${_endTime!.day}'
                    : '未设置'),
                trailing: Icon(Icons.calendar_today),
                onTap: () async {
                  final date = await showDatePicker(
                    context: context,
                    initialDate: _endTime ?? _startTime.add(Duration(days: 1)),
                    firstDate: _startTime,
                    lastDate: DateTime(2100),
                  );
                  if (date != null) {
                    setState(() {
                      _endTime = date;
                    });
                  }
                },
              ),
            SizedBox(height: 16),
            Wrap(
              children: [
                Colors.blue,
                Colors.green,
                Colors.orange,
                Colors.red,
                Colors.purple,
                Colors.pink,
              ].map((color) {
                return GestureDetector(
                  onTap: () {
                    setState(() {
                      _selectedColor = color;
                    });
                  },
                  child: Container(
                    width: 40,
                    height: 40,
                    margin: EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                      border: _selectedColor == color
                          ? Border.all(color: Colors.black, width: 3)
                          : null,
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text('取消'),
        ),
        if (widget.event != null)
          TextButton(
            onPressed: () {
              widget.manager.removeEvent(widget.event!.id);
              Navigator.of(context).pop();
            },
            child: Text('删除', style: TextStyle(color: Colors.red)),
          ),
        ElevatedButton(
          onPressed: _saveEvent,
          child: Text('保存'),
        ),
      ],
    );
  }

  void _saveEvent() {
    if (_titleController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('请输入事件标题')),
      );
      return;
    }

    final event = SpaxisEvent(
      id: widget.event?.id ?? DateTime.now().millisecondsSinceEpoch.toString(),
      title: _titleController.text.trim(),
      startTime: _startTime,
      endTime: _isPointEvent ? null : _endTime,
      description: _descriptionController.text.trim(),
      color: _selectedColor,
    );

    if (widget.event == null) {
      widget.manager.addEvent(event);
    } else {
      widget.manager.updateEvent(event);
    }

    Navigator.of(context).pop();
  }
}

class EventDetailsDialog extends StatelessWidget {
  final SpaxisEvent event;
  final SpaxisManager manager;

  const EventDetailsDialog({
    Key? key,
    required this.event,
    required this.manager,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(event.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (event.description.isNotEmpty) ...[
            Text('描述:', style: TextStyle(fontWeight: FontWeight.bold)),
            Text(event.description),
            SizedBox(height: 16),
          ],
          Text('开始时间:', style: TextStyle(fontWeight: FontWeight.bold)),
          Text(
              '${event.startTime.year}年${event.startTime.month}月${event.startTime.day}日'),
          if (event.endTime != null) ...[
            SizedBox(height: 8),
            Text('结束时间:', style: TextStyle(fontWeight: FontWeight.bold)),
            Text(
                '${event.endTime!.year}年${event.endTime!.month}月${event.endTime!.day}日'),
            SizedBox(height: 8),
            Text('持续时间:', style: TextStyle(fontWeight: FontWeight.bold)),
            Text('${event.endTime!.difference(event.startTime).inDays}天'),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text('关闭'),
        ),
        ElevatedButton(
          onPressed: () {
            Navigator.of(context).pop();
            showDialog(
              context: context,
              builder: (context) => EventEditDialog(
                manager: manager,
                initialTime: event.startTime,
                event: event,
              ),
            );
          },
          child: Text('编辑'),
        ),
      ],
    );
  }
}

