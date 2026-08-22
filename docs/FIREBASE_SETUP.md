# Configurar Firebase (login cloud + backups + sync)

> Estado actual: la app funciona **100% offline/invitado** aunque Firebase no
> esté configurado. Al arrancar con credenciales placeholder verás un aviso
> "Modo sin conexión" en la pantalla de inicio; el login cloud y la
> sincronización quedan deshabilitados sin bloquear el juego.

## Paso 1 — Crear el proyecto y las apps

1. Abre https://console.firebase.google.com y crea (o entra en) tu proyecto.
2. **Configuración del proyecto → Tus apps** y agrega:
   - App **Android** (package name: el de `android/app/build.gradle.kts`,
     campo `applicationId`)
   - App **iOS** (bundle ID: el de `ios/Runner.xcodeproj`, hoy
     `com.tuempresa.futbolmanager` — ajústalo si cambias el bundle real)
   - App **Web** (solo si vas a compilar para web)
3. Copia los valores de configuración de cada app.

## Paso 2 — Pegar credenciales en el código

Edita `lib/data/firebase/firebase_config.dart` y reemplaza los placeholders
(`TU_API_KEY_ANDROID`, `TU_PROJECT_ID`, etc.) por los valores reales.

### Alternativa recomendada: FlutterFire CLI

```powershell
dart pub global activate flutterfire_cli
flutterfire configure
```

Esto genera `lib/firebase_options.dart` con `DefaultFirebaseOptions`.
Si usas esta vía, cambia `FirebaseConfig.platformOptions` para devolver
`DefaultFirebaseOptions.currentPlatform` (o pega los valores generados en
esta clase). El flag `isCloudAvailable` seguirá funcionando porque detecta
placeholders; con opciones generadas ya devuelve `true`.

## Paso 3 — Habilitar Authentication

1. Consola → **Authentication → Sign-in method**
2. **Add new provider → Email/Password → Enable → Save**

Sin este paso el login devolverá `operation-not-allowed`
(la app lo traduce a un mensaje claro y sugiere jugar como invitado).

## Paso 4 — Crear Firestore (backups multi-dispositivo)

1. Consola → **Firestore Database → Create database** (modo production).
2. Reglas mínimas: cada usuario solo lee/escribe su propio espacio:

```
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    match /users/{uid}/{document=**} {
      allow read, write: if request.auth != null && request.auth.uid == uid;
    }
  }
}
```

## Android extra: google-services.json (opcional pero recomendado)

La app inicializa Firebase manualmente con `initializeApp(options:)`, así que
el `google-services.json` no es obligatorio para compilar. Aun así,
descárgalo desde Configuración del proyecto y colócalo en
`android/app/google-services.json`, aplicando el plugin `google-services`
en `android/app/build.gradle.kts`, si prefieres el flujo estándar de Gradle.

## Verificación rápida

1. Ejecuta la app → NO debe aparecer el banner "Modo sin conexión".
2. Crea una cuenta desde la pantalla de inicio → debe loguear sin error.
3. En Ajustes → Backups: sube un backup y comprueba que aparece en
   Firestore bajo `users/{uid}/...`.

## Notas técnicas

- La decisión "nube disponible" se calcula una vez en el arranque
  (`FirebaseConfig.isCloudAvailable`) y se propaga hasta la UI.
- Si `initializeApp` falla en runtime (sin red al primer arranque, clave
  inválida…), la app arranca igual en modo offline; no hay ErrorApp de
  bloqueo por Firebase. `ErrorApp` solo aparece si falla la base de datos
  local (DataManager), que sí impide jugar.
