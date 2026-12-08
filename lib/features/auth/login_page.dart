import '../../core/app_language.dart';
import 'package:flutter/material.dart';

// Navigation destination only. No invented auth endpoint or identity provider.
class LoginPage extends StatelessWidget {
  const LoginPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const LText('登录')),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(
                Icons.person_outline_rounded,
                size: 36,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: 20),
              const LText(
                '登录查看房源',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: 12),
              const LText(
                '登录服务尚未接入。账号认证方式确认并接入后，可在这里继续登录。',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, height: 1.6),
              ),
              const SizedBox(height: 24),
              const FilledButton(onPressed: null, child: LText('登录服务待接入')),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const LText('继续浏览'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
