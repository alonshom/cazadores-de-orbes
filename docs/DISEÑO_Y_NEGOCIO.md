# Cazadores de Orbes: diseño, psicología del jugador y plan de negocio

## 1. Qué hace que un juego "enganche" y cómo lo aplica este juego

| Principio | Por qué funciona | Implementación en el juego |
|---|---|---|
| **Bucle central corto (core loop)** | Una acción simple que se repite cada pocos segundos y siempre da algo | Recoger orbes → vender → mejorar → recoger más rápido (ciclo de 10–30 s) |
| **Recompensa variable** | El cerebro libera más dopamina ante premios *impredecibles* que ante premios fijos | Orbes de 4 rarezas al azar, huevos con mascotas raras y lluvia dorada |
| **Progreso visible y constante** | Ver números subir da sensación de logro | Contador de monedas animado, barra de mochila, multiplicador ✨ y niveles |
| **Metas escalonadas** | Siempre hay un "siguiente objetivo" cerca | 3 mejoras, 5 zonas, 5 huevos y renacimientos infinitos |
| **Prestigio (renacer)** | Reiniciar con un bonus permanente renueva la diversión | Renacer da x2, x3, x4… y conservas mascotas y mejoras (se siente como ganar) |
| **"Jugo" / game feel** | El feedback audiovisual hace que cada acción se sienta bien | Números flotantes, combos con tono ascendente, monedas que vuelan al contador, confeti, destello y sacudida de cámara |
| **Colección** | El deseo de completar un set | 23 mascotas en 7 rarezas, incluidas 2 **SECRETAS** |
| **Casi-éxito y suspenso** | La anticipación es parte del placer | El huevo tiembla cada vez más antes de revelar y los rayos tienen el color de la rareza |
| **Garantía (pity)** | Evita la frustración, así que el jugador no abandona | Cada 60 aperturas sin suerte recibes lo más raro del huevo |
| **Prueba social y estatus** | Ver a otros con cosas raras genera deseo | Anuncios en el servidor de legendarios, anuncio en **todos los servidores** de secretos, mascotas visibles y tablero global |
| **Competencia multijugador** | Los orbes son compartidos | Si otro jugador llega primero, se lo lleva, lo que crea urgencia |
| **Juego social / viral** | Los amigos traen amigos | +10 % de orbes por cada amigo en el servidor (hasta +50 %) |
| **Hábito diario** | Rachas que no quieres romper | Racha de 7 días con premios crecientes; el día 7 da un boost |
| **Sesiones más largas** | Siempre hay un regalo "a punto" | Regalos a los 1, 3, 6, 10, 15, 25, 40 y 60 minutos, con insignia "!" |
| **Eventos con cita** | Razones para quedarse o volver | Lluvia de orbes dorados cada 7 minutos, avisada 1 minuto antes |
| **Fricción útil** | Un pequeño bloqueo motiva la mejora | La mochila se llena y aparece un aviso rojo pulsante, lo que lleva a mejorar o comprar Auto-Vender |
| **Móvil primero** | Más del 50 % de Roblox juega en móvil | Botones grandes, UI escalable, sin teclas obligatorias y botón "Ir a vender" |

## 2. Monetización

### Cómo ganas dinero en Roblox
1. **Game Passes** (compra única): x2 Orbes, VIP, Abrir x3, Súper Suerte, Auto-Vender y Mochila Gigante.
2. **Developer Products** (repetibles): bolsas de monedas que **escalan con tu progreso** (siempre valen la
   pena) y Boost x2.
3. **Premium Payouts**: Roblox te paga según el tiempo que los usuarios Premium pasan en tu juego. Por eso
   importan tanto los regalos por tiempo y la retención.
4. **Anuncios inmersivos** (Immersive Ads), si tu juego y tu público cumplen los requisitos.
5. **DevEx**: conviertes los Robux ganados en dinero real. La tasa estándar es de **0,0038 USD por Robux**, y
   necesitas mínimo 30.000 Robux ganados, más de 13 años y verificación. Desde junio de 2026 hay una tasa más
   alta (~+42 %) para lo que gastan los jugadores de EE. UU. mayores de 18. Revisa la página oficial porque
   las tasas cambian.

### Cuánto te queda de verdad
- Roblox se queda aproximadamente un **30 %** de cada venta de pase o producto (te llega ~70 % en Robux).
- Ejemplo: un pase de 199 R$ te deja ~139 R$, que son ≈ 0,53 USD.
- **Cálculo de referencia**: 2.000 jugadores diarios × 2 % que compra × 150 R$ de media son ~6.000 R$/día,
  ≈ 4.200 R$ netos, ≈ **16 USD/día ≈ 480 USD/mes**. Para crecer necesitas más tráfico (anuncios y
  actualizaciones) y mejor conversión. Son números ilustrativos, **no garantías**.

### Reglas que el juego ya cumple (¡importante para que no te lo eliminen!)
- **Probabilidades visibles antes de abrir** cada huevo, y se actualizan si tienes Súper Suerte. La garantía
  (pity) también se explica. Como las monedas se pueden comprar con Robux, los huevos cuentan como "ítems
  aleatorios pagados" según la política de Roblox.
- **PolicyService**: en regiones donde los ítems aleatorios pagados están restringidos, el juego oculta los
  paquetes de monedas y el pase de suerte.
- **Recibos idempotentes**: nunca se cobra sin entregar ni se entrega dos veces.
- No hay "pay-to-win" contra otros jugadores (no hay PvP); los pases aceleran el progreso.
- Ética: no uses temporizadores falsos ni presiones a menores. Un juego justo retiene más y no recibe
  reportes.

## 3. Plan de lanzamiento (paso a paso)

**Semana 1: pulir**
- [ ] Probar con 3–5 amigos, sesiones de 30 minutos. Anotar dónde se aburren y ajustar `Config.lua`.
- [ ] Sustituir los sonidos de relleno y añadir música.
- [ ] Mejorar el mapa: decoración (árboles, rocas o cristales del Creator Store) en cada zona.
- [ ] Crear pases y productos y pegar sus IDs.
- [ ] **Icono y miniaturas (thumbnails)**: son lo más importante para conseguir clics. Colores vivos, una
      mascota legendaria grande y texto corto ("¡MASCOTAS SECRETAS!").

**Semana 2: lanzar**
- [ ] Título con palabras clave: "Orb Hunters Simulator 🐾 PETS!" o "Cazadores de Orbes 🌟 Simulador".
- [ ] Descripción con las novedades en español e inglés (traduce la UI después para llegar a más mercado).
- [ ] **Anuncios patrocinados** (Ads Manager de Roblox): empieza con un presupuesto pequeño y mide el CTR
      de varias miniaturas.
- [ ] Crea un **grupo de Roblox** y un **Discord**, y dales un premio (p. ej., +10 % por unirse al grupo).
- [ ] Publica clips cortos en TikTok o YouTube Shorts de aperturas legendarias.

**Siempre: actualizar**
- Actualizaciones **semanales** (zona nueva, huevo nuevo o evento). El algoritmo de Roblox premia la
  retención y la actividad reciente.
- Eventos temáticos: Halloween, Navidad o fin de semana x2.
- Códigos promocionales en redes ("LANZAMIENTO" = boost), que generan comunidad.

## 4. Métricas a vigilar (Creator Dashboard → Analytics)

| Métrica | Objetivo inicial | Si va mal… |
|---|---|---|
| Retención D1 | > 20 % | El primer minuto es aburrido: da más premios al inicio |
| Retención D7 | > 5 % | Faltan metas a largo plazo: añade zonas, huevos y eventos |
| Tiempo de sesión | > 15 min | Ajusta los regalos por tiempo y el ritmo de precios |
| Conversión a pagador | 1–3 % | Mejora la oferta, el precio o el lugar donde aparece |
| ARPDAU | Sube con el tiempo | Prueba precios (A/B) |
| CTR de miniatura | > 3–5 % | Cambia la miniatura y el icono |

## 5. Próximas funciones recomendadas (por impacto)
1. **Intercambio de mascotas** entre jugadores (enorme para el aspecto social, pero exige bloqueo de
   sesión; migra a ProfileStore antes).
2. **Mascotas doradas/arcoíris**: combinar 5 iguales en una versión mejor (otro uso de los duplicados).
3. **Misiones diarias** ("recoge 500 orbes", "abre 10 huevos").
4. **Índice de mascotas** (colección completa = recompensa).
5. **Servidores VIP** y **Premium bonus** (+10 % para miembros Premium).
6. **Modelos 3D de mascotas** en lugar de esferas con emoji.
7. **Traducción** con la herramienta de localización de Roblox (inglés y portugués = mucho mercado).
