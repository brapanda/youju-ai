import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'core/theme.dart';
import 'data/app_state.dart';
import 'data/repository.dart';
import 'ui.dart';

void main() => runApp(const YoujuApp());

class YoujuApp extends StatefulWidget {
  const YoujuApp({super.key, this.state});
  final AppState? state;
  @override
  State<YoujuApp> createState() => _YoujuAppState();
}

class _YoujuAppState extends State<YoujuApp> {
  late final AppState state;
  bool ready = false;
  @override
  void initState() {
    super.initState();
    const mock = bool.fromEnvironment('DEVELOPMENT_MOCK');
    state =
        widget.state ??
        AppState(
          mock: mock,
          repository: mock
              ? DevelopmentRepository()
              : const ApiRepository(ApiClient()),
        );
    state.restore().then((_) {
      if (mounted) setState(() => ready = true);
    });
  }

  @override
  void dispose() {
    if (widget.state == null) state.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: state,
    builder: (context, _) => MaterialApp(
      title: 'Youju AI',
      debugShowCheckedModeBanner: false,
      locale: const Locale('zh'),
      supportedLocales: const [Locale('zh'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: youjuTheme(Brightness.light),
      darkTheme: youjuTheme(Brightness.dark),
      themeMode: state.theme,
      home: ready
          ? AppShell(state: state)
          : const Scaffold(body: Center(child: CircularProgressIndicator())),
    ),
  );
}
