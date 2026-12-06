# Decoración con modelos del Creator Store

El mapa usa los modelos que pongas en **ServerStorage > Decoracion**. El código los clona, los escala al tamaño del personaje, los gira al azar, los apoya en el suelo y los reparte por las islas.
Si una carpeta está vacía, esa categoría sigue usando la decoración hecha por código. Puedes ir llenándolas de a poco.

## 1. Crear las carpetas (una sola vez)
En Studio abre **View > Command Bar**, pega esto y presiona Enter:

```lua
local ss=game:GetService("ServerStorage") local root=ss:FindFirstChild("Decoracion") or Instance.new("Folder",ss) root.Name="Decoracion" for _,t in ipairs({"Todos","Pradera","Desierto","Glaciar","Volcan","Cosmos"}) do local f=root:FindFirstChild(t) or Instance.new("Folder",root) f.Name=t for _,c in ipairs({"Arboles","Frutales","Palmeras","Pinos","Cactus","Rocas","Flores","Arbustos","Casas","Farolas","Bancas","Puestos","Pozos","Hongos","Cristales","Ruinas"}) do if not f:FindFirstChild(c) then local g=Instance.new("Folder") g.Name=c g.Parent=f end end end print("Listo")
```

Rojo no toca ServerStorage, así que las carpetas y los modelos se guardan en tu archivo .rbxl. Guarda el lugar con Ctrl+S.

## 2. Estructura
```
ServerStorage
└── Decoracion
    ├── Todos      ← sirve para TODAS las islas (si la isla no tiene la suya)
    ├── Pradera    (isla 1)
    ├── Desierto   (isla 2)
    ├── Glaciar    (isla 3)
    ├── Volcan     (isla 4)
    └── Cosmos     (isla 5)
        └── Arboles, Frutales, Palmeras, Pinos, Cactus, Rocas, Flores, Arbustos,
            Casas, Farolas, Bancas, Puestos, Pozos, Hongos, Cristales, Ruinas
```
Puedes poner varios modelos en una carpeta. El juego elige uno al azar cada vez, lo que da más variedad.

## 3. Cómo meter un modelo
1. Abre **Toolbox** (View > Toolbox) y luego **Creator Store > Models**.
2. Busca, haz clic en el modelo y se insertará en Workspace.
3. Arrástralo en el Explorer a la carpeta correcta, por ejemplo `Decoracion/Pradera/Arboles`.
4. No importa su tamaño ni su posición, el código lo arregla.

## 4. Qué buscar (búsquedas en inglés)
| Carpeta | Búsqueda sugerida | Tamaño final |
|---|---|---|
| Arboles | `low poly tree`, `stylized tree` | 22 studs de alto |
| Frutales | `apple tree`, `orange tree` | 18 |
| Palmeras | `palm tree` | 22 |
| Pinos | `pine tree`, `snowy pine` | 26 |
| Cactus | `cactus` | 12 |
| Rocas | `rock`, `boulder` | 5 |
| Flores | `flower patch`, `flowers` | 1.8 |
| Arbustos | `bush`, `shrub` | 7 (se pueden atravesar para esconderse) |
| Casas | `stylized house`, `cottage`, `medieval house` | 18 |
| Farolas | `street lamp`, `lantern post` | 12 (si no trae luz, se le pone una) |
| Bancas | `bench`, `park bench` | 3.5 |
| Puestos | `market stall` | 9 |
| Pozos | `well` | 9 |
| Hongos | `mushroom` | 3 |
| Cristales | `crystal`, `ice crystal` | 10 |
| Ruinas | `ruins`, `pillar ruins` | 10 |

El personaje mide unos 5 studs.

## 5. Consejos
- **Un solo estilo.** Elige todo "low poly" o todo "stylized" y, si puedes, del mismo creador. Mezclar estilos se ve mal.
- **Creadores verificados.** Prefiere modelos con el check azul y muchos likes.
- **Seguridad.** El código borra automáticamente todos los scripts y sonidos de los modelos, porque los modelos gratis a veces traen virus. Aun así, evita modelos sospechosos.
- **Lag.** Prefiere modelos de pocas piezas. Un árbol "realista" de 2000 piezas repetido 40 veces da lag en celulares.
- **Casas.** Busca casas que tengan la puerta en el frente. El código las gira para que miren al centro del pueblo, pero no puede saber dónde está la puerta.
- En **Output** verás `[World] Modelos del Creator Store usados: N`.

## Estilo de bloques (v12)
Desde la v12 el mapa usa bloques de plástico con studs: suelo en cuadros de dos tonos, colinas escalonadas y la decoración hecha por código convertida a bloques. Los modelos low poly ya no combinan tanto. Busca modelos **voxel** o **blocky** (por ejemplo `voxel tree`, `blocky house`, `lego tree`) o deja las carpetas vacías para usar la decoración de bloques por código.
