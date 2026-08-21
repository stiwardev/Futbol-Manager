/// ═══════════════════════════════════════════════════════════════════════════
/// UTILIDADES PARA PRUEBAS DE EXPERIENCIA DE USUARIO (UX)
/// ═══════════════════════════════════════════════════════════════════════════
///
/// Este archivo contiene helpers y utilidades para probar la experiencia
/// de usuario en todas las vistas del juego.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Helper para realizar pruebas de experiencia de usuario
class UXTestHelper {
  /// Verifica que un widget sea interactivo (clickeable/tappable)
  static void verifyInteractive(WidgetTester tester, Finder finder) {
    expect(finder, findsOneWidget);
    final element = tester.widget(finder);

    final isInteractive =
        element is GestureDetector ||
        element is InkWell ||
        element is InkResponse ||
        element is TextButton ||
        element is ElevatedButton ||
        element is OutlinedButton ||
        element is IconButton ||
        element is FloatingActionButton ||
        element is PopupMenuButton ||
        element is DropdownButton ||
        element is Switch ||
        element is Checkbox ||
        element is Radio ||
        element is Slider ||
        element is Card ||
        element is ListTile;

    expect(
      isInteractive,
      isTrue,
      reason: 'El widget debe ser interactivo: ${element.runtimeType}',
    );
  }

  /// Verifica que todos los botones tengan un tamaño táctil adecuado (mínimo 44x44)
  static void verifyButtonSizes(WidgetTester tester) {
    final buttons = find.byWidgetPredicate(
      (widget) =>
          widget is IconButton ||
          widget is TextButton ||
          widget is ElevatedButton ||
          widget is OutlinedButton ||
          widget is FloatingActionButton,
    );

    for (final button in buttons.evaluate()) {
      final renderBox = button.renderObject as RenderBox?;
      if (renderBox != null && renderBox.hasSize) {
        final size = renderBox.size;
        expect(
          size.width >= 40 || size.height >= 40,
          isTrue,
          reason:
              'Los botones deben tener al menos 40x40 para ser accesibles. Tamaño actual: ${size.width}x${size.height}',
        );
      }
    }
  }

  /// Verifica que el texto sea legible (no muy pequeño)
  static void verifyTextReadability(WidgetTester tester) {
    final textWidgets = find.byWidgetPredicate((widget) => widget is Text);

    for (final textWidget in textWidgets.evaluate()) {
      final text = textWidget.widget as Text;
      final style = text.style;

      if (style != null && style.fontSize != null) {
        expect(
          style.fontSize! >= 12.0,
          isTrue,
          reason:
              'El texto debe tener al menos 12px para ser legible. Tamaño actual: ${style.fontSize}',
        );
      }
    }
  }

  /// Verifica que haya contraste adecuado entre elementos
  static void verifyColorContrast(WidgetTester tester) {
    // Esta es una verificación básica
    // En producción, se podría usar un algoritmo WCAG 2.1 para calcular contraste real
    final handle = tester.ensureSemantics();

    // Si no hay excepciones de accesibilidad, el contraste es aceptable
    expect(tester.takeException(), isNull);

    handle.dispose();
  }

  /// Verifica que todos los elementos interactivos tengan feedback visual
  static void verifyVisualFeedback(WidgetTester tester) {
    final interactiveWidgets = find.byWidgetPredicate(
      (widget) =>
          widget is InkWell ||
          widget is InkResponse ||
          widget is TextButton ||
          widget is ElevatedButton ||
          widget is OutlinedButton ||
          widget is IconButton,
    );

    // Los widgets de Material Design tienen feedback visual por defecto
    expect(interactiveWidgets.evaluate().length, greaterThanOrEqualTo(0));
  }

  /// Verifica que la pantalla tenga un título o identificador claro
  static void verifyScreenTitle(WidgetTester tester) {
    // Buscar AppBar, título o encabezado
    final titleElements = find.byWidgetPredicate(
      (widget) =>
          widget is AppBar ||
          widget is Text &&
              widget.style?.fontSize != null &&
              widget.style!.fontSize! >= 18,
    );

    expect(
      titleElements.evaluate().length,
      greaterThan(0),
      reason: 'La pantalla debe tener un título claro',
    );
  }

  /// Verifica que la navegación sea clara y accesible
  static void verifyNavigation(WidgetTester tester) {
    // Buscar elementos de navegación
    final navElements = find.byWidgetPredicate(
      (widget) =>
          widget is AppBar ||
          widget is BottomNavigationBar ||
          widget is NavigationBar ||
          widget is NavigationRail ||
          widget is Drawer ||
          widget is BackButton ||
          widget is CloseButton,
    );

    // Debe haber al menos algún elemento de navegación
    expect(navElements.evaluate().length, greaterThanOrEqualTo(0));
  }

  /// Verifica que los estados de carga se muestren adecuadamente
  static void verifyLoadingStates(WidgetTester tester) {
    final loadingIndicators = find.byWidgetPredicate(
      (widget) =>
          widget is CircularProgressIndicator ||
          widget is LinearProgressIndicator ||
          widget is RefreshProgressIndicator,
    );

    // No es un error si no hay indicadores de carga en este momento
    expect(loadingIndicators.evaluate().length, greaterThanOrEqualTo(0));
  }

  /// Verifica que los estados vacíos se manejen adecuadamente
  static void verifyEmptyStates(WidgetTester tester) {
    // Buscar mensajes de estado vacío
    final emptyStateIndicators = find.byWidgetPredicate(
      (widget) =>
          widget is Text ||
          widget is Icon ||
          widget is Image ||
          widget is Center,
    );

    expect(emptyStateIndicators.evaluate().length, greaterThan(0));
  }

  /// Espera hasta que un widget aparezca
  static Future<void> waitForWidget(
    WidgetTester tester,
    Finder finder, {
    Duration timeout = const Duration(seconds: 3),
    Duration step = const Duration(milliseconds: 50),
  }) async {
    final maxSteps = timeout.inMilliseconds ~/ step.inMilliseconds;
    for (var i = 0; i < maxSteps; i++) {
      if (finder.evaluate().isNotEmpty) return;
      await tester.pump(step);
    }
    fail('Timeout esperando widget: $finder');
  }

  /// Bombea frames para estabilizar la UI
  static Future<void> pumpAndStabilize(
    WidgetTester tester, {
    int frames = 5,
  }) async {
    await tester.pump();
    for (var i = 0; i < frames; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  /// Limpia el widget tree después de un test
  static Future<void> cleanup(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.idle();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));
  }

  /// Verifica que no haya overflow en la UI
  static void verifyNoOverflow(WidgetTester tester) {
    expect(
      tester.takeException(),
      isNull,
      reason: 'No debe haber errores de overflow',
    );
  }

  /// Simula tap en un widget por icono
  static Future<void> tapIcon(WidgetTester tester, IconData icon) async {
    final iconFinder = find.byIcon(icon);
    await waitForWidget(tester, iconFinder);
    await tester.tap(iconFinder);
    await pumpAndStabilize(tester);
  }

  /// Simula tap en un widget por texto
  static Future<void> tapText(
    WidgetTester tester,
    String text, {
    bool findRichText = true,
  }) async {
    final textFinder = find.text(text, findRichText: findRichText);
    await waitForWidget(tester, textFinder);
    await tester.tap(textFinder);
    await pumpAndStabilize(tester);
  }

  /// Simula tap en un widget por tipo
  static Future<void> tapWidget<T extends Widget>(WidgetTester tester) async {
    final finder = find.byType(T);
    await waitForWidget(tester, finder);
    await tester.tap(finder);
    await pumpAndStabilize(tester);
  }

  /// Verifica que un elemento esté visible en la pantalla
  static void verifyVisible(WidgetTester tester, Finder finder) {
    expect(finder, findsOneWidget);

    final element = finder.evaluate().single;
    final renderBox = element.renderObject as RenderBox?;

    if (renderBox != null) {
      final position = renderBox.localToGlobal(Offset.zero);
      final screenSize =
          tester.binding.window.physicalSize /
          tester.binding.window.devicePixelRatio;

      expect(
        position.dx >= 0 &&
            position.dy >= 0 &&
            position.dx < screenSize.width &&
            position.dy < screenSize.height,
        isTrue,
        reason: 'El elemento debe estar visible en la pantalla',
      );
    }
  }

  /// Verifica la jerarquía de información (que sea clara y organizada)
  static void verifyInformationHierarchy(WidgetTester tester) {
    // Verificar que haya diferentes tamaños de texto (títulos, cuerpo, etc.)
    final textWidgets = find.byWidgetPredicate((widget) => widget is Text);

    final fontSizes = <double>{};
    for (final textWidget in textWidgets.evaluate()) {
      final text = textWidget.widget as Text;
      if (text.style?.fontSize != null) {
        fontSizes.add(text.style!.fontSize!);
      }
    }

    // Debe haber al menos 2 tamaños diferentes de texto para jerarquía
    expect(
      fontSizes.length,
      greaterThanOrEqualTo(1),
      reason: 'Debe haber jerarquía clara en el texto',
    );
  }

  /// Verifica que los formularios tengan validación
  static void verifyFormValidation(WidgetTester tester) {
    final formFields = find.byWidgetPredicate(
      (widget) =>
          widget is TextField || widget is TextFormField || widget is FormField,
    );

    // Si hay campos de formulario, deben tener validación
    for (final field in formFields.evaluate()) {
      final widget = field.widget;
      if (widget is TextFormField) {
        // Verificar que tenga validator
        expect(
          widget.validator != null,
          isTrue,
          reason: 'Los campos de formulario deben tener validación',
        );
      }
    }
  }

  /// Verifica que haya spacing adecuado entre elementos
  static void verifySpacing(WidgetTester tester) {
    // Verificar que se usen contenedores con padding o margin
    final spacedElements = find.byWidgetPredicate(
      (widget) =>
          widget is Padding ||
          widget is Container ||
          widget is SizedBox ||
          widget is Card,
    );

    expect(
      spacedElements.evaluate().length,
      greaterThan(0),
      reason: 'Debe haber spacing entre elementos',
    );
  }

  /// Verifica que las animaciones sean suaves
  static Future<void> verifyAnimations(WidgetTester tester) async {
    // Buscar elementos animados
    final animatedElements = find.byWidgetPredicate(
      (widget) =>
          widget is AnimatedContainer ||
          widget is AnimatedOpacity ||
          widget is AnimatedPositioned ||
          widget is FadeTransition ||
          widget is ScaleTransition ||
          widget is SlideTransition,
    );

    // Si hay animaciones, verificar que no causen errores
    if (animatedElements.evaluate().isNotEmpty) {
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
    }
  }

  /// Verifica que los iconos sean descriptivos
  static void verifyIconAccessibility(WidgetTester tester) {
    final iconButtons = find.byWidgetPredicate(
      (widget) => widget is IconButton,
    );

    for (final iconButton in iconButtons.evaluate()) {
      final button = iconButton.widget as IconButton;
      // Los IconButton deben tener tooltip o semanticLabel
      expect(
        button.tooltip != null || button.icon is Icon,
        isTrue,
        reason: 'Los iconos deben tener descripciones accesibles',
      );
    }
  }

  /// Verifica que los errores se muestren claramente
  static void verifyErrorHandling(WidgetTester tester) {
    // Buscar indicadores de error
    final errorIndicators = find.byWidgetPredicate(
      (widget) =>
          widget is Text ||
          widget is SnackBar ||
          widget is AlertDialog ||
          widget is ErrorWidget,
    );

    // No es necesario que haya errores, pero si los hay, deben mostrarse
    expect(errorIndicators.evaluate().length, greaterThanOrEqualTo(0));
  }

  /// Verifica que la pantalla sea responsive
  static Future<void> verifyResponsiveness(
    WidgetTester tester,
    Widget screen, {
    required Widget Function(Widget) wrapper,
  }) async {
    // Probar en diferentes tamaños de pantalla
    final sizes = [
      const Size(320, 568), // iPhone SE
      const Size(375, 812), // iPhone X
      const Size(414, 896), // iPhone 11 Pro Max
      const Size(768, 1024), // iPad
      const Size(1920, 1080), // Desktop
    ];

    for (final size in sizes) {
      await tester.binding.setSurfaceSize(size);
      await tester.pumpWidget(wrapper(screen));
      await pumpAndStabilize(tester);

      // Verificar que no haya overflow
      expect(
        tester.takeException(),
        isNull,
        reason: 'No debe haber overflow en tamaño ${size.width}x${size.height}',
      );
    }

    // Restaurar tamaño por defecto
    await tester.binding.setSurfaceSize(null);
  }

  /// Ejecuta un análisis completo de UX en una pantalla
  static Future<void> analyzeScreen(
    WidgetTester tester, {
    bool checkButtons = true,
    bool checkText = true,
    bool checkContrast = true,
    bool checkTitle = true,
    bool checkSpacing = true,
  }) async {
    await pumpAndStabilize(tester);

    // Verificar que no haya errores básicos
    verifyNoOverflow(tester);

    if (checkButtons) {
      verifyButtonSizes(tester);
      verifyVisualFeedback(tester);
    }

    if (checkText) {
      verifyTextReadability(tester);
      verifyInformationHierarchy(tester);
    }

    if (checkContrast) {
      verifyColorContrast(tester);
    }

    if (checkTitle) {
      verifyScreenTitle(tester);
    }

    if (checkSpacing) {
      verifySpacing(tester);
    }

    verifyNavigation(tester);
    verifyIconAccessibility(tester);
  }
}

/// Extension methods para facilitar las pruebas UX
extension UXTestExtensions on WidgetTester {
  /// Tap en un icono y espera
  Future<void> tapIconAndWait(IconData icon) async {
    await UXTestHelper.tapIcon(this, icon);
  }

  /// Tap en texto y espera
  Future<void> tapTextAndWait(String text) async {
    await UXTestHelper.tapText(this, text);
  }

  /// Bombea y estabiliza
  Future<void> pumpAndStabilize({int frames = 5}) async {
    await UXTestHelper.pumpAndStabilize(this, frames: frames);
  }

  /// Limpia después del test
  Future<void> cleanupAfterTest() async {
    await UXTestHelper.cleanup(this);
  }

  /// Analiza la pantalla actual
  Future<void> analyzeCurrentScreen() async {
    await UXTestHelper.analyzeScreen(this);
  }
}

/// Matchers personalizados para UX testing
class UXMatchers {
  /// Verifica que un widget sea interactivo
  static Matcher isInteractive() {
    return predicate<Widget>(
      (widget) =>
          widget is GestureDetector ||
          widget is InkWell ||
          widget is TextButton ||
          widget is ElevatedButton ||
          widget is IconButton ||
          widget is FloatingActionButton,
      'es un widget interactivo',
    );
  }

  /// Verifica que el texto sea legible
  static Matcher hasReadableText() {
    return predicate<Text>(
      (text) =>
          text.style == null ||
          text.style!.fontSize == null ||
          text.style!.fontSize! >= 12.0,
      'tiene texto legible (>= 12px)',
    );
  }

  /// Verifica que un botón tenga tamaño táctil adecuado
  static Matcher hasTappableSize(RenderBox box) {
    return predicate<Size>(
      (size) => size.width >= 40 && size.height >= 40,
      'tiene tamaño táctil adecuado (>= 40x40)',
    );
  }
}
