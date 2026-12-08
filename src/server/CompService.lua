--[[
	CompService — 🏆 MODO COMPETITIVO ("Rivals con mascotas").

	• Portal en la Pradera (o botón 🏆) → LOBBY flotante con 4 círculos: 1v1, 2v2, 3v3, 4v4.
	• Cuando un círculo se llena (o pasan 20 s) empieza la partida. Si faltan
	  jugadores se completan con BOTS.
	• Cada partida usa uno de los MAPAS (Coliseo Volcánico, Ruinas del Bosque,
	  Templo Celestial). Al inicio cada uno elige: 1 ARMA competitiva, 1 OBJETO
	  de apoyo y 2 MASCOTAS de su colección (cada mascota tiene un ROL:
	  atacante, sanadora, guardiana o veloz; las más raras ayudan un poco más).
	• Rondas al mejor de 5. Quien llega a 0 de vida queda fuera de la ronda
	  (mira desde el balcón). Gana la ronda el equipo que queda en pie.
	• Todos tienen 100 de vida y la misma velocidad: gana la estrategia.
	Todo se decide en el SERVIDOR (el cliente solo dice "usé mi arma hacia aquí").
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local PathfindingService = game:GetService("PathfindingService")

local Config = require(ReplicatedStorage.Shared.Config)

local Comp = {}
local Deps
local C = Config.Comp
local M = Enum.Material
local rgb = Color3.fromRGB

local root -- workspace.Competitivo
local fxFolder
local lobby -- { pads = {...}, exitPos }
local maps = {} -- [k] = map
local matches = {} -- [match] = true
local fighterOf = {} -- [player] = fighter
local state = {} -- [player] = "Lobby" | "Match"
local portalPos -- portal en la Pradera
local nextId = 0

local function now()
	return os.clock()
end

local function make(class, props)
	local inst = Instance.new(class)
	local parent = props.Parent
	props.Parent = nil
	for k, v in pairs(props) do
		inst[k] = v
	end
	inst.Parent = parent
	return inst
end

local function part(props)
	props.Anchored = props.Anchored ~= false
	props.TopSurface = Enum.SurfaceType.Smooth
	props.BottomSurface = Enum.SurfaceType.Smooth
	if props.CanQuery == nil then
		props.CanQuery = props.CanCollide ~= false
	end
	return make("Part", props)
end

local function billboard(parent, text, color, size, offset, maxDist)
	local gui = make("BillboardGui", { Size = size, StudsOffset = offset or Vector3.new(0, 4, 0), MaxDistance = maxDist or 200,
		LightInfluence = 0, Parent = parent })
	local l = make("TextLabel", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = text, TextScaled = true,
		Font = Enum.Font.FredokaOne, TextColor3 = color or Color3.new(1, 1, 1), Parent = gui })
	make("UIStroke", { Thickness = 2.5, Parent = l })
	return l
end

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

local function charRoot(player)
	local c = player.Character
	return c and c:FindFirstChild("HumanoidRootPart"), c and c:FindFirstChildOfClass("Humanoid")
end

---------------------------------------------------------------------------
-- Construcción: piezas comunes de un mapa
---------------------------------------------------------------------------
local function boundary(map, cx, cz, L, W, h)
	local O = map.origin
	local y = O.Y + h / 2
	for _, w in ipairs({
		{ Vector3.new(cx, y, cz - W / 2 - 0.5), Vector3.new(L + 2, h, 1) },
		{ Vector3.new(cx, y, cz + W / 2 + 0.5), Vector3.new(L + 2, h, 1) },
		{ Vector3.new(cx - L / 2 - 0.5, y, cz), Vector3.new(1, h, W + 2) },
		{ Vector3.new(cx + L / 2 + 0.5, y, cz), Vector3.new(1, h, W + 2) },
	}) do
		part({ Name = "Borde", Size = w[2], Position = w[1], Transparency = 1, CanQuery = false, Parent = map.folder })
	end
end

-- Sala de salida de un equipo (paredes, techo/balcón y barrera que se abre)
local function spawnRoom(map, side, wallColor, wallMat, accent)
	local O = map.origin
	local dir = side == 1 and -1 or 1
	local cx = O.X + dir * (map.L / 2 - 8)
	local cz = O.Z
	local fy = O.Y
	local H = 12
	local teamColor = C.TeamColors[side]
	local f = map.folder
	part({ Name = "Pared", Size = Vector3.new(1, H, 24), Position = Vector3.new(cx + dir * 7.5, fy + H / 2, cz), Color = wallColor, Material = wallMat, Parent = f })
	for _, s in ipairs({ -1, 1 }) do
		part({ Name = "Pared", Size = Vector3.new(16, H, 1), Position = Vector3.new(cx, fy + H / 2, cz + s * 11.5), Color = wallColor, Material = wallMat, Parent = f })
		-- columnas de la puerta
		part({ Name = "Marco", Size = Vector3.new(1.6, H + 1, 1.6), Position = Vector3.new(cx - dir * 7.5, fy + (H + 1) / 2, cz + s * 11.5),
			Color = accent, Material = M.Neon, Parent = f })
	end
	-- techo = balcón para los eliminados
	part({ Name = "Balcon", Size = Vector3.new(16, 1, 24), Position = Vector3.new(cx, fy + H + 0.5, cz), Color = wallColor, Material = wallMat, Parent = f })
	for _, s in ipairs({ -1, 1 }) do
		part({ Name = "Baranda", Size = Vector3.new(16, 4, 0.4), Position = Vector3.new(cx, fy + H + 3, cz + s * 12), Color = rgb(200, 230, 255),
			Material = M.Glass, Transparency = 0.6, Parent = f })
		part({ Name = "Baranda", Size = Vector3.new(0.4, 4, 24), Position = Vector3.new(cx + s * 8, fy + H + 3, cz), Color = rgb(200, 230, 255),
			Material = M.Glass, Transparency = 0.6, Parent = f })
	end
	-- franja del color del equipo en el piso
	part({ Name = "Piso", Size = Vector3.new(14, 0.2, 22), Position = Vector3.new(cx, fy + 0.1, cz), Color = teamColor, Material = M.SmoothPlastic,
		Transparency = 0.55, CanCollide = false, Parent = f })
	local barrier = part({ Name = "Barrera", Size = Vector3.new(0.8, H, 22), Position = Vector3.new(cx - dir * 7.5, fy + H / 2, cz),
		Color = teamColor, Material = M.ForceField, Transparency = 0.2, Parent = f })
	map.barriers[side] = barrier
	local look = Vector3.new(O.X, fy + 3, cz)
	for k, z in ipairs({ -6, 6, -2, 2 }) do
		local p = Vector3.new(cx + dir * 2, fy + 3.5, cz + z)
		map.spawns[side][k] = CFrame.lookAt(p, Vector3.new(look.X, p.Y, p.Z))
		local b = Vector3.new(cx, fy + H + 4, cz + z)
		map.balcony[side][k] = CFrame.lookAt(b, Vector3.new(look.X, b.Y, b.Z))
	end
end

local function newMap(k, def, L, W)
	local origin = C.MapOrigin(k)
	local folder = make("Folder", { Name = "Mapa_" .. def.Id, Parent = root })
	return {
		k = k, def = def, origin = origin, folder = folder, L = L, W = W,
		spawns = { {}, {} }, balcony = { {}, {} }, barriers = {}, hazards = {},
		busy = false, voidY = origin.Y - 35,
	}
end

local function cyl(props, pos, radius, height)
	-- cilindro de pie (los cilindros de Roblox van a lo largo de X)
	props.Shape = Enum.PartType.Cylinder
	props.Size = Vector3.new(height, radius * 2, radius * 2)
	props.CFrame = CFrame.new(pos) * CFrame.Angles(0, 0, math.pi / 2)
	return part(props)
end

local function tree(f, pos, s, leaf)
	cyl({ Name = "Tronco", Color = rgb(110, 75, 45), Material = M.Wood, Parent = f }, pos + Vector3.new(0, 5 * s, 0), 1.2 * s, 10 * s)
	part({ Name = "Copa", Shape = Enum.PartType.Ball, Size = Vector3.one * 9 * s, Position = pos + Vector3.new(0, 11 * s, 0), Color = leaf,
		Material = M.Grass, Parent = f })
	part({ Name = "Copa", Shape = Enum.PartType.Ball, Size = Vector3.one * 6.5 * s, Position = pos + Vector3.new(2.5 * s, 14 * s, 1.5 * s),
		Color = leaf:Lerp(Color3.new(1, 1, 1), 0.12), Material = M.Grass, Parent = f })
end

---------------------------------------------------------------------------
-- 🌋 Coliseo Volcánico: piso de basalto, 4 pozos de lava, pilares y plataforma central
---------------------------------------------------------------------------
local BUILD = {}
function BUILD.Volcano(k, def)
	local map = newMap(k, def, 150, 100)
	local O, f = map.origin, map.folder
	local BASALT = rgb(55, 45, 45)
	part({ Name = "Piso", Size = Vector3.new(map.L, 4, map.W), Position = O - Vector3.new(0, 2, 0), Color = BASALT, Material = M.Basalt, Parent = f })
	-- grietas brillantes
	for _, z in ipairs({ -40, -14, 14, 40 }) do
		part({ Name = "Grieta", Size = Vector3.new(map.L - 30, 0.1, 0.6), Position = O + Vector3.new(0, 0.05, z), Color = rgb(255, 110, 30),
			Material = M.Neon, CanCollide = false, Parent = f })
	end
	for _, p in ipairs({ Vector3.new(-26, 0, -24), Vector3.new(26, 0, 24), Vector3.new(-26, 0, 24), Vector3.new(26, 0, -24) }) do
		cyl({ Name = "Borde lava", Color = rgb(35, 30, 30), Material = M.Slate, CanCollide = false, Parent = f }, O + p + Vector3.new(0, 0.06, 0), 8.4, 0.12)
		local lava = cyl({ Name = "Lava", Color = rgb(255, 100, 20), Material = M.Neon, CanCollide = false, Parent = f }, O + p + Vector3.new(0, 0.1, 0), 7, 0.16)
		make("PointLight", { Color = rgb(255, 120, 40), Range = 18, Brightness = 2, Parent = lava })
		make("ParticleEmitter", { Texture = "rbxasset://textures/particles/fire_main.dds", Color = ColorSequence.new(rgb(255, 160, 40), rgb(255, 60, 20)),
			Rate = 6, Lifetime = NumberRange.new(0.6, 1.2), Speed = NumberRange.new(2, 4), Size = NumberSequence.new(1.5, 0), LightEmission = 0.4,
			EmissionDirection = Enum.NormalId.Right, Parent = lava })
		table.insert(map.hazards, { pos = O + p, r = 7, dps = 22, kind = "Lava" })
	end
	-- plataforma central
	cyl({ Name = "Centro", Color = rgb(80, 60, 55), Material = M.Basalt, Parent = f }, O + Vector3.new(0, 1.5, 0), 11, 3)
	cyl({ Name = "Centro aro", Color = rgb(255, 140, 40), Material = M.Neon, CanCollide = false, Parent = f }, O + Vector3.new(0, 3.02, 0), 9, 0.08)
	-- pilares para cubrirse
	for _, p in ipairs({ Vector3.new(-46, 0, -30), Vector3.new(-46, 0, 30), Vector3.new(46, 0, -30), Vector3.new(46, 0, 30),
		Vector3.new(0, 0, -38), Vector3.new(0, 0, 38) }) do
		cyl({ Name = "Pilar", Color = BASALT, Material = M.Basalt, Parent = f }, O + p + Vector3.new(0, 8, 0), 2.4, 16)
		cyl({ Name = "Pilar brillo", Color = rgb(255, 120, 30), Material = M.Neon, CanCollide = false, Parent = f }, O + p + Vector3.new(0, 15.5, 0), 2.6, 0.5)
	end
	-- muros bajos
	for _, w in ipairs({ { Vector3.new(-28, 0, 0), 0 }, { Vector3.new(28, 0, 0), 0 }, { Vector3.new(-12, 0, -20), 90 }, { Vector3.new(12, 0, 20), 90 } }) do
		part({ Name = "Muro bajo", Size = Vector3.new(2, 5, 12), CFrame = CFrame.new(O + w[1] + Vector3.new(0, 2.5, 0)) * CFrame.Angles(0, math.rad(w[2]), 0),
			Color = rgb(70, 55, 50), Material = M.Slate, Parent = f })
	end
	-- antorchas alrededor
	for x = -60, 60, 30 do
		for _, z in ipairs({ -49, 49 }) do
			part({ Name = "Antorcha", Size = Vector3.new(1, 6, 1), Position = O + Vector3.new(x, 3, z), Color = rgb(40, 35, 35), Material = M.Slate, Parent = f })
			local fl = part({ Name = "Llama", Size = Vector3.new(1.2, 1.2, 1.2), Position = O + Vector3.new(x, 6.5, z), Color = rgb(255, 150, 40),
				Material = M.Neon, CanCollide = false, Parent = f })
			make("Fire", { Size = 3, Heat = 6, Color = rgb(255, 120, 30), SecondaryColor = rgb(255, 60, 20), Parent = fl })
		end
	end
	spawnRoom(map, 1, rgb(70, 55, 50), M.Slate, rgb(255, 120, 40))
	spawnRoom(map, 2, rgb(70, 55, 50), M.Slate, rgb(255, 120, 40))
	boundary(map, O.X, O.Z, map.L, map.W, 40)
	return map
end

---------------------------------------------------------------------------
-- 🌳 Ruinas del Bosque: pasto, muros en ruinas, árboles y un estanque que te hace lento
---------------------------------------------------------------------------
function BUILD.Forest(k, def)
	local map = newMap(k, def, 150, 100)
	local O, f = map.origin, map.folder
	part({ Name = "Piso", Size = Vector3.new(map.L, 4, map.W), Position = O - Vector3.new(0, 2, 0), Color = rgb(90, 160, 70), Material = M.Grass, Parent = f })
	-- camino de piedra
	part({ Name = "Camino", Size = Vector3.new(map.L - 20, 0.2, 8), Position = O + Vector3.new(0, 0.1, 0), Color = rgb(150, 145, 130),
		Material = M.Cobblestone, CanCollide = false, Parent = f })
	-- estanque (te hace lento)
	cyl({ Name = "Estanque", Color = rgb(60, 140, 200), Material = M.Glass, Transparency = 0.25, CanCollide = false, Parent = f },
		O + Vector3.new(0, 0.12, -28), 10, 0.2)
	table.insert(map.hazards, { pos = O + Vector3.new(0, 0, -28), r = 10, slow = 0.55, kind = "Agua" })
	-- ruinas (muros rotos en L)
	local STONE = rgb(130, 135, 120)
	for _, r in ipairs({
		{ Vector3.new(-30, 0, 18), 0 }, { Vector3.new(30, 0, -18), 180 }, { Vector3.new(-18, 0, -30), 90 }, { Vector3.new(18, 0, 30), 270 },
	}) do
		local base = CFrame.new(O + r[1]) * CFrame.Angles(0, math.rad(r[2]), 0)
		part({ Name = "Ruina", Size = Vector3.new(12, 7, 2), CFrame = base * CFrame.new(0, 3.5, 0), Color = STONE, Material = M.Cobblestone, Parent = f })
		part({ Name = "Ruina", Size = Vector3.new(2, 5, 8), CFrame = base * CFrame.new(5, 2.5, 4), Color = STONE, Material = M.Cobblestone, Parent = f })
		part({ Name = "Musgo", Size = Vector3.new(12.2, 0.6, 2.2), CFrame = base * CFrame.new(0, 7.1, 0), Color = rgb(80, 150, 60), Material = M.Grass, Parent = f })
	end
	-- arco central en ruinas
	for _, s in ipairs({ -1, 1 }) do
		part({ Name = "Arco", Size = Vector3.new(3, 12, 3), Position = O + Vector3.new(0, 6, s * 9), Color = STONE, Material = M.Cobblestone, Parent = f })
	end
	part({ Name = "Arco", Size = Vector3.new(3, 2.5, 21), Position = O + Vector3.new(0, 13, 0), Color = STONE, Material = M.Cobblestone, Parent = f })
	-- árboles y arbustos
	for _, p in ipairs({ Vector3.new(-48, 0, -36), Vector3.new(48, 0, 36), Vector3.new(-46, 0, 34), Vector3.new(46, 0, -34),
		Vector3.new(-8, 0, 38), Vector3.new(10, 0, -40) }) do
		tree(f, O + p, 1, rgb(60, 150, 70))
	end
	for _, p in ipairs({ Vector3.new(-36, 0, -6), Vector3.new(36, 0, 6), Vector3.new(-20, 0, 6), Vector3.new(20, 0, -6) }) do
		part({ Name = "Arbusto", Shape = Enum.PartType.Ball, Size = Vector3.new(6, 6, 6), Position = O + p + Vector3.new(0, 1.8, 0),
			Color = rgb(70, 140, 60), Material = M.Grass, Parent = f })
	end
	-- luciérnagas
	local fx = part({ Name = "Luciernagas", Size = Vector3.new(map.L - 20, 1, map.W - 10), Position = O + Vector3.new(0, 6, 0), Transparency = 1,
		CanCollide = false, CanQuery = false, Parent = f })
	make("ParticleEmitter", { Texture = "rbxasset://textures/particles/sparkles_main.dds", Color = ColorSequence.new(rgb(200, 255, 120)), Rate = 12,
		Lifetime = NumberRange.new(3, 5), Speed = NumberRange.new(0.3, 1), Size = NumberSequence.new(0.35), LightEmission = 1, Parent = fx })
	spawnRoom(map, 1, STONE, M.Cobblestone, rgb(140, 255, 120))
	spawnRoom(map, 2, STONE, M.Cobblestone, rgb(140, 255, 120))
	boundary(map, O.X, O.Z, map.L, map.W, 40)
	return map
end

---------------------------------------------------------------------------
-- ☁️ Templo Celestial: 3 plataformas flotantes unidas por puentes. ¡Si caes, quedas fuera!
---------------------------------------------------------------------------
function BUILD.Sky(k, def)
	local map = newMap(k, def, 160, 90)
	local O, f = map.origin, map.folder
	local MARBLE, GOLD = rgb(240, 238, 230), rgb(255, 200, 70)
	local plats = { { x = -62, w = 36 }, { x = 0, w = 40 }, { x = 62, w = 36 } }
	for _, p in ipairs(plats) do
		part({ Name = "Piso", Size = Vector3.new(p.w, 4, 64), Position = O + Vector3.new(p.x, -2, 0), Color = MARBLE, Material = M.Marble, Parent = f })
		for _, s in ipairs({ -1, 1 }) do
			part({ Name = "Borde dorado", Size = Vector3.new(p.w, 0.6, 0.6), Position = O + Vector3.new(p.x, 0.1, s * 32), Color = GOLD, Material = M.Neon,
				CanCollide = false, Parent = f })
		end
		part({ Name = "Base", Shape = Enum.PartType.Ball, Size = Vector3.new(p.w * 0.9, 14, p.w * 0.9), Position = O + Vector3.new(p.x, -9, 0),
			Color = rgb(255, 255, 255), Material = M.SmoothPlastic, Transparency = 0.15, CanCollide = false, CanQuery = false, Parent = f })
	end
	-- puentes
	for _, side in ipairs({ -1, 1 }) do
		for _, z in ipairs({ -20, 20 }) do
			local x0, x1 = side * 20, side * 44
			part({ Name = "Puente", Size = Vector3.new(math.abs(x1 - x0) + 1, 1, 6), Position = O + Vector3.new((x0 + x1) / 2, -0.5, z),
				Color = rgb(225, 215, 190), Material = M.WoodPlanks, Parent = f })
			for _, rs in ipairs({ -1, 1 }) do
				part({ Name = "Cuerda", Size = Vector3.new(math.abs(x1 - x0) + 1, 0.3, 0.3), Position = O + Vector3.new((x0 + x1) / 2, 2.2, z + rs * 3),
					Color = GOLD, Material = M.Metal, CanCollide = false, Parent = f })
			end
		end
	end
	-- columnas doradas para cubrirse
	for _, p in ipairs({ Vector3.new(-10, 0, -12), Vector3.new(10, 0, 12), Vector3.new(-10, 0, 14), Vector3.new(10, 0, -14),
		Vector3.new(-52, 0, -22), Vector3.new(52, 0, 22) }) do
		cyl({ Name = "Columna", Color = MARBLE, Material = M.Marble, Parent = f }, O + p + Vector3.new(0, 6, 0), 2, 12)
		cyl({ Name = "Capitel", Color = GOLD, Material = M.Metal, Parent = f }, O + p + Vector3.new(0, 12.3, 0), 2.6, 0.8)
	end
	-- altar central
	part({ Name = "Altar", Size = Vector3.new(8, 2, 8), Position = O + Vector3.new(0, 1, 0), Color = GOLD, Material = M.Metal, Parent = f })
	part({ Name = "Orbe", Shape = Enum.PartType.Ball, Size = Vector3.new(3, 3, 3), Position = O + Vector3.new(0, 4.5, 0), Color = rgb(255, 240, 150),
		Material = M.Neon, CanCollide = false, Parent = f })
	-- nubes de decoración
	for n = 1, 14 do
		local a = n * 2.4
		part({ Name = "Nube", Shape = Enum.PartType.Ball, Size = Vector3.new(16, 8, 12), Position = O + Vector3.new(math.cos(a) * 90, -18 - (n % 3) * 4, math.sin(a) * 60),
			Color = Color3.new(1, 1, 1), Transparency = 0.25, CanCollide = false, CanQuery = false, Parent = f })
	end
	spawnRoom(map, 1, MARBLE, M.Marble, GOLD)
	spawnRoom(map, 2, MARBLE, M.Marble, GOLD)
	-- solo bordes de afuera (los huecos entre plataformas quedan abiertos: ¡cuidado!)
	boundary(map, O.X, O.Z, map.L, 64, 40)
	map.voidY = O.Y - 20
	return map
end

---------------------------------------------------------------------------
-- Lobby y portal
---------------------------------------------------------------------------
local function ring(f, center, radius, thick, color, mat, axisCF, n)
	n = n or 20
	for i = 1, n do
		local a = (i / n) * math.pi * 2
		local seg = 2 * math.pi * radius / n + 0.3
		part({ Name = "Aro", Size = Vector3.new(thick, thick, seg), CFrame = CFrame.new(center) * axisCF * CFrame.Angles(a, 0, 0) * CFrame.new(0, radius, 0),
			Color = color, Material = mat, CanCollide = false, Parent = f })
	end
end

local function buildPortal(f, base, label, color, sub, labelY)
	local center = base + Vector3.new(0, 7, 0)
	ring(f, center, 6, 1.2, color, M.Neon, CFrame.Angles(0, 0, 0), 24)
	local disc = part({ Name = "Portal", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3, 11, 11), CFrame = CFrame.new(center),
		Color = color, Material = M.ForceField, Transparency = 0.1, CanCollide = false, Parent = f })
	make("ParticleEmitter", { Texture = "rbxasset://textures/particles/sparkles_main.dds", Color = ColorSequence.new(color), Rate = 25,
		Lifetime = NumberRange.new(1, 2), Speed = NumberRange.new(1, 3), Size = NumberSequence.new(0.5, 0), LightEmission = 1, Parent = disc })
	make("PointLight", { Color = color, Range = 16, Brightness = 2, Parent = disc })
	part({ Name = "Base portal", Size = Vector3.new(4, 1, 14), Position = base + Vector3.new(0, 0.5, 0), Color = rgb(60, 50, 90), Material = M.Slate, Parent = f })
	billboard(disc, label .. (sub and ("\n" .. sub) or ""), Color3.new(1, 1, 1), UDim2.fromScale(14, 4.2), Vector3.new(0, labelY or 9, 0), 220)
	return center
end

local function buildLobby()
	local O = C.LobbyPos
	local f = make("Folder", { Name = "Lobby", Parent = root })
	local R = 50
	cyl({ Name = "Piso", Color = rgb(235, 235, 245), Material = M.Marble, Parent = f }, O - Vector3.new(0, 1.5, 0), R, 3)
	-- borde dorado (solo el canto, por debajo del piso)
	cyl({ Name = "Aro", Color = rgb(255, 200, 70), Material = M.Neon, Parent = f }, O - Vector3.new(0, 1.5, 0), R + 0.8, 2.8)
	cyl({ Name = "Centro", Color = rgb(60, 50, 90), Material = M.Slate, Parent = f }, O + Vector3.new(0, 0.05, 0), 10, 0.1)
	-- pared invisible alrededor
	for i = 1, 24 do
		local a = (i / 24) * math.pi * 2
		part({ Name = "Borde", Size = Vector3.new(2, 30, 2 * math.pi * R / 24 + 1), CFrame = CFrame.new(O) * CFrame.Angles(0, a, 0) * CFrame.new(R + 1, 15, 0),
			Transparency = 1, CanQuery = false, Parent = f })
	end
	local sign = part({ Name = "Cartel", Size = Vector3.new(1, 1, 1), Position = O + Vector3.new(0, 9, -40), Transparency = 1, CanCollide = false, CanQuery = false, Parent = f })
	billboard(sign, "🏆 MODO COMPETITIVO\nPárate en un círculo para jugar", rgb(255, 220, 90), UDim2.fromScale(30, 7), Vector3.zero, 260)
	lobby = { folder = f, pads = {} }
	for i, mode in ipairs(C.Modes) do
		local a = math.rad(-135 + (i - 1) * 90)
		local pos = O + Vector3.new(math.cos(a) * 28, 0, math.sin(a) * 28)
		local disc = cyl({ Name = "Circulo_" .. mode.Id, Color = mode.Color, Material = M.SmoothPlastic, CanCollide = false, Parent = f },
			pos + Vector3.new(0, 0.1, 0), C.PadRadius, 0.2)
		cyl({ Name = "Circulo borde", Color = mode.Color, Material = M.Neon, CanCollide = false, Parent = f }, pos + Vector3.new(0, 0.08, 0), C.PadRadius + 0.7, 0.12)
		local holder = part({ Name = "Cartel", Size = Vector3.one, Position = pos + Vector3.new(0, 6, 0), Transparency = 1, CanCollide = false, CanQuery = false, Parent = f })
		local label = billboard(holder, mode.Name, Color3.new(1, 1, 1), UDim2.fromScale(13, 5), Vector3.zero, 160)
		table.insert(lobby.pads, { mode = mode, pos = pos, disc = disc, label = label, players = {}, since = nil, countdownAt = nil })
	end
	lobby.exitPos = buildPortal(f, O + Vector3.new(0, 0, R - 8), "🏝️ Volver a las islas", rgb(90, 220, 140), nil, 1)
	lobby.spawn = O + Vector3.new(0, 4, 0)
end

---------------------------------------------------------------------------
-- Luchadores (jugadores y bots)
---------------------------------------------------------------------------
local BOT_NAMES = { "Bot Rayo", "Bot Chispa", "Bot Trueno", "Bot Luna", "Bot Fénix", "Bot Roca", "Bot Brisa", "Bot Cometa", "Bot Nube", "Bot Lava" }

local function enemiesOf(f)
	local list = {}
	for _, o in ipairs(f.match.fighters) do
		if o.team ~= f.team and not o.out and o.root and o.root.Parent then
			table.insert(list, o)
		end
	end
	return list
end

local function alliesOf(f)
	local list = {}
	for _, o in ipairs(f.match.fighters) do
		if o.team == f.team and not o.out and o.root and o.root.Parent then
			table.insert(list, o)
		end
	end
	return list
end

local function humansOf(match)
	local list = {}
	for _, o in ipairs(match.fighters) do
		if o.player and o.player.Parent and not o.left then
			table.insert(list, o.player)
		end
	end
	return list
end

local function tellMatch(match, kind, ...)
	for _, p in ipairs(humansOf(match)) do
		Deps.Effect(p, kind, ...)
	end
end

local function floatAt(match, pos, text, color)
	tellMatch(match, "CompFloat", pos, text, color)
end

local function setHighlight(model, color)
	local h = model:FindFirstChild("CompHighlight")
	if not color then
		if h then
			h:Destroy()
		end
		return
	end
	if not h then
		h = make("Highlight", { Name = "CompHighlight", FillTransparency = 0.85, OutlineTransparency = 0.1,
			DepthMode = Enum.HighlightDepthMode.Occluded, Parent = model })
	end
	h.FillColor = color
	h.OutlineColor = color
end

local function petsString(loadout)
	local ids = {}
	for _, p in ipairs(loadout.pets) do
		table.insert(ids, p.id .. (p.golden and "*" or "") .. (p.skin and ("|" .. p.skin) or ""))
	end
	return table.concat(ids, ",")
end

local function removeTools(model, backpack)
	for _, container in ipairs({ model, backpack }) do
		if container then
			for _, t in ipairs(container:GetChildren()) do
				if t:IsA("Tool") then
					t:Destroy()
				end
			end
		end
	end
end

-- Prepara un personaje para pelear (vida, velocidad, sin regeneración, color del equipo)
local function prepareBody(f)
	local model = f.model
	f.hum = model:FindFirstChildOfClass("Humanoid")
	f.root = model:FindFirstChild("HumanoidRootPart")
	if not f.hum or not f.root then
		return false
	end
	f.hum.MaxHealth = C.HP
	f.hum.Health = C.HP
	f.hum.WalkSpeed = C.Speed
	f.hum.BreakJointsOnDeath = false
	f.hum:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
	local regen = model:FindFirstChild("Health")
	if regen and regen:IsA("Script") then
		f.regen = regen
		regen.Parent = nil
	end
	local ff = model:FindFirstChildOfClass("ForceField")
	if ff then
		ff:Destroy()
	end
	setHighlight(model, C.TeamColors[f.team])
	return true
end

local function giveWeapon(f)
	if not f.loadout then
		return
	end
	local backpack = f.player and f.player:FindFirstChildOfClass("Backpack")
	removeTools(f.model, backpack)
	local w = f.loadout.weapon
	local skin
	if f.player then
		local data = Deps.DataService.Get(f.player)
		if data and data.WeaponSkin ~= "" and data.WeaponSkins[data.WeaponSkin] then
			skin = Config.WeaponSkinById[data.WeaponSkin]
		end
	end
	local tool = Deps.Combat.BuildTool({ Id = "Comp_" .. w.Id, Name = w.Name, Icon = w.Icon, Damage = w.Damage, Style = w.Style, Color = w.Color,
		Neon = w.Neon }, skin)
	tool:SetAttribute("WeaponId", nil)
	tool:SetAttribute("CompWeapon", w.Id)
	tool.ToolTip = w.Icon .. " " .. w.Name
	tool.CanBeDropped = false
	f.tool = tool
	if f.player then
		tool.Parent = backpack
	else
		tool.Parent = f.model
	end
	if f.hum and f.hum.Health > 0 then
		f.hum:EquipTool(tool)
	end
end

local function makeBotModel(name, color)
	local model
	local ok = pcall(function()
		local desc = Instance.new("HumanoidDescription")
		desc.HeadColor = rgb(255, 220, 180)
		desc.LeftArmColor, desc.RightArmColor = color, color
		desc.TorsoColor = color
		desc.LeftLegColor, desc.RightLegColor = rgb(40, 40, 60), rgb(40, 40, 60)
		model = Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
	end)
	if not ok or not model then
		-- respaldo: muñeco simple
		model = Instance.new("Model")
		local hrp = make("Part", { Name = "HumanoidRootPart", Size = Vector3.new(2, 2, 1), Transparency = 1, Parent = model })
		local torso = make("Part", { Name = "Torso", Size = Vector3.new(2, 2, 1), Color = color, Parent = model })
		local head = make("Part", { Name = "Head", Size = Vector3.new(1.2, 1.2, 1.2), Shape = Enum.PartType.Ball, Color = rgb(255, 220, 180), Parent = model })
		head.CFrame = hrp.CFrame * CFrame.new(0, 1.6, 0)
		make("WeldConstraint", { Part0 = hrp, Part1 = torso, Parent = torso })
		make("WeldConstraint", { Part0 = hrp, Part1 = head, Parent = head })
		make("Humanoid", { HipHeight = 2, Parent = model })
		model.PrimaryPart = hrp
	end
	model.Name = name
	local hum = model:FindFirstChildOfClass("Humanoid")
	hum.DisplayName = name
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
	hum.NameDisplayDistance = 80
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOn
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("LocalScript") or d:IsA("Script") then
			d:Destroy() -- (el "Animate" de cliente no corre en un NPC)
		end
	end
	return model
end

-- animaciones básicas para que los bots caminen
local ANIM = { Walk = "rbxassetid://507777826", Idle = "rbxassetid://507766388" }
local function animateBot(f)
	local animator = f.hum:FindFirstChildOfClass("Animator") or make("Animator", { Parent = f.hum })
	local tracks = {}
	for k, id in pairs(ANIM) do
		pcall(function()
			local a = Instance.new("Animation")
			a.AnimationId = id
			tracks[k] = animator:LoadAnimation(a)
			tracks[k].Looped = true
		end)
	end
	f.anim = tracks
	if tracks.Idle then
		tracks.Idle:Play()
	end
end

local function randomPets(n)
	local pool = {}
	for id, def in pairs(Config.Pets) do
		if def.Rarity == "Rare" or def.Rarity == "Epic" or def.Rarity == "Uncommon" then
			table.insert(pool, id)
		end
	end
	local out = {}
	for _ = 1, n do
		local id = pool[math.random(#pool)]
		table.insert(out, { id = id, golden = false, role = Config.PetRole(id), power = Config.CompPower(id, false), t = math.random() * 1.5 })
	end
	return out
end

local function botLoadout()
	local weapons = { "Sword", "Daggers", "Hammer", "Spear", "Bow", "IceStaff" }
	local items = { "Medkit", "Bomb", "Dash", "Bubble", "Wall" }
	return {
		weapon = Config.CompWeaponById[weapons[math.random(#weapons)]],
		item = Config.CompItemById[items[math.random(#items)]],
		pets = randomPets(C.PetSlots),
	}
end

---------------------------------------------------------------------------
-- Efectos visuales del servidor (piezas temporales)
---------------------------------------------------------------------------
local function tempPart(props, life)
	props.CanCollide = false
	props.CanQuery = false
	props.Parent = fxFolder
	local p = part(props)
	task.delay(life or 1, function()
		p:Destroy()
	end)
	return p
end

local function bolt(from, to, color, size, time, onArrive)
	local p = tempPart({ Shape = Enum.PartType.Ball, Size = Vector3.one * size, Position = from, Color = color, Material = M.Neon }, time + 0.2)
	make("Trail", { Parent = p })
	local tw = TweenService:Create(p, TweenInfo.new(time, Enum.EasingStyle.Linear), { Position = to })
	tw:Play()
	task.delay(time, function()
		if onArrive then
			onArrive()
		end
	end)
end

local function burst(pos, color, n)
	local p = tempPart({ Size = Vector3.one, Position = pos, Transparency = 1 }, 1.5)
	local e = make("ParticleEmitter", { Texture = "rbxasset://textures/particles/sparkles_main.dds", Color = ColorSequence.new(color), Rate = 0,
		Lifetime = NumberRange.new(0.4, 0.8), Speed = NumberRange.new(6, 12), SpreadAngle = Vector2.new(180, 180),
		Size = NumberSequence.new(0.6, 0), LightEmission = 1, Parent = p })
	e:Emit(n or 15)
end

---------------------------------------------------------------------------
-- Daño, curación y eliminación
---------------------------------------------------------------------------
local eliminate -- (definida abajo)

local function heal(f, amount, by)
	if f.out or not f.hum then
		return
	end
	local before = f.hum.Health
	f.hum.Health = math.min(f.hum.MaxHealth, before + amount)
	local healed = math.floor(f.hum.Health - before + 0.5)
	if healed > 0 then
		floatAt(f.match, f.root.Position + Vector3.new(0, 3.5, 0), "+" .. healed, rgb(110, 255, 140))
		burst(f.root.Position, rgb(110, 255, 140), 10)
	end
end

local function knock(f, velocity)
	if f.player then
		Deps.Effect(f.player, "Knockback", velocity)
	elseif f.root then
		f.root.AssemblyLinearVelocity += velocity
	end
end

local function damage(target, amount, attacker, opts)
	local match = target.match
	if target.out or match.phase ~= "Fight" or not target.hum then
		return 0
	end
	if attacker and attacker.team == target.team then
		return 0
	end
	amount = amount * (1 - (target.reduce or 0))
	-- los bots pegan un poco menos a los jugadores (para que sea justo para los nuevos)
	if attacker and attacker.bot and target.player then
		amount *= C.BotDamageMult or 1
	end
	if target.shield and target.shield > 0 and now() < (target.shieldUntil or 0) then
		local absorbed = math.min(target.shield, amount)
		target.shield -= absorbed
		amount -= absorbed
		floatAt(match, target.root.Position + Vector3.new(0, 4, 0), "🛡️ -" .. math.floor(absorbed + 0.5), rgb(150, 220, 255))
		if target.shield <= 0 and target.bubble then
			target.bubble:Destroy()
			target.bubble = nil
		end
	end
	amount = math.floor(amount + 0.5)
	if amount <= 0 then
		return 0
	end
	if attacker then
		attacker.dmg = (attacker.dmg or 0) + amount
		target.lastHitBy = attacker
	end
	local color = opts and opts.color or rgb(255, 90, 90)
	floatAt(match, target.root.Position + Vector3.new(0, 3.5, 0), "-" .. amount, color)
	if target.player and attacker then
		Deps.Effect(target.player, "Hurt", amount, attacker.name)
	end
	if target.hum.Health - amount <= 0.5 then
		eliminate(target, attacker)
	else
		target.hum.Health -= amount
	end
	return amount
end

local function damageWalls(match, pos, radius, amount)
	for wall, info in pairs(match.walls) do
		if wall.Parent and (wall.Position - pos).Magnitude <= radius + wall.Size.X / 2 then
			info.hp -= amount
			wall.Transparency = math.clamp(0.15 + (1 - info.hp / info.max) * 0.6, 0.15, 0.8)
			if info.hp <= 0 then
				burst(wall.Position, wall.Color, 20)
				wall:Destroy()
				match.walls[wall] = nil
			end
		end
	end
end

---------------------------------------------------------------------------
-- Armas
---------------------------------------------------------------------------
local function aimDir(f, aim)
	local from = f.root.Position
	local d
	if typeof(aim) == "Vector3" then
		d = flat(aim - from)
	end
	if not d or d.Magnitude < 0.5 then
		d = flat(f.root.CFrame.LookVector)
	end
	return d.Unit
end

local function meleeHit(f, w, aim)
	local dir = aimDir(f, aim)
	local from = f.root.Position
	local hits = {}
	for _, e in ipairs(enemiesOf(f)) do
		local off = flat(e.root.Position - from)
		local dist = off.Magnitude
		if dist <= w.Range + 2 and math.abs(e.root.Position.Y - from.Y) < 8 then
			if dist < 4 or dir:Dot(off.Unit) > 0.25 then
				table.insert(hits, { f = e, dist = dist, off = off })
			end
		end
	end
	table.sort(hits, function(a, b)
		return a.dist < b.dist
	end)
	if not w.AoE then
		hits = { hits[1] }
	end
	for _, h in ipairs(hits) do
		local e = h.f
		local amount = w.Damage
		if w.Backstab then
			local facing = flat(e.root.CFrame.LookVector)
			if facing.Magnitude > 0 and facing.Unit:Dot(h.off.Unit) > 0.35 then
				amount *= w.Backstab
				floatAt(f.match, e.root.Position + Vector3.new(0, 5.5, 0), "¡POR LA ESPALDA!", rgb(200, 120, 255))
			end
		end
		local dealt = damage(e, amount, f)
		if dealt > 0 then
			local kb = (w.Knockback or 30)
			knock(e, (h.off.Magnitude > 0 and h.off.Unit or dir) * kb + Vector3.new(0, 18, 0))
			if w.Stun and now() > (e.stunImmuneUntil or 0) then
				-- no se puede aturdir en cadena: después de un aturdimiento, 1,5 s inmune
				e.stunUntil = now() + w.Stun
				e.stunImmuneUntil = e.stunUntil + 1.5
				floatAt(f.match, e.root.Position + Vector3.new(0, 5.5, 0), "💫 ¡Aturdido!", rgb(255, 230, 90))
			end
			if f.player then
				Deps.Effect(f.player, "Hit", e.root.Position, dealt)
			end
		end
	end
	damageWalls(f.match, from + dir * (w.Range * 0.6), w.Range * 0.5, w.Damage)
	if w.Id == "Hammer" then
		tellMatch(f.match, "Slam", from + dir * 4 - Vector3.new(0, 2.5, 0), w.Color, 7)
	end
end

local function shoot(f, w, aim)
	local match = f.match
	local from = f.root.Position + Vector3.new(0, 1.5, 0)
	local target = typeof(aim) == "Vector3" and aim or (from + f.root.CFrame.LookVector * 50)
	local dir = target - from
	if dir.Magnitude < 1 then
		dir = f.root.CFrame.LookVector
	end
	dir = dir.Unit
	-- no apuntar demasiado hacia arriba o abajo
	if math.abs(dir.Y) > 0.5 then
		dir = (flat(dir).Unit * 0.87 + Vector3.new(0, math.sign(dir.Y) * 0.5, 0)).Unit
	end
	local isArrow = w.Id == "Bow"
	local p = part({ Name = "Proyectil", Size = isArrow and Vector3.new(0.25, 0.25, 2.4) or Vector3.new(1.1, 1.1, 1.1),
		Shape = isArrow and Enum.PartType.Block or Enum.PartType.Ball, CFrame = CFrame.lookAt(from + dir * 2, from + dir * 3),
		Color = isArrow and rgb(150, 100, 60) or w.Color, Material = isArrow and M.Wood or M.Neon, CanCollide = false, CanQuery = false, Parent = fxFolder })
	local a0 = make("Attachment", { Position = Vector3.new(0, 0, 0.8), Parent = p })
	local a1 = make("Attachment", { Position = Vector3.new(0, 0, -0.8), Parent = p })
	make("Trail", { Attachment0 = a0, Attachment1 = a1, Lifetime = 0.2, Color = ColorSequence.new(isArrow and Color3.new(1, 1, 1) or w.Color),
		Transparency = NumberSequence.new(0.3, 1), LightEmission = 0.6, Parent = p })
	table.insert(match.projectiles, { part = p, pos = from + dir * 2, dir = dir, speed = w.Speed, traveled = 0, owner = f, w = w })
end

local function stepProjectiles(match, dt)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	for i = #match.projectiles, 1, -1 do
		local pr = match.projectiles[i]
		local w = pr.w
		local step = pr.speed * dt
		local nextPos = pr.pos + pr.dir * step
		local done = false
		-- ¿pasó cerca de un enemigo? (un poco de ayuda para apuntar)
		local hitF
		for _, e in ipairs(enemiesOf(pr.owner)) do
			local rp = e.root.Position
			local seg = nextPos - pr.pos
			local t = math.clamp((rp - pr.pos):Dot(seg) / math.max(seg:Dot(seg), 1e-6), 0, 1)
			if ((pr.pos + seg * t) - rp).Magnitude <= ((pr.owner.player and 3.6 or 3) + (w.Id == "Bow" and 0.8 or 0)) then
				hitF = e
				break
			end
		end
		if hitF then
			local amount = w.Damage
			if w.FarBonus and pr.traveled > 50 then
				amount *= w.FarBonus
			end
			local dealt = damage(hitF, amount, pr.owner)
			if dealt > 0 then
				knock(hitF, pr.dir * 25 + Vector3.new(0, 10, 0))
				if w.Slow and now() > (hitF.slowImmuneUntil or 0) then
					-- no deja lento en cadena: después del efecto, 1,5 s inmune
					hitF.slowUntil = now() + w.SlowTime
					hitF.slowImmuneUntil = hitF.slowUntil + 1.5
					hitF.slowMult = w.Slow
					floatAt(match, hitF.root.Position + Vector3.new(0, 5.5, 0), "❄️ ¡Lento!", rgb(150, 220, 255))
				end
				if pr.owner.player then
					Deps.Effect(pr.owner.player, "Hit", hitF.root.Position, dealt)
				end
			end
			burst(nextPos, w.Id == "Bow" and Color3.new(1, 1, 1) or w.Color, 10)
			done = true
		else
			local exclude = { fxFolder }
			for _, o in ipairs(match.fighters) do
				if o.model then
					table.insert(exclude, o.model)
				end
			end
			params.FilterDescendantsInstances = exclude
			local hit = workspace:Raycast(pr.pos, nextPos - pr.pos, params)
			if hit then
				if match.walls[hit.Instance] then
					damageWalls(match, hit.Position, 1, w.Damage)
				end
				burst(hit.Position, w.Color, 6)
				done = true
			end
		end
		pr.traveled += step
		if done or pr.traveled > w.MaxRange then
			pr.part:Destroy()
			table.remove(match.projectiles, i)
		else
			pr.pos = nextPos
			pr.part.CFrame = CFrame.lookAt(nextPos, nextPos + pr.dir)
		end
	end
end

local function useWeapon(f, aim)
	local w = f.loadout.weapon
	local t = now()
	if t < (f.cdWeapon or 0) then
		return false
	end
	f.cdWeapon = t + w.Cooldown * (f.bot and (C.BotCooldownMult or 1) or 1)
	if f.tool then
		Deps.Combat.SwingVisual(f.tool, { Style = w.Kind == "Projectile" and "Sword" or w.Style })
	end
	if w.Kind == "Projectile" then
		shoot(f, w, aim)
	else
		if w.Lunge then
			knock(f, aimDir(f, aim) * w.Lunge * 4.5 + Vector3.new(0, 6, 0))
		end
		meleeHit(f, w, aim)
	end
	return true
end

---------------------------------------------------------------------------
-- Objetos de apoyo
---------------------------------------------------------------------------
local ITEM = {}
function ITEM.Medkit(f, it)
	heal(f, it.Heal, f)
	return true
end
function ITEM.Dash(f, it, aim)
	local dir = f.hum.MoveDirection.Magnitude > 0.1 and flat(f.hum.MoveDirection).Unit or aimDir(f, aim)
	knock(f, dir * it.Distance * 3.2 + Vector3.new(0, 8, 0))
	burst(f.root.Position, Color3.new(1, 1, 1), 12)
	return true
end
function ITEM.Bubble(f, it)
	f.shield = it.Shield
	f.shieldUntil = now() + it.Duration
	if f.bubble then
		f.bubble:Destroy()
	end
	local b = make("Part", { Name = "Burbuja", Shape = Enum.PartType.Ball, Size = Vector3.one * 7.5, CFrame = f.root.CFrame, Color = rgb(150, 220, 255),
		Material = M.ForceField, Transparency = 0.1, CanCollide = false, CanQuery = false, Massless = true, Anchored = false, Parent = f.model })
	make("WeldConstraint", { Part0 = f.root, Part1 = b, Parent = b })
	f.bubble = b
	task.delay(it.Duration, function()
		if f.bubble == b then
			b:Destroy()
			f.bubble = nil
			f.shield = 0
		end
	end)
	return true
end
function ITEM.Wall(f, it, aim)
	local dir = aimDir(f, aim)
	local pos = f.root.Position + dir * 6
	local y = f.match.map.origin.Y
	local center = Vector3.new(pos.X, y + 4, pos.Z)
	local wall = part({ Name = "MuroJugador", Size = Vector3.new(1.6, 8, 12), CFrame = CFrame.lookAt(center, center + dir) * CFrame.Angles(0, math.pi / 2, 0),
		Color = C.TeamColors[f.team], Material = M.SmoothPlastic, Transparency = 0.15, Parent = fxFolder })
	f.match.walls[wall] = { hp = it.HP, max = it.HP }
	task.delay(it.Duration, function()
		if wall.Parent then
			wall:Destroy()
		end
		f.match.walls[wall] = nil
	end)
	return true
end
function ITEM.Bomb(f, it, aim)
	local match = f.match
	local from = f.root.Position + Vector3.new(0, 2, 0)
	local target = typeof(aim) == "Vector3" and aim or (from + f.root.CFrame.LookVector * 25)
	local off = flat(target - from)
	if off.Magnitude > it.MaxRange then
		off = off.Unit * it.MaxRange
	end
	local land = Vector3.new(from.X + off.X, match.map.origin.Y + 1, from.Z + off.Z)
	local ball = tempPart({ Name = "Bomba", Shape = Enum.PartType.Ball, Size = Vector3.new(1.8, 1.8, 1.8), Position = from, Color = rgb(30, 30, 35),
		Material = M.SmoothPlastic }, it.Fuse + 0.3)
	local spark = make("Part", { Size = Vector3.new(0.4, 0.4, 0.4), Color = rgb(255, 180, 40), Material = M.Neon, CanCollide = false, CanQuery = false,
		Anchored = true, Parent = ball })
	local flight = 0.6
	local t0 = now()
	local conn
	conn = RunService.Heartbeat:Connect(function()
		local k = math.clamp((now() - t0) / flight, 0, 1)
		local p = from:Lerp(land, k) + Vector3.new(0, math.sin(k * math.pi) * 10, 0)
		ball.Position = p
		spark.Position = p + Vector3.new(0, 1, 0)
		if k >= 1 then
			conn:Disconnect()
		end
	end)
	task.delay(it.Fuse, function()
		if conn.Connected then
			conn:Disconnect()
		end
		if match.ended then
			return
		end
		local pos = ball.Parent and ball.Position or land
		tellMatch(match, "Slam", pos - Vector3.new(0, 0.8, 0), rgb(255, 140, 40), it.Radius)
		make("Explosion", { Position = pos, BlastRadius = 0, BlastPressure = 0, DestroyJointRadiusPercent = 0, Parent = fxFolder })
		for _, e in ipairs(enemiesOf(f)) do
			local d = (e.root.Position - pos).Magnitude
			if d <= it.Radius then
				local dealt = damage(e, it.Damage * (1 - 0.5 * d / it.Radius), f)
				if dealt > 0 then
					knock(e, flat(e.root.Position - pos).Unit * 60 + Vector3.new(0, 30, 0))
				end
			end
		end
		damageWalls(match, pos, it.Radius, it.Damage)
	end)
	return true
end

local function useItem(f, aim)
	local it = f.loadout.item
	local t = now()
	if t < (f.cdItem or 0) then
		return false
	end
	local fn = ITEM[it.Id]
	if fn and fn(f, it, aim) then
		f.cdItem = t + it.Cooldown
		if f.player then
			Deps.Effect(f.player, "CompCooldown", "Item", it.Cooldown)
		end
		return true
	end
	return false
end

---------------------------------------------------------------------------
-- Mascotas en combate
---------------------------------------------------------------------------
local function petPos(f, i)
	local side = i % 2 == 1 and 1 or -1
	return f.root.Position + f.root.CFrame.RightVector * (3 * side) + Vector3.new(0, 2.5, 0) - f.root.CFrame.LookVector * 1.5
end

local function computePassives(f)
	f.reduce, f.petSpeed = 0, 0
	for _, p in ipairs(f.loadout.pets) do
		if p.role == "Guardian" then
			f.reduce += Config.CompPetStats.Guardian.Reduce * p.power
		elseif p.role == "Speedy" then
			f.petSpeed += Config.CompPetStats.Speedy.Speed * p.power
		end
	end
	f.reduce = math.min(f.reduce, 0.35)
end

local function stepPets(f, dt)
	for i, p in ipairs(f.loadout.pets) do
		p.t = (p.t or 0) - dt
		if p.t <= 0 then
			local from = petPos(f, i)
			if p.role == "Attacker" then
				local st = Config.CompPetStats.Attacker
				local best, bd
				for _, e in ipairs(enemiesOf(f)) do
					local d = (e.root.Position - f.root.Position).Magnitude
					if d <= st.Range and (not bd or d < bd) then
						best, bd = e, d
					end
				end
				if best then
					p.t = st.Every
					local role = Config.PetRoles.Attacker
					bolt(from, best.root.Position, role.Color, 0.9, 0.25, function()
						if not best.out and best.root.Parent then
							damage(best, st.Damage * p.power, f, { color = rgb(255, 170, 80) })
						end
					end)
				else
					p.t = 0.3
				end
			elseif p.role == "Healer" then
				local st = Config.CompPetStats.Healer
				local best, worst
				for _, a in ipairs(alliesOf(f)) do
					local frac = a.hum.Health / a.hum.MaxHealth
					if frac < 0.999 and (a.root.Position - f.root.Position).Magnitude <= st.Range and (not worst or frac < worst) then
						best, worst = a, frac
					end
				end
				if best then
					p.t = st.Every
					bolt(from, best.root.Position, Config.PetRoles.Healer.Color, 0.7, 0.3, function()
						if not best.out then
							heal(best, st.Heal * p.power, f)
						end
					end)
				else
					p.t = 0.5
				end
			else
				p.t = 1
			end
		end
	end
end

---------------------------------------------------------------------------
-- Bots
---------------------------------------------------------------------------
local function lineOfSight(from, to, match)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude = { fxFolder }
	for _, o in ipairs(match.fighters) do
		if o.model then
			table.insert(exclude, o.model)
		end
	end
	params.FilterDescendantsInstances = exclude
	return workspace:Raycast(from, to - from, params) == nil
end

-- ¿hay piso firme (y sin lava) en este punto?
local function safeSpot(map, pos)
	for _, hz in ipairs(map.hazards) do
		if hz.dps and (flat(pos - hz.pos)).Magnitude <= hz.r + 2 then
			return false, hz
		end
	end
	if map.def.Id == "Sky" then
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { map.folder }
		local hit = workspace:Raycast(Vector3.new(pos.X, map.origin.Y + 6, pos.Z), Vector3.new(0, -16, 0), params)
		if not hit or hit.Instance.Transparency >= 1 or hit.Instance.Name == "Cuerda" then
			return false
		end
	end
	return true
end

-- revisa el camino recto (cada 3 studs, hasta 15)
local function lineSafe(map, from, goal)
	local d = flat(goal - from)
	local len = math.min(d.Magnitude, 15)
	if len < 0.5 then
		return true
	end
	local u = d.Unit
	local step = 3
	while step <= len do
		local ok, hz = safeSpot(map, from + u * step)
		if not ok then
			return false, hz
		end
		step += 3
	end
	return true
end

local function botMoveTo(f, goal)
	f.goal = goal
	local map = f.match.map
	local me = f.root.Position
	local ok, hz = lineSafe(map, me, goal)
	if ok then
		f.path = nil
		f.hum:MoveTo(goal)
		return
	end
	if hz then
		-- rodear la lava por el lado más corto
		local toGoal = flat(goal - me)
		local away = flat(me - hz.pos)
		if away.Magnitude < 0.1 then
			away = Vector3.xAxis
		end
		local side = away.Unit:Cross(Vector3.yAxis)
		if side:Dot(toGoal) < 0 then
			side = -side
		end
		local around = me + (side * 0.8 + away.Unit * 0.5).Unit * 8
		if safeSpot(map, around) then
			f.hum:MoveTo(around)
		else
			f.hum:MoveTo(me + away.Unit * 6)
		end
		return
	end
	if map.def.Id ~= "Sky" then
		f.hum:MoveTo(goal)
		return
	end
	-- en el templo celestial hay huecos: usamos caminos
	local t = now()
	if not f.path or t - (f.pathAt or 0) > 1 or (f.pathGoal and (f.pathGoal - goal).Magnitude > 8) then
		f.pathAt = t
		f.pathGoal = goal
		local path = PathfindingService:CreatePath({ AgentRadius = 2, AgentHeight = 5, AgentCanJump = true })
		local ok = pcall(function()
			path:ComputeAsync(f.root.Position, goal)
		end)
		if ok and path.Status == Enum.PathStatus.Success then
			f.path = path:GetWaypoints()
			f.wp = 2
		else
			f.path = nil
		end
	end
	if f.path and f.path[f.wp] then
		local wp = f.path[f.wp]
		if (flat(wp.Position - f.root.Position)).Magnitude < 3 then
			f.wp += 1
			wp = f.path[f.wp] or wp
		end
		if wp.Action == Enum.PathWaypointAction.Jump then
			f.hum.Jump = true
		end
		if safeSpot(map, wp.Position) or (flat(wp.Position - f.root.Position)).Magnitude < 4 then
			f.hum:MoveTo(wp.Position)
		else
			f.path = nil
			f.hum:MoveTo(f.root.Position)
		end
	else
		f.hum:MoveTo(f.root.Position)
	end
end

local function stepBot(f)
	local match = f.match
	if f.out or match.phase ~= "Fight" or not f.root or not f.root.Parent then
		if f.hum and f.root then
			f.hum:MoveTo(f.root.Position)
		end
		return
	end
	if now() < (match.botsWakeAt or 0) then
		f.hum:MoveTo(f.root.Position)
		return
	end
	local enemies = enemiesOf(f)
	local target, td
	for _, e in ipairs(enemies) do
		local d = (e.root.Position - f.root.Position).Magnitude
		if not td or d < td then
			target, td = e, d
		end
	end
	if not target then
		f.hum:MoveTo(f.root.Position)
		return
	end
	local w = f.loadout.weapon
	local it = f.loadout.item
	local tp = target.root.Position
	local me = f.root.Position
	-- mirar al objetivo
	f.root.CFrame = CFrame.lookAt(me, Vector3.new(tp.X, me.Y, tp.Z))
	local hpFrac = f.hum.Health / f.hum.MaxHealth
	-- objetos
	if now() >= (f.cdItem or 0) then
		if (it.Id == "Medkit" and hpFrac < 0.5) or (it.Id == "Bubble" and hpFrac < 0.6 and td < 25)
			or (it.Id == "Bomb" and td < 40 and td > 8) or (it.Id == "Dash" and w.Kind == "Melee" and td > 14 and td < 32 and lineSafe(match.map, me, me + flat(tp - me).Unit * 30))
			or (it.Id == "Wall" and w.Kind == "Projectile" and hpFrac < 0.7 and td < 40) then
			useItem(f, tp)
		end
	end
	if w.Kind == "Projectile" then
		local wantMin, wantMax = 16, 38
		local goal
		if td > wantMax then
			goal = tp
		elseif td < wantMin then
			goal = me + flat(me - tp).Unit * 10
		else
			f.strafe = f.strafe or (math.random() < 0.5 and 1 or -1)
			if math.random() < 0.05 then
				f.strafe = -f.strafe
			end
			local side = flat(tp - me).Unit:Cross(Vector3.yAxis)
			goal = me + side * 8 * f.strafe
		end
		botMoveTo(f, goal)
		if td <= w.MaxRange * 0.8 and lineOfSight(me + Vector3.new(0, 1.5, 0), tp, match) then
			-- apunta un poco adelantado si el objetivo se mueve
			local lead = target.root.AssemblyLinearVelocity * (td / w.Speed) * 0.7
			useWeapon(f, tp + flat(lead) + Vector3.new(math.random() - 0.5, 0, math.random() - 0.5) * 3)
		end
	else
		botMoveTo(f, tp)
		if td <= w.Range + 1 then
			-- espera un instante antes del primer golpe (no pega apenas llega)
			f.inRangeAt = f.inRangeAt or now()
			if now() - f.inRangeAt >= (C.BotMeleeDelay or 0) then
				useWeapon(f, tp)
			end
		else
			f.inRangeAt = nil
		end
	end
	-- atascado: salta
	local moved = f.lastPos and (me - f.lastPos).Magnitude or 1
	f.lastPos = me
	if moved < 0.2 and td > 6 then
		f.stuck = (f.stuck or 0) + 1
		if f.stuck > 4 then
			f.hum.Jump = true
			f.stuck = 0
		end
	else
		f.stuck = 0
	end
	if f.anim then
		local walking = f.hum.MoveDirection.Magnitude > 0.1
		if walking and f.anim.Walk and not f.anim.Walk.IsPlaying then
			f.anim.Walk:Play()
		elseif not walking and f.anim.Walk and f.anim.Walk.IsPlaying then
			f.anim.Walk:Stop()
		end
	end
end

---------------------------------------------------------------------------
-- Partida
---------------------------------------------------------------------------
local function placeAt(f, cf)
	if f.model and f.model.Parent then
		f.model:PivotTo(cf)
		if f.root then
			f.root.AssemblyLinearVelocity = Vector3.zero
		end
	end
end

local function aliveCount(match, team)
	local n, hp = 0, 0
	for _, o in ipairs(match.fighters) do
		if o.team == team and not o.out and not o.left then
			n += 1
			hp += o.hum and o.hum.Health or 0
		end
	end
	return n, hp
end

local function teamSize(match, team)
	local n = 0
	for _, o in ipairs(match.fighters) do
		if o.team == team and not o.left then
			n += 1
		end
	end
	return n
end

eliminate = function(f, killer)
	if f.out then
		return
	end
	f.out = true
	f.deaths = (f.deaths or 0) + 1
	local match = f.match
	if f.bubble then
		f.bubble:Destroy()
		f.bubble = nil
	end
	killer = killer or f.lastHitBy
	if killer and killer ~= f then
		killer.kills = (killer.kills or 0) + 1
		tellMatch(match, "CompFeed", killer.name, f.name, C.TeamColors[killer.team], C.TeamColors[f.team])
	else
		tellMatch(match, "CompFeed", nil, f.name, nil, C.TeamColors[f.team])
	end
	if f.root then
		burst(f.root.Position, C.TeamColors[f.team], 25)
	end
	if f.hum then
		f.hum.Health = f.hum.MaxHealth
	end
	local slot = f.slot or 1
	placeAt(f, match.map.balcony[f.team][slot] or match.map.balcony[f.team][1])
	if f.player then
		Deps.Effect(f.player, "CompOut", killer and killer.name)
	end
end

local function sendState(match)
	local list = {}
	for _, o in ipairs(match.fighters) do
		if not o.left then
			table.insert(list, { N = o.name, T = o.team, H = o.hum and math.floor(o.hum.Health + 0.5) or 0, M = C.HP, O = o.out, B = o.player == nil,
				U = o.player and o.player.UserId or 0, K = o.kills or 0 })
		end
	end
	local left = match.phase == "Fight" and math.max(0, math.ceil(match.roundEnds - now())) or 0
	tellMatch(match, "CompState", { Phase = match.phase, Round = match.round, Score = match.score, Left = left, F = list,
		Map = match.map.def.Name, Mode = match.mode.Name })
end

local function resetForRound(match)
	for _, pr in ipairs(match.projectiles) do
		pr.part:Destroy()
	end
	match.projectiles = {}
	for wall in pairs(match.walls) do
		wall:Destroy()
	end
	match.walls = {}
	for _, o in ipairs(match.fighters) do
		if not o.left then
			o.out = false
			o.cdWeapon, o.cdItem = 0, 0
			o.shield, o.slowUntil, o.stunUntil = 0, 0, 0
			o.lastHitBy = nil
			if o.bubble then
				o.bubble:Destroy()
				o.bubble = nil
			end
			if o.hum then
				o.hum.Health = C.HP
			end
			for _, p in ipairs(o.loadout.pets) do
				p.t = math.random() * 1.5
			end
			placeAt(o, match.map.spawns[o.team][o.slot])
			if o.player then
				Deps.Effect(o.player, "CompCooldown", "Item", 0)
			end
		end
	end
	for _, b in pairs(match.map.barriers) do
		b.CanCollide = true
		b.CanQuery = true
		b.Transparency = 0.2
	end
end

local function applyLoadout(f)
	if not f.loadout and f.player and f.draft then
		-- no tocó "¡Listo!": usamos lo último que tenía marcado
		Comp.Pick(f.player, f.draft)
	end
	if not f.loadout and f.player then
		-- no eligió nada: espada, botiquín y sus 2 mejores mascotas
		Comp.Pick(f.player, { Weapon = "Sword", Item = "Medkit", Pets = f.defaultPets or {} })
	end
	if not f.loadout then
		f.loadout = botLoadout()
	end
	computePassives(f)
	giveWeapon(f)
	if f.player then
		f.player:SetAttribute("Pets", petsString(f.loadout))
		Deps.Effect(f.player, "CompLoadout", f.loadout.weapon.Id, f.loadout.item.Id)
	end
end

local function restorePlayer(f)
	local player = f.player
	if not player or not player.Parent then
		return
	end
	local data = Deps.DataService.Get(player)
	removeTools(f.model, player:FindFirstChildOfClass("Backpack"))
	setHighlight(f.model, nil)
	if f.regen and f.model and f.model.Parent then
		f.regen.Parent = f.model
	end
	if f.hum then
		f.hum:SetStateEnabled(Enum.HumanoidStateType.Dead, true)
		f.hum.BreakJointsOnDeath = true
	end
	if f.bubble then
		f.bubble:Destroy()
	end
	player:SetAttribute("CompState", "Lobby")
	player:SetAttribute("CompTeam", nil)
	state[player] = "Lobby"
	fighterOf[player] = nil
	if data then
		Deps.Stats.UpdatePetAttribute(player, data)
		Deps.Stats.ApplyCharacter(player, data, true)
	end
	Deps.Combat.GiveWeapon(player)
	if player.Character then
		player.Character:PivotTo(CFrame.new(lobby.spawn + Vector3.new(math.random(-8, 8), 0, math.random(-8, 8))))
	end
	Deps.Effect(player, "CompLobby", true)
end

local function endMatch(match, winner)
	if match.ended then
		return
	end
	match.ended = true
	match.phase = "End"
	-- MVP: más bajas, luego más daño
	local mvp
	for _, o in ipairs(match.fighters) do
		if not o.left and (not mvp or (o.kills or 0) > (mvp.kills or 0) or ((o.kills or 0) == (mvp.kills or 0) and (o.dmg or 0) > (mvp.dmg or 0))) then
			mvp = o
		end
	end
	for _, o in ipairs(match.fighters) do
		local p = o.player
		local data = p and p.Parent and Deps.DataService.Get(p)
		if data and not o.left then
			local won = winner ~= nil and o.team == winner
			local coins = Config.ScaleReward(data, won and C.WinCoins or C.LoseCoins)
			local stars = won and C.WinStars or C.LoseStars
			data.Coins += coins
			data.TotalCoins += coins
			data.Stars = (data.Stars or 0) + stars
			data.Comp.Matches += 1
			if won then
				data.Comp.Wins += 1
				data.Comp.Points += 25 + (o.kills or 0) * 3
				Deps.Quests.Add(p, "Arena", 1)
			else
				data.Comp.Losses += 1
				data.Comp.Points += 5 + (o.kills or 0) * 2
			end
			Deps.Stats.AddHistory(data, (won and "🏆 Ganaste" or "💪 Jugaste") .. " una partida " .. match.mode.Name .. " (" .. match.score[o.team] .. "-"
				.. match.score[3 - o.team] .. ")")
			Deps.MarkDirty(p)
			Deps.Effect(p, "CompEnd", {
				Won = won, Draw = winner == nil, Score = match.score, Team = o.team, Coins = coins, Stars = stars,
				Kills = o.kills or 0, Dmg = math.floor(o.dmg or 0), Mvp = mvp and mvp.name or "", IsMvp = mvp == o,
			})
		end
	end
	if winner then
		local humans = humansOf(match)
		if #humans >= 2 then
			Deps.Announce("🏆 " .. C.TeamNames[winner] .. " ganó " .. match.score[winner] .. "-" .. match.score[3 - winner] .. " en "
				.. match.map.def.Name .. " (" .. match.mode.Name .. ")", rgb(255, 215, 0))
		end
	end
	task.delay(6, function()
		for _, o in ipairs(match.fighters) do
			if o.player then
				if not o.left then
					restorePlayer(o)
				end
			elseif o.model then
				o.model:Destroy()
			end
		end
		for _, pr in ipairs(match.projectiles) do
			pr.part:Destroy()
		end
		for wall in pairs(match.walls) do
			wall:Destroy()
		end
		for _, b in pairs(match.map.barriers) do
			b.CanCollide = true
			b.CanQuery = true
			b.Transparency = 0.2
		end
		match.map.busy = false
		matches[match] = nil
	end)
end

local function checkForfeit(match)
	if match.ended then
		return true
	end
	for team = 1, 2 do
		if teamSize(match, team) == 0 then
			endMatch(match, 3 - team)
			return true
		end
	end
	-- si ya no quedan humanos, se termina
	if #humansOf(match) == 0 then
		endMatch(match, nil)
		return true
	end
	return false
end

local function speedFor(f)
	local t = now()
	if t < (f.stunUntil or 0) then
		return 0
	end
	local s = C.Speed + (f.petSpeed or 0)
	if t < (f.slowUntil or 0) then
		s *= f.slowMult or 0.5
	end
	return s
end

local function stepFighters(match, dt)
	local map = match.map
	for _, o in ipairs(match.fighters) do
		if not o.left and o.root and o.root.Parent and o.hum then
			local ws = o.out and C.Speed or speedFor(o)
			if math.abs(o.hum.WalkSpeed - ws) > 0.05 then
				o.hum.WalkSpeed = ws
			end
			if not o.out and match.phase == "Fight" then
				local pos = o.root.Position
				-- se cayó al vacío
				if pos.Y < map.voidY then
					floatAt(match, pos, "¡Se cayó!", Color3.new(1, 1, 1))
					eliminate(o, o.lastHitBy)
				else
					for _, hz in ipairs(map.hazards) do
						if (flat(pos - hz.pos)).Magnitude <= hz.r and pos.Y < map.origin.Y + 5 then
							if hz.dps then
								o.hazardAcc = (o.hazardAcc or 0) + hz.dps * dt
								if o.hazardAcc >= 5 then
									damage(o, o.hazardAcc, o.lastHitBy, { color = rgb(255, 140, 40) })
									o.hazardAcc = 0
								end
							elseif hz.slow then
								o.slowUntil = now() + 0.3
								o.slowMult = hz.slow
							end
						end
					end
					if not o.out then
						stepPets(o, dt)
					end
				end
			end
		end
	end
end

local function runMatch(match)
	-- 1) ELEGIR: arma, objeto y mascotas
	match.phase = "Pick"
	match.pickEnds = now() + C.PickTime
	for _, o in ipairs(match.fighters) do
		placeAt(o, match.map.spawns[o.team][o.slot])
		if o.player then
			local data = Deps.DataService.Get(o.player)
			local pets = {}
			if data then
				local sorted = table.clone(data.Pets)
				table.sort(sorted, function(a, b)
					local pa, pb = Config.CompPower(a.I, a.G), Config.CompPower(b.I, b.G)
					if pa ~= pb then
						return pa > pb
					end
					return Config.PetValue(a.I, a.G, a.S) > Config.PetValue(b.I, b.G, b.S)
				end)
				for i = 1, math.min(40, #sorted) do
					local pt = sorted[i]
					table.insert(pets, { U = pt.U, I = pt.I, G = pt.G, S = pt.S, R = Config.PetRole(pt.I), P = Config.CompPower(pt.I, pt.G) })
				end
			end
			o.defaultPets = {}
			for i = 1, math.min(C.PetSlots, #pets) do
				o.defaultPets[i] = pets[i].U
			end
			Deps.Effect(o.player, "CompPick", { Time = C.PickTime, Map = match.map.def.Name, MapIcon = match.map.def.Icon, Mode = match.mode.Name,
				Team = o.team, Pets = pets, Slots = C.PetSlots })
		end
	end
	sendState(match)
	while now() < match.pickEnds and not match.ended do
		local allReady = true
		for _, o in ipairs(match.fighters) do
			if o.player and not o.left and not o.loadout then
				allReady = false
			end
		end
		if allReady then
			break
		end
		task.wait(0.25)
		if checkForfeit(match) then
			return
		end
	end
	for _, o in ipairs(match.fighters) do
		if not o.left then
			applyLoadout(o)
		end
	end
	-- 2) RONDAS
	while not match.ended do
		match.round += 1
		match.phase = "Ready"
		resetForRound(match)
		tellMatch(match, "CompRound", match.round, match.score)
		for _ = 1, 3 do
			sendState(match)
			task.wait(1)
		end
		if checkForfeit(match) then
			return
		end
		for _, b in pairs(match.map.barriers) do
			b.CanCollide = false
			b.CanQuery = false -- abierta: ya no frena flechas ni disparos
			b.Transparency = 1
		end
		-- los bots reaccionan un poco tarde (te da tiempo de salir de tu sala)
		match.botsWakeAt = now() + (C.BotReaction or 0)
		match.phase = "Fight"
		match.roundEnds = now() + C.RoundTime
		tellMatch(match, "CompFight")
		local lastState = 0
		local last = now()
		local winner
		while not match.ended do
			local t = now()
			local dt = t - last
			last = t
			stepFighters(match, dt)
			if t - lastState > 0.4 then
				lastState = t
				sendState(match)
			end
			if checkForfeit(match) then
				return
			end
			local a1, h1 = aliveCount(match, 1)
			local a2, h2 = aliveCount(match, 2)
			if a1 == 0 or a2 == 0 then
				winner = a1 > 0 and 1 or (a2 > 0 and 2 or nil)
				break
			end
			if t >= match.roundEnds then
				if a1 ~= a2 then
					winner = a1 > a2 and 1 or 2
				elseif math.abs(h1 - h2) >= 1 then
					winner = h1 > h2 and 1 or 2
				end
				break
			end
			task.wait(0.1)
		end
		if match.ended then
			return
		end
		match.phase = "RoundEnd"
		if winner then
			match.score[winner] += 1
		end
		tellMatch(match, "CompRoundEnd", winner, match.score)
		sendState(match)
		task.wait(3.5)
		if winner and match.score[winner] >= C.RoundsToWin then
			endMatch(match, winner)
			return
		end
		if match.round >= 9 then -- (por si hay muchos empates)
			endMatch(match, match.score[1] > match.score[2] and 1 or (match.score[2] > match.score[1] and 2 or nil))
			return
		end
	end
end

local function startMatch(pad, players)
	-- mapa libre al azar
	local free = {}
	for _, m in ipairs(maps) do
		if not m.busy then
			table.insert(free, m)
		end
	end
	if #free == 0 then
		return false
	end
	-- el mapa que lleva más tiempo sin jugarse (así salen los 3)
	for _, m in ipairs(free) do
		m.lastUsed = m.lastUsed or -math.random()
	end
	table.sort(free, function(a, b)
		return a.lastUsed < b.lastUsed
	end)
	local map = free[1]
	map.lastUsed = now()
	map.busy = true
	nextId += 1
	local mode = pad.mode
	local match = { id = nextId, mode = mode, map = map, fighters = {}, score = { 0, 0 }, round = 0, phase = "Start",
		projectiles = {}, walls = {}, ended = false }
	matches[match] = true
	-- equipos: los jugadores se reparten; el resto se completa con bots
	local shuffled = table.clone(players)
	for i = #shuffled, 2, -1 do
		local j = math.random(i)
		shuffled[i], shuffled[j] = shuffled[j], shuffled[i]
	end
	local counts = { 0, 0 }
	local function addFighter(f)
		local team = counts[1] <= counts[2] and 1 or 2
		if counts[team] >= mode.Size then
			team = 3 - team
		end
		counts[team] += 1
		f.team = team
		f.slot = counts[team]
		f.match = match
		f.kills, f.dmg = 0, 0
		table.insert(match.fighters, f)
	end
	for _, p in ipairs(shuffled) do
		local f = { name = p.DisplayName, player = p, model = p.Character }
		addFighter(f)
		fighterOf[p] = f
		state[p] = "Match"
		p:SetAttribute("CompState", "Match")
		p:SetAttribute("CompTeam", f.team)
		prepareBody(f)
		removeTools(p.Character, p:FindFirstChildOfClass("Backpack"))
		Deps.Effect(p, "CompLobby", false)
	end
	local names = table.clone(BOT_NAMES)
	while #match.fighters < mode.Size * 2 do
		local name = table.remove(names, math.random(#names))
		local team = counts[1] <= counts[2] and 1 or 2
		local model = makeBotModel(name, C.TeamColors[team])
		model.Parent = root
		local f = { name = name, model = model, bot = true }
		addFighter(f)
		prepareBody(f)
		if f.root then
			pcall(function()
				f.root:SetNetworkOwner(nil)
			end)
		end
		f.loadout = botLoadout()
		animateBot(f)
	end
	task.spawn(function()
		local ok, err = pcall(runMatch, match)
		if not ok then
			warn("[Comp] error en la partida:", err)
			endMatch(match, nil)
		end
	end)
	task.spawn(function()
		while not match.ended do
			for _, o in ipairs(match.fighters) do
				if o.bot and not o.left then
					local ok, err = pcall(stepBot, o)
					if not ok then
						warn("[Comp] bot:", err)
					end
				end
			end
			task.wait(0.15)
		end
	end)
	return true
end

---------------------------------------------------------------------------
-- Lobby: círculos de espera
---------------------------------------------------------------------------
local function stepLobby()
	local t = now()
	for _, pad in ipairs(lobby.pads) do
		local list = {}
		for _, p in ipairs(Players:GetPlayers()) do
			if state[p] == "Lobby" then
				local r = charRoot(p)
				if r and (flat(r.Position - pad.pos)).Magnitude <= C.PadRadius and math.abs(r.Position.Y - pad.pos.Y) < 8 then
					table.insert(list, p)
				end
			end
		end
		local need = pad.mode.Size * 2
		if #list == 0 then
			pad.since, pad.countdownAt = nil, nil
			pad.label.Text = pad.mode.Name .. "\n0/" .. need
		else
			pad.since = pad.since or t
			local full = #list >= need
			local botsIn = math.max(0, math.ceil(C.BotFillAfter - (t - pad.since)))
			if full or botsIn == 0 then
				pad.countdownAt = pad.countdownAt or t
				local left = math.ceil(C.StartCountdown - (t - pad.countdownAt))
				pad.label.Text = pad.mode.Name .. "\n¡Empieza en " .. math.max(left, 1) .. "!" .. (full and "" or " (con bots)")
				if left <= 0 then
					local chosen = {}
					for i = 1, math.min(need, #list) do
						chosen[i] = list[i]
					end
					if startMatch(pad, chosen) then
						pad.since, pad.countdownAt = nil, nil
					else
						pad.label.Text = pad.mode.Name .. "\nEsperando una arena libre…"
					end
				end
			else
				pad.countdownAt = nil
				pad.label.Text = pad.mode.Name .. "\n" .. #list .. "/" .. need .. "  ·  🤖 bots en " .. botsIn .. "s"
			end
		end
		for _, p in ipairs(list) do
			Deps.Effect(p, "CompQueue", pad.label.Text)
		end
	end
end

---------------------------------------------------------------------------
-- API
---------------------------------------------------------------------------
function Comp.GoToLobby(player)
	local data = Deps.DataService.Get(player)
	if not data then
		return { ok = false, err = "Cargando..." }
	end
	if state[player] == "Match" then
		return { ok = false, err = "Ya estás en una partida" }
	end
	if Deps.Combat.InCombat(player) then
		return { ok = false, err = "⚔️ Estás en combate: espera unos segundos" }
	end
	if Deps.Arena.InMatch(player) then
		return { ok = false, err = "Estás en una pelea de arena" }
	end
	local character = player.Character
	if not character or not character:FindFirstChild("HumanoidRootPart") then
		return { ok = false, err = "Espera a aparecer" }
	end
	state[player] = "Lobby"
	player:SetAttribute("CompState", "Lobby")
	character:PivotTo(CFrame.new(lobby.spawn + Vector3.new(math.random(-6, 6), 0, math.random(-6, 6))))
	Deps.Effect(player, "CompLobby", true)
	Deps.Effect(player, "Teleported")
	return { ok = true }
end

function Comp.ExitLobby(player)
	if state[player] ~= "Lobby" then
		return { ok = false, err = "No estás en el lobby" }
	end
	state[player] = nil
	player:SetAttribute("CompState", nil)
	local data = Deps.DataService.Get(player)
	if player.Character and data then
		player.Character:PivotTo(Deps.World.HomeCFrame(data.Zone))
	end
	Deps.Effect(player, "CompLobby", false)
	Deps.Effect(player, "Teleported")
	return { ok = true }
end

function Comp.Pick(player, choice)
	local f = fighterOf[player]
	if not f or f.match.phase ~= "Pick" then
		return { ok = false, err = "Ahora no se puede elegir" }
	end
	if type(choice) ~= "table" then
		return { ok = false, err = "Elección inválida" }
	end
	local w = type(choice.Weapon) == "string" and Config.CompWeaponById[choice.Weapon]
	local it = type(choice.Item) == "string" and Config.CompItemById[choice.Item]
	if not w or not it then
		return { ok = false, err = "Elige un arma y un objeto" }
	end
	local data = Deps.DataService.Get(player)
	local pets = {}
	local used = {}
	if data and type(choice.Pets) == "table" then
		for _, uid in ipairs(choice.Pets) do
			if #pets >= C.PetSlots then
				break
			end
			if type(uid) == "number" and not used[uid] then
				local pt = Deps.Stats.FindPet(data, uid)
				if pt then
					used[uid] = true
					table.insert(pets, { id = pt.I, golden = pt.G, skin = pt.S, role = Config.PetRole(pt.I), power = Config.CompPower(pt.I, pt.G),
						t = math.random() * 1.5 })
				end
			end
		end
	end
	f.loadout = { weapon = w, item = it, pets = pets }
	return { ok = true }
end

-- El cliente dice "usé mi arma/objeto apuntando aquí"
local function onUse(player, slot, aim)
	local f = fighterOf[player]
	if not f or f.out or f.left or not f.loadout or f.match.phase ~= "Fight" then
		return
	end
	if typeof(aim) ~= "Vector3" or aim.Magnitude ~= aim.Magnitude then
		aim = nil
	end
	if now() < (f.stunUntil or 0) then
		return
	end
	if slot == "Weapon" then
		useWeapon(f, aim)
	elseif slot == "Item" then
		useItem(f, aim)
	end
end

-- Reaparecer durante una partida (p. ej. si se reinició el personaje)
function Comp.OnCharacter(player, character)
	local st = state[player]
	if st == "Lobby" then
		state[player] = nil
		player:SetAttribute("CompState", nil)
		Deps.Effect(player, "CompLobby", false)
		return false
	end
	if st ~= "Match" then
		return false
	end
	local f = fighterOf[player]
	if not f then
		return false
	end
	task.spawn(function()
		character:WaitForChild("HumanoidRootPart", 10)
		character:WaitForChild("Humanoid", 10)
		task.wait()
		f.model = character
		prepareBody(f)
		if f.loadout then
			giveWeapon(f)
		end
		local hum = character:FindFirstChildOfClass("Humanoid")
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		if f.match.phase == "Fight" and not f.out then
			eliminate(f, f.lastHitBy)
		elseif f.out then
			placeAt(f, f.match.map.balcony[f.team][f.slot])
		else
			placeAt(f, f.match.map.spawns[f.team][f.slot])
		end
	end)
	return true
end

function Comp.InMatch(player)
	return state[player] == "Match"
end

function Comp.Init(deps)
	Deps = deps
	root = make("Folder", { Name = "Competitivo", Parent = workspace })
	fxFolder = make("Folder", { Name = "CompEfectos", Parent = workspace })
	buildLobby()
	for k, def in ipairs(Config.CompMaps) do
		local fn = BUILD[def.Id]
		if fn then
			local ok, map = pcall(fn, k, def)
			if ok then
				table.insert(maps, map)
			else
				warn("[Comp] no se pudo construir el mapa", def.Id, map)
			end
		end
	end
	-- portal en la Pradera (después de que el mundo exista)
	task.spawn(function()
		local base = Config.CompPortalPos()
		local gy = Deps.World.GroundAt and Deps.World.GroundAt(base.X, base.Z) or 0
		local f = make("Folder", { Name = "PortalCompetitivo", Parent = root })
		portalPos = buildPortal(f, Vector3.new(base.X, gy, base.Z), "🏆 COMPETITIVO", rgb(255, 190, 60), "1v1 · 2v2 · 3v3 · 4v4")
	end)
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Comp")
	remote.OnServerEvent:Connect(function(player, kind, slot, aim)
		if kind == "Use" then
			onUse(player, slot, aim)
		elseif kind == "Draft" then
			-- lo que el jugador tiene marcado en el panel (aunque no toque "¡Listo!")
			local f = fighterOf[player]
			if f and f.match.phase == "Pick" and type(slot) == "table" then
				f.draft = { Weapon = slot.Weapon, Item = slot.Item, Pets = type(slot.Pets) == "table" and slot.Pets or {} }
			end
		end
	end)
	-- proyectiles (movimiento suave)
	RunService.Heartbeat:Connect(function(dt)
		for match in pairs(matches) do
			if #match.projectiles > 0 then
				stepProjectiles(match, dt)
			end
		end
	end)
	-- portales y lobby
	task.spawn(function()
		while true do
			task.wait(0.25)
			for _, p in ipairs(Players:GetPlayers()) do
				local r = charRoot(p)
				if r then
					if not state[p] and portalPos and (r.Position - portalPos).Magnitude < 6.5 then
						local res = Comp.GoToLobby(p)
						if not res.ok then
							Deps.Notify(p, res.err, "warn")
							p.Character:PivotTo(p.Character:GetPivot() + Vector3.new(6, 0, 0))
						end
					elseif state[p] == "Lobby" and lobby.exitPos and (r.Position - lobby.exitPos).Magnitude < 6.5 then
						Comp.ExitLobby(p)
					elseif state[p] == "Lobby" and r.Position.Y < C.LobbyPos.Y - 30 then
						p.Character:PivotTo(CFrame.new(lobby.spawn))
					end
				end
			end
			local ok, err = pcall(stepLobby)
			if not ok then
				warn("[Comp] lobby:", err)
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		local f = fighterOf[player]
		if f then
			f.left = true
			f.out = true
			if f.match and not f.match.ended then
				tellMatch(f.match, "CompFeed", nil, f.name .. " (se fue)", nil, C.TeamColors[f.team])
			end
		end
		fighterOf[player] = nil
		state[player] = nil
	end)
end

return Comp
