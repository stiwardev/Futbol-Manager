# 🔄 FLUJOS DE SINCRONIZACIÓN VISUAL

## 📱 Ejemplo 1: FICHAR A UN JUGADOR (Real-Time Sync)

### Escenario: Fichaste a Mbappé de PSG a Barcelona

```
┌─────────────────────────────────────────────────────────────────┐
│ ANTES DEL FICHAJE                                               │
├─────────────────────────────────────────────────────────────────┤
│                                                                  │
│ 📊 DASHBOARD (Barcelona)        💰 FINANZAS                     │
│ ├─ Dinero: 250M                 ├─ Total: 250M                  │
│ ├─ Energía: 100%                ├─ Salarios: 2.1M/semana       │
│ ├─ Posición: 10°                └─ Runway: 120 semanas         │
│                                                                  │
│ 👥 PLANTILLA (Barcelona)                                        │
│ ├─ 22 jugadores                                                 │
│ └─ Rating promedio: 78.2                                        │
│                                                                  │
│ 🏆 CLASIFICACIÓN                                                │
│ ├─ Barcelona: 10° con 13 puntos                                 │
│ ├─ PSG: 2° con 25 puntos                                        │
│                                                                  │
└─────────────────────────────────────────────────────────────────┘

         │
         │  USER: Ofrece 150M por Mbappé en MERCADO
         │  TransferOfferRepository.create()
         │
         ▼

┌─────────────────────────────────────────────────────────────────┐
│ OFERTA PENDIENTE (1-2 jornadas después)                        │
├─────────────────────────────────────────────────────────────────┤
│                                                                  │
│ 📬 INBOX                                                         │
│ ├─ [PENDIENTE] Oferta por Mbappé: 150M                          │
│ │  "PSG está considerando tu oferta..."                         │
│ │                                                                │
│ 💰 DASHBOARD: TODO SIN CAMBIOS                                  │
│ ├─ Dinero: 250M (la oferta NO se deduce hasta aceptación)      │
│ └─ (Estado normal)                                              │
│                                                                  │
└─────────────────────────────────────────────────────────────────┘

         │
         │  JORNADA +2: TransferResponseService procesa oferta
         │  PSG ACEPTA ✅ → Mbappé ACEPTA ✅
         │  Transfer completado automáticamente
         │  Player.teamId: "psg" → "barcelona"
         │  GameState.fundsMillions: 250M → 100M
         │
         ▼

┌─────────────────────────────────────────────────────────────────┐
│ DESPUÉS DEL FICHAJE ✅ (Sincronización en Cascada)             │
├─────────────────────────────────────────────────────────────────┤
│                                                                  │
│ ⚡ TODAS ESTAS VISTAS SE ACTUALIZAN SIMULTÁNEAMENTE:            │
│                                                                  │
│ 📊 DASHBOARD (Barcelona)        💰 FINANZAS                     │
│ ├─ Dinero: 250M → 100M ✓ 📍     ├─ Total: 250M → 100M ✓       │
│ ├─ Energía: 100%                ├─ Salarios: 2.1M → 3.5M/sem ✓ │
│ ├─ Posición: 10°                ├─ Runway: 120 → 29 semanas ✓   │
│                                                                  │
│ 👥 PLANTILLA (Barcelona) ✓                                      │
│ ├─ 22 → 23 jugadores             📍                             │
│ ├─ Mbappé aparece en lista                                      │
│ ├─ Rating promedio: 78.2 → 81.9 ✓                              │
│ └─ Posición: Delantero (96 OVR)                                │
│                                                                  │
│ 👥 PLANTILLA (PSG) - SI ERES PSG ✓                             │
│ ├─ 18 → 17 jugadores                                            │
│ ├─ Mbappé DESAPARECE                                            │
│ ├─ Rating promedio: 80.1 → 77.5                                │
│                                                                  │
│ 🏆 CLASIFICACIÓN (Siguiente jornada) ✓                          │
│ ├─ Barcelona tiene +1.5 Rating general                          │
│ ├─ Si Barcelona gana más partidos → Posición mejora             │
│ ├─ PSG sin Mbappé puede perder algunos puntos                   │
│                                                                  │
│ 📬 INBOX ✓                                                      │
│ ├─ ✅ Mbappé fichado para Barcelona                             │
│ │   "¡Éxito! Mbappé se unió a Barcelona"                       │
│ │                                                                │
│ 🔄 TRANSFERENCIAS (Market) ✓                                    │
│ ├─ Status: "completed"                                          │
│ ├─ Historial: Guardado permanentemente                          │
│                                                                  │
└─────────────────────────────────────────────────────────────────┘
```

---

## 📱 Ejemplo 2: AVANZAR JORNADA (Todos Los Cambios Juntos)

### Escenario: Presionas "Avanzar Jornada" después de ganar 2-1

```
┌─────────────────────────────────────────────────────────────────┐
│ ANTES DE AVANZAR                                                │
├─────────────────────────────────────────────────────────────────┤
│                                                                  │
│ 📊 DASHBOARD                    🏆 CLASIFICACIÓN                │
│ ├─ Jornada: 5                   ├─ Barcelona: 10° (12 puntos)   │
│ ├─ Dinero: 100M                 └─ (18 equipos)                 │
│ ├─ Energía: 85%                                                 │
│ └─ Próximo: Nantes (local)      👥 PLANTILLA                    │
│                                  ├─ 23 jugadores                │
│ 👤 Mbappé (DLF)                 ├─ Rating avg: 81.9             │
│ ├─ Rating: 96                   └─ Forma: Media                 │
│ ├─ Energía: 75%                                                 │
│ ├─ Lesiones: No                 💰 INGRESOS SEMANALES           │
│                                  ├─ Salarios: 3.5M/sem          │
│ 📅 ENTRENAMIENTOS                ├─ Tickets: 1.2M/sem           │
│ ├─ Offensive focus               ├─ Patrocinios: 0.8M/sem       │
│ └─ (Mbappé: Shooting +)          └─ TOTAL: +5M/sem              │
│                                                                  │
└─────────────────────────────────────────────────────────────────┘

         │
         │  USER: Presiona "AVANZAR JORNADA"
         │  
         │  TimeManager.advanceGameweek() inicia
         │  ├─ FASE 3: Simular 18 partidos CPU
         │  ├─ FASE 4: 🔒 Transacción crítica
         │  ├─ FASE 5: Desarrollar jugadores
         │  └─ FASE 6: IA decisions
         │
         ▼

┌─────────────────────────────────────────────────────────────────┐
│ DURANTE PROCESAMIENTO (Pantalla de carga)                      │
├─────────────────────────────────────────────────────────────────┤
│                                                                  │
│ Procesando jornada...                                           │
│ ├─ [████████  ] Simulando partidos CPU                         │
│ │  (18 partidos procesados)                                     │
│ ├─ [██████████] Actualizando resultados                        │
│ ├─ [██████████] Procesando finanzas                            │
│ ├─ [██████████] Procesando transferencias                      │
│ ├─ [██████████] Desarrollando jugadores                        │
│ └─ [██████████] IA decisions                                   │
│                                                                  │
└─────────────────────────────────────────────────────────────────┘

         │
         │  TODO COMPLETADO ✅
         │  (Se ejecutó FASE 4 en transacción)
         │
         ▼

┌─────────────────────────────────────────────────────────────────┐
│ DESPUÉS DE AVANZAR ✅ (SINCRONIZACIÓN AUTOMÁTICA)               │
├─────────────────────────────────────────────────────────────────┤
│                                                                  │
│ 📊 DASHBOARD ✓                  🏆 CLASIFICACIÓN ✓              │
│ ├─ Jornada: 5 → 6               ├─ Barcelona: 10° → 9° 📍       │
│ ├─ Dinero: 100M → 95.5M ✓       ├─ Puntos: 12 → 15 ✓ (+3 victoria)│
│ │  (-3.5M salarios)              ├─ PJ: 9 → 10                  │
│ │  (+1.2M tickets)               ├─ V-E-D: 4-0-5 → 5-0-5        │
│ │  (+0.8M sponsors)              └─ Posición mejoró ✓            │
│ ├─ Energía: 85% → 90% ✓         (De 10° a 9°)                  │
│ │  (+5% recuperada)                                             │
│ └─ Próximo: Lens (fuera)        📈 COMPETICIÓN                  │
│                                  ├─ Ligue 1: Mandado            │
│ 👤 Mbappé (DLF) ✓                └─ Copa: Cuartos               │
│ ├─ Rating: 96 → 96.2 ✓           (Sin cambios esta jornada)     │
│ │  (Desarrollo semanal)                                         │
│ ├─ Energía: 75% → 95% ✓         👥 PLANTILLA ✓                 │
│ │  (Recuperada)                  ├─ 23 jugadores                │
│ ├─ Forma: 7.8 → 7.5             ├─ Rating avg: 81.9 → 82.1     │
│ │  (Variable)                    └─ 5 jugadores mejoraron       │
│ ├─ Lesiones: Ninguna             5 jugadores bajaron forma      │
│                                                                  │
│ 📅 ENTRENAMIENTOS ✓              💰 FINANZAS ✓                   │
│ ├─ Status: Aplicado              ├─ Total: 100M → 95.5M         │
│ ├─ Mbappé:                       ├─ Salarios: 3.5M              │
│ │  Shooting: 91 → 92.8 ✓        ├─ Ingresos: +2M (tickets)     │
│ │  Dribbling: 93 → 94.1 ✓       └─ Runway: 27 → 28 semanas     │
│ ├─ Focus: Offensive              │                              │
│ └─ Next week: No programado      📬 INBOX ✓                      │
│                                  ├─ ✅ Barcelona 2-1 Nantes     │
│ 🎯 OBJETIVOS ✓                   ├─ ℹ️  Mbappé 2 goles          │
│ ├─ "Top 4": 60% → 65% 📍         ├─ ℹ️  Quedaste 9°             │
│ │  (Mejoraste posición)          ├─ 17 noticias de partidos     │
│ ├─ "50 puntos": 40% → 43% 📍     │  CPU                         │
│ │  (+3 puntos)                   └─ ℹ️  Ofertas pendientes       │
│ └─ "5 victorias": 4/5 → 5/5 ✓    │   (2 equipos esperan respuesta)│
│    ¡COMPLETADO!                                                 │
│                                                                  │
└─────────────────────────────────────────────────────────────────┘

🎯 RESULTADO: Todas las secciones se sincronizaron automáticamente
   No tuviste que refrescar nada. Todo cambió en tiempo real ⚡
```

---

## 🎮 Ejemplo 3: ENTRENAMIENTOS → RESULTADOS EN JUEGO

### Escenario: Cambias entrenamiento a "Offensive" para delanteros

```
DÍA 1: Configura entrenamiento
┌─────────────────────────────┐
│ 📅 ENTRENAMIENTOS           │
│ ├─ Semana actual: 5         │
│ ├─ Focus: OFFENSIVE         │
│ │  (Shooting, Dribbling++)  │
│ ├─ Jugadores: 7 (atacantes) │
│ └─ [Guardar] ✓              │
└─────────────────────────────┘
          │
          │ TrainingWeekRepository.setTrainingWeek()
          │ Se guarda en BD
          │
          ▼
        [Entrenamiento guardado]


DÍA 2-9: Jornada normal
┌─────────────────────────────┐
│ 👤 Mbappé                   │
│ ├─ Rating: 96.0 (sin cambio)│
│ ├─ Shooting: 91 (sin cambio)│
│ └─ Dribbling: 93            │
│    (Aún sin aplicar)        │
└─────────────────────────────┘
          │
          │ (Esperando que avance jornada)
          │
          ▼


JORNADA 10: Se APLICA el entrenamiento
┌─────────────────────────────┐
│ TimeManager.advanceGameweek()│
│   ├─ FASE 5: PlayerDevelopment
│   │   Engine                 │
│   │   ├─ TrainingWeek.applied│
│   │   │   = true ✓           │
│   │   ├─ Mbappé:             │
│   │   │   Shooting: 91→92.8   │
│   │   │   Dribbling:93→94.1   │
│   │   └─ Transfer a BD        │
│   └─ StreamBuilder emite     │
│       nuevo stream           │
└─────────────────────────────┘
          │
          │ Repositorio emite cambio
          │
          ▼

DÍA 10: VISTA SE ACTUALIZA
┌─────────────────────────────┐
│ 👤 Mbappé ✓ MODIFICADO      │
│ ├─ Rating: 96.0 → 96.5 ✓    │
│ │  (Shooting mejoró +1.8)    │
│ ├─ Shooting: 91 → 92.8 ✓    │
│ ├─ Dribbling: 93 → 94.1 ✓   │
│ └─ Forma: 7.5 → 7.3         │
│                             │
│ 📬 INBOX                    │
│ ├─ Mbappé mejoró en         │
│ │  Offensive training ✓     │
└─────────────────────────────┘
```

---

## 💰 Ejemplo 4: FINANZAS → CASCADA DE CAMBIOS

### Escenario: Procesas finanzas semanales (salarios, ingresos)

```
FASE 4.4: FinancialEngine.processWeeklyFinances()
┌────────────────────────────────────────────────────┐
│ 💰 INGRESOS Y GASTOS SEMANALES                      │
├────────────────────────────────────────────────────┤
│                                                     │
│ GASTOS:                                            │
│ ├─ Salarios:        -3.5M ✓                        │
│ │  (23 jugadores × promedio 152K/semana)           │
│ ├─ Mantenimiento:   -0.2M                          │
│ └─ Total gastos:    -3.7M                          │
│                                                     │
│ INGRESOS:                                          │
│ ├─ Tickets:         +1.2M ✓                        │
│ │  (Buena posición, fans felices)                  │
│ ├─ Patrocinios:     +0.8M                          │
│ ├─ TV Rights:       +0.3M                          │
│ └─ Total ingresos:  +2.3M                          │
│                                                     │
│ NETO: -3.7M + 2.3M = -1.4M                        │
│                                                     │
│ Dinero: 100M → 98.6M ✓                            │
│                                                     │
└────────────────────────────────────────────────────┘

         │
         │ GameState.fundsMillions actualizado
         │ en transacción BD
         │
         ▼

REACCIÓN EN CASCADA:
┌────────────────────────────────────────────────────┐
│ 📊 Dashboard ✓                                      │
│ └─ Dinero: 100M → 98.6M                            │
│                                                     │
│ 💰 Finances ✓                                      │
│ ├─ Total: 100M → 98.6M                            │
│ ├─ Runway: 28 → 27.5 semanas                      │
│ ├─ Últimas transacciones:                         │
│ │  ├─ Salarios: -3.7M                             │
│ │  ├─ Ingresos: +2.3M                             │
│ │  └─ Neto: -1.4M                                 │
│ └─ Top earners: (Lista actualizada)               │
│                                                     │
│ ⚠️ ALERTA (si dinero bajo) ✓                       │
│ ├─ Si runway < 10: "⚠️ Fondos insuficientes"      │
│ └─ Recomendación: Vender jugadores                │
│                                                     │
│ 📬 Inbox ✓                                         │
│ └─ "Finanzas procesadas: -1.4M"                    │
│                                                     │
└────────────────────────────────────────────────────┘
```

---

## 📊 Ejemplo 5: TABLA LIGA → CAMBIOS EN POSICIÓN

### Escenario: Ganas 2-1 contra Nantes, PSG pierde

```
FASE 4.1: Aplicar resultados a liga
┌──────────────────────────────────────────────────────────┐
│ RESULTADOS CPU SIMULADOS                                │
├──────────────────────────────────────────────────────────┤
│ Barcelona 2 - 1 Nantes ✓ (Tu partido)                   │
│ PSG 0 - 1 Rennes                                         │
│ Lyon 2 - 2 Montpellier                                   │
│ ... (15 partidos más)                                    │
└──────────────────────────────────────────────────────────┘

         │
         │ LeagueTableRepository.updateLeagueTable()
         │
         ▼

FASE 4.2: Sincronizar tu posición a GameState
┌──────────────────────────────────────────────────────────┐
│ TABLA ANTES          │  TABLA DESPUÉS                    │
├──────────────────────┼──────────────────────────────────┤
│ Pos | Equipo | Pts  │  Pos | Equipo | Pts             │
├──────────────────────┼──────────────────────────────────┤
│  1  | Real Madrid 25 │   1  | Real Madrid 25           │
│  2  | PSG 23         │   2  | Lyon 23                  │
│  3  | Lyon 22        │   3  | PSG 23 (igualado)        │
│  ...                 │   ...                           │
│  9  | Barcelona 12   │   9  | Barcelona 15 ✓ (+3)      │
│  10 | Nantes 11      │  10  | Nantes 11                │
│  ...                 │   ...                           │
└──────────────────────┴──────────────────────────────────┘

         │
         │ GameState actualizado en transacción:
         │ ├─ leaguePosition: 9 → 9 (sin cambio)
         │ ├─ leaguePoints: 12 → 15 (+3) ✓
         │ └─ wins/draws/losses: actualizado ✓
         │
         ▼

REACCIÓN EN VISTAS:
┌──────────────────────────────────────────────────────────┐
│ 📊 Dashboard ✓                                           │
│ └─ Posición: 10° (se actualizó en FASE 4.2)              │
│                                                          │
│ 🏆 Clasificación ✓                                       │
│ ├─ Tabla completamente nueva                            │
│ ├─ Barcelona: 9° (15 puntos)                            │
│ ├─ PSG: 2° (23 puntos, perdió)                          │
│ └─ "¡Mejoraste 1 posición!"                             │
│                                                          │
│ 🎯 Objetivos ✓                                          │
│ ├─ "Top 4": Progress 65% → 70%                          │
│ │  "Estás cerca! (9° ahora, falta 1 puesto)"           │
│ ├─ "Ganar Top 4": +5% progress                          │
│ └─ (Si llegas a 4° y pasas la jornada 38: ✅ COMPLETADO)│
│                                                          │
│ 📬 Inbox ✓                                              │
│ ├─ 📊 Barcelona 2-1 Nantes ✓                            │
│ ├─ 📈 ¡Mejoraste a 9° lugar!                            │
│ ├─ 📊 PSG 0-1 Rennes                                    │
│ └─ ... (17 noticias más)                                │
│                                                          │
└──────────────────────────────────────────────────────────┘
```

---

## ✅ RESUMEN VISUAL: Flujo De Una Acción A La Sincronización

```
       ┌─ USUARIO TOMA ACCIÓN ─┐
       │  (Ficha jugador,      │
       │   Avanza jornada,     │
       │   Entrena, etc.)      │
       └───────────┬───────────┘
                   │
                   ▼
          ┌────────────────────┐
          │ Repository Method  │
          │ Ejecuta operación  │
          └────────┬───────────┘
                   │
                   ▼
          ┌────────────────────┐
          │ Database Updated   │
          │ (Drift + SQLite)   │
          └────────┬───────────┘
                   │
                   ▼
          ┌────────────────────┐
          │ Stream Emits Event │
          │ (Nueva data)       │
          └────────┬───────────┘
                   │
                   ▼
        ┌──────────┴──────────┐
        │                     │
        ▼                     ▼
   ┌─────────────┐      ┌─────────────┐
   │ StreamBuilder   │      │ StreamBuilder   │
   │ Listener 1      │      │ Listener N      │
   └────────┬────────┘      └────────┬────────┘
            │                        │
            ▼                        ▼
     ┌─────────────┐         ┌─────────────┐
     │ Widget 1    │         │ Widget N    │
     │ Rebuilds    │         │ Rebuilds    │
     └────────┬────────┐     └────────┬────────┐
              │                      │
              ▼                      ▼
      ┌─────────────┐         ┌─────────────┐
      │ UI Updated  │         │ UI Updated  │
      │ View 1      │         │ View N      │
      └─────────────┘         └─────────────┘

      RESULTADO: Todas las vistas sincronizadas en tiempo real ⚡
                 Sin necesidad de refrescar manualmente
```

---

## 🎯 CHECKLIST FINAL: Verificar Sincronización

```
Después de avanzar una jornada, verifica estos cambios:

DASHBOARD:
  ☐ Jornada avanzó (+1)
  ☐ Dinero cambió (salarios procesados)
  ☐ Energía recuperada (+5%)
  ☐ Próximo partido actualizado
  ☐ Posición liga sincronizada

PLANTILLA:
  ☐ Cada jugador tiene nuevo rating (desarrollo)
  ☐ Forma cambió
  ☐ Nuevos fichajes aparecen
  ☐ Vendidos desaparecen
  ☐ Rating promedio recalculado

CLASIFICACIÓN:
  ☐ Tabla completamente nueva
  ☐ Tu posición correcta
  ☐ Todos los puntos exactos
  ☐ Resultados CPU visibles

FINANZAS:
  ☐ Dinero = Dashboard dinero ✓
  ☐ Salarios deducidos
  ☐ Ingresos sumados
  ☐ Squad value actualizado
  ☐ Runway recalculado

ENTRENAMIENTOS:
  ☐ Status = "applied"
  ☐ Jugadores mejoraron (según focus)
  ☐ Siguiente semana disponible

OBJETIVOS:
  ☐ Progress % actualizado
  ☐ Completado si pasó deadline
  ☐ Recompensas si terminó

INBOX:
  ☐ 18+ noticias de partidos CPU
  ☐ Tu resultado visible
  ☐ Eventos automáticos
  ☐ Transferencias completadas

Si TODO está ✓: ¡Tu sincronización es PERFECTA! 🎉
```

---

## 🏁 CONCLUSIÓN

**TODAS LAS VISTAS SE SINCRONIZAN AUTOMÁTICAMENTE EN TIEMPO REAL:**

✓ Dashboard ↔ Finances (dinero sincronizado)
✓ Squad ↔ League (rating affects position)
✓ Training ↔ Squad (bonificadores aplicados)
✓ Market ↔ Squad (nuevos jugadores aparecen)
✓ Objectives ↔ Dashboard (progreso automático)
✓ Inbox ↔ Todos (eventos propagados)

**NO NECESITAS REFRESCAR.** Todo es automático gracias a Streams y Listeners.
