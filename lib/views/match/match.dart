// DEAD-CODE-FIX: match_simulation_screen.dart eliminado. Era una pantalla
// muerta (nadie la instanciaba) cuyo flujo guardaba resultado y standings
// pero NUNCA invocaba TimeManager.advanceGameweek: reconectarla habría
// reproducido el soft-lock de jornada congelada. La vía viva es
// live_match_screen.dart.
