--[[
	PetVisuals — dibuja (solo en el cliente, sin coste de red) las mascotas
	equipadas de TODOS los jugadores como FIGURITAS DE BLOQUES estilo juguete:
	cabeza grande con studs encima, cuerpo cuadrado, patitas, ojos de píxel
	con brillo, mejillas y rasgos de bloques según el animal (orejas, pico,
	cuernos, alas que aletean, colas, coronas...).
	Las que caminan van saltando detrás de su dueño; las que tienen alas
	grandes (o son cósmicas) flotan.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local PetVisuals = {}
local records = {} -- [player] = { pets = { ... } }
local folder

local M = Enum.Material

-- Rasgos de cada mascota (se combinan sobre el cuerpo base de bloques)
-- Legs2 / Legs6 / NoLegs cambian las patas (por defecto 4). Float = flota.
local LOOKS = {
	Bunny = { "LongEars", "PuffTail" },
	Chick = { "Legs2", "Beak", "SmallWings", "Tuft" },
	Fox = { "PointyEars", "BushyTail", "Muzzle" },
	Owl = { "Legs2", "PointyEars", "Beak", "SmallWings", "BigEyes" },
	Unicorn = { "Horn", "PointyEars", "Mane" },
	BabyDragon = { "Snout", "Horns", "SmallWings", "Spikes", "DragonTail" },
	GoldDragon = { "Snout", "Horns", "Wings", "Spikes", "Crown", "DragonTail" },
	StarDragon = { "Snout", "Horns", "Wings", "Halo", "Flame", "DragonTail" },

	Beetle = { "Legs6", "Antennae", "Shell" },
	Camel = { "RoundEars", "Hump", "PuffTail", "Muzzle" },
	Scorpion = { "Legs6", "Pincers", "StingerTail" },
	SunPhoenix = { "Beak", "Wings", "Flame", "Tuft", "Legs2" },
	Sphinx = { "PointyEars", "Crown", "Mane" },

	Penguin = { "Legs2", "Beak", "SmallWings", "Tummy" },
	Walrus = { "Tusks", "RoundEars", "Muzzle" },
	Yeti = { "RoundEars", "Horns", "Arms", "Tummy" },
	IceDragon = { "Snout", "Horns", "Wings", "Spikes", "DragonTail" },
	Crystal = { "NoLegs", "Float", "Gem", "Spikes" },

	Salamander = { "RoundEars", "Spikes", "DragonTail" },
	Golem = { "Arms", "Spikes", "Cracks" },
	MagmaDragon = { "Snout", "Horns", "Wings", "Flame", "Spikes", "DragonTail" },
	Titan = { "Horns", "Flame", "Crown", "Arms", "Cracks" },

	Comet = { "NoLegs", "Float", "Flame", "Ring" },
	Nebula = { "NoLegs", "Float", "Ring", "SmallWings" },
	BlackHole = { "NoLegs", "Float", "Ring" },
	CosmicGod = { "Halo", "Wings", "Float" },
}

local function has(list, key)
	for _, v in ipairs(list) do
		if v == key then
			return true
		end
	end
	return false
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

local function lighten(c, k)
	return c:Lerp(Color3.new(1, 1, 1), k)
end
local function darken(c, k)
	return c:Lerp(Color3.new(0, 0, 0), k)
end

-- Construye el modelo. Todas las piezas van soldadas a "root" (el cuerpo, anclado):
-- mover root mueve toda la mascota. Las alas usan Weld para poder aletear.
-- preview = true: versión para íconos (ViewportFrame), sin luces, partículas ni rastro
local function makePet(petId, golden, parent, preview)
	local def = Config.Pets[petId]
	if not def then
		return nil
	end
	local looks = LOOKS[petId] or {}
	local rarity = Config.Rarities[def.Rarity]
	local s = (0.62 + rarity.Order * 0.06) * (golden and 1.12 or 1) -- las raras (y doradas) un poco más grandes
	local color = golden and def.Color:Lerp(Color3.fromRGB(255, 200, 40), 0.65) or def.Color
	local dark = (color.R + color.G + color.B) / 3 < 0.25
	local light = (color.R + color.G + color.B) / 3 > 0.85
	local accent = dark and Color3.fromRGB(150, 110, 255) or (light and Color3.fromRGB(255, 190, 220) or lighten(color, 0.55))
	local shadeCol = darken(color, light and 0.12 or 0.22)
	local legs = has(looks, "NoLegs") and 0 or has(looks, "Legs2") and 2 or has(looks, "Legs6") and 6 or 4
	local floating = has(looks, "Float") or has(looks, "Wings")

	local model = Instance.new("Model")
	model.Name = petId

	-- cuerpo (pieza raíz)
	local bodySize = Vector3.new(1.3, 1.0, 1.3)
	if has(looks, "Arms") then
		bodySize = Vector3.new(1.5, 1.2, 1.3)
	end
	local root = Instance.new("Part")
	root.Name = "Body"
	root.Size = bodySize * s
	root.Color = color
	root.Material = M.Plastic
	root.Anchored = true
	root.CanCollide = false
	root.CanQuery = false
	root.CanTouch = false
	root.CastShadow = false
	root.TopSurface = Enum.SurfaceType.Smooth
	root.BottomSurface = Enum.SurfaceType.Smooth
	root.Parent = model
	model.PrimaryPart = root

	local function piece(props)
		local p = Instance.new(props.Class or "Part")
		p.Anchored = false
		p.Massless = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Material = props.Material or M.Plastic
		p.Color = props.Color or color
		p.Transparency = props.Transparency or 0
		if props.Shape then
			p.Shape = props.Shape
		end
		p.Size = props.Size * s
		local base = props.Attach or root
		p.CFrame = base.CFrame * props.Offset
		p.Parent = model
		if props.Motor then
			local w = Instance.new("Weld")
			w.Part0 = root
			w.Part1 = p
			w.C0 = props.Offset
			w.Parent = p
			return p, w
		end
		local w = Instance.new("WeldConstraint")
		w.Part0 = base
		w.Part1 = p
		w.Parent = p
		return p
	end
	-- atajo: bloque de tamaño (x,y,z) en la posición (x,y,z) (todo en unidades de mascota)
	local function block(sx, sy, sz, px, py, pz, col, mat, rot, transp)
		return piece({ Size = Vector3.new(sx, sy, sz), Color = col, Material = mat, Transparency = transp,
			Offset = CFrame.new(px * s, py * s, pz * s) * (rot or CFrame.identity) })
	end
	-- stud de juguete: cilindrito encima de una superficie (y = altura de la superficie)
	local function stud(px, y, pz, col)
		return piece({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.16, 0.36, 0.36), Color = col or color,
			Offset = CFrame.new(px * s, (y + 0.08) * s, pz * s) * CFrame.Angles(0, 0, math.rad(90)) })
	end

	-- medidas base (relativas a s)
	local bodyTop = bodySize.Y / 2
	local headSize = has(looks, "Snout") and Vector3.new(1.5, 1.3, 1.4) or Vector3.new(1.6, 1.4, 1.5)
	local head = Vector3.new(0, bodyTop + headSize.Y / 2 - 0.05, -0.3)
	if has(looks, "NoLegs") then
		head = Vector3.new(0, bodyTop + headSize.Y / 2 - 0.1, -0.15)
	end
	local headTop = head.Y + headSize.Y / 2
	local face = head.Z - headSize.Z / 2 -- z de la cara (frente)
	local back = bodySize.Z / 2

	-- cabeza
	block(headSize.X, headSize.Y, headSize.Z, head.X, head.Y, head.Z)
	-- studs encima de la cabeza (el toque de "juguete de bloques")
	for _, x in ipairs({ -0.38, 0.38 }) do
		for _, z in ipairs({ -0.34, 0.34 }) do
			stud(x, headTop, head.Z + z)
		end
	end
	-- pancita más clara al frente del cuerpo
	if has(looks, "Tummy") or not has(looks, "Shell") then
		local tummyCol = has(looks, "Tummy") and Color3.fromRGB(250, 250, 250) or lighten(color, 0.45)
		block(bodySize.X * 0.68, bodySize.Y * 0.7, 0.08, 0, -0.05, -bodySize.Z / 2 - 0.03, tummyCol)
	end

	-- ojos de píxel: cuadrados oscuros con brillo blanco arriba
	local big = has(looks, "BigEyes")
	local eyeW, eyeH = big and 0.42 or 0.3, big and 0.42 or 0.4
	local eyeY = head.Y + 0.12
	local eyeCol = dark and Color3.fromRGB(140, 230, 255) or Color3.fromRGB(25, 22, 35)
	for _, side in ipairs({ -1, 1 }) do
		local ex = side * 0.36
		if big then
			block(0.56, 0.56, 0.05, ex, eyeY, face - 0.02, Color3.fromRGB(255, 240, 200))
		end
		block(eyeW, eyeH, 0.06, ex, eyeY, face - 0.04, eyeCol)
		block(0.12, 0.12, 0.04, ex - 0.06 * side, eyeY + 0.09, face - 0.08, Color3.new(1, 1, 1), M.Neon)
		-- mejillas
		block(0.26, 0.12, 0.04, side * 0.58, head.Y - 0.2, face - 0.03, Color3.fromRGB(255, 130, 160))
	end
	-- boca (si no tiene pico/hocico)
	local mouthColor = dark and Color3.new(1, 1, 1) or Color3.fromRGB(70, 30, 40)
	if not (has(looks, "Beak") or has(looks, "Snout") or has(looks, "Muzzle")) then
		block(0.2, 0.07, 0.04, 0, head.Y - 0.25, face - 0.03, mouthColor)
	end

	-- patas
	local footY = -bodyTop
	if legs == 4 then
		for _, x in ipairs({ -0.38, 0.38 }) do
			for _, z in ipairs({ -0.38, 0.38 }) do
				block(0.42, 0.42, 0.42, x, -bodyTop - 0.19, z, shadeCol)
			end
		end
		footY = -bodyTop - 0.4
	elseif legs == 2 then
		for _, x in ipairs({ -0.32, 0.32 }) do
			block(0.36, 0.32, 0.5, x, -bodyTop - 0.14, -0.05, Color3.fromRGB(255, 165, 40))
		end
		footY = -bodyTop - 0.3
	elseif legs == 6 then
		for _, x in ipairs({ -1, 1 }) do
			for _, z in ipairs({ -0.4, 0, 0.4 }) do
				block(0.5, 0.14, 0.14, x * (bodySize.X / 2 + 0.15), -bodyTop + 0.05, z, darken(color, 0.45),
					nil, CFrame.Angles(0, 0, x * -0.5))
			end
		end
		footY = -bodyTop - 0.12
	end

	local wings = {}
	for _, feature in ipairs(looks) do
		if feature == "LongEars" then
			for _, side in ipairs({ -1, 1 }) do
				local rot = CFrame.Angles(0, 0, -side * 0.15)
				block(0.36, 1.1, 0.24, side * 0.42, headTop + 0.5, head.Z + 0.15, color, nil, rot)
				block(0.18, 0.8, 0.04, side * 0.42, headTop + 0.48, head.Z + 0.01, Color3.fromRGB(255, 170, 190), nil, rot)
			end
		elseif feature == "PointyEars" then
			for _, side in ipairs({ -1, 1 }) do
				local rot = CFrame.Angles(0, 0, math.rad(45))
				block(0.46, 0.46, 0.22, side * 0.52, headTop + 0.02, head.Z + 0.25, color, nil, rot)
				block(0.26, 0.26, 0.04, side * 0.52, headTop + 0.02, head.Z + 0.13, accent, nil, rot)
			end
		elseif feature == "RoundEars" then
			for _, side in ipairs({ -1, 1 }) do
				block(0.42, 0.42, 0.24, side * 0.66, headTop + 0.08, head.Z + 0.2)
				block(0.22, 0.22, 0.04, side * 0.66, headTop + 0.08, head.Z + 0.07, accent)
			end
		elseif feature == "Beak" then
			block(0.5, 0.2, 0.36, 0, head.Y - 0.2, face - 0.16, Color3.fromRGB(255, 165, 40))
			block(0.36, 0.12, 0.26, 0, head.Y - 0.35, face - 0.11, Color3.fromRGB(235, 130, 30))
		elseif feature == "Muzzle" then
			block(0.7, 0.42, 0.3, 0, head.Y - 0.32, face - 0.13, lighten(color, 0.5))
			block(0.2, 0.14, 0.06, 0, head.Y - 0.18, face - 0.3, Color3.fromRGB(40, 25, 30))
		elseif feature == "Snout" then
			block(0.95, 0.55, 0.55, 0, head.Y - 0.32, face - 0.25, lighten(color, 0.2))
			for _, side in ipairs({ -1, 1 }) do
				block(0.1, 0.1, 0.04, side * 0.18, head.Y - 0.2, face - 0.54, Color3.fromRGB(40, 20, 20))
			end
			-- dientecitos
			for _, side in ipairs({ -1, 1 }) do
				block(0.1, 0.12, 0.06, side * 0.25, head.Y - 0.62, face - 0.48, Color3.new(1, 1, 1))
			end
		elseif feature == "Tuft" then
			for k = -1, 1 do
				block(0.14, 0.42 - math.abs(k) * 0.1, 0.14, k * 0.16, headTop + 0.2, head.Z - 0.35, accent, nil, CFrame.Angles(0, 0, -k * 0.3))
			end
		elseif feature == "Mane" then
			local maneCol = petId == "Unicorn" and Color3.fromRGB(170, 120, 255) or darken(color, 0.3)
			for k = 0, 3 do
				block(0.34, 0.34, 0.34, 0, headTop + 0.05 - k * 0.32, head.Z + headSize.Z / 2 + 0.1, k % 2 == 0 and maneCol or lighten(maneCol, 0.35))
			end
		elseif feature == "Horn" then
			local gold = Color3.fromRGB(255, 220, 90)
			block(0.3, 0.3, 0.3, 0, headTop + 0.15, head.Z - 0.4, gold, M.Neon)
			block(0.2, 0.3, 0.2, 0, headTop + 0.42, head.Z - 0.48, gold, M.Neon)
			block(0.1, 0.26, 0.1, 0, headTop + 0.68, head.Z - 0.56, Color3.new(1, 1, 1), M.Neon)
		elseif feature == "Horns" then
			local bone = Color3.fromRGB(250, 240, 220)
			for _, side in ipairs({ -1, 1 }) do
				block(0.24, 0.3, 0.24, side * 0.55, headTop + 0.13, head.Z + 0.25, bone)
				block(0.16, 0.28, 0.16, side * 0.68, headTop + 0.38, head.Z + 0.3, bone, nil, CFrame.Angles(0, 0, -side * 0.35))
			end
		elseif feature == "Antennae" then
			for _, side in ipairs({ -1, 1 }) do
				block(0.08, 0.6, 0.08, side * 0.28, headTop + 0.28, head.Z - 0.3, Color3.fromRGB(40, 40, 40), nil, CFrame.Angles(0, 0, -side * 0.3))
				block(0.2, 0.2, 0.2, side * 0.38, headTop + 0.6, head.Z - 0.3, accent, M.Neon)
			end
		elseif feature == "Tusks" then
			for _, side in ipairs({ -1, 1 }) do
				block(0.12, 0.45, 0.12, side * 0.2, head.Y - 0.7, face - 0.2, Color3.fromRGB(255, 250, 235))
			end
		elseif feature == "Spikes" then
			local spikeCol = petId == "Crystal" and Color3.new(1, 1, 1) or accent
			-- cresta de diamantes: encima y detrás de la cabeza, y en la espalda
			local spots = { { headTop, head.Z + 0.35 }, { head.Y + 0.25, head.Z + headSize.Z / 2 }, { 0.05, back } }
			for _, p in ipairs(spots) do
				block(0.32, 0.32, 0.32, 0, p[1], p[2], spikeCol, M.Neon, CFrame.Angles(math.rad(45), 0, 0), 0.05)
			end
		elseif feature == "Shell" then
			-- caparazón brillante con línea al medio
			block(bodySize.X + 0.16, 0.75, bodySize.Z * 0.85, 0, 0.1, 0.22, darken(color, 0.15), M.SmoothPlastic)
			block(0.06, 0.77, bodySize.Z * 0.87, 0, 0.1, 0.22, Color3.fromRGB(20, 40, 30))
			block(0.08, 0.3, 0.3, bodySize.X / 2 + 0.1, 0.25, 0.2, Color3.new(1, 1, 1), M.Neon, nil, 0.4)
		elseif feature == "Hump" then
			block(0.8, 0.5, 0.5, 0, bodyTop + 0.1, 0.62, darken(color, 0.08))
		elseif feature == "Pincers" then
			for _, side in ipairs({ -1, 1 }) do
				block(0.22, 0.22, 0.6, side * 0.75, -0.15, -0.8, darken(color, 0.1))
				block(0.4, 0.3, 0.32, side * 0.8, -0.15, -1.18, color)
				block(0.14, 0.14, 0.3, side * 0.68, -0.15, -1.42, darken(color, 0.2))
			end
		elseif feature == "StingerTail" then
			for n = 1, 4 do
				block(0.32, 0.32, 0.32, 0, -0.1 + n * 0.32, back + 0.05 + (n < 4 and n * 0.12 or 0.25), darken(color, n * 0.05))
			end
			block(0.22, 0.22, 0.22, 0, 1.28, back - 0.1, accent, M.Neon, CFrame.Angles(math.rad(45), 0, 0))
		elseif feature == "Arms" then
			for _, side in ipairs({ -1, 1 }) do
				block(0.45, 0.9, 0.45, side * (bodySize.X / 2 + 0.24), -0.15, -0.05, shadeCol)
				block(0.5, 0.36, 0.5, side * (bodySize.X / 2 + 0.24), -0.65, -0.05, lighten(color, 0.25))
			end
		elseif feature == "Cracks" then
			local lava = Color3.fromRGB(255, 160, 40)
			block(0.08, 0.5, 0.04, 0.3, 0.05, -bodySize.Z / 2 - 0.07, lava, M.Neon, CFrame.Angles(0, 0, 0.4))
			block(0.4, 0.06, 0.04, -0.25, -0.2, -bodySize.Z / 2 - 0.07, lava, M.Neon)
			block(0.06, 0.4, 0.04, 0.55, head.Y + 0.35, face - 0.03, lava, M.Neon)
		elseif feature == "Gem" then
			-- gema brillante en la frente
			block(0.3, 0.3, 0.06, 0, headTop - 0.28, face - 0.04, Color3.new(1, 1, 1), M.Neon, CFrame.Angles(0, 0, math.rad(45)))
			block(bodySize.X * 0.7, 0.35, bodySize.Z * 0.7, 0, -bodyTop - 0.15, 0, darken(color, 0.2), M.Glass, nil, 0.2)
		elseif feature == "Crown" then
			local gold = Color3.fromRGB(255, 205, 50)
			local y = headTop + 0.1
			for _, side in ipairs({ -1, 1 }) do
				block(1.2, 0.2, 0.12, 0, y, head.Z + side * 0.55, gold, M.Neon)
				block(0.12, 0.2, 1.2, side * 0.55, y, head.Z, gold, M.Neon)
				for _, z in ipairs({ -1, 1 }) do
					block(0.16, 0.22, 0.16, side * 0.55, y + 0.2, head.Z + z * 0.55, gold, M.Neon)
				end
			end
			block(0.18, 0.18, 0.06, 0, y, head.Z - 0.63, Color3.fromRGB(255, 60, 90), M.Neon, CFrame.Angles(0, 0, math.rad(45)))
		elseif feature == "Halo" then
			local y = headTop + 0.75
			local col = Color3.fromRGB(255, 230, 120)
			for _, side in ipairs({ -1, 1 }) do
				block(1.1, 0.12, 0.14, 0, y, head.Z + side * 0.5, col, M.Neon)
				block(0.14, 0.12, 1.1, side * 0.5, y, head.Z, col, M.Neon)
			end
		elseif feature == "Ring" then
			local col = dark and Color3.fromRGB(190, 120, 255) or accent
			local rot = CFrame.Angles(0.35, 0, 0.2)
			for k = 0, 7 do
				local a = k / 8 * math.pi * 2
				piece({ Size = Vector3.new(0.5, 0.1, 0.2), Color = col, Material = M.Neon, Transparency = 0.15,
					Offset = rot * CFrame.new(math.cos(a) * 1.35 * s, 0.2 * s, math.sin(a) * 1.35 * s) * CFrame.Angles(0, -a + math.pi / 2, 0) })
			end
		elseif feature == "Flame" and not preview then
			local att = Instance.new("Attachment")
			att.Position = Vector3.new(0, headTop * s, head.Z * s)
			att.Parent = root
			local fire = Instance.new("Fire")
			fire.Size = 1.8 * s
			fire.Heat = 4
			fire.Color = golden and Color3.fromRGB(255, 220, 90) or color
			fire.SecondaryColor = Color3.fromRGB(255, 230, 120)
			fire.Parent = att
		elseif feature == "PuffTail" then
			block(0.42, 0.42, 0.3, 0, 0.1, back + 0.15, lighten(color, 0.65))
		elseif feature == "BushyTail" then
			block(0.42, 0.42, 0.6, 0, 0.15, back + 0.25, color, nil, CFrame.Angles(0.6, 0, 0))
			block(0.46, 0.46, 0.44, 0, 0.55, back + 0.55, color, nil, CFrame.Angles(0.9, 0, 0))
			block(0.36, 0.36, 0.3, 0, 0.85, back + 0.75, Color3.new(1, 1, 1), nil, CFrame.Angles(0.9, 0, 0))
		elseif feature == "DragonTail" then
			for n = 1, 3 do
				local k = 1 - n * 0.2
				block(0.45 * k, 0.45 * k, 0.45, 0, -0.15 + n * 0.08, back + n * 0.38 - 0.1, n % 2 == 1 and color or shadeCol)
			end
			block(0.26, 0.26, 0.26, 0, 0.12, back + 1.3, accent, M.Neon, CFrame.Angles(math.rad(45), 0, 0))
		elseif feature == "Wings" or feature == "SmallWings" then
			local isBig = feature == "Wings"
			for _, side in ipairs({ -1, 1 }) do
				local wingCol = isBig and accent or (has(looks, "Tummy") and darken(color, 0.1) or shadeCol)
				local mat = isBig and M.Neon or M.Plastic
				local sz = isBig and Vector3.new(0.1, 0.5, 1.0) or Vector3.new(0.12, 0.55, 0.6)
				-- el ala gira desde su borde pegado al cuerpo (bisagra = edge)
				local edge = CFrame.new(side * (bodySize.X / 2) * s, 0.25 * s, 0.1 * s)
				local tail = CFrame.new(side * sz.Y * 0.5 * s, 0, 0) * CFrame.Angles(0, 0, side * math.rad(90))
				local wing, weld = piece({ Size = sz, Color = wingCol, Material = mat, Transparency = isBig and 0.15 or 0,
					Offset = edge * tail, Motor = true })
				if isBig then
					-- segunda sección (ala "escalonada" de píxel), sigue al ala al aletear
					piece({ Size = Vector3.new(0.1, 0.55, 0.75), Color = lighten(wingCol, 0.3), Material = mat, Transparency = 0.15,
						Attach = wing, Offset = CFrame.new(0, -0.5 * s, 0.1 * s) })
				end
				table.insert(wings, { weld = weld, edge = edge, tail = tail, side = side })
			end
		end
	end

	if preview then
		model.Parent = parent
		return { model = model, root = root, wings = wings, s = s }
	end

	-- brillo y rastro mágico (más intenso cuanto más rara)
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, 0.3 * s, back * s)
	a0.Parent = root
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -0.3 * s, back * s)
	a1.Parent = root
	if rarity.Order >= 2 or golden then
		local trail = Instance.new("Trail")
		trail.Attachment0 = a0
		trail.Attachment1 = a1
		trail.Lifetime = 0.25 + rarity.Order * 0.05
		trail.Color = ColorSequence.new(lighten(color, 0.3), rarity.Color)
		trail.Transparency = NumberSequence.new(0.5, 1)
		trail.LightEmission = 0.8
		trail.FaceCamera = true
		trail.Parent = root
	end

	if rarity.Order >= 3 then
		local pl = Instance.new("PointLight")
		pl.Color = rarity.Color
		pl.Range = 6 + rarity.Order
		pl.Brightness = 1.2
		pl.Parent = root
	end
	if golden then
		local glow = Instance.new("PointLight")
		glow.Color = Color3.fromRGB(255, 210, 80)
		glow.Range = 10
		glow.Brightness = 2
		glow.Parent = root
	end
	if rarity.Order >= 4 or golden then
		local sparkle = Instance.new("ParticleEmitter")
		sparkle.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		sparkle.Color = ColorSequence.new(golden and Color3.fromRGB(255, 220, 80) or rarity.Color)
		sparkle.Size = NumberSequence.new(0.3 * s, 0)
		sparkle.Lifetime = NumberRange.new(0.6, 1)
		sparkle.Rate = 3 + rarity.Order * 2
		sparkle.Speed = NumberRange.new(0.5, 1.5)
		sparkle.SpreadAngle = Vector2.new(180, 180)
		sparkle.LightEmission = 1
		sparkle.Parent = root
	end

	model.Parent = parent or folder
	return {
		model = model, root = root, wings = wings, phase = math.random() * 10, s = s,
		float = floating, foot = -footY * s, -- distancia del centro del cuerpo a las patas
	}
end

local function rebuild(player)
	clear(player)
	local rec = { pets = {} }
	records[player] = rec
	local ids = player:GetAttribute("Pets") or ""
	for entry in string.gmatch(ids, "[^,]+") do
		local golden = string.sub(entry, -1) == "*"
		local id = golden and string.sub(entry, 1, -2) or entry
		local pet = makePet(id, golden)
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
function PetVisuals.Preview(parent, petId, golden, props)
	local vp = Instance.new("ViewportFrame")
	vp.Name = "PetPreview"
	vp.BackgroundTransparency = 1
	vp.Size = UDim2.fromScale(1, 1)
	vp.Ambient = Color3.fromRGB(175, 175, 185)
	vp.LightColor = Color3.new(1, 1, 1)
	vp.LightDirection = Vector3.new(-0.5, -1, 0.7)
	for k, v in pairs(props or {}) do
		vp[k] = v
	end
	local pet = makePet(petId, golden, vp, true)
	if not pet then
		vp:Destroy()
		return nil
	end
	-- encuadre automático según el tamaño real de la figura
	local cf, size = pet.model:GetBoundingBox()
	local radius = size.Magnitude / 2
	local d = radius / math.tan(math.rad(20)) * 0.92
	local center = cf.Position
	local cam = Instance.new("Camera")
	cam.FieldOfView = 40
	cam.CFrame = CFrame.lookAt(center + Vector3.new(-math.sin(0.55) * d, 0.32 * d, -math.cos(0.55) * d), center)
	cam.Parent = vp
	vp.CurrentCamera = cam
	vp.Parent = parent
	return vp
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

	RunService.RenderStepped:Connect(function(dt)
		local t = os.clock()
		for player, rec in pairs(records) do
			local char = player.Character
			local root = char and char:FindFirstChild("HumanoidRootPart")
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			-- altura del suelo bajo el jugador (centro del torso menos la cadera)
			local hip = (hum and hum.RigType == Enum.HumanoidRigType.R15) and hum.HipHeight or 2
			local groundY = root and root.Position.Y - hip - root.Size.Y / 2
			local moving = root and root.AssemblyLinearVelocity.Magnitude > 2
			local n = #rec.pets
			for i, pet in ipairs(rec.pets) do
				if root then
					-- se reparten en arco detrás del jugador
					local angle = (i - (n + 1) / 2) * 0.8
					local rel = Vector3.new(math.sin(angle) * 4, 0, 3 + math.cos(angle) * 1.4)
					local pos = (root.CFrame * CFrame.new(rel)).Position
					local tilt = 0
					if pet.float then
						-- las voladoras flotan a media altura y se mecen
						pos = Vector3.new(pos.X, root.Position.Y + 1.2 + math.sin(t * 2.5 + pet.phase) * 0.35, pos.Z)
						tilt = math.sin(t * 2 + pet.phase) * 0.1
					else
						-- las que caminan van dando saltitos (más rápido si su dueño corre)
						local speed = moving and 9 or 4.5
						local hop = math.abs(math.sin(t * speed + pet.phase)) * (moving and 0.9 or 0.35)
						pos = Vector3.new(pos.X, groundY + pet.foot + hop, pos.Z)
						tilt = moving and math.sin(t * speed + pet.phase) * 0.08 or 0
					end
					-- miran hacia donde mira su dueño
					local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
					if look.Magnitude < 0.01 then
						look = Vector3.new(0, 0, -1)
					end
					local target = CFrame.lookAt(pos, pos + look.Unit) * CFrame.Angles(0, 0, tilt)
					if (pet.root.Position - pos).Magnitude > 40 then
						pet.root.CFrame = target -- recién creada o teletransporte: aparece directo
					else
						pet.root.CFrame = pet.root.CFrame:Lerp(target, math.min(1, dt * 10))
					end
				end
				-- aleteo
				for _, w in ipairs(pet.wings) do
					local flap = 0.25 + math.sin(t * (pet.float and 12 or 18) + pet.phase) * 0.45
					w.weld.C0 = w.edge * CFrame.Angles(0, 0, w.side * flap) * w.tail
				end
			end
		end
	end)
end

return PetVisuals
