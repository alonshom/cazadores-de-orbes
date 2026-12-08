--[[
	Effects — el "jugo" (game feel): números flotantes, combos con tono
	ascendente, monedas volando al contador, confeti, animación de huevo,
	avisos y anuncios. Esto es lo que hace que cada acción se SIENTA bien.
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Util = require(ReplicatedStorage.Shared.Util)
local PetVisuals = require(script.Parent.PetVisuals)

local player = Players.LocalPlayer
local Effects = {}
Effects.CoinTarget = nil -- lo asigna UI (contador de monedas)
Effects.Hatching = false
Effects.LastCombat = 0

local gui, toastHolder, announceHolder, comboLabel
local sounds = {}
local combo, lastCollect = 0, 0
local fxK = 1 -- escala de textos grandes (más chica en celular)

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
	if props and props.Parent then
		inst.Parent = props.Parent
	end
	return inst
end
Effects.new = new

local function tween(inst, time, props, style, dir)
	local t = TweenService:Create(inst, TweenInfo.new(time, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	t:Play()
	return t
end
Effects.tween = tween

local sfxGroup
local lastPlayed = {}

-- Sonido 2D con volumen de Config, sin saturar (máx. 1 cada 45 ms por tipo)
function Effects.Play(name, pitch, volumeMult)
	local id = Config.Sounds[name]
	if not id or id == "" then
		return
	end
	local now = os.clock()
	if lastPlayed[name] and now - lastPlayed[name] < 0.045 then
		return
	end
	lastPlayed[name] = now
	local s = sounds[name]
	if not s then
		s = new("Sound", { SoundId = id, SoundGroup = sfxGroup })
		sounds[name] = s
	end
	local clone = s:Clone()
	clone.PlaybackSpeed = (pitch or 1) * (0.97 + math.random() * 0.06)
	clone.Volume = (Config.SoundVolumes[name] or 0.5) * (volumeMult or 1)
	clone.Parent = SoundService
	clone:Play()
	Debris:AddItem(clone, 6)
end

local KIND_COLORS = {
	info = Color3.fromRGB(70, 130, 255),
	warn = Color3.fromRGB(255, 95, 80),
	gold = Color3.fromRGB(255, 190, 40),
}

function Effects.Toast(text, kind)
	local frame = new("Frame", {
		Size = UDim2.fromOffset(440, 46),
		BackgroundColor3 = KIND_COLORS[kind] or KIND_COLORS.info,
		Parent = toastHolder,
	}, {
		new("UICorner", { CornerRadius = UDim.new(0, 12) }),
		new("UIStroke", { Thickness = 2, Color = Color3.new(0, 0, 0), Transparency = 0.4 }),
		new("TextLabel", {
			Size = UDim2.new(1, -16, 1, 0), Position = UDim2.fromOffset(8, 0), BackgroundTransparency = 1,
			Text = text, TextScaled = true, Font = Enum.Font.FredokaOne, TextColor3 = Color3.new(1, 1, 1),
		}, { new("UITextSizeConstraint", { MaxTextSize = 24 }), new("UIStroke", { Thickness = 1.5 }) }),
	})
	local scale = new("UIScale", { Scale = 0.3, Parent = frame })
	tween(scale, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
	task.delay(3, function()
		tween(scale, 0.2, { Scale = 0 })
		task.wait(0.2)
		frame:Destroy()
	end)
end

function Effects.Announce(text, color)
	local label = new("TextLabel", {
		Size = UDim2.fromOffset(760, 60), BackgroundTransparency = 1, Text = text, TextScaled = true,
		Font = Enum.Font.FredokaOne, TextColor3 = color or Color3.new(1, 1, 1), Parent = announceHolder,
	}, { new("UIStroke", { Thickness = 3 }) })
	local scale = new("UIScale", { Scale = 0, Parent = label })
	tween(scale, 0.4, { Scale = 1 }, Enum.EasingStyle.Back)
	task.delay(5, function()
		tween(label, 0.4, { TextTransparency = 1 })
		task.wait(0.4)
		label:Destroy()
	end)
end

-- Número flotante en el mundo 3D
local function floatText(position, text, color, big)
	local att = new("Attachment", { Position = position, Parent = workspace.Terrain })
	local bb = new("BillboardGui", {
		Size = UDim2.fromOffset(big and 120 or 84, big and 44 or 30), AlwaysOnTop = true, MaxDistance = 80,
		StudsOffset = Vector3.new(0, 1.5, 0), Adornee = att, LightInfluence = 0, Parent = att,
	})
	local label = new("TextLabel", {
		Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = text, TextScaled = true,
		Font = Enum.Font.FredokaOne, TextColor3 = color, Parent = bb,
	}, { new("UIStroke", { Thickness = 2 }) })
	tween(bb, 0.8, { StudsOffset = Vector3.new(math.random(-10, 10) / 10, 5, 0) })
	task.delay(0.35, function()
		tween(label, 0.45, { TextTransparency = 1 })
	end)
	Debris:AddItem(att, 1)
end

-- El orbe recogido vuela hacia el jugador (se encoge y brilla al llegar)
local flying = 0
local function orbToPlayer(pos, color, golden)
	local char = Players.LocalPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root or flying > 40 then
		return
	end
	flying += 1
	local size = golden and 3.2 or 2.2
	local orb = Instance.new("Part")
	orb.Shape = Enum.PartType.Ball
	orb.Size = Vector3.one * size
	orb.Material = Enum.Material.Neon
	orb.Color = color
	orb.Anchored = true
	orb.CanCollide = false
	orb.CanQuery = false
	orb.CanTouch = false
	orb.CastShadow = false
	orb.Position = pos
	orb.Parent = workspace.CurrentCamera -- solo lo ve este jugador
	local start = pos
	local lift = Vector3.new(0, math.random(4, 7), 0) -- sale hacia arriba y cae en curva hacia ti
	local t0 = os.clock()
	local dur = 0.32 + math.random() * 0.12
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local t = math.min(1, (os.clock() - t0) / dur)
		local target = root.Parent and root.Position + Vector3.new(0, 1, 0) or start
		local e = t * t -- acelera al final (efecto imán)
		local mid = start:Lerp(target, 0.5) + lift
		local a, b = start:Lerp(mid, e), mid:Lerp(target, e)
		orb.Position = a:Lerp(b, e)
		orb.Size = Vector3.one * size * (1 - 0.7 * e)
		if t >= 1 then
			conn:Disconnect()
			orb:Destroy()
			flying -= 1
		end
	end)
end

function Effects.Collect(list)
	local now = os.clock()
	combo = (now - lastCollect < 1.3) and combo + #list or #list
	lastCollect = now
	for _, item in ipairs(list) do
		local pos, amount, color, golden = item[1], item[2], item[3], item[4]
		floatText(pos, "+" .. Util.Format(amount), color, golden)
		orbToPlayer(pos, color, golden)
	end
	-- el tono sube con el combo: la recompensa "suena" cada vez mejor
	Effects.Play("Collect", 1 + math.min(combo, 24) * 0.02)
	for _, item in ipairs(list) do
		if item[4] then
			Effects.Play("CollectGold")
			break
		end
	end
	if combo >= 5 then
		comboLabel.Text = "COMBO x" .. combo
		comboLabel.Visible = true
		local s = comboLabel:FindFirstChildOfClass("UIScale")
		s.Scale = 1.35
		tween(s, 0.2, { Scale = 1 }, Enum.EasingStyle.Back)
	end
end

-- Al vender: orbes brillantes salen de la mochila y vuelan en curva hasta tu dinero
local ORB_COLORS = {}
for _, def in ipairs(Config.OrbTypes) do
	table.insert(ORB_COLORS, def.Color)
end
local function flyCoins(count)
	local target = Effects.CoinTarget
	if not target then
		return
	end
	local camera = workspace.CurrentCamera
	local from = Effects.BagTarget and (Effects.BagTarget.AbsolutePosition + Effects.BagTarget.AbsoluteSize / 2) or camera.ViewportSize / 2
	local dest = target.AbsolutePosition + Vector2.new(24, target.AbsoluteSize.Y / 2)
	for i = 1, count do
		local color = ORB_COLORS[math.random(#ORB_COLORS)]
		local size = math.random(18, 28)
		local orb = new("Frame", {
			Size = UDim2.fromOffset(size, size), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = color,
			Position = UDim2.fromOffset(from.X, from.Y), ZIndex = 40, Parent = gui,
		}, {
			new("UICorner", { CornerRadius = UDim.new(1, 0) }),
			new("UIStroke", { Thickness = 2, Color = Color3.new(1, 1, 1), Transparency = 0.2 }),
			new("UIGradient", { Rotation = 45, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.new(0.75, 0.75, 0.75)) }),
		})
		-- brillo exterior
		new("Frame", { Size = UDim2.fromScale(1.8, 1.8), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
			BackgroundColor3 = color, BackgroundTransparency = 0.7, ZIndex = 39, Parent = orb }, { new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
		-- primero "explotan" hacia afuera, luego vuelan en curva a las monedas
		local burst = from + Vector2.new(math.random(-110, 110), math.random(-40, 120))
		task.delay(i * 0.025, function()
			tween(orb, 0.22, { Position = UDim2.fromOffset(burst.X, burst.Y) }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
			task.wait(0.22 + math.random() * 0.12)
			local p0 = burst
			local ctrl = Vector2.new((burst.X + dest.X) / 2 + math.random(60, 160), math.min(burst.Y, dest.Y) - math.random(20, 90))
			local t0, dur = os.clock(), 0.45
			while true do
				local t = math.min(1, (os.clock() - t0) / dur)
				local e = t * t
				local a, b = p0:Lerp(ctrl, e), ctrl:Lerp(dest, e)
				local p = a:Lerp(b, e)
				orb.Position = UDim2.fromOffset(p.X, p.Y)
				orb.Size = UDim2.fromOffset(size * (1 - 0.4 * e), size * (1 - 0.4 * e))
				if t >= 1 then
					break
				end
				RunService.RenderStepped:Wait()
			end
			orb:Destroy()
			local s = target:FindFirstChildOfClass("UIScale")
			if s then
				s.Scale = 1.12
				tween(s, 0.15, { Scale = 1 })
			end
		end)
	end
end

local function bigNumber(text, color)
	local label = new("TextLabel", {
		Size = UDim2.fromOffset(500 * fxK, 90 * fxK), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.42),
		BackgroundTransparency = 1, Text = text, TextScaled = true, Font = Enum.Font.FredokaOne,
		TextColor3 = color, Parent = gui,
	}, { new("UIStroke", { Thickness = 4 }) })
	local scale = new("UIScale", { Scale = 0.2, Parent = label })
	tween(scale, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
	task.delay(0.9, function()
		tween(label, 0.4, { Position = UDim2.fromScale(0.5, 0.32), TextTransparency = 1 })
		task.wait(0.4)
		label:Destroy()
	end)
end

function Effects.Sell(amount)
	bigNumber("+" .. Util.Format(amount) .. " 💰", Color3.fromRGB(255, 220, 70))
	Effects.Play("Sell")
	flyCoins(18)
end

function Effects.Reward(amount)
	bigNumber("🎁 +" .. Util.Format(amount) .. " 💰", Color3.fromRGB(120, 255, 140))
	Effects.Play("Chest")
	flyCoins(16)
end

function Effects.Confetti()
	local colors = { Color3.fromRGB(255, 80, 80), Color3.fromRGB(255, 210, 60), Color3.fromRGB(90, 220, 110),
		Color3.fromRGB(70, 150, 255), Color3.fromRGB(200, 100, 255) }
	for _ = 1, 70 do
		local piece = new("Frame", {
			Size = UDim2.fromOffset(math.random(8, 14), math.random(14, 22)), BorderSizePixel = 0,
			BackgroundColor3 = colors[math.random(#colors)], Rotation = math.random(0, 360),
			Position = UDim2.new(math.random(), 0, -0.05, 0), Parent = gui,
		})
		local t = math.random(15, 30) / 10
		tween(piece, t, {
			Position = UDim2.new(math.random(), 0, 1.1, 0), Rotation = math.random(-720, 720),
		}, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		Debris:AddItem(piece, t)
	end
end

-- Animación de abrir huevos: suspenso -> destello -> revelación
function Effects.Hatch(results, egg, onDone)
	Effects.Hatching = true
	local overlay = new("Frame", {
		Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1,
		ZIndex = 50, Parent = gui,
	})
	tween(overlay, 0.25, { BackgroundTransparency = 0.45 })
	-- el mundo se ve borroso detrás de la revelación
	local blur = Instance.new("BlurEffect")
	blur.Size = 0
	blur.Parent = workspace.CurrentCamera
	tween(blur, 0.3, { Size = 14 })

	local n = #results
	local cards = {}
	for i = 1, n do
		local x = 0.5 + (i - (n + 1) / 2) * 0.24
		local holder = new("Frame", {
			Size = UDim2.fromOffset(220, 260), AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(x, 0.48), BackgroundTransparency = 1, ZIndex = 51, Parent = overlay,
		})
		new("UIScale", { Scale = fxK, Parent = holder }) -- en celular las tarjetas caben en pantalla
		local rays = new("Frame", {
			Size = UDim2.fromOffset(340, 340), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.4),
			BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 1, ZIndex = 51, Parent = holder,
		}, {
			new("UICorner", { CornerRadius = UDim.new(1, 0) }),
			new("UIGradient", { Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(0.6, 0.7), NumberSequenceKeypoint.new(1, 1),
			}) }),
		})
		-- rayos de sol que giran detrás de la mascota
		local burst = new("Frame", {
			Size = UDim2.fromOffset(420, 420), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.4),
			BackgroundTransparency = 1, ZIndex = 51, Visible = false, Parent = holder,
		})
		for k = 0, 11 do
			new("Frame", {
				Size = UDim2.new(0, 34, 0.5, 0), AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 0.5),
				Rotation = k * 30, BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 51, Parent = burst,
			}, { new("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.55), NumberSequenceKeypoint.new(1, 0.85),
			}) }) })
		end
		local function bold(props, th)
			props.BackgroundTransparency = 1
			props.TextScaled = true
			props.Font = Enum.Font.FredokaOne
			props.TextColor3 = props.TextColor3 or Color3.new(1, 1, 1)
			props.ZIndex = props.ZIndex or 53
			props.Parent = holder
			return new("TextLabel", props, { new("UIStroke", { Thickness = th or 3, Color = Color3.fromRGB(22, 22, 32), LineJoinMode = Enum.LineJoinMode.Round }) })
		end
		local icon = new("TextLabel", {
			Size = UDim2.fromOffset(170, 170), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.4),
			BackgroundTransparency = 1, Text = "🥚", TextScaled = true, ZIndex = 53, Parent = holder,
		})
		-- "1 en 250" arriba, y "¡SÚPER AFORTUNADO!" si es muy rara
		local odds = bold({ Size = UDim2.new(1.4, 0, 0, 56), AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 0.06), Text = "" }, 4)
		local lucky = bold({ Size = UDim2.new(1.6, 0, 0, 32), AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0.06, -54), Text = "",
			Rotation = -3, TextColor3 = Color3.fromRGB(255, 90, 160) }, 3)
		local rarityLabel = bold({ Size = UDim2.new(1.2, 0, 0, 26), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.74), Text = "" }, 2.5)
		local title = bold({ Size = UDim2.new(1.4, 0, 0, 48), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.83), Text = "" }, 4)
		new("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(200, 200, 200)), Parent = title })
		local sub = bold({ Size = UDim2.new(1.2, 0, 0, 30), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 1.02), Text = "",
			TextColor3 = Color3.fromRGB(120, 255, 120) }, 3)
		local newBadge = new("Frame", {
			Size = UDim2.fromOffset(118, 40), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(1.02, 0.86), Rotation = -12,
			BackgroundColor3 = Color3.fromRGB(255, 160, 30), Visible = false, ZIndex = 55, Parent = holder,
		}, {
			new("UICorner", { CornerRadius = UDim.new(0, 10) }),
			new("UIStroke", { Thickness = 3, Color = Color3.fromRGB(22, 22, 32) }),
			new("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(200, 200, 200)) }),
		})
		new("TextLabel", { Size = UDim2.new(1, -10, 0.8, 0), Position = UDim2.new(0, 5, 0.1, 0), BackgroundTransparency = 1, Text = "¡NUEVO!",
			TextScaled = true, Font = Enum.Font.FredokaOne, TextColor3 = Color3.new(1, 1, 1), ZIndex = 56, Parent = newBadge },
			{ new("UIStroke", { Thickness = 2.5, Color = Color3.fromRGB(22, 22, 32) }) })
		cards[i] = { holder = holder, rays = rays, burst = burst, icon = icon, title = title, sub = sub, odds = odds, lucky = lucky,
			rarityLabel = rarityLabel, newBadge = newBadge }
	end

	-- 1) suspenso: el huevo tiembla cada vez más
	Effects.Play("HatchShake")
	for step = 1, 14 do
		for _, c in ipairs(cards) do
			c.icon.Rotation = (step % 2 == 0 and 1 or -1) * step * 1.6
			c.icon.Size = UDim2.fromOffset(170 + step * 2, 170 + step * 2)
		end
		task.wait(0.085 - step * 0.003)
	end

	-- 2) destello
	local flash = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), ZIndex = 60, Parent = overlay })
	tween(flash, 0.45, { BackgroundTransparency = 1 })
	Debris:AddItem(flash, 0.5)

	-- 3) revelación
	local best = 0
	local spinning = true
	for i, result in ipairs(results) do
		local pet = Config.Pets[result.Id]
		local rarity = Config.Rarities[pet.Rarity]
		best = math.max(best, rarity.Order)
		local c = cards[i]
		c.icon.Rotation = 0
		c.icon.Text = pet.Icon
		-- modelo 3D de la mascota (si no se puede, queda el emoji)
		local vp = PetVisuals.Preview(c.icon, result.Id, false, { ZIndex = 54 })
		if vp then
			c.icon.Text = ""
			c.vp = vp
		end
		c.title.Text = Util.Upper(pet.Name)
		c.title.TextColor3 = rarity.Color:Lerp(Color3.new(1, 1, 1), 0.15)
		c.rarityLabel.Text = Util.Upper(rarity.Name)
		c.rarityLabel.TextColor3 = rarity.Color
		c.sub.Text = "" .. Util.Boost(pet.Boost) .. " orbes" .. (result.Guaranteed and "  (¡garantizado!)" or "")
		c.newBadge.Visible = result.New == true
		-- probabilidad "1 en N" (la del huevo, sin contar pases de suerte)
		local chance
		for _, entry in ipairs(egg and egg.Pets or {}) do
			if entry.Pet == result.Id then
				chance = entry.Chance
			end
		end
		if chance and chance > 0 then
			local oneIn = math.max(1, math.floor(100 / chance + 0.5))
			c.odds.Text = "1 en " .. Util.Format(oneIn)
			if oneIn >= 50 then
				c.lucky.Text = oneIn >= 1000 and "¡¡SUERTE LEGENDARIA!!" or "¡SÚPER AFORTUNADO!"
			end
		end
		c.burst.Visible = rarity.Order >= 2
		for _, ray in ipairs(c.burst:GetChildren()) do
			ray.BackgroundColor3 = rarity.Color:Lerp(Color3.new(1, 1, 1), 0.35)
		end
		c.rays.BackgroundColor3 = rarity.Color
		c.rays.BackgroundTransparency = rarity.Order >= 3 and 0 or 0.5
		local scale = c.holder:FindFirstChildOfClass("UIScale")
		scale.Scale = 0.1 * fxK
		tween(scale, 0.45, { Scale = fxK }, Enum.EasingStyle.Back)
	end
	task.spawn(function()
		while spinning do
			for _, c in ipairs(cards) do
				c.rays.Rotation += 2
				c.burst.Rotation += 0.6
				if c.vp and c.vp.CurrentCamera then
					c.vp.CurrentCamera.CFrame = CFrame.Angles(0, 0.025, 0) * c.vp.CurrentCamera.CFrame
				end
				local g = c.rays:FindFirstChildOfClass("UIGradient")
				g.Rotation += 3
			end
			RunService.RenderStepped:Wait()
		end
	end)
	Effects.Play("Reveal")
	if best >= 5 then
		Effects.Play("Rare")
		Effects.Confetti()
		task.spawn(function() -- sacudida de cámara para lo épico
			local cam = workspace.CurrentCamera
			for _ = 1, 12 do
				cam.CFrame *= CFrame.Angles(math.rad(math.random(-10, 10) / 10), math.rad(math.random(-10, 10) / 10), 0)
				RunService.RenderStepped:Wait()
			end
		end)
	end

	local closed = false
	local function close()
		if closed then
			return
		end
		closed = true
		spinning = false
		tween(overlay, 0.25, { BackgroundTransparency = 1 })
		for _, c in ipairs(cards) do
			tween(c.holder:FindFirstChildOfClass("UIScale"), 0.2, { Scale = 0 })
		end
		tween(blur, 0.25, { Size = 0 })
		task.wait(0.25)
		overlay:Destroy()
		blur:Destroy()
		Effects.Hatching = false
		if onDone then
			onDone()
		end
	end
	local skip = new("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", ZIndex = 70, Parent = overlay })
	skip.Activated:Connect(close)
	task.delay(best >= 5 and 3.2 or 2, close)
end

function Effects.Handle(kind, ...)
	if kind == "Collect" then
		Effects.Collect(...)
	elseif kind == "Sell" then
		Effects.Sell(...)
	elseif kind == "Reward" then
		Effects.Reward(...)
	elseif kind == "Confetti" then
		Effects.Confetti()
	elseif kind == "Upgrade" then
		Effects.Play("Upgrade")
		local key = ...
		if Config.Upgrades[key] then -- (las armas ya muestran su propio aviso)
			Effects.Toast("✅ ¡" .. Config.Upgrades[key].Name .. " mejorada!", "info")
		end
	elseif kind == "Slam" then
		Effects.Slam(...)
	elseif kind == "Star" then
		local position, n = ...
		floatText(position + Vector3.new(0, 1, 0), "+" .. n .. " ⭐", Color3.fromRGB(255, 225, 90), true)
		Effects.Play("CollectGold", 1.35)
	elseif kind == "Hit" then
		Effects.HitDealt(...)
	elseif kind == "Hurt" then
		Effects.Hurt(...)
	elseif kind == "Knockback" then
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root then
			root.AssemblyLinearVelocity += (...)
		end
	elseif kind == "Killed" then
		local victim, dropped = ...
		Effects.LastCombat = 0
		Effects.Play("KO")
		bigNumber("🏆 ¡Derrotaste a " .. victim .. "!", Color3.fromRGB(255, 120, 120))
		if dropped > 0 then
			Effects.Toast("💰 ¡Soltó " .. Util.Format(dropped) .. " orbes! Recógelos rápido", "gold")
		end
	elseif kind == "Died" then
		local killer, dropped = ...
		Effects.LastCombat = 0
		Effects.Play("KO", 0.8)
		bigNumber(killer and ("💫 Te derrotó " .. killer) or "💫 ¡Ups! Te caíste", Color3.fromRGB(255, 90, 90))
		if dropped > 0 then
			Effects.Toast("Perdiste " .. Util.Format(dropped) .. " orbes de tu mochila. ¡Vende más seguido!", "warn")
		end
	end
end

-- Golpe que tú diste: número de daño + pequeña sacudida
function Effects.HitDealt(position, damage)
	Effects.LastCombat = os.clock()
	if damage <= 0 then
		floatText(position + Vector3.new(0, 2, 0), "💨 ¡Empujón!", Color3.fromRGB(200, 230, 255), true)
		return
	end
	floatText(position + Vector3.new(0, 2, 0), "-" .. math.floor(damage), Color3.fromRGB(255, 70, 70), true)
	task.spawn(function()
		local cam = workspace.CurrentCamera
		for _ = 1, 4 do
			cam.CFrame *= CFrame.Angles(math.rad(math.random(-6, 6) / 10), math.rad(math.random(-6, 6) / 10), 0)
			RunService.RenderStepped:Wait()
		end
	end)
end

-- Onda expansiva en el suelo (martillo, jefe)
function Effects.Slam(position, color, radius)
	local ring = Instance.new("Part")
	ring.Shape = Enum.PartType.Cylinder
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.CastShadow = false
	ring.Material = Enum.Material.Neon
	ring.Color = color
	ring.Transparency = 0.2
	ring.Size = Vector3.new(0.4, 1, 1)
	ring.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.pi / 2)
	ring.Parent = workspace
	tween(ring, 0.35, { Size = Vector3.new(0.2, radius * 2, radius * 2), Transparency = 1 })
	Debris:AddItem(ring, 0.4)
	for _ = 1, 6 do
		local rock = Instance.new("Part")
		rock.Size = Vector3.one * math.random(4, 9) / 10
		rock.Anchored = false
		rock.CanCollide = false
		rock.CanQuery = false
		rock.CanTouch = false
		rock.Color = color:Lerp(Color3.new(0.3, 0.25, 0.2), 0.6)
		rock.Position = position + Vector3.new(math.random(-10, 10) / 10, 0.5, math.random(-10, 10) / 10)
		rock.AssemblyLinearVelocity = Vector3.new(math.random(-20, 20), math.random(25, 40), math.random(-20, 20))
		rock.Parent = workspace
		Debris:AddItem(rock, 1.2)
	end
end

-- Golpe que recibiste: borde rojo en pantalla
function Effects.Hurt(damage, attacker)
	Effects.LastCombat = os.clock()
	local vignette = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 40, Parent = gui })
	local stroke = new("UIStroke", { Thickness = 40, Color = Color3.fromRGB(255, 30, 30), Transparency = 0.35, Parent = vignette })
	tween(stroke, 0.5, { Transparency = 1 })
	Debris:AddItem(vignette, 0.6)
end

function Effects.Init()
	sfxGroup = new("SoundGroup", { Name = "SFX", Volume = 0.8, Parent = SoundService })

	-- precarga de sonidos y música: así no hay retraso la primera vez que suenan
	task.spawn(function()
		local toLoad = {}
		for name, id in pairs(Config.Sounds) do
			if id ~= "" then
				if not sounds[name] then
					-- queda en la caché que usa Effects.Play
					sounds[name] = new("Sound", { SoundId = id, SoundGroup = sfxGroup })
				end
				table.insert(toLoad, sounds[name])
			end
		end
		for _, id in pairs(Config.Music) do
			if id ~= "" then
				table.insert(toLoad, new("Sound", { SoundId = id }))
			end
		end
		local ok, err = pcall(function()
			game:GetService("ContentProvider"):PreloadAsync(toLoad)
		end)
		if not ok then
			warn("[Effects] No se pudieron precargar los sonidos:", err)
		end
	end)
	gui = new("ScreenGui", {
		Name = "Effects", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 10,
		Parent = player:WaitForChild("PlayerGui"),
	})
	toastHolder = new("Frame", {
		Size = UDim2.fromOffset(440, 300), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 130),
		BackgroundTransparency = 1, Parent = gui,
	}, { new("UIListLayout", { Padding = UDim.new(0, 6), HorizontalAlignment = Enum.HorizontalAlignment.Center }) })
	announceHolder = new("Frame", {
		Size = UDim2.fromOffset(760, 130), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 60),
		BackgroundTransparency = 1, Parent = gui,
	}, { new("UIListLayout", { Padding = UDim.new(0, 4), HorizontalAlignment = Enum.HorizontalAlignment.Center }) })
	comboLabel = new("TextLabel", {
		Size = UDim2.fromOffset(240, 60), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -30, 0.38, 0),
		BackgroundTransparency = 1, Text = "", TextScaled = true, Font = Enum.Font.FredokaOne,
		TextColor3 = Color3.fromRGB(255, 120, 220), Rotation = 8, Visible = false, Parent = gui,
	}, { new("UIStroke", { Thickness = 3 }), new("UIScale", {}) })

	-- en celular los avisos se achican para no tapar la pantalla
	local fxScale = new("UIScale", { Parent = toastHolder })
	local annScale = new("UIScale", { Parent = announceHolder })
	local function rescale()
		local size = gui.AbsoluteSize
		if size.Y <= 0 then
			return
		end
		local k = math.clamp(math.min(size.Y / 720, size.X / 1000), 0.5, 1)
		fxScale.Scale, annScale.Scale = k, k
		fxK = k
		comboLabel.Size = UDim2.fromOffset(240 * k, 60 * k)
		toastHolder.Position = UDim2.new(0.5, 0, 0, 130 * k)
		announceHolder.Position = UDim2.new(0.5, 0, 0, 60 * k)
	end
	rescale()
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(rescale)

	RunService.Heartbeat:Connect(function()
		if comboLabel.Visible and os.clock() - lastCollect > 1.3 then
			comboLabel.Visible = false
			combo = 0
		end
	end)
end

return Effects
