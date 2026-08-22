# 🧪 PRUEBAS MANUALES - Resultados

## Estado: COBERTURA AUTOMÁTICA VERIFICADA — QA manual subjetivo pendiente

**Última actualización:** 2026-08-21
**App:** Flutter (multiplataforma)
**Suite automatizada:** ✅ 810 tests pasando, 0 fallos, 0 skipped

---

## ⚡ Resumen ejecutivo

La mayoría de las fases de este plan ya están **cubiertas y verificadas por la
suite automática** (~100 `testWidgets` + ~630 tests unitarios/de motor). Lo que
queda como trabajo genuinamente **manual** es lo subjetivo: sensación visual,
responsive en hardware real, y los flujos cloud con Firebase real.

---

## 📋 Plan De Pruebas → Cobertura

### Fase 1: Verificación Inicial (Dashboard)
- [x] App carga sin crashes — `dashboard_navigation_test.dart`, `all_views_validation_test.dart`
- [x] Dashboard muestra datos correctamente
- [x] Dinero / energía / posición visibles — `functional_views_test.dart`
- [x] Próximo partido mostrado

### Fase 2: Navegación Entre Vistas — ✅ CUBIERTA AUTOMÁTICAMENTE
Cada una de estas vistas tiene test de renderizado + interacción:
| Vista | Tests automáticos |
|-------|------------------|
| Plantilla | render, filtros por posición, tap→detalle (`all_views_validation`, `functional_views`) |
| Clasificación | tabla completa, ordenamiento, scroll |
| Finanzas | presupuesto, salarios, transacciones, coherencia cross-vista |
| Mercado | tabs, compra, sin fondos, valores positivos |
| Objetivos | lista, scroll, progreso |
| Entrenamientos | selector de foco, guardar plan |
| Tácticas | campo, formaciones válidas, XI obligatorio |
| Inbox/Noticias | mensajes, marcar leído, filtro por categoría |
| Club/Academia/Calendario/Competiciones | render + interacciones |

### Fase 3: Avanzar Jornadas — ✅ CUBIERTA AUTOMÁTICAMENTE
- Salarios deducidos, tabla actualizada, noticias generadas:
  `integration/season_flow_test.dart`, `comprehensive_system_validation_test.dart`
  (simulación de **20 temporadas completas** con estabilidad verificada),
  `long_term_stability_test.dart`

### Fase 4: Transferencias — ✅ CUBIERTA AUTOMÁTICAMENTE
- Ofertas IA entrantes/salientes, negociación, contraofertas, expiración,
  coherencia de fondos: `qa_transfer_balance_test.dart`,
  `market_engine_test.dart`, `inbox_engine_test.dart`,
  `financial_synchronization_and_risks_test.dart`

### Fase 5: UI/UX — 🔶 PARCIALMENTE MANUAL (así diseñado)
- Layouts/overlays/textos truncados: cubierto por golden tests básicos
- **PENDIENTE MANUAL:** contraste de color "a ojo", fluidez de transiciones,
  responsive en dispositivos físicos reales, teclado on-screen móvil

---

## 🐛 BUGS ENCONTRADOS (histórico)

### CRÍTICOS
*(Ninguno activo — los 5 críticos del INFORME_BUGS_2024.md fueron corregidos)*

### MAYORES
*Corregidos durante desarrollo:* ver INFORME_BUGS_2024.md (lista completa con fixes).

### MENORES
- "Bayern München (Ligue 1)" registrado el 16/08: **descartado** — verificado
  en código que seed+mapeo son correctos; fue typo del tester o BD residual.

---

## 🔧 QA PENDIENTE GENUINAMENTE MANUAL

1. [ ] Recorrer la app completa en un dispositivo Android/iOS físico
2. [ ] Verificar responsive tablet (golden tests solo cubren tamaños fijos)
3. [ ] Probar login email/contraseña con Firebase REAL tras habilitar el
       proveedor (ver instrucciones abajo) y verificar backup/restore cloud
4. [ ] Sensación de ritmo del partido (velocidad x1/x2/x3) en vivo
5. [ ] Contraste/legibilidad general en pantalla con luz solar

---

## ☁️ CONFIGURAR FIREBASE (bloqueo externo)

Guía completa paso a paso en **[docs/FIREBASE_SETUP.md](docs/FIREBASE_SETUP.md)**.

Resumen del estado actual (FIX-OFFLINE-FALLBACK, 2026-08-21):
- Con credenciales placeholder, la app arranca igual en **modo
  offline/invitado** y muestra un aviso no bloqueante en la pantalla de
  inicio. El login cloud y la sync quedan deshabilitados con mensajes claros.
- Para activar la nube: pegar credenciales reales en
  `lib/data/firebase/firebase_config.dart` + habilitar Email/Password en la
  consola (ver guía). No se requiere ningún cambio de código adicional.

Pasos mínimos en consola cuando toque:
1. https://console.firebase.google.com → tu proyecto
2. **Authentication → Sign-in method → Email/Password → Enable**
3. (Opcional, backups multi-dispositivo) crear **Firestore Database** con
   reglas que permitan `users/{uid}/**` solo al dueño autenticado.

---

## 📌 CONCLUSIONES

- El juego está funcionalmente sólido según la suite: economía coherente,
  simulación estable a 20 temporadas, transferencias balanceadas, todas las
  vistas navegables sin crash.
- La deuda real ya no es cantidad de testing sino **QA humano subjetivo**
  (Fase 5) y validación end-to-end con Firebase real.
