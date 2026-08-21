import 'package:flutter/material.dart';

enum PlayerPosition { delantero, medio, defensa, portero }

extension PlayerPositionExt on PlayerPosition {
  String get label {
    switch (this) {
      case PlayerPosition.delantero:
        return 'D';
      case PlayerPosition.medio:
        return 'M';
      case PlayerPosition.defensa:
        return 'DF';
      case PlayerPosition.portero:
        return 'PO';
    }
  }

  Color get color {
    switch (this) {
      case PlayerPosition.delantero:
        return const Color(0xFFEF4444); // red
      case PlayerPosition.medio:
        return const Color(0xFFF59E0B); // yellow
      case PlayerPosition.defensa:
        return const Color(0xFF3B82F6); // blue
      case PlayerPosition.portero:
        return const Color(0xFF10B981); // green
    }
  }
}

class PlayerSkillChip {
  final String label;
  final Color color;
  final Color bgColor;
  const PlayerSkillChip({
    required this.label,
    required this.color,
    required this.bgColor,
  });
}

class PlayerStats {
  final int speed;
  final int technique;
  final int physical;
  const PlayerStats({
    required this.speed,
    required this.technique,
    required this.physical,
  });
}

class Player {
  final String name;
  final String imagePath;
  final String nationality; // emoji flag
  final PlayerPosition position;
  final String positionDetail; // "Der", "Cen", "Def", etc.
  final int salary; // in k per week
  final int rating;
  final List<PlayerSkillChip> chips;
  final bool isFavourite;
  final bool isHot;
  final bool isInjured;
  final bool isYoungPlayer;
  final bool isGrayscale;
  final PlayerStats? expandedStats;

  const Player({
    required this.name,
    required this.imagePath,
    required this.nationality,
    required this.position,
    required this.positionDetail,
    required this.salary,
    required this.rating,
    this.chips = const [],
    this.isFavourite = false,
    this.isHot = false,
    this.isInjured = false,
    this.isYoungPlayer = false,
    this.isGrayscale = false,
    this.expandedStats,
  });

  Color get ratingColor {
    if (rating >= 85) return const Color(0xFF14B8A6); // teal-500
    if (rating >= 81) return const Color(0xFF0D9488); // teal-600
    if (rating >= 75) return const Color(0xFF0F766E); // teal-700
    if (rating >= 65) return const Color(0xFF6B7280); // gray-500
    return const Color(0xFF9CA3AF); // gray-400
  }
}

// ── Sample data ─────────────────────────────────────────────────

final List<Player> newcastlePlayers = [
  Player(
    name: 'Anthony Gordon',
    imagePath: '',
    nationality: '🏴󠁧󠁢󠁥󠁮󠁧󠁿',
    position: PlayerPosition.delantero,
    positionDetail: 'Der',
    salary: 138,
    rating: 81,
    isFavourite: true,
    chips: [
      PlayerSkillChip(
          label: 'Cab',
          color: const Color(0xFF1D4ED8),
          bgColor: const Color(0xFF1E3A8A)),
      PlayerSkillChip(
          label: 'JA',
          color: const Color(0xFF7C3AED),
          bgColor: const Color(0xFF4C1D95)),
    ],
    expandedStats: const PlayerStats(speed: 88, technique: 82, physical: 75),
  ),
  Player(
    name: 'Sandro Tonali',
    imagePath: '',
    nationality: '🇮🇹',
    position: PlayerPosition.medio,
    positionDetail: 'Cen',
    salary: 201,
    rating: 83,
    chips: [
      PlayerSkillChip(
          label: 'Ctrl',
          color: const Color(0xFF4338CA),
          bgColor: const Color(0xFF312E81)),
      PlayerSkillChip(
          label: 'Lid',
          color: const Color(0xFFDB2777),
          bgColor: const Color(0xFF831843)),
    ],
    expandedStats: const PlayerStats(speed: 72, technique: 85, physical: 80),
  ),
  Player(
    name: 'Joelinton',
    imagePath: '',
    nationality: '🇧🇷',
    position: PlayerPosition.medio,
    positionDetail: 'Def',
    salary: 36,
    rating: 78,
    isInjured: true,
    chips: [
      PlayerSkillChip(
          label: 'Fís',
          color: const Color(0xFF9CA3AF),
          bgColor: const Color(0xFF374151)),
    ],
    expandedStats: const PlayerStats(speed: 74, technique: 70, physical: 88),
  ),
  Player(
    name: 'Alexander Isak',
    imagePath: '',
    nationality: '🇸🇪',
    position: PlayerPosition.delantero,
    positionDetail: 'Cen',
    salary: 120,
    rating: 85,
    isHot: true,
    chips: [
      PlayerSkillChip(
          label: 'Rem',
          color: const Color(0xFFB91C1C),
          bgColor: const Color(0xFF7F1D1D)),
      PlayerSkillChip(
          label: 'Mov',
          color: const Color(0xFFC2410C),
          bgColor: const Color(0xFF7C2D12)),
    ],
    expandedStats: const PlayerStats(speed: 92, technique: 86, physical: 78),
  ),
  Player(
    name: 'Sven Botman',
    imagePath: '',
    nationality: '🇳🇱',
    position: PlayerPosition.defensa,
    positionDetail: 'Cen',
    salary: 95,
    rating: 82,
    chips: [
      PlayerSkillChip(
          label: 'Bloq',
          color: const Color(0xFF9CA3AF),
          bgColor: const Color(0xFF374151)),
    ],
    expandedStats: const PlayerStats(speed: 68, technique: 74, physical: 86),
  ),
  Player(
    name: 'Joe Willock',
    imagePath: '',
    nationality: '🏴󠁧󠁢󠁥󠁮󠁧󠁿',
    position: PlayerPosition.medio,
    positionDetail: 'Cen',
    salary: 39,
    rating: 66,
    chips: [
      PlayerSkillChip(
          label: 'Ant',
          color: const Color(0xFF1D4ED8),
          bgColor: const Color(0xFF1E3A8A)),
    ],
    expandedStats: const PlayerStats(speed: 76, technique: 65, physical: 72),
  ),
  Player(
    name: 'Seung-Soo Park',
    imagePath: '',
    nationality: '🇰🇷',
    position: PlayerPosition.delantero,
    positionDetail: 'Der',
    salary: 11,
    rating: 39,
    isGrayscale: true,
    chips: [
      PlayerSkillChip(
          label: 'Novato',
          color: const Color(0xFF9CA3AF),
          bgColor: const Color(0xFF374151)),
    ],
    expandedStats: const PlayerStats(speed: 62, technique: 55, physical: 60),
  ),
];
