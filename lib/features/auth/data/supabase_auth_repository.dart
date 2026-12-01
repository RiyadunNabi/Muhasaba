import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:life_tracker/core/constants/env_config.dart';
import 'package:life_tracker/core/errors/error_mapper.dart';
import 'package:life_tracker/core/errors/failure.dart';
import 'package:life_tracker/features/auth/domain/auth_repository.dart';
import 'package:life_tracker/features/auth/domain/user_profile.dart';
import 'package:life_tracker/shared/domain/default_tags.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Supabase + native Google Sign-In implementation of [AuthRepository]
/// (see docs/adr/0005-native-google-sign-in.md).
class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._client, {String? googleWebClientId})
    : _googleWebClientId = googleWebClientId ?? EnvConfig.googleWebClientId;

  final SupabaseClient _client;
  final String _googleWebClientId;

  // `GoogleSignIn.instance.initialize` must be called at most once per process.
  static Future<void>? _googleInitFuture;
  static String? _processRawNonce;

  static String _generateRawNonce() {
    final random = Random.secure();
    final bytes = List<int>.generate(32, (_) => random.nextInt(256));
    return base64UrlEncode(bytes);
  }

  Future<String> _ensureGoogleInitialized() async {
    if (_googleWebClientId.isEmpty) {
      throw const AuthFailure(
        'GOOGLE_WEB_CLIENT_ID is missing. Pass it via --dart-define-from-file=env.json.',
      );
    }

    if (_googleInitFuture == null) {
      final rawNonce = _generateRawNonce();
      final hashedNonce = sha256.convert(utf8.encode(rawNonce)).toString();
      _processRawNonce = rawNonce;
      _googleInitFuture = GoogleSignIn.instance
          .initialize(serverClientId: _googleWebClientId, nonce: hashedNonce)
          .catchError((Object error, StackTrace stackTrace) {
            _googleInitFuture = null;
            _processRawNonce = null;
            Error.throwWithStackTrace(error, stackTrace);
          });
    }

    await _googleInitFuture;
    return _processRawNonce!;
  }

  @override
  Future<bool> signInWithGoogle() async {
    try {
      final rawNonce = await _ensureGoogleInitialized();
      final account = await GoogleSignIn.instance.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        throw const AuthFailure(
          'Google Sign-In did not return an ID token. Check GOOGLE_WEB_CLIENT_ID.',
        );
      }

      await _client.auth.signInWithIdToken(
        provider: OAuthProvider.google,
        idToken: idToken,
        nonce: rawNonce,
      );

      await ensureProfile();
      return true;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) {
        return false;
      }
      throw mapErrorToFailure(e);
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }

  @override
  Future<void> signOut() async {
    try {
      await _client.auth.signOut();
      if (_googleInitFuture != null) {
        try {
          await GoogleSignIn.instance.signOut();
        } catch (_) {
          // Supabase session is already cleared; ignore Google SDK cleanup errors.
        }
      }
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }

  @override
  Future<UserProfile> ensureProfile() async {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw const AuthFailure('Not signed in.');
    }

    final meta = user.userMetadata;
    final displayName =
        (meta?['full_name'] as String?) ??
        (meta?['name'] as String?) ??
        user.email?.split('@').first;
    final tz = DateTime.now().timeZoneName;

    try {
      // Idempotent insert: creates the row on first login without overwriting
      // user preferences on subsequent launches.
      await _client
          .from('profiles')
          .upsert(
            {
              'id': user.id,
              'display_name': displayName,
              'timezone': tz.isNotEmpty ? tz : 'UTC',
            },
            onConflict: 'id',
            ignoreDuplicates: true,
          );

      final row = await _client
          .from('profiles')
          .select()
          .eq('id', user.id)
          .single();

      await _seedDefaultTagsIfEmpty();
      return _profileFromMap(row);
    } catch (e) {
      throw mapErrorToFailure(e);
    }
  }

  /// Best-effort one-time seeding of starter tags for brand-new accounts that
  /// have zero tags yet. Never runs once the user already has any tags.
  Future<void> _seedDefaultTagsIfEmpty() async {
    try {
      final existing = await _client.from('tags').select('id').limit(1);
      if (existing.isNotEmpty) return;

      final rootRows = await _client
          .from('tags')
          .insert([
            for (final preset in DefaultTagsCatalog.presets)
              {'name': preset.name, 'color': preset.color, 'icon': preset.icon},
          ])
          .select('id, name');

      final idByName = {
        for (final row in rootRows)
          (row['name'] as String).toLowerCase(): row['id'] as String,
      };

      final childPayload = <Map<String, dynamic>>[];
      for (final preset in DefaultTagsCatalog.presets) {
        final parentId = idByName[preset.name.toLowerCase()];
        if (parentId == null) continue;
        for (final sub in preset.subTags) {
          childPayload.add({
            'parent_id': parentId,
            'name': sub.name,
            'color': sub.color,
            'icon': sub.icon,
          });
        }
      }
      if (childPayload.isNotEmpty) {
        await _client.from('tags').insert(childPayload);
      }
    } catch (_) {
      // Never block sign-in if starter tag seeding encounters a transient issue;
      // the user can still 1-tap add them on the Tags tab.
    }
  }

  static UserProfile _profileFromMap(Map<String, dynamic> map) {
    return UserProfile(
      id: map['id'] as String,
      displayName: map['display_name'] as String?,
      timezone: (map['timezone'] as String?) ?? 'UTC',
      preferredDayView: (map['preferred_day_view'] as String?) ?? 'list',
      createdAt: map['created_at'] != null
          ? DateTime.parse(map['created_at'] as String)
          : null,
      updatedAt: map['updated_at'] != null
          ? DateTime.parse(map['updated_at'] as String)
          : null,
    );
  }
}
