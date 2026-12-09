--[[
	WorldService — construye un archipiélago de ISLAS FLOTANTES en el cielo
	(cada una con su "raíz" de roca colgante según la temática, cascadas que
	caen al vacío y puentes entre ellas), lo decora según el tema de cada
	isla, hace aparecer orbes compartidos y botín de PvP, y valida la
	recolección en el servidor.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Util = require(ReplicatedStorage.Shared.Util)

local World = {}
local Deps
local Map, Decor, OrbFolder
local Ground -- suelo de bloques con studs (se puede detectar con rayos al instante)
local Roots -- raíces de roca bajo las islas flotantes
local orbs = {} -- [part] = { Zone, Value, Color, Golden, Fixed }
local zoneCount = {}
local lastFullWarn = {}
local lastGoSell = {}
local lastZone = {} -- última isla (desbloqueada) donde estuvo cada jugador: ahí reaparece si se cae al vacío
local rng = Random.new()

local R = Config.IslandRadius
local D = math.min(2.6, (R / 85) ^ 2) -- cuánto más grande es la isla que el diseño original (más decoración)
local zoneCenter = Config.ZoneCenter
local padY = {} -- altura real del suelo bajo cada punto de venta
local buildBridge, buildEgg -- (definidas más abajo)
local BRIDGES = {} -- { a, b, width } de cada puente (el borde de las islas deja hueco ahí)
local spawnY = 0
World.ZoneCenter = zoneCenter

local M = Enum.Material
local THEMES = {
	-- Pradera: suelo plano verde (Ground) en vez de pasto 3D en toda la isla = menos lag
	Meadow = { Top = M.Ground, Shore = M.Sand, Hill = M.LeafyGrass },
	Desert = { Top = M.Sand, Shore = M.Sandstone, Hill = M.Sandstone },
	Ice = { Top = M.Snow, Shore = M.Glacier, Hill = M.Glacier },
	Volcano = { Top = M.Basalt, Shore = M.Rock, Hill = M.Basalt },
	Cosmos = { Top = M.Slate, Shore = M.Asphalt, Hill = M.Slate },
	Forest = { Top = M.LeafyGrass, Shore = M.Mud, Hill = M.LeafyGrass },
	Candy = { Top = M.Pavement, Shore = M.Sand, Hill = M.Pavement },
	Sky = { Top = M.Snow, Shore = M.Glacier, Hill = M.Snow },
}

local function make(class, props)
	local inst = Instance.new(class)
	local parent = props.Parent
	for k, v in pairs(props) do
		if k ~= "Parent" then
			inst[k] = v
		end
	end
	inst.Parent = parent
	return inst
end

local function block(props)
	props.Anchored = true
	props.TopSurface = Enum.SurfaceType.Smooth
	props.BottomSurface = Enum.SurfaceType.Smooth
	return make("Part", props)
end

local function deco(props)
	props.Parent = props.Parent or Decor
	props.CanQuery = false
	props.CastShadow = props.CastShadow ~= false
	return block(props)
end

-- Los tamaños se piden "en píxeles" por costumbre, pero se convierten a STUDS:
-- así el cartel se achica con la distancia y no tapa la pantalla.
local PX_PER_STUD = 40
local function billboard(parent, text, color, size, offset, maxDistance)
	local gui = make("BillboardGui", {
		Size = UDim2.fromScale((size and size.X or 260) / PX_PER_STUD, (size and size.Y or 80) / PX_PER_STUD),
		StudsOffset = offset or Vector3.new(0, 4, 0),
		MaxDistance = maxDistance or 140,
		LightInfluence = 0,
		Parent = parent,
	})
	local label = make("TextLabel", {
		Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = text, TextScaled = true,
		Font = Enum.Font.FredokaOne, TextColor3 = color or Color3.new(1, 1, 1), Parent = gui,
	})
	make("UIStroke", { Thickness = 2, Transparency = 0.2, Parent = label })
	return gui, label
end

---------------------------------------------------------------------------
-- TERRENO
---------------------------------------------------------------------------
local raycastParams = RaycastParams.new()
raycastParams.FilterType = Enum.RaycastFilterType.Include

-- Colinas y lagunas que vamos creando (para calcular la altura sin depender del rayo)
local hills = {} -- { pos, radius }
local ponds = {} -- { pos, radius }

-- Altura del suelo en x,z. nil si cae al agua.
-- OJO: el terreno recién creado con Fill* NO siempre es detectable por un rayo
-- en el mismo instante. Por eso, si el rayo no encuentra nada, se calcula con la
-- forma conocida de las islas (planas a la altura 0) + las colinas.
local function groundAt(x, z)
	raycastParams.FilterDescendantsInstances = { workspace.Terrain, Ground }
	local hit = workspace:Raycast(Vector3.new(x, 120, z), Vector3.new(0, -200, 0), raycastParams)
	if hit then
		if hit.Material == M.Water then
			return nil
		end
		return hit.Position.Y
	end
	local p = Vector3.new(x, 0, z)
	local onLand = false
	for i = 1, #Config.Zones do
		for _, shape in ipairs(Config.ZoneShapes(i)) do
			if Vector2.new(x - shape.Pos.X, z - shape.Pos.Z).Magnitude <= shape.R then
				onLand = true
			end
		end
	end
	if not onLand then
		return nil
	end
	for _, pond in ipairs(ponds) do
		if Vector2.new(x - pond[1].X, z - pond[1].Z).Magnitude <= pond[2] then
			return nil
		end
	end
	local y = 0
	for _, h in ipairs(hills) do
		local d = Vector2.new(x - h[1].X, z - h[1].Z).Magnitude
		if d < h[2] then
			y = math.max(y, h[1].Y + math.sqrt(h[2] * h[2] - d * d))
		end
	end
	return y
end
World.GroundAt = groundAt

local function buildSea()
	local T = workspace.Terrain
	T:Clear()
	local first, last = zoneCenter(1), zoneCenter(#Config.Zones)
	-- (v18: ya no hay mar: las islas flotan en el cielo; abajo solo hay cielo y nubes)
	local _ = first and last
	T.WaterColor = Color3.fromRGB(20, 165, 200)
	T.WaterTransparency = 0.55
	T.WaterReflectance = 0.35
	T.WaterWaveSize = 0.2
	T.WaterWaveSpeed = 8

	T:SetMaterialColor(M.Grass, Color3.fromRGB(95, 190, 75))
	T:SetMaterialColor(M.Ground, Color3.fromRGB(110, 185, 80))
	T:SetMaterialColor(M.LeafyGrass, Color3.fromRGB(85, 165, 70))
	T:SetMaterialColor(M.Pavement, Color3.fromRGB(225, 215, 190))
	T:SetMaterialColor(M.Cobblestone, Color3.fromRGB(170, 165, 150))
	T:SetMaterialColor(M.Sand, Color3.fromRGB(240, 215, 150))
	T:SetMaterialColor(M.Sandstone, Color3.fromRGB(215, 160, 95))
	T:SetMaterialColor(M.Snow, Color3.fromRGB(240, 248, 255))
	T:SetMaterialColor(M.Glacier, Color3.fromRGB(150, 210, 245))
	T:SetMaterialColor(M.Basalt, Color3.fromRGB(55, 45, 45))
	T:SetMaterialColor(M.Rock, Color3.fromRGB(95, 80, 75))
	T:SetMaterialColor(M.Slate, Color3.fromRGB(75, 55, 130))
	T:SetMaterialColor(M.Asphalt, Color3.fromRGB(40, 30, 70))

	make("Clouds", { Cover = 0.55, Density = 0.6, Color = Color3.new(1, 1, 1), Parent = T })
	-- pasto más corto para que no tape la vista (también puedes cambiarlo en
	-- Studio: Workspace > Terrain > GrassLength)
	pcall(function()
		T.GrassLength = Config.GrassLength
	end)
end

local reserved = {} -- { {pos, radius} }

local function isFree(pos, radius)
	for _, r in ipairs(reserved) do
		local d = Vector2.new(pos.X - r[1].X, pos.Z - r[1].Z).Magnitude
		if d < radius + r[2] then
			return false
		end
	end
	return true
end

local function reserve(pos, radius)
	table.insert(reserved, { pos, radius })
end

-- Direcciones de los puentes desde la isla principal (para no taparlos con colinas ni árboles)
local BRIDGE_ANGLES = { 0, math.pi }
for _, islet in ipairs(Config.Islets) do
	if not islet.From then -- (los islotes encadenados salen de otro islote, no de la isla)
		table.insert(BRIDGE_ANGLES, math.atan2(islet.Offset.Z, islet.Offset.X))
	end
end
local function nearBridge(a, tolerance)
	for _, b in ipairs(BRIDGE_ANGLES) do
		local d = math.abs((a - b + math.pi) % (2 * math.pi) - math.pi)
		if d < (tolerance or 0.4) then
			return true
		end
	end
	return false
end


---------------------------------------------------------------------------
-- SUELO DE BLOQUES (estilo "juguete": cuadros de dos tonos con studs)
---------------------------------------------------------------------------
local TILE = 12 -- tamaño de cada baldosa
local FLOOR_Y = 0.2 -- altura de la superficie
local TILE_STYLE = {
	Meadow = { A = Color3.fromRGB(110, 205, 70), B = Color3.fromRGB(88, 185, 58), PathA = Color3.fromRGB(240, 205, 135), PathB = Color3.fromRGB(225, 188, 118),
		BeachA = Color3.fromRGB(250, 220, 145), BeachB = Color3.fromRGB(238, 204, 125), Dirt = Color3.fromRGB(150, 100, 60), Cap = Color3.fromRGB(105, 205, 65) },
	Desert = { A = Color3.fromRGB(250, 205, 105), B = Color3.fromRGB(238, 186, 85), PathA = Color3.fromRGB(225, 165, 100), PathB = Color3.fromRGB(210, 150, 88),
		BeachA = Color3.fromRGB(252, 228, 160), BeachB = Color3.fromRGB(242, 212, 140), Dirt = Color3.fromRGB(205, 135, 75), Cap = Color3.fromRGB(240, 185, 95) },
	Ice = { A = Color3.fromRGB(242, 250, 255), B = Color3.fromRGB(215, 235, 252), PathA = Color3.fromRGB(170, 215, 245), PathB = Color3.fromRGB(150, 200, 238),
		BeachA = Color3.fromRGB(165, 220, 248), BeachB = Color3.fromRGB(145, 205, 240), Dirt = Color3.fromRGB(120, 180, 230), Cap = Color3.fromRGB(250, 252, 255) },
	Volcano = { A = Color3.fromRGB(78, 60, 58), B = Color3.fromRGB(60, 46, 45), PathA = Color3.fromRGB(125, 75, 50), PathB = Color3.fromRGB(108, 64, 44),
		BeachA = Color3.fromRGB(95, 78, 72), BeachB = Color3.fromRGB(80, 65, 60), Dirt = Color3.fromRGB(55, 42, 40), Cap = Color3.fromRGB(255, 105, 35) },
	Cosmos = { A = Color3.fromRGB(95, 70, 165), B = Color3.fromRGB(76, 55, 142), PathA = Color3.fromRGB(150, 125, 225), PathB = Color3.fromRGB(132, 108, 210),
		BeachA = Color3.fromRGB(55, 44, 100), BeachB = Color3.fromRGB(46, 36, 86), Dirt = Color3.fromRGB(60, 45, 115), Cap = Color3.fromRGB(170, 120, 255) },
	Forest = { A = Color3.fromRGB(62, 150, 72), B = Color3.fromRGB(50, 130, 62), PathA = Color3.fromRGB(160, 118, 80), PathB = Color3.fromRGB(144, 104, 70),
		BeachA = Color3.fromRGB(125, 100, 72), BeachB = Color3.fromRGB(110, 88, 64), Dirt = Color3.fromRGB(95, 65, 42), Cap = Color3.fromRGB(80, 175, 85) },
	Candy = { A = Color3.fromRGB(255, 185, 218), B = Color3.fromRGB(250, 165, 205), PathA = Color3.fromRGB(255, 250, 235), PathB = Color3.fromRGB(245, 235, 212),
		BeachA = Color3.fromRGB(255, 222, 160), BeachB = Color3.fromRGB(246, 206, 142), Dirt = Color3.fromRGB(125, 72, 45), Cap = Color3.fromRGB(255, 120, 185) },
	Sky = { A = Color3.fromRGB(150, 200, 255), B = Color3.fromRGB(128, 182, 250), PathA = Color3.fromRGB(255, 205, 80), PathB = Color3.fromRGB(245, 186, 60),
		BeachA = Color3.fromRGB(235, 240, 255), BeachB = Color3.fromRGB(215, 225, 250), Dirt = Color3.fromRGB(110, 130, 200), Cap = Color3.fromRGB(255, 255, 255) },
}

local function studs(part, allSides)
	part.Material = M.Plastic
	part.TopSurface = Enum.SurfaceType.Studs
	part.BottomSurface = Enum.SurfaceType.Inlet
	if allSides then
		part.FrontSurface = Enum.SurfaceType.Studs
		part.BackSurface = Enum.SurfaceType.Studs
		part.LeftSurface = Enum.SurfaceType.Studs
		part.RightSurface = Enum.SurfaceType.Studs
	end
	return part
end

local function floorBlock(size, pos, color, castShadow)
	local part = make("Part", { Anchored = true, Size = size, Position = pos, Color = color,
		CastShadow = castShadow == true, CanTouch = false, Parent = Ground })
	return studs(part, castShadow == true)
end

-- pathZones: { {kind="circle", pos, r} | {kind="seg", a, b, w} } (caminos y plazas de otro color)
local function onPath(p, pathZones)
	for _, z in ipairs(pathZones) do
		if z.kind == "circle" then
			if Vector2.new(p.X - z.pos.X, p.Z - z.pos.Z).Magnitude <= z.r then
				return true
			end
		else
			local a, b = Vector2.new(z.a.X, z.a.Z), Vector2.new(z.b.X, z.b.Z)
			local q = Vector2.new(p.X, p.Z)
			local ab = b - a
			local t = math.clamp((q - a):Dot(ab) / math.max(ab:Dot(ab), 0.01), 0, 1)
			if (q - (a + ab * t)).Magnitude <= z.w / 2 then
				return true
			end
		end
	end
	return false
end

local function buildFloor(i, st, pathZones, holes)
	local shapes = Config.ZoneShapes(i)
	local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
	for _, sh in ipairs(shapes) do
		minX, maxX = math.min(minX, sh.Pos.X - sh.R - 12), math.max(maxX, sh.Pos.X + sh.R + 12)
		minZ, maxZ = math.min(minZ, sh.Pos.Z - sh.R - 12), math.max(maxZ, sh.Pos.Z + sh.R + 12)
	end
	for ix = math.floor(minX / TILE), math.ceil(maxX / TILE) do
		for iz = math.floor(minZ / TILE), math.ceil(maxZ / TILE) do
			local p = Vector3.new(ix * TILE, 0, iz * TILE)
			local best = math.huge -- distancia al borde (negativo = dentro)
			for _, sh in ipairs(shapes) do
				best = math.min(best, Vector2.new(p.X - sh.Pos.X, p.Z - sh.Pos.Z).Magnitude - sh.R)
			end
			local inHole = false
			for _, h in ipairs(holes) do
				if Vector2.new(p.X - h[1].X, p.Z - h[1].Z).Magnitude < h[2] then
					inHole = true
				end
			end
			local checker = (ix + iz) % 2 == 0
			if inHole then
				continue
			elseif best <= -1 then
				local path = onPath(p, pathZones)
				local col = path and (checker and st.PathA or st.PathB) or (checker and st.A or st.B)
				floorBlock(Vector3.new(TILE, 4, TILE), Vector3.new(p.X, FLOOR_Y - 2, p.Z), col)
			elseif best <= 10 then
				-- playa: un escalón más abajo
				floorBlock(Vector3.new(TILE, 3, TILE), Vector3.new(p.X, FLOOR_Y - 2.9, p.Z), checker and st.BeachA or st.BeachB)
			end
		end
	end
end

-- Colina escalonada de bloques (tierra con "pasto" encima de cada escalón)
local function blockHill(pos, radius, st)
	local base = Vector3.new(math.floor(pos.X / 4 + 0.5) * 4, FLOOR_Y, math.floor(pos.Z / 4 + 0.5) * 4)
	local layers = rng:NextInteger(2, 3)
	for k = 1, layers do
		local w = math.floor(radius * 2 * (1 - (k - 1) * 0.3) / 4 + 0.5) * 4
		local d = math.floor(w * rng:NextNumber(0.75, 1) / 4 + 0.5) * 4
		local y0 = base.Y + (k - 1) * 4
		floorBlock(Vector3.new(w, 3.2, d), Vector3.new(base.X, y0 + 1.6, base.Z), st.Dirt, true)
		floorBlock(Vector3.new(w + 0.8, 0.8, d + 0.8), Vector3.new(base.X, y0 + 3.6, base.Z), st.Cap, true)
	end
end

local function buildIsland(i)
	local T = workspace.Terrain
	local c = zoneCenter(i)
	local themeName = Config.Zones[i].Theme
	local theme = THEMES[themeName]

	local _ = theme -- (la tierra de abajo ahora son raíces de roca: ver floatingRoot)
	local st = TILE_STYLE[themeName] or TILE_STYLE.Meadow
	local pathZones, holes = {}, {}

	-- plaza central y caminos (baldosas de otro color) en todas las islas
	table.insert(pathZones, { kind = "circle", pos = c, r = 30 })
	local function path(target, width)
		table.insert(pathZones, { kind = "seg", a = c, b = target, w = width + 2 })
	end
	path(c + Vector3.new(R + 2, 0, 0), 11)
	path(c + Vector3.new(-R - 2, 0, 0), 11)
	path(Config.SellPadPos(i), 9)

	if themeName == "Meadow" then
		for _, islet in ipairs(Config.Islets) do
			if not islet.From then
				path(c + islet.Offset.Unit * (R + 2), 9)
			end
		end
		path(Config.EggPos(i, 0), 9)
		path(c + Vector3.new(-55, 0, -55), 7)
		-- laguna con orilla de arena
		local pond = c + Vector3.new(60, 0, 60)
		reserve(pond, 20)
		table.insert(ponds, { pond, 17 })
		table.insert(holes, { pond, 15 })
		table.insert(pathZones, { kind = "circle", pos = pond, r = 22 }) -- orilla de arena
		T:FillCylinder(CFrame.new(pond + Vector3.new(0, -5, 0)), 6, 18, M.Sand)
		T:FillCylinder(CFrame.new(pond + Vector3.new(0, -6, 0)), 8, 15, M.Water)
	end
	buildFloor(i, st, pathZones, holes)

	-- colinas en el borde de la isla principal (nunca donde llegan los puentes)
	local placed = 0
	for _ = 1, 40 do
		if placed >= math.floor(R / 9) then
			break
		end
		local a = rng:NextNumber(0, math.pi * 2)
		if not nearBridge(a, 0.45) then
			placed += 1
			local r = rng:NextNumber(R - 8, R + 2)
			local hp, hr = c + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r), rng:NextNumber(10, 15)
			blockHill(hp, hr, st)
		end
	end
end

-- Punto libre en un círculo de tierra (center) entre minR y maxR del centro
local function spotAt(center, minR, maxR, radius, avoidBridges)
	for _ = 1, 30 do
		local a = rng:NextNumber(0, math.pi * 2)
		if not (avoidBridges and nearBridge(a, 0.3)) then
			local r = rng:NextNumber(minR, maxR)
			local x, z = center.X + math.cos(a) * r, center.Z + math.sin(a) * r
			local y = groundAt(x, z)
			local pos = y and Vector3.new(x, y, z)
			if pos and isFree(pos, radius) then
				reserve(pos, radius)
				return pos
			end
		end
	end
	return nil
end

-- Punto libre sobre la isla principal i (sin tapar los caminos de los puentes)
local function randomSpot(i, minR, maxR, radius)
	return spotAt(zoneCenter(i), minR, maxR, radius, true)
end

local function cylinderUp(pos, height, width, props)
	props.Shape = Enum.PartType.Cylinder
	props.Size = Vector3.new(height, width, width)
	props.CFrame = CFrame.new(pos + Vector3.new(0, height / 2, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	return deco(props)
end

local function ball(pos, size, color, material)
	return deco({ Shape = Enum.PartType.Ball, Size = Vector3.one * size, Position = pos, Color = color,
		Material = material or M.Grass, CanCollide = false })
end

---------------------------------------------------------------------------
-- MODELOS DEL CREATOR STORE
-- Pon modelos en ServerStorage > Decoracion > <Isla> > <Categoría>
--   Islas: Todos, Pradera, Desierto, Glaciar, Volcan, Cosmos ("Todos" sirve para cualquier isla)
--   Categorías: ver ASSET_SIZE abajo (Arboles, Casas, Rocas, Flores...)
-- El código los clona, los escala al tamaño del personaje, los gira y los
-- apoya en el suelo. Si una carpeta está vacía, se usa la decoración por código.
---------------------------------------------------------------------------
local ServerStorage = game:GetService("ServerStorage")
local THEME_FOLDER = { Meadow = "Pradera", Desert = "Desierto", Ice = "Glaciar", Volcano = "Volcan", Cosmos = "Cosmos",
	Forest = "Bosque", Candy = "Dulce", Sky = "Celestial" }
-- H = alto en studs (el personaje mide ~5), W = ancho máximo
local ASSET_SIZE = {
	Arboles = { H = 22, W = 18 }, Frutales = { H = 18, W = 16 }, Palmeras = { H = 22, W = 16 }, Pinos = { H = 26, W = 14 },
	Cactus = { H = 12, W = 8 }, Rocas = { H = 5, W = 9 }, Flores = { H = 1.8, W = 5 }, Arbustos = { H = 7, W = 10 },
	Casas = { H = 18, W = 20 }, Farolas = { H = 12, W = 3.5 }, Bancas = { H = 3.5, W = 7 }, Puestos = { H = 9, W = 9 },
	Pozos = { H = 9, W = 8 }, Hongos = { H = 3, W = 4 }, Cristales = { H = 10, W = 6 }, Ruinas = { H = 10, W = 16 },
}
local FIXED_SIZE = { Casas = true, Farolas = true, Bancas = true, Puestos = true, Pozos = true } -- sin variación de tamaño
local currentTheme = "Meadow"
-- Qué categorías de la carpeta "Todos" puede usar cada isla. Así no salen
-- árboles verdes en la nieve, la lava o el espacio: esas islas usan su propia
-- carpeta o, si está vacía, la decoración por código con sus colores.
local COMMON = { Rocas = true, Casas = true, Farolas = true, Bancas = true, Puestos = true, Pozos = true, Ruinas = true }
local TODOS_OK = {
	Meadow = "*",
	Desert = { Palmeras = true, Cactus = true },
	Ice = { Pinos = true, Cristales = true },
	Volcano = { Cristales = true },
	Cosmos = { Cristales = true },
	Forest = { Arboles = true, Pinos = true, Arbustos = true, Hongos = true, Flores = true },
	Candy = {},
	Sky = {},
}
local function todosAllowed(category)
	local ok = TODOS_OK[currentTheme]
	return ok == "*" or COMMON[category] or (ok and ok[category]) or false
end
local assetCache = {}
local assetsUsed = 0
local placedAssets = {} -- { model, sink } para reajustar al suelo cuando el terreno ya existe

local function assetList(category)
	local key = currentTheme .. "/" .. category
	if assetCache[key] == nil then
		local list = {}
		local root = ServerStorage:FindFirstChild("Decoracion")
		local function collect(folder)
			if folder then
				for _, item in ipairs(folder:GetChildren()) do
					if item:IsA("Model") or item:IsA("BasePart") then
						table.insert(list, item)
					end
				end
			end
		end
		if root then
			local themeFolder = root:FindFirstChild(THEME_FOLDER[currentTheme] or "")
			collect(themeFolder and themeFolder:FindFirstChild(category))
			if #list == 0 and todosAllowed(category) then
				local all = root:FindFirstChild("Todos")
				collect(all and all:FindFirstChild(category))
			end
		end
		assetCache[key] = list
	end
	return assetCache[key]
end

-- Caja real del modelo en el mundo: altura mínima/máxima y ancho
local function worldBounds(model)
	local minY, maxY = math.huge, -math.huge
	local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") and p.Transparency < 0.99 then
			local cf, s = p.CFrame, p.Size
			local r, u, l = cf.RightVector, cf.UpVector, cf.LookVector
			local ex = 0.5 * (math.abs(r.X) * s.X + math.abs(u.X) * s.Y + math.abs(l.X) * s.Z)
			local ey = 0.5 * (math.abs(r.Y) * s.X + math.abs(u.Y) * s.Y + math.abs(l.Y) * s.Z)
			local ez = 0.5 * (math.abs(r.Z) * s.X + math.abs(u.Z) * s.Y + math.abs(l.Z) * s.Z)
			local c = cf.Position
			minY, maxY = math.min(minY, c.Y - ey), math.max(maxY, c.Y + ey)
			minX, maxX = math.min(minX, c.X - ex), math.max(maxX, c.X + ex)
			minZ, maxZ = math.min(minZ, c.Z - ez), math.max(maxZ, c.Z + ez)
		end
	end
	if minY == math.huge then
		return nil
	end
	return minY, maxY, math.max(maxX - minX, maxZ - minZ)
end

-- Limpia el modelo: SIN scripts (los modelos gratis a veces traen scripts
-- maliciosos o con lag), todo anclado y sin sonidos.
local function prepareAsset(model, noCollide)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("LuaSourceContainer") or d:IsA("Sound") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d.Anchored = true
			d.CanQuery = false
			d.CanTouch = false
			if noCollide then
				d.CanCollide = false
			end
		end
	end
end

-- Pone un modelo de la categoría en "pos" (suelo). Devuelve el modelo o nil.
-- opts: Face = punto al que mira, NoCollide = true, Scale = multiplicador
local function useAsset(category, pos, opts)
	local list = assetList(category)
	if #list == 0 then
		return nil
	end
	opts = opts or {}
	local m = list[rng:NextInteger(1, #list)]:Clone()
	if m:IsA("BasePart") then
		local wrap = Instance.new("Model")
		wrap.Name = m.Name
		m.Parent = wrap
		wrap.PrimaryPart = m
		m = wrap
	end
	prepareAsset(m, opts.NoCollide)
	-- girar (al azar, o mirando a un punto) manteniendo el modelo derecho
	local yaw = CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
	if opts.Face then
		local dir = Vector3.new(opts.Face.X - pos.X, 0, opts.Face.Z - pos.Z)
		if dir.Magnitude > 0.1 then
			yaw = CFrame.lookAt(Vector3.zero, dir)
		end
	end
	local pivot = m:GetPivot()
	m:PivotTo(CFrame.new(pos) * yaw * (pivot - pivot.Position))
	-- escalar al tamaño correcto
	local size = ASSET_SIZE[category]
	local minY, maxY, width = worldBounds(m)
	if not minY then
		m:Destroy()
		return nil
	end
	local k = size.H / math.max(maxY - minY, 0.1)
	if width * k > size.W * 1.6 then
		k = size.W * 1.6 / math.max(width, 0.1)
	end
	if not FIXED_SIZE[category] then
		k *= rng:NextNumber(0.85, 1.15)
	end
	k *= opts.Scale or 1
	pcall(function()
		m:ScaleTo(m:GetScale() * k)
	end)
	-- apoyarlo en el suelo (un poquito enterrado para que no flote)
	local _, _, finalWidth
	minY, _, finalWidth = worldBounds(m)
	m:PivotTo(m:GetPivot() + Vector3.new(0, pos.Y - minY - (opts.Sink or 0.15), 0))
	m:SetAttribute("FromStore", true) -- el estilo de bloques no toca estos modelos
	m.Parent = Decor
	assetsUsed += 1
	table.insert(placedAssets, { m, opts.Sink or 0.15 })
	-- que no aparezcan orbes dentro del modelo
	reserve(pos, math.clamp(finalWidth * 0.35, 1, 7))
	return m
end

-- Cuando el terreno ya está listo, apoya cada modelo exactamente en el suelo
-- real (al crearlos, el rayo aún no veía el terreno y quedaban ~2 studs hundidos).
local function regroundAssets()
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { workspace.Terrain, Ground }
	local fixed = 0
	for _, entry in ipairs(placedAssets) do
		local m, sink = entry[1], entry[2]
		if m.Parent then
			local minY = worldBounds(m)
			local p = m:GetPivot().Position
			local hit = minY and workspace:Raycast(Vector3.new(p.X, minY + 30, p.Z), Vector3.new(0, -60, 0), params)
			-- solo los que están en el suelo (las rocas flotantes del Cosmos se quedan arriba)
			if hit and hit.Material ~= M.Water and math.abs(hit.Position.Y - (minY + sink)) < 5 then
				m:PivotTo(m:GetPivot() + Vector3.new(0, hit.Position.Y - sink - minY, 0))
				fixed += 1
			end
		end
	end
	print("[World] Modelos reajustados al suelo: " .. fixed)
end

-- Cilindro de "a" a "b" (tronco, rama)
local function segment(a, b, width, props)
	local len = (b - a).Magnitude
	props.Shape = Enum.PartType.Cylinder
	props.Size = Vector3.new(len + width * 0.3, width, width)
	props.CFrame = CFrame.lookAt((a + b) / 2, b) * CFrame.Angles(0, math.pi / 2, 0)
	return deco(props)
end

-- Grupo de hojas "low-poly": dos bloques girados al azar forman un poliedro
-- con muchas caras (se ve más natural que una esfera perfecta y no da lag)
local function clump(center, size, color, material, transparency)
	for k = 1, 2 do
		local part = deco({ Size = Vector3.new(size, size * rng:NextNumber(0.7, 0.85), size * rng:NextNumber(0.85, 1)),
			CFrame = CFrame.new(center) * CFrame.Angles(rng:NextNumber(0, 6.28), rng:NextNumber(0, 6.28), rng:NextNumber(0, 6.28)),
			Color = color:Lerp(Color3.new(0, 0, 0), (k - 1) * 0.08), Material = material or M.LeafyGrass, CanCollide = false })
		part.Transparency = transparency or 0
	end
end

local LEAF = { Color3.fromRGB(64, 140, 52), Color3.fromRGB(82, 160, 60), Color3.fromRGB(56, 125, 50), Color3.fromRGB(98, 168, 68) }
local BARK = Color3.fromRGB(102, 72, 48)

-- Árbol grande de verdad (el personaje mide ~5 studs; esto mide 18 a 26)
-- opts: { Leaf = {colores}, LeafMat, LeafTransparency, Trunk, TrunkMat, Fruits = {colores}, FruitMat }
local function bigTree(pos, s, opts)
	opts = opts or {}
	s = s or rng:NextNumber(0.9, 1.25)
	local h = 16 * s
	local bark = opts.Trunk or BARK
	local barkMat = opts.TrunkMat or M.Wood
	-- raíces que salen del suelo
	for k = 1, 4 do
		local a = k / 4 * math.pi * 2 + rng:NextNumber(-0.3, 0.3)
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		segment(pos + dir * 0.4 * s + Vector3.new(0, 1.4 * s, 0), pos + dir * 2.6 * s + Vector3.new(0, -0.2, 0), 0.9 * s,
			{ Color = bark, Material = barkMat, CanCollide = false }) -- (sin colisión: no te traban al caminar)
	end
	-- tronco en dos tramos con una leve inclinación
	local lean = Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1)) * 0.9 * s
	local p1 = pos + Vector3.new(0, h * 0.5, 0) + lean * 0.35
	local p2 = pos + Vector3.new(0, h * 0.85, 0) + lean
	segment(pos + Vector3.new(0, -0.5, 0), p1, 2.3 * s, { Color = bark, Material = barkMat })
	segment(p1, p2, 1.7 * s, { Color = bark, Material = barkMat })
	-- copa: un grupo arriba y 4 alrededor, cada uno con su rama
	local leaves = opts.Leaf or LEAF
	local mat, tr = opts.LeafMat or M.LeafyGrass, opts.LeafTransparency
	local tops = { p2 + Vector3.new(0, 3 * s, 0) }
	clump(tops[1], 10 * s, leaves[rng:NextInteger(1, #leaves)], mat, tr)
	local n = 4
	for k = 1, n do
		local a = k / n * math.pi * 2 + rng:NextNumber(-0.4, 0.4)
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local from = p1:Lerp(p2, rng:NextNumber(0.4, 0.9))
		local to = p2 + dir * 4.6 * s + Vector3.new(0, rng:NextNumber(-1.5, 1.5) * s, 0)
		segment(from, to, 0.8 * s, { Color = bark, Material = barkMat, CanCollide = false })
		clump(to + Vector3.new(0, 0.8 * s, 0), rng:NextNumber(6.5, 8) * s, leaves[rng:NextInteger(1, #leaves)], mat, tr)
		table.insert(tops, to)
	end
	-- frutas colgando DENTRO de la copa (lejos del suelo: no se confunden con orbes)
	if opts.Fruits then
		for k = 1, 7 do
			local base = tops[(k % #tops) + 1]
			local dir = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-1, -0.2), rng:NextNumber(-1, 1)).Unit
			deco({ Shape = Enum.PartType.Ball, Size = Vector3.one * 1.1 * s, Position = base + dir * 3.4 * s,
				Color = opts.Fruits[rng:NextInteger(1, #opts.Fruits)], Material = opts.FruitMat or M.SmoothPlastic, CanCollide = false })
		end
	end
end

local function tree(pos, s)
	if useAsset("Arboles", pos) then return end
	bigTree(pos, s)
end

-- Palmera alta con tronco curvo, hojas que caen y cocos
local function palm(pos)
	if useAsset("Palmeras", pos) then return end
	local s = rng:NextNumber(0.95, 1.3)
	local h = 20 * s
	local bend = Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1)).Unit
	local prev = pos + Vector3.new(0, -0.5, 0)
	local segs = 6
	for k = 1, segs do
		local t = k / segs
		local p = pos + Vector3.new(0, h * t, 0) + bend * (t * t) * 4 * s
		segment(prev, p, (1.7 - t * 0.6) * s, { Color = k % 2 == 0 and Color3.fromRGB(150, 112, 70) or Color3.fromRGB(130, 96, 60), Material = M.Wood })
		prev = p
	end
	local top = prev
	for k = 1, 8 do
		local a = k / 8 * math.pi * 2 + rng:NextNumber(-0.2, 0.2)
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local mid = top + dir * 4 * s + Vector3.new(0, 1.2 * s, 0)
		local tip = top + dir * 8.5 * s + Vector3.new(0, -2.5 * s, 0)
		for _, segPair in ipairs({ { top, mid }, { mid, tip } }) do
			local a0, b0 = segPair[1], segPair[2]
			deco({ Size = Vector3.new(2 * s, 0.2, (b0 - a0).Magnitude + 0.4), CFrame = CFrame.lookAt((a0 + b0) / 2, b0),
				Color = Color3.fromRGB(60, 150, 55):Lerp(Color3.fromRGB(110, 170, 60), rng:NextNumber()), Material = M.LeafyGrass, CanCollide = false })
		end
	end
	for k = 1, 3 do
		local a = k / 3 * math.pi * 2
		deco({ Shape = Enum.PartType.Ball, Size = Vector3.one * 1.3 * s, Position = top + Vector3.new(math.cos(a) * 0.9, -1, math.sin(a) * 0.9) * s,
			Color = Color3.fromRGB(100, 65, 35), Material = M.Wood, CanCollide = false })
	end
end

-- Cactus alto con brazos en codo y una florcita arriba
local function cactus(pos)
	if useAsset("Cactus", pos) then return end
	local s = rng:NextNumber(0.9, 1.3)
	local green = Color3.fromRGB(70, 145, 70)
	local h = 13 * s
	cylinderUp(pos + Vector3.new(0, -0.5, 0), h, 2.6 * s, { Color = green, Material = M.Grass })
	deco({ Shape = Enum.PartType.Ball, Size = Vector3.one * 2.6 * s, Position = pos + Vector3.new(0, h - 0.5, 0), Color = green, Material = M.Grass })
	deco({ Size = Vector3.new(0.9, 0.5, 0.9) * s, Position = pos + Vector3.new(0, h + 0.85 * s, 0), Color = Color3.fromRGB(255, 120, 170), Material = M.SmoothPlastic,
		CanCollide = false })
	for _, side in ipairs({ -1, 1 }) do
		local y = h * rng:NextNumber(0.35, 0.6)
		local elbow = pos + Vector3.new(side * 3.2 * s, y, 0)
		segment(pos + Vector3.new(0, y, 0), elbow, 1.7 * s, { Color = green, Material = M.Grass })
		local up = elbow + Vector3.new(0, rng:NextNumber(3, 5) * s, 0)
		segment(elbow, up, 1.7 * s, { Color = green, Material = M.Grass })
		deco({ Shape = Enum.PartType.Ball, Size = Vector3.one * 1.7 * s, Position = up, Color = green, Material = M.Grass })
	end
end

-- Pino alto con capas en forma de estrella (y nieve encima si es glaciar)
local function pine(pos, snowy)
	if useAsset("Pinos", pos) then return end
	local s = rng:NextNumber(0.95, 1.35)
	local h = 22 * s
	segment(pos + Vector3.new(0, -0.5, 0), pos + Vector3.new(0, h * 0.5, 0), 1.8 * s, { Color = Color3.fromRGB(85, 58, 40), Material = M.Wood })
	local green = Color3.fromRGB(38, 100, 62)
	local tiers = 5
	for k = 0, tiers - 1 do
		local w = (13 - k * 2.3) * s
		local y = (5 + k * 3.6) * s
		local spin = rng:NextNumber(0, 1)
		for n = 0, 1 do
			deco({ Size = Vector3.new(w, 2.8 * s, w), CFrame = CFrame.new(pos + Vector3.new(0, y, 0)) * CFrame.Angles(0, spin + n * math.pi / 4, 0),
				Color = green:Lerp(Color3.new(0, 0, 0), n * 0.08), Material = M.LeafyGrass, CanCollide = false })
		end
		if snowy then
			deco({ Size = Vector3.new(w * 0.72, 0.6 * s, w * 0.72), CFrame = CFrame.new(pos + Vector3.new(0, y + 1.6 * s, 0)) * CFrame.Angles(0, spin + math.pi / 8, 0),
				Color = Color3.fromRGB(245, 250, 255), Material = M.Snow, CanCollide = false })
		end
	end
	deco({ Size = Vector3.new(1.6, 3.5, 1.6) * s, CFrame = CFrame.new(pos + Vector3.new(0, (5 + tiers * 3.6) * s, 0)) * CFrame.Angles(0, math.rad(45), 0),
		Color = snowy and Color3.fromRGB(245, 250, 255) or green, Material = snowy and M.Snow or M.LeafyGrass, CanCollide = false })
end

-- Roca formada por 2-3 bloques girados (más natural)
local function rock(pos, color, material, size)
	if useAsset("Rocas", pos, { Sink = 0.6 }) then return end
	size = size or rng:NextNumber(4, 8)
	for k = 1, rng:NextInteger(2, 3) do
		local sz = size * (k == 1 and 1 or rng:NextNumber(0.45, 0.7))
		local off = k == 1 and Vector3.zero or Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1)).Unit * size * 0.6
		deco({ Size = Vector3.new(sz * rng:NextNumber(0.9, 1.3), sz * rng:NextNumber(0.6, 0.9), sz),
			CFrame = CFrame.new(pos + off + Vector3.new(0, sz * 0.2, 0)) * CFrame.Angles(rng:NextNumber(-0.4, 0.4), rng:NextNumber(0, 6), rng:NextNumber(-0.4, 0.4)),
			Color = color:Lerp(Color3.new(0, 0, 0), rng:NextNumber(0, 0.12)), Material = material or M.Rock })
	end
end

-- Grupo de cristales: uno grande y dos chicos inclinados
local function crystal(pos, color, size)
	if useAsset("Cristales", pos, { Sink = 0.4 }) then return end
	size = size or rng:NextNumber(7, 13)
	local main
	for k = 1, 3 do
		local h = size * (k == 1 and 1 or rng:NextNumber(0.4, 0.6))
		local off = k == 1 and Vector3.zero or Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1)).Unit * size * 0.22
		local part = deco({ Size = Vector3.new(h * 0.3, h, h * 0.3), Color = color, Material = M.Glass, Transparency = 0.2,
			CFrame = CFrame.new(pos + off + Vector3.new(0, h * 0.4, 0)) * CFrame.Angles(rng:NextNumber(-0.35, 0.35), rng:NextNumber(0, 6), rng:NextNumber(-0.35, 0.35)) })
		main = main or part
	end
	make("PointLight", { Color = color, Range = 12, Brightness = 0.7, Parent = main })
end

-- Flor: tallo + cabeza en forma de disco (NO esferas: así no se confunden con orbes)
local FLOWER_COLORS = { Color3.fromRGB(255, 120, 160), Color3.fromRGB(255, 230, 80), Color3.fromRGB(180, 130, 255), Color3.fromRGB(255, 255, 255), Color3.fromRGB(255, 130, 60) }
local function flower(p, col, h)
	deco({ Size = Vector3.new(0.15, h, 0.15), Position = p + Vector3.new(0, h / 2, 0), Color = Color3.fromRGB(70, 150, 60), Material = M.Grass, CanCollide = false })
	local tilt = CFrame.Angles(rng:NextNumber(-0.3, 0.3), rng:NextNumber(0, 6), rng:NextNumber(-0.3, 0.3))
	deco({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, 1.3, 1.3), CFrame = CFrame.new(p + Vector3.new(0, h, 0)) * tilt * CFrame.Angles(0, 0, math.pi / 2),
		Color = col, Material = M.SmoothPlastic, CanCollide = false })
	deco({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3, 0.5, 0.5), CFrame = CFrame.new(p + Vector3.new(0, h + 0.05, 0)) * tilt * CFrame.Angles(0, 0, math.pi / 2),
		Color = Color3.fromRGB(255, 200, 60), Material = M.SmoothPlastic, CanCollide = false })
end

local function flowers(pos)
	if useAsset("Flores", pos, { NoCollide = true }) then return end
	local col = FLOWER_COLORS[rng:NextInteger(1, #FLOWER_COLORS)]
	for _ = 1, 6 do
		flower(pos + Vector3.new(rng:NextNumber(-3, 3), 0, rng:NextNumber(-3, 3)), col, rng:NextNumber(1.3, 2.2))
	end
	-- hojitas de pasto
	for _ = 1, 4 do
		deco({ Size = Vector3.new(0.5, rng:NextNumber(1, 1.8), 0.1), CFrame = CFrame.new(pos + Vector3.new(rng:NextNumber(-3, 3), 0.6, rng:NextNumber(-3, 3)))
			* CFrame.Angles(rng:NextNumber(-0.3, 0.3), rng:NextNumber(0, 6), 0), Color = Color3.fromRGB(80, 160, 60), Material = M.Grass, CanCollide = false })
	end
end

local function lavaPool(pos)
	local size = rng:NextNumber(8, 14)
	local pool = deco({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.4, size, size), Color = Color3.fromRGB(220, 80, 20),
		Material = M.Neon, CanCollide = false, CFrame = CFrame.new(pos + Vector3.new(0, 0.15, 0)) * CFrame.Angles(0, 0, math.pi / 2) })
	make("PointLight", { Color = Color3.fromRGB(255, 120, 40), Range = 16, Brightness = 2, Parent = pool })
	make("Fire", { Size = 4, Heat = 6, Color = Color3.fromRGB(255, 120, 30), SecondaryColor = Color3.fromRGB(255, 220, 80), Parent = pool })
end

local function volcano(i)
	local c = zoneCenter(i) + Vector3.new(-40, 0, -48)
	reserve(c, 30)
	-- volcán escalonado de bloques (oscuro con bordes de lava)
	for k = 0, 6 do
		local w = math.floor((52 - k * 6.4) / 4 + 0.5) * 4
		floorBlock(Vector3.new(w, 6, w), c + Vector3.new(0, FLOOR_Y + k * 6 + 3, 0), k % 2 == 0 and Color3.fromRGB(62, 48, 46) or Color3.fromRGB(50, 38, 37), true)
		if k % 2 == 1 then
			local rim = floorBlock(Vector3.new(w + 1, 0.6, w + 1), c + Vector3.new(0, FLOOR_Y + k * 6 + 6.1, 0), Color3.fromRGB(255, 100, 30), false)
			rim.Material = M.Neon
		end
	end
	local crater = c + Vector3.new(0, FLOOR_Y + 42.6, 0)
	local lava = deco({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(1, 9, 9), Color = Color3.fromRGB(255, 90, 20), Material = M.Neon,
		CFrame = CFrame.new(crater) * CFrame.Angles(0, 0, math.pi / 2), CanCollide = false })
	make("PointLight", { Color = Color3.fromRGB(255, 110, 30), Range = 40, Brightness = 4, Parent = lava })
	make("Smoke", { Size = 18, RiseVelocity = 14, Opacity = 0.25, Color = Color3.fromRGB(70, 60, 60), Parent = lava })
	make("Fire", { Size = 10, Heat = 20, Parent = lava })
end

---------------------------------------------------------------------------
-- AMBIENTACIÓN: casitas, arbustos para esconderse y un cofre secreto
---------------------------------------------------------------------------
local LOOK = {
	Meadow = { Wall = Color3.fromRGB(205, 160, 110), WallMat = M.WoodPlanks, Roof = Color3.fromRGB(200, 70, 60), RoofMat = M.SmoothPlastic,
		Bush = Color3.fromRGB(70, 150, 60), BushMat = M.Grass },
	Desert = { Wall = Color3.fromRGB(225, 190, 130), WallMat = M.Sandstone, Roof = Color3.fromRGB(190, 120, 70), RoofMat = M.SmoothPlastic,
		Bush = Color3.fromRGB(140, 150, 80), BushMat = M.Grass },
	Ice = { Wall = Color3.fromRGB(150, 105, 70), WallMat = M.WoodPlanks, Roof = Color3.fromRGB(245, 250, 255), RoofMat = M.Snow,
		Bush = Color3.fromRGB(220, 240, 250), BushMat = M.Snow },
	Volcano = { Wall = Color3.fromRGB(70, 60, 60), WallMat = M.Basalt, Roof = Color3.fromRGB(150, 40, 30), RoofMat = M.Slate,
		Bush = Color3.fromRGB(60, 45, 40), BushMat = M.Rock },
	Cosmos = { Wall = Color3.fromRGB(70, 55, 120), WallMat = M.Slate, Roof = Color3.fromRGB(130, 80, 220), RoofMat = M.SmoothPlastic,
		Bush = Color3.fromRGB(160, 110, 255), BushMat = M.Glass },
	Forest = { Wall = Color3.fromRGB(125, 88, 58), WallMat = M.WoodPlanks, Roof = Color3.fromRGB(70, 140, 70), RoofMat = M.SmoothPlastic,
		Bush = Color3.fromRGB(45, 120, 55), BushMat = M.Grass },
	Candy = { Wall = Color3.fromRGB(195, 125, 70), WallMat = M.SmoothPlastic, Roof = Color3.fromRGB(255, 245, 250), RoofMat = M.SmoothPlastic,
		Bush = Color3.fromRGB(255, 150, 205), BushMat = M.SmoothPlastic },
	Sky = { Wall = Color3.fromRGB(250, 250, 255), WallMat = M.Marble, Roof = Color3.fromRGB(90, 120, 230), RoofMat = M.SmoothPlastic,
		Bush = Color3.fromRGB(255, 255, 255), BushMat = M.SmoothPlastic },
}

local function wedge(props)
	local w = Instance.new("WedgePart")
	w.Anchored = true
	w.CanQuery = false
	for k, v in pairs(props) do
		w[k] = v
	end
	w.Parent = Decor
	return w
end

-- Casita con puerta abierta (puedes entrar a esconderte), ventanas, techo a dos aguas y chimenea
local function house(pos, look)
	if useAsset("Casas", pos, { Face = Vector3.new(look.X, pos.Y, look.Z) }) then return end
	local cf = CFrame.lookAt(pos, Vector3.new(look.X, pos.Y, look.Z)) -- la puerta mira al centro de la isla
	-- tamaño real: el personaje mide ~5 studs, la puerta 5x8 y el techo bien alto
	local W, Dp, H, T = 18, 15, 12, 0.8
	local DW, DH = 5, 8 -- puerta
	local function piece(size, offset, color, mat)
		return deco({ Size = size, CFrame = cf * offset, Color = color, Material = mat })
	end
	local st = look.Style
	local trim = st.Wall:Lerp(Color3.new(0, 0, 0), 0.35)
	-- base de piedra y piso
	piece(Vector3.new(W + 1, 1, Dp + 1), CFrame.new(0, 0.3, 0), Color3.fromRGB(140, 135, 130), M.Cobblestone)
	piece(Vector3.new(W - 0.4, 0.2, Dp - 0.4), CFrame.new(0, 0.9, 0), Color3.fromRGB(150, 105, 70), M.WoodPlanks)
	piece(Vector3.new(W, H, T), CFrame.new(0, H / 2 + 0.8, Dp / 2), st.Wall, st.WallMat) -- fondo
	for _, side in ipairs({ -1, 1 }) do
		piece(Vector3.new(T, H, Dp), CFrame.new(side * W / 2, H / 2 + 0.8, 0), st.Wall, st.WallMat)
		-- ventana lateral con marco y jardinera
		piece(Vector3.new(0.2, 3.6, 4.6), CFrame.new(side * (W / 2 + 0.3), H * 0.55, 0), Color3.fromRGB(170, 220, 255), M.Glass).Transparency = 0.3
		piece(Vector3.new(0.4, 0.4, 5.2), CFrame.new(side * (W / 2 + 0.4), H * 0.55 + 2, 0), trim, M.Wood)
		piece(Vector3.new(0.4, 0.4, 5.2), CFrame.new(side * (W / 2 + 0.4), H * 0.55 - 2, 0), trim, M.Wood)
		piece(Vector3.new(1, 0.8, 4.8), CFrame.new(side * (W / 2 + 0.8), H * 0.55 - 2.6, 0), Color3.fromRGB(120, 80, 50), M.WoodPlanks)
		for n = -1, 1 do
			local p = (cf * CFrame.new(side * (W / 2 + 0.8), H * 0.55 - 2.2, n * 1.5)).Position
			deco({ Size = Vector3.new(0.9, 0.2, 0.9), CFrame = CFrame.new(p + Vector3.new(0, 0.5, 0)) * CFrame.Angles(0, n, 0),
				Color = ({ Color3.fromRGB(255, 120, 160), Color3.fromRGB(255, 230, 80), Color3.fromRGB(255, 255, 255) })[n + 2],
				Material = M.SmoothPlastic, CanCollide = false })
		end
		-- frente (con hueco de puerta)
		local fw = (W - DW) / 2
		piece(Vector3.new(fw, H, T), CFrame.new(side * (DW / 2 + fw / 2), H / 2 + 0.8, -Dp / 2), st.Wall, st.WallMat)
		-- ventanas del frente
		piece(Vector3.new(3, 3, 0.2), CFrame.new(side * (DW / 2 + fw / 2), H * 0.55, -Dp / 2 - 0.45), Color3.fromRGB(170, 220, 255), M.Glass).Transparency = 0.3
		piece(Vector3.new(3.6, 0.4, 0.4), CFrame.new(side * (DW / 2 + fw / 2), H * 0.55 - 1.7, -Dp / 2 - 0.5), trim, M.Wood)
		-- marco de la puerta
		piece(Vector3.new(0.6, DH, 1), CFrame.new(side * (DW / 2 + 0.1), DH / 2 + 0.8, -Dp / 2 - 0.1), trim, M.Wood)
		-- vigas en las esquinas
		piece(Vector3.new(1, H, 1), CFrame.new(side * W / 2, H / 2 + 0.8, -Dp / 2), trim, M.Wood)
		piece(Vector3.new(1, H, 1), CFrame.new(side * W / 2, H / 2 + 0.8, Dp / 2), trim, M.Wood)
	end
	piece(Vector3.new(DW, H - DH, T), CFrame.new(0, DH + 0.8 + (H - DH) / 2, -Dp / 2), st.Wall, st.WallMat)
	piece(Vector3.new(DW + 1.2, 0.6, 1), CFrame.new(0, DH + 0.8, -Dp / 2 - 0.1), trim, M.Wood)
	-- techo a dos aguas con alero
	for _, side in ipairs({ -1, 1 }) do
		wedge({ Size = Vector3.new(W + 2, 5.5, Dp / 2 + 1.2), Color = st.Roof, Material = st.RoofMat,
			CFrame = cf * CFrame.new(0, H + 0.8 + 2.75, side * (Dp / 4 + 0.6)) * CFrame.Angles(0, side == 1 and math.pi or 0, 0) })
	end
	-- frontones (triángulos de pared bajo el techo, adelante y atrás)
	for _, z in ipairs({ -Dp / 2, Dp / 2 }) do
		for _, side in ipairs({ -1, 1 }) do
			wedge({ Size = Vector3.new(T, 5.5, W / 2), Color = st.Wall, Material = st.WallMat,
				CFrame = cf * CFrame.new(side * W / 4, H + 0.8 + 2.75, z) * CFrame.Angles(0, -side * math.pi / 2, 0) })
		end
	end
	piece(Vector3.new(2, 6, 2), CFrame.new(W / 4, H + 4.5, Dp / 4), Color3.fromRGB(120, 110, 105), M.Brick)
	-- escalón y farol de la puerta
	piece(Vector3.new(DW + 1, 0.5, 2.4), CFrame.new(0, 0.25, -Dp / 2 - 1.4), Color3.fromRGB(150, 145, 140), M.Cobblestone)
	local doorLamp = piece(Vector3.new(0.7, 1, 0.7), CFrame.new(DW / 2 + 1.2, DH - 0.5, -Dp / 2 - 0.6), Color3.fromRGB(255, 220, 150), M.Neon)
	doorLamp.CanCollide = false
	make("PointLight", { Color = Color3.fromRGB(255, 215, 150), Range = 14, Brightness = 0.9, Shadows = true, Parent = doorLamp })
	-- adentro: mesa, dos sillas y una cama
	piece(Vector3.new(3.6, 0.3, 3.6), CFrame.new(-4, 3.6, 3), Color3.fromRGB(140, 95, 60), M.Wood)
	piece(Vector3.new(0.5, 2.7, 0.5), CFrame.new(-4, 2.2, 3), Color3.fromRGB(110, 75, 45), M.Wood)
	for _, dx in ipairs({ -2.4, 2.4 }) do
		piece(Vector3.new(1.6, 0.3, 1.6), CFrame.new(-4 + dx, 2.4, 3), Color3.fromRGB(140, 95, 60), M.Wood)
	end
	piece(Vector3.new(4, 1.4, 7), CFrame.new(5.5, 1.6, 3), Color3.fromRGB(120, 80, 50), M.Wood)
	piece(Vector3.new(3.8, 0.5, 6.6), CFrame.new(5.5, 2.5, 3), Color3.fromRGB(70, 110, 200), M.Fabric)
	piece(Vector3.new(3, 0.6, 1.4), CFrame.new(5.5, 2.9, 5.6), Color3.fromRGB(245, 245, 245), M.Fabric)
end

-- Arbusto grande SIN colisión: te puedes meter adentro para esconderte (tapa al personaje completo)
local function hideBush(pos, st)
	if useAsset("Arbustos", pos, { NoCollide = true }) then return end -- sin colisión: para esconderse
	for k = 1, 3 do
		local off = Vector3.new(math.cos(k * 2.1) * 2.6, 0, math.sin(k * 2.1) * 2.6)
		clump(pos + off + Vector3.new(0, 3.4, 0), rng:NextNumber(7.5, 9.5), st.Bush:Lerp(Color3.new(0, 0, 0), rng:NextNumber(0, 0.15)),
			st.BushMat == M.Grass and M.LeafyGrass or st.BushMat, st.BushMat == M.Glass and 0.35 or 0)
	end
end

-- Botón para abrir un cofre (cada cofre tiene su propia espera, guardada en data.Chests[key])
local function chestPrompt(base, i, key, mult, label)
	local prompt = make("ProximityPrompt", { ActionText = "Abrir " .. label, ObjectText = "🗝️ Cofre", HoldDuration = 1,
		MaxActivationDistance = 8, RequiresLineOfSight = false, Parent = base })
	prompt.Triggered:Connect(function(player)
		local data = Deps.DataService.Get(player)
		if not data or data.Zone < i then
			return
		end
		local last = data.Chests[key] or 0
		local wait = Config.Chest.Cooldown - (os.time() - last)
		if wait > 0 then
			Deps.Notify(player, "🗝️ Este cofre está vacío. Vuelve en " .. Util.FormatTime(wait), "warn")
			return
		end
		data.Chests[key] = os.time()
		local amount = math.floor(Config.Chest.Reward * mult * Config.Zones[i].Mult * Config.Rebirth.Mult(data.Rebirths))
		data.Coins += amount
		data.TotalCoins += amount
		Deps.Effect(player, "Reward", amount)
		Deps.Stats.AddHistory(data, "🗝️ Encontraste el " .. label .. " de " .. Config.Zones[i].Name .. ": +" .. Util.Format(amount) .. " 💰")
		Deps.Quests.Add(player, "Chest", 1)
		Deps.MarkDirty(player)
	end)
end

-- Gruta secreta: rocas en U con techo y un cofre adentro (se reabre cada X minutos)
local function secretGrotto(i, pos, look)
	local cf = CFrame.lookAt(pos, Vector3.new(look.X, pos.Y, look.Z))
	local rc = Color3.fromRGB(110, 105, 100)
	local function rockAt(size, offset)
		deco({ Size = size, CFrame = cf * offset * CFrame.Angles(rng:NextNumber(-0.2, 0.2), rng:NextNumber(-0.3, 0.3), rng:NextNumber(-0.2, 0.2)),
			Color = rc, Material = M.Rock })
	end
	rockAt(Vector3.new(12, 9, 3.5), CFrame.new(0, 4, 4))
	rockAt(Vector3.new(3.5, 8, 9), CFrame.new(-5, 4, 0.5))
	rockAt(Vector3.new(3.5, 8, 9), CFrame.new(5, 4, 0.5))
	rockAt(Vector3.new(13, 2.5, 10), CFrame.new(0, 8.6, 0.5))
	rockAt(Vector3.new(4, 5, 3), CFrame.new(3.2, 2.5, -4.5)) -- tapa media entrada: hay que buscarla
	-- cofre
	local base = deco({ Size = Vector3.new(3, 1.8, 2), CFrame = cf * CFrame.new(0, 0.9, 2), Color = Color3.fromRGB(130, 80, 40), Material = M.WoodPlanks })
	deco({ Size = Vector3.new(3.1, 0.9, 2.1), CFrame = cf * CFrame.new(0, 2.2, 2), Color = Color3.fromRGB(150, 95, 50), Material = M.WoodPlanks })
	deco({ Size = Vector3.new(3.2, 0.25, 2.2), CFrame = cf * CFrame.new(0, 1.8, 2), Color = Color3.fromRGB(240, 190, 60), Material = M.Metal })
	deco({ Size = Vector3.new(0.5, 0.6, 0.2), CFrame = cf * CFrame.new(0, 1.7, 0.95), Color = Color3.fromRGB(240, 190, 60), Material = M.Neon })
	make("PointLight", { Color = Color3.fromRGB(255, 210, 120), Range = 9, Brightness = 1, Parent = base })
	chestPrompt(base, i, tostring(i), 1, "cofre secreto")
end

-- Cofre del tesoro (islote escondido detrás del jardín): paga x3 y tiene su propio tiempo
local function treasureChest(i, pos, look)
	local cf = CFrame.lookAt(pos, Vector3.new(look.X, pos.Y, look.Z))
	-- marca "X" en la arena
	for _, a in ipairs({ math.rad(45), math.rad(-45) }) do
		deco({ Size = Vector3.new(1.2, 0.2, 9), CFrame = cf * CFrame.new(0, 0.15, 0) * CFrame.Angles(0, a, 0), Color = Color3.fromRGB(200, 40, 40),
			Material = M.SmoothPlastic, CanCollide = false })
	end
	local base = deco({ Size = Vector3.new(4.2, 2.4, 2.8), CFrame = cf * CFrame.new(0, 1.2, 0), Color = Color3.fromRGB(120, 70, 35), Material = M.WoodPlanks })
	deco({ Size = Vector3.new(4.3, 1.2, 2.9), CFrame = cf * CFrame.new(0, 3, 0), Color = Color3.fromRGB(145, 85, 45), Material = M.WoodPlanks })
	for _, x in ipairs({ -1.5, 0, 1.5 }) do
		deco({ Size = Vector3.new(0.35, 3.7, 3), CFrame = cf * CFrame.new(x, 1.85, 0), Color = Color3.fromRGB(240, 190, 60), Material = M.Metal })
	end
	local gem = deco({ Size = Vector3.new(0.8, 0.8, 0.3), CFrame = cf * CFrame.new(0, 2.4, -1.5), Color = Color3.fromRGB(255, 220, 80), Material = M.Neon })
	make("PointLight", { Color = Color3.fromRGB(255, 210, 100), Range = 14, Brightness = 1.5, Parent = gem })
	make("Sparkles", { SparkleColor = Color3.fromRGB(255, 220, 90), Parent = gem })
	-- monedas regadas
	for n = 1, 8 do
		local p = (cf * CFrame.new(rng:NextNumber(-4, 4), 0.2, rng:NextNumber(-4, 4))).Position
		deco({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.25, 1.1, 1.1), CFrame = CFrame.new(p) * CFrame.Angles(0, n, math.pi / 2),
			Color = Color3.fromRGB(245, 200, 60), Material = M.Metal, CanCollide = false })
	end
	chestPrompt(base, i, "T" .. i, 3, "cofre del tesoro")
end

-- Faro en el islote que lleva a la siguiente zona
local function lighthouse(pos, zoneColor)
	local stripes = { Color3.fromRGB(245, 245, 245), Color3.fromRGB(220, 60, 60) }
	for k = 0, 5 do
		deco({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(3.2, 7 - k * 0.35, 7 - k * 0.35),
			CFrame = CFrame.new(pos + Vector3.new(0, 1.6 + k * 3.2, 0)) * CFrame.Angles(0, 0, math.pi / 2),
			Color = stripes[k % 2 + 1], Material = M.SmoothPlastic })
	end
	deco({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.6, 7.5, 7.5), CFrame = CFrame.new(pos + Vector3.new(0, 20, 0)) * CFrame.Angles(0, 0, math.pi / 2),
		Color = Color3.fromRGB(60, 60, 70), Material = M.Metal })
	local lamp = deco({ Shape = Enum.PartType.Ball, Size = Vector3.one * 4, Position = pos + Vector3.new(0, 22.4, 0), Color = Color3.fromRGB(255, 240, 170),
		Material = M.Neon, CanCollide = false, CastShadow = false })
	make("PointLight", { Color = Color3.fromRGB(255, 230, 150), Range = 40, Brightness = 3, Parent = lamp })
	deco({ Shape = Enum.PartType.Ball, Size = Vector3.new(6, 6, 6), Position = pos + Vector3.new(0, 25, 0), Color = zoneColor, Material = M.SmoothPlastic })
end

-- Farolito decorativo (con estilo de la isla: farol, antorcha o cristal)
local LAMP_STYLE = {
	Meadow = { Pole = Color3.fromRGB(50, 50, 60), Light = Color3.fromRGB(255, 220, 150) },
	Desert = { Torch = true, Light = Color3.fromRGB(255, 170, 80) },
	Ice = { Pole = Color3.fromRGB(70, 90, 115), Light = Color3.fromRGB(180, 225, 255) },
	Volcano = { Torch = true, Light = Color3.fromRGB(255, 130, 60) },
	Cosmos = { Pole = Color3.fromRGB(60, 45, 100), Light = Color3.fromRGB(205, 160, 255) },
	Forest = { Pole = Color3.fromRGB(80, 58, 40), Light = Color3.fromRGB(170, 255, 150) },
	Candy = { Pole = Color3.fromRGB(255, 255, 255), Light = Color3.fromRGB(255, 170, 220) },
	Sky = { Pole = Color3.fromRGB(240, 200, 90), Light = Color3.fromRGB(255, 250, 215) },
}
local function lamp(pos, theme)
	local model = useAsset("Farolas", pos)
	if model then
		if not model:FindFirstChildWhichIsA("Light", true) then
			-- la farola no trae luz: se la ponemos en su parte más alta
			local top, topY = nil, -math.huge
			for _, p in ipairs(model:GetDescendants()) do
				if p:IsA("BasePart") and p.Position.Y > topY then
					top, topY = p, p.Position.Y
				end
			end
			if top then
				make("PointLight", { Color = Color3.fromRGB(255, 220, 150), Range = 20, Brightness = 1, Shadows = true, Parent = top })
			end
		end
		return
	end
	local st = LAMP_STYLE[theme or "Meadow"] or LAMP_STYLE.Meadow
	if st.Torch then
		cylinderUp(pos, 8, 0.8, { Color = Color3.fromRGB(90, 60, 40), Material = M.Wood })
		local bowl = deco({ Size = Vector3.new(1.8, 0.8, 1.8), Position = pos + Vector3.new(0, 8.3, 0),
			Color = Color3.fromRGB(60, 55, 55), Material = M.Metal, CastShadow = false })
		make("Fire", { Size = 2.2, Heat = 5, Color = st.Light, SecondaryColor = Color3.fromRGB(255, 220, 120), Parent = bowl })
		make("PointLight", { Color = st.Light, Range = 18, Brightness = 1, Shadows = true, Parent = bowl })
		return
	end
	-- farola de tamaño real (~2 veces la altura del personaje)
	deco({ Size = Vector3.new(1.6, 0.8, 1.6), Position = pos + Vector3.new(0, 0.4, 0), Color = st.Pole, Material = M.Metal })
	cylinderUp(pos, 11, 0.55, { Color = st.Pole, Material = M.Metal })
	deco({ Size = Vector3.new(2, 0.3, 2), Position = pos + Vector3.new(0, 12.75, 0), Color = st.Pole, Material = M.Metal })
	deco({ Size = Vector3.new(0.8, 0.5, 0.8), Position = pos + Vector3.new(0, 13.1, 0), Color = st.Pole, Material = M.Metal })
	local bulb = deco({ Size = Vector3.new(1.3, 1.6, 1.3), Position = pos + Vector3.new(0, 11.8, 0),
		Color = st.Light, Material = M.Neon, Transparency = 0.25, CanCollide = false, CastShadow = false })
	make("PointLight", { Color = st.Light, Range = 20, Brightness = 1, Shadows = true, Parent = bulb })
end

-- (definidas más abajo)
local fruitTree, giantMushroom, lollipop, candyCane, cloudBush, goldColumn

-- Árbol/planta según el tema (para los islotes)
local function themePlant(theme, pos)
	if theme == "Meadow" then
		tree(pos, rng:NextNumber(0.8, 1.1))
	elseif theme == "Desert" then
		if rng:NextNumber() < 0.5 then cactus(pos) else palm(pos) end
	elseif theme == "Ice" then
		pine(pos, true)
	elseif theme == "Volcano" then
		rock(pos, Color3.fromRGB(45, 35, 35), M.Basalt, rng:NextNumber(3, 6))
	elseif theme == "Forest" then
		if rng:NextNumber() < 0.6 then
			fruitTree(pos, theme)
		else
			giantMushroom(pos)
		end
	elseif theme == "Candy" then
		if rng:NextNumber() < 0.5 then lollipop(pos) else candyCane(pos) end
	elseif theme == "Sky" then
		if rng:NextNumber() < 0.5 then cloudBush(pos) else goldColumn(pos) end
	else
		crystal(pos, Color3.fromRGB(180, 110, 255), rng:NextNumber(4, 8))
	end
end

-- Árboles frutales (manzanas, naranjas, dátiles, bayas, frutas de fuego o estelares)
local FRUIT = {
	Meadow = { Trunk = Color3.fromRGB(110, 75, 45), Leaf = { Color3.fromRGB(70, 170, 60), Color3.fromRGB(95, 190, 75) }, LeafMat = M.Grass,
		Fruits = { Color3.fromRGB(225, 45, 45), Color3.fromRGB(255, 150, 30), Color3.fromRGB(255, 215, 60) } },
	Desert = { Trunk = Color3.fromRGB(150, 110, 65), Leaf = { Color3.fromRGB(120, 170, 70), Color3.fromRGB(140, 160, 70) }, LeafMat = M.Grass,
		Fruits = { Color3.fromRGB(150, 85, 40), Color3.fromRGB(255, 200, 60) } },
	Ice = { Trunk = Color3.fromRGB(90, 60, 40), Leaf = { Color3.fromRGB(230, 245, 255), Color3.fromRGB(200, 230, 245) }, LeafMat = M.Snow,
		Fruits = { Color3.fromRGB(200, 30, 60), Color3.fromRGB(90, 120, 255) } },
	Volcano = { Trunk = Color3.fromRGB(45, 35, 35), TrunkMat = M.Basalt, Leaf = { Color3.fromRGB(100, 45, 30), Color3.fromRGB(130, 55, 35) },
		LeafMat = M.Rock, Fruits = { Color3.fromRGB(255, 120, 30), Color3.fromRGB(255, 190, 60) }, Glow = true },
	Cosmos = { Trunk = Color3.fromRGB(60, 45, 100), TrunkMat = M.Slate, Leaf = { Color3.fromRGB(160, 110, 255), Color3.fromRGB(110, 190, 255) },
		LeafMat = M.Glass, LeafTransparency = 0.2, Fruits = { Color3.fromRGB(255, 230, 120), Color3.fromRGB(120, 255, 230) }, Glow = true },
	Forest = { Trunk = Color3.fromRGB(95, 66, 44), Leaf = { Color3.fromRGB(45, 125, 60), Color3.fromRGB(60, 145, 70), Color3.fromRGB(35, 105, 55) }, LeafMat = M.Grass,
		Fruits = { Color3.fromRGB(255, 100, 210), Color3.fromRGB(120, 230, 255), Color3.fromRGB(255, 240, 120) }, Glow = true },
	Candy = { Trunk = Color3.fromRGB(245, 240, 235), Leaf = { Color3.fromRGB(255, 170, 215), Color3.fromRGB(175, 230, 255), Color3.fromRGB(255, 240, 160) }, LeafMat = M.SmoothPlastic,
		Fruits = { Color3.fromRGB(255, 60, 90), Color3.fromRGB(255, 220, 60), Color3.fromRGB(120, 220, 120) } },
	Sky = { Trunk = Color3.fromRGB(240, 200, 90), Leaf = { Color3.fromRGB(255, 255, 255), Color3.fromRGB(236, 242, 255) }, LeafMat = M.SmoothPlastic,
		Fruits = { Color3.fromRGB(255, 220, 90), Color3.fromRGB(255, 250, 200) }, Glow = true },
}
fruitTree = function(pos, theme)
	if useAsset("Frutales", pos) or useAsset("Arboles", pos) then return end
	local st = FRUIT[theme] or FRUIT.Meadow
	bigTree(pos, rng:NextNumber(0.85, 1.1), { Leaf = st.Leaf, LeafMat = st.LeafMat == M.Grass and M.LeafyGrass or st.LeafMat,
		LeafTransparency = st.LeafTransparency, Trunk = st.Trunk, TrunkMat = st.TrunkMat, Fruits = st.Fruits })
end

-- Hongo con sombrero de puntitos
local MUSHROOM = {
	Meadow = Color3.fromRGB(220, 50, 50), Desert = Color3.fromRGB(200, 130, 60), Ice = Color3.fromRGB(90, 150, 230),
	Volcano = Color3.fromRGB(255, 110, 30), Cosmos = Color3.fromRGB(190, 90, 255),
	Forest = Color3.fromRGB(150, 80, 255), Candy = Color3.fromRGB(255, 100, 160), Sky = Color3.fromRGB(255, 215, 90),
}
local function mushroom(pos, theme)
	if useAsset("Hongos", pos, { NoCollide = true }) then return end
	local s = rng:NextNumber(1.2, 2)
	cylinderUp(pos, 2 * s, 0.9 * s, { Color = Color3.fromRGB(245, 235, 215), Material = M.SmoothPlastic, CanCollide = false })
	local cap = deco({ Size = Vector3.new(3.2, 1.6, 3.2) * s, Position = pos + Vector3.new(0, 2.1 * s, 0),
		Color = MUSHROOM[theme] or MUSHROOM.Meadow, Material = M.SmoothPlastic, CanCollide = false })
	make("SpecialMesh", { MeshType = Enum.MeshType.Sphere, Parent = cap })
end

-- Jardinera de flores con borde de madera
local function flowerBed(pos, lookAt)
	local cf = CFrame.lookAt(pos, Vector3.new(lookAt.X, pos.Y, lookAt.Z))
	local wood = Color3.fromRGB(130, 90, 55)
	deco({ Size = Vector3.new(6, 0.6, 3), CFrame = cf * CFrame.new(0, 0.3, 0), Color = Color3.fromRGB(95, 65, 45), Material = M.Ground })
	for _, side in ipairs({ -1, 1 }) do
		deco({ Size = Vector3.new(6.4, 0.9, 0.3), CFrame = cf * CFrame.new(0, 0.45, side * 1.55), Color = wood, Material = M.WoodPlanks })
		deco({ Size = Vector3.new(0.3, 0.9, 3), CFrame = cf * CFrame.new(side * 3.05, 0.45, 0), Color = wood, Material = M.WoodPlanks })
	end
	local colors = { Color3.fromRGB(255, 120, 160), Color3.fromRGB(255, 230, 80), Color3.fromRGB(180, 130, 255), Color3.fromRGB(255, 255, 255), Color3.fromRGB(255, 120, 60) }
	for x = -2.2, 2.2, 1.1 do
		for _, z in ipairs({ -0.6, 0.6 }) do
			local p = (cf * CFrame.new(x, 0, z)).Position
			flower(p + Vector3.new(0, 0.6, 0), colors[rng:NextInteger(1, #colors)], rng:NextNumber(0.9, 1.4))
		end
	end
end

-- Banca de madera mirando a un punto
local function bench(pos, lookAt)
	if useAsset("Bancas", pos, { Face = lookAt }) then return end
	local cf = CFrame.lookAt(pos, Vector3.new(lookAt.X, pos.Y, lookAt.Z))
	local wood = Color3.fromRGB(150, 100, 60)
	deco({ Size = Vector3.new(6.5, 0.4, 2.2), CFrame = cf * CFrame.new(0, 2, 0), Color = wood, Material = M.WoodPlanks })
	deco({ Size = Vector3.new(6.5, 1.8, 0.35), CFrame = cf * CFrame.new(0, 3.3, 1.05), Color = wood, Material = M.WoodPlanks })
	for _, x in ipairs({ -2.8, 2.8 }) do
		deco({ Size = Vector3.new(0.4, 2, 2), CFrame = cf * CFrame.new(x, 1, 0), Color = Color3.fromRGB(60, 60, 65), Material = M.Metal })
	end
end

-- Pozo de piedra con techito
local function well(pos)
	if useAsset("Pozos", pos) then return end
	local stone = Color3.fromRGB(150, 145, 140)
	for k = 0, 11 do
		local a = k / 12 * math.pi * 2
		deco({ Size = Vector3.new(1.5, 2.4, 1.2), CFrame = CFrame.new(pos) * CFrame.Angles(0, a, 0) * CFrame.new(0, 1.2, -2.7),
			Color = stone:Lerp(Color3.new(0, 0, 0), (k % 2) * 0.12), Material = M.Cobblestone })
	end
	deco({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3, 4.8, 4.8), CFrame = CFrame.new(pos + Vector3.new(0, 1.6, 0)) * CFrame.Angles(0, 0, math.pi / 2),
		Color = Color3.fromRGB(40, 120, 190), Material = M.Glass, Transparency = 0.3, CanCollide = false })
	for _, side in ipairs({ -1, 1 }) do
		deco({ Size = Vector3.new(0.5, 5.5, 0.5), Position = pos + Vector3.new(side * 2.7, 4.9, 0), Color = Color3.fromRGB(110, 75, 45), Material = M.Wood })
		wedge({ Size = Vector3.new(7, 1.6, 2.4), Color = Color3.fromRGB(190, 70, 60), Material = M.WoodPlanks,
			CFrame = CFrame.new(pos + Vector3.new(0, 8.4, side * 1.2)) * CFrame.Angles(0, side == 1 and math.pi or 0, 0) })
	end
	deco({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(5.4, 0.45, 0.45), CFrame = CFrame.new(pos + Vector3.new(0, 6.2, 0)),
		Color = Color3.fromRGB(110, 75, 45), Material = M.Wood })
	deco({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(1, 1, 1), CFrame = CFrame.new(pos + Vector3.new(0, 4.2, 0)) * CFrame.Angles(0, 0, math.pi / 2),
		Color = Color3.fromRGB(120, 85, 55), Material = M.WoodPlanks, CanCollide = false })
end

-- Puesto de mercado con toldo a rayas y frutas en el mesón
local function stall(pos, lookAt, awning, theme)
	if useAsset("Puestos", pos, { Face = lookAt }) then return end
	local cf = CFrame.lookAt(pos, Vector3.new(lookAt.X, pos.Y, lookAt.Z))
	local wood = Color3.fromRGB(140, 95, 60)
	deco({ Size = Vector3.new(7, 2.6, 2.4), CFrame = cf * CFrame.new(0, 1.3, 0), Color = wood, Material = M.WoodPlanks })
	for _, x in ipairs({ -3.3, 3.3 }) do
		deco({ Size = Vector3.new(0.5, 7.4, 0.5), CFrame = cf * CFrame.new(x, 3.7, -1.1), Color = wood, Material = M.Wood })
		deco({ Size = Vector3.new(0.5, 8.6, 0.5), CFrame = cf * CFrame.new(x, 4.3, 1.6), Color = wood, Material = M.Wood })
	end
	for n = 0, 3 do
		deco({ Size = Vector3.new(1.9, 0.25, 3.6), CFrame = cf * CFrame.new(-2.85 + n * 1.9, 8, 0.25) * CFrame.Angles(-0.28, 0, 0),
			Color = n % 2 == 0 and awning or Color3.fromRGB(250, 245, 235), Material = M.Fabric, CanCollide = false })
	end
	local st = FRUIT[theme] or FRUIT.Meadow
	for n = 0, 8 do
		local col = st.Fruits[(n % #st.Fruits) + 1]
		ball((cf * CFrame.new(-2.8 + n * 0.7, 2.95, -0.2 + (n % 2) * 0.5)).Position, 0.75, col, st.Glow and M.Neon or M.SmoothPlastic)
	end
end

-- Ruinas antiguas: columnas rotas y una caída
local function ruins(pos, color, material)
	if useAsset("Ruinas", pos, { Sink = 0.5 }) then return end
	local cf = CFrame.new(pos) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
	deco({ Size = Vector3.new(14, 0.8, 10), CFrame = cf * CFrame.new(0, 0.4, 0), Color = color:Lerp(Color3.new(0, 0, 0), 0.15), Material = material })
	for _, p in ipairs({ { -5.5, -3.5 }, { 5.5, -3.5 }, { -5.5, 3.5 }, { 5.5, 3.5 } }) do
		local h = rng:NextNumber(3, 10)
		deco({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(h, 2, 2), CFrame = cf * CFrame.new(p[1], 0.8 + h / 2, p[2]) * CFrame.Angles(0, 0, math.pi / 2),
			Color = color, Material = material })
		deco({ Size = Vector3.new(2.6, 0.6, 2.6), CFrame = cf * CFrame.new(p[1], 0.8 + h + 0.3, p[2]) * CFrame.Angles(0, rng:NextNumber(-0.3, 0.3), 0),
			Color = color, Material = material })
	end
	deco({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(8, 2, 2), CFrame = cf * CFrame.new(0, 1.8, 0) * CFrame.Angles(0, 0.4, 0),
		Color = color, Material = material })
end

-- Pilar de cristal (Cosmos): base de piedra y un anillo flotante
local function pylon(pos, color)
	if useAsset("Cristales", pos, { Sink = 0.4, Scale = 1.3 }) then return end
	deco({ Size = Vector3.new(4, 1.2, 4), Position = pos + Vector3.new(0, 0.6, 0), Color = Color3.fromRGB(60, 45, 100), Material = M.Slate })
	local c = deco({ Size = Vector3.new(1.6, 7, 1.6), CFrame = CFrame.new(pos + Vector3.new(0, 4.7, 0)) * CFrame.Angles(0, math.rad(45), 0),
		Color = color, Material = M.Glass, Transparency = 0.2 })
	deco({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3, 4.5, 4.5), CFrame = CFrame.new(pos + Vector3.new(0, 6, 0)) * CFrame.Angles(0, 0, math.pi / 2),
		Color = color, Material = M.Neon, Transparency = 0.6, CanCollide = false, CastShadow = false })
	make("PointLight", { Color = color, Range = 14, Brightness = 1, Parent = c })
end


---------------------------------------------------------------------------
-- FORMAS REDONDAS HECHAS DE CUADRADITOS (planetas, aros, arcoíris, discos)
-- Cada círculo se arma con filas de bloques: de lejos se ve redondo y de
-- cerca se ven los "cuadraditos" estilo juguete.
---------------------------------------------------------------------------
-- Disco plano (en el plano XZ de cf) hecho de filas de bloques
local function voxelDisc(cf, radius, step, thickness, color, props)
	local rows = math.max(1, math.floor(radius * 2 / step + 0.5))
	local parts = {}
	for n = 0, rows - 1 do
		local z = -radius + (n + 0.5) * (radius * 2 / rows)
		local half = math.sqrt(math.max(0, radius * radius - z * z))
		half = math.max(step * 0.5, math.floor(half / step * 2 + 0.5) * step / 2) -- ancho en "pasos" de bloque
		local p = {
			Size = Vector3.new(half * 2, thickness, radius * 2 / rows + 0.05), CFrame = cf * CFrame.new(0, 0, z),
			Color = typeof(color) == "function" and color(n, rows) or color, Material = M.SmoothPlastic,
			CanCollide = false, CastShadow = false,
		}
		for k, v in pairs(props or {}) do
			p[k] = v
		end
		table.insert(parts, deco(p))
	end
	return parts
end

-- Esfera hecha de capas de discos (como un planeta de bloques)
local function voxelSphere(center, radius, step, colorFn, props)
	local layers = math.max(2, math.floor(radius * 2 / step + 0.5))
	for n = 0, layers - 1 do
		local y = -radius + (n + 0.5) * (radius * 2 / layers)
		local r = math.sqrt(math.max(0, radius * radius - y * y))
		voxelDisc(CFrame.new(center + Vector3.new(0, y, 0)), math.max(step * 0.6, r), step, radius * 2 / layers + 0.05,
			function(row, rows)
				return colorFn(n, layers, row, rows)
			end, props)
	end
end

-- Aro de cubos (en el plano XZ de cf); colors se alterna
local function voxelRing(cf, radius, count, size, colors, props)
	for n = 0, count - 1 do
		local a = n / count * math.pi * 2
		local p = {
			Size = size, CFrame = cf * CFrame.Angles(0, -a, 0) * CFrame.new(radius, 0, 0),
			Color = colors[n % #colors + 1], Material = M.SmoothPlastic, CanCollide = false, CastShadow = false,
		}
		for k, v in pairs(props or {}) do
			p[k] = v
		end
		deco(p)
	end
end

-- Arcoíris de cubos (medio círculo vertical)
local RAINBOW = { Color3.fromRGB(255, 80, 80), Color3.fromRGB(255, 165, 50), Color3.fromRGB(255, 230, 70),
	Color3.fromRGB(90, 210, 100), Color3.fromRGB(80, 160, 255), Color3.fromRGB(165, 95, 255) }
local function rainbowArch(pos, facing, radius)
	local cf = CFrame.lookAt(pos, pos + facing)
	for band, col in ipairs(RAINBOW) do
		local r = radius - (band - 1) * 3
		local count = math.floor(r * 0.9)
		for n = 0, count do
			local a = n / count * math.pi
			deco({ Size = Vector3.new(3.2, 3.2, 3), CFrame = cf * CFrame.new(math.cos(a) * r, math.sin(a) * r, 0) * CFrame.Angles(0, 0, a),
				Color = col, Material = M.SmoothPlastic, CanCollide = false })
		end
	end
	-- nubecitas en las puntas
	for _, side in ipairs({ -1, 1 }) do
		for k = 1, 3 do
			deco({ Size = Vector3.new(9, 5, 8) * (1 - k * 0.15), CFrame = cf * CFrame.new(side * (radius - 7) + (k - 2) * 4, 2 + k * 0.8, (k - 2) * 2),
				Color = Color3.fromRGB(255, 255, 255), Material = M.SmoothPlastic, CanCollide = false })
		end
	end
end

-- BOSQUE: hongo gigante con sombrero redondo de cubitos y puntitos que brillan
giantMushroom = function(pos)
	if useAsset("Hongos", pos, { NoCollide = true, Scale = 3 }) then return end
	local s = rng:NextNumber(1.6, 2.4)
	local capCol = ({ Color3.fromRGB(220, 50, 70), Color3.fromRGB(150, 80, 255), Color3.fromRGB(60, 170, 255) })[rng:NextInteger(1, 3)]
	cylinderUp(pos, 6 * s, 2 * s, { Color = Color3.fromRGB(245, 235, 215), Material = M.SmoothPlastic })
	for k = 0, 2 do
		voxelDisc(CFrame.new(pos + Vector3.new(0, 6 * s + k * 1.1 * s, 0)), (5.5 - k * 1.6) * s, 1.4 * s, 1.15 * s, capCol, { CanCollide = true })
	end
	for n = 0, 5 do
		local a = n / 6 * math.pi * 2
		local dot = deco({ Size = Vector3.new(0.9, 0.5, 0.9) * s, Position = pos + Vector3.new(math.cos(a) * 3 * s, 7.2 * s, math.sin(a) * 3 * s),
			Color = Color3.fromRGB(255, 250, 220), Material = M.Neon, CanCollide = false })
		if n == 0 then
			make("PointLight", { Color = capCol, Range = 16, Brightness = 1, Parent = dot })
		end
	end
end

local function flatDir(a)
	return Vector3.new(math.cos(a), 0, math.sin(a))
end

-- DULCE: paleta gigante (discos de colores) y bastón de caramelo
-- v24.2: paleta REDONDA de verdad (antes los discos se convertían en bloques y se veían rotos)
lollipop = function(pos)
	local h = rng:NextNumber(9, 14)
	local stick = cylinderUp(pos, h + 2, 0.9, { Color = Color3.fromRGB(250, 250, 250), Material = M.SmoothPlastic })
	stick:SetAttribute("KeepShape", true)
	-- el caramelo mira a un lado al azar (el eje del cilindro es X: queda horizontal)
	local face = CFrame.new(pos + Vector3.new(0, h + 4.2, 0)) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
	local cols = ({ { Color3.fromRGB(255, 90, 150), Color3.fromRGB(255, 255, 255) }, { Color3.fromRGB(90, 200, 255), Color3.fromRGB(255, 240, 120) },
		{ Color3.fromRGB(140, 230, 110), Color3.fromRGB(255, 255, 255) }, { Color3.fromRGB(190, 120, 255), Color3.fromRGB(255, 200, 240) } })[rng:NextInteger(1, 4)]
	-- anillos concéntricos de 2 colores = espiral de caramelo
	local radii = { 4.6, 3.8, 3.0, 2.2, 1.4, 0.7 }
	for k, r in ipairs(radii) do
		local disc = deco({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(1 + k * 0.08, r * 2, r * 2), CFrame = face,
			Color = cols[(k - 1) % 2 + 1], Material = M.SmoothPlastic, CanCollide = k == 1 })
		disc:SetAttribute("KeepShape", true)
	end
	-- moño en el palito
	for _, side in ipairs({ -1, 1 }) do
		local bow = deco({ Size = Vector3.new(0.4, 1.2, 1.4), CFrame = CFrame.new(pos + Vector3.new(0, h - 0.4, 0)) * CFrame.Angles(0, 0, side * 0.5)
			* CFrame.new(side * 0.9, 0, 0), Color = cols[1], Material = M.SmoothPlastic, CanCollide = false })
		bow:SetAttribute("KeepShape", true)
	end
end
candyCane = function(pos)
	local h = rng:NextInteger(9, 13)
	for k = 0, h - 1 do
		deco({ Size = Vector3.new(1.6, 1, 1.6), Position = pos + Vector3.new(0, k + 0.5, 0),
			Color = k % 2 == 0 and Color3.fromRGB(235, 40, 60) or Color3.fromRGB(255, 255, 255), Material = M.SmoothPlastic })
	end
	-- gancho redondo (medio círculo de bloques)
	local dir = flatDir(rng:NextNumber(0, math.pi * 2))
	for n = 1, 6 do
		local a = n / 6 * math.pi
		local p = pos + Vector3.new(0, h + math.sin(a) * 2.2, 0) + dir * (2.2 - math.cos(a) * 2.2)
		deco({ Size = Vector3.new(1.6, 1.2, 1.6), Position = p, Color = n % 2 == 0 and Color3.fromRGB(235, 40, 60) or Color3.fromRGB(255, 255, 255),
			Material = M.SmoothPlastic })
	end
end
local function gumdrop(pos)
	local col = ({ Color3.fromRGB(255, 80, 90), Color3.fromRGB(120, 220, 110), Color3.fromRGB(255, 200, 60), Color3.fromRGB(160, 110, 255) })[rng:NextInteger(1, 4)]
	for k = 0, 2 do
		voxelDisc(CFrame.new(pos + Vector3.new(0, 0.9 + k * 1.6, 0)), 3.2 - k * 0.9, 1, 1.6, col, { CanCollide = true })
	end
end

-- CELESTIAL: arbusto-nube y columna blanca con capitel dorado
cloudBush = function(pos)
	for k = 1, 4 do
		local off = Vector3.new(math.cos(k * 1.7) * 2.6, 0, math.sin(k * 1.7) * 2.6)
		deco({ Size = Vector3.new(6, 4, 5.5) * rng:NextNumber(0.8, 1.15), Position = pos + off + Vector3.new(0, 2 + (k % 2) * 1.5, 0),
			Color = Color3.fromRGB(255, 255, 255), Material = M.SmoothPlastic, CanCollide = false })
	end
end
goldColumn = function(pos)
	local h = rng:NextNumber(9, 15)
	deco({ Size = Vector3.new(4, 1, 4), Position = pos + Vector3.new(0, 0.5, 0), Color = Color3.fromRGB(240, 200, 90), Material = M.SmoothPlastic })
	deco({ Size = Vector3.new(2.6, h, 2.6), Position = pos + Vector3.new(0, 1 + h / 2, 0), Color = Color3.fromRGB(250, 250, 255), Material = M.Marble })
	deco({ Size = Vector3.new(4, 1, 4), Position = pos + Vector3.new(0, 1.5 + h, 0), Color = Color3.fromRGB(240, 200, 90), Material = M.SmoothPlastic })
	local orb = deco({ Size = Vector3.new(1.6, 1.6, 1.6), CFrame = CFrame.new(pos + Vector3.new(0, 3 + h, 0)) * CFrame.Angles(math.rad(45), 0, math.rad(45)),
		Color = Color3.fromRGB(255, 240, 170), Material = M.Neon, CanCollide = false })
	make("PointLight", { Color = Color3.fromRGB(255, 230, 150), Range = 14, Brightness = 0.8, Parent = orb })
end

-- Templo dorado con cúpula redonda de cubitos y anillo de columnas
local function skyTemple(pos)
	deco({ Size = Vector3.new(34, 1.6, 34), Position = pos + Vector3.new(0, 0.8, 0), Color = Color3.fromRGB(245, 245, 255), Material = M.Marble })
	voxelDisc(CFrame.new(pos + Vector3.new(0, 2, 0)), 15, 2, 1, Color3.fromRGB(255, 215, 100), { CanCollide = true })
	for n = 0, 9 do
		local a = n / 10 * math.pi * 2
		if n ~= 0 then -- hueco de entrada
			local cp = pos + Vector3.new(math.cos(a) * 13, 0, math.sin(a) * 13)
			deco({ Size = Vector3.new(2.4, 14, 2.4), Position = cp + Vector3.new(0, 9.5, 0), Color = Color3.fromRGB(250, 250, 255), Material = M.Marble })
		end
	end
	voxelRing(CFrame.new(pos + Vector3.new(0, 17, 0)), 13, 28, Vector3.new(3.2, 1.6, 3), { Color3.fromRGB(255, 215, 100), Color3.fromRGB(255, 235, 150) },
		{ CanCollide = true })
	-- cúpula (media esfera de cubitos)
	local layers = 6
	for n = 0, layers - 1 do
		local y = (n + 0.5) * (14 / layers)
		local r = math.sqrt(math.max(0, 14 * 14 - y * y))
		voxelDisc(CFrame.new(pos + Vector3.new(0, 17.8 + y, 0)), math.max(1.5, r), 2, 14 / layers + 0.05,
			n % 2 == 0 and Color3.fromRGB(255, 205, 70) or Color3.fromRGB(245, 180, 50))
	end
	local top = deco({ Size = Vector3.new(2.5, 2.5, 2.5), CFrame = CFrame.new(pos + Vector3.new(0, 33, 0)) * CFrame.Angles(math.rad(45), 0, math.rad(45)),
		Color = Color3.fromRGB(255, 225, 120), Material = M.Neon, CanCollide = false })
	make("PointLight", { Color = Color3.fromRGB(255, 225, 140), Range = 40, Brightness = 2, Parent = top })
end

local ambienceCount = { Houses = 0, Bushes = 0, Chests = 0, Lamps = 0, Fruit = 0 }

-- Coloca algo en el suelo si el espacio está libre (devuelve la posición o nil)
-- force = true: no revisa si está libre (para el jardín pegado a su propia casa)
local function claim(pos, radius, force)
	local y = groundAt(pos.X, pos.Z)
	if not y or (not force and not isFree(pos, radius)) then
		return nil
	end
	local p = Vector3.new(pos.X, y, pos.Z)
	reserve(p, radius)
	return p
end

local function flat(a)
	return Vector3.new(math.cos(a), 0, math.sin(a))
end

local STALL_COLORS = { Color3.fromRGB(220, 60, 60), Color3.fromRGB(60, 130, 220), Color3.fromRGB(240, 180, 40), Color3.fromRGB(80, 180, 90) }

-- Una casita con su jardín (jardinera al lado y frutal atrás)
local function homestead(pos, faceTo, st, theme)
	house(pos, { Style = st, X = faceTo.X, Z = faceTo.Z })
	ambienceCount.Houses += 1
	local out = ((pos - faceTo) * Vector3.new(1, 0, 1)).Unit
	local perp = Vector3.new(-out.Z, 0, out.X)
	local fb = claim(pos + perp * 13.5 - out * 3, 3.5, true)
	if fb then
		flowerBed(fb, faceTo)
	end
	local ft = claim(pos + out * 17 - perp * 7, 8, true)
	if ft then
		fruitTree(ft, theme)
		ambienceCount.Fruit += 1
	end
end

-- Isla principal: aldea alrededor de la plaza (casas en anillo), farolas en los
-- caminos, bancas, pozo y puestos de mercado.
local HOUSE_ANGLES = { 0.42, 1.15, 2.0, 2.75, -0.42, -2.0 }

local function mainVillage(i, st, theme)
	local c = zoneCenter(i)
	local ringR = R * 0.72
	for _, a in ipairs(HOUSE_ANGLES) do
		for _, dr in ipairs({ 0, -12, 12 }) do
			local hp = claim(c + flat(a) * (ringR + dr), 14)
			if hp then
				homestead(hp, c, st, theme)
				break
			end
		end
	end
	-- farolas a ambos lados de cada camino hacia los puentes
	for _, a in ipairs(BRIDGE_ANGLES) do
		local dir = flat(a)
		local perp = Vector3.new(-dir.Z, 0, dir.X)
		for n, r in ipairs({ R * 0.4, R * 0.8 }) do
			local side = n == 1 and 1 or -1 -- una farola por lado, alternadas (sin amontonar)
			local lp = claim(c + dir * r + perp * side * 9, 2)
			if lp then
				lamp(lp, theme)
				ambienceCount.Lamps += 1
			end
		end
	end
	-- bancas alrededor de la plaza
	for _, a in ipairs({ 0.4, 2.75, -0.4, -2.75 }) do
		local bp = claim(c + flat(a) * 38, 3.5)
		if bp then
			bench(bp, c)
		end
	end
	-- pozo y dos puestos de mercado
	local wp = claim(c + flat(-1.2) * 52, 5)
	if wp then
		well(wp)
	end
	for n, a in ipairs({ 1.2, 2.0 }) do
		local sp = claim(c + flat(a) * 54, 5)
		if sp then
			stall(sp, c, STALL_COLORS[(i + n) % #STALL_COLORS + 1], theme)
		end
	end
end

local function ambience(i)
	local theme = Config.Zones[i].Theme
	local st = LOOK[theme]
	local c = zoneCenter(i)

	mainVillage(i, st, theme)
	for _ = 1, 4 do
		local b = randomSpot(i, 40, R - 14, 7)
		if b then
			hideBush(b, st)
			ambienceCount.Bushes += 1
		end
	end
	-- frutales, arbustos de bayas y hongos repartidos por la isla
	for _ = 1, 4 do
		local p = randomSpot(i, 45, R - 12, 9)
		if p then
			fruitTree(p, theme)
			ambienceCount.Fruit += 1
		end
	end
	for _ = 1, 4 do
		local p = randomSpot(i, 40, R - 8, 4)
		if p then
			mushroom(p, theme)
		end
	end
	-- ruinas antiguas (desierto, volcán y cosmos) y pilares de cristal (cosmos)
	if theme == "Desert" then
		local p = randomSpot(i, 60, R - 25, 12)
		if p then ruins(p, Color3.fromRGB(220, 180, 120), M.Sandstone) end
	elseif theme == "Volcano" then
		local p = randomSpot(i, 60, R - 25, 12)
		if p then ruins(p, Color3.fromRGB(70, 60, 60), M.Basalt) end
	elseif theme == "Cosmos" then
		local p = randomSpot(i, 60, R - 25, 12)
		if p then ruins(p, Color3.fromRGB(110, 90, 170), M.Slate) end
		for _ = 1, 4 do
			local q = randomSpot(i, 40, R - 10, 6)
			if q then pylon(q, ({ Color3.fromRGB(180, 90, 255), Color3.fromRGB(90, 200, 255) })[rng:NextInteger(1, 2)]) end
		end
	end

	for _, shape in ipairs(Config.ZoneShapes(i)) do
		local islet = shape.Islet
		if islet then
			local center = shape.Pos
			local gy = groundAt(center.X, center.Z) or 0
			local ground = Vector3.new(center.X, gy, center.Z)
			local fromMain = ((c - center) * Vector3.new(1, 0, 1)).Unit
			local entry = math.atan2(fromMain.Z, fromMain.X) -- por aquí llega el puente
			local function spot(r, a, radius)
				return claim(center + flat(entry + a) * r, radius)
			end
			if islet.Role == "Village" then
				-- aldea: pozo al centro, 5 casitas en anillo, farolas y mercado
				reserve(ground, 7)
				well(ground)
				for _, a in ipairs({ 1.1, 2.4, -2.4, -1.1 }) do
					local hp = spot(shape.R * 0.58, a, 14)
					if hp then
						homestead(hp, center, st, theme)
					end
				end
				for k = 0, 3 do
					local lp = spot(15, k / 4 * math.pi * 2 + 0.6, 2)
					if lp then
						lamp(lp, theme)
						ambienceCount.Lamps += 1
					end
				end
				local sp = spot(22, 0.45, 5)
				if sp then
					stall(sp, center, STALL_COLORS[i % #STALL_COLORS + 1], theme)
				end
				for _ = 1, 2 do
					local b = spotAt(center, 20, shape.R - 8, 8)
					if b then
						hideBush(b, st)
						ambienceCount.Bushes += 1
					end
				end
				for _ = 1, 3 do
					local t = spotAt(center, 24, shape.R - 6, 8)
					if t then
						if rng:NextNumber() < 0.6 then
							fruitTree(t, theme)
							ambienceCount.Fruit += 1
						else
							themePlant(theme, t)
						end
					end
				end
			elseif islet.Role == "Secret" then
				-- gruta secreta: la entrada mira al mar (hay que rodearla)
				local gp = ground - fromMain * 16
				local gy2 = groundAt(gp.X, gp.Z)
				if gy2 then
					gp = Vector3.new(gp.X, gy2, gp.Z)
					reserve(gp, 12)
					secretGrotto(i, gp, gp - fromMain * 10)
					ambienceCount.Chests += 1
				end
				local rp = spot(shape.R * 0.45, 1.3, 9)
				if rp then
					ruins(rp, Color3.fromRGB(160, 155, 145), M.Cobblestone)
				end
				for _ = 1, 4 do
					local t = spotAt(center, 10, shape.R - 6, 8)
					if t then
						themePlant(theme, t)
					end
				end
				for _ = 1, 3 do
					local t = spotAt(center, 8, shape.R - 5, 4)
					if t then
						mushroom(t, theme)
					end
				end
				for _ = 1, 2 do
					local b = spotAt(center, 10, shape.R - 8, 7)
					if b then
						hideBush(b, st)
						ambienceCount.Bushes += 1
					end
				end
				for k = -1, 1, 2 do
					local lp = spot(shape.R * 0.55, k * 0.6, 1.5)
					if lp then
						lamp(lp, theme)
						ambienceCount.Lamps += 1
					end
				end
			elseif islet.Role == "Arena" then
				-- el ring y los círculos de espera los arma ArenaService; aquí solo se deja libre y se decora alrededor
				local layout = Config.ArenaLayout(i)
				reserve(layout.Center, Config.Arena.RingRadius + 6)
				for _, pad in ipairs(layout.Pads) do
					reserve(pad.Pos, Config.Arena.PadRadius + 2)
				end
				for d = Config.Arena.RingRadius + 4, shape.R + 4, 6 do
					reserve(layout.Center + layout.ToMain * d, 9)
				end
				for k = 0, 5 do
					local lp = claim(center + flat(k / 6 * math.pi * 2 + 0.3) * (Config.Arena.RingRadius + 12), 1.5)
					if lp then
						lamp(lp, theme)
						ambienceCount.Lamps += 1
					end
				end
				for _, a in ipairs({ 1.3, -1.3, math.pi }) do
					local bp = spot(Config.Arena.RingRadius + 14, a, 3)
					if bp then
						bench(bp, center)
					end
				end
				for _ = 1, 3 do
					local t = spotAt(center, Config.Arena.RingRadius + 12, shape.R - 5, 7)
					if t then
						themePlant(theme, t)
					end
				end
			elseif islet.Role == "Garden" then
				-- jardín: fuente redonda al centro, jardineras en anillo, bancas y frutales
				reserve(ground, 8)
				voxelDisc(CFrame.new(ground + Vector3.new(0, 0.6, 0)), 7, 1, 1.2, Color3.fromRGB(200, 195, 190), { CanCollide = true })
				voxelDisc(CFrame.new(ground + Vector3.new(0, 1.3, 0)), 5.6, 1, 0.4, Color3.fromRGB(60, 160, 230), { Material = M.Glass, Transparency = 0.25 })
				deco({ Size = Vector3.new(1.4, 5, 1.4), Position = ground + Vector3.new(0, 3.5, 0), Color = Color3.fromRGB(220, 215, 210), Material = M.Marble })
				local jet = deco({ Size = Vector3.new(1, 1.6, 1), Position = ground + Vector3.new(0, 6.6, 0), Color = Color3.fromRGB(150, 220, 255), Material = M.Neon,
					Transparency = 0.3, CanCollide = false })
				make("ParticleEmitter", { Texture = "rbxasset://textures/particles/sparkles_main.dds", Rate = 12, Lifetime = NumberRange.new(0.8, 1.2),
					Speed = NumberRange.new(6, 9), SpreadAngle = Vector2.new(25, 25), Acceleration = Vector3.new(0, -18, 0),
					Size = NumberSequence.new(0.4), Color = ColorSequence.new(Color3.fromRGB(170, 225, 255)), Parent = jet })
				for k = 0, 5 do
					local fp = spot(15, k / 6 * math.pi * 2 + 0.5, 3.5)
					if fp then
						flowerBed(fp, center)
					end
				end
				for _, a in ipairs({ 0.9, -0.9 }) do
					local bp = spot(10.5, a + math.pi, 3)
					if bp then
						bench(bp, center)
					end
				end
				for _ = 1, 4 do
					local t = spotAt(center, 22, shape.R - 6, 8)
					if t then
						if rng:NextNumber() < 0.5 then
							fruitTree(t, theme)
							ambienceCount.Fruit += 1
						else
							themePlant(theme, t)
						end
					end
				end
				for _ = 1, 4 do
					local t = spotAt(center, 18, shape.R - 4, 4)
					if t then
						if theme == "Meadow" or theme == "Forest" then flowers(t) else mushroom(t, theme) end
					end
				end
			elseif islet.Role == "Treasure" then
				-- islote escondido (solo se llega pasando por el jardín)
				local parent = Config.IsletById[islet.From]
				local fromParent = ((zoneCenter(i) + parent.Offset - center) * Vector3.new(1, 0, 1)).Unit
				reserve(ground, 7)
				treasureChest(i, ground, ground + fromParent * 10)
				ambienceCount.Chests += 1
				for _ = 1, 3 do
					local t = spotAt(center, 10, shape.R - 4, 6)
					if t then
						if theme == "Meadow" or theme == "Desert" then palm(t) else themePlant(theme, t) end
					end
				end
				for _ = 1, 2 do
					local t = spotAt(center, 8, shape.R - 4, 4)
					if t then
						rock(t, Color3.fromRGB(150, 145, 140), M.Rock, rng:NextNumber(3, 5))
					end
				end
			elseif islet.Role == "Lookout" then
				-- mirador: torre de madera con escalera (se puede subir) y catalejo.
				-- Todo se arma "mirando" a la isla principal: la escalera queda al frente.
				reserve(ground, 10)
				local wood, dark = Color3.fromRGB(150, 105, 65), Color3.fromRGB(105, 70, 42)
				local H = 26
				local tcf = CFrame.lookAt(ground, ground + fromMain)
				local function piece(size, x, y, z, col, mat, extra)
					local props = { Size = size, CFrame = tcf * CFrame.new(x, y, z), Color = col, Material = mat }
					for key, v in pairs(extra or {}) do
						props[key] = v
					end
					return deco(props)
				end
				for _, x in ipairs({ -4, 4 }) do
					for _, z in ipairs({ -4, 4 }) do
						piece(Vector3.new(1.4, H, 1.4), x, H / 2, z, dark, M.Wood)
					end
				end
				for _, y in ipairs({ H * 0.4, H * 0.75 }) do
					for _, side in ipairs({ -1, 1 }) do
						piece(Vector3.new(9, 0.6, 0.6), 0, y, side * 4, dark, M.Wood)
						piece(Vector3.new(0.6, 0.6, 9), side * 4, y, 0, dark, M.Wood)
					end
				end
				-- piso completo y barandas con una entrada al frente (ahí llega la escalera caracol)
				piece(Vector3.new(12, 1, 12), 0, H + 0.5, 0, wood, M.WoodPlanks)
				piece(Vector3.new(12, 2.6, 0.5), 0, H + 2.3, 5.8, dark, M.Wood)
				piece(Vector3.new(0.5, 2.6, 12), -5.8, H + 2.3, 0, dark, M.Wood)
				piece(Vector3.new(0.5, 2.6, 12), 5.8, H + 2.3, 0, dark, M.Wood)
				piece(Vector3.new(4, 2.6, 0.5), -4, H + 2.3, -5.8, dark, M.Wood)
				piece(Vector3.new(4, 2.6, 0.5), 4, H + 2.3, -5.8, dark, M.Wood)
				-- paredes invisibles altas sobre las barandas (no te caes caminando arriba)
				piece(Vector3.new(12, 20, 0.5), 0, H + 11, 5.8, dark, M.Wood, { Transparency = 1 })
				piece(Vector3.new(0.5, 20, 12), -5.8, H + 11, 0, dark, M.Wood, { Transparency = 1 })
				piece(Vector3.new(0.5, 20, 12), 5.8, H + 11, 0, dark, M.Wood, { Transparency = 1 })
				piece(Vector3.new(4, 20, 0.5), -4, H + 11, -5.8, dark, M.Wood, { Transparency = 1 })
				piece(Vector3.new(4, 20, 0.5), 4, H + 11, -5.8, dark, M.Wood, { Transparency = 1 })
				-- descanso entre la entrada y la escalera
				piece(Vector3.new(4, 1, 4.6), 0, H + 0.5, -8.1, wood, M.WoodPlanks)
				-- barandas del descanso: al frente y a la derecha (la escalera llega por la izquierda)
				piece(Vector3.new(0.5, 2.6, 5.1), 2.25, H + 2.3, -8.3, dark, M.Wood)
				piece(Vector3.new(3, 2.6, 0.5), 0.9, H + 2.3, -10.6, dark, M.Wood)
				piece(Vector3.new(0.5, 2.6, 2.4), -2.25, H + 2.3, -7.1, dark, M.Wood) -- esquina izquierda (antes de la escalera)
				piece(Vector3.new(0.5, 20, 2.4), -2.25, H + 11, -7.1, dark, M.Wood, { Transparency = 1 })
				piece(Vector3.new(0.5, 20, 5.1), 2.25, H + 11, -8.3, dark, M.Wood, { Transparency = 1 })
				piece(Vector3.new(3, 20, 0.5), 0.9, H + 11, -10.6, dark, M.Wood, { Transparency = 1 })
				-- ESCALERA CARACOL alrededor de la torre: escalones de 1 de alto que se suben caminando
				-- (termina justo en el descanso de la entrada)
				local steps = H + 1
				local dA = 2.5 / 10 -- cada escalón avanza 2.5 studs por el borde
				for k = 1, steps do
					local a = -math.pi / 2 - (steps - k) * dA - dA * 0.6
					local y = k * (H + 1) / steps
					deco({ Size = Vector3.new(3.2, 1, 3), CFrame = tcf * CFrame.new(math.cos(a) * 10, y - 0.5, math.sin(a) * 10) * CFrame.Angles(0, -a, 0),
						Color = k % 2 == 0 and wood or wood:Lerp(dark, 0.3), Material = M.WoodPlanks })
					-- baranda por el borde de afuera de cada escalón (+ pared invisible alta)
					local rail = tcf * CFrame.new(math.cos(a) * 11.45, y + 1.3, math.sin(a) * 11.45) * CFrame.Angles(0, -a, 0)
					deco({ Size = Vector3.new(0.3, 2.6, 3), CFrame = rail, Color = dark, Material = M.Wood })
					deco({ Size = Vector3.new(0.3, 20, 3.2), CFrame = rail * CFrame.new(0, 8.7, 0), Transparency = 1, CastShadow = false, Color = dark, Material = M.Wood })
				end
				-- techo con bandera del color de la isla
				for _, x in ipairs({ -5.6, 5.6 }) do
					for _, z in ipairs({ -5.6, 5.6 }) do
						piece(Vector3.new(0.6, 6.5, 0.6), x, H + 4.8, z, dark, M.Wood)
					end
				end
				piece(Vector3.new(13, 1, 13), 0, H + 8.5, 0, Config.Zones[i].Color, M.SmoothPlastic)
				piece(Vector3.new(8, 1.5, 8), 0, H + 9.7, 0, Config.Zones[i].Color, M.SmoothPlastic)
				piece(Vector3.new(0.3, 6, 0.3), 0, H + 13, 0, dark, M.Wood)
				piece(Vector3.new(3, 1.8, 0.15), 1.6, H + 15, 0, Color3.fromRGB(255, 255, 255), M.Fabric, { CanCollide = false })

				-- catalejo mirando al mar
				piece(Vector3.new(0.4, 2.4, 0.4), 0, H + 2.2, 3.5, dark, M.Metal)
				deco({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(3, 0.8, 0.8),
					CFrame = tcf * CFrame.new(0, H + 3.6, 3.9) * CFrame.Angles(0.25, math.pi / 2, 0), Color = Color3.fromRGB(200, 160, 70), Material = M.Metal })
				for k = 0, 3 do
					local lp = spot(14, k / 4 * math.pi * 2 + 0.8, 1.5)
					if lp then
						lamp(lp, theme)
						ambienceCount.Lamps += 1
					end
				end
				for _ = 1, 4 do
					local t = spotAt(center, 14, shape.R - 5, 7)
					if t then
						themePlant(theme, t)
					end
				end
			elseif islet.Role == "Gateway" then
				reserve(ground, 6)
				reserve(ground + Vector3.new(0, 0, 10), 6) -- base del faro: sin orbes adentro
				lighthouse(ground + Vector3.new(0, 0, 10), Config.Zones[i].Color)
				local nextZone = Config.Zones[i + 1]
				local sign = block({ Size = Vector3.one, Position = ground + Vector3.new(0, 32, 10), Transparency = 1,
					CanCollide = false, CanQuery = false, CanTouch = false, Parent = Map })
				billboard(sign, nextZone and ("➡️ " .. nextZone.Name) or "🌌 Fin del mapa… por ahora",
					nextZone and nextZone.Color or Color3.new(1, 1, 1), Vector2.new(360, 80), nil, 220)
				for _, a in ipairs({ 0.5, -0.5, math.pi - 0.5, math.pi + 0.5 }) do
					local lp = spot(18, a, 1.5)
					if lp then
						lamp(lp, theme)
						ambienceCount.Lamps += 1
					end
				end
				for _, a in ipairs({ 1.4, -1.4 }) do
					local bp = spot(16, a, 3)
					if bp then
						bench(bp, center)
					end
				end
				for _ = 1, 2 do
					local t = spotAt(center, 20, shape.R - 6, 8)
					if t and math.abs(t.Z - center.Z) < 16 then
						t = nil -- no poner nada encima del camino de los puentes
					end
					if t then
						themePlant(theme, t)
					end
				end
			end
		end
	end
end

local function decorate(i)
	local theme = Config.Zones[i].Theme
	currentTheme = theme -- para elegir los modelos de la carpeta de esta isla
	local c = zoneCenter(i)
	if theme == "Volcano" then
		reserve(c + Vector3.new(-40, 0, -48), 30) -- el volcán va aquí
	end
	local ok, err = pcall(ambience, i)
	if not ok then
		warn("[World] Error en la ambientación de la isla " .. i .. ":", err)
	end
	if theme == "Meadow" then
		for _ = 1, 14 do local p = randomSpot(i, 40, R - 12, 10) if p then tree(p) end end
		for _ = 1, 10 do local p = randomSpot(i, 34, R - 6, 5) if p then flowers(p) end end
		for _ = 1, 6 do local p = randomSpot(i, 40, R - 6, 7) if p then rock(p, Color3.fromRGB(130, 130, 125)) end end
		-- palmeras en la playa
		for k = 1, 14 do
			local a = k / 14 * math.pi * 2 + 0.3
			if not nearBridge(a, 0.35) then
				local x, z = c.X + math.cos(a) * (R + 6), c.Z + math.sin(a) * (R + 6)
				local y = groundAt(x, z)
				if y then palm(Vector3.new(x, y, z)) end
			end
		end
	elseif theme == "Desert" then
		for _ = 1, 12 do local p = randomSpot(i, 34, R - 6, 8) if p then cactus(p) end end
		for _ = 1, 6 do local p = randomSpot(i, 40, R - 8, 9) if p then palm(p) end end
		for _ = 1, 7 do local p = randomSpot(i, 34, R - 4, 8) if p then rock(p, Color3.fromRGB(200, 140, 80), M.Sandstone, rng:NextNumber(5, 10)) end end
	elseif theme == "Ice" then
		for _ = 1, 14 do local p = randomSpot(i, 40, R - 10, 9) if p then pine(p, true) end end
		for _ = 1, 6 do local p = randomSpot(i, 34, R - 6, 6) if p then crystal(p, Color3.fromRGB(140, 220, 255)) end end
		for _ = 1, 5 do local p = randomSpot(i, 34, R - 4, 7) if p then rock(p, Color3.fromRGB(200, 230, 250), M.Ice) end end
	elseif theme == "Volcano" then
		volcano(i)
		for _ = 1, 4 do local p = randomSpot(i, 40, R - 10, 10) if p then lavaPool(p) end end
		for _ = 1, 9 do local p = randomSpot(i, 34, R - 4, 8) if p then rock(p, Color3.fromRGB(45, 35, 35), M.Basalt, rng:NextNumber(5, 11)) end end
	elseif theme == "Cosmos" then
		for _ = 1, 9 do local p = randomSpot(i, 34, R - 4, 7) if p then crystal(p, ({ Color3.fromRGB(180, 90, 255), Color3.fromRGB(90, 200, 255), Color3.fromRGB(255, 120, 230) })[rng:NextInteger(1, 3)], rng:NextNumber(8, 15)) end end
		for _ = 1, 8 do -- rocas flotantes
			local a = rng:NextNumber(0, math.pi * 2)
			local pos = c + Vector3.new(math.cos(a) * rng:NextNumber(30, R + 30), rng:NextNumber(18, 45), math.sin(a) * rng:NextNumber(30, R + 30))
			rock(pos, Color3.fromRGB(60, 45, 100), M.Slate, rng:NextNumber(4, 10))
		end
		-- planeta gigante REDONDO hecho de cuadraditos, con franjas y un aro de cubos
		local pc = c + Vector3.new(250, 230, -520)
		local bands = { Color3.fromRGB(125, 85, 210), Color3.fromRGB(150, 105, 230), Color3.fromRGB(105, 70, 190), Color3.fromRGB(175, 130, 245) }
		voxelSphere(pc, 78, 10, function(layer)
			return bands[math.floor(layer / 2) % #bands + 1]
		end)
		local tilt = CFrame.new(pc) * CFrame.Angles(0.32, 0.4, 0.22)
		voxelRing(tilt, 128, 64, Vector3.new(14, 3, 9), { Color3.fromRGB(235, 200, 255), Color3.fromRGB(200, 160, 250) })
		voxelRing(tilt, 108, 56, Vector3.new(11, 2.4, 7), { Color3.fromRGB(255, 225, 160), Color3.fromRGB(250, 205, 130) })
		-- dos lunas pequeñas
		voxelSphere(c + Vector3.new(-260, 170, -480), 22, 6, function(layer)
			return layer % 2 == 0 and Color3.fromRGB(200, 205, 225) or Color3.fromRGB(175, 180, 205)
		end)
		voxelSphere(c + Vector3.new(60, 260, -640), 14, 5, function(layer)
			return layer % 2 == 0 and Color3.fromRGB(255, 170, 110) or Color3.fromRGB(240, 140, 90)
		end)
	elseif theme == "Forest" then
		local big = randomSpot(i, 50, R - 40, 22)
		if big then
			bigTree(big, 2.3, { Leaf = FRUIT.Forest.Leaf, LeafMat = M.LeafyGrass, Trunk = FRUIT.Forest.Trunk, Fruits = FRUIT.Forest.Fruits, FruitMat = M.Neon })
		end
		for _ = 1, 16 do local p = randomSpot(i, 38, R - 8, 10) if p then fruitTree(p, "Forest") end end
		for _ = 1, 8 do local p = randomSpot(i, 36, R - 6, 7) if p then giantMushroom(p) end end
		for _ = 1, 8 do local p = randomSpot(i, 34, R - 6, 5) if p then flowers(p) end end
		for _ = 1, 6 do local p = randomSpot(i, 40, R - 4, 7) if p then rock(p, Color3.fromRGB(95, 120, 90), M.Slate, rng:NextNumber(4, 8)) end end
	elseif theme == "Candy" then
		for _ = 1, 12 do local p = randomSpot(i, 34, R - 6, 7) if p then lollipop(p) end end
		for _ = 1, 10 do local p = randomSpot(i, 34, R - 6, 4) if p then candyCane(p) end end
		for _ = 1, 10 do local p = randomSpot(i, 34, R - 4, 5) if p then gumdrop(p) end end
		for _ = 1, 5 do local p = randomSpot(i, 40, R - 4, 8) if p then rock(p, Color3.fromRGB(110, 65, 40), M.SmoothPlastic, rng:NextNumber(5, 9)) end end
		local rb = randomSpot(i, 70, R - 30, 26)
		if rb then
			rainbowArch(rb, flatDir(rng:NextNumber(0, math.pi * 2)), 26)
		end
	elseif theme == "Sky" then
		local tp = randomSpot(i, 60, R - 30, 22)
		if tp then
			skyTemple(tp)
		end
		for _ = 1, 10 do local p = randomSpot(i, 34, R - 6, 6) if p then cloudBush(p) end end
		for _ = 1, 10 do local p = randomSpot(i, 34, R - 6, 4) if p then goldColumn(p) end end
		local rb = randomSpot(i, 60, R - 30, 30)
		if rb then
			rainbowArch(rb, ((c - rb) * Vector3.new(1, 0, 1)).Unit, 30)
		end
		for _ = 1, 6 do -- nubes flotantes bajitas
			local a = rng:NextNumber(0, math.pi * 2)
			local r = rng:NextNumber(40, R - 20) -- solo sobre la isla principal (no tapan islotes ni la arena)
			cloudBush(c + Vector3.new(math.cos(a) * r, rng:NextNumber(35, 55), math.sin(a) * r))
		end
	end
end

-- Nubes de cuadraditos en el cielo de todo el mapa (estilo juguete)
local function skyClouds(folder)
	local first, last = zoneCenter(1), zoneCenter(#Config.Zones)
	local count = #Config.Zones * 6
	for _ = 1, count do
		local base = Vector3.new(rng:NextNumber(first.X - 400, last.X + 400), rng:NextNumber(150, 230), rng:NextNumber(-650, 650))
		local w = rng:NextNumber(30, 55)
		for k = 1, rng:NextInteger(4, 6) do
			local sz = Vector3.new(w * rng:NextNumber(0.4, 0.7), w * rng:NextNumber(0.18, 0.3), w * rng:NextNumber(0.35, 0.6))
			local off = Vector3.new(rng:NextNumber(-w * 0.45, w * 0.45), (k % 2) * sz.Y * 0.4, rng:NextNumber(-w * 0.25, w * 0.25))
			block({ Size = sz, Position = base + off, Color = Color3.fromRGB(255, 255, 255), Material = M.SmoothPlastic,
				CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false, Parent = folder })
		end
	end
end

---------------------------------------------------------------------------
-- ISLAS FLOTANTES: "raíz" de roca colgante bajo cada isla (según la temática)
---------------------------------------------------------------------------
local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end
local ROOT = {
	Meadow = { Bands = { rgb(150, 100, 60), rgb(132, 88, 52), rgb(120, 100, 80), rgb(140, 95, 58) }, Hang = "roots",
		HangCol = { rgb(110, 75, 45), rgb(90, 175, 60) }, Fringe = rgb(95, 185, 65), Fall = "water" },
	Desert = { Bands = { rgb(225, 165, 95), rgb(242, 205, 135), rgb(205, 135, 75), rgb(232, 182, 112) }, Hang = "stone",
		HangCol = { rgb(210, 145, 85), rgb(235, 190, 120) } },
	Ice = { Bands = { rgb(230, 242, 255), rgb(175, 212, 245), rgb(145, 192, 238) }, Hang = "icicle",
		HangCol = { rgb(190, 235, 255), rgb(225, 245, 255) }, HangMat = M.Ice, Fringe = rgb(250, 252, 255), Fall = "water" },
	Volcano = { Bands = { rgb(62, 48, 46), rgb(46, 37, 37), rgb(78, 57, 52) }, Hang = "stone",
		HangCol = { rgb(52, 42, 42), rgb(70, 52, 48) }, Glow = rgb(255, 110, 30), Fall = "lava" },
	Cosmos = { Bands = { rgb(62, 46, 118), rgb(46, 35, 92), rgb(82, 62, 152) }, Hang = "crystal",
		HangCol = { rgb(175, 120, 255), rgb(90, 220, 255), rgb(255, 130, 230) }, HangMat = M.Neon, Fall = "stars" },
	Forest = { Bands = { rgb(95, 65, 42), rgb(80, 56, 38), rgb(72, 92, 52), rgb(88, 62, 40) }, Hang = "roots",
		HangCol = { rgb(105, 72, 45), rgb(70, 145, 62) }, Fringe = rgb(70, 160, 75), Glow = rgb(200, 255, 120), Fall = "water" },
	Candy = { Bands = { rgb(125, 72, 45), rgb(152, 92, 56), rgb(110, 62, 40) }, Hang = "candy",
		HangCol = { rgb(255, 120, 185), rgb(120, 210, 255), rgb(255, 220, 90), rgb(150, 230, 120) }, Fringe = rgb(255, 238, 245), Fall = "chocolate" },
	Sky = { Bands = { rgb(248, 248, 255), rgb(228, 232, 252), rgb(252, 250, 245) }, Hang = "crystal",
		HangCol = { rgb(255, 215, 100), rgb(255, 245, 200) }, HangMat = M.Neon, Trim = rgb(255, 200, 70), Fall = "light" },
}

-- una "gota" colgante que se afina hacia abajo (estalactita, carámbano, cristal, raíz...)
local function hangDrop(pos, len, width, col, mat, style)
	local segs = 3
	local y = pos.Y
	for n = 1, segs do
		local w = width * (1 - (n - 1) / segs * 0.75)
		local h = len / segs
		local off = style == "roots" and Vector3.new(rng:NextNumber(-1, 1) * width * 0.4, 0, rng:NextNumber(-1, 1) * width * 0.4) or Vector3.zero
		deco({ Size = Vector3.new(w, h + 0.2, w), CFrame = CFrame.new(pos.X + off.X, y - h / 2, pos.Z + off.Z) * CFrame.Angles(0, rng:NextNumber(0, 1.5), 0),
			Color = col, Material = mat or M.SmoothPlastic, Transparency = mat == M.Ice and 0.15 or 0,
			CanCollide = false, CastShadow = false, Parent = Roots })
		y -= h
	end
	return Vector3.new(pos.X, y, pos.Z)
end

local function floatingRoot(center, radius, themeName, main)
	local rs = ROOT[themeName] or ROOT.Meadow
	local r0 = radius + 10
	local layerH = 6
	local L = math.max(4, math.floor((22 + radius * 0.45) / layerH + 0.5))
	local step = main and 12 or 8
	local topY = FLOOR_Y - 4.4 -- justo bajo la playa
	local layers = {}
	for k = 1, L do
		local f = (k - 1) / L
		local r = math.max(step * 0.6, r0 * (1 - f) ^ 0.75)
		local ox = k > 1 and rng:NextNumber(-1, 1) * r * 0.04 or 0
		local oz = k > 1 and rng:NextNumber(-1, 1) * r * 0.04 or 0
		local y = topY - layerH / 2 - (k - 1) * layerH
		local col = rs.Bands[(k - 1) % #rs.Bands + 1]:Lerp(Color3.new(0, 0, 0), f * 0.25)
		voxelDisc(CFrame.new(center.X + ox, y, center.Z + oz), r, step, layerH + 0.05, function(row)
			return row % 2 == 0 and col or col:Lerp(Color3.new(1, 1, 1), 0.06)
		end, { Parent = Roots, CanCollide = true, Material = M.Plastic })
		-- Palacio Celestial: franjas doradas brillantes entre capas de mármol
		if rs.Trim and k % 3 == 2 then
			voxelDisc(CFrame.new(center.X + ox, y + layerH / 2, center.Z + oz), r + 0.8, step, 0.9, rs.Trim,
				{ Parent = Roots, Material = M.Neon })
		end
		-- Volcán: grietas de lava brillando en los costados
		if rs.Glow and themeName == "Volcano" then
			for _ = 1, main and 5 or 2 do
				local a = rng:NextNumber(0, math.pi * 2)
				deco({ Size = Vector3.new(1.2, layerH * 0.8, rng:NextNumber(4, 9)), CFrame = CFrame.new(center.X + ox + math.cos(a) * (r - 0.3), y,
					center.Z + oz + math.sin(a) * (r - 0.3)) * CFrame.Angles(0, -a, 0), Color = rs.Glow, Material = M.Neon,
					CanCollide = false, CastShadow = false, Parent = Roots })
			end
		end
		layers[k] = { r = r, y = y, c = Vector3.new(center.X + ox, 0, center.Z + oz) }
	end
	-- punta de abajo: una gran estalactita en el centro
	local last = layers[L]
	hangDrop(Vector3.new(last.c.X, last.y - layerH / 2, last.c.Z), main and 40 or 16, math.max(4, last.r * 1.2), rs.Bands[1]:Lerp(Color3.new(0, 0, 0), 0.25))
	-- cosas colgando de las capas (más hacia los bordes)
	local count = main and 34 or 8
	for _ = 1, count do
		local k = rng:NextInteger(1, L)
		local ly = layers[k]
		local a = rng:NextNumber(0, math.pi * 2)
		local rr = ly.r * rng:NextNumber(0.7, 0.97)
		local pos = Vector3.new(ly.c.X + math.cos(a) * rr, ly.y - layerH / 2, ly.c.Z + math.sin(a) * rr)
		local col = rs.HangCol[rng:NextInteger(1, #rs.HangCol)]
		local len = rng:NextNumber(6, main and 26 or 12)
		if rs.Hang == "roots" then
			local tip = hangDrop(pos, len, 1.6, rs.HangCol[1], M.SmoothPlastic, "roots")
			-- enredadera verde con lucecitas (Bosque)
			if rs.Glow then
				deco({ Shape = Enum.PartType.Ball, Size = Vector3.one * 1.3, Position = tip, Color = rs.Glow, Material = M.Neon,
					CanCollide = false, CastShadow = false, Parent = Roots })
			end
		elseif rs.Hang == "candy" then
			local tip = hangDrop(pos, len * 0.6, 1.2, rgb(255, 250, 245), M.SmoothPlastic)
			deco({ Shape = Enum.PartType.Ball, Size = Vector3.one * rng:NextNumber(2.5, 4), Position = tip, Color = col, Material = M.SmoothPlastic,
				CanCollide = false, CastShadow = false, Parent = Roots })
		else
			hangDrop(pos, len, rng:NextNumber(2.5, 5), col, rs.HangMat)
		end
	end
	-- borde de arriba: pasto/nieve/glaseado que cae por la orilla
	if rs.Fringe then
		local n = main and 60 or 14
		for j = 1, n do
			local a = j / n * math.pi * 2 + rng:NextNumber(-0.04, 0.04)
			local h = rng:NextNumber(1.5, themeName == "Candy" and 7 or 4.5)
			local rr = r0 + 0.3
			deco({ Size = Vector3.new(rng:NextNumber(2.5, 5), h, 1.2), CFrame = CFrame.new(center.X + math.cos(a) * rr, topY - h / 2 + 0.6,
				center.Z + math.sin(a) * rr) * CFrame.Angles(0, -a + math.pi / 2, 0), Color = rs.Fringe, Material = M.SmoothPlastic,
				CanCollide = false, CastShadow = false, Parent = Roots })
		end
	end
	return L * layerH
end

-- CASCADA que cae desde la orilla al vacío (agua, lava, chocolate, luz o polvo de estrellas)
local FALL_STYLE = {
	water = { Color = rgb(120, 200, 255), Mat = M.Glass, Transp = 0.3, Mist = rgb(230, 245, 255) },
	lava = { Color = rgb(255, 110, 30), Mat = M.Neon, Transp = 0, Mist = rgb(255, 170, 60) },
	chocolate = { Color = rgb(170, 105, 62), Mat = M.Glass, Transp = 0.12, Mist = rgb(255, 200, 230), Sprinkles = true },
	light = { Color = rgb(255, 225, 140), Mat = M.Neon, Transp = 0.25, Mist = rgb(255, 245, 200) },
	stars = { Color = rgb(170, 120, 255), Mat = M.Neon, Transp = 0.35, Mist = rgb(220, 200, 255) },
}
local function waterfall(center, radius, angle, depth, kind)
	local fs = FALL_STYLE[kind]
	if not fs then
		return
	end
	local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))
	local edge = center + dir * (radius + 10.6)
	local cf = CFrame.lookAt(Vector3.new(edge.X, 0, edge.Z), Vector3.new(edge.X, 0, edge.Z) + dir)
	local len = depth + 60
	-- arroyo sobre la playa que llega al borde
	deco({ Size = Vector3.new(9, 0.4, 16), CFrame = cf * CFrame.new(0, FLOOR_Y - 1.2, 7.5), Color = fs.Color, Material = fs.Mat,
		Transparency = fs.Transp, CanCollide = false, CastShadow = false, Parent = Roots })
	-- la caída se hace por tramos: cada vez más ancha y más transparente, hasta deshacerse en neblina
	local segs = 14 -- tramos cortos: el cambio de ancho y transparencia casi no se nota
	local segLen = len / segs
	local top = FLOOR_Y - 1.2
	local fall
	for n = 1, segs do
		local f = (n - 1) / (segs - 1)
		local part = deco({ Size = Vector3.new(9 + f * 6, segLen + 0.6, 1.6), CFrame = cf * CFrame.new(0, top - (n - 0.5) * segLen, 0.8 + f * 1.5),
			Color = fs.Color:Lerp(fs.Mist, f * 0.5), Material = fs.Mat, Transparency = fs.Transp + (1 - fs.Transp) * (f ^ 1.6) * 0.85,
			CanCollide = false, CastShadow = false, Parent = Roots })
		if n == 1 then
			fall = part
		end
		if n == segs then
			-- neblina donde se deshace la cascada
			make("ParticleEmitter", {
				Texture = "rbxasset://textures/particles/smoke_main.dds", Color = ColorSequence.new(fs.Mist),
				Size = NumberSequence.new(10, 22), Transparency = NumberSequence.new(0.5, 1), Lifetime = NumberRange.new(3, 5),
				Rate = 8, Speed = NumberRange.new(3, 6), SpreadAngle = Vector2.new(60, 60), EmissionDirection = Enum.NormalId.Bottom,
				LightEmission = kind == "water" and 0.2 or 0.8, Parent = part,
			})
		end
	end
	local att = make("Attachment", { Position = Vector3.new(0, segLen / 2 - 1, 0), Parent = fall })
	make("ParticleEmitter", {
		Texture = "rbxasset://textures/particles/smoke_main.dds", Color = ColorSequence.new(fs.Mist),
		Size = NumberSequence.new(3, 7), Transparency = NumberSequence.new(0.55, 1), Lifetime = NumberRange.new(3, 5),
		Rate = 10, Speed = NumberRange.new(10, 16), EmissionDirection = Enum.NormalId.Bottom, SpreadAngle = Vector2.new(12, 12),
		LightEmission = kind == "water" and 0.2 or 0.8, Parent = att,
	})
	if fs.Sprinkles then -- chispas de colores (grageas) cayendo con el chocolate
		make("ParticleEmitter", {
			Texture = "rbxasset://textures/particles/sparkles_main.dds",
			Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, rgb(255, 90, 150)), ColorSequenceKeypoint.new(0.5, rgb(255, 220, 80)),
				ColorSequenceKeypoint.new(1, rgb(110, 210, 255)) }),
			Size = NumberSequence.new(3, 1.5), Lifetime = NumberRange.new(3, 4), Rate = 30, Speed = NumberRange.new(14, 20),
			EmissionDirection = Enum.NormalId.Bottom, SpreadAngle = Vector2.new(15, 15), LightEmission = 0.6, Parent = att,
		})
	end
end

---------------------------------------------------------------------------
-- MAPA
---------------------------------------------------------------------------
-- Puente de madera entre dos puntos (a la altura del suelo). Antes de ponerlo
-- se despeja el terreno encima del camino, así colinas/playa no lo tapan.
buildBridge = function(a, b, width)
	local T = workspace.Terrain
	a = Vector3.new(a.X, 0, a.Z)
	b = Vector3.new(b.X, 0, b.Z)
	table.insert(BRIDGES, { a, b, width })
	local len = (b - a).Magnitude
	local mid = (a + b) / 2
	local cf = CFrame.lookAt(mid, b)
	T:FillBlock(cf * CFrame.new(0, 8, 0), Vector3.new(width + 6, 16, len + 4), M.Air)
	local wood = Color3.fromRGB(150, 105, 65)
	local dark = Color3.fromRGB(105, 70, 42)
	-- tablones (alternando tono) sobre dos vigas
	local planks = math.max(1, math.floor(len / 2.5))
	for n = 0, planks - 1 do
		local z = -len / 2 + (n + 0.5) * (len / planks)
		block({ Size = Vector3.new(width, 0.6, len / planks - 0.15), CFrame = cf * CFrame.new(0, 0.3, z),
			Color = n % 2 == 0 and wood or wood:Lerp(dark, 0.3), Material = M.WoodPlanks, Parent = Map })
	end
	for _, side in ipairs({ -1, 1 }) do
		block({ Size = Vector3.new(0.8, 0.8, len), CFrame = cf * CFrame.new(side * (width / 2 - 0.6), -0.3, 0), Color = dark, Material = M.Wood, Parent = Map })
		-- barandas y postes
		block({ Size = Vector3.new(0.5, 0.5, len), CFrame = cf * CFrame.new(side * (width / 2 - 0.3), 3.4, 0), Color = dark, Material = M.Wood, Parent = Map })
		for z = -len / 2 + 1, len / 2 - 0.5, 5 do
			block({ Size = Vector3.new(0.7, 3.6, 0.7), CFrame = cf * CFrame.new(side * (width / 2 - 0.3), 1.6, z), Color = dark, Material = M.Wood, Parent = Map })
		end
		-- postes de entrada con farol
		for _, z in ipairs({ -len / 2, len / 2 }) do
			local post = block({ Size = Vector3.new(1.2, 5.5, 1.2), CFrame = cf * CFrame.new(side * (width / 2 - 0.3), 2.6, z), Color = dark, Material = M.Wood, Parent = Map })
			local bulb = block({ Shape = Enum.PartType.Ball, Size = Vector3.one * 1.2, CFrame = post.CFrame * CFrame.new(0, 3.3, 0),
				Color = Color3.fromRGB(255, 220, 140), Material = M.Neon, CanCollide = false, CastShadow = false, Parent = Map })
			make("PointLight", { Color = Color3.fromRGB(255, 210, 140), Range = 10, Brightness = 1, Parent = bulb })
		end
	end
end

-- Huevo decorado: cáscara brillante con manchas, franja en zigzag, pedestal
-- hundido en el suelo (sin parpadeos) y aro de luz. El cliente lo hace girar.
buildEgg = function(egg, pos, parent)
	local gy = groundAt(pos.X, pos.Z) or 0
	local base = Vector3.new(pos.X, gy, pos.Z)
	local rotZ = CFrame.Angles(0, 0, math.pi / 2)
	local function noShadow(props)
		props.CastShadow = false
		props.Parent = parent
		return block(props)
	end
	-- pedestal: empieza 1.5 studs BAJO el suelo para que no se mezcle con el terreno
	noShadow({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(3.4, 11, 11), CFrame = CFrame.new(base + Vector3.new(0, 0.2, 0)) * rotZ,
		Color = Color3.fromRGB(65, 68, 92), Material = M.Marble })
	noShadow({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.5, 11.8, 11.8), CFrame = CFrame.new(base + Vector3.new(0, 1.9, 0)) * rotZ,
		Color = Color3.fromRGB(235, 190, 70), Material = M.Metal })
	noShadow({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, 8.5, 8.5), CFrame = CFrame.new(base + Vector3.new(0, 2.15, 0)) * rotZ,
		Color = egg.Color, Material = M.Neon, Transparency = 0.55, CanCollide = false })

	local center = base + Vector3.new(0, 6.4, 0)
	local shell = noShadow({ Name = egg.Id, Size = Vector3.new(5, 7, 5), Position = center, Color = egg.Color,
		Material = M.SmoothPlastic, Reflectance = 0.12 })
	shell:SetAttribute("EggShell", true)
	make("SpecialMesh", { MeshType = Enum.MeshType.Sphere, Parent = shell })
	local light = egg.Color:Lerp(Color3.new(1, 1, 1), 0.55)
	local darkC = egg.Color:Lerp(Color3.new(0, 0, 0), 0.25)
	local function stick(props)
		props.Anchored = false
		props.Massless = true
		props.CanCollide = false
		props.CanQuery = false
		props.CanTouch = false
		props.CastShadow = false
		props.Parent = parent
		local p = make("Part", props)
		make("WeldConstraint", { Part0 = shell, Part1 = p, Parent = p })
		return p
	end
	-- manchas sobre la superficie del huevo (elipsoide 2.5 x 3.5 x 2.5)
	for n = 1, 9 do
		local y = rng:NextNumber(-0.55, 0.85)
		local a = n / 9 * math.pi * 2 + rng:NextNumber(-0.3, 0.3)
		local dir = Vector3.new(math.cos(a) * math.sqrt(1 - y * y), y, math.sin(a) * math.sqrt(1 - y * y))
		local surf = Vector3.new(dir.X * 2.5, dir.Y * 3.5, dir.Z * 2.5)
		local normal = Vector3.new(dir.X / 2.5, dir.Y / 3.5, dir.Z / 2.5).Unit
		local size = rng:NextNumber(0.9, 1.5)
		local spot = stick({ Size = Vector3.new(size, size, 0.3), Color = light, Material = M.SmoothPlastic,
			CFrame = CFrame.lookAt(center + surf * 0.97, center + surf + normal) })
		make("SpecialMesh", { MeshType = Enum.MeshType.Sphere, Parent = spot })
	end
	-- franja en zigzag en la cintura
	for n = 0, 15 do
		local a = n / 16 * math.pi * 2
		local out = Vector3.new(math.cos(a), 0, math.sin(a))
		local p = center + out * 2.42
		stick({ Size = Vector3.new(0.62, 0.62, 0.18), Color = n % 2 == 0 and Color3.new(1, 1, 1) or darkC, Material = M.SmoothPlastic,
			CFrame = CFrame.lookAt(p, p + out) * CFrame.Angles(0, 0, math.rad(45)) })
	end
	-- coronita brillante arriba
	local top = stick({ Shape = Enum.PartType.Ball, Size = Vector3.one * 0.9, Color = Color3.fromRGB(255, 240, 160), Material = M.Neon,
		CFrame = CFrame.new(center + Vector3.new(0, 3.6, 0)) })
	make("PointLight", { Color = egg.Color, Range = 16, Brightness = 2, Parent = shell })
	make("Sparkles", { SparkleColor = egg.Color, Parent = top })
	billboard(shell, egg.Stars and ("🎨 SKINS\n⭐ " .. egg.Stars) or (egg.Name .. "\n💰 " .. Util.Format(egg.Price)),
		egg.Stars and Color3.fromRGB(255, 230, 120) or Color3.new(1, 1, 1), egg.Stars and Vector2.new(560, 260) or Vector2.new(220, 76), Vector3.new(0, egg.Stars and 10 or 6, 0), egg.Stars and 200 or 90)
	local prompt = make("ProximityPrompt", {
		ActionText = "Abrir", ObjectText = egg.Name, HoldDuration = 0,
		MaxActivationDistance = 14, RequiresLineOfSight = false, Parent = shell,
	})
	prompt:SetAttribute(egg.Stars and "SkinEggId" or "EggId", egg.Id)
	if egg.Stars then
		-- huevo de skins: brillo arcoíris y estrellitas
		make("ParticleEmitter", { Texture = "rbxasset://textures/particles/sparkles_main.dds", LightEmission = 1, Rate = 10,
			Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 90, 90)), ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 230, 90)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(120, 160, 255)) }), Lifetime = NumberRange.new(1, 1.6), Speed = NumberRange.new(1, 3),
			SpreadAngle = Vector2.new(180, 180), Size = NumberSequence.new(0.6, 0), Parent = shell })
	end
	return shell
end

local function safeZoneMarker(pos, radius)
	local ring = block({ Name = "SafeZone", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, radius * 2, radius * 2),
		CFrame = CFrame.new(pos + Vector3.new(0, 0.35, 0)) * CFrame.Angles(0, 0, math.pi / 2), Color = Color3.fromRGB(90, 255, 150),
		Material = M.ForceField, Transparency = 0.3, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false, Parent = Map })
	return ring
end

-- Justo encima del punto de venta (donde está la moneda amarilla), mirando al centro de la isla
function World.SellCFrame(zone)
	local pad = Config.SellPadPos(zone)
	local pos = pad + Vector3.new(0, (padY[zone] or 0) + 3.5, 0)
	local center = zoneCenter(zone)
	return CFrame.lookAt(pos, Vector3.new(center.X, pos.Y, center.Z))
end

function World.HomeCFrame(zone)
	if zone <= 1 then
		return CFrame.new(Config.SpawnPos() + Vector3.new(0, spawnY + 4, 0))
	end
	-- al lado del punto de venta (no encima), mirando al centro de la isla
	local pad = Config.SellPadPos(zone)
	local center = zoneCenter(zone)
	local toCenter = ((center - pad) * Vector3.new(1, 0, 1)).Unit
	local spot = pad + toCenter * 10
	local pos = Vector3.new(spot.X, (groundAt(spot.X, spot.Z) or padY[zone] or 0) + 4, spot.Z)
	return CFrame.lookAt(pos, Vector3.new(center.X, pos.Y, center.Z))
end

---------------------------------------------------------------------------
-- ESTILO BLOQUES: convierte la decoración hecha por código en bloques de
-- plástico con studs, colores más vivos y sin esferas (todo cuadrado).
-- No toca: modelos del Creator Store, huevos, puertas, orbes, luces neón,
-- vidrio ni piezas invisibles.
---------------------------------------------------------------------------
local KEEP_MATERIAL = { [M.Neon] = true, [M.Glass] = true, [M.ForceField] = true, [M.Ice] = true, [M.Foil] = true }
local function vivid(color)
	local h, sat, v = color:ToHSV()
	if sat < 0.08 then
		return Color3.fromHSV(h, sat, math.min(1, v * 1.05))
	end
	return Color3.fromHSV(h, math.min(1, sat * 1.2 + 0.05), math.min(1, v * 1.08 + 0.03))
end
local function voxelize(root, skip)
	local count = 0
	for _, part in ipairs(root:GetDescendants()) do
		if part:IsA("Part") and not part:IsA("SpawnLocation") and part.Transparency < 0.9 and not KEEP_MATERIAL[part.Material]
			and not part:GetAttribute("SpinCoin") and not part:GetAttribute("KeepShape") and part.Name ~= "SafeZone" then
			local skipIt = skip[part] == true
			local anc = part.Parent
			while anc and anc ~= root do
				if skip[anc] or anc:GetAttribute("FromStore") then
					skipIt = true
					break
				end
				anc = anc.Parent
			end
			if not skipIt then
				if part.Shape ~= Enum.PartType.Block then
					part.Shape = Enum.PartType.Block
				end
				part.Color = vivid(part.Color)
				-- los bloques chiquitos sin studs (se ven más limpios)
				if math.min(part.Size.X, part.Size.Y, part.Size.Z) >= 0.8 then
					studs(part, true)
				else
					part.Material = M.SmoothPlastic
				end
				count += 1
			end
		end
	end
	return count
end

-- v19: BORDE TRANSPARENTE alrededor de cada isla e islote: un vidrio bajito que se
-- ve (para saber dónde termina la isla) y un muro invisible más alto que no deja
-- caer. Deja hueco en cada puente, así nunca tapa el paso.
local function distToSegment(p, a, b)
	local ab = b - a
	local t = math.clamp((p - a):Dot(ab) / math.max(ab:Dot(ab), 1e-6), 0, 1)
	return (p - (a + ab * t)).Magnitude
end

local function buildEdgeRails()
	local folder = make("Folder", { Name = "BordesIslas", Parent = workspace })
	local count = 0
	for i, zone in ipairs(Config.Zones) do
		local shapes = Config.ZoneShapes(i)
		local glow = zone.Color:Lerp(Color3.new(1, 1, 1), 0.45)
		for si, shape in ipairs(shapes) do
			local br = shape.R + 8
			local segs = math.max(16, math.ceil(2 * math.pi * br / 10))
			local segLen = 2 * math.pi * br / segs + 0.6
			for n = 0, segs - 1 do
				local a = (n + 0.5) / segs * math.pi * 2
				local p = Vector3.new(shape.Pos.X + math.cos(a) * br, 0, shape.Pos.Z + math.sin(a) * br)
				local open = false
				-- dentro de otra parte de la misma zona (islas que se tocan)
				for sj, other in ipairs(shapes) do
					if sj ~= si and Vector2.new(p.X - other.Pos.X, p.Z - other.Pos.Z).Magnitude < other.R + 10 then
						open = true
					end
				end
				-- hueco en los puentes
				if not open then
					for _, b in ipairs(BRIDGES) do
						if distToSegment(p, b[1], b[2]) < b[3] / 2 + 5 then
							open = true
							break
						end
					end
				end
				if not open then
					local cf = CFrame.new(p) * CFrame.Angles(0, -a, 0)
					-- muro invisible (no se ve, no tapa la cámara)
					block({ Name = "Borde", Size = Vector3.new(1, 18, segLen), CFrame = cf * CFrame.new(0, FLOOR_Y + 7.6, 0),
						Transparency = 1, CanQuery = false, CanTouch = false, CastShadow = false, Parent = folder })
					-- vidrio bajito y una línea de luz encima: se ve el límite sin estorbar la vista
					block({ Name = "BordeVidrio", Size = Vector3.new(0.4, 3.2, segLen), CFrame = cf * CFrame.new(0, FLOOR_Y + 0.2, 0),
						Color = glow:Lerp(Color3.fromRGB(170, 230, 255), 0.5), Material = M.Glass, Transparency = 0.4, CanCollide = false, CanQuery = false, CanTouch = false,
						CastShadow = false, Parent = folder })
					block({ Name = "BordeLuz", Size = Vector3.new(0.5, 0.25, segLen), CFrame = cf * CFrame.new(0, FLOOR_Y + 1.85, 0),
						Color = glow, Material = M.Neon, Transparency = 0.2, CanCollide = false, CanQuery = false, CanTouch = false,
						CastShadow = false, Parent = folder })
					count += 1
				end
			end
		end
	end
	print("[World] Borde de islas: " .. count .. " tramos")
end

function World.Build()
	Map = make("Folder", { Name = "Map", Parent = workspace })
	Decor = make("Folder", { Name = "Decor", Parent = Map })
	Ground = make("Folder", { Name = "Suelo", Parent = Map })
	local gates = make("Folder", { Name = "Gates", Parent = Map })
	local eggs = make("Folder", { Name = "Eggs", Parent = Map })
	OrbFolder = make("Folder", { Name = "Orbs", Parent = workspace })

	buildSea()
	Roots = make("Folder", { Name = "Raices", Parent = Map })
	for i = 1, #Config.Zones do
		reserve(zoneCenter(i) + Vector3.new(-55, 0, -55), 14) -- tablero de estadísticas (uno en cada isla)
		reserve(Config.TeleportPadPos(i), 12) -- plataforma de teletransporte: sin árboles ni casas
		if i == Config.CompMinZone then
			reserve(Config.CompPortalPos(), 21) -- portal del modo competitivo (sin banca delante)
		end
		reserve(Config.SkinEggPos(i), 14) -- huevo de skins
		buildIsland(i)
		-- ISLAS FLOTANTES: raíz de roca colgante bajo la isla y cada islote, y una cascada al vacío
		local themeName = Config.Zones[i].Theme
		for _, shape in ipairs(Config.ZoneShapes(i)) do
			local depth = floatingRoot(shape.Pos, shape.R, themeName, shape.Main)
			if shape.Main then
				local fallKind = (ROOT[themeName] or {}).Fall
				-- primer lado sin puente (empezando en un ángulo al azar; siempre encuentra uno)
				local start = rng:NextNumber(0, math.pi * 2)
				for n = 0, 62 do
					local a = start + n * 0.1
					if not nearBridge(a, 0.4) then
						waterfall(shape.Pos, shape.R, a, depth, fallKind)
						break
					end
				end
			end
		end
	end

	for i, zone in ipairs(Config.Zones) do
		local c = zoneCenter(i)
		zoneCount[i] = 0
		reserve(c, 26) -- centro libre
		reserve(Config.SellPadPos(i), 16)

		-- cartel de zona
		local sign = block({ Size = Vector3.one, Position = c + Vector3.new(0, 32, -R + 20),
			Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false, Parent = Map })
		billboard(sign, zone.Name .. "\n✨ Orbes x" .. Util.Format(zone.Mult), zone.Color, Vector2.new(520, 170), nil, 260)

		-- punto de venta (zona segura)
		local padPos = Config.SellPadPos(i)
		padY[i] = groundAt(padPos.X, padPos.Z) or 0
		padPos += Vector3.new(0, padY[i], 0)
		local pad = block({ Name = "SellPad", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1, 14, 14),
			CFrame = CFrame.new(padPos + Vector3.new(0, 0.4, 0)) * CFrame.Angles(0, 0, math.pi / 2),
			Color = Color3.fromRGB(70, 190, 100), Material = M.SmoothPlastic, Parent = Map })
		-- moneda gigante flotando ALTO (antes quedaba a la altura de la cabeza y atravesaba al jugador)
		local coin = block({ Name = "SellCoin", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.6, 5, 5), CFrame = CFrame.new(padPos + Vector3.new(0, 12, 0)),
			Color = Color3.fromRGB(240, 190, 50), Material = M.Metal, Reflectance = 0.15, CanCollide = false, CanQuery = false,
			CastShadow = false, Parent = Map })
		coin:SetAttribute("SpinCoin", true) -- la hace girar cada cliente (fluido y sin gastar red)
		make("PointLight", { Color = Color3.fromRGB(255, 220, 80), Range = 12, Brightness = 1, Parent = coin })
		billboard(pad, "💰 VENDER", Color3.fromRGB(120, 255, 140), Vector2.new(200, 60), Vector3.new(0, 16, 0), 110)
		safeZoneMarker(padPos, Config.PvP.SellSafeRadius)
		-- (la venta se revisa por distancia en el servidor: ver checkSellPads)

		-- v19: PLATAFORMA DE TELETRANSPORTE (el cliente abre el menú tras 3 s encima)
		do
			local tpFolder = Map:FindFirstChild("Teletransportes") or make("Folder", { Name = "Teletransportes", Parent = Map })
			local tp = Config.TeleportPadPos(i)
			local ty = groundAt(tp.X, tp.Z) or 0
			tp += Vector3.new(0, ty, 0)
			local rotZ = CFrame.Angles(0, 0, math.pi / 2)
			local purple, cyan = Color3.fromRGB(150, 90, 255), Color3.fromRGB(90, 230, 255)
			local base = block({ Name = "TeleportPad", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.2, 12, 12),
				CFrame = CFrame.new(tp + Vector3.new(0, 0.5, 0)) * rotZ, Color = Color3.fromRGB(55, 45, 90), Material = M.Marble, Parent = tpFolder })
			base:SetAttribute("TeleportPad", i)
			block({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3, 10.5, 10.5), CFrame = CFrame.new(tp + Vector3.new(0, 1.15, 0)) * rotZ,
				Color = purple, Material = M.Neon, Transparency = 0.25, CanCollide = false, CastShadow = false, Parent = tpFolder })
			block({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.35, 7, 7), CFrame = CFrame.new(tp + Vector3.new(0, 1.2, 0)) * rotZ,
				Color = Color3.fromRGB(40, 30, 70), Material = M.SmoothPlastic, CanCollide = false, CastShadow = false, Parent = tpFolder })
			-- pilares con cristal en la punta
			for k = 0, 3 do
				local a = k / 4 * math.pi * 2 + math.pi / 4
				local pp = tp + Vector3.new(math.cos(a) * 6.6, 0, math.sin(a) * 6.6)
				block({ Size = Vector3.new(1.2, 6, 1.2), Position = pp + Vector3.new(0, 3, 0), Color = Color3.fromRGB(70, 60, 110), Material = M.Marble, Parent = tpFolder })
				local gem = block({ Size = Vector3.new(1.3, 1.3, 1.3), CFrame = CFrame.new(pp + Vector3.new(0, 7, 0)) * CFrame.Angles(math.pi / 4, 0, math.pi / 4),
					Color = cyan, Material = M.Neon, CanCollide = false, CastShadow = false, Parent = tpFolder })
				make("PointLight", { Color = cyan, Range = 8, Brightness = 1, Parent = gem })
			end
			-- columna de luz y chispas que suben
			local beam = block({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(9, 6.5, 6.5), CFrame = CFrame.new(tp + Vector3.new(0, 5.8, 0)) * rotZ,
				Color = purple, Material = M.ForceField, Transparency = 0.3, CanCollide = false, CanQuery = false, CanTouch = false,
				CastShadow = false, Parent = tpFolder })
			make("ParticleEmitter", { Color = ColorSequence.new(cyan, purple), LightEmission = 1, Rate = 14, Lifetime = NumberRange.new(1.2, 2),
				Speed = NumberRange.new(3, 6), EmissionDirection = Enum.NormalId.Right, SpreadAngle = Vector2.new(8, 8),
				Size = NumberSequence.new(0.5, 0), Texture = "rbxasset://textures/particles/sparkles_main.dds", Parent = beam })
			billboard(base, "🌀 TELETRANSPORTE\nQuédate 3 s encima", Color3.fromRGB(190, 160, 255), Vector2.new(240, 70), Vector3.new(0, 11, 0), 110)
		end

		-- huevos de esta zona
		local k = 0
		for _, egg in ipairs(Config.Eggs) do
			if egg.Zone == i then
				local pos = Config.EggPos(i, k)
				reserve(pos, 18) -- sin árboles pegados al huevo (tapaban la cámara)
				k += 1
				buildEgg(egg, pos, eggs)
			end
		end
		-- v21: huevo de skins de esta isla (se paga con ⭐)
		for _, egg in ipairs(Config.SkinEggs) do
			if egg.Zone == i then
				buildEgg(egg, Config.SkinEggPos(i), eggs)
			end
		end

		-- puentes gratis hacia los islotes de esta zona
		for _, islet in ipairs(Config.Islets) do
			local target = c + islet.Offset
			if islet.From then
				-- islote encadenado: el puente sale del islote "padre"
				local parent = Config.IsletById[islet.From]
				local from = c + parent.Offset
				local dir = (target - from).Unit
				buildBridge(from + dir * (parent.Radius - 7), target - dir * (islet.Radius - 7), 10)
			else
				local dir = (target - c).Unit
				buildBridge(c + dir * (R - 7), target - dir * (islet.Radius - 7), 12)
			end
		end

		-- puente desde el islote-faro de la zona anterior + puerta y muro de compra
		if i > 1 then
			local gateIslet
			for _, islet in ipairs(Config.Islets) do
				if islet.Role == "Gateway" then
					gateIslet = islet
				end
			end
			local from = zoneCenter(i - 1) + gateIslet.Offset
			local dir = (c - from).Unit
			buildBridge(from + dir * (gateIslet.Radius - 7), c - dir * (R - 7), 14)

			-- muro invisible alrededor de TODA la zona (isla + islotes): no se puede
			-- pasar (ni nadando ni saltando) hasta comprarla. El cliente lo quita
			-- solo para quien ya la desbloqueó.
			for _, shape in ipairs(Config.ZoneShapes(i)) do
				local br = shape.R + Config.BarrierPad
				local segs = math.max(12, math.ceil(2 * math.pi * br / 16))
				for n = 0, segs - 1 do
					local a = n / segs * math.pi * 2
					local wall = block({ Name = "Barrier_" .. i, Size = Vector3.new(2, 400, 2 * math.pi * br / segs + 2),
						CFrame = CFrame.new(shape.Pos + Vector3.new(math.cos(a) * br, 160, math.sin(a) * br)) * CFrame.Angles(0, -a, 0),
						Transparency = 1, CanQuery = false, CanTouch = false, CastShadow = false, Parent = gates })
					wall:SetAttribute("Zone", i)
					wall:SetAttribute("Hidden", true)
				end
			end

			-- puerta visible sobre el puente, con botón de compra
			local gatePos = c - dir * (Config.BarrierRadius + 1.5)
			local gate = block({ Name = "Gate_" .. i, Size = Vector3.new(2, 20, 15), CFrame = CFrame.lookAt(gatePos + Vector3.new(0, 10.5, 0),
				gatePos + Vector3.new(0, 10.5, 0) + Vector3.new(dir.Z, 0, -dir.X)),
				Color = zone.Color, Material = M.ForceField, Transparency = 0.2, CanQuery = false, Parent = gates })
			gate:SetAttribute("Zone", i)
			-- arco de piedra alrededor de la puerta (decoración)
			for _, side in ipairs({ -1, 1 }) do
				local pillarPos = gatePos + Vector3.new(-dir.Z, 0, dir.X) * side * 8.5
				deco({ Size = Vector3.new(2.5, 22, 2.5), Position = pillarPos + Vector3.new(0, 10.5, 0), Color = Color3.fromRGB(150, 145, 140), Material = M.Cobblestone })
				deco({ Shape = Enum.PartType.Ball, Size = Vector3.one * 3, Position = pillarPos + Vector3.new(0, 22.5, 0), Color = zone.Color, Material = M.SmoothPlastic, CastShadow = false })
			end
			deco({ Size = Vector3.new(2.5, 2.5, 19.5), CFrame = gate.CFrame * CFrame.new(0, 10.5, 0), Color = Color3.fromRGB(150, 145, 140), Material = M.Cobblestone })
			billboard(gate, "🔒 " .. zone.Name .. "\n💰 " .. Util.Format(zone.Price), Color3.fromRGB(255, 230, 120), Vector2.new(300, 100), Vector3.new(0, 15, 0), 160)
			local at = make("Attachment", { Parent = gate })
			at.WorldPosition = gatePos - dir * 3 + Vector3.new(0, 2.5, 0)
			local prompt = make("ProximityPrompt", {
				ActionText = "Comprar isla (💰 " .. Util.Format(zone.Price) .. ")", ObjectText = zone.Name,
				HoldDuration = 0, MaxActivationDistance = 20, RequiresLineOfSight = false, Parent = at,
			})
			prompt.Triggered:Connect(function(player)
				Deps.Progression.BuyZone(player, i)
			end)
		end

		decorate(i)
	end

	-- aparición (zona segura)
	spawnY = groundAt(Config.SpawnPos().X, Config.SpawnPos().Z) or 0
	World.Spawn = make("SpawnLocation", {
		Anchored = true, Shape = Enum.PartType.Cylinder, Size = Vector3.new(1, 14, 14),
		CFrame = CFrame.new(Config.SpawnPos() + Vector3.new(0, spawnY + 0.4, 0)) * CFrame.Angles(0, 0, math.pi / 2),
		Neutral = true, Duration = 0, Color = Color3.fromRGB(215, 225, 235), Material = M.SmoothPlastic, Transparency = 0, Parent = Map,
	})
	local safe = safeZoneMarker(Config.SpawnPos() + Vector3.new(0, spawnY, 0), Config.PvP.SpawnSafeRadius)
	billboard(safe, "🛡️ ZONA SEGURA", Color3.fromRGB(120, 255, 160), Vector2.new(200, 46), Vector3.new(0, 9, 0), 80)

	-- tablero global (lo rellena LeaderboardService)
	-- un tablero en CADA isla (todos muestran el mismo top global)
	World.Boards = {}
	local boards = make("Folder", { Name = "Leaderboard", Parent = Map })
	for i = 1, #Config.Zones do
		-- busca un lugar con vista libre hacia el centro de la isla (en el Volcán el borde del cráter lo tapaba)
		local bp, gy
		local view = RaycastParams.new()
		view.FilterType = Enum.RaycastFilterType.Include
		view.FilterDescendantsInstances = { Ground, workspace.Terrain }
		for _, ang in ipairs({ 225, 205, 245, 185, 265, 160, 290, 135 }) do
			local a = math.rad(ang)
			local cand = zoneCenter(i) + Vector3.new(math.cos(a), 0, math.sin(a)) * 78
			local cy = groundAt(cand.X, cand.Z)
			if cy then
				local from = cand + Vector3.new(0, cy + 6, 0)
				local to = Vector3.new(zoneCenter(i).X, from.Y, zoneCenter(i).Z)
				local dir = (to - from).Unit * 40
				local blocked = workspace:Raycast(from + dir.Unit * 2, dir, view)
					or workspace:Raycast(from + Vector3.new(0, 8, 0) + dir.Unit * 2, dir, view)
				if not blocked or not bp then
					bp, gy = cand, cy
				end
				if not blocked then
					break
				end
			end
		end
		bp = bp or (zoneCenter(i) + Vector3.new(-55, 0, -55))
		gy = gy or groundAt(bp.X, bp.Z) or zoneCenter(i).Y
		local board = block({ Name = "Leaderboard_" .. i, Size = Vector3.new(22, 26, 1),
			Position = bp + Vector3.new(0, gy + 13, 0), Color = Color3.fromRGB(25, 25, 40), Parent = boards })
		board.CFrame = CFrame.lookAt(board.Position, Vector3.new(zoneCenter(i).X, board.Position.Y, zoneCenter(i).Z)) * CFrame.Angles(0, math.pi, 0)
		-- marco del color de la isla
		local zc = Config.Zones[i].Color
		for _, e in ipairs({ { 0, 13.4, 23.6, 1.2 }, { 0, -13.4, 23.6, 1.2 }, { 11.4, 0, 1.2, 28 }, { -11.4, 0, 1.2, 28 } }) do
			block({ Name = "Marco", Size = Vector3.new(e[3], e[4], 1.6), CFrame = board.CFrame * CFrame.new(e[1], e[2], 0), Color = zc,
				Material = M.SmoothPlastic, CanCollide = false, Parent = boards })
		end
		World.Boards[i] = board
	end
	World.Board = World.Boards[1]

	if ServerStorage:FindFirstChild("Decoracion") then
		print("[World] Modelos del Creator Store usados: " .. assetsUsed)
	else
		print("[World] (Opcional) Crea ServerStorage > Decoracion para usar modelos del Creator Store. Ver DECORACION.md")
	end
	print(string.format("[World] Mapa listo: %d casas, %d farolas, %d frutales, %d arbustos para esconderse, %d cofres secretos",
		ambienceCount.Houses, ambienceCount.Lamps, ambienceCount.Fruit, ambienceCount.Bushes, ambienceCount.Chests))
	if #placedAssets > 0 then
		task.delay(1.5, regroundAssets) -- esperar a que el terreno sea detectable
	end
	local clouds = make("Folder", { Name = "Nubes", Parent = Map })
	skyClouds(clouds)
	local skip = { [Ground] = true }
	for _, name in ipairs({ "Gates", "Eggs", "Leaderboard", "Nubes", "Teletransportes" }) do
		local f = Map:FindFirstChild(name)
		if f then
			skip[f] = true
		end
	end
	print("[World] Piezas convertidas a estilo bloques: " .. voxelize(Map, skip))
	buildEdgeRails()

	-- ambiente: día soleado tropical
	-- tarde soleada: el sol algo más bajo da sombras más largas y con más volumen
	Lighting.ClockTime = 15.2
	Lighting.GeographicLatitude = 35
	Lighting.Brightness = 2.6
	Lighting.GlobalShadows = true
	pcall(function()
		Lighting.ShadowSoftness = 0.6 -- sombras suaves (estilo caricatura)
	end)
	-- Studio nuevo: "LightingStyle = Realistic" (antes "Technology = Future"). Si Roblox
	-- no deja cambiarlo por código, hazlo a mano en Lighting > Propiedades.
	pcall(function()
		Lighting.LightingStyle = Enum.LightingStyle.Realistic
	end)
	Lighting.EnvironmentDiffuseScale = 0.85
	Lighting.EnvironmentSpecularScale = 0.6
	Lighting.Ambient = Color3.fromRGB(110, 110, 125)
	Lighting.OutdoorAmbient = Color3.fromRGB(150, 155, 170)
	for _, child in ipairs(Lighting:GetChildren()) do
		if child:IsA("Atmosphere") or child:IsA("BloomEffect") or child:IsA("SunRaysEffect") or child:IsA("ColorCorrectionEffect") then
			child:Destroy() -- (el place guardado ya traía unos: quedaban repetidos y tapaban el cielo de cada isla)
		end
	end
	make("Atmosphere", { Density = 0.25, Offset = 0.2, Color = Color3.fromRGB(190, 220, 255), Decay = Color3.fromRGB(110, 150, 200),
		Glare = 0.1, Haze = 1.2, Parent = Lighting })
	-- brillo moderado: antes el "bloom" hacía que lo neón encandilara
	make("BloomEffect", { Intensity = 0.25, Size = 18, Threshold = 2.6, Parent = Lighting })
	make("SunRaysEffect", { Intensity = 0.03, Spread = 0.6, Parent = Lighting })
	make("ColorCorrectionEffect", { Saturation = 0.12, Contrast = 0.06, Brightness = 0, Parent = Lighting })
end

---------------------------------------------------------------------------
-- ORBES
---------------------------------------------------------------------------
local totalWeight = 0
for _, def in ipairs(Config.OrbTypes) do
	totalWeight += def.Weight
end

local function randomOrbType()
	local r = math.random() * totalWeight
	for _, def in ipairs(Config.OrbTypes) do
		r -= def.Weight
		if r <= 0 then
			return def
		end
	end
	return Config.OrbTypes[1]
end

local function createOrb(pos, def, info)
	local orb = Instance.new("Part")
	orb.Shape = Enum.PartType.Ball
	orb.Size = Vector3.one * def.Size
	orb.Color = def.Color
	orb.Material = M.Neon
	orb.Anchored = true
	orb.CanCollide = false
	orb.CanQuery = false
	orb.CanTouch = false
	orb.CastShadow = false
	orb.Position = pos
	if (def.Value or 0) >= 25 or info.Golden or info.Fixed then
		make("PointLight", { Color = def.Color, Range = 10, Brightness = 1.2, Parent = orb })
	end
	if (info.Golden or info.Fixed or info.Loot) and not info.Star then
		make("Sparkles", { SparkleColor = def.Color, Parent = orb })
	end
	if info.Star then
		-- ⭐ estrella: núcleo brillante + estrella grande que siempre mira a la cámara
		orb.Transparency = 0.35
		make("PointLight", { Color = Color3.fromRGB(255, 225, 90), Range = 14, Brightness = 2, Parent = orb })
		local gui = make("BillboardGui", { Size = UDim2.fromScale(5.5, 5.5), LightInfluence = 0, MaxDistance = 260, Parent = orb })
		local star = make("TextLabel", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "⭐", TextScaled = true,
			Font = Enum.Font.FredokaOne, Parent = gui })
		star:SetAttribute("SpinStar", true)
		make("ParticleEmitter", { Color = ColorSequence.new(Color3.fromRGB(255, 240, 150)), LightEmission = 1, Rate = 6,
			Lifetime = NumberRange.new(0.8, 1.4), Speed = NumberRange.new(1, 3), SpreadAngle = Vector2.new(180, 180),
			Size = NumberSequence.new(0.5, 0), Texture = "rbxasset://textures/particles/sparkles_main.dds", Parent = orb })
		orb:SetAttribute("Star", info.Star)
	end
	orb.Parent = OrbFolder
	orbs[orb] = info
	return orb
end

-- v19: el orbe cae desde el cielo con una estela y se puede recoger al aterrizar
local function dropFromSky(orb, height, time)
	local info = orbs[orb]
	if not info then
		return
	end
	local target = orb.Position
	info.Falling = true
	orb.Position = target + Vector3.new(rng:NextNumber(-6, 6), height, rng:NextNumber(-6, 6))
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, orb.Size.Y * 0.35, 0)
	a0.Parent = orb
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -orb.Size.Y * 0.35, 0)
	a1.Parent = orb
	local trail = make("Trail", { Attachment0 = a0, Attachment1 = a1, Lifetime = 0.45, LightEmission = 1, FaceCamera = true,
		Color = ColorSequence.new(info.Color or orb.Color, Color3.new(1, 1, 1)),
		Transparency = NumberSequence.new(0.1, 1), WidthScale = NumberSequence.new(1, 0), Parent = orb })
	local tween = TweenService:Create(orb, TweenInfo.new(time or 2.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Position = target })
	tween.Completed:Connect(function()
		if not orb.Parent then
			return
		end
		info.Falling = nil
		trail.Enabled = false
		-- chispazo al tocar el suelo
		local burst = make("ParticleEmitter", { Color = ColorSequence.new(info.Color or orb.Color), LightEmission = 1, Rate = 0,
			Lifetime = NumberRange.new(0.4, 0.8), Speed = NumberRange.new(10, 18), SpreadAngle = Vector2.new(180, 30),
			Size = NumberSequence.new(0.6, 0), Texture = "rbxasset://textures/particles/sparkles_main.dds", Parent = a1 })
		burst:Emit(14)
	end)
	tween:Play()
end

local STAR_DEF = { Size = 2.4, Color = Color3.fromRGB(255, 220, 80) } -- ⭐ estrella (moneda de skins)

local function spawnOrb(zone, def, fall)
	local golden = def == Config.GoldenOrb
	-- elige isla principal o islote (según su tamaño)
	local shapes = Config.ZoneShapes(zone)
	local total = 0
	for _, sh in ipairs(shapes) do
		total += sh.R * sh.R
	end
	for _ = 1, 10 do
		local roll = rng:NextNumber(0, total)
		local shape = shapes[1]
		for _, sh in ipairs(shapes) do
			roll -= sh.R * sh.R
			if roll <= 0 then
				shape = sh
				break
			end
		end
		local a = rng:NextNumber(0, math.pi * 2)
		local r = math.sqrt(rng:NextNumber()) * (shape.R - 8)
		local x, z = shape.Pos.X + math.cos(a) * r, shape.Pos.Z + math.sin(a) * r
		local y = groundAt(x, z)
		-- nunca dentro de una casa, roca o árbol; y flotando sobre el suelo (no medio enterrado)
		if y and isFree(Vector3.new(x, 0, z), def.Size) then
			local star = def == STAR_DEF
			local orb = createOrb(Vector3.new(x, y + def.Size / 2 + (star and 2.4 or 1.4), z), def,
				{ Zone = zone, Value = def.Value, Color = def.Color, Golden = golden or star, Star = star and 1 or nil })
			if fall then
				dropFromSky(orb, fall, rng:NextNumber(1.8, 2.6))
			end
			if not golden and not star then
				zoneCount[zone] += 1
			end
			return
		end
	end
end

local function removeOrb(orb)
	local info = orbs[orb]
	if not info then
		return
	end
	orbs[orb] = nil
	if not info.Golden and not info.Fixed and not info.Loot and not info.Star then
		zoneCount[info.Zone] -= 1
	end
	orb:Destroy()
end

local LOOT_DEF = { Size = 2.4, Color = Color3.fromRGB(255, 60, 90) }

-- Botín de PvP: orbes rojos que cualquiera puede recoger (valor fijo)
function World.SpawnLoot(position, total)
	local pieces = math.clamp(math.floor(total), 1, Config.PvP.LootPieces)
	local each = total / pieces
	local created = {}
	for k = 1, pieces do
		local a = k / pieces * math.pi * 2
		local x, z = position.X + math.cos(a) * rng:NextNumber(2, 6), position.Z + math.sin(a) * rng:NextNumber(2, 6)
		local y = groundAt(x, z) or position.Y - 2
		table.insert(created, createOrb(Vector3.new(x, y + 2, z), LOOT_DEF, { Zone = 0, Fixed = each, Color = LOOT_DEF.Color }))
	end
	task.delay(Config.PvP.LootLifetime, function()
		for _, orb in ipairs(created) do
			removeOrb(orb)
		end
	end)
end

-- v20: los orbes salen VOLANDO desde donde murió el jefe (o secuaz) y caen alrededor

local function burstOut(orb, from, time)
	local info = orbs[orb]
	if not info then
		return
	end
	local target = orb.Position
	info.Falling = true
	orb.Position = from
	local t0 = os.clock()
	local peak = rng:NextNumber(8, 16)
	local conn
	conn = RunService.Heartbeat:Connect(function()
		local a = math.min(1, (os.clock() - t0) / time)
		if not orb.Parent then
			conn:Disconnect()
			return
		end
		orb.Position = from:Lerp(target, a) + Vector3.new(0, math.sin(a * math.pi) * peak, 0)
		if a >= 1 then
			conn:Disconnect()
			info.Falling = nil
		end
	end)
end

local function scatterPoint(position, radius)
	for _ = 1, 6 do
		local a = rng:NextNumber(0, math.pi * 2)
		local r = rng:NextNumber(3, radius)
		local x, z = position.X + math.cos(a) * r, position.Z + math.sin(a) * r
		local y = groundAt(x, z)
		if y then
			return Vector3.new(x, y, z)
		end
	end
	return Vector3.new(position.X, (groundAt(position.X, position.Z) or position.Y - 3), position.Z)
end

-- Botín de jefe: valor BASE (se multiplica por la isla y los bonus de quien lo recoge, como un orbe normal)
function World.DropBossLoot(position, zone, totalBase, pieces, radius, color, lifetime)
	local def = { Size = 2.6, Color = color or Color3.fromRGB(255, 200, 60), Value = 0 }
	local each = totalBase / pieces
	local created = {}
	for _ = 1, pieces do
		local p = scatterPoint(position, radius)
		local orb = createOrb(p + Vector3.new(0, 2.4, 0), def, { Zone = zone, Value = each, Color = def.Color, Loot = true })
		burstOut(orb, position, rng:NextNumber(0.6, 1.1))
		table.insert(created, orb)
	end
	task.delay(lifetime or 60, function()
		for _, orb in ipairs(created) do
			removeOrb(orb)
		end
	end)
end

-- ⭐ Estrellas en el suelo. maxZone: solo las recoge quien NO haya pasado más allá de esa isla
-- (así los jugadores avanzados no vuelven a la isla 1 a farmear jefes fáciles)
function World.DropStars(position, zone, count, radius, maxZone, lifetime)
	local created = {}
	for _ = 1, count do
		local p = scatterPoint(position, radius or 10)
		local orb = createOrb(p + Vector3.new(0, 2.6, 0), STAR_DEF, { Zone = zone, Star = 1, MaxZone = maxZone, Color = STAR_DEF.Color })
		burstOut(orb, position, rng:NextNumber(0.8, 1.3))
		table.insert(created, orb)
	end
	task.delay(lifetime or 90, function()
		for _, orb in ipairs(created) do
			removeOrb(orb)
		end
	end)
end

function World.Sell(player)
	local data = Deps.DataService.Get(player)
	if not data or data.Orbs <= 0 then
		return
	end
	local amount = data.Orbs
	data.Orbs = 0
	data.Coins += amount
	data.TotalCoins += amount
	Deps.Effect(player, "Sell", amount)
	Deps.Quests.Add(player, "Sell", 1)
	Deps.MarkDirty(player)
end

-- Botón "Ir a vender": no se puede usar en combate y tiene espera
-- v19: TELETRANSPORTE desde la plataforma de cualquier isla a otra isla ya desbloqueada.
-- Gratis con el pase "Teletransporte"; si no, cada viaje es un producto de Robux.
local pendingTp = {} -- [player] = isla elegida mientras paga

local function nearTeleportPad(player)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not root then
		return false
	end
	for i = 1, #Config.Zones do
		local p = Config.TeleportPadPos(i)
		if Vector2.new(root.Position.X - p.X, root.Position.Z - p.Z).Magnitude <= Config.Teleport.PadRadius + 6 then
			return true
		end
	end
	return false
end

function World.DoTeleport(player, zone)
	local data = Deps.DataService.Get(player)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not data or not root or zone > data.Zone then
		return false
	end
	root.AssemblyLinearVelocity = Vector3.zero
	player.Character:PivotTo(World.HomeCFrame(zone))
	lastZone[player] = zone
	Deps.Effect(player, "Teleported", zone)
	Deps.Notify(player, "🌀 ¡Bienvenido a " .. Config.Zones[zone].Name .. "!", "gold")
	return true
end

function World.Teleport(player, zone)
	local data = Deps.DataService.Get(player)
	if not data or type(zone) ~= "number" or zone ~= zone then
		return { ok = false }
	end
	zone = math.floor(zone)
	if zone < 1 or zone > #Config.Zones then
		return { ok = false, err = "Isla inválida" }
	end
	if zone > data.Zone then
		return { ok = false, err = "🔒 Primero desbloquea esa isla" }
	end
	if not nearTeleportPad(player) then
		return { ok = false, err = "Párate en la plataforma 🌀" }
	end
	if Deps.Combat.InCombat(player) then
		return { ok = false, err = "⚔️ ¡Estás en combate! Huye o pelea primero" }
	end
	if Deps.Arena and Deps.Arena.InMatch(player) then
		return { ok = false, err = "⚔️ ¡Estás peleando en la arena!" }
	end
	if Deps.Monetization.Owns(player, "Teleporter") then
		World.DoTeleport(player, zone)
		return { ok = true }
	end
	if (data.TpCredits or 0) > 0 then
		data.TpCredits -= 1
		Deps.MarkDirty(player)
		World.DoTeleport(player, zone)
		return { ok = true }
	end
	-- pagar un viaje con Robux: el servidor recuerda la isla y viaja al confirmar la compra
	local product = Deps.Monetization.Product("TeleportOnce")
	if not product or product.Id == 0 then
		if RunService:IsStudio() then
			World.DoTeleport(player, zone)
			Deps.Notify(player, "(Studio) Viaje gratis: falta pegar el ID de 'TeleportOnce' en Config.lua", "info")
			return { ok = true }
		end
		return { ok = false, err = "Configura el ID del producto 'TeleportOnce' en Config.lua" }
	end
	pendingTp[player] = zone
	game:GetService("MarketplaceService"):PromptProductPurchase(player, product.Id)
	return { ok = true, paying = true }
end

-- Lo llama MonetizationService cuando se paga un viaje
function World.OnTeleportPaid(player, data)
	local zone = pendingTp[player]
	pendingTp[player] = nil
	if zone and World.DoTeleport(player, zone) then
		return
	end
	-- no estaba listo (murió, se fue de la plataforma…): queda guardado para el próximo viaje
	data.TpCredits = (data.TpCredits or 0) + 1
	Deps.Notify(player, "🌀 Tienes 1 viaje guardado: úsalo en cualquier plataforma", "gold")
end

function World.GoSell(player)
	local data = Deps.DataService.Get(player)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not data or not root then
		return { ok = false }
	end
	if Deps.Combat.InCombat(player) then
		return { ok = false, err = "⚔️ ¡Estás en combate! Huye o pelea primero" }
	end
	if Deps.Arena and Deps.Arena.InMatch(player) then
		return { ok = false, err = "⚔️ ¡Estás peleando en la arena!" }
	end
	if player:GetAttribute("CompState") then
		return { ok = false, err = "🏆 Estás en el modo competitivo: sal por el portal verde" }
	end
	local wait = Config.PvP.GoSellCooldown - (os.clock() - (lastGoSell[player] or -999))
	if wait > 0 then
		return { ok = false, err = "Espera " .. math.ceil(wait) .. " s para volver a usarlo" }
	end
	lastGoSell[player] = os.clock()
	-- isla donde estás; si estás en un puente o en el aire, la más cercana que ya tengas
	local zone = Config.ZoneAt(root.Position)
	if zone == 0 then
		zone = math.floor(root.Position.X / Config.ZoneSpacing + 0.5) + 1
	end
	zone = math.clamp(zone, 1, data.Zone)
	local root2 = player.Character:FindFirstChild("HumanoidRootPart")
	if root2 then
		root2.AssemblyLinearVelocity = Vector3.zero
	end
	player.Character:PivotTo(World.SellCFrame(zone))
	World.Sell(player) -- vende al instante al llegar
	return { ok = true }
end

local function collectFor(player)
	local data = Deps.DataService.Get(player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not data or not root or not humanoid or humanoid.Health <= 0 then
		return
	end
	local pos = root.Position
	local radius = Deps.Stats.Magnet(data)
	local cap = Deps.Stats.Capacity(player, data)
	local mult
	local fx = {}
	for orb, info in pairs(orbs) do
		if not info.Falling and (info.Zone == 0 or info.Zone <= data.Zone) and (orb.Position - pos).Magnitude <= radius then
			if info.Star then
				-- las estrellas no van a la mochila (nunca se llenan)
				if info.MaxZone and data.Zone > info.MaxZone then
					if not lastFullWarn[player] or os.clock() - lastFullWarn[player] > 6 then
						lastFullWarn[player] = os.clock()
						Deps.Notify(player, "⭐ Esas estrellas son para jugadores de esta isla. ¡Busca al jefe de TU isla!", "warn")
					end
				else
					data.Stars = (data.Stars or 0) + info.Star
					Deps.Effect(player, "Star", orb.Position, info.Star)
					removeOrb(orb)
					Deps.MarkDirty(player)
				end
				continue
			end
			if data.Orbs >= cap then
				if Deps.Monetization.Owns(player, "AutoSell") then
					World.Sell(player)
				else
					if not lastFullWarn[player] or os.clock() - lastFullWarn[player] > 4 then
						lastFullWarn[player] = os.clock()
						Deps.Notify(player, "🎒 ¡Mochila llena! Ve a VENDER o mejórala", "warn")
					end
					break
				end
			end
			local amount
			if info.Fixed then
				amount = info.Fixed
			else
				mult = mult or Deps.Stats.Multiplier(player, data)
				amount = info.Value * Config.Zones[info.Zone].Mult * mult
			end
			data.Orbs = math.min(cap, data.Orbs + amount)
			table.insert(fx, { orb.Position, amount, info.Color, info.Golden or info.Fixed ~= nil })
			removeOrb(orb)
		end
	end
	if #fx > 0 then
		Deps.Quests.Add(player, "Orbs", #fx)
		local special = 0
		for _, f in ipairs(fx) do
			if f[4] then
				special += 1
			end
		end
		if special > 0 then
			Deps.Quests.Add(player, "Golden", special)
		end
		Deps.Effect(player, "Collect", fx)
		Deps.MarkDirty(player)
	end
end

-- Vender al pisar el punto de venta (por distancia: no falla aunque el
-- pasto o el terreno tapen la plataforma)
local function checkSellPads()
	for _, player in ipairs(Players:GetPlayers()) do
		local data = Deps.DataService.Get(player)
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if data and root and data.Orbs > 0 then
			local p = root.Position
			for i = 1, math.min(data.Zone, #Config.Zones) do
				local pad = Config.SellPadPos(i)
				local flat = Vector2.new(p.X - pad.X, p.Z - pad.Z).Magnitude
				if flat <= Config.PvP.SellPadRadius and math.abs(p.Y - (padY[i] or 0)) < 12 then
					World.Sell(player)
					break
				end
			end
		end
	end
end

-- Seguro anti-trampas: si alguien logra entrar a una isla bloqueada, vuelve a la suya
local function checkLockedZones()
	for _, player in ipairs(Players:GetPlayers()) do
		local data = Deps.DataService.Get(player)
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if data and root then
			local zone = Config.ZoneAt(root.Position, 0) -- solo si ya está DENTRO de la isla (antes del muro no)
			if zone > data.Zone then
				player.Character:PivotTo(World.HomeCFrame(data.Zone))
				Deps.Notify(player, "🔒 Desbloquea " .. Config.Zones[zone].Name .. " en su puerta", "warn")
			else
				if zone > 0 then
					lastZone[player] = zone
				end
				-- se cayó al vacío (bajo las islas flotantes): vuelve sano y salvo a la última isla
				local y, vy = root.Position.Y, root.AssemblyLinearVelocity.Y
				if y < -40 and (y < -160 or vy < -45) and not (Deps.Arena and Deps.Arena.InMatch(player)) then
					root.AssemblyLinearVelocity = Vector3.zero
					player.Character:PivotTo(World.HomeCFrame(math.clamp(lastZone[player] or data.Zone, 1, data.Zone)))
					Deps.Notify(player, "🌬️ ¡Uf! Una ráfaga de viento te devolvió a la isla", "info")
				end
			end
		end
	end
end

local function orbRain()
	local starRain = rng:NextNumber() < Config.Event.StarRainChance
	if starRain then
		Deps.Announce("⭐✨ ¡¡LLUVIA DE ESTRELLAS!! ✨⭐ ¡Muy rara! (" .. Config.Event.Duration .. " s)", Color3.fromRGB(255, 240, 120))
		Deps.EffectAll("StarRain")
	else
		Deps.Announce("🌟 ¡LLUVIA DE ORBES DORADOS! 🌟 (" .. Config.Event.Duration .. " s)", Color3.fromRGB(255, 215, 0))
	end
	-- v19: los orbes CAEN del cielo en oleadas durante toda la lluvia (no aparecen de golpe)
	local waves = Config.Event.Waves or 1
	local per = math.max(1, math.ceil(Config.Event.GoldenPerZone / waves))
	local gap = (Config.Event.Duration - 8) / waves
	for _ = 1, waves do
		for zone = 1, #Config.Zones do
			for _ = 1, per do
				-- algunas veces cae una ⭐ estrella en vez de un orbe dorado (¡y en la lluvia de estrellas, todas!)
				if starRain or rng:NextNumber() < Config.Event.StarChance then
					spawnOrb(zone, STAR_DEF, Config.Event.FallHeight or 70)
				else
					spawnOrb(zone, Config.GoldenOrb, Config.Event.FallHeight or 70)
				end
			end
			-- y algunos orbes normales para que se sienta una lluvia de verdad
			for _ = 1, per do
				if zoneCount[zone] < Config.OrbsPerZone + 30 then
					spawnOrb(zone, randomOrbType(), Config.Event.FallHeight or 70)
				end
			end
		end
		task.wait(gap)
	end
	task.wait(8)
	for orb, info in pairs(orbs) do
		if info.Golden then
			removeOrb(orb)
		end
	end
end

function World.Init(deps)
	Deps = deps
	World.Build()

	for zone = 1, #Config.Zones do
		for _ = 1, Config.OrbsPerZone do
			spawnOrb(zone, randomOrbType())
		end
	end

	task.spawn(function()
		while true do
			task.wait(Config.OrbSpawnInterval)
			for zone = 1, #Config.Zones do
				for _ = 1, 2 do
					if zoneCount[zone] < Config.OrbsPerZone then
						spawnOrb(zone, randomOrbType())
					end
				end
			end
		end
	end)

	local acc, lockAcc = 0, 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		lockAcc += dt
		if lockAcc >= 0.25 then
			lockAcc = 0
			checkLockedZones()
			checkSellPads()
		end
		if acc < Config.CollectTick then
			return
		end
		acc = 0
		for _, player in ipairs(Players:GetPlayers()) do
			collectFor(player)
		end
	end)

	task.spawn(function()
		while true do
			task.wait(Config.Event.Interval - 60)
			Deps.Announce("⏰ Lluvia de orbes dorados en 1 minuto…", Color3.fromRGB(255, 230, 140))
			task.wait(60)
			orbRain()
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		lastFullWarn[player] = nil
		lastGoSell[player] = nil
		lastZone[player] = nil
		pendingTp[player] = nil
	end)
end

return World
