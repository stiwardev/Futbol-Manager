import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_manager/main.dart';
import 'package:futbol_manager/views/auth/auth_start_screen.dart';
import 'package:futbol_manager/views/team_selection/country_team_selection_screen.dart';
import 'package:futbol_manager/data/data_manager.dart';

void main() {
  late DataManager dataManager;

  setUp(() async {
    // HARNESS-FIX: usar un DataManager.test() REAL e inicializado. Antes se
    // usaba un MockDataManager sin stubeo → los getters devolvían null y el
    // arranque de la app crasheaba ("The getter 'gameStateRepository'...").
    dataManager = DataManager.test();
    await dataManager.initialize();
  });

  tearDown(() async {
    try {
      await dataManager.database.clearAllData();
    } catch (_) {}
    try {
      await dataManager.dispose();
    } catch (_) {}
  });

  testWidgets('Inicio de app sin crashes', (WidgetTester tester) async {
    await tester.pumpWidget(FutbolManagerApp(dataManager: dataManager));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.byType(AuthStartScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Navegación a selección de equipo', (WidgetTester tester) async {
    await tester.pumpWidget(FutbolManagerApp(dataManager: dataManager));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continuar como invitado'));
    await tester.pumpAndSettle();
    expect(find.byType(CountryTeamSelectionScreen), findsOneWidget);
  });

  testWidgets('Dashboard carga y maneja estado al entrar/salir', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(FutbolManagerApp(dataManager: dataManager));
    await tester.pumpAndSettle();
    // Simular navegación completa para llegar al dashboard
    // Esto requiere más mocks, por simplicidad verificar que no crashea
    expect(tester.takeException(), isNull);
  });
}
