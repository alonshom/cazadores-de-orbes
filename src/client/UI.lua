--[[
	UI — HUD + paneles, todo creado por código (no necesitas diseñar nada
	en Studio). Botones grandes para móvil, contador de monedas animado,
	barra de mochila, insignia "!" cuando hay regalos por reclamar.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Util = require(ReplicatedStorage.Shared.Util)
local PetVisuals = require(script.Parent.PetVisuals)

local player = Players.LocalPlayer
local UI = {}
local Client, Effects, new, tween

local gui, uiScale
local hud = {}
local panel, panelTitle, panelContent
local current -- { name, sig, render, eggId }
local liveLabels = {}
local shownCoins = 0
local autoHatch = false

local FONT = Enum.Font.FredokaOne
local GREEN = Color3.fromRGB(70, 200, 90)
local GRAY = Color3.fromRGB(120, 120, 135)
local BLUE = Color3.fromRGB(70, 130, 255)
local GOLD = Color3.fromRGB(255, 190, 40)
local DARK = Color3.fromRGB(34, 38, 54)
local INK = Color3.fromRGB(22, 22, 32) -- color de los bordes gruesos
local ROBUX = utf8.char(0xE002) -- ícono de Robux de Roblox
local ORANGE = Color3.fromRGB(255, 160, 40)
local RED = Color3.fromRGB(235, 60, 60)

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------
local function corner(r)
	return new("UICorner", { CornerRadius = UDim.new(0, r or 12) })
end

local function stroke(th)
	return new("UIStroke", { Thickness = th or 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Color = INK, Transparency = 0,
		LineJoinMode = Enum.LineJoinMode.Round })
end

-- degradado vertical: claro arriba, más oscuro abajo (look de botón de juguete)
local function shade(darkness)
	return new("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.new(1, 1, 1):Lerp(Color3.new(0, 0, 0), darkness or 0.28)) })
end

-- brillo blanco en la mitad de arriba
local function shine(parent, radius)
	return new("Frame", { Size = UDim2.new(1, -8, 0.42, 0), Position = UDim2.fromOffset(4, 3), BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.86, BorderSizePixel = 0, ZIndex = parent.ZIndex, Parent = parent }, { corner((radius or 12) - 3) })
end

-- texto grueso con borde negro (opcional: Gradient = ColorSequence para letras con degradado)
local function text(props)
	props.BackgroundTransparency = props.BackgroundTransparency or 1
	props.Font = FONT
	props.TextScaled = true
	props.TextColor3 = props.TextColor3 or Color3.new(1, 1, 1)
	local gradient = props.Gradient
	props.Gradient = nil
	local th = props.StrokeThickness or 2.2
	props.StrokeThickness = nil
	local label = new("TextLabel", props, { new("UIStroke", { Thickness = th, Color = INK, LineJoinMode = Enum.LineJoinMode.Round }) })
	if gradient then
		new("UIGradient", { Rotation = 90, Color = gradient, Parent = label })
	end
	return label
end

local function button(props, onClick)
	local b = new("TextButton", {
		Size = props.Size, Position = props.Position, AnchorPoint = props.AnchorPoint, LayoutOrder = props.LayoutOrder,
		BackgroundColor3 = props.Color or GREEN, Text = props.Text or "", Font = FONT, TextScaled = true,
		TextColor3 = Color3.new(1, 1, 1), AutoButtonColor = false, Parent = props.Parent,
	}, { corner(props.Radius or 12), stroke(3), shade(),
		new("UIStroke", { Thickness = 2, Color = INK, LineJoinMode = Enum.LineJoinMode.Round, ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual }),
		new("UIPadding", { PaddingTop = UDim.new(0, 5), PaddingBottom = UDim.new(0, 5), PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }) })
	shine(b, props.Radius or 12)
	local scale = new("UIScale", { Parent = b })
	b.MouseButton1Down:Connect(function()
		tween(scale, 0.08, { Scale = 0.92 })
	end)
	b.MouseButton1Up:Connect(function()
		tween(scale, 0.15, { Scale = 1 }, Enum.EasingStyle.Back)
	end)
	b.MouseLeave:Connect(function()
		tween(scale, 0.15, { Scale = 1 })
	end)
	b.Activated:Connect(function()
		Effects.Play("Click")
		if onClick then
			onClick()
		end
	end)
	return b
end

local function action(name, ...)
	return Client.Action(name, ...)
end

local function promptPass(key)
	local pass = Config.GamePasses[key]
	if pass.Id == 0 then
		Effects.Toast("Configura el ID del pase '" .. key .. "' en Config.lua", "warn")
		return
	end
	MarketplaceService:PromptGamePassPurchase(player, pass.Id)
end

local function promptProduct(product)
	if product.Id == 0 then
		Effects.Toast("Configura el ID del producto '" .. product.Key .. "' en Config.lua", "warn")
		return
	end
	MarketplaceService:PromptProductPurchase(player, product.Id)
end

local function owns(state, key)
	return state.Passes and state.Passes[key] == true
end

local function sessionTime(state)
	return state.SessionTime + (os.clock() - Client.StateTime)
end

local function dailyReadyIn(state)
	return math.max(0, state.DailyReadyIn - (os.clock() - Client.StateTime))
end

local function giftsReady(state)
	local n = 0
	if dailyReadyIn(state) <= 0 then
		n += 1
	end
	local t = sessionTime(state)
	for i, gift in ipairs(Config.PlaytimeGifts) do
		if not state.PlaytimeClaimed[i] and t >= gift.Minutes * 60 then
			n += 1
		end
	end
	return n
end

---------------------------------------------------------------------------
-- HUD
---------------------------------------------------------------------------
local function pill(order, icon, color)
	-- cápsula oscura semitransparente: los números se leen sobre cualquier fondo
	local frame = new("Frame", {
		Size = UDim2.fromOffset(222, 40), BackgroundColor3 = DARK, BackgroundTransparency = 0.45,
		LayoutOrder = order, Parent = hud.stats,
	}, { corner(20), stroke(2.5) })
	new("UIScale", { Parent = frame })
	text({ Size = UDim2.fromOffset(48, 48), Position = UDim2.fromOffset(-8, -4), Text = icon, StrokeThickness = 0, ZIndex = 3, Parent = frame })
	local label = text({ Size = UDim2.new(1, -54, 0.86, 0), Position = UDim2.new(0, 46, 0.07, 0), Text = "0", StrokeThickness = 3, ZIndex = 2,
		TextColor3 = color:Lerp(Color3.new(1, 1, 1), 0.35), Gradient = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(215, 215, 215)),
		TextXAlignment = Enum.TextXAlignment.Left, Parent = frame })
	return frame, label
end

local function buildHud()
	hud.stats = new("Frame", { Size = UDim2.fromOffset(222, 270), Position = UDim2.fromOffset(12, 10), BackgroundTransparency = 1, Parent = gui },
		{ new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }) })

	hud.coinPill, hud.coins = pill(1, "💰", GOLD)
	Effects.CoinTarget = hud.coinPill

	hud.starPill, hud.stars = pill(2, "⭐", Color3.fromRGB(255, 225, 90))
	Effects.StarTarget = hud.starPill
	hud.bagPill, hud.bag = pill(3, "🎒", BLUE)
	hud.bagFill = new("Frame", { Size = UDim2.new(0, 0, 1, -8), Position = UDim2.new(0, 40, 0, 4), ZIndex = 1,
		BackgroundColor3 = Color3.fromRGB(70, 170, 255), BackgroundTransparency = 0.2, BorderSizePixel = 0, Parent = hud.bagPill },
		{ corner(14), shade(0.3) })
	Effects.BagTarget = hud.bagPill

	hud.multPill, hud.mult = pill(4, "🔮", Color3.fromRGB(200, 100, 255))
	hud.rebirthPill, hud.rebirth = pill(5, "♻️", Color3.fromRGB(255, 120, 80))
	-- barra de vida
	hud.hpPill, hud.hp = pill(0, "❤️", Color3.fromRGB(230, 60, 70))
	hud.hpFill = new("Frame", { Size = UDim2.new(0, 0, 1, -8), Position = UDim2.new(0, 44, 0, 4), ZIndex = 0,
		BackgroundColor3 = Color3.fromRGB(220, 50, 60), BackgroundTransparency = 0.25, BorderSizePixel = 0, Parent = hud.hpPill }, { corner(14) })
	hud.hp.ZIndex = 2
	hud.boost = text({ Size = UDim2.fromOffset(260, 30), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 6),
		Text = "", Visible = false, TextColor3 = Color3.fromRGB(255, 230, 80), Parent = gui })

	-- botones del menú: cuadrícula de 3 columnas justo bajo las estadísticas
	-- (compacta: cabe completa en celulares y no tapa el joystick)
	local side = new("Frame", { Size = UDim2.fromOffset(222, 246), Position = UDim2.fromOffset(12, 292), -- 3x3 botones
		BackgroundTransparency = 1, Parent = gui },
		{ new("UIGridLayout", { CellSize = UDim2.fromOffset(70, 70), CellPadding = UDim2.fromOffset(6, 14),
			SortOrder = Enum.SortOrder.LayoutOrder }) })
	local defs = {
		{ "Shop", "🚀", "Mejoras", Color3.fromRGB(70, 200, 90) },
		{ "Weapons", "⚔️", "Armas", Color3.fromRGB(230, 70, 70) },
		{ "Pets", "🐾", "Mascotas", Color3.fromRGB(255, 150, 60) },
		{ "Rebirth", "♻️", "Renacer", Color3.fromRGB(200, 100, 255) },
		{ "Gifts", "🎁", "Regalos", Color3.fromRGB(255, 80, 120) },
		{ "Index", "📖", "Índice", Color3.fromRGB(60, 190, 200) },
		{ "Quests", "📋", "Misiones", Color3.fromRGB(240, 170, 40) },
		{ "Team", "🤝", "Equipo", Color3.fromRGB(80, 200, 160) },
		{ "Passes", "🎟️", "Pases", Color3.fromRGB(70, 170, 255) },
	}
	for i, d in ipairs(defs) do
		local b = button({ Size = UDim2.fromOffset(70, 70), Color = d[4], LayoutOrder = i, Radius = 16, Parent = side }, function()
			UI.Open(d[1])
		end)
		text({ Size = UDim2.new(1, -4, 0.66, 0), Position = UDim2.fromOffset(2, -2), Text = d[2], StrokeThickness = 0, Parent = b })
		-- nombre grueso que sobresale por abajo (como en los simuladores populares)
		text({ Size = UDim2.new(1.25, 0, 0.36, 0), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.7, 0), Text = d[3],
			StrokeThickness = 2.6, ZIndex = 3, Gradient = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(255, 235, 170)), Parent = b })
		if d[1] == "Gifts" or d[1] == "Quests" or d[1] == "Team" then
			local badge = new("Frame", { Size = UDim2.fromOffset(26, 26), Position = UDim2.new(1, -16, 0, -8),
				BackgroundColor3 = Color3.fromRGB(255, 50, 50), Visible = false, Parent = b }, { corner(13), stroke(2) })
			hud.badges = hud.badges or {}
			hud.badges[d[1]] = { frame = badge, label = text({ Size = UDim2.fromScale(1, 1), Text = "!", Parent = badge }) }
			if d[1] == "Gifts" then
				hud.giftBadge, hud.giftBadgeText = badge, hud.badges.Gifts.label
			end
		end
	end

	-- indicador de zona segura / combate
	hud.status = text({ Size = UDim2.fromOffset(300, 34), AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -94),
		Text = "", Visible = false, Parent = gui })

	-- botón "vender" a la derecha (lejos de la barra de objetos)
	hud.sell = button({ Size = UDim2.fromOffset(170, 64), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -16, 0.42, 0),
		Color = Color3.fromRGB(60, 200, 90), Text = "💰 VENDER", Radius = 16, Parent = gui }, function()
		if os.clock() < hud.sellReadyAt then
			return
		end
		local res = action("GoSell")
		if res and res.ok then
			hud.sellReadyAt = os.clock() + Config.PvP.GoSellCooldown
		end
	end)
	hud.sellReadyAt = 0

	-- botón para silenciar/activar la música (bajo VENDER)
	local musicOn = true
	local musicBtn
	musicBtn = button({ Size = UDim2.fromOffset(60, 50), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -16, 0.42, 44),
		Color = Color3.fromRGB(150, 90, 255), Text = "🎵", Radius = 14, Parent = gui }, function()
		musicOn = not musicOn
		musicBtn.Text = musicOn and "🎵" or "🔇"
		musicBtn.BackgroundColor3 = musicOn and Color3.fromRGB(150, 90, 255) or GRAY
		if Effects.SetMusicOn then
			Effects.SetMusicOn(musicOn)
		end
	end)

	-- botón "comprar isla" (aparece al acercarte a la puerta de la siguiente isla)
	hud.zoneBuy = button({ Size = UDim2.fromOffset(320, 74), AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -150),
		Color = GOLD, Text = "", Radius = 18, Parent = gui }, function()
		if hud.zoneBuyIndex then
			action("BuyZone", hud.zoneBuyIndex)
		end
	end)
	hud.zoneBuy.Visible = false
end

---------------------------------------------------------------------------
-- Panel genérico
---------------------------------------------------------------------------
local function buildPanel()
	panel = new("Frame", { Size = UDim2.fromOffset(600, 420), AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, -30), BackgroundColor3 = DARK, Visible = false, Parent = gui },
		{ corner(18), stroke(4) })
	new("UIScale", { Parent = panel })
	-- cabecera naranja con degradado
	local header = new("Frame", { Size = UDim2.new(1, 0, 0, 60), BackgroundColor3 = ORANGE, BorderSizePixel = 0, Parent = panel },
		{ corner(18), new("UIGradient", { Rotation = 0, Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 150, 30)), ColorSequenceKeypoint.new(0.6, Color3.fromRGB(255, 190, 50)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 140, 40)) }) }) })
	new("Frame", { Size = UDim2.new(1, 0, 0, 18), Position = UDim2.new(0, 0, 1, -18), BackgroundColor3 = ORANGE, BorderSizePixel = 0, Parent = header },
		{ new("UIGradient", { Rotation = 0, Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 150, 30)), ColorSequenceKeypoint.new(0.6, Color3.fromRGB(255, 190, 50)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 140, 40)) }) }) })
	new("Frame", { Size = UDim2.new(1, 0, 0, 4), Position = UDim2.new(0, 0, 1, 0), BackgroundColor3 = INK, BorderSizePixel = 0, Parent = header })
	panelTitle = text({ Size = UDim2.new(1, -90, 0, 44), Position = UDim2.fromOffset(18, 8), StrokeThickness = 3,
		TextXAlignment = Enum.TextXAlignment.Left, Text = "", ZIndex = 2, Parent = panel })
	button({ Size = UDim2.fromOffset(50, 50), Position = UDim2.new(1, -58, 0, 5), Color = RED, Radius = 12,
		Text = "✖", Parent = panel }, function()
		UI.Close()
	end)
	panelContent = new("ScrollingFrame", { Size = UDim2.new(1, -24, 1, -80), Position = UDim2.fromOffset(12, 72),
		BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 8, CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y, Parent = panel })
end

local function clearContent()
	liveLabels = {}
	for _, child in ipairs(panelContent:GetChildren()) do
		child:Destroy()
	end
end

local function listLayout(padding)
	new("UIListLayout", { Padding = UDim.new(0, padding or 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = panelContent })
end

local function row(order, height, color)
	return new("Frame", { Size = UDim2.new(1, -10, 0, height or 64), BackgroundColor3 = color or Color3.fromRGB(58, 64, 92),
		LayoutOrder = order, Parent = panelContent }, { corner(14), stroke(2.5), shade(0.35) })
end

local function section(order, title)
	local holder = new("Frame", { Size = UDim2.new(1, -10, 0, 40), BackgroundTransparency = 1, LayoutOrder = order, Parent = panelContent })
	new("Frame", { Size = UDim2.new(1, 0, 0, 3), Position = UDim2.fromScale(0, 0.5), AnchorPoint = Vector2.new(0, 0.5),
		BackgroundColor3 = Color3.fromRGB(80, 86, 115), BorderSizePixel = 0, Parent = holder })
	local pillF = new("Frame", { Size = UDim2.new(0.62, 0, 1, -4), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		BackgroundColor3 = Color3.fromRGB(44, 48, 70), Parent = holder }, { corner(18), stroke(2.5) })
	text({ Size = UDim2.new(1, -16, 0.8, 0), Position = UDim2.new(0, 8, 0.1, 0), Text = title, Parent = pillF })
end

---------------------------------------------------------------------------
-- Panel: Tienda
---------------------------------------------------------------------------
local Panels = {}

Panels.Shop = {
	title = "🚀 Mejoras: mochila, velocidad, imán y vida",
	sig = function(s)
		local parts = {}
		for key, up in pairs(Config.Upgrades) do
			local lvl = s.Upgrades[key]
			table.insert(parts, key .. lvl .. tostring(lvl < up.Max and s.Coins >= Config.UpgradeCost(key, lvl)))
		end
		table.sort(parts)
		-- (la isla y los renacimientos cambian los precios)
		return table.concat(parts) .. tostring(s.RandomRestricted) .. ":" .. s.Zone .. ":" .. s.Rebirths
	end,
	render = function(s)
		listLayout()
		local keys = {}
		for key in pairs(Config.Upgrades) do
			table.insert(keys, key)
		end
		table.sort(keys, function(a, b)
			return Config.Upgrades[a].Order < Config.Upgrades[b].Order
		end)
		for i, key in ipairs(keys) do
			local up = Config.Upgrades[key]
			local lvl = s.Upgrades[key]
			local r = row(i, 70)
			text({ Size = UDim2.fromOffset(56, 56), Position = UDim2.fromOffset(8, 7), Text = up.Icon, Parent = r })
			text({ Size = UDim2.new(0.5, -70, 0, 30), Position = UDim2.fromOffset(70, 6), Text = up.Name .. "  (Nv. " .. lvl .. ")",
				TextXAlignment = Enum.TextXAlignment.Left, Parent = r })
			local cur = up.Value(lvl)
			local nextText = lvl < up.Max and (Util.Format(cur) .. " → " .. Util.Format(up.Value(lvl + 1)) .. up.Unit) or "MÁXIMO"
			text({ Size = UDim2.new(0.5, -70, 0, 24), Position = UDim2.fromOffset(70, 38), Text = nextText,
				TextColor3 = Color3.fromRGB(150, 255, 170), TextXAlignment = Enum.TextXAlignment.Left, Parent = r })
			if lvl < up.Max then
				local cost = Config.UpgradeCost(key, lvl)
				button({ Size = UDim2.fromOffset(170, 50), Position = UDim2.new(1, -180, 0, 10),
					Color = s.Coins >= cost and GREEN or GRAY, Text = "💰 " .. Util.Format(cost), Parent = r }, function()
					action("Upgrade", key)
				end)
			end
		end
		if not s.RandomRestricted then
			section(10, "💰 Monedas, ⭐ estrellas y 🎨 skins exclusivas")
			-- tarjetas en cuadrícula con etiqueta de valor (como las tiendas de los simuladores)
			local grid = new("Frame", { Size = UDim2.new(1, -10, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
				LayoutOrder = 11, Parent = panelContent }, {
				new("UIGridLayout", { CellSize = UDim2.new(0.25, -9, 0, 176), CellPadding = UDim2.fromOffset(10, 14),
					HorizontalAlignment = Enum.HorizontalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }),
				new("UIPadding", { PaddingTop = UDim.new(0, 10) }),
			})
			local TAGS = { nil, { "Buen valor", Color3.fromRGB(60, 150, 255) }, { "Gran valor", ORANGE }, { "Mayor valor", Color3.fromRGB(235, 60, 150) } }
			local n = 0
			for _, product in ipairs(Config.DevProducts) do
				if product.Slots or product.Teleport then
					continue -- las casillas se compran en el panel de Mascotas (y los viajes en la plataforma)
				end
				n += 1
				local special = product.Stars or product.Skin or product.WeaponSkin
				local card = new("Frame", { BackgroundColor3 = special and Color3.fromRGB(150, 90, 230) or Color3.fromRGB(70, 200, 90), LayoutOrder = n, Parent = grid },
					{ corner(16), stroke(3), shade(0.35) })
				-- rayos de fondo
				new("Frame", { Size = UDim2.fromScale(0.9, 0.62), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.04),
					BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.75, Parent = card }, {
					new("UICorner", { CornerRadius = UDim.new(1, 0) }),
					new("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) }) }),
				})
				text({ Size = UDim2.fromScale(0.62, 0.42), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.12),
					Text = product.Icon, StrokeThickness = 0, Parent = card })
				local amount = product.Coins and ("💰 +" .. Util.Format(Config.ScaleReward({ Zone = s.Zone, Rebirths = s.Rebirths }, product.Coins)))
					or product.Stars and ("⭐ +" .. product.Stars)
					or product.Skin and (Config.Skins[product.Skin].Name .. " (" .. Config.Rarities[Config.Skins[product.Skin].Rarity].Name .. ")")
					or product.WeaponSkin and ("⚔️ " .. Config.WeaponSkinById[product.WeaponSkin].Name)
					or product.Name
				local tagPill = new("Frame", { Size = UDim2.new(0.9, 0, 0, 26), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.56),
					BackgroundColor3 = Color3.fromRGB(30, 80, 40), BackgroundTransparency = 0.25, Parent = card }, { corner(13) })
				text({ Size = UDim2.new(1, -10, 0.86, 0), Position = UDim2.new(0, 5, 0.07, 0), Text = amount, Parent = tagPill })
				button({ Size = UDim2.new(0.9, 0, 0, 38), AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -8),
					Color = Color3.fromRGB(90, 220, 60), Text = ROBUX .. " " .. product.Robux, Parent = card }, function()
					promptProduct(product)
				end)
				local tag = TAGS[n]
				if tag then
					local badge = new("Frame", { Size = UDim2.new(0.92, 0, 0, 28), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0),
						BackgroundColor3 = tag[2], ZIndex = 3, Parent = card }, { corner(14), stroke(2.5), shade(0.25) })
					text({ Size = UDim2.new(1, -8, 0.8, 0), Position = UDim2.new(0, 4, 0.1, 0), Text = tag[1], ZIndex = 4, Parent = badge })
				end
			end
		end
	end,
}

---------------------------------------------------------------------------
-- Panel: Armas (PvP)
---------------------------------------------------------------------------
local weaponTab = "Weapons" -- "Weapons" o "Skins"
Panels.Weapons = {
	title = "⚔️ Armas — ¡roba los orbes de otros jugadores!",
	sig = function(s)
		local parts = { s.Weapon, weaponTab, tostring(s.WeaponSkin), tostring(s.Stars), tostring(s.Zone) }
		for _, w in ipairs(Config.Weapons) do
			table.insert(parts, tostring(s.Weapons[w.Id]) .. tostring(s.Coins >= w.Price))
		end
		for id in pairs(s.WeaponSkins or {}) do
			table.insert(parts, id)
		end
		return table.concat(parts, "|")
	end,
	render = function(s)
		listLayout(8)
		-- pestañas
		local tabs = row(0, 54, Color3.fromRGB(45, 45, 70))
		for k, t in ipairs({ { "Weapons", "⚔️ Armas" }, { "Skins", "🎨 Skins de arma" } }) do
			button({ Size = UDim2.new(0.5, -9, 0, 42), Position = UDim2.new((k - 1) * 0.5, 6, 0, 6),
				Color = weaponTab == t[1] and GOLD or GRAY, Text = t[2], Parent = tabs }, function()
				weaponTab = t[1]
				UI.Refresh(true)
			end)
		end
		if weaponTab == "Skins" then
			local current = s.WeaponSkin ~= "" and Config.WeaponSkinById[s.WeaponSkin]
			text({ Size = UDim2.new(1, -10, 0, 40), LayoutOrder = 1, TextColor3 = Color3.fromRGB(230, 230, 240), TextWrapped = true,
				Text = "La skin pinta TODAS tus armas. Se compran una vez con ⭐ (tienes " .. (s.Stars or 0) .. ")."
					.. (current and ("  Puesta: " .. current.Icon .. " " .. current.Name) or ""), Parent = panelContent })
			local r0 = row(2, 54)
			text({ Size = UDim2.new(1, -200, 1, 0), Position = UDim2.fromOffset(14, 0), TextXAlignment = Enum.TextXAlignment.Left,
				Text = "⚪ Sin skin (colores originales)", Parent = r0 })
			button({ Size = UDim2.fromOffset(170, 42), Position = UDim2.new(1, -180, 0, 6), Color = current and BLUE or GRAY,
				Text = current and "Quitar skin" or "✅ Así está", Parent = r0 }, function()
				if current then
					action("EquipWeaponSkin", "")
				end
			end)
			for i, sk in ipairs(Config.WeaponSkins) do
				local r = row(2 + i, 64, sk.Exclusive and Color3.fromRGB(90, 50, 130) or nil)
				text({ Size = UDim2.fromOffset(52, 52), Position = UDim2.fromOffset(8, 6), Text = sk.Icon, Parent = r })
				text({ Size = UDim2.new(1, -260, 0, 30), Position = UDim2.fromOffset(68, 4), Text = sk.Name,
					TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = sk.Tint, Parent = r })
				local desc = (sk.Rainbow and "🌈 Cambia de color" or (sk.Mat == "Neon" and "💡 Brilla" or (sk.Mat == "Glass" and "🧊 Cristal" or "✨ Metal")))
					.. (sk.Fx and "  •  con efecto" or "") .. (sk.Exclusive and "  •  👑 EXCLUSIVA" or "")
				text({ Size = UDim2.new(1, -260, 0, 22), Position = UDim2.fromOffset(68, 36), Text = desc,
					TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Color3.fromRGB(210, 210, 225), Parent = r })
				local owned = s.WeaponSkins and s.WeaponSkins[sk.Id]
				local on = s.WeaponSkin == sk.Id
				local label, color
				local product
				if sk.Exclusive then
					for _, pr in ipairs(Config.DevProducts) do
						if pr.WeaponSkin == sk.Id then
							product = pr
						end
					end
				end
				if on then
					label, color = "✅ Puesta", GRAY
				elseif owned then
					label, color = "Poner", BLUE
				elseif product then
					label, color = ROBUX .. " " .. product.Robux, Color3.fromRGB(150, 90, 230)
				else
					label, color = "⭐ " .. sk.Stars, (s.Stars or 0) >= sk.Stars and GREEN or GRAY
				end
				button({ Size = UDim2.fromOffset(170, 48), Position = UDim2.new(1, -180, 0, 8), Color = color, Text = label, Parent = r }, function()
					if on then
						return
					elseif owned then
						action("EquipWeaponSkin", sk.Id)
					elseif product then
						promptProduct(product)
					else
						action("BuyWeaponSkin", sk.Id)
					end
				end)
			end
			return
		end
		text({ Size = UDim2.new(1, -10, 0, 40), LayoutOrder = 1, TextColor3 = Color3.fromRGB(230, 230, 240), TextWrapped = true,
			Text = "Al derrotar a alguien suelta el " .. math.floor(Config.PvP.DropPercent * 100) .. "% de los orbes de su MOCHILA. Las monedas vendidas están a salvo. Sin PvP en zonas 🛡️ seguras.",
			Parent = panelContent })
		for i, w in ipairs(Config.Weapons) do
			local locked = w.Zone and s.Zone < w.Zone and not s.Weapons[w.Id]
			local r = row(1 + i, 74, locked and Color3.fromRGB(45, 45, 55) or nil)
			local ownedW = s.Weapons[w.Id] == true
			local equipped = s.Weapon == w.Id
			text({ Size = UDim2.fromOffset(58, 58), Position = UDim2.fromOffset(8, 8), Text = locked and "🔒" or w.Icon, Parent = r })
			text({ Size = UDim2.new(1, -260, 0, 30), Position = UDim2.fromOffset(74, 6), Text = w.Name .. (w.Zone and "  🏝️" .. w.Zone or ""),
				TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = locked and Color3.fromRGB(150, 150, 160) or w.Color, Parent = r })
			local stats = (w.PushOnly and "💨 Solo empuja (sin daño)" or ("💥 " .. w.Damage)) .. "  ⏱️ " .. w.Cooldown .. "s  📏 " .. w.Range
				.. (w.AoE and "  🌀 Área" or "") .. ((w.BossDamage and not w.PushOnly) and ("  👹 " .. w.BossDamage) or "")
			text({ Size = UDim2.new(1, -260, 0, 24), Position = UDim2.fromOffset(74, 40), Text = stats,
				TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Color3.fromRGB(210, 210, 225), Parent = r })
			local label, color
			if equipped then
				label, color = "✅ Equipada", GRAY
			elseif ownedW then
				label, color = "Equipar", BLUE
			elseif locked then
				label, color = "🔒 Isla " .. w.Zone, GRAY
			else
				label, color = "💰 " .. Util.Format(w.Price), s.Coins >= w.Price and GREEN or GRAY
			end
			button({ Size = UDim2.fromOffset(170, 50), Position = UDim2.new(1, -180, 0, 12), Color = color, Text = label, Parent = r }, function()
				if locked then
					Effects.Toast("🔒 Desbloquea " .. Config.Zones[w.Zone].Name .. " para comprarla", "info")
				elseif not equipped then
					action(ownedW and "EquipWeapon" or "BuyWeapon", w.Id)
				end
			end)
		end
	end,
}

---------------------------------------------------------------------------
-- Panel: Mascotas
---------------------------------------------------------------------------
local deleteMode = false
local guideMode = false
local fuseMode = false
local skinMode = false -- v21: poner/quitar skins
local selectedSkin = nil -- id de skin elegida, o "REMOVE"

local function skinSig(s)
	local parts = {}
	for id, n in pairs(s.SkinInv or {}) do
		table.insert(parts, id .. n)
	end
	for _, pet in ipairs(s.Pets) do
		if pet.S then
			table.insert(parts, pet.U .. pet.S)
		end
	end
	table.sort(parts)
	return table.concat(parts, ",")
end

local function renderFuse(s)
	local counts = {}
	for _, pet in ipairs(s.Pets) do
		if not pet.G and Config.Pets[pet.I] then
			counts[pet.I] = (counts[pet.I] or 0) + 1
		end
	end
	local ids = {}
	for id in pairs(counts) do
		table.insert(ids, id)
	end
	table.sort(ids, function(a, b)
		return Config.Pets[a].Boost > Config.Pets[b].Boost
	end)
	text({ Size = UDim2.new(1, -10, 0, 44), LayoutOrder = 1, TextWrapped = true, TextColor3 = Color3.fromRGB(255, 225, 120), Parent = panelContent,
		Text = "✨ Junta " .. Config.FuseCount .. " mascotas IGUALES y fusiónalas en una DORADA con x" .. Config.GoldenMult .. " de bonus" })
	if #ids == 0 then
		text({ Size = UDim2.new(1, -10, 0, 40), LayoutOrder = 2, Text = "Aún no tienes mascotas para fusionar 🥚", Parent = panelContent })
	end
	for i, id in ipairs(ids) do
		local def = Config.Pets[id]
		local rarity = Config.Rarities[def.Rarity]
		local n = counts[id]
		local r = row(i + 1, 58)
		text({ Size = UDim2.new(1, -200, 0.5, 0), Position = UDim2.new(0, 10, 0.05, 0), Text = def.Icon .. " " .. def.Name .. "  (" .. rarity.Name .. ")",
			TextColor3 = rarity.Color, TextXAlignment = Enum.TextXAlignment.Left, Parent = r })
		text({ Size = UDim2.new(1, -200, 0.4, 0), Position = UDim2.new(0, 10, 0.55, 0),
			Text = "Tienes " .. n .. "/" .. Config.FuseCount .. "  •  " .. Util.Boost(def.Boost) .. " → ✨ " .. Util.Boost(Config.PetValue(id, true)) .. "",
			TextColor3 = Color3.fromRGB(200, 210, 230), TextXAlignment = Enum.TextXAlignment.Left, Parent = r })
		button({ Size = UDim2.fromOffset(170, 44), Position = UDim2.new(1, -180, 0, 7), Color = n >= Config.FuseCount and GOLD or GRAY,
			Text = "✨ Fusionar", Parent = r }, function()
			action("Fuse", id)
		end)
	end
end

-- Texto del bonus extra por rareza (imán / velocidad)
local function perkText(rarityKey)
	local perk = Config.RarityPerks[rarityKey]
	if not perk then
		return ""
	end
	local parts = {}
	if perk.Magnet then
		table.insert(parts, "🧲+" .. perk.Magnet)
	end
	if perk.Speed then
		table.insert(parts, "👟+" .. perk.Speed)
	end
	return table.concat(parts, " ")
end

local function renderPetGuide(s)
	local order = 10
	local function line(txt, h, color)
		order += 1
		text({ Size = UDim2.new(1, -10, 0, h or 30), Text = txt, LayoutOrder = order, TextWrapped = true,
			TextColor3 = color, TextXAlignment = Enum.TextXAlignment.Left, Parent = panelContent })
	end
	local function head(txt)
		order += 1
		section(order, txt)
	end
	head("📖 ¿Cómo te ayudan las mascotas?")
	line("✨ Cada mascota EQUIPADA suma su % a todos los orbes que recoges.", 28)
	line("Ej.: +10% + 30% + 70% = +110%  →  recoges x2.1 orbes.", 28, Color3.fromRGB(150, 255, 170))
	line("🐾 Puedes equipar " .. s.MaxEquipped .. " a la vez (VIP: +2). Usa ⭐ Equipar mejores.", 28)
	line("🌟 Las de rareza Rara o mejor dan además IMÁN 🧲 (recoges de más lejos) y VELOCIDAD 👟.", 46)
	line("✨ Fusiona " .. Config.FuseCount .. " iguales → 1 DORADA con x" .. Config.GoldenMult .. " de bonus.", 28, Color3.fromRGB(255, 220, 90))
	line("🐉 Los DRAGONES son las mascotas más raras de cada huevo.", 28, Color3.fromRGB(150, 255, 170))

	head("💎 Bonus extra por rareza")
	for _, key in ipairs({ "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic", "Secret" }) do
		local r = Config.Rarities[key]
		local perk = perkText(key)
		line(r.Name .. ":  " .. (perk ~= "" and perk or "solo % de orbes"), 26, r.Color)
	end

	head("📚 Todas las mascotas")
	for _, egg in ipairs(Config.Eggs) do
		line("🥚 " .. egg.Name .. "  (" .. Config.Zones[egg.Zone].Name .. ")", 28, GOLD)
		for _, entry in ipairs(egg.Pets) do
			local def = Config.Pets[entry.Pet]
			local r = Config.Rarities[def.Rarity]
			local perk = perkText(def.Rarity)
			line("   " .. def.Icon .. " " .. def.Name .. "  •  " .. r.Name .. "  •  " .. Util.Boost(def.Boost) .. " orbes"
				.. (perk ~= "" and ("  " .. perk) or ""), 24, r.Color)
		end
	end
	head("🎨 Coleccionables")
	line("Todos ven tus mascotas volando a tu lado: ¡presume las Míticas y Secretas!", 46)
end

Panels.Pets = {
	title = "🐾 Mascotas",
	sig = function(s)
		return #s.Pets .. ":" .. table.concat(s.Equipped, ",") .. ":" .. s.MaxEquipped .. tostring(deleteMode) .. tostring(guideMode)
			.. tostring(fuseMode) .. ":" .. (s.Pets[#s.Pets] and s.Pets[#s.Pets].U or 0)
			.. ":" .. tostring(s.ExtraSlots) .. tostring(skinMode) .. tostring(selectedSkin) .. skinSig(s)
	end,
	render = function(s)
		panelTitle.Text = "🐾 Mascotas  " .. #s.Equipped .. "/" .. s.MaxEquipped .. " equipadas  •  " .. #s.Pets .. "/" .. s.MaxPets
		local bar = new("Frame", { Size = UDim2.new(1, -10, 0, 48), BackgroundTransparency = 1, LayoutOrder = 0, Parent = panelContent })
		button({ Size = UDim2.new(0.19, -4, 1, 0), Position = UDim2.fromScale(0.81, 0), Color = guideMode and GOLD or BLUE,
			Text = guideMode and "↩️ Volver" or "📖 Guía", Parent = bar }, function()
			guideMode = not guideMode
			fuseMode = false
			UI.Refresh(true)
		end)
		button({ Size = UDim2.new(0.19, -4, 1, 0), Position = UDim2.fromScale(0.61, 0), Color = fuseMode and GOLD or Color3.fromRGB(200, 150, 30),
			Text = fuseMode and "↩️ Volver" or "✨ Fusionar", Parent = bar }, function()
			fuseMode = not fuseMode
			guideMode = false
			UI.Refresh(true)
		end)
		if fuseMode then
			new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = panelContent })
			renderFuse(s)
			return
		end
		if guideMode then
			new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = panelContent })
			renderPetGuide(s)
			return
		end
		button({ Size = UDim2.new(0.19, -4, 1, 0), Color = GREEN, Text = "⭐ Equipar mejores", Parent = bar }, function()
			action("EquipBest")
		end)
		button({ Size = UDim2.new(0.19, -4, 1, 0), Position = UDim2.fromScale(0.2, 0), Color = deleteMode and Color3.fromRGB(230, 70, 70) or GRAY,
			Text = deleteMode and "🗑️ Borrando… (toca)" or "🗑️ Modo borrar", Parent = bar }, function()
			deleteMode = not deleteMode
			UI.Refresh(true)
		end)
		button({ Size = UDim2.new(0.19, -4, 1, 0), Position = UDim2.fromScale(0.4, 0), Color = Color3.fromRGB(200, 90, 60),
			Text = "🧹 Borrar débiles", Parent = bar }, function()
			local res = action("DeleteWeak")
			if res and res.ok then
				Effects.Toast("Se borraron " .. res.removed .. " mascotas comunes", "info")
			end
		end)

		-- resumen de lo que te dan tus mascotas equipadas (oculto en modo skins para dejar espacio)
		if not skinMode then
		local extras = {}
		if (s.PetMagnet or 0) > 0 then
			table.insert(extras, "🧲 +" .. s.PetMagnet .. " imán")
		end
		if (s.PetSpeed or 0) > 0 then
			table.insert(extras, "👟 +" .. s.PetSpeed .. " velocidad")
		end
		text({ Size = UDim2.new(1, -10, 0, 30), LayoutOrder = 1, TextColor3 = Color3.fromRGB(150, 255, 170),
			Text = "Tus mascotas te dan: ✨ " .. Util.Boost(((s.PetBoost or 1) - 1)) .. " orbes"
				.. (#extras > 0 and ("  •  " .. table.concat(extras, "  •  ")) or ""), Parent = panelContent })

		-- casillas: cuántas puedes equipar + comprar más con Robux
		local slotRow = row(2, 54, Color3.fromRGB(40, 60, 80))
		text({ Size = UDim2.new(0.42, -10, 0.8, 0), Position = UDim2.new(0, 10, 0.1, 0), TextXAlignment = Enum.TextXAlignment.Left,
			Text = "🐾 Casillas: " .. #s.Equipped .. "/" .. s.MaxEquipped .. ((s.ExtraSlots or 0) > 0 and ("  (+" .. s.ExtraSlots .. " compradas)") or ""),
			Parent = slotRow })
		if (s.ExtraSlots or 0) < Config.MaxExtraSlots then
			local slotProducts = {}
			for _, product in ipairs(Config.DevProducts) do
				if product.Slots then
					table.insert(slotProducts, product)
				end
			end
			for k, product in ipairs(slotProducts) do
				button({ Size = UDim2.new(0.28, -6, 0, 42), Position = UDim2.new(0.42 + (k - 1) * 0.29, 0, 0, 6),
					Color = Color3.fromRGB(0, 170, 120), Text = "➕" .. product.Slots .. " casilla" .. (product.Slots > 1 and "s" or "") .. "  " .. ROBUX .. " " .. product.Robux,
					Parent = slotRow }, function()
					promptProduct(product)
				end)
			end
		else
			text({ Size = UDim2.new(0.55, -10, 0.8, 0), Position = UDim2.new(0.44, 0, 0.1, 0), Text = "✅ Máximo de casillas",
				TextColor3 = Color3.fromRGB(150, 255, 170), Parent = slotRow })
		end
		end

		-- 🎨 SKINS: elige una de tu inventario y toca una mascota para ponérsela
		local inv = s.SkinInv or {}
		local owned = {}
		local totalSkins = 0
		for id, n in pairs(inv) do
			if n > 0 and Config.Skins[id] then
				table.insert(owned, id)
				totalSkins += n
			end
		end
		table.sort(owned, function(a, b)
			return Config.Rarities[Config.Skins[a].Rarity].Order > Config.Rarities[Config.Skins[b].Rarity].Order
		end)
		local skinRow = row(3, skinMode and 112 or 54, Color3.fromRGB(80, 50, 110))
		button({ Size = UDim2.new(0.3, -8, 0, 42), Position = UDim2.fromOffset(6, 6), Color = skinMode and GOLD or Color3.fromRGB(170, 90, 255),
			Text = skinMode and "↩️ Listo" or ("🎨 Skins (" .. totalSkins .. ")"), Parent = skinRow }, function()
			skinMode = not skinMode
			selectedSkin = nil
			deleteMode = false
			UI.Refresh(true)
		end)
		if not skinMode then
			text({ Size = UDim2.new(0.68, -10, 0, 36), Position = UDim2.new(0.31, 0, 0, 9), TextXAlignment = Enum.TextXAlignment.Left,
				Text = "Las skins salen del 🥚 Huevo de Skins de cada isla (se paga con ⭐)", Parent = skinRow })
		else
			text({ Size = UDim2.new(0.68, -10, 0, 36), Position = UDim2.new(0.31, 0, 0, 9), TextXAlignment = Enum.TextXAlignment.Left,
				TextColor3 = Color3.fromRGB(255, 230, 140),
				Text = selectedSkin and "👉 Ahora toca una mascota" or "1) Elige una skin  2) toca una mascota", Parent = skinRow })
			local list = new("ScrollingFrame", { Size = UDim2.new(1, -12, 0, 54), Position = UDim2.fromOffset(6, 52), BackgroundTransparency = 1,
				BorderSizePixel = 0, ScrollBarThickness = 5, ScrollingDirection = Enum.ScrollingDirection.X, AutomaticCanvasSize = Enum.AutomaticSize.X,
				CanvasSize = UDim2.new(), Parent = skinRow }, {
				new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }),
			})
			local function chip(order, label, color, key)
				local b = button({ Size = UDim2.fromOffset(150, 46), LayoutOrder = order, Color = selectedSkin == key and GOLD or color,
					Text = label, Parent = list }, function()
					selectedSkin = selectedSkin ~= key and key or nil
					UI.Refresh(true)
				end)
				return b
			end
			chip(0, "❌ Quitar skin", Color3.fromRGB(120, 60, 70), "REMOVE")
			if #owned == 0 then
				text({ Size = UDim2.fromOffset(320, 46), LayoutOrder = 1, Text = "Aún no tienes skins: ¡abre un Huevo de Skins!", Parent = list })
			end
			for k, id in ipairs(owned) do
				local sk = Config.Skins[id]
				local rc = Config.Rarities[sk.Rarity]
				local b = chip(k, sk.Icon .. " " .. sk.Name .. " x" .. inv[id], rc.Color:Lerp(Color3.new(0, 0, 0), 0.35), id)
				b:FindFirstChildOfClass("UIStroke").Color = rc.Color
			end
		end

		local grid = new("Frame", { Size = UDim2.new(1, -10, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
			LayoutOrder = 4, Parent = panelContent }, {
			new("UIGridLayout", { CellSize = UDim2.fromOffset(104, 120), CellPadding = UDim2.fromOffset(8, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
		})
		new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = panelContent })

		-- (se ignoran mascotas que ya no existen en Config, por si cambias la lista)
		local sorted = {}
		for _, pet in ipairs(s.Pets) do
			if Config.Pets[pet.I] then
				table.insert(sorted, pet)
			end
		end
		table.sort(sorted, function(a, b)
			local ea, eb = table.find(s.Equipped, a.U) ~= nil, table.find(s.Equipped, b.U) ~= nil
			if ea ~= eb then
				return ea
			end
			return Config.PetValue(a.I, a.G, a.S) > Config.PetValue(b.I, b.G, b.S)
		end)
		if #sorted == 0 then
			text({ Size = UDim2.new(1, -10, 0, 40), Text = "Aún no tienes mascotas: ¡abre un huevo! 🥚", LayoutOrder = 5, Parent = panelContent })
		end
		for i, pet in ipairs(sorted) do
			local def = Config.Pets[pet.I]
			local rarity = Config.Rarities[def.Rarity]
			local equipped = table.find(s.Equipped, pet.U) ~= nil
			local card = button({ Size = UDim2.fromOffset(104, 120), LayoutOrder = i, Color = Color3.fromRGB(50, 54, 80), Parent = grid }, function()
				if skinMode then
					if selectedSkin == "REMOVE" then
						action("RemoveSkin", pet.U)
						selectedSkin = nil
					elseif selectedSkin then
						action("ApplySkin", pet.U, selectedSkin)
						selectedSkin = (inv[selectedSkin] or 0) > 1 and selectedSkin or nil
					else
						Effects.Toast("Primero elige una skin arriba 🎨", "info")
					end
				elseif deleteMode then
					if equipped then
						Effects.Toast("Desequípala antes de borrarla", "warn")
					else
						action("DeletePet", pet.U)
					end
				else
					action("Equip", pet.U)
				end
			end)
			local border = card:FindFirstChildOfClass("UIStroke")
			border.Color = equipped and Color3.fromRGB(80, 255, 120) or (pet.G and Color3.fromRGB(255, 210, 60) or rarity.Color)
			if pet.G then
				card.BackgroundColor3 = Color3.fromRGB(95, 80, 35)
			end
			border.Thickness = equipped and 4 or 2
			border.Transparency = 0
			-- ícono 3D de la mascota (si falla, queda el emoji)
			local look = new("Frame", { Size = UDim2.new(1, 0, 0.5, 0), BackgroundTransparency = 1, Parent = card })
			if not PetVisuals.Preview(look, pet.I, pet.G, nil, pet.S) then
				text({ Size = UDim2.fromScale(1, 1), Text = def.Icon, Parent = look })
			end
			text({ Size = UDim2.new(1, 0, 0.18, 0), Position = UDim2.fromScale(0, 0.5), Text = (pet.G and "✨" or "") .. def.Name,
				TextColor3 = pet.G and Color3.fromRGB(255, 220, 90) or nil, Parent = card })
			text({ Size = UDim2.new(1, 0, 0.15, 0), Position = UDim2.fromScale(0, 0.68), Text = rarity.Name, TextColor3 = rarity.Color, Parent = card })
			local perk = perkText(def.Rarity)
			text({ Size = UDim2.new(1, 0, 0.15, 0), Position = UDim2.fromScale(0, 0.84), Text = "" .. Util.Boost(Config.PetValue(pet.I, pet.G, pet.S)) .. ""
				.. (perk ~= "" and (" " .. perk) or ""),
				TextColor3 = Color3.fromRGB(150, 255, 170), Parent = card })
			if equipped then
				text({ Size = UDim2.fromOffset(26, 26), Position = UDim2.fromOffset(2, 2), Text = "✅", Parent = card })
			end
			if pet.S and Config.Skins[pet.S] then
				local sk = Config.Skins[pet.S]
				text({ Size = UDim2.fromOffset(26, 26), Position = UDim2.new(1, -28, 0, 2), Text = sk.Icon, Parent = card })
			end
		end
	end,
}

---------------------------------------------------------------------------
-- Panel: Huevo (probabilidades SIEMPRE visibles antes de comprar)
---------------------------------------------------------------------------
Panels.Egg = {
	title = "🥚 Huevo",
	sig = function(s)
		local egg = Config.EggById[current.eggId]
		return tostring(s.Coins >= egg.Price) .. tostring(s.Coins >= egg.Price * 3) .. tostring(owns(s, "Lucky"))
			.. tostring(owns(s, "TripleHatch")) .. tostring(autoHatch) .. s.Pity .. s.Zone
	end,
	render = function(s)
		local egg = Config.EggById[current.eggId]
		local lucky = owns(s, "Lucky")
		panelTitle.Text = "🥚 " .. egg.Name .. "  —  💰 " .. Util.Format(egg.Price)
		listLayout(6)
		if egg.Zone > s.Zone then
			text({ Size = UDim2.new(1, -10, 0, 34), Text = "🔒 Desbloquea " .. Config.Zones[egg.Zone].Name .. " para abrir este huevo",
				TextColor3 = Color3.fromRGB(255, 120, 100), LayoutOrder = 0, Parent = panelContent })
		end
		section(1, "Probabilidades" .. (lucky and " (🍀 Súper Suerte activa)" or ""))
		for i, entry in ipairs(Config.GetEggOdds(egg, lucky)) do
			local def = Config.Pets[entry.Pet]
			local rarity = Config.Rarities[def.Rarity]
			local r = row(1 + i, 40)
			text({ Size = UDim2.new(0.6, 0, 0.8, 0), Position = UDim2.new(0, 10, 0.1, 0), Text = def.Icon .. " " .. def.Name .. "  (" .. Util.Boost(def.Boost) .. ")",
				TextXAlignment = Enum.TextXAlignment.Left, Parent = r })
			local pct = entry.Chance >= 1 and string.format("%.1f%%", entry.Chance) or string.format("%.3f%%", entry.Chance)
			text({ Size = UDim2.new(0.38, 0, 0.8, 0), Position = UDim2.new(0.6, 0, 0.1, 0), Text = rarity.Name .. "  " .. pct,
				TextColor3 = rarity.Color, TextXAlignment = Enum.TextXAlignment.Right, Parent = r })
		end
		text({ Size = UDim2.new(1, -10, 0, 24), LayoutOrder = 20, TextColor3 = Color3.fromRGB(180, 190, 255),
			Text = "🎯 Garantía: una de las 2 mejores (hasta Legendaria) en " .. math.max(0, Config.PityThreshold - s.Pity) .. " aperturas", Parent = panelContent })

		local bar = new("Frame", { Size = UDim2.new(1, -10, 0, 56), BackgroundTransparency = 1, LayoutOrder = 30, Parent = panelContent })
		button({ Size = UDim2.new(0.32, -4, 1, 0), Color = s.Coins >= egg.Price and GREEN or GRAY,
			Text = "Abrir x1  💰" .. Util.Format(egg.Price), Parent = bar }, function()
			UI.Hatch(egg.Id, 1)
		end)
		button({ Size = UDim2.new(0.32, -4, 1, 0), Position = UDim2.fromScale(0.34, 0),
			Color = not owns(s, "TripleHatch") and Color3.fromRGB(70, 170, 255) or (s.Coins >= egg.Price * 3 and GREEN or GRAY),
			Text = owns(s, "TripleHatch") and ("Abrir x3  💰" .. Util.Format(egg.Price * 3)) or "🔒 Abrir x3 (Pase)", Parent = bar }, function()
			if owns(s, "TripleHatch") then
				UI.Hatch(egg.Id, 3)
			else
				promptPass("TripleHatch")
			end
		end)
		button({ Size = UDim2.new(0.32, -4, 1, 0), Position = UDim2.fromScale(0.68, 0),
			Color = autoHatch and Color3.fromRGB(230, 150, 40) or Color3.fromRGB(150, 100, 255),
			Text = autoHatch and "⏹️ Parar auto" or "🔄 Auto abrir", Parent = bar }, function()
			autoHatch = not autoHatch
			UI.Refresh(true)
		end)
	end,
}

---------------------------------------------------------------------------
-- Panel: Huevo de SKINS (se paga con ⭐; probabilidades siempre visibles)
---------------------------------------------------------------------------
local function bestPet(s)
	local best
	for _, uid in ipairs(s.Equipped) do
		for _, pet in ipairs(s.Pets) do
			if pet.U == uid and Config.Pets[pet.I] and (not best or Config.PetValue(pet.I, pet.G) > Config.PetValue(best.I, best.G)) then
				best = pet
			end
		end
	end
	return best or { I = "Bunny" }
end

-- Revelación: tu mejor mascota ya con la skin puesta
local function revealSkin(skinId)
	local sk = Config.Skins[skinId]
	local rc = Config.Rarities[sk.Rarity]
	local s = Client.State
	local overlay = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.45, ZIndex = 60,
		Parent = gui })
	local card = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(360, 420),
		BackgroundColor3 = rc.Color:Lerp(Color3.new(0, 0, 0), 0.55), ZIndex = 61, Parent = overlay }, { corner(20), stroke(4) })
	card:FindFirstChildOfClass("UIStroke").Color = rc.Color
	local look = new("Frame", { Size = UDim2.new(1, -20, 0, 250), Position = UDim2.fromOffset(10, 10), BackgroundTransparency = 1, ZIndex = 62, Parent = card })
	local pet = s and bestPet(s) or { I = "Bunny" }
	PetVisuals.Preview(look, pet.I, pet.G, { ZIndex = 62 }, skinId)
	text({ Size = UDim2.new(1, -20, 0, 44), Position = UDim2.fromOffset(10, 262), Text = sk.Icon .. " " .. sk.Name, ZIndex = 62, Parent = card })
	text({ Size = UDim2.new(1, -20, 0, 30), Position = UDim2.fromOffset(10, 306), Text = rc.Name .. "  •  +" .. math.floor(Config.SkinBonus[sk.Rarity] * 100) .. "% a la mascota",
		TextColor3 = rc.Color, ZIndex = 62, Parent = card })
	local ok = button({ Size = UDim2.new(1, -40, 0, 52), Position = UDim2.new(0, 20, 1, -66), Color = GREEN, Text = "¡Genial! (póntela en 🐾 Mascotas)",
		Parent = card }, function()
		overlay:Destroy()
	end)
	ok.ZIndex = 63
	local scale = new("UIScale", { Scale = 0.3, Parent = card })
	tween(scale, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
	Effects.Play(rc.Order >= 5 and "Rare" or "Reveal")
	if rc.Order >= 4 then
		Effects.Confetti()
	end
end

Panels.SkinEgg = {
	title = "🎨 Huevo de Skins",
	sig = function(s)
		return tostring(s.Stars or 0) .. s.Zone .. skinSig(s)
	end,
	render = function(s)
		local egg = Config.SkinEggById[current.eggId]
		panelTitle.Text = "🎨 " .. egg.Name .. "  —  ⭐ " .. egg.Stars
		listLayout(6)
		if egg.Zone > s.Zone then
			text({ Size = UDim2.new(1, -10, 0, 34), Text = "🔒 Desbloquea " .. Config.Zones[egg.Zone].Name .. " para abrir este huevo",
				TextColor3 = Color3.fromRGB(255, 120, 100), LayoutOrder = 0, Parent = panelContent })
		end
		text({ Size = UDim2.new(1, -10, 0, 44), LayoutOrder = 1, TextColor3 = Color3.fromRGB(220, 220, 240),
			Text = "Una skin cambia el color y el brillo de UNA mascota y le da un bonus extra de orbes.\n⭐ Las estrellas salen de los JEFES y de la lluvia de orbes.",
			Parent = panelContent })
		section(2, "Probabilidades")
		for i, entry in ipairs(egg.Skins) do
			local sk = Config.Skins[entry.Skin]
			local rc = Config.Rarities[sk.Rarity]
			local r = row(2 + i, 44)
			text({ Size = UDim2.new(0.6, 0, 0.8, 0), Position = UDim2.new(0, 10, 0.1, 0),
				Text = sk.Icon .. " " .. sk.Name .. "  (+" .. math.floor(Config.SkinBonus[sk.Rarity] * 100) .. "%)" .. (sk.Fx and "  ✨" or ""),
				TextXAlignment = Enum.TextXAlignment.Left, Parent = r })
			text({ Size = UDim2.new(0.38, 0, 0.8, 0), Position = UDim2.new(0.6, 0, 0.1, 0), Text = rc.Name .. "  " .. string.format("%g%%", entry.Chance),
				TextColor3 = rc.Color, TextXAlignment = Enum.TextXAlignment.Right, Parent = r })
		end
		local bar = new("Frame", { Size = UDim2.new(1, -10, 0, 56), BackgroundTransparency = 1, LayoutOrder = 30, Parent = panelContent })
		local can = (s.Stars or 0) >= egg.Stars and egg.Zone <= s.Zone
		button({ Size = UDim2.new(0.5, -4, 1, 0), Position = UDim2.fromScale(0.25, 0), Color = can and Color3.fromRGB(170, 90, 255) or GRAY,
			Text = "Abrir  ⭐ " .. egg.Stars .. "   (tienes " .. (s.Stars or 0) .. ")", Parent = bar }, function()
			local res = action("HatchSkin", egg.Id)
			if res and res.ok then
				revealSkin(res.skin)
			end
		end)
	end,
}

---------------------------------------------------------------------------
-- Panel: Renacer
---------------------------------------------------------------------------
Panels.Rebirth = {
	title = "♻️ Renacer",
	sig = function(s)
		return s.Rebirths .. tostring(s.Coins >= Config.Rebirth.Cost(s.Rebirths)) .. math.floor(s.Coins / Config.Rebirth.Cost(s.Rebirths) * 20)
	end,
	render = function(s)
		listLayout(10)
		local cost = Config.Rebirth.Cost(s.Rebirths)
		local cur, nxt = Config.Rebirth.Mult(s.Rebirths), Config.Rebirth.Mult(s.Rebirths + 1)
		text({ Size = UDim2.new(1, -10, 0, 60), LayoutOrder = 1, Text = "Orbes x" .. cur .. "  ➜  x" .. nxt,
			TextColor3 = Color3.fromRGB(200, 150, 255), Parent = panelContent })
		text({ Size = UDim2.new(1, -10, 0, 50), LayoutOrder = 2, TextColor3 = Color3.fromRGB(220, 220, 230),
			Text = "Pierdes monedas y zonas. CONSERVAS mascotas y mejoras.\n¡Cada renacimiento te hace mucho más rápido!", Parent = panelContent })
		local barBg = new("Frame", { Size = UDim2.new(1, -10, 0, 34), BackgroundColor3 = Color3.fromRGB(20, 20, 30), LayoutOrder = 3, Parent = panelContent }, { corner(17) })
		local progress = math.clamp(s.Coins / cost, 0, 1)
		new("Frame", { Size = UDim2.fromScale(progress, 1), BackgroundColor3 = Color3.fromRGB(200, 100, 255), Parent = barBg }, { corner(17) })
		text({ Size = UDim2.fromScale(1, 0.8), Position = UDim2.fromScale(0, 0.1), Text = "💰 " .. Util.Format(s.Coins) .. " / " .. Util.Format(cost), Parent = barBg })
		local holder = new("Frame", { Size = UDim2.new(1, -10, 0, 64), BackgroundTransparency = 1, LayoutOrder = 4, Parent = panelContent })
		button({ Size = UDim2.new(0.6, 0, 1, 0), Position = UDim2.fromScale(0.2, 0), Color = progress >= 1 and Color3.fromRGB(200, 100, 255) or GRAY,
			Text = "♻️ ¡RENACER!", Parent = holder }, function()
			local res = action("Rebirth")
			if res and res.ok then
				UI.Close()
			end
		end)
	end,
}

---------------------------------------------------------------------------
-- Panel: Regalos (diario + tiempo jugado)
---------------------------------------------------------------------------
Panels.Gifts = {
	title = "🎁 Regalos",
	sig = function(s)
		local t = sessionTime(s)
		local parts = { tostring(dailyReadyIn(s) <= 0), s.DailyStreak }
		for i, gift in ipairs(Config.PlaytimeGifts) do
			table.insert(parts, tostring(s.PlaytimeClaimed[i]) .. tostring(t >= gift.Minutes * 60))
		end
		return table.concat(parts, "|")
	end,
	render = function(s)
		listLayout(8)
		section(0, "📅 Racha diaria (no la pierdas: se reinicia si faltas 2 días)")
		local days = new("Frame", { Size = UDim2.new(1, -10, 0, 84), BackgroundTransparency = 1, LayoutOrder = 1, Parent = panelContent },
			{ new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6) }) })
		local streak = s.DailyBroken and 0 or s.DailyStreak
		local ready = dailyReadyIn(s) <= 0
		for d, amount in ipairs(Config.DailyRewards) do
			local done = d <= streak and not (ready and streak == #Config.DailyRewards)
			local isNext = ready and d == (streak % #Config.DailyRewards) + 1
			local box = new("Frame", { Size = UDim2.fromOffset(74, 84), BackgroundColor3 = done and GREEN or (isNext and GOLD or Color3.fromRGB(55, 58, 85)), Parent = days }, { corner(10), stroke(2) })
			text({ Size = UDim2.new(1, 0, 0.3, 0), Text = "Día " .. d, Parent = box })
			text({ Size = UDim2.new(1, 0, 0.4, 0), Position = UDim2.fromScale(0, 0.3), Text = d == #Config.DailyRewards and "🔥" or "💰", Parent = box })
			text({ Size = UDim2.new(1, 0, 0.28, 0), Position = UDim2.fromScale(0, 0.7),
				Text = Util.Format(Config.ScaleReward({ Zone = s.Zone, Rebirths = s.Rebirths }, amount)), Parent = box })
		end
		local claimBar = new("Frame", { Size = UDim2.new(1, -10, 0, 50), BackgroundTransparency = 1, LayoutOrder = 2, Parent = panelContent })
		local claim = button({ Size = UDim2.new(0.6, 0, 1, 0), Position = UDim2.fromScale(0.2, 0), Color = ready and GOLD or GRAY,
			Text = ready and "🎁 ¡RECLAMAR!" or "", Parent = claimBar }, function()
			action("ClaimDaily")
		end)
		if not ready then
			table.insert(liveLabels, function()
				claim.Text = "Vuelve en " .. Util.FormatTime(dailyReadyIn(Client.State))
			end)
		end

		section(3, "⏱️ Regalos por tiempo jugado (en esta sesión)")
		for i, gift in ipairs(Config.PlaytimeGifts) do
			local r = row(3 + i, 54)
			local label = gift.Type == "Coins" and ("💰 " .. Util.Format(Config.ScaleReward({ Zone = s.Zone, Rebirths = s.Rebirths }, gift.Amount)))
				or ("⚡ Boost x2 " .. Util.FormatTime(gift.Seconds))
			text({ Size = UDim2.new(0.55, 0, 0.7, 0), Position = UDim2.new(0, 12, 0.15, 0), Text = label,
				TextXAlignment = Enum.TextXAlignment.Left, Parent = r })
			local claimed = s.PlaytimeClaimed[i]
			local b = button({ Size = UDim2.fromOffset(180, 42), Position = UDim2.new(1, -190, 0, 6), Color = GRAY,
				Text = claimed and "✅ Reclamado" or "", Parent = r }, function()
				if not claimed then
					action("ClaimPlaytime", i)
				end
			end)
			if not claimed then
				table.insert(liveLabels, function()
					local left = gift.Minutes * 60 - sessionTime(Client.State)
					if left <= 0 then
						b.Text = "🎁 ¡Reclamar!"
						b.BackgroundColor3 = GOLD
					else
						b.Text = "⏳ " .. Util.FormatTime(left)
					end
				end)
			end
		end
	end,
}

---------------------------------------------------------------------------
-- Panel: Pases
---------------------------------------------------------------------------
---------------------------------------------------------------------------
-- Panel: Índice (colección de mascotas + historial de robos y aperturas)
---------------------------------------------------------------------------
local indexTab = "Collection"

local function timeAgo(s, t)
	local d = math.max(0, (s.ServerTime or os.time()) + (os.clock() - Client.StateTime) - t)
	if d < 60 then
		return "hace " .. math.floor(d) .. " s"
	elseif d < 3600 then
		return "hace " .. math.floor(d / 60) .. " min"
	elseif d < 86400 then
		return "hace " .. math.floor(d / 3600) .. " h"
	end
	return "hace " .. math.floor(d / 86400) .. " d"
end

Panels.Index = {
	title = "📖 Índice",
	sig = function(s)
		local last = s.History and s.History[1]
		return indexTab .. ":" .. (s.IndexCount or 0) .. ":" .. (last and (last.T .. last.X) or "")
	end,
	render = function(s)
		local total = 0
		for _ in pairs(Config.Pets) do
			total += 1
		end
		local count = s.IndexCount or 0
		panelTitle.Text = "📖 Índice  " .. count .. "/" .. total .. "  •  Bonus " .. Util.Boost(count * Config.IndexBonus) .. " orbes"
		listLayout(6)
		local bar = new("Frame", { Size = UDim2.new(1, -10, 0, 46), BackgroundTransparency = 1, LayoutOrder = 0, Parent = panelContent })
		button({ Size = UDim2.new(0.5, -4, 1, 0), Color = indexTab == "Collection" and GOLD or GRAY, Text = "🐾 Colección", Parent = bar }, function()
			indexTab = "Collection"
			UI.Refresh(true)
		end)
		button({ Size = UDim2.new(0.5, -4, 1, 0), Position = UDim2.fromScale(0.5, 0), Color = indexTab == "History" and GOLD or GRAY,
			Text = "📜 Historial", Parent = bar }, function()
			indexTab = "History"
			UI.Refresh(true)
		end)

		if indexTab == "History" then
			if not s.History or #s.History == 0 then
				text({ Size = UDim2.new(1, -10, 0, 40), LayoutOrder = 1, TextWrapped = true, Parent = panelContent,
					Text = "Aún no hay nada aquí: abre huevos 🥚 o roba orbes a otros jugadores ⚔️" })
			end
			for i, entry in ipairs(s.History or {}) do
				local r = row(i, 50)
				local color = string.find(entry.X, "💫") and Color3.fromRGB(255, 150, 150)
					or (string.find(entry.X, "⚔️") or string.find(entry.X, "🎯")) and Color3.fromRGB(255, 220, 120)
					or Color3.fromRGB(220, 230, 255)
				text({ Size = UDim2.new(1, -120, 0.8, 0), Position = UDim2.new(0, 10, 0.1, 0), Text = entry.X, TextWrapped = true,
					TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = color, Parent = r })
				text({ Size = UDim2.new(0, 100, 0.5, 0), Position = UDim2.new(1, -108, 0.25, 0), Text = timeAgo(s, entry.T),
					TextColor3 = Color3.fromRGB(170, 170, 190), Parent = r })
			end
			return
		end

		text({ Size = UDim2.new(1, -10, 0, 26), LayoutOrder = 1, TextColor3 = Color3.fromRGB(150, 255, 170), Parent = panelContent,
			Text = "Cada mascota DISTINTA que descubres te da " .. Util.Boost(Config.IndexBonus) .. " de orbes para siempre" })
		local order = 1
		for _, egg in ipairs(Config.Eggs) do
			order += 1
			section(order, "🥚 " .. egg.Name)
			order += 1
			local grid = new("Frame", { Size = UDim2.new(1, -10, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
				LayoutOrder = order, Parent = panelContent }, {
				new("UIGridLayout", { CellSize = UDim2.fromOffset(100, 112), CellPadding = UDim2.fromOffset(8, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
			})
			for k, entry in ipairs(egg.Pets) do
				local def = Config.Pets[entry.Pet]
				local rarity = Config.Rarities[def.Rarity]
				local found = s.Index and s.Index[entry.Pet]
				local card = new("Frame", { BackgroundColor3 = found and Color3.fromRGB(50, 54, 80) or Color3.fromRGB(30, 30, 40),
					LayoutOrder = k, Parent = grid }, { corner(12) })
				new("UIStroke", { Thickness = 2, Color = found and rarity.Color or Color3.fromRGB(70, 70, 80), Parent = card })
				-- las que ya encontraste se ven en 3D; las que faltan, como silueta
				local look = new("Frame", { Size = UDim2.new(1, 0, 0.5, 0), BackgroundTransparency = 1, Parent = card })
				local vp = PetVisuals.Preview(look, entry.Pet, false, not found and { ImageColor3 = Color3.new(0, 0, 0), ImageTransparency = 0.25 } or nil)
				if not vp then
					text({ Size = UDim2.fromScale(1, 1), Text = found and def.Icon or "❓", Parent = look })
				elseif not found then
					text({ Size = UDim2.fromScale(0.4, 0.5), Position = UDim2.fromScale(0.3, 0.25), Text = "❓", Parent = look })
				end
				text({ Size = UDim2.new(1, -6, 0.2, 0), Position = UDim2.new(0, 3, 0.5, 0), Text = found and def.Name or "???", Parent = card })
				text({ Size = UDim2.new(1, -6, 0.15, 0), Position = UDim2.new(0, 3, 0.7, 0), Text = rarity.Name,
					TextColor3 = found and rarity.Color or Color3.fromRGB(120, 120, 130), Parent = card })
				text({ Size = UDim2.new(1, -6, 0.13, 0), Position = UDim2.new(0, 3, 0.85, 0),
					Text = found and ("" .. Util.Boost(def.Boost) .. "") or (Util.Format(entry.Chance) .. "%"),
					TextColor3 = found and Color3.fromRGB(150, 255, 170) or Color3.fromRGB(150, 150, 160), Parent = card })
			end
		end
	end,
}

---------------------------------------------------------------------------
-- Panel: Misiones diarias
---------------------------------------------------------------------------
Panels.Quests = {
	title = "📋 Misiones diarias",
	sig = function(s)
		local parts = {}
		for _, q in ipairs(s.Quests and s.Quests.List or {}) do
			table.insert(parts, q.P .. "/" .. q.Goal .. tostring(q.Claimed))
		end
		return table.concat(parts, "|") .. tostring(s.Quests and s.Quests.Bonus)
	end,
	render = function(s)
		listLayout(8)
		local qs = s.Quests
		if not qs then
			return
		end
		local timer = text({ Size = UDim2.new(1, -10, 0, 28), LayoutOrder = 0, TextColor3 = Color3.fromRGB(200, 210, 230), Text = "", Parent = panelContent })
		table.insert(liveLabels, function()
			local left = math.max(0, qs.ResetIn - (os.clock() - Client.StateTime))
			timer.Text = "🔄 Nuevas misiones en " .. Util.FormatTime(left)
		end)
		for i, q in ipairs(qs.List) do
			local r = row(i, 78)
			local done = q.P >= q.Goal
			text({ Size = UDim2.new(1, -200, 0, 30), Position = UDim2.fromOffset(12, 6), Text = q.Text, TextXAlignment = Enum.TextXAlignment.Left, Parent = r })
			local back = new("Frame", { Size = UDim2.new(1, -210, 0, 16), Position = UDim2.fromOffset(12, 42), BackgroundColor3 = Color3.fromRGB(25, 25, 40), Parent = r }, { corner(8) })
			new("Frame", { Size = UDim2.fromScale(math.clamp(q.P / q.Goal, 0, 1), 1), BackgroundColor3 = done and GREEN or BLUE, Parent = back }, { corner(8) })
			text({ Size = UDim2.new(1, -210, 0, 16), Position = UDim2.fromOffset(12, 58), Text = Util.Format(q.P) .. " / " .. Util.Format(q.Goal)
				.. "   •   💰 " .. Util.Format(q.Reward), TextColor3 = Color3.fromRGB(200, 210, 230), TextXAlignment = Enum.TextXAlignment.Left, Parent = r })
			local label, color = "🔒 En progreso", GRAY
			if q.Claimed then
				label, color = "✅ Reclamada", GRAY
			elseif done then
				label, color = "🎁 Reclamar", GOLD
			end
			button({ Size = UDim2.fromOffset(170, 50), Position = UDim2.new(1, -180, 0, 14), Color = color, Text = label, Parent = r }, function()
				if done and not q.Claimed then
					action("ClaimQuest", i)
				end
			end)
		end
		text({ Size = UDim2.new(1, -10, 0, 40), LayoutOrder = 10, TextWrapped = true, Parent = panelContent,
			TextColor3 = qs.Bonus and Color3.fromRGB(150, 255, 170) or Color3.fromRGB(255, 225, 120),
			Text = qs.Bonus and "🏆 ¡Completaste todas las misiones de hoy!" or "🏆 Completa las 3 para ganar un premio extra + ⚡ Boost x2" })
	end,
}

---------------------------------------------------------------------------
-- Panel: Equipo
---------------------------------------------------------------------------
Panels.Team = {
	title = "🤝 Equipo",
	sig = function(s)
		local t = s.Team or { Members = {}, Invites = {} }
		local parts = { #Players:GetPlayers() }
		for _, m in ipairs(t.Members) do
			table.insert(parts, m.UserId)
		end
		table.insert(parts, "i")
		for _, inv in ipairs(t.Invites) do
			table.insert(parts, inv.UserId)
		end
		return table.concat(parts, ",")
	end,
	render = function(s)
		listLayout(6)
		local t = s.Team or { Members = {}, Invites = {} }
		local order = 0
		local function nextOrder()
			order += 1
			return order
		end
		text({ Size = UDim2.new(1, -10, 0, 44), LayoutOrder = nextOrder(), TextWrapped = true, TextColor3 = Color3.fromRGB(200, 230, 255), Parent = panelContent,
			Text = "Equipos de hasta " .. Config.Team.MaxSize .. ": no se pueden dañar entre ustedes y cada compañero da +"
				.. math.floor(Config.Team.BonusPerMate * 100) .. "% de orbes a todos." })
		local mates = {}
		if #t.Members > 0 then
			section(nextOrder(), "👥 Tu equipo")
			for _, m in ipairs(t.Members) do
				mates[m.UserId] = true
				local r = row(nextOrder(), 48)
				text({ Size = UDim2.new(1, -20, 0.8, 0), Position = UDim2.new(0, 10, 0.1, 0), TextXAlignment = Enum.TextXAlignment.Left,
					Text = (m.Leader and "👑 " or "🙂 ") .. m.Name .. (m.UserId == player.UserId and "  (tú)" or ""), Parent = r })
			end
			local r = row(nextOrder(), 54, Color3.fromRGB(70, 40, 45))
			button({ Size = UDim2.new(1, -20, 0, 42), Position = UDim2.fromOffset(10, 6), Color = Color3.fromRGB(220, 70, 70), Text = "🚪 Salir del equipo",
				Parent = r }, function()
				action("TeamLeave")
			end)
		end
		if #t.Invites > 0 then
			section(nextOrder(), "📨 Invitaciones")
			for _, inv in ipairs(t.Invites) do
				local r = row(nextOrder(), 54)
				text({ Size = UDim2.new(1, -200, 0.8, 0), Position = UDim2.new(0, 10, 0.1, 0), TextXAlignment = Enum.TextXAlignment.Left,
					Text = "🤝 " .. inv.Name .. " te invita", Parent = r })
				button({ Size = UDim2.fromOffset(170, 42), Position = UDim2.new(1, -180, 0, 6), Color = GREEN, Text = "✅ Aceptar", Parent = r }, function()
					action("TeamAccept", inv.UserId)
				end)
			end
		end
		section(nextOrder(), "🌍 Jugadores en este servidor")
		local any = false
		for _, other in ipairs(Players:GetPlayers()) do
			if other ~= player and not mates[other.UserId] then
				any = true
				local r = row(nextOrder(), 54)
				text({ Size = UDim2.new(1, -200, 0.8, 0), Position = UDim2.new(0, 10, 0.1, 0), TextXAlignment = Enum.TextXAlignment.Left,
					Text = other.DisplayName .. (other:GetAttribute("TeamName") and ("  (🤝 " .. other:GetAttribute("TeamName") .. ")") or ""), Parent = r })
				button({ Size = UDim2.fromOffset(170, 42), Position = UDim2.new(1, -180, 0, 6), Color = BLUE, Text = "📨 Invitar", Parent = r }, function()
					local res = action("TeamInvite", other.UserId)
					if res and res.ok and res.msg then
						Effects.Toast(res.msg, "info")
					end
				end)
			end
		end
		if not any then
			text({ Size = UDim2.new(1, -10, 0, 36), LayoutOrder = nextOrder(), Text = "No hay más jugadores para invitar ahora", Parent = panelContent })
		end
	end,
}

Panels.Passes = {
	title = "🎟️ Pases (¡para siempre!)",
	sig = function(s)
		local parts = {}
		for key in pairs(Config.GamePasses) do
			table.insert(parts, key .. tostring(owns(s, key)))
		end
		table.sort(parts)
		return table.concat(parts) .. tostring(s.RandomRestricted)
	end,
	render = function(s)
		listLayout(8)
		local keys = {}
		for key, pass in pairs(Config.GamePasses) do
			if not (pass.AffectsRandom and s.RandomRestricted) then
				table.insert(keys, key)
			end
		end
		table.sort(keys, function(a, b)
			return Config.GamePasses[a].Order < Config.GamePasses[b].Order
		end)
		for i, key in ipairs(keys) do
			local pass = Config.GamePasses[key]
			local r = row(i, 76)
			text({ Size = UDim2.fromOffset(60, 60), Position = UDim2.fromOffset(8, 8), Text = pass.Icon, Parent = r })
			text({ Size = UDim2.new(1, -270, 0, 30), Position = UDim2.fromOffset(76, 6), Text = pass.Name,
				TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = GOLD, Parent = r })
			text({ Size = UDim2.new(1, -270, 0, 34), Position = UDim2.fromOffset(76, 36), Text = pass.Desc,
				TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = true, TextColor3 = Color3.fromRGB(220, 220, 230), Parent = r })
			local has = owns(s, key)
			button({ Size = UDim2.fromOffset(170, 50), Position = UDim2.new(1, -180, 0, 13), Color = has and GRAY or Color3.fromRGB(0, 170, 120),
				Text = has and "✅ Tuyo" or (ROBUX .. " " .. pass.Robux), Parent = r }, function()
				if not has then
					promptPass(key)
				end
			end)
		end
	end,
}

---------------------------------------------------------------------------
-- API
---------------------------------------------------------------------------
function UI.Open(name, eggId)
	if current and current.name == name and current.eggId == eggId then
		UI.Close()
		return
	end
	if name ~= "Egg" then
		autoHatch = false
	end
	current = { name = name, eggId = eggId, sig = nil }
	Effects.Play("Open")
	panelTitle.Text = Panels[name].title
	panel.Visible = true
	local scale = panel:FindFirstChildOfClass("UIScale")
	scale.Scale = 0.6
	scale.Scale = 0.6 * UI.PanelScale
	tween(scale, 0.25, { Scale = UI.PanelScale }, Enum.EasingStyle.Back)
	UI.Refresh(true)
end

function UI.OpenSkinEgg(eggId)
	if not current or current.eggId ~= eggId then
		UI.Open("SkinEgg", eggId)
	end
end

function UI.OpenEgg(eggId)
	if not current or current.eggId ~= eggId then
		UI.Open("Egg", eggId)
	end
end

function UI.Close()
	current = nil
	autoHatch = false
	panel.Visible = false
	clearContent()
end

function UI.Refresh(force)
	local s = Client.State
	if not current or not s then
		return
	end
	local def = Panels[current.name]
	local sig = def.sig(s)
	if force or sig ~= current.sig then
		current.sig = sig
		local pos = panelContent.CanvasPosition
		clearContent()
		panelTitle.Text = def.title
		def.render(s)
		panelContent.CanvasPosition = pos
	end
end

function UI.Hatch(eggId, amount)
	if Effects.Hatching then
		return false
	end
	local res = action("Hatch", eggId, amount)
	if res and res.ok then
		-- el panel se esconde durante la revelación (para que no ensucie la vista)
		panel.Visible = false
		Effects.Hatch(res.results, Config.EggById[eggId], function()
			if current and current.name == "Egg" then
				panel.Visible = true
			end
		end)
		return true
	elseif res and res.needPass then
		promptPass(res.needPass)
	end
	autoHatch = false
	UI.Refresh(true)
	return false
end

function UI.SetZoneBuy(index)
	if not hud.zoneBuy then
		return
	end
	hud.zoneBuyIndex = index
	hud.zoneBuy.Visible = index ~= nil
	if index then
		local zone = Config.Zones[index]
		local s = Client.State
		local can = s and s.Coins >= zone.Price
		hud.zoneBuy.Text = "🔓 COMPRAR " .. Util.Upper(zone.Name) .. "\n💰 " .. Util.Format(zone.Price)
		hud.zoneBuy.BackgroundColor3 = can and GOLD or GRAY
	end
end

function UI.OnState(s)
	UI.Refresh(false)
end

function UI.Init(client, effects)
	Client, Effects = client, effects
	new, tween = effects.new, effects.tween

	gui = new("ScreenGui", { Name = "Main", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = player:WaitForChild("PlayerGui") })
	uiScale = new("UIScale", { Parent = gui })
	buildHud()
	buildPanel()

	-- Escala según el espacio REAL (sin la barra superior de Roblox), para PC y celular
	local function rescale()
		local size = gui.AbsoluteSize
		if size.Y <= 0 then
			return
		end
		uiScale.Scale = math.clamp(size.Y / 720, 0.42, 1.2)
		-- el panel se agranda por separado para que en celular se lea bien
		local fit = math.min((size.Y - 150) / 420, size.X * 0.62 / 600, 1.3)
		UI.PanelScale = fit / uiScale.Scale
		local ps = panel:FindFirstChildOfClass("UIScale")
		if panel.Visible and ps then
			ps.Scale = UI.PanelScale
		end
	end
	UI.PanelScale = 1
	rescale()
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(rescale)

	-- animación por frame: contador de monedas, mochila, temporizadores
	local timer = 0
	RunService.RenderStepped:Connect(function(dt)
		local s = Client.State
		if not s then
			return
		end
		shownCoins += (s.Coins - shownCoins) * math.min(1, dt * 8)
		if math.abs(s.Coins - shownCoins) < 1 then
			shownCoins = s.Coins
		end
		hud.coins.Text = Util.Format(shownCoins)
		hud.stars.Text = Util.Format(s.Stars or 0)

		local ratio = math.clamp(s.Orbs / s.Capacity, 0, 1)
		local full = ratio >= 1
		if full and not hud.wasFull then
			Effects.Play("BagFull")
		end
		hud.wasFull = full
		hud.bag.Text = full and "¡LLENA! ¡VENDE!" or (Util.Format(s.Orbs) .. " / " .. Util.Format(s.Capacity))
		hud.bagFill.Size = UDim2.new(0, math.floor(178 * ratio + 0.5), 1, -8)
		local pulse = full and (0.5 + 0.5 * math.sin(os.clock() * 8)) or 0
		hud.bagFill.BackgroundColor3 = full and Color3.fromRGB(255, 70, 70):Lerp(Color3.fromRGB(255, 150, 60), pulse)
			or Color3.fromRGB(70, 170, 255)
		hud.sell.Size = UDim2.fromOffset(170 + pulse * 16, 64 + pulse * 6)
		local wait = hud.sellReadyAt - os.clock()
		if wait > 0 then
			hud.sell.Text = "⏳ " .. math.ceil(wait)
			hud.sell.BackgroundColor3 = GRAY
		else
			hud.sell.Text = "💰 VENDER"
			hud.sell.BackgroundColor3 = full and Color3.fromRGB(255, 170, 40) or Color3.fromRGB(60, 200, 90)
		end

		hud.mult.Text = Util.FormatMult(s.Multiplier) .. " orbes" .. (s.FriendBoost > 0 and "  👥" or "")
		hud.rebirth.Text = "Renacer: " .. s.Rebirths
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if hum and hum.MaxHealth > 0 then
			local frac = math.clamp(hum.Health / hum.MaxHealth, 0, 1)
			hud.hp.Text = math.ceil(hum.Health) .. " / " .. math.floor(hum.MaxHealth)
			hud.hpFill.Size = UDim2.new(frac * (1 - 48 / 222), 0, 1, -8)
			hud.hpFill.BackgroundColor3 = frac > 0.5 and Color3.fromRGB(80, 200, 90) or (frac > 0.25 and Color3.fromRGB(240, 180, 40) or Color3.fromRGB(230, 50, 60))
		end

		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root and Config.IsSafe(root.Position) then
			hud.status.Visible = true
			hud.status.Text = "🛡️ ZONA SEGURA"
			hud.status.TextColor3 = Color3.fromRGB(120, 255, 160)
		elseif os.clock() - Effects.LastCombat < Config.PvP.CombatTag then
			hud.status.Visible = true
			hud.status.Text = "⚔️ EN COMBATE (" .. math.ceil(Config.PvP.CombatTag - (os.clock() - Effects.LastCombat)) .. ")"
			hud.status.TextColor3 = Color3.fromRGB(255, 90, 90)
		else
			hud.status.Visible = false
		end

		timer += dt
		if timer >= 0.25 then
			timer = 0
			local boostLeft = s.BoostLeft - (os.clock() - Client.StateTime)
			hud.boost.Visible = boostLeft > 0
			hud.boost.Text = "⚡ BOOST x2  " .. Util.FormatTime(boostLeft)
			local ready = giftsReady(s)
			hud.giftBadge.Visible = ready > 0
			hud.giftBadgeText.Text = tostring(ready)
			local questsReady = 0
			for _, q in ipairs(s.Quests and s.Quests.List or {}) do
				if q.P >= q.Goal and not q.Claimed then
					questsReady += 1
				end
			end
			hud.badges.Quests.frame.Visible = questsReady > 0
			hud.badges.Quests.label.Text = tostring(questsReady)
			local invites = s.Team and #s.Team.Invites or 0
			hud.badges.Team.frame.Visible = invites > 0
			hud.badges.Team.label.Text = tostring(invites)
			for _, fn in ipairs(liveLabels) do
				fn()
			end
			if current and current.name == "Gifts" then
				UI.Refresh(false)
			end
		end
	end)

	-- auto-abrir huevos (mientras el panel del huevo esté abierto)
	task.spawn(function()
		while true do
			task.wait(0.4)
			if autoHatch and current and current.name == "Egg" and not Effects.Hatching then
				local s = Client.State
				local amount = (s and owns(s, "TripleHatch") and s.Coins >= Config.EggById[current.eggId].Price * 3) and 3 or 1
				UI.Hatch(current.eggId, amount)
			end
		end
	end)
end

return UI
