# 🎮 PLAN DETALLADO DE PRUEBAS MANUALES

## Objetivo
Ejecutar pruebas funcionales completas del juego **Futbol Manager** para identificar:
- Bugs visuales
- Comportamientos inesperados
- Balance del juego
- Performance issues

---

## 📋 FASE 1: SMOKE TEST (5 mins)

### 1.1 Verificación de Carga
```
Acción: Abrir app en Chrome
Esperado: Dashboard carga sin crashes
Verificar:
  ✓ Página no está en blanco
  ✓ Elementos básicos visibles
  ✓ No hay errores JavaScript en console
```

### 1.2 Datos Iniciales
```
Acción: Revisar Dashboard inicial
Esperado:
  - Equipo: Bayern München
  - Dinero: 200M
  - Energía: 100%
  - Posición: Primer lugar
  - Jornada: 1/38
  - Próximo partido: Mostrado
```

---

## 📋 FASE 2: NAVEGACIÓN (10 mins)

### 2.1 Verificar Todas Las Vistas
```
Vistas a verificar:
  [ ] Dashboard (Home)
  [ ] Plantilla (Squad) - Debe mostrar 20 jugadores
  [ ] Clasificación (League) - Tabla con 18 equipos
  [ ] Mercado (Market) - Opciones de compra/venta
  [ ] Finanzas (Finances) - Presupuesto y salarios
  [ ] Objetivos (Objectives) - Metas de temporada
  [ ] Entrenamientos (Training) - Focus y aplicación
  [ ] Tácticas (Tactics) - Formación y alineación
  [ ] Calendario (Calendar) - Próximos partidos
  [ ] Competiciones (Competitions) - Torneos
  [ ] Cantera (Academy) - Prospectos
  [ ] Club (Club) - Información del equipo
  [ ] Inbox (Notifications) - Noticias
```

### 2.2 Verificar Elementos UI
```
Para cada vista verificar:
  - [ ] Texto legible (contraste ok)
  - [ ] Botones funcionales (clickeable)
  - [ ] Números correctos (datos sincronizados)
  - [ ] Sin overlaps o layouts rotos
  - [ ] Responsive en pantalla actual
```

---

## 📋 FASE 3: AVANZAR JORNADAS (15 mins)

### 3.1 Jornada 1 → 2
```
Acción: 
  1. Dashboard
  2. Buscar botón "Avanzar Jornada"
  3. Clickear

Esperado:
  - Dashboard actualiza:
    ✓ Jornada: 1 → 2
    ✓ Dinero: 200M → ~195M (salarios procesados)
    ✓ Energía: 100% → 105% (recupera 5%)
    ✓ Próximo partido: Cambió
    
  - League actualiza:
    ✓ Tabla con nuevos resultados
    ✓ Posición puede cambiar
    ✓ Puntos actualizados
    
  - Inbox:
    ✓ +18 noticias de partidos CPU
    ✓ Tu resultado visible
    ✓ Cambios de posición notificados
    
  - Squad:
    ✓ Jugadores tienen nuevo rating
    ✓ Forma puede cambiar
```

### 3.2 Jornada 2 → 5 (Avanzar rápido)
```
Acción: Avanzar 3 jornadas más
Esperado:
  - Dinero sigue bajando (salarios recurrentes)
  - Tabla sigue cambiando
  - Energía recupera cada jornada
  - Sin crashes
```

---

## 📋 FASE 4: SISTEMA DE FINANZAS (10 mins)

### 4.1 Revisar Dinero
```
En Finances:
  - Dinero total visible (debe = Dashboard)
  - Salarios correctos (por semana)
  - Runway calculado (semanas que puede pagar)
  - Ingresos (tickets, patrocinios) visibles
```

### 4.2 Revisar Contratos
```
Verificar:
  - Jugadores con contratos vigentes
  - Fechas de expiración correctas
  - Salarios correctos
  - Top earners identificados
```

---

## 📋 FASE 5: MERCADO Y TRANSFERENCIAS (15 mins)

### 5.1 Crear Oferta por Jugador
```
Acción:
  1. Ir a Mercado
  2. Seleccionar jugador disponible
  3. Crear oferta (ej: 50M)
  4. Confirmar

Esperado:
  - Oferta se crea sin error
  - Inbox: Confirmación visible
  - Status: "Pending" o similar
```

### 5.2 Avanzar 2-3 Jornadas
```
Acción: Esperar respuesta de IA
Esperado:
  - Jornada 3-4: AI responde
  - Inbox: Notificación de respuesta
  - Si se acepta:
    ✓ Jugador aparece en Squad
    ✓ Dinero se deduce
    ✓ Dinero desaparece de Finances
```

---

## 📋 FASE 6: ENTRENAMIENTOS (5 mins)

### 6.1 Cambiar Focus
```
Acción:
  1. Ir a Entrenamientos
  2. Cambiar focus a "Offensive"
  3. Guardar

Esperado:
  - Se guarda sin error
  - Inbox: Confirmación
  - Status: Pending
```

### 6.2 Verificar Aplicación
```
Acción: Avanzar jornada
Esperado:
  - Entrenamientos status: "Applied"
  - Squad: Atacantes mejoraron más que otros
  - Rating: Visible aumento
```

---

## 📋 FASE 7: OBJETIVOS (5 mins)

### 7.1 Revisar Objetivos
```
En Objetivos:
  - [ ] Mostrados objetivos principales
  - [ ] Progress % visible
  - [ ] Deadline mostrado
  - [ ] Recompensas claras
```

### 7.2 Avanzar Jornadas
```
Acción: Juega y ve si objetivos progresan
Esperado:
  - Progress actualiza cada jornada
  - Si se completa: ✅ Recompensa visible
```

---

## 📋 FASE 8: RESPONSIVE/UI (5 mins)

### 8.1 Verificar Layouts
```
Pantalla actual (Chrome desktop):
  - [ ] Sin overlaps de elementos
  - [ ] Textos legibles
  - [ ] Botones clickeables
  - [ ] Colores contrastados
  - [ ] Espaciado adecuado
```

### 8.2 Problemas Comunes
```
Buscar:
  - [ ] Textos cortados
  - [ ] Números fuera de rango
  - [ ] Iconos rotos
  - [ ] Transiciones jarring
  - [ ] Lag/Freeze
```

---

## 🐛 REGISTRO DE BUGS

### Template
```
BUG #N: [TÍTULO]
Severidad: CRÍTICO / MAYOR / MENOR / COSMÉTICO
Afectada: [Vista donde ocurre]
Pasos:
  1. [Paso 1]
  2. [Paso 2]
  3. [Paso 3]
Esperado: [Qué debería pasar]
Actual: [Qué pasa realmente]
Capturas: [Si aplica]
```

---

## ✅ CHECKLIST DE PRUEBAS

```
FASE 1 (Smoke Test)
  [ ] App carga sin crashes
  [ ] Dashboard visible
  [ ] Datos iniciales correctos

FASE 2 (Navegación)
  [ ] Todas las vistas abren
  [ ] UI se ve bien en todas
  [ ] Botones funcionan

FASE 3 (Jornadas)
  [ ] Avanzar jornada funciona
  [ ] Dinero se actualiza
  [ ] Tabla se actualiza
  [ ] Inbox recibe noticias

FASE 4 (Finanzas)
  [ ] Dinero = Dashboard
  [ ] Salarios correctos
  [ ] Runway calculado
  [ ] Sin números negativos raros

FASE 5 (Transferencias)
  [ ] Crear oferta funciona
  [ ] IA responde en tiempo correcto
  [ ] Jugador cambia de equipo
  [ ] Dinero se sincroniza

FASE 6 (Entrenamientos)
  [ ] Cambiar focus funciona
  [ ] Se aplica cada jornada
  [ ] Jugadores mejoran

FASE 7 (Objetivos)
  [ ] Se muestran correctamente
  [ ] Progress actualiza
  [ ] Completados otorgan recompensas

FASE 8 (UI/UX)
  [ ] Sin overlaps visuales
  [ ] Textos legibles
  [ ] Responsive
  [ ] Sin lag notorio
```

---

## 📊 SUMMARY (Para llenar al final)

```
Total Bugs: ___
  - Críticos: ___
  - Mayores: ___
  - Menores: ___
  - Cosméticos: ___

Funcionalidad: [ ] 100% [ ] >90% [ ] >70% [ ] <70%
Performance: [ ] Excelente [ ] Bueno [ ] Normal [ ] Lento
UI/UX: [ ] Excelente [ ] Bueno [ ] Normal [ ] Pobre

Veredicto: [ ] LISTO PARA JUGAR [ ] NECESITA FIXES [ ] NO LISTO

Recomendaciones:
  1. ...
  2. ...
  3. ...
```

---

**INICIO DE PRUEBAS:** [Será completado durante ejecución]
**FIN DE PRUEBAS:** [Será completado al terminar]
**TIEMPO TOTAL:** [Aproximadamente 60 minutos]
