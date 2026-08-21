# Auditoria Visual - Futbol Manager
Documento vivo. Se actualiza conforme se arreglan bugs.
Generado a partir de analisis estatico de lib/views/**/*.dart y los golden tests fallidos en test/golden/failures/.

Fecha: 2026-08-15
Version analizada: 1.0.0+1
Pantallas auditadas: 24
Patrones analizados: 5 (overflow, color hardcodeado, tamano hardcodeado, falta de Expanded, falta de overflow ellipsis)

## Lo que ya esta bien

- Sistema responsivo robusto (core/utils/responsive.dart): escala fuentes con r.sp() con clamp 0.8x-1.4x, escala tamanos con r.s() con clamp 0.75x-1.5x, gridColumns automatico por breakpoint, maxContentWidth para web/desktop. Nivel profesional.
- Tokens de color semanticos (core/theme/app_colors.dart): primary teal, status (red/blue/green/purple), divisores, helpers surface/textP que cambian segun brillo.
- Tema Material 3 claro y oscuro con useMaterial3: true.
- Componentes reutilizables (core/ui/): FmCard, FmBottomNavBar, FmTopBar con TextOverflow.ellipsis.
- FmCard se usa en 6 vistas (account, auth, backups, etc.) - buena consistencia donde esta.
- 18 golden tests existentes para dashboard, player cards, match results en multiples dispositivos.
- Simulacion funcional validada: 20 temporadas, 380 fixtures, 100% equipos balanceados.

## Bugs visuales - Lista priorizada

### P0 - Criticos

BUG-001 Tamano fijo en headers de navegacion
- Archivos: lib/views/squad/squad_screen.dart y similares
- Sintoma: el Row no tiene Expanded en el Text del titulo en pantallas que reimplementan el header en vez de usar FmTopBar.
- Fix: forzar uso de FmTopBar o asegurar Expanded + TextOverflow.ellipsis.

BUG-002 Falta SingleChildScrollView en columnas largas
- Archivos: auth_start_screen.dart, team_selection_screen.dart, team_dynamics_screen.dart, finances_screen.dart
- Sintoma: formularios largos se salen de la pantalla con teclado abierto.
- Fix: envolver body Column en SafeArea(SingleChildScrollView(Column(...)))

BUG-003 Hardcoded width/height en match_simulation_screen.dart
- Archivo: lib/views/match/match_simulation_screen.dart (3038 lineas, 113 tamanos hardcodeados)
- Sintoma: no escala en tablets y desktop. Elementos se ven pequenos en iPad.
- Fix: auditoria 1-a-1 reemplazo por r.s(...).

BUG-004 market_screen.dart no usa Responsive
- Archivo: lib/views/market/market_screen.dart (3237 lineas, 101 hardcoded, 30 usos de Responsive - solo 23%)
- Sintoma: tarjetas de jugadores con ancho fijo. Texto de precio se corta.
- Fix: mismo patron que BUG-003.

BUG-005 live_match_screen.dart con 59 tamanos hardcodeados
- Archivo: lib/views/match/live_match_screen.dart (2060 lineas, 59 hardcoded, 0 Responsive)
- Sintoma: la pantalla mas importante del juego no escala.
- Fix: auditoria 1-a-1.

### P1 - Importantes

BUG-010 267 colores hardcodeados repartidos en 17 vistas
- Archivos: finances_screen.dart (32), team_dynamics_screen.dart (42), infrastructure_screen.dart (37), club_news_feed_screen.dart (36), match_simulation_screen.dart (57), player_detail_screen.dart (18), tactics_screen.dart (14), squad_screen.dart (31)
- Sintoma: colores inventados pantalla a pantalla. Verde de exito en finanzas puede no coincidir con el de partidos.
- Causa raiz: Color(0xFF...) se usa para estados (success, warning, danger) que deberian vivir en AppColors.
- Fix: crear AppColors.success, AppColors.warning, AppColors.danger, AppColors.info y reemplazar.

BUG-011 Solo 6 vistas usan FmCard (de 24)
- Vistas SIN FmCard (18): dashboard, squad, tactics, market, finances, league, calendar, club, infrastructure, academy, objectives, competitions, inbox, news, training, dynamics, settings, season_end, account, transfer screens, player_detail, match.
- Sintoma: cada pantalla reinventa su Container. Bordes, sombras y radios inconsistentes.
- Fix: refactorizar gradualmente a FmCard.

BUG-012 auth_start_screen.dart con tamano fijo 375
- Archivo: lib/views/auth/auth_start_screen.dart (375 lineas, 17 hardcoded, 0 Responsive)
- Sintoma: pantalla de autenticacion (primera que ve el usuario) no escala.
- Fix: convertir a Responsive.

BUG-013 country_team_selection_screen.dart con 22 hardcoded
- Archivo: lib/views/team_selection/country_team_selection_screen.dart (905 lineas, 22 hardcoded, 0 Responsive)
- Sintoma: grid de paises/equipos no escala a tablet (se queda en 2 columnas en vez de 3-4).
- Fix: usar r.gridColumns en vez de hardcodear crossAxisCount: 2.

BUG-014 competitions_screen.dart sin Responsive
- Archivo: lib/views/competitions/competitions_screen.dart (678 lineas, 33 hardcoded, 0 Responsive)
- Sintoma: tabla de clasificaciones de copas puede no caber en pantalla horizontal.
- Fix: auditoria + DataTable con columnSpacing adaptativo.

### P2 - Mejoras

BUG-020 No hay EmptyState reutilizable
- Sintoma: cuando un jugador abre Mensajes sin mensajes ve CircularProgressIndicator eterno.
- Fix: crear lib/core/ui/fm_empty_state.dart (icono + texto + accion opcional).

BUG-021 Sin LoadingState reutilizable
- Sintoma: spinners custom inconsistentes. Algunos SizedBox.shrink() mientras carga.
- Fix: lib/core/ui/fm_loading.dart con skeleton screens.

BUG-022 Sin SectionHeader reutilizable
- Sintoma: 'Tu plantilla', 'Proximo partido', 'Estado de forma' se dibujan a mano en cada pantalla.
- Fix: lib/core/ui/fm_section_header.dart con title, subtitle, trailing action.

BUG-023 Sin StatChip o Pill
- Sintoma: 'OVR 87', 'Portero', 'Lesionado' se dibujan a mano con Container + Text en cada sitio.
- Fix: lib/core/ui/fm_pill.dart con variantes success/warning/danger/info/neutral.

BUG-024 Narracion de partido dispersa
- Archivos: core/services/news_generator_service.dart + core/engine/models/match_event_generator.dart
- Sintoma: match_event_generator genera eventos con descripcion pero la LiveMatchScreen no siempre los muestra como texto narrativo.
- Fix: asegurar que CADA evento se muestre como entrada de ticker con minuto, jugador, descripcion.

BUG-025 Sin onboarding con showcaseview
- Causa raiz: la dependencia showcaseview: ^5.0.1 esta en pubspec.yaml pero no se usa en ningun archivo.
- Fix: tour guiado en el primer partido.

## Resumen numerico

| Patron | Ocurrencias | Vistas afectadas |
|---------|-------------|------------------|
| SizedBox(width/height: N) hardcodeado | ~720 | 22 de 24 |
| Color(0xFF...) hardcodeado | ~267 | 17 de 24 |
| Vistas SIN Responsive.of | 14 | - |
| Vistas SIN FmCard | 18 | - |
| Pantallas con TextOverflow.ellipsis | solo 8 | - |

## Plan de remediacion

Sprint 1 - Sistema de diseno
1. Crear lib/core/theme/design_tokens.dart con espaciados, radios, elevaciones, duraciones, curvas.
2. Refactorizar AppTheme para usar los tokens en TODOS los widgets.
3. Crear lib/core/ui/fm_empty_state.dart, fm_loading.dart, fm_section_header.dart, fm_pill.dart.

Sprint 2 - Bugs criticos (P0)
4. BUG-001: revision 1-a-1 de headers
5. BUG-002: anadir SingleChildScrollView a Column raiz
6. BUG-003 a 005: reemplazo mecanico de hardcoded a r.s() en match_simulation, market, live_match

Sprint 3 - Consistencia (P1)
7. BUG-010: refactor de colores hardcodeados a AppColors semanticos
8. BUG-011: migrar vistas a FmCard
9. BUG-012-014: aplicar Responsive a auth, team_selection, competitions

Sprint 4 - Jugabilidad (P2)
10. BUG-020-025: estados vacios, loading, section headers, pills, onboarding, narracion de partido

## Como verificar los fixes

Sin Flutter instalado, el proxy que uso es:

grep -rE '(width|height|size):[ ]*[0-9]' lib/views | wc -l
Objetivo: < 200 (ahora ~720)

grep -rE 'Color\(0xFF[A-Fa-f0-9]{6}\)' lib/views | wc -l
Objetivo: 0 fuera de core/theme/

grep -l 'Responsive.of' lib/views/**/*.dart | wc -l
Objetivo: 24 de 24

Cuando tengas Flutter, ejecutar:

flutter test test/golden/
flutter test test/all_views_validation_test.dart
flutter run -d chrome
flutter run -d <android-id>

## Notas

- 4 golden tests fallidos preexistentes en test/golden/failures/match_engine_visual_result_*.png. La pantalla de partido tiene diferencias con su master. Regenerar con flutter test --update-goldens test/golden/ o investigar que cambio.
- 2 tests desactivados: persistence_and_sync_test.dart.skip y real_world_critical_test.dart.skip. Revisar antes de release.
- build_output.log (660 KB) y test_output.txt (1.4 MB) son artefactos pesados. Limpiar periodicamente.
