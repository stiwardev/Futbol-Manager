import 'dart:math';
import 'dart:developer' as developer;
import 'game_clock.dart';
import '../utils/transfer_windows.dart';
import '../../data/repositories/transfer_offer_repository.dart';
import '../../data/repositories/messages_repository.dart';
import '../../data/repositories/player_repository.dart';
import '../../data/repositories/game_state_repository.dart';
import '../../data/repositories/team_repository.dart';
import '../../data/repositories/transaction_repository.dart';
import '../../data/repositories/player_loan_repository.dart';
import '../../data/repositories/contract_repository.dart';
import '../../data/local/database.dart' as db;

/// Servicio para procesar respuestas automáticas de clubes y jugadores
/// a ofertas de transferencia.
///
/// Sistema mejorado con IA avanzada que considera:
/// - Valor de mercado dinámico
/// - Reputación de clubes
/// - Estadísticas del jugador
/// - Forma actual y potencial
/// - Situación contractual
/// - Ambición deportiva
/// - Ventanas de contratación
class TransferResponseService {
  final TransferOfferRepository _transferRepo;
  final MessagesRepository _messagesRepo;
  final PlayerRepository _playerRepo;
  final GameStateRepository _gameStateRepo;
  final TeamRepository _teamRepo;
  final TransactionRepository _transactionRepo;
  final PlayerLoanRepository _playerLoanRepo;
  // FIN-10-FIX: repo de contratos (opcional) para crear la fila al fichar.
  final ContractRepository? _contractRepo;
  final Random _random = Random();

  TransferResponseService({
    required TransferOfferRepository transferRepo,
    required MessagesRepository messagesRepo,
    required PlayerRepository playerRepo,
    required GameStateRepository gameStateRepo,
    required TeamRepository teamRepo,
    required TransactionRepository transactionRepo,
    required PlayerLoanRepository playerLoanRepo,
    ContractRepository? contractRepo,
  }) : _transferRepo = transferRepo,
       _messagesRepo = messagesRepo,
       _playerRepo = playerRepo,
       _gameStateRepo = gameStateRepo,
       _teamRepo = teamRepo,
       _transactionRepo = transactionRepo,
       _playerLoanRepo = playerLoanRepo,
       _contractRepo = contractRepo;

  /// Procesa todas las ofertas pendientes después de un partido
  /// Se llama desde TimeManager después de avanzar jornada
  Future<void> processOffersAfterMatch() async {
    developer.log('🔄 Procesando ofertas de transferencia...');

    final gameState = await _gameStateRepo.getGameState();
    if (gameState == null) return;

    // MER-11-FIX: expirar ofertas ENTRANTES (IA → usuario) pendientes. Antes
    // `_processOffer` las saltaba con `return` y NADIE incrementaba su
    // contador ni las caducaba: el "Tienes 3 jornadas para responder" del
    // mensaje era falso y se acumulaban pendientes eternas.
    await _expireStaleIncomingOffers(gameState);

    // Verificar si estamos en ventana de contratación
    final isTransferWindow = _isInTransferWindow(gameState.currentWeek);
    if (!isTransferWindow) {
      developer.log('⚠️  Fuera de ventana de contratación');
      return;
    }

    // Obtener ofertas esperando respuesta del club
    final clubOffers = await _transferRepo.getOffersWaitingClubResponse();
    // Obtener ofertas esperando respuesta del jugador
    final playerOffers = await _transferRepo.getOffersWaitingPlayerResponse();

    final allOffers = [...clubOffers, ...playerOffers];

    if (allOffers.isEmpty) {
      developer.log('✅ No hay ofertas pendientes');
      return;
    }

    developer.log('📋 ${allOffers.length} ofertas para procesar');

    for (final offer in allOffers) {
      try {
        await _processOffer(offer, gameState);
      } catch (e) {
        developer.log('❌ Error procesando oferta ${offer.id}: $e');
      }
    }

    developer.log('✅ Ofertas procesadas');
  }

  /// Maximum number of gameweeks to wait for a response before auto-declining
  static const int maxWaitingMatches = 4;

  /// MER-11-FIX: jornadas que el usuario tiene para responder una oferta
  /// entrante antes de que expire (coherente con el mensaje del buzón).
  static const int _maxIncomingWaitGameweeks = 3;

  /// Expira las ofertas entrantes pendientes que superan
  /// [_maxIncomingWaitGameweeks] jornadas sin respuesta.
  Future<void> _expireStaleIncomingOffers(db.GameState gameState) async {
    try {
      final teamId = gameState.teamId;
      if (teamId == null || teamId.isEmpty) return;

      final incoming = await _transferRepo.getIncomingOffers(teamId);
      final pending = incoming.where((o) => o.status == 'pending').toList();

      for (final offer in pending) {
        await _transferRepo.incrementMatchesProcessed(offer.id);

        if (offer.matchesProcessed + 1 < _maxIncomingWaitGameweeks) continue;

        // Expirar: rechazar en nombre del usuario y avisar por el buzón.
        await _transferRepo.respondToIncomingOffer(
          offer.id,
          response: 'rejected',
        );

        final player = await _playerRepo.getPlayer(offer.playerId);
        await _messagesRepo.createMessage(
          messageType: 'transfer_offer',
          title: '⌛ Oferta expirada: ${offer.fromClubName} retira su puja',
          body:
              '${offer.fromClubName} ha retirado su oferta de '
              '€${offer.transferFee}M por ${player?.name ?? 'tu jugador'} al '
              'no recibir respuesta en $_maxIncomingWaitGameweeks jornadas.',
          senderName: offer.fromClubName,
          priority: 0,
          isRead: false,
          requiresResponse: false,
          relatedEntityId: offer.id,
        );

        developer.log(
          '⌰ Oferta entrante ${offer.id} expirada tras '
          '$_maxIncomingWaitGameweeks jornadas',
        );
      }
    } catch (e) {
      developer.log('⚠️ Error expirando ofertas entrantes: $e');
    }
  }

  /// Procesa una oferta individual
  Future<void> _processOffer(
    db.TransferOffer offer,
    db.GameState gameState,
  ) async {
    // Las ofertas entrantes (IA → usuario) se gestionan de forma interactiva
    // en la pantalla de ofertas entrantes. Auto-procesarlas aquí provocaba que
    // un jugador ya vendido volviera a la plantilla y se cobrara dos veces.
    if (offer.offerType == 'incoming') return;

    // CRITICAL FIX P0.4: Check if offer has been waiting too long
    // If waiting > maxWaitingMatches, auto-decline to prevent stuck offers
    if (offer.matchesProcessed >= maxWaitingMatches) {
      developer.log(
        '⏰ Oferta ${offer.id} esperando ${offer.matchesProcessed} jornadas, '
        'auto-respondiendo como rechazada',
      );

      // Auto-decline the offer
      if (offer.clubResponse == 'pending') {
        await _transferRepo.updateClubResponse(offer.id, response: 'rejected');
      } else if (offer.playerResponse == 'pending') {
        await _transferRepo.updatePlayerResponse(
          offer.id,
          response: 'rejected',
        );
      }

      // Send notification
      final player = await _playerRepo.getPlayer(offer.playerId);
      final playerName = player?.name ?? 'jugador desconocido';

      await _sendNotification(
        gameState: gameState,
        title: '❌ Oferta rechazada por timeout',
        body:
            'La oferta por $playerName fue rechazada tras expirar el tiempo de respuesta',
        priority: 'normal',
        relatedEntityId: offer.id,
      );

      return;
    }

    // Incrementar contador de partidos procesados
    await _transferRepo.incrementMatchesProcessed(offer.id);

    // Si ya pasó el tiempo necesario, procesar respuesta
    if (offer.matchesProcessed + 1 >= offer.daysUntilResponse) {
      if (offer.clubResponse == 'pending') {
        if (offer.fromClubId == 'free_agent') {
          // Agentes libres: no hay club con quien negociar.
          // El jugador decide directamente sobre la oferta.
          await _transferRepo.updateClubResponse(offer.id, response: 'accepted');
          await _processPlayerResponse(offer, gameState);
        } else {
          // Club aún no ha respondido - procesar respuesta del club
          await _processClubResponse(offer, gameState);
        }
      } else if (offer.clubResponse == 'accepted' &&
          offer.playerResponse == 'pending') {
        // Club aceptó, esperar respuesta del jugador
        await _processPlayerResponse(offer, gameState);
      }
    }
  }

  /// Procesa la respuesta del club a una oferta
  /// IA mejorada: considera múltiples factores para tomar decisiones realistas
  Future<void> _processClubResponse(
    db.TransferOffer offer,
    db.GameState gameState,
  ) async {
    final player = await _playerRepo.getPlayer(offer.playerId);
    if (player == null) return;

    // ── PRÉSTAMOS ────────────────────────────────────────────────────────────
    // Un préstamo tiene fee 0, así que la evaluación económica normal lo
    // rechazaría siempre. Los clubes ceden jugadores que necesitan minutos
    // (jóvenes) o que son excedentes (veteranos / baja forma).
    if (offer.offerType == 'loan') {
      final age = _calculateAge(player);
      double loanScore = 0.4;
      if (age < 23) {
        loanScore = 0.75; // Joven que necesita minutos
      } else if (age >= 30) {
        loanScore = 0.8; // Veterano excedente
      } else if (player.currentForm < 6.5) {
        loanScore = 0.6; // Fuera de forma
      }

      if (loanScore >= 0.65 || _random.nextDouble() < loanScore - 0.4) {
        await _transferRepo.updateClubResponse(offer.id, response: 'accepted');
        await _sendNotification(
          gameState: gameState,
          title: '🤝 ${offer.fromClubName} acepta la cesión de ${player.name}',
          body:
              '${offer.fromClubName} acepta ceder a ${player.name} por 1 temporada.',
          priority: 'high',
          relatedEntityId: offer.id,
        );
        developer.log(
          '✅ ${offer.fromClubName} acepta cesión de ${player.name}',
        );
      } else {
        await _transferRepo.updateClubResponse(offer.id, response: 'rejected');
        await _sendNotification(
          gameState: gameState,
          title: '❌ ${offer.fromClubName} rechaza la cesión de ${player.name}',
          body:
              '${offer.fromClubName} no está dispuesto a ceder a ${player.name} en este momento.',
          priority: 'normal',
          relatedEntityId: offer.id,
        );
        developer.log(
          '❌ ${offer.fromClubName} rechaza cesión de ${player.name}',
        );
      }
      return;
    }

    // Obtener información de ambos clubes
    final sellingClub = await _teamRepo.getTeam(offer.fromClubId);
    final buyingClub = await _teamRepo.getTeam(offer.toClubId ?? '');

    // Calcular valor de mercado dinámico
    final marketValue = await _calculateAdvancedMarketValue(player);

    // Evaluar la oferta con IA avanzada
    final evaluation = await _evaluateClubOfferAdvanced(
      offer: offer,
      player: player,
      marketValue: marketValue,
      sellingClub: sellingClub,
      buyingClub: buyingClub,
    );

    developer.log(
      '📊 Evaluación de oferta por ${player.name}: '
      'Score=${evaluation.score.toStringAsFixed(2)}, '
      'Decision=${evaluation.decision}',
    );

    if (evaluation.decision == ClubDecision.accept) {
      // Club acepta - ahora esperar respuesta del jugador
      await _transferRepo.updateClubResponse(offer.id, response: 'accepted');

      await _sendNotification(
        gameState: gameState,
        title: '✅ ${offer.fromClubName} acepta tu oferta',
        body: _buildClubAcceptedMessage(player, offer, evaluation.reason),
        priority: 'high',
        relatedEntityId: offer.id,
      );

      developer.log('✅ ${offer.fromClubName} acepta oferta por ${player.name}');
    } else if (evaluation.decision == ClubDecision.counter) {
      // Club hace contraoferta inteligente
      final counterAmount = _generateIntelligentCounterOffer(
        marketValue: marketValue,
        originalOffer: offer.transferFee,
        player: player,
        evaluation: evaluation,
      );

      await _transferRepo.updateClubResponse(
        offer.id,
        response: 'countered',
        counterOfferAmount: counterAmount,
      );

      await _sendNotification(
        gameState: gameState,
        title: '🔄 Contraoferta de ${offer.fromClubName}',
        body: _buildCounterOfferMessage(
          player,
          offer,
          counterAmount,
          evaluation.reason,
        ),
        priority: 'high',
        relatedEntityId: offer.id,
      );

      developer.log(
        '🔄 ${offer.fromClubName} contraoferta por ${player.name}: €${counterAmount}M',
      );
    } else {
      // Club rechaza con razón específica
      await _transferRepo.updateClubResponse(offer.id, response: 'rejected');

      await _sendNotification(
        gameState: gameState,
        title: '❌ ${offer.fromClubName} rechaza tu oferta',
        body: _buildRejectionMessage(player, offer, evaluation.reason),
        priority: 'normal',
        relatedEntityId: offer.id,
      );

      developer.log(
        '❌ ${offer.fromClubName} rechaza oferta por ${player.name}: ${evaluation.reason}',
      );
    }
  }

  /// Procesa la respuesta del jugador (después de que club aceptó)
  /// IA mejorada: considera ambición, dinero, reputación del club
  Future<void> _processPlayerResponse(
    db.TransferOffer offer,
    db.GameState gameState,
  ) async {
    final player = await _playerRepo.getPlayer(offer.playerId);
    if (player == null) return;

    // Obtener información de ambos clubes
    final currentClub = await _teamRepo.getTeam(offer.fromClubId);
    final newClub = await _teamRepo.getTeam(offer.toClubId ?? '');

    // Evaluar la decisión del jugador con IA avanzada
    final evaluation = await _evaluatePlayerDecisionAdvanced(
      offer: offer,
      player: player,
      currentClub: currentClub,
      newClub: newClub,
      isUserTeam: offer.toClubId == gameState.teamId,
    );

    developer.log(
      '👤 Evaluación de jugador ${player.name}: '
      'Score=${evaluation.score.toStringAsFixed(2)}, '
      'Acepta=${evaluation.accepts}',
    );

    if (evaluation.accepts) {
      // ¡Jugador acepta! Transferencia completada
      await _transferRepo.updatePlayerResponse(offer.id, response: 'accepted');

      // ── FINALIZAR TRANSFERENCIA ──────────────────────────────────────────
      // Solo aplicar si la oferta va al equipo del usuario
      if (offer.toClubId == gameState.teamId) {
        // Préstamo: el jugador se une temporalmente y volverá al final de temporada.
        if (offer.offerType == 'loan') {
          final teamId = gameState.teamId ?? '';
          final currentSeason = gameState.currentSeason ?? '';
          final proposedSalary = offer.proposedSalary;
          final loanSalary = (proposedSalary != null && proposedSalary > 0)
              ? proposedSalary
              : player.salary;

          if (teamId.isNotEmpty && currentSeason.isNotEmpty) {
            await _playerRepo.updatePlayer(
              offer.playerId,
              teamId: teamId,
              salary: loanSalary,
            );

            // Un préstamo en este juego dura 1 temporada.
            await _playerLoanRepo.createLoan(
              playerId: offer.playerId,
              fromTeamId: offer.fromClubId,
              toTeamId: teamId,
              originalSalary: player.salary,
              loanSalary: loanSalary,
              startSeason: currentSeason,
              endSeason: currentSeason,
            );

            // F1-FIX: marcar la oferta como aceptada (antes el status quedaba
            // 'pending' → el fichaje/cesión desaparecía de todas las secciones
            // de "Mis ofertas" y el "Balance contrataciones" de Finanzas
            // siempre daba +0M de gasto).
            await _transferRepo.updateTransferOffer(
              offer.id,
              status: 'accepted',
            );
          }

          developer.log(
            '✅ Préstamo finalizado: ${player.name} → ${gameState.teamName} (1 temporada)',
          );

          await _sendNotification(
            gameState: gameState,
            title:
                '🤝 ¡Cesión completada!'
                ' ${player.name}',
            body: _buildTransferCompletedMessage(
              player,
              offer,
              evaluation.reason,
            ),
            priority: 'high',
            relatedEntityId: offer.id,
          );

          return;
        }

        final proposedSalary = offer.proposedSalary;
        final contractEndDate = _buildDefaultContractEndDate(
          gameState.currentSeason,
          years: 4,
        );

        // C7+C11-FIX: releer el estado fresco y validar fondos ANTES de mover
        // al jugador. Antes se usaba el snapshot del lote (si varias ofertas
        // se aceptaban en la misma jornada solo se descontaba el último fee)
        // y un clamp(0, 99999) que regalaba el jugador si el saldo no
        // alcanzaba.
        final freshGs = await _gameStateRepo.getGameState() ?? gameState;
        if (offer.transferFee > 0 &&
            offer.transferFee > freshGs.fundsMillions) {
          await _transferRepo.updatePlayerResponse(
            offer.id,
            response: 'rejected',
          );
          await _sendNotification(
            gameState: freshGs,
            title: '❌ Fichaje cancelado: fondos insuficientes',
            body:
                'No hay fondos suficientes (€${offer.transferFee}M) para '
                'completar el fichaje de ${player.name}. La oferta ha sido '
                'rechazada automáticamente.',
            priority: 'high',
            relatedEntityId: offer.id,
          );
          return;
        }

        // FIX-AUDIT-N3: la oferta puede aceptarse JORNADAS después de crearse.
        // Re-validar el estado ACTUAL del jugador antes de moverlo a tu club:
        // si mientras tanto fue vendido a un tercer club, retirado o está
        // cedido, completar el fichaje lo "robaba" sin pagar a su nuevo club
        // o rompía la cesión activa. En ofertas salientes, fromClubId es el
        // club vendedor original (negotiation_screen:165): el jugador debe
        // seguir ahí (o ser agente libre).
        final freshPlayer = await _playerRepo.getPlayer(offer.playerId);
        final currentTeamId = freshPlayer?.teamId;
        final bool unavailable =
            freshPlayer == null ||
            (freshPlayer.transferStatus ?? '').toLowerCase() == 'retired' ||
            (currentTeamId != null &&
                currentTeamId.isNotEmpty &&
                currentTeamId != offer.fromClubId);
        if (unavailable) {
          await _transferRepo.updateTransferOffer(
            offer.id,
            status: 'rejected',
          );
          await _sendNotification(
            gameState: freshGs,
            title: '❌ Fichaje cancelado: ${freshPlayer?.name ?? player.name} ya no está disponible',
            body:
                '${freshPlayer?.name ?? player.name} ya no pertenece a '
                '${offer.fromClubName}. La oferta ha sido anulada.',
            priority: 'high',
            relatedEntityId: offer.id,
          );
          return;
        }
        try {
          final activeLoans = await _playerLoanRepo.getActiveLoansForPlayer(
            offer.playerId,
          );
          if (activeLoans.isNotEmpty) {
            await _transferRepo.updateTransferOffer(
              offer.id,
              status: 'rejected',
            );
            await _sendNotification(
              gameState: freshGs,
              title: '❌ Fichaje cancelado: ${player.name} está cedido',
              body:
                  '${player.name} se encuentra cedido en otro club y no puede '
                  'ser traspasado hasta que termine la cesión. La oferta ha '
                  'sido anulada.',
              priority: 'high',
              relatedEntityId: offer.id,
            );
            return;
          }
        } catch (e) {
          developer.log('⚠️ No se pudo verificar cesión del jugador: $e');
        }

        // 1. Asignar jugador al equipo del usuario (y normalizar contrato)
        await _playerRepo.updatePlayer(
          offer.playerId,
          teamId: freshGs.teamId ?? '',
          salary: (proposedSalary != null && proposedSalary > 0)
              ? proposedSalary
              : null,
          contractEndDate: contractEndDate,
          contractYearsRemaining: 4,
          yearsAtClub: 0,
        );

        // FIN-10-FIX: crear la fila de contrato en la tabla `contracts`
        // (antes nunca se creaba → "Contratos por vencer" siempre vacío y el
        // vencimiento no tenía fila que expirar).
        try {
          await _contractRepo?.createContract(
            playerId: offer.playerId,
            salaryWeekly: (proposedSalary != null && proposedSalary > 0)
                ? proposedSalary
                : (offer.proposedSalary ?? 0),
            // FIN-18-FIX: registrar la prima de fichaje ofertada (antes se
            // anunciaba en la negociación pero nunca se cobraba ni constaba).
            bonusSignature: int.tryParse(offer.bonuses ?? '') ?? 0,
            durationYears: 4,
            // FIX-AUDIT-RELOJ: fecha de INICIO de contrato = fecha del juego,
            // no el reloj real del dispositivo.
            startDate: GameClock.isoDate(
              currentSeason: freshGs.currentSeason,
              currentGameweek: freshGs.currentGameweek,
            ),
            endDate: contractEndDate ?? '',
          );
        } catch (e) {
          developer.log('⚠️ No se pudo crear el contrato: $e');
        }

        // 2. Descontar traspaso de los fondos (si aplica)
        // DAT-13b-FIX: delta atómico bajo lock del gamestate (antes
        // saveGameState con un absoluto computado fuera del lock pisaba
        // operaciones concurrentes de dinero).
        if (offer.transferFee > 0) {
          await _gameStateRepo.adjustFunds(-offer.transferFee);

          // Registrar gasto para que aparezca en Finanzas
          try {
            await _transactionRepo.createTransaction(
              type: 'expense',
              category: 'transfer',
              amount: offer.transferFee.toDouble(),
              description: 'Compra de ${player.name} (${player.position})',
              relatedEntityId: offer.playerId,
            );
          } catch (e) {
            developer.log('⚠️ No se pudo registrar transacción: $e');
          }
        }

        // F1-FIX: marcar la oferta como aceptada tras completar el fichaje
        // (el status quedaba 'pending' → invisible en "Mis ofertas" y el
        // "Balance contrataciones" de Finanzas daba +0M).
        await _transferRepo.updateTransferOffer(offer.id, status: 'accepted');

        developer.log(
          '✅ Transferencia finalizada: ${player.name} → ${gameState.teamName} '
          '(€${offer.transferFee}M)',
        );
      }
      // ────────────────────────────────────────────────────────────────────

      await _sendNotification(
        gameState: gameState,
        title: '🎉 ¡${player.name} acepta!',
        body: _buildTransferCompletedMessage(player, offer, evaluation.reason),
        priority: 'urgent',
        relatedEntityId: offer.id,
      );

      developer.log('🎉 ${player.name} acepta unirse a ${gameState.teamName}');
    } else {
      // Jugador rechaza con razón específica
      await _transferRepo.updatePlayerResponse(offer.id, response: 'rejected');

      await _sendNotification(
        gameState: gameState,
        title: '😔 ${player.name} rechaza la oferta',
        body: _buildPlayerRejectionMessage(player, offer, evaluation.reason),
        priority: 'normal',
        relatedEntityId: offer.id,
      );

      developer.log(
        '😔 ${player.name} rechaza unirse a ${gameState.teamName}: ${evaluation.reason}',
      );
    }
  }

  String? _buildDefaultContractEndDate(String? currentSeason, {int years = 4}) {
    if (currentSeason == null || currentSeason.isEmpty) return null;

    // currentSeason format: "2024/2025"
    final split = currentSeason.split('/');
    if (split.length != 2) return null;
    final endYear = int.tryParse(split[1]);
    if (endYear == null) return null;

    final targetYear = endYear + years;
    return '$targetYear-06-30';
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // IA AVANZADA - EVALUACIÓN DEL CLUB
  // ═══════════════════════════════════════════════════════════════════════════

  /// Sistema de scoring avanzado para decisión del club
  Future<ClubEvaluation> _evaluateClubOfferAdvanced({
    required db.TransferOffer offer,
    required db.Player player,
    required int marketValue,
    db.Team? sellingClub,
    db.Team? buyingClub,
  }) async {
    double score = 0.0;
    String reason = '';

    // 1. FACTOR ECONÓMICO (40% del peso)
    // NaN-FIX: canteranos sin promocionar tienen marketValue == 0 → ratio
    // Infinity/NaN y la IA evaluaba mal cualquier oferta sobre ellos.
    final safeMarketValue = marketValue > 0 ? marketValue : 1;
    final offerRatio = offer.transferFee / safeMarketValue;
    double economicScore = 0.0;

    if (offerRatio >= 1.3) {
      economicScore = 1.0; // Oferta excelente
      reason = 'Oferta muy por encima del valor de mercado';
    } else if (offerRatio >= 1.15) {
      economicScore = 0.8; // Oferta buena
      reason = 'Oferta justa por encima del valor de mercado';
    } else if (offerRatio >= 1.0) {
      economicScore = 0.6; // Oferta aceptable
      reason = 'Oferta similar al valor de mercado';
    } else if (offerRatio >= 0.85) {
      economicScore = 0.4; // Oferta baja
      reason = 'Oferta ligeramente por debajo del valor';
    } else if (offerRatio >= 0.7) {
      economicScore = 0.2; // Oferta muy baja
      reason = 'Oferta significativamente baja';
    } else {
      economicScore = 0.0; // Oferta insultante
      reason = 'Oferta insultantemente baja';
    }

    score += economicScore * 0.4;

    // 2. IMPORTANCIA DEL JUGADOR (25% del peso)
    double importanceScore = _calculatePlayerImportance(player);
    score += importanceScore * 0.25;

    if (importanceScore > 0.8) {
      reason += ' - Jugador clave para el equipo';
    }

    // 3. EDAD Y POTENCIAL (20% del peso)
    final age = _calculateAge(player);
    final potential = player.potential ?? player.rating;
    double ageScore = 0.0;

    if (age < 23 && potential > player.rating + 5) {
      ageScore = 0.3; // Joven con mucho potencial - difícil vender
      reason += ' - Joven promesa con gran potencial';
    } else if (age < 25 && potential > player.rating) {
      ageScore = 0.5; // Joven en desarrollo
    } else if (age >= 25 && age <= 29) {
      ageScore = 0.7; // En su mejor momento - valor estable
    } else if (age >= 30 && age <= 32) {
      ageScore = 0.8; // Veterano - más fácil vender
    } else if (age > 32) {
      ageScore = 1.0; // Muy veterano - disposición a vender
      reason += ' - Edad avanzada, momento de vender';
    }

    score += ageScore * 0.2;

    // 4. REPUTACIÓN DEL CLUB COMPRADOR (10% del peso)
    double reputationScore = 0.5; // Default
    if (buyingClub != null) {
      final buyingReputation = buyingClub.reputation;
      final sellingReputation = sellingClub?.reputation ?? 50;

      if (buyingReputation > sellingReputation + 20) {
        reputationScore = 0.8; // Club más grande, más fácil vender
      } else if (buyingReputation > sellingReputation) {
        reputationScore = 0.7;
      } else if (buyingReputation < sellingReputation - 20) {
        reputationScore = 0.3; // Club más pequeño, más difícil
      }
    }

    score += reputationScore * 0.1;

    // 5. SITUACIÓN CONTRACTUAL (5% del peso)
    final yearsRemaining = player.contractYearsRemaining ?? 3;
    double contractScore = 0.0;

    if (yearsRemaining <= 1) {
      contractScore = 1.0; // Contrato por vencer, vender ahora
      reason += ' - Contrato próximo a vencer';
    } else if (yearsRemaining == 2) {
      contractScore = 0.7;
    } else {
      contractScore = 0.5;
    }

    score += contractScore * 0.05;

    // DECISIÓN FINAL basada en el score
    ClubDecision decision;

    if (score >= 0.75) {
      decision = ClubDecision.accept;
    } else if (score >= 0.45) {
      // Zona de negociación - agregar aleatoriedad
      final rand = _random.nextDouble();
      if (rand < 0.3) {
        decision = ClubDecision.accept;
      } else if (rand < 0.8) {
        decision = ClubDecision.counter;
        reason += ' - Disposición a negociar';
      } else {
        decision = ClubDecision.reject;
      }
    } else if (score >= 0.25) {
      decision = ClubDecision.counter;
      reason += ' - Oferta insuficiente, contraoferta';
    } else {
      decision = ClubDecision.reject;
      reason += ' - Oferta rechazada rotundamente';
    }

    return ClubEvaluation(score: score, decision: decision, reason: reason);
  }

  /// Calcula la importancia del jugador en su equipo
  double _calculatePlayerImportance(db.Player player) {
    double importance = 0.0;

    // Rating alto = más importante
    if (player.rating >= 85) {
      importance += 0.4;
    } else if (player.rating >= 80) {
      importance += 0.3;
    } else if (player.rating >= 75) {
      importance += 0.2;
    } else {
      importance += 0.1;
    }

    // Estadísticas (goles + asistencias)
    // SEASON-STATS-FIX: usar stats DE TEMPORADA (v11). Antes sumaba goles y
    // asistencias de CARRERA sin reset: tras unas temporadas todos superaban
    // el umbral de "estrella" y las evaluaciones IA quedaban sesgadas.
    final contributions = player.seasonGoals + player.seasonAssists;
    if (contributions > 20) {
      importance += 0.3;
    } else if (contributions > 10) {
      importance += 0.2;
    } else if (contributions > 5) {
      importance += 0.1;
    }

    // Forma actual
    if (player.currentForm >= 8.0) {
      importance += 0.2;
    } else if (player.currentForm >= 7.5) {
      importance += 0.1;
    }

    // Moral
    final morale = player.morale ?? 50;
    if (morale >= 80) {
      importance += 0.1;
    }

    return importance.clamp(0.0, 1.0);
  }

  /// Genera contraoferta inteligente basada en múltiples factores
  int _generateIntelligentCounterOffer({
    required int marketValue,
    required int originalOffer,
    required db.Player player,
    required ClubEvaluation evaluation,
  }) {
    // Base: empezar con el valor de mercado
    double counterOffer = marketValue.toDouble();

    // Ajustar según importancia del jugador
    final importance = _calculatePlayerImportance(player);
    counterOffer *= (1.0 + (importance * 0.2)); // +0% a +20%

    // Ajustar según qué tan baja fue la oferta original
    final gap = marketValue - originalOffer;
    if (gap > marketValue * 0.3) {
      // Oferta muy baja - pedir más del mercado
      counterOffer *= 1.15; // +15%
    } else if (gap > marketValue * 0.15) {
      counterOffer *= 1.08; // +8%
    }

    // Ajustar por edad
    final age = _calculateAge(player);
    if (age < 23) {
      counterOffer *= 1.1; // Jóvenes valen más
    } else if (age > 32) {
      counterOffer *= 0.95; // Veteranos más baratos
    }

    // Nunca pedir menos que el valor de mercado ni mucho más
    counterOffer = counterOffer.clamp(
      marketValue.toDouble(),
      marketValue * 1.25,
    );

    // El valor de mercado ya viene en millones: redondear sin dividir de nuevo
    return counterOffer.round();
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // IA AVANZADA - EVALUACIÓN DEL JUGADOR
  // ═══════════════════════════════════════════════════════════════════════════

  /// Sistema de scoring avanzado para decisión del jugador
  Future<PlayerEvaluation> _evaluatePlayerDecisionAdvanced({
    required db.TransferOffer offer,
    required db.Player player,
    db.Team? currentClub,
    db.Team? newClub,
    required bool isUserTeam,
  }) async {
    double score = 0.0;
    String reason = '';

    final currentSalary = player.salary;
    final proposedSalary = offer.proposedSalary ?? currentSalary;

    // 1. FACTOR SALARIAL (40% del peso)
    // DIV-FIX: guard currentSalary <= 0 → NaN en salaryIncrease.
    final salaryIncrease = currentSalary > 0
        ? (proposedSalary / currentSalary)
        : 1.0;
    double salaryScore = 0.0;

    if (salaryIncrease >= 1.8) {
      salaryScore = 1.0; // Aumento espectacular
      reason = 'Salario significativamente superior';
    } else if (salaryIncrease >= 1.5) {
      salaryScore = 0.9; // Muy buen aumento
      reason = 'Excelente mejora salarial';
    } else if (salaryIncrease >= 1.3) {
      salaryScore = 0.7; // Buen aumento
      reason = 'Buena mejora salarial';
    } else if (salaryIncrease >= 1.1) {
      salaryScore = 0.5; // Aumento moderado
      reason = 'Mejora salarial moderada';
    } else if (salaryIncrease >= 1.0) {
      salaryScore = 0.3; // Mismo salario o ligeramente mejor
      reason = 'Salario similar';
    } else {
      salaryScore = 0.1; // Salario peor
      reason = 'Reducción salarial propuesta';
    }

    score += salaryScore * 0.4;

    // 2. REPUTACIÓN DEL CLUB (30% del peso)
    double reputationScore = 0.5; // Default
    if (currentClub != null && newClub != null) {
      final currentRep = currentClub.reputation;
      final newRep = newClub.reputation;
      final repDiff = newRep - currentRep;

      if (repDiff >= 30) {
        reputationScore = 1.0; // Club mucho más grande
        reason += ' - Oportunidad de jugar en un gran club';
      } else if (repDiff >= 15) {
        reputationScore = 0.85; // Club bastante mejor
        reason += ' - Mejora de reputación significativa';
      } else if (repDiff >= 5) {
        reputationScore = 0.7; // Club ligeramente mejor
      } else if (repDiff >= -5) {
        reputationScore = 0.6; // Clubes similares
      } else if (repDiff >= -15) {
        reputationScore = 0.4; // Club peor
        reason += ' - Retroceso en reputación';
      } else {
        reputationScore = 0.2; // Club mucho peor
        reason += ' - Gran retroceso en reputación';
      }
    }

    score += reputationScore * 0.3;

    // 3. AMBICIÓN Y EDAD (20% del peso)
    final age = _calculateAge(player);
    // final potential = player.potential ?? player.rating; // Unused for now
    double ambitionScore = 0.0;

    if (age < 23) {
      // Jóvenes buscan oportunidades de jugar
      ambitionScore = 0.8;
      if (isUserTeam) {
        ambitionScore += 0.1; // Ligeramente más atraído al equipo del usuario
      }
    } else if (age >= 23 && age <= 27) {
      // En su mejor momento, buscan ganar títulos y dinero
      ambitionScore = 0.7;
      if (newClub != null && newClub.reputation >= 75) {
        ambitionScore += 0.1; // Atraído por clubes grandes
      }
    } else if (age >= 28 && age <= 31) {
      // Veteranos buscan estabilidad y dinero
      ambitionScore = 0.6;
      if (salaryIncrease >= 1.2) {
        ambitionScore += 0.2; // Prioriza salario
      }
    } else {
      // Muy veteranos, último gran contrato
      ambitionScore = 0.8;
      reason += ' - Última oportunidad de gran contrato';
    }

    score += ambitionScore * 0.2;

    // 4. FORMA Y MORAL (10% del peso)
    final morale = player.morale ?? 50;
    final form = player.currentForm;
    double mentalScore = 0.5;

    if (morale < 40 || form < 6.0) {
      // Descontento, más dispuesto a cambiar
      mentalScore = 0.9;
      reason += ' - Busca nuevo desafío';
    } else if (morale >= 80 && form >= 7.5) {
      // Feliz donde está
      mentalScore = 0.3;
      reason += ' - Feliz en su club actual';
    } else {
      mentalScore = 0.6;
    }

    score += mentalScore * 0.1;

    // DECISIÓN FINAL
    bool accepts;

    if (score >= 0.75) {
      accepts = true;
      reason = '✅ $reason';
    } else if (score >= 0.55) {
      // Zona de duda - agregar aleatoriedad
      accepts = _random.nextDouble() < score;
      reason = (accepts ? '🤔 ' : '❌ ') + reason;
    } else {
      accepts = false;
      reason = '❌ $reason';
    }

    return PlayerEvaluation(score: score, accepts: accepts, reason: reason);
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // IA AVANZADA - VALORACIÓN DE MERCADO
  // ═══════════════════════════════════════════════════════════════════════════

  /// Calcula el valor de mercado con múltiples factores
  Future<int> _calculateAdvancedMarketValue(db.Player player) async {
    // Base: valor de mercado real del jugador (euros), coherente con el resto
    // del juego. Evita inflar 20-60x el precio como hacia rating^2 * 100000.
    double baseValue = player.marketValue.toDouble();

    // 1. FACTOR EDAD Y POTENCIAL
    final age = _calculateAge(player);
    final potential = player.potential ?? player.rating;
    final potentialGap = potential - player.rating;

    double ageFactor = 1.0;
    if (age < 21 && potentialGap > 10) {
      ageFactor = 1.8; // Súper promesa
    } else if (age < 23 && potentialGap > 5) {
      ageFactor = 1.5; // Joven promesa
    } else if (age < 25) {
      ageFactor = 1.3; // Joven desarrollándose
    } else if (age >= 25 && age <= 28) {
      ageFactor = 1.2; // Mejor momento
    } else if (age >= 29 && age <= 30) {
      ageFactor = 1.0; // Maduro
    } else if (age >= 31 && age <= 32) {
      ageFactor = 0.75; // Veterano
    } else {
      ageFactor = 0.5; // Muy veterano
    }

    baseValue *= ageFactor;

    // 2. FACTOR FORMA ACTUAL
    final form = player.currentForm;
    double formFactor = 1.0;

    if (form >= 8.5) {
      formFactor = 1.2; // En racha
    } else if (form >= 7.5) {
      formFactor = 1.1; // Buena forma
    } else if (form < 6.5) {
      formFactor = 0.9; // Mala forma
    }

    baseValue *= formFactor;

    // 3. FACTOR ESTADÍSTICAS
    final goals = player.goals;
    final assists = player.assists;
    final contributions = goals + assists;

    double statsBonus = 1.0;
    if (contributions > 30) {
      statsBonus = 1.3; // Estrella
    } else if (contributions > 20) {
      statsBonus = 1.2; // Muy productivo
    } else if (contributions > 10) {
      statsBonus = 1.1; // Productivo
    }

    baseValue *= statsBonus;

    // 4. FACTOR POSICIÓN
    final position = player.position.toLowerCase();
    double positionMultiplier = 1.0;

    if (position.contains('st') ||
        position.contains('cf') ||
        position.contains('forward')) {
      positionMultiplier = 1.15; // Delanteros valen más
    } else if (position.contains('am') ||
        position.contains('wing') ||
        position.contains('lw') ||
        position.contains('rw')) {
      positionMultiplier = 1.1; // Extremos y mediapuntas
    } else if (position.contains('cm') || position.contains('mid')) {
      positionMultiplier = 1.0; // Centrocampistas
    } else if (position.contains('cb') || position.contains('gk')) {
      positionMultiplier = 0.95; // Defensas y porteros
    }

    baseValue *= positionMultiplier;

    // 5. FACTOR CONTRATO
    final contractYears = player.contractYearsRemaining ?? 3;
    double contractFactor = 1.0;

    if (contractYears <= 1) {
      contractFactor = 0.7; // Contrato por vencer
    } else if (contractYears == 2) {
      contractFactor = 0.85;
    } else if (contractYears >= 4) {
      contractFactor = 1.1; // Contrato largo
    }

    baseValue *= contractFactor;

    // Convertir a millones y redondear
    final marketValueMillions = (baseValue / 1000000).round();

    // Asegurar valor mínimo de 1M
    return marketValueMillions < 1 ? 1 : marketValueMillions;
  }

  /// Calcula el valor de mercado de un jugador (versión simple - mantener para compatibilidad)
  // Unused method - commented out for now
  // ignore: unused_element
  int _calculateMarketValue(db.Player player) {
    final age = _calculateAge(player);
    final rating = player.rating;

    // Base: rating del jugador
    int baseValue = rating * 1000000; // €1M por punto de rating

    // Factor edad
    double ageFactor = 1.0;
    if (age < 23) {
      ageFactor = 1.5; // Jóvenes valen más (potencial)
    } else if (age >= 23 && age <= 27) {
      ageFactor = 1.3; // Prime years
    } else if (age >= 28 && age <= 30) {
      ageFactor = 1.0; // Valor estable
    } else if (age > 30) {
      ageFactor = 0.7 - (age - 30) * 0.05; // Depreciación con edad
    }

    // Valor final
    return (baseValue * ageFactor).round();
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // VENTANAS DE CONTRATACIÓN
  // ═══════════════════════════════════════════════════════════════════════════

  /// Verifica si estamos en una ventana de contratación
  /// Verano: Semanas 1-8 de la temporada (julio-agosto)
  /// Invierno: Semanas 22-26 (enero)
  ///
  /// TRANSFER-WINDOW-FIX: delega en el helper compartido (única fuente de
  /// verdad, antes duplicada aquí y en 4 pantallas del mercado).
  bool _isInTransferWindow(int currentWeek) =>
      TransferWindows.isOpen(currentWeek);

  // ═══════════════════════════════════════════════════════════════════════════
  // MENSAJES Y NOTIFICACIONES
  // ═══════════════════════════════════════════════════════════════════════════

  Future<void> _sendNotification({
    required db.GameState gameState,
    required String title,
    required String body,
    required String priority,
    String? relatedEntityId,
  }) async {
    final priorityInt = priority == 'high'
        ? 2
        : priority == 'low'
        ? 0
        : 1;
    await _messagesRepo.createMessage(
      messageType: 'transfer_offer',
      title: title,
      body: body,
      senderName: 'Mercado de Transferencias',
      priority: priorityInt,
      isRead: false,
      requiresResponse: false,
      relatedEntityId: relatedEntityId,
    );
  }

  String _buildClubAcceptedMessage(
    db.Player player,
    db.TransferOffer offer,
    String reason,
  ) {
    return '''
¡Buenas noticias! ${offer.fromClubName} ha aceptado tu oferta de €${offer.transferFee}M por ${player.name}.

💭 Evaluación del club:
$reason

Ahora el jugador está evaluando la propuesta. Recibirás su respuesta pronto.

📊 Detalles:
• Precio acordado: €${offer.transferFee}M
› Salario ofrecido: €${_formatSalary(offer.proposedSalary ?? 0)}/semana
• Duración contrato: En negociación

⏳ Esperando respuesta del jugador...
''';
  }

  String _buildCounterOfferMessage(
    db.Player player,
    db.TransferOffer offer,
    int counterAmount,
    String reason,
  ) {
    return '''
${offer.fromClubName} ha respondido con una contraoferta por ${player.name}.

💭 Evaluación del club:
$reason

💰 Negociación:
Tu oferta inicial: €${offer.transferFee}M
Su contraoferta: €${counterAmount}M
Diferencia: +€${counterAmount - offer.transferFee}M

¿Quieres mejorar tu oferta?
''';
  }

  String _buildRejectionMessage(
    db.Player player,
    db.TransferOffer offer,
    String reason,
  ) {
    return '''
${offer.fromClubName} ha rechazado tu oferta por ${player.name}.

❌ Motivo del rechazo:
$reason

💡 Sugerencia: 
Considera los factores mencionados y haz una oferta más competitiva si sigues interesado.
''';
  }

  String _buildTransferCompletedMessage(
    db.Player player,
    db.TransferOffer offer,
    String reason,
  ) {
    return '''
🎉 ¡${player.name} es oficialmente tu nuevo jugador!

💭 Decisión del jugador:
$reason

📋 Detalles de la contratación:
• Precio: €${offer.transferFee}M
› Salario: €${_formatSalary(offer.proposedSalary ?? 0)}/semana
› Bonus: €${_formatBonuses(offer.bonuses)}

El jugador llegará a tu plantilla en breve.
¡Bienvenido al equipo!
''';
  }

  String _buildPlayerRejectionMessage(
    db.Player player,
    db.TransferOffer offer,
    String reason,
  ) {
    return '''
😔 ${player.name} ha decidido no aceptar tu oferta.

A pesar de que ${offer.fromClubName} aceptó el precio de €${offer.transferFee}M, el jugador prefiere quedarse en su club actual.

💭 Decisión del jugador:
$reason

💡 Sugerencia:
Revisa los factores mencionados y considera ajustar la propuesta salarial o esperar una mejor oportunidad.
''';
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // UTILITIES
  // ═══════════════════════════════════════════════════════════════════════════

  /// FIX-EDAD-SIM: la edad canónica es el campo `age` del jugador (mantenido
  /// por el ciclo de vida: +1 por temporada SIMULADA en
  /// player_lifecycle_engine). Antes se recalculaba aquí con DateTime.now()
  /// REAL sobre birthDate anclado al año real de creación → desde la 2ª
  /// temporada todas las evaluaciones del mercado (préstamos <23, factor de
  /// valoración por edad, decisiones) usaban edades falsas y congeladas.
  int _calculateAge(db.Player player) {
    if (player.age > 0) return player.age;
    try {
      final birth = DateTime.parse(player.birthDate ?? '1995-01-01');
      final now = DateTime.now();
      int age = now.year - birth.year;
      if (now.month < birth.month ||
          (now.month == birth.month && now.day < birth.day)) {
        age--;
      }
      return age;
    } catch (e) {
      return 25; // Default age if parsing fails
    }
  }

  String _formatSalary(int weeklySalary) {
    if (weeklySalary >= 1000) {
      return '${(weeklySalary / 1000).toStringAsFixed(0)}k';
    }
    return weeklySalary.toString();
  }

  String _formatAmount(int amount) {
    if (amount >= 1000000) {
      return '${(amount / 1000000).toStringAsFixed(1)}M';
    } else if (amount >= 1000) {
      return '${(amount / 1000).toStringAsFixed(0)}k';
    }
    return amount.toString();
  }

  String _formatBonuses(String? bonuses) {
    if (bonuses == null || bonuses.isEmpty) return '0';
    // Intentar parsear como int
    try {
      final amount = int.parse(bonuses);
      return _formatAmount(amount);
    } catch (e) {
      return bonuses; // Devolver el string tal cual si no se puede parsear
    }
  }
}

/// Posibles decisiones del club
enum ClubDecision {
  accept, // Aceptar oferta tal cual
  reject, // Rechazar completamente
  counter, // Hacer contraoferta
}

/// Resultado de evaluación del club
class ClubEvaluation {
  final double score; // 0.0 a 1.0
  final ClubDecision decision;
  final String reason;

  ClubEvaluation({
    required this.score,
    required this.decision,
    required this.reason,
  });
}

/// Resultado de evaluación del jugador
class PlayerEvaluation {
  final double score; // 0.0 a 1.0
  final bool accepts; // true = acepta, false = rechaza
  final String reason;

  PlayerEvaluation({
    required this.score,
    required this.accepts,
    required this.reason,
  });
}
