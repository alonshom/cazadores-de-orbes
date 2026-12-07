local Util = {}

local SUFFIXES = { "", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc" }

-- 1234 -> "1.23K", 5600000 -> "5.6M"
function Util.Format(n)
	n = tonumber(n) or 0
	if n < 1000 then
		return tostring(math.floor(n))
	end
	local i = 1
	while n >= 1000 and i < #SUFFIXES do
		n /= 1000
		i += 1
	end
	local s
	if n >= 100 then
		s = tostring(math.floor(n))
	elseif n >= 10 then
		s = string.format("%.1f", math.floor(n * 10) / 10)
	else
		s = string.format("%.2f", math.floor(n * 100) / 100)
	end
	if s:find("%.") then
		s = (s:gsub("0+$", ""))
		s = (s:gsub("%.$", ""))
	end
	return s .. SUFFIXES[i]
end

-- 3725 -> "1h 02m", 125 -> "2:05"
function Util.FormatTime(sec)
	sec = math.max(0, math.floor(sec))
	local h = math.floor(sec / 3600)
	local m = math.floor(sec % 3600 / 60)
	local s = sec % 60
	if h > 0 then
		return string.format("%dh %02dm", h, m)
	end
	return string.format("%d:%02d", m, s)
end

function Util.FormatMult(m)
	if m >= 1000 then
		return "x" .. Util.Format(m)
	end
	return "x" .. (string.format("%.2f", m):gsub("0+$", ""):gsub("%.$", ""))
end

-- Bonus de orbes de una mascota (0.12 = +12%). Los muy grandes se muestran como
-- multiplicador: 18000 -> "x18K" (en vez de "+1.8M%", que se ve raro)
function Util.Boost(b)
	b = tonumber(b) or 0
	if b * 100 < 10000 then
		return "+" .. Util.Format(b * 100) .. "%"
	end
	return "x" .. Util.Format(1 + b)
end

-- MAYÚSCULAS que también cambian tildes y ñ (string.upper no las toca)
local ACCENTS = { ["á"] = "Á", ["é"] = "É", ["í"] = "Í", ["ó"] = "Ó", ["ú"] = "Ú", ["ñ"] = "Ñ", ["ü"] = "Ü" }
function Util.Upper(s)
	s = string.upper(s)
	for low, up in pairs(ACCENTS) do
		s = s:gsub(low, up)
	end
	return s
end

return Util
