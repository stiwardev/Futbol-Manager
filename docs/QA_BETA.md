# Fútbol Manager · Validación para beta interna

## Última validación de rendimiento en el TECNO CAMON 40

Pasaron 819 pruebas locales en orden aleatorio con semilla 731. Flutter analyze terminó sin incidencias. Se generó el APK normal de depuración en build/app/outputs/flutter-apk/app-debug.apk. El paquete de pruebas Android se eliminó tras la ejecución.

| Recorrido | Desde Continuar hasta detectar el inicio | Hasta releer la partida |
| --- | ---: | ---: |
| Referencia debug, primera jornada | Sin medición separada | 38,73 s |
| Debug optimizado, primera jornada | 7,23 s | 8,32 s |
| Debug optimizado, segunda jornada | 10,32 s | 11,38 s |
| Profile optimizado, primera jornada | 3,51 s | 4,54 s |
| Profile optimizado, segunda jornada | 5,90 s | 6,92 s |

La última columna incluye un segundo de espera deliberada. En debug, la comparación equivalente de la primera jornada muestra una reducción del 78,5 %. El tiempo de desarrollo semanal pasó de 20,84 a 1,34 s y la fase de envejecimiento de 11,82 a 0,30 s. La referencia llegó a la jornada 2 y falló después al comprobar un desbordamiento horizontal de 8,1 píxeles. La fila de tarjetas sí desbordaba al combinar amarillas y rojas en las seis pruebas de pantalla. Se sustituyó el espacio fijo por columnas adaptables y se verificaron las seis combinaciones.

Se procesan páginas de 200 jugadores en orden de identificador. Se conserva el aislamiento por partida y se omiten retirados y bajas. Las instalaciones se consultan una vez y el declive evita escrituras si los atributos no cambian. Se verificaron cambios simultáneos de lesión y velocidad, reversión de una página con fallo de escritura y un conjunto de 456 filas que cambia de media sin duplicados.

Las dos ejecuciones finales en Android completaron dos jornadas consecutivas cada una. En cada ejecución se comprobó que los 20 partidos conservaron sus identificadores y terminaron, que el club se mantuvo y que se llegó a la jornada 3 con atributos válidos. Las lecturas se hicieron dentro del mismo proceso. Queda pendiente la reapertura tras cerrar el proceso.

En profile el mayor valor PSS entre 19 muestras fue 259,9 MiB. Es una observación puntual y no acredita la ausencia de fugas en carreras largas. Las decisiones de la IA, las lesiones y el mercado varían entre recorridos. No hay una medición previa en profile para comparar memoria o velocidad en ese modo.

Para repetir desde PowerShell 7 se puede usar el siguiente comando. Omitir -Profile ejecuta la variante de depuración. El script reserva el paquete com.futbolmanager.app.qa20261221 para datos desechables.

~~~powershell
./scripts/run_isolated_match.ps1 -Device ID_DEL_DISPOSITIVO -Profile
~~~

Los registros de estas mediciones se guardan en build/phoneqa (baseline.log, opt1.log, opt2.log, profile.log, profile-memory.log) y build/qa-beta (opt-final.log, opt-analysis.log, cards-before.log y optimized-apk.log). La instrumentación por fases se añadió solo a la copia de medición debug.

## Historial de validaciones

El análisis de Flutter terminó sin incidencias. Pasaron las 800 pruebas de partida y las 808 del código final con orden aleatorio y semilla 731. Se compiló el APK debug Android. La validación física posterior se detalla al final.

## Fallos y pruebas

- Comprar por 30 M y vender por 45 M daba −30 M para el objetivo financiero. El saldo corregido es +15 M. Finanzas y objetivos usan los movimientos registrados. Las ofertas antiguas sin asiento ya no aparecen como movimientos confirmados.
- Se separan ventas y compras por tipo y se convierten millones a euros antes de formatear el desglose. La prueba mixta comprueba 400 movimientos en memoria.
- Cobrar 6 M con −20 M conserva −14 M de deuda. Con 101 M, 50 solicitudes simultáneas de 10 M al repositorio consiguen 10 cargos y dejan 1 M. Esto cubre el método de descuento, no una negociación completa.
- Los filtros mensuales y de temporada excluyen fechas futuras. Se comprobaron 3800 fechas de jornada en 100 calendarios, incluidos años bisiestos. El reloj avanza por fechas civiles.
- Se fortalecieron las comprobaciones de guardado de entrenamiento, selección de Defensa, contenido de Cantera e iconos de vuelta. Algunas pruebas antiguas siguen registrando avisos sin fallar. Drift avisa de múltiples instancias durante pruebas en memoria.

## Repetición local

~~~powershell
flutter analyze --no-pub
flutter test --no-pub --test-randomize-ordering-seed=731 -r expanded
flutter build apk --debug --no-pub
~~~

Los registros de esta ejecución están en build/qa-beta. Consultar beta-result.log, beta-analysis.log y beta-apk.log. El fallo original se conserva en beta-before.log.

## Antes de distribuir

1. Completar las pruebas pendientes en Android aislado. Los helpers de integración vacían la base local. Probar creación de carrera, partido, fichaje, cierre forzado, reanudación, cambio de temporada y reinicio. Verificar fondos, plantilla y clasificación tras cada reapertura.
2. Probar errores a mitad de un fichaje y doble pulsación. Las compras directas modifican jugador, contrato, saldo y asiento en varios pasos. Queda riesgo de cambios parciales si se interrumpen.
3. Preparar firma propia para distribución. El proyecto usa firma de depuración incluso en release. Flutter avisa de futura incompatibilidad de Gradle y del plugin Android.
4. Mantener las copas fuera del alcance anunciado. El seguimiento de objetivos de copa aún no dispone de un campeón simulado.

## Primera validación física en TECNO CAMON 40, Android 16

Se ejecutó Flutter en modo debug sobre una copia independiente con paquete com.futbolmanager.app.qa20261221. Al finalizar, ADB no encontró paquetes futbolmanager instalados. El APK de integración inicia pruebas automáticas y no sirve para jugar.

| Recorrido | Resultado |
| --- | --- |
| Carrera nueva, liga española, 380 partidos y pestañas de inicio, buzón, noticias y ajustes | Aprobado |
| Tres ciclos de doble toque en buzón y regreso a inicio | Aprobado |
| Plantilla, tácticas, mercado, clasificación, finanzas, calendario, competiciones y objetivos | Sin excepciones de diseño detectadas por Flutter |
| Primera jornada y relectura de SQLite | Diez partidos finalizados con los mismos identificadores, un partido del usuario, mismo club y jornada 2 |
| Desarrollo semanal | 2629 jugadores procesados en el recorrido final |
| Pruebas locales tras los cambios | 809 aprobadas con semilla 731 y análisis limpio |

La primera carrera de prueba se ejecutó sin una instalación original presente. Al limpiar, Flutter intentó desinstalar el identificador original y recibió un error. Se alinearon el namespace, la actividad y el applicationId de la copia de QA. La primera prueba de partido se interrumpió por una diferencia de mayúsculas del botón. Una variante con una transacción adicional por lote falló sin diagnóstico concluyente y se descartó. Se mantuvo la transacción general del juego.

El desarrollo ahora usa las estadísticas reparadas en memoria antes de calcular la progresión y realiza una sola actualización por jugador en esa fase. Se añadió una prueba de regresión sobre atributos dañados.

El recorrido de jornada duró 83 s antes y 65 s en la última prueba. Son muestras individuales con marcadores y trazas diferentes. El tiempo medido desde Continuar hasta consultar la jornada 2 fue 43,214 s e incluye una espera de un segundo del test. Medir en modo profile antes de extrapolar al uso normal. Se observó una muestra de memoria PSS de unos 452 MiB durante la simulación en debug.

Queda pendiente comprobar reapertura tras cierre del proceso, fichajes completos y reinicio de carrera con otro club en el dispositivo. El recorrido de pantallas solo verifica apertura, retorno y errores de Flutter.

Para repetir la jornada en Android desde PowerShell 7 usar scripts/run_isolated_match.ps1 -Device ID_DEL_DISPOSITIVO. El script genera una copia nueva en build y requiere las dependencias en caché. Los registros de esta sesión están en build/phoneqa (first.log, visual.log, match2.log, match3.log y match4.log) y build/qa-beta (phone-final.log y phone-analysis.log).


