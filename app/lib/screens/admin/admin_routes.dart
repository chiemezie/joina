import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'people_screens.dart';
import 'review_screens.dart';

/// The admin pages: the review queue, people and the log.
List<RouteBase> adminRoutes() => [
  GoRoute(path: '/admin', builder: (context, state) => const ReviewQueueScreen()),
  GoRoute(path: '/admin/people', builder: (context, state) => const PeopleScreen()),
  GoRoute(path: '/admin/log', builder: (context, state) => const AuditLogScreen()),
  GoRoute(
    path: '/admin/review/:id',
    builder: (context, state) => ReviewDetailScreen(userId: state.pathParameters['id']!),
  ),
];

/// The admin pages, on the website only (T100). Reviewing photos and people's details is staff
/// work done on a computer, and the phone apps that go to the stores carry only what riders use:
/// the admin screens are not built into them at all. On a phone an admin's account behaves like
/// any rider's.
final adminRoutesProvider = Provider<List<RouteBase>>((ref) => kIsWeb ? adminRoutes() : const []);

/// True on the website. It is for the Joina team only (T100): riders use the phone apps, so the
/// website has no sign-up and sends a signed-in rider to a "use the app" page.
final teamWebsiteProvider = Provider<bool>((ref) => ref.watch(adminRoutesProvider).isNotEmpty);
