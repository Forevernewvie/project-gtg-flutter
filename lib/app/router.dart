import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../features/calendar/presentation/screens/calendar_screen.dart';
import '../features/coaching/presentation/screens/gtg_coach_screen.dart';
import '../features/reminders/presentation/screens/reminder_settings_screen.dart';
import '../features/settings/presentation/screens/settings_screen.dart';
import '../features/settings/presentation/screens/all_logs_screen.dart';
import '../features/workout/presentation/screens/dashboard_screen.dart';
import 'app_shell.dart';

GoRouter createRouter({GlobalKey<NavigatorState>? navigatorKey}) {
  final rootNavigatorKey =
      navigatorKey ?? GlobalKey<NavigatorState>(debugLabel: 'root');
  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: '/home',
    routes: <RouteBase>[
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return AppShell(navigationShell: navigationShell);
        },
        branches: <StatefulShellBranch>[
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/home',
                name: 'home',
                builder: (context, state) => const DashboardScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/calendar',
                name: 'calendar',
                builder: (context, state) => const CalendarScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/settings',
                name: 'settings',
                builder: (context, state) => const SettingsScreen(),
                routes: <RouteBase>[
                  GoRoute(
                    path: 'coach',
                    parentNavigatorKey: rootNavigatorKey,
                    builder: (context, state) => const GtgCoachScreen(),
                  ),
                  GoRoute(
                    path: 'reminders',
                    parentNavigatorKey: rootNavigatorKey,
                    builder: (context, state) => const ReminderSettingsScreen(),
                  ),
                  GoRoute(
                    path: 'logs',
                    parentNavigatorKey: rootNavigatorKey,
                    builder: (context, state) => const AllLogsScreen(),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ],
  );
}
