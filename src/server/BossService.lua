--[[
	BossService — JEFE DE ISLA. Cada Config.Boss.Interval segundos aparece un
	Guardián gigante en la isla con más jugadores. Todos lo atacan con sus
	armas; él persigue y da pisotones en área (con aviso rojo en el suelo).
	Al vencerlo: monedas para TODOS los que pegaron (x2 al que más dañó) y
	una lluvia de botín para recoger.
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

local active -- { model, root, zone, hp, maxHp, damage = {[player]=n}, bar, label, pos, nextSlam, endsAt, size }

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

local function part(model, props)
	props.Anchored = true
	props.CanCollide = false
	props.CanQuery = false
	props.CanTouch = false
	props.TopSurface = Enum.SurfaceType.Smooth
	props.BottomSurface = Enum.SurfaceType.Smooth
	props.Parent = model
	return make("Part", props)
end

-- Modelo del Guardián: gordito, cuernos, ojos que brillan, corona y brazos
local function buildModel(zone)
	local color = Config.Zones[zone].Color
	local dark = color:Lerp(Color3.new(0, 0, 0), 0.45)
	local size = 14
	local model = Instance.new("Model")
	model.Name = "IslandBoss"
	local root = part(model, { Name = "Root", Shape = Enum.PartType.Ball, Size = Vector3.one * size, Color = color, Material = M.SmoothPlastic })
	model.PrimaryPart = root
	local function add(props, offset)
		local p = part(model, props)
		p.CFrame = root.CFrame * offset
		return p
	end
	add({ Shape = Enum.PartType.Ball, Size = Vector3.one * size * 0.75, Color = color:Lerp(Color3.new(1, 1, 1), 0.35) }, CFrame.new(0, -1.5, -2.6))
	for _, side in ipairs({ -1, 1 }) do
		add({ Shape = Enum.PartType.Ball, Size = Vector3.one * 3.4, Color = Color3.new(1, 1, 1) }, CFrame.new(side * 2.4, 2.2, -5.6))
		add({ Shape = Enum.PartType.Ball, Size = Vector3.one * 1.6, Color = Color3.fromRGB(255, 50, 50), Material = M.Neon }, CFrame.new(side * 2.4, 2.2, -7.1))
		add({ Size = Vector3.new(3.4, 0.7, 0.7), Color = dark }, CFrame.new(side * 2.4, 4.2, -5.9) * CFrame.Angles(0, 0, side * 0.35))
		add({ Size = Vector3.new(1.4, 4.5, 1.4), Color = Color3.fromRGB(245, 235, 215), Material = M.Marble },
			CFrame.new(side * 4, 6.8, -1) * CFrame.Angles(0, 0, -side * 0.5))
		add({ Shape = Enum.PartType.Ball, Size = Vector3.one * 4.5, Color = dark }, CFrame.new(side * 7.6, -1, -1.5))
		add({ Shape = Enum.PartType.Ball, Size = Vector3.one * 4, Color = dark }, CFrame.new(side * 3.4, -6.4, 0))
	end
	add({ Size = Vector3.new(4, 0.8, 0.6), Color = Color3.fromRGB(60, 20, 20) }, CFrame.new(0, -0.6, -6.9))
	for k = 0, 4 do
		local a = k / 5 * math.pi * 2
		add({ Size = Vector3.new(1, 1.8, 1), Color = Color3.fromRGB(255, 205, 50), Material = M.Neon },
			CFrame.new(math.cos(a) * 2.6, 7.6, math.sin(a) * 2.6))
	end
	make("PointLight", { Color = color, Range = 30, Brightness = 2, Parent = root })
	make("Fire", { Size = 6, Heat = 4, Color = color, SecondaryColor = Color3.fromRGB(255, 255, 255), Parent = root })

	-- barra de vida
	local gui = make("BillboardGui", { Size = UDim2.fromScale(14, 2.6), StudsOffset = Vector3.new(0, 13, 0), MaxDistance = 300,
		AlwaysOnTop = true, LightInfluence = 0, Parent = root })
	local label = make("TextLabel", { Size = UDim2.new(1, 0, 0.5, 0), BackgroundTransparency = 1, Font = Enum.Font.FredokaOne,
		TextScaled = true, TextColor3 = Color3.new(1, 1, 1), Text = "👹 Guardián de " .. Config.Zones[zone].Name, Parent = gui })
	make("UIStroke", { Thickness = 3, Parent = label })
	local back = make("Frame", { Size = UDim2.new(1, 0, 0.4, 0), Position = UDim2.fromScale(0, 0.55),
		BackgroundColor3 = Color3.fromRGB(40, 20, 20), Parent = gui })
	make("UICorner", { CornerRadius = UDim.new(0, 8), Parent = back })
	local bar = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(255, 70, 70), Parent = back })
	make("UICorner", { CornerRadius = UDim.new(0, 8), Parent = bar })
	return model, root, bar, size
end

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

local function busiestZone()
	local counts = {}
	local best, bestN = 1, 0
	for _, p in ipairs(Players:GetPlayers()) do
		local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
		local z = root and Config.ZoneAt(root.Position, 0) or 0
		if z > 0 then
			counts[z] = (counts[z] or 0) + 1
			if counts[z] > bestN then
				best, bestN = z, counts[z]
			end
		end
	end
	return best
end

local function finish(defeated)
	local b = active
	active = nil
	if not b then
		return
	end
	if defeated then
		local zone = Config.Zones[b.zone]
		local top, topDmg = nil, 0
		for p, dmg in pairs(b.damage) do
			if dmg > topDmg then
				top, topDmg = p, dmg
			end
		end
		for p in pairs(b.damage) do
			local data = p.Parent and Deps.DataService.Get(p)
			if data then
				local amount = Config.ScaleReward(data, B.Reward) * (p == top and 2 or 1)
				data.Coins += amount
				data.TotalCoins += amount
				Deps.Effect(p, "Reward", amount)
				Deps.Stats.AddHistory(data, "👹 Venciste al Guardián de " .. zone.Name .. ": +" .. Util.Format(amount) .. " 💰"
					.. (p == top and "  (¡MVP!)" or ""))
				Deps.MarkDirty(p)
			end
		end
		Deps.World.SpawnLoot(b.pos, B.LootOrbs * zone.Mult)
		Deps.EffectAll("Slam", b.pos, zone.Color, 30)
		Deps.Announce("🏆 ¡El Guardián de " .. zone.Name .. " fue derrotado!" .. (top and ("  MVP: " .. top.DisplayName) or ""),
			Color3.fromRGB(255, 215, 0))
	else
		Deps.Announce("👹 El Guardián se fue… ¡la próxima vez!", Color3.fromRGB(255, 160, 120))
	end
	b.model:Destroy()
end

-- Golpe de un jugador (lo llama CombatService)
function Boss.TryHit(player, origin, range, damage)
	local b = active
	if not b or damage <= 0 then
		return false
	end
	local dist = (b.pos - origin).Magnitude - b.size / 2
	if dist > range + 2.5 then
		return false
	end
	b.hp -= damage
	b.damage[player] = (b.damage[player] or 0) + damage
	Deps.Effect(player, "Hit", b.pos + Vector3.new(0, b.size / 2, 0), damage)
	Deps.Quests.Add(player, "Boss", 1)
	b.bar.Size = UDim2.fromScale(math.max(0, b.hp / b.maxHp), 1)
	if b.hp <= 0 then
		finish(true)
	end
	return true
end

local function slam(b)
	local zone = Config.Zones[b.zone]
	-- aviso: círculo rojo que crece en el suelo
	local ground = b.pos - Vector3.new(0, b.size / 2 - 0.3, 0)
	local ring = part(workspace, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3, 2, 2), Color = Color3.fromRGB(255, 40, 40),
		Material = M.Neon, Transparency = 0.4, CastShadow = false, CFrame = CFrame.new(ground) * CFrame.Angles(0, 0, math.pi / 2) })
	for k = 1, 10 do
		task.wait(0.1)
		if not active then
			ring:Destroy()
			return
		end
		local d = B.SlamRadius * 2 * k / 10
		ring.Size = Vector3.new(0.3, d, d)
	end
	ring:Destroy()
	Deps.EffectAll("Slam", ground, zone.Color, B.SlamRadius)
	for _, t in ipairs(playersOn(b.zone)) do
		local offset = (t.root.Position - b.pos) * Vector3.new(1, 0, 1)
		if offset.Magnitude <= B.SlamRadius + 2 and not Config.IsSafe(t.root.Position) then
			t.hum:TakeDamage(B.Damage)
			local dir = offset.Magnitude > 0 and offset.Unit or Vector3.new(1, 0, 0)
			Deps.Effect(t.player, "Knockback", dir * 70 + Vector3.new(0, 40, 0))
			Deps.Effect(t.player, "Hurt", B.Damage, "👹 Guardián")
		end
	end
end

local function spawnBoss()
	local zone = busiestZone()
	local model, root, bar, size = buildModel(zone)
	local c = Config.ZoneCenter(zone)
	local start = c + Vector3.new(30, 0, -30)
	local gy = Deps.World.GroundAt(start.X, start.Z) or 0
	local hp = B.BaseHP * math.max(1, #Players:GetPlayers())
	active = {
		model = model, root = root, bar = bar, size = size, zone = zone,
		hp = hp, maxHp = hp, damage = {},
		pos = Vector3.new(start.X, gy + size / 2 + 2, start.Z),
		nextSlam = os.clock() + B.SlamEvery, endsAt = os.clock() + B.Duration, t = 0,
	}
	model:PivotTo(CFrame.new(active.pos))
	model.Parent = workspace
	Deps.Announce("👹 ¡Apareció el GUARDIÁN en " .. Config.Zones[zone].Name .. "! Todos a atacarlo ⚔️", Color3.fromRGB(255, 90, 90))
end

local function step(dt)
	local b = active
	if not b then
		return
	end
	if os.clock() > b.endsAt then
		finish(false)
		return
	end
	b.t += dt
	-- perseguir al jugador más cercano de la isla (sin entrar a zonas seguras ni salir de la isla)
	local nearest, best = nil, 90
	for _, t in ipairs(playersOn(b.zone)) do
		local d = (t.root.Position - b.pos).Magnitude
		if d < best and not Config.IsSafe(t.root.Position) then
			nearest, best = t, d
		end
	end
	local c = Config.ZoneCenter(b.zone)
	local look = b.root.CFrame.LookVector
	if nearest then
		local to = (nearest.root.Position - b.pos) * Vector3.new(1, 0, 1)
		if to.Magnitude > b.size / 2 + 3 then
			local nextPos = b.pos + to.Unit * B.Speed * dt
			local fromCenter = Vector2.new(nextPos.X - c.X, nextPos.Z - c.Z).Magnitude
			if fromCenter < Config.IslandRadius - 15 and not Config.IsSafe(nextPos) then
				local gy = Deps.World.GroundAt(nextPos.X, nextPos.Z)
				if gy then
					b.pos = Vector3.new(nextPos.X, gy + b.size / 2 + 2, nextPos.Z)
				end
			end
		end
		if to.Magnitude > 0.1 then
			look = to.Unit
		end
		if os.clock() >= b.nextSlam then
			b.nextSlam = os.clock() + B.SlamEvery
			task.spawn(slam, b)
		end
	end
	-- rebote al caminar
	local bounce = math.abs(math.sin(b.t * 4)) * 1.2
	b.model:PivotTo(CFrame.lookAt(b.pos + Vector3.new(0, bounce, 0), b.pos + Vector3.new(look.X, bounce, look.Z)))
end

function Boss.Init(deps)
	Deps = deps
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc >= 1 / 20 then
			step(acc)
			acc = 0
		end
	end)
	task.spawn(function()
		while true do
			task.wait(B.Interval - B.Warning)
			if #Players:GetPlayers() > 0 and not active then
				Deps.Announce("⚠️ Un GUARDIÁN aparecerá en 1 minuto… ¡prepara tu arma!", Color3.fromRGB(255, 140, 90))
				task.wait(B.Warning)
				if #Players:GetPlayers() > 0 and not active then
					spawnBoss()
				end
			end
		end
	end)
end

-- Para probar en Studio: Boss.Spawn() desde la barra de comandos
Boss.Spawn = spawnBoss

return Boss
