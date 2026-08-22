import 'package:flutter/material.dart';

/// FIX-AUDIT-M7: evita pushes duplicados por doble-tap.
///
/// Si la ruta desde la que se pulsa ya no es la "current" (hay un diálogo u
/// otra pantalla encima), el tap se ignora en lugar de apilar otra copia de
/// la pantalla destino. Úsalo en TODOS los onTap que hacen Navigator.push.
Future<T?> pushOnce<T extends Object?>(
  BuildContext context,
  Route<T> route,
) {
  final modal = ModalRoute.of(context);
  if (modal != null && !modal.isCurrent) {
    return Future.value(null);
  }
  return Navigator.of(context).push(route);
}

/// Variante para MaterialPageRoute con builder (azúcar de pushOnce).
Future<T?> pushScreenOnce<T extends Object?>(
  BuildContext context,
  WidgetBuilder builder, {
  RouteSettings? settings,
}) {
  return pushOnce(
    context,
    MaterialPageRoute<T>(builder: builder, settings: settings),
  );
}
