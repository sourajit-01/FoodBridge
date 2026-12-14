import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/widgets/ui.dart';
import '../features/admin/presentation/admin.dart';
import '../features/analytics/presentation/impact.dart';
import '../features/authentication/presentation/auth.dart';
import '../features/dashboard/presentation/dashboard.dart';
import '../features/discovery/presentation/discover.dart';
import '../features/donations/domain/donation.dart';
import '../features/donations/presentation/create.dart';
import '../features/donations/presentation/details.dart';
import '../features/messaging/presentation/chat.dart';
import '../features/notifications/presentation/notifications.dart';
import '../features/profile/presentation/profile.dart';
import '../features/tracking/presentation/tracking.dart';
import '../features/sustainability/presentation/assistant.dart';
import '../features/verification/presentation/handoff.dart';
import '../shared/providers.dart';

class RouterRefresh extends ChangeNotifier {
  bool _scheduled = false;
  bool _disposed = false;

  // Stream and gateway updates can arrive in the same frame. Redirect once
  // after Riverpod has finished notifying listeners, not inside the update.
  void refresh() {
    if (_scheduled || _disposed) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Timer.run(() {
        _scheduled = false;
        if (!_disposed) notifyListeners();
      });
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = RouterRefresh();
  ref.listen(meProvider, (_, _) => refresh.refresh());
  ref.listen(gatewayProvider, (_, _) => refresh.refresh());
  final router = GoRouter(
    refreshListenable: refresh,
    redirect: (_, state) {
      final path = state.uri.path;
      final g = ref.read(gatewayProvider);
      final me = ref.read(meProvider);
      if (path == '/recovery' || path == '/demo') return null;
      if (g?.userId == null) {
        return ['/welcome', '/auth'].contains(path) ? null : '/welcome';
      }
      if (me.isLoading && me.value == null) {
        return path == '/loading' ? null : '/loading';
      }
      if (me.hasError || me.value?.suspended == true) {
        return path == '/account-error' ? null : '/account-error';
      }
      final role = me.value?.role;
      if (role == null) return path == '/setup' ? null : '/setup';
      if ([
        '/welcome',
        '/auth',
        '/setup',
        '/loading',
        '/account-error',
      ].contains(path)) {
        return '/';
      }
      if (path == '/create' && role != Role.donor ||
          path.startsWith('/admin') && role != Role.admin) {
        return '/';
      }
      return null;
    },
    errorBuilder: (context, state) => Scaffold(
      appBar: AppBar(),
      body: PageList(
        children: [
          Empty(
            'Page unavailable',
            'This page could not be opened.',
            action: 'Return home',
            onTap: () => context.go('/'),
          ),
        ],
      ),
    ),
    routes: [
      GoRoute(path: '/welcome', builder: (_, _) => const WelcomePage()),
      GoRoute(path: '/demo', builder: (_, _) => const DemoRolePage()),
      GoRoute(path: '/auth', builder: (_, _) => const AuthPage()),
      GoRoute(
        path: '/recovery',
        builder: (_, _) => const AuthPage(recovery: true),
      ),
      GoRoute(path: '/setup', builder: (_, _) => const SetupPage()),
      GoRoute(path: '/loading', builder: (_, _) => const _Splash()),
      GoRoute(path: '/account-error', builder: (_, _) => const _AccountError()),
      ShellRoute(
        builder: (_, _, child) => Shell(child: child),
        routes: [
          GoRoute(path: '/', builder: (_, _) => const Dashboard()),
          GoRoute(
            path: '/mine',
            builder: (_, s) => Listings(
              mode: 'mine',
              focus: s.uri.queryParameters['search'] == '1',
            ),
          ),
          GoRoute(
            path: '/explore',
            builder: (_, s) => Listings(
              mode: 'discover',
              focus: s.uri.queryParameters['search'] == '1',
              recommended: s.uri.queryParameters['match'] == '1',
            ),
          ),
          GoRoute(path: '/chat', builder: (_, _) => const ChatList()),
          GoRoute(path: '/profile', builder: (_, _) => const ProfilePage()),
          GoRoute(path: '/admin', builder: (_, _) => const AdminPage()),
        ],
      ),
      GoRoute(path: '/create', builder: (_, _) => const CreateDonation()),
      GoRoute(
        path: '/donation/:id',
        builder: (_, s) => DonationDetails(id: s.pathParameters['id']!),
      ),
      GoRoute(
        path: '/tracking/:id',
        builder: (_, s) => TrackingPage(id: s.pathParameters['id']!),
      ),
      GoRoute(
        path: '/verify/:id/:kind',
        builder: (_, s) => ScannerPage(
          id: s.pathParameters['id']!,
          pickup: s.pathParameters['kind'] == 'pickup',
        ),
      ),
      GoRoute(path: '/success', builder: (_, _) => const SuccessPage()),
      GoRoute(
        path: '/chat/:id',
        builder: (_, s) =>
            ChatPage(id: s.pathParameters['id']!, title: s.extra as String?),
      ),
      GoRoute(
        path: '/notifications',
        builder: (_, _) => const NotificationPage(),
      ),
      GoRoute(path: '/impact', builder: (_, _) => const ImpactPage()),
      GoRoute(
        path: '/sustainability',
        builder: (_, _) => const SustainabilityAssistantPage(),
      ),
      GoRoute(
        path: '/achievements',
        builder: (_, _) => const AchievementsPage(),
      ),
      GoRoute(
        path: '/history',
        builder: (_, _) => const Listings(mode: 'history'),
      ),
      GoRoute(
        path: '/saved',
        builder: (_, _) => const Listings(mode: 'saved'),
      ),
      GoRoute(path: '/partners', builder: (_, _) => const PartnersPage()),
      GoRoute(path: '/edit', builder: (_, _) => const SetupPage(edit: true)),
      GoRoute(path: '/settings', builder: (_, _) => const SettingsPage()),
      GoRoute(
        path: '/organization',
        builder: (_, _) => const OrganizationPage(),
      ),
      GoRoute(path: '/help', builder: (_, _) => const SupportPage()),
      GoRoute(
        path: '/help/:section',
        builder: (_, s) => SupportPage(section: s.pathParameters['section']),
      ),
      GoRoute(
        path: '/admin/:section',
        builder: (_, s) => AdminPage(section: s.pathParameters['section']),
      ),
    ],
  );
  ref.onDispose(() {
    router.dispose();
    refresh.dispose();
  });
  return router;
});

class _Splash extends StatelessWidget {
  const _Splash();
  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 300),
        builder: (_, opacity, child) => Opacity(opacity: opacity, child: child),
        child: const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Brand(),
            SizedBox(height: 20),
            CircularProgressIndicator(),
          ],
        ),
      ),
    ),
  );
}

class _AccountError extends ConsumerWidget {
  const _AccountError();
  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    body: SafeArea(
      child: PageList(
        children: [
          Empty(
            'Account unavailable',
            'Check your connection or contact your FoodBridge administrator if your account has been suspended.',
            action: 'Retry',
            onTap: () => ref.invalidate(meProvider),
          ),
        ],
      ),
    ),
  );
}
