# 🔍 INFORME DE AUDITORÍA DE BUGS — Futbol Manager (2024)

## ✅ ESTADO ACTUAL DE FIXES (verificado con `flutter analyze` + `flutter test`)

**Compilación restaurada (0 errores) y SUITE DE TESTS COMPLETA EN VERDE: `+757 ~9` (0 fallos).**

Bugs de UI de raíz corregidos en esta iteración:
- **GameState en memoria hidratado desde la BD** (`main.dart`): las pantallas que usan `GameStateScope` (Infraestructura) ya muestran el dinero real, no €618M fijo.
- **Navegación de `fm_main_nav` arreglada** (`fm_main_nav.dart` + `main_navigation_screen.dart`): `onTabSelected` ya vuelve a la `MainNavigationScreen` conservando el stack (antes destruía todo y perdía el nombre de ruta → stack vacío / salía de la app).
- **Harness de tests**: `all_views_validation_test` (grupo 1) ahora re-inicializa el `DataManager` por test (antes compartido → "not initialized" en secuencia); `dashboard_navigation_test` usa `DataManager.test()` real en vez de un `MockDataManager` sin stubear; aserción de `onMinuteUpdate` alineada al throttle real del engine (cada 5 min).

**Compilación restaurada (0 errores).** Se corrigieron los 13 errores de compilación:
- `database.dart:1` (? suelto), `match_repository` (import debugPrint), `transfer_response_service` (import ContractRepository), `time_manager` (inyectar `TeamMoraleService`), test `player_repository_test`/`gameplay_unit_test`, y los 8 `num.clamp()`.

**Bugs críticos de lógica corregidos (7):**
1. Declive de veteranos: −1 OVR/semana → declive probabilístico gradual (`player_development_engine.dart`).
2. Retirados: ya no se re-retiran ni se desarrollan tras retirarse (`player_lifecycle_engine.dart`, `player_development_engine.dart`).
3. `claimReward`: ahora registra en MILLONES coherente con el ledger (`objectives_repository.dart`).
4. Táctica del usuario: ahora se asigna al EQUIPO del usuario, no siempre al local (`match_simulation_screen.dart`).
5. Probabilidad de gol acotada a máx 0.9 (nunca >1.0) (`match_engine.dart`).
6. Ventas forzadas por crisis: ahora acreditan lo recuperado a `fundsMillions` (antes a `budgetMillions` invisible e inutilizable, y se pisaba) (`financial_engine.dart`).
7. Envejecimiento determinista (+1/temporada): se corrigió junto con un re-balanceo de retiros (más tempranos: 34+ al 60%, 36+ al 80%, 40+ garantizado) y mayor regeneración de jóvenes, de modo que la distribución de edad se mantiene realista (<10% veteranos) sin colapsar la población (`player_lifecycle_engine.dart`, `player_development_engine.dart`).

**Test fixes adicionales:** `finance_engine_test` (esperaba `$` pero el juego usa `€`), `player_repository_test` (usa `createPlayerFast`).

**Revertido (bloqueado por balance):** ~~envejecimiento determinista +1/temporada~~ → **RESUELTO en la iteración final** con un re-balanceo coordinado de retiros y regeneración (ver punto 7). El intento inicial falló porque los veteranos (36+) subían a 160/845 (~19%) frente al límite del 10%; se corrigió endureciendo los retiros por edad y aumentando la regeneración de jóvenes, verificando que `long_term_stability_test` y la población (400‑1200) se mantienen.

**Tests:** suite corre completa (~757 pasan).

**Bugs de negocio medios corregidos (ronda 4):**
- **Timeout de ofertas**: al renegociar/mejorar o aceptar contraoferta se resetea `matchesProcessed` (`transfer_offer_repository.dart` + `transfer_offers_screen.dart`), para que el auto-timeout no las rechace a los pocos días.
- **Fallback de la tabla de liga**: si el equipo no está en la tabla, ya NO muestra la posición del líder (`dashboard_screen.dart`, `competitions_screen.dart`).
- **Compra directa normaliza contrato**: crea fila de contrato y fija `contractEndDate`/años/`transferStatus` (`market_screen.dart`, `player_market_detail_screen.dart`).
- **Objetivos financieros "booleanos"**: usan el balance neto de transferencias (`getNetTransferBalance`) en vez del balance acumulado que siempre era positivo → ya no se completan solos (`objectives_tracker.dart`).

**Pendientes (requieren cambios mayores):**
- Redondeo de nómina semanal a millones enteros (`financial_engine.dart`) — ligado a que los fondos son `int`; quitar el clamp mínimo reintroduciría "nómina gratis" para clubes pequeños. Se documenta como limitación de diseño.
- ~~Persistir capitán/lanzadores de Tácticas~~ → **RESUELTO**: se añadieron columnas `captain_id`/`set_piece_takers` a la tabla `Tactics` (esquema v9 + migración + `build_runner`), `updateTactic` y la pantalla los guardan/restauran (`database.dart`, `database.g.dart`, `tactics_repository.dart`, `tactics_screen.dart`). Quedan ~22 fallos, en su mayoría de renderizado de vistas (`all_views_validation`), navegación (`dashboard_navigation`), `finance_engine` (GameState), y algunos de simulación/temporización.

---

Fecha de análisis: actual. Alcance: los ~157 archivos Dart de `lib/` + suite de tests.
Método: `flutter analyze` + `flutter test` (acceso ampliado) + 6 revisiones profundas por módulo en paralelo, con corroboración manual de los hallazgos críticos.

---

## 0. 🚨 ESTADO CRÍTICO: EL PROYECTO NO COMPILA

Regresiones recientes (los logs de build previos confirman que antes compilaba).

### A) Errores detectados por el analizador
| Archivo | Error |
|---|---|
| `lib/data/local/database.dart:1` | `?` suelto al inicio: `?import 'package:drift/drift.dart';` → rompe todo el esquema y enmascara errores en dependientes |
| `lib/data/repositories/match_repository.dart:721` | `debugPrint` no definido (falta import `flutter/foundation`) |
| `lib/core/services/transfer_response_service.dart:32,43` | `ContractRepository` sin importar |
| `lib/core/services/time_manager.dart:386` | `_dataManager` no existe (refactor a medias: `TeamMoraleService(dataManager: _dataManager)`) |
| `test/player_repository_test.dart:19,38,54,63` | `createPlayer` exige `age:` y el test no lo pasa |

### B) 8 errores de tipos `num.clamp()` (no reportados por el analizador por el `?import` roto)
En Dart `int.clamp`/`double.clamp` devuelven `num` (sin conversión implícita).
- `youth_academy_screen.dart:1350` (`num` → `int value` de `_buildProgressRow`)
- `youth_academy_screen.dart:1778/1787` → usados en `:1836-1837,1842`
- `competitions_screen.dart:251` → `:351`
- `season_objectives_screen.dart:258` → `:397`
- `auth_start_screen.dart:320→339` y `:324→360`
- `season_calendar_screen.dart:103`

**Fixes**: quitar `?`, añadir imports, `.toInt()`/`.toDouble()` tras cada clamp, `age:` en el test. `time_manager._dataManager` requiere inyectar `DataManager`/`TeamMoraleService` en el constructor y tocar los ~4 sitios que construyen `TimeManager`.

---

## 🔴 CRÍTICOS DE LÓGICA

1. **Veteranos ≥30 pierden −1 OVR/SEMANA (−38/temporada)** — `player_development_engine.dart:753-760` (+ `time_manager.dart:379`). Umbral mal calibrado: `(0.2+0.05+0.15)/3=0.133≥0.1`.
2. **Retirados nunca se eliminan** — `player_lifecycle_engine.dart:121-140`. Se re-retiran cada temporada con noticia duplicada; ensucian población.
3. **Motor ignora la alineación táctica** — `match_engine.dart:389-390,696-702`. Suplentes/lesionados participan; `simulateMatch` no recibe el XI.
4. **`claimReward` mezcla unidades** — `objectives_repository.dart:266-331`. Recompensa en euros crudos vs ledger en millones → corrompe Finanzas y `getBalance()`.
5. **Sync Firebase = código muerto** — `main.dart:299-307`, `auth_state_manager.dart`, `firebase_service.dart:74-102`. Nadie autentica → `currentUserId=null` → sync no-op. Juego 100% local. Y cuando se conecte Auth: `firebase_service.dart:128-131,186-189,303-306` guarda `Timestamp` y `sync_service.dart:239-241` castea a `DateTime` → crash.

## 🟠 ALTOS
6. **Táctica del usuario siempre al local** — `match_simulation_screen.dart:163-164`. De visitante, ventaja invertida.
7. **`adjustedGoalProb*2.5 > 1.0` → todo tiro a puerta es gol** — `match_engine.dart:445`.
8. **Eventos >100 truncados → stats de carrera incompletas** — `match_state.dart:208-225`, `match_engine.dart:118`, `match_repository.dart:778-798,832-866`.
9. **Navegación destructiva por pestañas** — `fm_main_nav.dart:18-38` (`popUntil('/mainNav')` + `_replaceRoot` borra el stack). Afecta Finanzas, Cantera, Infraestructura, Dinámica.
10. **Capitán/lanzadores de Tácticas nunca se guardan** — `tactics_screen.dart:449-535,1978-1987,2100-2107`. La tabla `Tactics` no tiene esas columnas.
11. **Ventas forzadas acreditan a `budgetMillions` (invisible)** — `financial_engine.dart:245`.
12. **Patrocinios/taquilla = dead code + bug de unidades 1000×** — `sponsorship_service.dart`, `ticket_revenue_service.dart`, `financial_models.dart:98`.
13. **Cumpleaños probabilístico errático** — `player_development_engine.dart:461-467`.
14. **Promoción de cantera con marketValue ~10× la venta** — `youth_academy_manager.dart:856-866`.
15. **Sync incompleto (pierde columnas, no sincroniza equipos/partidos)** — `sync_service.dart:518-528,436-468`.
16. **Rollover de temporada sin guard anti doble-toque** — `season_end_screen.dart:313-332` (premio doble, temporada salta 2 años).
17. **`claimReward` redondea hacia arriba al millón** — `objectives_repository.dart:305`.

## 🟡 MEDIOS (selección)
18. **Objetivos financieros Tier 1/2 se completan solos** — `objectives_tracker.dart:227-244`.
19. **División por cero → NaN** — `match_calculator.dart:109-110,157-158`.
20. **`GameState` en memoria nunca se hidrata (€618M fijo)** — `main.dart:193`, `game_state.dart:9-14`, `infrastructure_screen.dart:301-339`.
21. **Timeout de ofertas no se resetea al renegociar** — `transfer_response_service.dart:106-141`.
22. **Fallback de tabla muestra posición del líder** — `dashboard_screen.dart:1381-1387`, `competitions_screen.dart:53-58`.
23. **Infraestructura cobra sin verificar instalación** — `infrastructure_screen.dart:1070-1089`.
24. **Cantera vs Infraestructura: costes/topes de academia divergentes**.
25. **`getUnsyncedPlayers()` sin filtro de userId** — `database.dart:1510-1511`.
26. **Compra directa no normaliza contrato ni prima** — `market_screen.dart:2211-2214`.
27. **"Responder" del buzón y filtros de noticias son stubs** — `inbox_screen.dart:340-411`, `club_news_feed_screen.dart:471-510`.
28. **Redondeo de nómina semanal a millones enteros** — `financial_engine.dart:360`.

## 🔵 BAJOS (representativos)
- Posiciones en español vs `'GK','CB'` → desarrollo posicional muerto — `player_development_engine.dart:562-587`.
- División por zero `potentialRating==0` — `youth_academy_manager.dart:798`; `salary==0` en `transfer_response_service.dart:779`.
- UI: unidades energía/aprobación inconsistentes, formato de dinero dispar, `substring(0,8)` sin guard, comentarios con caracteres corruptos (`fm_bottom_nav_bar.dart:15`, `competitions_screen.dart:88`).
- `market_screen.dart:2211` compra directa sin `transferStatus` → jugador recomprar.
- `transfer_bidding_engine.dart:253` divide por 0 si `basePrice==0`.

## ✅ SANO / VERIFICADO
- Sin camino a dinero negativo del usuario (clamps + validaciones OK).
- Sin doble cobro/pago en compras/ventas (revalidación de fondos + deltas bajo lock).
- Correctos: `player_detail_screen`, `match_result`, `team_with_players`, `budget_migration_service`, `training_schedule_screen`, `settings/account`.
