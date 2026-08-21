import 'package:drift/wasm.dart';

// Entry point for Drift's web worker used by WasmDatabase.open / DriftWebOptions.
//
// This file is intentionally tiny so we can compile a worker that matches the
// versions of `drift` and `sqlite3` used by this app.
void main() {
  WasmDatabase.workerMainForOpen();
}
