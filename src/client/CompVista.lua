--[[
	CompVista — 🎥 cámara del competitivo (v25)

	• El jugador elige: PRIMERA persona o TERCERA persona (tecla V o botón 🎥).
	• En primera persona se ven tus BRAZOS de bloques con el arma (una copia local
	  del arma que tienes en la mano) con animaciones:
	    sacar el arma, disparo (retroceso), recarga, inspeccionar (F), golpe,
	    balanceo al caminar, deslizarse y apuntar (el arma va al centro).
	Todo esto es solo visual y solo lo ves tú.
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local Vista = {}
local player = Players.LocalPlayer

Vista.FirstPerson = false -- lo que eligió el jugador
local savedMax -- zoom máximo antes de entrar en primera persona
local active = false -- ¿estamos en una partida?

local vm -- { model, parts = { {p, off} }, handle, rArm, lArm, tool, style }
local kick, kickTarget = 0, 0
local swingT0, swingStyle
local equipT0 = 0
local inspectT0
local reloadT0, reloadLen
local bobT = 0
local sway = Vector2.zero
local slideUntil = 0
local aimK = 0 -- 0 = cadera, 1 = apuntando

-- tamaño del arma que ves (la copia se achica para que no tape la pantalla)
local VM_SCALE = { gun = 0.4, melee = 0.55, Fists = 0.7, Pistol = 0.55, Revolver = 0.5 }
local GUN_STYLES = { Rifle = true, Shotgun = true, Sniper = true, Launcher = true, Pistol = true, Revolver = true, Blaster = true, Cannon = true,
	Bow = true, Staff = true }

local function destroyVm()
	if vm and vm.model then
		vm.model:Destroy()
	end
	vm = nil
end

local function armColor()
	local ch = player.Character
	local arm = ch and (ch:FindFirstChild("RightLowerArm") or ch:FindFirstChild("Right Arm"))
	return arm and arm:IsA("BasePart") and arm.Color or Color3.fromRGB(255, 220, 180)
end

local function sleeveColor()
	local ch = player.Character
	local arm = ch and (ch:FindFirstChild("RightUpperArm") or ch:FindFirstChild("Right Arm"))
	return arm and arm:IsA("BasePart") and arm.Color or Color3.fromRGB(80, 120, 220)
end

-- copia local del arma (todas las piezas ancladas; se mueven juntas cada cuadro)
local function buildVm(tool)
	destroyVm()
	local handle = tool:FindFirstChild("Handle")
	if not handle then
		return
	end
	local model = Instance.new("Model")
	model.Name = "CompVistaArma"
	local parts = {}
	local copy = tool:Clone()
	local hCopy = copy:FindFirstChild("Handle")
	local st = tool:GetAttribute("CompStyle") or ""
	local S = VM_SCALE[st] or (GUN_STYLES[st] and VM_SCALE.gun or VM_SCALE.melee)
	for _, d in ipairs(copy:GetDescendants()) do
		if d:IsA("Script") or d:IsA("LocalScript") or d:IsA("Sound") or d:IsA("WeldConstraint") or d:IsA("Weld") or d:IsA("Trail") then
			d:Destroy()
		end
	end
	for _, d in ipairs(copy:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.CastShadow = false
			local off = hCopy.CFrame:ToObjectSpace(d.CFrame)
			d.Size *= S
			table.insert(parts, { p = d, off = CFrame.new(off.Position * S) * off.Rotation })
		end
	end
	-- 🔫🔫 Pistolas Gemelas: una en cada mano
	local parts2
	if tool:GetAttribute("CompWeapon") == "TwinPistols" then
		parts2 = {}
		for _, it in ipairs(parts) do
			local c = it.p:Clone()
			c.Parent = copy
			table.insert(parts2, { p = c, off = it.off })
		end
	end
	for _, d in ipairs(copy:GetChildren()) do
		d.Parent = model
	end
	copy:Destroy()
	local function arm(name, color, size)
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.Color = color
		p.Material = Enum.Material.SmoothPlastic
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.Parent = model
		return p
	end
	local skin, sleeve = armColor(), sleeveColor()
	vm = {
		model = model, parts = parts, parts2 = parts2, handle = hCopy, tool = tool, style = st, scale = S,
		rArm = arm("BrazoDerecho", sleeve, Vector3.new(0.42, 0.42, 2.2)), rHand = arm("ManoDerecha", skin, Vector3.new(0.4, 0.4, 0.4)),
		lArm = arm("BrazoIzquierdo", sleeve, Vector3.new(0.42, 0.42, 2.2)), lHand = arm("ManoIzquierda", skin, Vector3.new(0.4, 0.4, 0.4)),
	}
	model.Parent = workspace.CurrentCamera
	equipT0 = os.clock()
	inspectT0, reloadT0 = nil, nil
end

-- brazo de bloques entre el hombro y la mano
local function placeArm(armPart, handPart, shoulder, hand)
	local d = hand - shoulder
	if d.Magnitude < 0.05 then
		d = Vector3.new(0, 0, -1)
	end
	local len = math.clamp(d.Magnitude, 0.5, 3.2)
	local dir = d.Unit
	local up = math.abs(dir.Y) > 0.95 and Vector3.xAxis or Vector3.yAxis
	armPart.Size = Vector3.new(armPart.Size.X, armPart.Size.Y, len)
	armPart.CFrame = CFrame.lookAt(hand - dir * len / 2, hand, up)
	handPart.CFrame = CFrame.lookAt(hand, hand + dir, up)
end

local function setRealToolHidden(tool, hidden)
	if not tool then
		return
	end
	for _, d in ipairs(tool:GetDescendants()) do
		if d:IsA("BasePart") then
			d.LocalTransparencyModifier = hidden and 1 or 0
		end
	end
end

local function easeOut(u)
	return 1 - (1 - u) * (1 - u)
end

---------------------------------------------------------------------------
-- Cámara: primera o tercera persona
---------------------------------------------------------------------------
local function applyCamera()
	if active and Vista.FirstPerson then
		savedMax = savedMax or player.CameraMaxZoomDistance
		player.CameraMaxZoomDistance = 0.5
		player.CameraMinZoomDistance = 0.5
	else
		if savedMax then
			player.CameraMaxZoomDistance = savedMax
			savedMax = nil
			if active then
				-- empuja la cámara hacia atrás (tercera persona)
				player.CameraMinZoomDistance = 12
				task.delay(0.1, function()
					player.CameraMinZoomDistance = 0.5
				end)
			end
		end
		player.CameraMinZoomDistance = 0.5
	end
end

function Vista.SetActive(on)
	if active == on then
		return
	end
	active = on
	applyCamera()
	if not on then
		destroyVm()
	end
end

function Vista.Toggle()
	Vista.FirstPerson = not Vista.FirstPerson
	applyCamera()
	return Vista.FirstPerson
end

-- ¿la cámara está dentro de la cabeza?
function Vista.IsFirstPerson()
	local ch = player.Character
	local head = ch and ch:FindFirstChild("Head")
	local cam = workspace.CurrentCamera
	return head ~= nil and (cam.CFrame.Position - head.Position).Magnitude < 1.6
end

---------------------------------------------------------------------------
-- Animaciones que pide CompUI
---------------------------------------------------------------------------
function Vista.Fire(strength)
	kickTarget = math.min(1.4, kickTarget + (strength or 1))
end
function Vista.Swing(style)
	swingT0, swingStyle = os.clock(), style
end
function Vista.Reload(len)
	if len and len > 0 then
		reloadT0, reloadLen = os.clock(), len
		inspectT0 = nil
	else
		reloadT0 = nil
	end
end
function Vista.Inspect()
	if not reloadT0 then
		inspectT0 = os.clock()
	end
end
function Vista.Slide(len)
	slideUntil = os.clock() + (len or 0.75)
end
function Vista.Equip()
	equipT0 = os.clock()
	inspectT0, reloadT0 = nil, nil
end

---------------------------------------------------------------------------
-- Cada cuadro
---------------------------------------------------------------------------
-- aiming: si apunta (clic derecho); show: si hay que mostrar los brazos
function Vista.Step(dt, aiming, show)
	local ch = player.Character
	local tool = ch and ch:FindFirstChildOfClass("Tool")
	local fp = active and Vista.IsFirstPerson()
	if not (fp and show and tool and tool:GetAttribute("CompWeapon")) then
		if vm then
			setRealToolHidden(vm.tool, false)
			destroyVm()
		end
		return
	end
	if not vm or vm.tool ~= tool then
		if vm then
			setRealToolHidden(vm.tool, false)
		end
		buildVm(tool)
		if not vm then
			return
		end
	end
	setRealToolHidden(tool, true)
	local cam = workspace.CurrentCamera
	local t = os.clock()
	local style = tool:GetAttribute("CompStyle") or ""
	local gun = GUN_STYLES[style] == true
	-- suavizados
	kick += (kickTarget - kick) * math.min(1, dt * 30)
	kickTarget = math.max(0, kickTarget - dt * 9)
	aimK += ((aiming and gun) and 1 - aimK or -aimK) * math.min(1, dt * 14)
	local md = UserInputService:GetMouseDelta()
	sway = sway:Lerp(Vector2.new(math.clamp(md.X, -30, 30), math.clamp(md.Y, -30, 30)), math.min(1, dt * 10))
	local hum = ch:FindFirstChildOfClass("Humanoid")
	local root = ch:FindFirstChild("HumanoidRootPart")
	local speed = root and Vector3.new(root.AssemblyLinearVelocity.X, 0, root.AssemblyLinearVelocity.Z).Magnitude or 0
	local grounded = hum and hum.FloorMaterial ~= Enum.Material.Air
	if grounded and speed > 2 then
		bobT += dt * math.clamp(speed / 2.2, 4, 14)
	end
	local bobAmt = grounded and math.clamp(speed / 18, 0, 1.3) * (1 - aimK * 0.85) or 0
	-- posición base: a la derecha (cadera) o al centro (apuntando)
	local pistol = style == "Pistol" or style == "Revolver"
	local hip = pistol and CFrame.new(0.55, -0.48, -1.75) or (gun and CFrame.new(0.7, -0.62, -1.7) or CFrame.new(0.95, -0.9, -1.5))
	-- apuntando: el arma va al centro pero un poco abajo (no tapa la mira)
	local ads = CFrame.new(0, pistol and -0.5 or -0.6, -1.35)
	local base = hip:Lerp(ads, aimK)
	local off = CFrame.new(math.sin(bobT) * 0.07 * bobAmt, -math.abs(math.cos(bobT)) * 0.06 * bobAmt, 0)
		* CFrame.Angles(math.rad(sway.Y * 0.12), math.rad(sway.X * 0.12), math.rad(-sway.X * 0.08))
	-- sacar el arma: sube desde abajo
	local eu = math.clamp((t - equipT0) / 0.3, 0, 1)
	off = off * CFrame.new(0, -(1 - easeOut(eu)) * 1.4, 0) * CFrame.Angles(math.rad(-(1 - easeOut(eu)) * 40), 0, 0)
	-- retroceso al disparar
	off = off * CFrame.new(0, 0, kick * 0.32) * CFrame.Angles(math.rad(kick * 7), 0, 0)
	-- deslizándote: el arma se inclina
	if t < slideUntil then
		off = off * CFrame.Angles(0, 0, math.rad(14))
	end
	-- recarga: baja, gira y vuelve
	local leftAt -- adónde va la mano izquierda (nil = sujeta el arma)
	if reloadT0 then
		local u = (t - reloadT0) / reloadLen
		if u >= 1 then
			reloadT0 = nil
		else
			local dip = math.sin(math.clamp(u, 0, 1) * math.pi)
			off = off * CFrame.new(0, -dip * 0.55, 0) * CFrame.Angles(math.rad(-dip * 18), 0, math.rad(dip * 38))
			leftAt = u > 0.2 and u < 0.75 and (cam.CFrame * CFrame.new(0.2, -1.9 + math.sin(u * 12) * 0.15, -1.4)).Position or nil
		end
	end
	-- inspeccionar (F): gira el arma para lucirla
	if inspectT0 then
		local u = (t - inspectT0) / 2.2
		if u >= 1 or aiming then
			inspectT0 = nil
		else
			local k = math.sin(math.clamp(u, 0, 1) * math.pi)
			local spin = u > 0.45 and u < 0.85 and math.sin((u - 0.45) / 0.4 * math.pi) or 0
			off = off * CFrame.new(-k * 0.6, k * 0.25, k * 0.25) * CFrame.Angles(math.rad(k * 10), math.rad(k * 60), math.rad(spin * 50))
		end
	end
	-- golpe cuerpo a cuerpo
	if swingT0 then
		local u = (t - swingT0) / (swingStyle == "Punch" and 0.22 or 0.32)
		if u >= 1 then
			swingT0 = nil
		elseif swingStyle == "Punch" or swingStyle == "Thrust" then
			local k = math.sin(u * math.pi)
			off = off * CFrame.new(-k * 0.5, k * 0.2, -k * 1.1)
		else
			local k = math.sin(u * math.pi)
			off = off * CFrame.new(-k * 1.1, k * 0.3, -k * 0.3) * CFrame.Angles(math.rad(-k * 30), math.rad(k * 35), math.rad(k * 55))
		end
	end
	-- el cañón (+Y del arma) mira hacia adelante; lo de arriba del arma (-Z) queda arriba
	local orient = gun and (CFrame.Angles(-math.pi / 2, 0, 0) * CFrame.Angles(0, math.pi, 0))
		or (CFrame.Angles(-math.rad(50), 0, 0) * CFrame.Angles(0, math.pi, 0) * CFrame.Angles(0, 0, math.rad(-12)))
	if style == "Fists" then
		orient = CFrame.Angles(-math.pi / 2, 0, 0)
	end
	local hcf = cam.CFrame * base * off * orient
	local cfs, list = {}, {}
	for _, it in ipairs(vm.parts) do
		table.insert(list, it.p)
		table.insert(cfs, hcf * it.off)
	end
	local hcfL
	if vm.parts2 then
		hcfL = cam.CFrame * CFrame.new(-base.X, base.Y, base.Z) * off * orient
		for _, it in ipairs(vm.parts2) do
			table.insert(list, it.p)
			table.insert(cfs, hcfL * it.off)
		end
	end
	workspace:BulkMoveTo(list, cfs, Enum.BulkMoveMode.FireCFrameChanged)
	-- brazos
	local camCF = cam.CFrame
	-- hombros bien abajo: el brazo sube desde el borde de la pantalla y no tapa el arma
	-- (con pistolas, el hombro va más adelante: brazo corto que casi no ocupa pantalla)
	local rShoulder = (camCF * (pistol and CFrame.new(1.0, -2.3, -0.7) or CFrame.new(1.2, -3.2, 0.4))).Position
	local lShoulder = (camCF * (pistol and CFrame.new(-1.0, -2.3, -0.7) or CFrame.new(-1.1, -3.2, 0.4))).Position
	local S = vm.scale or 1
	local rHand = (hcf * CFrame.new(0, -0.35 * S, 0.15 * S)).Position
	placeArm(vm.rArm, vm.rHand, rShoulder, rHand)
	if gun then
		local front = hcfL and (hcfL * CFrame.new(0, -0.35 * S, 0.15 * S)).Position
			or (hcf * CFrame.new(0, (pistol and 0.1 or 1.5) * S, (pistol and 0.25 or 0.2) * S)).Position
		placeArm(vm.lArm, vm.lHand, lShoulder, leftAt or front)
		vm.lArm.Transparency, vm.lHand.Transparency = 0, 0
	elseif style == "Fists" then
		-- el otro puño en guardia
		local guard = (camCF * CFrame.new(-0.8, -0.85, -1.6) * off).Position
		placeArm(vm.lArm, vm.lHand, lShoulder, guard)
		vm.lHand.Size = Vector3.new(0.8, 0.8, 0.8)
		vm.lHand.Color = vm.handle.Parent and (vm.parts[2] and vm.parts[2].p.Color) or vm.lHand.Color
		vm.lArm.Transparency, vm.lHand.Transparency = 0, 0
	else
		vm.lArm.Transparency, vm.lHand.Transparency = 1, 1
	end
end

function Vista.Clear()
	if vm then
		setRealToolHidden(vm.tool, false)
	end
	destroyVm()
end

return Vista
