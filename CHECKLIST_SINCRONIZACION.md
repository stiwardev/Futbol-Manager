# ✅ CHECKLIST DE SINCRONIZACIÓN - Futbol Manager

## 🎯 Verificación Rápida: Prueba Estos Escenarios

### **ESCENARIO 1: Dinero & Transferencias**
```
Paso 1: Abre el juego
  □ GameState cargado (dinero visible: 350M)

Paso 2: Haz una oferta por un jugador (20M)
  □ Dinero sigue siendo 350M (oferta pendiente)
  □ Transacción registrada en BDD

Paso 3: Avanza 3 jornadas (espera respuesta)
  □ Jornada 3: Club responde
  □ Jornada 4: Jugador responde
  □ Si se acepta:
    ✓ Dinero automáticamente -20M
    ✓ Jugador aparece en plantilla
    ✓ Noticias/Inbox notifican
    ✓ TODO se actualiza simultáneamente
```

### **ESCENARIO 2: Posición en Liga**
```
Paso 1: Al iniciar, verifica tu posición (ej: 10°)
  □ gameState.leaguePosition = 10
  □ gameState.leaguePoints = 0 (jornada 1)

Paso 2: Avanza una jornada (usuario gana su partido)
  □ Los 18 partidos CPU se simulan
  □ Tabla actualizada

Paso 3: Verifica cambios SIMULTÁNEOS:
  ✓ Pantalla Dashboard: Nueva posición
  ✓ Pantalla Clasificación: Tabla actualizada
  ✓ GameState: leaguePosition & leaguePoints sincronizados
  ✓ Objetivo de posición: Progress% actualizado

¿Todo cambió al mismo tiempo? ✓ Sincronización OK
```

### **ESCENARIO 3: Dinero & Salarios**
```
Paso 1: Verifica dinero actual (350M)
  □ Está visible en Dashboard

Paso 2: Avanza UNA jornada
  □ Se procesan finanzas:
    - Salarios semanales se restan
    - Ingresos de tickets se suman
    - Patrocinios se suman
    - Mantenimiento se resta

Paso 3: Verifica dinero después
  ✓ gameState.fundsMillions cambió
  ✓ Visible en Dashboard
  ✓ Historial de transacciones registra movimientos
  ✓ Pantalla Finanzas muestra detalles

¿El dinero se actualizó automáticamente? ✓ Sincronización OK
```

### **ESCENARIO 4: Desarrollo de Jugadores**
```
Paso 1: Abre un jugador (ej: rating 75)
  □ Rating: 75
  □ Forma (currentForm): 7.0
  □ Energía/Fitness: 100

Paso 2: Establece entrenamiento "offensive"
  □ Selecciona focus: Offensive

Paso 3: Avanza UNA jornada
  □ Entrenamiento se aplica (automático)
  □ PlayerDevelopmentEngine procesa

Paso 4: Verifica cambios SIMULTÁNEOS:
  ✓ Rating subió (+0.5-1.0)
  ✓ Shooting/Dribbling mejoraron más (offensive focus)
  ✓ Forma actual puede cambiar
  ✓ Cambios son persistentes

¿El jugador mejoró automáticamente? ✓ Sincronización OK
```

### **ESCENARIO 5: Objetivos**
```
Paso 1: Verifica objetivo "Top 4"
  □ Estás posición 10° (no cumples)
  □ Progress: 60%
  □ Deadline: Jornada 38

Paso 2: Avanza varias jornadas ganando partidos
  □ Tu posición mejora
  □ GameState.leaguePosition actualizado
  □ ObjectivesTracker.updateAllObjectives() se ejecuta

Paso 3: Verifica objetivo cada jornada:
  ✓ Progress% aumenta a medida que subes
  ✓ Si llegas a Top 4: Progress = 100%
  ✓ Si pasas jornada 38 en Top 4: Completado ✓
  ✓ Recompensas se otorgan

¿El objetivo avanza automáticamente? ✓ Sincronización OK
```

### **ESCENARIO 6: Cantera (Youth Academy)**
```
Paso 1: Verifica prospect (ej: rating 60)
  □ Rating: 60
  □ Status: "prospect"

Paso 2: Avanza 5 jornadas
  □ YouthAcademyManager.developProspects() se ejecuta cada jornada
  □ Rating mejora lentamente (+0.5/semana)

Paso 3: Verifica cambios:
  ✓ Rating: 62-65 (fue mejorando)
  ✓ Si rating >= 65: Puede ser promovido a plantilla
  ✓ Cambios son permanentes

¿El prospect mejoró automáticamente? ✓ Sincronización OK
```

### **ESCENARIO 7: Noticias & Inbox**
```
Paso 1: Abre Inbox (debería estar vacío o con pocas noticias)
  □ Cuenta de mensajes

Paso 2: Avanza UNA jornada
  □ Se simulan 18 partidos CPU
  □ NewsGeneratorService crea noticias para cada resultado
  □ Se crean objetivos nuevos, eventos, etc.

Paso 3: Verifica cambios:
  ✓ Inbox tiene nuevas noticias (resultados CPU)
  ✓ Si hiciste oferta: Notificación de respuesta
  ✓ Si hay cambio de objetivo: Notificación
  ✓ Si jugador se lesionó/recuperó: Notificación

¿Nuevo Inbox se actualiza automáticamente? ✓ Sincronización OK
```

### **ESCENARIO 8: Datos en Firebase (Sync)**
```
Paso 1: Juega normalmente durante 3 jornadas
  □ Haz cambios en el equipo
  □ Avanza jornadas
  □ Cambia entrenamiento

Paso 2: Abre DevTools de Chrome (F12)
  □ En Copilot, deberías ver logs como:
    "SyncService.syncAll(): Subiendo cambios a Firebase"

Paso 3: Cierra el navegador y reabre el juego
  □ GameState debería ser el MISMO
  □ Dinero igual
  □ Posición igual
  □ Jugadores igual
  ✓ Todos los cambios fueron guardados en Firebase

¿Los datos persisten después de reabrir? ✓ Sincronización OK
```

---

## 🔍 **Matriz de Verificación por Sección**

### **Dashboard**
| Elemento | ¿Se actualiza? | ¿Cuándo? | Status |
|----------|---|---|---|
| Dinero | ✅ | Cada jornada (FASE 4.4) | ✓ |
| Energía | ✅ | Cada jornada (+5%) | ✓ |
| Aprobación | ✅ | Según resultados | ✓ |
| Próximo partido | ✅ | Cada jornada | ✓ |
| Posición liga | ✅ | Después de simular (FASE 4.2) | ✓ |

### **Plantilla (Squad)**
| Elemento | ¿Se actualiza? | ¿Cuándo? | Status |
|----------|---|---|---|
| Rating jugador | ✅ | Cada jornada (FASE 5) | ✓ |
| Forma (currentForm) | ✅ | Cada jornada | ✓ |
| Lesiones | ✅ | Cada jornada (FASE 5) | ✓ |
| Nuevos fichajes | ✅ | Cuando se acepta transferencia (FASE 4.5) | ✓ |
| Salida de jugadores | ✅ | Cuando se acepta venta (FASE 4.5) | ✓ |

### **Clasificación**
| Elemento | ¿Se actualiza? | ¿Cuándo? | Status |
|----------|---|---|---|
| Posiciones | ✅ | Después de simular partidos (FASE 4.1) | ✓ |
| Puntos | ✅ | Después de simular partidos (FASE 4.1) | ✓ |
| W-D-L | ✅ | Después de simular partidos (FASE 4.1) | ✓ |
| Tu posición | ✅ | Sincronizado a GameState (FASE 4.2) | ✓ |

### **Mercado (Market)**
| Elemento | ¿Se actualiza? | ¿Cuándo? | Status |
|----------|---|---|---|
| Ofertas pendientes | ✅ | Cada jornada (FASE 4.5) | ✓ |
| Respuestas de clubes | ✅ | Después de varios partidos (FASE 4.5) | ✓ |
| Jugadores vendidos | ✅ | Cuando se acepta venta (FASE 4.5) | ✓ |
| Dinero deducido | ✅ | Cuando compras (FASE 4.4) | ✓ |

### **Finanzas (Finances)**
| Elemento | ¿Se actualiza? | ¿Cuándo? | Status |
|----------|---|---|---|
| Dinero total | ✅ | Cada jornada (FASE 4.4) | ✓ |
| Salarios | ✅ | Cada jornada (FASE 4.4) | ✓ |
| Ingresos tickets | ✅ | Cada jornada (FASE 4.4) | ✓ |
| Patrocinios | ✅ | Cada jornada (FASE 4.4) | ✓ |
| Historial transacciones | ✅ | Cada cambio importante | ✓ |

### **Objetivo**
| Elemento | ¿Se actualiza? | ¿Cuándo? | Status |
|----------|---|---|---|
| Progreso % | ✅ | Cada jornada (FASE 4.6) | ✓ |
| Estado | ✅ | Cuando se completa (FASE 4.6) | ✓ |
| Recompensas | ✅ | Cuando se completa (FASE 4.6) | ✓ |

### **Entrenamientos (Training)**
| Elemento | ¿Se actualiza? | ¿Cuándo? | Status |
|----------|---|---|---|
| Semana aplicada | ✅ | Después de jornada (FASE 5) | ✓ |
| Bonificadores | ✅ | Se aplican al rating | ✓ |
| Next week | ✅ | Cuando programas | ✓ |

### **Cantera (Youth Academy)**
| Elemento | ¿Se actualiza? | ¿Cuándo? | Status |
|----------|---|---|---|
| Rating prospect | ✅ | Cada jornada (+0.5-1.0) | ✓ |
| Promoción | ✅ | Cuando rating >= 65 | ✓ |
| Nuevos prospectos | ✅ | Cada season | ✓ |

### **Inbox (Notifications)**
| Elemento | ¿Se actualiza? | ¿Cuándo? | Status |
|----------|---|---|---|
| Resultados partidos | ✅ | Después de simular (FASE 3,4) | ✓ |
| Respuestas transferencias | ✅ | Cada jornada (FASE 4.5) | ✓ |
| Eventos jugador | ✅ | Cuando pasa algo | ✓ |
| Notificaciones objetivo | ✅ | Cuando progresa (FASE 4.6) | ✓ |

---

## 🚨 **Síntomas de Desincronización (Si los ves, reporta)**

| Síntoma | Causa Probable | Solución |
|---------|---|---|
| Dinero no cambia después de compra | FinancialEngine no ejecutado | Avanzar jornada nuevamente |
| Posición liga no se actualiza | _syncUserLeagueStatsToGameState no se ejecutó | Refresh page (F5) |
| Jugador nuevo no aparece en plantilla | Transacción falló parcialmente | Volver a avanzar jornada |
| Objetivo no avanza | ObjectivesTracker no ejecutado | Verificar tipo de objetivo |
| Lesión no se cura | PlayerDevelopmentEngine.processInjuriesAndRecovery falló | Esperar más jornadas |
| Entrenamiento no se aplicó | TrainingWeek.applied no actualizado | Verificar si fue aplicado |

---

## 📋 **Conclusión del Checklist**

Si todos los escenarios anteriores funcionan como se describe:

✅ **Tu sincronización está PERFECTA** 🎯

Elementos que debería verificar:
1. ✅ GameState actualiza correctamente
2. ✅ Partidos CPU se simulan
3. ✅ Dinero se actualiza automáticamente
4. ✅ Posición en liga se sincroniza
5. ✅ Jugadores se desarrollan
6. ✅ Transferencias se procesan
7. ✅ Objetivos avanzan
8. ✅ Datos persisten en Firebase

**TODOS estos funcionan automáticamente en TimeManager.advanceGameweek()** ✓
