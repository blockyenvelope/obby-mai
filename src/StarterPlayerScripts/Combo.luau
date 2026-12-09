--!strict
-- Combo
-- Cartel de combo "xN" estilo brasa: entra de golpe, tiembla, y la paleta, el
-- tamano y la sacudida escalan con el numero. Por ahora lo dispara solo la
-- donacion 3 (+80), desde los dos caminos: el teclado y el evento del servidor.
--
-- El numero que recibe es cuantas donaciones se apilaron en el movimiento en
-- curso, o sea #tramosEnVuelo del LocalScript. Dos seguidas es x2, tres es x3.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer

-- ===================== Ajustes =====================

-- Posicion vertical del cartel, en fraccion de pantalla. 0.18 lo deja arriba,
-- sin tapar a Mai ni la cola de donaciones.
local ALTURA = 0.18
-- Cuanto se queda quieto antes de irse.
local SEGUNDOS_QUIETO = 1.1
-- Cuanto tarda en desvanecerse al final.
local SEGUNDOS_SALIDA = 0.35

type Nivel = {
	minimo: number,
	color: Color3,
	etiqueta: string,
	tamano: number,
	sacudida: number,
}

-- De mayor a menor: se toma el primero cuyo minimo alcance el numero.
local NIVELES: { Nivel } = {
	{ minimo = 30, color = Color3.fromRGB(199, 125, 255), etiqueta = "IMPARABLE", tamano = 108, sacudida = 3.2 },
	{ minimo = 15, color = Color3.fromRGB(255, 59, 59),   etiqueta = "BRUTAL",    tamano = 98,  sacudida = 2.4 },
	{ minimo = 7,  color = Color3.fromRGB(255, 140, 66),  etiqueta = "EN LLAMAS", tamano = 88,  sacudida = 1.7 },
	{ minimo = 4,  color = Color3.fromRGB(255, 224, 102), etiqueta = "RACHA",     tamano = 78,  sacudida = 1.1 },
	{ minimo = 0,  color = Color3.fromRGB(255, 255, 255), etiqueta = "COMBO",     tamano = 66,  sacudida = 0.6 },
}

-- Voces: cuando Mai grabe los "x2", "x3", "x4"... y los subas a Roblox, pega
-- aca el id de cada uno y empiezan a sonar solos. Sin id, no suena nada y el
-- cartel funciona igual.
local VOCES: { [number]: string } = {
	-- [2] = "rbxassetid://0",
	-- [3] = "rbxassetid://0",
	-- [4] = "rbxassetid://0",
}
local VOLUMEN_VOZ = 1

-- ===================== Estado del modulo =====================

local Combo = {}

local contenedor: Frame? = nil
local escala: UIScale? = nil
local etqNumero: TextLabel? = nil
local etqNivel: TextLabel? = nil

-- Cada vez que se muestra un combo nuevo sube. Las corrutinas del combo viejo
-- comparan contra esto y se cortan solas, en vez de pelear por el cartel.
local generacion = 0
local sacudiendo: RBXScriptConnection? = nil

local function nivelDe(n: number): Nivel
	for _, nivel in NIVELES do
		if n >= nivel.minimo then
			return nivel
		end
	end
	return NIVELES[#NIVELES]
end

local function construir()
	local anterior = player:FindFirstChild("PlayerGui")
	if not anterior then
		return
	end
	local viejo = anterior:FindFirstChild("ComboGui")
	if viejo then
		viejo:Destroy()
	end

	local pantalla = Instance.new("ScreenGui")
	pantalla.Name = "ComboGui"
	pantalla.ResetOnSpawn = false
	pantalla.IgnoreGuiInset = true
	pantalla.DisplayOrder = 50
	pantalla.Parent = anterior

	local marco = Instance.new("Frame")
	marco.Name = "Contenedor"
	marco.AnchorPoint = Vector2.new(0.5, 0.5)
	marco.Position = UDim2.new(0.5, 0, ALTURA, 0)
	marco.Size = UDim2.fromOffset(600, 150)
	marco.BackgroundTransparency = 1
	marco.Visible = false
	marco.Parent = pantalla

	local uiEscala = Instance.new("UIScale")
	uiEscala.Scale = 1
	uiEscala.Parent = marco

	local numero = Instance.new("TextLabel")
	numero.Name = "Numero"
	numero.AnchorPoint = Vector2.new(0.5, 0.5)
	numero.Position = UDim2.new(0.5, 0, 0.42, 0)
	numero.Size = UDim2.fromOffset(600, 110)
	numero.BackgroundTransparency = 1
	numero.Font = Enum.Font.GothamBlack
	numero.TextSize = 66
	numero.TextColor3 = Color3.fromRGB(255, 255, 255)
	numero.Text = ""
	numero.Parent = marco

	local borde = Instance.new("UIStroke")
	borde.Thickness = 5
	borde.Color = Color3.fromRGB(8, 9, 12)
	borde.Transparency = 0
	borde.Parent = numero

	local nivel = Instance.new("TextLabel")
	nivel.Name = "Nivel"
	nivel.AnchorPoint = Vector2.new(0.5, 0.5)
	nivel.Position = UDim2.new(0.5, 0, 0.85, 0)
	nivel.Size = UDim2.fromOffset(600, 24)
	nivel.BackgroundTransparency = 1
	nivel.Font = Enum.Font.GothamBlack
	nivel.TextSize = 16
	nivel.TextColor3 = Color3.fromRGB(228, 233, 242)
	nivel.Text = ""
	nivel.Parent = marco

	local bordeNivel = Instance.new("UIStroke")
	bordeNivel.Thickness = 3
	bordeNivel.Color = Color3.fromRGB(8, 9, 12)
	bordeNivel.Parent = nivel

	contenedor = marco
	escala = uiEscala
	etqNumero = numero
	etqNivel = nivel
end

local function asegurar(): boolean
	if contenedor and contenedor.Parent then
		return true
	end
	construir()
	return contenedor ~= nil
end

local function detenerSacudida()
	if sacudiendo then
		sacudiendo:Disconnect()
		sacudiendo = nil
	end
end

local function sacudir(marco: Frame, fuerza: number)
	detenerSacudida()
	local base = UDim2.new(0.5, 0, ALTURA, 0)
	sacudiendo = RunService.RenderStepped:Connect(function()
		local dx = (math.random() - 0.5) * 2 * fuerza
		local dy = (math.random() - 0.5) * 2 * fuerza
		marco.Position = UDim2.new(base.X.Scale, base.X.Offset + dx, base.Y.Scale, base.Y.Offset + dy)
	end)
end

local function reproducirVoz(n: number)
	local id = VOCES[n]
	if not id or id == "" or id == "rbxassetid://0" then
		return
	end
	local sonido = Instance.new("Sound")
	sonido.SoundId = id
	sonido.Volume = VOLUMEN_VOZ
	sonido.Parent = workspace
	sonido:Play()
	sonido.Ended:Connect(function()
		sonido:Destroy()
	end)
	-- Red de seguridad por si el audio no carga y Ended nunca llega.
	task.delay(6, function()
		if sonido and sonido.Parent then
			sonido:Destroy()
		end
	end)
end

-- ===================== API =====================

-- Muestra el cartel para un combo de n donaciones. Con n menor que 2 no hace
-- nada: una donacion sola no es combo.
function Combo.mostrar(n: number)
	if type(n) ~= "number" or n < 2 then
		return
	end
	if not asegurar() then
		return
	end
	local marco = contenedor :: Frame
	local uiEscala = escala :: UIScale
	local numero = etqNumero :: TextLabel
	local nivelEtq = etqNivel :: TextLabel

	generacion += 1
	local mia = generacion

	local nivel = nivelDe(n)
	numero.Text = "x" .. tostring(n)
	numero.TextSize = nivel.tamano
	numero.TextColor3 = nivel.color
	numero.TextTransparency = 0
	nivelEtq.Text = nivel.etiqueta
	nivelEtq.TextTransparency = 0

	local borde = numero:FindFirstChildOfClass("UIStroke")
	if borde then
		borde.Transparency = 0
		borde.Thickness = math.max(4, nivel.tamano / 13)
	end
	local bordeNivel = nivelEtq:FindFirstChildOfClass("UIStroke")
	if bordeNivel then
		bordeNivel.Transparency = 0
	end

	marco.Position = UDim2.new(0.5, 0, ALTURA, 0)
	marco.Visible = true
	uiEscala.Scale = 0.3

	reproducirVoz(n)
	sacudir(marco, nivel.sacudida)

	task.spawn(function()
		-- Entrada: se pasa de grande, rebota y se asienta.
		local pasos = {
			{ escala = 1.22, tiempo = 0.12 },
			{ escala = 0.96, tiempo = 0.08 },
			{ escala = 1.04, tiempo = 0.06 },
			{ escala = 1.00, tiempo = 0.06 },
		}
		for _, paso in pasos do
			if generacion ~= mia then
				return
			end
			TweenService:Create(
				uiEscala,
				TweenInfo.new(paso.tiempo, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Scale = paso.escala }
			):Play()
			task.wait(paso.tiempo)
		end

		task.wait(SEGUNDOS_QUIETO)
		if generacion ~= mia then
			return
		end

		-- Salida: sube un poco y se desvanece.
		detenerSacudida()
		local info = TweenInfo.new(SEGUNDOS_SALIDA, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		TweenService:Create(marco, info, { Position = UDim2.new(0.5, 0, ALTURA, -18) }):Play()
		TweenService:Create(numero, info, { TextTransparency = 1 }):Play()
		TweenService:Create(nivelEtq, info, { TextTransparency = 1 }):Play()
		if borde then
			TweenService:Create(borde, info, { Transparency = 1 }):Play()
		end
		if bordeNivel then
			TweenService:Create(bordeNivel, info, { Transparency = 1 }):Play()
		end

		task.wait(SEGUNDOS_SALIDA)
		if generacion == mia then
			marco.Visible = false
		end
	end)
end

-- Corta lo que haya en pantalla sin animacion. Para cuando se termina el
-- movimiento o Mai muere a mitad de una racha.
function Combo.ocultar()
	generacion += 1
	detenerSacudida()
	if contenedor and contenedor.Parent then
		contenedor.Visible = false
	end
end

return Combo
