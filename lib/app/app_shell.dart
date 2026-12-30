import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/ads/gtg_banner_ad.dart';
import '../core/gtg_gradients.dart';
import '../core/ui/gtg_ui.dart';
import '../l10n/app_localizations.dart';

class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  /// Builds the shared shell and adapts bottom navigation density for compact cases.
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final width = MediaQuery.sizeOf(context).width;
    final compactNavigation = width < GtgUi.collapsedNavigationWidth;

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: GtgGradients.pageBackground(Theme.of(context).brightness),
      ),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(bottom: false, child: navigationShell),
        bottomNavigationBar: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const GtgBannerAd(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
              includeBottomSafeArea: false,
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(
                      GtgUi.controlRadius + 4,
                    ),
                    border: Border.all(
                      color: Theme.of(context).colorScheme.outline,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(
                      GtgUi.controlRadius + 4,
                    ),
                    child: NavigationBar(
                      selectedIndex: navigationShell.currentIndex,
                      onDestinationSelected: navigationShell.goBranch,
                      labelBehavior: compactNavigation
                          ? NavigationDestinationLabelBehavior.alwaysHide
                          : NavigationDestinationLabelBehavior.alwaysShow,
                      destinations: <NavigationDestination>[
                        NavigationDestination(
                          icon: const Icon(Icons.home_rounded),
                          label: l10n.navHome,
                        ),
                        NavigationDestination(
                          icon: const Icon(Icons.calendar_month_rounded),
                          label: l10n.navCalendar,
                        ),
                        NavigationDestination(
                          icon: const Icon(Icons.tune_rounded),
                          label: l10n.navSettings,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
