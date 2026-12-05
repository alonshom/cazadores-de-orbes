--[[
	PetVisuals — dibuja (solo en el cliente, sin coste de red) las mascotas
	equipadas de TODOS los jugadores como pequeños ESPÍRITUS 3D: cuerpo
	redondito, ojitos brillantes, mejillas, y rasgos según el animal
	(orejas largas, pico, cuernos, alas que aletean, aureola...).
	Flotan alrededor de su dueño con un rastro mágico.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local PetVisuals = {}
local records = {} -- [player] = { pets = { {root, wings, phase} } }
local folder

local M = Enum.Material

-- Rasgos de cada mascota (se combinan sobre el cuerpo base)
local LOOKS = {
	Bunny = { "LongEars", "PuffTail" },
	Chick = { "Beak", "SmallWings", "Tuft" },
	Fox = { "PointyEars", "BushyTail" },
	Owl = { "PointyEars", "Beak", "SmallWings" },
	Unicorn = { "Horn", "PointyEars" },
	BabyDragon = { "Snout", "Horns", "SmallWings", "Spikes", "DragonTail" },
	GoldDragon = { "Snout", "Horns", "Wings", "Spikes", "Crown", "DragonTail" },
	StarDragon = { "Snout", "Horns", "Wings", "Halo", "Flame", "DragonTail" },

	Beetle = { "Antennae" },
	Camel = { "RoundEars", "Tuft", "PuffTail" },
	Scorpion = { "Antennae", "Spikes" },
	SunPhoenix = { "Beak", "Wings", "Flame" },
	Sphinx = { "PointyEars", "Crown" },

	Penguin = { "Beak", "SmallWings" },
	Walrus = { "Tusks", "RoundEars" },
	Yeti = { "RoundEars", "Horns", "PuffTail" },
	IceDragon = { "Snout", "Horns", "Wings", "DragonTail" },
	Crystal = { "Spikes" },

	Salamander = { "RoundEars", "Spikes", "DragonTail" },
	Golem = { "Spikes" },
	MagmaDragon = { "Snout", "Horns", "Wings", "Flame", "DragonTail" },
	Titan = { "Horns", "Flame", "Crown" },

	Comet = { "Flame", "Ring" },
	Nebula = { "Ring", "SmallWings" },
	BlackHole = { "Ring" },
	CosmicGod = { "Halo", "Wings" },
}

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

-- Construye el modelo. Todas las piezas van soldadas a "root" (anclado):
-- mover root mueve toda la mascota. Las alas usan Weld para poder aletear.
-- preview = true: versión para íconos (ViewportFrame), sin luces, partículas ni rastro
local function makePet(petId, golden, parent, preview)
	local def = Config.Pets[petId]
	if not def then
		return nil
	end
	local rarity = Config.Rarities[def.Rarity]
	local s = (0.55 + rarity.Order * 0.06) * (golden and 1.12 or 1) -- pequeñas; las raras (y doradas) un poco más grandes
	local color = golden and def.Color:Lerp(Color3.fromRGB(255, 200, 40), 0.65) or def.Color
	local dark = (color.R + color.G + color.B) / 3 < 0.25

	local model = Instance.new("Model")
	model.Name = petId

	local root = Instance.new("Part")
	root.Name = "Body"
	root.Shape = Enum.PartType.Ball
	root.Size = Vector3.one * 1.7 * s
	root.Color = color
	root.Material = M.SmoothPlastic
	root.Anchored = true
	root.CanCollide = false
	root.CanQuery = false
	root.CanTouch = false
	root.CastShadow = false
	root.Parent = model
	model.PrimaryPart = root

	local function piece(props)
		local p = Instance.new("Part")
		p.Anchored = false
		p.Massless = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Material = props.Material or M.SmoothPlastic
		p.Color = props.Color or color
		p.Transparency = props.Transparency or 0
		if props.Shape then
			p.Shape = props.Shape
		end
		p.Size = props.Size
		p.CFrame = root.CFrame * props.Offset
		if props.Ellipsoid then
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = p
		end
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
		w.Part0 = root
		w.Part1 = p
		w.Parent = p
		return p
	end
	local function ball(size, offset, col, mat, transp)
		return piece({ Shape = Enum.PartType.Ball, Size = Vector3.one * size, Offset = offset, Color = col, Material = mat, Transparency = transp })
	end

	-- aura suave alrededor (espíritu)
	if not preview then
		ball(2.0 * s, CFrame.new(), lighten(color, 0.4), M.ForceField, 0.45)
	end

	-- pancita más clara
	piece({ Size = Vector3.new(1.1, 1.0, 0.5) * s, Ellipsoid = true, Color = lighten(color, 0.45),
		Offset = CFrame.new(0, -0.3 * s, -0.55 * s) })

	-- ojos chibi: grandes, con iris de color y dos brillos
	local iris = dark and Color3.fromRGB(120, 220, 255) or color:Lerp(Color3.fromRGB(40, 25, 60), 0.6)
	for _, side in ipairs({ -1, 1 }) do
		local eye = CFrame.new(side * 0.33 * s, 0.14 * s, -0.74 * s) * CFrame.Angles(0, side * 0.25, 0)
		piece({ Size = Vector3.new(0.36, 0.46, 0.16) * s, Ellipsoid = true, Color = Color3.fromRGB(25, 20, 35), Offset = eye })
		piece({ Size = Vector3.new(0.24, 0.3, 0.1) * s, Ellipsoid = true, Color = iris, Offset = eye * CFrame.new(0, -0.05 * s, -0.05 * s) })
		piece({ Size = Vector3.new(0.13, 0.13, 0.06) * s, Ellipsoid = true, Color = Color3.new(1, 1, 1), Material = M.Neon,
			Offset = eye * CFrame.new(0.06 * s, 0.1 * s, -0.09 * s) })
		piece({ Size = Vector3.new(0.06, 0.06, 0.04) * s, Ellipsoid = true, Color = Color3.new(1, 1, 1), Material = M.Neon,
			Offset = eye * CFrame.new(-0.07 * s, -0.1 * s, -0.09 * s) })
		-- mejillas
		piece({ Size = Vector3.new(0.28, 0.14, 0.06) * s, Ellipsoid = true, Color = Color3.fromRGB(255, 130, 160),
			Offset = CFrame.new(side * 0.55 * s, -0.12 * s, -0.66 * s) * CFrame.Angles(0, side * 0.6, 0), Transparency = 0.1 })
		-- patitas y bracitos
		piece({ Size = Vector3.new(0.38, 0.26, 0.48) * s, Ellipsoid = true, Color = lighten(color, 0.15),
			Offset = CFrame.new(side * 0.33 * s, -0.8 * s, -0.12 * s) })
		piece({ Size = Vector3.new(0.24, 0.36, 0.24) * s, Ellipsoid = true, Color = color,
			Offset = CFrame.new(side * 0.72 * s, -0.25 * s, -0.3 * s) * CFrame.Angles(0, 0, side * 0.5) })
	end
	-- boquita en forma de "w"
	local mouthColor = dark and Color3.new(1, 1, 1) or Color3.fromRGB(70, 30, 40)
	for _, side in ipairs({ -1, 1 }) do
		piece({ Size = Vector3.new(0.14, 0.04, 0.03) * s, Color = mouthColor,
			Offset = CFrame.new(side * 0.06 * s, -0.17 * s, -0.84 * s) * CFrame.Angles(0, 0, side * 0.5) })
	end

	local wings = {}
	local accent = lighten(color, 0.55)
	for _, feature in ipairs(LOOKS[petId] or {}) do
		if feature == "LongEars" then
			for _, side in ipairs({ -1, 1 }) do
				local rot = CFrame.Angles(0, 0, -side * 0.25)
				piece({ Size = Vector3.new(0.38, 1.25, 0.22) * s, Ellipsoid = true, Offset = CFrame.new(side * 0.36 * s, 1.05 * s, 0.05 * s) * rot })
				piece({ Size = Vector3.new(0.2, 0.9, 0.1) * s, Ellipsoid = true, Color = Color3.fromRGB(255, 170, 190),
					Offset = CFrame.new(side * 0.36 * s, 1.05 * s, -0.06 * s) * rot })
			end
		elseif feature == "PointyEars" then
			for _, side in ipairs({ -1, 1 }) do
				piece({ Size = Vector3.new(0.5, 0.5, 0.16) * s, Offset = CFrame.new(side * 0.45 * s, 0.72 * s, 0) * CFrame.Angles(0, 0, math.rad(45) - side * 0.2) })
				piece({ Size = Vector3.new(0.28, 0.28, 0.1) * s, Color = accent,
					Offset = CFrame.new(side * 0.45 * s, 0.72 * s, -0.06 * s) * CFrame.Angles(0, 0, math.rad(45) - side * 0.2) })
			end
		elseif feature == "RoundEars" then
			for _, side in ipairs({ -1, 1 }) do
				ball(0.5 * s, CFrame.new(side * 0.55 * s, 0.62 * s, 0.05 * s))
			end
		elseif feature == "Beak" then
			piece({ Size = Vector3.new(0.3, 0.3, 0.3) * s, Color = Color3.fromRGB(255, 165, 40),
				Offset = CFrame.new(0, -0.08 * s, -0.86 * s) * CFrame.Angles(0, math.rad(45), 0) * CFrame.Angles(math.rad(45), 0, 0) })
		elseif feature == "Tuft" then
			for k = -1, 1 do
				piece({ Size = Vector3.new(0.12, 0.45, 0.12) * s, Ellipsoid = true, Color = accent,
					Offset = CFrame.new(k * 0.12 * s, 0.95 * s, 0) * CFrame.Angles(0, 0, -k * 0.4) })
			end
		elseif feature == "Horn" then
			local horn = piece({ Size = Vector3.new(0.2, 0.85, 0.2) * s, Color = Color3.fromRGB(255, 220, 90), Material = M.Neon,
				Offset = CFrame.new(0, 0.95 * s, -0.3 * s) * CFrame.Angles(-0.35, 0, 0) })
			horn.Shape = Enum.PartType.Block
		elseif feature == "Horns" then
			for _, side in ipairs({ -1, 1 }) do
				piece({ Size = Vector3.new(0.18, 0.6, 0.18) * s, Color = Color3.fromRGB(250, 240, 220),
					Offset = CFrame.new(side * 0.38 * s, 0.85 * s, 0.05 * s) * CFrame.Angles(0, 0, -side * 0.45) })
			end
		elseif feature == "Antennae" then
			for _, side in ipairs({ -1, 1 }) do
				piece({ Size = Vector3.new(0.07, 0.6, 0.07) * s, Color = Color3.fromRGB(40, 40, 40),
					Offset = CFrame.new(side * 0.25 * s, 1.0 * s, -0.1 * s) * CFrame.Angles(0, 0, -side * 0.35) })
				ball(0.2 * s, CFrame.new(side * 0.37 * s, 1.3 * s, -0.1 * s), accent, M.Neon)
			end
		elseif feature == "Tusks" then
			for _, side in ipairs({ -1, 1 }) do
				piece({ Size = Vector3.new(0.12, 0.45, 0.12) * s, Color = Color3.fromRGB(255, 250, 235),
					Offset = CFrame.new(side * 0.18 * s, -0.5 * s, -0.75 * s) })
			end
		elseif feature == "Spikes" then
			for k = 1, 5 do
				local a = (k - 3) * 0.45
				piece({ Size = Vector3.new(0.3, 0.3, 0.3) * s, Color = accent, Material = M.Neon, Transparency = 0.1,
					Offset = CFrame.Angles(a, 0, 0) * CFrame.new(0, 0.85 * s, 0) * CFrame.Angles(0, math.rad(45), math.rad(45)) })
			end
		elseif feature == "Crown" then
			piece({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3, 0.9, 0.9) * s, Color = Color3.fromRGB(255, 205, 50), Material = M.Neon,
				Offset = CFrame.new(0, 0.85 * s, 0) * CFrame.Angles(0, 0, math.rad(90)) })
			for k = 0, 4 do
				local a = k / 5 * math.pi * 2
				piece({ Size = Vector3.new(0.16, 0.16, 0.16) * s, Color = Color3.fromRGB(255, 205, 50), Material = M.Neon,
					Offset = CFrame.new(math.cos(a) * 0.36 * s, 1.07 * s, math.sin(a) * 0.36 * s) * CFrame.Angles(math.rad(45), 0, math.rad(45)) })
			end
		elseif feature == "Halo" then
			for k = 0, 9 do
				local a = k / 10 * math.pi * 2
				ball(0.16 * s, CFrame.new(math.cos(a) * 0.5 * s, 1.3 * s, math.sin(a) * 0.5 * s), Color3.fromRGB(255, 230, 120), M.Neon)
			end
		elseif feature == "Ring" then
			piece({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.05, 3 * s, 3 * s), Color = accent, Material = M.Neon,
				Transparency = 0.45, Offset = CFrame.Angles(0.35, 0, math.rad(90)) })
		elseif feature == "Flame" and not preview then
			local att = Instance.new("Attachment")
			att.Position = Vector3.new(0, 0.8 * s, 0)
			att.Parent = root
			local fire = Instance.new("Fire")
			fire.Size = 1.5 * s
			fire.Heat = 3
			fire.Color = color
			fire.SecondaryColor = Color3.fromRGB(255, 230, 120)
			fire.Parent = att
		elseif feature == "PuffTail" then
			ball(0.45 * s, CFrame.new(0, -0.35 * s, 0.85 * s), lighten(color, 0.6))
		elseif feature == "BushyTail" then
			piece({ Size = Vector3.new(0.45, 0.45, 1.0) * s, Ellipsoid = true,
				Offset = CFrame.new(0, -0.2 * s, 1.05 * s) * CFrame.Angles(0.5, 0, 0) })
			piece({ Size = Vector3.new(0.3, 0.3, 0.35) * s, Ellipsoid = true, Color = Color3.new(1, 1, 1),
				Offset = CFrame.new(0, 0.05 * s, 1.5 * s) * CFrame.Angles(0.5, 0, 0) })
		elseif feature == "DragonTail" then
			for n = 1, 3 do
				piece({ Size = Vector3.new(0.4, 0.4, 0.55) * s * (1 - n * 0.2), Ellipsoid = true,
					Offset = CFrame.new(0, -0.4 * s + n * 0.12 * s, (0.75 + n * 0.35) * s) })
			end
			piece({ Size = Vector3.new(0.08, 0.3, 0.3) * s, Color = accent, Material = M.Neon,
				Offset = CFrame.new(0, -0.0 * s, 1.95 * s) * CFrame.Angles(math.rad(45), 0, 0) })
		elseif feature == "Snout" then
			-- hocico de dragón con orificios nasales (los ojos quedan arriba)
			piece({ Size = Vector3.new(0.75, 0.5, 0.6) * s, Ellipsoid = true, Color = lighten(color, 0.2),
				Offset = CFrame.new(0, -0.3 * s, -0.85 * s) })
			for _, side in ipairs({ -1, 1 }) do
				ball(0.09 * s, CFrame.new(side * 0.13 * s, -0.22 * s, -1.13 * s), Color3.fromRGB(40, 20, 20))
			end
		elseif feature == "Wings" or feature == "SmallWings" then
			local big = feature == "Wings"
			for _, side in ipairs({ -1, 1 }) do
				local size = big and Vector3.new(0.12, 0.9, 1.5) * s or Vector3.new(0.12, 0.55, 0.8) * s
				local offset = CFrame.new(side * (big and 0.95 or 0.85) * s, 0.15 * s, 0.25 * s)
				local wing, weld = piece({ Size = size, Ellipsoid = true, Color = big and accent or color,
					Material = big and M.Neon or M.SmoothPlastic, Transparency = big and 0.2 or 0, Offset = offset, Motor = true })
				table.insert(wings, { weld = weld, base = offset, side = side })
			end
		end
	end

	if preview then
		model.Parent = parent
		return { model = model, root = root, wings = wings, s = s }
	end

	-- brillo y rastro mágico (más intenso cuanto más rara)
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, 0.35 * s, 0.5 * s)
	a0.Parent = root
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -0.35 * s, 0.5 * s)
	a1.Parent = root
	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Lifetime = 0.35 + rarity.Order * 0.05
	trail.Color = ColorSequence.new(lighten(color, 0.3), rarity.Color)
	trail.Transparency = NumberSequence.new(0.4, 1)
	trail.LightEmission = 0.8
	trail.FaceCamera = true
	trail.Parent = root

	if rarity.Order >= 3 then
		local light = Instance.new("PointLight")
		light.Color = rarity.Color
		light.Range = 6 + rarity.Order
		light.Brightness = 1.2
		light.Parent = root
	end
	if golden then
		ball(2.4 * s, CFrame.new(), Color3.fromRGB(255, 215, 60), M.ForceField, 0)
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
		sparkle.Size = NumberSequence.new(0.25 * s, 0)
		sparkle.Lifetime = NumberRange.new(0.6, 1)
		sparkle.Rate = 3 + rarity.Order * 2
		sparkle.Speed = NumberRange.new(0.5, 1.5)
		sparkle.SpreadAngle = Vector2.new(180, 180)
		sparkle.LightEmission = 1
		sparkle.Parent = root
	end

	model.Parent = parent or folder
	return { model = model, root = root, wings = wings, phase = math.random() * 10, s = s }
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
	local d = 4.4 * pet.s
	local cam = Instance.new("Camera")
	cam.FieldOfView = 40
	cam.CFrame = CFrame.lookAt(Vector3.new(-math.sin(0.5) * d, 0.3 * d, -math.cos(0.5) * d), Vector3.new(0, 0.1 * pet.s, 0))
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
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			local n = #rec.pets
			for i, pet in ipairs(rec.pets) do
				if root then
					-- se reparten en arco detrás del jugador, flotando
					local angle = (i - (n + 1) / 2) * 0.85
					local bob = math.sin(t * 2.5 + pet.phase) * 0.3
					local offset = CFrame.new(math.sin(angle) * 3.8, 1.4 + bob, 3 + math.cos(angle) * 1.2)
					local pos = (root.CFrame * offset).Position
					-- miran hacia donde mira su dueño, con un leve balanceo tierno
					local look = root.CFrame.LookVector
					local target = CFrame.lookAt(pos, pos + look) * CFrame.Angles(0, 0, math.sin(t * 2 + pet.phase) * 0.12)
					if (pet.root.Position - pos).Magnitude > 40 then
						pet.root.CFrame = target -- recién creada o teletransporte: aparece directo
					else
						pet.root.CFrame = pet.root.CFrame:Lerp(target, math.min(1, dt * 8))
					end
				end
				-- aleteo
				for _, w in ipairs(pet.wings) do
					local flap = math.sin(t * 14 + pet.phase) * 0.5
					w.weld.C0 = w.base * CFrame.Angles(0, 0, w.side * flap)
				end
			end
		end
	end)
end

return PetVisuals
