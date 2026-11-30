import 'dart:async';
import 'dart:io';

import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:life_tracker/core/errors/failure.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Translates low-level exceptions (Supabase, Google Sign-In, network) into
/// domain [Failure]s safe to display to the user.
Failure mapErrorToFailure(Object error) {
  if (error is Failure) return error;

  if (error is SocketException ||
      error is TimeoutException ||
      error is http.ClientException) {
    return NetworkFailure.withCause(error);
  }

  if (error is PostgrestException) {
    return _mapPostgrest(error);
  }

  if (error is AuthException) {
    if (error is AuthRetryableFetchException) {
      return NetworkFailure.withCause(error);
    }
    return AuthFailure(
      error.message.isNotEmpty
          ? error.message
          : 'Authentication failed. Please sign in again.',
      cause: error,
    );
  }

  if (error is GoogleSignInException) {
    return switch (error.code) {
      GoogleSignInExceptionCode.canceled => AuthFailure(
        'Sign-in was canceled.',
        cause: error,
      ),
      GoogleSignInExceptionCode.clientConfigurationError ||
      GoogleSignInExceptionCode.providerConfigurationError => AuthFailure(
        'Google Sign-In is not configured correctly. Check your OAuth client IDs and SHA-1.',
        cause: error,
      ),
      _ => AuthFailure(
        error.description ?? 'Google Sign-In failed. Please try again.',
        cause: error,
      ),
    };
  }

  return UnknownFailure.withCause(error);
}

Failure _mapPostgrest(PostgrestException error) {
  final code = error.code;
  return switch (code) {
    // Foreign key violation (e.g. deleting a tag referenced by cards/templates).
    '23503' => ConflictFailure(
      'This item is still in use and cannot be deleted. Archive it instead.',
      cause: error,
    ),
    // Unique constraint violation.
    '23505' => ConflictFailure(
      'An identical item already exists.',
      cause: error,
    ),
    // Check constraint or trigger validation failure (e.g. tag cycle check).
    '23514' => ValidationFailure(
      error.message.isNotEmpty ? error.message : 'Invalid input.',
      cause: error,
    ),
    // RLS / permission denied.
    '42501' => AuthFailure(
      'You do not have permission to access this data. Please sign in again.',
      cause: error,
    ),
    // PostgREST schema not added to Exposed schemas.
    'PGRST106' => ServerFailure(
      'The "muhasaba" schema is not exposed in Supabase Data API settings.',
      cause: error,
    ),
    _ => ServerFailure(
      error.message.isNotEmpty
          ? error.message
          : 'Server error. Please try again.',
      cause: error,
    ),
  };
}
