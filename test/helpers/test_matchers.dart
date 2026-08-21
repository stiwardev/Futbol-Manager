/// Matchers personalizados para hacer los tests más legibles y descriptivos
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_manager/core/engine/models/match_result.dart';
import 'package:futbol_manager/core/engine/models/match_event.dart';

/// Matcher para verificar que un resultado de partido es válido
Matcher isValidMatchResult() => _IsValidMatchResult();

class _IsValidMatchResult extends Matcher {
  @override
  bool matches(dynamic item, Map matchState) {
    if (item is! MatchResult) return false;

    final result = item;
    final errors = <String>[];

    // Validar scores
    if (result.homeScore < 0) {
      errors.add('homeScore es negativo: ${result.homeScore}');
    }
    if (result.awayScore < 0) {
      errors.add('awayScore es negativo: ${result.awayScore}');
    }

    // Validar posesión
    if (result.homePossession < 0 || result.homePossession > 100) {
      errors.add('homePossession fuera de rango: ${result.homePossession}');
    }
    if (result.awayPossession < 0 || result.awayPossession > 100) {
      errors.add('awayPossession fuera de rango: ${result.awayPossession}');
    }

    final totalPossession = result.homePossession + result.awayPossession;
    if ((totalPossession - 100).abs() > 1) {
      errors.add('La posesión total no suma ~100%: $totalPossession');
    }

    // Validar tiros
    if (result.homeShots < 0) {
      errors.add('homeShots es negativo: ${result.homeShots}');
    }
    if (result.awayShots < 0) {
      errors.add('awayShots es negativo: ${result.awayShots}');
    }
    if (result.homeShotsOnTarget < 0) {
      errors.add('homeShotsOnTarget es negativo: ${result.homeShotsOnTarget}');
    }
    if (result.awayShotsOnTarget < 0) {
      errors.add('awayShotsOnTarget es negativo: ${result.awayShotsOnTarget}');
    }

    // Los tiros a puerta no pueden ser más que los tiros totales
    if (result.homeShotsOnTarget > result.homeShots) {
      errors.add(
        'homeShotsOnTarget (${result.homeShotsOnTarget}) '
        '> homeShots (${result.homeShots})',
      );
    }
    if (result.awayShotsOnTarget > result.awayShots) {
      errors.add(
        'awayShotsOnTarget (${result.awayShotsOnTarget}) '
        '> awayShots (${result.awayShots})',
      );
    }

    // Validar goles vs tiros a puerta
    if (result.homeScore > result.homeShotsOnTarget) {
      errors.add(
        'homeScore (${result.homeScore}) '
        '> homeShotsOnTarget (${result.homeShotsOnTarget})',
      );
    }
    if (result.awayScore > result.awayShotsOnTarget) {
      errors.add(
        'awayScore (${result.awayScore}) '
        '> awayShotsOnTarget (${result.awayShotsOnTarget})',
      );
    }

    // Validar IDs
    if (result.homeTeamId.isEmpty) {
      errors.add('homeTeamId está vacío');
    }
    if (result.awayTeamId.isEmpty) {
      errors.add('awayTeamId está vacío');
    }

    matchState['errors'] = errors;
    return errors.isEmpty;
  }

  @override
  Description describe(Description description) {
    return description.add('un MatchResult válido');
  }

  @override
  Description describeMismatch(
    dynamic item,
    Description mismatchDescription,
    Map matchState,
    bool verbose,
  ) {
    final errors = matchState['errors'] as List<String>?;
    if (errors != null && errors.isNotEmpty) {
      mismatchDescription.add('tiene errores:\n');
      for (final error in errors) {
        mismatchDescription.add('  - $error\n');
      }
    } else {
      mismatchDescription.add('no es un MatchResult');
    }
    return mismatchDescription;
  }
}

/// Matcher para verificar que un equipo ganó
Matcher teamWon(String teamId) => _TeamWon(teamId);

class _TeamWon extends Matcher {
  final String teamId;

  _TeamWon(this.teamId);

  @override
  bool matches(dynamic item, Map matchState) {
    if (item is! MatchResult) return false;

    final result = item;
    if (result.homeTeamId == teamId) {
      return result.homeScore > result.awayScore;
    } else if (result.awayTeamId == teamId) {
      return result.awayScore > result.homeScore;
    }
    return false;
  }

  @override
  Description describe(Description description) {
    return description.add('equipo $teamId ganó el partido');
  }

  @override
  Description describeMismatch(
    dynamic item,
    Description mismatchDescription,
    Map matchState,
    bool verbose,
  ) {
    if (item is MatchResult) {
      mismatchDescription.add(
        'resultado fue ${item.homeTeamId} ${item.homeScore}-${item.awayScore} ${item.awayTeamId}',
      );
    } else {
      mismatchDescription.add('no es un MatchResult');
    }
    return mismatchDescription;
  }
}

/// Matcher para verificar empate
Matcher matchIsDraw() => _MatchIsDraw();

class _MatchIsDraw extends Matcher {
  @override
  bool matches(dynamic item, Map matchState) {
    if (item is! MatchResult) return false;
    return item.homeScore == item.awayScore;
  }

  @override
  Description describe(Description description) {
    return description.add('el partido terminó en empate');
  }

  @override
  Description describeMismatch(
    dynamic item,
    Description mismatchDescription,
    Map matchState,
    bool verbose,
  ) {
    if (item is MatchResult) {
      mismatchDescription.add(
        'resultado fue ${item.homeScore}-${item.awayScore}',
      );
    } else {
      mismatchDescription.add('no es un MatchResult');
    }
    return mismatchDescription;
  }
}

/// Matcher para verificar score dentro de un rango razonable
Matcher hasReasonableScore() => _HasReasonableScore();

class _HasReasonableScore extends Matcher {
  @override
  bool matches(dynamic item, Map matchState) {
    if (item is! MatchResult) return false;

    final totalGoals = item.homeScore + item.awayScore;
    // Normalmente partidos tienen 0-8 goles, dejamos margen hasta 12
    return totalGoals >= 0 && totalGoals <= 12;
  }

  @override
  Description describe(Description description) {
    return description.add('tiene un marcador razonable (0-12 goles totales)');
  }

  @override
  Description describeMismatch(
    dynamic item,
    Description mismatchDescription,
    Map matchState,
    bool verbose,
  ) {
    if (item is MatchResult) {
      final total = item.homeScore + item.awayScore;
      mismatchDescription.add('total de goles es $total');
    }
    return mismatchDescription;
  }
}

/// Matcher para verificar diferencia de rating razonable
Matcher ratingInRange(int min, int max) => _RatingInRange(min, max);

class _RatingInRange extends Matcher {
  final int min;
  final int max;

  _RatingInRange(this.min, this.max);

  @override
  bool matches(dynamic item, Map matchState) {
    if (item is! int) return false;
    return item >= min && item <= max;
  }

  @override
  Description describe(Description description) {
    return description.add('rating entre $min y $max');
  }

  @override
  Description describeMismatch(
    dynamic item,
    Description mismatchDescription,
    Map matchState,
    bool verbose,
  ) {
    mismatchDescription.add('era $item');
    return mismatchDescription;
  }
}

/// Matcher para verificar eventos del partido
Matcher hasGoalEvents() => _HasGoalEvents();

class _HasGoalEvents extends Matcher {
  @override
  bool matches(dynamic item, Map matchState) {
    if (item is! MatchResult) return false;

    final totalGoals = item.homeScore + item.awayScore;
    final goalEvents = item.events
        .where((e) => e.type == EventType.goal)
        .length;

    matchState['expected'] = totalGoals;
    matchState['actual'] = goalEvents;

    return goalEvents == totalGoals;
  }

  @override
  Description describe(Description description) {
    return description.add(
      'tiene eventos de gol que coinciden con el marcador',
    );
  }

  @override
  Description describeMismatch(
    dynamic item,
    Description mismatchDescription,
    Map matchState,
    bool verbose,
  ) {
    if (item is MatchResult) {
      final expected = matchState['expected'];
      final actual = matchState['actual'];
      mismatchDescription.add(
        'esperaba $expected eventos de gol pero encontró $actual',
      );
    }
    return mismatchDescription;
  }
}

/// Extensions para hacer los tests más legibles
extension MatchResultTestExtensions on MatchResult {
  /// Retorna true si el equipo local ganó
  bool get homeTeamWon => homeScore > awayScore;

  /// Retorna true si el equipo visitante ganó
  bool get awayTeamWon => awayScore > homeScore;

  /// Retorna true si fue empate
  bool get isDraw => homeScore == awayScore;

  /// Total de goles en el partido
  int get totalGoals => homeScore + awayScore;

  /// Diferencia de goles
  int get goalDifference => (homeScore - awayScore).abs();

  /// Resumen del partido para debugging
  String get summary =>
      '$homeTeamId $homeScore-$awayScore $awayTeamId | '
      'Posesión: $homePossession%-$awayPossession% | '
      'Tiros: $homeShots-$awayShots';
}
