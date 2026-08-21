import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_manager/core/market/transfer_bidding_engine.dart';
import 'package:futbol_manager/core/models/player_personality.dart';
import 'package:futbol_manager/core/history/world_history_service.dart';
import 'package:futbol_manager/core/scouting/scouting_service.dart';

void main() {
  group('Transfer Bidding Engine Tests', () {
    test('TeamBid initializes correctly', () {
      final bid = TeamBid(
        teamId: 'team_1',
        teamName: 'Test FC',
        currentBid: 10000000,
        maxBudget: 50000000,
        reputation: 75,
        withdrawn: false,
      );

      expect(bid.teamId, equals('team_1'));
      expect(bid.teamName, equals('Test FC'));
      expect(bid.currentBid, equals(10000000));
      expect(bid.maxBudget, equals(50000000));
      expect(bid.reputation, equals(75));
      expect(bid.withdrawn, isFalse);
    });

    test('BiddingResult calculates price increase correctly', () {
      final result = BiddingResult(
        winningTeamId: 'team_1',
        winningTeamName: 'Test FC',
        finalPrice: 15000000,
        initialPrice: 10000000,
        numRounds: 2,
        numCompetitors: 3,
      );

      expect(result.priceIncrease, equals(50.0)); // 50% increase
      expect(result.numRounds, equals(2));
      expect(result.numCompetitors, equals(3));
    });

    test('Transfer Bidding Engine constants are reasonable', () {
      expect(TransferBiddingEngine.maxBiddingRounds, equals(3));
      expect(TransferBiddingEngine.maxSpendingPerBid, equals(0.5));
    });
  });

  group('World History Service Tests', () {
    test('LeagueSeasonHistory toJson and fromJson work', () {
      final original = LeagueSeasonHistory(
        season: '2024/25',
        leagueId: 'league_1',
        championTeamId: 'team_1',
        championTeamName: 'Test FC',
        championPoints: 85,
        recordDate: DateTime(2025, 5, 15),
      );

      final json = original.toJson();
      final restored = LeagueSeasonHistory.fromJson(json);

      expect(restored.season, equals(original.season));
      expect(restored.leagueId, equals(original.leagueId));
      expect(restored.championTeamId, equals(original.championTeamId));
      expect(restored.championTeamName, equals(original.championTeamName));
      expect(restored.championPoints, equals(original.championPoints));
    });

    test('PlayerRecord toString works', () {
      final record = PlayerRecord(
        playerId: 'player_1',
        playerName: 'John Doe',
        value: 150,
        recordType: 'Goals',
      );

      expect(record.toString(), equals('John Doe: 150 Goals'));
    });

    test('TeamRecord toString works', () {
      final record = TeamRecord(
        teamId: 'team_1',
        teamName: 'Test FC',
        value: 5,
        recordType: 'Championships',
      );

      expect(record.toString(), equals('Test FC: 5 Championships'));
    });

    test('SeasonSummary toString works', () {
      final summary = SeasonSummary(
        season: '2024/25',
        leagueId: 'league_1',
        championTeamName: 'Test FC',
        championPoints: 85,
        topScorerName: 'John Doe',
        topScorerGoals: 28,
        totalMatches: 380,
        totalGoals: 1050,
      );

      final str = summary.toString();
      expect(str, contains('2024/25'));
      expect(str, contains('Test FC'));
      expect(str, contains('85 pts'));
      expect(str, contains('John Doe'));
      expect(str, contains('28 goals'));
    });

    test('Milestone toString works', () {
      final milestone = Milestone(
        playerId: 'player_1',
        playerName: 'John Doe',
        type: 'Goals',
        value: 100,
        description: 'John Doe reaches 100 career goals!',
      );

      expect(
        milestone.toString(),
        equals('John Doe reaches 100 career goals!'),
      );
    });

    test('Trophy data structure works', () {
      final trophy = Trophy(
        trophyName: 'Premier League',
        season: '2024/25',
        teamName: 'Test FC',
      );

      expect(trophy.trophyName, equals('Premier League'));
      expect(trophy.season, equals('2024/25'));
      expect(trophy.teamName, equals('Test FC'));
    });

    test('ClubHistory data structure works', () {
      final history = ClubHistory(
        teamName: 'Test FC',
        startSeason: '2020/21',
        endSeason: '2024/25',
        appearances: 150,
        goals: 45,
      );

      expect(history.teamName, equals('Test FC'));
      expect(history.startSeason, equals('2020/21'));
      expect(history.endSeason, equals('2024/25'));
      expect(history.appearances, equals(150));
      expect(history.goals, equals(45));
    });

    test('PlayerCareerHistory structure works', () {
      final careerHistory = PlayerCareerHistory(
        playerId: 'player_1',
        playerName: 'John Doe',
        totalGoals: 150,
        totalAssists: 65,
        totalAppearances: 300,
        yearsAtClub: 8,
        trophies: [
          Trophy(
            trophyName: 'League Title',
            season: '2023/24',
            teamName: 'Test FC',
          ),
        ],
        clubHistory: [
          ClubHistory(
            teamName: 'Test FC',
            startSeason: '2017/18',
            endSeason: '2024/25',
            appearances: 300,
            goals: 150,
          ),
        ],
      );

      expect(careerHistory.playerId, equals('player_1'));
      expect(careerHistory.totalGoals, equals(150));
      expect(careerHistory.totalAssists, equals(65));
      expect(careerHistory.trophies.length, equals(1));
      expect(careerHistory.clubHistory.length, equals(1));
    });

    test('LeagueRecords structure works', () {
      final records = LeagueRecords(
        leagueId: 'league_1',
        allTimeTopScorer: PlayerRecord(
          playerId: 'player_1',
          playerName: 'John Doe',
          value: 250,
          recordType: 'Goals',
        ),
        allTimeAppearanceLeader: PlayerRecord(
          playerId: 'player_2',
          playerName: 'Jane Smith',
          value: 500,
          recordType: 'Appearances',
        ),
        mostSuccessfulTeam: TeamRecord(
          teamId: 'team_1',
          teamName: 'Test FC',
          value: 10,
          recordType: 'Titles',
        ),
      );

      expect(records.leagueId, equals('league_1'));
      expect(records.allTimeTopScorer, isNotNull);
      expect(records.allTimeAppearanceLeader, isNotNull);
      expect(records.mostSuccessfulTeam, isNotNull);
    });
  });

  group('Scouting System Tests', () {
    test('ScoutReport structure is valid', () {
      final report = ScoutReport(
        playerId: 'player_1',
        playerName: 'John Doe',
        position: 'ST',
        age: 22,
        nationality: 'Spain',
        currentTeam: 'team_1',
        estimatedRating: 78,
        actualRating: 80,
        ratingAccuracy: 3,
        estimatedPotentialMin: 83,
        estimatedPotentialMax: 87,
        actualPotential: 85,
        estimatedMarketValue: 18000000,
        actualMarketValue: 20000000,
        injuryRisk: 'Low',
        personalityHints: ['Ambitious player'],
        strengths: ['Excellent pace', 'Clinical finisher'],
        weaknesses: ['Weak in the air'],
        recommendation: 'Excellent prospect - High potential for growth',
        scoutSkill: 75,
        reportDate: DateTime.now(),
      );

      expect(report.playerName, equals('John Doe'));
      expect(report.estimatedRating, equals(78));
      expect(report.actualRating, equals(80));
      expect(report.ratingAccuracy, equals(3));
      expect(report.personalityHints, isNotEmpty);
      expect(report.strengths.length, equals(2));
      expect(report.weaknesses.length, equals(1));
    });

    test('TeamScoutReport structure is valid', () {
      final report = TeamScoutReport(
        teamId: 'team_1',
        teamName: 'Test FC',
        estimatedAvgRating: 75,
        actualAvgRating: 76,
        squadSize: 23,
        keyPlayers: ['Player A', 'Player B', 'Player C'],
        squadDepth: {'GK': 2, 'DF': 8, 'MF': 8, 'FW': 5},
        teamStrengths: ['Fast team', 'Strong defense'],
        estimatedBudget: 50,
        reputation: 70,
        scoutSkill: 80,
        reportDate: DateTime.now(),
      );

      expect(report.teamName, equals('Test FC'));
      expect(report.estimatedAvgRating, equals(75));
      expect(report.squadSize, equals(23));
      expect(report.keyPlayers.length, equals(3));
      expect(report.squadDepth['GK'], equals(2));
      expect(report.teamStrengths, isNotEmpty);
    });

    test('ScoutReport toString works', () {
      final report = ScoutReport(
        playerId: 'player_1',
        playerName: 'John Doe',
        position: 'ST',
        age: 22,
        nationality: 'Spain',
        currentTeam: 'team_1',
        estimatedRating: 78,
        actualRating: 80,
        ratingAccuracy: 3,
        estimatedPotentialMin: 83,
        estimatedPotentialMax: 87,
        actualPotential: 85,
        estimatedMarketValue: 18000000,
        actualMarketValue: 20000000,
        injuryRisk: 'Low',
        personalityHints: [],
        strengths: [],
        weaknesses: [],
        recommendation: 'Good player',
        scoutSkill: 75,
        reportDate: DateTime.now(),
      );

      final str = report.toString();
      expect(str, contains('John Doe'));
      expect(str, contains('78'));
      expect(str, contains('83-87'));
    });

    test('TeamScoutReport toString works', () {
      final report = TeamScoutReport(
        teamId: 'team_1',
        teamName: 'Test FC',
        estimatedAvgRating: 75,
        actualAvgRating: 76,
        squadSize: 23,
        keyPlayers: [],
        squadDepth: {},
        teamStrengths: [],
        estimatedBudget: 50,
        reputation: 70,
        scoutSkill: 80,
        reportDate: DateTime.now(),
      );

      final str = report.toString();
      expect(str, contains('Test FC'));
      expect(str, contains('75'));
      expect(str, contains('23'));
    });
  });

  group('Integration Tests', () {
    test('Personality affects transfer acceptance', () {
      // Ambitious player
      final ambitious = PlayerPersonality(
        playerId: 'player_1',
        traits: [PersonalityTrait.ambitious],
        ambitionLevel: 90,
        loyaltyLevel: 40,
        professionalismLevel: 60,
        temperamentLevel: 50,
      );

      final modifier1 = ambitious.getTransferAcceptanceModifier(
        offeringSalary: 60000,
        currentSalary: 50000,
        offeringTeamReputation: 90,
        currentTeamReputation: 60,
      );

      // Loyal player
      final loyal = PlayerPersonality(
        playerId: 'player_2',
        traits: [PersonalityTrait.loyal],
        ambitionLevel: 40,
        loyaltyLevel: 90,
        professionalismLevel: 70,
        temperamentLevel: 50,
      );

      final modifier2 = loyal.getTransferAcceptanceModifier(
        offeringSalary: 60000,
        currentSalary: 50000,
        offeringTeamReputation: 90,
        currentTeamReputation: 60,
      );

      // Ambitious should be more likely to accept
      expect(modifier1, greaterThan(modifier2));
    });

    test('Morale affects performance consistently', () {
      final personalities = [
        PersonalityTrait.professional,
        PersonalityTrait.temperamental,
        PersonalityTrait.leader,
        PersonalityTrait.lazy,
      ];

      for (final trait in personalities) {
        final personality = PlayerPersonality(
          playerId: 'player_test',
          traits: [trait],
          ambitionLevel: 50,
          loyaltyLevel: 50,
          professionalismLevel: 50,
          temperamentLevel: 50,
        );

        // Test with different morale levels
        final lowMorale = personality.getPerformanceModifier(30);
        final medMorale = personality.getPerformanceModifier(70);
        final highMorale = personality.getPerformanceModifier(90);

        // All should be within valid range
        expect(lowMorale, greaterThanOrEqualTo(-0.05));
        expect(lowMorale, lessThanOrEqualTo(0.05));
        expect(medMorale, greaterThanOrEqualTo(-0.05));
        expect(medMorale, lessThanOrEqualTo(0.05));
        expect(highMorale, greaterThanOrEqualTo(-0.05));
        expect(highMorale, lessThanOrEqualTo(0.05));
      }
    });

    test('Team chemistry calculation is symmetric', () {
      final p1 = PlayerPersonality(
        playerId: 'player_1',
        traits: [PersonalityTrait.professional],
        ambitionLevel: 50,
        loyaltyLevel: 50,
        professionalismLevel: 80,
        temperamentLevel: 50,
      );

      final p2 = PlayerPersonality(
        playerId: 'player_2',
        traits: [PersonalityTrait.professional],
        ambitionLevel: 50,
        loyaltyLevel: 50,
        professionalismLevel: 85,
        temperamentLevel: 50,
      );

      // Chemistry should be the same both ways
      final chem1 = p1.getChemistryModifier(p2);
      final chem2 = p2.getChemistryModifier(p1);

      expect(chem1, equals(chem2));
    });
  });
}
