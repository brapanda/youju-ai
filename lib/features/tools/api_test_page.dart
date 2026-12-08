import '../../core/app_language.dart';
import 'package:flutter/material.dart';
import '../../data/repository.dart';

class ApiTestPage extends StatefulWidget {
  const ApiTestPage({super.key, required this.repository});
  final ApiRepository repository;
  @override
  State<ApiTestPage> createState() => _ApiTestPageState();
}

class _ApiTestPageState extends State<ApiTestPage> {
  final results = <({String operation, int status, String detail})>[];
  bool running = false;
  @override
  void initState() {
    super.initState();
    run();
  }

  Future<void> run() async {
    setState(() {
      running = true;
      results.clear();
    });
    try {
      await for (final result in widget.repository.probe()) {
        if (!mounted) return;
        setState(() => results.add(result));
      }
    } finally {
      if (mounted) setState(() => running = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const LText('API 联调测试')),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        SelectableText(
          widget.repository.client.baseUrl.isEmpty
              ? '尚未设置 API_BASE_URL'
              : widget.repository.client.baseUrl,
        ),
        const SizedBox(height: 12),
        const LText(
          '仅测试读取接口与搜索，不创建订阅、不扣 Credit、不运行分析。HTTP 200 空列表仍为空状态；401 表示需要登录，501 待确认，503 数据未就绪。',
        ),
        if (widget.repository.client.testBackend)
          const LText('test-only-fixture · 测试数据，非真实房源'),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: running ? null : run,
          icon: const Icon(Icons.refresh),
          label: LText(running ? '检查中…' : '重新检查'),
        ),
        if (running) const LinearProgressIndicator(),
        for (final r in results)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              r.status == 200
                  ? Icons.check_circle_outline
                  : r.status == 401
                  ? Icons.lock_outline
                  : Icons.info_outline,
            ),
            title: LText(
              '${r.operation} · ${r.status == 0 ? '失败' : 'HTTP ${r.status}'}',
            ),
            subtitle: LText(r.detail),
          ),
      ],
    ),
  );
}
