# 🌟 Cazadores de Orbes — juego para Roblox (multijugador, en línea)

Un **simulador de recolección** original: corres por el mapa absorbiendo orbes brillantes con tu imán.
Luego vendes por monedas, mejoras tu equipo, abres huevos de mascotas, desbloqueas mundos nuevos y renaces
para ganar multiplicadores permanentes. Todos los jugadores del servidor compiten por los mismos orbes y ven
las mascotas de los demás.

Todo (mapa, interfaz, efectos) se crea **por código**. No tienes que modelar nada para empezar a jugar.

## 📁 Estructura

```
default.project.json         ← proyecto Rojo
src/shared/Config.lua        ← TODO el balance: precios, mascotas, probabilidades, pases, sonidos
src/shared/Util.lua          ← formateo de números (1.2K, 3.4M…)
src/server/init.server.lua   ← servidor: remotes, enrutado seguro de acciones, ciclo de jugador
src/server/DataService.lua   ← guardado (DataStore) con reintentos y autoguardado
src/server/Stats.lua         ← multiplicadores, capacidad, "foto" del estado
src/server/WorldService.lua  ← mapa de 5 zonas, orbes, recolección, venta y lluvia dorada
src/server/ProgressionService.lua ← mejoras, zonas y renacimientos
src/server/PetService.lua    ← huevos (con garantía), equipar, borrar y anuncios globales
src/server/RewardService.lua ← racha diaria, regalos por tiempo jugado y bonus de amigos
src/server/MonetizationService.lua ← pases, productos y recibos idempotentes; PolicyService
src/server/LeaderboardService.lua  ← leaderstats + tablero global top 10
src/client/init.client.lua   ← cliente: estado, puertas, chat VIP
src/client/UI.lua            ← HUD y paneles (Tienda, Mascotas, Huevo, Renacer, Regalos, Pases)
src/client/Effects.lua       ← "jugo": combos, monedas volando, confeti y animación de huevo
src/client/PetVisuals.lua    ← mascotas que siguen a cada jugador
docs/DISENO_Y_NEGOCIO.md     ← investigación, diseño, monetización y plan de lanzamiento
```

## 🚀 Cómo ponerlo en marcha

### Opción A: con Rojo (recomendada)
1. Instala [Roblox Studio](https://create.roblox.com/) y [Rojo](https://rojo.space/) (CLI y plugin de Studio).
2. En esta carpeta ejecuta `rojo serve`.
3. Abre en Studio un **Baseplate** vacío, **borra la Baseplate** y pulsa *Connect* en el plugin de Rojo.
4. Pulsa **Play**.

### Opción B: copiar y pegar a mano
1. En **ReplicatedStorage** crea una carpeta `Shared` con dos **ModuleScript**: `Config` y `Util`.
2. En **ServerScriptService** crea un **Script** llamado `Server` con el contenido de `init.server.lua`.
   Dentro de él (como hijos) crea los **ModuleScript** `DataService`, `Stats`, `MonetizationService`,
   `WorldService`, `ProgressionService`, `PetService`, `RewardService` y `LeaderboardService`.
3. En **StarterPlayer → StarterPlayerScripts** crea un **LocalScript** llamado `Client` con `init.client.lua`.
   Dentro de él crea los **ModuleScript** `Effects`, `PetVisuals` y `UI`.
4. Borra la Baseplate y pulsa **Play**.

### Para que se guarde el progreso
*Game Settings → Security → Enable Studio Access to API Services* (después de publicar el juego).

### Probar multijugador en Studio
*Test → Clients and Servers → 2–3 jugadores → Start*.

## 💰 Activar la monetización
1. Publica el juego (*File → Publish to Roblox*).
2. En [create.roblox.com](https://create.roblox.com/) → tu experiencia → **Monetization**:
   - **Passes**: crea x2 Orbes, VIP, Abrir x3, Súper Suerte, Auto-Vender y Mochila Gigante.
   - **Developer Products**: crea las 3 bolsas de monedas y el Boost x2 de 30 minutos.
3. Copia cada **ID** en `Config.GamePasses` / `Config.DevProducts` (el campo `Id`).
4. Para probar los pases sin pagar en Studio: `Config.StudioGrantAllPasses = true`.

## 🔊 Sonidos y música
`Config.Sounds` usa sonidos incluidos en Roblox como relleno. Para que se sienta mucho mejor, busca en el
**Creator Store** (pestaña Audio) sonidos de "pop", "coin", "level up", "reveal" y una música alegre. Pega sus
`rbxassetid://ID`.

## ⚠️ Nota honesta
El código está escrito y revisado con cuidado, pero **no se pudo ejecutar dentro de Roblox Studio** desde este
entorno. Si al darle Play aparece un error en la ventana **Output**, cópiamelo y lo corrijo.
