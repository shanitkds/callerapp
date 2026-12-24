import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'app_services.dart';
import 'core/routing/app_router.dart';
import 'core/routing/app_routes.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/providers/auth_provider.dart';
import 'session_scope.dart';

/// Root widget: provides app-wide state, creates the router once, applies
/// the theme and opens the screen of a tapped call notification.
class CallerApp extends StatefulWidget {
  const CallerApp({super.key, required this.services, required this.auth});

  final AppServices services;

  /// Created in `main()` so the session check can start before the first frame.
  final AuthProvider auth;

  @override
  State<CallerApp> createState() => _CallerAppState();
}

class _CallerAppState extends State<CallerApp> {
  late final GoRouter _router = AppRouter.create(widget.auth);
  StreamSubscription<String>? _routeSub;

  /// From a tapped notification; opened once someone is signed in.
  String? _pendingRoute;

  @override
  void initState() {
    super.initState();
    final monitoring = widget.services.monitoring;
    _routeSub = monitoring.notificationRoutes.listen(_openRoute);
    monitoring.takeLaunchRoute().then((route) {
      if (route != null) _openRoute(route);
    });
    widget.auth.addListener(_openPendingRoute);
  }

  @override
  void dispose() {
    widget.auth.removeListener(_openPendingRoute);
    _routeSub?.cancel();
    _router.dispose();
    super.dispose();
  }

  void _openRoute(String route) {
    _pendingRoute = route;
    _openPendingRoute();
  }

  void _openPendingRoute() {
    final route = _pendingRoute;
    if (route == null || widget.auth.status != AuthStatus.authenticated) return;
    _pendingRoute = null;
    _pushWhenReady(route);
  }

  /// Waits until the start-up screens have handed over to the tabs, so the
  /// back button leads from the opened screen to the app, not to the splash.
  void _pushWhenReady(String route, [int frames = 0]) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final here = _router.routerDelegate.currentConfiguration.uri.path;
      final starting = here.isEmpty || here == AppRoutes.splash || here == AppRoutes.login;
      if (starting && frames < 30) {
        _pushWhenReady(route, frames + 1);
        return;
      }
      // Both call notifications open the same form: don't stack a second copy.
      if (here != route) _router.push(route);
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<AppServices>.value(value: widget.services),
        ChangeNotifierProvider<AuthProvider>.value(value: widget.auth),
      ],
      child: MaterialApp.router(
        title: 'Caller',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        routerConfig: _router,
        // Per-user providers around every screen, including full-screen
        // routes above the tabs. Keyed by user id: a new set per login.
        builder: (context, child) {
          final userId = context.select<AuthProvider, int?>((auth) => auth.user?.id);
          return SessionScope(key: ValueKey(userId), child: child!);
        },
      ),
    );
  }
}

/// Shown instead of the app when the build configuration is missing or
/// invalid, so the problem is obvious instead of failing on the first request.
class ConfigErrorApp extends StatelessWidget {
  const ConfigErrorApp({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: AppSpacing.screen,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.settings_outlined, size: 48, color: AppColors.danger),
                const SizedBox(height: AppSpacing.md),
                Text('Configuration error', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: AppSpacing.sm),
                SelectableText(message),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
