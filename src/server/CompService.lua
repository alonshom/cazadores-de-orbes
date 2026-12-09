--[[
	CompService — 🏆 MODO COMPETITIVO ("Rivals con mascotas").

	• Portal en el Volcán Rugiente, isla 4 (o botón 🏆; se abre al llegar a esa isla) → LOBBY flotante con 4 círculos: 1v1, 2v2, 3v3, 4v4.
	• Cuando un círculo se llena (o pasan 20 s) empieza la partida. Si faltan
	  jugadores se completan con BOTS.
	• Cada partida construye una ARENA nueva (8 temas, ver CompMaps.lua) del tamaño
	  justo para el modo. Al inicio cada uno elige: 1 ARMA competitiva, 1 OBJETO
	  de apoyo y 2 MASCOTAS de su colección (cada mascota tiene un ROL:
	  atacante, sanadora, guardiana o veloz; las más raras ayudan un poco más).
	• v25 (estilo shooter de arena): 4 casillas → 1 principal, 2 secundaria, 3 cuerpo a cuerpo y
	  Q utilidad. Armas de fuego con cargador, recarga (R), disparo instantáneo y TIRO A LA CABEZA,
	  lanzapetardos (salto cohete), deslizarse (C), salto deslizado, primera o tercera persona (V).
	• Gana la partida el primero en ganar 5 rondas. Quien llega a 0 de vida queda fuera de la ronda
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
local CompMaps = require(script.Parent.CompMaps)

local Comp = {}
local Deps
local C = Config.Comp
local M = Enum.Material
local rgb = Color3.fromRGB

local root -- workspace.Competitivo
local fxFolder
local lobby -- { pads = {...}, exitPos }
local arenaSlots = {} -- [k] = true si la arena k está ocupada
local themeLastUsed = {} -- [mapId] = os.clock() (para que salgan todos los mapas)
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

local function cyl(props, pos, radius, height)
	-- cilindro de pie (los cilindros de Roblox van a lo largo de X)
	props.Shape = Enum.PartType.Cylinder
	props.Size = Vector3.new(height, radius * 2, radius * 2)
	props.CFrame = CFrame.new(pos) * CFrame.Angles(0, 0, math.pi / 2)
	return part(props)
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
		local a = math.rad(-135 + (i - 1) * (360 / #C.Modes))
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
	f.hum.UseJumpPower = true
	f.hum.JumpPower = C.JumpPower or 50
	f.stamina = 100
	if f.player then
		f.player.DevEnableMouseLock = false -- Shift = correr (no fijar cámara)
	end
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

local function sendAmmo(f, w)
	w = w or (f.loadout and f.loadout.weapon)
	if not f.player or not w then
		return
	end
	if not w.Mag then
		Deps.Effect(f.player, "CompAmmo", w.Id, nil)
		return
	end
	local reloading = f.reloadId == w.Id and math.max(0, (f.reloadUntil or 0) - now()) or 0
	Deps.Effect(f.player, "CompAmmo", w.Id, math.floor((f.ammo[w.Id] or w.Mag) + 0.001), w.Mag, reloading,
		w.Heat and now() < (f.overheatUntil or 0) or false)
end

-- Sacar un arma (teclas 1, 2, 3): tarda un poquito y cancela la recarga
local function onEquip(f, w, tool)
	if not f.loadout then
		return
	end
	f.loadout.weapon = w
	f.tool = tool
	f.reloadId = nil
	f.cdWeapon = math.max(f.cdWeapon or 0, now() + (w.Equip or C.EquipTime or 0.3))
	if w.Kind == "Melee" then
		f.aiming = false
	end
	sendAmmo(f, w)
	if f.player then
		Deps.Effect(f.player, "CompEquip", w.Id)
	end
end

local function buildCompTool(f, w, slot)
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
	tool:SetAttribute("CompSlot", slot)
	tool:SetAttribute("CompStyle", w.Style)
	tool.ToolTip = w.Icon .. " " .. w.Name
	tool.CanBeDropped = false
	return tool
end

local function giveWeapon(f)
	if not f.loadout then
		return
	end
	local backpack = f.player and f.player:FindFirstChildOfClass("Backpack")
	removeTools(f.model, backpack)
	f.ammo = f.ammo or {}
	if f.player and f.loadout.slots then
		-- 3 armas en la barra: 1 principal, 2 secundaria, 3 cuerpo a cuerpo
		f.tools = {}
		for _, slot in ipairs(Config.CompSlots) do
			local w = f.loadout.slots[slot]
			if w then
				local tool = buildCompTool(f, w, slot)
				f.tools[slot] = tool
				tool.Equipped:Connect(function()
					onEquip(f, w, tool)
				end)
				tool.Parent = backpack
			end
		end
		local first = f.tools.Primary or f.tools.Secondary or f.tools.Melee
		f.loadout.weapon = f.loadout.slots.Primary or f.loadout.weapon
		f.tool = first
		if first and f.hum and f.hum.Health > 0 then
			f.hum:EquipTool(first)
		end
		return
	end
	local w = f.loadout.weapon
	local tool = buildCompTool(f, w, w.Slot)
	f.tool = tool
	tool.Parent = f.player and backpack or f.model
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
	local weapons = {}
	for _, w in ipairs(Config.CompWeapons) do
		table.insert(weapons, w.Id)
	end
	local items = { "Medkit", "Bomb", "Dash", "Bubble", "Wall" }
	-- los bots usan más las armas de fuego (como los jugadores)
	local pick = Config.CompWeaponById[weapons[math.random(#weapons)]]
	if math.random() < 0.55 then
		local guns = math.random() < 0.7 and Config.CompBySlot.Primary or Config.CompBySlot.Secondary
		pick = guns[math.random(#guns)]
	end
	return {
		weapon = pick,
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
local startSlide -- (definida abajo)

local function heal(f, amount, by)
	if f.out or not f.hum then
		return
	end
	local before = f.hum.Health
	f.hum.Health = math.min(f.hum.MaxHealth, before + amount)
	local healed = math.floor(f.hum.Health - before + 0.5)
	if healed > 0 then
		floatAt(f.match, f.root.Position + Vector3.new(0, 3.5, 0), "+" .. healed, rgb(110, 255, 140))
		tellMatch(f.match, "CompFx", "Heal", f.model)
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
	tellMatch(match, "CompFx", "Flash", target.model)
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

local function fighterByPart(match, inst)
	for _, o in ipairs(match.fighters) do
		if o.model and inst:IsDescendantOf(o.model) then
			return o
		end
	end
	return nil
end

-- 💥 explosión (lanzapetardos y granada): daña en área y empuja; a ti solo te empuja (¡salto cohete!)
local function explodeAt(match, pos, owner, amount, radius, selfKnock, slowIt)
	tellMatch(match, "Slam", pos - Vector3.new(0, 0.8, 0), rgb(255, 140, 40), radius)
	tellMatch(match, "CompFx", "Boom", pos, radius)
	make("Explosion", { Position = pos, BlastRadius = 0, BlastPressure = 0, DestroyJointRadiusPercent = 0, Parent = fxFolder })
	for _, e in ipairs(enemiesOf(owner)) do
		local d = (e.root.Position - pos).Magnitude
		if d <= radius then
			local dealt = damage(e, amount * (1 - 0.5 * d / radius), owner)
			if dealt > 0 then
				local away = e.root.Position - pos
				knock(e, (away.Magnitude > 0.1 and away.Unit or Vector3.yAxis) * 45 + Vector3.new(0, 30, 0))
				if slowIt and now() > (e.slowImmuneUntil or 0) then
					e.slowUntil = now() + slowIt.SlowTime
					e.slowImmuneUntil = e.slowUntil + 1.5
					e.slowMult = slowIt.Slow
					floatAt(match, e.root.Position + Vector3.new(0, 5.5, 0), "🧊 ¡Lento!", rgb(150, 220, 255))
				end
				if owner.player then
					Deps.Effect(owner.player, "Hit", e.root.Position, dealt)
				end
			end
		end
	end
	if selfKnock and owner.root and not owner.out then
		local away = owner.root.Position - pos
		local d = away.Magnitude
		if d <= radius * 0.8 then
			local k = 1 - d / (radius * 0.8)
			local dir = d > 0.1 and away.Unit or Vector3.yAxis
			dir = (dir + Vector3.new(0, 1.2, 0)).Unit
			knock(owner, dir * (C.RocketSelfKnock or 75) * (0.5 + 0.5 * k))
			owner.slideUntil = 0
		end
	end
	damageWalls(match, pos, radius, amount)
end

---------------------------------------------------------------------------
-- Armas
---------------------------------------------------------------------------
local function eyeOf(f)
	local head = f.model and f.model:FindFirstChild("Head")
	return head and head.Position or (f.root.Position + Vector3.new(0, 1.5, 0))
end

-- 🔫 disparo instantáneo: el servidor traza la bala desde tu cabeza hacia donde apuntas
local function fireGun(f, w, aim)
	local match = f.match
	local eye = eyeOf(f)
	local target = typeof(aim) == "Vector3" and aim or (eye + f.root.CFrame.LookVector * 100)
	local base = target - eye
	if base.Magnitude < 0.5 then
		base = f.root.CFrame.LookVector
	end
	base = base.Unit
	local spreadDeg = w.Spread or 0
	if f.aiming then
		spreadDeg = w.AimSpread or spreadDeg * (C.AimSpread or 0.5)
	end
	if f.sprintActive or now() < (f.slideUntil or 0) then
		spreadDeg *= 1.35
	end
	if f.hum.FloorMaterial == Enum.Material.Air then
		spreadDeg *= 1.25
	end
	local spread = math.rad(spreadDeg)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.IgnoreWater = true
	local exclude = { fxFolder, f.model }
	for _, o in ipairs(match.fighters) do
		if (o.out or o.left) and o.model then
			table.insert(exclude, o.model)
		end
	end
	params.FilterDescendantsInstances = exclude
	local right = f.root.CFrame.RightVector
	local muzzle = eye + base * 2.2 + right * 0.9 - Vector3.new(0, 0.7, 0)
	local hits = {}
	local ends = {}
	for _ = 1, w.Pellets or 1 do
		local dir = base
		if spread > 0 then
			dir = (CFrame.lookAt(Vector3.zero, base) * CFrame.Angles((math.random() - 0.5) * spread * 2, (math.random() - 0.5) * spread * 2, 0)).LookVector
		end
		local res = workspace:Raycast(eye, dir * w.Range, params)
		local endPos = res and res.Position or (eye + dir * w.Range)
		table.insert(ends, endPos)
		if res then
			local victim = fighterByPart(match, res.Instance)
			if victim and victim.team ~= f.team and not victim.out then
				local dist = (res.Position - eye).Magnitude
				local amount = w.Damage
				if w.Falloff and dist > w.Falloff then
					amount *= 1 - 0.4 * math.clamp((dist - w.Falloff) / math.max(1, w.Range - w.Falloff), 0, 1)
				end
				local head = res.Instance.Name == "Head"
				if head then
					amount *= w.Headshot or C.HeadshotMult or 1.5
				end
				local h = hits[victim] or { amount = 0, head = false }
				h.amount += amount
				h.head = h.head or head
				hits[victim] = h
			elseif match.walls[res.Instance] then
				damageWalls(match, res.Position, 1, w.Damage)
			end
		end
	end
	tellMatch(match, "CompFx", "Tracers", muzzle, ends, w.Color, f.model)
	for victim, h in pairs(hits) do
		local dealt = damage(victim, h.amount, f, h.head and { color = rgb(255, 220, 60) } or nil)
		if dealt > 0 then
			if w.Pellets then
				knock(victim, base * 22 + Vector3.new(0, 6, 0))
			end
			if h.head then
				floatAt(match, victim.root.Position + Vector3.new(0, 5.5, 0), "🎯 ¡A LA CABEZA!", rgb(255, 220, 60))
			end
			if f.player then
				Deps.Effect(f.player, "Hit", victim.root.Position, dealt, h.head)
			end
		end
	end
end

local function startReload(f)
	local w = f.loadout and f.loadout.weapon
	if not w or not w.Mag or w.Heat or f.reloadId == w.Id or f.out then
		return
	end
	if (f.ammo[w.Id] or w.Mag) >= w.Mag then
		return
	end
	f.reloadId = w.Id
	f.reloadUntil = now() + w.Reload
	tellMatch(f.match, "CompAnim", f.model, "Reload")
	sendAmmo(f, w)
end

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
	f.air = f.hum.FloorMaterial == Enum.Material.Air
	if w.Id == "Spear" then
		tellMatch(f.match, "CompFx", "Thrust", from, dir, w.Range, w.Color)
	elseif w.Id ~= "Hammer" then
		tellMatch(f.match, "CompFx", "Slash", CFrame.lookAt(from, from + dir), w.Range, w.Color)
	end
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
		if f.air then
			amount *= C.AirBonus or 1
			floatAt(f.match, e.root.Position + Vector3.new(0, 5.5, 0), "🦅 ¡AÉREO!", rgb(255, 230, 120))
		end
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

local CONFETTI = { rgb(255, 90, 160), rgb(90, 200, 255), rgb(255, 220, 70), rgb(130, 240, 110), rgb(200, 120, 255) }

local function shoot(f, w, aim)
	local match = f.match
	local from = f.root.Position + Vector3.new(0, 1.5, 0)
	local target = typeof(aim) == "Vector3" and aim or (from + f.root.CFrame.LookVector * 50)
	local base = target - from
	if base.Magnitude < 1 then
		base = f.root.CFrame.LookVector
	end
	base = base.Unit
	-- no apuntar demasiado hacia arriba o abajo (el lanzapetardos sí: ¡salto cohete!)
	if math.abs(base.Y) > 0.5 and w.Kind ~= "Rocket" then
		base = (flat(base).Unit * 0.87 + Vector3.new(0, math.sign(base.Y) * 0.5, 0)).Unit
	end
	local aimed = f.aiming == true
	tellMatch(match, "CompFx", "Muzzle", from + base * 2.5, w.Color)
	local spread = math.rad(w.Spread or 0) * (aimed and (C.AimSpread or 1) or 1)
	for n = 1, w.Pellets or 1 do
		local dir = base
		if spread > 0 then
			dir = (CFrame.lookAt(Vector3.zero, base) * CFrame.Angles((math.random() - 0.5) * spread * 2, (math.random() - 0.5) * spread * 2, 0)).LookVector
		end
		local color, size, mat, shape = w.Color, Vector3.new(1.1, 1.1, 1.1), M.Neon, Enum.PartType.Ball
		if w.Id == "Bow" then
			color, size, mat, shape = rgb(150, 100, 60), Vector3.new(0.25, 0.25, 2.4), M.Wood, Enum.PartType.Block
		elseif w.Id == "Blaster" then
			size, shape = Vector3.new(0.3, 0.3, 2.6), Enum.PartType.Block
		elseif w.Kind == "Rocket" then
			color, size, mat, shape = rgb(255, 220, 70), Vector3.new(0.7, 0.7, 1.8), M.Neon, Enum.PartType.Block
		elseif w.Pellets then
			color, size, shape = CONFETTI[(n - 1) % #CONFETTI + 1], Vector3.new(0.5, 0.5, 0.5), Enum.PartType.Block
		end
		local p = part({ Name = "Proyectil", Size = size, Shape = shape, CFrame = CFrame.lookAt(from + dir * 2, from + dir * 3), Color = color, Material = mat,
			CanCollide = false, CanQuery = false, Parent = fxFolder })
		local a0 = make("Attachment", { Position = Vector3.new(0, 0, 0.8), Parent = p })
		local a1 = make("Attachment", { Position = Vector3.new(0, 0, -0.8), Parent = p })
		make("Trail", { Attachment0 = a0, Attachment1 = a1, Lifetime = 0.2, Color = ColorSequence.new(w.Id == "Bow" and Color3.new(1, 1, 1) or color),
			Transparency = NumberSequence.new(0.3, 1), LightEmission = 0.6, Parent = p })
		table.insert(match.projectiles, { part = p, pos = from + dir * 2, dir = dir, speed = w.Speed * (aimed and (C.AimProjectileSpeed or 1) or 1),
			traveled = 0, owner = f, w = w, aimed = aimed })
	end
end

-- 🌙 Bumerán: va hasta su alcance (o hasta chocar) y vuelve a tu mano
local function throwBoomerang(f, w, aim)
	local from = f.root.Position + Vector3.new(0, 1.5, 0)
	local dir = aimDir(f, aim)
	local p = part({ Name = "Bumeran", Size = Vector3.new(3, 0.35, 0.8), CFrame = CFrame.new(from + dir * 2), Color = w.Color, Material = M.Neon,
		CanCollide = false, CanQuery = false, Parent = fxFolder })
	local p2 = part({ Name = "Bumeran2", Size = Vector3.new(0.8, 0.35, 3), CFrame = CFrame.new(from + dir * 2), Color = w.Color:Lerp(Color3.new(1, 1, 1), 0.3),
		Material = M.Neon, CanCollide = false, CanQuery = false, Parent = p })
	local a0 = make("Attachment", { Position = Vector3.new(1.4, 0, 0), Parent = p })
	local a1 = make("Attachment", { Position = Vector3.new(-1.4, 0, 0), Parent = p })
	make("Trail", { Attachment0 = a0, Attachment1 = a1, Lifetime = 0.25, Color = ColorSequence.new(w.Color), Transparency = NumberSequence.new(0.4, 1),
		LightEmission = 0.8, Parent = p })
	table.insert(f.match.projectiles, { part = p, pos = from + dir * 2, dir = dir, speed = w.Speed, traveled = 0, owner = f, w = w,
		boomer = true, hit = {}, life = 0, spin = 0, part2 = p2 })
end

local function stepBoomerang(match, pr, dt)
	local w, o = pr.w, pr.owner
	pr.life += dt
	if pr.life > 4 then
		return true
	end
	if pr.returning then
		if not o.root or not o.root.Parent or o.out then
			return true
		end
		local to = o.root.Position + Vector3.new(0, 1, 0) - pr.pos
		if to.Magnitude < 3 then
			return true
		end
		pr.dir = to.Unit
	end
	local step = pr.speed * dt * (pr.returning and 1.15 or 1)
	local nextPos = pr.pos + pr.dir * step
	for _, e in ipairs(enemiesOf(o)) do
		if not pr.hit[e] then
			local rp = e.root.Position
			local seg = nextPos - pr.pos
			local t = math.clamp((rp - pr.pos):Dot(seg) / math.max(seg:Dot(seg), 1e-6), 0, 1)
			if ((pr.pos + seg * t) - rp).Magnitude <= 3.8 then
				pr.hit[e] = true
				local dealt = damage(e, w.Damage, o)
				if dealt > 0 then
					knock(e, pr.dir * 18 + Vector3.new(0, 8, 0))
					if o.player then
						Deps.Effect(o.player, "Hit", rp, dealt)
					end
				end
				burst(rp, w.Color, 10)
			end
		end
	end
	if not pr.returning then
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { match.map.folder, workspace.Terrain }
		local hit = workspace:Raycast(pr.pos, nextPos - pr.pos, params)
		pr.traveled += step
		if hit or pr.traveled >= w.Range then
			pr.returning = true
			pr.hit = {} -- a la vuelta puede volver a pegar
			if hit then
				nextPos = hit.Position - pr.dir * 0.5
				burst(hit.Position, w.Color, 6)
			end
		end
	end
	pr.pos = nextPos
	pr.spin += dt * 22
	pr.part.CFrame = CFrame.new(nextPos) * CFrame.Angles(0, pr.spin, 0)
	pr.part2.CFrame = pr.part.CFrame
	return false
end

local function stepProjectiles(match, dt)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.IgnoreWater = true
	for i = #match.projectiles, 1, -1 do
		local pr = match.projectiles[i]
		local w = pr.w
		if pr.boomer then
			if stepBoomerang(match, pr, dt) then
				pr.part:Destroy()
				table.remove(match.projectiles, i)
			end
			continue
		end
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
		-- el báculo de vida cura a los aliados que toca
		local healAlly
		if not hitF and w.AllyHeal then
			for _, a in ipairs(alliesOf(pr.owner)) do
				if a ~= pr.owner and a.root then
					local rp = a.root.Position
					local seg = nextPos - pr.pos
					local t = math.clamp((rp - pr.pos):Dot(seg) / math.max(seg:Dot(seg), 1e-6), 0, 1)
					if ((pr.pos + seg * t) - rp).Magnitude <= 3 and a.hum.Health < a.hum.MaxHealth then
						healAlly = a
						break
					end
				end
			end
		end
		if healAlly then
			heal(healAlly, w.AllyHeal, pr.owner)
			done = true
		elseif hitF and w.Radius then
			explodeAt(match, nextPos, pr.owner, w.Damage, w.Radius, w.RocketJump)
			done = true
		elseif hitF then
			local amount = w.Damage
			if w.FarBonus and pr.traveled > 50 then
				amount *= w.FarBonus
			end
			if pr.aimed then
				amount *= C.AimDamage or 1
			end
			local dealt = damage(hitF, amount, pr.owner)
			if dealt > 0 and w.LifeSteal then
				heal(pr.owner, w.LifeSteal, pr.owner)
			end
			if dealt > 0 then
				local kn = 1 / (w.Pellets or 1)
				knock(hitF, pr.dir * 25 * kn + Vector3.new(0, 10 * kn, 0))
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
				if w.Radius then
					explodeAt(match, hit.Position + hit.Normal * 0.5, pr.owner, w.Damage, w.Radius, w.RocketJump)
				else
					if match.walls[hit.Instance] then
						damageWalls(match, hit.Position, 1, w.Damage)
					end
					burst(hit.Position, w.Color, 6)
				end
				done = true
			end
		end
		pr.traveled += step
		if not done and w.Radius and pr.traveled > w.MaxRange then
			explodeAt(match, nextPos, pr.owner, w.Damage, w.Radius, w.RocketJump)
		end
		if done or pr.traveled > w.MaxRange then
			pr.part:Destroy()
			table.remove(match.projectiles, i)
		else
			pr.pos = nextPos
			pr.part.CFrame = CFrame.lookAt(nextPos, nextPos + pr.dir)
		end
	end
end

-- animación del brazo que ven todos (la hace el cliente)
local ANIM_OF = { Sword = "Slash", Daggers = "Slash", Hammer = "Slam", Spear = "Thrust", Bow = "Draw", IceStaff = "Cast", LifeStaff = "Cast",
	Blaster = "Shoot", Confetti = "Shoot", Boomerang = "Throw", Fists = "Punch", SneakKnife = "Slash" }

local function useWeapon(f, aim)
	local w = f.loadout.weapon
	local t = now()
	if t < (f.cdWeapon or 0) then
		return false
	end
	if f.player and f.loadout.slots and (not f.tool or f.tool.Parent ~= f.model) then
		return false -- no tiene ningún arma en la mano
	end
	local match = f.match
	if w.Mag then
		if f.reloadId == w.Id then
			return false
		end
		if w.Heat and t < (f.overheatUntil or 0) then
			return false
		end
		if (f.ammo[w.Id] or w.Mag) < 1 then
			startReload(f)
			return false
		end
	end
	f.cdWeapon = t + w.Cooldown * (f.bot and (C.BotCooldownMult or 1) or 0.85) -- (un poco de margen por el lag)
	f.lastShot = t
	tellMatch(match, "CompAnim", f.model, ANIM_OF[w.Id] or ((w.Kind == "Gun" or w.Kind == "Rocket") and "Shoot" or "Slash"))
	if w.Kind == "Gun" or w.Kind == "Rocket" then
		for n = 1, w.Burst or 1 do
			task.delay((n - 1) * (w.BurstGap or 0.09), function()
				if f.out or f.left or match.phase ~= "Fight" or not f.root or not f.root.Parent or f.loadout.weapon ~= w then
					return
				end
				local a = f.ammo[w.Id] or w.Mag
				if a < 1 then
					return
				end
				f.ammo[w.Id] = a - 1
				if w.Kind == "Rocket" then
					shoot(f, w, aim)
				else
					fireGun(f, w, aim)
				end
				if w.Heat and f.ammo[w.Id] < 1 then
					-- ¡se calentó! no dispara un ratito
					f.overheatUntil = now() + 1.6
					floatAt(match, f.root.Position + Vector3.new(0, 4.5, 0), "🔥 ¡Caliente!", rgb(255, 120, 60))
				end
				sendAmmo(f, w)
				if f.ammo[w.Id] < 1 and not w.Heat then
					task.delay(0.15, function()
						if f.loadout.weapon == w then
							startReload(f)
						end
					end)
				end
			end)
		end
	elseif w.Kind == "Projectile" then
		for n = 1, w.Burst or 1 do
			task.delay((n - 1) * (w.BurstGap or 0.09), function()
				if f.out or f.left or match.phase ~= "Fight" or not f.root or not f.root.Parent then
					return
				end
				shoot(f, w, aim)
			end)
		end
	elseif w.Kind == "Boomerang" then
		if f.tool then
			-- el bumerán sale de tu mano hasta que vuelve
			for _, d in ipairs(f.tool:GetDescendants()) do
				if d:IsA("BasePart") and d.Name ~= "Handle" then
					d.Transparency = 1
				end
			end
			task.delay(math.min(w.Cooldown, 1.2), function()
				if f.tool and f.tool.Parent then
					for _, d in ipairs(f.tool:GetDescendants()) do
						if d:IsA("BasePart") and d.Name ~= "Handle" then
							d.Transparency = 0
						end
					end
				end
			end)
		end
		throwBoomerang(f, w, aim)
	else
		if f.tool then
			Deps.Combat.SwingVisual(f.tool, { Style = w.Style })
		end
		if w.Lunge then
			-- primero el impulso y el golpe un instante después (así el impulso te acerca y pega)
			knock(f, aimDir(f, aim) * w.Lunge * 4.5 + Vector3.new(0, 6, 0))
			task.delay(0.18, function()
				if not f.out and not f.left and match.phase == "Fight" and f.root and f.root.Parent then
					meleeHit(f, w, aim)
				end
			end)
		else
			meleeHit(f, w, aim)
		end
	end
	return true
end

---------------------------------------------------------------------------
-- Objetos de apoyo
---------------------------------------------------------------------------
local ITEM = {}
function ITEM.Medkit(f, it)
	tellMatch(f.match, "CompAnim", f.model, "Cast")
	heal(f, it.Heal, f)
	return true
end
function ITEM.Dash(f, it, aim)
	local dir = f.hum.MoveDirection.Magnitude > 0.1 and flat(f.hum.MoveDirection).Unit or aimDir(f, aim)
	knock(f, dir * it.Distance * 3.2 + Vector3.new(0, 8, 0))
	burst(f.root.Position, Color3.new(1, 1, 1), 12)
	tellMatch(f.match, "CompFx", "Dash", f.model)
	return true
end
function ITEM.Bubble(f, it)
	tellMatch(f.match, "CompAnim", f.model, "Cast")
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
	tellMatch(f.match, "CompAnim", f.model, "Slam")
	local dir = aimDir(f, aim)
	local pos = f.root.Position + dir * 6
	local y = f.match.map.origin.Y
	local center = Vector3.new(pos.X, y + 4, pos.Z)
	local wallCF = CFrame.lookAt(center, center + dir) * CFrame.Angles(0, math.pi / 2, 0)
	local wall = part({ Name = "MuroJugador", Size = Vector3.new(1.6, 8, 12), CFrame = wallCF - Vector3.new(0, 7.8, 0),
		Color = C.TeamColors[f.team], Material = M.SmoothPlastic, Transparency = 0.15, Parent = fxFolder })
	-- sale del suelo
	TweenService:Create(wall, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { CFrame = wallCF }):Play()
	tellMatch(f.match, "Slam", Vector3.new(pos.X, y + 0.2, pos.Z), C.TeamColors[f.team], 6)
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
	tellMatch(match, "CompAnim", f.model, "Throw")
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
		explodeAt(match, pos, f, it.Damage, it.Radius, it.SelfKnock, it.Slow and it or nil)
	end)
	return true
end

ITEM.IceBomb = function(f, it, aim)
	return ITEM.Bomb(f, it, aim)
end

function ITEM.JumpPad(f, it, aim)
	local match = f.match
	tellMatch(match, "CompAnim", f.model, "Slam")
	local dir = aimDir(f, aim)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { fxFolder, f.model }
	local from = f.root.Position + dir * 4 + Vector3.new(0, 2, 0)
	local hit = workspace:Raycast(from, Vector3.new(0, -14, 0), params)
	if not hit then
		return false
	end
	local pos = hit.Position
	local pad = part({ Name = "PlataformaSalto", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.5, 6, 6),
		CFrame = CFrame.new(pos + Vector3.new(0, 0.25, 0)) * CFrame.Angles(0, 0, math.pi / 2), Color = rgb(90, 230, 110), Material = M.Neon,
		CanCollide = false, CanQuery = false, Parent = fxFolder })
	part({ Name = "PlataformaBorde", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.4, 7, 7),
		CFrame = CFrame.new(pos + Vector3.new(0, 0.15, 0)) * CFrame.Angles(0, 0, math.pi / 2), Color = C.TeamColors[f.team], Material = M.SmoothPlastic,
		CanCollide = false, CanQuery = false, Parent = pad })
	table.insert(match.map.hazards, { jump = true, pos = pos, r = 3.6, launch = it.Launch, temp = pad, shape = "circle" })
	tellMatch(match, "CompFx", "Pad", pos)
	task.delay(it.Duration, function()
		pad:Destroy()
		for k, hz in ipairs(match.map.hazards) do
			if hz.temp == pad then
				table.remove(match.map.hazards, k)
				break
			end
		end
	end)
	return true
end
function ITEM.Smoke(f, it, aim)
	local match = f.match
	tellMatch(match, "CompAnim", f.model, "Throw")
	local from = f.root.Position
	local target = typeof(aim) == "Vector3" and aim or (from + f.root.CFrame.LookVector * 25)
	local off = flat(target - from)
	if off.Magnitude > it.MaxRange then
		off = off.Unit * it.MaxRange
	end
	local pos = Vector3.new(from.X + off.X, match.map.origin.Y + 1, from.Z + off.Z)
	tellMatch(match, "CompFx", "Smoke", pos, it.Radius, it.Duration)
	-- los bots no ven a través del humo
	match.smokes = match.smokes or {}
	local sm = { pos = pos, r = it.Radius, untilT = now() + it.Duration }
	table.insert(match.smokes, sm)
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
	-- 🌫️ el humo tapa la vista
	if match.smokes then
		local seg = to - from
		for _, sm in ipairs(match.smokes) do
			if now() < sm.untilT then
				local t = math.clamp((sm.pos - from):Dot(seg) / math.max(seg:Dot(seg), 1e-6), 0, 1)
				if ((from + seg * t) - sm.pos).Magnitude < sm.r then
					return false
				end
			end
		end
	end
	return workspace:Raycast(from, to - from, params) == nil
end

-- ¿el punto está dentro de una zona (círculo o rectángulo)?
local function hzIn(hz, pos, pad)
	pad = pad or 0
	local d = flat(pos - hz.pos)
	if hz.hx then
		return math.abs(d.X) <= hz.hx + pad and math.abs(d.Z) <= hz.hz + pad
	end
	return d.Magnitude <= hz.r + pad
end

-- ¿se puede pisar este punto? (sin lava)
local function safeSpot(map, pos)
	for _, hz in ipairs(map.hazards) do
		if hz.dps and hzIn(hz, pos, 2) then
			return false, hz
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

-- ¿hay una pared o bloque entre el bot y su meta?
local function blockedAhead(map, from, goal)
	local d = flat(goal - from)
	if d.Magnitude < 2 then
		return false
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { map.folder, workspace.Terrain }
	local dist = math.min(d.Magnitude, 12)
	return workspace:Raycast(from - Vector3.new(0, 0.5, 0), d.Unit * dist, params) ~= nil
end

local function botMoveTo(f, goal)
	f.goal = goal
	local map = f.match.map
	local me = f.root.Position
	local ok, hz = lineSafe(map, me, goal)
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
	if ok and not blockedAhead(map, me, goal) then
		f.path = nil
		f.hum:MoveTo(goal)
		return
	end
	-- hay algo en medio (castillo, torre, plataforma): buscamos un camino
	local t = now()
	if not f.path or t - (f.pathAt or 0) > 1 or (f.pathGoal and (f.pathGoal - goal).Magnitude > 8) then
		f.pathAt = t
		f.pathGoal = goal
		local path = PathfindingService:CreatePath({ AgentRadius = 2, AgentHeight = 5, AgentCanJump = true, WaypointSpacing = 4 })
		local okPath = pcall(function()
			path:ComputeAsync(f.root.Position, goal)
		end)
		if okPath and path.Status == Enum.PathStatus.Success then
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
		if safeSpot(map, wp.Position) then
			f.hum:MoveTo(wp.Position)
		else
			f.path = nil
			f.hum:MoveTo(goal)
		end
	else
		f.hum:MoveTo(goal)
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
			or (it.Id == "Wall" and w.Kind ~= "Melee" and hpFrac < 0.7 and td < 40) then
			useItem(f, tp)
		end
	end
	-- correr cuando está lejos (y le queda energía)
	f.sprint = td > 30 and (f.stamina or 100) > 35
	if w.Kind ~= "Melee" then
		local br = w.BotRange or { 16, 38 }
		local wantMin, wantMax = br[1], br[2]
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
		-- a veces salta para esquivar
		if math.random() < 0.03 then
			f.hum.Jump = true
		end
		local reach = w.Kind == "Gun" and math.min(w.Range, (w.BotRange and w.BotRange[2] or 60) * 1.4) or (w.MaxRange or w.Range)
		if w.Mag and (f.ammo[w.Id] or w.Mag) < 1 then
			startReload(f)
		end
		if td <= reach * 0.8 and lineOfSight(me + Vector3.new(0, 1.5, 0), tp, match) then
			-- apunta un poco adelantado si el objetivo se mueve
			local lead = w.Speed and target.root.AssemblyLinearVelocity * (td / w.Speed) * 0.7 or Vector3.zero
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
		if match.mode.GunGame and not killer.left then
			killer.ladderUp = true -- (se le cambia el arma en el ciclo de la partida)
		end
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

local function sendLoadout(f)
	if not f.player then
		return
	end
	local sl = f.loadout.slots or {}
	Deps.Effect(f.player, "CompLoadout", { Primary = sl.Primary and sl.Primary.Id, Secondary = sl.Secondary and sl.Secondary.Id,
		Melee = sl.Melee and sl.Melee.Id, Utility = f.loadout.item.Id })
end

-- 🎲 Arsenal: misma arma principal y secundaria para todos, distinta cada ronda
local function arsenalRound(match)
	local P, S = Config.CompBySlot.Primary, Config.CompBySlot.Secondary
	local p, s
	repeat
		p = P[math.random(#P)]
	until p ~= match.lastArsenalP or #P < 2
	repeat
		s = S[math.random(#S)]
	until s ~= match.lastArsenalS or #S < 2
	match.lastArsenalP, match.lastArsenalS = p, s
	for _, o in ipairs(match.fighters) do
		if not o.left and o.loadout then
			if o.player then
				o.loadout.slots = o.loadout.slots or {}
				o.loadout.slots.Primary, o.loadout.slots.Secondary = p, s
				o.loadout.weapon = p
			else
				o.loadout.weapon = math.random() < 0.6 and p or s
			end
			giveWeapon(o)
			sendLoadout(o)
			-- por si el arma no quedó en la mano
			task.delay(0.6, function()
				if o.tool and o.tool.Parent and o.tool.Parent ~= o.model and o.hum and o.hum.Health > 0 and not o.out then
					o.hum:EquipTool(o.tool)
				end
			end)
		end
	end
	tellMatch(match, "CompArsenal", p.Icon .. " " .. p.Name .. "  +  " .. s.Icon .. " " .. s.Name)
end

-- 🎖️ Escalera: pone el arma del nivel del luchador
local function ladderWeapon(o)
	local L = Config.CompLadder
	o.ladder = math.clamp(o.ladder or 1, 1, #L)
	local w = Config.CompWeaponById[L[o.ladder]]
	if o.player then
		o.loadout.slots = { Primary = w }
	end
	o.loadout.weapon = w
	if o.ammo then
		o.ammo[w.Id] = nil
	end
	o.reloadId = nil
	giveWeapon(o)
	sendLoadout(o)
	if o.player then
		Deps.Effect(o.player, "CompLadder", o.ladder, #L, w.Icon .. " " .. w.Name)
	end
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
	match.smokes = {}
	for k = #match.map.hazards, 1, -1 do
		local hz = match.map.hazards[k]
		if hz.temp then
			hz.temp:Destroy()
			table.remove(match.map.hazards, k)
		end
	end
	for _, o in ipairs(match.fighters) do
		if not o.left then
			o.out = false
			o.cdWeapon, o.cdItem = 0, 0
			o.ammo, o.reloadId, o.overheatUntil = {}, nil, 0
			o.slideUntil, o.slideCdUntil = 0, 0
			o.stamina, o.tired = 100, false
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
				sendAmmo(o)
			end
		end
	end
	if match.mode.Arsenal and match.round > 0 then
		arsenalRound(match)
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
		-- no eligió nada: rifle, pistola, puños, botiquín y sus 2 mejores mascotas
		local d = Config.CompDefaults
		Comp.Pick(f.player, { Primary = d.Primary, Secondary = d.Secondary, Melee = d.Melee, Utility = d.Utility, Pets = f.defaultPets or {} })
	end
	if not f.loadout then
		f.loadout = botLoadout()
	end
	computePassives(f)
	giveWeapon(f)
	if f.player then
		f.player:SetAttribute("Pets", petsString(f.loadout))
		sendLoadout(f)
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
	player.DevEnableMouseLock = true
	player:SetAttribute("CompState", "Lobby")
	player:SetAttribute("CompTeam", nil)
	player:SetAttribute("CompArena", nil)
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
		match.map.folder:Destroy()
		CompMaps.Clear(match.map)
		arenaSlots[match.map.k] = nil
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
	local w = f.loadout and f.loadout.weapon
	if w and w.Kind == "Melee" then
		s += w.SpeedBonus or 1.5 -- con el arma cuerpo a cuerpo en la mano corres un poco más
	end
	if t < (f.slideUntil or 0) then
		-- 🛝 deslizándote: rapidísimo al principio y se va frenando
		local k = (f.slideUntil - t) / (C.SlideTime or 0.75)
		return s * (1 + ((C.SlideBoost or 1.5) - 1) * k) * (C.SprintMult or 1)
	end
	if f.aiming then
		s *= C.AimSpeedMult or 1
	elseif f.sprintActive then
		s *= C.SprintMult or 1
	end
	if t < (f.slowUntil or 0) then
		s *= f.slowMult or 0.5
	end
	return s
end

local function stepFighters(match, dt)
	local map = match.map
	for _, o in ipairs(match.fighters) do
		if not o.left and o.root and o.root.Parent and o.hum then
			-- energía para correr
			local moving = o.hum.MoveDirection.Magnitude > 0.1
			o.stamina = o.stamina or 100
			if o.stamina <= 0 then
				o.tired = true
			elseif o.stamina >= 30 then
				o.tired = false
			end
			if o.sprint and not o.aiming and moving and not o.tired and not o.out then
				o.sprintActive = true
				o.stamina = math.max(0, o.stamina - (C.StaminaDrain or 30) * dt)
				o.staminaAt = now()
			else
				o.sprintActive = false
				if now() - (o.staminaAt or 0) > (C.StaminaDelay or 0.6) then
					o.stamina = math.min(100, o.stamina + (C.StaminaRegen or 20) * dt)
				end
			end
			-- recarga y armas que se enfrían
			if o.reloadId and now() >= (o.reloadUntil or 0) then
				local rw = Config.CompWeaponById[o.reloadId]
				o.reloadId = nil
				if rw then
					o.ammo[rw.Id] = rw.Mag
					sendAmmo(o, rw)
				end
			end
			if o.loadout and o.ammo then
				for _, hw in pairs(o.loadout.slots or { o.loadout.weapon }) do
					if hw.Heat and now() - (o.lastShot or 0) > 0.3 then
						local a = o.ammo[hw.Id] or hw.Mag
						if a < hw.Mag then
							o.ammo[hw.Id] = math.min(hw.Mag, a + hw.Heat * dt)
							o.heatSentAt = o.heatSentAt or 0
							if now() - o.heatSentAt > 0.25 or o.ammo[hw.Id] >= hw.Mag then
								o.heatSentAt = now()
								if o.loadout.weapon == hw then
									sendAmmo(o, hw)
								end
							end
						end
					end
				end
			end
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
						if hzIn(hz, pos) and pos.Y < (hz.temp and hz.pos.Y or map.origin.Y) + 5.5 and pos.Y > (hz.temp and hz.pos.Y - 3 or -math.huge) then
							if hz.jump then
								if now() > (o.padAt or 0) then
									o.padAt = now() + 1
									knock(o, Vector3.new(0, hz.launch or C.PadLaunch or 85, 0) + flat(o.hum.MoveDirection) * 35)
									tellMatch(match, "CompFx", "Pad", hz.pos)
								end
							elseif hz.dps then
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
				Team = o.team, Pets = pets, Slots = C.PetSlots, Arsenal = match.mode.Arsenal,
				GunGame = match.mode.GunGame })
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
			if match.mode.GunGame then
				o.ladder = 1
				ladderWeapon(o)
			end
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
			-- 🎖️ Escalera: el que hizo una baja sube de arma (o gana si era la última)
			if match.mode.GunGame then
				for _, o in ipairs(match.fighters) do
					if o.ladderUp then
						o.ladderUp = nil
						if o.ladder >= #Config.CompLadder then
							tellMatch(match, "CompFeed", nil, "🎖️ ¡" .. o.name .. " completó la escalera!", nil, C.TeamColors[o.team])
							match.score[o.team] = math.max(match.score[o.team], C.RoundsToWin)
							endMatch(match, o.team)
							return
						end
						o.ladder += 1
						ladderWeapon(o)
					end
				end
			end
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
		else
			match.draws = (match.draws or 0) + 1
		end
		tellMatch(match, "CompRoundEnd", winner, match.score)
		sendState(match)
		task.wait(3.5)
		if match.mode.GunGame then
			-- 🎖️ Escalera: las rondas NO terminan la partida; solo completar la escalera (tope: 30 rondas)
			if match.round >= 30 then
				local best = { 0, 0 }
				for _, o in ipairs(match.fighters) do
					best[o.team] = math.max(best[o.team], o.ladder or 1)
				end
				endMatch(match, best[1] > best[2] and 1 or (best[2] > best[1] and 2 or nil))
				return
			end
			continue
		end
		if winner and match.score[winner] >= C.RoundsToWin then
			endMatch(match, winner)
			return
		end
		if match.round - (match.draws or 0) >= 9 or match.round >= 15 then -- (los empates no cuentan; tope por si hay muchísimos)
			endMatch(match, match.score[1] > match.score[2] and 1 or (match.score[2] > match.score[1] and 2 or nil))
			return
		end
	end
end

local function startMatch(pad, players, votedDef)
	-- arena libre
	local slot
	for k = 1, C.MaxArenas or 8 do
		if not arenaSlots[k] then
			slot = k
			break
		end
	end
	if not slot then
		return false
	end
	-- el tema que lleva más tiempo sin jugarse (así salen todos)
	local defs = table.clone(Config.CompMaps)
	for _, d in ipairs(defs) do
		themeLastUsed[d.Id] = themeLastUsed[d.Id] or -math.random()
	end
	table.sort(defs, function(a, b)
		return themeLastUsed[a.Id] < themeLastUsed[b.Id]
	end)
	local def = votedDef or defs[1]
	-- se construye una arena del tamaño justo para el modo (1v1 chica, 4v4 grande)
	local okBuild, map = pcall(CompMaps.Build, slot, def, pad.mode, C.MapOrigin(slot), root)
	if not okBuild then
		warn("[Comp] no se pudo construir la arena", def.Id, map)
		return false
	end
	themeLastUsed[def.Id] = now()
	arenaSlots[slot] = true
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
		p:SetAttribute("CompArena", map.def.Island)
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
		-- brazo derecho al frente (como sostienen el arma los jugadores)
		local arm = model:FindFirstChild("RightUpperArm")
		local sh = arm and arm:FindFirstChild("RightShoulder")
		if sh and sh:IsA("Motor6D") then
			sh.C0 = sh.C0 * CFrame.Angles(math.rad(80), 0, 0)
		elseif sh and sh:IsA("AnimationConstraint") and sh.Attachment0 then
			-- articulaciones nuevas de Roblox: se gira el punto de unión del hombro
			sh.Attachment0.CFrame = sh.Attachment0.CFrame * CFrame.Angles(math.rad(80), 0, 0)
		end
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
		pad.current = list
		if #list == 0 then
			pad.since, pad.countdownAt = nil, nil
			pad.options, pad.votes = nil, {}
			pad.label.Text = pad.mode.Name .. "\n0/" .. need
		else
			pad.since = pad.since or t
			if not pad.options then
				-- 🗳️ 3 mapas para votar (de los que hace más tiempo que no salen)
				local defs = table.clone(Config.CompMaps)
				for _, d in ipairs(defs) do
					themeLastUsed[d.Id] = themeLastUsed[d.Id] or -math.random()
				end
				table.sort(defs, function(a, b)
					return themeLastUsed[a.Id] < themeLastUsed[b.Id]
				end)
				local pool = { table.unpack(defs, 1, math.min(5, #defs)) }
				pad.options = {}
				for _ = 1, math.min(3, #pool) do
					table.insert(pad.options, table.remove(pool, math.random(#pool)))
				end
				pad.votes = {}
			end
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
					-- gana el mapa más votado (empate: al azar entre los más votados)
					local count = {}
					for _, p in ipairs(chosen) do
						local v = pad.votes[p]
						if v then
							count[v] = (count[v] or 0) + 1
						end
					end
					local best, bestN = {}, 0
					for _, d in ipairs(pad.options) do
						local n = count[d.Id] or 0
						if n > bestN then
							best, bestN = { d }, n
						elseif n == bestN then
							table.insert(best, d)
						end
					end
					local voted = bestN > 0 and best[math.random(#best)] or nil
					if startMatch(pad, chosen, voted) then
						pad.since, pad.countdownAt = nil, nil
						pad.options, pad.votes = nil, {}
					else
						pad.label.Text = pad.mode.Name .. "\nEsperando una arena libre…"
					end
				end
			else
				pad.countdownAt = nil
				pad.label.Text = pad.mode.Name .. "\n" .. #list .. "/" .. need .. "  ·  🤖 bots en " .. botsIn .. "s"
			end
		end
		local opts
		if pad.options then
			local count = {}
			for p, v in pairs(pad.votes) do
				if table.find(list, p) then
					count[v] = (count[v] or 0) + 1
				end
			end
			opts = {}
			for _, d in ipairs(pad.options) do
				table.insert(opts, { Id = d.Id, Name = d.Name, Icon = d.Icon, N = count[d.Id] or 0 })
			end
		end
		for _, p in ipairs(list) do
			Deps.Effect(p, "CompQueue", pad.label.Text)
			if opts then
				Deps.Effect(p, "CompVote", opts, pad.votes[p])
			end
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
	if (data.Zone or 1) < Config.CompMinZone then
		return { ok = false, err = "🔒 El competitivo se abre al llegar al " .. Config.Zones[Config.CompMinZone].Name }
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
	local slots = {}
	for _, slot in ipairs(Config.CompSlots) do
		local id = choice[slot]
		local w = type(id) == "string" and Config.CompWeaponById[id]
		if not w or w.Slot ~= slot then
			w = Config.CompWeaponById[Config.CompDefaults[slot]]
		end
		slots[slot] = w
	end
	local it = type(choice.Utility) == "string" and Config.CompItemById[choice.Utility] or Config.CompItemById[Config.CompDefaults.Utility]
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
	f.loadout = { weapon = slots.Primary, slots = slots, item = it, pets = pets }
	return { ok = true }
end

-- 🛝 deslizarse (mientras corres): sale rápido hacia donde caminas
startSlide = function(f)
	if f.out or f.match.phase ~= "Fight" or not f.hum or not f.root then
		return
	end
	local t = now()
	if t < (f.slideCdUntil or 0) or t < (f.stunUntil or 0) then
		return
	end
	if f.hum.FloorMaterial == Enum.Material.Air then
		return
	end
	local md = flat(f.hum.MoveDirection)
	if md.Magnitude < 0.1 then
		md = flat(f.root.CFrame.LookVector)
	end
	f.slideUntil = t + (C.SlideTime or 0.75)
	f.slideCdUntil = t + (C.SlideCooldown or 1.1)
	f.slideDir = md.Unit
	f.aiming = false
	knock(f, md.Unit * (C.SlideImpulse or 38))
	tellMatch(f.match, "CompFx", "Slide", f.model, C.SlideTime or 0.75)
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
	-- portal en el Volcán (después de que el mundo exista)
	task.spawn(function()
		local base = Config.CompPortalPos()
		local gy = Deps.World.GroundAt and Deps.World.GroundAt(base.X, base.Z) or 0
		local f = make("Folder", { Name = "PortalCompetitivo", Parent = root })
		portalPos = buildPortal(f, Vector3.new(base.X, gy, base.Z), "🏆 COMPETITIVO", rgb(255, 190, 60), "1v1 · 2v2 · 3v3 · 4v4 · 5v5")
	end)
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Comp")
	remote.OnServerEvent:Connect(function(player, kind, slot, aim)
		if kind == "Use" then
			onUse(player, slot, aim)
		elseif kind == "Reload" then
			local f = fighterOf[player]
			if f and f.loadout and not f.out and f.match.phase == "Fight" then
				startReload(f)
			end
		elseif kind == "Slide" then
			local f = fighterOf[player]
			if f and f.loadout then
				startSlide(f)
			end
		elseif kind == "SlideJump" then
			local f = fighterOf[player]
			if f and f.loadout and now() < (f.slideUntil or 0) then
				-- salto deslizado: conserva la velocidad y sale disparado (y termina el deslizamiento)
				f.slideUntil = 0
				local dir = f.slideDir or flat(f.root.CFrame.LookVector).Unit
				knock(f, dir * (C.SlideJumpBoost or 30))
			end
		elseif kind == "Sprint" or kind == "Aim" then
			local f = fighterOf[player]
			if f then
				if kind == "Sprint" then
					f.sprint = slot == true
				else
					f.aiming = slot == true and f.loadout ~= nil and f.loadout.weapon.Kind ~= "Melee"
				end
			end
		elseif kind == "Vote" then
			if type(slot) == "string" and state[player] == "Lobby" then
				for _, pad in ipairs(lobby.pads) do
					if pad.current and table.find(pad.current, player) and pad.options then
						for _, d in ipairs(pad.options) do
							if d.Id == slot then
								pad.votes[player] = slot
							end
						end
					end
				end
			end
		elseif kind == "Draft" then
			-- lo que el jugador tiene marcado en el panel (aunque no toque "¡Listo!")
			local f = fighterOf[player]
			if f and f.match.phase == "Pick" and type(slot) == "table" then
				f.draft = { Primary = slot.Primary, Secondary = slot.Secondary, Melee = slot.Melee, Utility = slot.Utility,
					Pets = type(slot.Pets) == "table" and slot.Pets or {} }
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
