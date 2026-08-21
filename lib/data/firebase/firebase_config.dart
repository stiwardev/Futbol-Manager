import 'package:firebase_core/firebase_core.dart';

class FirebaseConfig {
  // ⚠️ ATENCIÓN: Este archivo necesita configuración antes de usar en producción
  //
  // Para obtener tus credenciales de Firebase:
  // 1. Ve a https://console.firebase.google.com/
  // 2. Selecciona tu proyecto (o crea uno nuevo)
  // 3. Ve a Configuración del proyecto > Tus apps
  // 4. Agrega una app para cada plataforma (Android, iOS, Web)
  // 5. Copia los valores de configuración aquí
  //
  // IMPORTANTE: Sin estas credenciales reales, Firebase NO funcionará en producción.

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
}
