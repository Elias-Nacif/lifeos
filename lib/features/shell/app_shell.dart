import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../state/providers.dart';

import '../../app/router.dart';
import '../../shared/responsive.dart';

/// Estrutura principal responsiva:
/// * ≥ 1100 px: menu lateral expandido;
/// * 700–1100 px: menu lateral compacto;
/// * < 700 px (celular): barra inferior com as 4 áreas mais usadas + "Mais",
///   que abre o menu lateral com todas as áreas.
class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  int _index(List<AppDestination> destinations) {
    for (var i = destinations.length - 1; i >= 0; i--) {
      final p = destinations[i].path;
      if (p == '/' ? location == '/' : location.startsWith(p)) return i;
    }
    return 0;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final destinations =
        visibleDestinations(finance: ref.watch(settingsProvider).financeEnabled);
    final selected = _index(destinations);
    final width = MediaQuery.sizeOf(context).width;
    void go(int i) => context.go(destinations[i].path);

    if (width < compactBreakpoint) {
      return _CompactShell(
          location: location, destinations: destinations, selected: selected, child: child);
    }

    final extended = width >= 1100;
    final screenH = MediaQuery.sizeOf(context).height;
    final needed = 100.0 + destinations.length * (extended ? 56.0 : 72.0);
    final railHeight = needed > screenH ? needed : screenH;
    return Scaffold(
      body: Row(
        children: [
          SingleChildScrollView(
           child: SizedBox(
            height: railHeight,
            child: NavigationRail(
            extended: extended,
            minExtendedWidth: 210,
            selectedIndex: selected,
            onDestinationSelected: go,
            labelType: extended
                ? NavigationRailLabelType.none
                : NavigationRailLabelType.all,
            leading: Padding(
              padding: const EdgeInsets.fromLTRB(8, 16, 8, 16),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.blur_circular,
                      color: Theme.of(context).colorScheme.primary, size: 28),
                  if (extended) ...[
                    const SizedBox(width: 10),
                    Text('LifeOS',
                        style: Theme.of(context)
                            .textTheme
                            .titleLarge
                            ?.copyWith(fontWeight: FontWeight.w700)),
                  ],
                ],
              ),
            ),
            destinations: [
              for (final d in destinations)
                NavigationRailDestination(
                    icon: Icon(d.icon),
                    selectedIcon: Icon(d.selectedIcon),
                    label: Text(d.label)),
            ],
          ),
           ),
          ),
          const VerticalDivider(width: 1),
          Expanded(child: child),
        ],
      ),
    );
  }
}

/// Navegação do celular: barra inferior (Visão geral, Agenda, Tarefas,
/// Planejador e "Mais") + menu lateral com todas as áreas, na mesma ordem
/// e com os mesmos ícones do menu do computador.
class _CompactShell extends StatelessWidget {
  const _CompactShell({
    required this.location,
    required this.destinations,
    required this.selected,
    required this.child,
  });

  final String location;
  final List<AppDestination> destinations;
  final int selected;
  final Widget child;

  static const _bottomPaths = ['/', '/agenda', '/tarefas', '/planejador'];

  @override
  Widget build(BuildContext context) {
    final bottom = [
      for (final p in _bottomPaths) destinations.firstWhere((d) => d.path == p),
    ];
    final current = destinations[selected];
    final bottomIndex = _bottomPaths.indexOf(current.path);
    final scheme = Theme.of(context).colorScheme;

    return PopScope(
      // Botão "voltar" do Android: das outras áreas volta para a Visão geral;
      // na Visão geral, fecha o app normalmente.
      canPop: location == '/',
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) context.go('/');
      },
      child: Scaffold(
        drawer: NavigationDrawer(
          selectedIndex: selected,
          onDestinationSelected: (i) {
            Navigator.of(context).pop();
            context.go(destinations[i].path);
          },
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 20, 16, 12),
              child: Row(children: [
                Icon(Icons.blur_circular, color: scheme.primary, size: 28),
                const SizedBox(width: 10),
                Text('LifeOS',
                    style: Theme.of(context)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700)),
              ]),
            ),
            for (final d in destinations)
              NavigationDrawerDestination(
                  icon: Icon(d.icon), selectedIcon: Icon(d.selectedIcon), label: Text(d.label)),
          ],
        ),
        body: SafeArea(bottom: false, child: child),
        bottomNavigationBar: Builder(
          builder: (barContext) => NavigationBar(
          selectedIndex: bottomIndex >= 0 ? bottomIndex : 4,
          onDestinationSelected: (i) {
            if (i == 4) {
              Scaffold.of(barContext).openDrawer();
            } else {
              context.go(bottom[i].path);
            }
          },
          destinations: [
            for (final d in bottom)
              NavigationDestination(
                  icon: Icon(d.icon), selectedIcon: Icon(d.selectedIcon), label: d.label),
            NavigationDestination(
              icon: const Icon(Icons.menu),
              selectedIcon: const Icon(Icons.menu_open),
              label: bottomIndex >= 0 ? 'Mais' : current.label,
            ),
          ],
        ),
        ),
      ),
    );
  }
}
