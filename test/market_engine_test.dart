import 'package:flutter_test/flutter_test.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Mock del mercado de fichajes con lógica real de valoración
// ─────────────────────────────────────────────────────────────────────────────

enum TransferType { permanent, loan }

enum TransferWindow { open, closed }

class MarketPlayer {
  final String id;
  final String name;
  final String position;
  final int age;
  final int rating;
  final String currentTeamId;
  final int contractYearsRemaining;
  bool isListedForSale;
  int? askingPriceM;

  MarketPlayer({
    required this.id,
    required this.name,
    required this.position,
    required this.age,
    required this.rating,
    required this.currentTeamId,
    required this.contractYearsRemaining,
    this.isListedForSale = false,
    this.askingPriceM,
  });
}

class TransferOffer {
  final String playerId;
  final String fromTeamId;
  final String toTeamId;
  final int offerPriceM;
  final TransferType type;
  String status; // 'pending', 'accepted', 'rejected'

  TransferOffer({
    required this.playerId,
    required this.fromTeamId,
    required this.toTeamId,
    required this.offerPriceM,
    required this.type,
    this.status = 'pending',
  });
}

class MockMarketEngine {
  final List<MarketPlayer> _market = [];
  final List<TransferOffer> _offers = [];
  TransferWindow transferWindow = TransferWindow.open;

  List<MarketPlayer> get availablePlayers => List.unmodifiable(_market);
  List<TransferOffer> get allOffers => List.unmodifiable(_offers);
  List<TransferOffer> get pendingOffers =>
      _offers.where((o) => o.status == 'pending').toList();

  void addPlayerToMarket(MarketPlayer player) {
    if (_market.any((p) => p.id == player.id)) {
      throw Exception('Jugador ya está en el mercado');
    }
    player.isListedForSale = true;
    _market.add(player);
  }

  void removePlayerFromMarket(String playerId) {
    final idx = _market.indexWhere((p) => p.id == playerId);
    if (idx == -1) throw Exception('Jugador no encontrado en mercado');
    _market[idx].isListedForSale = false;
    _market.removeAt(idx);
  }

  // ── Player valuation ──────────────────────────────────────────────────

  /// Calcula la valoración de mercado en millones
  /// Fórmula: (rating^2 / 100) * factor_edad
  int calculatePlayerValue(MarketPlayer player) {
    // Rating base: 60-99
    final ratingFactor = (player.rating * player.rating) / 100.0;

    // Factor edad: jugadores jóvenes (< 23) valen más, veteranos (> 32) valen menos
    double ageFactor;
    if (player.age <= 22) {
      ageFactor = 1.5; // Joven con proyección
    } else if (player.age <= 27) {
      ageFactor = 1.2; // Mejor época
    } else if (player.age <= 30) {
      ageFactor = 1.0; // Maduro
    } else if (player.age <= 33) {
      ageFactor = 0.7; // Bajando
    } else {
      ageFactor = 0.4; // Veterano
    }

    // Factor contrato: sin contrato valdría menos
    final contractFactor = player.contractYearsRemaining >= 2 ? 1.0 : 0.7;

    return (ratingFactor * ageFactor * contractFactor).round();
  }

  // ── Transfer offers ────────────────────────────────────────────────────

  TransferOffer makeOffer({
    required String playerId,
    required String fromTeamId,
    required String toTeamId,
    required int offerPriceM,
    required int buyerBudgetM,
    TransferType type = TransferType.permanent,
  }) {
    if (transferWindow == TransferWindow.closed) {
      throw Exception('Mercado cerrado: no se pueden hacer ofertas');
    }
    if (offerPriceM > buyerBudgetM) {
      throw Exception(
        'Fondos insuficientes: oferta ${offerPriceM}M supera presupuesto ${buyerBudgetM}M',
      );
    }
    if (offerPriceM <= 0) {
      throw Exception('La oferta debe ser mayor que 0');
    }
    final offer = TransferOffer(
      playerId: playerId,
      fromTeamId: fromTeamId,
      toTeamId: toTeamId,
      offerPriceM: offerPriceM,
      type: type,
    );
    _offers.add(offer);
    return offer;
  }

  bool acceptOffer(String playerId, {required int minAcceptablePrice}) {
    final offer = _offers.firstWhere(
      (o) => o.playerId == playerId && o.status == 'pending',
      orElse: () => throw Exception('Oferta no encontrada'),
    );
    if (offer.offerPriceM >= minAcceptablePrice) {
      offer.status = 'accepted';
      _market.removeWhere((p) => p.id == playerId);
      return true;
    } else {
      offer.status = 'rejected';
      return false;
    }
  }

  List<MarketPlayer> searchByPosition(String position) =>
      _market.where((p) => p.position == position).toList();

  List<MarketPlayer> searchByMaxPrice(int maxPriceM) {
    return _market
        .where((p) => p.askingPriceM != null && p.askingPriceM! <= maxPriceM)
        .toList();
  }

  List<MarketPlayer> getAffordablePlayers(int budgetM) {
    return _market.where((p) => calculatePlayerValue(p) <= budgetM).toList();
  }
}

// ─────────────────────────────────────────────────────────────────────────────

MarketPlayer _player({
  required String id,
  required String position,
  required int age,
  required int rating,
  int contractYearsRemaining = 3,
  int? askingPriceM,
}) => MarketPlayer(
  id: id,
  name: 'Player $id',
  position: position,
  age: age,
  rating: rating,
  currentTeamId: 'other_team',
  contractYearsRemaining: contractYearsRemaining,
  askingPriceM: askingPriceM,
);

void main() {
  late MockMarketEngine engine;
  setUp(() => engine = MockMarketEngine());

  group('MarketEngine - Valoración de Jugadores', () {
    test('CRÍTICO: Jugador joven de alto rating vale más', () {
      final youngStar = _player(id: 'a', position: 'FW', age: 20, rating: 85);
      final oldStar = _player(id: 'b', position: 'FW', age: 35, rating: 85);
      expect(
        engine.calculatePlayerValue(youngStar),
        greaterThan(engine.calculatePlayerValue(oldStar)),
      );
      print(
        '✅ Joven 20a: ${engine.calculatePlayerValue(youngStar)}M  Veterano 35a: ${engine.calculatePlayerValue(oldStar)}M',
      );
    });

    test('CRÍTICO: Mayor rating = mayor valor (misma edad)', () {
      final rating80 = _player(id: 'a', position: 'MF', age: 25, rating: 80);
      final rating90 = _player(id: 'b', position: 'MF', age: 25, rating: 90);
      expect(
        engine.calculatePlayerValue(rating90),
        greaterThan(engine.calculatePlayerValue(rating80)),
      );
      print(
        '✅ Rating 80 = ${engine.calculatePlayerValue(rating80)}M  Rating 90 = ${engine.calculatePlayerValue(rating90)}M',
      );
    });

    test('Factor edad: joven < 23 vale 1.5x, prime < 27 vale 1.2x', () {
      final young = _player(id: 'y', position: 'DF', age: 21, rating: 75);
      final prime = _player(id: 'p', position: 'DF', age: 25, rating: 75);
      final mature = _player(id: 'm', position: 'DF', age: 29, rating: 75);
      final vy = engine.calculatePlayerValue(young);
      final vp = engine.calculatePlayerValue(prime);
      final vm = engine.calculatePlayerValue(mature);
      expect(vy, greaterThan(vp));
      expect(vp, greaterThan(vm));
      print('✅ Valor por edad: joven=${vy}M  prime=${vp}M  maduro=${vm}M');
    });

    test('Jugador con contrato escaso vale menos', () {
      final goodContract = _player(
        id: 'a',
        position: 'FW',
        age: 25,
        rating: 80,
        contractYearsRemaining: 3,
      );
      final expiring = _player(
        id: 'b',
        position: 'FW',
        age: 25,
        rating: 80,
        contractYearsRemaining: 1,
      );
      expect(
        engine.calculatePlayerValue(expiring),
        lessThan(engine.calculatePlayerValue(goodContract)),
      );
      print(
        '✅ Buen contrato: ${engine.calculatePlayerValue(goodContract)}M  Expirando: ${engine.calculatePlayerValue(expiring)}M',
      );
    });

    test('Valoración siempre es positiva', () {
      final lowEnd = _player(id: 'low', position: 'GK', age: 36, rating: 60);
      expect(engine.calculatePlayerValue(lowEnd), greaterThan(0));
      print('✅ Valoración mínima: ${engine.calculatePlayerValue(lowEnd)}M');
    });
  });

  group('MarketEngine - Mercado de Fichajes', () {
    test('CRÍTICO: Añadir jugador al mercado funciona', () {
      final p = _player(id: 'p1', position: 'FW', age: 25, rating: 80);
      engine.addPlayerToMarket(p);
      expect(engine.availablePlayers.length, equals(1));
      expect(engine.availablePlayers.first.isListedForSale, isTrue);
      print('✅ Jugador en mercado: ${engine.availablePlayers.length}');
    });

    test('No se puede añadir el mismo jugador dos veces', () {
      final p = _player(id: 'dup', position: 'MF', age: 24, rating: 75);
      engine.addPlayerToMarket(p);
      expect(() => engine.addPlayerToMarket(p), throwsException);
      print('✅ Excepción por jugador duplicado en mercado');
    });

    test('Retirar jugador del mercado', () {
      final p = _player(id: 'p2', position: 'DF', age: 28, rating: 72);
      engine.addPlayerToMarket(p);
      engine.removePlayerFromMarket('p2');
      expect(engine.availablePlayers.isEmpty, isTrue);
      print('✅ Jugador retirado del mercado');
    });

    test('searchByPosition filtra correctamente', () {
      engine.addPlayerToMarket(
        _player(id: 'fw1', position: 'FW', age: 24, rating: 78),
      );
      engine.addPlayerToMarket(
        _player(id: 'mf1', position: 'MF', age: 26, rating: 74),
      );
      engine.addPlayerToMarket(
        _player(id: 'mf2', position: 'MF', age: 23, rating: 80),
      );
      final midfielders = engine.searchByPosition('MF');
      expect(midfielders.length, equals(2));
      expect(midfielders.every((p) => p.position == 'MF'), isTrue);
      print('✅ Búsqueda MF: ${midfielders.length} resultados');
    });

    test('getAffordablePlayers dentro del presupuesto', () {
      engine.addPlayerToMarket(
        _player(id: 'cheap', position: 'DF', age: 32, rating: 68),
      ); // valor ~30M
      engine.addPlayerToMarket(
        _player(id: 'expensive', position: 'FW', age: 22, rating: 92),
      ); // valor ~128M
      final budget20 = engine.getAffordablePlayers(40);
      expect(budget20.any((p) => p.id == 'cheap'), isTrue);
      expect(budget20.any((p) => p.id == 'expensive'), isFalse);
      print(
        '✅ Asequibles con presupuesto 40M: ${budget20.map((p) => p.id).toList()}',
      );
    });
  });

  group('MarketEngine - Ofertas de Traspaso', () {
    setUp(() {
      engine.addPlayerToMarket(
        _player(id: 'target', position: 'FW', age: 24, rating: 82),
      );
    });

    test('CRÍTICO: Oferta válida se añade a la lista', () {
      final offer = engine.makeOffer(
        playerId: 'target',
        fromTeamId: 'seller',
        toTeamId: 'buyer',
        offerPriceM: 50,
        buyerBudgetM: 100,
      );
      expect(offer.status, equals('pending'));
      expect(engine.pendingOffers.length, equals(1));
      print('✅ Oferta de 50M creada y pendiente');
    });

    test('CRÍTICO: Oferta que supera presupuesto lanza excepción', () {
      expect(
        () => engine.makeOffer(
          playerId: 'target',
          fromTeamId: 'seller',
          toTeamId: 'buyer',
          offerPriceM: 200,
          buyerBudgetM: 50, // no alcanza
        ),
        throwsException,
      );
      print('✅ Excepción por fondos insuficientes');
    });

    test('Oferta de 0M lanza excepción', () {
      expect(
        () => engine.makeOffer(
          playerId: 'target',
          fromTeamId: 'seller',
          toTeamId: 'buyer',
          offerPriceM: 0,
          buyerBudgetM: 100,
        ),
        throwsException,
      );
      print('✅ Excepción por oferta de 0M');
    });

    test('Oferta cuando el mercado está cerrado lanza excepción', () {
      engine.transferWindow = TransferWindow.closed;
      expect(
        () => engine.makeOffer(
          playerId: 'target',
          fromTeamId: 'seller',
          toTeamId: 'buyer',
          offerPriceM: 50,
          buyerBudgetM: 100,
        ),
        throwsException,
      );
      print('✅ Excepción por mercado cerrado');
    });

    test('acceptOffer acepta si la oferta supera el precio mínimo', () {
      engine.makeOffer(
        playerId: 'target',
        fromTeamId: 'seller',
        toTeamId: 'buyer',
        offerPriceM: 70,
        buyerBudgetM: 100,
      );
      final accepted = engine.acceptOffer('target', minAcceptablePrice: 60);
      expect(accepted, isTrue);
      expect(engine.pendingOffers.isEmpty, isTrue);
      expect(engine.availablePlayers.any((p) => p.id == 'target'), isFalse);
      print('✅ Oferta de 70M aceptada (mínimo era 60M)');
    });

    test('acceptOffer rechaza si la oferta está por debajo del mínimo', () {
      engine.makeOffer(
        playerId: 'target',
        fromTeamId: 'seller',
        toTeamId: 'buyer',
        offerPriceM: 30,
        buyerBudgetM: 100,
      );
      final accepted = engine.acceptOffer('target', minAcceptablePrice: 50);
      expect(accepted, isFalse);
      // Jugador sigue en mercado
      expect(engine.availablePlayers.any((p) => p.id == 'target'), isTrue);
      print('✅ Oferta de 30M rechazada (mínimo era 50M)');
    });
  });
}
