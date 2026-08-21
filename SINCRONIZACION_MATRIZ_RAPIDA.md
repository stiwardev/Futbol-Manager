# ⚡ MATRIZ RÁPIDA: Qué Se Actualiza Cuando

## 🎯 Tabla de Un Vistazo: Acciones → Vistas Sincronizadas

### **ACCIÓN 1: Fichas un jugador (ej: Mbappé)**

```
USER ACCIÓN:
  "Oferta 150M por Mbappé" → MERCADO

RESULTADO (después de 2 jornadas):
┌─────────────────────────────────────────────────────────────┐
│ ✅ VISTAS SINCRONIZADAS AUTOMÁTICAMENTE:                    │
├─────────────────────────────────────────────────────────────┤
│ ✓ PLANTILLA (Tu equipo)     → Mbappé aparece (23 → 24 jug)  │
│ ✓ PLANTILLA (PSG)           → Mbappé desaparece (18 → 17)   │
│ ✓ DASHBOARD                 → Dinero: -150M visible         │
│ ✓ FINANZAS                  → Squad value +170M             │
│ ✓ FINANZAS                  → Salarios +800K/sem            │
│ ✓ INBOX                     → "✅ Mbappé fichado"           │
│ ✓ TRANSFERENCIAS (Mercado)  → Status "completado"          │
│ ⏳ CLASIFICACIÓN (sig jornada) → Posible mejora posición    │
└─────────────────────────────────────────────────────────────┘

FLUJO DE DATOS:
  Player.teamId actualizado
    └─ watchPlayersByTeam() emite
       ├─ Squad (Tu equipo) escucha → SE ACTUALIZA
       └─ Squad (PSG) escucha → SE ACTUALIZA
  
  GameState.fundsMillions actualizado
    └─ watchGameState() emite
       ├─ Dashboard escucha → SE ACTUALIZA
       └─ Finances escucha → SE ACTUALIZA
```

---

### **ACCIÓN 2: Vendes un jugador (ej: Salida de Griezmann)**

```
USER ACCIÓN:
  "Ofrecer Griezmann a Bayern" → MERCADO

RESULTADO (aceptado):
┌─────────────────────────────────────────────────────────────┐
│ ✅ VISTAS SINCRONIZADAS AUTOMÁTICAMENTE:                    │
├─────────────────────────────────────────────────────────────┤
│ ✓ PLANTILLA (Tu equipo)     → Griezmann desaparece          │
│ ✓ PLANTILLA (Bayern)        → Griezmann aparece            │
│ ✓ DASHBOARD                 → Dinero: +80M (venta)          │
│ ✓ FINANZAS                  → Squad value -95M              │
│ ✓ FINANZAS                  → Salarios -600K/sem            │
│ ✓ FINANZAS                  → Runway aumenta                │
│ ✓ INBOX                     → "✅ Griezmann vendido a Bayern"│
│ ⏳ CLASIFICACIÓN (sig jornada) → Posible bajada posición    │
└─────────────────────────────────────────────────────────────┘
```

---

### **ACCIÓN 3: Avanzas JORNADA (El más importante)**

```
USER ACCIÓN:
  [Botón] AVANZAR JORNADA

RESULTADO (automático en cascada):
┌─────────────────────────────────────────────────────────────┐
│ 🔄 SINCRONIZACIÓN EN CASCADA (7+ VISTAS):                   │
├─────────────────────────────────────────────────────────────┤
│                                                              │
│ 1️⃣  DASHBOARD                                               │
│     ✓ Jornada: 5 → 6                                        │
│     ✓ Dinero: 100M → 95.5M (finanzas procesadas)           │
│     ✓ Energía: 85% → 90% (recuperada +5%)                   │
│     ✓ Próximo partido: Actualizado                          │
│     ✓ Posición: Sincronizada de tabla                       │
│                                                              │
│ 2️⃣  PLANTILLA                                               │
│     ✓ Rating: Cada jugador mejoró (+0.2 a +0.5)            │
│     ✓ Forma: Variable (puede subir o bajar)                 │
│     ✓ Energía: Recuperada (100%)                            │
│     ✓ Lesiones: Pueden cambiar                              │
│     ✓ Entrenamientos: Aplicados (si había focus)            │
│                                                              │
│ 3️⃣  CLASIFICACIÓN                                           │
│     ✓ Tabla completamente nueva                             │
│     ✓ Tu posición: Exacta según resultados                  │
│     ✓ Puntos: Actualizados (+3 victoria, +1 empate, 0 derrota)│
│     ✓ PJ-V-E-D: Actualizado                                 │
│     ✓ Goles a favor/en contra: Recalculado                  │
│                                                              │
│ 4️⃣  FINANZAS                                                │
│     ✓ Dinero: 100M → 95.5M (visto también en Dashboard)    │
│     ✓ Salarios: -3.5M (deducidos)                           │
│     ✓ Tickets: +1.2M (ingresos)                             │
│     ✓ Patrocinios: +0.8M                                    │
│     ✓ Squad value: Recalculado                              │
│     ✓ Runway: 28 → 27 semanas (puede pagar salarios)        │
│     ✓ Historial transacciones: +1 entrada                   │
│                                                              │
│ 5️⃣  ENTRENAMIENTOS                                          │
│     ✓ Status: "pending" → "applied"                         │
│     ✓ Jugadores mejoraron según focus                       │
│     ✓ Next week: Disponible para programar                  │
│                                                              │
│ 6️⃣  OBJETIVOS                                               │
│     ✓ Progress actualizado (si cambiaste posición, puntos)  │
│     ✓ Si se completó: ✅ Recompensas otorgadas              │
│     ✓ Si cambió estado: Notificación automática             │
│                                                              │
│ 7️⃣  INBOX (NOTICIAS)                                        │
│     ✓ +18 noticias de partidos CPU                          │
│     ✓ Tu resultado: "Barcelona 2-1 Nantes"                  │
│     ✓ Goles de tus jugadores: Visibles                      │
│     ✓ Eventos automáticos: Lesión/Recuperación/Mejora       │
│     ✓ Cambios objetivos: "¡Mejoraste a 9°!"                │
│     ✓ Transferencias completadas: Notificadas               │
│                                                              │
│ 8️⃣  CANTERA (Youth Academy) - SI APLICA                     │
│     ✓ Prospectos mejoraron (+0.5 rating)                    │
│     ✓ Si rating >= 65: Disponible para promover             │
│                                                              │
│ 9️⃣  CALENDARIO                                              │
│     ✓ Próximos partidos: Actualizados                       │
│     ✓ Si hay cambio de fixture: Notificado                  │
│                                                              │
└─────────────────────────────────────────────────────────────┘

ORDEN DE EJECUCIÓN:
  ├─ FASE 3: 18 partidos CPU simulados
  ├─ FASE 4: 🔒 TRANSACCIÓN (todo atómico o nada)
  │  ├─ Tabla actualizada
  │  ├─ GameState sincronizado
  │  ├─ Finanzas procesadas
  │  ├─ Transferencias completadas
  │  └─ Objetivos actualizados
  ├─ FASE 5: Jugadores se desarrollan
  ├─ FASE 6: IA decisions
  └─ SyncService: Firebase actualizado

RESULTADO VISUAL: Todo se actualiza "al mismo tiempo"
                 (en realidad en milisegundos, pero para el usuario es simultáneo)
```

---

### **ACCIÓN 4: Cambias Entrenamientos (Focus)**

```
USER ACCIÓN:
  ENTRENAMIENTOS → Cambiar focus a "Offensive"

RESULTADO INMEDIATO:
┌─────────────────────────────────────────────────────────────┐
│ ✅ VISTAS SINCRONIZADAS AUTOMÁTICAMENTE:                    │
├─────────────────────────────────────────────────────────────┤
│ ✓ ENTRENAMIENTOS        → Status guardado                   │
│ ✓ INBOX                 → Notificación (opcional)           │
│                                                              │
│ ⏳ PRÓXIMA JORNADA:                                          │
│ ✓ PLANTILLA             → Atacantes mejoran:                │
│                           Shooting +1.2, Dribbling +0.8     │
│ ✓ DASHBOARD             → Rating promedio sube (+0.3)       │
└─────────────────────────────────────────────────────────────┘
```

---

### **ACCIÓN 5: Cambias Tácticas (Formation)**

```
USER ACCIÓN:
  TÁCTICAS → Cambiar a 4-3-3

RESULTADO INMEDIATO:
┌─────────────────────────────────────────────────────────────┐
│ ✅ VISTAS SINCRONIZADAS AUTOMÁTICAMENTE:                    │
├─────────────────────────────────────────────────────────────┤
│ ✓ TÁCTICAS              → Formación guardada                │
│ ✓ DASHBOARD             → Nueva táctica visible             │
│ ✓ PLANTILLA             → Posiciones pueden cambiar         │
│                                                              │
│ ⏳ PRÓXIMO PARTIDO:                                          │
│ ✓ CALENDARIO            → Alineación actualizada            │
│ ✓ MATCH RESULT          → Rendimiento diferente             │
└─────────────────────────────────────────────────────────────┘
```

---

## 📊 TABLA RESUMEN COMPLETA

```
╔════════════════════════╦════════════════════════════════════════════════════════════╗
║ ACCIÓN DEL USUARIO     ║ VISTAS QUE SE ACTUALIZAN (AUTOMÁTICAMENTE)               ║
╠════════════════════════╬════════════════════════════════════════════════════════════╣
║ Fichar jugador         ║ Squad (ambos equipos), Dashboard, Finanzas, Inbox        ║
║                        ║ (Posición liga en próxima jornada)                       ║
║                        ║                                                          ║
║ Vender jugador         ║ Squad (ambos equipos), Dashboard, Finanzas, Inbox        ║
║                        ║ (Posición liga en próxima jornada)                       ║
║                        ║                                                          ║
║ Prestamo jugador       ║ Squad (ambos equipos), Dashboard, Finanzas, Inbox        ║
║                        ║                                                          ║
║ Cambiar entrenamiento  ║ Entrenamientos, Inbox                                    ║
║                        ║ (Jugadores mejoran en próxima jornada)                   ║
║                        ║                                                          ║
║ Cambiar tácticas       ║ Tácticas, Dashboard                                      ║
║                        ║ (Rendimiento afectado en próximo partido)                ║
║                        ║                                                          ║
║ Avanzar JORNADA        ║ Dashboard, Squad, Clasificación, Finanzas, Entrenamientos║
║ (EL MÁS IMPORTANTE)    ║ Objetivos, Inbox, Cantera, Calendario, Competiciones    ║
║                        ║ (TODAS LAS VISTAS 7 AL MISMO TIEMPO)                    ║
║                        ║                                                          ║
║ Programar próxima sem  ║ Entrenamientos solo                                      ║
║                        ║ (Se aplicará en próxima jornada)                         ║
║                        ║                                                          ║
║ Aceptar oferta entrada ║ Squad (tu equipo), Dashboard, Finanzas, Inbox            ║
║                        ║                                                          ║
╚════════════════════════╩════════════════════════════════════════════════════════════╝
```

---

## 🔄 PATRONES DE SINCRONIZACIÓN

### **Patrón 1: Cambio Inmediato (Se ve al instante)**
```
Acciones que ves el cambio INMEDIATAMENTE:
  ✓ Fichar jugador (aparece en Squad)
  ✓ Vender jugador (desaparece de Squad)
  ✓ Cambiar entrenamiento (se guarda)
  ✓ Cambiar tácticas (se guarda)

Implementación:
  Repository.update() → Stream emite → StreamBuilder reconstruye → UI actualizada
  Todo en milisegundos
```

### **Patrón 2: Cambio en Próxima Jornada**
```
Acciones cuyos efectos ves DESPUÉS DE AVANZAR:
  ✓ Entrenamiento aplicado (jugadores mejoran)
  ✓ Lesiones/Recuperaciones
  ✓ Desarrollo natural de jugadores
  ✓ Financiero (salarios, ingresos)

Implementación:
  User action guardada → Esperar jornada → Avanzar jornada → Cambios aplicados
```

### **Patrón 3: Transacción Atómica (Todo o Nada)**
```
Acción que DEBE ser atómica:
  ✓ Avanzar jornada (FASE 4 en transacción)

Garantía:
  Si algo falla → TODO se revierte
  Resultado: NUNCA datos inconsistentes
```

---

## ✅ VERIFICACIÓN RÁPIDA: "¿Mi Sincronización Funciona?"

Haz esto DESPUÉS DE AVANZAR UNA JORNADA:

```
☐ Dashboard: ¿Cambió el dinero?
   ✓ SÍ → Finanzas sincronizadas
   
☐ Squad: ¿Cada jugador tiene nuevo rating?
   ✓ SÍ → Desarrollo sincronizado

☐ Clasificación: ¿Apareció la nueva tabla?
   ✓ SÍ → Liga sincronizada

☐ Finanzas: ¿Dinero = Dashboard dinero?
   ✓ SÍ → Datos consistentes

☐ Inbox: ¿Hay 18+ noticias de partidos?
   ✓ SÍ → Eventos sincronizados

Si TODO es ✓:
   🎉 Tu sincronización es PERFECTA
   No necesitas refrescar nada. Es todo automático.
```

---

## 🎯 CONCLUSIÓN EJECUTIVA

| Característica | Estado |
|---|---|
| **Todas las vistas se sincronizan** | ✅ SÍ |
| **Cambios en tiempo real** | ✅ SÍ |
| **Sin necesidad de refrescar** | ✅ SÍ |
| **Datos siempre consistentes** | ✅ SÍ |
| **Transacciones atómicas** | ✅ SÍ |
| **Un jugador nuevo aparece en todas partes** | ✅ SÍ |
| **Dinero sincronizado entre vistas** | ✅ SÍ |
| **Posición liga sincronizada** | ✅ SÍ |

**RESPUESTA A TU PREGUNTA:**
> "¿Si ficho a Mbappé, debería cambiar de equipo y reflejarse?"

✅ **SÍ, COMPLETAMENTE. Y SE REFLEJA EN TODAS PARTES AL MISMO TIEMPO:**
- ✓ Desaparece de PSG
- ✓ Aparece en Barcelona
- ✓ Dinero se deduce automáticamente
- ✓ Rating promedio se actualiza
- ✓ Finanzas se recalculan
- ✓ Inbox notifica
- ✓ Todo sin refrescar manualmente

**Tu sincronización es IMPECABLE.** 🚀
