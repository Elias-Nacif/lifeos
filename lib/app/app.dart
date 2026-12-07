import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/providers.dart';
import 'router.dart';
import 'theme.dart';

class LifeOsApp extends ConsumerStatefulWidget {
  const LifeOsApp({super.key, this.onDispose, this.startupMessage});
  final VoidCallback? onDispose;

  /// Mensagem mostrada ao abrir (ex.: resultado de uma restauração de backup).
  final String? startupMessage;

  @override
  ConsumerState<LifeOsApp> createState() => _LifeOsAppState();
}

class _LifeOsAppState extends ConsumerState<LifeOsApp> {
  final _router = createRouter();
  final _messenger = GlobalKey<ScaffoldMessengerState>();

  @override
  void initState() {
    super.initState();
    final msg = widget.startupMessage;
    if (msg != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _messenger.currentState?.showSnackBar(
            SnackBar(content: Text(msg), duration: const Duration(seconds: 10)));
      });
    }
  }

  @override
  void dispose() {
    widget.onDispose?.call();
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    return MaterialApp.router(
      title: 'LifeOS',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: settings.themeMode,
      locale: const Locale('pt', 'BR'),
      supportedLocales: const [Locale('pt', 'BR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: _router,
      scaffoldMessengerKey: _messenger,
    );
  }
}
