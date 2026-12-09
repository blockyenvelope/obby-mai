--!nonstrict
-- Barra
-- Barra superior estilo juego de pelea: dos lados enfrentados, medallon al
-- centro con el numero que importa, y nombres de los donantes a los costados.
--
-- Dos modos, el mismo marco:
--   Barra.choque(perro, gato, nombrePerro, nombreGato)  -- tira y afloja
--   Barra.solo(restantes, total, haciaArriba, nombre)   -- una sola donacion
--   Barra.ocultar()
--
-- Es idempotente: llamarla con los mismos valores no reconstruye nada, asi que
-- se puede invocar desde un bucle sin costo.

local Players = game:GetService("Players")

-- ===================== Aspecto =====================
-- Todo lo visual esta aca arriba para poder ajustarlo sin leer el resto.

local ANCHO = 900
local ALTO_BARRA = 34
local ALTO_TOTAL = 78
local MARGEN_SUPERIOR = 14
local MEDALLON = 72

local COLOR_PERRO_CLARO = Color3.fromRGB(255, 186, 72)
local COLOR_PERRO_OSCURO = Color3.fromRGB(198, 104, 18)
local COLOR_GATO_CLARO = Color3.fromRGB(126, 170, 240)
local COLOR_GATO_OSCURO = Color3.fromRGB(44, 86, 176)

local COLOR_VACIO = Color3.fromRGB(26, 26, 32)
local COLOR_BORDE = Color3.fromRGB(8, 8, 12)
local METAL_CLARO = Color3.fromRGB(168, 168, 180)
local METAL_MEDIO = Color3.fromRGB(96, 96, 108)
local METAL_OSCURO = Color3.fromRGB(44, 44, 54)

local Barra = {}

local gui = nil
local rellenoPerro, rellenoGato = nil, nil
local etiquetaPerro, etiquetaGato = nil, nil
local nombrePerro, nombreGato = nil, nil
local numeroCentro, piePerro, pieGato = nil, nil, nil
local marco = nil

local modoActual = nil

-- ===================== Construccion =====================

local function degradado(padre, claro, oscuro, rotacion)
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, claro),
		ColorSequenceKeypoint.new(0.5, oscuro),
		ColorSequenceKeypoint.new(1, claro),
	})
	g.Rotation = rotacion or 90
	g.Parent = padre
	return g
end

local function borde(padre, grosor)
	local s = Instance.new("UIStroke")
	s.Thickness = grosor or 3
	s.Color = COLOR_BORDE
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = padre
	return s
end

local function texto(padre, nombre, tamano, alineacion)
	local t = Instance.new("TextLabel")
	t.Name = nombre
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.GothamBlack
	t.TextColor3 = Color3.fromRGB(255, 255, 255)
	t.TextStrokeColor3 = COLOR_BORDE
	t.TextStrokeTransparency = 0
	t.TextSize = tamano
	t.TextXAlignment = alineacion or Enum.TextXAlignment.Center
	t.Parent = padre
	return t
end

local function construir()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")

	local anterior = playerGui:FindFirstChild("BarraSuperiorGui")
	if anterior then
		anterior:Destroy()
	end

	gui = Instance.new("ScreenGui")
	gui.Name = "BarraSuperiorGui"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 50
	gui.Enabled = false
	gui.Parent = playerGui

	marco = Instance.new("Frame")
	marco.Name = "Marco"
	marco.Size = UDim2.new(0, ANCHO, 0, ALTO_TOTAL)
	marco.Position = UDim2.new(0.5, -ANCHO / 2, 0, MARGEN_SUPERIOR)
	marco.BackgroundTransparency = 1
	marco.Parent = gui

	-- --- Canales de cada lado -------------------------------------------
	-- El relleno de cada lado nace en su borde exterior y crece hacia el
	-- centro, asi la separacion del medio muestra quien va ganando.

	local anchoCanal = (ANCHO - MEDALLON) / 2 - 10

	local function canal(nombre, aIzquierda)
		local c = Instance.new("Frame")
		c.Name = nombre
		c.Size = UDim2.new(0, anchoCanal, 0, ALTO_BARRA)
		c.Position = aIzquierda
			and UDim2.new(0, 0, 0, ALTO_TOTAL / 2 - ALTO_BARRA / 2)
			or UDim2.new(1, -anchoCanal, 0, ALTO_TOTAL / 2 - ALTO_BARRA / 2)
		c.BackgroundColor3 = COLOR_VACIO
		c.BorderSizePixel = 0
		c.Parent = marco
		borde(c, 3)

		local relleno = Instance.new("Frame")
		relleno.Name = "Relleno"
		relleno.BorderSizePixel = 0
		relleno.AnchorPoint = aIzquierda and Vector2.new(0, 0) or Vector2.new(1, 0)
		relleno.Position = aIzquierda and UDim2.new(0, 0, 0, 0) or UDim2.new(1, 0, 0, 0)
		relleno.Size = UDim2.new(1, 0, 1, 0)
		relleno.Parent = c

		return c, relleno
	end

	local canalPerro, rp = canal("CanalPerro", true)
	local canalGato, rg = canal("CanalGato", false)
	rellenoPerro, rellenoGato = rp, rg

	rellenoPerro.BackgroundColor3 = COLOR_PERRO_CLARO
	degradado(rellenoPerro, COLOR_PERRO_CLARO, COLOR_PERRO_OSCURO, 90)
	rellenoGato.BackgroundColor3 = COLOR_GATO_CLARO
	degradado(rellenoGato, COLOR_GATO_CLARO, COLOR_GATO_OSCURO, 90)

	-- Numero de cada lado, sobre su canal
	etiquetaPerro = texto(canalPerro, "ValorPerro", 20, Enum.TextXAlignment.Left)
	etiquetaPerro.Size = UDim2.new(1, -14, 1, 0)
	etiquetaPerro.Position = UDim2.new(0, 14, 0, 0)
	etiquetaPerro.ZIndex = 3

	etiquetaGato = texto(canalGato, "ValorGato", 20, Enum.TextXAlignment.Right)
	etiquetaGato.Size = UDim2.new(1, -14, 1, 0)
	etiquetaGato.ZIndex = 3

	-- --- Nombres de los donantes, arriba de cada canal -------------------
	nombrePerro = texto(marco, "NombrePerro", 15, Enum.TextXAlignment.Left)
	nombrePerro.Size = UDim2.new(0, anchoCanal, 0, 18)
	nombrePerro.Position = UDim2.new(0, 4, 0, 0)

	nombreGato = texto(marco, "NombreGato", 15, Enum.TextXAlignment.Right)
	nombreGato.Size = UDim2.new(0, anchoCanal, 0, 18)
	nombreGato.Position = UDim2.new(1, -anchoCanal - 4, 0, 0)

	-- --- Medallon central -------------------------------------------------
	-- Un rombo metalico detras y un disco encima. El numero va en un frame
	-- aparte sin rotacion, si no saldria inclinado con el rombo.

	local rombo = Instance.new("Frame")
	rombo.Name = "Rombo"
	rombo.Size = UDim2.new(0, MEDALLON, 0, MEDALLON)
	rombo.Position = UDim2.new(0.5, -MEDALLON / 2, 0, ALTO_TOTAL / 2 - MEDALLON / 2)
	rombo.Rotation = 45
	rombo.BackgroundColor3 = METAL_MEDIO
	rombo.BorderSizePixel = 0
	rombo.ZIndex = 4
	rombo.Parent = marco
	degradado(rombo, METAL_CLARO, METAL_OSCURO, 90)
	borde(rombo, 3)
	local esquinaRombo = Instance.new("UICorner")
	esquinaRombo.CornerRadius = UDim.new(0, 8)
	esquinaRombo.Parent = rombo

	local disco = Instance.new("Frame")
	disco.Name = "Disco"
	disco.Size = UDim2.new(0, MEDALLON - 16, 0, MEDALLON - 16)
	disco.Position = UDim2.new(0.5, -(MEDALLON - 16) / 2, 0, ALTO_TOTAL / 2 - (MEDALLON - 16) / 2)
	disco.BackgroundColor3 = Color3.fromRGB(18, 18, 24)
	disco.BorderSizePixel = 0
	disco.ZIndex = 5
	disco.Parent = marco
	local esquinaDisco = Instance.new("UICorner")
	esquinaDisco.CornerRadius = UDim.new(1, 0)
	esquinaDisco.Parent = disco
	local aroDisco = Instance.new("UIStroke")
	aroDisco.Thickness = 3
	aroDisco.Color = METAL_CLARO
	aroDisco.Parent = disco

	numeroCentro = texto(disco, "Numero", 30)
	numeroCentro.Size = UDim2.new(1, 0, 1, 0)
	numeroCentro.ZIndex = 6

	-- --- Pie: texto chico bajo cada canal --------------------------------
	piePerro = texto(marco, "PiePerro", 13, Enum.TextXAlignment.Left)
	piePerro.Size = UDim2.new(0, anchoCanal, 0, 16)
	piePerro.Position = UDim2.new(0, 4, 1, -16)
	piePerro.TextColor3 = Color3.fromRGB(190, 190, 205)

	pieGato = texto(marco, "PieGato", 13, Enum.TextXAlignment.Right)
	pieGato.Size = UDim2.new(0, anchoCanal, 0, 16)
	pieGato.Position = UDim2.new(1, -anchoCanal - 4, 1, -16)
	pieGato.TextColor3 = Color3.fromRGB(190, 190, 205)
end

local function asegurar()
	if gui and gui.Parent then
		return true
	end
	local ok = pcall(construir)
	return ok and gui ~= nil
end

-- ===================== API =====================

-- Tira y afloja: cada lado ocupa su parte proporcional del canal.
function Barra.choque(perro: number, gato: number, nomPerro: string?, nomGato: string?)
	if not asegurar() then
		return
	end
	modoActual = "choque"

	perro = math.max(perro or 0, 0)
	gato = math.max(gato or 0, 0)
	local mayor = math.max(perro, gato, 1)

	rellenoPerro.Visible = true
	rellenoGato.Visible = true
	rellenoPerro.Size = UDim2.new(perro / mayor, 0, 1, 0)
	rellenoGato.Size = UDim2.new(gato / mayor, 0, 1, 0)

	etiquetaPerro.Text = tostring(perro)
	etiquetaGato.Text = tostring(gato)

	nombrePerro.Text = "PERRO"
	nombreGato.Text = "GATO"
	piePerro.Text = nomPerro ~= nil and nomPerro ~= "" and nomPerro or ""
	pieGato.Text = nomGato ~= nil and nomGato ~= "" and nomGato or ""

	local ventaja = math.abs(perro - gato)
	numeroCentro.Text = tostring(ventaja)
	if perro > gato then
		numeroCentro.TextColor3 = COLOR_PERRO_CLARO
	elseif gato > perro then
		numeroCentro.TextColor3 = COLOR_GATO_CLARO
	else
		numeroCentro.TextColor3 = Color3.fromRGB(255, 255, 255)
	end

	gui.Enabled = true
end

-- Una sola donacion en curso: un canal se vacia, el otro queda apagado.
function Barra.solo(restantes: number, total: number, haciaArriba: boolean, nombre: string?)
	if not asegurar() then
		return
	end
	modoActual = "solo"

	restantes = math.max(restantes or 0, 0)
	total = math.max(total or 1, 1)
	local proporcion = math.clamp(restantes / total, 0, 1)

	if haciaArriba then
		rellenoPerro.Visible = true
		rellenoGato.Visible = false
		rellenoPerro.Size = UDim2.new(proporcion, 0, 1, 0)
		etiquetaPerro.Text = tostring(restantes)
		etiquetaGato.Text = ""
		nombrePerro.Text = "SUBIENDO"
		nombreGato.Text = ""
		numeroCentro.TextColor3 = COLOR_PERRO_CLARO
	else
		rellenoGato.Visible = true
		rellenoPerro.Visible = false
		rellenoGato.Size = UDim2.new(proporcion, 0, 1, 0)
		etiquetaGato.Text = tostring(restantes)
		etiquetaPerro.Text = ""
		nombreGato.Text = "BAJANDO"
		nombrePerro.Text = ""
		numeroCentro.TextColor3 = COLOR_GATO_CLARO
	end

	numeroCentro.Text = tostring(restantes)
	local quien = nombre ~= nil and nombre ~= "" and nombre or ""
	piePerro.Text = haciaArriba and quien or ""
	pieGato.Text = haciaArriba and "" or quien

	gui.Enabled = true
end

function Barra.ocultar()
	modoActual = nil
	if gui then
		gui.Enabled = false
	end
end

-- Oculta solo si no hay un choque mandando.
function Barra.ocultarSolo()
	if modoActual == "choque" then
		return
	end
	Barra.ocultar()
end

function Barra.modo(): string?
	return modoActual
end

return Barra
