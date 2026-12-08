import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/catalog.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../ui.dart';
import '../map/property_map.dart';
import 'protocol.dart';
import 'renderer.dart';

Map<String, dynamic> demoUiMessage() {
  final components = <Map<String, dynamic>>[];
  void add(String type, Map<String, dynamic> props, {String state = 'ready'}) =>
      components.add({
        'id': 'demo-${components.length}',
        'type': type,
        'state': state,
        'props': props,
      });
  add('markdown', {
    'text':
        '## 一起比较置业方案\n下面是 **DEVELOPMENT MOCK** 组件演示。所有价格、趋势和房源均为合成样例，不代表真实市场。',
  });
  add('metric_card', {'label': '示例月租预算', 'value': 2800, 'format': 'money'});
  for (final type in [
    'line_chart',
    'bar_chart',
    'pie_chart',
    'scatter_chart',
    'area_chart',
    'heatmap',
  ]) {
    add(type, {
      'title': {
        'line_chart': '价格趋势 · 示例',
        'bar_chart': '区域对比 · 示例',
        'pie_chart': '预算分布 · 示例',
        'scatter_chart': '面积与价格 · 示例',
        'area_chart': '租金趋势 · 示例',
        'heatmap': '热力图 · 示例',
      }[type],
      'format': type == 'heatmap' ? 'percent' : 'number',
      'series': [
        for (var j = 0; j < 2; j++)
          {
            'name': j == 0 ? '住宅' : '公寓',
            'color': j == 0 ? '#16846B' : '#6C83E6',
            'points': [
              for (var i = 0; i < 5; i++)
                {'x': i + 1, 'y': 30 + i * 8 + j * 12 + (i % 2) * 5},
            ],
          },
      ],
    });
  }
  add('data_table', {
    'columns': ['区域', '示例价格', '示例租金'],
    'rows': [
      ['Toronto', 720000, 2800],
      ['Markham', 860000, 3100],
      ['Richmond Hill', 940000, 3300],
    ],
  });
  final ids = demoProperties.take(2).map((p) => p.id).toList();
  add('property_card', {
    'ids': [ids.first],
  });
  add('markdown', {'text': '### 更多对比\n点击卡片查看详情，或把房源定位到地图。演示收藏与 API 收藏隔离。'});
  add('property_list', {'ids': ids});
  add('property_comparison', {'ids': ids});
  add('map', {'ids': ids});
  add('image_gallery', {
    'urls': demoProperties.take(2).map((p) => p.image).toList(),
  });
  add('mortgage_calculator', {
    'principal': 600000,
    'annualRate': 4.5,
    'years': 25,
  });
  add('rental_yield_calculator', {'price': 720000, 'monthlyRent': 2800});
  add('suggested_questions', {
    'questions': ['比较这两套示例房源', '首付增加后月供如何变化？', '查看示例附近房源'],
  });
  add('action_buttons', {
    'actions': [
      {'label': '查看示例详情', 'action': 'detail', 'value': ids.first},
      {'label': '查看示例地图', 'action': 'map', 'value': ids.first},
    ],
  });
  add('metric_card', {'label': 'Loading sample', 'value': 0}, state: 'loading');
  add('metric_card', {'label': 'Empty sample', 'value': 0}, state: 'empty');
  add('metric_card', {'label': 'Error sample', 'value': 0}, state: 'error');
  components.add({
    'id': 'future',
    'type': 'future_component',
    'state': 'ready',
    'props': {},
  });
  return {
    'version': '1.0',
    'id': 'mock-conversation',
    'role': 'assistant',
    'components': components,
  };
}

class GenerativeUiDemoPage extends StatefulWidget {
  const GenerativeUiDemoPage({super.key});
  @override
  State<GenerativeUiDemoPage> createState() => _GenerativeUiDemoPageState();
}

class _GenerativeUiDemoPageState extends State<GenerativeUiDemoPage> {
  final demoState = AppState(repository: DevelopmentRepository(), mock: true);
  final registry = ComponentRegistry.standard();
  final prefs = SharedPreferencesAsync();
  UiProtocol? protocol;
  UiStreamStore? store;
  StreamSubscription<Map<String, dynamic>>? subscription;
  String? error;
  bool running = false;
  static const key = 'youju-generative-ui-development-history-v1';
  @override
  void initState() {
    super.initState();
    init();
  }

  Future<void> init() async {
    try {
      final p = await UiProtocol.load();
      if (!mounted) return;
      setState(() {
        protocol = p;
        store = UiStreamStore(p);
      });
      await demoState.restore();
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    }
  }

  @override
  void dispose() {
    subscription?.cancel();
    demoState.dispose();
    super.dispose();
  }

  void open(Property p) => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => PropertyPage(
        properties: [p],
        initial: 0,
        state: demoState,
        onMap: () => map([p]),
      ),
    ),
  );
  void map(List<Property> list) => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        appBar: AppBar(title: const Text('DEVELOPMENT MOCK · Map')),
        body: PropertyMap(
          properties: list,
          query: const Query(),
          config: const AppConfig(),
          state: demoState,
          schools: false,
          onOpen: open,
          onSchoolProperties: (_) {},
        ),
      ),
    ),
  );
  Future<void> replay() async {
    await subscription?.cancel();
    if (!mounted) return;
    final data = demoUiMessage(),
        components = (demoUiMessage()['components'] as List)
            .cast<Map<String, dynamic>>();
    setState(() {
      error = null;
      running = true;
      store = UiStreamStore(protocol!);
    });
    Stream<List<int>> bytes() async* {
      var seq = 1;
      yield utf8.encode(
        'data: ${jsonEncode({
          'seq': seq++,
          'messageId': data['id'],
          'op': 'snapshot',
          'message': {...data, 'components': <dynamic>[]},
        })}\n\n',
      );
      for (final c in components.where(
        (c) => c['type'] != 'future_component',
      )) {
        await Future<void>.delayed(const Duration(milliseconds: 140));
        yield utf8.encode(
          'data: ${jsonEncode({'seq': seq++, 'messageId': data['id'], 'op': 'upsert', 'component': c})}\n\n',
        );
      }
      yield utf8.encode(
        'data: ${jsonEncode({'seq': seq++, 'messageId': data['id'], 'op': 'snapshot', 'message': data})}\n\n',
      );
      yield utf8.encode(
        'data: ${jsonEncode({'seq': seq, 'messageId': data['id'], 'op': 'complete'})}\n\n',
      );
    }

    subscription = decodeUiSse(bytes()).listen(
      (e) {
        try {
          store!.apply(e);
          if (mounted) setState(() {});
        } catch (e) {
          if (mounted) setState(() => error = '$e');
        }
      },
      onError: (Object e) {
        if (mounted) {
          setState(() {
            error = '$e';
            running = false;
          });
        }
      },
      onDone: () async {
        if (mounted) setState(() => running = false);
        await prefs.setString(key, jsonEncode(store!.messages.values.toList()));
      },
    );
  }

  Future<void> restoreHistory() async {
    await subscription?.cancel();
    try {
      final raw = await prefs.getString(key);
      if (raw == null) {
        throw const FormatException('No saved demo history. Play demo first.');
      }
      final messages = jsonDecode(raw) as List;
      final next = UiStreamStore(protocol!);
      for (var i = 0; i < messages.length; i++) {
        next.apply({
          'seq': i + 1,
          'op': 'snapshot',
          'messageId': messages[i]['id'],
          'message': messages[i],
        });
      }
      if (mounted) {
        setState(() {
          store = next;
          running = false;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Generative UI · MOCK'),
      actions: [
        IconButton(
          tooltip: 'Replay saved history',
          onPressed: protocol == null ? null : restoreHistory,
          icon: const Icon(Icons.history),
        ),
      ],
    ),
    body: protocol == null
        ? Center(child: Text(error ?? 'Loading schema…'))
        : Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'DEVELOPMENT MOCK\n合成样例 · 未连接 AI 后端',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: running ? null : replay,
                      icon: Icon(
                        running ? Icons.hourglass_empty : Icons.play_arrow,
                      ),
                      label: Text(running ? 'Streaming…' : 'Play demo'),
                    ),
                  ],
                ),
              ),
              if (error != null)
                Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  children: [
                    for (final message in store!.messages.values)
                      for (final c in protocol!.components(message))
                        ComponentRenderer(
                          component: c,
                          protocol: protocol!,
                          registry: registry,
                          host: UiHost(
                            state: demoState,
                            properties: {
                              for (final p in demoProperties) p.id: p,
                            },
                            onOpen: open,
                            onMap: map,
                            onAsk: (q) =>
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'MOCK question: $q · AI backend is not connected',
                                    ),
                                  ),
                                ),
                          ),
                        ),
                  ],
                ),
              ),
            ],
          ),
  );
}
