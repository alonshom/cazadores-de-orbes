--[[
	AMBIENTE ANIMADO (solo en el cliente, no afecta al servidor ni al lag de otros)
	Partículas alrededor del jugador según la isla donde está:
	  Pradera  → polen brillante y pétalos que vuelan con el viento
	  Desierto → ráfagas de arena
	  Glaciar  → nieve cayendo
	  Volcán   → brasas que suben y ceniza que cae
	  Cosmos   → estrellitas que titilan
	  Bosque   → luciérnagas y hojas que caen
	  Dulce    → chispitas de colores (como grageas) y azúcar brillante
	  Celestial→ destellos dorados y plumitas
	Además, un tinte de color suave y un CIELO distinto en cada isla (hora del
	día, color del aire, neblina y nubes), con cambio suave al cruzar de isla.
	En celulares se emiten la mitad de partículas.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local SkyFX = require(script.Parent:WaitForChild("SkyFX"))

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
	Forest = {
		Tint = Color3.fromRGB(255, 232, 214), -- atardecer cálido
		{ Name = "Luciernagas", Anchor = "Around", Texture = TEX.Spark, Rate = 16, Lifetime = NumberRange.new(4, 7),
			Speed = NumberRange.new(0.3, 1), Spread = 180, Accel = Vector3.new(0.2, 0.25, 0.1),
			Size = twinkle(0.5), Transparency = fade(0.95), LightEmission = 1,
			Color = ColorSequence.new(Color3.fromRGB(210, 255, 120), Color3.fromRGB(120, 255, 200)) },
		{ Name = "Hojas", Anchor = "Top", Texture = TEX.Soft, Rate = 6, Lifetime = NumberRange.new(8, 11),
			Speed = NumberRange.new(1, 2), Spread = 40, Accel = Vector3.new(1.5, -0.9, 0.8),
			Size = seq(0.4), Transparency = fade(0.85), LightEmission = 0, RotSpeed = NumberRange.new(-120, 120),
			Color = ColorSequence.new(Color3.fromRGB(90, 170, 70), Color3.fromRGB(200, 170, 60)) },
	},
	Candy = {
		Tint = Color3.fromRGB(255, 244, 250),
		{ Name = "Grageas", Anchor = "Top", Texture = TEX.Soft, Rate = 12, Lifetime = NumberRange.new(7, 10),
			Speed = NumberRange.new(1.5, 3), Spread = 35, Accel = Vector3.new(0.5, -0.8, 0.4),
			Size = seq(0.3), Transparency = fade(0.95), LightEmission = 0.3, RotSpeed = NumberRange.new(-180, 180),
			Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 90, 150)), ColorSequenceKeypoint.new(0.33, Color3.fromRGB(255, 220, 80)),
				ColorSequenceKeypoint.new(0.66, Color3.fromRGB(110, 210, 255)), ColorSequenceKeypoint.new(1, Color3.fromRGB(140, 230, 120)) }) },
		{ Name = "Azucar", Anchor = "Around", Texture = TEX.Spark, Rate = 10, Lifetime = NumberRange.new(2, 4),
			Speed = NumberRange.new(0.2, 0.6), Spread = 180, Accel = Vector3.zero,
			Size = twinkle(0.35), Transparency = fade(0.85), LightEmission = 1,
			Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(255, 190, 230)) },
	},
	Sky = {
		Tint = Color3.fromRGB(255, 228, 192),
		{ Name = "Destellos", Anchor = "Around", Texture = TEX.Spark, Rate = 18, Lifetime = NumberRange.new(2.5, 4.5),
			Speed = NumberRange.new(0.3, 0.8), Spread = 180, Accel = Vector3.new(0, 0.3, 0),
			Size = twinkle(0.45), Transparency = fade(0.9), LightEmission = 1,
			Color = ColorSequence.new(Color3.fromRGB(255, 240, 170), Color3.fromRGB(255, 255, 255)) },
		{ Name = "Plumas", Anchor = "Top", Texture = TEX.Soft, Rate = 5, Lifetime = NumberRange.new(9, 12),
			Speed = NumberRange.new(0.8, 1.6), Spread = 40, Accel = Vector3.new(1, -0.5, 0.6),
			Size = seq(0.45), Transparency = fade(0.9), LightEmission = 0.2, RotSpeed = NumberRange.new(-90, 90),
			Color = ColorSequence.new(Color3.fromRGB(255, 255, 255)) },
	},
}

-- CIELO de cada isla: hora del día, color del aire (Atmosphere), luz de ambiente y nubes.
-- (solo cambia en TU pantalla: cada jugador ve el cielo de la isla donde está)
local SKIES = {
	Meadow = { Exposure = 0, Sat = 0, Clock = 14.6, Ambient = Color3.fromRGB(150, 155, 170), Air = Color3.fromRGB(190, 220, 255), Decay = Color3.fromRGB(110, 150, 200),
		Density = 0.25, Haze = 1.2, Glare = 0.1, Cover = 0.55, CloudColor = Color3.fromRGB(255, 255, 255) },
	Desert = { Exposure = -0.35, Sat = -0.05, Clock = 16.2, Ambient = Color3.fromRGB(150, 140, 125), Air = Color3.fromRGB(255, 222, 175), Decay = Color3.fromRGB(225, 150, 90),
		Density = 0.32, Haze = 2.2, Glare = 0.35, Cover = 0.3, CloudColor = Color3.fromRGB(255, 240, 215) },
	Ice = { Exposure = -0.45, Sat = -0.08, Clock = 10.5, Ambient = Color3.fromRGB(140, 150, 170), Air = Color3.fromRGB(220, 238, 255), Decay = Color3.fromRGB(150, 190, 235),
		Density = 0.36, Haze = 1.8, Glare = 0.2, Cover = 0.75, CloudColor = Color3.fromRGB(235, 245, 255) },
	Volcano = { Exposure = 0, Sat = 0, Clock = 18.1, Ambient = Color3.fromRGB(170, 120, 105), Air = Color3.fromRGB(255, 150, 100), Decay = Color3.fromRGB(120, 50, 40),
		Density = 0.42, Haze = 2.6, Glare = 0.4, Cover = 0.7, CloudColor = Color3.fromRGB(110, 90, 90) },
	Cosmos = { Exposure = -0.15, Sat = -0.12, Clock = 21.6, Ambient = Color3.fromRGB(130, 120, 165), Air = Color3.fromRGB(130, 100, 210), Decay = Color3.fromRGB(45, 25, 90),
		Density = 0.3, Haze = 1, Glare = 0, Cover = 0, CloudColor = Color3.fromRGB(150, 120, 220) },
	Forest = { Exposure = 0.1, Sat = 0.08, Clock = 17.7, Ambient = Color3.fromRGB(150, 180, 160), Air = Color3.fromRGB(255, 200, 150), Decay = Color3.fromRGB(150, 90, 140),
		Density = 0.32, Haze = 2.4, Glare = 0.7, Cover = 0.4, Rays = 0.1, CloudColor = Color3.fromRGB(225, 245, 225) },
	Candy = { Exposure = -0.35, Sat = -0.15, Clock = 13.2, Ambient = Color3.fromRGB(155, 145, 155), Air = Color3.fromRGB(255, 205, 235), Decay = Color3.fromRGB(255, 150, 200),
		Density = 0.3, Haze = 1.6, Glare = 0.2, Cover = 0.5, CloudColor = Color3.fromRGB(255, 210, 235) },
	Sky = { Exposure = -0.2, Sat = -0.05, Rays = 0.1, Clock = 6.7, Ambient = Color3.fromRGB(200, 185, 175), Air = Color3.fromRGB(255, 222, 170), Decay = Color3.fromRGB(255, 160, 120),
		Density = 0.26, Haze = 1.3, Glare = 0.9, Cover = 0.45, CloudColor = Color3.fromRGB(255, 225, 200) },
}
-- mientras una isla no tenga su música subida, suena la de otra parecida
local MUSIC_FALLBACK = { Forest = "Meadow", Candy = "Meadow", Sky = "Ice" }

-- dónde va cada "caja" emisora respecto al jugador, y su tamaño
local ANCHORS = {
	Top = { Offset = Vector3.new(0, 32, 0), Size = Vector3.new(140, 1, 140), Direction = Enum.NormalId.Bottom },
	Around = { Offset = Vector3.new(0, 6, 0), Size = Vector3.new(90, 26, 90), Direction = Enum.NormalId.Top },
	Ground = { Offset = Vector3.new(0, -3, 0), Size = Vector3.new(90, 1, 90), Direction = Enum.NormalId.Top },
}
-- MAR DE NUBES muy abajo de las islas flotantes (sigue al jugador en X/Z; el color cambia con la isla)
local seaPart, seaEmitter, seaEmitter2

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

	seaPart = Instance.new("Part")
	seaPart.Name = "MarDeNubes"
	seaPart.Anchored = true
	seaPart.CanCollide = false
	seaPart.CanQuery = false
	seaPart.CanTouch = false
	seaPart.CastShadow = false
	seaPart.Transparency = 1
	seaPart.Size = Vector3.new(800, 1, 800)
	seaPart.CFrame = CFrame.new(0, -190, 0)
	seaPart.Parent = folder
	local function cloudLayer(size, rate, transp)
		local e = Instance.new("ParticleEmitter")
		e.Texture = TEX.Soft
		e.EmissionDirection = Enum.NormalId.Top
		e.Size = NumberSequence.new(size, size * 1.3)
		e.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, transp),
			NumberSequenceKeypoint.new(0.8, transp), NumberSequenceKeypoint.new(1, 1),
		})
		e.Lifetime = NumberRange.new(25, 35)
		e.Rate = rate * rateK
		e.Speed = NumberRange.new(0.2, 0.6)
		e.SpreadAngle = Vector2.new(10, 10)
		e.RotSpeed = NumberRange.new(-3, 3)
		e.Rotation = NumberRange.new(0, 360)
		e.LightEmission = 0.15
		e.LightInfluence = 0.6
		e.Color = ColorSequence.new(Color3.new(1, 1, 1))
		e.Parent = seaPart
		return e
	end
	seaEmitter = cloudLayer(150, 16, 0.12)
	seaEmitter2 = cloudLayer(80, 12, 0.3)
	-- que el mar de nubes ya esté lleno al entrar
	seaEmitter:Emit(math.floor(300 * rateK))
	seaEmitter2:Emit(math.floor(200 * rateK))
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
	if (not id or id == "") and MUSIC_FALLBACK[theme] then
		theme = MUSIC_FALLBACK[theme]
		id = Config.Music and Config.Music[theme]
	end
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

local skyTweens = {}
local function setSky(theme)
	local def = SKIES[theme]
	if not def then
		return
	end
	for _, tw in ipairs(skyTweens) do
		tw:Cancel()
	end
	skyTweens = {}
	local info = TweenInfo.new(4, Enum.EasingStyle.Sine)
	local function tween(obj, props)
		if obj then
			local tw = TweenService:Create(obj, info, props)
			tw:Play()
			table.insert(skyTweens, tw)
		end
	end
	-- las islas claras (arena, nieve, dulces) se "queman" con el sol: bajamos la exposición y la saturación
	tween(Lighting, { ClockTime = def.Clock, OutdoorAmbient = def.Ambient, ExposureCompensation = def.Exposure or 0 })
	tween(tint, { Saturation = def.Sat or 0 })
	tween(Lighting:FindFirstChildOfClass("SunRaysEffect"), { Intensity = def.Rays or 0.03 })
	tween(Lighting:FindFirstChildOfClass("Atmosphere"), { Color = def.Air, Decay = def.Decay, Density = def.Density, Haze = def.Haze, Glare = def.Glare })
	tween(workspace.Terrain:FindFirstChildOfClass("Clouds"), { Cover = def.Cover, Color = def.CloudColor })
	if seaEmitter then
		seaEmitter.Color = ColorSequence.new(def.CloudColor)
		seaEmitter2.Color = ColorSequence.new(def.CloudColor:Lerp(def.Air, 0.4))
	end
	local sky = Lighting:FindFirstChildOfClass("Sky")
	if not sky then
		sky = Instance.new("Sky")
		sky.Parent = Lighting
	end
	sky.StarCount = theme == "Cosmos" and 6000 or 3000
	sky.MoonAngularSize = theme == "Cosmos" and 22 or 11
end

local function setTheme(theme)
	if theme == currentTheme then
		return
	end
	setMusic(theme)
	setSky(theme)
	SkyFX.SetTheme(theme)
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
	SkyFX.Init()
	local player = Players.LocalPlayer
	local lastCheck = 0
	RunService.RenderStepped:Connect(function()
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local pos = root and root.Position or workspace.CurrentCamera.Focus.Position
		for name, part in pairs(parts) do
			part.CFrame = CFrame.new(pos + ANCHORS[name].Offset)
		end
		if seaPart then
			seaPart.CFrame = CFrame.new(pos.X, -175, pos.Z)
		end
		local now = os.clock()
		if now - lastCheck > 0.5 then
			lastCheck = now
			-- en una arena del competitivo: cielo, auroras y música del tema de esa arena
			local arena = player:GetAttribute("CompArena")
			local zone = Config.Zones[zoneAt(pos.X)]
			setTheme(arena or (zone and zone.Theme) or "Meadow")
		end
	end)
end

return Ambience
