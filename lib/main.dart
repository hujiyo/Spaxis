import 'dart:convert';
import 'package:provider/provider.dart';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter/services.dart';

import 'package:path_provider/path_provider.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:intl/intl.dart';
import 'package:collection/collection.dart';

// 文本解析工具类
class TextParser {
  // 支持的日期格式
  static final List<DateFormat> dateFormats = [
    DateFormat('yyyy-MM-dd'),
    DateFormat('yyyy/MM/dd'),
    DateFormat('MM-dd-yyyy'),
    DateFormat('dd/MM/yyyy'),
    DateFormat('yyyy年MM月dd日'),
    DateFormat('MM月dd日'),
    DateFormat('yyyy-MM'),
    DateFormat('yyyy年MM月'),
  ];

  // 解析文本提取事件
  static List<SpaxisEvent> parseText(String text) {
    final events = <SpaxisEvent>[];
    final lines = text.split(RegExp(r'[\n。；;！!?？]')).where((l) => l.trim().isNotEmpty);
    
    for (final line in lines) {
      final trimmedLine = line.trim();
      if (trimmedLine.isEmpty) continue;
      
      // 提取日期
      DateTime? startTime;
      DateTime? endTime;
      String content = trimmedLine;
      
      // 尝试匹配各种日期格式
      for (final format in dateFormats) {
        try {
          // 查找日期字符串
          final match = RegExp(format.pattern).firstMatch(trimmedLine);
          if (match != null) {
            final matchedText = match.group(0)!; // 非空断言
              if (matchedText.isNotEmpty) { // 修正缩进并添加空字符串检查
                startTime = format.parse(matchedText);
                endTime = startTime.add(Duration(days: 1));
                content = trimmedLine.replaceAll(matchedText, '').trim();
                break;
              }
          }
        } catch (_) {
          continue;
        }
      }
      
      // 如果没有找到明确日期，使用当前日期
      startTime ??= DateTime.now();
      endTime ??= startTime.add(Duration(days: 1));
      
      // 生成标题（取前15个字或根据关键词）
      final title = content.length > 15 ? content.substring(0, 15) + '...' : content;
      
      // 创建事件对象
      events.add(SpaxisEvent(
        id: UniqueKey().toString(),
        title: title,
        startTime: startTime,
        endTime: endTime,
        description: content,
        color: _getRandomColor(),
      ));
    }
    
    return events;
  }
  
  // 生成随机颜色用于事件区分
  static Color _getRandomColor() {
    final colors = [
      Colors.blue, Colors.green, Colors.orange, Colors.purple,
      Colors.red, Colors.teal, Colors.indigo, Colors.amber
    ];
    return colors[math.Random().nextInt(colors.length)];
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // 请求相册权限
  await Permission.photos.request();
  runApp(SpaxisApp());
}

class ReviewSettingsPage extends StatefulWidget {

  const ReviewSettingsPage({super.key});

  @override
  _ReviewSettingsPageState createState() => _ReviewSettingsPageState();
}

class _ReviewSettingsPageState extends State<ReviewSettingsPage> {
  late List<SpaxisEvent> _events;
  final List<String> _musicOptions = ['无音乐', '背景音乐1', '背景音乐2', '背景音乐3', '背景音乐4', '背景音乐5'];
  // 存储每个事件的音乐选择，键为事件ID，值为音乐名称
  Map<String, String> _eventMusicSelections = {};
  // 存储每个事件的音乐启用状态
  Map<String, bool> _eventMusicEnabled = {};

  @override
  void initState() {
    super.initState();
    final spaxisManager = Provider.of<SpaxisManager>(context, listen: false);
    _events = List.from(spaxisManager.events);
    // 初始化每个事件的音乐设置
    _events.forEach((event) {
      _eventMusicSelections[event.id] = '无音乐';
      _eventMusicEnabled[event.id] = true;
    });
  }

  // 事件确认对话框
  void _showEventsConfirmationDialogV2(BuildContext context, List<SpaxisEvent> events) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog( // 确保仅包含 context 和 builder 两个命名参数
      title: Text('确认事件信息'),
      content: Container(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            children: events.map((event) {
              return Card(
                margin: EdgeInsets.symmetric(vertical: 8),
                child: Padding(
                  padding: EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('标题: ${event.title}'),
                      Text('时间: ${DateFormat.yMd().add_jm().format(event.startTime)}'),
                      TextField(
                        decoration: InputDecoration(labelText: '描述'),
                        onChanged: (value) => event.description = value,
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('取消'),
        ),
        TextButton(
          onPressed: () {
            final spaxisManager = Provider.of<SpaxisManager>(context, listen: false);
            events.forEach((event) => spaxisManager.addEvent(event));
            Navigator.pop(context);
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('成功添加 ${events.length} 个事件')),
            );
          },
          child: Text('确认添加'),
        )
      ],
    ),
    );
  }
  }  

  // 添加事件确认对话框实现
  void _showEventsConfirmationDialog(BuildContext context, List<SpaxisEvent> events) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('确认事件信息'),
        content: Container(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              children: events.map((event) {
                return Card(
                  margin: EdgeInsets.symmetric(vertical: 8),
                  child: Padding(
                    padding: EdgeInsets.all(12),
                    child: Text(event.title),
                  ),
                );
              }).toList(),
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text('取消')),
          TextButton(onPressed: () {}, child: Text('确认')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('回顾设置')),
      body: Padding(
        padding: EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children:[
            Text('事件顺序设置', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            Expanded(
              child: ReorderableListView(
                children: _events.map((event) => ListTile(
                  key: Key(event.id),
                  title: Text(event.title),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('${event.startTime.year}-${event.startTime.month}-${event.startTime.day}'),
                      // 添加音乐选择控件
                      Row(
                        children: [
                          Checkbox(
                            value: _eventMusicEnabled[event.id] ?? true,
                            onChanged: (value) => setState(() {
                              _eventMusicEnabled[event.id] = value!;
                            }),
                            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          Text('音乐:', style: TextStyle(fontSize: 14)),
                          SizedBox(width: 8),
                          Expanded(
                            child: DropdownButton<String>(
                              value: _eventMusicSelections[event.id],
                              items: _musicOptions.map((music) => DropdownMenuItem(
                                value: music,
                                child: Text(music, style: TextStyle(fontSize: 14)),
                              )).toList(),
                              onChanged: _eventMusicEnabled[event.id] ?? true
                                  ? (value) => setState(() {
                                      _eventMusicSelections[event.id] = value!;
                                    })
                                  : null,
                              isExpanded: true,
                              underline: SizedBox(),
                              style: TextStyle(fontSize: 14, color: Colors.black87),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                )).toList(),
                onReorder: (oldIndex, newIndex) {
                  setState(() {
                    if (oldIndex < newIndex) newIndex--;
                    final item = _events.removeAt(oldIndex);
                    _events.insert(newIndex, item);
                  });
                },
              ),
            ),

          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        child: Icon(Icons.play_arrow),
        onPressed: () {
          // 这里将实现播放回顾功能
          Navigator.push(
            context,
            MaterialPageRoute(builder: (context) => ReviewPlayerPage(
              events: _events,
              eventMusicSelections: _eventMusicSelections,
              eventMusicEnabled: _eventMusicEnabled,
            )),
          );
        },
      ),
    );
  }
}

class ReviewPlayerPage extends StatefulWidget {
  final List<SpaxisEvent> events;
  final Map<String, String> eventMusicSelections;
  final Map<String, bool> eventMusicEnabled;

  const ReviewPlayerPage({
    super.key,
    required this.events,
    required this.eventMusicSelections,
    required this.eventMusicEnabled,
  });

  @override
  _ReviewPlayerPageState createState() => _ReviewPlayerPageState();
}

class _ReviewPlayerPageState extends State<ReviewPlayerPage> {
  late AudioPlayer _audioPlayer;
  bool _autoPlay = false; // 自动播放开关状态
  bool _isPlaying = false;
  Duration _currentPosition = Duration.zero;
  Duration _totalDuration = Duration.zero;
  int _currentEventIndex = 0;
  bool _musicEnabled = true; // 背景音乐开关状态
  List<SpaxisEvent> _events = []; // 事件列表
  SpaxisEvent? _currentEvent;
  ImageProvider? _backgroundImage;

  @override
  void initState() {
    super.initState();
    _audioPlayer = AudioPlayer();
    _initAudioPlayer();
    _loadEvents();
  }

  Future<void> _initAudioPlayer() async {
    await _audioPlayer.setReleaseMode(ReleaseMode.stop);

    _audioPlayer.onDurationChanged.listen((duration) {
      setState(() => _totalDuration = duration);
    });

    _audioPlayer.onPositionChanged.listen((position) {
      setState(() => _currentPosition = position);
    });

    _audioPlayer.onPlayerComplete.listen((_) {
      setState(() => _isPlaying = false);
      if (_autoPlay) {
    _nextEvent(); // 自动播放下一个事件
  }
    });
  }

  Future<void> _loadEvents() async {
    // 加载事件数据
    setState(() {
      _events = widget.events; // 从构造函数获取事件列表
      if (_events.isNotEmpty) {
        _currentEventIndex = 0;
        _currentEvent = _events[_currentEventIndex];
        _loadBackgroundImage();
        if (_musicEnabled && _currentEvent?.backgroundMusicPath != null) {
          _playBackgroundMusic();
        }
      }
    });
  }

  Future<void> _loadBackgroundImage() async {
    if (_currentEvent?.backgroundImagePath != null) {
      setState(() {
        _backgroundImage = FileImage(File(_currentEvent!.backgroundImagePath!));
      });
    }
  }

  Future<void> _playBackgroundMusic() async {
    if (_currentEvent?.backgroundMusicPath != null) {
      await _audioPlayer.play(DeviceFileSource(_currentEvent!.backgroundMusicPath!));
      setState(() => _isPlaying = true);
    }
  }

  void _nextEvent() {
    if (_currentEventIndex < _events.length - 1) {
      setState(() {
        _currentEventIndex++;
        _currentEvent = _events[_currentEventIndex];
        _loadBackgroundImage();
        _audioPlayer.stop();
        if (_musicEnabled && _currentEvent?.backgroundMusicPath != null) {
          _playBackgroundMusic();
        }
      });
    } else if (_autoPlay) {
      // 自动播放循环到第一个事件
      setState(() {
        _currentEventIndex = 0;
        _currentEvent = _events[_currentEventIndex];
        _loadBackgroundImage();
        _audioPlayer.stop();
        if (_musicEnabled && _currentEvent?.backgroundMusicPath != null) {
          _playBackgroundMusic();
        }
      });
    }
  }

  void _prevEvent() {
    if (_currentEventIndex > 0) {
      setState(() {
        _currentEventIndex--;
        _currentEvent = _events[_currentEventIndex];
        _loadBackgroundImage();
        _audioPlayer.stop();
        if (_musicEnabled && _currentEvent?.backgroundMusicPath != null) {
          _playBackgroundMusic();
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _currentEvent == null ? Center(child: CircularProgressIndicator()) : Stack(
        children: [
            // 背景图片
            _buildBackgroundImage(),
            // 事件内容
            _buildEventContent(),
            // 左右切换手势区域
            _buildNavigationGestures(),
            _buildTopControls(), // 确保这些方法在类内部可见
            _buildBottomControls(),
          ],
      ),
    );
  }

  Widget _buildBackgroundImage() {
    return _backgroundImage != null ? Container(
      decoration: BoxDecoration(
        image: DecorationImage(
          image: _backgroundImage!,
          fit: BoxFit.cover,
          colorFilter: ColorFilter.mode(Colors.black54, BlendMode.darken), // 暗化背景确保文字可读性
        ),
      ),
    ) : Container(color: Colors.black);
  }

  Widget _buildEventContent() {
    return Column(
      children: [
        // 标题放在最上方
        Padding(
          padding: EdgeInsets.only(top: 80, left: 24, right: 24),
          child: Text(
            _currentEvent!.title,
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.bold,
              color: Colors.white,
              shadows: [Shadow(color: Colors.black, blurRadius: 4)],
            ),
            textAlign: TextAlign.center,
          ),
        ),
        // 描述放在界面下方四分之一处
        Expanded(
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: EdgeInsets.only(bottom: MediaQuery.of(context).size.height / 4, left: 24, right: 24),
              child: Text(
                _currentEvent!.description,
                style: TextStyle(
                  fontSize: 18,
                  color: Colors.white,
                  shadows: [Shadow(color: Colors.black, blurRadius: 4)],
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildNavigationGestures() {
    return Row(
      children: [
        // 左侧点击区域
        Expanded(
          child: GestureDetector(
            onTap: _prevEvent,
            child: Container(color: Colors.transparent),
          ),
        ),
        // 右侧点击区域
        Expanded(
          child: GestureDetector(
            onTap: _nextEvent,
            child: Container(color: Colors.transparent),
          ),
        ),
      ],
    );
  }

  Widget _buildTopControls() {
  return Align(
    alignment: Alignment.topRight,
    child: Padding(
      padding: EdgeInsets.only(top: 40, right: 20),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 音乐开关按钮
          Row(
            children: [
              Icon(Icons.music_note, color: Colors.white, size: 24),
              Switch(
                value: _musicEnabled,
                onChanged: (value) {
                  setState(() => _musicEnabled = value);
                  if (value && _currentEvent?.backgroundMusicPath != null) {
                    _playBackgroundMusic();
                  } else {
                    _audioPlayer.pause();
                  }
                },
                activeColor: Colors.blue,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ],
          ),
          SizedBox(width: 16),
          // 退出按钮
          IconButton(
            icon: Icon(Icons.close, color: Colors.white, size: 28),
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
    ),
  );
}

  Widget _buildBottomControls() {
    return Align(
      alignment: Alignment.bottomRight,
      child: Padding(
        padding: EdgeInsets.only(bottom: 40, right: 40),
        child: Row(
          children: [
            Icon(Icons.play_arrow, color: Colors.white),
            Switch(
              value: _autoPlay,
              onChanged: (value) => setState(() => _autoPlay = value),
              activeColor: Colors.blue,
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _audioPlayer.dispose();
    super.dispose();
  }
}


class SpaxisApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '命迹',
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
  String? backgroundImagePath; // 新增背景图片路径属性
  String? backgroundMusicPath; // 背景音乐路径属性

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
    this.backgroundImagePath, // 添加到构造函数
    this.backgroundMusicPath, // 背景音乐路径参数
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
    'background_image_path': backgroundImagePath, // 添加到JSON序列化
    'background_music_path': backgroundMusicPath, // 添加背景音乐路径到JSON
  };
  }

  factory SpaxisEvent.fromJson(Map<String, dynamic> json) {
    return SpaxisEvent(
      id: json['id'],
      title: json['title']!,
      startTime: DateTime.parse(json['start_time']),
      endTime:
          json['end_time'] != null ? DateTime.parse(json['end_time']) : null,
      description: json['description'] ?? '',
      tags: List<String>.from(json['tags'] ?? []),
      priority: json['priority'] ?? 1,
      color: Color(json['color'] ?? Colors.blue.value),
      minZoomLevel: (json['min_zoom_level'] ?? 1.0).toDouble(),
      backgroundImagePath: json['background_image_path'], // 从JSON反序列化
      backgroundMusicPath: json['background_music_path'], // 从JSON反序列化背景音乐路径
    );
  }
}

class SpaxisManager extends ChangeNotifier {
  List<SpaxisEvent> _events = [];
  DateTime _viewportStart = DateTime.now().subtract(Duration(days: 365));
  DateTime _viewportEnd = DateTime.now().add(Duration(days: 365));
  double _zoomLevel = 1.0;
  SpaxisEvent? _selectedEvent;
  String _timelineName = "我的事件线"; // 只保留这一个声明

  int _trackCount = 1;
  int get trackCount => _trackCount;
  set trackCount(int value) {
    if (_trackCount != value) {
      _trackCount = value.clamp(1, 5);
      notifyListeners();
    }
  }

  // 添加时间线名称的getter和setter
  String get timelineName => _timelineName;
  set timelineName(String name) {
    if (_timelineName != name) {
      _timelineName = name;
      notifyListeners();
      _saveToFile();
    }
  }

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

  // 获取所有缩放档位（与TimeUnitConfig顺序一致）
  List<TimeUnitConfig> get zoomLevels => TimeUnitConfig.configs;

  // 获取当前缩放档位索引
  int get currentZoomLevelIndex {
    for (int i = 0; i < zoomLevels.length; i++) {
      if (_zoomLevel >= zoomLevels[i].minZoomLevel && _zoomLevel <= zoomLevels[i].maxZoomLevel) {
        return i;
      }
    }
    // 超出范围时返回最接近的
    if (_zoomLevel < zoomLevels.first.minZoomLevel) return 0;
    return zoomLevels.length - 1;
  }

  // 切换到下一个缩放档位（放大）
  void zoomInByLevel(double centerX, double canvasWidth) {
    int idx = currentZoomLevelIndex;
    if (idx <= 0) return; // 已是最大档
    final next = zoomLevels[idx - 1];
    _setZoomLevelByUnit(next, centerX, canvasWidth);
  }

  // 切换到上一个缩放档位（缩小）
  void zoomOutByLevel(double centerX, double canvasWidth) {
    int idx = currentZoomLevelIndex;
    if (idx >= zoomLevels.length - 1) return; // 已是最小档
    final next = zoomLevels[idx + 1];
    _setZoomLevelByUnit(next, centerX, canvasWidth);
  }

  // 以视口中心为基准切换缩放级别
  void _setZoomLevelByUnit(TimeUnitConfig unit, double centerX, double canvasWidth) {
    final currentDuration = viewportDurationMs;
    if (canvasWidth <= 0 || currentDuration <= 0) return;
    // 以中心点为基准，调整视口
    final centerRatio = centerX / canvasWidth;
    final centerTime = _viewportStart.add(Duration(milliseconds: (currentDuration * centerRatio).round()));
    final newDuration = unit.duration.inMilliseconds * 6; // 让每档大致显示6个单位
    final halfNewDuration = (newDuration / 2).round();
    final newStart = centerTime.subtract(Duration(milliseconds: halfNewDuration));
    final newEnd = centerTime.add(Duration(milliseconds: halfNewDuration));
    _viewportStart = newStart;
    _viewportEnd = newEnd;
    setZoomLevel((unit.minZoomLevel + unit.maxZoomLevel) / 2);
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
      final file = File('${directory.path}/spaxis_data.json');
      
      final data = {
        'events': _events.map((e) => e.toJson()).toList(),
        'viewportStart': _viewportStart.toIso8601String(),
        'viewportEnd': _viewportEnd.toIso8601String(),
        'zoomLevel': _zoomLevel,
        'timelineName': _timelineName, // 保存时间线名称
      };
      await file.writeAsString(jsonEncode(data));
    } catch (e) {
      print('保存文件失败: $e');
    }
  }

  Future<void> loadFromFile() async {
    try {
      final directory = await getApplicationDocumentsDirectory();
      final file = File('${directory.path}/spaxis_data.json');
      
      if (await file.exists()) {
        final contents = await file.readAsString();
        final json = jsonDecode(contents);
        
        _events = (json['events'] as List)
            .map((e) => SpaxisEvent.fromJson(e))
            .toList();
        
        if (json.containsKey('viewportStart')) {
          _viewportStart = DateTime.parse(json['viewportStart']);
        }
        if (json.containsKey('viewportEnd')) {
          _viewportEnd = DateTime.parse(json['viewportEnd']);
        }
        if (json.containsKey('zoomLevel')) {
          _zoomLevel = json['zoomLevel'].toDouble();
        }
        if (json.containsKey('timelineName')) { // 加载时间线名称
          _timelineName = json['timelineName'] ?? '我的事件线';
        }
        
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
        backgroundMusicPath: 'assets/music/default.mp3',
      ),
      SpaxisEvent(
        id: '2',
        title: '生日',
        startTime: DateTime(now.year, 6, 15),
        description: '我的生日',
        color: Colors.pink,
        minZoomLevel: 2.0,
        backgroundMusicPath: 'assets/music/default.mp3',
      ),
      SpaxisEvent(
        id: '3',
        title: '大学四年',
        startTime: DateTime(2020, 9, 1),
        endTime: DateTime(2024, 6, 30),
        description: '大学生涯',
        color: Colors.green,
        minZoomLevel: 0.1,
        backgroundMusicPath: 'assets/music/default.mp3',
      ),
      SpaxisEvent(
        id: '4',
        title: '今天',
        startTime: now,
        description: '今天的标记',
        color: Colors.red,
        minZoomLevel: 1.0,
        backgroundMusicPath: 'assets/music/default.mp3',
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

  void _showRenameDialog(BuildContext context) {
    final TextEditingController controller = TextEditingController(
      text: _manager.timelineName,
    );

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('命名事件线'),
        content: TextField(
          controller: controller,
          decoration: InputDecoration(
            hintText: '请输入事件线名称',
          ),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('取消'),
          ),
          TextButton(
            onPressed: () {
              if (controller.text.trim().isNotEmpty) {
                setState(() {
                  _manager.timelineName = controller.text.trim();
                });
              }
              Navigator.pop(context);
            },
            child: Text('保存'),
          ),
        ],
      ),
    );
  }

  // 添加导入对话框方法
  void _showImportDialog(BuildContext context) {
    final TextEditingController controller = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('导入事件文本'),
        content: TextField(
          controller: controller,
          decoration: InputDecoration(
            hintText: '请输入事件描述文本...',
            border: OutlineInputBorder(),
          ),
          maxLines: 5,
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('取消'),
          ),
          TextButton(
            onPressed: () async {
              if (controller.text.trim().isNotEmpty) {
                // 解析文本提取事件
                final events = TextParser.parseText(controller.text.trim());
                
                // 关闭当前对话框
                Navigator.pop(context);
                
                // 显示事件确认对话框
                if (events.isNotEmpty) {
                  _showEventsConfirmationDialog(context, events);
                }
              }
            },
            child: Text('解析'),
          ),
        ],
      ),
    );
  }

  // 添加事件确认对话框实现
  void _showEventsConfirmationDialog(BuildContext context, List<SpaxisEvent> events) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('确认事件信息'),
        content: Container(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              children: events.map((event) {
                return Card(
                  margin: EdgeInsets.symmetric(vertical: 8),
                  child: Padding(
                    padding: EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TextFormField(
                          initialValue: event.title,
                          decoration: InputDecoration(
                            labelText: '事件标题',
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (value) => event.title = value,
                        ),
                        SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: TextFormField(
                                initialValue: DateFormat('yyyy-MM-dd').format(event.startTime),
                                decoration: InputDecoration(
                                  labelText: '开始时间',
                                  border: OutlineInputBorder(),
                                ),
                                onChanged: (value) {
                                  try {
                                    event.startTime = DateFormat('yyyy-MM-dd').parse(value);
                                  } catch (_) {}
                                },
                              ),
                            ),
                            SizedBox(width: 8),
                            Expanded(
                              child: TextFormField(
                                initialValue: DateFormat('yyyy-MM-dd').format(event.endTime!),
                                decoration: InputDecoration(
                                  labelText: '结束时间',
                                  border: OutlineInputBorder(),
                                ),
                                onChanged: (value) {
                                  try {
                                    event.endTime = DateFormat('yyyy-MM-dd').parse(value);
                                  } catch (_) {}
                                },
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: 8),
                        TextFormField(
                          initialValue: event.description,
                          decoration: InputDecoration(
                            labelText: '事件描述',
                            border: OutlineInputBorder(),
                          ),
                          maxLines: 2,
                          onChanged: (value) => event.description = value,
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('取消'),
          ),
          TextButton(
            onPressed: () {
              final spaxisManager = Provider.of<SpaxisManager>(context, listen: false);
              // 添加所有事件到时间线
              events.forEach((event) => spaxisManager.addEvent(event));
              Navigator.pop(context);
              
              // 显示成功提示
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('成功添加 ${events.length} 个事件')),
              );
            },
            child: Text('添加事件'),
          ),
        ],
      ),
    );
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
            child: Stack(
              children: [
                Column(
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
                // 左下角日期上方一段距离的缩放按钮
                Positioned(
                  left: 24,
                  bottom: 180, // 比缩放按钮更高，保证在其上方
                  child: AnimatedBuilder(
                    animation: _manager,
                    builder: (context, child) {
                      return Column(
                        children: [
                          _ZoomButton(
                            icon: Icons.access_time,
                            onTap: () {
                              final now = DateTime.now();
                              // 以当前时间为中心，跨度6小时（时级）
                              final start = now.subtract(Duration(hours: 3));
                              final end = now.add(Duration(hours: 3));
                              _manager.setViewport(start, end);
                              // 设置缩放级别为“时级”
                              // 查找时级缩放区间
                              final hourConfig = TimeUnitConfig.configs.firstWhere((c) => c.unit == TimeUnit.hour);
                              _manager.setZoomLevel((hourConfig.minZoomLevel + hourConfig.maxZoomLevel) / 2);
                            },
                          ),
                          SizedBox(height: 18),
                        ],
                      );
                    },
                  ),
                ),
                // 左下角日期上方一段距离的缩放按钮
                Positioned(
                  left: 24,
                  bottom: 100, // 距离底部100像素，保证在日期上方
                  child: AnimatedBuilder(
                    animation: _manager,
                    builder: (context, child) {
                      final idx = _manager.currentZoomLevelIndex;
                      return Column(
                        children: [
                          _ZoomButton(
                            icon: Icons.add,
                            onTap: idx > 0
                                ? () {
                                    final RenderBox? box = context.findRenderObject() as RenderBox?;
                                    final width = box?.size.width ?? MediaQuery.of(context).size.width;
                                    _manager.zoomInByLevel(width / 2, width);
                                  }
                                : null,
                          ),
                          SizedBox(height: 12),
                          _ZoomButton(
                            icon: Icons.remove,
                            onTap: idx < _manager.zoomLevels.length - 1
                                ? () {
                                    final RenderBox? box = context.findRenderObject() as RenderBox?;
                                    final width = box?.size.width ?? MediaQuery.of(context).size.width;
                                    _manager.zoomOutByLevel(width / 2, width);
                                  }
                                : null,
                          ),
                        ],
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
            icon: Icon(Icons.home),
            label: '命迹',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.settings),
            label: '设置',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.person),
            label: '用户',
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
            child: Row(
            children: [
              // 添加命名按钮
              ElevatedButton(
            onPressed: () => _showRenameDialog(context), // 修复方法调用
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.blue,
              padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              textStyle: TextStyle(fontSize: 14),
            ),
            child: Text(
              _manager.timelineName.isEmpty ? '命名时间线' : _manager.timelineName,
              overflow: TextOverflow.ellipsis,
            ),
          ),
              SizedBox(width: 16),
            // 添加导入按钮
            ElevatedButton(
              onPressed: () => _showImportDialog(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green,
                padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                textStyle: TextStyle(fontSize: 14),
              ),
              child: Text('导入'),
            ),
            SizedBox(width: 16),
              // 添加回顾按钮
              ElevatedButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => ReviewSettingsPage()),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.purple,
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  textStyle: TextStyle(fontSize: 14),
                ),
                child: Text('回顾'),
              ),
              SizedBox(width: 16),
              // 原有的信息文本
              Text(
                '缩放: ${_manager.zoomLevel.toStringAsFixed(1)}x  |  事件数: ${_manager.events.length}  |  可见: ${_manager.getVisibleEvents().length}',
                style: TextStyle(
                  color: Colors.grey[600],
                  fontSize: 12,
                ),
              ),
            ],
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
class _TimelineCanvasState extends State<TimelineCanvas> with SingleTickerProviderStateMixin {
  double _lastPanX = 0;
  double _lastScale = 1.0;
  bool _isPanning = false;

  AnimationController? _inertiaController;
  Animation<double>? _inertiaAnimation;
  double _lastInertiaValue = 0.0;

  @override
  void initState() {
    super.initState();
    _inertiaController = AnimationController(vsync: this);
  }

  @override
  void dispose() {
    _inertiaController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onScaleStart: (details) {
        _lastScale = 1.0;
        _lastPanX = details.localFocalPoint.dx;
        _isPanning = false;
        _inertiaController?.stop(); // 立即停止动画，防止冲突
        // _lastPanViewport = 0.0;
        _lastInertiaValue = 0.0; // 保证惯性动画起点归零
      },
      onScaleUpdate: (details) {
        if ((details.scale - _lastScale).abs() > 0.01) {
          final scaleFactor = details.scale / _lastScale;
          widget.manager.zoomViewport(
            scaleFactor,
            context.size!.width / 2,
            context.size!.width,
          );
          _lastScale = details.scale;
          _isPanning = false;
        }
        if (!_isPanning && details.scale == 1.0) {
          _isPanning = true;
        }
        if (_isPanning && details.scale == 1.0) {
          final deltaX = _lastPanX - details.localFocalPoint.dx;
          if (deltaX.abs() > 1.0) {
            widget.manager.panViewport(deltaX, context.size!.width);
            _lastPanX = details.localFocalPoint.dx;
            // _lastPanViewport = deltaX; // 记录最后一次滑动的偏移
          }
        }
      },
      onScaleEnd: (details) {
        // 不要再补 panViewport，直接启动惯性动画
        if (_isPanning && details.velocity.pixelsPerSecond.dx.abs() > 50) {
          _lastInertiaValue = 0.0; // 启动前归零
          _startInertiaPhysics(details.velocity.pixelsPerSecond.dx, context.size!.width);
        }
      },
      onTapDown: (details) {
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

  void _startInertiaPhysics(double velocity, double canvasWidth) {
    // velocity: px/s
    if (velocity.abs() < 10) return; // 速度太小不启动动画
    _inertiaController?.stop();
    _inertiaController?.reset();
    _lastInertiaValue = 0.0; // 关键：每次动画前重置
    // 固定动画时长，线性衰减
    const double duration = 0.8; // 秒
    final double totalDistance = velocity * duration * 0.5; // 线性衰减，末速度为0，平均速度0.5
    _inertiaController?.duration = Duration(milliseconds: (duration * 1000).ceil());
    _inertiaAnimation = Tween<double>(begin: 0, end: totalDistance).animate(CurvedAnimation(
      parent: _inertiaController!,
      curve: Curves.decelerate,
    ))
      ..addListener(() {
        final displacement = _inertiaAnimation!.value;
        final delta = displacement - _lastInertiaValue;
        if (delta.abs() > 0.1) {
          widget.manager.panViewport(-delta, canvasWidth);
          _lastInertiaValue = displacement;
        }
      })
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed || status == AnimationStatus.dismissed) {
          _lastInertiaValue = 0.0; // 动画结束后归零
        }
      });
    _inertiaController?.forward();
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
        final trackHeight = TimelineUtils.calcTrackHeight(size.height, widget.trackCount);
        final y = TimelineUtils.calcTrackY(size.height, track, widget.trackCount);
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

// 工具类：轨道高度、Y轴、透明度、对比色等
class TimelineUtils {
  static double calcTrackHeight(double canvasHeight, int trackCount) {
    final t = trackCount.clamp(1, 5);
    return canvasHeight / (9 + t);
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
  static double eventAlpha(double width, double canvasWidth) {
    final ratio = width / canvasWidth;
    const minRatio = 0.2, maxRatio = 1.0, centerRatio = 1.0 / 3.0, minAlpha = 0.7, maxAlpha = 1.0;
    double alpha;
    if (ratio < minRatio) {
      alpha = minAlpha - (minRatio - ratio) * 3.0;
    } else if (ratio > maxRatio) {
      alpha = minAlpha - (ratio - maxRatio) * 2.5;
    } else if (ratio < centerRatio) {
      alpha = minAlpha + (maxAlpha - minAlpha) * (ratio - minRatio) / (centerRatio - minRatio);
    } else {
      alpha = maxAlpha - (maxAlpha - minAlpha) * (ratio - centerRatio) / (maxRatio - centerRatio);
    }
    return alpha.clamp(0.0, 1.0);
  }
  static Color contrastColor(Color backgroundColor) {
    final luminance = backgroundColor.computeLuminance();
    return luminance > 0.5 ? Colors.black87 : Colors.white;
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

  final Map<String, ui.Image> _imageCache = {};
  final Map<String, bool> _loadingImages = {};

  TimelinePainter({
    required this.manager,
    required this.isEditMode,
    required this.onEventTap,
    this.trackCount = 1,
  });

  Future<ui.Image?> _loadImage(String path) async {
    if (_imageCache.containsKey(path)) {
      return _imageCache[path];
    }
    if (_loadingImages.containsKey(path)) {
      return null; // 防止重复加载
    }

    _loadingImages[path] = true;
    try {
      final data = await rootBundle.load(path);
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      final frameInfo = await codec.getNextFrame();
      final image = frameInfo.image;
      _imageCache[path] = image;
      return image;
    } catch (e) {
      print('Failed to load image: $e');
      return null;
    } finally {
      _loadingImages.remove(path);
    }
  }

  /// 为事件分配轨道，避免重叠，返回事件ID到轨道号的映射
  /// 分配算法：
  /// 1. 先对事件按 startTime、id 排序，保证顺序唯一。
  /// 2. 依次遍历事件，为每个事件分配最早可用轨道（不与已分配事件重叠）。
  /// 3. 只要事件列表和轨道数不变，分配结果就不变。
  Map<String, int> _assignEventTracks(List<SpaxisEvent> events, double canvasWidth) {
    final sorted = List<SpaxisEvent>.from(events)
      ..sort((a, b) {
        final cmp = a.startTime.compareTo(b.startTime);
        if (cmp != 0) return cmp;
        return a.id.compareTo(b.id);
      });
    final List<DateTime?> trackEndTimes = List.filled(this.trackCount, null);
    final Map<String, int> assignments = {};
    for (final event in sorted) {
      int assignedTrack = 0;
      for (int t = 0; t < this.trackCount; t++) {
        final lastEnd = trackEndTimes[t];
        final eventStart = event.startTime;
        final eventEnd = event.endTime ?? event.startTime.add(Duration(minutes: 1));
        if (lastEnd == null || !eventStart.isBefore(lastEnd)) {
          assignedTrack = t;
          trackEndTimes[t] = eventEnd;
          break;
        }
      }
      assignments[event.id] = assignedTrack;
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
  textDirection: TextDirection.ltr, // 确保使用枚举值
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
      default:
        return '';
    }
  }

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
      default:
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

  // 计算主刻度透明度，随当前时间单位的缩放区间平滑渐变
  double _getMajorTickAlpha(double zoomLevel, double minZoom, double maxZoom) {
    final double fadeIn = minZoom * 0.5;
    final double fadeOut = maxZoom * 2.0;
    // 最小透明度提升到0.35，最大为1.0
    if (zoomLevel <= fadeIn) return 0.35;
    if (zoomLevel >= fadeOut) return 1.0;
    return (0.35 + ((zoomLevel - fadeIn) / (fadeOut - fadeIn)) * (1.0 - 0.35)).clamp(0.35, 1.0);
  }

  // 修改主刻度绘制，主刻度线和标签都用透明度渐变，区间随当前时间单位变化
  void _drawMajorMarkers(Canvas canvas, Size size, DateTime startTime,
      Duration interval, TimeUnitConfig unit) {
    final double majorAlpha = _getMajorTickAlpha(
      manager.zoomLevel, unit.minZoomLevel, unit.maxZoomLevel);
    if (majorAlpha < 0.01) return; // 透明度极低时不绘制
    final paint = Paint()
      ..color = Colors.grey[700]!.withOpacity(majorAlpha)
      ..strokeWidth = 2;

    final textStyle = TextStyle(
      color: Colors.grey[800]!.withOpacity(majorAlpha),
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
        // 只绘制下半部分主刻度线
        canvas.drawLine(
          Offset(x, size.height / 2),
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
          ..color = Colors.white.withOpacity(0.95 * majorAlpha)
          ..style = PaintingStyle.fill;

        final borderPaint = Paint()
          ..color = Colors.grey[300]!.withOpacity(majorAlpha)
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

  // 计算小刻度透明度，随缩放平滑变化
  double _getMinorTickAlpha(double zoomLevel) {
    const double minZoom = 1.0;
    const double maxZoom = 5.0;
    // 最小透明度提升到0.18，最大为0.85
    if (zoomLevel <= minZoom) return 0.18;
    if (zoomLevel >= maxZoom) return 0.85;
    return (0.18 + (zoomLevel - minZoom) / (maxZoom - minZoom) * (0.85 - 0.18)).clamp(0.18, 0.85);
  }

  void _drawMinorMarkers(Canvas canvas, Size size, DateTime startTime,
      Duration interval, TimeUnitConfig unit) {
    final double minorAlpha = _getMinorTickAlpha(manager.zoomLevel);
    if (minorAlpha < 0.01) return; // 透明度极低时不绘制
    final paint = Paint()
      ..color = Colors.grey[400]!.withOpacity(minorAlpha)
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
          // 只绘制下半部分次刻度线
          canvas.drawLine(
            Offset(x, size.height / 2),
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
    final startX = manager.timeToX(event.startTime, size.width);
    final endX = event.endTime != null
        ? manager.timeToX(event.endTime!, size.width)
        : startX + math.max(20, 80 * manager.zoomLevel);
    final width = (endX - startX).abs();
    final alpha = TimelineUtils.eventAlpha(width, size.width);
    if (alpha < 0.01) return;
    final trackHeight = TimelineUtils.calcTrackHeight(size.height, trackCount);
    final y = TimelineUtils.calcTrackY(size.height, track, trackCount);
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
          color: TimelineUtils.contrastColor(eventColor).withOpacity(alpha),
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
      color: TimelineUtils.contrastColor(event.color).withOpacity(alpha * 0.8),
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

  @override
  bool shouldRepaint(TimelinePainter oldDelegate) {
    return true;
  }


}

// 小圆形缩放按钮组件
class _ZoomButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  const _ZoomButton({required this.icon, this.onTap});
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Opacity(
        opacity: onTap == null ? 0.4 : 1.0,
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: Colors.black12,
                blurRadius: 4,
                offset: Offset(0, 2),
              ),
            ],
            border: Border.all(color: Colors.grey[300]!),
          ),
          child: Icon(icon, size: 22, color: Colors.blueGrey),
        ),
      ),
    );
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

// EventEditDialog State
class _EventEditDialogState extends State<EventEditDialog> {
  late TextEditingController _titleController;
  late TextEditingController _descriptionController;
  late DateTime _startTime;
  DateTime? _endTime;
  Color _selectedColor = Colors.blue;
  bool _isPointEvent = false; // 默认时间段
  String? _backgroundImagePath; // 新增背景图片路径变量

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.event?.title ?? '');
    _descriptionController = TextEditingController(text: widget.event?.description ?? '');
    _startTime = widget.event?.startTime ?? widget.initialTime;
    _endTime = widget.event?.endTime ?? _startTime.add(Duration(days: 1)); // 默认1天
    _selectedColor = widget.event?.color ?? Colors.blue;
    _isPointEvent = widget.event?.endTime == null;
    _backgroundImagePath = widget.event?.backgroundImagePath; // 初始化背景图片路径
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
            // 添加背景图片按钮
            SizedBox(height: 16),
            TextField(
              controller: _descriptionController,
              decoration: InputDecoration(labelText: '描述'),
              minLines: 3,
              maxLines: null,
              keyboardType: TextInputType.multiline,
            ),
            SizedBox(height: 16),
            Row(
              children: [
                Text('事件类型: '),
                Switch(
                  value: _isPointEvent,
                  onChanged: (value) {
                    setState(() {
                      _isPointEvent = value;
                      _endTime = value ? null : _startTime.add(Duration(days: 1));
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
            if (_backgroundImagePath != null) ...[
              SizedBox(height: 16),
              Container(
                height: 120,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.grey),
                  image: DecorationImage(
                    image: FileImage(File(_backgroundImagePath!)),
                    fit: BoxFit.cover,
                  ),
                ),
              ),
            ],
            SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _pickBackgroundImage,
              icon: Icon(Icons.image),
              label: Text('设置背景图片'),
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
      backgroundImagePath: _backgroundImagePath, // 保存背景图片路径
      backgroundMusicPath: null,
    );

    if (widget.event == null) {
      widget.manager.addEvent(event);
    } else {
      widget.manager.updateEvent(event);
    }

    Navigator.of(context).pop();
  }

  // 实现图片选择方法
  Future<void> _pickBackgroundImage() async {
    try {
      final pickedFile = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 80,
      );

      if (pickedFile != null) {
        setState(() {
          _backgroundImagePath = pickedFile.path;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('背景图片已选择')),
        );
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('图片选择失败: ${e.toString()}'), backgroundColor: Colors.red),
      );
    }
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
