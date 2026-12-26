import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Routes the global `sqflite` factory to the FFI implementation so tests run
/// against a real SQLite engine on the host. Pass to `setUpAll`.
void useFfiSqlite() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
}

/// Keep SQLite queries on the widget test isolate so pumpAndSettle can drain
/// their futures without waiting on messages from a separate isolate.
void useWidgetSqlite() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfiNoIsolate;
}
