--[[
	CompUI — interfaz del 🏆 MODO COMPETITIVO.
	• Botón "🏆 Competitivo" (te lleva al lobby) y botón "Salir" en el lobby.
	• Panel para ELEGIR arma, objeto de apoyo y mascotas al inicio de la partida.
	• Marcador (rondas, tiempo, vida de cada jugador), feed de bajas y mensajes grandes.
	• Botón del OBJETO de apoyo (tecla Q) con su recarga.
	• Al usar el arma, le dice al servidor hacia dónde apuntaste.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Util = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Util"))

local CompUI = {}
local player = Players.LocalPlayer
local mouse = player:GetMouse()
local FONT = Enum.Font.FredokaOne
local C = Config.Comp
local rgb = Color3.fromRGB
local Client, Effects
local remote
local gui, scaleObj
local compBtn, lobbyBar, queueLabel
local hud, scoreLabel, roundLabel, timeLabel, teamCols, feed
local itemBtn, itemIcon, itemCd, itemCdText
local bigLabel
local pickFrame
local endFrame
local inLobby, inMatch = false, false
local myItem, itemReadyAt, itemCooldown = nil, 0, 1
local myWeapon
local matchPhase = ""
local aiming, sprintHeld = false, false
local stamina, staminaAt, tired = 100, 0, false
local staminaFill, sprintBtn, aimBtn, hintLabel
local miraGui, mira
local mouseHidden = false
local baseFov = 70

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
local function stroke(t, c)
	return new("UIStroke", { Thickness = t or 3, Color = c or rgb(20, 20, 35), ApplyStrokeMode = Enum.ApplyStrokeMode.Border })
end
local function label(props)
	props.BackgroundTransparency = props.BackgroundTransparency or 1
	props.Font = FONT
	props.TextScaled = props.TextScaled ~= false
	props.TextColor3 = props.TextColor3 or Color3.new(1, 1, 1)
	local thick = props.StrokeThickness or 2
	props.StrokeThickness = nil
	local l = new("TextLabel", props)
	if thick > 0 then
		new("UIStroke", { Thickness = thick, Color = rgb(20, 20, 35), Parent = l })
	end
	return l
end
local function button(props, onClick)
	local b = new("TextButton", {
		Size = props.Size, Position = props.Position, AnchorPoint = props.AnchorPoint, LayoutOrder = props.LayoutOrder,
		BackgroundColor3 = props.Color or rgb(70, 130, 255), Text = props.Text or "", Font = FONT, TextScaled = true,
		TextColor3 = Color3.new(1, 1, 1), AutoButtonColor = true, Parent = props.Parent,
	}, { corner(props.Radius or 12), stroke(2.5) })
	new("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6), PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4), Parent = b })
	local st = b:FindFirstChildOfClass("UIStroke")
	local tl = Instance.new("UIStroke")
	tl.Thickness = 2
	tl.Color = rgb(20, 20, 35)
	tl.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	tl.Parent = b
	if st then
		st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	end
	if onClick then
		b.MouseButton1Click:Connect(function()
			if Effects then
				Effects.Play("Click")
			end
			onClick()
		end)
	end
	return b
end

local function action(name, ...)
	local res = Client.Action(name, ...)
	if res and not res.ok and res.err and Effects then
		Effects.Toast(res.err, "warn")
	end
	return res
end

---------------------------------------------------------------------------
-- Mensajes grandes y textos flotantes
---------------------------------------------------------------------------
local function big(text, color, time)
	bigLabel.Text = text
	bigLabel.TextColor3 = color or Color3.new(1, 1, 1)
	bigLabel.Visible = true
	bigLabel.TextTransparency = 0
	local sc = bigLabel:FindFirstChildOfClass("UIScale")
	sc.Scale = 0.4
	TweenService:Create(sc, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	local token = {}
	bigLabel:SetAttribute("Token", tostring(token))
	task.delay(time or 1.6, function()
		if bigLabel:GetAttribute("Token") == tostring(token) then
			TweenService:Create(bigLabel, TweenInfo.new(0.3), { TextTransparency = 1 }):Play()
			task.wait(0.3)
			if bigLabel:GetAttribute("Token") == tostring(token) then
				bigLabel.Visible = false
			end
		end
	end)
end

local floatFolder
local function floatText(pos, text, color)
	if typeof(pos) ~= "Vector3" then
		return
	end
	floatFolder = floatFolder or new("Folder", { Name = "CompFloats", Parent = workspace })
	local p = new("Part", { Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, Transparency = 1, Size = Vector3.one,
		Position = pos + Vector3.new(math.random() - 0.5, 0, math.random() - 0.5), Parent = floatFolder })
	local bb = new("BillboardGui", { Size = UDim2.fromOffset(160, 50), AlwaysOnTop = true, LightInfluence = 0, MaxDistance = 120, Adornee = p, Parent = p })
	local l = label({ Size = UDim2.fromScale(1, 1), Text = text, TextColor3 = color or Color3.new(1, 1, 1), Parent = bb })
	TweenService:Create(p, TweenInfo.new(0.9, Enum.EasingStyle.Quad), { Position = p.Position + Vector3.new(0, 3, 0) }):Play()
	task.delay(0.5, function()
		TweenService:Create(l, TweenInfo.new(0.4), { TextTransparency = 1 }):Play()
	end)
	task.delay(1, function()
		p:Destroy()
	end)
end

local function addFeed(killer, victim, kc, vc)
	local row = new("Frame", { Size = UDim2.new(1, 0, 0, 30), BackgroundColor3 = rgb(20, 20, 35), BackgroundTransparency = 0.35, Parent = feed }, { corner(8) })
	local text = killer and (killer .. "  ⚔️  " .. victim) or ("☠️ " .. victim)
	label({ Size = UDim2.new(1, -10, 1, -4), Position = UDim2.fromOffset(5, 2), Text = text, TextColor3 = kc or vc or Color3.new(1, 1, 1),
		TextXAlignment = Enum.TextXAlignment.Right, Parent = row })
	task.delay(6, function()
		row:Destroy()
	end)
	local rows = {}
	for _, ch in ipairs(feed:GetChildren()) do
		if ch:IsA("Frame") then
			table.insert(rows, ch)
		end
	end
	if #rows > 5 then
		rows[1]:Destroy()
	end
end

---------------------------------------------------------------------------
-- Construcción de la interfaz
---------------------------------------------------------------------------
local function build()
	gui = new("ScreenGui", { Name = "Competitivo", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 5,
		Parent = player:WaitForChild("PlayerGui") })
	scaleObj = new("UIScale", { Parent = gui })
	local function rescale()
		local y = gui.AbsoluteSize.Y
		if y > 0 then
			scaleObj.Scale = math.clamp(y / 720, 0.42, 1.2)
		end
	end
	rescale()
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(rescale)

	-- botón para ir al lobby (debajo del menú)
	compBtn = button({ Size = UDim2.fromOffset(222, 46), Position = UDim2.fromOffset(12, 540), Color = rgb(255, 170, 40),
		Text = "🏆 COMPETITIVO", Parent = gui }, function()
		local res = action("CompGo")
		if res and res.ok then
			Effects.Play("Unlock")
		end
	end)
	new("UIGradient", { Color = ColorSequence.new(rgb(255, 220, 120), rgb(255, 140, 40)), Rotation = 90, Parent = compBtn })

	-- barra del lobby
	lobbyBar = new("Frame", { Size = UDim2.fromOffset(460, 96), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 62),
		BackgroundColor3 = rgb(30, 28, 55), BackgroundTransparency = 0.15, Visible = false, Parent = gui }, { corner(16), stroke(3) })
	label({ Size = UDim2.new(1, -150, 0, 40), Position = UDim2.fromOffset(12, 6), Text = "🏆 Lobby competitivo", TextColor3 = rgb(255, 215, 90),
		TextXAlignment = Enum.TextXAlignment.Left, Parent = lobbyBar })
	queueLabel = label({ Size = UDim2.new(1, -150, 0, 34), Position = UDim2.fromOffset(12, 52), Text = "Párate en un círculo: 1v1, 2v2, 3v3 o 4v4",
		TextXAlignment = Enum.TextXAlignment.Left, Parent = lobbyBar })
	button({ Size = UDim2.fromOffset(124, 70), Position = UDim2.new(1, -134, 0, 13), Color = rgb(70, 190, 110), Text = "🏝️ Salir", Parent = lobbyBar }, function()
		action("CompExit")
	end)

	-- HUD de partida
	hud = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, Parent = gui })
	local top = new("Frame", { Size = UDim2.fromOffset(360, 92), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 58),
		BackgroundColor3 = rgb(25, 25, 45), BackgroundTransparency = 0.15, Parent = hud }, { corner(16), stroke(3) })
	scoreLabel = label({ Size = UDim2.new(1, -20, 0, 46), Position = UDim2.fromOffset(10, 4), Text = "🔴 0  —  0 🔵", Parent = top })
	roundLabel = label({ Size = UDim2.new(0.5, -10, 0, 30), Position = UDim2.fromOffset(10, 54), Text = "Ronda 1", TextColor3 = rgb(220, 220, 240),
		TextXAlignment = Enum.TextXAlignment.Left, Parent = top })
	timeLabel = label({ Size = UDim2.new(0.5, -10, 0, 30), Position = UDim2.new(0.5, 0, 0, 54), Text = "⏱️ 90", TextColor3 = rgb(255, 230, 120),
		TextXAlignment = Enum.TextXAlignment.Right, Parent = top })
	teamCols = {}
	for t = 1, 2 do
		local col = new("Frame", { Size = UDim2.fromOffset(200, 220), AnchorPoint = Vector2.new(t == 1 and 1 or 0, 0),
			Position = UDim2.new(0.5, t == 1 and -190 or 190, 0, 58), BackgroundTransparency = 1, Parent = hud }, {
			new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }),
		})
		teamCols[t] = col
	end
	feed = new("Frame", { Size = UDim2.fromOffset(330, 200), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -16, 0, 250),
		BackgroundTransparency = 1, Parent = hud }, {
		new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder, VerticalAlignment = Enum.VerticalAlignment.Top }),
	})
	-- botón del objeto (Q)
	itemBtn = new("TextButton", { Size = UDim2.fromOffset(104, 104), AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -150, 1, -40),
		BackgroundColor3 = rgb(60, 60, 95), Text = "", AutoButtonColor = true, Parent = hud }, { new("UICorner", { CornerRadius = UDim.new(1, 0) }), stroke(4) })
	itemIcon = label({ Size = UDim2.fromScale(0.62, 0.62), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.45), Text = "💊",
		StrokeThickness = 0, Parent = itemBtn })
	label({ Size = UDim2.fromOffset(40, 24), AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -4), Text = "Q", TextColor3 = rgb(255, 230, 120),
		Parent = itemBtn })
	itemCd = new("Frame", { Size = UDim2.fromScale(1, 0), AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.45, ZIndex = 3, Parent = itemBtn }, { new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	itemCdText = label({ Size = UDim2.fromScale(0.6, 0.4), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Text = "", ZIndex = 4,
		Parent = itemBtn })
	itemBtn.MouseButton1Click:Connect(function()
		CompUI.UseItem()
	end)
	-- barra de energía (correr)
	local bar = new("Frame", { Size = UDim2.fromOffset(240, 16), AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -116),
		BackgroundColor3 = rgb(20, 20, 35), BackgroundTransparency = 0.25, Parent = hud }, { corner(8), stroke(2) })
	staminaFill = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = rgb(255, 220, 80), Parent = bar }, { corner(8) })
	label({ Size = UDim2.fromOffset(30, 22), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(0, -4, 0.5, 0), Text = "⚡", StrokeThickness = 0,
		Parent = bar })
	-- ayuda de teclas (PC) o botones (celular)
	hintLabel = label({ Size = UDim2.fromOffset(640, 24), AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 14, 1, -12),
		Text = "🖱️ Clic: atacar  ·  Clic derecho: APUNTAR  ·  Shift: CORRER  ·  Espacio: saltar  ·  Q: objeto", TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = rgb(230, 230, 245), Parent = hud })
	sprintBtn = new("TextButton", { Size = UDim2.fromOffset(84, 84), AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -266, 1, -40),
		BackgroundColor3 = rgb(70, 110, 70), Text = "", Visible = false, Parent = hud }, { new("UICorner", { CornerRadius = UDim.new(1, 0) }), stroke(3) })
	label({ Size = UDim2.fromScale(0.8, 0.8), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Text = "🏃", StrokeThickness = 0,
		Parent = sprintBtn })
	aimBtn = new("TextButton", { Size = UDim2.fromOffset(84, 84), AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -160, 1, -156),
		BackgroundColor3 = rgb(110, 60, 60), Text = "", Visible = false, Parent = hud }, { new("UICorner", { CornerRadius = UDim.new(1, 0) }), stroke(3) })
	label({ Size = UDim2.fromScale(0.8, 0.8), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Text = "🎯", StrokeThickness = 0,
		Parent = aimBtn })
	-- mira (sin escala, para quedar justo donde apunta el mouse)
	miraGui = new("ScreenGui", { Name = "CompMira", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 20, Parent = player:WaitForChild("PlayerGui") })
	mira = new("Frame", { Size = UDim2.fromOffset(34, 34), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1, Visible = false, Parent = miraGui })
	for _, d in ipairs({ { 0, -1 }, { 0, 1 }, { -1, 0 }, { 1, 0 } }) do
		new("Frame", { Name = "Raya", Size = d[1] == 0 and UDim2.fromOffset(3, 10) or UDim2.fromOffset(10, 3), AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, d[1] * 11, 0.5, d[2] * 11), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Parent = mira },
			{ new("UIStroke", { Thickness = 1, Color = Color3.new(0, 0, 0) }) })
	end
	new("Frame", { Name = "Punto", Size = UDim2.fromOffset(4, 4), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Parent = mira }, { corner(2), new("UIStroke", { Thickness = 1, Color = Color3.new(0, 0, 0) }) })

	bigLabel = label({ Size = UDim2.fromOffset(700, 110), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.34), Text = "",
		Visible = false, StrokeThickness = 4, Parent = gui })
	new("UIScale", { Parent = bigLabel })
end

---------------------------------------------------------------------------
-- Panel de ELEGIR (arma, objeto y mascotas)
---------------------------------------------------------------------------
local function openPick(info)
	if pickFrame then
		pickFrame:Destroy()
	end
	local choice = { Weapon = "Sword", Item = "Medkit", Pets = {} }
	for i = 1, math.min(info.Slots, #info.Pets) do
		choice.Pets[i] = info.Pets[i].U
	end
	local ends = os.clock() + info.Time
	pickFrame = new("Frame", { Size = UDim2.fromOffset(880, 560), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.53),
		BackgroundColor3 = rgb(28, 28, 50), Parent = gui }, { corner(20), stroke(4) })
	local head = new("Frame", { Size = UDim2.new(1, 0, 0, 56), BackgroundColor3 = C.TeamColors[info.Team], Parent = pickFrame }, { corner(20) })
	label({ Size = UDim2.new(1, -150, 1, -12), Position = UDim2.fromOffset(16, 6), Text = info.MapIcon .. " " .. info.Map .. "  ·  " .. info.Mode .. "  ·  "
		.. C.TeamNames[info.Team], TextXAlignment = Enum.TextXAlignment.Left, Parent = head })
	local timer = label({ Size = UDim2.fromOffset(120, 40), Position = UDim2.new(1, -130, 0, 8), Text = "⏱️ " .. info.Time, TextColor3 = rgb(255, 240, 150), Parent = head })

	local cards = { Weapon = {}, Item = {}, Pet = {} }
	local refresh
	local function section(y, title)
		label({ Size = UDim2.new(1, -30, 0, 28), Position = UDim2.fromOffset(16, y), Text = title, TextColor3 = rgb(255, 215, 90),
			TextXAlignment = Enum.TextXAlignment.Left, Parent = pickFrame })
	end
	local function card(parent, key, id, icon, name, desc, color, onClick, w)
		local b = new("TextButton", { Size = UDim2.fromOffset(w or 136, 104), BackgroundColor3 = color or rgb(55, 60, 95), Text = "", AutoButtonColor = true,
			Parent = parent }, { corner(14), stroke(3) })
		label({ Size = UDim2.new(1, -8, 0, 38), Position = UDim2.fromOffset(4, 4), Text = icon, StrokeThickness = 0, Parent = b })
		label({ Size = UDim2.new(1, -8, 0, 22), Position = UDim2.fromOffset(4, 42), Text = name, Parent = b })
		label({ Size = UDim2.new(1, -10, 0, 34), Position = UDim2.fromOffset(5, 66), Text = desc, TextColor3 = rgb(210, 210, 230), TextWrapped = true,
			StrokeThickness = 1, Parent = b })
		b.MouseButton1Click:Connect(function()
			Effects.Play("Click")
			onClick()
			refresh()
		end)
		cards[key][id] = b
		return b
	end
	local function row(y, h)
		local r = new("ScrollingFrame", { Size = UDim2.new(1, -30, 0, h), Position = UDim2.fromOffset(15, y), BackgroundTransparency = 1, BorderSizePixel = 0,
			ScrollBarThickness = 6, ScrollingDirection = Enum.ScrollingDirection.X, AutomaticCanvasSize = Enum.AutomaticSize.X, CanvasSize = UDim2.new(),
			Parent = pickFrame }, { new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8) }) })
		return r
	end
	section(62, "1) Elige tu ARMA")
	local wr = row(92, 112)
	for _, w in ipairs(Config.CompWeapons) do
		card(wr, "Weapon", w.Id, w.Icon, w.Name, w.Desc, nil, function()
			choice.Weapon = w.Id
		end)
	end
	section(210, "2) Elige tu OBJETO de apoyo (tecla Q)")
	local ir = row(240, 112)
	for _, it in ipairs(Config.CompItems) do
		card(ir, "Item", it.Id, it.Icon, it.Name, it.Desc, nil, function()
			choice.Item = it.Id
		end, 160)
	end
	section(358, "3) Elige " .. info.Slots .. " MASCOTAS (cada una tiene un rol)")
	local pr = row(388, 112)
	if #info.Pets == 0 then
		label({ Size = UDim2.fromOffset(500, 40), Text = "Aún no tienes mascotas: ¡abre huevos en las islas! 🥚", Parent = pr })
	end
	for _, pt in ipairs(info.Pets) do
		local def = Config.Pets[pt.I]
		local role = Config.PetRoles[pt.R]
		local rarity = def and Config.Rarities[def.Rarity]
		card(pr, "Pet", pt.U, (def and def.Icon or "🐾") .. (pt.G and "✨" or ""), (def and def.Name or pt.I),
			role.Icon .. " " .. role.Name .. "  ·  x" .. string.format("%.2f", pt.P), rarity and rarity.Color:Lerp(rgb(40, 40, 60), 0.55), function()
				local idx = table.find(choice.Pets, pt.U)
				if idx then
					table.remove(choice.Pets, idx)
				else
					if #choice.Pets >= info.Slots then
						table.remove(choice.Pets, 1)
					end
					table.insert(choice.Pets, pt.U)
				end
			end)
	end
	button({ Size = UDim2.fromOffset(260, 46), AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -10), Color = rgb(70, 200, 90),
		Text = "✅ ¡LISTO!", Parent = pickFrame }, function()
		local res = action("CompPick", choice)
		if res and res.ok then
			Effects.Play("Upgrade")
			if pickFrame then
				pickFrame:Destroy()
				pickFrame = nil
			end
			big("¡Listo! Esperando a los demás…", rgb(150, 255, 170), 2)
		end
	end)
	refresh = function()
		remote:FireServer("Draft", choice) -- el servidor guarda lo marcado por si no tocas "¡Listo!"
		for id, b in pairs(cards.Weapon) do
			b:FindFirstChildOfClass("UIStroke").Color = id == choice.Weapon and rgb(255, 215, 60) or rgb(20, 20, 35)
			b:FindFirstChildOfClass("UIStroke").Thickness = id == choice.Weapon and 5 or 3
		end
		for id, b in pairs(cards.Item) do
			b:FindFirstChildOfClass("UIStroke").Color = id == choice.Item and rgb(255, 215, 60) or rgb(20, 20, 35)
			b:FindFirstChildOfClass("UIStroke").Thickness = id == choice.Item and 5 or 3
		end
		for id, b in pairs(cards.Pet) do
			local on = table.find(choice.Pets, id) ~= nil
			b:FindFirstChildOfClass("UIStroke").Color = on and rgb(255, 215, 60) or rgb(20, 20, 35)
			b:FindFirstChildOfClass("UIStroke").Thickness = on and 5 or 3
		end
	end
	refresh()
	local pf = pickFrame
	task.spawn(function()
		while pf.Parent do
			local left = math.max(0, math.ceil(ends - os.clock()))
			timer.Text = "⏱️ " .. left
			if left <= 0 then
				-- se acabó el tiempo: mandamos lo que esté elegido
				action("CompPick", choice)
				pf:Destroy()
				if pickFrame == pf then
					pickFrame = nil
				end
				break
			end
			task.wait(0.25)
		end
	end)
end

---------------------------------------------------------------------------
-- Marcador
---------------------------------------------------------------------------
local function renderState(st)
	scoreLabel.Text = "🔴 " .. st.Score[1] .. "  —  " .. st.Score[2] .. " 🔵"
	roundLabel.Text = "Ronda " .. math.max(1, st.Round) .. " · al mejor de 5"
	timeLabel.Text = st.Phase == "Fight" and ("⏱️ " .. st.Left) or (st.Phase == "Pick" and "Eligiendo…" or "")
	for t = 1, 2 do
		for _, ch in ipairs(teamCols[t]:GetChildren()) do
			if ch:IsA("Frame") then
				ch:Destroy()
			end
		end
	end
	for i, f in ipairs(st.F) do
		local col = teamCols[f.T]
		if col then
			local you = f.U == player.UserId
			local r = new("Frame", { Size = UDim2.new(1, 0, 0, 40), BackgroundColor3 = you and rgb(70, 60, 30) or rgb(25, 25, 45), BackgroundTransparency = 0.2,
				LayoutOrder = i, Parent = col }, { corner(10), stroke(2, C.TeamColors[f.T]) })
			label({ Size = UDim2.new(1, -12, 0, 20), Position = UDim2.fromOffset(6, 2), Text = (f.B and "🤖 " or "") .. f.N .. (f.K > 0 and ("  ⚔️" .. f.K) or ""),
				TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = f.O and rgb(150, 150, 160) or Color3.new(1, 1, 1), Parent = r })
			local back = new("Frame", { Size = UDim2.new(1, -12, 0, 10), Position = UDim2.fromOffset(6, 25), BackgroundColor3 = rgb(15, 15, 25), Parent = r },
				{ corner(5) })
			if f.O then
				label({ Size = UDim2.new(1, 0, 0, 14), Position = UDim2.fromOffset(0, -2), Text = "☠️ FUERA", TextColor3 = rgb(255, 120, 120), Parent = back })
			else
				local frac = math.clamp(f.H / math.max(f.M, 1), 0, 1)
				new("Frame", { Size = UDim2.fromScale(frac, 1), BackgroundColor3 = frac > 0.5 and rgb(80, 220, 90) or (frac > 0.25 and rgb(240, 180, 40) or rgb(230, 50, 60)),
					Parent = back }, { corner(5) })
			end
		end
	end
end

local function showEnd(r)
	if endFrame then
		endFrame:Destroy()
	end
	endFrame = new("Frame", { Size = UDim2.fromOffset(520, 340), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		BackgroundColor3 = rgb(28, 28, 50), Parent = gui }, { corner(22), stroke(5, r.Won and rgb(255, 210, 60) or rgb(120, 120, 140)) })
	label({ Size = UDim2.new(1, -20, 0, 70), Position = UDim2.fromOffset(10, 10), Text = r.Draw and "🤝 EMPATE" or (r.Won and "🏆 ¡VICTORIA!" or "💪 DERROTA"),
		TextColor3 = r.Won and rgb(255, 215, 60) or rgb(220, 220, 235), Parent = endFrame })
	label({ Size = UDim2.new(1, -20, 0, 40), Position = UDim2.fromOffset(10, 84), Text = "🔴 " .. r.Score[1] .. "  —  " .. r.Score[2] .. " 🔵", Parent = endFrame })
	label({ Size = UDim2.new(1, -20, 0, 32), Position = UDim2.fromOffset(10, 132), Text = "⚔️ " .. r.Kills .. " bajas   ·   💥 " .. r.Dmg .. " de daño",
		TextColor3 = rgb(220, 220, 240), Parent = endFrame })
	label({ Size = UDim2.new(1, -20, 0, 32), Position = UDim2.fromOffset(10, 170), Text = "🏅 MVP: " .. r.Mvp .. (r.IsMvp and "  (¡TÚ!)" or ""),
		TextColor3 = rgb(255, 220, 120), Parent = endFrame })
	local rewards = "💰 +" .. Util.Format(r.Coins) .. (r.Stars > 0 and ("   ⭐ +" .. r.Stars) or "")
	label({ Size = UDim2.new(1, -20, 0, 40), Position = UDim2.fromOffset(10, 214), Text = rewards, TextColor3 = rgb(150, 255, 170), Parent = endFrame })
	label({ Size = UDim2.new(1, -20, 0, 26), Position = UDim2.fromOffset(10, 290), Text = "Volviendo al lobby…", TextColor3 = rgb(180, 180, 200), Parent = endFrame })
	if r.Won then
		Effects.Confetti()
		Effects.Play("Rebirth")
	else
		Effects.Play("Upgrade", 0.8)
	end
	local ef = endFrame
	task.delay(6, function()
		if ef.Parent then
			ef:Destroy()
		end
	end)
end

---------------------------------------------------------------------------
-- Usar arma y objeto
---------------------------------------------------------------------------
-- punto al que apuntas: ignora tu personaje, mascotas, textos y paredes invisibles
local function aimPoint()
	local cam = workspace.CurrentCamera
	local ray
	if aiming then
		local vp = cam.ViewportSize
		ray = cam:ViewportPointToRay(vp.X / 2, vp.Y / 2)
	else
		ray = cam:ScreenPointToRay(mouse.X, mouse.Y)
	end
	local exclude = { player.Character, workspace:FindFirstChild("ClientPets"), workspace:FindFirstChild("CompFloats"), cam }
	local comp = workspace:FindFirstChild("Competitivo")
	if comp and comp:FindFirstChild("CompEfectos") then
		table.insert(exclude, comp.CompEfectos)
	end
	if workspace:FindFirstChild("CompEfectos") then
		table.insert(exclude, workspace.CompEfectos)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	for _ = 1, 6 do
		local list = {}
		for _, x in ipairs(exclude) do
			if x then
				table.insert(list, x)
			end
		end
		params.FilterDescendantsInstances = list
		local hit = workspace:Raycast(ray.Origin, ray.Direction * 400, params)
		if not hit then
			break
		end
		if hit.Instance.Transparency < 0.95 then
			return hit.Position
		end
		table.insert(exclude, hit.Instance)
	end
	return ray.Origin + ray.Direction * 120
end

function CompUI.UseItem()
	if not inMatch or not myItem then
		return
	end
	if os.clock() < itemReadyAt then
		return
	end
	remote:FireServer("Use", "Item", aimPoint())
end

local function hookTool(tool)
	if tool:GetAttribute("CompWeapon") and not tool:GetAttribute("Hooked") then
		tool:SetAttribute("Hooked", true)
		tool.Activated:Connect(function()
			remote:FireServer("Use", "Weapon", aimPoint())
		end)
	end
end

local function hookCharacter(char)
	for _, ch in ipairs(char:GetChildren()) do
		if ch:IsA("Tool") then
			hookTool(ch)
		end
	end
	char.ChildAdded:Connect(function(ch)
		if ch:IsA("Tool") then
			hookTool(ch)
		end
	end)
end

---------------------------------------------------------------------------
-- Mensajes del servidor
---------------------------------------------------------------------------
---------------------------------------------------------------------------
-- Apuntar, correr, animaciones y efectos
---------------------------------------------------------------------------
local function myHum()
	local ch = player.Character
	return ch and ch:FindFirstChildOfClass("Humanoid"), ch and ch:FindFirstChild("HumanoidRootPart")
end

local function stopAim()
	if not aiming then
		return
	end
	aiming = false
	remote:FireServer("Aim", false)
	local hum = myHum()
	if hum then
		hum.CameraOffset = Vector3.zero
		hum.AutoRotate = true
	end
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	if aimBtn then
		aimBtn.BackgroundColor3 = rgb(110, 60, 60)
	end
end

local function startAim()
	if aiming or not inMatch or matchPhase ~= "Fight" or not myWeapon or myWeapon.Kind == "Melee" then
		return
	end
	local hum = myHum()
	if not hum then
		return
	end
	aiming = true
	remote:FireServer("Aim", true)
	hum.CameraOffset = Vector3.new(1.8, 0.4, 0)
	hum.AutoRotate = false
	if aimBtn then
		aimBtn.BackgroundColor3 = rgb(220, 70, 70)
	end
end

local function setSprint(on)
	if sprintHeld == on then
		return
	end
	sprintHeld = on
	remote:FireServer("Sprint", on)
	if sprintBtn then
		sprintBtn.BackgroundColor3 = on and rgb(90, 200, 90) or rgb(70, 110, 70)
	end
end

-- Animación del brazo derecho (todos la ven: la hace cada cliente)
-- cada clave: { tiempo, giro X (levantar), giro Y, giro Z (barrer), adelante/atrás }
local ARM_KEYS = {
	Slash = { { 0.07, 55, 0, 40, 0 }, { 0.18, -25, 0, -60, -0.3 }, { 0.34, 0, 0, 0, 0 } },
	Thrust = { { 0.07, 5, 0, 0, 0.7 }, { 0.14, 0, 0, 0, -1.4 }, { 0.32, 0, 0, 0, 0 } },
	Slam = { { 0.13, 85, 0, 0, 0.3 }, { 0.25, -55, 0, 0, -0.4 }, { 0.45, 0, 0, 0, 0 } },
	Draw = { { 0.1, 6, 0, 0, 0.6 }, { 0.26, 6, 0, 0, 0.6 }, { 0.38, 0, 0, 0, 0 } },
	Cast = { { 0.09, 45, 0, 0, -0.3 }, { 0.26, 38, 0, 0, -0.3 }, { 0.42, 0, 0, 0, 0 } },
	Shoot = { { 0.04, 16, 0, 0, 0.45 }, { 0.16, 0, 0, 0, 0 } },
	Throw = { { 0.1, 85, 0, -20, 0.5 }, { 0.2, -30, 0, 10, -0.7 }, { 0.38, 0, 0, 0, 0 } },
}
local armBase = setmetatable({}, { __mode = "k" })
local armToken = setmetatable({}, { __mode = "k" })
local function playArm(model, style)
	local keys = ARM_KEYS[style]
	local arm = typeof(model) == "Instance" and model:FindFirstChild("RightUpperArm")
	local joint = arm and arm:FindFirstChild("RightShoulder")
	if not keys or not joint then
		return
	end
	-- Motor6D (articulación clásica) → se mueve C0
	-- AnimationConstraint (articulación nueva de Roblox) → se mueve el Attachment0 del hombro
	local motor
	if joint:IsA("Motor6D") then
		motor = { obj = joint, get = function() return joint.C0 end, set = function(cf) joint.C0 = cf end }
	elseif joint:IsA("AnimationConstraint") and joint.Attachment0 then
		local att = joint.Attachment0
		motor = { obj = att, get = function() return att.CFrame end, set = function(cf) att.CFrame = cf end }
	else
		return
	end
	local setC0 = motor.set
	motor = motor.obj
	armBase[motor] = armBase[motor] or (joint:IsA("Motor6D") and joint.C0 or joint.Attachment0.CFrame)
	local base = armBase[motor]
	local token = {}
	armToken[motor] = token
	local t0 = os.clock()
	local conn
	conn = RunService.RenderStepped:Connect(function()
		if armToken[motor] ~= token or not motor.Parent then
			conn:Disconnect()
			return
		end
		local t = os.clock() - t0
		local a, b = { 0, 0, 0, 0, 0 }, nil
		for _, k in ipairs(keys) do
			if t <= k[1] then
				b = k
				break
			end
			a = k
		end
		if not b then
			setC0(base)
			armToken[motor] = nil
			conn:Disconnect()
			return
		end
		local span = b[1] - a[1]
		local u = span > 0 and math.clamp((t - a[1]) / span, 0, 1) or 1
		u = u * u * (3 - 2 * u)
		local function lerp(i)
			return a[i] + (b[i] - a[i]) * u
		end
		setC0(CFrame.new(0, 0, lerp(5)) * base * CFrame.Angles(math.rad(lerp(2)), math.rad(lerp(3)), math.rad(lerp(4))))
	end)
end

local function fxPart(props, life)
	floatFolder = floatFolder or new("Folder", { Name = "CompFloats", Parent = workspace })
	props.Anchored = true
	props.CanCollide = false
	props.CanQuery = false
	props.CanTouch = false
	props.CastShadow = false
	props.Parent = floatFolder
	local p = new("Part", props)
	task.delay(life or 0.5, function()
		p:Destroy()
	end)
	return p
end

local function fade(p, time, extra)
	local goal = { Transparency = 1 }
	for k, v in pairs(extra or {}) do
		goal[k] = v
	end
	TweenService:Create(p, TweenInfo.new(time, Enum.EasingStyle.Quad), goal):Play()
end

local FX = {}
function FX.Slash(cf, range, color)
	-- arco brillante delante del que ataca
	local r = math.max(range * 0.7, 4)
	for i = -3, 3 do
		local a = math.rad(i * 18)
		local seg = 2 * r * math.sin(math.rad(9)) + 0.25
		local p = fxPart({ Size = Vector3.new(0.18, 0.35, seg), Color = color or Color3.new(1, 1, 1), Material = Enum.Material.Neon, Transparency = 0.15,
			CFrame = cf * CFrame.new(0, 0.6 - i * 0.12, 0) * CFrame.Angles(0, a, 0) * CFrame.new(0, 0, -r) * CFrame.Angles(0, math.pi / 2, 0) }, 0.35)
		fade(p, 0.25 + math.abs(i) * 0.01, { Size = Vector3.new(0.05, 0.1, seg) })
	end
end
function FX.Thrust(from, dir, range, color)
	local mid = from + dir * (range / 2) + Vector3.new(0, 0.6, 0)
	local p = fxPart({ Size = Vector3.new(0.35, 0.35, range), CFrame = CFrame.lookAt(mid, mid + dir), Color = color or Color3.new(1, 1, 1),
		Material = Enum.Material.Neon, Transparency = 0.2 }, 0.35)
	fade(p, 0.25, { Size = Vector3.new(0.05, 0.05, range * 1.2) })
end
function FX.Muzzle(pos, color)
	local p = fxPart({ Shape = Enum.PartType.Ball, Size = Vector3.one * 1.4, Position = pos, Color = color or Color3.new(1, 1, 1),
		Material = Enum.Material.Neon, Transparency = 0.1 }, 0.2)
	new("PointLight", { Color = color or Color3.new(1, 1, 1), Range = 10, Brightness = 3, Parent = p })
	fade(p, 0.12, { Size = Vector3.one * 2.4 })
end
function FX.Flash(model)
	local h = typeof(model) == "Instance" and model:FindFirstChild("CompHighlight")
	if h then
		h.FillColor = Color3.new(1, 1, 1)
		h.FillTransparency = 0.15
		task.delay(0.08, function()
			if h.Parent then
				h.FillColor = h.OutlineColor
				TweenService:Create(h, TweenInfo.new(0.2), { FillTransparency = 0.85 }):Play()
			end
		end)
	end
end
function FX.Heal(model)
	local root = typeof(model) == "Instance" and model:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	local att = new("Attachment", { Parent = root })
	local e = new("ParticleEmitter", { Texture = "rbxasset://textures/particles/sparkles_main.dds", Color = ColorSequence.new(rgb(110, 255, 140)),
		Rate = 0, Lifetime = NumberRange.new(0.6, 1), Speed = NumberRange.new(3, 6), SpreadAngle = Vector2.new(40, 40), Size = NumberSequence.new(0.6, 0),
		LightEmission = 1, EmissionDirection = Enum.NormalId.Top, Parent = att })
	e:Emit(16)
	task.delay(1.2, function()
		att:Destroy()
	end)
end
function FX.Pad(pos)
	local p = fxPart({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, 4, 4), CFrame = CFrame.new(pos + Vector3.new(0, 1, 0)) * CFrame.Angles(0, 0, math.pi / 2),
		Color = rgb(255, 240, 150), Material = Enum.Material.Neon, Transparency = 0.2 }, 0.5)
	fade(p, 0.4, { Size = Vector3.new(0.2, 12, 12) })
	Effects.Play("Unlock", 1.3, 0.6)
end
function FX.Dash(model)
	local root = typeof(model) == "Instance" and model:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	for k = 0, 4 do
		local p = fxPart({ Size = Vector3.new(0.15, 0.15, 6), CFrame = root.CFrame * CFrame.new((k - 2) * 0.6, (k % 3 - 1) * 0.8, 3), Color = Color3.new(1, 1, 1),
			Material = Enum.Material.Neon, Transparency = 0.3 }, 0.35)
		fade(p, 0.3)
	end
end

local function setMode()
	compBtn.Visible = not inLobby and not inMatch
	lobbyBar.Visible = inLobby and not inMatch
	hud.Visible = inMatch
	if not inMatch then
		stopAim()
		if sprintHeld then
			setSprint(false)
		end
		matchPhase = ""
	end
end

function CompUI.Handle(kind, ...)
	if kind == "CompLobby" then
		inLobby = ...
		if inLobby then
			inMatch = false
			myItem = nil
			queueLabel.Text = "Párate en un círculo: 1v1, 2v2, 3v3 o 4v4"
		end
		setMode()
	elseif kind == "CompQueue" then
		queueLabel.Text = (select(1, ...)):gsub("\n", " · ")
	elseif kind == "CompPick" then
		inMatch, inLobby = true, false
		setMode()
		itemBtn.Visible = false -- se muestra cuando llega el objeto elegido
		openPick(...)
		Effects.Play("Unlock")
		big("⚔️ ¡PARTIDA ENCONTRADA!", rgb(255, 215, 60), 1.8)
	elseif kind == "CompAnim" then
		local model, style = ...
		playArm(model, style)
	elseif kind == "CompFx" then
		local fxKind = ...
		local fn = FX[fxKind]
		if fn then
			fn(select(2, ...))
		end
	elseif kind == "CompLoadout" then
		local weaponId, itemId = ...
		myWeapon = Config.CompWeaponById[weaponId]
		myItem = Config.CompItemById[itemId]
		itemIcon.Text = myItem and myItem.Icon or "?"
		itemBtn.Visible = true
		itemReadyAt, itemCooldown = 0, myItem and myItem.Cooldown or 1
		if pickFrame then
			pickFrame:Destroy()
			pickFrame = nil
		end
	elseif kind == "CompState" then
		local st = ...
		matchPhase = st and st.Phase or matchPhase
		if matchPhase ~= "Fight" then
			stopAim()
		end
		renderState(...)
	elseif kind == "CompRound" then
		local round = ...
		big("RONDA " .. round, Color3.new(1, 1, 1), 2.2)
		Effects.Play("HatchShake")
		-- cámara detrás del personaje, mirando hacia la arena (no dentro de la pared)
		task.delay(0.25, function()
			local ch = player.Character
			local r = ch and ch:FindFirstChild("HumanoidRootPart")
			local cam = workspace.CurrentCamera
			if r and cam then
				local look = r.CFrame.LookVector
				cam.CFrame = CFrame.lookAt(r.Position - look * 4 + Vector3.new(0, 4, 0), r.Position + look * 20)
			end
		end)
	elseif kind == "CompFight" then
		matchPhase = "Fight"
		big("⚔️ ¡PELEA!", rgb(255, 120, 80), 1.2)
		Effects.Play("Unlock")
	elseif kind == "CompRoundEnd" then
		matchPhase = "RoundEnd"
		local winner = ...
		local myTeam = player:GetAttribute("CompTeam")
		if winner then
			big((winner == myTeam and "✅ ¡Ronda ganada! " or "❌ Ronda perdida ") .. C.TeamNames[winner], C.TeamColors[winner], 3)
			Effects.Play(winner == myTeam and "Rare" or "Upgrade", winner == myTeam and 1 or 0.7)
		else
			big("🤝 Ronda empatada", Color3.new(1, 1, 1), 3)
		end
	elseif kind == "CompOut" then
		stopAim()
		local by = ...
		big(by and ("☠️ " .. by .. " te sacó") or "☠️ Quedaste fuera", rgb(255, 120, 120), 2.2)
		task.delay(2.3, function()
			-- solo si la ronda sigue (si ya terminó, taparía la pantalla final)
			if inMatch and matchPhase == "Fight" then
				Effects.Toast("👀 Mira la ronda desde el balcón", "info")
			end
		end)
	elseif kind == "CompFeed" then
		addFeed(...)
	elseif kind == "CompFloat" then
		floatText(...)
	elseif kind == "CompCooldown" then
		local slot, cd = ...
		if slot == "Item" then
			itemReadyAt = os.clock() + cd
			itemCooldown = math.max(cd, 0.01)
		end
	elseif kind == "CompEnd" then
		matchPhase = "End"
		showEnd(...)
		myItem = nil
	end
end

function CompUI.Init(client, effects)
	Client, Effects = client, effects
	remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Comp")
	build()
	setMode()
	if player.Character then
		hookCharacter(player.Character)
	end
	player.CharacterAdded:Connect(hookCharacter)
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.Q then
			CompUI.UseItem()
		elseif inMatch and (input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.RightShift) then
			setSprint(true)
		elseif inMatch and input.UserInputType == Enum.UserInputType.MouseButton2 then
			startAim()
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.RightShift then
			setSprint(false)
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
			stopAim()
		end
	end)
	sprintBtn.MouseButton1Click:Connect(function()
		setSprint(not sprintHeld)
	end)
	aimBtn.MouseButton1Click:Connect(function()
		if aiming then
			stopAim()
		else
			startAim()
		end
	end)
	baseFov = workspace.CurrentCamera.FieldOfView
	-- apuntar: mouse al centro y el personaje mira hacia donde mira la cámara
	RunService:BindToRenderStep("CompApuntar", Enum.RenderPriority.Camera.Value + 1, function(dt)
		local cam = workspace.CurrentCamera
		local hum, root = myHum()
		local fighting = inMatch and matchPhase == "Fight"
		-- energía (misma cuenta que el servidor, solo para la barra)
		if inMatch and hum then
			local moving = hum.MoveDirection.Magnitude > 0.1
			if stamina <= 0 then
				tired = true
			elseif stamina >= 30 then
				tired = false
			end
			local running = sprintHeld and not aiming and moving and not tired and fighting
			if running then
				stamina = math.max(0, stamina - C.StaminaDrain * dt)
				staminaAt = os.clock()
			elseif os.clock() - staminaAt > C.StaminaDelay then
				stamina = math.min(100, stamina + C.StaminaRegen * dt)
			end
			if not fighting then
				stamina = 100
			end
			staminaFill.Size = UDim2.fromScale(stamina / 100, 1)
			staminaFill.BackgroundColor3 = tired and rgb(255, 110, 90) or rgb(255, 220, 80)
			local goalFov = aiming and 50 or (running and baseFov + 8 or baseFov)
			cam.FieldOfView += (goalFov - cam.FieldOfView) * math.min(1, dt * 12)
		elseif math.abs(cam.FieldOfView - baseFov) > 0.05 and not inMatch then
			cam.FieldOfView += (baseFov - cam.FieldOfView) * math.min(1, dt * 12)
		end
		if aiming and root then
			UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
			local look = cam.CFrame.LookVector
			local fl = Vector3.new(look.X, 0, look.Z)
			if fl.Magnitude > 0.01 then
				root.CFrame = CFrame.lookAt(root.Position, root.Position + fl)
			end
		end
		-- mira
		local touch = UserInputService.TouchEnabled and not UserInputService.MouseEnabled
		local showMira = fighting and not pickFrame and (aiming or not touch)
		mira.Visible = showMira
		if showMira then
			if aiming then
				local vp = cam.ViewportSize
				mira.Position = UDim2.fromOffset(vp.X / 2, vp.Y / 2)
			else
				local loc = UserInputService:GetMouseLocation()
				mira.Position = UDim2.fromOffset(loc.X, loc.Y)
			end
			local col = aiming and rgb(255, 80, 80) or Color3.new(1, 1, 1)
			for _, r in ipairs(mira:GetChildren()) do
				if r:IsA("Frame") then
					r.BackgroundColor3 = col
				end
			end
			mira.Size = aiming and UDim2.fromOffset(24, 24) or UDim2.fromOffset(34, 34)
		end
		local wantHidden = showMira and not touch
		if wantHidden ~= mouseHidden then
			mouseHidden = wantHidden
			UserInputService.MouseIconEnabled = not wantHidden
		end
		if hud.Visible then
			sprintBtn.Visible = touch
			aimBtn.Visible = touch and myWeapon ~= nil and myWeapon.Kind ~= "Melee"
			hintLabel.Visible = not touch
		end
	end)
	-- recarga del objeto
	RunService.RenderStepped:Connect(function()
		if not inMatch then
			return
		end
		local left = itemReadyAt - os.clock()
		if left > 0 then
			itemCd.Size = UDim2.fromScale(1, math.clamp(left / itemCooldown, 0, 1))
			itemCdText.Text = tostring(math.ceil(left))
		else
			itemCd.Size = UDim2.fromScale(1, 0)
			itemCdText.Text = ""
		end
	end)
	-- si el servidor nos saca del modo (p. ej. reaparecer), el atributo lo dice
	player:GetAttributeChangedSignal("CompState"):Connect(function()
		local st = player:GetAttribute("CompState")
		inLobby = st == "Lobby"
		inMatch = st == "Match"
		setMode()
	end)
end

return CompUI
