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

local function buildTool(def)
	local tool = Instance.new("Tool")
	tool.Name = def.Name
	tool.ToolTip = def.Icon .. " " .. def.Damage .. " daño"
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	tool:SetAttribute("WeaponId", def.Id)

	local wood = Color3.fromRGB(90, 60, 35)
	local bladeMat = def.Neon and Enum.Material.Neon or Enum.Material.Metal
	local handle

	if def.Style == "Stick" then
		handle = part(tool, { Name = "Handle", Size = Vector3.new(0.45, 3.4, 0.45), Color = def.Color, Material = Enum.Material.Wood })
		tool.Grip = CFrame.new(0, -1.1, 0)
	elseif def.Style == "Sword" then
		handle = part(tool, { Name = "Handle", Size = Vector3.new(0.35, 1.3, 0.35), Color = wood, Material = Enum.Material.Wood })
		local guard = part(tool, { Size = Vector3.new(0.35, 0.25, 1.6), Color = Color3.fromRGB(200, 170, 60), Material = Enum.Material.Metal })
		attach(handle, guard, CFrame.new(0, 0.75, 0))
		local blade = part(tool, { Size = Vector3.new(0.15, 3.6, 0.6), Color = def.Color, Material = bladeMat, Reflectance = def.Neon and 0 or 0.3 })
		attach(handle, blade, CFrame.new(0, 2.65, 0))
		tool.Grip = CFrame.new(0, -0.2, 0)
	elseif def.Style == "Hammer" then
		handle = part(tool, { Name = "Handle", Size = Vector3.new(0.4, 3.6, 0.4), Color = wood, Material = Enum.Material.Wood })
		local head = part(tool, { Size = Vector3.new(1.4, 1.4, 2.6), Color = def.Color, Material = Enum.Material.Metal })
		attach(handle, head, CFrame.new(0, 1.9, 0))
		tool.Grip = CFrame.new(0, -1.2, 0)
	elseif def.Style == "Scythe" then
		handle = part(tool, { Name = "Handle", Size = Vector3.new(0.35, 5.5, 0.35), Color = Color3.fromRGB(40, 30, 60), Material = Enum.Material.Metal })
		local blade = part(tool, { Size = Vector3.new(0.15, 0.8, 3.6), Color = def.Color, Material = bladeMat })
		attach(handle, blade, CFrame.new(0, 2.5, -1.6) * CFrame.Angles(math.rad(-15), 0, 0))
		local tip = part(tool, { Size = Vector3.new(0.15, 0.5, 1.2), Color = def.Color, Material = bladeMat })
		attach(handle, tip, CFrame.new(0, 2.1, -3.5) * CFrame.Angles(math.rad(-50), 0, 0))
		tool.Grip = CFrame.new(0, -1.8, 0)
	end

	if def.Neon then
		local light = Instance.new("PointLight")
		light.Color = def.Color
		light.Range = 8
		light.Parent = handle
	end
	tool:SetAttribute("BaseGrip", tool.Grip)
	return tool
end

---------------------------------------------------------------------------
-- Ataque
---------------------------------------------------------------------------
local function swingVisual(tool)
	local base = tool:GetAttribute("BaseGrip") or tool.Grip
	tool.Grip = base * CFrame.Angles(math.rad(-80), 0, 0)
	task.delay(0.15, function()
		if tool.Parent then
			tool.Grip = base
		end
	end)
end

local function attack(player, tool, def)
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

	swingVisual(tool)
	playSound(tool:FindFirstChild("Handle"), "Swing", 0.9 + math.random() * 0.25)

	if Config.IsSafe(root.Position) then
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
		if oRoot and oHum and oHum.Health > 0 and not Config.IsSafe(oRoot.Position) then
			local offset = oRoot.Position - root.Position
			local dist = offset.Magnitude
			-- margen extra por la latencia de red
			if dist <= def.Range + 2.5 then
				local facing = dist < 4 or root.CFrame.LookVector:Dot(offset.Unit) > 0.15
				if facing then
					table.insert(targets, { player = other, root = oRoot, hum = oHum, dist = dist })
				end
			end
		end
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
		local before = t.hum.Health
		t.hum:TakeDamage(def.Damage) -- respeta el ForceField (escudo)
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
			-- RECOMPENSA: cazar a alguien con racha paga monedas extra
			if victimStreak >= Config.PvP.BountyStreak then
				local zone = data and Config.Zones[data.Zone] or Config.Zones[1]
				local bounty = math.floor(Config.PvP.BountyCoins * victimStreak * zone.Mult)
				kData.Coins += bounty
				kData.TotalCoins += bounty
				Deps.Effect(killer, "Reward", bounty)
				Deps.Announce("🎯 " .. killer.DisplayName .. " cobró la recompensa de " .. victim.DisplayName
					.. ": 🪙 " .. Util.Format(bounty), Color3.fromRGB(255, 215, 0))
			end
			Deps.MarkDirty(killer)
		end
		streaks[killer] = (streaks[killer] or 0) + 1
		local s = streaks[killer]
		Deps.Effect(killer, "Killed", victim.DisplayName, dropped)
		Deps.Effect(victim, "Died", killer.DisplayName, dropped)
		Deps.Announce("⚔️ " .. killer.DisplayName .. " eliminó a " .. victim.DisplayName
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
		gui.Size = UDim2.fromOffset(220, 74)
		gui.StudsOffset = Vector3.new(0, 3.2, 0)
		gui.MaxDistance = 140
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
		label("BountyLabel", 0, 0.3)
		label("NameLabel", 0.3, 0.4)
		label("InfoLabel", 0.7, 0.3)
		gui.Parent = head
	end
	local title = Config.TitleFor(data.Rebirths)
	local streak = streaks[player] or 0
	gui.NameLabel.Text = player.DisplayName
	gui.NameLabel.TextColor3 = title.Color
	gui.InfoLabel.Text = "⭐ " .. title.Name .. "  •  ⚔️ " .. data.Kills
	gui.InfoLabel.TextColor3 = title.Color
	if streak >= Config.PvP.BountyStreak then
		local zone = Config.Zones[data.Zone] or Config.Zones[1]
		gui.BountyLabel.Text = "🎯 🪙 " .. Util.Format(Config.PvP.BountyCoins * streak * zone.Mult) .. "  🔥" .. streak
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
	for _, container in ipairs({ backpack, player.Character }) do
		if container then
			for _, item in ipairs(container:GetChildren()) do
				if item:IsA("Tool") and item:GetAttribute("WeaponId") then
					item:Destroy()
				end
			end
		end
	end
	local tool = buildTool(def)
	tool.Activated:Connect(function()
		attack(player, tool, def)
	end)
	tool.Parent = backpack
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
	if data.Coins < def.Price then
		return fail("Te faltan 🪙 " .. Util.Format(def.Price - data.Coins))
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

---------------------------------------------------------------------------
-- Ciclo del personaje
---------------------------------------------------------------------------
function Combat.OnCharacter(player, character)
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
	Players.PlayerRemoving:Connect(function(player)
		lastCombat[player] = nil
		lastAttacker[player] = nil
		cooldowns[player] = nil
		streaks[player] = nil
	end)
end

return Combat
