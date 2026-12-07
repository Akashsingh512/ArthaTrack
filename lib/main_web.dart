// Laptop/browser test entry point. NOT used by the Android build.
// Run with:  flutter run -d chrome -t lib/main_web.dart
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

import 'main.dart' as app;

void main() {
  // Browser has no native SQLite; use the WASM build (persists in IndexedDB).
  databaseFactory = databaseFactoryFfiWeb;
  app.main();
}
