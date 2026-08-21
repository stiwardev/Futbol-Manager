import 'package:flutter/material.dart';

/// Modelo de Equipo con información completa
class Team {
  final String id;
  final String name;
  final String shortName;
  final String logoPath;
  final String stadium;
  final Color primaryColor;
  final Color secondaryColor;
  final String country;
  final String division; // 'primera' o 'segunda'

  const Team({
    required this.id,
    required this.name,
    required this.shortName,
    required this.logoPath,
    required this.stadium,
    required this.primaryColor,
    required this.secondaryColor,
    required this.country,
    required this.division,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'shortName': shortName,
    'logoPath': logoPath,
    'stadium': stadium,
    'primaryColor': primaryColor.toARGB32(),
    'secondaryColor': secondaryColor.toARGB32(),
    'country': country,
    'division': division,
  };

  factory Team.fromJson(Map<String, dynamic> json) => Team(
    id: json['id'] as String,
    name: json['name'] as String,
    shortName: json['shortName'] as String,
    logoPath: json['logoPath'] as String,
    stadium: json['stadium'] as String,
    primaryColor: Color(json['primaryColor'] as int),
    secondaryColor: Color(json['secondaryColor'] as int),
    country: json['country'] as String,
    division: json['division'] as String,
  );
}

/// Modelo de País
class Country {
  final String id;
  final String name;
  final String flagPath;
  final Color primaryColor;

  const Country({
    required this.id,
    required this.name,
    required this.flagPath,
    required this.primaryColor,
  });
}

/// Países disponibles
class Countries {
  static final List<Country> all = [
    Country(
      id: 'england',
      name: 'Inglaterra',
      flagPath: 'assets/images/flags/england.png',
      primaryColor: const Color(0xFFFFFFFF),
    ),
    Country(
      id: 'spain',
      name: 'España',
      flagPath: 'assets/images/flags/spain.png',
      primaryColor: const Color(0xFFC60B1E),
    ),
    Country(
      id: 'germany',
      name: 'Alemania',
      flagPath: 'assets/images/flags/germany.png',
      primaryColor: const Color(0xFF000000),
    ),
    Country(
      id: 'italy',
      name: 'Italia',
      flagPath: 'assets/images/flags/italy.png',
      primaryColor: const Color(0xFF009246),
    ),
    Country(
      id: 'france',
      name: 'Francia',
      flagPath: 'assets/images/flags/france.png',
      primaryColor: const Color(0xFF0055A4),
    ),
  ];

  static Country? getById(String id) {
    try {
      return all.firstWhere((country) => country.id == id);
    } catch (e) {
      return null;
    }
  }
}

/// Equipos organizados por país
class Teams {
  // INGLATERRA - Primera División (Premier League)
  static final _englandPrimera = [
    Team(
      id: 'newcastle',
      name: 'Newcastle United',
      shortName: 'NEW',
      logoPath: 'assets/images/teams/newcastle.png',
      stadium: 'St James\' Park',
      primaryColor: const Color(0xFF241F20),
      secondaryColor: const Color(0xFFFFFFFF),
      country: 'england',
      division: 'primera',
    ),
    Team(
      id: 'arsenal',
      name: 'Arsenal',
      shortName: 'ARS',
      logoPath: 'assets/images/teams/arsenal.png',
      stadium: 'Emirates Stadium',
      primaryColor: const Color(0xFFEF0107),
      secondaryColor: const Color(0xFFFFFFFF),
      country: 'england',
      division: 'primera',
    ),
    Team(
      id: 'man_city',
      name: 'Manchester City',
      shortName: 'MCI',
      logoPath: 'assets/images/teams/man_city.png',
      stadium: 'Etihad Stadium',
      primaryColor: const Color(0xFF6CABDD),
      secondaryColor: const Color(0xFF1C2C5B),
      country: 'england',
      division: 'primera',
    ),
    Team(
      id: 'liverpool',
      name: 'Liverpool',
      shortName: 'LIV',
      logoPath: 'assets/images/teams/liverpool.png',
      stadium: 'Anfield',
      primaryColor: const Color(0xFFC8102E),
      secondaryColor: const Color(0xFF00B2A9),
      country: 'england',
      division: 'primera',
    ),
    Team(
      id: 'chelsea',
      name: 'Chelsea',
      shortName: 'CHE',
      logoPath: 'assets/images/teams/chelsea.png',
      stadium: 'Stamford Bridge',
      primaryColor: const Color(0xFF034694),
      secondaryColor: const Color(0xFFFFFFFF),
      country: 'england',
      division: 'primera',
    ),
    Team(
      id: 'man_utd',
      name: 'Manchester United',
      shortName: 'MUN',
      logoPath: 'assets/images/teams/man_utd.png',
      stadium: 'Old Trafford',
      primaryColor: const Color(0xFFDA291C),
      secondaryColor: const Color(0xFFFFE500),
      country: 'england',
      division: 'primera',
    ),
  ];

  // INGLATERRA - Segunda División (Championship)
  static final _englandSegunda = [
    Team(
      id: 'leeds',
      name: 'Leeds United',
      shortName: 'LEE',
      logoPath: 'assets/images/teams/leeds.png',
      stadium: 'Elland Road',
      primaryColor: const Color(0xFFFFCD00),
      secondaryColor: const Color(0xFF1D428A),
      country: 'england',
      division: 'segunda',
    ),
    Team(
      id: 'southampton',
      name: 'Southampton',
      shortName: 'SOU',
      logoPath: 'assets/images/teams/southampton.png',
      stadium: 'St Mary\'s Stadium',
      primaryColor: const Color(0xFFD71920),
      secondaryColor: const Color(0xFF130C0E),
      country: 'england',
      division: 'segunda',
    ),
  ];

  // ESPAÑA - Primera División (La Liga)
  static final _spainPrimera = [
    Team(
      id: 'real_madrid',
      name: 'Real Madrid',
      shortName: 'RMA',
      logoPath: 'assets/images/teams/real_madrid.png',
      stadium: 'Santiago Bernabéu',
      primaryColor: const Color(0xFFFFFFFF),
      secondaryColor: const Color(0xFFFBBE00),
      country: 'spain',
      division: 'primera',
    ),
    Team(
      id: 'barcelona',
      name: 'FC Barcelona',
      shortName: 'BAR',
      logoPath: 'assets/images/teams/barcelona.png',
      stadium: 'Camp Nou',
      primaryColor: const Color(0xFF004D98),
      secondaryColor: const Color(0xFFA50044),
      country: 'spain',
      division: 'primera',
    ),
    Team(
      id: 'atletico',
      name: 'Atlético Madrid',
      shortName: 'ATM',
      logoPath: 'assets/images/teams/atletico.png',
      stadium: 'Cívitas Metropolitano',
      primaryColor: const Color(0xFFCE3524),
      secondaryColor: const Color(0xFF1C2C5B),
      country: 'spain',
      division: 'primera',
    ),
  ];

  // ESPAÑA - Segunda División
  static final _spainSegunda = [
    Team(
      id: 'real_zaragoza',
      name: 'Real Zaragoza',
      shortName: 'ZAR',
      logoPath: 'assets/images/teams/zaragoza.png',
      stadium: 'La Romareda',
      primaryColor: const Color(0xFF0066CC),
      secondaryColor: const Color(0xFFFFFFFF),
      country: 'spain',
      division: 'segunda',
    ),
  ];

  // ALEMANIA - Primera División (Bundesliga)
  static final _germanyPrimera = [
    Team(
      id: 'bayern',
      name: 'Bayern München',
      shortName: 'BAY',
      logoPath: 'assets/images/teams/bayern.png',
      stadium: 'Allianz Arena',
      primaryColor: const Color(0xFFDC052D),
      secondaryColor: const Color(0xFF0066B2),
      country: 'germany',
      division: 'primera',
    ),
    Team(
      id: 'dortmund',
      name: 'Borussia Dortmund',
      shortName: 'DOR',
      logoPath: 'assets/images/teams/dortmund.png',
      stadium: 'Signal Iduna Park',
      primaryColor: const Color(0xFFFDE100),
      secondaryColor: const Color(0xFF000000),
      country: 'germany',
      division: 'primera',
    ),
  ];

  // ALEMANIA - Segunda División
  static final _germanySegunda = [
    Team(
      id: 'hamburg',
      name: 'Hamburger SV',
      shortName: 'HSV',
      logoPath: 'assets/images/teams/hamburg.png',
      stadium: 'Volksparkstadion',
      primaryColor: const Color(0xFF003087),
      secondaryColor: const Color(0xFFFFFFFF),
      country: 'germany',
      division: 'segunda',
    ),
  ];

  // ITALIA - Primera División (Serie A)
  static final _italyPrimera = [
    Team(
      id: 'juventus',
      name: 'Juventus',
      shortName: 'JUV',
      logoPath: 'assets/images/teams/juventus.png',
      stadium: 'Allianz Stadium',
      primaryColor: const Color(0xFF000000),
      secondaryColor: const Color(0xFFFFFFFF),
      country: 'italy',
      division: 'primera',
    ),
    Team(
      id: 'inter',
      name: 'Inter Milan',
      shortName: 'INT',
      logoPath: 'assets/images/teams/inter.png',
      stadium: 'San Siro',
      primaryColor: const Color(0xFF0068A8),
      secondaryColor: const Color(0xFF000000),
      country: 'italy',
      division: 'primera',
    ),
    Team(
      id: 'ac_milan',
      name: 'AC Milan',
      shortName: 'MIL',
      logoPath: 'assets/images/teams/ac_milan.png',
      stadium: 'San Siro',
      primaryColor: const Color(0xFFFB090B),
      secondaryColor: const Color(0xFF000000),
      country: 'italy',
      division: 'primera',
    ),
  ];

  // ITALIA - Segunda División
  static final _italySegunda = [
    Team(
      id: 'palermo',
      name: 'Palermo',
      shortName: 'PAL',
      logoPath: 'assets/images/teams/palermo.png',
      stadium: 'Stadio Renzo Barbera',
      primaryColor: const Color(0xFFE72F8D),
      secondaryColor: const Color(0xFF000000),
      country: 'italy',
      division: 'segunda',
    ),
  ];

  // FRANCIA - Primera División (Ligue 1)
  static final _francePrimera = [
    Team(
      id: 'psg',
      name: 'Paris Saint-Germain',
      shortName: 'PSG',
      logoPath: 'assets/images/teams/psg.png',
      stadium: 'Parc des Princes',
      primaryColor: const Color(0xFF004170),
      secondaryColor: const Color(0xFFDA020E),
      country: 'france',
      division: 'primera',
    ),
    Team(
      id: 'marseille',
      name: 'Olympique Marseille',
      shortName: 'MAR',
      logoPath: 'assets/images/teams/marseille.png',
      stadium: 'Stade Vélodrome',
      primaryColor: const Color(0xFF2BB5EB),
      secondaryColor: const Color(0xFFFFFFFF),
      country: 'france',
      division: 'primera',
    ),
  ];

  // FRANCIA - Segunda División
  static final _franceSegunda = [
    Team(
      id: 'bordeaux',
      name: 'Bordeaux',
      shortName: 'BOR',
      logoPath: 'assets/images/teams/bordeaux.png',
      stadium: 'Matmut Atlantique',
      primaryColor: const Color(0xFF00285E),
      secondaryColor: const Color(0xFFFFFFFF),
      country: 'france',
      division: 'segunda',
    ),
  ];

  /// Obtener todos los equipos
  static List<Team> get all => [
    ..._englandPrimera,
    ..._englandSegunda,
    ..._spainPrimera,
    ..._spainSegunda,
    ..._germanyPrimera,
    ..._germanySegunda,
    ..._italyPrimera,
    ..._italySegunda,
    ..._francePrimera,
    ..._franceSegunda,
  ];

  /// Obtener equipos por país
  static List<Team> getByCountry(String countryId) {
    return all.where((team) => team.country == countryId).toList();
  }

  /// Obtener equipos por país y división
  static List<Team> getByCountryAndDivision(String countryId, String division) {
    return all
        .where((team) => team.country == countryId && team.division == division)
        .toList();
  }

  /// Obtener equipo por ID
  static Team? getById(String id) {
    try {
      return all.firstWhere((team) => team.id == id);
    } catch (e) {
      return null;
    }
  }
}

// Mantener compatibilidad con código existente
class PremierLeagueTeams {
  static List<Team> get all => Teams.getByCountry('england');

  static Team? getById(String id) => Teams.getById(id);
}
