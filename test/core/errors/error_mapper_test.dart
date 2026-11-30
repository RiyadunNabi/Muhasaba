import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:life_tracker/core/errors/error_mapper.dart';
import 'package:life_tracker/core/errors/failure.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  group('mapErrorToFailure', () {
    test('returns existing Failure unchanged', () {
      const f = ValidationFailure('bad input');
      expect(mapErrorToFailure(f), same(f));
    });

    test('maps SocketException and TimeoutException to NetworkFailure', () {
      expect(
        mapErrorToFailure(const SocketException('offline')),
        isA<NetworkFailure>(),
      );
      expect(
        mapErrorToFailure(TimeoutException('timed out')),
        isA<NetworkFailure>(),
      );
    });

    test('maps Postgres FK violation 23503 to ConflictFailure', () {
      final failure = mapErrorToFailure(
        const PostgrestException(message: 'fk violation', code: '23503'),
      );
      expect(failure, isA<ConflictFailure>());
      expect(failure.message, contains('Archive'));
    });

    test('maps Postgres check violation 23514 to ValidationFailure', () {
      final failure = mapErrorToFailure(
        const PostgrestException(
          message: 'A tag cannot be moved under one of its own sub-tags',
          code: '23514',
        ),
      );
      expect(failure, isA<ValidationFailure>());
      expect(failure.message, contains('own sub-tags'));
    });

    test('maps PGRST106 to helpful schema ServerFailure', () {
      final failure = mapErrorToFailure(
        const PostgrestException(message: 'invalid schema', code: 'PGRST106'),
      );
      expect(failure, isA<ServerFailure>());
      expect(failure.message, contains('muhasaba'));
    });

    test('maps AuthRetryableFetchException to NetworkFailure', () {
      expect(
        mapErrorToFailure(AuthRetryableFetchException(message: 'network down')),
        isA<NetworkFailure>(),
      );
    });

    test('maps GoogleSignInException to AuthFailure', () {
      final failure = mapErrorToFailure(
        const GoogleSignInException(
          code: GoogleSignInExceptionCode.clientConfigurationError,
          description: 'missing serverClientId',
        ),
      );
      expect(failure, isA<AuthFailure>());
      expect(failure.message, contains('OAuth'));
    });
  });
}
