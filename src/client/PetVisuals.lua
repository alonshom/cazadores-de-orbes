--[[
	PetVisuals — dibuja (solo en el cliente, sin coste de red) las mascotas
	equipadas de TODOS los jugadores como FIGURITAS DE BLOQUES estilo juguete.

	Cada mascota tiene SU PROPIO diseño (silueta, colores y detalles), no un
	cuerpo genérico: el zorro con su colota de punta blanca, el búho con
	birrete de graduado, la esfinge con su tocado de rayas, el camello con dos
	jorobas y manta, el pingüino con bufanda, el ajolote-salamandra con
	branquias, el gólem con grietas de lava...

	La RAREZA se nota a simple vista:
	  Común       → figura simple
	  Poco común  → + rastro suave
	  Raro        → + brillo de luz y algún destello
	  Épico       → + muchos destellos + anillo de chispitas girando a sus pies
	  Legendario  → + AUREOLA dorada flotando + 2 cubitos mágicos + polvo
	                  mágico que sube + luz que late
	  Mítico      → + aureola doble + ALAS DE LUZ + 3 cubitos + aura +
	                  estallidos de estrellas
	  SECRETO     → + todo ARCOÍRIS (aureola con corona, rastro, cubitos)
	  Dorada      → toda dorada y brillante, con aureola dorada
	Además, cuanto más rara, más grande.

	ANIMACIONES: caminando mueven las patas al trote; quietas respiran, miran a
	los lados y dan saltitos de alegría; volando se inclinan hacia adelante,
	aletean más rápido y se ladean en las curvas.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local PetVisuals = {}
local records = {} -- [player] = { pets = { ... } }
local folder

local M = Enum.Material
local C = Color3.fromRGB
local WHITE = C(255, 255, 255)
local INKC = C(28, 24, 38)
local PINK = C(255, 135, 165)
local ORANGE = C(255, 160, 40)
local GOLD = C(255, 205, 50)
local RAINBOW = { C(255, 70, 70), C(255, 160, 40), C(255, 230, 60), C(90, 220, 90), C(70, 160, 255), C(170, 90, 255) }

local function lighten(c, k)
	return c:Lerp(WHITE, k)
end
local function darken(c, k)
	return c:Lerp(Color3.new(0, 0, 0), k)
end

-- modelos de las mascotas de un jugador (el competitivo los vuelve medio transparentes)
function PetVisuals.ModelsOf(player)
	local out = {}
	local rec = records[player]
	if rec then
		for _, pet in ipairs(rec.pets) do
			table.insert(out, pet.model)
		end
	end
	return out
end

local function clear(player)
	local rec = records[player]
	if rec then
		for _, pet in ipairs(rec.pets) do
			pet.model:Destroy()
		end
	end
	records[player] = nil
end

---------------------------------------------------------------------------
-- Constructor de piezas
---------------------------------------------------------------------------
-- Crea un "kit" para armar una mascota de escala s alrededor de root.
local function newKit(model, root, s, golden)
	local kit = { wings = {}, orbiters = {}, limbs = {}, model = model, root = root, s = s }

	local function part(size, cf, col, mat, transp, attach, shape)
		local p = Instance.new("Part")
		p.Anchored = false
		p.Massless = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		if shape then
			p.Shape = shape
		end
		p.Size = size * s
		p.Color = col
		p.Material = mat or M.Plastic
		p.Transparency = transp or 0
		-- dorada: todo lo que no brilla se vuelve oro pulido
		if golden and p.Material ~= M.Neon and p.Material ~= M.Glass then
			p.Color = col:Lerp(GOLD, 0.7)
			p.Material = M.SmoothPlastic
			p.Reflectance = 0.25
		end
		local base = attach or root
		p.CFrame = base.CFrame * cf
		p.Parent = model
		local w = Instance.new("WeldConstraint")
		w.Part0 = base
		w.Part1 = p
		w.Parent = p
		return p
	end

	-- bloque: tamaño (x,y,z), posición (x,y,z) en unidades de mascota
	function kit.B(sx, sy, sz, px, py, pz, col, mat, rot, transp, attach)
		return part(Vector3.new(sx, sy, sz), CFrame.new(px * s, py * s, pz * s) * (rot or CFrame.identity), col, mat, transp, attach)
	end
	-- stud de juguete encima de una superficie (y = altura de la superficie)
	function kit.Stud(px, y, pz, col)
		return part(Vector3.new(0.14, 0.34, 0.34), CFrame.new(px * s, (y + 0.07) * s, pz * s) * CFrame.Angles(0, 0, math.rad(90)),
			col, nil, nil, nil, Enum.PartType.Cylinder)
	end
	-- perla redonda (diámetro d)
	function kit.Ball(d, px, py, pz, col, mat, attach, transp)
		return part(Vector3.one * d, CFrame.new(px * s, py * s, pz * s), col, mat or M.Neon, transp, attach, Enum.PartType.Ball)
	end
	-- destello de 4 puntas (dos rombos cruzados) pegado a "attach"
	function kit.Sparkle(size, col, attach, offset)
		local parts = {}
		for _, rot in ipairs({ CFrame.Angles(0, 0, math.rad(45)), CFrame.Angles(0, math.rad(90), math.rad(45)) }) do
			local p = part(Vector3.new(size * 0.32, size * 0.32, 0.03), (offset or CFrame.identity) * rot, col, M.Neon, nil, attach)
			p:SetAttribute("NoFoot", true)
			table.insert(parts, p)
		end
		for _, rot in ipairs({ CFrame.identity, CFrame.Angles(0, math.rad(90), 0) }) do
			local p = part(Vector3.new(size, 0.05, 0.05), (offset or CFrame.identity) * rot, col, M.Neon, nil, attach)
			p:SetAttribute("NoFoot", true)
			local q = part(Vector3.new(0.05, size, 0.05), (offset or CFrame.identity) * rot, col, M.Neon, nil, attach)
			q:SetAttribute("NoFoot", true)
		end
		return parts
	end
	-- fila de studs sobre una cara superior de ancho w y fondo d
	function kit.Studs(cx, y, cz, w, d, col)
		local nx = math.max(1, math.floor(w / 0.45 + 0.5))
		local nz = math.max(1, math.floor(d / 0.45 + 0.5))
		for i = 1, nx do
			for j = 1, nz do
				kit.Stud(cx + (i - (nx + 1) / 2) * 0.46, y, cz + (j - (nz + 1) / 2) * 0.46, col)
			end
		end
	end
	-- cara: ojos de píxel con brillo, mejillas y boca.  z = frente de la cabeza
	function kit.Face(cy, z, spread, opts)
		opts = opts or {}
		local eye = opts.eye or 0.32
		local eyeCol = opts.eyeCol or INKC
		for _, side in ipairs({ -1, 1 }) do
			local ex = side * spread
			if opts.ring then -- aro alrededor del ojo (búho)
				kit.B(eye + 0.22, eye + 0.22, 0.05, ex, cy, z - 0.02, opts.ring)
			end
			kit.B(eye, eye * 1.2, 0.06, ex, cy, z - 0.05, eyeCol, opts.eyeGlow and M.Neon or nil)
			kit.B(eye * 0.36, eye * 0.36, 0.04, ex - side * eye * 0.2, cy + eye * 0.3, z - 0.09, WHITE)
			if opts.blush ~= false then
				kit.B(0.24, 0.11, 0.04, side * (spread + eye * 0.75), cy - eye * 0.85, z - 0.03, PINK)
			end
		end
		if opts.mouth ~= false then
			kit.B(0.18, 0.07, 0.04, 0, cy - eye * 0.95, z - 0.03, opts.mouthCol or C(80, 30, 40))
		end
	end
	-- ala de plumas escalonadas que aletea desde el costado del cuerpo
	-- feathers = { {largo, fondo, color}, ... } (la primera es la principal)
	function kit.Wing(side, ex, ey, ez, feathers, mat)
		local first = feathers[1]
		local edge = CFrame.new(side * ex * s, ey * s, ez * s)
		local tail = CFrame.new(side * first[1] * 0.5 * s, 0, 0)
		local p = Instance.new("Part")
		p.Anchored = false
		p.Massless = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Size = Vector3.new(first[1], 0.2, first[2]) * s
		p.Color = golden and first[3]:Lerp(GOLD, 0.6) or first[3]
		p.Material = mat or M.Plastic
		p.CFrame = root.CFrame * edge * tail
		p.Parent = model
		local weld = Instance.new("Weld")
		weld.Part0 = root
		weld.Part1 = p
		weld.C0 = edge * tail
		weld.Parent = p
		-- plumas secundarias: más cortas, un poco más atrás y abajo
		for k = 2, #feathers do
			local f = feathers[k]
			kit.B(f[1], 0.16, f[2], side * (f[1] - first[1]) * 0.5, -0.05 * (k - 1), 0.28 * (k - 1) + (f[2] - first[2]) * 0.5,
				f[3], mat, nil, nil, p)
		end
		table.insert(kit.wings, { weld = weld, edge = edge, tail = tail, side = side })
	end
	-- marca una pieza como PATA (se balancea al caminar). gx/gz = lado (-1/1; gz 0 = bípedo),
	-- (px, topY, pz) = punto de la cadera en unidades de mascota
	function kit.Limb(p, gx, gz, px, topY, pz)
		table.insert(kit.limbs, { part = p, gx = gx, gz = gz, pivot = CFrame.new(px * s, topY * s, pz * s) })
		return p
	end
	-- perla (o destello) mágica que gira alrededor (rareza). star = true: destello de 4 puntas
	function kit.Orbiter(radius, height, speed, phase, col, size, star)
		local p = Instance.new("Part")
		p.Anchored = false
		p.Massless = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Shape = Enum.PartType.Ball
		p.Size = Vector3.one * (size or 0.32) * (star and 0.55 or 1) * s
		p.Color = col
		p.Material = M.Neon
		p.CFrame = root.CFrame * CFrame.new(radius * s, height * s, 0)
		p.Parent = model
		if star then
			kit.Sparkle((size or 0.32) * 2.2, col, p)
		end
		p:SetAttribute("NoFoot", true)
		local weld = Instance.new("Weld")
		weld.Part0 = root
		weld.Part1 = p
		weld.C0 = CFrame.Angles(0, phase, 0) * CFrame.new(radius * s, height * s, 0)
		weld.Parent = p
		table.insert(kit.orbiters, { weld = weld, r = radius * s, h = height * s, speed = speed, phase = phase, part = p })
	end
	-- aureola REDONDA: un anillo de perlas brillantes
	function kit.Halo(cy, cz, radius, n, cols, mat)
		kit.hasHalo = true -- (así no se le agrega otra aureola por rareza)
		if typeof(cols) == "Color3" then
			cols = { cols }
		end
		for i = 0, n - 1 do
			local a = i / n * math.pi * 2
			kit.Ball(0.17, math.cos(a) * radius, cy, cz + math.sin(a) * radius, cols[i % #cols + 1], mat or M.Neon)
		end
	end
	-- fuego de verdad (solo en el mundo, no en los íconos)
	function kit.Fire(px, py, pz, size, col, col2)
		local att = Instance.new("Attachment")
		att.Position = Vector3.new(px, py, pz) * s
		att.Parent = root
		kit.fires = kit.fires or {}
		table.insert(kit.fires, { att = att, size = size, col = col, col2 = col2 })
	end
	return kit
end

---------------------------------------------------------------------------
-- Piezas reutilizables entre especies
---------------------------------------------------------------------------
local function legs4(k, bw, bl, by, lw, lh, col, hoof)
	for _, x in ipairs({ -1, 1 }) do
		for _, z in ipairs({ -1, 1 }) do
			local px, pz = x * (bw / 2 - lw / 2 - 0.04), z * (bl / 2 - lw / 2 - 0.05)
			k.Limb(k.B(lw, lh, lw, px, by - lh / 2, pz, col), x, z, px, by, pz)
			if hoof then
				k.Limb(k.B(lw + 0.04, 0.14, lw + 0.04, px, by - lh + 0.07, pz, hoof), x, z, px, by, pz)
			end
		end
	end
end

-- dragón (sirve para los 5 dragones, cambiando colores y extras)
local function dragon(k, o)
	local body, belly, horn = o.color, o.belly, o.horn or C(250, 240, 220)
	local fly = o.fly
	-- cuerpo y panza a rayas
	k.B(1.15, 1.0, 1.3, 0, 0, 0, body)
	for i = 0, 2 do
		k.B(0.7, 0.2, 0.06, 0, 0.25 - i * 0.28, -0.68, i % 2 == 0 and belly or lighten(belly, 0.25), o.bellyMat)
	end
	-- cabeza con hocico, dientes y fosas
	k.B(1.3, 1.1, 1.15, 0, 1.0, -0.35, body)
	k.B(0.95, 0.5, 0.55, 0, 0.72, -1.15, lighten(body, 0.15))
	for _, x in ipairs({ -1, 1 }) do
		k.B(0.1, 0.1, 0.04, x * 0.2, 0.86, -1.44, darken(body, 0.6))
		k.B(0.1, 0.14, 0.06, x * 0.3, 0.42, -1.3, WHITE)
	end
	k.Face(1.18, -0.93, 0.32, { mouth = false, eyeCol = o.eyeCol, eyeGlow = o.eyeGlow })
	k.Studs(0, 1.55, -0.35, 0.9, 0.7, body)
	-- cuernos
	for _, x in ipairs({ -1, 1 }) do
		k.B(0.22, 0.32, 0.22, x * 0.45, 1.68, 0.0, horn)
		k.B(0.15, 0.3, 0.15, x * 0.55, 1.95, 0.12, horn, nil, CFrame.Angles(-0.3, 0, -x * 0.35))
	end
	-- cresta
	for i, p in ipairs({ { 1.58, -0.15 }, { 1.3, 0.25 }, { 0.5, 0.65 }, { 0.15, 0.68 } }) do
		local col = o.spike or lighten(body, 0.4)
		k.B(0.28 - i * 0.02, 0.28 - i * 0.02, 0.28 - i * 0.02, 0, p[1], p[2], col, o.spikeMat or M.Neon, CFrame.Angles(math.rad(45), 0, 0))
	end
	-- cola que sube
	for i = 1, 4 do
		local sz = 0.48 - i * 0.07
		k.B(sz, sz, 0.4, 0, -0.15 + i * 0.1, 0.55 + i * 0.32, i % 2 == 1 and body or darken(body, 0.15))
	end
	k.B(0.3, 0.3, 0.3, 0, 0.35, 1.95, o.spike or lighten(body, 0.4), M.Neon, CFrame.Angles(math.rad(45), 0, 0))
	-- patas
	legs4(k, 1.15, 1.3, -0.5, 0.36, 0.32, darken(body, 0.15))
	-- alas
	local wc = o.wing or lighten(body, 0.35)
	for _, side in ipairs({ -1, 1 }) do
		if fly then
			k.Wing(side, 0.55, 0.35, 0.15, {
				{ 1.3, 0.75, wc },
				{ 1.05, 0.6, lighten(wc, 0.25) },
				{ 0.75, 0.5, lighten(wc, 0.45) },
			}, o.wingMat)
		else
			k.Wing(side, 0.55, 0.3, 0.15, { { 0.6, 0.45, wc }, { 0.4, 0.35, lighten(wc, 0.3) } }, o.wingMat)
		end
	end
end

-- pájaro: un solo bloque cuerpo-cabeza, patitas naranjas y alitas
local function bird(k, o)
	local w, h, d = o.w or 1.2, o.h or 1.25, o.d or 1.1
	k.B(w, h, d, 0, 0, 0, o.color)
	if o.belly then
		k.B(w * 0.7, h * 0.6, 0.06, 0, -h * 0.12, -d / 2 - 0.03, o.belly)
	end
	k.Studs(0, h / 2, 0, w * 0.8, d * 0.8, o.color)
	if not o.noFace then
		k.Face(h * 0.15, -d / 2 - 0.03, w * 0.24, { mouth = false, eye = o.eye, ring = o.ring, blush = o.blush })
	end
	-- pico
	k.B(0.42, 0.18, 0.3, 0, h * 0.15 - 0.22, -d / 2 - 0.15, o.beak or ORANGE)
	k.B(0.3, 0.1, 0.22, 0, h * 0.15 - 0.36, -d / 2 - 0.1, darken(o.beak or ORANGE, 0.15))
	-- patitas
	for _, x in ipairs({ -1, 1 }) do
		k.Limb(k.B(0.14, 0.2, 0.14, x * 0.28, -h / 2 - 0.1, 0, o.feet or ORANGE), x, 0, x * 0.28, -h / 2, 0)
		k.Limb(k.B(0.34, 0.1, 0.42, x * 0.28, -h / 2 - 0.25, -0.08, o.feet or ORANGE), x, 0, x * 0.28, -h / 2, 0)
	end
	-- alas
	for _, side in ipairs({ -1, 1 }) do
		k.Wing(side, w / 2, 0.05, 0.05, o.feathers or { { 0.55, 0.65, darken(o.color, 0.12) }, { 0.38, 0.5, darken(o.color, 0.25) } }, o.wingMat)
	end
end

---------------------------------------------------------------------------
-- Diseños por especie.  float = vuela.
---------------------------------------------------------------------------
local DESIGNS = {}

DESIGNS.Bunny = function(k, col)
	k.B(1.1, 0.9, 1.1, 0, 0, 0, col)
	k.B(0.7, 0.55, 0.06, 0, -0.05, -0.58, lighten(col, 0.5))
	k.B(1.3, 1.15, 1.15, 0, 0.95, -0.25, col)
	k.Studs(0, 1.525, -0.25, 0.9, 0.8, col)
	k.Face(1.05, -0.825, 0.3, { mouth = false })
	k.B(0.16, 0.12, 0.05, 0, 0.82, -0.86, PINK) -- naricita
	k.B(0.18, 0.16, 0.04, 0, 0.66, -0.85, WHITE) -- dientes
	for _, x in ipairs({ -1, 1 }) do -- orejas altas con interior rosa
		local rot = CFrame.Angles(0, 0, -x * 0.12)
		k.B(0.3, 1.0, 0.2, x * 0.33, 2.0, -0.15, col, nil, rot)
		k.B(0.16, 0.75, 0.04, x * 0.33, 1.98, -0.27, PINK, nil, rot)
	end
	k.B(0.45, 0.45, 0.35, 0, 0.05, 0.7, WHITE) -- cola de algodón
	legs4(k, 1.1, 1.1, -0.45, 0.34, 0.26, lighten(col, 0.1))
	for _, x in ipairs({ -1, 1 }) do -- patas traseras grandes
		k.B(0.36, 0.14, 0.55, x * 0.36, -0.65, 0.2, lighten(col, 0.2))
	end
end

DESIGNS.Chick = function(k, col)
	bird(k, { color = col, w = 1.15, h = 1.1, d = 1.05 })
	for i = -1, 1 do -- copete
		k.B(0.12, 0.42 - math.abs(i) * 0.1, 0.12, i * 0.15, 0.75, -0.15, darken(col, 0.05), nil, CFrame.Angles(0, 0, -i * 0.35))
	end
	-- cascarón de huevo en la parte de abajo (borde en zigzag)
	local shell = C(252, 248, 235)
	for i = 0, 3 do
		local a = i * math.pi / 2
		local rot = CFrame.Angles(0, a, 0)
		for j = -2, 2 do
			local hgt = (j % 2 == 0) and 0.45 or 0.3
			k.B(0.26, hgt, 0.08, 0, 0, 0, shell, nil, rot * CFrame.new(j * 0.25 * k.s, (-0.55 + hgt / 2 - 0.02) * k.s, -0.6 * k.s))
		end
	end
end

DESIGNS.Fox = function(k, col)
	k.B(1.0, 0.8, 1.3, 0, 0, 0, col)
	k.B(0.6, 0.6, 0.06, 0, 0.0, -0.68, WHITE) -- pecho blanco
	k.B(1.25, 1.0, 1.0, 0, 0.8, -0.55, col)
	k.Studs(0, 1.3, -0.55, 0.9, 0.6, col)
	k.B(0.6, 0.38, 0.35, 0, 0.55, -1.2, WHITE) -- hocico
	k.B(0.18, 0.14, 0.06, 0, 0.68, -1.4, INKC) -- nariz
	k.Face(0.95, -1.05, 0.3, { mouth = false })
	for _, x in ipairs({ -1, 1 }) do -- orejas puntiagudas con punta oscura
		local rot = CFrame.Angles(0, 0, math.rad(45))
		k.B(0.45, 0.45, 0.2, x * 0.4, 1.32, -0.45, col, nil, rot)
		k.B(0.22, 0.22, 0.04, x * 0.4, 1.3, -0.56, WHITE, nil, rot)
		k.B(0.18, 0.18, 0.22, x * 0.4, 1.53, -0.45, C(60, 35, 30), nil, rot)
	end
	legs4(k, 1.0, 1.3, -0.4, 0.28, 0.4, C(70, 40, 30))
	-- colota esponjosa con punta blanca
	k.B(0.5, 0.5, 0.6, 0, 0.1, 0.85, col, nil, CFrame.Angles(0.5, 0, 0))
	k.B(0.62, 0.62, 0.5, 0, 0.55, 1.2, col, nil, CFrame.Angles(0.9, 0, 0))
	k.B(0.5, 0.5, 0.36, 0, 0.92, 1.42, WHITE, nil, CFrame.Angles(0.9, 0, 0))
end

DESIGNS.Owl = function(k, col)
	bird(k, { color = col, w = 1.35, h = 1.45, d = 1.1, eye = 0.38, ring = C(255, 210, 90), beak = C(240, 170, 60),
		belly = lighten(col, 0.45), feathers = { { 0.7, 0.9, darken(col, 0.15) }, { 0.55, 0.8, lighten(col, 0.25) }, { 0.4, 0.7, darken(col, 0.3) } } })
	for _, x in ipairs({ -1, 1 }) do -- motas claras en los costados
		for j = 0, 2 do
			k.B(0.04, 0.12, 0.2, x * 0.69, 0.35 - j * 0.3, -0.3 + (j % 2) * 0.35, lighten(col, 0.4))
		end
	end
	for i = -1, 1 do -- plumas de la cola
		k.B(0.22, 0.12, 0.45, i * 0.24, -0.55, 0.7, i == 0 and darken(col, 0.2) or darken(col, 0.05), nil, CFrame.Angles(0.3, i * 0.25, 0))
	end
	-- plumas en "V" en la panza
	for i = 0, 2 do
		for _, x in ipairs({ -1, 1 }) do
			k.B(0.16, 0.06, 0.04, x * 0.12, -0.15 - i * 0.18, -0.6, darken(col, 0.1), nil, CFrame.Angles(0, 0, x * 0.5))
		end
	end
	for _, x in ipairs({ -1, 1 }) do -- penachos
		k.B(0.22, 0.4, 0.2, x * 0.52, 0.88, -0.1, darken(col, 0.2), nil, CFrame.Angles(0, 0, -x * 0.35))
	end
	-- birrete de graduado (búho SABIO)
	k.B(0.8, 0.22, 0.8, 0, 0.88, 0.05, INKC)
	k.B(1.2, 0.08, 1.2, 0, 1.03, 0.05, INKC, nil, CFrame.Angles(0, math.rad(45), 0))
	k.B(0.12, 0.08, 0.12, 0, 1.1, 0.05, GOLD, M.Neon)
	k.B(0.06, 0.45, 0.06, 0.5, 0.85, -0.25, GOLD, M.Neon)
end

DESIGNS.Unicorn = function(k, col)
	-- caballito blanco pastel: cuello alto, patas largas con cascos dorados, melena y cola arcoíris
	local pink = col
	col = lighten(col, 0.78)
	k.B(1.0, 0.85, 1.55, 0, 0, 0, col)
	legs4(k, 1.0, 1.55, -0.42, 0.28, 0.75, col, GOLD)
	k.B(0.5, 0.75, 0.5, 0, 0.6, -0.6, col, nil, CFrame.Angles(-0.25, 0, 0)) -- cuello
	k.B(0.8, 0.8, 0.9, 0, 1.15, -0.85, col)
	k.B(0.5, 0.36, 0.5, 0, 0.94, -1.45, WHITE) -- hocico alargado
	k.B(0.22, 0.05, 0.04, 0, 0.86, -1.71, C(150, 110, 130)) -- boquita
	for _, x in ipairs({ -1, 1 }) do
		local rot = CFrame.Angles(0, 0, math.rad(45))
		k.B(0.22, 0.22, 0.12, x * 0.28, 1.6, -0.7, col, nil, rot) -- orejas
		k.B(0.11, 0.11, 0.04, x * 0.28, 1.59, -0.77, pink, nil, rot)
		k.B(0.12, 0.05, 0.04, x * 0.3, 1.5, -1.36, INKC, nil, CFrame.Angles(0, 0, x * 0.4)) -- pestañas
	end
	k.Face(1.32, -1.3, 0.24, { mouth = false, eye = 0.2, eyeCol = C(70, 40, 110) })
	-- cuerno dorado en espiral
	for i = 0, 3 do
		local sz = 0.26 - i * 0.05
		k.B(sz, 0.2, sz, 0, 1.65 + i * 0.18, -1.05 - i * 0.05, i % 2 == 0 and GOLD or WHITE, M.Neon, CFrame.Angles(-0.25, i * 0.6, 0))
	end
	-- flequillo arcoíris en la frente
	for i = 1, 3 do
		k.B(0.16, 0.22, 0.1, (i - 2) * 0.17, 1.5, -1.33, RAINBOW[i * 2 - 1])
	end
	-- melena arcoíris por el cuello
	for i, c in ipairs(RAINBOW) do
		k.B(0.22, 0.24, 0.26, 0, 1.6 - i * 0.14, -0.45 + i * 0.06, c)
	end
	-- cola arcoíris
	for i, c in ipairs(RAINBOW) do
		k.B(0.28, 0.2, 0.26, 0, 0.3 - i * 0.12, 0.85 + i * 0.04, c)
	end
	-- mejillas rosadas extra y alitas pequeñas (toque mágico)
	for _, side in ipairs({ -1, 1 }) do
		k.Wing(side, 0.5, 0.25, -0.1, { { 0.55, 0.45, lighten(pink, 0.4) }, { 0.38, 0.35, pink } })
	end
end

DESIGNS.BabyDragon = function(k, col)
	dragon(k, { color = col, belly = C(255, 230, 120) })
end

DESIGNS.Beetle = function(k, col)
	-- escarabajo rinoceronte: caparazón brillante, cuerno grande y 6 patas
	k.B(1.4, 0.75, 1.5, 0, 0, 0.1, col, M.SmoothPlastic)
	k.B(1.2, 0.2, 1.3, 0, 0.47, 0.1, lighten(col, 0.15), M.SmoothPlastic)
	k.B(0.06, 0.96, 1.52, 0, 0.1, 0.1, darken(col, 0.6))
	k.B(0.3, 0.1, 0.3, 0.35, 0.6, -0.15, WHITE, M.Neon, nil, 0.4)
	k.B(0.9, 0.6, 0.55, 0, -0.05, -0.85, darken(col, 0.55))
	k.Face(0.0, -1.125, 0.24, { mouth = false, eye = 0.22, eyeCol = WHITE, blush = false })
	k.B(0.22, 0.45, 0.22, 0, 0.35, -1.05, darken(col, 0.4), nil, CFrame.Angles(-0.4, 0, 0)) -- cuerno
	k.B(0.16, 0.35, 0.16, 0, 0.7, -1.18, darken(col, 0.3), nil, CFrame.Angles(0.3, 0, 0))
	for _, x in ipairs({ -1, 1 }) do
		k.B(0.07, 0.45, 0.07, x * 0.25, 0.4, -1.0, INKC, nil, CFrame.Angles(-0.5, 0, -x * 0.4))
		for _, z in ipairs({ -0.45, 0.1, 0.6 }) do
			k.B(0.55, 0.13, 0.13, x * 0.82, -0.3, z, darken(col, 0.55), nil, CFrame.Angles(0, 0, -x * 0.55))
		end
	end
end

DESIGNS.Camel = function(k, col)
	k.B(1.15, 0.85, 1.6, 0, 0, 0, col)
	legs4(k, 1.15, 1.6, -0.42, 0.26, 0.8, col, darken(col, 0.35))
	k.B(0.85, 0.55, 0.5, 0, 0.6, -0.35, darken(col, 0.06)) -- joroba 1
	k.B(0.55, 0.25, 0.35, 0, 0.98, -0.35, darken(col, 0.06))
	k.B(0.85, 0.55, 0.5, 0, 0.6, 0.45, darken(col, 0.06)) -- joroba 2
	k.B(0.55, 0.25, 0.35, 0, 0.98, 0.45, darken(col, 0.06))
	-- manta roja con borde dorado entre las jorobas
	k.B(1.25, 0.5, 0.32, 0, 0.3, 0.05, C(210, 50, 60))
	k.B(1.27, 0.08, 0.34, 0, 0.1, 0.05, GOLD)
	-- cuello largo hacia adelante y cabeza
	k.B(0.42, 0.95, 0.42, 0, 0.75, -0.9, col, nil, CFrame.Angles(0.35, 0, 0))
	k.B(0.65, 0.6, 0.85, 0, 1.28, -1.25, col)
	k.B(0.55, 0.35, 0.3, 0, 1.12, -1.75, lighten(col, 0.25))
	k.B(0.3, 0.06, 0.04, 0, 1.03, -1.91, C(90, 40, 40))
	k.Face(1.42, -1.68, 0.2, { mouth = false, eye = 0.2 })
	for _, x in ipairs({ -1, 1 }) do
		k.B(0.16, 0.2, 0.12, x * 0.32, 1.65, -1.05, col)
	end
	k.B(0.12, 0.45, 0.12, 0, 0.0, 0.85, darken(col, 0.3)) -- colita
end

DESIGNS.Scorpion = function(k, col)
	local dark = darken(col, 0.25)
	for i = 0, 2 do -- cuerpo segmentado
		k.B(1.1 - i * 0.12, 0.5, 0.45, 0, 0, -0.35 + i * 0.45, i % 2 == 0 and col or dark)
	end
	k.B(0.9, 0.45, 0.5, 0, 0.05, -0.8, col)
	k.Face(0.12, -1.05, 0.2, { mouth = false, eye = 0.2, blush = false })
	-- tenazas
	for _, x in ipairs({ -1, 1 }) do
		k.B(0.22, 0.22, 0.55, x * 0.55, 0.0, -1.15, dark)
		k.B(0.4, 0.32, 0.4, x * 0.6, 0.05, -1.55, col)
		k.B(0.14, 0.18, 0.35, x * 0.48, 0.05, -1.85, dark)
		k.B(0.14, 0.18, 0.28, x * 0.72, 0.05, -1.82, dark)
		for _, z in ipairs({ -0.4, 0.05, 0.5 }) do
			k.B(0.5, 0.11, 0.11, x * 0.72, -0.25, z, dark, nil, CFrame.Angles(0, 0, -x * 0.6))
		end
	end
	-- cola que se arquea por encima
	local tail = { { 0.25, 0.75 }, { 0.6, 0.95 }, { 1.0, 1.0 }, { 1.35, 0.85 }, { 1.55, 0.55 } }
	for i, p in ipairs(tail) do
		k.B(0.34 - i * 0.02, 0.34 - i * 0.02, 0.34, 0, p[1], p[2], i % 2 == 0 and col or dark)
	end
	k.B(0.22, 0.38, 0.22, 0, 1.5, 0.28, C(255, 220, 80), M.Neon, CFrame.Angles(0.8, 0, 0))
end

DESIGNS.SunPhoenix = function(k, col)
	bird(k, { color = col, w = 1.1, h = 1.2, d = 1.0, beak = GOLD, belly = C(255, 220, 90),
		feathers = { { 1.25, 0.9, C(230, 50, 30) }, { 1.05, 0.8, col }, { 0.8, 0.7, C(255, 220, 60) } }, wingMat = M.Neon })
	for i = -1, 1 do -- cresta de fuego
		k.B(0.16, 0.6 - math.abs(i) * 0.15, 0.16, i * 0.17, 0.95, -0.1 + math.abs(i) * 0.1, i == 0 and C(255, 230, 80) or C(230, 50, 30),
			M.Neon, CFrame.Angles(0.2, 0, -i * 0.35))
	end
	for i = -1, 1 do -- plumas largas de la cola
		k.B(0.2, 0.12, 1.1, i * 0.22, -0.3 - math.abs(i) * 0.1, 0.95, i == 0 and C(255, 220, 60) or C(230, 50, 30), M.Neon,
			CFrame.Angles(0.25, i * 0.3, 0))
	end
	k.Fire(0, 0.9, 0, 1.6, col, C(255, 230, 120))
end

DESIGNS.Sphinx = function(k, col)
	-- leona echada, patas delanteras estiradas y tocado egipcio a rayas
	k.B(1.15, 0.7, 1.7, 0, -0.1, 0.15, col)
	for _, x in ipairs({ -1, 1 }) do
		k.B(0.32, 0.26, 0.85, x * 0.35, -0.32, -0.9, col)
		k.B(0.36, 0.3, 0.3, x * 0.5, -0.3, 0.75, darken(col, 0.05))
	end
	k.B(1.1, 1.05, 0.95, 0, 0.7, -0.6, col)
	k.Face(0.75, -1.08, 0.24, { eye = 0.24 })
	-- tocado: franjas azules y doradas a los lados y arriba
	for i = 0, 4 do
		local c = i % 2 == 0 and C(40, 90, 200) or GOLD
		for _, x in ipairs({ -1, 1 }) do
			k.B(0.16, 0.26, 0.8, x * 0.62, 0.95 - i * 0.26, -0.5, c)
		end
	end
	k.B(1.3, 0.14, 0.95, 0, 1.28, -0.55, C(40, 90, 200))
	k.B(1.0, 0.12, 0.8, 0, 1.41, -0.55, GOLD)
	k.B(0.14, 0.3, 0.1, 0, 1.3, -1.1, GOLD, M.Neon) -- cobra dorada en la frente
	k.B(0.16, 0.12, 0.1, 0, 1.47, -1.12, GOLD, M.Neon)
	k.B(0.24, 0.45, 0.12, 0, 0.1, -1.1, C(40, 90, 200)) -- barba ceremonial
	k.B(0.14, 0.6, 0.14, 0, 0.0, 1.1, col, nil, CFrame.Angles(0.5, 0, 0)) -- cola
	k.B(0.24, 0.24, 0.24, 0, 0.3, 1.3, darken(col, 0.35))
end

DESIGNS.GoldDragon = function(k, col)
	dragon(k, { color = col, belly = C(255, 245, 190), fly = true, wing = C(255, 225, 130), spike = C(255, 80, 80),
		horn = C(255, 250, 235) })
	-- corona con rubí
	for _, x in ipairs({ -1, 1 }) do
		k.B(1.0, 0.18, 0.12, 0, 1.65, -0.35 + x * 0.42, C(255, 235, 150))
		k.B(0.12, 0.18, 0.95, x * 0.45, 1.65, -0.35, C(255, 235, 150))
		for _, z in ipairs({ -1, 1 }) do
			k.B(0.16, 0.22, 0.16, x * 0.45, 1.85, -0.35 + z * 0.42, C(255, 235, 150))
		end
	end
	k.B(0.18, 0.18, 0.06, 0, 1.65, -0.8, C(255, 50, 80), M.Neon, CFrame.Angles(0, 0, math.rad(45)))
end

DESIGNS.Penguin = function(k, col)
	bird(k, { color = col, w = 1.1, h = 1.35, d = 1.0, belly = WHITE, beak = ORANGE, eye = 0.26, noFace = true,
		feathers = { { 0.5, 0.7, darken(col, 0.1) } } })
	k.B(0.85, 0.5, 0.06, 0, 0.25, -0.53, WHITE) -- máscara blanca
	k.Face(0.25, -0.56, 0.24, { mouth = false, eye = 0.24, blush = true })
	-- bufanda roja
	k.B(1.16, 0.2, 1.06, 0, -0.08, 0, C(220, 40, 50))
	k.B(0.24, 0.5, 0.08, 0.3, -0.35, -0.55, C(220, 40, 50))
	k.B(0.26, 0.08, 0.1, 0.3, -0.6, -0.55, WHITE)
	-- gorrito de lana
	k.B(0.8, 0.22, 0.8, 0, 0.78, 0, C(60, 140, 230))
	k.B(0.28, 0.28, 0.28, 0, 1.0, 0, WHITE)
end

DESIGNS.Walrus = function(k, col)
	-- morsa gordita: sin patas, con aletas, bigote y colmillos largos
	k.B(1.5, 1.0, 1.5, 0, 0, 0.1, col)
	k.B(1.2, 0.95, 0.75, 0, 0.45, -0.7, col)
	k.Studs(0, 0.925, -0.7, 1.0, 0.55, col)
	k.Face(0.62, -1.075, 0.3, { mouth = false, eye = 0.24 })
	k.B(0.85, 0.42, 0.35, 0, 0.22, -1.2, lighten(col, 0.3)) -- hocico
	k.B(0.24, 0.16, 0.06, 0, 0.42, -1.38, INKC)
	for _, x in ipairs({ -1, 1 }) do
		for j = 0, 2 do
			k.B(0.05, 0.05, 0.04, x * (0.18 + j * 0.1), 0.2 - j * 0.04, -1.39, darken(col, 0.4))
		end
		k.B(0.12, 0.55, 0.12, x * 0.2, -0.2, -1.25, C(255, 250, 235)) -- colmillos
		k.B(0.5, 0.12, 0.4, x * 0.75, -0.45, -0.4, darken(col, 0.15), nil, CFrame.Angles(0, x * 0.4, 0))
	end
	k.B(0.9, 0.12, 0.45, 0, -0.45, 1.0, darken(col, 0.15)) -- aleta de atrás
end

DESIGNS.Yeti = function(k, col)
	k.B(1.25, 1.3, 1.0, 0, 0, 0, col)
	k.B(1.1, 1.0, 0.95, 0, 1.1, -0.05, col)
	k.Studs(0, 1.6, -0.05, 0.9, 0.7, col)
	k.B(0.8, 0.65, 0.06, 0, 1.05, -0.55, C(120, 190, 255)) -- cara azul
	k.Face(1.15, -0.58, 0.2, { eye = 0.22, mouthCol = C(40, 40, 90) })
	for _, x in ipairs({ -1, 1 }) do
		k.B(0.2, 0.3, 0.2, x * 0.45, 1.72, 0.1, C(200, 220, 240))
		k.B(0.45, 1.15, 0.45, x * 0.86, -0.1, -0.05, col) -- brazos largos
		k.B(0.48, 0.3, 0.5, x * 0.86, -0.75, -0.08, C(120, 190, 255))
		k.B(0.42, 0.25, 0.55, x * 0.3, -0.78, -0.05, C(120, 190, 255)) -- pies
		for j = 0, 1 do -- mechones de pelo
			k.B(0.18, 0.18, 0.06, x * 0.35 - j * 0.1 * x, 0.3 - j * 0.3, -0.53, lighten(col, 0.3))
		end
	end
end

DESIGNS.IceDragon = function(k, col)
	dragon(k, { color = col, belly = C(220, 245, 255), fly = true, wing = C(170, 235, 255), wingMat = M.Glass,
		spike = C(200, 250, 255), spikeMat = M.Neon, eyeCol = C(20, 60, 120) })
	for _, x in ipairs({ -1, 1 }) do -- carámbanos en las mejillas
		k.B(0.16, 0.35, 0.16, x * 0.68, 0.75, -0.6, C(200, 250, 255), M.Neon, CFrame.Angles(0, 0, x * 0.2))
	end
end

DESIGNS.Crystal = function(k, col)
	-- gema flotante en forma de diamante, con carita y núcleo brillante
	local layers = { { 0.5, -0.9 }, { 0.9, -0.6 }, { 1.3, -0.25 }, { 1.45, 0.1 }, { 1.1, 0.45 }, { 0.6, 0.72 } }
	for i, l in ipairs(layers) do
		k.B(l[1], 0.36, l[1], 0, l[2], 0, i % 2 == 0 and col or lighten(col, 0.35), M.Glass, CFrame.Angles(0, math.rad(45), 0), 0.15)
	end
	k.B(0.6, 0.6, 0.6, 0, 0, 0, WHITE, M.Neon, CFrame.Angles(math.rad(45), math.rad(45), 0))
	k.Face(0.05, -0.8, 0.22, { eye = 0.22 })
	-- cristalitos chicos que giran (además de los de rareza)
	for i = 0, 2 do
		k.Orbiter(1.25, -0.2, 1.2, i * math.pi * 2 / 3, lighten(col, 0.4))
	end
end

DESIGNS.Salamander = function(k, col)
	-- ajolote: cuerpo largo y bajito, branquias rosadas, lunares y cola larga
	k.B(0.95, 0.6, 1.6, 0, 0, 0.2, col)
	k.B(1.1, 0.75, 0.9, 0, 0.15, -0.9, col)
	k.Face(0.25, -1.35, 0.28, { eye = 0.22 })
	for _, x in ipairs({ -1, 1 }) do
		for j = 0, 2 do -- branquias
			k.B(0.1, 0.4, 0.1, x * 0.6, 0.35 + j * 0.15, -0.75 + j * 0.12, C(255, 110, 170), M.Neon,
				CFrame.Angles(0, 0, -x * (0.9 - j * 0.35)))
		end
	end
	for _, p in ipairs({ { 0.3, 0.3, 0.0 }, { -0.25, 0.3, 0.45 }, { 0.1, 0.3, 0.75 }, { -0.3, 0.52, -0.95 } }) do
		k.B(0.18, 0.06, 0.18, p[1], p[2] + 0.02, p[3], C(255, 220, 60)) -- lunares
	end
	legs4(k, 1.1, 1.4, -0.3, 0.22, 0.22, darken(col, 0.15))
	for i = 1, 4 do -- cola larga
		local sz = 0.5 - i * 0.07
		k.B(sz * 0.6, sz, 0.38, 0, -0.05 + i * 0.02, 0.95 + i * 0.35, i % 2 == 0 and col or darken(col, 0.1))
	end
end

DESIGNS.Golem = function(k, col)
	local lava = C(255, 150, 40)
	k.B(1.5, 1.35, 1.2, 0, 0, 0, col)
	k.B(0.9, 0.7, 0.8, 0, 0.95, -0.15, col)
	k.Studs(0, 1.3, -0.15, 0.8, 0.6, col)
	k.Face(0.98, -0.55, 0.2, { eye = 0.2, eyeCol = lava, eyeGlow = true, blush = false, mouthCol = lava })
	-- grietas de lava y núcleo
	k.B(0.36, 0.36, 0.06, 0, 0.15, -0.62, lava, M.Neon, CFrame.Angles(0, 0, math.rad(45)))
	k.B(0.06, 0.55, 0.04, 0.45, -0.15, -0.62, lava, M.Neon, CFrame.Angles(0, 0, 0.4))
	k.B(0.45, 0.06, 0.04, -0.4, -0.35, -0.62, lava, M.Neon)
	-- rocas sueltas encima
	k.B(0.35, 0.3, 0.35, 0.5, 0.75, 0.25, darken(col, 0.2))
	k.B(0.3, 0.25, 0.3, -0.45, 0.72, 0.3, lighten(col, 0.1))
	for _, x in ipairs({ -1, 1 }) do -- puños grandes y piernas cortas
		k.B(0.45, 0.85, 0.45, x * 1.0, 0.05, -0.05, darken(col, 0.1))
		k.B(0.6, 0.55, 0.6, x * 1.02, -0.6, -0.1, lighten(col, 0.1))
		k.B(0.12, 0.12, 0.04, x * 1.02, -0.55, -0.42, lava, M.Neon)
		k.B(0.5, 0.35, 0.55, x * 0.38, -0.85, 0, darken(col, 0.2))
	end
end

DESIGNS.MagmaDragon = function(k, col)
	dragon(k, { color = darken(col, 0.35), belly = C(255, 170, 40), bellyMat = M.Neon, fly = true, wing = C(255, 120, 30),
		wingMat = M.Neon, spike = C(255, 200, 60), eyeCol = C(255, 220, 80), eyeGlow = true })
	k.Fire(0, 1.6, -0.3, 1.6, C(255, 100, 20), C(255, 220, 80))
end

DESIGNS.Titan = function(k, col)
	DESIGNS.Golem(k, darken(col, 0.45))
	-- corona y llamas en la cabeza
	for _, x in ipairs({ -1, 1 }) do
		k.B(0.95, 0.16, 0.12, 0, 1.42, -0.15 + x * 0.4, GOLD, M.Neon)
		k.B(0.12, 0.16, 0.9, x * 0.42, 1.42, -0.15, GOLD, M.Neon)
		k.B(0.15, 0.25, 0.15, x * 0.42, 1.62, -0.55, GOLD, M.Neon)
		k.B(0.15, 0.25, 0.15, x * 0.42, 1.62, 0.25, GOLD, M.Neon)
		k.B(0.35, 0.5, 0.3, x * 0.62, 0.95, 0.05, C(255, 80, 40), M.Neon) -- hombreras de lava
	end
	k.Fire(0, 1.6, -0.15, 2.0, C(255, 60, 30), C(255, 200, 60))
end

DESIGNS.Comet = function(k, col)
	-- roca de hielo con cráteres y una estela que sale hacia atrás
	k.B(1.2, 1.1, 1.1, 0, 0, 0, col)
	k.B(0.9, 0.9, 1.25, 0, 0, 0, lighten(col, 0.2))
	k.Studs(0, 0.55, 0, 0.8, 0.7, col)
	for _, p in ipairs({ { 0.35, 0.3 }, { -0.4, -0.25 }, { 0.3, -0.35 } }) do
		k.B(0.2, 0.2, 0.06, p[1], p[2], -0.64, darken(col, 0.25))
	end
	k.Face(0.05, -0.62, 0.22, { eye = 0.24 })
	for i = 1, 5 do -- estela
		local sz = 0.9 - i * 0.14
		k.B(sz, sz, 0.4, 0, 0.05 * i, 0.55 + i * 0.36, i % 2 == 0 and C(150, 220, 255) or WHITE, M.Neon, nil, 0.1 + i * 0.12)
	end
	k.Fire(0, 0, 0.6, 1.6, C(120, 200, 255), WHITE)
end

DESIGNS.Nebula = function(k, col)
	-- nube cósmica de cubos de colores con estrellitas
	k.B(1.15, 1.0, 1.0, 0, 0, 0, col)
	k.Face(0.05, -0.5, 0.22, { eye = 0.24, eyeCol = WHITE, eyeGlow = true })
	local cloud = { { 0.65, 0.35, 0.1, C(255, 120, 220) }, { -0.65, 0.3, 0.05, C(110, 140, 255) }, { 0.2, 0.62, 0.15, C(200, 120, 255) },
		{ -0.35, -0.45, 0.2, C(255, 120, 220) }, { 0.5, -0.4, 0.25, C(110, 140, 255) }, { -0.25, 0.55, 0.35, C(150, 220, 255) } }
	for _, c in ipairs(cloud) do
		k.B(0.6, 0.6, 0.6, c[1], c[2], c[3], c[4], M.Neon, nil, 0.35)
	end
	for _, p in ipairs({ { 0.85, 0.7, -0.2 }, { -0.9, -0.1, -0.3 }, { 0.1, -0.75, -0.3 }, { -0.55, 0.85, 0 } }) do
		k.B(0.14, 0.14, 0.14, p[1], p[2], p[3], C(255, 240, 120), M.Neon, CFrame.Angles(0, 0, math.rad(45)))
	end
	for _, side in ipairs({ -1, 1 }) do
		k.Wing(side, 0.58, 0.1, 0.1, { { 0.55, 0.6, C(200, 140, 255) } }, M.Neon)
	end
end

DESIGNS.BlackHole = function(k, col)
	-- esfera oscura con horizonte morado que gira
	k.B(1.2, 1.2, 1.2, 0, 0, 0, col)
	k.B(1.0, 1.0, 1.3, 0, 0, 0, darken(col, 0.4))
	k.Face(0.1, -0.67, 0.24, { eye = 0.26, eyeCol = C(200, 120, 255), eyeGlow = true, blush = false, mouthCol = C(200, 120, 255) })
	for i = 0, 9 do
		k.Orbiter(1.15, 0, 2.2, i * math.pi / 5, i % 2 == 0 and C(170, 80, 255) or C(255, 120, 220))
	end
end

DESIGNS.CosmicGod = function(k, col)
	-- ser de luz: cuerpo blanco con bordes dorados, estrella en el pecho, aureola y grandes alas
	k.B(1.1, 1.2, 0.9, 0, 0, 0, col)
	k.B(1.15, 0.12, 0.95, 0, -0.45, 0, GOLD, M.Neon)
	k.B(1.0, 0.95, 0.9, 0, 1.05, -0.05, col)
	k.Studs(0, 1.525, -0.05, 0.8, 0.7, GOLD)
	k.Face(1.1, -0.5, 0.22, { eye = 0.24, eyeCol = C(90, 160, 255), eyeGlow = true })
	k.B(0.4, 0.4, 0.06, 0, 0.15, -0.47, C(255, 230, 90), M.Neon, CFrame.Angles(0, 0, math.rad(45)))
	k.B(0.4, 0.4, 0.06, 0, 0.15, -0.48, C(255, 250, 200), M.Neon)
	k.Halo(2.05, -0.05, 0.5, 14, C(255, 230, 120))
	for _, x in ipairs({ -1, 1 }) do
		k.Wing(x, 0.55, 0.4, 0.2, { { 1.35, 0.8, WHITE }, { 1.1, 0.65, C(255, 240, 180) }, { 0.8, 0.5, GOLD } }, M.Neon)
	end
	k.B(0.8, 0.6, 0.12, 0, -0.75, 0.2, C(255, 240, 180), M.Neon, nil, 0.3) -- estela de luz abajo
end

DESIGNS.StarDragon = function(k, col)
	dragon(k, { color = col, belly = C(160, 140, 255), fly = true, wing = C(150, 110, 255), wingMat = M.Neon, spike = C(255, 240, 140),
		eyeCol = C(255, 240, 140), eyeGlow = true })
	-- constelación: estrellitas sobre el cuerpo
	for _, p in ipairs({ { 0.4, 0.3, -0.67 }, { -0.35, -0.1, -0.67 }, { 0.6, 1.3, -0.5 }, { -0.5, 0.2, 0.66 }, { 0.3, -0.2, 0.66 } }) do
		k.B(0.1, 0.1, 0.06, p[1], p[2], p[3], C(255, 245, 160), M.Neon)
	end
	k.Halo(2.35, -0.3, 0.5, 14, C(255, 230, 120)) -- aureola redonda
	k.Fire(0, 1.6, -0.3, 1.4, C(150, 110, 255), C(255, 240, 160))
end


---------------------------------------------------------------------------
-- v16: BOSQUE ENCANTADO
---------------------------------------------------------------------------
DESIGNS.Mushling = function(k, col)
	-- hongo con patitas: tallo crema con carita y sombrero escalonado con puntitos
	local stem = C(250, 240, 220)
	k.B(0.95, 0.9, 0.9, 0, 0, 0, stem)
	k.Face(0.05, -0.46, 0.22, { eye = 0.24 })
	k.B(1.7, 0.4, 1.7, 0, 0.62, 0, col)
	k.B(1.3, 0.32, 1.3, 0, 0.98, 0, col)
	k.B(0.8, 0.25, 0.8, 0, 1.26, 0, col)
	for _, p in ipairs({ { 0.7, -0.7 }, { -0.72, 0.2 }, { 0.15, 0.74 }, { -0.4, -0.74 }, { 0.74, 0.45 } }) do
		k.B(0.24, 0.06, 0.24, p[1], 0.84, p[2], WHITE)
	end
	for _, p in ipairs({ { 0.45, -0.5 }, { -0.45, 0.4 } }) do
		k.B(0.22, 0.06, 0.22, p[1], 1.16, p[2], WHITE)
	end
	k.B(0.3, 0.2, 0.05, 0.42, 0.62, -0.86, WHITE)
	k.B(0.24, 0.18, 0.05, -0.45, 0.66, -0.86, WHITE)
	for _, x in ipairs({ -1, 1 }) do
		k.B(0.32, 0.25, 0.42, x * 0.25, -0.55, -0.05, darken(stem, 0.15))
	end
end

DESIGNS.Deer = function(k, col)
	-- cervatillo con manchitas blancas, patas largas y astas
	local antler = C(235, 215, 170)
	k.B(0.95, 0.8, 1.45, 0, 0, 0, col)
	for _, p in ipairs({ { 0.3, 0.2 }, { -0.25, -0.3 }, { 0.1, 0.5 }, { -0.33, 0.42 }, { 0.32, -0.45 } }) do
		k.B(0.16, 0.04, 0.16, p[1], 0.41, p[2], C(255, 245, 225))
	end
	legs4(k, 0.95, 1.45, -0.4, 0.24, 0.7, darken(col, 0.1), C(60, 40, 30))
	k.B(0.45, 0.7, 0.45, 0, 0.6, -0.55, col, nil, CFrame.Angles(-0.25, 0, 0))
	k.B(0.8, 0.75, 0.85, 0, 1.1, -0.8, col)
	k.B(0.5, 0.35, 0.4, 0, 0.92, -1.35, lighten(col, 0.35))
	k.B(0.18, 0.13, 0.06, 0, 1.02, -1.56, INKC)
	k.Face(1.25, -1.23, 0.24, { mouth = false, eye = 0.22 })
	for _, x in ipairs({ -1, 1 }) do
		k.B(0.36, 0.18, 0.12, x * 0.52, 1.3, -0.7, col, nil, CFrame.Angles(0, 0, x * 0.3))
		k.B(0.1, 0.45, 0.1, x * 0.22, 1.68, -0.75, antler)
		k.B(0.25, 0.1, 0.1, x * 0.33, 1.86, -0.75, antler)
		k.B(0.1, 0.28, 0.1, x * 0.44, 2.0, -0.75, antler)
		k.B(0.1, 0.2, 0.1, x * 0.24, 2.0, -0.75, antler)
	end
	k.B(0.3, 0.3, 0.2, 0, 0.25, 0.8, WHITE)
end

DESIGNS.Fairy = function(k, col)
	-- hadita con vestido de hojas, alas de luz, antenas y su lucecita de luciérnaga
	local skin = C(255, 225, 200)
	local hair = C(255, 220, 100)
	k.B(0.7, 0.8, 0.6, 0, -0.15, 0, C(120, 220, 140))
	k.B(0.95, 0.22, 0.85, 0, -0.55, 0, C(90, 200, 120))
	k.B(0.95, 0.9, 0.85, 0, 0.65, 0, skin)
	k.Face(0.6, -0.43, 0.2, { eye = 0.22 })
	k.B(1.05, 0.35, 0.95, 0, 1.15, 0.05, hair)
	k.B(1.05, 0.5, 0.2, 0, 0.85, 0.42, hair)
	k.B(0.3, 0.55, 0.3, 0, 0.6, 0.62, hair)
	for i = 0, 3 do -- flor en la cabeza
		k.B(0.22, 0.08, 0.22, math.cos(i * math.pi / 2) * 0.16, 1.37, math.sin(i * math.pi / 2) * 0.16 - 0.1, C(255, 140, 200))
	end
	k.B(0.14, 0.1, 0.14, 0, 1.4, -0.1, C(255, 240, 120), M.Neon)
	for _, side in ipairs({ -1, 1 }) do
		k.Wing(side, 0.3, 0.5, 0.35, { { 1.0, 0.75, lighten(col, 0.35) }, { 0.75, 0.55, col } }, M.Neon)
		k.B(0.06, 0.5, 0.06, side * 0.2, 1.55, -0.05, INKC, nil, CFrame.Angles(0, 0, -side * 0.3))
		k.B(0.14, 0.14, 0.14, side * 0.3, 1.8, -0.05, col, M.Neon)
	end
	k.B(0.3, 0.3, 0.3, 0, -0.3, 0.45, col, M.Neon)
end

DESIGNS.Treant = function(k, col)
	-- arbolito que camina: tronco con cara tallada, ojos que brillan, copa con flores y brazos de rama
	local leaf = C(70, 160, 70)
	k.B(1.1, 1.5, 1.0, 0, 0.2, 0, col)
	for _, x in ipairs({ -0.35, 0.38 }) do
		k.B(0.08, 1.2, 0.05, x, 0.1, -0.52, darken(col, 0.3))
	end
	k.B(0.72, 0.52, 0.05, 0, 0.55, -0.51, darken(col, 0.45))
	k.Face(0.55, -0.54, 0.2, { eye = 0.22, eyeCol = C(160, 255, 120), eyeGlow = true, blush = false, mouth = false })
	k.B(0.3, 0.08, 0.05, 0, 0.2, -0.53, C(60, 35, 20))
	k.B(1.9, 0.9, 1.7, 0, 1.35, 0, leaf)
	k.B(1.4, 0.7, 1.3, 0, 1.95, 0.05, lighten(leaf, 0.12))
	k.B(0.8, 0.5, 0.8, 0, 2.4, 0, lighten(leaf, 0.2))
	for _, p in ipairs({ { 0.6, 1.55, -0.86, C(255, 120, 160) }, { -0.55, 1.3, -0.86, C(255, 240, 120) }, { 0.1, 2.0, -0.66, C(255, 120, 160) } }) do
		k.B(0.22, 0.22, 0.06, p[1], p[2], p[3], p[4])
	end
	for _, side in ipairs({ -1, 1 }) do
		k.B(0.7, 0.22, 0.22, side * 0.85, 0.45, 0, col, nil, CFrame.Angles(0, 0, side * 0.5))
		k.B(0.38, 0.38, 0.38, side * 1.18, 0.72, 0, leaf)
		k.B(0.38, 0.45, 0.55, side * 0.3, -0.75, -0.08, darken(col, 0.15))
	end
end

DESIGNS.ForestSpirit = function(k, col)
	-- espíritu de luz: cuerpo brillante, astas de luz, alas de hoja y aureola redonda
	local light = C(220, 255, 240)
	k.B(1.1, 1.2, 1.0, 0, 0, 0, col, M.Neon, nil, 0.3)
	k.B(0.8, 0.9, 0.7, 0, 0, 0, lighten(col, 0.5), M.Neon)
	k.Face(0.2, -0.52, 0.24, { eye = 0.26, eyeCol = C(20, 60, 50), blush = false, mouth = false })
	for _, x in ipairs({ -1, 1 }) do
		k.B(0.1, 0.6, 0.1, x * 0.3, 0.85, 0, light, M.Neon, CFrame.Angles(0, 0, -x * 0.25))
		k.B(0.35, 0.1, 0.1, x * 0.5, 1.05, 0, light, M.Neon)
		k.B(0.1, 0.35, 0.1, x * 0.65, 1.2, 0, light, M.Neon)
		k.B(0.1, 0.3, 0.1, x * 0.4, 1.3, 0, light, M.Neon)
		k.Wing(x, 0.5, 0.1, 0.1, { { 0.9, 0.7, col }, { 0.65, 0.5, lighten(col, 0.4) } }, M.Neon)
	end
	for i = 1, 4 do
		k.B(0.3 - i * 0.04, 0.06, 0.4 - i * 0.05, 0, -0.5 - i * 0.12, 0.3 + i * 0.25, C(120, 220, 110), nil, CFrame.Angles(0, i * 0.6, 0))
	end
	k.Halo(1.6, 0, 0.45, 12, C(220, 255, 200))
end

DESIGNS.Kitsune = function(k, col)
	-- zorro blanco con marcas rojas, cascabel dorado y NUEVE colas con punta de fuego azul
	local red = C(230, 60, 70)
	k.B(1.0, 0.8, 1.3, 0, 0, 0, col)
	k.B(1.25, 1.0, 1.0, 0, 0.8, -0.55, col)
	k.Studs(0, 1.3, -0.55, 0.9, 0.6, col)
	k.B(0.6, 0.38, 0.35, 0, 0.55, -1.2, col)
	k.B(0.18, 0.14, 0.06, 0, 0.68, -1.4, INKC)
	k.Face(0.95, -1.05, 0.3, { mouth = false, eyeCol = C(200, 40, 60) })
	for _, x in ipairs({ -1, 1 }) do
		local rot = CFrame.Angles(0, 0, math.rad(45))
		k.B(0.45, 0.45, 0.2, x * 0.4, 1.32, -0.45, col, nil, rot)
		k.B(0.22, 0.22, 0.04, x * 0.4, 1.3, -0.56, red, nil, rot)
		k.B(0.26, 0.06, 0.04, x * 0.3, 1.15, -1.06, red)
	end
	k.B(0.1, 0.26, 0.04, 0, 1.12, -1.06, red)
	k.B(1.05, 0.14, 0.15, 0, 0.33, -0.95, red)
	k.B(0.24, 0.24, 0.08, 0, 0.18, -1.02, GOLD, M.Neon)
	legs4(k, 1.0, 1.3, -0.4, 0.28, 0.4, col)
	for n = 1, 9 do
		local a = (n - 5) * 0.3
		local v = Vector3.new(math.sin(a) * 0.9, 0.75, 0.6).Unit
		local rot = CFrame.lookAt(Vector3.zero, v)
		local base = Vector3.new(0, 0.15, 0.6)
		local m, t = base + v * 0.55, base + v * 1.1
		k.B(0.3, 0.3, 0.8, m.X, m.Y, m.Z, col, nil, rot)
		k.B(0.34, 0.34, 0.3, t.X, t.Y, t.Z, C(110, 190, 255), M.Neon, rot)
	end
end

---------------------------------------------------------------------------
-- v16: REINO DULCE
---------------------------------------------------------------------------
DESIGNS.GummyBear = function(k, col)
	-- osito de gomita (se ve un poquito transparente)
	local function g(sx, sy, sz, px, py, pz, c)
		return k.B(sx, sy, sz, px, py, pz, c or col, M.SmoothPlastic, nil, 0.15)
	end
	g(1.1, 1.1, 0.9, 0, 0, 0)
	g(0.6, 0.6, 0.08, 0, -0.05, -0.47, lighten(col, 0.35))
	g(1.2, 1.0, 0.95, 0, 1.0, -0.05)
	g(0.55, 0.35, 0.3, 0, 0.78, -0.62, lighten(col, 0.2))
	k.B(0.18, 0.12, 0.06, 0, 0.88, -0.78, darken(col, 0.5))
	k.Face(1.15, -0.53, 0.3, { mouth = false, eye = 0.22 })
	for _, x in ipairs({ -1, 1 }) do
		g(0.35, 0.35, 0.25, x * 0.5, 1.6, -0.05)
		g(0.3, 0.55, 0.3, x * 0.68, 0.15, -0.1)
		g(0.38, 0.4, 0.42, x * 0.3, -0.72, -0.05)
	end
end

DESIGNS.Cupcake = function(k, col)
	-- cupcake: capacillo a rayas, crema en espiral, grageas y una cereza
	local wrap = C(120, 200, 255)
	k.B(1.1, 0.8, 1.1, 0, -0.2, 0, wrap)
	for i = -2, 2 do
		k.B(0.08, 0.8, 0.05, i * 0.22, -0.2, -0.56, lighten(wrap, 0.45))
	end
	k.B(1.3, 0.4, 1.3, 0, 0.35, 0, col)
	k.B(1.0, 0.35, 1.0, 0, 0.72, 0, lighten(col, 0.15))
	k.B(0.65, 0.3, 0.65, 0, 1.03, 0, lighten(col, 0.3))
	k.B(0.35, 0.35, 0.35, 0, 1.35, 0, C(230, 30, 60))
	k.B(0.05, 0.3, 0.05, 0.05, 1.65, 0, C(80, 140, 60), nil, CFrame.Angles(0, 0, -0.3))
	k.Face(-0.12, -0.56, 0.26, { eye = 0.24 })
	local sprinkles = { C(255, 230, 80), C(110, 220, 255), C(140, 230, 120), WHITE, C(255, 120, 80) }
	for n, p in ipairs({ { 0.56, -0.58 }, { -0.58, -0.2 }, { 0.2, 0.58 }, { -0.4, 0.58 }, { 0.58, 0.3 }, { -0.1, -0.58 } }) do
		k.B(0.2, 0.06, 0.08, p[1], 0.57, p[2], sprinkles[(n - 1) % #sprinkles + 1], nil, CFrame.Angles(0, n * 1.3, 0))
	end
	for _, x in ipairs({ -1, 1 }) do
		k.B(0.3, 0.22, 0.36, x * 0.3, -0.71, -0.05, darken(wrap, 0.1))
	end
end

DESIGNS.CottonSheep = function(k, col)
	-- oveja de algodón de azúcar: lana en bolitas de dos tonos, carita crema
	local face = C(255, 232, 215)
	local light = lighten(col, 0.35)
	k.B(1.3, 1.0, 1.4, 0, 0, 0, col)
	for n, p in ipairs({ { 0.45, 0.4, 0.3, 0.6 }, { -0.45, 0.4, -0.2, 0.6 }, { 0, 0.58, 0.45, 0.55 }, { 0.5, -0.05, -0.52, 0.5 },
		{ -0.5, 0.05, 0.55, 0.55 }, { 0.1, 0.5, -0.4, 0.5 } }) do
		k.B(p[4], p[4], p[4], p[1], p[2], p[3], n % 2 == 0 and col or light)
	end
	k.B(0.75, 0.7, 0.6, 0, 0.35, -0.85, face)
	k.B(0.9, 0.35, 0.5, 0, 0.78, -0.8, light)
	k.Face(0.35, -1.16, 0.18, { eye = 0.2 })
	for _, x in ipairs({ -1, 1 }) do
		k.B(0.4, 0.15, 0.25, x * 0.52, 0.5, -0.8, face, nil, CFrame.Angles(0, 0, x * 0.3))
	end
	k.B(0.35, 0.22, 0.12, 0.3, 0.98, -0.95, C(130, 210, 255)) -- moñito
	legs4(k, 1.1, 1.2, -0.5, 0.25, 0.4, C(240, 200, 220))
end

DESIGNS.Gingerbread = function(k, col)
	-- galleta de jengibre con glaseado blanco y botones de caramelo
	k.B(1.0, 1.0, 0.55, 0, 0, 0, col)
	k.B(1.15, 1.0, 0.6, 0, 1.0, 0, col)
	k.Face(1.08, -0.31, 0.25, { eye = 0.22, mouth = false })
	k.B(0.45, 0.07, 0.04, 0, 0.8, -0.32, WHITE)
	k.B(0.07, 0.1, 0.04, -0.24, 0.85, -0.32, WHITE)
	k.B(0.07, 0.1, 0.04, 0.24, 0.85, -0.32, WHITE)
	for n, c in ipairs({ C(230, 40, 60), C(90, 200, 90), C(255, 215, 60) }) do
		k.B(0.2, 0.2, 0.06, 0, 0.3 - (n - 1) * 0.3, -0.3, c)
	end
	for i = -2, 2 do -- glaseado en zigzag arriba de la cabeza
		k.B(0.2, 0.06, 0.62, i * 0.22, 1.45 + (i % 2) * 0.05, 0, WHITE)
	end
	for _, x in ipairs({ -1, 1 }) do
		k.B(0.5, 0.35, 0.45, x * 0.72, 0.2, 0, col, nil, CFrame.Angles(0, 0, x * 0.3))
		k.B(0.06, 0.38, 0.48, x * 0.94, 0.29, 0, WHITE, nil, CFrame.Angles(0, 0, x * 0.3))
		k.B(0.4, 0.5, 0.5, x * 0.27, -0.72, 0, col)
		k.B(0.42, 0.06, 0.52, x * 0.27, -0.86, 0, WHITE)
	end
end

DESIGNS.JellyKing = function(k, col)
	-- rey gelatina: cubo transparente con cereza adentro, corona y capa
	k.B(1.4, 1.2, 1.3, 0, 0, 0, col, M.Glass, nil, 0.35)
	k.B(1.2, 0.15, 1.1, 0, -0.62, 0, darken(col, 0.2), M.SmoothPlastic, nil, 0.2)
	k.B(0.45, 0.45, 0.45, 0.25, -0.2, 0.1, C(230, 40, 70))
	k.B(0.05, 0.35, 0.05, 0.3, 0.12, 0.1, C(80, 140, 60))
	k.Face(0.15, -0.67, 0.3, { eye = 0.26 })
	k.B(1.0, 0.25, 0.9, 0, 0.73, 0, GOLD)
	for _, x in ipairs({ -0.38, 0, 0.38 }) do
		k.B(0.2, 0.32, 0.2, x, 1.0, -0.3, GOLD)
		k.B(0.2, 0.32, 0.2, x, 1.0, 0.3, GOLD)
	end
	k.B(0.16, 0.16, 0.05, 0, 0.73, -0.46, C(255, 60, 120), M.Neon)
	k.B(1.3, 0.95, 0.1, 0, 0.0, 0.72, C(200, 40, 70))
	k.B(1.32, 0.16, 0.14, 0, 0.45, 0.72, WHITE)
end

DESIGNS.CandyDragon = function(k, col)
	dragon(k, { color = col, belly = WHITE, horn = C(255, 230, 90), spike = C(130, 230, 255), wing = C(150, 220, 255), fly = true })
	-- grageas de colores sobre el lomo
	for n, p in ipairs({ { 0.35, 0.51, 0.2 }, { -0.3, 0.51, -0.25 }, { 0.15, 0.51, 0.5 }, { -0.4, 0.51, 0.35 } }) do
		k.B(0.2, 0.06, 0.08, p[1], p[2], p[3], ({ C(255, 230, 80), C(110, 220, 255), C(140, 230, 120), WHITE })[n], nil, CFrame.Angles(0, n * 1.2, 0))
	end
	-- paleta en la punta de la cola (círculo de cubitos)
	for i = 0, 7 do
		local a = i / 8 * math.pi * 2
		k.B(0.16, 0.16, 0.1, math.cos(a) * 0.28, 0.75 + math.sin(a) * 0.28, 2.05, i % 2 == 0 and C(255, 90, 150) or WHITE)
	end
	k.B(0.2, 0.2, 0.12, 0, 0.75, 2.05, C(255, 230, 80))
end

---------------------------------------------------------------------------
-- v16: PALACIO CELESTIAL
---------------------------------------------------------------------------
DESIGNS.CloudPuff = function(k, col)
	-- nubecita esponjosa que suelta gotitas de lluvia
	k.B(1.4, 0.9, 1.0, 0, 0, 0, col)
	for _, p in ipairs({ { -0.55, 0.35, 0.05, 0.7 }, { 0.5, 0.4, 0.05, 0.8 }, { 0, 0.6, 0.15, 0.7 }, { -0.85, -0.05, 0.05, 0.5 }, { 0.85, -0.05, 0.05, 0.55 } }) do
		k.B(p[4], p[4], p[4] * 0.9, p[1], p[2], p[3], p[4] > 0.6 and col or C(225, 235, 255))
	end
	k.Face(0, -0.51, 0.26, { eye = 0.22 })
	for i = -1, 1 do
		k.B(0.1, 0.18, 0.1, i * 0.35, -0.62 - math.abs(i) * 0.12, 0, C(120, 190, 255), M.Neon)
	end
end

DESIGNS.Pegasus = function(k, col)
	-- caballo alado blanco con melena celeste, cascos dorados y grandes alas de plumas
	local mane = C(140, 200, 255)
	k.B(1.0, 0.85, 1.55, 0, 0, 0, col)
	legs4(k, 1.0, 1.55, -0.42, 0.28, 0.7, col, GOLD)
	k.B(0.5, 0.75, 0.5, 0, 0.6, -0.6, col, nil, CFrame.Angles(-0.25, 0, 0))
	k.B(0.8, 0.8, 0.9, 0, 1.15, -0.85, col)
	k.B(0.5, 0.36, 0.5, 0, 0.94, -1.45, lighten(col, 0.3))
	for _, x in ipairs({ -1, 1 }) do
		k.B(0.08, 0.06, 0.04, x * 0.1, 1.0, -1.71, C(150, 140, 170))
		local rot = CFrame.Angles(0, 0, math.rad(45))
		k.B(0.22, 0.22, 0.12, x * 0.28, 1.6, -0.7, col, nil, rot)
	end
	k.Face(1.32, -1.3, 0.24, { mouth = false, eye = 0.2, eyeCol = C(40, 70, 140) })
	for i = 1, 5 do
		k.B(0.22, 0.24, 0.26, 0, 1.62 - i * 0.14, -0.45 + i * 0.06, i % 2 == 0 and mane or lighten(mane, 0.4))
		k.B(0.26, 0.2, 0.26, 0, 0.3 - i * 0.12, 0.85 + i * 0.04, i % 2 == 0 and mane or lighten(mane, 0.4))
	end
	for _, side in ipairs({ -1, 1 }) do
		k.Wing(side, 0.5, 0.3, 0, { { 1.35, 0.8, WHITE }, { 1.05, 0.65, C(230, 240, 255) }, { 0.75, 0.5, lighten(mane, 0.5) } })
	end
end

DESIGNS.SkyWhale = function(k, col)
	-- ballena que nada entre las nubes, con panza blanca, aletas y chorrito de agua
	k.B(1.3, 1.1, 1.9, 0, 0, 0, col)
	k.B(1.0, 0.35, 1.6, 0, -0.55, -0.1, C(235, 245, 255))
	for i = 0, 3 do
		k.B(1.02, 0.05, 0.06, 0, -0.73, -0.65 + i * 0.35, lighten(col, 0.45))
	end
	k.Studs(0, 0.55, 0.1, 1.0, 1.2, col)
	k.Face(0.1, -0.96, 0.4, { eye = 0.22 })
	k.B(0.7, 0.6, 0.7, 0, 0.1, 1.25, col)
	k.B(1.4, 0.18, 0.5, 0, 0.35, 1.62, darken(col, 0.1))
	for _, side in ipairs({ -1, 1 }) do
		k.Wing(side, 0.65, -0.25, -0.2, { { 0.6, 0.45, darken(col, 0.1) } })
	end
	k.B(0.14, 0.5, 0.14, 0, 0.85, -0.4, C(170, 230, 255), M.Neon, nil, 0.3)
	for _, x in ipairs({ -1, 0, 1 }) do
		k.B(0.16, 0.16, 0.16, x * 0.22, 1.15 - math.abs(x) * 0.12, -0.4, C(190, 235, 255), M.Neon, nil, 0.2)
	end
end

DESIGNS.Griffin = function(k, col)
	-- grifo: cabeza de águila blanca, cuerpo de león dorado y alas de plumas
	local feather = C(250, 245, 235)
	k.B(1.05, 0.9, 1.5, 0, 0, 0, col)
	legs4(k, 1.05, 1.5, -0.45, 0.3, 0.4, col)
	for _, x in ipairs({ -1, 1 }) do
		k.B(0.34, 0.12, 0.42, x * 0.33, -0.86, -0.62, C(240, 200, 60))
	end
	k.B(1.15, 0.35, 0.5, 0, 0.4, -0.62, feather)
	k.B(1.0, 1.0, 0.95, 0, 0.85, -0.75, feather)
	k.B(0.5, 0.3, 0.45, 0, 0.75, -1.4, C(255, 200, 50))
	k.B(0.3, 0.2, 0.2, 0, 0.58, -1.55, C(230, 170, 40))
	k.Face(1.0, -1.23, 0.26, { mouth = false, eye = 0.22, eyeCol = C(60, 40, 20), blush = false })
	for _, x in ipairs({ -1, 1 }) do
		k.B(0.15, 0.35, 0.15, x * 0.35, 1.45, -0.55, feather, nil, CFrame.Angles(0.3, 0, -x * 0.3))
		k.Wing(x, 0.5, 0.35, 0.1, { { 1.3, 0.8, C(150, 100, 60) }, { 1.05, 0.65, C(190, 140, 90) }, { 0.75, 0.5, feather } })
	end
	k.B(0.18, 0.18, 0.8, 0, 0.15, 1.1, col, nil, CFrame.Angles(0.5, 0, 0))
	k.B(0.35, 0.35, 0.35, 0, 0.5, 1.48, darken(col, 0.4))
end

DESIGNS.Thunderbird = function(k, col)
	-- ave del trueno: azul tormenta con rayos amarillos que brillan
	local bolt = C(255, 230, 70)
	bird(k, { color = col, w = 1.3, h = 1.35, d = 1.2, belly = C(120, 150, 240), beak = bolt, feet = bolt,
		feathers = { { 1.25, 0.85, col }, { 1.0, 0.7, bolt }, { 0.75, 0.55, lighten(col, 0.35) } }, wingMat = M.SmoothPlastic })
	-- rayo en el pecho (zigzag)
	for n, p in ipairs({ { 0.1, 0.05 }, { -0.05, -0.12 }, { 0.08, -0.29 }, { -0.07, -0.46 } }) do
		k.B(0.22, 0.17, 0.06, p[1], p[2], -0.64, bolt, M.Neon, CFrame.Angles(0, 0, n % 2 == 0 and 0.5 or -0.5))
	end
	-- cresta de rayos
	for i = -1, 1 do
		k.B(0.14, 0.5 - math.abs(i) * 0.12, 0.14, i * 0.18, 0.92, 0.05 + math.abs(i) * 0.1, bolt, M.Neon, CFrame.Angles(-0.3, 0, -i * 0.4))
	end
	-- cola larga
	for i = 1, 3 do
		k.B(0.5 - i * 0.08, 0.12, 0.45, 0, -0.1 - i * 0.05, 0.6 + i * 0.35, i % 2 == 1 and col or bolt)
	end
	k.Fire(0, 0.9, 0.05, 1.2, C(120, 170, 255), bolt)
end

DESIGNS.CelestialDragon = function(k, col)
	-- dragón celestial: blanco perlado, cuernos dorados, alas de luz, aureola ARCOÍRIS redonda
	dragon(k, { color = col, belly = C(255, 230, 150), fly = true, wing = C(255, 235, 170), wingMat = M.Neon, spike = C(140, 220, 255),
		horn = GOLD, eyeCol = C(90, 170, 255), eyeGlow = true })
	k.Halo(2.4, -0.3, 0.55, 18, RAINBOW)
	-- nubecitas bajo las patas
	for _, p in ipairs({ { -0.6, -0.85, -0.4 }, { 0.6, -0.85, -0.4 }, { 0, -0.95, 0.4 } }) do
		k.B(0.6, 0.3, 0.5, p[1], p[2], p[3], WHITE, nil, nil, 0.1)
	end
	k.Fire(0, 1.6, -0.3, 1.4, C(255, 240, 180), C(170, 220, 255))
end

local FLOAT = {
	SunPhoenix = true, GoldDragon = true, IceDragon = true, MagmaDragon = true, StarDragon = true,
	Crystal = true, Comet = true, Nebula = true, BlackHole = true, CosmicGod = true,
	Fairy = true, ForestSpirit = true, CloudPuff = true, Pegasus = true, SkyWhale = true, Griffin = true,
	Thunderbird = true, CelestialDragon = true, CandyDragon = true,
}

local function sparkleColor(golden, order, rarity)
	return golden and ColorSequence.new(C(255, 220, 80))
		or (order >= 7 and ColorSequence.new({
			ColorSequenceKeypoint.new(0, RAINBOW[1]), ColorSequenceKeypoint.new(0.33, RAINBOW[3]),
			ColorSequenceKeypoint.new(0.66, RAINBOW[5]), ColorSequenceKeypoint.new(1, RAINBOW[6]),
		}) or ColorSequence.new(rarity.Color))
end

---------------------------------------------------------------------------
-- Armado final + efectos de rareza
---------------------------------------------------------------------------
-- preview = true: versión para íconos (ViewportFrame), sin luces, fuego ni rastro
-- v21: SKIN — cambia color/material del cuerpo (no los ojos ni los adornos de rareza)
local function applySkin(model, root, s, skinId)
	local sk = skinId and Config.Skins[skinId]
	if not sk then
		return nil
	end
	local mat = sk.Mat and Enum.Material[sk.Mat]
	local painted = {}
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") and p ~= root and p.Transparency < 0.9 and not p:GetAttribute("NoFoot") then
			local thin = math.min(p.Size.X, p.Size.Y, p.Size.Z) <= 0.07 * s -- ojos, brillos y boca: se quedan igual
			if not thin then
				if sk.Tint then
					p.Color = p.Color:Lerp(sk.Tint, p.Material == M.Neon and 0.5 or 0.8)
				end
				if mat and p.Material ~= M.Neon then
					p.Material = mat
					p.Reflectance = sk.Mat == "Metal" and 0.2 or 0
					if sk.Mat == "Glass" then
						p.Transparency = math.max(p.Transparency, 0.15)
					end
				end
				table.insert(painted, p)
			end
		end
	end
	return painted
end

local function makePet(petId, golden, parent, preview, skinId)
	local def = Config.Pets[petId]
	local design = DESIGNS[petId]
	if not def then
		return nil
	end
	local rarity = Config.Rarities[def.Rarity]
	local order = rarity.Order
	local s = (0.7 + order * 0.08) * (golden and 1.1 or 1) -- cuanto más rara, más grande

	local model = Instance.new("Model")
	model.Name = petId

	-- root: pieza invisible en el centro del cuerpo (todo va soldado a ella)
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.one * 0.2
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.CanQuery = false
	root.CanTouch = false
	root.CastShadow = false
	root.Parent = model
	model.PrimaryPart = root

	local k = newKit(model, root, s, golden)
	if design then
		design(k, def.Color)
	else
		DESIGNS.Bunny(k, def.Color)
	end

	-- medidas de la figura (en studs, relativas al centro): suelo, techo y ancho
	local minY, maxY, maxX, topZ = 0, 0, 0, 0
	for _, p in ipairs(model:GetChildren()) do
		if p:IsA("BasePart") and p ~= root and not p:GetAttribute("NoFoot") and p.Transparency < 0.9 then
			local rel = root.CFrame:ToObjectSpace(p.CFrame)
			local h = p.Size / 2
			for _, cx in ipairs({ -1, 1 }) do
				for _, cy in ipairs({ -1, 1 }) do
					for _, cz in ipairs({ -1, 1 }) do
						local v = rel * Vector3.new(cx * h.X, cy * h.Y, cz * h.Z)
						minY = math.min(minY, v.Y)
						maxX = math.max(maxX, math.abs(v.X))
						if v.Y > maxY then
							maxY, topZ = v.Y, rel.Position.Z
						end
					end
				end
			end
		end
	end

	-- si el diseño no marcó patas, se usan las piezas que tocan el suelo a los costados (pies)
	if #k.limbs == 0 and not FLOAT[petId] then
		for _, p in ipairs(model:GetChildren()) do
			if p:IsA("BasePart") and p ~= root and p.Transparency < 0.9 and p.Size.X < 0.8 * s then
				local rel = root.CFrame:ToObjectSpace(p.CFrame)
				local bottom = rel.Position.Y - p.Size.Y / 2
				if bottom < minY + 0.12 * s and math.abs(rel.Position.X) > 0.12 * s then
					local gx = rel.Position.X > 0 and 1 or -1
					table.insert(k.limbs, { part = p, gx = gx, gz = 0,
						pivot = CFrame.new(rel.Position.X, rel.Position.Y + p.Size.Y / 2, rel.Position.Z) })
				end
			end
		end
	end
	-- las patas pasan de soldadura fija a una articulada (para poder moverlas)
	local limbs = {}
	for _, l in ipairs(k.limbs) do
		local wc = l.part:FindFirstChildOfClass("WeldConstraint")
		if wc and wc.Part0 == root then
			local rel = root.CFrame:ToObjectSpace(l.part.CFrame)
			wc:Destroy()
			local weld = Instance.new("Weld")
			weld.Part0 = root
			weld.Part1 = l.part
			weld.C0 = rel
			weld.Parent = l.part
			-- cuadrúpedos: patas en diagonal van juntas (trote); bípedos: izquierda/derecha
			local sign = l.gz ~= 0 and l.gx * l.gz or l.gx
			table.insert(limbs, { weld = weld, pivot = l.pivot, base = l.pivot:Inverse() * rel, sign = sign })
		end
	end

	-- ===== EFECTOS DE RAREZA (cuanto más rara, más majestuosa) =====
	-- (las piezas también se ven en los íconos del inventario y al abrir huevos)
	local rcol = golden and GOLD or rarity.Color
	local orbits = ({ 0, 0, 0, 0, 2, 3, 4 })[order] or 0
	for i = 1, orbits do
		local col = order >= 7 and RAINBOW[(i - 1) % #RAINBOW + 1] or rarity.Color
		k.Orbiter(1.6, 0.9 + (i % 2) * 0.35, 1.6, (i - 1) * math.pi * 2 / orbits, golden and GOLD or col, 0.32, true)
	end
	-- Épico+: anillo mágico de chispitas girando a los pies
	if order >= 4 then
		local n = order >= 6 and 12 or 8
		for i = 1, n do
			k.Orbiter(1.35 + order * 0.05, minY / s + 0.15, -0.9, (i - 1) * math.pi * 2 / n, i % 2 == 0 and lighten(rcol, 0.5) or rcol, 0.24)
		end
	end
	-- Legendario+: aureola redonda flotando sobre la cabeza (gira y sube/baja)
	local halo
	if (order >= 5 or (golden and order >= 3)) and (not k.hasHalo or order >= 7) then
		local center = Instance.new("Part")
		center.Name = "Aureola"
		center.Size = Vector3.one * 0.1
		center.Transparency = 1
		center.Anchored = false
		center.Massless = true
		center.CanCollide = false
		center.CanQuery = false
		center.CanTouch = false
		center:SetAttribute("NoFoot", true)
		local base = CFrame.new(0, maxY + 0.3 * s, topZ)
		center.CFrame = root.CFrame * base
		center.Parent = model
		local weld = Instance.new("Weld")
		weld.Part0 = root
		weld.Part1 = center
		weld.C0 = base
		weld.Parent = center
		halo = { weld = weld, base = base, parts = {} }
		local rings = k.hasHalo and 0 or (order >= 6 and 2 or 1) -- (si el diseño ya trae aureola, solo se pone la corona)
		for ring = 1, rings do
			local r = (ring == 1 and 0.55 or 0.75) * math.clamp(maxX / s, 0.8, 1.3)
			local n = ring == 1 and 20 or 26
			for i = 0, n - 1 do
				local ang = i / n * math.pi * 2
				local col = order >= 7 and not golden and RAINBOW[i % #RAINBOW + 1] or (ring == 1 and GOLD or lighten(rcol, 0.25))
				local part = k.Ball(0.15, math.cos(ang) * r, (ring - 1) * 0.12, math.sin(ang) * r, col, M.Neon, center)
				part:SetAttribute("NoFoot", true)
				table.insert(halo.parts, part)
			end
		end
		-- Secreto: una corona de puntas sobre la aureola
		if order >= 7 then
			for i = 0, 4 do
				local ang = i / 5 * math.pi * 2
				local part = k.B(0.07, 0.3, 0.07, math.cos(ang) * 0.3, 0.2, math.sin(ang) * 0.3, WHITE, M.Neon, CFrame.Angles(0, -ang, 0.3), nil, center)
				table.insert(halo.parts, part)
				local tip = k.Ball(0.13, math.cos(ang) * 0.36, 0.36, math.sin(ang) * 0.36, RAINBOW[i % #RAINBOW + 1], M.Neon, center)
				table.insert(halo.parts, tip)
			end
		end
	end
	-- Mítico+: alas de luz (si no tiene alas propias)
	if order >= 6 and #k.wings == 0 then
		local before = {}
		for _, c in ipairs(model:GetChildren()) do
			before[c] = true
		end
		local wc = golden and GOLD or (order >= 7 and C(200, 255, 255) or lighten(rarity.Color, 0.35))
		for _, side in ipairs({ -1, 1 }) do
			k.Wing(side, math.max(0.3, maxX / s * 0.7), 0.35, 0.35, {
				{ 1.4, 0.7, wc }, { 1.1, 0.55, lighten(wc, 0.3) }, { 0.8, 0.45, lighten(wc, 0.55) },
			}, M.Neon)
		end
		for _, c in ipairs(model:GetChildren()) do
			if not before[c] and c:IsA("BasePart") then
				c.Transparency = 0.12
				c:SetAttribute("NoFoot", true)
			end
		end
	end

	local painted = applySkin(model, root, s, skinId)
	local skin = skinId and Config.Skins[skinId]
	local pet = {
		model = model, root = root, wings = k.wings, orbiters = k.orbiters, s = s, limbs = limbs, halo = halo, order = order,
		phase = math.random() * 10, float = FLOAT[petId] == true, foot = -minY, rainbow = order >= 7 and not golden,
		skinParts = skin and skin.Rainbow and painted or nil,
	}
	if skin and skin.Rainbow and painted then
		for j, p in ipairs(painted) do
			p.Color = Color3.fromHSV((j * 0.07) % 1, 0.6, 1)
		end
	end
	if preview then
		model.Parent = parent
		return pet
	end
	-- (el efecto de la skin se agrega abajo, solo en el mundo)

	for _, f in ipairs(k.fires or {}) do
		local fire = Instance.new("Fire")
		fire.Size = f.size * s
		fire.Heat = 4
		fire.Color = golden and GOLD or f.col
		fire.SecondaryColor = f.col2 or WHITE
		fire.Parent = f.att
	end

	-- rastro mágico (Poco común en adelante)
	if order >= 2 or golden then
		local a0 = Instance.new("Attachment")
		a0.Position = Vector3.new(0, 0.3 * s, 0.4 * s)
		a0.Parent = root
		local a1 = Instance.new("Attachment")
		a1.Position = Vector3.new(0, -0.3 * s, 0.4 * s)
		a1.Parent = root
		local trail = Instance.new("Trail")
		trail.Attachment0 = a0
		trail.Attachment1 = a1
		trail.Lifetime = 0.2 + order * 0.06
		trail.Color = (order >= 7 and not golden) and ColorSequence.new({
			ColorSequenceKeypoint.new(0, RAINBOW[1]), ColorSequenceKeypoint.new(0.25, RAINBOW[3]), ColorSequenceKeypoint.new(0.5, RAINBOW[4]),
			ColorSequenceKeypoint.new(0.75, RAINBOW[5]), ColorSequenceKeypoint.new(1, RAINBOW[6]),
		}) or ColorSequence.new(golden and GOLD or lighten(rarity.Color, 0.3), golden and GOLD or rarity.Color)
		trail.Transparency = NumberSequence.new(0.45, 1)
		trail.LightEmission = 0.8
		trail.FaceCamera = true
		trail.Parent = root
	end
	-- luz (Raro en adelante)
	if order >= 3 or golden then
		local pl = Instance.new("PointLight")
		pl.Color = golden and C(255, 225, 150) or lighten(def.Color, 0.6)
		pl.Range = 5 + order
		pl.Brightness = golden and 1.2 or 0.8
		pl.Parent = root
		pet.light = pl
	end
	-- destellos (Raro: pocos; Épico en adelante: muchos)
	if order >= 3 or golden then
		local sparkle = Instance.new("ParticleEmitter")
		sparkle.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		sparkle.Color = sparkleColor(golden, order, rarity)
		sparkle.Size = NumberSequence.new(0.35 * s, 0)
		sparkle.Lifetime = NumberRange.new(0.6, 1)
		sparkle.Rate = order == 3 and not golden and 1.5 or 2 + order * 2
		sparkle.Speed = NumberRange.new(0.5, 1.5)
		sparkle.SpreadAngle = Vector2.new(180, 180)
		sparkle.LightEmission = 1
		sparkle.Parent = root
	end
	-- aura suave (Mítico en adelante)
	if order >= 6 then
		local aura = Instance.new("ParticleEmitter")
		aura.Texture = "rbxasset://textures/particles/smoke_main.dds"
		aura.Color = ColorSequence.new(golden and GOLD or rarity.Color)
		aura.Size = NumberSequence.new(1.6 * s, 2.4 * s)
		aura.Transparency = NumberSequence.new(0.75, 1)
		aura.Lifetime = NumberRange.new(0.8, 1.2)
		aura.Rate = 6
		aura.Speed = NumberRange.new(0.2, 0.5)
		aura.LightEmission = 1
		aura.LockedToPart = true
		aura.Parent = root
	end
	-- polvo mágico que sube desde los pies (Legendario en adelante)
	if order >= 5 or golden then
		local att = Instance.new("Attachment")
		att.Position = Vector3.new(0, minY, 0)
		att.Parent = root
		local motes = Instance.new("ParticleEmitter")
		motes.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		motes.Color = sparkleColor(golden, order, rarity)
		motes.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.3, 0.22 * s), NumberSequenceKeypoint.new(1, 0) })
		motes.Lifetime = NumberRange.new(1.2, 1.8)
		motes.Rate = 4 + (order - 5) * 4
		motes.Speed = NumberRange.new(1.2, 2.2)
		motes.SpreadAngle = Vector2.new(25, 25)
		motes.EmissionDirection = Enum.NormalId.Top
		motes.Shape = Enum.ParticleEmitterShape.Disc
		motes.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
		motes.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
		motes.LightEmission = 1
		motes.Parent = att
	end
	-- estrellas que estallan de vez en cuando (Mítico y Secreto)
	if order >= 6 then
		local stars = Instance.new("ParticleEmitter")
		stars.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		stars.Color = sparkleColor(golden, order, rarity)
		stars.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7 * s), NumberSequenceKeypoint.new(1, 0) })
		stars.Lifetime = NumberRange.new(0.5, 0.8)
		stars.Rate = 0
		stars.Speed = NumberRange.new(5, 8)
		stars.SpreadAngle = Vector2.new(180, 180)
		stars.LightEmission = 1
		stars.Drag = 4
		stars.Parent = root
		pet.burst = stars
	end

	-- efecto de la skin
	if skin and skin.Fx then
		local col = skin.FxColor or C(255, 255, 255)
		local seq = skin.Rainbow and ColorSequence.new({
			ColorSequenceKeypoint.new(0, RAINBOW[1]), ColorSequenceKeypoint.new(0.33, RAINBOW[3]), ColorSequenceKeypoint.new(0.66, RAINBOW[5]),
			ColorSequenceKeypoint.new(1, RAINBOW[6]) }) or ColorSequence.new(col)
		if skin.Fx == "Fire" then
			local fire = Instance.new("Fire")
			fire.Size = 3 * s
			fire.Heat = 5
			fire.Color = col
			fire.SecondaryColor = col:Lerp(WHITE, 0.5)
			fire.Parent = root
		else
			local e = Instance.new("ParticleEmitter")
			e.Color = seq
			e.LightEmission = skin.Fx == "Smoke" and 0.4 or 1
			e.Texture = skin.Fx == "Smoke" and "rbxasset://textures/particles/smoke_main.dds" or "rbxasset://textures/particles/sparkles_main.dds"
			e.Size = skin.Fx == "Smoke" and NumberSequence.new(1.2 * s, 2 * s) or NumberSequence.new(0.4 * s, 0)
			e.Transparency = skin.Fx == "Smoke" and NumberSequence.new(0.6, 1) or NumberSequence.new(0)
			e.Lifetime = NumberRange.new(0.8, 1.4)
			e.Rate = skin.Fx == "Smoke" and 5 or 8
			e.Speed = NumberRange.new(0.5, 1.5)
			e.SpreadAngle = Vector2.new(180, 180)
			if skin.Fx == "Snow" then
				e.Acceleration = Vector3.new(0, -3, 0)
				e.Color = ColorSequence.new(WHITE)
			end
			e.Parent = root
		end
	end

	model.Parent = parent or folder
	return pet
end

local function rebuild(player)
	clear(player)
	local rec = { pets = {} }
	records[player] = rec
	local ids = player:GetAttribute("Pets") or ""
	for entry in string.gmatch(ids, "[^,]+") do
		local base, skinId = string.match(entry, "^([^|]+)|?(.*)$")
		local golden = string.sub(base, -1) == "*"
		local id = golden and string.sub(base, 1, -2) or base
		local pet = makePet(id, golden, nil, nil, skinId ~= "" and skinId or nil)
		if pet then
			table.insert(rec.pets, pet)
		end
	end
end

local function track(player)
	rebuild(player)
	player:GetAttributeChangedSignal("Pets"):Connect(function()
		rebuild(player)
	end)
end

-- Ícono 3D de una mascota: un ViewportFrame que llena "parent".
-- Se usa en las tarjetas de Mascotas, el Índice y al abrir huevos.
function PetVisuals.Preview(parent, petId, golden, props, skinId)
	local vp = Instance.new("ViewportFrame")
	vp.Name = "PetPreview"
	vp.BackgroundTransparency = 1
	vp.Size = UDim2.fromScale(1, 1)
	vp.Ambient = Color3.fromRGB(175, 175, 185)
	vp.LightColor = Color3.new(1, 1, 1)
	vp.LightDirection = Vector3.new(-0.5, -1, 0.7)
	for key, v in pairs(props or {}) do
		vp[key] = v
	end
	local pet = makePet(petId, golden, vp, true, skinId)
	if not pet then
		vp:Destroy()
		return nil
	end
	-- encuadre automático según el tamaño real de la figura
	local cf, size = pet.model:GetBoundingBox()
	local radius = size.Magnitude / 2
	local d = radius / math.tan(math.rad(20)) * 0.9
	local center = cf.Position
	local cam = Instance.new("Camera")
	cam.FieldOfView = 40
	cam.CFrame = CFrame.lookAt(center + Vector3.new(-math.sin(0.6) * d, 0.3 * d, -math.cos(0.6) * d), center)
	cam.Parent = vp
	vp.CurrentCamera = cam
	vp.Parent = parent
	return vp
end

-- Modelo 3D suelto de una mascota (lo usa FotoEstudio para sacar fotos en Studio)
function PetVisuals.BuildModel(parent, petId, golden, skinId)
	local pet = makePet(petId, golden, parent, true, skinId)
	return pet and pet.model
end

function PetVisuals.Init()
	folder = Instance.new("Folder")
	folder.Name = "ClientPets"
	folder.Parent = workspace

	for _, p in ipairs(Players:GetPlayers()) do
		track(p)
	end
	Players.PlayerAdded:Connect(track)
	Players.PlayerRemoving:Connect(clear)

	-- rayo hacia abajo para encontrar el suelo real (ignora personajes y mascotas)
	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.RespectCanCollide = true
	local ignore = {}

	RunService.RenderStepped:Connect(function(dt)
		local t = os.clock()
		table.clear(ignore)
		table.insert(ignore, folder)
		table.insert(ignore, workspace.CurrentCamera)
		for _, p in ipairs(Players:GetPlayers()) do
			if p.Character then
				table.insert(ignore, p.Character)
			end
		end
		rayParams.FilterDescendantsInstances = ignore

		for player, rec in pairs(records) do
			local char = player.Character
			local root = char and char:FindFirstChild("HumanoidRootPart")
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			local hip = (hum and hum.RigType == Enum.HumanoidRigType.R15) and hum.HipHeight or 2
			local feetY = root and root.Position.Y - hip - root.Size.Y / 2
			local moving = root and root.AssemblyLinearVelocity.Magnitude > 2
			local n = #rec.pets
			for i, pet in ipairs(rec.pets) do
				if root then
					-- se reparten en arco detrás del jugador
					local angle = (i - (n + 1) / 2) * 0.75
					local pos = (root.CFrame * CFrame.new(math.sin(angle) * 4.3, 0, 3.2 + math.cos(angle) * 1.4)).Position
					local tilt, pitch, yawOff = 0, 0, 0
					local swing = 0 -- ángulo de las patas
					if pet.float then
						-- VOLANDO: flotan, se inclinan hacia adelante al avanzar y se ladean en las curvas
						local bob = math.sin(t * (moving and 4 or 2.5) + pet.phase) * (moving and 0.25 or 0.35)
						pos = Vector3.new(pos.X, root.Position.Y + 1.3 + bob, pos.Z)
						pitch = moving and -0.22 or math.sin(t * 1.3 + pet.phase) * 0.05
						tilt = math.sin(t * 2 + pet.phase) * 0.1 + (pet.turn or 0)
						swing = math.sin(t * 2 + pet.phase) * 0.25 -- patitas colgando
					else
						-- suelo real bajo la mascota (plataformas incluidas)
						local ground = feetY
						local hit = workspace:Raycast(Vector3.new(pos.X, feetY + 4, pos.Z), Vector3.new(0, -12, 0), rayParams)
						if hit then
							ground = hit.Position.Y
						end
						local lift
						if moving then
							if #pet.limbs > 0 then
								-- CAMINANDO: patas al trote, rebote suave y cabeceo
								local w = t * 11 + pet.phase
								swing = math.sin(w) * 0.65
								lift = math.abs(math.sin(w)) * 0.28
								pitch = math.sin(w * 2) * 0.04
								tilt = math.sin(w) * 0.05
							else
								-- sin patas: van a saltitos
								local w = t * 9 + pet.phase
								lift = math.abs(math.sin(w)) * 0.9
								tilt = math.sin(w) * 0.08
							end
						else
							-- QUIETA: respira, mira a los lados y de vez en cuando da un saltito de alegría
							lift = (math.sin(t * 2.2 + pet.phase) + 1) * 0.04
							yawOff = math.sin(t * 0.6 + pet.phase) * 0.35
							pitch = math.sin(t * 2.2 + pet.phase) * 0.025
							local c = (t + pet.phase * 3) % 6
							if c < 0.5 then
								lift += math.sin(c / 0.5 * math.pi) * 0.7
								swing = math.sin(c / 0.5 * math.pi) * 0.3
							end
						end
						pos = Vector3.new(pos.X, ground + pet.foot + lift, pos.Z)
					end
					local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
					if look.Magnitude < 0.01 then
						look = Vector3.new(0, 0, -1)
					end
					-- giro (para ladearse en las curvas cuando vuelan)
					local yaw = math.atan2(-look.X, -look.Z)
					if pet.lastYaw then
						local d = (yaw - pet.lastYaw + math.pi) % (math.pi * 2) - math.pi
						pet.turn = math.clamp((pet.turn or 0) * 0.9 + d * 4, -0.45, 0.45)
					end
					pet.lastYaw = yaw
					local target = CFrame.lookAt(pos, pos + look.Unit) * CFrame.Angles(0, yawOff, 0) * CFrame.Angles(pitch, 0, tilt)
					if (pet.root.Position - pos).Magnitude > 40 then
						pet.root.CFrame = target -- recién creada o teletransporte: aparece directo
					else
						pet.root.CFrame = pet.root.CFrame:Lerp(target, math.min(1, dt * 10))
					end
					-- patas
					for _, l in ipairs(pet.limbs) do
						l.weld.C0 = l.pivot * CFrame.Angles(swing * l.sign, 0, 0) * l.base
					end
				end
				-- aureola: gira despacio y sube/baja; en las Secretas cambia de color
				local halo = pet.halo
				if halo then
					halo.weld.C0 = halo.base * CFrame.new(0, math.sin(t * 2 + pet.phase) * 0.1 * pet.s, 0) * CFrame.Angles(0, t * 1.2, 0)
					if pet.rainbow then
						for j, hp in ipairs(halo.parts) do
							hp.Color = Color3.fromHSV((t * 0.3 + j / #halo.parts) % 1, 0.7, 1)
						end
					end
				end
				-- luz que late (Legendario en adelante)
				if pet.light and pet.order >= 5 then
					pet.light.Brightness = 0.8 + math.sin(t * 3 + pet.phase) * 0.35
				end
				-- estallido de estrellas cada pocos segundos (Mítico y Secreto)
				if pet.burst and t - (pet.lastBurst or 0) > (pet.order >= 7 and 2.5 or 4) then
					pet.lastBurst = t
					pet.burst:Emit(pet.order >= 7 and 12 or 7)
				end
				-- aleteo (las alas descansan un poco levantadas)
				for _, w in ipairs(pet.wings) do
					-- en reposo las alas van levantadas en "V" para que se vean también de lado
					local fast = pet.float and moving
					local flap = (pet.float and 0.8 or 0.45) + math.sin(t * (fast and 13 or pet.float and 8 or 16) + pet.phase) * (fast and 0.6 or pet.float and 0.4 or 0.3)
					w.weld.C0 = w.edge * CFrame.Angles(0, 0, w.side * flap) * w.tail
				end
				-- skin arcoíris: los colores van cambiando
				if pet.skinParts then
					for j, sp in ipairs(pet.skinParts) do
						sp.Color = Color3.fromHSV((t * 0.2 + j * 0.07) % 1, 0.6, 1)
					end
				end
				-- perlas y destellos que giran
				for j, o in ipairs(pet.orbiters) do
					o.weld.C0 = CFrame.Angles(0, t * o.speed + o.phase, 0) * CFrame.new(o.r, o.h + math.sin(t * 3 + j) * 0.12 * pet.s, 0)
						* CFrame.Angles(t * 2, t * 3, 0)
					if pet.rainbow then
						o.part.Color = Color3.fromHSV((t * 0.25 + j / #pet.orbiters) % 1, 0.75, 1)
					end
				end
			end
		end
	end)
end

return PetVisuals
