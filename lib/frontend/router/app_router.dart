import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../screens/exchange/exchange_screen.dart';
import '../screens/finder/signal_finder_screen.dart';
import '../screens/home/home_screen.dart';
import '../screens/lan/lan_devices_screen.dart';
import '../screens/lan/lan_remote_screen.dart';
import '../screens/macros/macro_editor_screen.dart';
import '../screens/macros/macro_run_screen.dart';
import '../screens/macros/macros_screen.dart';
import '../screens/remote/remote_editor_screen.dart';
import '../screens/remote/remote_screen.dart';
import '../screens/room/room_screen.dart';
import '../screens/settings/settings_screen.dart';
import '../screens/shell/app_shell.dart';
import '../screens/trash/trash_screen.dart';
import '../screens/tv_killer/tv_killer_screen.dart';

/// Navigator-Schlüssel der obersten Ebene (für Dialoge und Vollbild-Routen).
final GlobalKey<NavigatorState> rootNavigatorKey =
    GlobalKey<NavigatorState>(debugLabel: 'root');

/// Router der App: vier Tabs in einer Shell plus Vollbild-Unterseiten.
final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: '/',
    routes: <RouteBase>[
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            AppShell(navigationShell: navigationShell),
        branches: <StatefulShellBranch>[
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/',
                builder: (context, state) => const HomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/finder',
                builder: (context, state) => const SignalFinderScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/tv-killer',
                builder: (context, state) => const TvKillerScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/settings',
                builder: (context, state) => const SettingsScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/macros',
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const MacrosScreen(),
      ),
      GoRoute(
        path: '/trash',
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const TrashScreen(),
      ),
      GoRoute(
        path: '/room/:roomId',
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) =>
            RoomScreen(roomId: state.pathParameters['roomId']!),
      ),
      GoRoute(
        path: '/remote/:remoteId',
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) =>
            RemoteScreen(remoteId: state.pathParameters['remoteId']!),
      ),
      GoRoute(
        path: '/remote-editor/:remoteId',
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) =>
            RemoteEditorScreen(remoteId: state.pathParameters['remoteId']!),
      ),
      GoRoute(
        path: '/macro-editor/:macroId',
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) =>
            MacroEditorScreen(macroId: state.pathParameters['macroId']!),
      ),
      GoRoute(
        path: '/macro-run/:macroId',
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) =>
            MacroRunScreen(macroId: state.pathParameters['macroId']!),
      ),
      GoRoute(
        path: '/exchange',
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const ExchangeScreen(),
      ),
      GoRoute(
        path: '/lan',
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => LanDevicesScreen(
          initialRoomId: state.extra as String?,
        ),
      ),
      GoRoute(
        path: '/lan/:deviceId',
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) =>
            LanRemoteScreen(deviceId: state.pathParameters['deviceId']!),
      ),
    ],
  );
});
