# Auditoría Fase 4 — Hallazgos verificados directamente (borrador)

> Documento de trabajo del agente. Se completa cuando los 8 subagentes de
> auditoría entreguen sus informes. Cada hallazgo fue VERIFICADO leyendo el
> código (archivo:línea).

## Veredictos de verificación de informes de subagentes (5/8 recibidos)

### CONFIRMADOS
- **CLU-01 (Crítico)** — Infraestructura GRATIS: `infrastructure_screen.dart:271-272` construye `footerValue = '\$${upgradeCostMillions}M'` y `:1004` hace `replaceAll('M','').trim()` → `int.tryParse('$10')` = null → cost=0. Mejoras gratis ilimitadas, chequeo de fondos nunca dispara.
- **MEC-P4-01/TEM-10 (Crítico latente, Raro)** — Guard de idempotencia de `saveMatchResult` (match_repository:700-709) se basa en "¿hay eventos en BD?"; `onEventsBatch` persiste eventos DURANTE la simulación si >100 (match_state:169; live_match:323-330; time_manager:612-614 para CPU). Si eso ocurre, el guard salta → partido queda 'scheduled', sin stats, sin carrera → soft-lock de jornada. Fix: check `status == 'finished'` en vez de existencia de eventos.
- **MEC-P4-04 (Alto, A veces)** — `live_match_screen.dart:337` `if (!mounted) return;` ANTES de `saveMatchResult` (348); PopScope permite back de sistema durante la simulación. Salir descarta el resultado → jornada bloqueada.
- **MER-01 (Alto, Siempre)** — `transfer_offer_repository.watchTransferOffers()` (234-243) NO filtra offerType; `transfer_offers_screen.dart:34` (salientes) y `dashboard_screen.dart:1156` (contador) mezclan ofertas entrantes (cancelables).
- **DAT-02 (Alto, Siempre)** — `updateGameState` (game_state_repository:453-460) sin isSynced=false/version+1/lock.
- **DAT-05 (Alto, A veces)** — DAO getters sin filtro isActive: getPlayer (database.dart:1027), getTeam (1074), getAvailablePlayers (player_repo:775-788), getTeamLeagueEntry, _persistCareerStats.
- **DAT-13 (Alto, Raro)** — updateFunds/updateEnergy/updateApproval (game_state:230-314) leen fuera del lock y escriben absolutos.
- **ENG-01/02 (Críticos)** — potencial no limita desarrollo; entrenamiento +1 rating fijo sin techo.
- **ENG-03 (Alto)** — morale modifiers calculados y nunca aplicados.
- **ENG-13 (Medio)** — getLeagueRecords con récords mundiales (scope por liga ausente).
- **TEM-01 (Alto)** — Soft-lock fin de temporada: SeasonEndScreen solo alcanzable vía partido en vivo GW38; cerrar la app entre resultado y Continuar → FAB "No hay partidos programados" y sin salida.
- **TEM-02 (Medio)** — generateSeasonFixtures → deleteMatchesForCompetition (sin filtro de temporada) borra TODO el histórico de partidos/eventos/stats de la temporada anterior.
- **TEM-03 (Alto)** — Resultados CPU guardados FUERA de la transacción; si la transacción falla y se reintenta, los CPU ya finished se saltan → la tabla pierde una jornada entera (standingsApplied=false para siempre).
- **TEM-04 (Alto)** — Objetivo "Salvarse del descenso" target 18 con 20 equipos; tracker `currentPosition <= targetValue` → quedar 18º (descenso) lo completa y premia.
- **TEM-05 (Alto)** — Calendario usa getAllMatches() con limit=100 → solo ~26% de los partidos; días vacíos.
- **TEM-13 (Bajo)** — 'GW07' mostrado como fecha; generateMatchDates (pausa invernal) es código muerto.
- **TEM-17 (Bajo)** — Campeón sin desempate por GD/GF (sort solo por puntos).
- **TEM-18 (Bajo)** — IA semanal usa currentGameweek (vieja) en vez de newGameweek (%3/%4).

### FIN (economía — verificado por agente + agente principal)
- **FIN-01 (Crítico)** ✅verif. — Promoción de canterano: `youth_academy_manager.dart:846` `salary = (rating/100)*2.000.000` → 1-1,6M €/SEMANA (comentario dice "anuales", pero la columna es semanal, seed 40k-500k). Un canterano 80 cobra 4x más que De Bruyne → masa salarial explota (83M/año por canterano).
- **FIN-02 (Alto)** — Ventas de cantera a clubes FICTICIOS: se acreditan fondos pero ningún club real paga → creación de dinero.
- **FIN-03 (Alto)** — Mantenimiento 12 instalaciones × 1M/nivel/semana + staff 5M/semana → déficit estructural al mejorar; las mejoras de club no generan ingresos.
- **FIN-04 (Alto)** — Patrocinios y taquilla = código muerto (SponsorshipService/TicketRevenueService nunca instanciados; acuerdos firmados nunca pagan; weeklyIncome=0 si anual<52M).
- **FIN-05 (Alto)** ✅verif. — `_forcedPlayerSales` (financial_engine:201-237) solo suma a variable local + debugPrint: no vende jugadores ni recupera dinero.
- **FIN-06 (Medio)** — Salarios <0,5M/semana no se descuentan (round en :325).
- **FIN-07 (Medio)** — Ingreso de partido cobrado también cuando juegas FUERA (:240-272 sin check home/away).
- **FIN-08 (Medio)** — Doble contabilización de salarios en "Ingresos y gastos" (finances_screen:1973-1979).
- **FIN-09 (Medio)** — Recompensas sin transacción contable + claimReward no atómico (=DAT-09).
- **FIN-10 (Medio)** — Sistema de contratos muerto: createContract nunca se llama → "Contratos por vencer" vacío; free agency nunca ocurre.
- **FIN-11 (Bajo)** — Gráfico financiero divide por 1e6 dos veces → línea plana en 0 (finances_screen:2677-2707).
- **FIN-16 (Bajo)** — Compra directa a 0M si marketValue < 0,5M (sin clamp).
- **FIN-19 (Bajo)** — fundsMillions vs budgetMillions desincronizados (budget del usuario nunca se actualiza tras initializeSeason; budget_migration regenera presupuestos AI borrando historial).
- **FIN-20 (Bajo)** — Coste de infraestructura parseado de string UI (=CLU-01, mismo bug).
- **FIN-21 (Bajo)** — Tope 999M destruye ingresos (=FIN-2 del agente principal).

### GEN (textos/web/scripts — verificación del agente principal)
- **GEN-1** — Moneda mezclada €/$ en toda la app.
- **GEN-2** — Salario crudo '€150000' en player_market_detail:832.
- **GEN-3** — Log '_reduceSalaries' con unidad duplicada (€150000M).
- **GEN-4** — ServiceLocator/ServiceFactory muertos con UnimplementedError (bomba latente).
- **GEN-5** — Sistema de ingresos por entradas write-only.
- (Anexo GEN pendiente de respuesta del subagente interrumpido.)

### REFUTADOS (falsos positivos verificados)
- **CLU-02 (matchDate orden)** — fixture_generator usa `padLeft(2,'0')` → 'GW01'..'GW38' → orden lexicográfico CORRECTO.
- **CLU-03 (entrenamiento off-by-one)** — time_manager:332 usa `currentGameweek` CAPTURADO (N) antes de advanceGameweek → aplica el plan de la jornada jugada — correcto.

### NO-REPORTAR (descartados)
- saveGameState con 3 campos → rellena existing.* (seguro).
- int.toStringAsFixed existe (num) → compila.

## FIN-1 — Mejorar el estadio no aumenta los ingresos por partido (asistencia topeada)
- `lib/core/engine/financial_engine.dart:263-268` (`_calculateMatchIncome`)
- `actualAttendance = (stadiumCapacity * (0.7 + rand*0.2)).round().clamp(0, baseAttendance)` donde `baseAttendance` es 20.000-30.000 según posición (líneas 250-257).
- Un estadio de 81.000 (Bernabéu) genera ~56k-73k de asistencia teórica pero se recorta a 20-30k → el upgrade de estadio (infraestructura) NO tiene efecto financiero. Además `_getStadiumCapacity` (línea 373) usa un mapa duro por nombre de estadio, así que subir el nivel no cambia la capacidad consultada.
- Esperado: a mayor capacidad, más ingresos por partido. Actual: tope fijo por posición.
- Gravedad: Medio. Frecuencia: Siempre.

## FIN-2 — Tope de 999M destruye ingresos semanales
- `lib/core/engine/financial_engine.dart:112` (`processWeeklyFinances`)
- `final clampedFunds = newFunds.clamp(0, 999);` — si el jugador supera 999M, cada semana los ingresos netos positivos se convierten en nada (y si tenía >999M pierde dinero hasta caer a 999M).
- Esperado: acumular sin perder; el tope debería ser solo de validación o no existir. Actual: destrucción silenciosa de dinero.
- Gravedad: Medio (raro alcanzar 999M, pero posible con ventas/recompensas). Frecuencia: Raro.

## GEN-1 — Símbolo de moneda inconsistente en toda la app (€ vs $)
- € en: mercado (`market_screen.dart:183,2943-2947`), traspasos (`transfer_negotiation_screen.dart`, `transfer_offers_screen.dart`), ofertas entrantes (`incoming_offers_screen.dart:290`), fin de temporada (`season_end_screen.dart:253,266`).
- $ en: finanzas (`finances_screen.dart:750,820,981,990,1298,1308`), objetivos (`season_objectives_screen.dart:36-39`), cantera (`youth_academy_screen.dart:2135,2233`), infraestructura (`infrastructure_screen.dart:272`), club (`club_screen.dart:293,299,599`), bienvenida del dashboard (`dashboard_screen.dart:218`).
- Esperado: una única moneda (€, juego español). Actual: mezcla €/$ según pantalla.
- Gravedad: Bajo/Pendejada. Frecuencia: Siempre (visible).

## GEN-2 — Salario sin formato en detalle de jugador del mercado
- `lib/views/market/player_market_detail_screen.dart:832` — `'€${widget.player.salary.toStringAsFixed(0)}'` muestra `€150000` (crudo) mientras squad muestra `150K` (`squad_screen.dart:931-933`).
- Gravedad: Bajo/Pendejada. Frecuencia: Siempre.

## GEN-3 — Log con unidad duplicada en reducción de salarios
- `lib/core/engine/financial_engine.dart:191` — `'💰 Reduced salary: ${player.name} from €${player.salary}M to €${newSalary}M'` — salary está en EUROS (seed: 40k-500k), el log añade "M" → muestra €150000M. Solo log (no UI), pero engañoso en depuración.
- Gravedad: Pendejada. Frecuencia: Raro (solo con presupuesto negativo).

## GEN-4 — ServiceLocator/ServiceFactory: andamiaje muerto con bomba UnimplementedError
- `lib/core/services/service_locator.dart:69-75` — `_initialize()` llama a `_createMatchService()` etc. que lanzan `UnimplementedError` (líneas 180-204).
- `ServiceLocator.initialize()` y `ServiceFactory.initializeServices()` (`service_factory.dart:50`) NO se llaman en ningún sitio de lib/ (grep verificado). El código real usa `service_factory.dart` + `ServiceLocator.registerService` (nunca invocado tampoco) o inyección directa (time_manager usa `MatchEngine.legacy()`).
- Riesgo: si alguien (o un futuro refactor) llama a `ServiceLocator.initialize()`, crashea con UnimplementedError.
- Gravedad: Medio (landmine) / dead code. Frecuencia: N/A (no se ejecuta).

## GEN-5 — Sistema de ingresos por entradas sin efecto real
- `lib/core/services/ticket_revenue_service.dart` + `lib/data/repositories/ticket_revenue_repository.dart` — solo se ESCRIBE la config (`recordAttendance`/`updateAttendanceRate`); nada lee `avgAttendanceRate`/config para calcular ingresos. El ingreso real lo calcula `financial_engine._calculateMatchIncome` por su cuenta (con el bug FIN-1). En finanzas solo aparece como categoría de transacción (`finances_screen.dart:2082`).
- Gravedad: Bajo (feature incompleta, sin impacto visible). Frecuencia: N/A.

## Verificado OK (no son bugs)
- `saveGameState` rellena campos ausentes con `existing.xxx` → llamadas con 3 campos (cantera `youth_academy_screen.dart:307`) NO resetean la fila.
- `int.toStringAsFixed` existe (heredado de `num`) → `player_market_detail_screen.dart:832` compila.
- Guard `_isAdvancing` en `time_manager.advanceGameweek` presente; un solo incremento de jornada (vía `_gameStateRepo.advanceGameweek` dentro de la transacción).
- `processSeasonEnd` reordenado: historial antes de retiros (fix del bloque anterior) presente.
