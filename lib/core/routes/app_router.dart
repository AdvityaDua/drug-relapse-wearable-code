import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/login_screen.dart';
import '../../features/ema/ema_screen.dart';
import '../../features/records/records_screen.dart';
import '../../features/study/study_screen.dart';
import '../../features/auth/register_screen.dart';
import '../../features/auth/forgot_password_screen.dart';
import '../../features/dashboard/data_collection_screen.dart';
import '../../features/patient/select_patient_screen.dart';
import '../../features/patient/patient_dashboard_screen.dart';
import '../../features/patient/add_patient_screen.dart';
import '../../features/patient/current_vitals_screen.dart';
import '../../features/patient/last_collections_screen.dart';
import '../../features/patient/assign_device_screen.dart';
import '../../features/patient/remove_patient_screen.dart';
import '../../features/settings/settings_screen.dart';
import '../widgets/main_layout.dart';

import '../../features/dashboard/collection_view_screen.dart';

final GlobalKey<NavigatorState> _rootNavigatorKey = GlobalKey<NavigatorState>();
final GlobalKey<NavigatorState> _dashboardNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'dashboard');
final GlobalKey<NavigatorState> _settingsNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'settings');

final GoRouter router = GoRouter(
  navigatorKey: _rootNavigatorKey,
  initialLocation: '/login',
  routes: [
    GoRoute(path: '/ema', builder: (context, state) => const EmaScreen()),
    GoRoute(path: '/records', builder: (context, state) => const RecordsScreen()),
    GoRoute(path: '/study', builder: (context, state) => const StudyScreen()),
    GoRoute(
      path: '/login',
      builder: (context, state) => const LoginScreen(),
    ),
    GoRoute(
      path: '/register',
      builder: (context, state) => const RegisterScreen(),
    ),
    GoRoute(
      path: '/forgot_password',
      builder: (context, state) => const ForgotPasswordScreen(),
    ),
    GoRoute(
      path: '/select_patient',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => const SelectPatientScreen(),
    ),
    GoRoute(
      path: '/add_patient',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => const AddPatientScreen(),
    ),
    GoRoute(
      path: '/assign_device',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => const AssignDeviceScreen(),
    ),
    GoRoute(
      path: '/current_vitals',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => const CurrentVitalsScreen(),
    ),
    GoRoute(
      path: '/last_collections',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => const LastCollectionsScreen(),
    ),
    GoRoute(
      path: '/remove_patient',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => const RemovePatientScreen(),
    ),
    GoRoute(
      path: '/data_collection',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => const DataCollectionScreen(),
    ),
    GoRoute(
      path: '/collection_view',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => const CollectionViewScreen(),
    ),
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) {
        return MainLayout(navigationShell: navigationShell);
      },
      branches: [
        // Patient Dashboard Branch
        StatefulShellBranch(
          navigatorKey: _dashboardNavigatorKey,
          routes: [
            GoRoute(
              path: '/patient_dashboard',
              builder: (context, state) => const PatientDashboardScreen(),
            ),
          ],
        ),
        // Settings Branch
        StatefulShellBranch(
          navigatorKey: _settingsNavigatorKey,
          routes: [
            GoRoute(
              path: '/settings',
              builder: (context, state) => const SettingsScreen(),
            ),
          ],
        ),
      ],
    ),
  ],
);
