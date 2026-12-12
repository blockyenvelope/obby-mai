--!strict
-- Combo
-- Cartel "xN" estilo brasa: entra de golpe, tiembla, y la paleta, el tamano y
-- la sacudida escalan con el numero. Va pegado a la mascota, justo encima del
-- cartel del nombre del donante, sin taparlo.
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

-- Mismo punto de anclaje que el cartel del nombre, que vive a 5 studs.
local ALTURA_STUDS = 5
-- Separacion en pixeles entre el borde de abajo del combo y el centro del
-- nombre. El nombre mide 40 px de alto, o sea 20 hacia arriba: con 26 queda
-- holgura. Sube este numero si lo ves muy pegado.
local SEPARACION = 26
-- Multiplicador global del tamano. Si el cartel sale muy chico o muy grande,
-- este es el unico numero que hay que mover.
local ESCALA = 1
-- Desde este combo el cartel se queda hasta que termina la donacion.
local PERSISTE_DESDE = 5
-- Para los combos que no persisten: cuanto se queda quieto antes de irse.
local SEGUNDOS_QUIETO = 1.1
local SEGUNDOS_SALIDA = 0.35
-- Hasta cuantos segundos esperar a que haya una mascota viva. La segunda
-- donacion suele llegar mientras la mascota se esta reemplazando en la
-- animacion de entrada, y sin esta espera ese combo no se veria nunca.
local SEGUNDOS_ESPERA_MASCOTA = 1.2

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

-- El cartel sigue en pie? Muere junto con la mascota a la que esta colgado.
local function vivas(r: Ranura): boolean
	local p = r.piezas
	return p ~= nil and p.marco.Parent ~= nil
end

-- La parte de la mascota a la que colgar el cartel: la misma a la que el juego
-- le cuelga el nombre.
local function parteDe(modelo: Instance?): BasePart?
	if not modelo or not modelo.Parent then
		return nil
	end
	if modelo:IsA("BasePart") then
		return modelo
	end
	return modelo:FindFirstChildWhichIsA("BasePart", true)
end

-- De donde colgarse cuando no hay ninguna mascota. Sin esto, una racha de
-- donaciones chicas no se veria nunca: cada una termina su movimiento antes de
-- que llegue la siguiente, asi que en el momento de mostrar el cartel no hay
-- mascota a la que agarrarse.
local function parteDeMai(): BasePart?
	local pj = jugador.Character
	if not pj then
		return nil
	end
	local parte = pj:FindFirstChild("Head") or pj:FindFirstChild("HumanoidRootPart")
	if parte and parte:IsA("BasePart") then
		return parte
	end
	return nil
end

-- Espera a que haya una mascota viva, hasta el limite.
local function esperarParte(r: Ranura, mia: number): BasePart?
	local limite = os.clock() + SEGUNDOS_ESPERA_MASCOTA
	while true do
		if r.generacion ~= mia then
			return nil
		end
		local parte = parteDe(r.modelo or Estado.esferaActual)
		if parte then
			return parte
		end
		if os.clock() >= limite then
			-- La ranura con mascota propia (las del choque) espera a la suya y a
			-- ninguna otra. La principal se cuelga de Mai antes que no verse.
			return (r.modelo == nil) and parteDeMai() or nil
		end
		task.wait()
	end
end

local function construir(parte: BasePart, r: Ranura): Piezas
	local nombreGui = "ComboGui_" .. r.nombre
	local viejo = parte:FindFirstChild(nombreGui)
	if viejo then
		viejo:Destroy()
	end

	local bill = Instance.new("BillboardGui")
	bill.Name = nombreGui
	bill.Size = UDim2.fromOffset(400, 220)
	bill.StudsOffset = Vector3.new(0, ALTURA_STUDS, 0)
	bill.AlwaysOnTop = true
	bill.MaxDistance = 200
	bill.Parent = parte

	-- El billboard queda centrado en el mismo punto que el nombre. El
	-- contenedor se ancla por abajo y sube SEPARACION pixeles desde ese centro,
	-- asi el combo siempre queda por encima del nombre y nunca sobre el.
	local marco = Instance.new("Frame")
	marco.Name = "Contenedor"
	marco.AnchorPoint = Vector2.new(0.5, 1)
	marco.Position = UDim2.new(0.5, 0, 0.5, -SEPARACION)
	marco.Size = UDim2.fromOffset(400, 120)
	marco.BackgroundTransparency = 1
	marco.Parent = bill

	local uiEscala = Instance.new("UIScale")
	uiEscala.Scale = 1
	uiEscala.Parent = marco

	local numero = Instance.new("TextLabel")
	numero.Name = "Numero"
	numero.AnchorPoint = Vector2.new(0.5, 1)
	numero.Position = UDim2.new(0.5, 0, 1, -22)
	numero.Size = UDim2.fromOffset(400, 90)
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
	nivel.Size = UDim2.fromOffset(400, 20)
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
	local baseY = -SEPARACION
	r.sacudiendo = RunService.RenderStepped:Connect(function()
		if not marco.Parent then
			detenerSacudida(r)
			return
		end
		local dx = (math.random() - 0.5) * 2 * fuerza
		local dy = (math.random() - 0.5) * 2 * fuerza
		marco.Position = UDim2.new(0.5, dx, 0.5, baseY + dy)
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
	TweenService:Create(p.marco, info, { Position = UDim2.new(0.5, 0, 0.5, -SEPARACION - 18) }):Play()
	TweenService:Create(p.numero, info, { TextTransparency = 1 }):Play()
	TweenService:Create(p.nivel, info, { TextTransparency = 1 }):Play()
	TweenService:Create(p.borde, info, { Transparency = 1 }):Play()
	TweenService:Create(p.bordeNivel, info, { Transparency = 1 }):Play()
	task.wait(SEGUNDOS_SALIDA)
	if r.generacion ~= mia then
		return
	end
	local bill = p.marco.Parent
	if bill then
		bill:Destroy()
	end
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
	-- La mascota se asigna siempre, incluso nil: nil quiere decir "la que este
	-- empujando, o Mai si no hay ninguna". Si se guardara la anterior, un cartel
	-- seguiria colgado de la mascota de una pelea que ya termino.
	if r.modelo ~= modelo and r.piezas then
		-- Cambio de mascota: el cartel viejo colgaba de la anterior, asi que se
		-- tira y se rehace sobre la nueva en vez de quedarse en el aire.
		local bill = r.piezas.marco.Parent
		if bill then
			bill:Destroy()
		end
		r.piezas = nil
	end
	r.modelo = modelo
	r.generacion += 1
	local mia = r.generacion
	r.numeroActual = n
	r.persistente = n >= PERSISTE_DESDE

	task.spawn(function()
		local primera = not vivas(r)
		log(string.format("mostrar %s x%d modelo=%s %s", r.nombre, n, comoSeLlama(modelo),
			primera and "(cartel nuevo)" or "(sube el que ya estaba)"))
		if primera then
			local parte = esperarParte(r, mia)
			if not parte or r.generacion ~= mia then
				log(string.format("  %s NO se pudo colgar: no habia mascota", r.nombre))
				return
			end
			log(string.format("  %s colgado de %s (dentro de %s)", r.nombre, parte.Name,
				comoSeLlama(parte.Parent)))
			r.piezas = construir(parte, r)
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

-- Vigilante del cartel persistente. Baja el combo cuando termina la donacion,
-- y lo vuelve a colgar si la mascota fue reemplazada mientras estaba arriba.
-- Va aca y no en el LocalScript a proposito: el mismo calculo repetido en
-- varios sitios del LocalScript ya nos costo tres bugs, y asi no hay ningun
-- punto que haya que acordarse de enganchar.
task.spawn(function()
	while true do
		task.wait(0.1)
		for _, r in ranuras do
			if r.persistente then
				if not Estado.isMoving then
					log(string.format("baja %s: Mai dejo de moverse", r.nombre))
					Combo.ocultar(r.nombre)
				elseif not vivas(r) then
					local parte = parteDe(r.modelo or Estado.esferaActual)
					if not parte and r.modelo == nil then
						parte = parteDeMai()
					end
					if parte then
						log(string.format("revive %s x%d sobre %s (dentro de %s)", r.nombre,
							r.numeroActual, parte.Name, comoSeLlama(parte.Parent)))
						local p = construir(parte, r)
						r.piezas = p
						aplicar(r, p, r.numeroActual)
						p.escala.Scale = 1
					end
				end
			end
		end
	end
end)

return Combo
