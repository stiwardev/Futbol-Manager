import 'dart:math';
import '../../data/data_manager.dart';
import '../../data/local/database.dart' as db;

/// Servicio para generar noticias automáticas del mundo deportivo
/// Crea noticias de transferencias, resultados, y eventos del fútbol
class NewsGeneratorService {
  final DataManager _dataManager;
  final Random _random = Random();

  NewsGeneratorService({required DataManager dataManager})
    : _dataManager = dataManager;

  // ══════════════════════════════════════════════════════════════════════════
  // NOTICIAS DE TRANSFERENCIAS
  // ══════════════════════════════════════════════════════════════════════════

  /// Genera una noticia de transferencia
  Future<void> generateTransferNews({
    required db.Player player,
    required db.Team fromTeam,
    required db.Team toTeam,
    required int transferFee,
  }) async {
    final title = _generateTransferTitle(player, fromTeam, toTeam, transferFee);
    final body = _generateTransferBody(player, fromTeam, toTeam, transferFee);

    await _dataManager.newsRepository.createNews(
      newsType: 'transfer',
      category: 'mercado',
      title: title,
      body: body,
      priority: _calculateTransferPriority(transferFee, player.rating),
      relatedEntityId: player.id,
    );
  }

  String _generateTransferTitle(
    db.Player player,
    db.Team fromTeam,
    db.Team toTeam,
    int fee,
  ) {
    final templates = [
      '¡OFICIAL! ${player.name} ficha por ${toTeam.name}',
      '${toTeam.name} cierra la contratación de ${player.name}',
      '${player.name} deja ${fromTeam.name} y firma por ${toTeam.name}',
      'BOMBAZO: ${player.name} llega a ${toTeam.name} por €${fee}M',
      '${toTeam.name} anuncia la contratación de ${player.name}',
    ];

    return templates[_random.nextInt(templates.length)];
  }

  String _generateTransferBody(
    db.Player player,
    db.Team fromTeam,
    db.Team toTeam,
    int fee,
  ) {
    final intro = _getTransferIntro(player, toTeam, fee);
    final details = _getTransferDetails(player, fromTeam, toTeam, fee);
    final quote = _getTransferQuote(player, toTeam);

    return '$intro\n\n$details\n\n$quote';
  }

  String _getTransferIntro(db.Player player, db.Team toTeam, int fee) {
    final intros = [
      '${toTeam.name} ha confirmado la contratación de ${player.name} procedente de su anterior club por una cifra cercana a los €$fee millones.',
      'El ${_getSpanishPosition(player.position)} ${player.name} es nuevo jugador de ${toTeam.name} tras cerrar su traspaso por €$fee millones.',
      '${player.name} cumple su sueño de vestir la camiseta de ${toTeam.name}. El club ha desembolsado €$fee millones por sus servicios.',
      'Tras semanas de negociaciones, ${toTeam.name} logra la contratación de ${player.name} por €$fee millones.',
    ];
    return intros[_random.nextInt(intros.length)];
  }

  String _getTransferDetails(
    db.Player player,
    db.Team fromTeam,
    db.Team toTeam,
    int fee,
  ) {
    final contractYears = _random.nextInt(3) + 2; // 2-4 años

    return 'El jugador de ${player.age} años firma un contrato por $contractYears temporadas y llega para reforzar la plantilla de ${toTeam.name}. '
        'Con un rating de ${player.rating}, ${player.name} aporta experiencia y calidad en la posición de ${_getSpanishPosition(player.position)}.';
  }

  String _getTransferQuote(db.Player player, db.Team toTeam) {
    final quotes = [
      '"Estoy muy feliz de unirme a ${toTeam.name}. Es un gran club y espero aportar mi granito de arena", declaró ${player.name} en su presentación.',
      '"${player.name} es un jugador que seguíamos desde hace tiempo y estamos encantados de tenerlo con nosotros", afirmó el director deportivo de ${toTeam.name}.',
      '"Vengo con muchas ganas de triunfar aquí y ayudar al equipo a conseguir sus objetivos", expresó la nueva contratación del ${toTeam.name}.',
      '"Es un orgullo vestir estos colores", comentó ${player.name} tras firmar su contrato con ${toTeam.name}.',
    ];
    return quotes[_random.nextInt(quotes.length)];
  }

  int _calculateTransferPriority(int fee, int rating) {
    if (fee > 50 || rating > 85) return 5; // Contratación estrella
    if (fee > 30 || rating > 80) return 4; // Contratación importante
    if (fee > 15 || rating > 75) return 3; // Contratación notable
    if (fee > 5) return 2; // Contratación regular
    return 1; // Contratación menor
  }

  // ══════════════════════════════════════════════════════════════════════════
  // NOTICIAS DE RESULTADOS
  // ══════════════════════════════════════════════════════════════════════════

  /// Genera noticias de resultados destacados
  Future<void> generateMatchResultNews({
    required db.Matche match,
    required db.Team homeTeam,
    required db.Team awayTeam,
  }) async {
    // Solo generar noticias para partidos destacados
    final homeScore = match.homeScore ?? 0;
    final awayScore = match.awayScore ?? 0;

    final isUpset = _isUpsetResult(match, homeTeam, awayTeam);
    final isHighScoring = (homeScore + awayScore) >= 5;
    final isBigMatch = homeTeam.reputation > 75 && awayTeam.reputation > 75;

    if (!isUpset && !isHighScoring && !isBigMatch) return;

    final title = _generateMatchTitle(match, homeTeam, awayTeam);
    final body = _generateMatchBody(match, homeTeam, awayTeam);

    await _dataManager.newsRepository.createNews(
      newsType: 'result',
      category: 'resultados',
      title: title,
      body: body,
      priority: isBigMatch ? 4 : 3,
      relatedEntityId: match.id,
    );
  }

  bool _isUpsetResult(db.Matche match, db.Team homeTeam, db.Team awayTeam) {
    final repDiff = (homeTeam.reputation - awayTeam.reputation).abs();
    if (repDiff < 20) return false;

    final homeScore = match.homeScore ?? 0;
    final awayScore = match.awayScore ?? 0;

    final stronger = homeTeam.reputation > awayTeam.reputation
        ? homeTeam
        : awayTeam;
    final strongerScore = stronger == homeTeam ? homeScore : awayScore;
    final weakerScore = stronger == homeTeam ? awayScore : homeScore;

    return weakerScore > strongerScore;
  }

  String _generateMatchTitle(db.Matche match, db.Team home, db.Team away) {
    final homeScore = match.homeScore ?? 0;
    final awayScore = match.awayScore ?? 0;

    final isUpset = _isUpsetResult(match, home, away);

    if (isUpset) {
      final winner = homeScore > awayScore ? home.name : away.name;
      return '¡SORPRESA! $winner da la campanada';
    }

    if ((homeScore + awayScore) >= 6) {
      return 'FESTIVAL DE GOLES: ${home.name} $homeScore-$awayScore ${away.name}';
    }

    if (homeScore == awayScore) {
      return '${home.name} y ${away.name} empatan a $homeScore';
    }

    final winner = homeScore > awayScore ? home.name : away.name;
    return '$winner se impone en un partido vibrante';
  }

  String _generateMatchBody(db.Matche match, db.Team home, db.Team away) {
    final homeScore = match.homeScore ?? 0;
    final awayScore = match.awayScore ?? 0;

    return 'El encuentro entre ${home.name} y ${away.name} finalizó con un marcador de $homeScore-$awayScore. '
        'Un partido que mantuvo en vilo a los aficionados hasta el último minuto.';
  }

  // ══════════════════════════════════════════════════════════════════════════
  // NOTICIAS GENERALES DEL MUNDO
  // ══════════════════════════════════════════════════════════════════════════

  /// Genera noticias aleatorias del mundo del fútbol
  /// Solo genera noticias si hay contexto apropiado (jornadas avanzadas)
  Future<void> generateRandomWorldNews() async {
    // Obtener la jornada actual para verificar contexto
    final gameState = await _dataManager.gameStateRepository.getGameState();
    if (gameState == null) return;

    final currentGameweek = gameState.currentGameweek;

    // No generar noticias en las primeras 3 jornadas (no hay suficiente contexto)
    if (currentGameweek < 4) return;

    final newsType = _random.nextInt(4);

    switch (newsType) {
      case 0:
        await _generateInjuryNews();
        break;
      case 1:
        await _generateRumorNews();
        break;
      case 2:
        // Solo generar premios después de la jornada 5
        if (currentGameweek >= 6) {
          await _generateAwardNews();
        }
        break;
      case 3:
        // Solo generar récords después de la jornada 8
        if (currentGameweek >= 9) {
          await _generateRecordNews();
        }
        break;
    }
  }

  Future<void> _generateInjuryNews() async {
    final allPlayers = await _dataManager.playerRepository.getAllPlayers(
      limit: 10000, // H1-FIX: no truncar al top-100 por rating
    );
    final injuredPlayers = allPlayers.where((p) => p.isInjured).toList();

    if (injuredPlayers.isEmpty) return;

    final player = injuredPlayers[_random.nextInt(injuredPlayers.length)];
    final team = await _dataManager.teamRepository.getTeam(player.teamId);
    if (team == null) return;

    final weeks = player.injuryWeeksRemaining ?? 1;

    await _dataManager.newsRepository.createNews(
      newsType: 'injury',
      category: 'lesiones',
      title: '${player.name} sufre una lesión',
      body:
          '${team.name} confirma que ${player.name} estará de baja durante aproximadamente $weeks semanas debido a una lesión. '
          'Una dura noticia para el equipo que deberá buscar alternativas en su posición.',
      priority: player.rating > 80 ? 4 : 2,
      relatedEntityId: player.id,
    );
  }

  Future<void> _generateRumorNews() async {
    final teams = await _dataManager.teamRepository.getAllTeamsAsList();
    if (teams.length < 2) return;

    final targetTeam = teams[_random.nextInt(teams.length)];
    final players = await _dataManager.playerRepository.getPlayersByTeam(
      targetTeam.id,
    );

    if (players.isEmpty) return;

    final player = players[_random.nextInt(players.length)];
    final interestedTeam = teams.firstWhere(
      (t) => t.id != targetTeam.id,
      orElse: () => teams[_random.nextInt(teams.length)],
    );

    await _dataManager.newsRepository.createNews(
      newsType: 'rumor',
      category: 'rumores',
      title: '${interestedTeam.name} sigue de cerca a ${player.name}',
      body:
          'Según fuentes cercanas al club, ${interestedTeam.name} estaría interesado en contratar a ${player.name} de ${targetTeam.name}. '
          'Las negociaciones podrían comenzar pronto, aunque ${targetTeam.name} no tiene intención de desprenderse de su jugador.',
      priority: 2,
      relatedEntityId: player.id,
    );
  }

  Future<void> _generateAwardNews() async {
    final allPlayers = await _dataManager.playerRepository.getAllPlayers(
      limit: 10000, // H1-FIX: no truncar al top-100 por rating
    );
    final topPlayers = allPlayers.where((p) => p.rating >= 85).toList();

    if (topPlayers.isEmpty) return;

    final player = topPlayers[_random.nextInt(topPlayers.length)];
    final team = await _dataManager.teamRepository.getTeam(player.teamId);
    if (team == null) return;

    final awards = [
      'Jugador del Mes',
      'Mejor ${_getSpanishPosition(player.position)} del Mes',
      'Jugador Revelación',
    ];

    final award = awards[_random.nextInt(awards.length)];

    await _dataManager.newsRepository.createNews(
      newsType: 'award',
      category: 'premios',
      title: '${player.name} gana el premio a $award',
      body:
          'La liga ha anunciado que ${player.name} de ${team.name} ha sido galardonado con el premio a $award. '
          'Un reconocimiento más que merecido por su excelente rendimiento en las últimas semanas.',
      priority: 3,
      relatedEntityId: player.id,
    );
  }

  Future<void> _generateRecordNews() async {
    // Verificar que estamos en una jornada avanzada
    final gameState = await _dataManager.gameStateRepository.getGameState();
    if (gameState == null || gameState.currentGameweek < 9) return;

    final records = [
      {
        'title': 'Récord de asistencia en el estadio',
        'body':
            'El último partido batió el récord de asistencia de la temporada con más de 80,000 espectadores. '
            'Una muestra del creciente interés por el fútbol en la región.',
      },
      {
        'title': 'Temporada de alto nivel competitivo',
        'body':
            'La liga está experimentando una de las temporadas más reñidas de los últimos años. '
            'Con varios equipos luchando por los primeros puestos, cada jornada trae sorpresas.',
      },
      {
        'title': 'Jóvenes promesas destacan en la competición',
        'body':
            'Esta temporada está viendo el surgimiento de varios talentos jóvenes que están '
            'demostrando su calidad en la máxima categoría. El futuro del fútbol luce brillante.',
      },
    ];

    final record = records[_random.nextInt(records.length)];

    await _dataManager.newsRepository.createNews(
      newsType: 'record',
      category: 'general',
      title: record['title']!,
      body: record['body']!,
      priority: 2,
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  // UTILIDADES
  // ══════════════════════════════════════════════════════════════════════════

  String _getSpanishPosition(String position) {
    // CRITICAL FIX P1.4: Normalize position independently of language
    // Use _normalizePosition() to handle all variations, then translate to Spanish
    final normalized = _normalizePosition(position);

    // Map normalized position to Spanish
    switch (normalized.toLowerCase()) {
      case 'gk':
        return 'portero';
      case 'defender':
        return 'defensa';
      case 'midfielder':
        return 'centrocampista';
      case 'forward':
        return 'delantero';
      default:
        return 'jugador';
    }
  }

  /// CRITICAL FIX P1.4: Normalize position from any input format
  /// Handles: GK/Portero, DF/CB/Defensa, MF/CM/Medio, FW/ST/Delantero
  /// Returns: Standard format (GK, Defender, Midfielder, Forward)
  String _normalizePosition(String position) {
    final pos = position.toUpperCase();

    // Goalkeeper
    if (pos.contains('GK') ||
        pos.contains('GOALKEEPER') ||
        pos.contains('PORTERO') ||
        pos.contains('GK')) {
      return 'GK';
    }

    // Defender
    if (pos.contains('DF') ||
        pos.contains('CB') ||
        pos.contains('DEFENS') ||
        pos.contains('BACK')) {
      return 'Defender';
    }

    // Midfielder
    if (pos.contains('MF') ||
        pos.contains('CM') ||
        pos.contains('MEDIO') ||
        pos.contains('MIDFIELD')) {
      return 'Midfielder';
    }

    // Forward
    if (pos.contains('FW') ||
        pos.contains('ST') ||
        pos.contains('DELANTERO') ||
        pos.contains('STRIKER')) {
      return 'Forward';
    }

    // Default to unknown
    return 'Player';
  }

  /// Genera noticias de bienvenida al iniciar la carrera
  Future<void> generateWelcomeNews(String teamName, String league) async {
    // Eliminar mensajes de bienvenida anteriores para evitar duplicados
    // cuando el usuario prueba diferentes equipos
    await _dataManager.messagesRepository.deleteMessagesByType('welcome');

    // El mensaje de bienvenida va al Buzón del técnico (mensajes personales del club)
    await _dataManager.messagesRepository.createMessage(
      messageType: 'welcome',
      title: 'Bienvenido a $teamName',
      body:
          'Comienza tu aventura como entrenador de $teamName en $league. '
          'Los aficionados esperan grandes cosas de ti. '
          '¡Es hora de demostrar tu valía en los banquillos!',
      senderName: 'Directiva del Club',
      priority: 2,
    );

    // Generar noticias contextuales de inicio de temporada
    await _generateSeasonStartNews(teamName, league);
  }

  /// Genera noticias apropiadas para el inicio de la temporada
  Future<void> _generateSeasonStartNews(String teamName, String league) async {
    // Noticia 1: Inicio de temporada
    await _dataManager.newsRepository.createNews(
      newsType: 'season_start',
      category: 'general',
      title: 'Arranca una nueva temporada en $league',
      body:
          'La nueva temporada de $league ha comenzado oficialmente. '
          'Los equipos se preparan para una campaña llena de emociones, '
          'con todos luchando por alcanzar sus objetivos. '
          'Las expectativas son altas y la competencia promete ser intensa.',
      priority: 3,
    );

    // Noticia 2: Presentación del equipo
    await _dataManager.newsRepository.createNews(
      newsType: 'team_presentation',
      category: 'general',
      title: '$teamName se presenta ante su afición',
      body:
          '$teamName ha presentado oficialmente a su plantilla para esta temporada. '
          'El club confía en que el equipo actual pueda competir al máximo nivel '
          'y cumplir con las expectativas de sus seguidores. '
          'El cuerpo técnico ha expresado su confianza en el grupo.',
      priority: 2,
    );
  }

  /// Genera resumen de la jornada
  Future<void> generateGameweekSummary(int gameweek) async {
    await _dataManager.newsRepository.createNews(
      newsType: 'summary',
      category: 'general',
      title: 'Resumen de la Jornada $gameweek',
      body:
          'La jornada $gameweek ha dejado grandes emociones, sorpresas y goles espectaculares. '
          'Los equipos continúan luchando por sus objetivos en una temporada apasionante.',
      priority: 3,
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  // NOTICIAS DE RETIRO Y AGENTES LIBRES
  // ══════════════════════════════════════════════════════════════════════════

  /// Genera noticia de retiro de jugador
  Future<void> generateRetirementNews({
    required String playerName,
    required int age,
    required String position,
  }) async {
    final title = _generateRetirementTitle(playerName, age);
    final body = _generateRetirementBody(playerName, age, position);

    await _dataManager.newsRepository.createNews(
      newsType: 'retirement',
      category: 'general',
      title: title,
      body: body,
      priority: age >= 38 ? 3 : 2,
    );
  }

  String _generateRetirementTitle(String playerName, int age) {
    final templates = [
      '$playerName anuncia su retirada del fútbol profesional',
      'Fin de una era: $playerName se retira a los $age años',
      '$playerName cuelga las botas tras una brillante carrera',
      'OFICIAL: $playerName pone fin a su carrera deportiva',
      '$playerName dice adiós al fútbol profesional',
    ];
    return templates[_random.nextInt(templates.length)];
  }

  String _generateRetirementBody(String playerName, int age, String position) {
    final bodies = [
      '$playerName, ${_getSpanishPosition(position)} de $age años, ha anunciado su retirada del fútbol profesional. '
          'Tras una larga y exitosa carrera, el jugador ha decidido colgar las botas y centrarse en nuevos proyectos. '
          'El mundo del fútbol le despide con admiración y respeto.',

      'El ${_getSpanishPosition(position)} $playerName ha confirmado que esta temporada será la última de su carrera. '
          'A sus $age años, el jugador siente que ha llegado el momento de retirarse. '
          '"Ha sido un viaje increíble, pero es hora de despedirme", declaró.',

      'Una leyenda se retira. $playerName ha anunciado que dejará el fútbol profesional tras una carrera de más de dos décadas. '
          'El jugador de $age años ha marcado a varias generaciones con su talento y profesionalidad.',
    ];
    return bodies[_random.nextInt(bodies.length)];
  }

  /// Genera noticia de jugador que queda libre
  Future<void> generateFreeAgentNews({
    required String playerName,
    required String position,
    required int rating,
    // ENG-16-FIX: edad real del jugador (antes se inventaba con
    // _calculateApproximateAge → un libre de 36 años aparecía "de 26").
    required int age,
  }) async {
    if (rating < 75) return; // Solo noticias para jugadores destacados

    final title = '$playerName queda libre y busca nuevo equipo';
    final body =
        'El ${_getSpanishPosition(position)} $playerName ha quedado como agente libre tras '
        'expirar su contrato. Con un rating de $rating, el jugador de $age años '
        'busca un nuevo proyecto donde continuar su carrera. Varios clubes ya han mostrado interés.';

    await _dataManager.newsRepository.createNews(
      newsType: 'free_agent',
      category: 'mercado',
      title: title,
      body: body,
      priority: rating >= 80 ? 3 : 2,
    );
  }
}
