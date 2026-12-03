/// Core route paths used by the app shell and auth guard.
///
/// Feature-specific routes live inside their own feature folder so adding or
/// removing a feature never touches this file.
abstract final class CoreRoutes {
  static const login = '/login';
  static const settings = '/settings';
  static const tags = '/tags';
}
