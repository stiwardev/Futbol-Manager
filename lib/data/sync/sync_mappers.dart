import 'package:drift/drift.dart' as drift;

import '../local/database.dart' as db;

/// SYNC-15: conversores puros entre filas locales y mapas para Firestore.
///
/// Estáticos y sin dependencia de Firebase para poder testearse con BD en
/// memoria: fila → mapa → companion debe reconstruir la misma entidad.
class SyncMappers {
  SyncMappers._();

  // ── Tactics ────────────────────────────────────────────────────────────────

  static Map<String, dynamic> tacticToMap(
    db.Tactic t,
    List<db.PlayerPosition> positions,
  ) {
    return {
      'id': t.id,
      'userId': t.userId,
      'name': t.name,
      'formation': t.formation,
      'mentalidad': t.mentalidad,
      'presion': t.presion,
      'ritmo': t.ritmo,
      'amplitud': t.amplitud,
      'isActive': t.isActive,
      'captainId': t.captainId,
      'setPieceTakers': t.setPieceTakers,
      'createdAt': t.createdAt.toIso8601String(),
      'updatedAt': t.updatedAt.toIso8601String(),
      // La alineación viaja embebida: ~11 entradas chicas, evita una
      // subcolección extra y garantiza que XI y táctica se restauran juntas.
      'positions': positions
          .map((p) => {
                'id': p.id,
                'tacticId': p.tacticId,
                'playerId': p.playerId,
                'positionX': p.positionX,
                'positionY': p.positionY,
                'customRole': p.customRole,
                'playerNumber': p.playerNumber,
                'createdAt': p.createdAt.toIso8601String(),
                'updatedAt': p.updatedAt.toIso8601String(),
              })
          .toList(),
    };
  }

  static db.TacticsCompanion tacticFromMap(
    Map<String, dynamic> m,
    String userId,
  ) {
    return db.TacticsCompanion(
      id: drift.Value(m['id'] as String),
      userId: drift.Value((m['userId'] as String?) ?? userId),
      name: drift.Value((m['name'] as String?) ?? 'Táctica'),
      formation: drift.Value((m['formation'] as String?) ?? '4-3-3'),
      mentalidad: drift.Value((m['mentalidad'] as String?) ?? 'equilibrada'),
      presion: drift.Value((m['presion'] as num?)?.toDouble() ?? 0.5),
      ritmo: drift.Value((m['ritmo'] as num?)?.toDouble() ?? 0.5),
      amplitud: drift.Value((m['amplitud'] as num?)?.toDouble() ?? 0.5),
      isActive: drift.Value((m['isActive'] as bool?) ?? false),
      captainId: _strOrNull(m['captainId']),
      setPieceTakers: _strOrNull(m['setPieceTakers']),
      isSynced: const drift.Value(true),
      createdAt: drift.Value(_date(m['createdAt']) ?? DateTime.now()),
      updatedAt: drift.Value(_date(m['updatedAt']) ?? DateTime.now()),
    );
  }

  static List<db.PlayerPositionsCompanion> positionsFromMap(
    Map<String, dynamic> tacticMap,
  ) {
    final raw = tacticMap['positions'];
    if (raw is! List) return const [];
    return raw.whereType<Map<dynamic, dynamic>>().map((p) {
      return db.PlayerPositionsCompanion(
        id: drift.Value(p['id'] as String),
        tacticId: drift.Value(p['tacticId'] as String),
        playerId: drift.Value(p['playerId'] as String),
        positionX: drift.Value((p['positionX'] as num?)?.toDouble() ?? 0.0),
        positionY: drift.Value((p['positionY'] as num?)?.toDouble() ?? 0.0),
        customRole: _strOptOrNull(p['customRole']),
        playerNumber: (p['playerNumber'] as num?) == null
            ? const drift.Value.absent()
            : drift.Value((p['playerNumber'] as num).toInt()),
        createdAt: drift.Value(_date(p['createdAt']) ?? DateTime.now()),
        updatedAt: drift.Value(_date(p['updatedAt']) ?? DateTime.now()),
      );
    }).toList();
  }

  // ── Facilities ─────────────────────────────────────────────────────────────

  static Map<String, dynamic> facilityToMap(db.Facility f) => {
        'id': f.id,
        'userId': f.userId,
        'facilityType': f.facilityType,
        'name': f.name,
        'level': f.level,
        'status': f.status,
        'capacity': f.capacity,
        'efficiency': f.efficiency,
        'upgradeCostMillions': f.upgradeCostMillions,
        'upgradeTimeRemaining': f.upgradeTimeRemaining,
        'nextLevelBenefit': f.nextLevelBenefit,
        'progressPct': f.progressPct,
        'progressLabel': f.progressLabel,
        'isSynced': true,
        'createdAt': f.createdAt.toIso8601String(),
        'updatedAt': f.updatedAt.toIso8601String(),
      };

  static db.FacilitiesCompanion facilityFromMap(
    Map<String, dynamic> m,
    String userId,
  ) {
    return db.FacilitiesCompanion(
      id: drift.Value(m['id'] as String),
      userId: drift.Value((m['userId'] as String?) ?? userId),
      facilityType: drift.Value((m['facilityType'] as String?) ?? 'training'),
      name: drift.Value((m['name'] as String?) ?? 'Instalación'),
      level: drift.Value((m['level'] as num?)?.toInt() ?? 1),
      status: drift.Value((m['status'] as String?) ?? 'active'),
      capacity: _intOrNull(m['capacity']),
      efficiency: (m['efficiency'] as num?) == null
          ? const drift.Value.absent()
          : drift.Value((m['efficiency'] as num).toDouble()),
      upgradeCostMillions: _intOrNull(m['upgradeCostMillions']),
      upgradeTimeRemaining: _intOrNull(m['upgradeTimeRemaining']),
      nextLevelBenefit: _strOptOrNull(m['nextLevelBenefit']),
      progressPct: _intOrNull(m['progressPct']),
      progressLabel: _strOptOrNull(m['progressLabel']),
      isSynced: const drift.Value(true),
      createdAt: drift.Value(_date(m['createdAt']) ?? DateTime.now()),
      updatedAt: drift.Value(_date(m['updatedAt']) ?? DateTime.now()),
    );
  }

  // ── Objectives ─────────────────────────────────────────────────────────────

  static Map<String, dynamic> objectiveToMap(db.Objective o) => {
        'id': o.id,
        'userId': o.userId,
        'objectiveType': o.objectiveType,
        'title': o.title,
        'description': o.description,
        'season': o.season,
        'status': o.status,
        'targetValue': o.targetValue,
        'currentValue': o.currentValue,
        'reward': o.reward,
        'deadline': o.deadline?.toIso8601String(),
        'priority': o.priority,
        'progressPct': o.progressPct,
        'rewardClaimed': o.rewardClaimed,
        'isSynced': true,
        'createdAt': o.createdAt.toIso8601String(),
        'updatedAt': o.updatedAt.toIso8601String(),
      };

  static db.ObjectivesCompanion objectiveFromMap(
    Map<String, dynamic> m,
    String userId,
  ) {
    final deadline = _date(m['deadline']);
    return db.ObjectivesCompanion(
      id: drift.Value(m['id'] as String),
      userId: drift.Value((m['userId'] as String?) ?? userId),
      objectiveType:
          drift.Value((m['objectiveType'] as String?) ?? 'league_position'),
      title: drift.Value((m['title'] as String?) ?? 'Objetivo'),
      description: _strOptOrNull(m['description']),
      season: _strOptOrNull(m['season']),
      status: drift.Value((m['status'] as String?) ?? 'active'),
      targetValue: _intOrNull(m['targetValue']),
      currentValue: _intOrNull(m['currentValue']),
      reward: _strOptOrNull(m['reward']),
      deadline: deadline == null
          ? const drift.Value.absent()
          : drift.Value(deadline),
      priority: drift.Value((m['priority'] as num?)?.toInt() ?? 0),
      progressPct: drift.Value((m['progressPct'] as num?)?.toDouble() ?? 0.0),
      rewardClaimed: drift.Value((m['rewardClaimed'] as bool?) ?? false),
      isSynced: const drift.Value(true),
      createdAt: drift.Value(_date(m['createdAt']) ?? DateTime.now()),
      updatedAt: drift.Value(_date(m['updatedAt']) ?? DateTime.now()),
    );
  }

  // ── Transactions ───────────────────────────────────────────────────────────

  static Map<String, dynamic> transactionToMap(db.Transaction t) => {
        'id': t.id,
        'userId': t.userId,
        'type': t.type,
        'category': t.category,
        'amount': t.amount,
        'description': t.description,
        'transactionDate': t.transactionDate.toIso8601String(),
        'relatedEntityId': t.relatedEntityId,
        'isSynced': true,
        'createdAt': t.createdAt.toIso8601String(),
      };

  static db.TransactionsCompanion transactionFromMap(
    Map<String, dynamic> m,
    String userId,
  ) {
    return db.TransactionsCompanion(
      id: drift.Value(m['id'] as String),
      userId: drift.Value((m['userId'] as String?) ?? userId),
      type: drift.Value((m['type'] as String?) ?? 'expense'),
      category: drift.Value((m['category'] as String?) ?? 'other'),
      amount: drift.Value((m['amount'] as num?)?.toDouble() ?? 0.0),
      description: _strOptOrNull(m['description']),
      transactionDate:
          drift.Value(_date(m['transactionDate']) ?? DateTime.now()),
      relatedEntityId: _strOptOrNull(m['relatedEntityId']),
      isSynced: const drift.Value(true),
      createdAt: drift.Value(_date(m['createdAt']) ?? DateTime.now()),
    );
  }

  // ── Helpers ────────────────────────────────────────────────────────────────

  static DateTime? _date(dynamic v) =>
      v is DateTime ? v : (v is String ? DateTime.tryParse(v) : null);

  static drift.Value<String?> _strOrNull(dynamic v) =>
      drift.Value(v is String ? v : null);

  static drift.Value<String?> _strOptOrNull(dynamic v) =>
      v == null ? const drift.Value.absent() : drift.Value(v as String);

  static drift.Value<int?> _intOrNull(dynamic v) =>
      v == null ? const drift.Value.absent() : drift.Value((v as num).toInt());
}
