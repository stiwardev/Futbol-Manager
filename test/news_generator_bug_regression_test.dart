library;

import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_manager/core/services/news_generator_service.dart';
import 'package:futbol_manager/data/data_manager.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Bug Regression - Inbox y Noticias', () {
    late DataManager dataManager;
    late NewsGeneratorService newsService;

    setUp(() async {
      dataManager = DataManager.test();
      await dataManager.initialize();
      newsService = NewsGeneratorService(dataManager: dataManager);
    });

    tearDown(() async {
      await dataManager.dispose();
    });

    test('no duplica mensaje de bienvenida al cambiar de equipo', () async {
      await newsService.generateWelcomeNews('FC Barcelona', 'La Liga');
      await newsService.generateWelcomeNews('Paris Saint-Germain', 'Ligue 1');

      final welcomeMessages = await dataManager.messagesRepository
          .getMessagesByType('welcome');

      expect(
        welcomeMessages.length,
        equals(1),
        reason: 'Solo debe existir un mensaje de bienvenida por usuario',
      );
      expect(
        welcomeMessages.first.title,
        contains('Paris Saint-Germain'),
        reason: 'Debe conservarse el mensaje más reciente',
      );
    });

    test(
      'generateWelcomeNews crea noticias contextuales de inicio de temporada',
      () async {
        await newsService.generateWelcomeNews('Sevilla FC', 'La Liga');

        final seasonStartNews = await dataManager.newsRepository.getNewsByType(
          'season_start',
        );
        final teamPresentationNews = await dataManager.newsRepository
            .getNewsByType('team_presentation');

        expect(seasonStartNews.length, equals(1));
        expect(teamPresentationNews.length, equals(1));
        expect(seasonStartNews.first.title, contains('La Liga'));
        expect(teamPresentationNews.first.title, contains('Sevilla FC'));
      },
    );

    test('no genera noticias aleatorias en las primeras jornadas', () async {
      await dataManager.gameStateRepository.saveGameState(
        fundsMillions: 50,
        energyPct: 90,
        approvalPct: 80,
        currentSeason: '2026/2027',
        currentGameweek: 3,
        triggerSync: false,
      );

      final before = await dataManager.newsRepository.getAllNews();

      for (var i = 0; i < 10; i++) {
        await newsService.generateRandomWorldNews();
      }

      final after = await dataManager.newsRepository.getAllNews();

      expect(
        after.length,
        equals(before.length),
        reason:
            'No deben aparecer noticias aleatorias sin contexto en jornadas iniciales',
      );
    });
  });
}
