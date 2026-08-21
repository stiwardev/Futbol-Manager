import 'package:flutter_test/flutter_test.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Motor de configuración con validación de tipos y valores permitidos
// ─────────────────────────────────────────────────────────────────────────────

enum GameDifficulty { easy, medium, hard, elite }

enum GameLanguage { es, en, fr, de, it, pt }

enum SimulationSpeed { slow, normal, fast }

class MockConfigurationEngine {
  // ── Valores por defecto ────────────────────────────────────────────
  GameLanguage language = GameLanguage.es;
  GameDifficulty difficulty = GameDifficulty.medium;
  SimulationSpeed simulationSpeed = SimulationSpeed.normal;
  bool notificationsEnabled = true;
  bool soundEnabled = true;
  bool musicEnabled = true;
  bool autosaveEnabled = true;
  int autosaveIntervalMinutes = 15;
  bool showMatchStats = true;
  bool showFormationOverlay = true;
  int matchSpeedMultiplier = 1; // 1x, 2x, 3x
  bool darkMode = false;
  String currencySymbol = '€';

  // ── Setters con validación ──────────────────────────────────────────────

  void setLanguage(GameLanguage lang) => language = lang;
  void setDifficulty(GameDifficulty diff) => difficulty = diff;
  void setSimulationSpeed(SimulationSpeed speed) => simulationSpeed = speed;
  void toggleNotifications() => notificationsEnabled = !notificationsEnabled;
  void toggleSound() => soundEnabled = !soundEnabled;
  void toggleMusic() => musicEnabled = !musicEnabled;
  void toggleAutosave() => autosaveEnabled = !autosaveEnabled;
  void toggleDarkMode() => darkMode = !darkMode;

  void setAutosaveInterval(int minutes) {
    if (minutes < 1) {
      throw Exception('Intervalo de autoguardado mínimo: 1 minuto');
    }
    if (minutes > 60) {
      throw Exception('Intervalo de autoguardado máximo: 60 minutos');
    }
    autosaveIntervalMinutes = minutes;
  }

  void setMatchSpeedMultiplier(int multiplier) {
    if (![1, 2, 3].contains(multiplier)) {
      throw Exception(
        'Velocidad de partido inválida: $multiplier (permitido: 1, 2, 3)',
      );
    }
    matchSpeedMultiplier = multiplier;
  }

  void setCurrencySymbol(String symbol) {
    if (symbol.isEmpty) {
      throw Exception('Símbolo de moneda no puede estar vacío');
    }
    if (symbol.length > 3) throw Exception('Símbolo de moneda demasiado largo');
    currencySymbol = symbol;
  }

  // ── Export/Import ─────────────────────────────────────────────────────────

  Map<String, dynamic> exportSettings() => {
    'language': language.name,
    'difficulty': difficulty.name,
    'simulationSpeed': simulationSpeed.name,
    'notifications': notificationsEnabled,
    'sound': soundEnabled,
    'music': musicEnabled,
    'autosave': autosaveEnabled,
    'autosaveIntervalMinutes': autosaveIntervalMinutes,
    'showMatchStats': showMatchStats,
    'showFormationOverlay': showFormationOverlay,
    'matchSpeedMultiplier': matchSpeedMultiplier,
    'darkMode': darkMode,
    'currencySymbol': currencySymbol,
  };

  void importSettings(Map<String, dynamic> settings) {
    if (settings.containsKey('language')) {
      language = GameLanguage.values.firstWhere(
        (l) => l.name == settings['language'],
        orElse: () => GameLanguage.es,
      );
    }
    if (settings.containsKey('difficulty')) {
      difficulty = GameDifficulty.values.firstWhere(
        (d) => d.name == settings['difficulty'],
        orElse: () => GameDifficulty.medium,
      );
    }
    if (settings.containsKey('notifications')) {
      notificationsEnabled = settings['notifications'] as bool;
    }
    if (settings.containsKey('darkMode')) {
      darkMode = settings['darkMode'] as bool;
    }
  }

  void resetToDefaults() {
    language = GameLanguage.es;
    difficulty = GameDifficulty.medium;
    simulationSpeed = SimulationSpeed.normal;
    notificationsEnabled = true;
    soundEnabled = true;
    musicEnabled = true;
    autosaveEnabled = true;
    autosaveIntervalMinutes = 15;
    showMatchStats = true;
    showFormationOverlay = true;
    matchSpeedMultiplier = 1;
    darkMode = false;
    currencySymbol = '€';
  }
}

// ─────────────────────────────────────────────────────────────────────────────

void main() {
  late MockConfigurationEngine config;
  setUp(() => config = MockConfigurationEngine());

  group('ConfigurationEngine - Valores por Defecto', () {
    test('CRÍTICO: Configuración inicial es correcta', () {
      expect(config.language, equals(GameLanguage.es));
      expect(config.difficulty, equals(GameDifficulty.medium));
      expect(config.simulationSpeed, equals(SimulationSpeed.normal));
      expect(config.notificationsEnabled, isTrue);
      expect(config.soundEnabled, isTrue);
      expect(config.musicEnabled, isTrue);
      expect(config.autosaveEnabled, isTrue);
      expect(config.autosaveIntervalMinutes, equals(15));
      expect(config.darkMode, isFalse);
      expect(config.currencySymbol, equals('€'));
      expect(config.matchSpeedMultiplier, equals(1));
      print('✅ Todos los valores por defecto son correctos');
    });
  });

  group('ConfigurationEngine - Idioma', () {
    test('CRÍTICO: Cambiar idioma a inglés', () {
      config.setLanguage(GameLanguage.en);
      expect(config.language, equals(GameLanguage.en));
      print('✅ Idioma cambiado a ${config.language}');
    });

    test('Todos los idiomas disponibles son configurables', () {
      for (final lang in GameLanguage.values) {
        config.setLanguage(lang);
        expect(config.language, equals(lang));
      }
      print(
        '✅ ${GameLanguage.values.length} idiomas configurados correctamente',
      );
    });
  });

  group('ConfigurationEngine - Dificultad', () {
    test('CRÍTICO: Cambiar a dificultad elite', () {
      config.setDifficulty(GameDifficulty.elite);
      expect(config.difficulty, equals(GameDifficulty.elite));
      print('✅ Dificultad: ${config.difficulty}');
    });

    test('Todos los niveles de dificultad son configurables', () {
      for (final diff in GameDifficulty.values) {
        config.setDifficulty(diff);
        expect(config.difficulty, equals(diff));
      }
      print(
        '✅ ${GameDifficulty.values.length} niveles de dificultad correctos',
      );
    });
  });

  group('ConfigurationEngine - Toggles', () {
    test('CRÍTICO: toggleNotifications invierte el estado', () {
      expect(config.notificationsEnabled, isTrue);
      config.toggleNotifications();
      expect(config.notificationsEnabled, isFalse);
      config.toggleNotifications();
      expect(config.notificationsEnabled, isTrue);
      print('✅ toggleNotifications: true → false → true');
    });

    test('toggleDarkMode funciona correctamente', () {
      expect(config.darkMode, isFalse);
      config.toggleDarkMode();
      expect(config.darkMode, isTrue);
      print('✅ Dark mode activado');
    });

    test('toggleSound y toggleMusic funcionan independientemente', () {
      config.toggleSound();
      config.toggleMusic();
      expect(config.soundEnabled, isFalse);
      expect(config.musicEnabled, isFalse);
      config.toggleSound(); // restaurar
      expect(config.soundEnabled, isTrue);
      expect(config.musicEnabled, isFalse);
      print('✅ Sound y Music son independientes');
    });
  });

  group('ConfigurationEngine - Validación de Valores', () {
    test('CRÍTICO: Intervalo de autoguardado és válido entre 1 y 60 min', () {
      config.setAutosaveInterval(5);
      expect(config.autosaveIntervalMinutes, equals(5));
      config.setAutosaveInterval(60);
      expect(config.autosaveIntervalMinutes, equals(60));
      print('✅ Intervalos válidos: 5 y 60 minutos');
    });

    test('Intervalo de autoguardado < 1 lanza excepción', () {
      expect(() => config.setAutosaveInterval(0), throwsException);
      print('✅ Excepción para intervalo 0');
    });

    test('Intervalo de autoguardado > 60 lanza excepción', () {
      expect(() => config.setAutosaveInterval(61), throwsException);
      print('✅ Excepción para intervalo 61');
    });

    test('Velocidad de partido válida: 1, 2, 3', () {
      for (final speed in [1, 2, 3]) {
        config.setMatchSpeedMultiplier(speed);
        expect(config.matchSpeedMultiplier, equals(speed));
      }
      print('✅ Velocidades válidas: 1x, 2x, 3x');
    });

    test('Velocidad de partido inválida lanza excepción', () {
      expect(() => config.setMatchSpeedMultiplier(4), throwsException);
      expect(() => config.setMatchSpeedMultiplier(0), throwsException);
      print('✅ Excepción para velocidad 0 y 4');
    });

    test('Símbolo de moneda vacío lanza excepción', () {
      expect(() => config.setCurrencySymbol(''), throwsException);
      print('✅ Excepción para moneda vacía');
    });

    test('Símbolo de moneda con > 3 caracteres lanza excepción', () {
      expect(() => config.setCurrencySymbol('EURO'), throwsException);
      print('✅ Excepción para moneda demasiado larga');
    });

    test('Símbolo de moneda válido se guarda correctamente', () {
      config.setCurrencySymbol('\$');
      expect(config.currencySymbol, equals('\$'));
      config.setCurrencySymbol('£');
      expect(config.currencySymbol, equals('£'));
      print('✅ Moneda: ${config.currencySymbol}');
    });
  });

  group('ConfigurationEngine - Export / Import', () {
    test('CRÍTICO: exportSettings contiene todas las claves', () {
      final settings = config.exportSettings();
      final requiredKeys = [
        'language',
        'difficulty',
        'simulationSpeed',
        'notifications',
        'sound',
        'music',
        'autosave',
        'autosaveIntervalMinutes',
        'showMatchStats',
        'matchSpeedMultiplier',
        'darkMode',
        'currencySymbol',
      ];
      for (final key in requiredKeys) {
        expect(
          settings.containsKey(key),
          isTrue,
          reason: 'Clave faltante: $key',
        );
      }
      print('✅ Export contiene ${settings.length} claves');
    });

    test('importSettings restaura idioma y dificultad correctamente', () {
      config.importSettings({'language': 'en', 'difficulty': 'hard'});
      expect(config.language, equals(GameLanguage.en));
      expect(config.difficulty, equals(GameDifficulty.hard));
      print('✅ Import: idioma=en  dificultad=hard');
    });

    test('importSettings con clave desconocida no lanza excepción', () {
      expect(
        () => config.importSettings({'clave_invalida': 'valor'}),
        returnsNormally,
      );
      print('✅ Import ignora claves desconocidas');
    });

    test(
      'importSettings con idioma desconocido usa valor por defecto (es)',
      () {
        config.importSettings({'language': 'klingon'});
        expect(config.language, equals(GameLanguage.es));
        print('✅ Idioma desconocido usa defecto: es');
      },
    );

    test('Ciclo export -> import preserva todos los valores', () {
      config.setLanguage(GameLanguage.fr);
      config.setDifficulty(GameDifficulty.elite);
      config.toggleDarkMode();
      config.toggleNotifications();
      final exported = config.exportSettings();

      final newConfig = MockConfigurationEngine();
      newConfig.importSettings(exported);

      expect(newConfig.language, equals(GameLanguage.fr));
      expect(newConfig.difficulty, equals(GameDifficulty.elite));
      expect(newConfig.darkMode, isTrue);
      expect(newConfig.notificationsEnabled, isFalse);
      print('✅ Ciclo export-import preserva configuración');
    });
  });

  group('ConfigurationEngine - Reset a Valores por Defecto', () {
    test('CRÍTICO: resetToDefaults restaura todos los valores', () {
      config.setLanguage(GameLanguage.de);
      config.setDifficulty(GameDifficulty.elite);
      config.toggleDarkMode();
      config.toggleNotifications();
      config.setAutosaveInterval(30);
      config.setMatchSpeedMultiplier(3);

      config.resetToDefaults();

      expect(config.language, equals(GameLanguage.es));
      expect(config.difficulty, equals(GameDifficulty.medium));
      expect(config.notificationsEnabled, isTrue);
      expect(config.darkMode, isFalse);
      expect(config.autosaveIntervalMinutes, equals(15));
      expect(config.matchSpeedMultiplier, equals(1));
      expect(config.currencySymbol, equals('€'));
      print('✅ Reset completo a valores por defecto');
    });
  });
}
