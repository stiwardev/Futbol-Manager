import 'package:flutter/material.dart';

/// ErrorApp: Pantalla de error definitivo cuando la app no puede inicializar
/// Se muestra si Firebase falla O si DataManager no puede inicializarse
class ErrorApp extends StatelessWidget {
  final String error;
  final bool isFirebaseError;
  final StackTrace? stackTrace;

  /// C2-FIX: acción del botón "Reintentar". Si es null, el botón queda inerte
  /// (antes siempre lo estaba y la pantalla era un callejón sin salida).
  final VoidCallback? onRetry;

  const ErrorApp({
    super.key,
    required this.error,
    this.isFirebaseError = false,
    this.stackTrace,
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Futbol Manager - Error',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true),
      home: Scaffold(
        backgroundColor: const Color(0xFF0A0E1A),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Error icon
                  Container(
                    width: 80,
                    height: 80,
                    decoration: BoxDecoration(
                      color: Colors.red.withAlpha(25), // 0.1 opacity
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.red, width: 2),
                    ),
                    child: const Icon(
                      Icons.error_outline,
                      size: 40,
                      color: Colors.red,
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Title
                  Text(
                    'No se pudo inicializar la aplicación',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Error type
                  Text(
                    isFirebaseError
                        ? 'Error de conectividad con Firebase'
                        : 'Error inicializando base de datos',
                    textAlign: TextAlign.center,
                    style: Theme.of(
                      context,
                    ).textTheme.labelLarge?.copyWith(color: Colors.orange),
                  ),
                  const SizedBox(height: 16),

                  // Error description
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.red.withAlpha(12), // 0.05 opacity
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: Colors.red.withAlpha(51),
                      ), // 0.2 opacity
                    ),
                    child: Text(
                      error,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Colors.grey[400],
                        fontFamily: 'monospace',
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Suggestions
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Posibles soluciones:',
                          style: Theme.of(context).textTheme.labelLarge
                              ?.copyWith(color: Colors.white70),
                        ),
                        const SizedBox(height: 8),
                        ...([
                          '• Verifica tu conexión a internet',
                          '• Reinicia la aplicación',
                          '• Limpia el caché y datos de la app',
                          '• Verifica tu versión de Flutter',
                        ]).map(
                          (suggestion) => Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              suggestion,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: Colors.grey[500]),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Action button
                  ElevatedButton(
                    onPressed: onRetry ?? () {},
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.red.withAlpha(204), // 0.8 opacity
                      padding: const EdgeInsets.symmetric(
                        horizontal: 32,
                        vertical: 12,
                      ),
                    ),
                    child: const Text('Reintentar'),
                  ),
                  const SizedBox(height: 12),

                  // Footer
                  Text(
                    'Si el problema persiste, contacta con soporte',
                    textAlign: TextAlign.center,
                    style: Theme.of(
                      context,
                    ).textTheme.labelSmall?.copyWith(color: Colors.grey[600]),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
