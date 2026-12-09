--[[
	BossService (v20) — JEFES DE ISLA.
	· Cada isla tiene SU jefe (forma, ataques y secuaces distintos) y es más
	  fuerte en cada isla. Aparecen solos cada 10 min en las islas con gente
	  (cayendo del cielo, ¡sorpresa!). Cada 1 hora sale el SÚPER JEFE.
	· Solo el SÚPER JEFE se ENFURECE a la mitad de la vida e INVOCA secuaces.
	· Al morir NO dan nada directo: sueltan orbes y ⭐ estrellas EN EL SUELO,
	  donde murieron (los secuaces también sueltan orbes).
	· Las ⭐ solo las recogen jugadores de esa isla (o 1 más adelante), así
	  nadie farmea jefes fáciles de islas viejas.
	El cliente (BossFX) anima brazos/alas/anillos y muestra la barra de vida.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Util = require(ReplicatedStorage.Shared.Util)

local Boss = {}
local Deps
local M = Enum.Material
local B = Config.Boss
local rng = Random.new()

local Folder -- workspace.Jefes (solo modelos de jefes y secuaces)
local FxFolder -- workspace.JefesEfectos (círculos, rocas, pilares…)
local actives = {} -- [zone] = boss
local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end
local function now()
	return workspace:GetServerTimeNow()
end

---------------------------------------------------------------------------
-- RIG: una "raíz" invisible anclada + piezas soldadas (el cliente las anima)
---------------------------------------------------------------------------
local function newRig(name, hit, s, ride)
	local model = Instance.new("Model")
	model.Name = name
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Shape = Enum.PartType.Ball
	root.Size = Vector3.one * hit * s
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.CanQuery = false
	root.CanTouch = false
	root.CastShadow = false
	root.Parent = model
	model.PrimaryPart = root
	local rig = { model = model, root = root, s = s, ride = ride * s, hit = hit * s }
	-- props.Size en studs "normales" (se multiplica por la escala); cf = posición relativa al centro
	function rig.add(props, cf, anim, pivot, extra)
		local p = Instance.new("Part")
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Material = M.SmoothPlastic
		local size = props.Size * s
		local oval = props.Shape == Enum.PartType.Ball and (size.X ~= size.Y or size.Y ~= size.Z)
		if props.Shape and not oval then
			p.Shape = props.Shape
		end
		for k, v in pairs(props) do
			if k ~= "Shape" and k ~= "Size" then
				p[k] = v
			end
		end
		p.Size = size
		if oval then
			-- las esferas de Roblox siempre son redondas: para un óvalo, bloque + malla esférica
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = p
		end
		p.Anchored = false
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Massless = true
		local off = CFrame.new(cf.Position * s) * cf.Rotation
		p.CFrame = root.CFrame * off
		local w = Instance.new("Weld")
		w.Part0 = root
		w.Part1 = p
		w.C0 = off
		if anim then
			w:SetAttribute("Anim", anim)
			w:SetAttribute("Pivot", (pivot or cf.Position) * s)
			for k, v in pairs(extra or {}) do
				w:SetAttribute(k, v)
			end
		end
		w.Parent = p
		p.Parent = model
		return p
	end
	return rig
end

local V = Vector3.new
local CF = CFrame.new
local ANG = CFrame.Angles
local BALL, CYL = Enum.PartType.Ball, Enum.PartType.Cylinder
local UP = ANG(0, 0, math.pi / 2) -- cilindro de pie (eje Y)

local function eyes(rig, y, z, x, size, color)
	for _, side in ipairs({ -1, 1 }) do
		rig.add({ Shape = BALL, Size = Vector3.one * size, Color = color, Material = M.Neon }, CF(side * x, y, z))
	end
end

---------------------------------------------------------------------------
-- LOS 8 JEFES
---------------------------------------------------------------------------
local BUILD = {}

-- 1. Gólem de Musgo: gigante de piedra con musgo, flor en la cabeza y puños enormes
function BUILD.Golem(rig, def)
	local stone, dark, moss, glow = def.Color, rgb(85, 90, 88), rgb(80, 170, 70), def.Accent
	local a = rig.add
	a({ Size = V(10, 9, 7), Color = stone, Material = M.Slate }, CF(0, 0, 0))
	a({ Size = V(10.6, 1.6, 7.6), Color = moss, Material = M.Grass }, CF(0, 4.6, 0))
	a({ Size = V(4, 3, 0.6), Color = glow, Material = M.Neon, Transparency = 0.15 }, CF(0, 0.5, -3.55)) -- runa del pecho
	a({ Size = V(5.2, 4.4, 4.8), Color = stone, Material = M.Slate }, CF(0, 7.4, -0.6), "Bob", nil, { Amp = 0.3, Speed = 2 })
	a({ Size = V(5.6, 1, 5.2), Color = moss, Material = M.Grass }, CF(0, 9.8, -0.6))
	eyes(rig, 7.8, -3.05, 1.3, 1.1, glow)
	a({ Size = V(4.6, 0.8, 0.6), Color = dark }, CF(0, 8.9, -3.1))
	-- flor
	a({ Size = V(0.4, 2, 0.4), Color = rgb(70, 150, 60) }, CF(1.4, 11.2, -0.4))
	for k = 0, 4 do
		local ang = k / 5 * math.pi * 2
		a({ Shape = BALL, Size = Vector3.one * 1.1, Color = rgb(255, 130, 190) }, CF(1.4 + math.cos(ang) * 0.8, 12.3, -0.4 + math.sin(ang) * 0.8))
	end
	a({ Shape = BALL, Size = Vector3.one * 0.9, Color = rgb(255, 230, 90), Material = M.Neon }, CF(1.4, 12.4, -0.4))
	for _, side in ipairs({ -1, 1 }) do
		local sh = V(side * 6.2, 3, 0)
		a({ Size = V(3.6, 8, 3.6), Color = stone, Material = M.Slate }, CF(side * 7, -1, 0), "Swing", sh, { Side = side })
		a({ Size = V(4.8, 4.4, 4.8), Color = dark, Material = M.Slate }, CF(side * 7.2, -6.2, -0.4), "Swing", sh, { Side = side })
		a({ Size = V(3.8, 1.2, 3.8), Color = moss, Material = M.Grass }, CF(side * 7, 3.4, 0), "Swing", sh, { Side = side })
		a({ Size = V(1, 1.6, 1), Color = glow, Material = M.Neon }, CF(side * 7, 4.6, 0.6) * ANG(0, 0, side * 0.3), "Swing", sh, { Side = side })
		a({ Size = V(3.6, 5, 3.6), Color = dark, Material = M.Slate }, CF(side * 2.6, -7, 0), "Step", V(side * 2.6, -4.5, 0), { Side = side })
	end
end

-- 2. Escorpión Faraón: tenazas, cola con aguijón brillante y tocado de faraón
function BUILD.Scorpion(rig, def)
	local gold, dark, blue = def.Color, rgb(160, 110, 40), def.Accent
	local a = rig.add
	a({ Size = V(8, 3.6, 10), Color = gold, Material = M.Metal }, CF(0, 0, 0))
	for k = -1, 1 do
		a({ Size = V(8.4, 0.5, 1), Color = dark, Material = M.Metal }, CF(0, 1.85, k * 3))
	end
	a({ Size = V(6, 3.2, 4), Color = gold, Material = M.Metal }, CF(0, 0.4, -6.6))
	-- tocado de faraón a rayas
	for k = 0, 3 do
		a({ Size = V(6.6 - k * 0.6, 0.7, 4.4), Color = k % 2 == 0 and blue or rgb(255, 210, 80), Material = M.Metal }, CF(0, 2.3 + k * 0.7, -6.4))
	end
	a({ Shape = BALL, Size = Vector3.one * 1.2, Color = rgb(255, 60, 60), Material = M.Neon }, CF(0, 5.4, -6.6))
	eyes(rig, 0.9, -8.65, 1.5, 1, rgb(255, 70, 50))
	for _, side in ipairs({ -1, 1 }) do
		local sh = V(side * 3.5, 0, -6)
		a({ Size = V(1.8, 1.8, 6), Color = gold, Material = M.Metal }, CF(side * 5, 0, -8.4) * ANG(0, -side * 0.35, 0), "Swing", sh, { Side = side, Axis = "Y" })
		a({ Size = V(2.6, 2.2, 3.4), Color = dark, Material = M.Metal }, CF(side * 6.4, 0, -12), "Swing", sh, { Side = side, Axis = "Y" })
		a({ Size = V(1, 1.4, 3.6), Color = gold, Material = M.Metal }, CF(side * 5.2, 0, -13.8), "Swing", sh, { Side = side, Axis = "Y" })
		a({ Size = V(1, 1.4, 3.6), Color = gold, Material = M.Metal }, CF(side * 7.6, 0, -13.8), "Swing", sh, { Side = side, Axis = "Y" })
		for k = -1, 1 do
			a({ Size = V(5, 0.8, 0.8), Color = dark, Material = M.Metal }, CF(side * 5.8, -1.4, k * 3) * ANG(0, 0, side * -0.45),
				"Step", V(side * 4, -0.5, k * 3), { Side = side * (k == 0 and -1 or 1) })
		end
	end
	-- cola que se arquea sobre el cuerpo
	local tail = { CF(0, 1.4, 6.2), CF(0, 3.8, 8.6) * ANG(0.6, 0, 0), CF(0, 7, 9.4) * ANG(1.3, 0, 0), CF(0, 9.8, 8) * ANG(2.2, 0, 0) }
	for k, cf in ipairs(tail) do
		a({ Size = V(2.8 - k * 0.3, 2.4, 3), Color = k % 2 == 0 and dark or gold, Material = M.Metal }, cf, "Sway", V(0, 1.4, 5), { Amp = 0.12 })
	end
	a({ Size = V(1.2, 1.2, 3.2), Color = blue, Material = M.Neon }, CF(0, 10.6, 5.6) * ANG(-0.5, 0, 0), "Sway", V(0, 1.4, 5), { Amp = 0.12 })
end

-- 3. Yeti Glacial: bola de pelo blanca, cuernos de hielo y cristales en la espalda
function BUILD.Yeti(rig, def)
	local fur, ice, face = def.Color, def.Accent, rgb(150, 175, 200)
	local a = rig.add
	a({ Shape = BALL, Size = Vector3.one * 12, Color = fur, Material = M.Sand }, CF(0, 0, 0))
	a({ Shape = BALL, Size = Vector3.one * 8.6, Color = fur, Material = M.Sand }, CF(0, 6.6, -0.6), "Bob", nil, { Amp = 0.25, Speed = 2.2 })
	a({ Shape = BALL, Size = V(5.4, 4.4, 2), Color = face, Material = M.SmoothPlastic }, CF(0, 6.2, -4.3))
	eyes(rig, 7, -5.15, 1.3, 1.1, ice)
	a({ Size = V(3, 0.6, 0.6), Color = rgb(60, 70, 90) }, CF(0, 5.1, -5.2))
	for _, side in ipairs({ -1, 1 }) do
		a({ Size = V(1.2, 4.2, 1.2), Color = ice, Material = M.Ice, Transparency = 0.1 }, CF(side * 3.4, 11.2, -0.6) * ANG(0, 0, -side * 0.55))
		a({ Size = V(0.9, 2.2, 0.9), Color = rgb(230, 250, 255), Material = M.Ice }, CF(side * 4.9, 13, -0.6) * ANG(0, 0, -side * 1.1))
		local sh = V(side * 5, 3, 0)
		a({ Shape = BALL, Size = V(4.4, 9, 4.4), Color = fur, Material = M.Sand }, CF(side * 7, -0.6, -0.4), "Swing", sh, { Side = side })
		a({ Shape = BALL, Size = Vector3.one * 4.6, Color = face }, CF(side * 7.4, -5, -1), "Swing", sh, { Side = side })
		a({ Shape = BALL, Size = V(4.6, 3, 5.6), Color = face }, CF(side * 3, -6.6, -0.8), "Step", V(side * 3, -5, 0), { Side = side })
	end
	-- cristales en la espalda
	for k = 0, 4 do
		local x = (k - 2) * 2.2
		a({ Size = V(1.4, 3.4 + (2 - math.abs(k - 2)) * 1.2, 1.4), Color = ice, Material = M.Neon, Transparency = 0.2 },
			CF(x, 4 + (2 - math.abs(k - 2)) * 0.6, 5) * ANG(0.5, 0, x * -0.08))
	end
end

-- 4. Dragón de Magma: cuerpo de roca con grietas de lava, alas, cuernos y cola
function BUILD.Dragon(rig, def)
	local rock, lava = def.Color, def.Accent
	local a = rig.add
	a({ Size = V(7, 6, 12), Color = rock, Material = M.Basalt }, CF(0, 0, 0))
	for k = -1, 1 do
		a({ Size = V(7.2, 0.4, 0.5), Color = lava, Material = M.Neon }, CF(0, 0.6 + k * 1.4, k * 3.5 - 1) * ANG(0, 0.3 * k, 0))
	end
	a({ Size = V(3.6, 3.6, 6), Color = rock, Material = M.Basalt }, CF(0, 3.6, -7.2) * ANG(0.6, 0, 0), "Bob", nil, { Amp = 0.2, Speed = 2 })
	a({ Size = V(4.6, 3.6, 5.6), Color = rock, Material = M.Basalt }, CF(0, 6.6, -10.4), "Bob", nil, { Amp = 0.35, Speed = 2 })
	a({ Size = V(3.8, 1.4, 4), Color = rock, Material = M.Basalt }, CF(0, 4.6, -11), "Bob", nil, { Amp = 0.45, Speed = 2 })
	a({ Size = V(3.4, 0.4, 3.6), Color = lava, Material = M.Neon }, CF(0, 5.4, -11.1), "Bob", nil, { Amp = 0.4, Speed = 2 })
	for _, side in ipairs({ -1, 1 }) do
		a({ Shape = BALL, Size = Vector3.one * 1.1, Color = lava, Material = M.Neon }, CF(side * 1.5, 7.4, -13.1), "Bob", nil, { Amp = 0.35, Speed = 2 })
		a({ Size = V(0.9, 3.4, 0.9), Color = rgb(240, 225, 200), Material = M.Marble }, CF(side * 1.6, 9.2, -9) * ANG(-0.6, 0, -side * 0.3), "Bob", nil, { Amp = 0.35, Speed = 2 })
		-- alas (hueso + membrana)
		local sh = V(side * 3.4, 2.6, -1)
		a({ Size = V(10, 0.8, 0.8), Color = rock, Material = M.Basalt }, CF(side * 8, 5, -1) * ANG(0, 0, side * 0.35), "Flap", sh, { Side = side })
		a({ Size = V(9.6, 0.3, 7), Color = lava:Lerp(rgb(80, 20, 10), 0.5), Material = M.Neon, Transparency = 0.25 },
			CF(side * 7.8, 4.2, 2.4) * ANG(0, 0, side * 0.35), "Flap", sh, { Side = side })
		a({ Size = V(2.4, 4.6, 2.6), Color = rock, Material = M.Basalt }, CF(side * 2.8, -4, -3.4), "Step", V(side * 2.8, -2.5, -3.4), { Side = side })
		a({ Size = V(2.4, 4.6, 2.6), Color = rock, Material = M.Basalt }, CF(side * 2.8, -4, 3.4), "Step", V(side * 2.8, -2.5, 3.4), { Side = -side })
	end
	for k = 1, 4 do
		a({ Size = V(3.4 - k * 0.6, 2.6 - k * 0.4, 3), Color = k % 2 == 0 and rock or lava:Lerp(rock, 0.6), Material = M.Basalt },
			CF(0, -0.4 - k * 0.3, 6 + k * 2.6), "Sway", V(0, 0, 6), { Amp = 0.2, Axis = "Y" })
	end
	-- espinas
	for k = 0, 3 do
		a({ Size = V(0.6, 1.8, 1.4), Color = lava, Material = M.Neon }, CF(0, 3.6, -3 + k * 2.6))
	end
end

-- 5. Ojo del Vacío: ojo gigante flotante con anillos y planetitas girando
function BUILD.Eye(rig, def)
	local body, glow = def.Color, def.Accent
	local a = rig.add
	a({ Shape = BALL, Size = Vector3.one * 11, Color = body, Material = M.SmoothPlastic }, CF(0, 0, 0))
	a({ Shape = BALL, Size = Vector3.one * 9, Color = rgb(245, 240, 255) }, CF(0, 0, -1.6))
	a({ Shape = BALL, Size = Vector3.one * 5, Color = glow, Material = M.Neon }, CF(0, 0, -3.3))
	a({ Shape = BALL, Size = Vector3.one * 2.4, Color = rgb(10, 5, 20) }, CF(0, 0, -5.1))
	a({ Size = V(11.4, 1, 3), Color = body }, CF(0, 3.6, -2.6) * ANG(-0.5, 0, 0))
	a({ Size = V(11.4, 1, 3), Color = body }, CF(0, -3.6, -2.6) * ANG(0.5, 0, 0))
	a({ Shape = CYL, Size = V(0.4, 18, 18), Color = glow, Material = M.Neon, Transparency = 0.45 }, CF(0, 0, 0) * ANG(0.4, 0, math.pi / 2),
		"Spin", V(0, 0, 0), { Speed = 0.8 })
	a({ Shape = CYL, Size = V(0.3, 22, 22), Color = rgb(120, 200, 255), Material = M.ForceField, Transparency = 0.2 },
		CF(0, 0, 0) * ANG(-0.5, 0.6, math.pi / 2), "Spin", V(0, 0, 0), { Speed = -0.5 })
	local planets = { rgb(255, 150, 80), rgb(110, 220, 255), rgb(255, 110, 200) }
	for k, col in ipairs(planets) do
		local ang = k / #planets * math.pi * 2
		a({ Shape = BALL, Size = Vector3.one * (1.6 + k * 0.4), Color = col, Material = M.Neon }, CF(math.cos(ang) * 11, math.sin(ang) * 2, math.sin(ang) * 11),
			"Spin", V(0, 0, 0), { Speed = 1.2 })
	end
	-- tentáculos
	for k = 0, 4 do
		local ang = k / 5 * math.pi * 2
		for j = 1, 3 do
			a({ Shape = BALL, Size = Vector3.one * (2.2 - j * 0.45), Color = j == 3 and glow or body, Material = j == 3 and M.Neon or M.SmoothPlastic },
				CF(math.cos(ang) * (3 + j * 0.6), -5 - j * 1.8, math.sin(ang) * (3 + j * 0.6)), "Sway", V(0, -4, 0), { Amp = 0.25, Phase = k })
		end
	end
end

-- 6. Ent Ancestral: árbol viviente con cara brillante, copa con frutos y raíces por piernas
function BUILD.Ent(rig, def)
	local bark, leaf, glow = def.Color, rgb(70, 160, 75), def.Accent
	local a = rig.add
	a({ Size = V(7, 13, 7), Color = bark, Material = M.Wood }, CF(0, 0, 0))
	a({ Size = V(7.4, 1.2, 7.4), Color = bark:Lerp(rgb(0, 0, 0), 0.25), Material = M.Wood }, CF(0, -3, 0))
	eyes(rig, 3.4, -3.55, 1.6, 1.3, glow)
	a({ Size = V(3, 1.2, 0.5), Color = rgb(40, 25, 15) }, CF(0, 0.8, -3.55))
	a({ Size = V(1.4, 0.4, 0.4), Color = glow, Material = M.Neon }, CF(0, 0.8, -3.75))
	local canopy = { { V(0, 9.5, 0), 11 }, { V(-4, 8, 1), 7.5 }, { V(4.2, 8.4, -0.5), 7.5 }, { V(0.5, 12.5, 1.5), 7 } }
	for k, c in ipairs(canopy) do
		a({ Shape = BALL, Size = Vector3.one * c[2], Color = k % 2 == 0 and leaf:Lerp(glow, 0.15) or leaf, Material = M.Grass }, CF(c[1]),
			"Sway", V(0, 5, 0), { Amp = 0.05 })
	end
	for k = 0, 5 do
		local ang = k / 6 * math.pi * 2
		a({ Shape = BALL, Size = Vector3.one * 1.2, Color = k % 2 == 0 and rgb(255, 120, 200) or glow, Material = M.Neon },
			CF(math.cos(ang) * 5.4, 9 + (k % 3), math.sin(ang) * 5.4), "Sway", V(0, 5, 0), { Amp = 0.05 })
	end
	for _, side in ipairs({ -1, 1 }) do
		local sh = V(side * 3.5, 3, 0)
		a({ Size = V(8, 1.6, 1.6), Color = bark, Material = M.Wood }, CF(side * 6.8, 1.8, 0) * ANG(0, 0, side * -0.5), "Swing", sh, { Side = side })
		a({ Size = V(1.2, 3.6, 1.2), Color = bark, Material = M.Wood }, CF(side * 10, -1.2, -0.4) * ANG(0, 0, side * 0.3), "Swing", sh, { Side = side })
		a({ Shape = BALL, Size = Vector3.one * 3, Color = leaf, Material = M.Grass }, CF(side * 10.4, 4.6, 0), "Swing", sh, { Side = side })
		a({ Size = V(2.2, 4, 2.2), Color = bark, Material = M.Wood }, CF(side * 2.2, -8, 0), "Step", V(side * 2.2, -6, 0), { Side = side })
		a({ Size = V(4.4, 1, 1.2), Color = bark, Material = M.Wood }, CF(side * 3.6, -9.6, -1) * ANG(0, side * 0.6, 0), "Step", V(side * 2.2, -6, 0), { Side = side })
	end
end

-- 7. Rey Gomoso: osito de gomita gigante translúcido con corona
function BUILD.Gummy(rig, def)
	local body, crown = def.Color, def.Accent
	local a = rig.add
	local g = { Material = M.Glass, Transparency = 0.2 }
	local function gummy(size, cf, anim, pivot, extra, color)
		return a({ Shape = BALL, Size = size, Color = color or body, Material = g.Material, Transparency = g.Transparency }, cf, anim, pivot, extra)
	end
	gummy(V(10, 11, 9), CF(0, 0, 0))
	gummy(V(6.4, 4.4, 1), CF(0, -0.6, -4.3), nil, nil, nil, body:Lerp(rgb(255, 255, 255), 0.35))
	gummy(Vector3.one * 8, CF(0, 8, 0), "Bob", nil, { Amp = 0.4, Speed = 3 })
	gummy(Vector3.one * 3.4, CF(0, 7, -3.8), "Bob", nil, { Amp = 0.4, Speed = 3 }, body:Lerp(rgb(255, 255, 255), 0.35))
	a({ Shape = BALL, Size = Vector3.one * 1.2, Color = rgb(60, 20, 30) }, CF(0, 7.6, -5.4), "Bob", nil, { Amp = 0.4, Speed = 3 })
	for _, side in ipairs({ -1, 1 }) do
		a({ Shape = BALL, Size = Vector3.one * 1.3, Color = rgb(30, 15, 25) }, CF(side * 1.6, 9.4, -3.6), "Bob", nil, { Amp = 0.4, Speed = 3 })
		gummy(Vector3.one * 3, CF(side * 3.2, 11.6, 0), "Bob", nil, { Amp = 0.4, Speed = 3 })
		gummy(V(3.4, 6.4, 3.4), CF(side * 6, 1, -1) * ANG(0, 0, side * 0.5), "Swing", V(side * 4, 3, 0), { Side = side })
		gummy(V(4, 5, 4.4), CF(side * 3, -6.4, 0), "Step", V(side * 3, -4, 0), { Side = side })
	end
	-- corona dorada con gemas
	a({ Shape = CYL, Size = V(1.4, 6, 6), Color = crown, Material = M.Metal }, CF(0, 12, 0) * UP)
	for k = 0, 5 do
		local ang = k / 6 * math.pi * 2
		a({ Size = V(1, 2, 1), Color = crown, Material = M.Metal }, CF(math.cos(ang) * 2.6, 13.4, math.sin(ang) * 2.6))
		a({ Shape = BALL, Size = Vector3.one * 0.8, Color = k % 2 == 0 and rgb(90, 220, 255) or rgb(255, 90, 160), Material = M.Neon },
			CF(math.cos(ang) * 2.6, 14.6, math.sin(ang) * 2.6))
	end
end

-- 8. Serafín Dorado: caballero celestial flotante con alas, aureola y espada de luz
function BUILD.Seraph(rig, def)
	local gold, white, light = def.Color, rgb(250, 250, 255), def.Accent
	local a = rig.add
	a({ Size = V(6, 6.6, 4), Color = gold, Material = M.Metal }, CF(0, 1, 0))
	a({ Size = V(2, 2.4, 0.4), Color = light, Material = M.Neon }, CF(0, 1.6, -2.1))
	for k = 1, 3 do
		a({ Size = V(6.4 - k * 1.2, 2.2, 4.4 - k * 0.8), Color = k % 2 == 0 and gold or white, Material = k % 2 == 0 and M.Metal or M.SmoothPlastic },
			CF(0, -2.6 - k * 2, 0), "Sway", V(0, -2, 0), { Amp = 0.08 })
	end
	a({ Size = V(4, 4, 4), Color = white, Material = M.Metal }, CF(0, 6.4, 0), "Bob", nil, { Amp = 0.2, Speed = 1.5 })
	a({ Size = V(3.2, 0.6, 0.4), Color = light, Material = M.Neon }, CF(0, 6.6, -2.05), "Bob", nil, { Amp = 0.2, Speed = 1.5 })
	a({ Size = V(0.6, 2.4, 3), Color = gold, Material = M.Metal }, CF(0, 9, 0.2), "Bob", nil, { Amp = 0.2, Speed = 1.5 })
	a({ Shape = CYL, Size = V(0.4, 6.4, 6.4), Color = light, Material = M.Neon }, CF(0, 11, 0) * UP, "Spin", V(0, 11, 0), { Speed = 1 })
	for _, side in ipairs({ -1, 1 }) do
		a({ Size = V(2.6, 2, 3), Color = gold, Material = M.Metal }, CF(side * 4.2, 3.8, 0))
		-- 2 pares de alas de plumas
		for pair = 0, 1 do
			local sh = V(side * 2.4, 3 - pair * 2.4, 2)
			for f = 0, 3 do
				a({ Size = V(7 - f * 1.2, 1, 1.6), Color = f % 2 == 0 and white or light, Material = M.Neon, Transparency = 0.1 },
					CF(side * (5.4 + (3 - f) * 0.4), 4.4 - pair * 3 - f * 1.1, 2.6) * ANG(0, 0, side * (0.55 - f * 0.25 - pair * 0.3)),
					"Flap", sh, { Side = side, Amp = 0.25 })
			end
		end
	end
	-- espada de luz en la mano derecha
	local sh = V(4.2, 3.6, 0)
	a({ Size = V(1.6, 4.6, 1.6), Color = gold, Material = M.Metal }, CF(4.6, 0.6, -0.6), "Swing", sh, { Side = 1 })
	a({ Size = V(0.8, 1, 3.4), Color = gold, Material = M.Metal }, CF(4.8, -1.6, -1.4), "Swing", sh, { Side = 1 })
	a({ Size = V(0.6, 0.9, 10), Color = light, Material = M.Neon }, CF(4.8, -1.6, -7.2), "Swing", sh, { Side = 1 })
end

---------------------------------------------------------------------------
-- SECUACES (chiquitos y rápidos)
---------------------------------------------------------------------------
local MINION = {}
function MINION.Mushroom(rig)
	local a = rig.add
	a({ Size = V(2, 2.4, 2), Color = rgb(245, 235, 215) }, CF(0, -0.6, 0))
	a({ Shape = BALL, Size = V(4.4, 2.8, 4.4), Color = rgb(230, 50, 60) }, CF(0, 1.4, 0), "Bob", nil, { Amp = 0.15, Speed = 6 })
	for k = 0, 4 do
		local ang = k / 5 * math.pi * 2
		a({ Shape = BALL, Size = Vector3.one * 0.7, Color = rgb(255, 255, 255) }, CF(math.cos(ang) * 1.5, 2.3, math.sin(ang) * 1.5), "Bob", nil, { Amp = 0.15, Speed = 6 })
	end
	eyes(rig, -0.2, -1.05, 0.5, 0.45, rgb(30, 30, 30))
end
function MINION.Beetle(rig)
	local a = rig.add
	a({ Shape = BALL, Size = V(3.4, 2, 4), Color = rgb(240, 190, 60), Material = M.Metal }, CF(0, 0, 0))
	a({ Size = V(0.2, 0.3, 3.6), Color = rgb(150, 100, 30) }, CF(0, 1, 0.2))
	a({ Shape = BALL, Size = Vector3.one * 1.6, Color = rgb(60, 140, 255), Material = M.Metal }, CF(0, 0, -2.2))
	a({ Size = V(0.3, 0.3, 1.6), Color = rgb(60, 40, 20) }, CF(0, 0.9, -2.8) * ANG(0.6, 0, 0))
	for _, side in ipairs({ -1, 1 }) do
		a({ Size = V(1.6, 0.3, 0.3), Color = rgb(60, 40, 20) }, CF(side * 1.8, -0.6, 0), "Step", V(side, -0.3, 0), { Side = side })
	end
end
function MINION.Penguin(rig)
	local a = rig.add
	a({ Shape = BALL, Size = V(3, 3.8, 3), Color = rgb(35, 40, 55) }, CF(0, 0, 0))
	a({ Shape = BALL, Size = V(2.2, 3, 1), Color = rgb(250, 250, 255) }, CF(0, -0.2, -1.2))
	a({ Size = V(0.8, 0.5, 1), Color = rgb(255, 160, 40) }, CF(0, 0.9, -1.8))
	eyes(rig, 1.3, -1.35, 0.55, 0.45, rgb(120, 220, 255))
	a({ Shape = CYL, Size = V(0.5, 1.4, 1.4), Color = rgb(150, 220, 255), Material = M.Ice }, CF(0, 2, 0) * UP)
	for _, side in ipairs({ -1, 1 }) do
		a({ Size = V(0.4, 2, 1), Color = rgb(35, 40, 55) }, CF(side * 1.6, 0, 0), "Flap", V(side * 1.4, 0.8, 0), { Side = side })
	end
end
function MINION.Imp(rig)
	local a = rig.add
	a({ Shape = BALL, Size = Vector3.one * 3, Color = rgb(200, 40, 25) }, CF(0, 0, 0))
	eyes(rig, 0.4, -1.3, 0.6, 0.6, rgb(255, 220, 60))
	for _, side in ipairs({ -1, 1 }) do
		a({ Size = V(0.4, 1.4, 0.4), Color = rgb(40, 20, 20) }, CF(side * 0.9, 1.8, 0) * ANG(0, 0, -side * 0.4))
		a({ Size = V(2, 0.2, 1.4), Color = rgb(255, 120, 20), Material = M.Neon, Transparency = 0.2 }, CF(side * 1.9, 0.6, 0.8), "Flap", V(side * 1.2, 0.6, 0.8), { Side = side, Speed = 14 })
	end
end
function MINION.Ufo(rig)
	local a = rig.add
	a({ Shape = CYL, Size = V(1.3, 7.4, 7.4), Color = rgb(170, 175, 190), Material = M.Metal }, CF(0, 0, 0) * UP, "Spin", V(0, 0, 0), { Speed = 3 })
	a({ Shape = BALL, Size = V(3.8, 2.8, 3.8), Color = rgb(150, 255, 200), Material = M.Glass, Transparency = 0.3 }, CF(0, 1.1, 0))
	a({ Shape = BALL, Size = Vector3.one * 1.8, Color = rgb(110, 230, 110) }, CF(0, 1.1, 0))
	eyes(rig, 1.3, -0.85, 0.4, 0.45, rgb(20, 20, 20))
	for k = 0, 7 do
		local ang = k / 8 * math.pi * 2
		a({ Shape = BALL, Size = Vector3.one * 0.8, Color = k % 2 == 0 and rgb(255, 80, 200) or rgb(80, 240, 255), Material = M.Neon },
			CF(math.cos(ang) * 3.5, -0.1, math.sin(ang) * 3.5), "Spin", V(0, 0, 0), { Speed = 3 })
	end
end
function MINION.Wisp(rig)
	local a = rig.add
	a({ Shape = BALL, Size = Vector3.one * 2.2, Color = rgb(190, 255, 120), Material = M.Neon }, CF(0, 0, 0))
	for _, side in ipairs({ -1, 1 }) do
		a({ Size = V(2.4, 0.15, 1.4), Color = rgb(120, 220, 90), Material = M.Glass, Transparency = 0.3 }, CF(side * 1.6, 0.4, 0.4),
			"Flap", V(side * 0.8, 0.4, 0.4), { Side = side, Speed = 16 })
	end
	for k = 0, 3 do
		local ang = k / 4 * math.pi * 2
		a({ Size = V(0.3, 1, 0.3), Color = rgb(90, 60, 40) }, CF(math.cos(ang) * 1.1, -0.9, math.sin(ang) * 1.1) * ANG(math.sin(ang) * 0.5, 0, -math.cos(ang) * 0.5))
	end
end
local GUMMY = { rgb(255, 80, 90), rgb(255, 200, 60), rgb(90, 220, 110), rgb(80, 170, 255) }
function MINION.Bear(rig)
	local a = rig.add
	local col = GUMMY[rng:NextInteger(1, #GUMMY)]
	local function g(size, cf, anim, pivot, extra)
		return a({ Shape = BALL, Size = size, Color = col, Material = M.Glass, Transparency = 0.15 }, cf, anim, pivot, extra)
	end
	g(V(2.6, 3, 2.4), CF(0, -0.4, 0))
	g(Vector3.one * 2.2, CF(0, 1.8, 0), "Bob", nil, { Amp = 0.12, Speed = 7 })
	for _, side in ipairs({ -1, 1 }) do
		g(Vector3.one * 0.9, CF(side * 0.85, 2.8, 0), "Bob", nil, { Amp = 0.12, Speed = 7 })
		a({ Shape = BALL, Size = Vector3.one * 0.35, Color = rgb(30, 20, 20) }, CF(side * 0.45, 2, -1.05), "Bob", nil, { Amp = 0.12, Speed = 7 })
		g(V(0.9, 1.4, 0.9), CF(side * 1.4, -0.2, -0.4), "Swing", V(side * 1, 0.4, 0), { Side = side, Speed = 9 })
	end
end
function MINION.Cherub(rig)
	local a = rig.add
	a({ Shape = BALL, Size = Vector3.one * 2.4, Color = rgb(255, 225, 190) }, CF(0, 0, 0))
	a({ Shape = BALL, Size = V(2.2, 1.8, 2), Color = rgb(255, 215, 110), Material = M.Metal }, CF(0, -1.4, 0))
	eyes(rig, 0.3, -1.1, 0.45, 0.35, rgb(90, 150, 255))
	a({ Shape = CYL, Size = V(0.2, 2.2, 2.2), Color = rgb(255, 250, 200), Material = M.Neon }, CF(0, 1.9, 0) * UP, "Spin", V(0, 1.9, 0), { Speed = 2 })
	for _, side in ipairs({ -1, 1 }) do
		a({ Size = V(2.2, 0.3, 1.2), Color = rgb(255, 255, 255), Material = M.Neon, Transparency = 0.1 }, CF(side * 1.8, 0.3, 0.6) * ANG(0, 0, side * 0.3),
			"Flap", V(side * 0.9, 0.3, 0.6), { Side = side, Speed = 12 })
	end
end
local FLYING = { Eye = true, Seraph = true, Ufo = true, Wisp = true, Cherub = true, Imp = true }

---------------------------------------------------------------------------
-- Efectos, barra de vida y aura
---------------------------------------------------------------------------
local function decorate(rig, def, super)
	local root = rig.root
	local accent = def.Accent
	-- contorno brillante (la forma se lee clarito desde lejos)
	local hl = Instance.new("Highlight")
	hl.FillTransparency = 1
	hl.OutlineColor = super and rgb(255, 215, 0) or accent
	hl.OutlineTransparency = 0.15
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Parent = rig.model
	local light = Instance.new("PointLight")
	light.Color = accent
	light.Range = 30 * rig.s
	light.Brightness = super and 3 or 2
	light.Parent = root
	local aura = Instance.new("ParticleEmitter")
	aura.Name = "Aura"
	aura.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	aura.Color = ColorSequence.new(accent, super and rgb(255, 215, 0) or rgb(255, 255, 255))
	aura.LightEmission = 1
	aura.Rate = super and 40 or 18
	aura.Lifetime = NumberRange.new(1.2, 2.2)
	aura.Speed = NumberRange.new(2, 6)
	aura.SpreadAngle = Vector2.new(180, 180)
	aura.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9 * rig.s), NumberSequenceKeypoint.new(1, 0) })
	aura.Parent = root
	-- "piel" mágica: brillitos que salen de la superficie de las piezas más grandes
	local parts = {}
	for _, p in ipairs(rig.model:GetDescendants()) do
		if p:IsA("BasePart") and p ~= root then
			table.insert(parts, p)
		end
	end
	table.sort(parts, function(x, y)
		return x.Size.Magnitude > y.Size.Magnitude
	end)
	for k = 1, math.min(3, #parts) do
		local shimmer = Instance.new("ParticleEmitter")
		shimmer.Name = "Brillo"
		shimmer.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		shimmer.Color = ColorSequence.new(accent, rgb(255, 255, 255))
		shimmer.LightEmission = 1
		shimmer.Rate = super and 14 or 7
		shimmer.Lifetime = NumberRange.new(0.6, 1.1)
		shimmer.Speed = NumberRange.new(0.5, 1.5)
		shimmer.Shape = Enum.ParticleEmitterShape.Box
		shimmer.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
		shimmer.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5 * rig.s), NumberSequenceKeypoint.new(1, 0) })
		shimmer.Parent = parts[k]
	end
	if super then
		-- súper jefe: anillo dorado en el suelo que gira y una lluvia de destellos
		local ring = Instance.new("ParticleEmitter")
		ring.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		ring.Color = ColorSequence.new(rgb(255, 215, 0))
		ring.LightEmission = 1
		ring.Rate = 30
		ring.Lifetime = NumberRange.new(2, 3)
		ring.Speed = NumberRange.new(0.5, 1)
		ring.Acceleration = Vector3.new(0, 6, 0)
		ring.SpreadAngle = Vector2.new(180, 180)
		ring.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.4), NumberSequenceKeypoint.new(1, 0) })
		ring.Shape = Enum.ParticleEmitterShape.Disc
		ring.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
		ring.Parent = root
	end
	-- barra de vida sobre la cabeza
	local gui = Instance.new("BillboardGui")
	gui.Name = "Vida"
	gui.Size = UDim2.fromOffset(320, 72)
	gui.StudsOffsetWorldSpace = Vector3.new(0, rig.hit * 0.5 + 10 * rig.s, 0)
	gui.MaxDistance = 400
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.Parent = root
	local label = Instance.new("TextLabel")
	label.Name = "Nombre"
	label.Size = UDim2.fromOffset(320, 38)
	label.BackgroundTransparency = 1
	label.TextTransparency = 0
	label.TextStrokeTransparency = 0
	label.TextStrokeColor3 = rgb(20, 10, 20)
	label.ZIndex = 3
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = super and rgb(255, 220, 80) or rgb(255, 255, 255)
	label.Text = (super and "👑 SÚPER " or "") .. def.Icon .. " " .. def.Name
	label.Parent = gui
	local back = Instance.new("Frame")
	back.Size = UDim2.fromOffset(300, 22)
	back.Position = UDim2.fromOffset(10, 44)
	back.BackgroundColor3 = rgb(40, 20, 25)
	back.Parent = gui
	local c1 = Instance.new("UICorner")
	c1.CornerRadius = UDim.new(1, 0)
	c1.Parent = back
	local st2 = Instance.new("UIStroke")
	st2.Thickness = 2
	st2.Parent = back
	local bar = Instance.new("Frame")
	bar.Name = "Barra"
	bar.Size = UDim2.fromScale(1, 1)
	bar.BackgroundColor3 = super and rgb(255, 200, 40) or rgb(255, 70, 80)
	bar.Parent = back
	local c2 = Instance.new("UICorner")
	c2.CornerRadius = UDim.new(1, 0)
	c2.Parent = bar
	return bar, hl, aura
end

local function minionBar(rig, def)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(90, 12)
	gui.StudsOffsetWorldSpace = Vector3.new(0, rig.hit * 0.5 + 2, 0)
	gui.MaxDistance = 120
	gui.LightInfluence = 0
	gui.Parent = rig.root
	local back = Instance.new("Frame")
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundColor3 = rgb(40, 20, 25)
	back.Parent = gui
	local bar = Instance.new("Frame")
	bar.Size = UDim2.fromScale(1, 1)
	bar.BackgroundColor3 = def.Accent
	bar.BorderSizePixel = 0
	bar.Parent = back
	return bar
end

---------------------------------------------------------------------------
-- Utilidades
---------------------------------------------------------------------------
local function playersOn(zone)
	local list = {}
	for _, p in ipairs(Players:GetPlayers()) do
		local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
		local hum = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
		if root and hum and hum.Health > 0 and Config.ZoneAt(root.Position, 0) == zone then
			table.insert(list, { player = p, root = root, hum = hum })
		end
	end
	return list
end

local function occupiedZones()
	local set = {}
	for _, p in ipairs(Players:GetPlayers()) do
		local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
		local z = root and Config.ZoneAt(root.Position, 0)
		if z and z > 0 then
			set[z] = (set[z] or 0) + 1
		end
	end
	return set
end

local function onIsland(zone, pos, margin)
	local c = Config.ZoneCenter(zone)
	return Vector2.new(pos.X - c.X, pos.Z - c.Z).Magnitude < Config.IslandRadius - (margin or 15)
end

-- ¿está (con su tamaño) dentro de una zona segura? Los jefes no entran ni la pisan
local function nearSafe(pos, margin)
	local flat = Vector3.new(pos.X, 0, pos.Z)
	local spawn = Config.SpawnPos()
	if (flat - Vector3.new(spawn.X, 0, spawn.Z)).Magnitude <= Config.PvP.SpawnSafeRadius + margin then
		return true
	end
	for i = 1, #Config.Zones do
		local sp = Config.SellPadPos(i)
		if (flat - Vector3.new(sp.X, 0, sp.Z)).Magnitude <= Config.PvP.SellSafeRadius + margin then
			return true
		end
	end
	return Config.IsSafe(pos)
end

local function hurt(t, damage, from, source, push)
	if Config.IsSafe(t.root.Position) then
		return
	end
	t.hum:TakeDamage(damage)
	local offset = (t.root.Position - from) * Vector3.new(1, 0, 1)
	local dir = offset.Magnitude > 0.1 and offset.Unit or Vector3.new(1, 0, 0)
	Deps.Effect(t.player, "Knockback", dir * (push or 60) + Vector3.new(0, 35, 0))
	Deps.Effect(t.player, "Hurt", damage, source)
end

local function tempPart(props, life)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in pairs(props) do
		p[k] = v
	end
	p.Parent = FxFolder
	if life then
		task.delay(life, function()
			p:Destroy()
		end)
	end
	return p
end

-- círculo de aviso que crece en el suelo
local function warnCircle(pos, radius, time, color)
	local ring = tempPart({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.25, 1, 1), Color = color or rgb(255, 40, 40),
		Material = M.Neon, Transparency = 0.45, CFrame = CFrame.new(pos + Vector3.new(0, 0.3, 0)) * UP })
	local edge = tempPart({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, radius * 2, radius * 2), Color = color or rgb(255, 40, 40),
		Material = M.ForceField, Transparency = 0.1, CFrame = CFrame.new(pos + Vector3.new(0, 0.25, 0)) * UP })
	local steps = math.max(1, math.floor(time / 0.1))
	for k = 1, steps do
		task.wait(time / steps)
		local d = radius * 2 * k / steps
		ring.Size = Vector3.new(0.25, d, d)
	end
	ring:Destroy()
	edge:Destroy()
end

---------------------------------------------------------------------------
-- ATAQUES
---------------------------------------------------------------------------
local function slam(b)
	local def = b.def
	local ground = Vector3.new(b.pos.X, b.ground, b.pos.Z)
	local radius = B.SlamRadius * b.rig.s
	b.anim = "Slam"
	b.root:SetAttribute("Attack", "Slam")
	warnCircle(ground, radius, b.rage and 0.7 or 1, def.Accent:Lerp(rgb(255, 40, 40), 0.5))
	if b.dead then
		return
	end
	b.root:SetAttribute("Attack", "")
	Deps.EffectAll("Slam", ground, def.Accent, radius)
	for _, t in ipairs(playersOn(b.zone)) do
		local off = (t.root.Position - b.pos) * Vector3.new(1, 0, 1)
		if off.Magnitude <= radius + 2 then
			hurt(t, b.damageAmount, b.pos, def.Icon .. " " .. def.Name, 75)
		end
	end
end

-- Estilos de "lluvia" de cada jefe (cae del cielo o sale del suelo)
local RAIN = {
	Rocks = { From = "Sky", Shape = Enum.PartType.Block, Size = 5, Color = rgb(120, 125, 120), Material = M.Slate, Trail = rgb(140, 255, 140) },
	Sand = { From = "Ground", Color = rgb(235, 195, 110), Material = M.Sand, Glow = rgb(80, 160, 255) },
	Ice = { From = "Sky", Shape = Enum.PartType.Block, Size = 3.4, Long = true, Color = rgb(190, 240, 255), Material = M.Ice, Trail = rgb(120, 230, 255) },
	Fire = { From = "Sky", Shape = Enum.PartType.Ball, Size = 4.4, Color = rgb(255, 120, 20), Material = M.Neon, Trail = rgb(255, 80, 20), Fire = true },
	Void = { From = "Sky", Shape = Enum.PartType.Ball, Size = 4, Color = rgb(180, 80, 255), Material = M.Neon, Trail = rgb(120, 60, 255) },
	Thorns = { From = "Ground", Color = rgb(90, 60, 35), Material = M.Wood, Glow = rgb(170, 255, 90) },
	Candy = { From = "Sky", Shape = Enum.PartType.Ball, Size = 4, Color = rgb(255, 120, 190), Material = M.Glass, Trail = rgb(255, 230, 90) },
	Light = { From = "Pillar", Color = rgb(255, 245, 190) },
}

local function rainAt(b, target)
	local def = b.def
	local style = RAIN[def.Attack] or RAIN.Rocks
	local gy = Deps.World.GroundAt(target.X, target.Z) or b.ground
	local ground = Vector3.new(target.X, gy, target.Z)
	local radius = 6.5
	warnCircle(ground, radius, b.rage and 0.9 or 1.3, def.Accent)
	if b.dead then
		return
	end
	if style.From == "Sky" then
		local size = style.Size
		local p = tempPart({ Shape = style.Shape, Size = style.Long and Vector3.new(size, size * 2.6, size) or Vector3.one * size,
			Color = style.Color, Material = style.Material, Transparency = style.Material == M.Glass and 0.2 or 0,
			CFrame = CFrame.new(ground + Vector3.new(0, 55, 0)) * (style.Long and CFrame.Angles(math.pi, 0, 0) or CFrame.Angles(rng:NextNumber(0, 6), rng:NextNumber(0, 6), 0)) }, 1.2)
		local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
		a0.Position, a1.Position = Vector3.new(0, size * 0.4, 0), Vector3.new(0, -size * 0.4, 0)
		a0.Parent, a1.Parent = p, p
		local trail = Instance.new("Trail")
		trail.Attachment0, trail.Attachment1 = a0, a1
		trail.Color = ColorSequence.new(style.Trail, rgb(255, 255, 255))
		trail.LightEmission = 1
		trail.Lifetime = 0.35
		trail.FaceCamera = true
		trail.WidthScale = NumberSequence.new(1, 0)
		trail.Parent = p
		if style.Fire then
			local fire = Instance.new("Fire")
			fire.Size = 6
			fire.Heat = 12
			fire.Color = rgb(255, 120, 20)
			fire.SecondaryColor = rgb(255, 230, 90)
			fire.Parent = p
		end
		local start = p.Position
		for k = 1, 8 do
			task.wait(0.04)
			p.Position = start:Lerp(ground + Vector3.new(0, size / 2, 0), k / 8)
		end
	elseif style.From == "Ground" then
		-- púas / raíces que salen del suelo
		for k = 0, 5 do
			local ang = k / 6 * math.pi * 2
			local spot = ground + Vector3.new(math.cos(ang) * 3, 0, math.sin(ang) * 3)
			local spike = tempPart({ Size = Vector3.new(1.6, 0.2, 1.6), Color = style.Color, Material = style.Material,
				CFrame = CFrame.new(spot) * CFrame.Angles(math.cos(ang) * 0.3, 0, -math.sin(ang) * 0.3) }, 1.1)
			task.spawn(function()
				for j = 1, 5 do
					task.wait(0.025)
					spike.Size = Vector3.new(1.6, j * 1.6, 1.6)
					spike.CFrame = CFrame.new(spot + Vector3.new(0, j * 0.8, 0)) * CFrame.Angles(math.cos(ang) * 0.3, 0, -math.sin(ang) * 0.3)
				end
			end)
		end
		tempPart({ Shape = Enum.PartType.Ball, Size = Vector3.one * 4, Color = style.Glow, Material = M.Neon, Transparency = 0.3,
			Position = ground + Vector3.new(0, 1, 0) }, 0.4)
	else
		-- pilar de luz celestial
		local pillar = tempPart({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(80, radius * 2, radius * 2), Color = style.Color, Material = M.Neon,
			Transparency = 0.25, CFrame = CFrame.new(ground + Vector3.new(0, 40, 0)) * UP }, 0.7)
		task.spawn(function()
			for j = 1, 7 do
				task.wait(0.1)
				pillar.Transparency = 0.25 + j * 0.1
			end
		end)
	end
	Deps.EffectAll("Slam", ground, def.Accent, radius)
	for _, t in ipairs(playersOn(b.zone)) do
		local off = (t.root.Position - ground) * Vector3.new(1, 0, 1)
		if off.Magnitude <= radius + 1.5 then
			hurt(t, math.floor(b.damageAmount * 0.8), ground, def.Icon .. " " .. def.Name, 55)
		end
	end
end

local function rain(b)
	b.anim = "Cast"
	b.root:SetAttribute("Attack", "Cast")
	local targets = playersOn(b.zone)
	local n = math.min(#targets, b.rage and 4 or 3)
	for k = 1, n do
		local t = targets[k]
		-- apunta un poco adelante de donde camina (hay que moverse)
		local lead = t.root.AssemblyLinearVelocity * Vector3.new(1, 0, 1) * 0.5
		task.spawn(rainAt, b, t.root.Position + lead)
		if b.rage then
			task.spawn(rainAt, b, t.root.Position + Vector3.new(rng:NextNumber(-12, 12), 0, rng:NextNumber(-12, 12)))
		end
	end
	task.delay(1.4, function()
		if not b.dead then
			b.root:SetAttribute("Attack", "")
		end
	end)
end

---------------------------------------------------------------------------
-- SECUACES
---------------------------------------------------------------------------
local function spawnMinion(b, near)
	if #b.minions >= B.MaxMinions or b.dead then
		return
	end
	local mdef = b.def.Minion
	local kind = mdef.Kind
	local rig = newRig(mdef.Name, 4, b.super and 1.25 or 1, FLYING[kind] and 4.5 or 2.2)
	MINION[kind](rig)
	local hp = math.floor(mdef.HP * (b.super and 2 or 1) * b.hpScale)
	local m = {
		rig = rig, root = rig.root, def = mdef, hp = hp, maxHp = hp, bar = minionBar(rig, b.def),
		pos = near, nextHit = 0, t = rng:NextNumber(0, 5), flying = FLYING[kind],
	}
	m.root:SetAttribute("Minion", true)
	-- secuaz con brillo del color de su jefe (se lee mejor y el cliente usa ese color)
	local ml = Instance.new("PointLight")
	ml.Color = b.def.Accent
	ml.Range = 12
	ml.Brightness = 1.2
	ml.Parent = m.root

	local gy = Deps.World.GroundAt(near.X, near.Z) or b.ground
	m.pos = Vector3.new(near.X, gy + rig.ride, near.Z)
	-- aparece con un destello
	tempPart({ Shape = Enum.PartType.Ball, Size = Vector3.one * 6, Color = b.def.Accent, Material = M.Neon, Transparency = 0.3,
		Position = m.pos }, 0.35)
	rig.root.CFrame = CFrame.new(m.pos)
	rig.model.Parent = Folder
	table.insert(b.minions, m)
end

local function summon(b, count)
	b.anim = "Cast"
	Deps.EffectAll("BossSummon", b.zone, b.pos, b.def.Accent)
	for k = 1, count do
		local ang = k / count * math.pi * 2 + rng:NextNumber(0, 1)
		local p = b.pos + Vector3.new(math.cos(ang), 0, math.sin(ang)) * (b.rig.hit * 0.5 + 8)
		if onIsland(b.zone, p, 20) then
			spawnMinion(b, p)
		end
	end
end

local function killMinion(b, m, index, drop)
	table.remove(b.minions, index)
	if drop then
		Deps.World.DropBossLoot(m.pos, b.zone, B.MinionLoot * (b.super and 3 or 1), 3, 5, b.def.Accent, 45)
		Deps.EffectAll("Slam", m.pos - Vector3.new(0, m.rig.ride, 0), b.def.Accent, 5)
	end
	m.rig.model:Destroy()
end

---------------------------------------------------------------------------
-- APARECER / TERMINAR
---------------------------------------------------------------------------
local function finish(b, defeated)
	if b.dead then
		return
	end
	b.dead = true
	actives[b.zone] = nil
	local def = b.def
	local zoneName = Config.Zones[b.zone].Name
	if defeated then
		local ground = Vector3.new(b.pos.X, b.ground, b.pos.Z)
		-- quién pegó (y el que más)
		local participants, top, topDmg = {}, nil, 0
		for p, dmg in pairs(b.damageDealt) do
			if p.Parent and dmg >= b.maxHp * 0.02 then
				table.insert(participants, p)
			end
			if dmg > topDmg then
				top, topDmg = p, dmg
			end
		end
		local n = math.max(1, #participants)
		-- ORBES en el suelo donde murió (más con más gente)
		local loot = B.LootBase * (b.super and B.SuperLoot or 1) * (1 + 0.5 * (n - 1))
		Deps.World.DropBossLoot(ground + Vector3.new(0, 3, 0), b.zone, loot, b.super and 40 or B.LootPieces, b.super and 28 or 18, def.Accent,
			b.super and 90 or 60)
		-- ⭐ ESTRELLAS en el suelo (solo para jugadores de esta isla o 1 más adelante)
		local stars = Config.BossStars(b.zone) * n * (b.super and B.SuperStars or 1)
		Deps.World.DropStars(ground + Vector3.new(0, 3, 0), b.zone, stars, b.super and 22 or 14, b.zone + B.StarZoneGap, b.super and 120 or 90)
		for _, p in ipairs(participants) do
			local data = Deps.DataService.Get(p)
			if data then
				Deps.Stats.AddHistory(data, (b.super and "👑 " or "") .. def.Icon .. " Venciste a " .. def.Name .. (p == top and "  (¡MVP!)" or ""))
				if p == top then
					data.Stars = (data.Stars or 0) + (b.super and 5 or 1) -- premio extra del MVP
					task.delay(3, function() -- después del cartel de victoria, para que no se apilen
						if p.Parent then
							Deps.Notify(p, "🏅 ¡Fuiste el MVP! +" .. (b.super and 5 or 1) .. " ⭐", "gold")
						end
					end)
				end
				Deps.MarkDirty(p)
			end
		end
		-- los secuaces que quedan explotan en orbes
		for k = #b.minions, 1, -1 do
			killMinion(b, b.minions[k], k, true)
		end
		Deps.EffectAll("BossDefeated", b.zone, ground, def.Accent, b.super)
		Deps.Announce("🏆 ¡" .. (b.super and "SÚPER " or "") .. def.Name .. " fue derrotado en " .. zoneName .. "!"
			.. (top and ("  MVP: " .. top.DisplayName) or "") .. "  ¡Recoge los orbes y ⭐!", rgb(255, 215, 0))
	else
		for k = #b.minions, 1, -1 do
			killMinion(b, b.minions[k], k, false)
		end
		Deps.Announce(def.Icon .. " " .. def.Name .. " se fue de " .. zoneName .. "… ¡la próxima vez!", rgb(255, 160, 120))
	end
	-- se desvanece hacia arriba
	local model = b.rig.model
	task.spawn(function()
		for k = 1, 10 do
			if not model.Parent then
				return
			end
			b.rig.root.CFrame = b.rig.root.CFrame * CFrame.new(0, defeated and -0.6 or 3, 0)
			task.wait(0.04)
		end
		model:Destroy()
	end)
end

local function spawnBoss(zone, super)
	if actives[zone] or not Config.Bosses[zone] then
		return
	end
	local def = Config.Bosses[zone]
	local s = super and B.SuperScale or 1
	local ride = ({ Golem = 9.6, Scorpion = 5.6, Yeti = 8, Dragon = 6.6, Eye = 14, Ent = 10, Gummy = 9, Seraph = 13 })[def.Kind] or 8
	local rig = newRig(def.Name, 14, s, ride)
	BUILD[def.Kind](rig, def)
	if super then
		-- súper jefe: todo el cuerpo bañado en oro (se nota incluso de noche)
		for _, p in ipairs(rig.model:GetDescendants()) do
			if p:IsA("BasePart") and p ~= rig.root and p.Material ~= M.Neon then
				p.Color = p.Color:Lerp(rgb(255, 205, 70), 0.45)
				if p.Material ~= M.Glass then
					p.Material = M.Metal
					p.Reflectance = 0.15
				end
			end
		end
	end
	local bar, hl, aura = decorate(rig, def, super)
	if super then
		hl.FillColor = rgb(255, 215, 80)
		hl.FillTransparency = 0.8
	end
	local here = 0
	for _ in ipairs(playersOn(zone)) do
		here += 1
	end
	local hpScale = 1 + B.PlayerHP * math.max(0, here - 1)
	local hp = math.floor(def.HP * hpScale * (super and B.SuperHP or 1))
	-- un lugar libre de la isla (lejos del punto de venta y del spawn)
	local c = Config.ZoneCenter(zone)
	local spot = c + Vector3.new(34, 0, -34)
	local gy = Deps.World.GroundAt(spot.X, spot.Z) or 0
	local b = {
		rig = rig, root = rig.root, def = def, zone = zone, super = super, bar = bar, hl = hl, aura = aura,
		hp = hp, maxHp = hp, hpScale = hpScale, minions = {},
		damageDealt = {}, -- [jugador] = daño que le hizo
		damageAmount = def.Damage * (super and 1.3 or 1), -- cuánto pega el jefe
		ground = gy, pos = Vector3.new(spot.X, gy + rig.ride, spot.Z),
		arriving = 1.4, t = 0, look = Vector3.new(0, 0, 1),
		nextAttack = os.clock() + 4, nextSummon = math.huge, summonIdx = 1,
		endsAt = now() + (super and B.SuperDuration or B.Duration),
	}
	b.root:SetAttribute("Boss", true)
	b.root:SetAttribute("Zone", zone)
	b.root:SetAttribute("Name", def.Name)
	b.root:SetAttribute("Icon", def.Icon)
	b.root:SetAttribute("Super", super == true)
	b.root:SetAttribute("HP", hp)
	b.root:SetAttribute("MaxHP", hp)
	b.root:SetAttribute("EndsAt", b.endsAt)
	b.root:SetAttribute("Rage", false)
	b.root:SetAttribute("Kind", def.Kind)
	rig.root.CFrame = CFrame.new(b.pos + Vector3.new(0, 70, 0))
	rig.model.Parent = Folder
	actives[zone] = b
	Deps.EffectAll("BossLanding", zone, Vector3.new(b.pos.X, gy, b.pos.Z), def.Accent, super)
	return b
end

-- Aviso corto y dramático + caída desde el cielo
local function announceAndSpawn(zone, super)
	local def = Config.Bosses[zone]
	local zoneName = Config.Zones[zone].Name
	Deps.EffectAll("BossIncoming", zone, def.Name, def.Icon, super == true, def.Accent)
	if super then
		Deps.Announce("👑 ¡¡EL SÚPER " .. Util.Upper(def.Name) .. " ESTÁ LLEGANDO A " .. Util.Upper(zoneName) .. "!!", rgb(255, 215, 0))
	else
		Deps.Announce(def.Icon .. " ¡" .. def.Name .. " está llegando a " .. zoneName .. "! ⚔️", rgb(255, 110, 90))
	end
	task.wait(B.Warning)
	spawnBoss(zone, super)
	-- aviso (después de que cae, para no tapar el letrero) a quienes ya son muy fuertes para este jefe
	task.wait(3.5)
	for _, t in ipairs(playersOn(zone)) do
		local data = Deps.DataService.Get(t.player)
		if data and data.Zone > zone + B.StarZoneGap then
			Deps.Notify(t.player, "⭐ Este jefe es muy fácil para ti: sus estrellas son para los de esta isla (los orbes sí puedes)", "info")
		end
	end
end

---------------------------------------------------------------------------
-- GOLPES DE LOS JUGADORES (los llama CombatService)
---------------------------------------------------------------------------
function Boss.TryHit(player, origin, range, damage)
	if damage <= 0 then
		return false
	end
	local hitAny = false
	for _, b in pairs(actives) do
		if not b.dead and not b.arriving then
			local dist = (b.pos - origin).Magnitude - b.rig.hit / 2
			if dist <= range + 3 then
				b.hp -= damage
				b.damageDealt[player] = (b.damageDealt[player] or 0) + damage
				Deps.Effect(player, "Hit", b.pos + Vector3.new(0, b.rig.hit / 2, 0), damage)
				Deps.Quests.Add(player, "Boss", 1)
				b.root:SetAttribute("HP", math.max(0, b.hp))
				b.bar.Size = UDim2.fromScale(math.max(0, b.hp / b.maxHp), 1)
				hitAny = true
				if b.hp <= 0 then
					finish(b, true)
				end
			end
			-- secuaces cercanos (el golpe les llega a todos los que estén a tu alcance)
			for k = #b.minions, 1, -1 do
				local m = b.minions[k]
				if (m.pos - origin).Magnitude - 2 <= range + 2 then
					m.hp -= damage
					m.bar.Size = UDim2.fromScale(math.max(0, m.hp / m.maxHp), 1)
					Deps.Effect(player, "Hit", m.pos + Vector3.new(0, 1.5, 0), damage)
					hitAny = true
					if m.hp <= 0 then
						killMinion(b, m, k, true)
					end
				end
			end
		end
	end
	return hitAny
end

---------------------------------------------------------------------------
-- CEREBRO (20 veces por segundo)
---------------------------------------------------------------------------
local function stepMinions(b, dt)
	local targets = playersOn(b.zone)
	for _, m in ipairs(b.minions) do
		m.t += dt
		local nearest, best = nil, 80
		for _, t in ipairs(targets) do
			local d = (t.root.Position - m.pos).Magnitude
			if d < best and not Config.IsSafe(t.root.Position) then
				nearest, best = t, d
			end
		end
		local look = m.look or Vector3.new(0, 0, -1)
		if nearest then
			local to = (nearest.root.Position - m.pos) * Vector3.new(1, 0, 1)
			if to.Magnitude > 3 then
				local nextPos = m.pos + to.Unit * 14 * (b.rage and 1.25 or 1) * dt
				if onIsland(b.zone, nextPos, 12) and not nearSafe(nextPos, 3) then
					local gy = Deps.World.GroundAt(nextPos.X, nextPos.Z)
					if gy then
						m.pos = Vector3.new(nextPos.X, gy + m.rig.ride, nextPos.Z)
					end
				end
			elseif os.clock() >= m.nextHit then
				m.nextHit = os.clock() + 1.2
				hurt(nearest, math.floor(m.def.Damage * (b.super and 1.5 or 1)), m.pos, b.def.Minion.Name, 35)
			end
			if to.Magnitude > 0.1 then
				look = to.Unit
			end
		end
		m.look = look
		local hop = m.flying and math.sin(m.t * 3) * 0.8 or math.abs(math.sin(m.t * 9)) * 0.7
		m.root.CFrame = CFrame.lookAt(m.pos + Vector3.new(0, hop, 0), m.pos + Vector3.new(look.X, hop, look.Z))
	end
end

local function step(b, dt)
	if b.dead then
		return
	end
	b.t += dt
	-- llegada: cae del cielo y golpea el suelo
	if b.arriving then
		b.arriving -= dt
		local k = math.clamp(1 - b.arriving / 1.4, 0, 1)
		local y = 70 * (1 - k * k)
		b.root.CFrame = CFrame.new(b.pos + Vector3.new(0, y, 0)) * CFrame.Angles(0, b.t * 2, 0)
		if b.arriving <= 0 then
			b.arriving = nil
			local ground = Vector3.new(b.pos.X, b.ground, b.pos.Z)
			Deps.EffectAll("Slam", ground, b.def.Accent, 26 * b.rig.s)
			for _, t in ipairs(playersOn(b.zone)) do
				if ((t.root.Position - ground) * Vector3.new(1, 0, 1)).Magnitude < 14 * b.rig.s then
					hurt(t, math.floor(b.damageAmount * 0.5), ground, b.def.Name, 90)
				end
			end
			b.nextSummon = os.clock() + 6
		end
		return
	end
	if now() > b.endsAt then
		finish(b, false)
		return
	end
	-- FURIA (solo el SÚPER JEFE se enfurece e invoca; los jefes normales pelean solos)
	if b.super and not b.rage and b.hp <= b.maxHp * B.RageAt then
		b.rage = true
		b.root:SetAttribute("Rage", true)
		b.hl.FillColor = rgb(255, 40, 40)
		b.hl.FillTransparency = 0.7
		b.hl.OutlineColor = rgb(255, 60, 60)
		b.aura.Rate *= 2.5
		local fire = Instance.new("Fire")
		fire.Size = 10 * b.rig.s
		fire.Heat = 10
		fire.Color = rgb(255, 120, 20)
		fire.SecondaryColor = rgb(255, 60, 40)
		fire.Parent = b.root
		-- llamas bien visibles alrededor de todo el cuerpo
		local flames = Instance.new("ParticleEmitter")
		flames.Name = "Furia"
		flames.Texture = "rbxasset://textures/particles/fire_main.dds"
		flames.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, rgb(255, 230, 90)), ColorSequenceKeypoint.new(0.5, rgb(255, 140, 20)), ColorSequenceKeypoint.new(1, rgb(255, 70, 10)) })
		flames.LightEmission = 0.15
		flames.Brightness = 4
		flames.Rate = 60
		flames.Lifetime = NumberRange.new(0.6, 1.1)
		flames.Speed = NumberRange.new(3, 7)
		flames.Acceleration = Vector3.new(0, 14, 0)
		flames.SpreadAngle = Vector2.new(180, 180)
		flames.Shape = Enum.ParticleEmitterShape.Sphere
		flames.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 3.6 * b.rig.s), NumberSequenceKeypoint.new(1, 0.6 * b.rig.s) })
		flames.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.6, 0.15), NumberSequenceKeypoint.new(1, 1) })
		-- humo oscuro detrás para que el naranja resalte sobre pasto o cielo claros
		local smoke = Instance.new("ParticleEmitter")
		smoke.Name = "FuriaHumo"
		smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
		smoke.Color = ColorSequence.new(rgb(60, 25, 15), rgb(20, 10, 10))
		smoke.Rate = 10
		smoke.Lifetime = NumberRange.new(1.2, 2)
		smoke.Speed = NumberRange.new(2, 5)
		smoke.Acceleration = Vector3.new(0, 10, 0)
		smoke.SpreadAngle = Vector2.new(180, 180)
		smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 3 * b.rig.s), NumberSequenceKeypoint.new(1, 6 * b.rig.s) })
		smoke.Transparency = NumberSequence.new(0.65, 1)
		smoke.ZOffset = -1
		smoke.Parent = b.root
		flames.Parent = b.root
		-- (el centro queda tapado por el cuerpo: las llamas salen de las 4 piezas más grandes)
		local parts = {}
		for _, p in ipairs(b.rig.model:GetDescendants()) do
			if p:IsA("BasePart") and p ~= b.root then
				table.insert(parts, p)
			end
		end
		table.sort(parts, function(x, y)
			return x.Size.X * x.Size.Y * x.Size.Z > y.Size.X * y.Size.Y * y.Size.Z
		end)
		for k = 1, math.min(4, #parts) do
			local e = flames:Clone()
			e.Shape = Enum.ParticleEmitterShape.Box
			e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
			e.Rate = 35
			e.Parent = parts[k]
			local f = fire:Clone()
			f.Size = math.clamp(parts[k].Size.Magnitude * 0.8, 5, 25)
			f.Parent = parts[k]
		end
		Deps.EffectAll("BossRage", b.zone, b.pos, b.def.Accent)
		Deps.Announce("😡 ¡" .. b.def.Name .. " SE ENFURECIÓ! ¡Cuidado!", rgb(255, 70, 70))
		summon(b, b.super and 4 or 3)
	end
	-- INVOCAR al bajar de cierta vida
	local nextLimit = B.SummonAt[b.summonIdx]
	if not b.super then
		-- nada
	elseif nextLimit and b.hp <= b.maxHp * nextLimit then
		b.summonIdx += 1
		summon(b, (b.super and 4 or 2) + math.floor(b.zone / 3))
	elseif os.clock() >= b.nextSummon and #b.minions == 0 then
		b.nextSummon = os.clock() + (b.rage and 18 or 28)
		summon(b, 2)
	end

	-- perseguir al jugador más cercano de la isla
	local targets = playersOn(b.zone)
	local nearest, best = nil, 110
	for _, t in ipairs(targets) do
		local d = (t.root.Position - b.pos).Magnitude
		if d < best and not Config.IsSafe(t.root.Position) then
			nearest, best = t, d
		end
	end
	local speed = B.Speed * (b.rage and 1.45 or 1)
	local moving = false
	if nearest then
		local to = (nearest.root.Position - b.pos) * Vector3.new(1, 0, 1)
		if to.Magnitude > b.rig.hit / 2 + 4 then
			local nextPos = b.pos + to.Unit * speed * dt
			if onIsland(b.zone, nextPos, 15) and not nearSafe(nextPos, b.rig.hit / 2 + 4) then
				local gy = Deps.World.GroundAt(nextPos.X, nextPos.Z)
				if gy then
					b.ground = gy
					b.pos = Vector3.new(nextPos.X, gy + b.rig.ride, nextPos.Z)
					moving = true
				end
			end
		end
		if to.Magnitude > 0.1 then
			b.look = b.look:Lerp(to.Unit, math.min(1, dt * 4))
		end
		if os.clock() >= b.nextAttack then
			b.nextAttack = os.clock() + (b.rage and 2.6 or 4.2)
			if best < B.SlamRadius * b.rig.s + 4 and rng:NextNumber() < 0.6 then
				task.spawn(slam, b)
			else
				task.spawn(rain, b)
			end
		end
	end
	b.root:SetAttribute("Moving", moving)
	local flying = FLYING[b.def.Kind]
	local bob = flying and math.sin(b.t * 1.6) * 1.2 or (moving and math.abs(math.sin(b.t * 5)) * 0.6 or 0)
	local look = Vector3.new(b.look.X, 0, b.look.Z)
	if look.Magnitude < 0.05 then
		look = Vector3.new(0, 0, -1)
	end
	b.root.CFrame = CFrame.lookAt(b.pos + Vector3.new(0, bob, 0), b.pos + Vector3.new(0, bob, 0) + look.Unit)
	stepMinions(b, dt)
end

---------------------------------------------------------------------------
-- HORARIOS
---------------------------------------------------------------------------
function Boss.Init(deps)
	Deps = deps
	Folder = Instance.new("Folder")
	Folder.Name = "Jefes"
	Folder.Parent = workspace
	FxFolder = Instance.new("Folder")
	FxFolder.Name = "JefesEfectos"
	FxFolder.Parent = workspace

	-- Para PROBAR en Studio (barra de comandos, modo Servidor):
	--   game.ServerStorage.ProbarJefe:Fire(1)        -> jefe de la isla 1
	--   game.ServerStorage.ProbarJefe:Fire(4, true)  -> SÚPER jefe de la isla 4
	if RunService:IsStudio() then
		local test = Instance.new("BindableEvent")
		test.Name = "ProbarJefe"
		test.Parent = game:GetService("ServerStorage")
		test.Event:Connect(function(zone, super)
			Boss.Spawn(zone, super)
		end)
	end

	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc >= 1 / 20 then
			for _, b in pairs(actives) do
				local ok, err = pcall(step, b, acc)
				if not ok then
					warn("[Boss]", err)
					finish(b, false)
				end
			end
			acc = 0
		end
	end)

	-- súper jefe: cada hora exacta (todos los servidores ven la cuenta regresiva)
	local function nextSuper()
		return (math.floor(now() / B.SuperInterval) + 1) * B.SuperInterval
	end
	ReplicatedStorage:SetAttribute("SuperBossAt", nextSuper())

	-- jefes normales: en cada isla con gente, cada 10 min (sin cuenta regresiva: ¡sorpresa!)
	task.spawn(function()
		while true do
			task.wait(rng:NextInteger(B.MinGap, B.MaxGap))
			local superIn = (ReplicatedStorage:GetAttribute("SuperBossAt") or math.huge) - now()
			if superIn > 150 then
				for zone in pairs(occupiedZones()) do
					if not actives[zone] then
						task.spawn(announceAndSpawn, zone, false)
					end
				end
			end
		end
	end)
	task.spawn(function()
		while true do
			local at = nextSuper()
			ReplicatedStorage:SetAttribute("SuperBossAt", at)
			task.wait(math.max(1, at - now()))
			local zones = occupiedZones()
			for zone in pairs(zones) do
				local b = actives[zone]
				if b then
					finish(b, false)
				end
				task.spawn(announceAndSpawn, zone, true)
			end
			task.wait(5)
		end
	end)
end

-- (para probar: ver "ProbarJefe" en Boss.Init)
function Boss.Spawn(zone, super)
	task.spawn(announceAndSpawn, zone or 1, super == true)
end

return Boss
