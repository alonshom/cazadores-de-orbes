--[[
	FotoEstudio — HERRAMIENTA SOLO PARA STUDIO (el juego no la usa).
	Arma una "sala de fotos" blanca lejos del mapa con TODAS las mascotas, skins de
	mascota, armas, skins de arma y personajes genéricos de Roblox, cada uno en su
	pedestal, y devuelve la lista de tomas (dónde poner la cámara para cada foto).

	Uso (en Studio, modo EDICIÓN, desde la barra de comandos o el MCP):
		local F = require(game.StarterPlayer.StarterPlayerScripts.Client.FotoEstudio)
		local tomas = F.Armar()          -- arma todo y devuelve { {Nombre, Tipo, Camara = CFrame, Foco = Vector3}, ... }
		F.Camara(tomas[1])               -- mueve la cámara de Studio a esa toma
		F.Borrar()                       -- borra la sala de fotos
	Los personajes genéricos usan HumanoidDescription SIN ropa ni accesorios del catálogo
	(solo colores de piel/cuerpo distintos); si Studio no deja crearlos en edición,
	F.Armar los salta y avisa: entonces corre F.Personajes() durante Play (servidor).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local F = {}
local ORIGIN = Vector3.new(0, 900, 6000)
local GAP = 16 -- distancia entre pedestales
local PER_ROW = 10
local rgb = Color3.fromRGB

local function part(props, parent)
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in pairs(props) do
		p[k] = v
	end
	p.Parent = parent
	return p
end

local function sign(parent, pos, text, color)
	local p = part({ Name = "Cartel", Size = Vector3.new(10, 1.6, 0.3), CFrame = CFrame.new(pos), Color = rgb(30, 30, 45),
		Material = Enum.Material.SmoothPlastic, CanCollide = false }, parent)
	local g = Instance.new("SurfaceGui")
	g.Face = Enum.NormalId.Front
	g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	g.PixelsPerStud = 40
	g.LightInfluence = 0
	g.Parent = p
	local l = Instance.new("TextLabel")
	l.Size = UDim2.fromScale(1, 1)
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.FredokaOne
	l.TextScaled = true
	l.TextColor3 = color or Color3.new(1, 1, 1)
	l.Text = text
	l.Parent = g
	-- el texto mira hacia la cámara (−Z del cartel)
	p.CFrame = CFrame.lookAt(pos, pos - Vector3.new(0, 0, 1))
	return p
end

local root
local tomas = {}
local index = 0

-- coloca un modelo centrado sobre el siguiente pedestal y guarda la toma
local function place(model, nombre, tipo, extraDist)
	index += 1
	local row = (index - 1) // PER_ROW
	local col = (index - 1) % PER_ROW
	local base = ORIGIN + Vector3.new(col * GAP, 0, row * GAP * 1.6)
	part({ Name = "Pedestal", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1, 9, 9), CFrame = CFrame.new(base + Vector3.new(0, 0.5, 0))
		* CFrame.Angles(0, 0, math.pi / 2), Color = rgb(245, 245, 250), Material = Enum.Material.SmoothPlastic }, root)
	sign(root, base + Vector3.new(0, 0.8, -5.2), nombre)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
		end
	end
	model.Parent = root
	local cf, size = model:GetBoundingBox()
	local bottom = cf.Position.Y - size.Y / 2
	model:PivotTo(model:GetPivot() + (base + Vector3.new(0, 1, 0) - Vector3.new(cf.Position.X, bottom, cf.Position.Z)))
	cf, size = model:GetBoundingBox()
	local foco = cf.Position
	local r = math.max(size.Magnitude / 2, 2)
	local d = r / math.tan(math.rad(22)) * (extraDist or 1.05)
	local dir = Vector3.new(-0.45, 0.3, -1).Unit -- de frente (−Z), un poco de lado y desde arriba
	table.insert(tomas, { Nombre = nombre, Tipo = tipo, Foco = foco, Camara = CFrame.lookAt(foco + dir * d, foco) })
end

local function buildRoom(n)
	local rows = math.max(1, math.ceil(n / PER_ROW))
	local w, depth = PER_ROW * GAP + 40, rows * GAP * 1.6 + 60
	local c = ORIGIN + Vector3.new((PER_ROW - 1) * GAP / 2, 0, (rows - 1) * GAP * 0.8)
	part({ Name = "Piso", Size = Vector3.new(w, 1, depth), CFrame = CFrame.new(c - Vector3.new(0, 0.5, 0)), Color = rgb(235, 238, 245),
		Material = Enum.Material.SmoothPlastic }, root)
	part({ Name = "Fondo", Size = Vector3.new(w, 80, 1), CFrame = CFrame.new(c + Vector3.new(0, 40, depth / 2)), Color = rgb(200, 225, 255),
		Material = Enum.Material.SmoothPlastic }, root)
	local light = part({ Name = "Luz", Size = Vector3.one, CFrame = CFrame.new(c + Vector3.new(0, 60, -40)), Transparency = 1, CanCollide = false }, root)
	local pl = Instance.new("PointLight")
	pl.Range = 60
	pl.Brightness = 1.5
	pl.Parent = light
end

local function petList()
	local ids = {}
	for id in pairs(Config.Pets) do
		table.insert(ids, id)
	end
	table.sort(ids, function(a, b)
		local ra, rb = Config.Rarities[Config.Pets[a].Rarity].Order, Config.Rarities[Config.Pets[b].Rarity].Order
		if ra ~= rb then
			return ra < rb
		end
		return a < b
	end)
	return ids
end

function F.Borrar()
	local old = workspace:FindFirstChild("FotoEstudio")
	if old then
		old:Destroy()
	end
	tomas, index = {}, 0
end

-- personajes genéricos (sin ropa ni accesorios del catálogo: solo colores de cuerpo)
local GENERIC = {
	{ "Personaje genérico 1", rgb(255, 204, 153), rgb(13, 105, 172), rgb(40, 127, 71) },
	{ "Personaje genérico 2", rgb(160, 95, 53), rgb(196, 40, 28), rgb(27, 42, 53) },
	{ "Personaje genérico 3", rgb(234, 184, 146), rgb(255, 176, 0), rgb(99, 95, 98) },
	{ "Personaje genérico 4", rgb(86, 66, 54), rgb(107, 50, 124), rgb(17, 17, 17) },
	{ "Personaje genérico 5", rgb(253, 234, 141), rgb(0, 143, 156), rgb(91, 93, 105) },
	{ "Personaje genérico 6", rgb(204, 142, 105), rgb(255, 102, 204), rgb(242, 243, 243) },
}
function F.Personajes()
	local made = 0
	for _, g in ipairs(GENERIC) do
		local desc = Instance.new("HumanoidDescription")
		desc.HeadColor, desc.LeftArmColor, desc.RightArmColor = g[2], g[2], g[2]
		desc.TorsoColor = g[3]
		desc.LeftLegColor, desc.RightLegColor = g[4], g[4]
		local ok, model = pcall(Players.CreateHumanoidModelFromDescription, Players, desc, Enum.HumanoidRigType.R15)
		if ok and model then
			model.Name = g[1]
			place(model, g[1], "Personaje", 1.1)
			made += 1
		else
			warn("[FotoEstudio] No se pudo crear " .. g[1] .. " (córrelo en Play/servidor): " .. tostring(model))
			break
		end
	end
	return made
end

function F.Armar(opts)
	opts = opts or {}
	F.Borrar()
	root = Instance.new("Folder")
	root.Name = "FotoEstudio"
	root.Parent = workspace
	local PetVisuals = require(script.Parent.PetVisuals)
	local Combat
	pcall(function()
		Combat = require(game:GetService("ServerScriptService").Server.CombatService)
	end)
	local pets = petList()
	local skinIds = {}
	for id in pairs(Config.Skins) do
		table.insert(skinIds, id)
	end
	table.sort(skinIds)
	local weapons = {}
	for _, w in ipairs(Config.Weapons) do
		table.insert(weapons, w)
	end
	for _, w in ipairs(Config.CompWeapons or {}) do
		table.insert(weapons, { Id = "Comp_" .. w.Id, Name = w.Name .. " (competitivo)", Icon = w.Icon, Damage = w.Damage, Style = w.Style, Color = w.Color,
			Neon = w.Neon })
	end
	buildRoom(#pets * 2 + #skinIds + #weapons + #Config.WeaponSkins + #GENERIC)

	-- 1) mascotas (normal y dorada)
	for _, id in ipairs(pets) do
		for _, golden in ipairs({ false, true }) do
			local holder = Instance.new("Folder")
			local m = PetVisuals.BuildModel(holder, id, golden, nil)
			if m then
				place(m, Config.Pets[id].Icon .. " " .. Config.Pets[id].Name .. (golden and " ✨ Dorada" or ""), "Mascota")
			end
			holder:Destroy()
		end
	end
	-- 2) skins de mascota (puestas en el Zorrito para comparar)
	local skinPet = opts.SkinPet or "Fox"
	for _, sid in ipairs(skinIds) do
		local holder = Instance.new("Folder")
		local m = PetVisuals.BuildModel(holder, skinPet, false, sid)
		if m then
			local sk = Config.Skins[sid]
			place(m, (sk.Icon or "") .. " Skin " .. sk.Name, "SkinMascota")
		end
		holder:Destroy()
	end
	-- 3) armas y 4) skins de arma (en la Espada de Hierro)
	if Combat and Combat.BuildTool then
		local function toolModel(def, skin, nombre, tipo)
			local ok, tool = pcall(Combat.BuildTool, def, skin)
			if not ok or not tool then
				warn("[FotoEstudio] arma " .. tostring(def.Id) .. ": " .. tostring(tool))
				return
			end
			local m = Instance.new("Model")
			m.Name = nombre
			for _, ch in ipairs(tool:GetChildren()) do
				ch.Parent = m
			end
			tool:Destroy()
			m.PrimaryPart = m:FindFirstChild("Handle")
			-- de pie, con la hoja hacia arriba
			if m.PrimaryPart then
				m:PivotTo(CFrame.new(m.PrimaryPart.Position) * CFrame.Angles(0, math.pi / 2, 0))
			end
			place(m, nombre, tipo, 0.9)
		end
		for _, w in ipairs(weapons) do
			toolModel(w, nil, (w.Icon or "") .. " " .. w.Name, "Arma")
		end
		local base = Config.Weapons[2] or Config.Weapons[1]
		for _, sk in ipairs(Config.WeaponSkins) do
			toolModel(base, sk, (sk.Icon or "") .. " Skin de arma " .. sk.Name, "SkinArma")
		end
	else
		warn("[FotoEstudio] No pude cargar CombatService (las armas se saltan)")
	end
	-- 5) personajes genéricos
	F.Personajes()
	print(("[FotoEstudio] %d tomas listas en workspace.FotoEstudio"):format(#tomas))
	return tomas
end

-- mueve la cámara de Studio a una toma (número o tabla)
function F.Camara(t)
	if type(t) == "number" then
		t = tomas[t]
	end
	if not t then
		return false
	end
	local cam = workspace.CurrentCamera
	cam.CameraType = Enum.CameraType.Scriptable
	cam.FieldOfView = 45
	cam.CFrame = t.Camara
	cam.Focus = CFrame.new(t.Foco)
	return true
end

function F.Tomas()
	return tomas
end

return F
