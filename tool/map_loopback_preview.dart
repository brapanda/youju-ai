import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:youju_ai/data/app_state.dart';
import 'package:youju_ai/data/repository.dart';
import 'package:youju_ai/main.dart' show YoujuApp;

// The browser and API share the Windows end of the temporary SSH tunnel.
void main() {
  if (!kDebugMode || !kIsWeb ||
      Uri.base.scheme != 'http' || Uri.base.host != '127.0.0.1') {
    throw UnsupportedError('This preview requires a local debug web session.');
  }
  final client = ApiClient(baseUrl: Uri.base.origin, testBackend: true);
  runApp(YoujuApp(state: AppState(mock: false, repository: ApiRepository(client))));
}
