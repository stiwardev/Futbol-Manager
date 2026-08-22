import 'dart:io' show Platform;

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import '../../core/logging/app_logger.dart';

/// Configuración de Firebase.
///
/// SETUP COMPLETO en `docs/FIREBASE_SETUP.md`. Resumen:
/// 1. Consola de Firebase → crea/selecciona el proyecto
/// 2. Agrega apps Android/iOS/Web y copia sus credenciales abajo
///    (o usa `flutterfire configure` para generar firebase_options.dart
///    y adapta esta clase a DefaultFirebaseOptions.currentPlatform)
/// 3. Authentication → Sign-in method → habilita Email/Password
///
/// Mientras los valores sean placeholders (`TU_...`), [isCloudAvailable]
/// devuelve false y la app arranca igual en modo offline/invitado:
/// el login cloud y la sync quedan deshabilitados sin bloquear el juego.
class FirebaseConfig {
  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'TU_API_KEY_ANDROID',
    appId: 'TU_APP_ID_ANDROID',
    messagingSenderId: 'TU_SENDER_ID',
    projectId: 'TU_PROJECT_ID',
    storageBucket: 'TU_PROJECT_ID.appspot.com',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'TU_API_KEY_IOS',
    appId: 'TU_APP_ID_IOS',
    messagingSenderId: 'TU_SENDER_ID',
    projectId: 'TU_PROJECT_ID',
    storageBucket: 'TU_PROJECT_ID.appspot.com',
    iosBundleId: 'com.tuempresa.futbolmanager',
  );

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'TU_API_KEY_WEB',
    appId: 'TU_APP_ID_WEB',
    messagingSenderId: 'TU_SENDER_ID',
    projectId: 'TU_PROJECT_ID',
    storageBucket: 'TU_PROJECT_ID.appspot.com',
    authDomain: 'TU_PROJECT_ID.firebaseapp.com',
  );

  /// Opciones de la plataforma actual (misma lógica que usaba main()).
  static FirebaseOptions get platformOptions {
    if (kIsWeb) return web;
    if (Platform.isAndroid) return android;
    if (Platform.isIOS) return ios;
    return web;
  }

  /// FlutterFire solo tiene implementación nativa en Android/iOS/Web/macOS.
  /// En Windows/Linux initializeApp lanzaría MissingPluginException, así que
  /// se trata como plataforma no soportada → modo offline desde el arranque.
  static bool get isPlatformSupported {
    if (kIsWeb) return true;
    return Platform.isAndroid || Platform.isIOS;
  }

  static bool _isPlaceholder(FirebaseOptions o) =>
      o.apiKey.startsWith('TU_') || o.projectId == 'TU_PROJECT_ID';

  /// true si las opciones de ESTA plataforma ya no son placeholders.
  static bool get platformConfigured => !_isPlaceholder(platformOptions);

  /// La nube puede usarse solo con credenciales reales y plataforma soportada.
  /// Se calcula una vez y se cachea (el resultado no cambia en runtime).
  static bool? _cloudAvailableCache;

  static bool get isCloudAvailable => _cloudAvailableCache ??= _compute();

  static bool _compute() {
    if (!isPlatformSupported) {
      AppLogger.warning(
        'Firebase DESHABILITADO: FlutterFire no soporta esta plataforma.',
      );
      return false;
    }
    if (!platformConfigured) {
      AppLogger.warning(
        'Firebase DESHABILITADO: credenciales placeholder '
        '(ver docs/FIREBASE_SETUP.md).',
      );
      return false;
    }
    return true;
  }

  /// Resetea la caché (solo para tests / reinicio de la app).
  static void resetCache() => _cloudAvailableCache = null;
}
