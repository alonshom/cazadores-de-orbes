--[[
	CompMaps — construye las ARENAS del modo competitivo.
	v24.1: las arenas del suelo usan TERRENO de Roblox (pasto con hojitas, arena, nieve, roca…),
	colinas redondas alrededor, lagunas de agua de verdad, caminos pintados, rocas y troncos
	redondos, detallitos (flores, hongos de luz, caramelos…) y AURORAS en el cielo.

	• 8 temas: Pradera, Desierto, Glaciar, Volcán, Cósmico, Dulces, Bosque Encantado y Celestial.
	• Todas siguen el mismo plano (justo para los dos equipos, simétrico en espejo):
	  - 2 CASTILLOS de salida (azul y rojo) en esquinas opuestas, con balcón para los eliminados.
	  - PLATAFORMA CENTRAL elevada con rampas y bandera.
	  - 2 TORRES DE VIGÍA con rampa (buenas para el arco).
	  - 2 zonas de peligro (agua / lava / hielo / chocolate) con PUENTE ELEVADO encima.
	  - COBERTURAS de bloques, muros bajos y decoración del tema.
	• El tamaño se adapta al modo: 1v1 es chica y 4v4 es grande.
	• Las de tierra están "en el suelo" (con terreno alrededor). Las del cielo (Cósmico y
	  Celestial) tienen PISO DE VIDRIO entre las islas y paredes transparentes: nadie se cae.
	Se construye una arena nueva al empezar cada partida y se borra al terminar.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)

local CompMaps = {}
local C = Config.Comp
local M = Enum.Material
local rgb = Color3.fromRGB
local WHITE = Color3.new(1, 1, 1)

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

---------------------------------------------------------------------------
-- Temas
---------------------------------------------------------------------------
-- ground: piso · dirt: tierra de los costados · path: caminos · cover/cover2: bloques
-- tower: torre de vigía · bridge: puente · hazard: zona de peligro · pads: plataformas de salto
local THEMES = {
	Pradera = {
		ground = { rgb(110, 195, 85), M.Grass }, dirt = { rgb(140, 95, 60), M.Ground }, outer = { rgb(95, 175, 75), M.Grass },
		path = { rgb(225, 205, 150), M.Sand }, cover = { rgb(160, 160, 155), M.Cobblestone }, cover2 = { rgb(120, 200, 95), M.Grass },
		tower = { rgb(215, 190, 130), M.WoodPlanks }, bridge = { rgb(200, 170, 115), M.WoodPlanks }, castleMat = M.Brick,
		hazard = { kind = "Agua", color = rgb(70, 160, 235), mat = M.Glass, transp = 0.2, slow = 0.6 },
		particles = { color = rgb(170, 255, 120), rate = 6, speed = 1 }, accent = rgb(255, 230, 90),
	},
	Desierto = {
		ground = { rgb(238, 210, 150), M.Sand }, dirt = { rgb(205, 160, 100), M.Sandstone }, outer = { rgb(232, 200, 140), M.Sand },
		path = { rgb(215, 180, 125), M.Sandstone }, cover = { rgb(210, 160, 105), M.Sandstone }, cover2 = { rgb(175, 115, 75), M.Brick },
		tower = { rgb(225, 195, 135), M.Sandstone }, bridge = { rgb(190, 140, 90), M.WoodPlanks }, castleMat = M.Sandstone,
		hazard = { kind = "Oasis", color = rgb(60, 185, 225), mat = M.Glass, transp = 0.15, slow = 0.6 },
		particles = { color = rgb(255, 230, 170), rate = 8, speed = 3 }, accent = rgb(255, 200, 60),
	},
	Glaciar = {
		ground = { rgb(238, 246, 255), M.Snow }, dirt = { rgb(165, 205, 240), M.Ice }, outer = { rgb(230, 240, 252), M.Snow },
		path = { rgb(200, 228, 250), M.Ice }, cover = { rgb(185, 222, 250), M.Ice }, cover2 = { rgb(250, 252, 255), M.Snow },
		tower = { rgb(175, 215, 245), M.Ice }, bridge = { rgb(160, 210, 245), M.Ice }, castleMat = M.Ice,
		hazard = { kind = "Agua helada", color = rgb(110, 185, 240), mat = M.Ice, transp = 0.1, slow = 0.5 },
		particles = { color = WHITE, rate = 30, speed = 2, fall = true }, accent = rgb(150, 230, 255),
	},
	Volcan = {
		ground = { rgb(62, 52, 52), M.Basalt }, dirt = { rgb(40, 32, 32), M.Basalt }, outer = { rgb(48, 40, 40), M.Basalt },
		path = { rgb(95, 85, 80), M.Slate }, cover = { rgb(75, 64, 60), M.Slate }, cover2 = { rgb(110, 60, 45), M.CrackedLava },
		tower = { rgb(38, 32, 44), M.Basalt }, bridge = { rgb(110, 100, 95), M.Slate }, castleMat = M.Basalt,
		hazard = { kind = "Lava", color = rgb(255, 100, 20), mat = M.Neon, transp = 0, dps = 22 },
		particles = { color = rgb(255, 140, 50), rate = 18, speed = 3, rise = true }, accent = rgb(255, 120, 40),
	},
	Cosmico = {
		sky = true, ground = { rgb(75, 68, 115), M.DiamondPlate }, dirt = { rgb(45, 40, 75), M.Metal },
		path = { rgb(70, 220, 255), M.Neon }, cover = { rgb(95, 95, 125), M.Metal }, cover2 = { rgb(160, 90, 255), M.Neon },
		tower = { rgb(105, 80, 165), M.Metal }, bridge = { rgb(80, 220, 255), M.ForceField }, castleMat = M.Metal,
		glass = { rgb(130, 100, 255), M.ForceField, 0.35 }, pads = true,
		particles = { color = WHITE, rate = 14, speed = 0.4 }, accent = rgb(80, 230, 255),
	},
	Dulces = {
		ground = { rgb(255, 195, 220), M.SmoothPlastic }, dirt = { rgb(125, 75, 45), M.SmoothPlastic }, outer = { rgb(250, 215, 230), M.SmoothPlastic },
		path = { rgb(245, 205, 145), M.WoodPlanks }, cover = { rgb(115, 68, 42), M.SmoothPlastic }, cover2 = { rgb(120, 220, 200), M.SmoothPlastic },
		tower = { rgb(255, 225, 130), M.SmoothPlastic }, bridge = { rgb(240, 200, 140), M.WoodPlanks }, castleMat = M.SmoothPlastic,
		hazard = { kind = "Chocolate", color = rgb(105, 58, 32), mat = M.SmoothPlastic, transp = 0, slow = 0.55 }, pads = true,
		particles = { color = rgb(255, 180, 230), rate = 10, speed = 1 }, accent = rgb(255, 120, 200),
	},
	Bosque = {
		ground = { rgb(72, 145, 72), M.Grass }, dirt = { rgb(95, 68, 45), M.Ground }, outer = { rgb(60, 125, 62), M.Grass },
		path = { rgb(135, 130, 120), M.Cobblestone }, cover = { rgb(112, 80, 50), M.Wood }, cover2 = { rgb(175, 115, 255), M.Glass },
		tower = { rgb(150, 150, 140), M.Cobblestone }, bridge = { rgb(120, 85, 55), M.Wood }, castleMat = M.Cobblestone,
		hazard = { kind = "Arroyo de cristal", color = rgb(90, 215, 255), mat = M.Glass, transp = 0.15, slow = 0.6 }, pads = true,
		particles = { color = rgb(200, 255, 130), rate = 14, speed = 0.6 }, accent = rgb(190, 130, 255),
	},
	Celestial = {
		sky = true, ground = { rgb(246, 244, 236), M.Marble }, dirt = { rgb(255, 255, 255), M.SmoothPlastic },
		path = { rgb(255, 210, 90), M.Metal }, cover = { rgb(240, 238, 228), M.Marble }, cover2 = { rgb(255, 205, 80), M.Metal },
		tower = { rgb(242, 240, 232), M.Marble }, bridge = { rgb(200, 235, 255), M.Glass }, castleMat = M.Marble,
		glass = { rgb(200, 232, 255), M.Glass, 0.6 }, pads = true,
		particles = { color = rgb(255, 240, 170), rate = 10, speed = 0.6 }, accent = rgb(255, 205, 80),
	},
}

-- TERRENO de verdad (no bloques) para las arenas en el suelo:
-- floor: piso · hill: colinas de alrededor · rock: rocas de las colinas · path: caminos
-- bank: orilla de la laguna · pool: "Water" (agua de terreno) o una parte hundida (lava/chocolate)
-- small: detallitos sin colisión que se reparten por el piso (flores, piedritas, chispas…)
local TERRAIN = {
	Pradera = { floor = M.Grass, hill = M.LeafyGrass, rock = M.Rock, path = M.Sand, bank = M.Sand, pool = "Water", small = "Flores" },
	Desierto = { floor = M.Sand, hill = M.Sandstone, rock = M.Sandstone, path = M.Pavement, bank = M.Grass, pool = "Water", small = "Piedras" },
	Glaciar = { floor = M.Snow, hill = M.Snow, rock = M.Glacier, path = M.Glacier, bank = M.Glacier, pool = "Water", small = "Nieve" },
	Volcan = { floor = M.Basalt, hill = M.Rock, rock = M.Basalt, path = M.Rock, bank = M.CrackedLava, pool = "Part", small = "Brasas" },
	Dulces = { floor = M.Salt, hill = M.Salt, rock = M.Limestone, path = M.Sandstone, bank = M.Limestone, pool = "Part", small = "Caramelos" },
	Bosque = { floor = M.LeafyGrass, hill = M.Grass, rock = M.Rock, path = M.Cobblestone, bank = M.Rock, pool = "Water", small = "Hongos" },
}
-- colores de materiales que el mundo no usa (solo las arenas): Salt = glaseado rosa, Limestone = chocolate
local function paintTerrain()
	local t = workspace.Terrain
	t:SetMaterialColor(M.Salt, rgb(255, 196, 222))
	t:SetMaterialColor(M.Limestone, rgb(120, 72, 45))
	t:SetMaterialColor(M.CrackedLava, rgb(255, 110, 40))
end

-- borra el terreno de una arena (al terminar la partida)
function CompMaps.Clear(map)
	if not map or not map.terrainBox then
		return
	end
	local b = map.terrainBox
	pcall(function()
		workspace.Terrain:FillBlock(b.cf, b.size, M.Air)
	end)
end

---------------------------------------------------------------------------
-- Construir
---------------------------------------------------------------------------
function CompMaps.Build(slotIndex, def, mode, origin, parent)
	local th = THEMES[def.Id] or THEMES.Pradera
	local L, W = mode.ArenaL or 140, mode.ArenaW or 90
	local hx, hz = L / 2, W / 2
	local O = origin
	local f = make("Folder", { Name = "Arena_" .. slotIndex .. "_" .. def.Id, Parent = parent })
	local map = {
		k = slotIndex, def = def, origin = O, folder = f, L = L, W = W,
		spawns = { {}, {} }, balcony = { {}, {} }, barriers = {}, hazards = {},
		voidY = O.Y - 30,
	}

	local function part(props)
		local class = props.Wedge and "WedgePart" or "Part"
		props.Wedge = nil
		props.Anchored = true
		props.TopSurface = Enum.SurfaceType.Smooth
		props.BottomSurface = Enum.SurfaceType.Smooth
		if props.CanQuery == nil then
			props.CanQuery = props.CanCollide ~= false
		end
		props.Parent = props.Parent or f
		return make(class, props)
	end
	local function P(u, v, y)
		return Vector3.new(O.X + u * hx, O.Y + (y or 0), O.Z + v * hz)
	end
	local function box(name, size, cf, color, mat, extra)
		local props = { Name = name, Size = size, CFrame = typeof(cf) == "Vector3" and CFrame.new(cf) or cf, Color = color, Material = mat }
		for k, v in pairs(extra or {}) do
			props[k] = v
		end
		return part(props)
	end
	-- cilindro de pie (los cilindros de Roblox van a lo largo de X)
	local function cyl(name, pos, radius, height, color, mat, extra)
		local props = { Name = name, Shape = Enum.PartType.Cylinder, Size = Vector3.new(height, radius * 2, radius * 2),
			CFrame = CFrame.new(pos) * CFrame.Angles(0, 0, math.pi / 2), Color = color, Material = mat }
		for k, v in pairs(extra or {}) do
			props[k] = v
		end
		return part(props)
	end
	-- bola; si el tamaño no es parejo, es un óvalo (malla de esfera estirada)
	local function ball(name, pos, size, color, mat, extra)
		local sz = typeof(size) == "number" and Vector3.one * size or size
		local oval = sz.X ~= sz.Y or sz.Y ~= sz.Z
		local props = { Name = name, Shape = oval and Enum.PartType.Block or Enum.PartType.Ball, Size = sz, Position = pos,
			Color = color, Material = mat }
		for k, v in pairs(extra or {}) do
			props[k] = v
		end
		local p = part(props)
		if oval then
			make("SpecialMesh", { MeshType = Enum.MeshType.Sphere, Parent = p })
		end
		return p
	end
	-- rampa (cuña) que SUBE hacia "dir", desde el suelo (baseY) hasta baseY + h
	local function ramp(name, foot, dir, width, h, len, color, mat)
		local center = foot + dir * (len / 2) + Vector3.new(0, h / 2, 0)
		-- la cuña de Roblox es alta atrás (+Z) y baja adelante (-Z)
		return part({ Name = name, Wedge = true, Size = Vector3.new(width, h, len), CFrame = CFrame.lookAt(center, center - dir), Color = color, Material = mat })
	end
	local function flag(pos, height, color)
		cyl("Asta", pos + Vector3.new(0, height / 2, 0), 0.22, height, rgb(90, 80, 70), M.Metal)
		box("Bandera", Vector3.new(0.2, 2.2, 3.4), CFrame.new(pos + Vector3.new(0, height - 1.3, 1.8)), color, M.Fabric, { CanCollide = false })
		ball("Punta", pos + Vector3.new(0, height + 0.3, 0), 0.6, rgb(255, 215, 80), M.Metal, { CanCollide = false })
	end
	local function addHazardRect(center, sx, sz, hz2)
		local h = { pos = center, hx = sx / 2, hz = sz / 2, kind = hz2.kind, dps = hz2.dps, slow = hz2.slow }
		table.insert(map.hazards, h)
		return h
	end

	local G, D = th.ground, th.dirt
	local COVER, COVER2 = th.cover, th.cover2
	local ACC = th.accent

	-----------------------------------------------------------------------
	-- Piso
	-----------------------------------------------------------------------
	-- islas opacas (para los mapas del cielo): u1, u2, v1, v2 (y su espejo)
	local ISLANDS = {
		{ -0.32, 0.32, -0.46, 0.46 }, -- centro
		{ -1, -0.5, -1, 1 }, -- franja del castillo
		{ 0, 0.64, 0.55, 1 }, -- torre
		{ -0.5, 0, 0.76, 1 }, -- muro del fondo
		{ -0.5, -0.32, -0.56, 0.06 }, -- camino al centro
	}
	if th.sky then
		local gl = th.glass
		box("Piso de vidrio", Vector3.new(L, 1, W), P(0, 0, -0.55), gl[1], gl[2], { Transparency = gl[3] })
		local seen = {}
		for _, isl in ipairs(ISLANDS) do
			for _, s in ipairs({ 1, -1 }) do
				local u1, u2 = math.min(isl[1] * s, isl[2] * s), math.max(isl[1] * s, isl[2] * s)
				local v1, v2 = math.min(isl[3] * s, isl[4] * s), math.max(isl[3] * s, isl[4] * s)
				local key = u1 .. "," .. u2 .. "," .. v1 .. "," .. v2
				if not seen[key] then
					seen[key] = true
					local sx, sz = (u2 - u1) * hx, (v2 - v1) * hz
					local c = P((u1 + u2) / 2, (v1 + v2) / 2)
					box("Isla", Vector3.new(sx, 2, sz), c - Vector3.new(0, 1, 0), G[1], G[2])
					box("Isla base", Vector3.new(sx - 2, 3, sz - 2), c - Vector3.new(0, 3.5, 0), D[1], D[2], { CanCollide = false, CanQuery = false })
					-- panza redonda de la isla flotante (roca / nube) para que no parezca un ladrillo
					local ph = math.min(sx, sz) * 0.45 + 4
					ball("Isla panza", c - Vector3.new(0, ph / 2 + 1.5, 0), Vector3.new(sx * 0.95, ph, sz * 0.95), D[1]:Lerp(Color3.new(0, 0, 0), 0.1),
						D[2], { CanCollide = false, CanQuery = false })
					box("Borde isla", Vector3.new(sx + 0.2, 0.3, sz + 0.2), c - Vector3.new(0, 0.25, 0), ACC, M.Neon,
						{ CanCollide = false, CanQuery = false })
				end
			end
		end
		-- lo de abajo: nubes o planetas
		for n = 1, 22 do
			local a = n * 2.39
			local r = 0.55 + (n % 5) * 0.18
			local pos = P(math.cos(a) * r * 1.6, math.sin(a) * r * 1.6, -40 - (n % 4) * 8)
			if def.Id == "Celestial" then
				ball("Nube", pos, Vector3.new(26, 11, 20), WHITE, M.SmoothPlastic, { Transparency = 0.15, CanCollide = false, CanQuery = false })
			elseif n <= 4 then
				ball("Planeta", pos - Vector3.new(0, 30, 0), 18 + n * 6, ({ rgb(255, 120, 90), rgb(90, 200, 255), rgb(190, 120, 255), rgb(255, 210, 90) })[n],
					M.SmoothPlastic, { CanCollide = false, CanQuery = false })
			end
		end
	else
		-- piso de TERRENO con colinas suaves alrededor (pasto con hojitas, arena, nieve…)
		local T = TERRAIN[def.Id] or TERRAIN.Pradera
		map.terrain = T
		paintTerrain()
		local terr = workspace.Terrain
		local EX = 70 -- cuánto terreno hay fuera de la arena
		-- caja que se borra al terminar: llega hasta el fondo de las colinas (antes quedaban restos flotando)
		map.terrainBox = { cf = CFrame.new(P(0, 0, -28)), size = Vector3.new(L + EX * 2 + 60, 160, W + EX * 2 + 60) }
		CompMaps.Clear(map)
		terr:FillBlock(CFrame.new(P(0, 0, -8)), Vector3.new(L + EX * 2, 16, W + EX * 2), T.floor)
		-- colinas: lomas redondas repartidas por el BORDE de un rectángulo más grande que la arena,
		-- calculadas para que nunca entren a la arena (dejan 10 studs libres junto al vidrio)
		local rng = Random.new(slotIndex * 97 + #def.Id)
		local perim = 2 * (L + W)
		local count = math.floor(perim / 16)
		for i = 1, count do
			local t = (i - 0.5) / count * perim
			local r = rng:NextNumber(13, 24)
			local reach = r * 0.87 -- radio a la altura del piso (el centro va r/2 bajo el suelo)
			local far = reach + 10 + rng:NextNumber(0, 16)
			local ex, ez = hx + far, hz + far
			local px, pz, out
			-- recorrer el perímetro del rectángulo agrandado
			local w2, h2 = 2 * ex, 2 * ez
			local tt = t / perim * (2 * (w2 + h2))
			if tt < w2 then
				px, pz, out = -ex + tt, -ez, Vector3.new(0, 0, -1)
			elseif tt < w2 + h2 then
				px, pz, out = ex, -ez + (tt - w2), Vector3.new(1, 0, 0)
			elseif tt < 2 * w2 + h2 then
				px, pz, out = ex - (tt - w2 - h2), ez, Vector3.new(0, 0, 1)
			else
				px, pz, out = -ex, ez - (tt - 2 * w2 - h2), Vector3.new(-1, 0, 0)
			end
			local pos = O + Vector3.new(px, -r * 0.5 + far * 0.1, pz)
			terr:FillBall(pos, r, T.hill)
			if i % 3 == 0 then
				terr:FillBall(pos + out * 5 + Vector3.new(0, r * 0.35, 0), r * 0.35, T.rock)
			end
		end
	end

	-----------------------------------------------------------------------
	-- Bordes: pared transparente visible + pared invisible alta
	-----------------------------------------------------------------------
	for _, w in ipairs({
		{ Vector3.new(0, 0, -hz - 0.5), Vector3.new(L + 2, 1, 1) },
		{ Vector3.new(0, 0, hz + 0.5), Vector3.new(L + 2, 1, 1) },
		{ Vector3.new(-hx - 0.5, 0, 0), Vector3.new(1, 1, W + 2) },
		{ Vector3.new(hx + 0.5, 0, 0), Vector3.new(1, 1, W + 2) },
	}) do
		local size = w[2]
		box("Vidrio borde", Vector3.new(size.X, 6, size.Z), O + w[1] + Vector3.new(0, 3, 0), th.sky and th.glass[1] or rgb(210, 235, 255), M.Glass,
			{ Transparency = 0.82, CanQuery = false })
		box("Borde", Vector3.new(size.X, 40, size.Z), O + w[1] + Vector3.new(0, 26, 0), WHITE, M.SmoothPlastic,
			{ Transparency = 1, CanQuery = false })
		-- canto de color arriba del vidrio
		box("Canto", Vector3.new(size.X, 0.4, size.Z), O + w[1] + Vector3.new(0, 6.2, 0), ACC, M.Neon, { CanCollide = false, CanQuery = false })
	end

	-----------------------------------------------------------------------
	-- Castillos de salida (azul y rojo)
	-----------------------------------------------------------------------
	local H, CD, CW = 12, 16, 24
	local function castle(side)
		local face = side == 1 and 1 or -1 -- hacia dónde mira la puerta (+X o -X)
		local cx = O.X - face * (hx - CD / 2 - 1.5)
		local cz = O.Z - face * 0.42 * hz
		local fy = O.Y
		local team = C.TeamColors[side]
		local wallC = team:Lerp(rgb(235, 235, 240), 0.22)
		local dark = wallC:Lerp(Color3.new(0, 0, 0), 0.2)
		local mat = th.castleMat or M.Brick
		box("Pared", Vector3.new(1.2, H, CW), Vector3.new(cx - face * (CD / 2 - 0.6), fy + H / 2, cz), wallC, mat)
		for _, s in ipairs({ -1, 1 }) do
			box("Pared", Vector3.new(CD, H, 1.2), Vector3.new(cx, fy + H / 2, cz + s * (CW / 2 - 0.6)), wallC, mat)
			-- torreones de la puerta
			local tp = Vector3.new(cx + face * (CD / 2 - 1.6), fy, cz + s * (CW / 2 - 1.6))
			box("Torreon", Vector3.new(3.4, H + 3, 3.4), tp + Vector3.new(0, (H + 3) / 2, 0), dark, mat)
			for _, m in ipairs({ Vector3.new(-1.1, 0, -1.1), Vector3.new(1.1, 0, -1.1), Vector3.new(-1.1, 0, 1.1), Vector3.new(1.1, 0, 1.1) }) do
				box("Almena", Vector3.new(1, 1.4, 1), tp + m + Vector3.new(0, H + 3.7, 0), dark, mat)
			end
		end
		-- dintel de la puerta
		box("Dintel", Vector3.new(1.6, 2.5, CW - 6.8), Vector3.new(cx + face * (CD / 2 - 0.8), fy + H - 1.25, cz), dark, mat)
		-- techo = balcón para los eliminados (almenas + vidrio de seguridad)
		box("Balcon", Vector3.new(CD, 1, CW), Vector3.new(cx, fy + H + 0.5, cz), wallC, mat)
		for z = -CW / 2 + 1.5, CW / 2 - 1.5, 3 do
			box("Almena", Vector3.new(1, 1.4, 1), Vector3.new(cx - face * (CD / 2 - 0.5), fy + H + 1.7, cz + z), dark, mat)
		end
		for x = -CD / 2 + 1.5, CD / 2 - 1.5, 3 do
			for _, s in ipairs({ -1, 1 }) do
				box("Almena", Vector3.new(1, 1.4, 1), Vector3.new(cx + x, fy + H + 1.7, cz + s * (CW / 2 - 0.5)), dark, mat)
			end
		end
		for _, s in ipairs({ -1, 1 }) do
			box("Vidrio", Vector3.new(CD, 5, 0.3), Vector3.new(cx, fy + H + 3.5, cz + s * (CW / 2 + 0.2)), rgb(210, 235, 255), M.Glass, { Transparency = 0.8 })
			box("Vidrio", Vector3.new(0.3, 5, CW), Vector3.new(cx + s * (CD / 2 + 0.2), fy + H + 3.5, cz), rgb(210, 235, 255), M.Glass, { Transparency = 0.8 })
		end
		flag(Vector3.new(cx - face * (CD / 2 - 1.5), fy + H + 1, cz + CW / 2 - 1.5), 9, team)
		-- piso del castillo (plano, para aparecer bien parado) y alfombra del equipo
		if not th.sky then
			-- se despeja el terreno dentro del castillo (si no, tapaba la alfombra del equipo)
			workspace.Terrain:FillBlock(CFrame.new(cx, fy + 2, cz), Vector3.new(CD - 0.4, 12, CW - 0.4), M.Air)
			box("Suelo castillo", Vector3.new(CD, 1, CW), Vector3.new(cx, fy - 0.1, cz), wallC:Lerp(rgb(120, 110, 100), 0.6), mat)
		end
		box("Piso equipo", Vector3.new(CD - 4, 0.2, CW - 6), Vector3.new(cx, fy + 0.5, cz), team, M.Fabric,
			{ CanCollide = false })
		local barrier = box("Barrera", Vector3.new(0.8, H - 2.5, CW - 6.8), Vector3.new(cx + face * (CD / 2 - 0.8), fy + (H - 2.5) / 2, cz), team,
			M.ForceField, { Transparency = 0.2 })
		map.barriers[side] = barrier
		for k, z in ipairs({ -6, 6, -2, 2, 0 }) do
			local p = Vector3.new(cx - face * (k == 5 and 5 or 2), fy + 3.5, cz + z)
			map.spawns[side][k] = CFrame.lookAt(p, p + Vector3.new(face, 0, 0))
			local b = Vector3.new(cx, fy + H + 4, cz + z)
			map.balcony[side][k] = CFrame.lookAt(b, Vector3.new(O.X, b.Y, b.Z))
		end
		return Vector3.new(cx + face * (CD / 2 + 1), fy, cz)
	end
	local door1 = castle(1)
	local door2 = castle(2)

	-----------------------------------------------------------------------
	-- Plataforma central
	-----------------------------------------------------------------------
	local S = math.clamp(L * 0.16, 18, 28)
	local CH = 3
	box("Centro", Vector3.new(S, CH, S), P(0, 0, CH / 2), COVER[1], COVER[2])
	box("Centro borde", Vector3.new(S + 0.3, 0.35, S + 0.3), P(0, 0, CH - 0.1), ACC, M.Neon, { CanCollide = false, CanQuery = false })
	for _, d in ipairs({ Vector3.xAxis, -Vector3.xAxis, Vector3.zAxis, -Vector3.zAxis }) do
		local foot = O + d * (S / 2 + 7)
		ramp("Rampa", foot, -d, 7, CH, 7, COVER[1]:Lerp(WHITE, 0.08), COVER[2])
	end
	local top = O + Vector3.new(0, CH, 0)
	-- adorno central según el tema
	local cid = def.Id
	if cid == "Desierto" then
		for i = 0, 2 do
			local s = 7 - i * 2.2
			box("Piramide", Vector3.new(s, 1.4, s), top + Vector3.new(0, 0.7 + i * 1.4, 0), rgb(225, 190, 120), M.Sandstone)
		end
		flag(top + Vector3.new(0, 4.2, 0), 7, rgb(255, 210, 60))
	elseif cid == "Glaciar" then
		for i, a in ipairs({ 0, 2.1, 4.2 }) do
			box("Pico", Vector3.new(1.8, 6 + i, 1.8), CFrame.new(top + Vector3.new(math.cos(a) * 1.4, (6 + i) / 2, math.sin(a) * 1.4)) * CFrame.Angles(0.15, a, 0.1),
				rgb(170, 220, 255), M.Ice, { Transparency = 0.15 })
		end
		flag(top + Vector3.new(2.5, 0, 2.5), 8, rgb(255, 210, 60))
	elseif cid == "Volcan" then
		cyl("Crater", top + Vector3.new(0, 0.6, 0), 4.5, 1.2, rgb(50, 40, 40), M.Basalt)
		cyl("Lava centro", top + Vector3.new(0, 1.25, 0), 3.2, 0.1, rgb(255, 110, 30), M.Neon, { CanCollide = false })
		make("PointLight", { Color = rgb(255, 120, 40), Range = 20, Brightness = 2, Parent = f:FindFirstChild("Lava centro") })
		flag(top + Vector3.new(3.5, 0, 3.5), 8, rgb(255, 210, 60))
	elseif cid == "Cosmico" then
		box("Nucleo base", Vector3.new(5, 1, 5), top + Vector3.new(0, 0.5, 0), rgb(60, 60, 90), M.Metal)
		ball("Nucleo", top + Vector3.new(0, 3.2, 0), 3.4, rgb(90, 240, 255), M.Neon, { CanCollide = false })
		for i = 1, 2 do
			box("Anillo", Vector3.new(6 + i, 0.3, 6 + i), CFrame.new(top + Vector3.new(0, 3.2, 0)) * CFrame.Angles(i * 0.6, i * 0.8, 0), rgb(255, 210, 90),
				M.Neon, { CanCollide = false, CanQuery = false, Transparency = 0.3 })
		end
		flag(top + Vector3.new(3.5, 0, 3.5), 8, rgb(255, 210, 60))
	elseif cid == "Dulces" then
		cyl("Pastel", top + Vector3.new(0, 1.2, 0), 4.2, 2.4, rgb(255, 170, 200), M.SmoothPlastic)
		cyl("Pastel", top + Vector3.new(0, 3.2, 0), 3, 1.8, rgb(255, 250, 245), M.SmoothPlastic)
		for i = 1, 5 do
			local a = i * 1.25
			cyl("Vela", top + Vector3.new(math.cos(a) * 1.8, 4.8, math.sin(a) * 1.8), 0.2, 1.4, rgb(120, 200, 255), M.SmoothPlastic)
			ball("Llama", top + Vector3.new(math.cos(a) * 1.8, 5.7, math.sin(a) * 1.8), 0.4, rgb(255, 200, 60), M.Neon, { CanCollide = false })
		end
		flag(top + Vector3.new(0, 4.1, 0), 5, rgb(255, 210, 60))
	elseif cid == "Bosque" then
		cyl("Tronco luz", top + Vector3.new(0, 3, 0), 1.2, 6, rgb(100, 75, 55), M.Wood)
		for i, c in ipairs({ rgb(170, 120, 255), rgb(120, 220, 255), rgb(255, 150, 220) }) do
			local a = i * 2.1
			ball("Copa luz", top + Vector3.new(math.cos(a) * 1.6, 6.8 + i * 0.3, math.sin(a) * 1.6), 3.4, c, M.Neon, { CanCollide = false, Transparency = 0.15 })
		end
		flag(top + Vector3.new(3.5, 0, 3.5), 7, rgb(255, 210, 60))
	elseif cid == "Celestial" then
		box("Altar", Vector3.new(5, 1.6, 5), top + Vector3.new(0, 0.8, 0), rgb(255, 205, 80), M.Metal)
		ball("Sol", top + Vector3.new(0, 4, 0), 2.6, rgb(255, 240, 150), M.Neon, { CanCollide = false })
		flag(top + Vector3.new(3.5, 0, 3.5), 8, rgb(255, 210, 60))
	else
		box("Pedestal", Vector3.new(4, 1.2, 4), top + Vector3.new(0, 0.6, 0), rgb(150, 150, 145), M.Cobblestone)
		flag(top + Vector3.new(0, 1.2, 0), 8, rgb(255, 60, 60))
	end

	-----------------------------------------------------------------------
	-- Todo lo demás va en pares simétricos (u, v) y (-u, -v)
	-----------------------------------------------------------------------
	local function both(fn)
		fn(1)
		fn(-1)
	end

	-- caminos desde cada castillo hasta la rampa del centro
	local function pathSeg(a, b)
		local d = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
		if d.Magnitude < 0.5 then
			return
		end
		local mid = (a + b) / 2
		if map.terrain then
			-- camino pintado en el terreno (mismo alto que el piso)
			workspace.Terrain:FillBlock(CFrame.lookAt(Vector3.new(mid.X, O.Y - 2, mid.Z), Vector3.new(b.X, O.Y - 2, b.Z)),
				Vector3.new(6, 4, d.Magnitude + 6), map.terrain.path)
			return
		end
		box("Camino", Vector3.new(6, 0.12, d.Magnitude + 6), CFrame.lookAt(Vector3.new(mid.X, O.Y + 0.06, mid.Z), Vector3.new(b.X, O.Y + 0.06, b.Z)),
			th.path[1], th.path[2], { CanCollide = false, CanQuery = false })
	end
	for side, door in ipairs({ door1, door2 }) do
		local face = side == 1 and 1 or -1
		local corner = Vector3.new(O.X - face * (S / 2 + 10), O.Y, door.Z)
		pathSeg(door, corner)
		pathSeg(corner, Vector3.new(corner.X, O.Y, O.Z))
		pathSeg(Vector3.new(corner.X, O.Y, O.Z), O - Vector3.new(face * (S / 2 + 7), 0, 0))
	end

	-- zonas de peligro con puente elevado
	both(function(s)
		local c = P(-0.32 * s, 0.5 * s)
		local px, pz = math.clamp(L * 0.2, 18, 32), math.clamp(W * 0.24, 16, 26)
		local hzd = th.hazard
		if hzd and not th.sky then
			local T = map.terrain
			local terr = workspace.Terrain
			-- laguna hundida: se cava el pozo y se rellena de agua de verdad (o lava / chocolate)
			-- el terreno va en cubos de 4 studs: el pozo baja 6 (para que el agua ocupe cubos enteros)
			terr:FillBlock(CFrame.new(c - Vector3.new(0, 1, 0)), Vector3.new(px, 10, pz), M.Air)
			terr:FillBlock(CFrame.new(c - Vector3.new(0, 8, 0)), Vector3.new(px, 4, pz), T.bank)
			local surf
			if T.pool == "Water" then
				terr:FillBlock(CFrame.new(c - Vector3.new(0, 3.2, 0)), Vector3.new(px, 5.6, pz), M.Water)
				-- fondo invisible: se camina con el agua a las rodillas (no se nada)
				box("Fondo laguna", Vector3.new(px, 1, pz), c - Vector3.new(0, 2.1, 0), hzd.color, M.SmoothPlastic,
					{ Transparency = 1, CanQuery = false })
				-- superficie de color (por si el agua del terreno se ve muy clara)
				surf = box(hzd.kind, Vector3.new(px, 0.2, pz), c - Vector3.new(0, 0.35, 0), hzd.color, M.Glass,
					{ Transparency = 0.45, CanCollide = false, CanQuery = false, CastShadow = false })
			else
				-- lava / chocolate: una parte gruesa que asoma justo sobre el borde del pozo
				box("Fondo laguna", Vector3.new(px, 1, pz), c - Vector3.new(0, 2.1, 0), hzd.color, M.SmoothPlastic,
					{ Transparency = 1, CanQuery = false })
				surf = box(hzd.kind, Vector3.new(px, 2, pz), c - Vector3.new(0, 0.95, 0), hzd.color, hzd.mat,
					{ Transparency = hzd.transp or 0, CanCollide = false, CanQuery = false })
			end
			-- orillas redondeadas a lo largo (no tapan las rampas del puente)
			local nb = math.floor(px / 5)
			for i = 0, nb do
				local x = -px / 2 + (i / nb) * px
				for _, sz in ipairs({ -1, 1 }) do
					terr:FillBall(c + Vector3.new(x, -1.2, sz * (pz / 2 + 0.6)), 2.6 + (i % 2) * 0.6, T.bank)
				end
			end
			for _, sx in ipairs({ -1, 1 }) do
				for _, sz in ipairs({ -1, 1 }) do
					terr:FillBall(c + Vector3.new(sx * px / 2, -1, sz * (pz / 2)), 3.2, T.bank)
				end
			end
			if hzd.dps then
				make("PointLight", { Color = hzd.color, Range = 22, Brightness = 2, Parent = surf })
				make("ParticleEmitter", { Texture = "rbxasset://textures/particles/fire_main.dds",
					Color = ColorSequence.new(rgb(255, 170, 50), rgb(255, 60, 20)), Rate = 10, Lifetime = NumberRange.new(0.6, 1.2),
					Speed = NumberRange.new(2, 4), Size = NumberSequence.new(1.6, 0), LightEmission = 0.3, EmissionDirection = Enum.NormalId.Top, Parent = surf })
			end
			addHazardRect(c, px, pz, hzd)
		end
		-- puente elevado (cruza a lo largo de X)
		local B = th.bridge
		local deckY = 3
		box("Puente", Vector3.new(px + 2, 1, 6), c + Vector3.new(0, deckY - 0.5, 0), B[1], B[2], th.sky and { Transparency = 0.1 } or nil)
		for _, rz in ipairs({ -3, 3 }) do
			box("Baranda", Vector3.new(px + 2, 1, 0.4), c + Vector3.new(0, deckY + 0.5, rz), B[1]:Lerp(Color3.new(0, 0, 0), 0.25), B[2])
		end
		for _, ex in ipairs({ -1, 1 }) do
			local foot = c + Vector3.new(ex * (px / 2 + 1 + 7), 0, 0)
			ramp("Rampa puente", foot, Vector3.new(-ex, 0, 0), 6, deckY, 7, B[1], B[2])
			for _, rz in ipairs({ -3.4, 3.4 }) do
				box("Poste", Vector3.new(0.8, deckY + 2, 0.8), c + Vector3.new(ex * (px / 2 + 1), (deckY + 2) / 2, rz), B[1]:Lerp(Color3.new(0, 0, 0), 0.3), B[2])
			end
		end
	end)

	-- torres de vigía con rampa
	both(function(s)
		local c = P(0.33 * s, 0.74 * s)
		local face = -s -- la rampa baja hacia el centro
		local T = th.tower
		local TH = 9
		box("Torre", Vector3.new(8, TH, 8), c + Vector3.new(0, TH / 2, 0), T[1], T[2])
		box("Torre piso", Vector3.new(10, 1, 10), c + Vector3.new(0, TH + 0.5, 0), T[1]:Lerp(WHITE, 0.1), T[2])
		for _, m in ipairs({ { -4.5, -4.5 }, { -4.5, 4.5 }, { 4.5, -4.5 }, { 4.5, 4.5 }, { 0, -4.5 }, { 0, 4.5 }, { -face * 4.5, 0 } }) do
			box("Almena", Vector3.new(1.2, 1.6, 1.2), c + Vector3.new(m[1], TH + 1.8, m[2]), T[1]:Lerp(Color3.new(0, 0, 0), 0.2), T[2])
		end
		for _, m in ipairs({ { -4.4, -4.4 }, { -4.4, 4.4 }, { 4.4, -4.4 }, { 4.4, 4.4 } }) do
			box("Columna", Vector3.new(0.8, 6, 0.8), c + Vector3.new(m[1], TH + 4, m[2]), T[1]:Lerp(Color3.new(0, 0, 0), 0.25), T[2])
		end
		box("Techo torre", Vector3.new(11, 0.8, 11), c + Vector3.new(0, TH + 7.4, 0), th.sky and ACC or T[1]:Lerp(Color3.new(0, 0, 0), 0.3),
			th.sky and M.Neon or T[2])
		box("Bandera torre", Vector3.new(0.2, 1.6, 2.4), c + Vector3.new(0, TH + 9, 1.2), ACC, M.Fabric, { CanCollide = false })
		cyl("Asta torre", c + Vector3.new(0, TH + 8.6, 0), 0.15, 2.4, rgb(90, 80, 70), M.Metal)
		local foot = c + Vector3.new(face * (4 + 20), 0, 0)
		ramp("Rampa torre", foot, Vector3.new(-face, 0, 0), 5, TH + 1, 20, T[1]:Lerp(WHITE, 0.08), T[2])
	end)

	-- coberturas
	local function lowWall(u, v, alongZ, len)
		local size = alongZ and Vector3.new(2, 4.5, len) or Vector3.new(len, 4.5, 2)
		box("Muro bajo", size, P(u, v, 2.25), COVER[1], COVER[2])
		box("Muro remate", size + Vector3.new(0.3, -4.1, 0.3), P(u, v, 4.6), COVER2[1], COVER2[2])
	end
	local function stack(u, v)
		local c = P(u, v)
		if not th.sky then
			-- rocas redondas (no ladrillos): 3 piedras de distinto tamaño, con musgo / nieve / brillo arriba
			local rc = COVER[1]
			local mat = COVER[2]
			ball("Roca", c + Vector3.new(-1.6, 2.2, 0), Vector3.new(6.4, 5.4, 6), rc, mat)
			ball("Roca", c + Vector3.new(2.2, 1.7, 0.8), Vector3.new(5, 4.2, 4.6), rc:Lerp(WHITE, 0.08), mat)
			ball("Roca", c + Vector3.new(-0.6, 4.8, 0.3), Vector3.new(4, 3.4, 3.8), rc:Lerp(Color3.new(0, 0, 0), 0.08), mat)
			local cap = ({ Pradera = { rgb(95, 175, 70), M.Grass }, Bosque = { rgb(80, 160, 80), M.Grass }, Glaciar = { WHITE, M.Snow },
				Volcan = { rgb(255, 110, 40), M.Neon }, Dulces = { rgb(255, 240, 245), M.SmoothPlastic },
				Desierto = { rgb(240, 215, 160), M.Sand } })[def.Id]
			if cap then
				ball("Musgo", c + Vector3.new(-0.6, 6.1, 0.3), Vector3.new(3.4, 1.2, 3.2), cap[1], cap[2], { CanCollide = false })
			end
			return
		end
		box("Bloque", Vector3.new(4, 4, 4), c + Vector3.new(-2, 2, 0), COVER[1], COVER[2])
		box("Bloque", Vector3.new(4, 4, 4), c + Vector3.new(2, 2, 0.6), COVER2[1], COVER2[2])
		box("Bloque", Vector3.new(4, 3, 4), c + Vector3.new(-1, 5.5, 0.3), COVER[1]:Lerp(WHITE, 0.1), COVER[2])
	end
	local function crate(u, v)
		local c = P(u, v)
		if not th.sky then
			-- troncos / fardos / barriles acostados (redondos) en vez de cajas
			local lc = ({ Pradera = { rgb(228, 198, 110), M.Fabric }, Desierto = { rgb(150, 100, 60), M.WoodPlanks },
				Glaciar = { rgb(175, 215, 245), M.Ice }, Volcan = { rgb(58, 48, 48), M.Basalt },
				Dulces = { rgb(255, 150, 200), M.SmoothPlastic }, Bosque = { rgb(112, 80, 50), M.Wood } })[def.Id] or COVER2
			local function log(pos, r, len, col)
				box("Tronco", Vector3.new(len, r * 2, r * 2), pos, col, lc[2], { Shape = Enum.PartType.Cylinder })
				-- tapas de otro color (anillos del tronco / crema del rollo)
				for _, e in ipairs({ -1, 1 }) do
					box("Tapa", Vector3.new(0.15, r * 1.7, r * 1.7), pos + Vector3.new(e * len / 2, 0, 0), col:Lerp(WHITE, 0.35), M.SmoothPlastic,
						{ Shape = Enum.PartType.Cylinder, CanCollide = false, CanQuery = false })
				end
			end
			log(c + Vector3.new(0, 1.8, -1.9), 1.8, 7, lc[1])
			log(c + Vector3.new(0, 1.8, 1.9), 1.8, 7, lc[1]:Lerp(Color3.new(0, 0, 0), 0.1))
			log(c + Vector3.new(0.4, 4.8, 0), 1.6, 6, lc[1]:Lerp(WHITE, 0.08))
			return
		end
		box("Caja", Vector3.new(3.6, 3.6, 3.6), c + Vector3.new(0, 1.8, 0), COVER2[1], COVER2[2])
		box("Caja", Vector3.new(2.6, 2.6, 2.6), CFrame.new(c + Vector3.new(0.4, 4.9, 0.2)) * CFrame.Angles(0, 0.5, 0), COVER[1], COVER[2])
	end
	both(function(s)
		lowWall(-0.55 * s, 0.12 * s, true, math.clamp(W * 0.22, 12, 22))
		stack(-0.18 * s, -0.47 * s)
		stack(-0.66 * s, 0.84 * s)
		lowWall(-0.14 * s, 0.9 * s, false, 10)
		crate(-0.42 * s, -0.08 * s)
		if not th.pads then
			crate(-0.56 * s, -0.7 * s)
		end
	end)

	-- plataformas de salto (te lanzan por el aire)
	if th.pads then
		both(function(s)
			local c = P(-0.56 * s, -0.7 * s)
			local look = def.Id == "Bosque" and rgb(230, 60, 80) or (def.Id == "Dulces" and rgb(255, 250, 250) or ACC)
			if def.Id == "Bosque" then
				cyl("Tallo hongo", c + Vector3.new(0, 0.6, 0), 1.6, 1.2, rgb(240, 230, 210), M.SmoothPlastic)
				cyl("Hongo saltarín", c + Vector3.new(0, 1.4, 0), 3.2, 0.6, look, M.SmoothPlastic)
			elseif def.Id == "Dulces" then
				cyl("Malvavisco", c + Vector3.new(0, 0.7, 0), 3, 1.4, look, M.SmoothPlastic)
			else
				cyl("Salto", c + Vector3.new(0, 0.3, 0), 3.2, 0.6, rgb(60, 60, 80), M.Metal)
				cyl("Salto luz", c + Vector3.new(0, 0.65, 0), 2.6, 0.12, look, M.Neon, { CanCollide = false })
			end
			local fx = box("Salto fx", Vector3.new(5, 1, 5), c + Vector3.new(0, 1.5, 0), look, M.SmoothPlastic,
				{ Transparency = 1, CanCollide = false, CanQuery = false })
			make("ParticleEmitter", { Texture = "rbxasset://textures/particles/sparkles_main.dds", Color = ColorSequence.new(look), Rate = 8,
				Lifetime = NumberRange.new(0.6, 1), Speed = NumberRange.new(6, 10), Size = NumberSequence.new(0.5, 0), LightEmission = 1,
				EmissionDirection = Enum.NormalId.Top, Parent = fx })
			table.insert(map.hazards, { pos = c, r = 3.4, jump = true, kind = "Salto" })
		end)
	end

	-----------------------------------------------------------------------
	-- Decoración del tema (también sirve de cobertura)
	-----------------------------------------------------------------------
	local function deco(pos, sc, n)
		local id = def.Id
		if id == "Pradera" then
			-- árbol redondo y "esponjoso" (copa de varias bolas) con frutitas
			cyl("Tronco", pos + Vector3.new(0, 3 * sc, 0), 0.9 * sc, 6 * sc, rgb(120, 80, 50), M.Wood)
			ball("Copa", pos + Vector3.new(0, 7.6 * sc, 0), 6.4 * sc, rgb(80, 170, 65), M.Grass)
			ball("Copa", pos + Vector3.new(1.9 * sc, 7 * sc, 0.8 * sc), 4.4 * sc, rgb(95, 185, 70), M.Grass, { CanCollide = false })
			ball("Copa", pos + Vector3.new(-1.6 * sc, 8.6 * sc, -0.9 * sc), 4.2 * sc, rgb(105, 195, 80), M.Grass, { CanCollide = false })
			for k = 1, 3 do
				local a = k * 2.1 + n
				ball("Fruta", pos + Vector3.new(math.cos(a) * 2.9 * sc, (6.6 + k * 0.5) * sc, math.sin(a) * 2.9 * sc), 0.7 * sc,
					n % 2 == 0 and rgb(255, 80, 80) or rgb(255, 200, 70), M.SmoothPlastic, { CanCollide = false })
			end
		elseif id == "Desierto" then
			if n % 2 == 0 then
				box("Cactus", Vector3.new(1.8, 7, 1.8) * sc, pos + Vector3.new(0, 3.5 * sc, 0), rgb(80, 160, 80), M.Grass)
				box("Brazo", Vector3.new(1.2, 3, 1.2) * sc, pos + Vector3.new(1.4 * sc, 4.5 * sc, 0), rgb(80, 160, 80), M.Grass)
				box("Brazo", Vector3.new(1.4, 1.2, 1.2) * sc, pos + Vector3.new(0.9 * sc, 3.2 * sc, 0), rgb(80, 160, 80), M.Grass)
			else
				box("Palmera", Vector3.new(1.2, 8, 1.2) * sc, CFrame.new(pos + Vector3.new(0, 4 * sc, 0)) * CFrame.Angles(0, 0, 0.12), rgb(150, 110, 70), M.Wood)
				for k = 0, 4 do
					box("Hoja", Vector3.new(0.4, 0.5, 4) * sc, CFrame.new(pos + Vector3.new(0.5 * sc, 8 * sc, 0)) * CFrame.Angles(0, k * 1.26, 0) * CFrame.Angles(-0.35, 0, 0)
						* CFrame.new(0, 0, -2 * sc), rgb(70, 170, 70), M.Grass, { CanCollide = false })
				end
			end
		elseif id == "Glaciar" then
			if n % 2 == 0 then
				for k = 0, 2 do
					box("Pino", Vector3.new(5 - k * 1.4, 2.2, 5 - k * 1.4) * sc, pos + Vector3.new(0, (2 + k * 2) * sc, 0), k % 2 == 0 and rgb(60, 120, 90) or WHITE,
						k % 2 == 0 and M.Grass or M.Snow)
				end
				box("Tronco", Vector3.new(1, 1.5, 1) * sc, pos + Vector3.new(0, 0.75 * sc, 0), rgb(110, 80, 55), M.Wood)
			else
				box("Pico hielo", Vector3.new(2.4, 8, 2.4) * sc, CFrame.new(pos + Vector3.new(0, 4 * sc, 0)) * CFrame.Angles(0.12, n, 0.1), rgb(170, 220, 255),
					M.Ice, { Transparency = 0.1 })
				box("Pico hielo", Vector3.new(1.6, 5, 1.6) * sc, CFrame.new(pos + Vector3.new(1.6 * sc, 2.5 * sc, 0.6 * sc)) * CFrame.Angles(0.2, n, -0.2),
					rgb(200, 235, 255), M.Ice, { Transparency = 0.1 })
			end
		elseif id == "Volcan" then
			box("Roca", Vector3.new(5, 4, 4.4) * sc, CFrame.new(pos + Vector3.new(0, 2 * sc, 0)) * CFrame.Angles(0, n * 0.7, 0), rgb(55, 45, 45), M.Basalt)
			box("Grieta", Vector3.new(5.1, 0.3, 0.5) * sc, CFrame.new(pos + Vector3.new(0, 3.2 * sc, 0)) * CFrame.Angles(0, n * 0.7, 0), rgb(255, 120, 40), M.Neon,
				{ CanCollide = false })
			box("Roca", Vector3.new(2.6, 2.6, 2.6) * sc, CFrame.new(pos + Vector3.new(1.4 * sc, 5.2 * sc, 0)) * CFrame.Angles(0.3, n, 0.2), rgb(70, 55, 50), M.Basalt)
		elseif id == "Cosmico" then
			if n % 2 == 0 then
				box("Cristal", Vector3.new(1.8, 7, 1.8) * sc, CFrame.new(pos + Vector3.new(0, 3.5 * sc, 0)) * CFrame.Angles(0.15, n, 0.15), rgb(180, 110, 255), M.Neon)
				box("Cristal", Vector3.new(1.2, 4, 1.2) * sc, CFrame.new(pos + Vector3.new(1.3 * sc, 2 * sc, 0)) * CFrame.Angles(-0.2, n, -0.25), rgb(90, 230, 255), M.Neon)
			else
				box("Contenedor", Vector3.new(4, 3.5, 6) * sc, pos + Vector3.new(0, 1.75 * sc, 0), rgb(90, 95, 120), M.DiamondPlate)
				cyl("Antena", pos + Vector3.new(0, 6 * sc, 0), 0.25 * sc, 5 * sc, rgb(200, 200, 210), M.Metal)
				ball("Luz antena", pos + Vector3.new(0, 8.7 * sc, 0), 0.8 * sc, rgb(255, 80, 80), M.Neon, { CanCollide = false })
			end
		elseif id == "Dulces" then
			if n % 2 == 0 then
				cyl("Palito", pos + Vector3.new(0, 3.5 * sc, 0), 0.35 * sc, 7 * sc, WHITE, M.SmoothPlastic)
				local cols = { rgb(255, 90, 160), rgb(120, 200, 255), rgb(255, 200, 70), rgb(140, 230, 120) }
				-- paleta redonda con espiral (anillos de 2 colores)
				for k, r in ipairs({ 2.3, 1.75, 1.2, 0.65 }) do
					box("Paleta", Vector3.new(0.8 + k * 0.08, r * 2, r * 2) * sc, CFrame.new(pos + Vector3.new(0, 8 * sc, 0)) * CFrame.Angles(0, n * 0.7, 0),
						k % 2 == 1 and cols[n % 4 + 1] or WHITE, M.SmoothPlastic, { Shape = Enum.PartType.Cylinder, CanCollide = k == 1 })
				end
			else
				for k = 0, 4 do
					box("Bastón", Vector3.new(1, 1.4, 1) * sc, pos + Vector3.new(0, (0.7 + k * 1.4) * sc, 0), k % 2 == 0 and rgb(230, 40, 60) or WHITE, M.SmoothPlastic)
				end
				ball("Algodón", pos + Vector3.new(0, 8 * sc, 0), 4.5 * sc, rgb(255, 180, 220), M.SmoothPlastic)
			end
		elseif id == "Bosque" then
			if n % 2 == 0 then
				cyl("Tallo", pos + Vector3.new(0, 2.5 * sc, 0), 0.9 * sc, 5 * sc, rgb(240, 230, 210), M.SmoothPlastic)
				cyl("Sombrero", pos + Vector3.new(0, 5.4 * sc, 0), 3.4 * sc, 1.4 * sc, n % 4 == 0 and rgb(220, 60, 80) or rgb(150, 90, 230), M.SmoothPlastic)
				ball("Punto", pos + Vector3.new(1.4 * sc, 6.1 * sc, 0.6 * sc), 0.8 * sc, WHITE, M.SmoothPlastic, { CanCollide = false })
			else
				box("Cristal", Vector3.new(1.6, 6, 1.6) * sc, CFrame.new(pos + Vector3.new(0, 3 * sc, 0)) * CFrame.Angles(0.15, n, 0.1), rgb(180, 120, 255), M.Glass,
					{ Transparency = 0.15 })
				box("Cristal", Vector3.new(1, 3.6, 1) * sc, CFrame.new(pos + Vector3.new(1.2 * sc, 1.8 * sc, 0)) * CFrame.Angles(-0.25, n, -0.2), rgb(120, 220, 255),
					M.Neon)
			end
		elseif id == "Celestial" then
			cyl("Columna", pos + Vector3.new(0, 4 * sc, 0), 1.2 * sc, 8 * sc, rgb(245, 243, 235), M.Marble)
			box("Capitel", Vector3.new(3.2, 0.8, 3.2) * sc, pos + Vector3.new(0, 8.4 * sc, 0), rgb(255, 205, 80), M.Metal)
			ball("Cristal", pos + Vector3.new(0, 9.6 * sc, 0), 1.4 * sc, rgb(140, 220, 255), M.Neon, { CanCollide = false })
		end
	end
	local DECO = { { -0.92, 0.88 }, { -0.33, 0.95 }, { 0.14, 0.95 }, { -0.95, 0.2 }, { -0.84, 0.56 } }
	local n = 0
	both(function(s)
		for _, d in ipairs(DECO) do
			n += 1
			deco(P(d[1] * s, d[2] * s), 1, n)
		end
	end)
	-- decoración grande alrededor (fuera de la arena)
	if not th.sky then
		for i = 1, 16 do
			local a = (i / 16) * math.pi * 2
			local pos = P(math.cos(a) * (1 + 30 / hx), math.sin(a) * (1 + 30 / hz))
			-- se apoya arriba de la colina que haya ahí
			local rp = RaycastParams.new()
			rp.FilterType = Enum.RaycastFilterType.Include
			rp.FilterDescendantsInstances = { workspace.Terrain }
			local hit = workspace:Raycast(Vector3.new(pos.X, O.Y + 60, pos.Z), Vector3.new(0, -90, 0), rp)
			pos = Vector3.new(pos.X, (hit and hit.Position.Y or O.Y) - 0.6, pos.Z)
			deco(pos, 2.2, i)
		end
	end

	-----------------------------------------------------------------------
	-- Detallitos por el piso (sin colisión): flores, piedritas, nieve, brasas, caramelos, hongos de luz
	-----------------------------------------------------------------------
	local function inBlocked(x, z)
		-- no adentro de los castillos, ni del centro, ni de las lagunas
		if math.abs(x) > hx - CD - 4 and math.abs(z - (x > 0 and -1 or 1) * 0.42 * hz) < CW / 2 + 2 then
			return true
		end
		if math.abs(x) < S / 2 + 9 and math.abs(z) < S / 2 + 9 then
			return true
		end
		for _, h in ipairs(map.hazards) do
			if h.hx and math.abs(O.X + x - h.pos.X) < h.hx + 2 and math.abs(O.Z + z - h.pos.Z) < h.hz + 3 then
				return true
			end
		end
		return false
	end
	local SMALL = map.terrain and map.terrain.small
	if SMALL then
		local rng2 = Random.new(slotIndex * 31 + 7)
		local count = math.floor(L * W / 260)
		local placed = 0
		for _ = 1, count * 3 do
			if placed >= count then
				break
			end
			local x, z = rng2:NextNumber(-hx + 3, hx - 3), rng2:NextNumber(-hz + 3, hz - 3)
			if not inBlocked(x, z) then
				placed += 1
				local p0 = O + Vector3.new(x, 0, z)
				local nc = { CanCollide = false, CanQuery = false, CastShadow = false }
				if SMALL == "Flores" then
					local col = ({ rgb(255, 120, 170), rgb(255, 230, 90), WHITE, rgb(170, 140, 255), rgb(255, 150, 80) })[placed % 5 + 1]
					cyl("Tallo", p0 + Vector3.new(0, 0.5, 0), 0.08, 1, rgb(70, 150, 60), M.Grass, nc)
					ball("Flor", p0 + Vector3.new(0, 1.05, 0), Vector3.new(0.7, 0.35, 0.7), col, M.SmoothPlastic, nc)
					ball("Centro", p0 + Vector3.new(0, 1.2, 0), 0.25, rgb(255, 210, 60), M.SmoothPlastic, nc)
				elseif SMALL == "Piedras" then
					ball("Piedrita", p0 + Vector3.new(0, 0.2, 0), Vector3.new(1.3, 0.7, 1), rgb(200, 160, 110), M.Sandstone, nc)
					if placed % 3 == 0 then
						ball("Arbusto", p0 + Vector3.new(1, 0.4, 0), Vector3.new(1.6, 1, 1.6), rgb(150, 150, 80), M.Grass, nc)
					end
				elseif SMALL == "Nieve" then
					ball("Montoncito", p0, Vector3.new(2.4, 1.2, 2), WHITE, M.Snow, nc)
					if placed % 3 == 0 then
						box("Cristalito", Vector3.new(0.5, 1.6, 0.5), CFrame.new(p0 + Vector3.new(0.6, 0.7, 0)) * CFrame.Angles(0.2, placed, 0.15),
							rgb(170, 225, 255), M.Ice, { CanCollide = false, CanQuery = false, Transparency = 0.2 })
					end
				elseif SMALL == "Brasas" then
					ball("Brasa", p0 + Vector3.new(0, 0.15, 0), Vector3.new(0.9, 0.5, 0.8), rgb(255, 110 + (placed % 3) * 30, 30), M.Neon, nc)
				elseif SMALL == "Caramelos" then
					local col = ({ rgb(255, 90, 150), rgb(120, 200, 255), rgb(255, 210, 70), rgb(140, 230, 120), rgb(190, 120, 255) })[placed % 5 + 1]
					ball("Caramelo", p0 + Vector3.new(0, 0.35, 0), Vector3.new(1.2, 0.7, 0.7), col, M.SmoothPlastic, nc)
				elseif SMALL == "Hongos" then
					local col = ({ rgb(120, 230, 255), rgb(190, 130, 255), rgb(140, 255, 170) })[placed % 3 + 1]
					cyl("Pie", p0 + Vector3.new(0, 0.35, 0), 0.15, 0.7, rgb(240, 235, 220), M.SmoothPlastic, nc)
					ball("Sombrerito", p0 + Vector3.new(0, 0.75, 0), Vector3.new(0.9, 0.45, 0.9), col, M.Neon, nc)
				end
			end
		end
	end

	-----------------------------------------------------------------------
	-- AURORAS sobre la arena: cintas de luz suaves que se mueven en el cielo
	-----------------------------------------------------------------------
	local AUR = ({
		Pradera = { { rgb(140, 255, 170), rgb(120, 200, 255) }, { rgb(255, 170, 220), rgb(170, 150, 255) } },
		Desierto = { { rgb(255, 200, 120), rgb(255, 140, 170) }, { rgb(255, 230, 150), rgb(255, 170, 100) } },
		Glaciar = { { rgb(80, 255, 170), rgb(90, 200, 255) }, { rgb(140, 120, 255), rgb(90, 255, 220) }, { rgb(90, 220, 255), rgb(180, 255, 200) } },
		Volcan = { { rgb(255, 120, 40), rgb(255, 60, 90) }, { rgb(255, 190, 60), rgb(255, 90, 40) } },
		Cosmico = { { rgb(150, 90, 255), rgb(80, 160, 255) }, { rgb(255, 110, 220), rgb(140, 90, 255) }, { rgb(80, 255, 230), rgb(150, 90, 255) } },
		Dulces = { { rgb(255, 140, 210), rgb(140, 220, 255) }, { rgb(255, 220, 120), rgb(255, 130, 190) } },
		Bosque = { { rgb(90, 255, 140), rgb(60, 230, 220) }, { rgb(60, 220, 255), rgb(150, 110, 255) }, { rgb(170, 255, 120), rgb(90, 255, 200) } },
		Celestial = { { rgb(255, 220, 130), rgb(255, 170, 110) }, { rgb(255, 245, 190), rgb(190, 220, 255) } },
	})[def.Id]
	if AUR then
		local holder = box("Aurora", Vector3.one, P(0, 0, 0), WHITE, M.SmoothPlastic, { Transparency = 1, CanCollide = false, CanQuery = false })
		for i, cols in ipairs(AUR) do
			local side = i % 2 == 1 and 1 or -1
			local a0 = make("Attachment", { Position = Vector3.new(-L * 0.9, 55 + i * 9, side * (W * 0.55 + i * 14)), Parent = holder })
			local a1 = make("Attachment", { Position = Vector3.new(L * 0.9, 62 + i * 6, side * (W * 0.45 + i * 10)), Parent = holder })
			make("Beam", {
				Attachment0 = a0, Attachment1 = a1, Texture = "rbxasset://textures/particles/smoke_main.dds",
				TextureMode = Enum.TextureMode.Stretch, TextureLength = 1, TextureSpeed = 0.12 + i * 0.03,
				Color = ColorSequence.new(cols[1], cols[2]),
				Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, 0.15),
					NumberSequenceKeypoint.new(0.8, 0.15), NumberSequenceKeypoint.new(1, 1) }),
				Width0 = 44 + i * 8, Width1 = 60, CurveSize0 = 40 * side, CurveSize1 = -30 * side,
				LightEmission = 1, LightInfluence = 0, Brightness = 12, Segments = 40, FaceCamera = true, Parent = holder,
			})
		end
	end

	-- partículas del ambiente (hojas, arena, nieve, chispas, estrellas…)
	local pt = th.particles
	if pt then
		local holder = box("Ambiente", Vector3.new(L, 1, W), P(0, 0, pt.fall and 30 or 10), WHITE, M.SmoothPlastic,
			{ Transparency = 1, CanCollide = false, CanQuery = false })
		make("ParticleEmitter", { Texture = "rbxasset://textures/particles/sparkles_main.dds", Color = ColorSequence.new(pt.color), Rate = pt.rate,
			Lifetime = NumberRange.new(4, 7), Speed = NumberRange.new(pt.speed * 0.5, pt.speed), Size = NumberSequence.new(pt.fall and 0.35 or 0.3),
			LightEmission = pt.fall and 0.2 or 1, EmissionDirection = pt.fall and Enum.NormalId.Bottom or (pt.rise and Enum.NormalId.Top or Enum.NormalId.Top),
			SpreadAngle = Vector2.new(30, 30), Parent = holder })
	end
	return map
end

CompMaps.Themes = THEMES
return CompMaps
