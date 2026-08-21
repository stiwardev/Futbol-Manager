// Flutter web bootstrap script.
// This file is loaded by web/index.html after flutter.js.
// It starts the Flutter engine and runs the app.

window.addEventListener('load', function () {
  // Use the entrypoint-based loader for broad compatibility.
  // This avoids relying on `_flutter.buildConfig`, which is injected by some
  // build pipelines but may be missing in custom setups.
  _flutter.loader.loadEntrypoint({
    entrypointUrl: 'main.dart.js',
    onEntrypointLoaded: function (engineInitializer) {
      engineInitializer
        .initializeEngine()
        .then(function (appRunner) {
          return appRunner.runApp();
        });
    },
  });
});
