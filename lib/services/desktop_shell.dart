import 'dart:io';

import 'package:flutter/foundation.dart';
import 'dart:ui' show Size;
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

bool get isDesktop => !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

/// Janela + bandeja do sistema (Windows/Linux/macOS). Ao fechar a janela, o
/// LifeOS continua rodando na bandeja para que lembretes e notificações
/// funcionem (seção 15). "Sair" no menu da bandeja encerra de verdade.
class DesktopShell with WindowListener, TrayListener {
  DesktopShell._();
  static final instance = DesktopShell._();

  bool closeToTray = true;
  Future<void> Function()? beforeExit;
  bool _ready = false;

  Future<void> init() async {
    if (!isDesktop) return;
    try {
      await windowManager.ensureInitialized();
      const options = WindowOptions(
        size: Size(1440, 900),
        minimumSize: Size(960, 640),
        center: true,
        title: 'LifeOS',
      );
      await windowManager.waitUntilReadyToShow(options, () async {
        await windowManager.show();
        await windowManager.focus();
      });
      await windowManager.setPreventClose(true);
      windowManager.addListener(this);

      await trayManager.setIcon(Platform.isWindows ? 'assets/app_icon.ico' : 'assets/app_icon.png');
      await trayManager.setToolTip('LifeOS');
      await trayManager.setContextMenu(Menu(items: [
        MenuItem(key: 'open', label: 'Abrir o LifeOS'),
        MenuItem.separator(),
        MenuItem(key: 'exit', label: 'Sair'),
      ]));
      trayManager.addListener(this);
      _ready = true;
    } catch (e) {
      // A bandeja é um conforto: se falhar, o app segue normalmente.
      debugPrint('Bandeja/janela indisponível: $e');
    }
  }

  Future<void> show() async {
    if (!_ready) return;
    await windowManager.show();
    await windowManager.focus();
  }

  Future<void> exitApp() async {
    try {
      await beforeExit?.call();
    } finally {
      if (_ready) {
        await trayManager.destroy();
        await windowManager.setPreventClose(false);
        await windowManager.destroy();
      } else {
        exit(0);
      }
    }
  }

  @override
  void onWindowClose() async {
    if (closeToTray && _ready) {
      await windowManager.hide();
    } else {
      await exitApp();
    }
  }

  @override
  void onTrayIconMouseDown() => show();

  @override
  void onTrayIconRightMouseDown() => trayManager.popUpContextMenu();

  @override
  void onTrayMenuItemClick(MenuItem menuItem) {
    switch (menuItem.key) {
      case 'open':
        show();
      case 'exit':
        exitApp();
    }
  }
}
