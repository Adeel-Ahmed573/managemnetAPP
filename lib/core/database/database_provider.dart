import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_database.dart';

/// Root database provider. Overridden at startup in `main.dart` and in tests.
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  throw UnimplementedError(
    'appDatabaseProvider must be overridden with an opened AppDatabase instance.',
  );
});
