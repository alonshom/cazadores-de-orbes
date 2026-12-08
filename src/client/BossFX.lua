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
		local zone, _, accent, super = ...
		if myZone() == zone then
			task.delay(1.4, function()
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
			local _ = accent
		end
	elseif kind == "BossSummon" then
		local zone = ...
		if myZone() == zone then
			shake(0.3, 0.5)
		end
	elseif kind == "BossDefeated" then
		local zone, _, accent, super = ...
		if myZone() == zone then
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
		end
	end)
end

return BossFX
