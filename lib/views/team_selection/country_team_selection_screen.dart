import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'dart:convert';

import '../../models/models.dart';
import '../../core/theme/app_colors.dart';
import '../../core/ui/country_flag.dart';
import '../../core/logging/app_logger.dart';
import '../../main.dart';
import '../../data/data_manager.dart';
import '../../core/services/fixture_generator.dart';
import '../../core/services/career_setup_service.dart';
import '../../core/services/objectives_generator.dart';
import '../../core/services/news_generator_service.dart';

/// Pantalla de selección de equipo por país y división
class CountryTeamSelectionScreen extends StatefulWidget {
  const CountryTeamSelectionScreen({super.key});

  @override
  State<CountryTeamSelectionScreen> createState() =>
      _CountryTeamSelectionScreenState();
}

class _CountryTeamSelectionScreenState
    extends State<CountryTeamSelectionScreen> {
  Country? _selectedCountry;
  String _selectedDivision = 'primera'; // 'primera' o 'segunda'
  Team? _selectedTeam;

  // Datos cargados desde JSON
  Map<String, dynamic>? _primeraLeagueData;
  Map<String, dynamic>? _segundaLeagueData;
  bool _isLoadingTeams = false;

  /// FIX-AUDIT-C8: guard anti doble-tap en CONFIRMAR SELECCIÓN. Antes el
  /// hueco asíncrono entre el tap y la lectura de BD permitía un segundo tap;
  /// ambos flujos leían "sin partida" y ejecutaban en paralelo seedGlobalCareer,
  /// DELETE FROM facilities, initializeSeason y generateSeasonObjectives →
  /// equipos/jugadores/fixtures duplicados. Se marca SINCRÓNICAMENTE al inicio.
  bool _creatingCareer = false;
  String? _loadingError;

  // Mapeo de países a archivos JSON
  static const Map<String, Map<String, String>> _countryLeagueFiles = {
    'spain': {
      'primera': 'assets/seed_data/la_liga.json',
      'segunda': 'assets/seed_data/segunda_division.json',
    },
    'england': {
      'primera': 'assets/seed_data/premier_league.json',
      'segunda': 'assets/seed_data/championship.json',
    },
    'germany': {
      'primera': 'assets/seed_data/bundesliga.json',
      'segunda': 'assets/seed_data/2_bundesliga.json',
    },
    'italy': {
      'primera': 'assets/seed_data/serie_a.json',
      'segunda': 'assets/seed_data/serie_b.json',
    },
    'france': {
      'primera': 'assets/seed_data/ligue_1.json',
      'segunda': 'assets/seed_data/ligue_2.json',
    },
  };

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, result) async {
        // Si no hay equipo seleccionado, resetear session
        if (_selectedTeam == null && didPop) {
          FutbolManagerApp.of(context).signOut();
        }
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF0A0E21),
        body: SafeArea(
          child: Column(
            children: [
              _buildHeader(),
              Expanded(
                child: _selectedCountry == null
                    ? _buildCountrySelection()
                    : _buildTeamSelection(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Header con título y botón de confirmación
  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          Row(
            children: [
              if (_selectedCountry != null)
                IconButton(
                  icon: const Icon(Icons.arrow_back, color: Colors.white),
                  onPressed: () {
                    setState(() {
                      _selectedCountry = null;
                      _selectedTeam = null;
                    });
                  },
                ),
              const SizedBox(width: 8),
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.sports_soccer,
                  color: Colors.white,
                  size: 28,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _selectedCountry == null
                          ? 'ELIGE TU PAÍS'
                          : 'ELIGE TU EQUIPO',
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        height: 1,
                      ),
                    ),
                    _selectedCountry == null
                        ? Text(
                            'Selecciona tu liga favorita',
                            style: TextStyle(
                              fontSize: 14,
                              color: Colors.white.withValues(alpha: 0.6),
                            ),
                          )
                        : Row(
                            children: [
                              CountryFlag(
                                countryId: _selectedCountry!.id,
                                size: 22,
                                borderRadius: 3,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                _selectedCountry!.name,
                                style: TextStyle(
                                  fontSize: 14,
                                  color: Colors.white.withValues(alpha: 0.6),
                                ),
                              ),
                            ],
                          ),
                  ],
                ),
              ),
            ],
          ),
          if (_selectedTeam != null) ...[
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () async {
                  if (_selectedTeam == null) return;
                  // FIX-AUDIT-C8: bloquear re-entrada antes del primer await.
                  if (_creatingCareer) return;
                  _creatingCareer = true;

                  // Capturar referencias antes de los awaits
                  final dataManager = DataManagerProvider.of(context);
                  final navigator = Navigator.of(context);
                  final appState = FutbolManagerApp.of(context);

                  // C1-FIX (defensa extra): si ya existe una partida, avisar
                  // antes de sobrescribirla. El flujo normal ya reanuda desde
                  // la pantalla de inicio, pero nunca reseteamos en silencio.
                  try {
                    final existingGs = await dataManager.gameStateRepository
                        .getGameState();
                    if (!mounted) return;
                    if (existingGs != null &&
                        (existingGs.teamId?.isNotEmpty ?? false)) {
                      final startOver = await showDialog<bool>(
                        context: context,
                        builder: (d) => AlertDialog(
                          title: const Text('Ya tienes una partida'),
                          content: Text(
                            'Ya existe una partida con '
                            '${existingGs.teamName ?? 'tu equipo'} en la jornada '
                            '${existingGs.currentGameweek}. Empezar de nuevo la '
                            'sobrescribirá. ¿Continuar?',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(d, false),
                              child: const Text('Cancelar'),
                            ),
                            ElevatedButton(
                              onPressed: () => Navigator.pop(d, true),
                              child: const Text('Sobrescribir'),
                            ),
                          ],
                        ),
                      );
                      if (startOver != true || !mounted) {
                        _creatingCareer = false; // FIX-AUDIT-C8: permitir reintento
                        return;
                      }
                    }
                  } catch (e) {
                    // Si no se puede leer el estado, continuar (primer arranque)
                    AppLogger.info(
                      'country_team_selection: sin GameState legible '
                      '(primer arranque esperado): $e',
                    );
                  }
                  if (!mounted) {
                    _creatingCareer = false; // FIX-AUDIT-C8
                    return;
                  }

                  // Capturar el contexto del diálogo para cerrarlo de forma fiable
                  BuildContext? loadingDialogContext;

                  // Mostrar diálogo de inicialización
                  showDialog(
                    context: context,
                    barrierDismissible: false,
                    builder: (ctx) {
                      loadingDialogContext = ctx;
                      return PopScope(
                        canPop: false,
                        child: AlertDialog(
                          content: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              CircularProgressIndicator(
                                color: AppColors.primary,
                              ),
                              const SizedBox(height: 16),
                              const Text('Creando el mundo de juego...'),
                              const SizedBox(height: 8),
                              const Text(
                                'Esto puede tardar unos segundos',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  );

                  // Función helper para cerrar el diálogo de forma fiable
                  void closeLoadingDialog() {
                    try {
                      if (loadingDialogContext != null &&
                          Navigator.of(loadingDialogContext!).canPop()) {
                        Navigator.of(loadingDialogContext!).pop();
                      } else if (navigator.canPop()) {
                        navigator.pop();
                      }
                    } catch (e) {
                      // FIX-LOG: fallo al cerrar el diálogo de carga; no debe
                      // interrumpir el flujo, pero se rastrea para diagnóstico.
                      AppLogger.warning(
                        'country_team_selection: no se pudo cerrar diálogo '
                        'de carga: $e',
                      );
                    }
                    loadingDialogContext = null;
                  }

                  // EJECUTAR LA INICIALIZACIÓN DESPUÉS de que el diálogo se renderice
                  WidgetsBinding.instance.addPostFrameCallback((_) async {
                    if (!mounted) return;
                    try {
                      final overallSw = Stopwatch()..start();

                      // 1) Modo invitado: NO bloquear por red/Firebase Auth.
                      //    Usamos un userId local persistente (SharedPreferences).
                      final swGuest = Stopwatch()..start();
                      await dataManager.firebaseService.ensureGuestUserId();
                      swGuest.stop();

                      // 2. Actualizar estado de UI (solo si todavía no hay sesión)
                      if (!appState.hasSession) {
                        await appState.continueAsGuest();
                      }

                      // 3. CREAR TODOS LOS EQUIPOS/JUGADORES DE LA LIGA EN LA BD
                      //    (batch + transacción: muchísimo más rápido)

                      final leagueData = _selectedDivision == 'primera'
                          ? _primeraLeagueData
                          : _segundaLeagueData;

                      if (leagueData == null) {
                        throw Exception('No se encontraron datos de la liga');
                      }

                      final leagueInfo =
                          leagueData['league'] as Map<String, dynamic>;
                      final leagueId =
                          '${_selectedCountry!.id}_$_selectedDivision';

                      final localUserId =
                          dataManager.firebaseService.localUserId;
                      if (localUserId == null) {
                        throw Exception('No local user id available');
                      }

                      final swSeed = Stopwatch()..start();
                      final userTeamId =
                          await CareerSetupService.seedGlobalCareer(
                            database: dataManager.database,
                            userId: localUserId,
                            userLeagueId: leagueId,
                            userCountryId: _selectedCountry!.id,
                            selectedTeamName: _selectedTeam!.name,
                            mapPosition: _mapPosition,
                            mapPositionDetail: _mapPositionDetail,
                          );
                      swSeed.stop();

                      // FAC-FIX: nueva carrera = instalaciones nuevas. La
                      // tabla facilities es global por usuario (sin teamId),
                      // así que sin este reset las mejoras compradas en la
                      // carrera anterior se heredan gratis a la siguiente.
                      // Se ejecuta SOLO aquí (inicio de carrera), no en cada
                      // arranque de la app; club_screen/infrastructure_screen
                      // re-siembran a nivel 1 al detectar la tabla vacía.
                      await dataManager.database.customStatement(
                        'DELETE FROM facilities',
                      );

                      // 4. Guardar equipo del usuario (sin sync en inicialización)
                      await dataManager.userProfileRepository.saveUserProfile(
                        selectedTeamId: userTeamId,
                        triggerSync: false,
                      );

                      // 5. Inicializar temporada con fixtures

                      // 5.1 Asegurar que la competición exista (para la pantalla de competiciones)
                      await dataManager.competitionRepository.ensureCompetition(
                        id: leagueId,
                        name: leagueInfo['shortName'] as String,
                        type: 'league',
                        country: _selectedCountry!.name,
                        tier: _selectedDivision == 'primera' ? 1 : 2,
                        currentSeason: '2024/2025',
                        triggerSync: false,
                      );

                      final fixtureGenerator = FixtureGenerator(
                        teamRepository: dataManager.teamRepository,
                        matchRepository: dataManager.matchRepository,
                      );

                      final swInit = Stopwatch()..start();
                      final success = await dataManager.gameStateRepository
                          .initializeSeason(
                            teamId: userTeamId,
                            teamName: _selectedTeam!.name,
                            leagueId: leagueId,
                            leagueName: leagueInfo['shortName'] as String,
                            fixtureGenerator: fixtureGenerator,
                          );
                      swInit.stop();

                      // 6. Generar objetivos de temporada
                      final swObjectives = Stopwatch()..start();
                      final objectivesGen = ObjectivesGenerator(
                        objectivesRepo: dataManager.objectivesRepository,
                        gameStateRepo: dataManager.gameStateRepository,
                      );
                      await objectivesGen.generateSeasonObjectives(
                        _selectedTeam!.name,
                        '2024/2025',
                      );
                      swObjectives.stop();

                      // 7. Generar noticias de bienvenida

                      final newsGenerator = NewsGeneratorService(
                        dataManager: dataManager,
                      );
                      await newsGenerator.generateWelcomeNews(
                        _selectedTeam!.name,
                        leagueInfo['shortName'] as String,
                      );
                      overallSw.stop();

                      closeLoadingDialog(); // Cerrar loading de forma fiable

                      if (!success) {
                        // FIX-AUDIT-C8: liberar el guard para permitir reintentar
                        _creatingCareer = false;
                        // Mostrar error
                        if (!mounted) return;
                        showDialog(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: const Text('Error'),
                            content: const Text(
                              'No se pudo inicializar la temporada. Inténtalo de nuevo.',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(ctx),
                                child: const Text('OK'),
                              ),
                            ],
                          ),
                        );
                        return;
                      }

                      appState.setSelectedTeam(_selectedTeam!);

                      // NAV-DOUBLE-FIX: setSelectedTeam ya reconstruye la raíz
                      // con MainNavigationScreen como home (main.dart usa
                      // hasSession && hasTeamSelected). Antes TAMBIÉN se
                      // apilaba otro MainNavigationScreen con
                      // pushAndRemoveUntil → DOS instancias superpuestas:
                      // doble diálogo de bienvenida (tapar uno dejaba el otro
                      // idéntico debajo → "el botón no hace nada"), doble
                      // suscripción a GameState y doble prefetch. Basta con
                      // volver a la ruta raíz, que ya muestra la app.
                      if (!mounted) return;
                      navigator.popUntil((route) => route.isFirst);
                    } catch (e) {
                      debugPrint('❌ Error en inicialización: $e');
                      // FIX-AUDIT-C8: liberar el guard para permitir reintentar
                      _creatingCareer = false;
                      if (!mounted) return;
                      closeLoadingDialog(); // Cerrar loading de forma fiable

                      showDialog(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('Error'),
                          // FIX-AUDIT-VIS-3: mensaje amigable; el detalle
                          // técnico queda en el log (debugPrint de arriba).
                          content: const Text(
                            'No se pudo crear la carrera. Inténtalo de '
                            'nuevo; si persiste, reinicia la aplicación.',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx),
                              child: const Text('OK'),
                            ),
                          ],
                        ),
                      );
                    }
                  }); // Fin del Future.delayed
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(
                  'CONFIRMAR SELECCIÓN',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  // JSON DATA LOADING METHODS
  // ══════════════════════════════════════════════════════════════════════════

  /// Cargar datos de ligas desde JSON cuando se selecciona un país
  Future<void> _loadLeagueData(String countryId) async {
    if (!mounted) return;
    setState(() {
      _isLoadingTeams = true;
      _loadingError = null;
    });

    try {
      final files = _countryLeagueFiles[countryId];
      if (files == null) {
        throw Exception('No hay datos disponibles para este país: $countryId');
      }

      // Cargar primera división
      final primeraJson = await rootBundle.loadString(files['primera']!);
      final primeraDecoded = json.decode(primeraJson) as Map<String, dynamic>;
      final primeraTeams = primeraDecoded['teams'] as List<dynamic>?;
      debugPrint(
        '✅ ${files['primera']}: ${primeraTeams?.length ?? 0} equipos cargados',
      );

      // Cargar segunda división
      final segundaJson = await rootBundle.loadString(files['segunda']!);
      final segundaDecoded = json.decode(segundaJson) as Map<String, dynamic>;
      final segundaTeams = segundaDecoded['teams'] as List<dynamic>?;
      debugPrint(
        '✅ ${files['segunda']}: ${segundaTeams?.length ?? 0} equipos cargados',
      );

      if (!mounted) return;
      setState(() {
        _primeraLeagueData = primeraDecoded;
        _segundaLeagueData = segundaDecoded;
        _isLoadingTeams = false;
      });
    } catch (e, st) {
      debugPrint('❌ Error cargando datos de liga ($countryId): $e\n$st');
      if (!mounted) return;
      setState(() {
        _isLoadingTeams = false;
        _loadingError = 'Error al cargar equipos: $e';
      });
    }
  }

  // ══════════════════════════════════════════════════════════════════════════
  // UI BUILD METHODS
  // ══════════════════════════════════════════════════════════════════════════

  /// Vista de selección de país
  Widget _buildCountrySelection() {
    return GridView.builder(
      padding: const EdgeInsets.all(24),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 200,
        mainAxisSpacing: 16,
        crossAxisSpacing: 16,
        childAspectRatio: 1.2,
      ),
      itemCount: Countries.all.length,
      itemBuilder: (context, index) {
        final country = Countries.all[index];
        return _buildCountryCard(country);
      },
    );
  }

  /// Tarjeta de país
  Widget _buildCountryCard(Country country) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxHeight < 150;
        final avatarSize = compact ? 64.0 : 80.0;
        final spacing = compact ? 8.0 : 12.0;
        final fontSize = compact ? 18.0 : 20.0;

        return InkWell(
          onTap: () async {
            setState(() {
              _selectedCountry = country;
              _selectedDivision = 'primera';
              _selectedTeam = null;
              _isLoadingTeams = true; // Mostrar spinner inmediatamente
              _loadingError = null;
            });

            // Cargar datos de liga para este país
            await _loadLeagueData(country.id);
          },
          child: Container(
            decoration: BoxDecoration(
              color: const Color(0xFF1D1E33),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.1),
                width: 2,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Bandera del país dibujada vectorialmente (los emojis de
                // bandera no se renderizan en Windows).
                CountryFlag(countryId: country.id, size: avatarSize),
                SizedBox(height: spacing),
                Flexible(
                  child: Text(
                    country.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: fontSize,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Vista de selección de equipo (con pestañas de división)
  Widget _buildTeamSelection() {
    // Mostrar error si la carga falló
    if (_loadingError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, color: Colors.red, size: 48),
              const SizedBox(height: 16),
              Text(
                _loadingError!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.red, fontSize: 14),
              ),
              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: () {
                  if (_selectedCountry != null) {
                    _loadLeagueData(_selectedCountry!.id);
                  }
                },
                icon: const Icon(Icons.refresh),
                label: const Text('Reintentar'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ),
        ),
      );
    }

    // Mostrar indicador de carga mientras se cargan los datos
    if (_isLoadingTeams) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(color: AppColors.primary),
            SizedBox(height: 16),
            Text(
              'Cargando equipos...',
              style: TextStyle(color: Colors.white, fontSize: 16),
            ),
          ],
        ),
      );
    }

    // Obtener equipos de la división seleccionada desde JSON
    final primeraLeague =
        _primeraLeagueData?['league'] as Map<String, dynamic>?;
    final segundaLeague =
        _segundaLeagueData?['league'] as Map<String, dynamic>?;

    final primeraTeams = _primeraLeagueData?['teams'] as List<dynamic>? ?? [];
    final segundaTeams = _segundaLeagueData?['teams'] as List<dynamic>? ?? [];

    return Column(
      children: [
        // Pestañas de división
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 24),
          decoration: BoxDecoration(
            color: const Color(0xFF1D1E33),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Expanded(
                child: _buildDivisionTab(
                  primeraLeague?['shortName'] ?? 'Primera División',
                  'primera',
                  primeraTeams.length,
                ),
              ),
              Expanded(
                child: _buildDivisionTab(
                  segundaLeague?['shortName'] ?? 'Segunda División',
                  'segunda',
                  segundaTeams.length,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        // Grid de equipos desde JSON
        Expanded(
          child: _buildTeamsGridFromJson(
            _selectedDivision == 'primera' ? primeraTeams : segundaTeams,
          ),
        ),
      ],
    );
  }

  /// Pestaña de división
  Widget _buildDivisionTab(String label, String division, int teamCount) {
    final isSelected = _selectedDivision == division;
    return InkWell(
      onTap: () {
        setState(() {
          _selectedDivision = division;
          _selectedTeam = null;
        });
      },
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                color: Colors.white,
              ),
            ),
            Text(
              '$teamCount equipos',
              style: TextStyle(
                fontSize: 12,
                color: Colors.white.withValues(alpha: 0.6),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Grid de equipos cargados desde JSON
  Widget _buildTeamsGridFromJson(List<dynamic> teamsJson) {
    if (teamsJson.isEmpty) {
      return Center(
        child: Text(
          'No hay equipos disponibles',
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.6),
            fontSize: 16,
          ),
        ),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.all(24),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 200,
        mainAxisSpacing: 16,
        crossAxisSpacing: 16,
        childAspectRatio: 0.8,
      ),
      itemCount: teamsJson.length,
      itemBuilder: (context, index) {
        final teamData = teamsJson[index] as Map<String, dynamic>;
        return _buildTeamCardFromJson(teamData);
      },
    );
  }

  /// Tarjeta de equipo desde JSON
  Widget _buildTeamCardFromJson(Map<String, dynamic> teamData) {
    final teamId = teamData['id'].toString();
    final teamName = teamData['name'] as String;
    final shortName = teamData['shortName'] as String;
    final stadium = teamData['stadium'] as String;
    final colors = teamData['colors'] as List<dynamic>;

    final primaryColorHex = colors.isNotEmpty ? colors[0] : '#FFFFFF';
    final primaryColor = _parseColor(primaryColorHex);

    final isSelected = _selectedTeam?.name == teamName;

    return InkWell(
      onTap: () {
        setState(() {
          _selectedTeam = Team(
            id: teamId,
            name: teamName,
            shortName: shortName,
            logoPath: '',
            stadium: stadium,
            primaryColor: primaryColor,
            secondaryColor: Colors.white,
            country: _selectedCountry!.id,
            division: _selectedDivision,
          );
        });
      },
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF1D1E33),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected
                ? AppColors.primary
                : Colors.white.withValues(alpha: 0.1),
            width: isSelected ? 3 : 2,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: primaryColor.withValues(alpha: 0.2),
                shape: BoxShape.circle,
                border: Border.all(color: primaryColor, width: 3),
              ),
              child: Center(
                child: Text(
                  shortName.length <= 3 ? shortName : shortName.substring(0, 3),
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: primaryColor,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                teamName,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                  height: 1.1,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                stadium,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  color: Colors.white.withValues(alpha: 0.5),
                ),
              ),
            ),
            if (isSelected) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text(
                  'SELECCIONADO',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Color _parseColor(String colorName) {
    final colorMap = {
      'White': Colors.white,
      'Gold': const Color(0xFFFFD700),
      'Blue': Colors.blue,
      'Garnet': const Color(0xFF900020),
      'Red': Colors.red,
      'Black': Colors.black,
      'Green': Colors.green,
      'Yellow': Colors.yellow,
      'Orange': Colors.orange,
      'Purple': Colors.purple,
      'Pink': Colors.pink,
      'Grey': Colors.grey,
      'Gray': Colors.grey,
    };
    return colorMap[colorName] ?? AppColors.primary;
  }

  // ── Position Mappers ──────────────────────────────────────────────────────

  /// Mapea posición FIFA → posición del juego
  String _mapPosition(String fifaPos) {
    switch (fifaPos.toUpperCase()) {
      case 'GK':
        return 'portero';
      case 'CB':
      case 'LB':
      case 'RB':
      case 'LWB':
      case 'RWB':
        return 'defensa';
      case 'CDM':
      case 'CM':
      case 'CAM':
      case 'LM':
      case 'RM':
        return 'medio';
      default:
        return 'delantero'; // LW, RW, ST, CF, SS
    }
  }

  /// Mapea posición FIFA → detalle corto
  String _mapPositionDetail(String fifaPos) {
    switch (fifaPos.toUpperCase()) {
      case 'GK':
        return 'Por';
      case 'CB':
        return 'Cen';
      case 'LB':
      case 'LWB':
        return 'Izq';
      case 'RB':
      case 'RWB':
        return 'Der';
      case 'CDM':
        return 'Def';
      case 'CM':
        return 'Cen';
      case 'CAM':
        return 'Cre';
      case 'LM':
      case 'LW':
        return 'Izq';
      case 'RM':
      case 'RW':
        return 'Der';
      default:
        return 'Del'; // ST, CF, SS
    }
  }
}
