--!strict
-- Combo
-- Cartel "xN" estilo brasa: entra de golpe, tiembla, y la paleta, el tamano y
-- la sacudida escalan con el numero. Vive en un punto fijo de la pantalla.
--
-- Antes iba colgado de la mascota. Pero la mascota se coloca detras de Mai
-- siguiendo su orientacion, asi que cada vez que ella gira para encarar la
-- plataforma siguiente la mascota da la vuelta alrededor de ella y el cartel
-- se iba con el viaje. Fijo en pantalla no se mueve nunca, y de paso desaparece
-- toda la logica de buscar una mascota viva y recolgar el cartel cuando muere.
--
-- El numero que recibe es cuantas donaciones se apilaron en el movimiento en
-- curso, o sea #tramosEnVuelo del LocalScript. Dos seguidas es x2, tres es x3.
--
-- Hasta PERSISTE_DESDE el cartel se va solo despues de un rato. Desde ahi se
-- queda hasta que termina la donacion, y cada donacion nueva sube el numero en
-- el sitio en vez de rehacer el cartel.

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Players = game:GetService("Players")

local Estado = require(script.Parent:WaitForChild("Estado"))
local jugador = Players.LocalPlayer

-- ===================== Ajustes =====================

-- Donde se planta cada cartel, en fracciones de la pantalla. El lado que sube
-- a la izquierda, el que baja a la derecha, y el de siempre al medio.
--
-- ALTO manda la altura de los tres. Esta alto a proposito: mas abajo se cruzaba
-- con el numero de plataforma, que flota sobre Mai a media pantalla. Arriba
-- solo esta el contador de wins, y el panel del conteo final, que casi siempre
-- esta oculto. Si hay que moverlos, este es el unico numero.
local ALTO = 0.26
local POS_X = {
	["principal"] = 0.5,
	["perro"] = 0.24,
	["chica-arriba"] = 0.24,
	["gato"] = 0.76,
	["chica-abajo"] = 0.76,
}
local POS_X_POR_DEFECTO = 0.5
-- Tamano de la caja que lo contiene. El numero y la etiqueta se centran dentro.
local ANCHO_CAJA = 340
local ALTO_CAJA = 120
-- Multiplicador global del tamano. Si el cartel sale muy chico o muy grande,
-- este es el unico numero que hay que mover.
local ESCALA = 1
-- Desde este combo el cartel se queda hasta que termina la donacion.
local PERSISTE_DESDE = 5
-- Para los combos que no persisten: cuanto se queda quieto antes de irse.
local SEGUNDOS_QUIETO = 1.1
local SEGUNDOS_SALIDA = 0.35

type Nivel = {
	minimo: number,
	color: Color3,
	etiqueta: string,
	tamano: number,
	sacudida: number,
}

-- De mayor a menor: se toma el primero cuyo minimo alcance el numero. Los
-- tamanos estan en el espacio del billboard, donde el nombre mide 40.
local NIVELES: { Nivel } = {
	{ minimo = 30, color = Color3.fromRGB(199, 125, 255), etiqueta = "IMPARABLE", tamano = 78, sacudida = 3.2 },
	{ minimo = 15, color = Color3.fromRGB(255, 59, 59),   etiqueta = "BRUTAL",    tamano = 70, sacudida = 2.4 },
	{ minimo = 7,  color = Color3.fromRGB(255, 140, 66),  etiqueta = "EN LLAMAS", tamano = 62, sacudida = 1.7 },
	{ minimo = 4,  color = Color3.fromRGB(255, 224, 102), etiqueta = "RACHA",     tamano = 54, sacudida = 1.1 },
	{ minimo = 0,  color = Color3.fromRGB(255, 255, 255), etiqueta = "COMBO",     tamano = 46, sacudida = 0.6 },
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

type Piezas = {
	marco: Frame,
	escala: UIScale,
	numero: TextLabel,
	borde: UIStroke,
	nivel: TextLabel,
	bordeNivel: UIStroke,
}

local Combo = {}

-- Una ranura es un cartel independiente, con su propia cuenta y su propia
-- mascota. "principal" es el de siempre, el de la mascota que empuja. En un
-- choque hay dos peleando a la vez, asi que cada lado lleva el suyo: el de la
-- 3 y la 4 sobre el perro, el de la 8 y la 9 sobre el gato, sin mezclarse.
--
-- generacion: sube con cada combo nuevo de ESA ranura. Lo que quedo del combo
-- viejo compara contra ella y se corta solo, en vez de pelear por el cartel.
type Ranura = {
	nombre: string,
	generacion: number,
	sacudiendo: RBXScriptConnection?,
	piezas: Piezas?,
	numeroActual: number,
	persistente: boolean,
	modelo: Instance?,
}

local RANURA_POR_DEFECTO = "principal"
local ranuras: { [string]: Ranura } = {}

-- Como se ve una mascota en el log: su nombre y si sigue viva.
local function comoSeLlama(x: Instance?): string
	if not x then
		return "nada"
	end
	return x.Name .. (x.Parent and "" or " (MUERTA)")
end

local function log(texto: string)
	if Estado.DIAG_COMBO then
		print("[CB] " .. texto)
	end
end

local function ranuraDe(nombre: string?): Ranura
	local clave = nombre or RANURA_POR_DEFECTO
	local existente = ranuras[clave]
	if existente then
		return existente
	end
	local nueva: Ranura = {
		nombre = clave,
		generacion = 0,
		sacudiendo = nil,
		piezas = nil,
		numeroActual = 0,
		persistente = false,
		modelo = nil,
	}
	ranuras[clave] = nueva
	return nueva
end

local function nivelDe(n: number): Nivel
	for _, nivel in NIVELES do
		if n >= nivel.minimo then
			return nivel
		end
	end
	return NIVELES[#NIVELES]
end

local function detenerSacudida(r: Ranura)
	if r.sacudiendo then
		r.sacudiendo:Disconnect()
		r.sacudiendo = nil
	end
end

-- El cartel sigue en pie?
local function vivas(r: Ranura): boolean
	local p = r.piezas
	return p ~= nil and p.marco.Parent ~= nil
end

-- La capa donde viven todos los carteles. Una sola, compartida, creada la
-- primera vez que hace falta. No se destruye nunca: los carteles van y vienen
-- adentro.
local capa: ScreenGui? = nil
local function capaDeCarteles(): ScreenGui?
	if capa and capa.Parent then
		return capa
	end
	local pg = jugador:FindFirstChildOfClass("PlayerGui")
	if not pg then
		return nil
	end
	local nueva = Instance.new("ScreenGui")
	nueva.Name = "ComboGui"
	nueva.ResetOnSpawn = false
	nueva.IgnoreGuiInset = true
	nueva.DisplayOrder = 50
	nueva.Parent = pg
	capa = nueva
	return nueva
end

-- El centro de la caja de esta ranura, en coordenadas de pantalla.
local function centroDe(r: Ranura): UDim2
	local x = POS_X[r.nombre] or POS_X_POR_DEFECTO
	return UDim2.new(x, 0, ALTO, 0)
end

local function construir(r: Ranura): Piezas?
	local padre = capaDeCarteles()
	if not padre then
		return nil
	end
	local nombreMarco = "Combo_" .. r.nombre
	local viejo = padre:FindFirstChild(nombreMarco)
	if viejo then
		viejo:Destroy()
	end

	-- Anclado por el centro, en el punto fijo que le toca a esta ranura.
	local marco = Instance.new("Frame")
	marco.Name = nombreMarco
	marco.AnchorPoint = Vector2.new(0.5, 0.5)
	marco.Position = centroDe(r)
	marco.Size = UDim2.fromOffset(ANCHO_CAJA, ALTO_CAJA)
	marco.BackgroundTransparency = 1
	marco.Parent = padre

	local uiEscala = Instance.new("UIScale")
	uiEscala.Scale = 1
	uiEscala.Parent = marco

	local numero = Instance.new("TextLabel")
	numero.Name = "Numero"
	numero.AnchorPoint = Vector2.new(0.5, 1)
	numero.Position = UDim2.new(0.5, 0, 1, -22)
	numero.Size = UDim2.new(1, 0, 0, 90)
	numero.BackgroundTransparency = 1
	numero.Font = Enum.Font.GothamBlack
	numero.TextColor3 = Color3.fromRGB(255, 255, 255)
	numero.Text = ""
	numero.Parent = marco

	local borde = Instance.new("UIStroke")
	borde.Name = "Borde"
	borde.Thickness = 4
	borde.Color = Color3.fromRGB(8, 9, 12)
	borde.Parent = numero

	local nivel = Instance.new("TextLabel")
	nivel.Name = "Nivel"
	nivel.AnchorPoint = Vector2.new(0.5, 1)
	nivel.Position = UDim2.new(0.5, 0, 1, 0)
	nivel.Size = UDim2.new(1, 0, 0, 20)
	nivel.BackgroundTransparency = 1
	nivel.Font = Enum.Font.GothamBlack
	nivel.TextSize = 18
	nivel.TextColor3 = Color3.fromRGB(228, 233, 242)
	nivel.Text = ""
	nivel.Parent = marco

	local bordeNivel = Instance.new("UIStroke")
	bordeNivel.Thickness = 3
	bordeNivel.Color = Color3.fromRGB(8, 9, 12)
	bordeNivel.Parent = nivel

	return {
		marco = marco,
		escala = uiEscala,
		numero = numero,
		borde = borde,
		nivel = nivel,
		bordeNivel = bordeNivel,
	}
end

local function sacudir(r: Ranura, marco: Frame, fuerza: number)
	detenerSacudida(r)
	local centro = centroDe(r)
	r.sacudiendo = RunService.RenderStepped:Connect(function()
		if not marco.Parent then
			detenerSacudida(r)
			return
		end
		local dx = (math.random() - 0.5) * 2 * fuerza
		local dy = (math.random() - 0.5) * 2 * fuerza
		marco.Position = UDim2.new(centro.X.Scale, dx, centro.Y.Scale, dy)
	end)
end

-- Pone numero, color, tamano y sacudida segun el nivel que toca.
local function aplicar(r: Ranura, p: Piezas, n: number)
	local nivel = nivelDe(n)
	p.numero.Text = "x" .. tostring(n)
	p.numero.TextSize = math.floor(nivel.tamano * ESCALA)
	p.numero.TextColor3 = nivel.color
	p.numero.TextTransparency = 0
	p.borde.Thickness = math.max(3, nivel.tamano * ESCALA / 15)
	p.borde.Transparency = 0
	p.nivel.Text = nivel.etiqueta
	p.nivel.TextTransparency = 0
	p.bordeNivel.Transparency = 0
	sacudir(r, p.marco, nivel.sacudida)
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

-- Secuencia de escalas. La primera aparicion entra de mucho mas grande; una
-- subida de numero solo da un golpe corto, para que se note sin parpadear.
local function golpear(r: Ranura, p: Piezas, mia: number, primera: boolean)
	p.escala.Scale = primera and 0.3 or 0.82
	local pasos = if primera
		then {
			{ escala = 1.22, tiempo = 0.12 },
			{ escala = 0.96, tiempo = 0.08 },
			{ escala = 1.04, tiempo = 0.06 },
			{ escala = 1.00, tiempo = 0.06 },
		}
		else {
			{ escala = 1.18, tiempo = 0.08 },
			{ escala = 1.00, tiempo = 0.07 },
		}
	for _, paso in pasos do
		if r.generacion ~= mia or not p.marco.Parent then
			return false
		end
		TweenService:Create(
			p.escala,
			TweenInfo.new(paso.tiempo, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Scale = paso.escala }
		):Play()
		task.wait(paso.tiempo)
	end
	return r.generacion == mia and p.marco.Parent ~= nil
end

local function desvanecer(r: Ranura, p: Piezas, mia: number)
	detenerSacudida(r)
	if not p.marco.Parent then
		return
	end
	local info = TweenInfo.new(SEGUNDOS_SALIDA, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	local centro = centroDe(r)
	TweenService:Create(p.marco, info, { Position = UDim2.new(centro.X.Scale, 0, centro.Y.Scale, -18) }):Play()
	TweenService:Create(p.numero, info, { TextTransparency = 1 }):Play()
	TweenService:Create(p.nivel, info, { TextTransparency = 1 }):Play()
	TweenService:Create(p.borde, info, { Transparency = 1 }):Play()
	TweenService:Create(p.bordeNivel, info, { Transparency = 1 }):Play()
	task.wait(SEGUNDOS_SALIDA)
	if r.generacion ~= mia then
		return
	end
	p.marco:Destroy()
	if r.piezas == p then
		r.piezas = nil
	end
end

-- ===================== API =====================

-- Muestra el cartel para un combo de n donaciones. Con n menor que 2 no hace
-- nada: una donacion sola no es combo.
--
-- nombreRanura: que cartel es. Sin nada, el de siempre. "perro" y "gato" son
-- los dos lados de un choque, cada uno con su cuenta.
-- modelo: de que mascota colgarse. Sin nada, de la que este empujando.
function Combo.mostrar(n: number, nombreRanura: string?, modelo: Instance?)
	if type(n) ~= "number" or n < 2 then
		return
	end

	local r = ranuraDe(nombreRanura)
	-- modelo ya no se usa para nada: el cartel vive en un punto fijo de la
	-- pantalla. Se sigue recibiendo para no tocar las dieciseis llamadas del
	-- LocalScript, y se guarda solo para que el log diga de que lado vino.
	r.modelo = modelo
	r.generacion += 1
	local mia = r.generacion
	r.numeroActual = n
	r.persistente = n >= PERSISTE_DESDE

	task.spawn(function()
		local primera = not vivas(r)
		log(string.format("mostrar %s x%d (de %s) %s", r.nombre, n, comoSeLlama(modelo),
			primera and "(cartel nuevo)" or "(sube el que ya estaba)"))
		if primera then
			r.piezas = construir(r)
			if not r.piezas then
				log(string.format("  %s no se pudo dibujar: todavia no hay PlayerGui", r.nombre))
				return
			end
		end
		local p = r.piezas
		if not p or r.generacion ~= mia then
			return
		end

		aplicar(r, p, n)
		reproducirVoz(n)
		if not golpear(r, p, mia, primera) then
			return
		end

		-- Desde PERSISTE_DESDE no se va solo: lo baja el vigilante cuando
		-- termina la donacion.
		if r.persistente then
			return
		end
		task.wait(SEGUNDOS_QUIETO)
		if r.generacion ~= mia then
			return
		end
		desvanecer(r, p, mia)
	end)
end

-- Baja el cartel con su animacion de salida.
function Combo.ocultar(nombreRanura: string?)
	local r = ranuraDe(nombreRanura)
	if r.piezas or r.numeroActual > 0 then
		log(string.format("ocultar %s (estaba en x%d)", r.nombre, r.numeroActual))
	end
	r.generacion += 1
	local mia = r.generacion
	r.persistente = false
	r.numeroActual = 0
	r.modelo = nil
	local p = r.piezas
	r.piezas = nil
	detenerSacudida(r)
	if not p then
		return
	end
	task.spawn(function()
		desvanecer(r, p, mia)
	end)
end

-- Baja todos los carteles. Para cuando termina una pelea y hay que limpiar los
-- dos lados sin tener que acordarse de cuales habia.
function Combo.ocultarTodo()
	for nombre in ranuras do
		Combo.ocultar(nombre)
	end
end

-- Vigilante del cartel persistente: lo baja cuando termina la donacion. Antes
-- tambien tenia que recolgarlo cada vez que moria la mascota de la que
-- colgaba; en la pantalla eso ya no pasa, el cartel se queda donde esta.
task.spawn(function()
	while true do
		task.wait(0.1)
		for _, r in ranuras do
			if r.persistente and not Estado.isMoving then
				log(string.format("baja %s: Mai dejo de moverse", r.nombre))
				Combo.ocultar(r.nombre)
			end
		end
	end
end)

return Combo
