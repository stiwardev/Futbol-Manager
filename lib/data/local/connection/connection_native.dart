import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:drift_flutter/drift_flutter.dart';

QueryExecutor openConnection(String name) {
  // TEST-ISOLATION: los integration tests en desktop arrancan la app real,
  // que abriría la MISMA BD del jugador (Documents). Con FM_DB_OVERRIDE se
  // redirige la conexión a un archivo temporal y el test nunca toca datos
  // reales. Solo lo define el runner de tests.
  final override = Platform.environment['FM_DB_OVERRIDE'];
  if (override != null && override.isNotEmpty) {
    final file = File(override);
    if (!file.parent.existsSync()) {
      file.parent.createSync(recursive: true);
    }
    return NativeDatabase.createInBackground(file);
  }
  return driftDatabase(name: name);
}

QueryExecutor openMemoryConnection() {
  return NativeDatabase.memory();
}
