import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:food_app/pages/home/client_home_page.dart';
import 'package:food_app/widgets/tracking/tracking_stop_listener.dart';

/// go_router owns the shell. A new home replaces the stack. A notification
/// page is pushed on top. Button taps that already use Navigator stay there.
class AppRouter {
  AppRouter._();

  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  static GoRouter? _router;

  static GoRouter get router {
    final current = _router;
    if (current == null) {
      throw StateError('AppRouter.create was not called');
    }
    return current;
  }

  static void create({
    required Widget boot,
    required List<NavigatorObserver> observers,
  }) {
    if (_router != null) return;
    _router = GoRouter(
      navigatorKey: navigatorKey,
      initialLocation: '/boot',
      overridePlatformDefaultLocation: true,
      observers: observers,
      onException: (_, _, _) {},
      routes: [
        GoRoute(
          path: '/boot',
          builder: (_, _) => boot,
        ),
        GoRoute(
          path: '/home',
          pageBuilder: (_, state) {
            final extra = state.extra;
            final home = extra is _HomePage ? extra : null;
            // A new key drops pages opened with Navigator.push, including
            // login. The same /home path would leave that page on screen.
            final token = home?.token ?? 'home';
            final page = home?.page ?? const ClientHomePage();
            return MaterialPage<void>(
              key: ValueKey<Object>(token),
              name: state.path,
              child: TrackingStopListener(
                key: ValueKey<Object>(token),
                child: page,
              ),
            );
          },
        ),
        GoRoute(
          // Not /open. That path is a shared link (store, product, reel) and
          // DeepLinkService opens it. This route is only AppRouter.pushPage.
          path: '/page',
          builder: (_, state) {
            final page = state.extra;
            if (page is Widget) return page;
            return const Scaffold(backgroundColor: Color(0xFFF5F0E6));
          },
        ),
      ],
    );
  }

  static void goHome(Widget page) {
    router.go('/home', extra: _HomePage(page));
  }

  static void pushPage(Widget page) {
    router.push('/page', extra: page);
  }

  /// Replaces the page the user is looking at. A go_router page stays on the
  /// router. A normal button page stays on the navigator.
  static void replaceTop(BuildContext context, Widget page) {
    final name = ModalRoute.of(context)?.settings.name;
    if (name == '/page') {
      router.pushReplacement<void>('/page', extra: page);
      return;
    }
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => page),
    );
  }
}

class _HomePage {
  _HomePage(this.page);

  final Widget page;
  final Object token = Object();
}
