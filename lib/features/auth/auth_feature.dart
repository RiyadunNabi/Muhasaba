import 'package:flutter_riverpod/misc.dart';
import 'package:go_router/go_router.dart';
import 'package:life_tracker/core/constants/route_paths.dart';
import 'package:life_tracker/core/feature/app_feature.dart';
import 'package:life_tracker/features/auth/presentation/providers/auth_providers.dart';
import 'package:life_tracker/features/auth/presentation/screens/account_settings_screen.dart';
import 'package:life_tracker/features/auth/presentation/screens/login_screen.dart';
import 'package:material_ui/material_ui.dart';

/// Authentication and user profile feature module.
class AuthFeature extends AppFeature {
  const AuthFeature({required this.appName, required this.appTagline});

  final String appName;
  final String appTagline;

  static const accountSettingsPath = '/settings/account';

  @override
  String get id => 'auth';

  @override
  FeatureSettingsEntry get settingsEntry => const FeatureSettingsEntry(
    title: 'Account',
    subtitle: 'Profile details & sign out',
    icon: Icons.person_outline,
    path: accountSettingsPath,
  );

  @override
  List<RouteBase> get routes => [
    GoRoute(
      path: CoreRoutes.login,
      builder: (context, state) =>
          LoginScreen(appName: appName, appTagline: appTagline),
    ),
    GoRoute(
      path: accountSettingsPath,
      builder: (context, state) => const AccountSettingsScreen(),
    ),
  ];

  @override
  List<ProviderListenable<Object?>> get eagerProviders => [
    profileBootstrapProvider,
  ];
}
