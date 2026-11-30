/// Single place to rename the app or adjust app-wide constants
/// (see docs/architecture/spec.md §11.1).
///
/// The Android launcher label lives in
/// `android/app/src/main/res/values/strings.xml`.
abstract final class AppConfig {
  static const appName = 'Muhasaba';
  static const appTagline = 'Plan your day. Reflect with clarity.';
}
