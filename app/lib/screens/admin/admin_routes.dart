import 'package:go_router/go_router.dart';

import 'people_screens.dart';
import 'review_screens.dart';

/// The admin pages: the review queue, people and the log. Only the website has them (T100);
/// see `adminRoutesProvider` in app.dart.
List<RouteBase> adminRoutes() => [
  GoRoute(path: '/admin', builder: (context, state) => const ReviewQueueScreen()),
  GoRoute(path: '/admin/people', builder: (context, state) => const PeopleScreen()),
  GoRoute(path: '/admin/log', builder: (context, state) => const AuditLogScreen()),
  GoRoute(
    path: '/admin/review/:id',
    builder: (context, state) => ReviewDetailScreen(userId: state.pathParameters['id']!),
  ),
];
