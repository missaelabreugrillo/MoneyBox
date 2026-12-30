import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/accounts/accounts_page.dart';
import '../../features/budgets/budgets_page.dart';
import '../../features/categories/categories_page.dart';
import '../../features/dashboard/dashboard_page.dart';
import '../../features/goals/goals_page.dart';
import '../../features/recurring/recurring_page.dart';
import '../../features/reports/reports_page.dart';
import '../../features/settings/settings_page.dart';
import '../../features/transactions/transactions_page.dart';
import '../shell/app_shell.dart';

/// Página con una transición suave de fundido y un leve deslizamiento vertical.
Page<void> _motionPage(GoRouterState state, Widget child) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: const Duration(milliseconds: 280),
    reverseTransitionDuration: const Duration(milliseconds: 180),
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return child;
      final curved = animation.drive(CurveTween(curve: Curves.easeOutCubic));
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.02),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// Rutas de la aplicación. Todas comparten la barra lateral mediante un
/// [ShellRoute].
final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: '/',
    routes: [
      ShellRoute(
        builder: (context, state, child) =>
            AppShell(location: state.uri.path, child: child),
        routes: [
          GoRoute(
            path: '/',
            pageBuilder: (context, state) =>
                _motionPage(state, const DashboardPage()),
          ),
          GoRoute(
            path: '/transactions',
            pageBuilder: (context, state) =>
                _motionPage(state, const TransactionsPage()),
          ),
          GoRoute(
            path: '/accounts',
            pageBuilder: (context, state) =>
                _motionPage(state, const AccountsPage()),
          ),
          GoRoute(
            path: '/categories',
            pageBuilder: (context, state) =>
                _motionPage(state, const CategoriesPage()),
          ),
          GoRoute(
            path: '/budgets',
            pageBuilder: (context, state) =>
                _motionPage(state, const BudgetsPage()),
          ),
          GoRoute(
            path: '/goals',
            pageBuilder: (context, state) =>
                _motionPage(state, const GoalsPage()),
          ),
          GoRoute(
            path: '/recurring',
            pageBuilder: (context, state) =>
                _motionPage(state, const RecurringPage()),
          ),
          GoRoute(
            path: '/reports',
            pageBuilder: (context, state) =>
                _motionPage(state, const ReportsPage()),
          ),
          GoRoute(
            path: '/settings',
            pageBuilder: (context, state) =>
                _motionPage(state, const SettingsPage()),
          ),
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
