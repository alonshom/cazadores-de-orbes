--[[
	AMBIENTE ANIMADO (solo en el cliente, no afecta al servidor ni al lag de otros)
	Partículas alrededor del jugador según la isla donde está:
	  Pradera  → polen brillante y pétalos que vuelan con el viento
	  Desierto → ráfagas de arena
	  Glaciar  → nieve cayendo
	  Volcán   → brasas que suben y ceniza que cae
	  Cosmos   → estrellitas que titilan
	Además, un tinte de color suave distinto en cada isla.
	En celulares se emiten la mitad de partículas.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local Ambience = {}

local TEX = {
	Spark = "rbxasset://textures/particles/sparkles_main.dds",
	Soft = "rbxasset://textures/particles/smoke_main.dds",
}

local function seq(a, b)
	return NumberSequence.new(a, b or a)
end
-- aparece suave, se mantiene y desaparece suave
local function fade(maxOpacity)
	local t = 1 - maxOpacity
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.15, t),
		NumberSequenceKeypoint.new(0.8, t),
		NumberSequenceKeypoint.new(1, 1),
	})
end
local function twinkle(size)
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.5, size),
		NumberSequenceKeypoint.new(1, 0),
	})
end

-- Anchor: "Top" (cae desde arriba), "Around" (flota alrededor), "Ground" (sube desde el suelo)
local THEMES = {
	Meadow = {
		Tint = Color3.fromRGB(255, 255, 250),
		{ Name = "Polen", Anchor = "Around", Texture = TEX.Spark, Rate = 14, Lifetime = NumberRange.new(5, 8),
			Speed = NumberRange.new(0.4, 1.2), Spread = 180, Accel = Vector3.new(0.6, 0.15, 0.3),
			Size = twinkle(0.35), Transparency = fade(0.8), LightEmission = 0.8,
			Color = ColorSequence.new(Color3.fromRGB(255, 250, 190), Color3.fromRGB(255, 230, 120)) },
		{ Name = "Petalos", Anchor = "Top", Texture = TEX.Soft, Rate = 7, Lifetime = NumberRange.new(8, 11),
			Speed = NumberRange.new(1, 2), Spread = 40, Accel = Vector3.new(2.2, -0.9, 1),
			Size = seq(0.35), Transparency = fade(0.85), LightEmission = 0, RotSpeed = NumberRange.new(-120, 120),
			Color = ColorSequence.new(Color3.fromRGB(255, 190, 215), Color3.fromRGB(255, 255, 255)) },
	},
	Desert = {
		Tint = Color3.fromRGB(255, 246, 228),
		{ Name = "Arena", Anchor = "Around", Texture = TEX.Soft, Rate = 9, Lifetime = NumberRange.new(4, 6),
			Speed = NumberRange.new(4, 7), Spread = 15, Direction = Enum.NormalId.Right, Accel = Vector3.new(3, 0.2, 1),
			Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2), NumberSequenceKeypoint.new(1, 6) }),
			Transparency = fade(0.18), LightEmission = 0, RotSpeed = NumberRange.new(-20, 20),
			Color = ColorSequence.new(Color3.fromRGB(235, 205, 150)) },
		{ Name = "Brillo", Anchor = "Around", Texture = TEX.Spark, Rate = 4, Lifetime = NumberRange.new(2, 3),
			Speed = NumberRange.new(1, 3), Spread = 30, Direction = Enum.NormalId.Right, Accel = Vector3.zero,
			Size = twinkle(0.25), Transparency = fade(0.7), LightEmission = 1,
			Color = ColorSequence.new(Color3.fromRGB(255, 240, 200)) },
	},
	Ice = {
		Tint = Color3.fromRGB(238, 246, 255),
		{ Name = "Nieve", Anchor = "Top", Texture = TEX.Soft, Rate = 55, Lifetime = NumberRange.new(8, 11),
			Speed = NumberRange.new(2.5, 4.5), Spread = 25, Accel = Vector3.new(1, -0.6, 0.6),
			Size = NumberSequence.new(0.35, 0.5), Transparency = fade(0.95), LightEmission = 0.2, RotSpeed = NumberRange.new(-60, 60),
			Color = ColorSequence.new(Color3.fromRGB(255, 255, 255)) },
	},
	Volcano = {
		Tint = Color3.fromRGB(255, 236, 224),
		{ Name = "Brasas", Anchor = "Ground", Texture = TEX.Spark, Rate = 22, Lifetime = NumberRange.new(3, 5),
			Speed = NumberRange.new(3, 6), Spread = 25, Direction = Enum.NormalId.Top, Accel = Vector3.new(0.8, 0.8, 0.4),
			Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) }),
			Transparency = fade(0.95), LightEmission = 1,
			Color = ColorSequence.new(Color3.fromRGB(255, 200, 80), Color3.fromRGB(255, 70, 20)) },
		{ Name = "Ceniza", Anchor = "Top", Texture = TEX.Soft, Rate = 12, Lifetime = NumberRange.new(8, 11),
			Speed = NumberRange.new(1.5, 3), Spread = 30, Accel = Vector3.new(0.6, -0.4, 0.4),
			Size = seq(0.3), Transparency = fade(0.7), LightEmission = 0, RotSpeed = NumberRange.new(-60, 60),
			Color = ColorSequence.new(Color3.fromRGB(70, 65, 65)) },
	},
	Cosmos = {
		Tint = Color3.fromRGB(240, 232, 255),
		{ Name = "Estrellas", Anchor = "Around", Texture = TEX.Spark, Rate = 26, Lifetime = NumberRange.new(2.5, 5),
			Speed = NumberRange.new(0.2, 0.6), Spread = 180, Accel = Vector3.new(0, 0.1, 0),
			Size = twinkle(0.45), Transparency = fade(0.9), LightEmission = 1,
			Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(190, 150, 255)) },
		{ Name = "Polvo", Anchor = "Around", Texture = TEX.Soft, Rate = 4, Lifetime = NumberRange.new(6, 9),
			Speed = NumberRange.new(0.3, 0.8), Spread = 180, Accel = Vector3.zero,
			Size = seq(3, 5), Transparency = fade(0.12), LightEmission = 1, RotSpeed = NumberRange.new(-15, 15),
			Color = ColorSequence.new(Color3.fromRGB(150, 110, 255), Color3.fromRGB(90, 200, 255)) },
	},
}

-- dónde va cada "caja" emisora respecto al jugador, y su tamaño
local ANCHORS = {
	Top = { Offset = Vector3.new(0, 32, 0), Size = Vector3.new(140, 1, 140), Direction = Enum.NormalId.Bottom },
	Around = { Offset = Vector3.new(0, 6, 0), Size = Vector3.new(90, 26, 90), Direction = Enum.NormalId.Top },
	Ground = { Offset = Vector3.new(0, -3, 0), Size = Vector3.new(90, 1, 90), Direction = Enum.NormalId.Top },
}

local folder, parts = nil, {}
local emitters = {} -- [theme] = { emitter, ... }
local currentTheme = nil
local tint = nil
local rateK = 1

local function anchorPart(name)
	if not parts[name] then
		local a = ANCHORS[name]
		parts[name] = Instance.new("Part")
		parts[name].Name = "Ambiente" .. name
		parts[name].Anchored = true
		parts[name].CanCollide = false
		parts[name].CanQuery = false
		parts[name].CanTouch = false
		parts[name].CastShadow = false
		parts[name].Transparency = 1
		parts[name].Size = a.Size
		parts[name].Parent = folder
	end
	return parts[name]
end

local function build()
	folder = Instance.new("Folder")
	folder.Name = "AmbienteLocal"
	folder.Parent = workspace
	for theme, def in pairs(THEMES) do
		emitters[theme] = {}
		for _, p in ipairs(def) do
			local e = Instance.new("ParticleEmitter")
			e.Name = theme .. "_" .. p.Name
			e.Texture = p.Texture
			e.Rate = p.Rate * rateK
			e.Lifetime = p.Lifetime
			e.Speed = p.Speed
			e.SpreadAngle = Vector2.new(p.Spread, p.Spread)
			e.EmissionDirection = p.Direction or ANCHORS[p.Anchor].Direction
			e.Acceleration = p.Accel
			e.Size = p.Size
			e.Transparency = p.Transparency
			e.LightEmission = p.LightEmission
			e.Color = p.Color
			e.Rotation = NumberRange.new(0, 360)
			e.RotSpeed = p.RotSpeed or NumberRange.new(0, 0)
			e.Shape = Enum.ParticleEmitterShape.Box
			e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
			e.LockedToPart = false
			e.Enabled = false
			e.Parent = anchorPart(p.Anchor)
			table.insert(emitters[theme], e)
		end
	end
	tint = Instance.new("ColorCorrectionEffect")
	tint.Name = "TinteIsla"
	tint.Parent = Lighting
end

local function zoneAt(x)
	local i = math.floor(x / Config.ZoneSpacing + 0.5) + 1
	return math.clamp(i, 1, #Config.Zones)
end

-- Música: una canción por isla; al cruzar de isla una baja y la otra sube (fundido)
local SoundService = game:GetService("SoundService")
local musicGroup
local tracks = {} -- [theme] = Sound
local function setMusic(theme)
	local id = Config.Music and Config.Music[theme]
	if not musicGroup then
		musicGroup = Instance.new("SoundGroup")
		musicGroup.Name = "Musica"
		musicGroup.Volume = 1
		musicGroup.Parent = SoundService
	end
	if id and id ~= "" and not tracks[theme] then
		local s = Instance.new("Sound")
		s.Name = "Musica_" .. theme
		s.SoundId = id
		s.Looped = true
		s.Volume = 0
		s.SoundGroup = musicGroup
		s.Parent = SoundService
		tracks[theme] = s
	end
	for t, s in pairs(tracks) do
		if t == theme then
			if not s.IsPlaying then
				s:Play()
			end
			TweenService:Create(s, TweenInfo.new(2.5, Enum.EasingStyle.Sine), { Volume = Config.MusicVolume or 0.28 }):Play()
		elseif s.IsPlaying then
			local fadeOut = TweenService:Create(s, TweenInfo.new(2, Enum.EasingStyle.Sine), { Volume = 0 })
			fadeOut:Play()
			fadeOut.Completed:Connect(function()
				if s.Volume < 0.01 then
					s:Pause() -- se pausa para retomarla donde iba si vuelves a esa isla
				end
			end)
		end
	end
end

-- Silenciar/activar la música (lo usa el botón 🎵 de la interfaz)
function Ambience.SetMusicOn(on)
	if musicGroup then
		musicGroup.Volume = on and 1 or 0
	end
end

local function setTheme(theme)
	if theme == currentTheme then
		return
	end
	setMusic(theme)
	if currentTheme and emitters[currentTheme] then
		for _, e in ipairs(emitters[currentTheme]) do
			e.Enabled = false -- las que ya están en el aire terminan solas (transición suave)
		end
	end
	currentTheme = theme
	for _, e in ipairs(emitters[theme] or {}) do
		e.Enabled = true
	end
	local def = THEMES[theme]
	if def and tint then
		TweenService:Create(tint, TweenInfo.new(2.5, Enum.EasingStyle.Sine), { TintColor = def.Tint }):Play()
	end
end

function Ambience.Init()
	if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
		rateK = 0.5
	end
	build()
	local player = Players.LocalPlayer
	local lastCheck = 0
	RunService.RenderStepped:Connect(function()
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local pos = root and root.Position or workspace.CurrentCamera.Focus.Position
		for name, part in pairs(parts) do
			part.CFrame = CFrame.new(pos + ANCHORS[name].Offset)
		end
		local now = os.clock()
		if now - lastCheck > 0.5 then
			lastCheck = now
			local zone = Config.Zones[zoneAt(pos.X)]
			setTheme(zone and zone.Theme or "Meadow")
		end
	end)
end

return Ambience
