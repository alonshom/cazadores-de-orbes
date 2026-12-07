# 🎵 Sonidos y música

Todos los audios están en la carpeta **`audio`** del proyecto. Se hicieron con tu cuenta de pago de ElevenLabs, que permite usarlos comercialmente, así que no tienen problemas de copyright.

| Archivo | Cuándo suena |
|---|---|
| Collect.mp3 | al recoger un orbe (sube de tono con el combo) |
| CollectGold.mp3 | al recoger un orbe dorado |
| Sell.mp3 | al vender |
| Click.mp3 | al apretar cualquier botón |
| Open.mp3 | al abrir un menú |
| Error.mp3 | cuando algo no se puede (falta dinero, etc.) |
| BagFull.mp3 | cuando la mochila se llena |
| HatchShake.mp3 | el huevo tiembla |
| Reveal.mp3 | el huevo se abre (también al fusionar) |
| Rare.mp3 | sale una mascota legendaria o mejor |
| PetEquip.mp3 | al equipar mascotas |
| Upgrade.mp3 | al comprar una mejora |
| Unlock.mp3 | al desbloquear una isla |
| Rebirth.mp3 | al renacer |
| Chest.mp3 | cofres, regalos y misiones |
| Swing.mp3 / Hit.mp3 / KO.mp3 | combate |
| Ambience.ogg | olas del mar de fondo (en bucle) |
| MusicPradera.ogg … MusicCosmos.ogg | una canción por isla; cambia suavemente al cruzar de isla |

La música y las olas ya vienen preparadas para repetirse sin cortes y con el volumen igualado.

## Cómo subirlos a Roblox (una sola vez)

1. En Roblox Studio abre **Ver → Administrador de recursos** (*View → Asset Manager*).
2. Haz clic en el botón **Importación masiva** (*Bulk Import*), el ícono con la flecha hacia arriba.
3. Ve a la carpeta `cazadores-de-orbes\audio`, selecciona **todos** los archivos (Ctrl + A) y haz clic en **Abrir**.
4. Espera a que terminen de subirse. Roblox los revisa en unos minutos.
5. Pídele a Claude (el de tu PC) que copie los IDs a `src/shared/Config.lua`. El prompt está más abajo.

> ⚠️ Roblox limita cuántos audios puedes subir al mes. Con la cuenta verificada con ID el límite es alto, pero sin verificar es mucho menor. Si no te deja subir todos, sube primero estos: Collect, Sell, Click, Open, HatchShake, Reveal, Rare, PetEquip y MusicPradera.

### Prompt para Claude (en tu PC)

```
Subí los audios de la carpeta audio con Bulk Import en el Asset Manager de Studio.
Ayúdame a poner sus IDs en src/shared/Config.lua:
- Config.Sounds: cada clave con el audio del mismo nombre.
- Config.Music: Meadow=MusicPradera, Desert=MusicDesierto, Ice=MusicGlaciar, Volcano=MusicVolcan, Cosmos=MusicCosmos.
Formato: "rbxassetid://NUMERO".
Para leer los IDs: inserta en Workspace los audios del Asset Manager (o pídeme que copie cada ID con clic derecho → Copy ID), lee el SoundId de cada uno y luego borra esos Sound de prueba.
Después dale Play y confirma que suenan.
```

## Ajustar volúmenes

En `Config.lua`:
- `Config.SoundVolumes` controla cada efecto (de 0 a 1).
- `Config.MusicVolume` controla la música.

En el juego, el botón 🎵 (bajo VENDER) silencia o activa la música.

## v16: música de las 3 islas nuevas

| Archivo | Isla | Clave en `Config.Music` |
|---|---|---|
| `audio/MusicBosque.ogg` | Bosque Encantado | `Forest` |
| `audio/MusicDulce.ogg` | Reino Dulce | `Candy` |
| `audio/MusicCelestial.ogg` | Palacio Celestial | `Sky` |

Súbelos igual que los otros (Gestor de recursos → Importar) y pega sus IDs.
Mientras estén vacíos, esas islas usan la música de otra isla parecida.
