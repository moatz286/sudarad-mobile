import 'dart:async';
import 'package:flutter/foundation.dart';

/// Bridges a Riverpod [Stream] of auth state changes into a [Listenable] so
/// go_router can react to login/logout without polling.
class GoRouterRefreshStream extends ChangeNotifier {
  GoRouterRefreshStream(Stream<dynamic> stream) {
    notifyListeners();
    _subscription = stream.asBroadcastStream().listen((_) => notifyListeners());
  }

  late final StreamSubscription<dynamic> _subscription;

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}
