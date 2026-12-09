--[[
	CombatService — PvP. Armas (Tools) hechas por código, golpes validados en
	el SERVIDOR (distancia, ángulo, enfriamiento), zonas seguras, escudo al
	reaparecer, botín de orbes al morir, rachas y anuncios de bajas.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Util = require(ReplicatedStorage.Shared.Util)

local Combat = {}
local Deps
local lastCombat = {} -- [player] = os.clock()
local lastAttacker = {} -- [victim] = { player, time }
local cooldowns = {} -- [player] = os.clock()
local streaks = {} -- [player] = n

local function fail(msg)
	return { ok = false, err = msg }
end

function Combat.InCombat(player)
	return lastCombat[player] ~= nil and os.clock() - lastCombat[player] < Config.PvP.CombatTag
end

local function playSound(parent, name, pitch)
	local id = Config.Sounds[name]
	if not id or id == "" or not parent then
		return
	end
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = Config.SoundVolumes[name] or 0.5
	s.PlaybackSpeed = pitch or 1
	s.RollOffMaxDistance = 90
	s.Parent = parent
	s:Play()
	task.delay(3, function()
		s:Destroy()
	end)
end

---------------------------------------------------------------------------
-- Construcción de armas
---------------------------------------------------------------------------
local function part(tool, props)
	local p = Instance.new("Part")
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.Anchored = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in pairs(props) do
		p[k] = v
	end
	p.Parent = tool
	return p
end

local function attach(handle, p, offset)
	p.CFrame = handle.CFrame * offset
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = handle
	weld.Part1 = p
	weld.Parent = p
end

-- piezas de skins arcoíris (se animan en el servidor, pocas piezas)
local rainbowParts = {} -- tabla normal (las débiles con piezas se vacían solas); el bucle quita las que ya no existen

local FX_TEX = {
	Fire = "rbxasset://textures/particles/fire_main.dds",
	BlueFire = "rbxasset://textures/particles/fire_main.dds",
	Sparkle = "rbxasset://textures/particles/sparkles_main.dds",
	Snow = "rbxasset://textures/particles/sparkles_main.dds",
	Smoke = "rbxasset://textures/particles/smoke_main.dds",
	Leaves = "rbxasset://textures/particles/sparkles_main.dds",
}
local function addFx(attachment, kind, color)
	local e = Instance.new("ParticleEmitter")
	e.Name = "WeaponFx"
	e.Texture = FX_TEX[kind] or FX_TEX.Sparkle
	e.Rate = 14
	e.Lifetime = NumberRange.new(0.5, 0.9)
	e.Speed = NumberRange.new(0.5, 2)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Size = NumberSequence.new(0.35, 0)
	e.LightEmission = 0.6
	e.Color = ColorSequence.new(color)
	if kind == "Fire" or kind == "BlueFire" then
		e.Color = kind == "BlueFire" and ColorSequence.new(Color3.fromRGB(120, 200, 255), Color3.fromRGB(30, 80, 255))
			or ColorSequence.new(Color3.fromRGB(255, 210, 60), Color3.fromRGB(255, 70, 10))
		e.Acceleration = Vector3.new(0, 6, 0)
		e.Size = NumberSequence.new(0.6, 0)
		e.Rate = 24
		e.LightEmission = 0.3
	elseif kind == "Smoke" then
		e.Color = ColorSequence.new(Color3.fromRGB(40, 30, 50))
		e.Size = NumberSequence.new(0.5, 1.2)
		e.Transparency = NumberSequence.new(0.4, 1)
		e.LightEmission = 0
		e.Acceleration = Vector3.new(0, 3, 0)
	elseif kind == "Snow" then
		e.Color = ColorSequence.new(Color3.fromRGB(230, 245, 255))
		e.Acceleration = Vector3.new(0, -3, 0)
	elseif kind == "Leaves" then
		e.Color = ColorSequence.new(Color3.fromRGB(120, 230, 90), Color3.fromRGB(60, 160, 60))
		e.Acceleration = Vector3.new(0, -2, 0)
		e.RotSpeed = NumberRange.new(-90, 90)
	end
	e.Parent = attachment
	return e
end

-- Pinta el arma con una skin: hoja/cabeza = Tint, adornos dorados = Accent; empuñaduras (tela) no cambian
local GOLD_C = Color3.fromRGB(235, 185, 60)
local function applyWeaponSkin(tool, sk)
	local painted = {}
	for _, p in ipairs(tool:GetDescendants()) do
		if p:IsA("BasePart") and p.Name ~= "Handle" and p.Material ~= Enum.Material.Fabric then
			if p.Color == GOLD_C then
				if sk.Accent then
					p.Color = sk.Accent
				end
			else
				p.Color = sk.Tint
				if sk.Mat then
					p.Material = Enum.Material[sk.Mat]
				end
				p.Reflectance = sk.Mat == "Metal" and 0.3 or 0
				p.Transparency = sk.Mat == "Glass" and 0.2 or p.Transparency
				table.insert(painted, p)
			end
		end
	end
	if sk.Rainbow then
		for k, p in ipairs(painted) do
			rainbowParts[p] = k * 0.04
		end
	end
	return painted
end

local function buildTool(def, skin)
	local tool = Instance.new("Tool")
	tool.Name = def.Name
	tool.ToolTip = def.Icon .. " " .. def.Damage .. " daño"
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	tool:SetAttribute("WeaponId", def.Id)

	local MAT = Enum.Material
	local WOOD = Color3.fromRGB(105, 68, 40)
	local LEATHER = Color3.fromRGB(55, 35, 25)
	local GOLD = Color3.fromRGB(235, 185, 60)
	local STEEL = Color3.fromRGB(200, 205, 215)
	local bladeMat = def.Neon and MAT.Neon or MAT.Metal

	-- El "Handle" (invisible) está justo donde va la mano. Todo se arma hacia +Y.
	local handle = part(tool, { Name = "Handle", Size = Vector3.new(0.3, 1.1, 0.3), Transparency = 1 })
	tool.Grip = CFrame.new(0, 0, 0)

	local function add(props, offset, class)
		local p = part(tool, props)
		if class == "Wedge" then
			-- (part() crea un Part normal; para cuñas creamos un WedgePart)
			local w = Instance.new("WedgePart")
			w.CanCollide, w.CanQuery, w.CanTouch, w.Massless = false, false, false, true
			w.Size, w.Color, w.Material = p.Size, p.Color, p.Material
			w.Reflectance = p.Reflectance
			w.Parent = tool
			p:Destroy()
			p = w
		end
		attach(handle, p, offset)
		return p
	end
	-- cilindro a lo largo de Y
	local function cyl(y, len, dia, color, mat)
		return add({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(len, dia, dia), Color = color, Material = mat or MAT.SmoothPlastic },
			CFrame.new(0, y, 0) * CFrame.Angles(0, 0, math.pi / 2))
	end
	local function ball(pos, dia, color, mat)
		return add({ Shape = Enum.PartType.Ball, Size = Vector3.one * dia, Color = color, Material = mat or MAT.SmoothPlastic }, CFrame.new(pos))
	end
	-- punta simétrica (dos cuñas) que apunta hacia +Y desde la altura y
	local function tip(y, len, width, thick, color, mat)
		local half = width / 2
		add({ Size = Vector3.new(thick, len, half), Color = color, Material = mat }, CFrame.new(0, y + len / 2, -half / 2), "Wedge")
		add({ Size = Vector3.new(thick, len, half), Color = color, Material = mat },
			CFrame.new(0, y + len / 2, half / 2) * CFrame.Angles(0, math.pi, 0), "Wedge")
	end
	-- empuñadura con vendas
	local function grip(from, to, dia, color, bandColor)
		cyl((from + to) / 2, to - from, dia, color, MAT.Fabric)
		for y = from + 0.15, to - 0.1, 0.3 do
			cyl(y, 0.08, dia + 0.05, bandColor, MAT.Fabric)
		end
	end

	if def.Style == "Stick" then
		-- Garrote de madera: mango vendado, cuerpo que se ensancha, nudos y una hojita
		grip(-0.6, 0.6, 0.36, WOOD, LEATHER)
		cyl(1.2, 1.2, 0.46, WOOD, MAT.Wood)
		cyl(2.2, 1.0, 0.6, WOOD, MAT.Wood)
		ball(Vector3.new(0, 2.75, 0), 0.78, Color3.fromRGB(120, 80, 45), MAT.Wood)
		ball(Vector3.new(0, -0.7, 0), 0.42, Color3.fromRGB(80, 52, 30), MAT.Wood)
		ball(Vector3.new(0.24, 1.9, 0.1), 0.25, Color3.fromRGB(80, 52, 30), MAT.Wood)
		ball(Vector3.new(-0.22, 2.35, -0.12), 0.22, Color3.fromRGB(80, 52, 30), MAT.Wood)
		local leaf = add({ Size = Vector3.new(0.08, 0.55, 0.3), Color = Color3.fromRGB(90, 190, 70), Material = MAT.SmoothPlastic },
			CFrame.new(0.3, 2.95, 0.1) * CFrame.Angles(0, 0, -0.7))
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = leaf

	elseif def.Style == "Sword" then
		-- Espada clásica: pomo, empuñadura vendada, guarda dorada, hoja con canal y punta
		grip(-0.55, 0.55, 0.28, LEATHER, Color3.fromRGB(30, 20, 15))
		ball(Vector3.new(0, -0.72, 0), 0.4, GOLD, MAT.Metal)
		add({ Size = Vector3.new(0.3, 0.22, 1.7), Color = GOLD, Material = MAT.Metal }, CFrame.new(0, 0.7, 0))
		ball(Vector3.new(0, 0.7, 0.9), 0.3, GOLD, MAT.Metal)
		ball(Vector3.new(0, 0.7, -0.9), 0.3, GOLD, MAT.Metal)
		ball(Vector3.new(0, 0.7, 0), 0.34, Color3.fromRGB(220, 40, 60), MAT.Glass)
		local bladeLen = 3.1
		add({ Size = Vector3.new(0.14, bladeLen, 0.56), Color = def.Color, Material = bladeMat, Reflectance = def.Neon and 0 or 0.35 },
			CFrame.new(0, 0.81 + bladeLen / 2, 0))
		add({ Size = Vector3.new(0.17, bladeLen - 0.6, 0.1), Color = Color3.fromRGB(150, 155, 170), Material = MAT.Metal },
			CFrame.new(0, 0.81 + (bladeLen - 0.6) / 2 + 0.1, 0))
		tip(0.81 + bladeLen, 0.7, 0.56, 0.14, def.Color, bladeMat)

	elseif def.Style == "Katana" then
		-- Katana láser: empuñadura con rombos, tsuba redonda, hoja fina y curva con filo brillante
		grip(-0.75, 0.6, 0.26, Color3.fromRGB(25, 25, 35), Color3.fromRGB(240, 240, 255))
		cyl(-0.82, 0.12, 0.3, GOLD, MAT.Metal)
		add({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.1, 0.95, 0.95), Color = Color3.fromRGB(30, 30, 40), Material = MAT.Metal },
			CFrame.new(0, 0.66, 0) * CFrame.Angles(0, 0, math.pi / 2))
		cyl(0.76, 0.12, 0.34, GOLD, MAT.Metal)
		local cur = CFrame.new(0, 0.82, 0)
		for k = 1, 4 do
			local len = 1.0
			local cf = cur * CFrame.new(0, len / 2, 0)
			add({ Size = Vector3.new(0.09, len + 0.04, 0.32), Color = STEEL, Material = MAT.Metal, Reflectance = 0.4 }, cf)
			add({ Size = Vector3.new(0.1, len + 0.04, 0.08), Color = def.Color, Material = MAT.Neon }, cf * CFrame.new(0, 0, -0.18))
			cur = cur * CFrame.new(0, len, 0) * CFrame.Angles(-0.05 * k, 0, 0)
		end
		add({ Size = Vector3.new(0.09, 0.55, 0.36), Color = def.Color, Material = MAT.Neon }, cur * CFrame.new(0, 0.27, 0), "Wedge")

	elseif def.Style == "Hammer" then
		-- Martillo de guerra: mango largo vendado, cabeza con caras redondas, bandas doradas y runa
		grip(-0.6, 0.6, 0.34, LEATHER, Color3.fromRGB(30, 20, 15))
		cyl(1.6, 2.0, 0.32, WOOD, MAT.Wood)
		ball(Vector3.new(0, -0.75, 0), 0.45, GOLD, MAT.Metal)
		local headY = 2.9
		add({ Size = Vector3.new(1.4, 1.3, 2.2), Color = def.Color, Material = MAT.Metal }, CFrame.new(0, headY, 0))
		for _, side in ipairs({ -1, 1 }) do
			add({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.4, 1.7, 1.7), Color = Color3.fromRGB(150, 150, 165), Material = MAT.Metal },
				CFrame.new(0, headY, side * 1.25) * CFrame.Angles(0, math.pi / 2, 0))
			add({ Size = Vector3.new(1.5, 1.4, 0.18), Color = GOLD, Material = MAT.Metal }, CFrame.new(0, headY, side * 0.75))
		end
		add({ Size = Vector3.new(1.45, 0.25, 0.9), Color = Color3.fromRGB(80, 200, 255), Material = MAT.Neon }, CFrame.new(0, headY, 0))
		tip(headY + 0.65, 0.5, 0.5, 0.5, Color3.fromRGB(150, 150, 165), MAT.Metal)

	elseif def.Style == "Scythe" then
		-- Guadaña cósmica: asta oscura con anillos, ornamento brillante y hoja curva hecha de tramos
		grip(-0.7, 0.7, 0.3, Color3.fromRGB(35, 25, 55), def.Color)
		cyl(2.3, 3.2, 0.28, Color3.fromRGB(40, 30, 60), MAT.Metal)
		cyl(-1.5, 1.6, 0.28, Color3.fromRGB(40, 30, 60), MAT.Metal)
		for _, y in ipairs({ 1.0, 2.2, 3.4 }) do
			cyl(y, 0.12, 0.36, GOLD, MAT.Metal)
		end
		add({ Size = Vector3.new(0.3, 0.6, 0.3), Color = def.Color, Material = MAT.Neon },
			CFrame.new(0, -2.45, 0) * CFrame.Angles(0, math.rad(45), math.rad(45)))
		ball(Vector3.new(0, 3.95, 0), 0.6, def.Color, MAT.Neon)
		local pos = Vector3.new(0, 3.9, -0.2)
		local ang = -0.15
		for k = 1, 6 do
			local len = 0.75
			local width = 0.75 - k * 0.09
			local cf = CFrame.new(pos) * CFrame.Angles(ang, 0, 0) * CFrame.new(0, 0, -len / 2)
			add({ Size = Vector3.new(0.12, width, len + 0.05), Color = Color3.fromRGB(60, 40, 90), Material = MAT.Metal }, cf * CFrame.new(0, width / 2 - 0.1, 0))
			add({ Size = Vector3.new(0.14, 0.12, len + 0.05), Color = def.Color, Material = MAT.Neon }, cf * CFrame.new(0, -0.1, 0))
			pos = (CFrame.new(pos) * CFrame.Angles(ang, 0, 0) * CFrame.new(0, 0, -len)).Position
			ang -= 0.22
		end
	end

	if def.Style == "Bow" then
		-- Arco: empuñadura de cuero, dos brazos curvos de madera y cuerda tensa
		grip(-0.45, 0.45, 0.26, LEATHER, GOLD)
		for _, dir in ipairs({ 1, -1 }) do
			local cur = CFrame.new(0, dir * 0.45, 0)
			for k = 1, 5 do
				local len = 0.5
				local cf = cur * CFrame.new(0, dir * len / 2, 0)
				add({ Size = Vector3.new(0.18, len + 0.05, 0.22), Color = WOOD, Material = MAT.Wood }, cf)
				cur = cur * CFrame.new(0, dir * len, 0) * CFrame.Angles(dir * 0.16, 0, 0)
			end
			ball(cur.Position, 0.22, GOLD, MAT.Metal)
		end
		add({ Size = Vector3.new(0.04, 4.4, 0.04), Color = Color3.fromRGB(240, 240, 240), Material = MAT.SmoothPlastic }, CFrame.new(0, 0, 0.95))
		-- flecha lista
		add({ Size = Vector3.new(0.06, 0.06, 2.0), Color = WOOD, Material = MAT.Wood }, CFrame.new(0, 0.05, 0))
		add({ Size = Vector3.new(0.12, 0.2, 0.3), Color = Color3.fromRGB(200, 205, 215), Material = MAT.Metal }, CFrame.new(0, 0.05, -1.1))

	elseif def.Style == "Khopesh" then
		-- Khopesh egipcio: empuñadura azul y oro, hoja recta que se curva en gancho
		grip(-0.55, 0.55, 0.28, Color3.fromRGB(30, 60, 140), GOLD)
		ball(Vector3.new(0, -0.72, 0), 0.38, GOLD, MAT.Metal)
		add({ Size = Vector3.new(0.3, 0.2, 1.1), Color = GOLD, Material = MAT.Metal }, CFrame.new(0, 0.66, 0))
		ball(Vector3.new(0, 0.66, 0), 0.3, Color3.fromRGB(40, 200, 200), MAT.Glass)
		add({ Size = Vector3.new(0.14, 1.4, 0.34), Color = def.Color, Material = MAT.Metal, Reflectance = 0.3 }, CFrame.new(0, 1.46, 0))
		local cur = CFrame.new(0, 2.1, 0)
		for k = 1, 5 do
			local len = 0.55
			local cf = cur * CFrame.new(0, len / 2, 0)
			add({ Size = Vector3.new(0.14, len + 0.06, 0.5 + k * 0.05), Color = def.Color, Material = MAT.Metal, Reflectance = 0.3 }, cf * CFrame.new(0, 0, -0.1))
			cur = cur * CFrame.new(0, len, 0) * CFrame.Angles(-0.32, 0, 0)
		end
		add({ Size = Vector3.new(0.14, 0.5, 0.5), Color = def.Color, Material = MAT.Metal }, cur * CFrame.new(0, 0.22, -0.1), "Wedge")

	elseif def.Style == "Spear" then
		-- Lanza: asta larga con anillos, punta grande de cristal y aletas
		grip(-0.5, 0.5, 0.26, Color3.fromRGB(60, 80, 110), Color3.fromRGB(220, 235, 255))
		cyl(1.9, 2.8, 0.22, Color3.fromRGB(70, 90, 120), MAT.Metal)
		cyl(-1.1, 1.2, 0.22, Color3.fromRGB(70, 90, 120), MAT.Metal)
		for _, y in ipairs({ 0.7, 2.0, 3.2 }) do
			cyl(y, 0.12, 0.32, GOLD, MAT.Metal)
		end
		ball(Vector3.new(0, -1.75, 0), 0.34, def.Color, MAT.Neon)
		add({ Size = Vector3.new(0.3, 0.3, 0.3), Color = def.Color, Material = MAT.Neon }, CFrame.new(0, 3.45, 0) * CFrame.Angles(math.rad(45), 0, math.rad(45)))
		for _, side in ipairs({ -1, 1 }) do
			add({ Size = Vector3.new(0.1, 0.6, 0.35), Color = def.Color, Material = MAT.Glass }, CFrame.new(0, 3.55, side * 0.28) * CFrame.Angles(side * 0.5, 0, 0))
		end
		add({ Size = Vector3.new(0.16, 0.7, 0.5), Color = def.Color, Material = MAT.Glass }, CFrame.new(0, 3.95, 0))
		tip(4.3, 1.1, 0.5, 0.16, def.Color, MAT.Neon)

	elseif def.Style == "Axe" then
		-- Hacha de guerra: mango de obsidiana con grietas de lava, hoja doble en media luna
		grip(-0.6, 0.6, 0.32, Color3.fromRGB(40, 25, 20), Color3.fromRGB(255, 120, 30))
		cyl(1.7, 2.2, 0.3, Color3.fromRGB(45, 35, 35), MAT.Slate)
		for _, y in ipairs({ 1.0, 1.6, 2.2 }) do
			cyl(y, 0.08, 0.34, def.Color, MAT.Neon) -- grietas de lava
		end
		ball(Vector3.new(0, -0.78, 0), 0.42, GOLD, MAT.Metal)
		local headY = 2.6
		add({ Size = Vector3.new(0.5, 0.9, 0.5), Color = Color3.fromRGB(50, 40, 40), Material = MAT.Metal }, CFrame.new(0, headY, 0))
		for _, side in ipairs({ -1, 1 }) do
			for k = -2, 2 do
				local h = 1.3 - math.abs(k) * 0.22
				add({ Size = Vector3.new(0.14, h, 0.26), Color = Color3.fromRGB(70, 55, 55), Material = MAT.Metal },
					CFrame.new(0, headY + k * 0.22, side * (0.4 + (2 - math.abs(k)) * 0.06)))
			end
			add({ Size = Vector3.new(0.16, 1.5, 0.12), Color = def.Color, Material = MAT.Neon }, CFrame.new(0, headY, side * 0.86))
		end
		tip(headY + 0.45, 0.45, 0.4, 0.4, Color3.fromRGB(70, 55, 55), MAT.Metal)

	elseif def.Style == "Staff" then
		-- Báculo: vara con espiral, media luna y esfera brillante flotando con anillos
		grip(-0.6, 0.6, 0.26, Color3.fromRGB(40, 30, 70), def.Color)
		cyl(1.9, 2.6, 0.24, Color3.fromRGB(50, 40, 90), MAT.Metal)
		for k = 0, 7 do
			local y = 0.8 + k * 0.32
			ball(Vector3.new(math.cos(k * 1.2) * 0.17, y, math.sin(k * 1.2) * 0.17), 0.12, GOLD, MAT.Metal)
		end
		ball(Vector3.new(0, -0.75, 0), 0.36, GOLD, MAT.Metal)
		for k = 1, 5 do
			local a = math.rad(-70 + k * 28)
			add({ Size = Vector3.new(0.14, 0.32, 0.14), Color = GOLD, Material = MAT.Metal },
				CFrame.new(0, 3.5 + math.sin(a) * 0.05, 0) * CFrame.Angles(a, 0, 0) * CFrame.new(0, 0.55, 0))
		end
		ball(Vector3.new(0, 4.05, 0), 0.75, def.Color, MAT.Neon)
		add({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.06, 1.25, 1.25), Color = GOLD, Material = MAT.Metal },
			CFrame.new(0, 4.05, 0) * CFrame.Angles(0.5, 0, math.pi / 2))
		add({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.06, 1.25, 1.25), Color = GOLD, Material = MAT.Metal },
			CFrame.new(0, 4.05, 0) * CFrame.Angles(-0.5, math.pi / 2, math.pi / 2))

	elseif def.Style == "Greatsword" then
		-- Mandoble: empuñadura larga, guarda ancha (o alas), hoja ancha con runa brillante
		grip(-0.9, 0.6, 0.3, LEATHER, def.Wings and GOLD or Color3.fromRGB(60, 120, 60))
		ball(Vector3.new(0, -1.05, 0), 0.45, GOLD, MAT.Metal)
		if def.Wings then
			for _, side in ipairs({ -1, 1 }) do
				for k = 1, 4 do
					add({ Size = Vector3.new(0.1, 0.22, 0.75 - k * 0.1), Color = Color3.fromRGB(255, 255, 255), Material = MAT.SmoothPlastic },
						CFrame.new(0, 0.7 + k * 0.17, side * (0.45 + (0.75 - k * 0.1) / 2)) * CFrame.Angles(side * 0.35, 0, 0))
				end
			end
			ball(Vector3.new(0, 0.72, 0), 0.38, Color3.fromRGB(120, 220, 255), MAT.Glass)
		else
			-- guarda de raíces
			for _, side in ipairs({ -1, 1 }) do
				add({ Size = Vector3.new(0.22, 0.22, 0.9), Color = Color3.fromRGB(100, 70, 40), Material = MAT.Wood },
					CFrame.new(0, 0.75, side * 0.55) * CFrame.Angles(side * -0.4, 0, 0))
				ball(Vector3.new(0, 0.95, side * 0.95), 0.2, Color3.fromRGB(90, 200, 80), MAT.SmoothPlastic)
			end
		end
		add({ Size = Vector3.new(0.34, 0.26, 1.3), Color = GOLD, Material = MAT.Metal }, CFrame.new(0, 0.72, 0))
		local bladeLen = 3.6
		-- hoja del color del arma (dorada / verde), más clara que la runa
		local steel = def.Color:Lerp(Color3.new(1, 1, 1), 0.25)
		add({ Size = Vector3.new(0.16, bladeLen, 0.8), Color = steel, Material = MAT.Metal, Reflectance = 0.3 }, CFrame.new(0, 0.85 + bladeLen / 2, 0))
		add({ Size = Vector3.new(0.18, bladeLen - 0.8, 0.14), Color = def.Color:Lerp(Color3.new(1, 1, 1), 0.6), Material = MAT.Neon }, CFrame.new(0, 0.85 + (bladeLen - 0.8) / 2 + 0.2, 0))
		tip(0.85 + bladeLen, 0.8, 0.8, 0.16, steel, MAT.Metal)

	elseif def.Style == "Cane" then
		-- Bastón de caramelo gigante: rayas rojas y blancas, gancho arriba y lazo verde
		local RED, WHITE = def.Color, Color3.fromRGB(255, 250, 250)
		for k = 0, 9 do
			cyl(-0.8 + k * 0.38, 0.4, 0.42, k % 2 == 0 and RED or WHITE, MAT.SmoothPlastic)
		end
		local cur = CFrame.new(0, 3.0, 0)
		for k = 1, 7 do
			local len = 0.36
			local cf = cur * CFrame.new(0, len / 2, 0)
			add({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(len + 0.06, 0.42, 0.42), Color = k % 2 == 0 and RED or WHITE,
				Material = MAT.SmoothPlastic }, cf * CFrame.Angles(0, 0, math.pi / 2))
			cur = cur * CFrame.new(0, len, 0) * CFrame.Angles(-0.45, 0, 0)
		end
		for _, side in ipairs({ -1, 1 }) do
			add({ Size = Vector3.new(0.12, 0.35, 0.45), Color = Color3.fromRGB(60, 200, 90), Material = MAT.SmoothPlastic },
				CFrame.new(0, 2.6, side * 0.32) * CFrame.Angles(side * 0.6, 0, 0))
		end
		ball(Vector3.new(0, 2.6, 0), 0.28, Color3.fromRGB(60, 200, 90), MAT.SmoothPlastic)

	elseif def.Style == "Boomerang" then
		-- Bumerán lunar: dos brazos en "V" con franjas brillantes y una gema en el codo
		for _, side in ipairs({ -1, 1 }) do
			add({ Size = Vector3.new(0.24, 2.1, 0.6), Color = def.Color, Material = MAT.SmoothPlastic },
				CFrame.new(0, 0.85, side * 0.5) * CFrame.Angles(side * 0.55, 0, 0))
			add({ Size = Vector3.new(0.26, 1.4, 0.16), Color = Color3.fromRGB(120, 200, 255), Material = MAT.Neon },
				CFrame.new(0, 0.95, side * 0.55) * CFrame.Angles(side * 0.55, 0, 0))
		end
		ball(Vector3.new(0, 1.85, 0), 0.5, Color3.fromRGB(120, 200, 255), MAT.Neon)
		cyl(1.85, 0.1, 0.75, GOLD, MAT.Metal)

	elseif def.Style == "Blaster" then
		-- Blaster espacial: mango, cuerpo con aletas, cañón y punta de energía
		grip(-0.6, 0.3, 0.3, Color3.fromRGB(45, 45, 60), def.Color)
		add({ Size = Vector3.new(0.55, 2.2, 0.8), Color = Color3.fromRGB(235, 238, 245), Material = MAT.SmoothPlastic }, CFrame.new(0, 1.25, -0.25))
		add({ Size = Vector3.new(0.6, 1.6, 0.18), Color = def.Color, Material = MAT.Neon }, CFrame.new(0, 1.25, -0.72))
		cyl(2.7, 1.0, 0.38, Color3.fromRGB(70, 75, 95), MAT.Metal)
		ball(Vector3.new(0, 3.25, 0), 0.42, def.Color, MAT.Neon)
		for _, side in ipairs({ -1, 1 }) do
			add({ Size = Vector3.new(0.12, 0.8, 0.5), Color = def.Color, Material = MAT.SmoothPlastic },
				CFrame.new(side * 0.3, 0.5, -0.45) * CFrame.Angles(0, 0, side * 0.4))
		end

	elseif def.Style == "Cannon" then
		-- Cañón de confeti: tubo ancho a rayas de colores y boca brillante
		grip(-0.6, 0.3, 0.3, Color3.fromRGB(60, 40, 70), def.Color)
		local cols = { Color3.fromRGB(255, 90, 160), Color3.fromRGB(90, 200, 255), Color3.fromRGB(255, 220, 70), Color3.fromRGB(130, 240, 110) }
		for k = 0, 4 do
			cyl(0.7 + k * 0.45, 0.45, 0.95 + k * 0.06, cols[k % 4 + 1], MAT.SmoothPlastic)
		end
		cyl(3.05, 0.2, 1.35, Color3.fromRGB(255, 215, 80), MAT.Metal)
		cyl(3.1, 0.06, 1.05, Color3.fromRGB(255, 240, 250), MAT.Neon)

	-- 🔫 armas de fuego del competitivo (v25): todo de bloques, el cañón apunta hacia +Y
	elseif def.Style == "Rifle" then
		local DARK = Color3.fromRGB(50, 52, 62)
		grip(-0.55, 0.2, 0.32, DARK, def.Color)
		add({ Size = Vector3.new(0.5, 2.7, 0.75), Color = DARK, Material = MAT.SmoothPlastic }, CFrame.new(0, 1.3, -0.25))
		add({ Size = Vector3.new(0.54, 1.6, 0.2), Color = def.Color, Material = MAT.SmoothPlastic }, CFrame.new(0, 1.4, -0.68))
		add({ Size = Vector3.new(0.4, 1.3, 0.6), Color = DARK:Lerp(def.Color, 0.25), Material = MAT.SmoothPlastic }, CFrame.new(0, -1.0, -0.3))
		add({ Size = Vector3.new(0.36, 0.55, 0.95), Color = def.Color, Material = MAT.SmoothPlastic }, CFrame.new(0, 1.0, 0.45) * CFrame.Angles(-0.2, 0, 0))
		cyl(3.2, 1.3, 0.26, Color3.fromRGB(35, 35, 40), MAT.Metal)
		add({ Size = Vector3.new(0.12, 0.3, 0.3), Color = def.Color, Material = MAT.Neon }, CFrame.new(0, 2.3, -0.75))
	elseif def.Style == "Shotgun" then
		local WOODY = Color3.fromRGB(130, 80, 45)
		grip(-0.55, 0.2, 0.34, WOODY, LEATHER)
		add({ Size = Vector3.new(0.6, 1.4, 0.8), Color = Color3.fromRGB(60, 60, 70), Material = MAT.Metal }, CFrame.new(0, 0.9, -0.25))
		add({ Size = Vector3.new(0.5, 1.4, 0.65), Color = WOODY, Material = MAT.Wood }, CFrame.new(0, -1.1, -0.3))
		for _, x in ipairs({ -0.17, 0.17 }) do
			add({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(2.6, 0.32, 0.32), Color = Color3.fromRGB(45, 45, 50), Material = MAT.Metal },
				CFrame.new(x, 2.7, -0.35) * CFrame.Angles(0, 0, math.pi / 2))
		end
		add({ Size = Vector3.new(0.62, 1.1, 0.35), Color = def.Color, Material = MAT.SmoothPlastic }, CFrame.new(0, 2.1, 0.05))
	elseif def.Style == "Sniper" then
		local DARK = Color3.fromRGB(40, 40, 55)
		grip(-0.55, 0.2, 0.3, DARK, def.Color)
		add({ Size = Vector3.new(0.48, 2.6, 0.7), Color = DARK, Material = MAT.SmoothPlastic }, CFrame.new(0, 1.2, -0.25))
		add({ Size = Vector3.new(0.4, 1.7, 0.7), Color = def.Color, Material = MAT.SmoothPlastic }, CFrame.new(0, -1.2, -0.3))
		cyl(3.9, 2.9, 0.22, Color3.fromRGB(30, 30, 35), MAT.Metal)
		add({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.6, 0.42, 0.42), Color = Color3.fromRGB(30, 30, 40), Material = MAT.Metal },
			CFrame.new(0, 1.3, -0.95) * CFrame.Angles(0, 0, math.pi / 2))
		add({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.06, 0.36, 0.36), Color = def.Color, Material = MAT.Glass, Transparency = 0.2 },
			CFrame.new(0, 2.12, -0.95) * CFrame.Angles(0, 0, math.pi / 2))
		for _, k in ipairs({ -1, 1 }) do
			add({ Size = Vector3.new(0.1, 0.5, 0.1), Color = def.Color, Material = MAT.Neon }, CFrame.new(k * 0.18, 2.6, -0.05))
		end
	elseif def.Style == "Launcher" then
		grip(-0.55, 0.2, 0.32, Color3.fromRGB(50, 50, 60), def.Color)
		cyl(1.5, 3.6, 0.95, Color3.fromRGB(70, 110, 70), MAT.SmoothPlastic)
		cyl(3.35, 0.25, 1.1, def.Color, MAT.SmoothPlastic)
		cyl(-0.35, 0.25, 1.1, def.Color, MAT.SmoothPlastic)
		cyl(3.46, 0.05, 0.75, Color3.fromRGB(25, 25, 25), MAT.SmoothPlastic)
		add({ Size = Vector3.new(0.3, 0.7, 0.45), Color = Color3.fromRGB(40, 40, 45), Material = MAT.Metal }, CFrame.new(0, 1.6, -0.65))
		-- petardo asomando
		add({ Size = Vector3.new(0.4, 0.5, 0.4), Color = Color3.fromRGB(255, 220, 70), Material = MAT.Neon }, CFrame.new(0, 3.55, 0))
	elseif def.Style == "Pistol" then
		local DARK = Color3.fromRGB(55, 55, 70)
		grip(-0.55, 0.15, 0.3, DARK, def.Color)
		add({ Size = Vector3.new(0.42, 1.5, 0.6), Color = def.Color, Material = MAT.SmoothPlastic }, CFrame.new(0, 0.85, -0.2))
		add({ Size = Vector3.new(0.44, 1.3, 0.22), Color = DARK, Material = MAT.SmoothPlastic }, CFrame.new(0, 0.95, -0.55))
		cyl(1.75, 0.35, 0.24, Color3.fromRGB(35, 35, 40), MAT.Metal)
	elseif def.Style == "Revolver" then
		grip(-0.55, 0.15, 0.32, Color3.fromRGB(120, 75, 40), GOLD)
		add({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.5, 0.7, 0.7), Color = Color3.fromRGB(150, 150, 160), Material = MAT.Metal },
			CFrame.new(0, 0.6, -0.15) * CFrame.Angles(0, 0, math.pi / 2))
		cyl(1.55, 1.6, 0.26, Color3.fromRGB(160, 160, 170), MAT.Metal)
		add({ Size = Vector3.new(0.08, 0.3, 0.14), Color = def.Color, Material = MAT.Metal }, CFrame.new(0, 2.2, -0.2))
		add({ Size = Vector3.new(0.4, 0.9, 0.35), Color = def.Color, Material = MAT.SmoothPlastic }, CFrame.new(0, 0.35, -0.4))
	elseif def.Style == "Fists" then
		-- guante de bloque (la mano queda dentro)
		add({ Size = Vector3.new(1.1, 1.1, 1.1), Color = def.Color, Material = MAT.SmoothPlastic }, CFrame.new(0, 0.2, 0))
		add({ Size = Vector3.new(1.16, 0.3, 1.16), Color = Color3.fromRGB(230, 60, 60), Material = MAT.SmoothPlastic }, CFrame.new(0, -0.35, 0))
	end

	-- estela del golpe (se enciende solo al atacar)
	local tipPos = ({ Stick = Vector3.new(0, 3, 0), Sword = Vector3.new(0, 4.6, 0), Katana = Vector3.new(0, 4.7, -0.4),
		Hammer = Vector3.new(0, 3.5, 0), Scythe = Vector3.new(0, 3.2, -3.8), Khopesh = Vector3.new(0, 4.2, -1.0),
		Spear = Vector3.new(0, 5.3, 0), Axe = Vector3.new(0, 3.1, 0), Staff = Vector3.new(0, 4.1, 0),
		Greatsword = Vector3.new(0, 5.2, 0), Cane = Vector3.new(0, 3.6, -0.9), Bow = Vector3.new(0, 2.6, 0.6),
		Boomerang = Vector3.new(0, 1.9, 0), Blaster = Vector3.new(0, 3.3, 0), Cannon = Vector3.new(0, 3.1, 0),
		Rifle = Vector3.new(0, 3.9, 0), Shotgun = Vector3.new(0, 4.0, -0.35), Sniper = Vector3.new(0, 5.35, 0), Launcher = Vector3.new(0, 3.5, 0),
		Pistol = Vector3.new(0, 1.95, 0), Revolver = Vector3.new(0, 2.35, 0), Fists = Vector3.new(0, 0.8, 0) })[def.Style] or Vector3.new(0, 3, 0)
	local a0 = Instance.new("Attachment")
	a0.Name = "TrailBase"
	a0.Position = Vector3.new(0, 1.2, 0)
	a0.Parent = handle
	local a1 = Instance.new("Attachment")
	a1.Name = "TrailTip"
	a1.Position = tipPos
	a1.Parent = handle
	local trail = Instance.new("Trail")
	trail.Name = "SwingTrail"
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Lifetime = 0.18
	trail.MinLength = 0.05
	local glow = skin and skin.Tint or def.Color
	trail.Color = ColorSequence.new((def.Neon or skin) and glow or Color3.new(1, 1, 1))
	trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 1) })
	trail.LightEmission = (def.Neon or skin) and 1 or 0.4
	trail.Enabled = false
	trail.Parent = handle

	if skin then
		applyWeaponSkin(tool, skin)
		tool:SetAttribute("WeaponSkin", skin.Id)
	end
	local fx = (skin and skin.Fx) or def.Fx
	if fx then
		addFx(a1, fx, glow)
	end
	if def.Neon or (skin and skin.Mat == "Neon") then
		local light = Instance.new("PointLight")
		light.Color = glow
		light.Range = 8
		light.Brightness = 1.5
		light.Parent = handle
	end
	tool:SetAttribute("BaseGrip", tool.Grip)
	return tool
end

Combat.BuildTool = buildTool -- (lo usa el modo competitivo)

---------------------------------------------------------------------------
-- Ataque
---------------------------------------------------------------------------
-- Animación del golpe: animación de brazo de Roblox ("Slash") + giro del arma
-- en varios pasos (preparación → golpe → regreso) + estela.
local SWINGS = {
	Light = { 20, -35, -95, -115, -80, -40, -12, 0 },
	Heavy = { 35, 45, 30, -40, -120, -135, -120, -80, -40, -10, 0 },
}
local function swingVisual(tool, def)
	local base = tool:GetAttribute("BaseGrip") or tool.Grip
	local anim = Instance.new("StringValue")
	anim.Name = "toolanim"
	anim.Value = "Slash"
	anim.Parent = tool
	task.delay(1, function()
		anim:Destroy()
	end)
	local handle = tool:FindFirstChild("Handle")
	local trail = handle and handle:FindFirstChild("SwingTrail")
	if trail then
		trail.Enabled = true
	end
	local heavy = { Hammer = true, Scythe = true, Axe = true, Cane = true, Greatsword = true, Staff = true }
	local seq = heavy[def.Style] and SWINGS.Heavy or SWINGS.Light
	task.spawn(function()
		for _, angle in ipairs(seq) do
			if not tool.Parent then
				break
			end
			tool.Grip = base * CFrame.Angles(math.rad(angle), 0, 0)
			task.wait(0.025)
		end
		tool.Grip = base
		if trail then
			trail.Enabled = false
		end
	end)
end

Combat.SwingVisual = function(tool, def)
	return swingVisual(tool, def)
end

local function attack(player, tool, def)
	if player:GetAttribute("CompState") then
		return -- en el lobby o en una partida competitiva no hay PvP normal
	end
	local now = os.clock()
	if cooldowns[player] and now - cooldowns[player] < def.Cooldown then
		return
	end
	cooldowns[player] = now

	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or humanoid.Health <= 0 then
		return
	end

	swingVisual(tool, def)
	playSound(tool:FindFirstChild("Handle"), "Swing", 0.9 + math.random() * 0.25)

	local attackerInArena = Deps.Arena.InMatch(player)
	if Config.IsSafe(root.Position) and not attackerInArena then
		return
	end
	-- atacar quita el escudo de aparición
	local ff = character:FindFirstChildOfClass("ForceField")
	if ff then
		ff:Destroy()
	end

	local targets = {}
	for _, other in ipairs(Players:GetPlayers()) do
		local oc = other ~= player and other.Character
		local oRoot = oc and oc:FindFirstChild("HumanoidRootPart")
		local oHum = oc and oc:FindFirstChildOfClass("Humanoid")
		-- reglas de la arena: solo rivales de la MISMA pelea; nadie de afuera
		local arenaRule = oRoot and Deps.Arena.CanHit(player, other)
		local allowed
		if arenaRule ~= nil then
			allowed = arenaRule
		else
			allowed = not Config.IsSafe(oRoot and oRoot.Position or Vector3.zero) and not Deps.Teams.SameTeam(player, other) -- sin daño entre compañeros
		end
		if oRoot and oHum and oHum.Health > 0 and allowed then
			local offset = oRoot.Position - root.Position
			local dist = offset.Magnitude
			-- margen extra por la latencia de red
			if dist <= def.Range + 2.5 then
				local facing = dist < 4 or root.CFrame.LookVector:Dot(offset.Unit) > 0.15
				if facing then
					table.insert(targets, { player = other, root = oRoot, hum = oHum, dist = dist, arena = arenaRule == true })
				end
			end
		end
	end
	-- ¿le pegó al jefe de isla?
	Deps.Boss.TryHit(player, root.Position, def.Range, def.BossDamage or def.Damage)
	if def.Style == "Hammer" then
		Deps.EffectAll("Slam", root.Position + root.CFrame.LookVector * 4 - Vector3.new(0, 2.5, 0), def.Color, 6)
	end
	if #targets == 0 then
		return
	end
	table.sort(targets, function(a, b)
		return a.dist < b.dist
	end)
	if not def.AoE then
		targets = { targets[1] }
	end

	for _, t in ipairs(targets) do
		if def.PushOnly and not t.arena then
			-- el palo NO hace daño: solo empuja (sirve para alejar o tirar al agua)
			if not t.root.Parent:FindFirstChildOfClass("ForceField") then
				local dir = (t.root.Position - root.Position) * Vector3.new(1, 0, 1)
				dir = dir.Magnitude > 0 and dir.Unit or root.CFrame.LookVector
				lastCombat[player] = now
				Deps.Effect(player, "Hit", t.root.Position, 0)
				Deps.Effect(t.player, "Knockback", dir * def.Knockback + Vector3.new(0, 28, 0))
				playSound(t.root, "Hit", 1.3)
			end
			continue
		end
		local before = t.hum.Health
		local damage = (def.PushOnly and t.arena) and Config.Arena.StickDamage or def.Damage
		if t.arena and before - damage <= 0 then
			-- en la arena nadie muere: queda fuera del ring
			playSound(t.root, "KO", 1)
			Deps.Arena.Eliminate(t.player, player)
			continue
		end
		t.hum:TakeDamage(damage) -- respeta el ForceField (escudo)
		local dealt = before - t.hum.Health
		if dealt > 0 then
			lastCombat[player] = now
			lastCombat[t.player] = now
			lastAttacker[t.player] = { player, now }
			playSound(t.root, "Hit", 0.9 + math.random() * 0.2)
			local dir = (t.root.Position - root.Position) * Vector3.new(1, 0, 1)
			dir = dir.Magnitude > 0 and dir.Unit or root.CFrame.LookVector
			Deps.Effect(player, "Hit", t.root.Position, dealt)
			Deps.Effect(t.player, "Hurt", dealt, player.DisplayName)
			Deps.Effect(t.player, "Knockback", dir * (def.Knockback or 32) + Vector3.new(0, 22, 0))
		end
	end
end

---------------------------------------------------------------------------
-- Muerte y botín
---------------------------------------------------------------------------
local function onDied(victim, position)
	if Deps.Arena.InMatch(victim) then
		-- se cayó o murió dentro de la arena: queda fuera, sin botín ni baja
		lastAttacker[victim] = nil
		Deps.Arena.Eliminate(victim, nil)
		return
	end
	local data = Deps.DataService.Get(victim)
	local info = lastAttacker[victim]
	lastAttacker[victim] = nil
	local killer = info and os.clock() - info[2] < Config.PvP.KillCredit and info[1]
	if killer and not killer.Parent then
		killer = nil
	end

	if data then
		data.Deaths += 1
	end
	local victimStreak = streaks[victim] or 0
	streaks[victim] = 0

	local dropped = 0
	if data and killer and data.Orbs > 0 then
		dropped = math.floor(data.Orbs * Config.PvP.DropPercent)
		if dropped > 0 then
			data.Orbs -= dropped
			Deps.World.SpawnLoot(position, dropped)
		end
		Deps.MarkDirty(victim)
	end

	if killer then
		local kData = Deps.DataService.Get(killer)
		if kData then
			kData.Kills += 1
			Deps.Quests.Add(killer, "Kill", 1)
			-- RECOMPENSA: cazar a alguien con racha paga monedas extra
			if victimStreak >= Config.PvP.BountyStreak then
				local zone = data and Config.Zones[data.Zone] or Config.Zones[1]
				local bounty = math.floor(Config.PvP.BountyCoins * victimStreak * zone.Mult)
				kData.Coins += bounty
				kData.TotalCoins += bounty
				Deps.Effect(killer, "Reward", bounty)
				Deps.Stats.AddHistory(kData, "🎯 Cobraste la recompensa de " .. victim.DisplayName .. ": 💰 " .. Util.Format(bounty))
				Deps.Announce("🎯 " .. killer.DisplayName .. " cobró la recompensa de " .. victim.DisplayName
					.. ": 💰 " .. Util.Format(bounty), Color3.fromRGB(255, 215, 0))
			end
			Deps.MarkDirty(killer)
		end
		streaks[killer] = (streaks[killer] or 0) + 1
		local s = streaks[killer]
		Deps.Effect(killer, "Killed", victim.DisplayName, dropped)
		if kData then
			Deps.Stats.AddHistory(kData, "🏆 Derrotaste a " .. victim.DisplayName
				.. (dropped > 0 and (" y le robaste " .. Util.Format(dropped) .. " orbes") or ""))
		end
		if data then
			Deps.Stats.AddHistory(data, "💫 " .. killer.DisplayName .. " te derrotó"
				.. (dropped > 0 and (" y te robó " .. Util.Format(dropped) .. " orbes") or ""))
		end
		Deps.Effect(victim, "Died", killer.DisplayName, dropped)
		Deps.Announce("🏆 " .. killer.DisplayName .. " derrotó a " .. victim.DisplayName
			.. (dropped > 0 and (" y soltó " .. Util.Format(dropped) .. " orbes") or ""), Color3.fromRGB(255, 110, 110))
		if s == 3 or s == 5 or s == 10 or (s > 10 and s % 5 == 0) then
			Deps.Announce("🔥 " .. killer.DisplayName .. " lleva una racha de " .. s .. " bajas!", Color3.fromRGB(255, 160, 40))
		end
		killer:SetAttribute("Streak", s)
		Combat.UpdateTag(killer)
	else
		Deps.Effect(victim, "Died", nil, 0)
	end
	victim:SetAttribute("Streak", 0)
end

---------------------------------------------------------------------------
-- Cartel sobre la cabeza: nombre, título, bajas y RECOMPENSA
---------------------------------------------------------------------------
function Combat.UpdateTag(player)
	local data = Deps.DataService.Get(player)
	local head = player.Character and player.Character:FindFirstChild("Head")
	if not data or not head then
		return
	end
	local gui = head:FindFirstChild("PlayerTag")
	if not gui then
		gui = Instance.new("BillboardGui")
		gui.Name = "PlayerTag"
		-- tamaño en studs: se achica con la distancia y no tapa la pantalla
		gui.Size = UDim2.fromScale(4.6, 1.85)
		gui.StudsOffset = Vector3.new(0, 2.8, 0)
		gui.MaxDistance = 90
		gui.LightInfluence = 0
		gui.ResetOnSpawn = false
		local function label(name, y, h)
			local l = Instance.new("TextLabel")
			l.Name = name
			l.Size = UDim2.new(1, 0, h, 0)
			l.Position = UDim2.fromScale(0, y)
			l.BackgroundTransparency = 1
			l.Font = Enum.Font.FredokaOne
			l.TextScaled = true
			l.TextColor3 = Color3.new(1, 1, 1)
			local st = Instance.new("UIStroke")
			st.Thickness = 2
			st.Parent = l
			l.Parent = gui
			return l
		end
		label("BountyLabel", 0, 0.24)
		label("NameLabel", 0.24, 0.34)
		label("InfoLabel", 0.58, 0.24)
		-- barra de vida
		local back = Instance.new("Frame")
		back.Name = "HpBack"
		back.Size = UDim2.new(0.7, 0, 0.11, 0)
		back.Position = UDim2.fromScale(0.15, 0.86)
		back.BackgroundColor3 = Color3.fromRGB(30, 30, 40)
		back.BorderSizePixel = 0
		local c1 = Instance.new("UICorner")
		c1.CornerRadius = UDim.new(1, 0)
		c1.Parent = back
		local fill = Instance.new("Frame")
		fill.Name = "HpFill"
		fill.Size = UDim2.fromScale(1, 1)
		fill.BackgroundColor3 = Color3.fromRGB(80, 220, 90)
		fill.BorderSizePixel = 0
		local c2 = c1:Clone()
		c2.Parent = fill
		fill.Parent = back
		back.Parent = gui
		gui.Parent = head
		local hum = player.Character:FindFirstChildOfClass("Humanoid")
		if hum then
			local function update()
				local frac = hum.MaxHealth > 0 and math.clamp(hum.Health / hum.MaxHealth, 0, 1) or 0
				fill.Size = UDim2.fromScale(frac, 1)
				fill.BackgroundColor3 = frac > 0.5 and Color3.fromRGB(80, 220, 90)
					or (frac > 0.25 and Color3.fromRGB(240, 180, 40) or Color3.fromRGB(230, 50, 60))
			end
			hum.HealthChanged:Connect(update)
			hum:GetPropertyChangedSignal("MaxHealth"):Connect(update)
			update()
		end
	end
	local title = Config.TitleFor(data.Rebirths)
	local streak = streaks[player] or 0
	gui.NameLabel.Text = player.DisplayName
	gui.NameLabel.TextColor3 = title.Color
	local teamName = Deps.Teams.TeamName(player)
	gui.InfoLabel.Text = "⭐ " .. title.Name .. "  •  ⚔️ " .. data.Kills .. (teamName and ("  •  🤝 " .. teamName) or "")
	gui.InfoLabel.TextColor3 = title.Color
	if streak >= Config.PvP.BountyStreak then
		local zone = Config.Zones[data.Zone] or Config.Zones[1]
		gui.BountyLabel.Text = "🎯 💰 " .. Util.Format(Config.PvP.BountyCoins * streak * zone.Mult) .. "  🔥" .. streak
		gui.BountyLabel.TextColor3 = Color3.fromRGB(255, 90, 70)
		gui.BountyLabel.Visible = true
	else
		gui.BountyLabel.Visible = false
	end
end

---------------------------------------------------------------------------
-- Equipar / comprar
---------------------------------------------------------------------------
function Combat.GiveWeapon(player)
	local data = Deps.DataService.Get(player)
	local def = data and Config.WeaponById[data.Weapon] or Config.Weapons[1]
	local backpack = player:FindFirstChildOfClass("Backpack")
	if not backpack then
		return
	end
	local wasHeld = false
	for _, container in ipairs({ backpack, player.Character }) do
		if container then
			for _, item in ipairs(container:GetChildren()) do
				if item:IsA("Tool") and item:GetAttribute("WeaponId") then
					wasHeld = wasHeld or container == player.Character
					item:Destroy()
				end
			end
		end
	end
	local skin = data and data.WeaponSkin ~= "" and data.WeaponSkins[data.WeaponSkin] and Config.WeaponSkinById[data.WeaponSkin] or nil
	local tool = buildTool(def, skin)
	tool.Activated:Connect(function()
		attack(player, tool, def)
	end)
	tool.Parent = backpack
	-- si tenía el arma en la mano (p. ej. al cambiar de skin o de arma), la nueva queda en la mano
	local hum = wasHeld and player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum and hum.Health > 0 then
		hum:EquipTool(tool)
	end
end

function Combat.BuyWeapon(player, id)
	local data = Deps.DataService.Get(player)
	local def = type(id) == "string" and Config.WeaponById[id]
	if not data or not def then
		return fail("Arma inválida")
	end
	if data.Weapons[id] then
		return Combat.EquipWeapon(player, id)
	end
	if def.Zone and data.Zone < def.Zone then
		return fail("🔒 Primero desbloquea " .. Config.Zones[def.Zone].Name)
	end
	if data.Coins < def.Price then
		return fail("Te faltan 💰 " .. Util.Format(def.Price - data.Coins))
	end
	data.Coins -= def.Price
	data.Weapons[id] = true
	Deps.Effect(player, "Upgrade", id)
	Deps.Notify(player, def.Icon .. " ¡Compraste " .. def.Name .. "!", "gold")
	return Combat.EquipWeapon(player, id)
end

function Combat.EquipWeapon(player, id)
	local data = Deps.DataService.Get(player)
	if not data or type(id) ~= "string" or not data.Weapons[id] then
		return fail("No tienes esa arma")
	end
	data.Weapon = id
	Combat.GiveWeapon(player)
	Deps.MarkDirty(player)
	return { ok = true }
end

-- 🎨 Skins de arma: se compran con ⭐ (las exclusivas solo con Robux) y se ponen en cualquier arma
function Combat.BuyWeaponSkin(player, id)
	local data = Deps.DataService.Get(player)
	local sk = type(id) == "string" and Config.WeaponSkinById[id]
	if not data or not sk then
		return fail("Skin inválida")
	end
	if data.WeaponSkins[id] then
		return Combat.EquipWeaponSkin(player, id)
	end
	if sk.Exclusive then
		return fail("Esta skin es exclusiva: se compra con Robux") -- (el cliente abre la compra)
	end
	if (data.Stars or 0) < sk.Stars then
		return fail("Te faltan ⭐ " .. (sk.Stars - (data.Stars or 0)))
	end
	data.Stars -= sk.Stars
	data.WeaponSkins[id] = true
	Deps.Effect(player, "Upgrade", id)
	Deps.Notify(player, sk.Icon .. " ¡Skin de arma " .. sk.Name .. "!", "gold")
	return Combat.EquipWeaponSkin(player, id)
end

function Combat.EquipWeaponSkin(player, id)
	local data = Deps.DataService.Get(player)
	if not data or type(id) ~= "string" then
		return fail("Skin inválida")
	end
	if id ~= "" and not data.WeaponSkins[id] then
		return fail("No tienes esa skin")
	end
	data.WeaponSkin = id
	Combat.GiveWeapon(player)
	Deps.MarkDirty(player)
	return { ok = true }
end

---------------------------------------------------------------------------
-- Ciclo del personaje
---------------------------------------------------------------------------
function Combat.OnCharacter(player, character)
	if Deps.Comp and Deps.Comp.OnCharacter(player, character) then
		return -- el modo competitivo se encarga (reaparecer en su mapa)
	end
	local data = Deps.DataService.Get(player)
	local humanoid = character:WaitForChild("Humanoid", 10)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	if not data or not humanoid or not root then
		return
	end
	task.wait() -- deja que Roblox termine de colocarlo en el SpawnLocation
	character:PivotTo(Deps.World.HomeCFrame(data.Zone))
	Deps.Stats.ApplyCharacter(player, data, true)

	local ff = Instance.new("ForceField")
	ff.Visible = true
	ff.Parent = character
	task.delay(Config.PvP.SpawnShield, function()
		if ff.Parent then
			ff:Destroy()
		end
	end)

	Combat.GiveWeapon(player)
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None -- usamos nuestro cartel
	Combat.UpdateTag(player)

	humanoid.Died:Connect(function()
		onDied(player, root.Position)
	end)
end

function Combat.Init(deps)
	Deps = deps
	-- skins arcoíris: cambian de color poco a poco
	task.spawn(function()
		while true do
			local t = os.clock()
			for p, offset in pairs(rainbowParts) do
				if p.Parent then
					p.Color = Color3.fromHSV((t * 0.25 + offset) % 1, 0.75, 1)
				else
					rainbowParts[p] = nil
				end
			end
			task.wait(0.1)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastCombat[player] = nil
		lastAttacker[player] = nil
		cooldowns[player] = nil
		streaks[player] = nil
	end)
end

return Combat
