# Cómo cobrar Robux en Cazadores de Orbes

## ¿A quién le llega el dinero?

Todo lo que se compra dentro del juego le llega **automáticamente a la cuenta dueña del juego**, o sea a ti. No hace falta escribir código para eso: Roblox lo hace solo.

El juego ya tiene listo el código de compra (`MonetizationService.lua`). Hoy aparece "Configura el ID…" por una sola razón: **los pases y productos todavía no existen en Roblox**. Tienes que crearlos y pegar su número (ID) en `src/shared/Config.lua`.

- **Lo que te queda:** por cada venta recibes cerca del **70 %** de los Robux; Roblox se queda con el resto.
- **Cuándo llegan:** los Robux aparecen como "pendientes" unos días y después pasan a tu saldo.
- **Pasarlos a dinero real:** se hace con **DevEx** (Developer Exchange) en create.roblox.com. Para usarlo necesitas:
  - tener 13 años o más,
  - una cuenta verificada,
  - un mínimo de Robux ganados (revisa el mínimo actual en la página de DevEx).

## Paso 1: Pases del juego (Game Passes)

Un pase se paga **una sola vez** y dura para siempre.

1. Entra a **create.roblox.com** y abre **Creaciones**.
2. Haz clic en tu juego **Recoge orbes**.
3. En el menú de la izquierda, entra a **Monetización** y luego a **Pases**.
4. Haz clic en **Crear un pase**.
5. Sube una imagen cuadrada (puede ser el ícono del juego), escribe el **Nombre** y la **Descripción** de la tabla de abajo y haz clic en **Crear pase**.
6. Abre el pase que creaste. En **Ventas**, activa **"Artículo en venta"**, escribe el **precio** de la tabla y haz clic en **Guardar**.
7. Copia el **ID**: es el número largo que aparece en la dirección de la página (o en el menú **⋯ → Copiar ID del recurso**).
8. Repite los pasos 4 a 7 para cada pase de la tabla.

| Clave en Config | Nombre | Precio | Descripción |
|---|---|---|---|
| DoubleOrbs | x2 Orbes | 199 | Duplica TODOS los orbes para siempre. |
| VIP | VIP | 299 | +20 % orbes, +2 mascotas equipadas, +40 de inventario y etiqueta VIP. |
| TripleHatch | Abrir x3 | 149 | Abre 3 huevos de golpe. |
| Lucky | Súper Suerte | 199 | x2 probabilidad de mascotas Raras o mejores. |
| AutoSell | Auto-Vender | 79 | Vende solo cuando tu mochila se llena. |
| BigBackpack | Mochila Gigante | 99 | x3 capacidad de mochila. |
| Teleporter | Teletransporte | 99 | Viaja gratis entre tus islas desde las plataformas 🌀. |

## Paso 2: Productos (Developer Products)

Un producto se puede comprar **muchas veces**.

1. En el mismo menú, entra a **Monetización** y luego a **Productos para desarrolladores**.
2. Haz clic en **Crear un producto para desarrolladores**.
3. Escribe el nombre, la descripción y el precio de la tabla de abajo, y haz clic en **Crear**.
4. Copia el **ID** del producto.
5. Repite los pasos 2 a 4 para cada producto de la tabla.

| Clave en Config | Nombre | Precio | Qué da |
|---|---|---|---|
| CoinsS | Bolsa de monedas | 19 | Monedas (crecen con tu isla y tus renacimientos) |
| CoinsM | Cofre de monedas | 69 | Monedas x6 |
| CoinsL | Bóveda de monedas | 249 | Monedas x26 |
| Boost30 | Boost x2 (30 min) | 39 | Orbes x2 durante 30 minutos |
| Slot1 | +1 casilla de mascota | 49 | +1 mascota equipada para siempre |
| Slot2 | +2 casillas de mascota | 89 | +2 mascotas equipadas para siempre |
| TeleportOnce | Viaje de teletransporte | 9 | Un viaje desde la plataforma 🌀 |
| StarsS | Puñado de estrellas | 35 | 15 ⭐ (para el huevo de skins) |
| StarsL | Saco de estrellas | 149 | 80 ⭐ |
| SkinBlueFire | Skin Fuego Azul | 129 | Skin exclusiva Mítica |
| SkinLivingGalaxy | Skin Galaxia Viva | 129 | Skin exclusiva Mítica |
| SkinRoyalGhost | Skin Fantasma Real | 249 | Skin exclusiva Secreta |
| WSkinBlueDragon | Skin de arma Dragón Azul | 99 | Skin de arma exclusiva |
| WSkinDivineRay | Skin de arma Rayo Divino | 179 | Skin de arma exclusiva (arcoíris) |

## Paso 3: Pegar los IDs en el juego

1. Abre `src/shared/Config.lua`.
2. Busca `Config.GamePasses` y `Config.DevProducts`.
3. En cada línea, cambia `Id = 0` por el número que copiaste. Por ejemplo:
   `DoubleOrbs = { Id = 123456789, ... }`
4. Guarda el archivo. Rojo lo sincroniza solo con Studio.
5. Publica el juego (**Archivo → Publicar en Roblox**).

> **Importante:** el **precio** que se cobra es el que pusiste en create.roblox.com. El número `Robux =` en Config solo se usa para mostrar el precio en los botones, así que deja los dos iguales.

## Paso 4: Probar sin gastar

- En Studio, las compras son de prueba: Roblox muestra la ventana de compra, pero no cobra.
- Si quieres probar todos los pases sin comprarlos, cambia `Config.StudioGrantAllPasses = true`. **Vuelve a ponerlo en `false` antes de publicar.**

## Por qué estos precios

- Los pases cuestan entre 79 y 299 Robux, como en los simuladores populares. Los más fuertes (x2 Orbes y VIP) son los más caros.
- Los paquetes grandes dan más monedas por cada Robux, para que comprar el grande valga la pena.
- El viaje suelto cuesta 9 R$. Después de 11 viajes ya conviene el pase (99 R$), y eso empuja a comprarlo.
