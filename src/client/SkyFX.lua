--[[
	SkyFX — espectáculos en el CIELO de cada isla (solo en el cliente).
	Cuanto más avanzada la isla, más majestuoso el cielo:
	  Pradera / Desierto → cielo normal (es el comienzo)
	  Glaciar   → una aurora boreal suave
	  Volcán    → meteoritos de fuego que cruzan el cielo
	  Cosmos    → cometas frecuentes y 2 auroras moradas
	  Bosque    → 3 auroras (verde, turquesa y violeta), espíritus de luz
	              flotando y estrellas fugaces
	  Dulce     → globos de colores que suben, auroras rosa y celeste y
	              cometas ARCOÍRIS
	  Celestial → anillos dorados gigantes girando en el cielo, auroras de
	              oro y cometas dorados
	En celulares hay menos objetos.
]]

local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local SkyFX = {}

local C = Color3.fromRGB
local SOFT = "rbxasset://textures/particles/smoke_main.dds"
local SPARK = "rbxasset://textures/particles/sparkles_main.dds"
local RAINBOW = { C(255, 80, 80), C(255, 170, 50), C(255, 235, 80), C(100, 230, 110), C(80, 170, 255), C(180, 100, 255) }

local FX = {
	Ice = {
		Aurora = { { C(80, 255, 170), C(90, 200, 255) } },
	},
	Volcano = {
		Comets = { Every = 2.6, Meteor = true, Colors = { C(255, 140, 40), C(255, 70, 20) } },
	},
	Cosmos = {
		Comets = { Every = 1.6, Colors = { C(255, 255, 255), C(170, 130, 255) } },
		Aurora = { { C(150, 90, 255), C(80, 160, 255) }, { C(255, 110, 220), C(140, 90, 255) } },
	},
	Forest = {
		Aurora = { { C(90, 255, 140), C(60, 230, 220) }, { C(60, 220, 255), C(150, 110, 255) }, { C(170, 255, 120), C(90, 255, 200) } },
		Spirits = { Count = 16, Colors = { C(170, 255, 170), C(120, 255, 230), C(255, 230, 140), C(220, 170, 255) } },
		Comets = { Every = 4, Colors = { C(220, 255, 220), C(120, 255, 200) } },
	},
	Candy = {
		Aurora = { { C(255, 140, 210), C(140, 220, 255) }, { C(255, 220, 120), C(255, 130, 190) } },
		Balloons = { Count = 18, Colors = { C(255, 90, 150), C(255, 210, 70), C(100, 200, 255), C(140, 230, 120), C(190, 120, 255), C(255, 150, 80) } },
		Comets = { Every = 2.6, Rainbow = true },
	},
	Sky = {
		Rings = { Count = 4 },
		Aurora = { { C(255, 220, 130), C(255, 170, 110) }, { C(255, 245, 190), C(255, 200, 120) } },
		Comets = { Every = 2, Colors = { C(255, 250, 220), C(255, 200, 80) } },
	},
}

local folder
local current -- { theme, objs = {}, update = {} }
local comets = {}
local k = 1 -- 0.5 en celular
local rng = Random.new()

local function part(props)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for key, v in pairs(props) do
		p[key] = v
	end
	p.Parent = props.Parent or folder
	return p
end

local function seqColors(cols)
	if #cols == 1 then
		return ColorSequence.new(cols[1])
	end
	local kps = {}
	for i, c in ipairs(cols) do
		table.insert(kps, ColorSequenceKeypoint.new((i - 1) / (#cols - 1), c))
	end
	return ColorSequence.new(kps)
end

---------------------------------------------------------------------------
-- AURORAS: cintas de luz gigantes que ondulan en el cielo
---------------------------------------------------------------------------
local function makeAurora(fx, list)
	local base = part({ Name = "Aurora", Size = Vector3.one, Transparency = 1 })
	local beams = {}
	for i, cols in ipairs(list) do
		local side = i % 2 == 1 and -1 or 1
		local dist = 150 + i * 35
		local a0 = Instance.new("Attachment")
		a0.Position = Vector3.new(-280, 85 + i * 10, side * dist)
		a0.Parent = base
		local a1 = Instance.new("Attachment")
		a1.Position = Vector3.new(280, 95 + i * 8, side * dist)
		a1.Parent = base
		local beam = Instance.new("Beam")
		beam.Attachment0 = a0
		beam.Attachment1 = a1
		beam.Texture = SOFT
		beam.TextureMode = Enum.TextureMode.Stretch -- una sola cinta continua (con Wrap salían "bolas")
		beam.TextureLength = 1
		beam.TextureSpeed = 0.15
		beam.Color = seqColors(cols)
		beam.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.15, 0.3),
			NumberSequenceKeypoint.new(0.85, 0.3), NumberSequenceKeypoint.new(1, 1),
		})
		beam.Width0 = 70
		beam.Width1 = 90
		beam.LightEmission = 1
		beam.LightInfluence = 0
		beam.Brightness = 8
		beam.Segments = 40
		beam.FaceCamera = true
		beam.Parent = base
		table.insert(beams, { beam = beam, ph = i * 1.7 })
	end
	table.insert(fx.objs, base)
	table.insert(fx.update, function(t, pos)
		base.CFrame = CFrame.new(pos.X, pos.Y, pos.Z)
		for _, b in ipairs(beams) do
			b.beam.CurveSize0 = math.sin(t * 0.25 + b.ph) * 90
			b.beam.CurveSize1 = math.cos(t * 0.2 + b.ph) * 90
			b.beam.Width0 = 70 + math.sin(t * 0.5 + b.ph) * 20
		end
	end)
end

---------------------------------------------------------------------------
-- COMETAS / METEORITOS / ESTRELLAS FUGACES
---------------------------------------------------------------------------
local function launchComet(def, pos)
	local cols = def.Rainbow and { RAINBOW[rng:NextInteger(1, #RAINBOW)], RAINBOW[rng:NextInteger(1, #RAINBOW)] } or def.Colors
	local ang = rng:NextNumber(0, math.pi * 2)
	local across = Vector3.new(math.cos(ang), 0, math.sin(ang))
	local side = Vector3.new(-across.Z, 0, across.X)
	local start = pos + across * -240 + side * rng:NextNumber(-140, 140) + Vector3.new(0, rng:NextNumber(110, 180), 0)
	local finish = start + across * (def.Meteor and 330 or 480) + Vector3.new(0, def.Meteor and -170 or -70, 0)
	local size = def.Meteor and 4 or 2.6
	local head = part({ Name = "Cometa", Shape = Enum.PartType.Ball, Size = Vector3.one * size, Material = Enum.Material.Neon, Color = cols[1],
		CFrame = CFrame.new(start) })
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, size * 0.45, 0)
	a0.Parent = head
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -size * 0.45, 0)
	a1.Parent = head
	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Lifetime = def.Meteor and 0.9 or 1.3
	trail.Color = ColorSequence.new(cols[1], cols[2] or cols[1])
	trail.Transparency = NumberSequence.new(0, 1)
	trail.WidthScale = NumberSequence.new(1, 0)
	trail.LightEmission = 1
	trail.FaceCamera = true
	trail.Parent = head
	local sparks = Instance.new("ParticleEmitter")
	sparks.Texture = SPARK
	sparks.Color = ColorSequence.new(cols[2] or cols[1])
	sparks.Size = NumberSequence.new(size * 0.6, 0)
	sparks.Lifetime = NumberRange.new(0.6, 1)
	sparks.Rate = 40
	sparks.Speed = NumberRange.new(1, 3)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.LightEmission = 1
	sparks.Parent = head
	table.insert(comets, { head = head, start = start, finish = finish, t0 = os.clock(), dur = rng:NextNumber(2.2, 3.2) * (def.Meteor and 0.8 or 1) })
end

---------------------------------------------------------------------------
-- ESPÍRITUS DE LUZ (Bosque): esferas brillantes que flotan entre los árboles y el cielo
---------------------------------------------------------------------------
local function makeSpirits(fx, def, pos)
	local list = {}
	local function place(sp, p)
		local a, r = rng:NextNumber(0, math.pi * 2), rng:NextNumber(40, 170)
		sp.home = p + Vector3.new(math.cos(a) * r, rng:NextNumber(25, 100), math.sin(a) * r)
	end
	for i = 1, math.floor(def.Count * k) do
		local col = def.Colors[(i - 1) % #def.Colors + 1]
		local size = rng:NextNumber(2.5, 5.5)
		local ball = part({ Name = "Espiritu", Shape = Enum.PartType.Ball, Size = Vector3.one * size, Material = Enum.Material.Neon,
			Color = col, Transparency = 0.15 })
		local glow = Instance.new("ParticleEmitter")
		glow.Texture = SOFT
		glow.Color = ColorSequence.new(col)
		glow.Size = NumberSequence.new(size * 1.6, size * 2.4)
		glow.Transparency = NumberSequence.new(0.6, 1)
		glow.Lifetime = NumberRange.new(1, 1.5)
		glow.Rate = 3
		glow.Speed = NumberRange.new(0)
		glow.LightEmission = 1
		glow.LockedToPart = true
		glow.Parent = ball
		local sp = { ball = ball, ph = rng:NextNumber(0, 10) }
		place(sp, pos)
		table.insert(list, sp)
		table.insert(fx.objs, ball)
	end
	table.insert(fx.update, function(t, p)
		for _, sp in ipairs(list) do
			if (sp.home - p).Magnitude > 230 then
				place(sp, p)
			end
			sp.ball.CFrame = CFrame.new(sp.home + Vector3.new(math.sin(t * 0.3 + sp.ph) * 12, math.sin(t * 0.7 + sp.ph) * 5, math.cos(t * 0.25 + sp.ph) * 12))
		end
	end)
end

---------------------------------------------------------------------------
-- GLOBOS (Reino Dulce): suben despacio meciéndose
---------------------------------------------------------------------------
local function makeBalloons(fx, def, pos)
	local list = {}
	local function place(b, p, anyHeight)
		local a, r = rng:NextNumber(0, math.pi * 2), rng:NextNumber(35, 160)
		b.x, b.z = p.X + math.cos(a) * r, p.Z + math.sin(a) * r
		b.y = p.Y + (anyHeight and rng:NextNumber(0, 140) or -10)
		b.speed = rng:NextNumber(3, 6)
	end
	for i = 1, math.floor(def.Count * k) do
		local col = def.Colors[(i - 1) % #def.Colors + 1]
		local size = rng:NextNumber(3.5, 5)
		local ball = part({ Name = "Globo", Shape = Enum.PartType.Ball, Size = Vector3.new(size, size * 1.15, size), Material = Enum.Material.SmoothPlastic,
			Color = col, Reflectance = 0.15 })
		local knot = part({ Name = "Nudo", Size = Vector3.new(0.6, 0.5, 0.6), Color = col, Material = Enum.Material.SmoothPlastic })
		local str = part({ Name = "Hilo", Size = Vector3.new(0.08, 5, 0.08), Color = C(250, 250, 250), Material = Enum.Material.SmoothPlastic })
		local b = { ball = ball, knot = knot, str = str, size = size, ph = rng:NextNumber(0, 10) }
		place(b, pos, true)
		table.insert(list, b)
		table.insert(fx.objs, ball)
		table.insert(fx.objs, knot)
		table.insert(fx.objs, str)
	end
	local last = os.clock()
	table.insert(fx.update, function(t, p)
		local dt = math.min(0.1, t - last)
		last = t
		for _, b in ipairs(list) do
			b.y += b.speed * dt
			local dx, dz = b.x - p.X, b.z - p.Z
			if b.y > p.Y + 170 or dx * dx + dz * dz > 220 * 220 then
				place(b, p)
			end
			local sway = math.sin(t * 1.1 + b.ph) * 0.15
			local cf = CFrame.new(b.x + math.sin(t * 0.6 + b.ph) * 3, b.y, b.z) * CFrame.Angles(0, 0, sway)
			b.ball.CFrame = cf
			b.knot.CFrame = cf * CFrame.new(0, -b.size * 0.6, 0)
			b.str.CFrame = cf * CFrame.new(0, -b.size * 0.6 - 2.7, 0)
		end
	end)
end

---------------------------------------------------------------------------
-- ANILLOS DORADOS (Palacio Celestial): aros gigantes de cubos de luz girando
---------------------------------------------------------------------------
local function makeRings(fx, def, pos)
	local list = {}
	local function place(r, p)
		local a, d = rng:NextNumber(0, math.pi * 2), rng:NextNumber(70, 170)
		r.home = p + Vector3.new(math.cos(a) * d, rng:NextNumber(55, 110), math.sin(a) * d)
	end
	for i = 1, math.max(2, math.floor(def.Count * k)) do
		local center = part({ Name = "Anillo", Size = Vector3.one, Transparency = 1 })
		local radius = rng:NextNumber(16, 28)
		local n = 26
		for j = 0, n - 1 do
			local ang = j / n * math.pi * 2
			local cube = Instance.new("Part")
			cube.Anchored = false
			cube.CanCollide = false
			cube.CanQuery = false
			cube.CanTouch = false
			cube.CastShadow = false
			cube.Massless = true
			cube.Size = Vector3.new(3.2, 3.2, 3.2)
			cube.Material = Enum.Material.Neon
			cube.Color = j % 3 == 0 and C(255, 250, 220) or C(255, 205, 80)
			cube.CFrame = center.CFrame * CFrame.Angles(0, ang, 0) * CFrame.new(radius, 0, 0)
			cube.Parent = center
			local w = Instance.new("WeldConstraint")
			w.Part0 = center
			w.Part1 = cube
			w.Parent = cube
		end
		local sparkle = Instance.new("ParticleEmitter")
		sparkle.Texture = SPARK
		sparkle.Color = ColorSequence.new(C(255, 240, 170))
		sparkle.Size = NumberSequence.new(2.5, 0)
		sparkle.Lifetime = NumberRange.new(1, 2)
		sparkle.Rate = 12
		sparkle.Speed = NumberRange.new(0.5, 2)
		sparkle.SpreadAngle = Vector2.new(180, 180)
		sparkle.LightEmission = 1
		sparkle.Shape = Enum.ParticleEmitterShape.Box
		center.Size = Vector3.new(radius * 2, 1, radius * 2)
		sparkle.Parent = center
		local r = { center = center, ph = rng:NextNumber(0, 10), tilt = rng:NextNumber(0.3, 1.1) }
		place(r, pos)
		table.insert(list, r)
		table.insert(fx.objs, center)
	end
	table.insert(fx.update, function(t, p)
		for _, r in ipairs(list) do
			if (r.home - p).Magnitude > 240 then
				place(r, p)
			end
			r.center.CFrame = CFrame.new(r.home + Vector3.new(0, math.sin(t * 0.5 + r.ph) * 4, 0))
				* CFrame.Angles(r.tilt, t * 0.25 + r.ph, 0) * CFrame.Angles(0, t * 0.4, 0)
		end
	end)
end

---------------------------------------------------------------------------
local function clearFX()
	if current then
		for _, o in ipairs(current.objs) do
			o:Destroy()
		end
	end
	current = nil
end

function SkyFX.SetTheme(theme, pos)
	if current and current.theme == theme then
		return
	end
	clearFX()
	local def = FX[theme]
	current = { theme = theme, objs = {}, update = {}, def = def, nextComet = os.clock() + 1 }
	if not def then
		return
	end
	pos = pos or workspace.CurrentCamera.Focus.Position
	if def.Aurora then
		makeAurora(current, def.Aurora)
	end
	if def.Spirits then
		makeSpirits(current, def.Spirits, pos)
	end
	if def.Balloons then
		makeBalloons(current, def.Balloons, pos)
	end
	if def.Rings then
		makeRings(current, def.Rings, pos)
	end
end

function SkyFX.Init()
	if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
		k = 0.5
	end
	folder = Instance.new("Folder")
	folder.Name = "CieloMagico"
	folder.Parent = workspace
	local player = Players.LocalPlayer
	RunService.RenderStepped:Connect(function()
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local pos = root and root.Position or workspace.CurrentCamera.Focus.Position
		local t = os.clock()
		if current then
			for _, fn in ipairs(current.update) do
				fn(t, pos)
			end
			local cdef = current.def and current.def.Comets
			if cdef and t >= current.nextComet then
				current.nextComet = t + cdef.Every / k * rng:NextNumber(0.6, 1.4)
				launchComet(cdef, pos)
			end
		end
		-- mover cometas en vuelo
		for i = #comets, 1, -1 do
			local c = comets[i]
			local a = (t - c.t0) / c.dur
			if a >= 1 then
				c.head:Destroy()
				table.remove(comets, i)
			else
				c.head.CFrame = CFrame.lookAt(c.start:Lerp(c.finish, a), c.finish)
				c.head.Transparency = a > 0.85 and (a - 0.85) / 0.15 or 0
			end
		end
	end)
end

return SkyFX
