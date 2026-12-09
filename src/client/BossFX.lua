--[[
	BossFX (v20) — todo lo que se VE de los jefes, en tu pantalla:
	· anima brazos, piernas, alas, colas y anillos de jefes y secuaces
	· tarjeta chiquita al costado con la vida del jefe de tu isla
	· cuenta regresiva del SÚPER JEFE (solo los últimos 10 min, no molesta)
	· avisos dramáticos: llegada, furia, victoria (temblor, destello, letrero)
	· hace "bailar" las ⭐ estrellas del suelo
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Util = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Util"))

local BossFX = {}
local player = Players.LocalPlayer
local FONT = Enum.Font.FredokaOne
local Effects, Client
local gui, stack, card, cardName, cardBar, cardInfo, superPill, farLine
local welds = {} -- [Weld] = { base, pivot, anim, side, speed, amp, axis, phase, root }
local stars = {} -- [TextLabel] = fase
local shakeUntil, shakePower = 0, 0

local function new(class, props, children)
	local inst = Instance.new(class)
	for k, v in pairs(props or {}) do
		if k ~= "Parent" then
			inst[k] = v
		end
	end
	for _, child in ipairs(children or {}) do
		child.Parent = inst
	end
	inst.Parent = props and props.Parent
	return inst
end

local function label(props)
	props.BackgroundTransparency = 1
	props.Font = FONT
	props.TextScaled = true
	props.TextColor3 = props.TextColor3 or Color3.new(1, 1, 1)
	local l = new("TextLabel", props)
	new("UIStroke", { Thickness = 2, Color = Color3.fromRGB(20, 10, 20), Parent = l })
	return l
end

local function myZone()
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	return root and Config.ZoneAt(root.Position, 0) or 0
end

local function shake(power, time)
	shakePower = math.max(shakePower, power)
	shakeUntil = math.max(shakeUntil, os.clock() + time)
end

local function flash(color, alpha, time)
	local f = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = color, BackgroundTransparency = alpha, ZIndex = 40, Parent = gui })
	TweenService:Create(f, TweenInfo.new(time or 0.8), { BackgroundTransparency = 1 }):Play()
	task.delay((time or 0.8) + 0.1, function()
		f:Destroy()
	end)
end

-- letrero grande en el centro (dura poco)
local function banner(text, color, sub)
	local holder = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.3), Size = UDim2.fromOffset(820, 110),
		BackgroundTransparency = 1, ZIndex = 45, Parent = gui })
	local main = label({ Size = UDim2.new(1, 0, 0.62, 0), Text = text, TextColor3 = color, ZIndex = 46, Parent = holder })
	main:FindFirstChildOfClass("UIStroke").Thickness = 4
	if sub then
		label({ Size = UDim2.new(1, 0, 0.32, 0), Position = UDim2.fromScale(0, 0.66), Text = sub, ZIndex = 46, Parent = holder })
	end
	local scale = new("UIScale", { Scale = 0.2, Parent = holder })
	TweenService:Create(scale, TweenInfo.new(0.45, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	task.delay(3.2, function()
		TweenService:Create(scale, TweenInfo.new(0.3), { Scale = 0 }):Play()
		task.wait(0.35)
		holder:Destroy()
	end)
end

---------------------------------------------------------------------------
-- Animación de piezas
---------------------------------------------------------------------------
local function track(weld)
	if not weld:IsA("Weld") or not weld:GetAttribute("Anim") then
		return
	end
	welds[weld] = {
		base = weld.C0, pivot = weld:GetAttribute("Pivot") or Vector3.zero, anim = weld:GetAttribute("Anim"),
		side = weld:GetAttribute("Side") or 1, speed = weld:GetAttribute("Speed"), amp = weld:GetAttribute("Amp"),
		axis = weld:GetAttribute("Axis") or "X", phase = weld:GetAttribute("Phase") or 0, root = weld.Part0,
	}
end

local function animate(t)
	local cam = workspace.CurrentCamera
	local camPos = cam and cam.CFrame.Position or Vector3.zero
	for weld, a in pairs(welds) do
		if not weld.Parent or not a.root or not a.root.Parent then
			welds[weld] = nil
			continue
		end
		if (a.root.Position - camPos).Magnitude > 300 then
			continue
		end
		local root = a.root
		local rage = root:GetAttribute("Rage") == true
		local minion = root:GetAttribute("Minion") == true
		local moving = minion or root:GetAttribute("Moving") == true
		local attack = root:GetAttribute("Attack") or ""
		local k = rage and 1.6 or 1
		local rot = CFrame.identity
		local move = Vector3.zero
		if a.anim == "Swing" then
			local amp = a.amp or 0.35
			local ang = math.sin(t * (a.speed or 3) * k + (a.side > 0 and 0 or math.pi)) * amp * (moving and 1 or 0.4)
			if attack == "Cast" then
				ang = -1.5 + math.sin(t * 10) * 0.12 -- brazos arriba (lanzando)
			elseif attack == "Slam" then
				ang = -2.2 -- brazos en alto antes del golpe
			end
			if a.axis == "Y" then
				rot = CFrame.Angles(0, math.sin(t * 4 * k) * 0.25 * a.side + (attack ~= "" and 0.35 * a.side or 0), 0)
			else
				rot = CFrame.Angles(ang, 0, 0)
			end
		elseif a.anim == "Step" then
			rot = CFrame.Angles(moving and math.sin(t * 7 * k) * 0.45 * a.side or 0, 0, 0)
		elseif a.anim == "Flap" then
			local amp = a.amp or 0.45
			rot = CFrame.Angles(0, 0, math.sin(t * (a.speed or 3.5) * k) * amp * a.side)
		elseif a.anim == "Spin" then
			rot = CFrame.Angles(0, t * (a.speed or 1) * k, 0)
		elseif a.anim == "Sway" then
			local s = math.sin(t * 1.6 * k + a.phase) * (a.amp or 0.15)
			rot = a.axis == "Y" and CFrame.Angles(0, s, 0) or CFrame.Angles(s, 0, s * 0.5)
		elseif a.anim == "Bob" then
			move = Vector3.new(0, math.sin(t * (a.speed or 2) * k) * (a.amp or 0.3), 0)
		end
		weld.C0 = CFrame.new(a.pivot + move) * rot * CFrame.new(-a.pivot) * a.base
	end
end

---------------------------------------------------------------------------
-- v24.2: EFECTOS EXTRA (solo en tu pantalla): círculo mágico de runas bajo cada jefe,
-- polvo al caminar, portal al invocar, destello al aparecer cada secuaz
---------------------------------------------------------------------------
local fxFolder
local tracked = {} -- [root] = { ring = {parts}, disc, gy, nextRay, nextDust, kind }
local SPARK = "rbxasset://textures/particles/sparkles_main.dds"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function fxPart(props, life)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	for k, v in pairs(props) do
		p[k] = v
	end
	p.Parent = fxFolder
	if life then
		task.delay(life, function()
			p:Destroy()
		end)
	end
	return p
end
local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2)

-- explosión de partículas de un solo uso
local function burst(pos, color, count, speed, size, texture, life)
	local holder = fxPart({ Size = Vector3.one, Transparency = 1, Position = pos }, (life or 1.2) + 0.2)
	local e = Instance.new("ParticleEmitter")
	e.Texture = texture or SPARK
	e.Color = ColorSequence.new(color, Color3.new(1, 1, 1))
	e.LightEmission = texture == SMOKE and 0 or 1
	e.Lifetime = NumberRange.new((life or 1.2) * 0.5, life or 1.2)
	e.Speed = NumberRange.new(speed * 0.5, speed)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size), NumberSequenceKeypoint.new(1, 0) })
	e.Transparency = NumberSequence.new(texture == SMOKE and 0.4 or 0, 1)
	e.Rate = 0
	e.Parent = holder
	e:Emit(count)
end

-- onda en el suelo que se agranda y se desvanece
local function shockwave(pos, color, radius, time)
	local ring = fxPart({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3, 2, 2), Color = color, Transparency = 0.15,
		CFrame = CFrame.new(pos + Vector3.new(0, 0.25, 0)) * UPRIGHT }, time + 0.1)
	TweenService:Create(ring, TweenInfo.new(time, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = Vector3.new(0.15, radius * 2, radius * 2), Transparency = 1 }):Play()
end

-- portal giratorio donde el jefe invoca secuaces
local function summonPortal(pos, color)
	local gy = pos.Y
	local hit = workspace:Raycast(pos + Vector3.new(0, 10, 0), Vector3.new(0, -60, 0), rayParams)
	if hit then
		gy = hit.Position.Y
	end
	local base = Vector3.new(pos.X, gy, pos.Z)
	-- borde brillante + centro oscuro (se lee clarito como "portal")
	local rim = fxPart({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.25, 1, 1), Color = color, Transparency = 0.1,
		CFrame = CFrame.new(base + Vector3.new(0, 0.15, 0)) * UPRIGHT }, 2.4)
	TweenService:Create(rim, TweenInfo.new(0.4, Enum.EasingStyle.Back), { Size = Vector3.new(0.25, 30, 30) }):Play()
	local disc = fxPart({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3, 1, 1), Color = Color3.fromRGB(25, 8, 40), Transparency = 0,
		Material = Enum.Material.SmoothPlastic, CFrame = CFrame.new(base + Vector3.new(0, 0.25, 0)) * UPRIGHT }, 2.4)
	TweenService:Create(disc, TweenInfo.new(0.4, Enum.EasingStyle.Back), { Size = Vector3.new(0.3, 25, 25) }):Play()
	local glow = Instance.new("PointLight")
	glow.Color, glow.Range, glow.Brightness = color, 40, 5
	glow.Parent = disc
	-- burbuja de energía que crece y se desvanece
	local dome = fxPart({ Shape = Enum.PartType.Ball, Size = Vector3.one * 4, Color = color, Transparency = 0.35, Position = base }, 1.3)
	TweenService:Create(dome, TweenInfo.new(1.2), { Size = Vector3.one * 26, Transparency = 1 }):Play()
	local spokes = {}
	for k = 1, 8 do
		spokes[k] = fxPart({ Size = Vector3.new(1.8, 0.5, 12), Color = color:Lerp(Color3.new(1, 1, 1), 0.3), Transparency = 0 }, 2.4)
	end
	local t0 = os.clock()
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local t = os.clock() - t0
		if t > 2.3 then
			conn:Disconnect()
			return
		end
		local grow = math.min(1, t / 0.4) * (t > 1.8 and (2.3 - t) / 0.5 or 1)
		for k, sp in ipairs(spokes) do
			local a = k / 8 * math.pi * 2 + t * 4
			sp.Size = Vector3.new(1, 0.3, 12 * grow)
			sp.CFrame = CFrame.new(base + Vector3.new(0, 0.35, 0)) * CFrame.Angles(0, a, 0) * CFrame.new(0, 0, -6 * grow) * CFrame.Angles(0, 0.6, 0)
		end
	end)
	-- columna de energía y chispas que suben
	local col = fxPart({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(60, 4, 4), Color = color, Transparency = 0.15,
		CFrame = CFrame.new(base + Vector3.new(0, 30, 0)) * UPRIGHT }, 1.6)
	TweenService:Create(col, TweenInfo.new(1.5), { Size = Vector3.new(60, 16, 16), Transparency = 1 }):Play()
	burst(base + Vector3.new(0, 2, 0), color, 40, 18, 1.4)
	shockwave(base, color, 18, 0.7)
end

local function trackBoss(root)
	local isBoss = root:GetAttribute("Boss") == true
	local accent = root:FindFirstChildOfClass("PointLight") and root:FindFirstChildOfClass("PointLight").Color or Color3.fromRGB(255, 120, 120)
	local info = { nextRay = 0, nextDust = 0, gy = root.Position.Y, kind = isBoss and "Boss" or "Minion", accent = accent }
	tracked[root] = info
	if not isBoss then
		-- aparece un secuaz: anillo, chispas y humo
		burst(root.Position, accent, 25, 12, 1)
		burst(root.Position, Color3.fromRGB(60, 50, 70), 10, 4, 3, SMOKE, 1)
		return
	end
	-- círculo mágico: disco suave + 12 runas que giran + anillo exterior de puntos
	local R = math.clamp(root.Size.X * 0.75, 6, 26)
	info.R = R
	info.disc = fxPart({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.1, R * 2, R * 2), Color = accent, Transparency = 0.82 })
	info.runes = {}
	for k = 1, 12 do
		info.runes[k] = fxPart({ Size = Vector3.new(R * 0.09, 0.15, R * 0.28), Color = accent, Transparency = 0.15 })
	end
	info.dots = {}
	for k = 1, 24 do
		info.dots[k] = fxPart({ Shape = Enum.PartType.Ball, Size = Vector3.one * math.max(0.5, R * 0.05), Color = Color3.new(1, 1, 1), Transparency = 0.2 })
	end
end

local function untrack(root)
	local info = tracked[root]
	if info then
		for _, list in ipairs({ info.runes or {}, info.dots or {} }) do
			for _, p in ipairs(list) do
				p:Destroy()
			end
		end
		if info.disc then
			info.disc:Destroy()
		end
		if info.kind == "Minion" then
			-- al morir: nube de humo + chispas
			burst(info.lastPos or Vector3.zero, info.accent, 18, 10, 0.9)
			burst(info.lastPos or Vector3.zero, Color3.fromRGB(80, 70, 90), 8, 3, 2.6, SMOKE, 0.9)
		end
	end
	tracked[root] = nil
end

local function scanBosses()
	local folder = workspace:FindFirstChild("Jefes")
	if not folder then
		return
	end
	local seen = {}
	for _, model in ipairs(folder:GetChildren()) do
		local root = model:IsA("Model") and model.PrimaryPart
		if root and (root:GetAttribute("Boss") or root:GetAttribute("Minion")) then
			seen[root] = true
			if not tracked[root] then
				trackBoss(root)
			end
		end
	end
	for root in pairs(tracked) do
		if not seen[root] or not root.Parent then
			untrack(root)
		end
	end
end

local function updateBossFX(t)
	local cam = workspace.CurrentCamera
	local camPos = cam and cam.CFrame.Position or Vector3.zero
	for root, info in pairs(tracked) do
		if not root.Parent then
			continue
		end
		local pos = root.Position
		info.lastPos = pos
		if (pos - camPos).Magnitude > 350 then
			continue
		end
		if t >= info.nextRay then
			info.nextRay = t + 0.2
			rayParams.FilterDescendantsInstances = { workspace:FindFirstChild("Jefes"), fxFolder, player.Character }
			local hit = workspace:Raycast(pos, Vector3.new(0, -60, 0), rayParams)
			info.gy = hit and hit.Position.Y or (pos.Y - 4)
		end
		local ground = Vector3.new(pos.X, info.gy + 0.15, pos.Z)
		local moving = root:GetAttribute("Moving") == true or info.kind == "Minion"
		-- polvo al caminar
		if moving and t >= info.nextDust and pos.Y - info.gy < 12 then
			info.nextDust = t + (info.kind == "Boss" and 0.22 or 0.5)
			local size = info.kind == "Boss" and (info.R or 6) * 0.35 or 1.2
			burst(ground + Vector3.new(math.random(-10, 10) / 10, 0.4, math.random(-10, 10) / 10), Color3.fromRGB(190, 170, 140), 3, 3, size, SMOKE, 0.9)
		end
		if info.kind == "Boss" and info.disc then
			local rage = root:GetAttribute("Rage") == true
			local super = root:GetAttribute("Super") == true
			local col = rage and Color3.fromRGB(255, 60, 40):Lerp(Color3.fromRGB(255, 170, 40), 0.5 + 0.5 * math.sin(t * 8))
				or (super and Color3.fromRGB(255, 210, 60) or info.accent)
			local R = info.R
			local pulse = 1 + math.sin(t * 3) * 0.04
			info.disc.CFrame = CFrame.new(ground) * UPRIGHT
			info.disc.Color = col
			info.disc.Size = Vector3.new(0.1, R * 2 * pulse, R * 2 * pulse)
			local spin = t * (rage and 1.6 or 0.6)
			for k, rn in ipairs(info.runes) do
				local a = k / #info.runes * math.pi * 2 + spin
				rn.Color = col
				rn.CFrame = CFrame.new(ground + Vector3.new(0, 0.05, 0)) * CFrame.Angles(0, a, 0) * CFrame.new(0, 0, -R * 0.78) * CFrame.Angles(0, (k % 2) * 0.8, 0)
			end
			for k, d in ipairs(info.dots) do
				local a = k / #info.dots * math.pi * 2 - spin * 1.5
				d.Position = ground + Vector3.new(math.cos(a) * R * pulse, 0.1 + math.max(0, math.sin(t * 4 + k)) * 0.4, math.sin(a) * R * pulse)
				d.Color = col:Lerp(Color3.new(1, 1, 1), 0.5)
			end
		end
	end
end

---------------------------------------------------------------------------
-- Tarjeta del jefe (costado derecho, sobre el botón VENDER)
---------------------------------------------------------------------------
local function buildCard()
	-- bajo el botón de música (arriba la tapaba la lista de jugadores de Roblox)
	stack = new("Frame", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -16, 0.42, 104), Size = UDim2.fromOffset(250, 160),
		BackgroundTransparency = 1, Parent = gui }, {
		new("UIListLayout", { VerticalAlignment = Enum.VerticalAlignment.Top, HorizontalAlignment = Enum.HorizontalAlignment.Right,
			Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	superPill = new("Frame", { Size = UDim2.fromOffset(220, 32), BackgroundColor3 = Color3.fromRGB(70, 50, 10), BackgroundTransparency = 0.25,
		LayoutOrder = 3, Visible = false, Parent = stack }, { new("UICorner", { CornerRadius = UDim.new(1, 0) }),
		new("UIStroke", { Thickness = 2, Color = Color3.fromRGB(255, 200, 60) }) })
	label({ Name = "T", Size = UDim2.new(1, -16, 1, -6), Position = UDim2.fromOffset(8, 3), Text = "", TextColor3 = Color3.fromRGB(255, 225, 110), Parent = superPill })

	farLine = new("Frame", { Size = UDim2.fromOffset(250, 30), BackgroundColor3 = Color3.fromRGB(30, 20, 35), BackgroundTransparency = 0.35,
		LayoutOrder = 2, Visible = false, Parent = stack }, { new("UICorner", { CornerRadius = UDim.new(0, 10) }) })
	label({ Name = "T", Size = UDim2.new(1, -12, 1, -6), Position = UDim2.fromOffset(6, 3), Text = "", Parent = farLine })

	card = new("Frame", { Size = UDim2.fromOffset(250, 66), BackgroundColor3 = Color3.fromRGB(35, 20, 30), BackgroundTransparency = 0.2,
		LayoutOrder = 1, Visible = false, Parent = stack }, { new("UICorner", { CornerRadius = UDim.new(0, 12) }),
		new("UIStroke", { Name = "Borde", Thickness = 2.5, Color = Color3.fromRGB(255, 90, 90) }) })
	cardName = label({ Size = UDim2.new(1, -12, 0, 24), Position = UDim2.fromOffset(6, 3), Text = "", TextXAlignment = Enum.TextXAlignment.Left, Parent = card })
	local back = new("Frame", { Size = UDim2.new(1, -12, 0, 14), Position = UDim2.fromOffset(6, 29), BackgroundColor3 = Color3.fromRGB(60, 30, 35),
		Parent = card }, { new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	cardBar = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(255, 70, 80), Parent = back },
		{ new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	cardInfo = label({ Size = UDim2.new(1, -12, 0, 18), Position = UDim2.fromOffset(6, 45), Text = "", TextColor3 = Color3.fromRGB(230, 220, 230),
		TextXAlignment = Enum.TextXAlignment.Left, Parent = card })
end

local function fmtTime(sec)
	sec = math.max(0, math.floor(sec))
	return string.format("%d:%02d", sec // 60, sec % 60)
end

local function updateCard()
	local folder = workspace:FindFirstChild("Jefes")
	local zone = myZone()
	local mine, far = nil, nil
	local unlocked = Client.State and Client.State.Zone or 1
	if folder then
		for _, model in ipairs(folder:GetChildren()) do
			local root = model:IsA("Model") and model.PrimaryPart
			if root and root:GetAttribute("Boss") then
				local z = root:GetAttribute("Zone")
				if z == zone then
					mine = root
				elseif z and z <= unlocked and not far then
					far = root
				end
			end
		end
	end
	local nowT = workspace:GetServerTimeNow()
	if mine then
		local hp, max = mine:GetAttribute("HP") or 0, math.max(1, mine:GetAttribute("MaxHP") or 1)
		local rage = mine:GetAttribute("Rage") == true
		local super = mine:GetAttribute("Super") == true
		card.Visible = true
		cardName.Text = (super and "👑 " or "") .. (mine:GetAttribute("Icon") or "👹") .. " " .. (mine:GetAttribute("Name") or "Jefe")
			.. (rage and " 😡" or "")
		cardName.TextColor3 = super and Color3.fromRGB(255, 220, 90) or Color3.new(1, 1, 1)
		cardBar.Size = UDim2.fromScale(math.clamp(hp / max, 0, 1), 1)
		cardBar.BackgroundColor3 = rage and Color3.fromRGB(255, 40, 40):Lerp(Color3.fromRGB(255, 150, 40), 0.5 + 0.5 * math.sin(os.clock() * 8))
			or (super and Color3.fromRGB(255, 200, 40) or Color3.fromRGB(255, 70, 80))
		cardInfo.Text = "❤️ " .. Util.Format(math.max(0, hp)) .. "   ⏱️ " .. fmtTime((mine:GetAttribute("EndsAt") or nowT) - nowT)
		card.Borde.Color = rage and Color3.fromRGB(255, 50, 50) or (super and Color3.fromRGB(255, 210, 60) or Color3.fromRGB(255, 120, 120))
	else
		card.Visible = false
	end
	if far and not mine then
		farLine.Visible = true
		farLine.T.Text = (far:GetAttribute("Icon") or "👹") .. " Jefe en " .. Config.Zones[far:GetAttribute("Zone")].Name .. " · 🌀"
	else
		farLine.Visible = false
	end
	local at = ReplicatedStorage:GetAttribute("SuperBossAt")
	local left = at and (at - nowT) or math.huge
	if left > 0 and left <= Config.Boss.SuperCountdown then
		superPill.Visible = true
		superPill.T.Text = "👑 Súper jefe en " .. fmtTime(left)
	else
		superPill.Visible = false
	end
end

---------------------------------------------------------------------------
-- Eventos del servidor
---------------------------------------------------------------------------
function BossFX.Handle(kind, ...)
	if kind == "BossIncoming" then
		local zone, name, icon, super, accent = ...
		if myZone() == zone then
			banner((super and "👑 ¡SE ACERCA EL SÚPER " or "⚠️ ¡SE ACERCA ") .. Util.Upper(name) .. "!", super and Color3.fromRGB(255, 215, 60) or Color3.fromRGB(255, 90, 80),
				icon .. " ¡Prepara tu arma! Cuando caiga, suelta orbes y ⭐ al morir")
			flash(accent, 0.55, 1.2)
			shake(0.25, 2.5)
			Effects.Play("HatchShake", 0.6)
		end
	elseif kind == "BossLanding" then
		local zone, landPos, accent, super = ...
		if myZone() == zone then
			task.delay(1.4, function()
				-- onda doble, columna de luz y escombros al caer
				shockwave(landPos, accent, super and 60 or 40, 0.8)
				task.delay(0.15, function()
					shockwave(landPos, Color3.new(1, 1, 1), super and 45 or 30, 0.6)
				end)
				burst(landPos + Vector3.new(0, 2, 0), accent, 60, 30, 2)
				burst(landPos + Vector3.new(0, 1, 0), Color3.fromRGB(120, 100, 80), 20, 10, 6, SMOKE, 1.6)
				flash(accent, 0.4, 0.6)
				shake(super and 1.4 or 0.9, 0.7)
				Effects.Play("KO", 0.5)
			end)
		end
	elseif kind == "BossRage" then
		local zone, _, accent = ...
		if myZone() == zone then
			flash(Color3.fromRGB(255, 30, 30), 0.5, 0.9)
			shake(0.7, 1)
			banner("😡 ¡SE ENFURECIÓ!", Color3.fromRGB(255, 70, 60), "Ahora es más rápido… ¡y llama a sus secuaces!")
			Effects.Play("KO", 0.7)
			local _, ragePos = ...
			if typeof(ragePos) == "Vector3" then
				shockwave(ragePos, Color3.fromRGB(255, 60, 30), 50, 0.9)
				burst(ragePos, Color3.fromRGB(255, 120, 30), 60, 25, 2.2)
			end
			local _ = accent
		end
	elseif kind == "BossSummon" then
		local zone, sumPos, accent = ...
		if myZone() == zone then
			shake(0.3, 0.5)
			if typeof(sumPos) == "Vector3" then
				summonPortal(sumPos, accent or Color3.fromRGB(190, 120, 255))
			end
		end
	elseif kind == "BossDefeated" then
		local zone, deadPos, accent, super = ...
		if myZone() == zone then
			if typeof(deadPos) == "Vector3" then
				shockwave(deadPos, accent, 45, 1)
				burst(deadPos + Vector3.new(0, 3, 0), accent, 80, 35, 2.4, nil, 1.8)
				burst(deadPos + Vector3.new(0, 3, 0), Color3.fromRGB(255, 220, 90), 50, 25, 1.6, nil, 2)
			end
			banner(super and "👑 ¡SÚPER JEFE DERROTADO!" or "🏆 ¡JEFE DERROTADO!", Color3.fromRGB(255, 220, 70), "¡Recoge los orbes y las ⭐ del suelo!")
			flash(accent, 0.5, 1)
			shake(0.8, 0.8)
			Effects.Play("Rare")
			Effects.Confetti()
		end
	end
end

function BossFX.Init(client, effects)
	Client, Effects = client, effects
	gui = new("ScreenGui", { Name = "Jefes", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 6, Parent = player:WaitForChild("PlayerGui") })
	buildCard()
	fxFolder = new("Folder", { Name = "JefesBrillos", Parent = workspace })

	task.spawn(function()
		local folder = workspace:WaitForChild("Jefes")
		for _, d in ipairs(folder:GetDescendants()) do
			track(d)
		end
		folder.DescendantAdded:Connect(track)
	end)
	task.spawn(function()
		local orbs = workspace:WaitForChild("Orbs")
		local function add(d)
			if d:IsA("TextLabel") and d:GetAttribute("SpinStar") then
				stars[d] = math.random() * 6
			end
		end
		for _, d in ipairs(orbs:GetDescendants()) do
			add(d)
		end
		orbs.DescendantAdded:Connect(add)
	end)

	local acc = 0
	RunService.RenderStepped:Connect(function(dt)
		local t = os.clock()
		animate(t)
		updateBossFX(t)
		for l, phase in pairs(stars) do
			if not l.Parent then
				stars[l] = nil
			else
				l.Rotation = math.sin(t * 2.5 + phase) * 18
			end
		end
		-- temblor de cámara
		if os.clock() < shakeUntil then
			local cam = workspace.CurrentCamera
			local p = shakePower * (shakeUntil - os.clock())
			cam.CFrame *= CFrame.new(math.random(-100, 100) / 100 * p * 0.4, math.random(-100, 100) / 100 * p * 0.4, 0)
		else
			shakePower = 0
		end
		acc += dt
		if acc >= 0.2 then
			acc = 0
			updateCard()
			scanBosses()
		end
	end)
end

return BossFX
