--[[
	TeleportUI — plataformas 🌀 de teletransporte.
	Si te quedas 3 s encima de una, aparece un menú para elegir a qué isla
	(ya desbloqueada) viajar. Gratis con el pase "Teletransporte"; si no,
	cada viaje es un producto de Robux (el servidor cobra y te mueve).
]]

local Players = game:GetService("Players")
local MarketplaceService = game:GetService("MarketplaceService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local TeleportUI = {}
local player = Players.LocalPlayer
local FONT = Enum.Font.FredokaOne
local Client, Effects
local gui, charge, chargeBar, chargeText, menu
local standStart, standPad, menuShown = nil, nil, false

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

local function corner(r)
	return new("UICorner", { CornerRadius = UDim.new(0, r or 12) })
end

local function stroke(t, color)
	return new("UIStroke", { Thickness = t or 3, Color = color or Color3.fromRGB(25, 20, 45), ApplyStrokeMode = Enum.ApplyStrokeMode.Border })
end

local function label(props)
	props.BackgroundTransparency = 1
	props.Font = FONT
	props.TextScaled = true
	props.TextColor3 = props.TextColor3 or Color3.new(1, 1, 1)
	local l = new("TextLabel", props)
	new("UIStroke", { Thickness = 2, Color = Color3.fromRGB(20, 15, 40), Parent = l })
	return l
end

local function closeMenu()
	if menu then
		menu:Destroy()
		menu = nil
	end
end

local function travel(zone)
	local res = Client.Action("Teleport", zone)
	if res and res.ok then
		closeMenu()
		menuShown = true -- no se vuelve a abrir hasta bajarse de la plataforma
	end
end

local function buyPass()
	local pass = Config.GamePasses.Teleporter
	if not pass or pass.Id == 0 then
		Effects.Toast("Configura el ID del pase 'Teleporter' en Config.lua", "warn")
		return
	end
	MarketplaceService:PromptGamePassPurchase(player, pass.Id)
end

local function openMenu(here)
	closeMenu()
	local s = Client.State
	if not s then
		return
	end
	Effects.Play("Unlock", 1.4, 0.6)
	local owns = s.Passes and s.Passes.Teleporter
	local credits = s.TpCredits or 0
	local once = 9
	for _, p in ipairs(Config.DevProducts) do
		if p.Key == "TeleportOnce" then
			once = p.Robux
		end
	end

	menu = new("Frame", { Name = "Teletransporte", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(460, 430), BackgroundColor3 = Color3.fromRGB(48, 36, 92), Parent = gui },
		{ corner(18), stroke(4), new("UISizeConstraint", { MaxSize = Vector2.new(460, 430) }),
			new("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(120, 95, 210), Color3.fromRGB(60, 45, 120)) }) })
	-- pantallas chicas (celular): que quepa
	local cam = workspace.CurrentCamera
	if cam and cam.ViewportSize.Y < 520 then
		new("UIScale", { Scale = math.max(0.6, cam.ViewportSize.Y / 520), Parent = menu })
	end
	label({ Size = UDim2.new(1, -70, 0, 40), Position = UDim2.fromOffset(16, 10), Text = "🌀 ¿A qué isla quieres ir?",
		TextXAlignment = Enum.TextXAlignment.Left, Parent = menu })
	local close = new("TextButton", { Size = UDim2.fromOffset(42, 42), Position = UDim2.new(1, -52, 0, 9), Text = "X", Font = FONT,
		TextScaled = true, TextColor3 = Color3.new(1, 1, 1), BackgroundColor3 = Color3.fromRGB(230, 70, 80), Parent = menu }, { corner(10), stroke(3) })
	close.Activated:Connect(function()
		closeMenu()
		menuShown = true
	end)

	local info
	if owns then
		info = "✅ Viajes GRATIS (tienes el pase 🌀)"
	elseif credits > 0 then
		info = "🎟️ Tienes " .. credits .. " viaje(s) guardado(s)"
	else
		info = "Cada viaje: R$ " .. once .. "  ·  Con el pase 🌀 viajas gratis"
	end
	label({ Size = UDim2.new(1, -32, 0, 24), Position = UDim2.fromOffset(16, 52), Text = info,
		TextColor3 = owns and Color3.fromRGB(150, 255, 170) or Color3.fromRGB(255, 230, 140), TextXAlignment = Enum.TextXAlignment.Left, Parent = menu })

	local list = new("ScrollingFrame", { Size = UDim2.new(1, -24, 1, owns and -100 or -160), Position = UDim2.fromOffset(12, 86),
		BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 6, AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(), Parent = menu }, {
		new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
		new("UIPadding", { PaddingRight = UDim.new(0, 8), PaddingTop = UDim.new(0, 2), PaddingLeft = UDim.new(0, 2) }),
	})
	for i, zone in ipairs(Config.Zones) do
		local unlocked = i <= s.Zone
		local isHere = i == here
		local text = (unlocked and "" or "🔒 ") .. i .. ". " .. zone.Name .. (isHere and "  (estás aquí)" or "")
		local b = new("TextButton", { Size = UDim2.new(1, 0, 0, 44), LayoutOrder = i, Text = "", AutoButtonColor = unlocked and not isHere,
			BackgroundColor3 = unlocked and zone.Color or Color3.fromRGB(90, 90, 100), Parent = list }, { corner(10), stroke(3) })
		if not unlocked or isHere then
			b.BackgroundTransparency = 0.45
		end
		label({ Size = UDim2.new(1, -20, 1, -10), Position = UDim2.fromOffset(10, 5), Text = text, TextXAlignment = Enum.TextXAlignment.Left, Parent = b })
		if unlocked and not isHere then
			b.Activated:Connect(function()
				travel(i)
			end)
		end
	end

	if not owns then
		local pass = Config.GamePasses.Teleporter
		local pb = new("TextButton", { Size = UDim2.new(1, -24, 0, 50), Position = UDim2.new(0, 12, 1, -62), Text = "",
			BackgroundColor3 = Color3.fromRGB(70, 200, 90), Parent = menu }, { corner(12), stroke(3) })
		label({ Size = UDim2.new(1, -20, 1, -12), Position = UDim2.fromOffset(10, 6),
			Text = "🌀 Pase Teletransporte: viajes gratis · R$ " .. (pass and pass.Robux or 99), Parent = pb })
		pb.Activated:Connect(buyPass)
	end

	menu.Size = UDim2.fromOffset(410, 380)
	TweenService:Create(menu, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Size = UDim2.fromOffset(460, 430) }):Play()
end

-- ¿sobre qué plataforma estoy?
local function padUnderMe()
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if not root or not hum or hum.Health <= 0 then
		return nil
	end
	for i = 1, #Config.Zones do
		local p = Config.TeleportPadPos(i)
		if Vector2.new(root.Position.X - p.X, root.Position.Z - p.Z).Magnitude <= Config.Teleport.PadRadius
			and math.abs(root.Position.Y - p.Y) < 14 then
			return i
		end
	end
	return nil
end

function TeleportUI.Teleported()
	-- destello al llegar
	local flash = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(190, 160, 255), BackgroundTransparency = 0.2,
		ZIndex = 50, Parent = gui })
	TweenService:Create(flash, TweenInfo.new(0.7), { BackgroundTransparency = 1 }):Play()
	task.delay(0.8, function()
		flash:Destroy()
	end)
	Effects.Play("Unlock", 1.2)
end

function TeleportUI.Init(client, effects)
	Client, Effects = client, effects
	gui = new("ScreenGui", { Name = "TeleportUI", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 8,
		Parent = player:WaitForChild("PlayerGui") })
	-- barrita de carga (abajo, chiquita: no molesta)
	charge = new("Frame", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -150), Size = UDim2.fromOffset(260, 46),
		BackgroundColor3 = Color3.fromRGB(48, 36, 92), Visible = false, Parent = gui }, { corner(14), stroke(3) })
	chargeText = label({ Size = UDim2.new(1, -16, 0, 22), Position = UDim2.fromOffset(8, 4), Text = "🌀 Teletransporte…", Parent = charge })
	local track = new("Frame", { Size = UDim2.new(1, -20, 0, 10), Position = UDim2.new(0, 10, 1, -16), BackgroundColor3 = Color3.fromRGB(25, 20, 45),
		Parent = charge }, { corner(5) })
	chargeBar = new("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = Color3.fromRGB(120, 230, 255), Parent = track }, { corner(5) })

	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.05 then
			return
		end
		acc = 0
		local pad = padUnderMe()
		if not pad then
			standStart, standPad, menuShown = nil, nil, false
			charge.Visible = false
			closeMenu()
			return
		end
		if pad ~= standPad then
			standPad, standStart, menuShown = pad, os.clock(), false
		end
		if menuShown or menu then
			charge.Visible = false
			return
		end
		local t = os.clock() - standStart
		local need = Config.Teleport.StandTime
		charge.Visible = true
		chargeBar.Size = UDim2.fromScale(math.clamp(t / need, 0, 1), 1)
		chargeText.Text = "🌀 Teletransporte en " .. string.format("%.1f", math.max(0, need - t)) .. " s"
		if t >= need then
			charge.Visible = false
			openMenu(pad)
		end
	end)
end

return TeleportUI
