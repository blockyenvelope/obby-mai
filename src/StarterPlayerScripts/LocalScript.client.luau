-- ===================== Diagnosticos =====================
-- Todos apagados. Poner en true el que haga falta cuando haya que depurar: los
-- prints quedan en el codigo, callados, en vez de borrarlos y reescribirlos.
local DIAG_CARGA = false  -- [CHECK] el LocalScript arranco y termino de cargar
local DIAG_VUELO = false  -- [VUELO] donaciones acumuladas, rotacion de nombre y combo
local DIAG_ESC = false    -- [ESC] escudo, sobrantes y resultado de los choques
local DIAG_GORDITO = false -- [GORDO] la donacion 5: el gordito y los que lo engordan

if DIAG_CARGA then print("[CHECK] 1 - arranca el LocalScript") end
-- Servicios
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local player = game.Players.LocalPlayer
local camera = workspace.CurrentCamera

-- Carpeta donde estan tus plataformas
local folder = workspace:WaitForChild("Platforms")

-- Estado compartido del cliente (ver Estado.luau)
-- WaitForChild y no indexado directo: StarterPlayerScripts se replica al
-- cliente pieza por pieza y sin orden garantizado, asi que el LocalScript
-- puede empezar a correr antes de que sus modulos hermanos hayan llegado.
local Estado = require(script.Parent:WaitForChild("Estado"))
local Camara = require(script.Parent:WaitForChild("Camara"))

-- El cartel de combo es decorativo: si el modulo no llega, el juego tiene que
-- seguir funcionando igual, asi que se reemplaza por un maniqui que no hace nada.
local Combo
do
	local ok, modulo = pcall(function()
		return require(script.Parent:WaitForChild("Combo", 10))
	end)
	if ok and type(modulo) == "table" then
		Combo = modulo
	else
		warn("[Combo] modulo no disponible, el cartel de combo queda desactivado")
		local nada = function() end
		Combo = {mostrar = nada, ocultar = nada}
	end
end

-- Precarga de assets. Tambien es opcional: si el modulo no llega, el juego anda
-- igual, solo que cada asset se baja la primera vez que se usa, que es como
-- estaba antes. No bloquea nada, corre en segundo plano.
do
	local ok, modulo = pcall(function()
		return require(script.Parent:WaitForChild("Precarga", 10))
	end)
	if ok and type(modulo) == "table" and type(modulo.iniciar) == "function" then
		modulo.iniciar()
	else
		warn("[Precarga] modulo no disponible, los assets se bajaran sobre la marcha")
	end
end

-- ===================== Pantalla limpia para las cinematicas =====================
-- Hay donaciones que son peliculas enteras y el HUD encima las ensucia. Esto
-- apaga todo lo que hay en pantalla menos lo que se quiera dejar, y devuelve la
-- funcion que lo pone como estaba.
--
-- Apaga lo que EXISTE en el momento de llamarla, no lo que venga despues: asi
-- la pantalla negra, los subtitulos y los carteles que crea la propia animacion
-- se ven igual, sin tener que ponerlos en ninguna lista.
local GUIS_QUE_SE_QUEDAN = {
	WinsGui = true,
}

local function limpiarPantalla()
	local apagados = {}
	local pg = player:FindFirstChildOfClass("PlayerGui")
	if pg then
		for _, gui in ipairs(pg:GetChildren()) do
			if gui:IsA("ScreenGui") and gui.Enabled and not GUIS_QUE_SE_QUEDAN[gui.Name] then
				gui.Enabled = false
				table.insert(apagados, gui)
			end
		end
	end
	-- Los carteles del mundo tambien salen en camara: el numero de nivel sobre la
	-- plataforma, los nombres sobre las mascotas, el combo.
	for _, d in ipairs(workspace:GetDescendants()) do
		if d:IsA("BillboardGui") and d.Enabled then
			d.Enabled = false
			table.insert(apagados, d)
		end
	end
	return function()
		for _, gui in ipairs(apagados) do
			-- Puede haberse destruido durante la animacion, y eso esta bien.
			if gui and gui.Parent then
				gui.Enabled = true
			end
		end
	end
end


-- Las variables de estado viven ahora en el modulo Estado
local donacionDioEpica
local donacionWinEpica
local donacionQuitarWin
local moverNiveles
local donacionCheemGod
local donacionGatoBotas
local verificarKickCountdown
local descontarWinsInmediato
local ejecutarRuleta
local nombreDonante = ""
local NombreDonanteEvent = game:GetService("ReplicatedStorage"):WaitForChild("NombreDonanteEvent")
NombreDonanteEvent.OnClientEvent:Connect(function(nombre)
	nombreDonante = nombre
	task.delay(5, function()
		if nombreDonante == nombre then
			nombreDonante = ""
		end
	end)
end)
local keybinds = {
	{nombre = "+3 (AnnoyingDog)", accion = "pos3", tecla = Enum.KeyCode.One},
	{nombre = "+30 (Bachicha)", accion = "pos30", tecla = Enum.KeyCode.Two},
	{nombre = "+80 (PerroBonito)", accion = "pos80", tecla = Enum.KeyCode.Three},
	{nombre = "+300 (Jotaro)", accion = "pos300", tecla = Enum.KeyCode.Four},
	{nombre = "Win Epica", accion = "win", tecla = Enum.KeyCode.Five},
	{nombre = "-3 (Maxwell)", accion = "neg3", tecla = Enum.KeyCode.Six},
	{nombre = "-30 (Minecat)", accion = "neg30", tecla = Enum.KeyCode.Seven},
	{nombre = "-80 (HelloKitty)", accion = "neg80", tecla = Enum.KeyCode.Eight},
	{nombre = "-300 (Dio)", accion = "neg300", tecla = Enum.KeyCode.Nine},
	{nombre = "Gnarpy (-1 win)", accion = "quitar", tecla = Enum.KeyCode.Zero},
	{nombre = "Za Warudo (-3 wins)", accion = "dio", tecla = Enum.KeyCode.L},
	{nombre = "+4 wins", accion = "wpos4", tecla = Enum.KeyCode.G},
	{nombre = "+10 wins", accion = "wpos10", tecla = Enum.KeyCode.H},
	{nombre = "+30 wins", accion = "wpos30", tecla = Enum.KeyCode.J},
	{nombre = "-4 wins", accion = "wneg4", tecla = Enum.KeyCode.K},
	{nombre = "-10 wins", accion = "wneg10", tecla = Enum.KeyCode.N},
	{nombre = "-30 wins", accion = "wneg30", tecla = Enum.KeyCode.M},
	{nombre = "Gato con Botas (-4 wins)", accion = "gatobotas", tecla = Enum.KeyCode.B},
	{nombre = "Debug TP 498", accion = "debug", tecla = Enum.KeyCode.P},
	{nombre = "Guao o Miau", accion = "ruleta", tecla = Enum.KeyCode.U},
	{nombre = "CheemGod (+4 wins)", accion = "cheemgod", tecla = Enum.KeyCode.V},
}

local function getNombreTecla(keyCode)
	if not keyCode then return "sin asignar" end
	local nombre = keyCode.Name
	if nombre == "One" then return "1"
	elseif nombre == "Two" then return "2"
	elseif nombre == "Three" then return "3"
	elseif nombre == "Four" then return "4"
	elseif nombre == "Five" then return "5"
	elseif nombre == "Six" then return "6"
	elseif nombre == "Seven" then return "7"
	elseif nombre == "Eight" then return "8"
	elseif nombre == "Nine" then return "9"
	elseif nombre == "Zero" then return "0"
	else return nombre end
end

-- === CIELO ESPACIAL DESDE PLATAFORMA 380 ===
local cieloEspacialActivo = false

local function actualizarCielo(index)
	local lighting = game:GetService("Lighting")
	local rs = game:GetService("ReplicatedStorage")

	if index >= 380 and not cieloEspacialActivo then
		local skyActual = lighting:FindFirstChildWhichIsA("Sky")
		if skyActual then
			skyActual.Name = "SkyNormal"
			skyActual.Parent = rs
		end
		local spaceSky = rs:FindFirstChild("SpaceSky")
		if spaceSky then
			local clon = spaceSky:Clone()
			clon.Name = "SpaceSkyActivo"
			clon.Parent = lighting
		end
		cieloEspacialActivo = true
	elseif index < 380 and cieloEspacialActivo then
		local spaceActivo = lighting:FindFirstChild("SpaceSkyActivo")
		if spaceActivo then
			spaceActivo:Destroy()
		end
		local skyNormal = rs:FindFirstChild("SkyNormal")
		if skyNormal then
			skyNormal.Parent = lighting
		end
		cieloEspacialActivo = false
	end
end

-- Variables para tracking del movimiento actual
local currentDirection = 0
local currentMovimientosRestantes = 0
local currentCantidadOriginal = 0

-- Variables para sistema de choque
local choqueActivo = false
-- TUG OF WAR (choque 300)
local tugDogPower = 0
local tugCatPower = 0
local tugOfWarActivo = false
local tugMaxAlcanzado = 0
local tugDogQueue = {}
local tugCatQueue = {}
local tugBarraFill = nil
local tugDogLabel = nil
local tugCatLabel = nil
local tugFrame = nil
-- Declarada aca arriba porque la barra vive colgada de la cabeza de Mai y ese
-- cartel muere cuando ella revive: hay que rehacerla al empezar cada pelea, y
-- eso pasa dentro de ejecutarChoque, mucho antes de donde se define.
local crearTugOfWarGui
local choqueCantidadRival = 0
local choqueEsferaRival = nil
local choqueRainbowRival = nil
local choqueNombreRival = ""

-- Obtener plataformas ordenadas por nombre
local function getOrderedPlatforms()
	local parts = folder:GetChildren()
	table.sort(parts, function(a, b)
		local numA = tonumber(a.Name:match("%d+")) or 0
		local numB = tonumber(b.Name:match("%d+")) or 0
		return numA < numB
	end)
	return parts
end

-- Cache de plataformas
local cachedPlatforms = nil
local function getPlatforms()
	if not cachedPlatforms or #cachedPlatforms < 499 then
		cachedPlatforms = getOrderedPlatforms()
	end
	return cachedPlatforms
end

-- Color arcoiris
local colorCiclo = 80
local colorOriginal = Color3.fromRGB(255, 255, 255)
local highestColoredIndex = 0

local function getRainbowColor(index)
	local hue = ((index - 1) % colorCiclo) / colorCiclo
	return Color3.fromHSV(hue, 0.8, 1)
end

local function colorearHasta(index)
	local parts = getPlatforms()
	for i = highestColoredIndex + 1, index do
		if parts[i] then
			parts[i].Color = getRainbowColor(i)
		end
	end
	if index > highestColoredIndex then
		highestColoredIndex = index
	end
end

local function descolorearDesde(index)
	local parts = getPlatforms()
	for i = index + 1, highestColoredIndex do
		if parts[i] then
			parts[i].Color = colorOriginal
		end
	end
	highestColoredIndex = index
end

local function resetearColores()
	local parts = getPlatforms()
	for i = 1, highestColoredIndex do
		if parts[i] then
			parts[i].Color = colorOriginal
		end
	end
	highestColoredIndex = 0
end

-- Sistema de notas musicales (escala cromatica completa)
local notaPitches = {
	1.0,    -- Do
	1.059,  -- Do#
	1.122,  -- Re
	1.189,  -- Re#
	1.26,   -- Mi
	1.335,  -- Fa
	1.414,  -- Fa#
	1.498,  -- Sol
	1.587,  -- Sol#
	1.682,  -- La
	1.782,  -- La#
	1.888,  -- Si
	2.0,    -- Do (octava)
}
local sonidoBase = Instance.new("Sound")
sonidoBase.SoundId = "rbxassetid://102282748227216"
sonidoBase.Volume = 0.5
sonidoBase.Parent = workspace

local sonidoActivoGlobal = true
local megalovania = {
	[131] = 0.75,
	[132] = 0.75,
	[133] = 1.5,
	[134] = 1.122,
	[135] = 1.06,
	[136] = 1.0,
	[137] = 0.89,
	[138] = 0.75,
	[139] = 0.89,
	[140] = 1.0,
}

local function tocarNota(index)
	if not sonidoActivoGlobal then return end
	if megalovania[index] then
		sonidoBase.PlaybackSpeed = megalovania[index]
	else
		local notaIndex = ((index - 1) % 13) + 1
		sonidoBase.PlaybackSpeed = notaPitches[notaIndex]
	end
	sonidoBase:Play()
end

-- Activar camara cinematica.
-- Antes esto creaba una conexion nueva sin apagar la anterior: 13 llamadas,
-- 13 fugas posibles. Ahora el modulo garantiza una sola conexion viva.
local function activarCamara(hrp)
	Camara.usar("cinematica", function(cam)
		if hrp then
			local rightVector = hrp.CFrame.RightVector
			local upVector = Vector3.new(0, 1, 0)
			local camPos = hrp.Position
				+ (rightVector * 15)
				+ (upVector * 10)
				+ (hrp.CFrame.LookVector * -10)
			cam.CFrame = CFrame.new(camPos, hrp.Position + Vector3.new(0, 2, 0))
		end
	end, Estado.fovDonacion)
end

-- Restaurar camara normal
local function desactivarCamara()
	Camara.normal()
end

-- Cola de movimientos
local moveQueue = {}
local currentTween = nil
local tweenInterrupted = false

-- Calcular duracion por step segun cantidad de movimientos
local function calcularDuracion(cantidad)
	local abs = math.abs(cantidad)
	if abs <= 5 then
		return 0.15
	elseif abs <= 50 then
		return 0.08
	elseif abs <= 250 then
		return 0.04
	else
		return 0.04
	end
end

-- ===================== Velocidad del escudo =====================
-- El escudo consumia un movimiento por paso, asi que una donacion de 300
-- tardaba mas de diez segundos: por debajo de un frame el paso no puede
-- bajar, asi que el unico arreglo es consumir varios movimientos por paso.
-- Ahora se fija el tiempo TOTAL y se reparte la cantidad en ese tiempo.
local ESCUDO_SEGUNDOS = 2.5              -- duracion objetivo del escudo completo
local ESCUDO_SEGUNDOS_MINIMO = 0.8       -- piso cuando hay donaciones esperando
local ESCUDO_RECORTE_POR_PENDIENTE = 0.5 -- cada donacion en cola lo acelera

-- Movimientos de escudo a consumir por paso. Devuelve 1 para las donaciones
-- chicas, que se siguen viendo igual que antes, y mas para las grandes o
-- cuando hay cola esperando su turno.
local function movimientosPorPasoEscudo(total, duracionPaso, pendientes)
	local objetivo = ESCUDO_SEGUNDOS
	if pendientes and pendientes > 0 then
		objetivo = objetivo / (1 + pendientes * ESCUDO_RECORTE_POR_PENDIENTE)
		objetivo = math.max(ESCUDO_SEGUNDOS_MINIMO, objetivo)
	end
	local duracionReal = math.max(duracionPaso or 0, 1 / 60)
	local pasosQueCaben = math.max(1, math.floor(objetivo / duracionReal))
	return math.max(1, math.ceil(total / pasosQueCaben))
end

-- ===================== Donaciones que se suman en vuelo =====================
-- Antes, una donacion que llegaba mientras Mai ya se movia esperaba su turno
-- en colaEpica: cuando le tocaba arrancaba de cero, destruia la mascota y
-- creaba otra. Ahora, si es del mismo tipo y la misma direccion, suma sus
-- movimientos al movimiento en curso y la mascota se queda donde esta.
--
-- sumaEnVuelo son los movimientos que todavia no se absorbieron.
-- tramosEnVuelo recuerda de quien es cada tanda, en orden de llegada, para
-- rotar el nombre sobre la mascota igual que ya hace el tug of war.
local sumaEnVuelo = 0
-- Direccion a la que pertenecen los movimientos pendientes. Importa cuando un
-- choque invierte el sentido: esas donaciones venian del lado que perdio, asi
-- que tienen que restar y no sumar.
local sumaDireccion = 0
-- Cuantas donaciones lleva la racha actual. Va aparte de tramosEnVuelo porque
-- el choque re-encola el movimiento y eso reinicia los tramos, pero la racha
-- de donaciones es la misma y el combo no debe volver a cero.
local comboActual = 0
local tramosEnVuelo = {}
-- Movimientos que faltan en total, caminata mas sobrantes. currentMovimientos-
-- Restantes no sirve para rotar el nombre porque durante la caminata solo
-- cuenta lo que falta de caminata, no lo que despues se come el escudo.
local restantesEnVuelo = 0

-- Arranca los tramos de un movimiento nuevo. Mientras la lista este vacia no
-- se acumula nada, asi que no hay carrera con el arranque del movimiento.
local function iniciarTramos(cantidadAbs, nombre)
	tramosEnVuelo = {{cantidad = cantidadAbs, nombre = nombre or ""}}
	-- sumaEnVuelo NO se borra aca. El choque y la win re-encolan el movimiento, y
	-- esto corre en cada item: borrarlo tiraba a la basura las donaciones que
	-- habian llegado durante el choque. Ahora siguen pendientes y el primer bucle
	-- que consuma las absorbe.
	restantesEnVuelo = cantidadAbs + sumaEnVuelo
	-- La racha arranca en 1 con la primera donacion de la cadena. Los movimientos
	-- re-encolados por un choque o por la win la dejan como esta.
	if comboActual == 0 then
		comboActual = 1
	end
	if DIAG_VUELO then
		print(string.format("[VUELO] INICIO movimiento cantidad=%s nombre=%q",
			tostring(cantidadAbs), tostring(nombre)))
	end
end

-- Al acumular hay que subir el total, o el nombre se quedaria atrasado hasta
-- que el bucle vuelva a recalcularlo.
local function sumarRestantes(cantidadAbs)
	restantesEnVuelo = restantesEnVuelo + cantidadAbs
end

-- Avisa cuando una donacion se va a la cola en vez de sumarse al movimiento.
-- Esa es la rama que haria que la donacion "se mande de nuevo" mas tarde.
local function diagEncolada(etiqueta, cantidad)
	if DIAG_VUELO then
		warn(string.format("[VUELO] ENCOLADA %s cantidad=%s: arranca un movimiento nuevo despues",
			tostring(etiqueta), tostring(cantidad)))
	end
end

-- cuentaCombo en false para las donaciones chicas: se suman al movimiento igual
-- que las grandes, pero su racha la lleva contarDonacionChica, que recien saca
-- cartel pasadas las 10.
local function acumularEnVuelo(cantidadAbs, nombre, cuentaCombo)
	sumaEnVuelo = sumaEnVuelo + cantidadAbs
	sumaDireccion = currentDirection
	table.insert(tramosEnVuelo, {cantidad = cantidadAbs, nombre = nombre or ""})
	sumarRestantes(cantidadAbs)
	-- El cartel de combo va aca y no en cada rama: por esta funcion pasan las
	-- ocho (las donaciones 3, 4, 8 y 9, cada una por el teclado y por el evento
	-- del servidor), asi que no queda ningun sitio que se pueda olvidar.
	if cuentaCombo ~= false then
		comboActual += 1
		Combo.mostrar(comboActual)
	end
	if DIAG_VUELO then
		print(string.format("[VUELO] ACUMULA +%s de %q -> tramos=%d suma=%d restantes=%d",
			tostring(cantidadAbs), tostring(nombre), #tramosEnVuelo, sumaEnVuelo, restantesEnVuelo))
	end
end

-- Las ocho ramas que le suman poder a una pelea en curso (las donaciones 3, 4,
-- 8 y 9, cada una por el teclado y por el evento del servidor) eran ocho copias
-- de las mismas cinco lineas. Ahora pasan todas por aca: lo que se agregue
-- queda en los ocho casos de una, sin que se pueda olvidar en ninguno.
-- En una pelea hay dos rachas, una por lado, y cada cartel cuelga de su propia
-- mascota: las 3 y 4 sobre el perro, las 8 y 9 sobre el gato. Arrancan en 1
-- porque la donacion que armo la pelea ya cuenta, asi que la siguiente del
-- mismo lado muestra x2.
local comboTugPerro = 1
local comboTugGato = 1
-- Marca que la pelea en curso lleva un combo por lado, para que al terminar se
-- sepa que hay que pasarle la racha al ganador.
local comboChoqueActivo = false
-- cuentaCombo en false para las donaciones chicas: entran a la pelea igual,
-- pero su racha la lleva contarDonacionChica, que recien muestra cartel pasadas
-- las 10. Sin esto, un +3 dentro de una pelea sacaria un x2 al instante.
local function sumarPoderTug(lado, cantidad, donante, cuentaCombo)
	if lado == "perro" then
		tugDogPower = tugDogPower + cantidad
		if tugDogPower > tugMaxAlcanzado then tugMaxAlcanzado = tugDogPower end
		table.insert(tugDogQueue, {donante = donante or "", cantidad = cantidad})
		if tugDogLabel then tugDogLabel.Text = "Dog Power: " .. tugDogPower end
		if cuentaCombo ~= false then
			comboTugPerro += 1
			Combo.mostrar(comboTugPerro, "perro", Estado.mascotaTugPerro)
		end
	else
		tugCatPower = tugCatPower + cantidad
		if tugCatPower > tugMaxAlcanzado then tugMaxAlcanzado = tugCatPower end
		table.insert(tugCatQueue, {donante = donante or "", cantidad = cantidad})
		if tugCatLabel then tugCatLabel.Text = "Cat Power: " .. tugCatPower end
		if cuentaCombo ~= false then
			comboTugGato += 1
			Combo.mostrar(comboTugGato, "gato", Estado.mascotaTugGato)
		end
	end
end

-- Donaciones chicas (1, 2, 6 y 7): no se suman en vuelo, cada una arranca su
-- propio movimiento, asi que comboActual no las cuenta nunca. Llevan su racha
-- aparte y el cartel recien sale cuando pasa de COMBO_CHICAS_MINIMO seguidas.
-- Log de combos. Se prende y apaga desde Estado.DIAG_COMBO, que tambien usa el
-- modulo Combo, asi que un solo interruptor enciende la historia completa.
local function logCombo(texto)
	if Estado.DIAG_COMBO then
		print("[CB] " .. texto)
	end
end

local COMBO_CHICAS_MINIMO = 10
-- La racha se corta por tiempo, no por "termino el movimiento". Cada +3 son
-- tres pasos y termina antes de que llegue la siguiente donacion, asi que
-- atarla al movimiento ponia la cuenta en cero cada vez y el cartel no salia
-- nunca, ni con treinta donaciones seguidas.
local COMBO_CHICAS_SEGUNDOS = 8
-- Una racha por lado: las que suben (1 y 2) y las que bajan (6 y 7). Si se
-- cruzan en un choque, cada una lleva su cuenta y su cartel sobre su propia
-- mascota, en vez de pelearse por uno solo. Las ranuras son aparte de las del
-- choque con barra para que no se tapen entre ellas.
local comboChicas = {arriba = 0, abajo = 0}
local comboChicasUltima = {arriba = 0, abajo = 0}
local RANURA_CHICA = {arriba = "chica-arriba", abajo = "chica-abajo"}
-- El teclado llama a las donaciones por su accion y el servidor por su numero.
-- Son las mismas cuatro, asi que una tabla las empareja y la cuenta sale igual
-- se mande desde donde se mande.
local ACCION_A_DONACION = {pos3 = 1, pos30 = 2, neg3 = 6, neg30 = 7}
local LADO_CHICA = {[1] = "arriba", [2] = "arriba", [6] = "abajo", [7] = "abajo"}
local function contarDonacionChica(teclaNum, etiqueta)
	logCombo(string.format("llega %s | moviendo=%s dir=%d faltan=%d tipo=%d pelea=%s | racha arriba=%d abajo=%d",
		tostring(etiqueta or teclaNum), tostring(Estado.isMoving), currentDirection,
		currentMovimientosRestantes, currentCantidadOriginal, tostring(tugOfWarActivo),
		comboChicas.arriba, comboChicas.abajo))
	local lado = LADO_CHICA[teclaNum]
	if not lado then
		-- Cualquier otra donacion corta las dos rachas, y baja sus carteles para
		-- que no queden flotando sobre el combo de la donacion nueva.
		for cual, cuenta in comboChicas do
			if cuenta > 0 then
				comboChicas[cual] = 0
				Combo.ocultar(RANURA_CHICA[cual])
			end
		end
		return
	end
	local ahora = os.clock()
	if comboChicas[lado] > 0 and (ahora - comboChicasUltima[lado]) > COMBO_CHICAS_SEGUNDOS then
		comboChicas[lado] = 0
	end
	comboChicasUltima[lado] = ahora
	comboChicas[lado] += 1
	if comboChicas[lado] > COMBO_CHICAS_MINIMO then
		-- Explicito a proposito: con "a and b or c", si b es nil se cuela c, y aca
		-- b es nil justo cuando no hay pelea. Eso pondria el cartel en el otro lado.
		local mascota = Estado.mascotaTugGato
		local otraRanura = RANURA_CHICA.arriba
		local direccionDelLado = -1
		if lado == "arriba" then
			mascota = Estado.mascotaTugPerro
			otraRanura = RANURA_CHICA.abajo
			direccionDelLado = 1
		end
		if mascota then
			-- Hay pelea: cada lado tiene la suya y los dos carteles conviven, uno
			-- sobre cada mascota.
			Combo.mostrar(comboChicas[lado], RANURA_CHICA[lado], mascota)
		elseif currentDirection == direccionDelLado or currentDirection == 0 then
			-- Sin pelea hay una sola mascota, la del movimiento en curso, y es de
			-- este lado. El cartel del otro se baja: si se quedara, se colgaria de
			-- esta misma mascota y los dos quedarian superpuestos. Ese era el bug de
			-- ver el combo del gato encima del perro.
			Combo.ocultar(otraRanura)
			Combo.mostrar(comboChicas[lado], RANURA_CHICA[lado], nil)
		else
			-- El movimiento es del otro lado. Esta racha sigue contando callada y su
			-- cartel aparece cuando le toque moverse o pelear.
			logCombo(string.format("chica %s x%d callada: se mueve el otro lado (dir=%d)",
				lado, comboChicas[lado], currentDirection))
		end
	end
	if DIAG_VUELO then
		print(string.format("[CHICA] donacion=%s lado=%s racha=%d (el cartel sale desde %d)",
			tostring(teclaNum), lado, comboChicas[lado], COMBO_CHICAS_MINIMO + 1))
	end
end

-- A quien le toca el credito segun los movimientos que faltan. Los tramos se
-- consumen en orden de llegada, asi que se cuenta desde el final hacia atras.
local function nombreDelTramoActual(restantes)
	local acumulado = 0
	for idx = #tramosEnVuelo, 1, -1 do
		acumulado = acumulado + tramosEnVuelo[idx].cantidad
		if restantes <= acumulado then
			return tramosEnVuelo[idx].nombre
		end
	end
	return tramosEnVuelo[1] and tramosEnVuelo[1].nombre or ""
end

-- Escribe el nombre sobre la mascota. Si todavia no tiene cartel lo crea, con
-- el mismo formato que usa el resto del juego.
local function mostrarNombreEnMascota(modelo, nombre)
	if not modelo then return "sin modelo" end
	if not modelo.Parent then return "modelo destruido" end
	-- Puede haber mas de un cartel sobre la misma mascota; si solo se escribe
	-- en el primero, el otro se queda con el nombre viejo y se ven los dos.
	local escritos = 0
	for _, desc in ipairs(modelo:GetDescendants()) do
		if desc.Name == "NombreDonanteGui" then
			local lblExistente = desc:FindFirstChildOfClass("TextLabel")
			if lblExistente then
				lblExistente.Text = nombre or ""
				escritos += 1
			end
		end
	end
	if escritos > 0 then
		return string.format("escrito x%d", escritos)
	end
	local bill = nil
	do
		if not nombre or nombre == "" then return "sin nombre" end
		local parte = modelo:FindFirstChildWhichIsA("BasePart", true)
		if not parte then return "sin parte" end
		bill = Instance.new("BillboardGui")
		bill.Name = "NombreDonanteGui"
		bill.Size = UDim2.new(0, 200, 0, 40)
		bill.StudsOffset = Vector3.new(0, 5, 0)
		bill.AlwaysOnTop = true
		bill.MaxDistance = 200
		local lblNuevo = Instance.new("TextLabel")
		lblNuevo.Size = UDim2.new(1, 0, 1, 0)
		lblNuevo.BackgroundTransparency = 1
		lblNuevo.TextColor3 = Color3.fromRGB(255, 255, 100)
		lblNuevo.TextStrokeTransparency = 0
		lblNuevo.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
		lblNuevo.TextScaled = true
		lblNuevo.Font = Enum.Font.GothamBold
		lblNuevo.Parent = bill
		bill.Parent = parte
	end
	local lbl = bill and bill:FindFirstChildOfClass("TextLabel")
	if not lbl then return "sin label" end
	lbl.Text = nombre or ""
	return "cartel nuevo"
end

-- Carpeta de esferas/mascotas
local esferas = workspace:WaitForChild("Esferas")

-- Crear esfera de empuje o mascota
local function crearEsferaEmpuje(hrp, step, cantidad, tipoForzado)
	local tipoCantidad = tipoForzado or cantidad

	local anclada = math.abs(cantidad) >= 50
	if tipoCantidad == -3 then
		local maxwell = esferas:FindFirstChild("Maxwell")
		if maxwell then
			local clone = maxwell:Clone()
			clone.Name = "MaxwellEmpuje"
			for _, desc in ipairs(clone:GetDescendants()) do
				if desc:IsA("JointInstance") then
					desc:Destroy()
				elseif desc:IsA("BasePart") then
					desc.Anchored = true
					desc.CanCollide = false
				end
			end
			clone.Parent = workspace
			return clone
		end

	elseif tipoCantidad == 3 then
		local dog = game:GetService("ReplicatedStorage"):FindFirstChild("AnnoyingDog")
		if dog then
			local clone = dog:Clone()
			clone.Name = "AnnoyingDogEmpuje"
			for _, desc in ipairs(clone:GetDescendants()) do
				if desc:IsA("JointInstance") then
					desc:Destroy()
				elseif desc:IsA("BasePart") then
					desc.Anchored = true
					desc.CanCollide = false
				end
			end
			clone.Parent = workspace
			return clone
		end
	elseif tipoCantidad == 30 then
		local bachicha = esferas:FindFirstChild("CompletoBachicha")
		if bachicha then
			local grupo = Instance.new("Model")
			grupo.Name = "BachichaAnillo"
			grupo.Parent = workspace

			for i = 1, 5 do
				local clone = bachicha:Clone()
				clone.Name = "Bachicha_" .. i
				for _, desc in ipairs(clone:GetDescendants()) do
					if desc:IsA("JointInstance") then
						desc:Destroy()
					elseif desc:IsA("BasePart") then
						desc.Anchored = true
						desc.CanCollide = false
					end
				end
				clone.Parent = grupo
			end
			return grupo
		end
	elseif tipoCantidad == 80 then
		local perro = game:GetService("ReplicatedStorage"):FindFirstChild("PerroBonito")
		if perro then
			local clone = perro:Clone()
			clone.Name = "PerroBonitoEmpuje"
			for _, desc in ipairs(clone:GetDescendants()) do
				if desc:IsA("JointInstance") then
					desc:Destroy()
				elseif desc:IsA("Script") or desc:IsA("LocalScript") or desc:IsA("ModuleScript") then
					desc:Destroy()
				elseif desc:IsA("BasePart") then
					desc.Anchored = true
					desc.CanCollide = false
				end
			end
			clone.Parent = workspace
			clone:ScaleTo(0.2)
			return clone
		end
	elseif tipoCantidad == -30 then
		local minecat = esferas:FindFirstChild("Minecat")
		if minecat then
			local grupo = Instance.new("Model")
			grupo.Name = "MinecatAnillo"
			grupo.Parent = workspace

			for i = 1, 5 do
				local clone = minecat:Clone()
				clone.Name = "Minecat_" .. i
				for _, desc in ipairs(clone:GetDescendants()) do
					if desc:IsA("JointInstance") then
						desc:Destroy()
					elseif desc:IsA("BasePart") then
						desc.Anchored = true
						desc.CanCollide = false
					end
				end
				clone.Parent = grupo
			end
			return grupo
		end
	elseif tipoCantidad == -80 then
		local kitty = game:GetService("ReplicatedStorage"):FindFirstChild("HelloKitty")
		if kitty then
			local clone = kitty:Clone()
			clone.Name = "HelloKittyEmpuje"
			for _, desc in ipairs(clone:GetDescendants()) do
				if desc:IsA("JointInstance") then
					desc:Destroy()
				elseif desc:IsA("Script") or desc:IsA("LocalScript") or desc:IsA("ModuleScript") then
					desc:Destroy()
				elseif desc:IsA("BasePart") then
					desc.Anchored = true
					desc.CanCollide = false
				end
			end
			clone.Parent = workspace
			clone:ScaleTo(4.5)
			return clone
		end
	elseif tipoCantidad == 301 then
		local iggyModel = game:GetService("ReplicatedStorage"):FindFirstChild("Iggy")
		if iggyModel then
			local clone = iggyModel:Clone()
			clone.Name = "IggyEmpuje"
			for _, desc in ipairs(clone:GetDescendants()) do
				if desc:IsA("JointInstance") then desc:Destroy()
				elseif desc:IsA("BasePart") then desc.Anchored = true desc.CanCollide = false end
			end
			clone.Parent = workspace
			return clone
		end
	elseif tipoCantidad == -301 then
		local bingusModel = game:GetService("ReplicatedStorage"):FindFirstChild("bingus")
		if bingusModel then
			local clone = bingusModel:Clone()
			clone.Name = "BingusEmpuje"
			clone:ScaleTo(0.01)
			for _, desc in ipairs(clone:GetDescendants()) do
				if desc:IsA("JointInstance") then desc:Destroy()
				elseif desc:IsA("BasePart") then desc.Anchored = true desc.CanCollide = false end
			end
			clone.Parent = workspace
			return clone
		end
	elseif tipoCantidad >= 200 then
		local npcsFolder = game:GetService("ReplicatedStorage"):FindFirstChild("NPCs")
		local jotaro = npcsFolder and npcsFolder:FindFirstChild("JotaroPose1")
		if jotaro then
			local clone = jotaro:Clone()
			clone.Name = "JotaroEmpuje"
			local hum = clone:FindFirstChildWhichIsA("Humanoid")
			if hum then
				hum.Health = math.huge
				hum.MaxHealth = math.huge
				hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
				hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
			end
			for _, desc in ipairs(clone:GetDescendants()) do
				if desc:IsA("Script") or desc:IsA("LocalScript") then
					desc.Enabled = false
				elseif desc:IsA("BasePart") then
					desc.Anchored = true
					desc.CanCollide = false
				end
			end
			clone.Parent = workspace
			return clone
		end
	elseif tipoCantidad == -300 then
		local npcsFolder = game:GetService("ReplicatedStorage"):FindFirstChild("NPCs")
		local dio = npcsFolder and npcsFolder:FindFirstChild("DioPose1")
		if dio then
			local clone = dio:Clone()
			clone.Name = "DioEmpuje"
			local hum = clone:FindFirstChildWhichIsA("Humanoid")
			if hum then
				hum.Health = math.huge
				hum.MaxHealth = math.huge
				hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
				hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
			end
			for _, desc in ipairs(clone:GetDescendants()) do
				if desc:IsA("Script") or desc:IsA("LocalScript") then
					desc.Enabled = false
				elseif desc:IsA("BasePart") then
					desc.Anchored = true
					desc.CanCollide = false
				end
			end
			clone.Parent = workspace
			return clone
		end
	end

	-- Fallback: si no matcheo nada pero currentCantidadOriginal tiene un tipo valido, usarlo
	local fallbackTipo = currentCantidadOriginal
	if fallbackTipo and fallbackTipo ~= tipoCantidad then
		local absFB = math.abs(fallbackTipo)
		if absFB == 3 or absFB == 30 or absFB == 80 or absFB == 300 then
			return crearEsferaEmpuje(hrp, step, cantidad, fallbackTipo)
		end
	end

	local esfera = Instance.new("Part")
	esfera.Name = "EsferaEmpuje"
	esfera.Shape = Enum.PartType.Ball
	esfera.Size = Vector3.new(4, 4, 4)
	esfera.Anchored = true
	esfera.CanCollide = false
	esfera.Material = Enum.Material.Neon
	esfera.Color = step > 0 and Color3.fromRGB(0, 200, 0) or Color3.fromRGB(200, 0, 0)
	esfera.Parent = workspace
	return esfera
end

local function actualizarEsfera(esfera, hrp, step)
	if not esfera or not hrp then return end
	local offset = step > 0 and -hrp.CFrame.LookVector * 3 or hrp.CFrame.LookVector * 3

	if esfera.Name == "AnnoyingDogEmpuje" then
		local offsetPerro = step > 0 and -hrp.CFrame.LookVector * 9 or hrp.CFrame.LookVector * 9
		local targetCFrame = CFrame.new(hrp.Position + offsetPerro) * (hrp.CFrame - hrp.CFrame.Position) * CFrame.Angles(0, -math.pi / 2, 0)
		esfera:PivotTo(targetCFrame)
		return
	end

	if esfera.Name == "RainbowTrail" then
		local offsetRainbow = step > 0 and -hrp.CFrame.LookVector * 12 or hrp.CFrame.LookVector * 12
		local targetCFrame = CFrame.new(hrp.Position + offsetRainbow) * (hrp.CFrame - hrp.CFrame.Position) * CFrame.Angles(0, math.pi, 0)
		esfera:PivotTo(targetCFrame)
		return
	end
	if esfera.Name == "IggyEmpuje" then
		local offsetIggy = step > 0 and -hrp.CFrame.LookVector * 5 or hrp.CFrame.LookVector * 5
		local targetCFrame = CFrame.new(hrp.Position + offsetIggy) * (hrp.CFrame - hrp.CFrame.Position) * CFrame.Angles(0, math.pi, 0)
		esfera:PivotTo(targetCFrame)
		return
	end
	if esfera.Name == "BachichaAnillo" then
		local angle = tick() * 4
		for i, clone in ipairs(esfera:GetChildren()) do
			if clone:IsA("Model") then
				local offsetAnillo = (i - 1) * (math.pi * 2 / 5)
				local x = math.cos(angle + offsetAnillo) * 10
				local z = math.sin(angle + offsetAnillo) * 10
				local pos = hrp.Position + Vector3.new(x, 0, z)
				local targetCFrame = CFrame.lookAt(pos, hrp.Position)
				clone:PivotTo(targetCFrame)
			end
		end
		return
	end
	if esfera.Name == "CorazonesOrbitando" then
		local bachichaAnillo = workspace:FindFirstChild("BachichaAnillo")
		if bachichaAnillo then
			local bachichas = bachichaAnillo:GetChildren()
			local corazones = esfera:GetChildren()
			for i, parte in ipairs(corazones) do
				if parte:IsA("BasePart") and bachichas[i] and bachichas[i]:IsA("Model") then
					local bachichaPos = bachichas[i]:GetPivot().Position
					parte.CFrame = CFrame.new(bachichaPos + Vector3.new(0, 3, 0))
				end
			end
		end
		return
	end
	if esfera.Name == "CalaverasOrbitando" then
		local minecatAnillo = workspace:FindFirstChild("MinecatAnillo")
		if minecatAnillo then
			local minecats = minecatAnillo:GetChildren()
			local calaveras = esfera:GetChildren()
			for i, parte in ipairs(calaveras) do
				if parte:IsA("BasePart") and minecats[i] and minecats[i]:IsA("Model") then
					local minecatCF = minecats[i]:GetPivot()
					local cabezaPos = minecatCF.Position + minecatCF.RightVector * 3 + Vector3.new(0, 5, 0)
					parte.CFrame = CFrame.new(cabezaPos)
				end
			end
		end
		return
	end
	if esfera.Name == "MinecatAnillo" then
		local angle = tick() * 4
		for i, clone in ipairs(esfera:GetChildren()) do
			if clone:IsA("Model") then
				local offsetAnillo = (i - 1) * (math.pi * 2 / 5)
				local x = math.cos(angle + offsetAnillo) * 12
				local z = math.sin(angle + offsetAnillo) * 12
				local pos = hrp.Position + Vector3.new(x, 0, z)
				local targetCFrame = CFrame.lookAt(pos, hrp.Position) * CFrame.Angles(0, math.pi / 2, 0)
				clone:PivotTo(targetCFrame)
			end
		end
		return
	end
	if esfera.Name == "HelloKittyEmpuje" then
		local offsetKitty = step < 0 and hrp.CFrame.LookVector * 16 or -hrp.CFrame.LookVector * 14
		local kittyPos = hrp.Position + offsetKitty
		local targetCFrame = CFrame.lookAt(kittyPos, hrp.Position)
		esfera:PivotTo(targetCFrame)
		return
	end
	if esfera.Name == "WindEfecto" then
		local dir = step > 0 and hrp.CFrame.LookVector or -hrp.CFrame.LookVector
		local targetCFrame = CFrame.lookAt(hrp.Position, hrp.Position + dir) * CFrame.Angles(math.rad(180), math.rad(90), 0)
		if esfera:IsA("Model") then
			esfera:PivotTo(targetCFrame)
		else
			esfera.CFrame = targetCFrame
		end
		return
	end
	if esfera.Name == "MaxwellEmpuje" then
		local offsetMaxwell = step > 0 and -hrp.CFrame.LookVector * 3 or hrp.CFrame.LookVector * 3
		local targetCFrame = CFrame.new(hrp.Position + offsetMaxwell) * (hrp.CFrame - hrp.CFrame.Position) * CFrame.Angles(0, math.pi, 0)
		esfera:PivotTo(targetCFrame)
		return
	end
	if esfera.Name == "JotaroEmpuje" or esfera.Name == "JotaroPose2Empuje" then
		local offsetJotaro = step > 0 and -hrp.CFrame.LookVector * 12 or hrp.CFrame.LookVector * 12
		local jotaroPos = hrp.Position + offsetJotaro
		local targetCFrame = CFrame.lookAt(jotaroPos, hrp.Position)
		esfera:PivotTo(targetCFrame)
		return
	end

	if esfera.Name == "PerroBonitoEmpuje" then
		local offsetPerro = step > 0 and -hrp.CFrame.LookVector * 13 or hrp.CFrame.LookVector * 11
		local perroPos = hrp.Position + offsetPerro
		local targetCFrame = CFrame.lookAt(perroPos, hrp.Position) * CFrame.Angles(0, math.rad(-90), 0)
		esfera:PivotTo(targetCFrame)
		return
	end
	if esfera.Name == "DioEmpuje" or esfera.Name == "DioPose2Empuje" then
		local offsetDio = step < 0 and hrp.CFrame.LookVector * 12 or -hrp.CFrame.LookVector * 12
		local dioPos = hrp.Position + offsetDio
		local targetCFrame = CFrame.lookAt(dioPos, hrp.Position)
		esfera:PivotTo(targetCFrame)
		return
	end
	if esfera.Name == "BingusEmpuje" then
		local offsetBingus = step < 0 and hrp.CFrame.LookVector * 4 or -hrp.CFrame.LookVector * 4
		local bingusPos = hrp.Position + offsetBingus
		local targetCFrame = CFrame.lookAt(bingusPos, hrp.Position)
		esfera:PivotTo(targetCFrame)
		return
	end
	if esfera.Name == "MinecatEmpuje" then
		local offsetMinecat = step > 0 and -hrp.CFrame.LookVector * 6 or hrp.CFrame.LookVector * 6
		local targetCFrame = CFrame.new(hrp.Position + offsetMinecat) * (hrp.CFrame - hrp.CFrame.Position) * CFrame.Angles(0, 0, 0)
		esfera:PivotTo(targetCFrame)
		return
	end
	-- === CHOQUE 30: Abanico de 3 Bachichas ===
	if esfera.Name == "ChoqueBachichaAbanico" then
		local lookDir = -hrp.CFrame.LookVector
		local rightDir = hrp.CFrame.RightVector
		local distancia = 8
		local separacion = 5
		local hijos = esfera:GetChildren()
		for idx, clone in ipairs(hijos) do
			if clone:IsA("Model") then
				local offsetLateral = (idx - 2) * separacion
				local pos = hrp.Position + (lookDir * distancia) + (rightDir * offsetLateral)
				clone:PivotTo(CFrame.lookAt(pos, hrp.Position))
			end
		end
		return
	end
	-- === CHOQUE 30: Abanico de 3 Minecats ===
	if esfera.Name == "ChoqueMinecatAbanico" then
		local lookDir = hrp.CFrame.LookVector
		local rightDir = hrp.CFrame.RightVector
		local distancia = 8
		local separacion = 5
		local hijos = esfera:GetChildren()
		for idx, clone in ipairs(hijos) do
			if clone:IsA("Model") then
				local offsetLateral = (idx - 2) * separacion
				local pos = hrp.Position + (lookDir * distancia) + (rightDir * offsetLateral)
				clone:PivotTo(CFrame.lookAt(pos, hrp.Position) * CFrame.Angles(0, math.pi / 2, 0))
			end
		end
		return
	end
	-- === CHOQUE 30: Corazones sobre Bachichas del choque ===
	if esfera.Name == "ChoqueCorazonesAbanico" then
		local bachichaAbanico = workspace:FindFirstChild("ChoqueBachichaAbanico")
		if bachichaAbanico then
			local bachichas = bachichaAbanico:GetChildren()
			local corazones = esfera:GetChildren()
			for i, parte in ipairs(corazones) do
				if parte:IsA("BasePart") and bachichas[i] and bachichas[i]:IsA("Model") then
					local bachichaPos = bachichas[i]:GetPivot().Position
					parte.CFrame = CFrame.new(bachichaPos + Vector3.new(0, 3, 0))
				end
			end
		end
		return
	end
	-- === CHOQUE 30: Calaveras sobre Minecats del choque ===
	if esfera.Name == "ChoqueCalaverasAbanico" then
		local minecatAbanico = workspace:FindFirstChild("ChoqueMinecatAbanico")
		if minecatAbanico then
			local minecats = minecatAbanico:GetChildren()
			local calaveras = esfera:GetChildren()
			for i, parte in ipairs(calaveras) do
				if parte:IsA("BasePart") and minecats[i] and minecats[i]:IsA("Model") then
					local minecatCF = minecats[i]:GetPivot()
					local cabezaPos = minecatCF.Position + minecatCF.RightVector * 3 + Vector3.new(0, 5, 0)
					parte.CFrame = CFrame.new(cabezaPos)
				end
			end
		end
		return
	end
	esfera.CFrame = CFrame.new(hrp.Position + offset)
end

local function destruirEsfera(esfera)
	if esfera then
		esfera:Destroy()
	end
end

-- Cancelar cuenta regresiva
local function cancelarConteoFinal()
	if not Estado.enConteoFinal then return end
	Estado.enConteoFinal = false
	Estado.enWinPlatform = false
	Estado.conteoFinalValor = 10
	if Estado.conteoFrame then
		Estado.conteoFrame.Visible = false
	end
	if Estado.conteoLabel then
		Estado.conteoLabel.Text = "10"
	end
end

-- Iniciar cuenta regresiva
local function iniciarConteoFinal()
	if Estado.enConteoFinal then return end
	if Estado.winCooldown then return end
	Estado.enConteoFinal = true
	Estado.enWinPlatform = true
	Estado.conteoFinalValor = 10
	if Estado.conteoFrame then
		Estado.conteoFrame.Visible = true
	end
	if Estado.nivelLabel then
		Estado.nivelLabel.Text = "500"
	end

	task.spawn(function()
		while Estado.enConteoFinal and Estado.conteoFinalValor > 0 do
			if Estado.conteoLabel then
				Estado.conteoLabel.Text = tostring(Estado.conteoFinalValor)
			end
			task.wait(1)
			Estado.conteoFinalValor = Estado.conteoFinalValor - 1
		end

		if Estado.enConteoFinal then
			Estado.winsActuales = Estado.winsActuales + 1
			if Estado.winsLabel then
				Estado.winsLabel.Text = "Wins: " .. Estado.winsActuales .. " / " .. Estado.winsMaximas
				verificarKickCountdown()
			end

			if Estado.conteoFrame then Estado.conteoFrame.Visible = false end
			if Estado.conteoLabel then Estado.conteoLabel.Text = "10" end

			Estado.winCooldown = true
			Estado.enConteoFinal = false
			Estado.enWinPlatform = false
			Estado.conteoFinalValor = 10

			resetearColores()

			local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if hrp then
				local parts = getPlatforms()
				local primeraPlat = parts[1]
				if primeraPlat then
					Estado.lastSafePlatform = primeraPlat
					Estado.lastReachedIndex = 1
					actualizarCielo(1)
					if Estado.nivelLabel then
						Estado.nivelLabel.Text = "1"
					end
					-- Teleportar directo sobre plat 1 (no al SpawnPoint que puede estar mal alineado)
					hrp.CFrame = CFrame.new(primeraPlat.Position + Vector3.new(0, 4, 0))
				end
			end


			-- Procesar donaciones que llegaron durante el conteo final ANTES de quitar el cooldown
			if #Estado.colaPostWin > 0 then
				for _, item in ipairs(Estado.colaPostWin) do
					table.insert(Estado.colaEpica, item)
				end
				Estado.colaPostWin = {}
				Estado.winCooldown = false  -- ahora sí desbloquear, la cola se va a procesar

				-- Disparar el procesamiento de la cola
				if #Estado.colaEpica > 0 then
					local siguiente = table.remove(Estado.colaEpica, 1)
					if siguiente == "win" then
						task.spawn(function() donacionWinEpica("") end)
					elseif siguiente == "quitar" then
						task.spawn(function() donacionQuitarWin("") end)
					elseif siguiente == "dio" then
						task.spawn(donacionDioEpica)
					elseif siguiente == "cheemgod" then
						task.spawn(function() donacionCheemGod("", 4) end)
					elseif siguiente == "cheemgod10" then
						task.spawn(function() donacionCheemGod("", 10) end)
					elseif siguiente == "cheemgod30" then
						task.spawn(function() donacionCheemGod("", 30) end)
					elseif type(siguiente) == "table" and siguiente.tipo == "cheemgod" then
						task.spawn(function() donacionCheemGod(siguiente.nombre, 4) end)
					elseif type(siguiente) == "table" and siguiente.tipo == "cheemgod10" then
						task.spawn(function() donacionCheemGod(siguiente.nombre, 10) end)
					elseif type(siguiente) == "table" and siguiente.tipo == "cheemgod30" then
						task.spawn(function() donacionCheemGod(siguiente.nombre, 30) end)
					elseif type(siguiente) == "table" and siguiente.tipo == "win" then
						task.spawn(function() donacionWinEpica(siguiente.nombre) end)
					elseif type(siguiente) == "table" and siguiente.tipo == "quitar" then
						task.spawn(function() donacionQuitarWin(siguiente.nombre, 1) end)
					elseif type(siguiente) == "table" and siguiente.tipo == "quitar4" then
						task.spawn(function() donacionGatoBotas(siguiente.nombre, 4) end)
					elseif type(siguiente) == "table" and siguiente.tipo == "quitar10" then
						task.spawn(function() donacionGatoBotas(siguiente.nombre, 10) end)
					elseif type(siguiente) == "table" and siguiente.tipo == "quitar30" then
						task.spawn(function() donacionGatoBotas(siguiente.nombre, 30) end)
					elseif type(siguiente) == "table" and siguiente.tipo == "ruleta" then
						task.spawn(function() ejecutarRuleta(siguiente.nombre) end)
					elseif type(siguiente) == "table" and siguiente.cantidad then
						Estado.currentNombreDonante = siguiente.nombre or ""
						task.spawn(function() moverNiveles(siguiente) end)
					elseif type(siguiente) == "number" then
						task.spawn(function() moverNiveles(siguiente) end)
					end
				end
			else
				task.wait(1)
				Estado.winCooldown = false
			end
		end
	end)
end

-- ===== Donacion 5: el gordito sube chico y lo engordan desde los costados =====
local GORDITO_ESC_INICIAL = 0.4     -- tamano con el que aparece (1 = el de siempre)
local GORDITO_ESC_VOLADOR = 0.2     -- tamano de los que llegan volando
local GORDITO_SUBIDA = 7             -- segundos que tarda en subir hasta arriba
local GORDITO_INICIO = 3             -- a los cuantos segundos sale el primer volador
local GORDITO_ENTRE = 0.5            -- separacion entre un volador y el siguiente
local GORDITO_SEG_VUELO = 1.4        -- lo que tarda cada volador en llegar
local GORDITO_SEG_CRECER = 0.3       -- lo que tarda el grande en crecer cada mordida
local GORDITO_PAUSA_FINAL = 0.5      -- cuanto se queda arriba ya completo
local GORDITO_GIRO_BASE = 0          -- grados: si los voladores vuelan de espaldas, poner 180
-- de que borde entra cada uno. fx: -1 izquierda, 1 derecha. fy: 0 el centro, 1 el borde de arriba
local GORDITO_ENTRADAS = {
	{ fx = -1, fy =  0.45 },
	{ fx =  1, fy = -0.30 },
	{ fx = -1, fy = -0.50 },
	{ fx =  1, fy =  0.55 },
	{ fx = -1, fy =  0.05 },
	{ fx =  1, fy =  0.25 },
}

-- Donacion epica de Win
donacionWinEpica = function(nombreWin)
	if Estado.isMoving then return end
	Estado.isMoving = true

	local character = player.Character or player.CharacterAdded:Wait()
	local hrp = character:WaitForChild("HumanoidRootPart")
	local humanoid = character:WaitForChild("Humanoid")
	local parts = getPlatforms()
	local rs = game:GetService("ReplicatedStorage")

	humanoid.WalkSpeed = 0
	humanoid.JumpHeight = 6.5
	local sonidoWin = Instance.new("Sound")
	sonidoWin.SoundId = "rbxassetid://126052937189969"
	sonidoWin.Volume = Estado.volumenDonacion / 100
	sonidoWin.Parent = workspace
	sonidoWin:Play()

	camera.CameraType = Enum.CameraType.Scriptable
	local centroMapa = Vector3.new(-16.19, 501.25, 18.15)
	local camPanoramica = centroMapa + Vector3.new(200, 100, 200)
	camera.CFrame = CFrame.new(camPanoramica, centroMapa)

	local lighting = game:GetService("Lighting")
	local skyOriginal = lighting:FindFirstChildWhichIsA("Sky")
	local rainbowSky = rs:FindFirstChild("RainbowSky")
	local rainbowClonSky = nil
	if rainbowSky then
		if skyOriginal then skyOriginal.Parent = rs end
		rainbowClonSky = rainbowSky:Clone()
		rainbowClonSky.Parent = lighting
	end
	local gorditoGrande = rs:FindFirstChild("GorditoGrande")
	local clonGrande = nil
	if DIAG_GORDITO then
		warn(string.format("[GORDO] arranca. encontrado=%s clase=%s",
			tostring(gorditoGrande ~= nil), gorditoGrande and gorditoGrande.ClassName or "-"))
	end
	if gorditoGrande then
		-- un clon limpio del gordito: sin juntas, sin scripts y sin colision
		-- OJO: el ScaleTo va despues de meterlo al workspace. Un modelo sin padre no
		-- sabe calcular su pivote, asi que escalarlo antes lo manda a cualquier lado.
		local function prepararGordito(nombre)
			local clon = gorditoGrande:Clone()
			clon.Name = nombre
			for _, desc in ipairs(clon:GetDescendants()) do
				if desc:IsA("JointInstance") then
					desc:Destroy()
				elseif desc:IsA("Script") or desc:IsA("LocalScript") then
					desc.Enabled = false
				elseif desc:IsA("BasePart") then
					desc.Anchored = true
					desc.CanCollide = false
					desc.CastShadow = false
				end
			end
			return clon
		end

		clonGrande = prepararGordito("GorditoGrandeEpico")
		clonGrande.Parent = workspace
		-- OJO: el modelo ya viene con una escala propia guardada en Studio (como 250), y
		-- ScaleTo es absoluto, no relativo. Asi que todas las escalas de aca abajo son
		-- fracciones de ESA escala: 1 = el tamano de siempre, 0.4 = el 40%.
		local escalaBase = clonGrande:IsA("Model") and clonGrande:GetScale() or 1
		if escalaBase <= 0 then escalaBase = 1 end
		if clonGrande:IsA("Model") then clonGrande:ScaleTo(escalaBase * GORDITO_ESC_INICIAL) end

		local posInicio = centroMapa + Vector3.new(0, -700, 0)
		local posFinal = centroMapa + Vector3.new(0, 80, 0)
		local rotOriginal = CFrame.Angles(0, math.rad(180), 0)
		clonGrande:PivotTo(CFrame.new(posInicio) * rotOriginal)

		-- la camara esta quieta en la panoramica, asi que los bordes de la pantalla
		-- se pueden calcular una sola vez: de ahi salen volando los chicos
		local cfCam = CFrame.new(camPanoramica, centroMapa)
		local profundidad = (posFinal - camPanoramica):Dot(cfCam.LookVector)
		local mitadAlto = math.tan(math.rad(camera.FieldOfView / 2)) * profundidad
		local vp = camera.ViewportSize
		local mitadAncho = mitadAlto * ((vp.Y > 0) and (vp.X / vp.Y) or (16 / 9))
		if DIAG_GORDITO then
			local tamG = clonGrande:IsA("Model") and clonGrande:GetExtentsSize() or Vector3.zero
			local parte = clonGrande:FindFirstChildWhichIsA("BasePart", true)
			local pivote = clonGrande:GetPivot().Position
			warn(string.format("[GORDO] prof=%.0f mitadAncho=%.0f pantalla=%dx%d base=%.1f fraccion=%.2f tam=(%.0f,%.0f,%.0f)",
				profundidad, mitadAncho, vp.X, vp.Y, escalaBase,
				(clonGrande:IsA("Model") and clonGrande:GetScale() or 0) / escalaBase, tamG.X, tamG.Y, tamG.Z))
			warn(string.format("[GORDO] debe ir a (%.0f,%.0f,%.0f). pivote=(%.0f,%.0f,%.0f) parte '%s'=(%.0f,%.0f,%.0f)",
				posInicio.X, posInicio.Y, posInicio.Z, pivote.X, pivote.Y, pivote.Z,
				parte and parte.Name or "ninguna",
				parte and parte.Position.X or 0, parte and parte.Position.Y or 0, parte and parte.Position.Z or 0))
		end
		local function puntoBorde(fx, fy, margen)
			return cfCam.Position
				+ cfCam.LookVector * profundidad
				+ cfCam.RightVector * (fx * mitadAncho + (fx >= 0 and margen or -margen))
				+ cfCam.UpVector * (fy * mitadAlto)
		end

		local posGrande = posInicio      -- donde esta ahora: los voladores le apuntan ahi
		local escalaAplicada = GORDITO_ESC_INICIAL
		local escalaEnModelo = escalaAplicada   -- lo ultimo que se le paso a ScaleTo
		local escalaDesde, escalaHasta, escalaInicio = escalaAplicada, escalaAplicada, -1
		local mordidas = 0               -- cuantos lo alcanzaron
		local totalVoladores = #GORDITO_ENTRADAS
		local pasoEscala = (1 - GORDITO_ESC_INICIAL) / math.max(totalVoladores, 1)
		local voladores = {}
		local proximo = 1

		local subidaTotal = GORDITO_SUBIDA
		local subidaInicio = tick()

		while true do
			local elapsed = tick() - subidaInicio
			local alpha = math.min(elapsed / subidaTotal, 1)
			local eased = 1 - (1 - alpha) * (1 - alpha)
			posGrande = posInicio:Lerp(posFinal, eased)

			-- sale el siguiente volador cuando le toca
			while proximo <= totalVoladores and elapsed >= GORDITO_INICIO + (proximo - 1) * GORDITO_ENTRE do
				local entrada = GORDITO_ENTRADAS[proximo]
				local chico = prepararGordito("GorditoVolador" .. proximo)
				chico.Parent = workspace
				if chico:IsA("Model") then chico:ScaleTo(escalaBase * GORDITO_ESC_VOLADOR) end
				-- ya medido de verdad: se corre su propio ancho mas alla del borde
				local margen = 5
				if chico:IsA("Model") then
					local tam = chico:GetExtentsSize()
					margen = math.max(tam.X, tam.Y, tam.Z) / 2 + 5
				end
				local desde = puntoBorde(entrada.fx, entrada.fy, margen)
				chico:PivotTo(CFrame.new(desde) * rotOriginal)
				table.insert(voladores, {modelo = chico, desde = desde, inicio = tick()})
				if DIAG_GORDITO then
					warn(string.format("[GORDO] sale el %d en t=%.2f margen=%.0f pos=(%.0f,%.0f,%.0f) a %.0f studs de la camara",
						proximo, elapsed, margen, desde.X, desde.Y, desde.Z, (desde - camPanoramica).Magnitude))
				end
				proximo = proximo + 1
			end

			-- los que van en el aire persiguen al grande y desaparecen al llegar
			for idx = #voladores, 1, -1 do
				local vuelo = voladores[idx]
				local t = math.min((tick() - vuelo.inicio) / GORDITO_SEG_VUELO, 1)
				local suave = t * (0.4 + 0.6 * t)   -- entran despacio y aceleran al final
				local pos = vuelo.desde:Lerp(posGrande, suave)
				local dir = Vector3.new(posGrande.X - pos.X, 0, posGrande.Z - pos.Z)
				if dir.Magnitude > 0.5 then
					vuelo.modelo:PivotTo(CFrame.lookAt(pos, pos + dir) * CFrame.Angles(0, math.rad(GORDITO_GIRO_BASE), 0))
				else
					vuelo.modelo:PivotTo(CFrame.new(pos) * rotOriginal)
				end
				if t >= 1 then
					vuelo.modelo:Destroy()
					table.remove(voladores, idx)
					mordidas = mordidas + 1
					escalaDesde = escalaAplicada
					escalaHasta = math.min(GORDITO_ESC_INICIAL + mordidas * pasoEscala, 1)
					escalaInicio = tick()
					if DIAG_GORDITO then
						warn(string.format("[GORDO] llego el %d -> crece de %.2f a %.2f", mordidas, escalaDesde, escalaHasta))
					end
				end
			end

			-- el grande crece de a tirones, uno por cada volador que lo alcanza.
			-- ScaleTo recorre el modelo entero, asi que solo se llama cuando el cambio
			-- ya se nota: de a saltos de 0.01 en vez de uno por frame.
			if escalaInicio > 0 then
				local t = math.min((tick() - escalaInicio) / GORDITO_SEG_CRECER, 1)
				local suave = 1 - (1 - t) * (1 - t) * (1 - t)
				escalaAplicada = escalaDesde + (escalaHasta - escalaDesde) * suave
				if clonGrande:IsA("Model") and (t >= 1 or math.abs(escalaAplicada - escalaEnModelo) >= 0.01) then
					escalaEnModelo = escalaAplicada
					clonGrande:ScaleTo(escalaBase * escalaEnModelo)
				end
				if t >= 1 then escalaInicio = -1 end
			end
			clonGrande:PivotTo(CFrame.new(posGrande) * rotOriginal)

			local listo = alpha >= 1 and proximo > totalVoladores and #voladores == 0 and escalaInicio < 0
			if listo or elapsed > subidaTotal + 10 then break end
			task.wait()
		end

		-- si algo quedo a medio camino, que igual termine del tamano de siempre
		for _, vuelo in ipairs(voladores) do vuelo.modelo:Destroy() end
		if clonGrande:IsA("Model") and clonGrande:GetScale() < escalaBase then clonGrande:ScaleTo(escalaBase) end
		clonGrande:PivotTo(CFrame.new(posFinal) * rotOriginal)

		if DIAG_GORDITO then
			local tamF = clonGrande:IsA("Model") and clonGrande:GetExtentsSize() or Vector3.zero
			warn(string.format("[GORDO] termina. mordidas=%d fraccion=%.2f tam=(%.0f,%.0f,%.0f)", mordidas,
				(clonGrande:IsA("Model") and clonGrande:GetScale() or 0) / escalaBase, tamF.X, tamF.Y, tamF.Z))
		end
		task.wait(GORDITO_PAUSA_FINAL)
		clonGrande:Destroy()
	end

	activarCamara(hrp)

	local grupoMascotas = Instance.new("Model")
	grupoMascotas.Name = "MascotasWinAnillo"
	grupoMascotas.Parent = workspace

	local nombresModelos = {"PerroConejo", "PerroConejo", "PerroManzana"}
	for idx, nombre in ipairs(nombresModelos) do
		local modelo = rs:FindFirstChild(nombre)
		if modelo then
			local clone = modelo:Clone()
			clone.Name = nombre .. "_" .. idx
			for _, desc in ipairs(clone:GetDescendants()) do
				if desc:IsA("JointInstance") then
					desc:Destroy()
				elseif desc:IsA("Script") or desc:IsA("LocalScript") then
					desc.Enabled = false
				elseif desc:IsA("BasePart") then
					desc.Anchored = true
					desc.CanCollide = false
				end
			end
			clone.Parent = grupoMascotas
			clone:ScaleTo(2)
		end
	end

	local winPlatform = workspace:FindFirstChild("WinPlatform")
	local partsConWin = {}
	for _, p in ipairs(parts) do
		table.insert(partsConWin, p)
	end
	if winPlatform then
		table.insert(partsConWin, winPlatform)
	end

	local closestIndex = Estado.lastReachedIndex
	local targetIndex = #partsConWin
	local durationPerStep = 0.01
	local i = closestIndex + 1

	while i <= targetIndex do
		local platform = partsConWin[i]
		if platform then
			local targetPosition = platform.Position + Vector3.new(0, 4, 0)
			local nextIndex = math.min(i + 1, #partsConWin)
			local lookPos
			if nextIndex == i then
				lookPos = targetPosition + hrp.CFrame.LookVector * 5
			else
				local nextPlatform = partsConWin[nextIndex]
				lookPos = Vector3.new(
					nextPlatform.Position.X,
					targetPosition.Y,
					nextPlatform.Position.Z
				)
			end
			local targetCFrame = CFrame.lookAt(targetPosition, lookPos)

			local startCFrame = hrp.CFrame
			local elapsed = 0
			while elapsed < durationPerStep do
				elapsed = elapsed + task.wait()
				local alpha = math.min(elapsed / durationPerStep, 1)
				hrp.CFrame = startCFrame:Lerp(targetCFrame, alpha)
				if grupoMascotas then
					local angle = tick() * 4
					local hijos = grupoMascotas:GetChildren()
					for idx, clone in ipairs(hijos) do
						if clone:IsA("Model") then
							local offsetAnillo = (idx - 1) * (math.pi * 2 / #hijos)
							local x = math.cos(angle + offsetAnillo) * 8
							local z = math.sin(angle + offsetAnillo) * 8
							local pos = hrp.Position + Vector3.new(x, 0, z)
							local targetCF = CFrame.lookAt(pos, hrp.Position)
							clone:PivotTo(targetCF)
						end
					end
				end
			end
			hrp.CFrame = targetCFrame

			if platform.Name == "WinPlatform" then
				Estado.lastReachedIndex = #partsConWin
				if Estado.nivelLabel then
					Estado.nivelLabel.Text = "500"
				end
				colorearHasta(#parts)
			else
				Estado.lastSafePlatform = platform
				Estado.lastReachedIndex = i
				if Estado.nivelLabel then
					Estado.nivelLabel.Text = tostring(i)
				end
				colorearHasta(i)
			end
		end
		i = i + 1
	end

	if grupoMascotas then
		grupoMascotas:Destroy()
	end

	Estado.winsActuales = Estado.winsActuales + 1
	if Estado.winsLabel then
		Estado.winsLabel.Text = "Wins: " .. Estado.winsActuales .. " / " .. Estado.winsMaximas
		verificarKickCountdown()
	end

	local winMsgGui = Instance.new("ScreenGui")
	winMsgGui.Name = "WinMsgGui"
	winMsgGui.ResetOnSpawn = false
	winMsgGui.Parent = player.PlayerGui

	local winMsg = Instance.new("TextLabel")
	winMsg.Size = UDim2.new(0, 500, 0, 100)
	winMsg.Position = UDim2.new(0.5, -250, 0.4, 0)
	winMsg.BackgroundTransparency = 0.3
	winMsg.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	winMsg.TextColor3 = Color3.fromRGB(255, 215, 0)
	winMsg.TextStrokeTransparency = 0
	winMsg.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	winMsg.TextScaled = true
	winMsg.Font = Enum.Font.GothamBold
	winMsg.Text = "+1 Win gracias " .. (nombreWin or "")
	winMsg.BorderSizePixel = 0
	winMsg.Parent = winMsgGui

	task.wait(3)

	winMsgGui:Destroy()
	if sonidoWin then sonidoWin:Destroy() end
	if rainbowClonSky then rainbowClonSky:Destroy() end
	if skyOriginal then skyOriginal.Parent = lighting end
	desactivarCamara()
	resetearColores()

	local spawnLocation = workspace:FindFirstChild("SpawnPoint")
	if spawnLocation then
		Estado.lastSafePlatform = parts[1]
		Estado.lastReachedIndex = 1
		actualizarCielo(1)
		if Estado.nivelLabel then
			Estado.nivelLabel.Text = "1"
		end
		hrp.CFrame = CFrame.new(spawnLocation:GetPivot().Position + Vector3.new(0, 5, 0))
	end
	humanoid.WalkSpeed = 23
	humanoid.JumpHeight = 12
	Estado.isMoving = false
	currentDirection = 0
	currentCantidadOriginal = 0
	currentMovimientosRestantes = 0
	if #Estado.colaEpica > 0 then
		local siguiente = table.remove(Estado.colaEpica, 1)
		if siguiente == "win" then
			task.spawn(function() donacionWinEpica("") end)
		elseif siguiente == "quitar" then
			task.spawn(function() donacionQuitarWin("") end)
		elseif siguiente == "dio" then
			task.spawn(donacionDioEpica)
		elseif siguiente == "cheemgod" then
			task.spawn(function() donacionCheemGod("", 4) end)
		elseif siguiente == "cheemgod10" then
			task.spawn(function() donacionCheemGod("", 10) end)
		elseif siguiente == "cheemgod30" then
			task.spawn(function() donacionCheemGod("", 30) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "cheemgod" then
			task.spawn(function() donacionCheemGod(siguiente.nombre, 4) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "cheemgod10" then
			task.spawn(function() donacionCheemGod(siguiente.nombre, 10) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "cheemgod30" then
			task.spawn(function() donacionCheemGod(siguiente.nombre, 30) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "win" then
			task.spawn(function() donacionWinEpica(siguiente.nombre) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "quitar" then
			task.spawn(function() donacionQuitarWin(siguiente.nombre, 1) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "quitar4" then
			task.spawn(function() donacionGatoBotas(siguiente.nombre, 4) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "quitar10" then
			task.spawn(function() donacionGatoBotas(siguiente.nombre, 10) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "quitar30" then
			task.spawn(function() donacionGatoBotas(siguiente.nombre, 30) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "ruleta" then
			task.spawn(function() ejecutarRuleta(siguiente.nombre) end)
		elseif type(siguiente) == "table" and siguiente.cantidad then
			Estado.currentNombreDonante = siguiente.nombre or ""
			task.spawn(function() moverNiveles(siguiente.cantidad) end)

		elseif type(siguiente) == "number" then
			task.spawn(function() moverNiveles(siguiente) end)
		end
	end
end

-- ===================== Donacion 0: Gnarpy =====================
-- Antes aparecia al frente de la camara y se iba derecho hacia Mai. Ahora,
-- entre esas dos cosas, se aleja y cruza la pantalla en diagonal dos veces
-- dibujando una X, y al quedar al centro sale el cartel de humillacion.
-- La camara no se mueve, asi que la X se calcula relativa a ella.
local GNARPY_DISTANCIA = 12      -- a cuantos studs de la camara cruza la X
local GNARPY_SEG_TRAZO = 0.5     -- segundos de cada diagonal de la primera X
local GNARPY_SEG_SALTO = 0.26    -- segundos del salto entre una diagonal y la otra
local GNARPY_SEG_ACERCARSE = 0.45 -- lo que tarda en alejarse del frente a la primera X
local GNARPY_SEG_GIRO = 0.22     -- lo que tarda en volver a mirar a la camara al final
-- Regreso al spawn: en vez de ir derecho por el centro, sale por un costado de
-- las plataformas y vuelve por fuera, con la camara montada detras de la cabeza.
local GNARPY_SEG_VUELTA = 4      -- lo que dura el viaje de vuelta
local GNARPY_LADO_OFFSET = 70    -- cuanto se aparta del eje del recorrido
local GNARPY_LADO = 1            -- 1 o -1 para elegir por que costado pasa
local GNARPY_VUELTA_ALTO = 25    -- cuanto sube la curva en el camino
local GNARPY_CAM_ATRAS = 7       -- camara detras del gato
local GNARPY_CAM_ALTO = 2.5      -- y un poco mas arriba, para que se vea la cabeza
local GNARPY_CAM_MIRAR = 25      -- a que distancia adelante apunta la camara
-- Cada entrada es una X. El centro y el radio van en fracciones de pantalla:
-- 0,0 es el medio y 1 es el borde de la pantalla. Un radio mayor que 1 hace que
-- la X se pase del borde, o sea que el gato entre y salga de cuadro; menor que 1
-- la mantiene dentro. La primera cruza la pantalla entera y las siguientes son
-- chicas y en otros lugares. Agrega, quita o mueve filas libremente.
local GNARPY_EQUIS = {
	{ cx = 0,     cy = 0,     radio = 2 },
	{ cx = -0.5,  cy = 0.35,  radio = 2 },
	{ cx = 0.5,   cy = -0.35, radio = 2 },
	{ cx = -0.35, cy = -0.4,  radio = 2 },
}
-- Cada X tarda esta fraccion de la anterior: menos de 1 es ir acelerando.
-- Mas bajo acelera mas fuerte: arranca lento y termina igual de rapido que antes.
local GNARPY_ACELERACION = 0.62

-- Donacion epica de quitar Win (Gnarpy) - cantidad variable: 1/4/10/30
donacionQuitarWin = function(nombreQuitar, cantidadWins)
	if Estado.isMoving then return end
	Estado.isMoving = true
	cantidadWins = cantidadWins or 1
	local character = player.Character or player.CharacterAdded:Wait()
	local hrp = character:WaitForChild("HumanoidRootPart")
	local humanoid = character:WaitForChild("Humanoid")
	local parts = getPlatforms()
	local rs = game:GetService("ReplicatedStorage")
	humanoid.WalkSpeed = 0
	humanoid.JumpHeight = 0
	hrp.Anchored = true
	-- Orientar a Mai hacia adelante antes de activar cámara
	local platSiguiente = parts[math.clamp(Estado.lastReachedIndex + 1, 1, #parts)]
	if platSiguiente then
		local lookPos = Vector3.new(platSiguiente.Position.X, hrp.Position.Y, platSiguiente.Position.Z)
		hrp.CFrame = CFrame.lookAt(hrp.Position, lookPos)
	end
	local sonidoGnarpy = Instance.new("Sound")
	sonidoGnarpy.SoundId = "rbxassetid://128971715334462"
	sonidoGnarpy.Volume = Estado.volumenDonacion / 100
	sonidoGnarpy.Parent = workspace
	sonidoGnarpy:Play()

	activarCamara(hrp)
	task.wait(0.3)

	local camaraRight = hrp.CFrame.RightVector
	local camaraLook = hrp.CFrame.LookVector

	Camara.cortar()
	local camaraFijaCFrame = camera.CFrame

	local gnarpy = rs:FindFirstChild("Gnarpy")
	local clonGnarpy = nil
	if gnarpy then
		clonGnarpy = gnarpy:Clone()
		clonGnarpy.Name = "GnarpyAbduccion"
		for _, desc in ipairs(clonGnarpy:GetDescendants()) do
			if desc:IsA("JointInstance") then
				desc:Destroy()
			elseif desc:IsA("Script") or desc:IsA("LocalScript") then
				desc.Enabled = false
			elseif desc:IsA("BasePart") then
				desc.Anchored = true
				desc.CanCollide = false
			end
		end
		clonGnarpy.Parent = workspace

		local posFrente = camaraFijaCFrame.Position + camaraFijaCFrame.LookVector * 5
		local lookHaciaCamara = camaraFijaCFrame.Position
		clonGnarpy:PivotTo(CFrame.new(posFrente, lookHaciaCamara))
		camera.CFrame = camaraFijaCFrame
		task.wait(1.5)

		local orientacionFija = CFrame.new(posFrente, lookHaciaCamara) - posFrente

		-- Punto de la pantalla en coordenadas de la camara congelada: fx y fy van
		-- de -1 a 1, donde -1 es el borde izquierdo o el de abajo. Pasarse de 1
		-- queda fuera de cuadro, que es como el gato entra y sale de la pantalla.
		local mitadAlto = math.tan(math.rad(camera.FieldOfView / 2)) * GNARPY_DISTANCIA
		local aspecto = camera.ViewportSize.X / math.max(1, camera.ViewportSize.Y)
		local mitadAncho = mitadAlto * aspecto
		local function puntoPantalla(fx, fy)
			return (camaraFijaCFrame * CFrame.new(
				fx * mitadAncho,
				fy * mitadAlto,
				-GNARPY_DISTANCIA)).Position
		end

		-- Vuela mirando hacia donde va: la cara apunta en la direccion del
		-- movimiento, asi se ve de frente cuando cruza en diagonal y no de perfil.
		local function volarEntre(desde, hasta, duracion)
			local direccion = hasta - desde
			local puedeOrientar = direccion.Magnitude > 0.01
			local inicio = tick()
			while true do
				local alpha = math.min((tick() - inicio) / duracion, 1)
				local pos = desde:Lerp(hasta, alpha)
				if puedeOrientar then
					clonGnarpy:PivotTo(CFrame.lookAt(pos, pos + direccion))
				else
					clonGnarpy:PivotTo(orientacionFija + pos)
				end
				camera.CFrame = camaraFijaCFrame
				task.wait()
				if alpha >= 1 then break end
			end
		end

		-- Al terminar la X vuelve a dar la cara a la camara, para el cartel.
		local function mirarCamara(duracion)
			local desde = clonGnarpy:GetPivot()
			local hasta = CFrame.new(desde.Position, camaraFijaCFrame.Position)
			local inicio = tick()
			while true do
				local alpha = math.min((tick() - inicio) / duracion, 1)
				clonGnarpy:PivotTo(desde:Lerp(hasta, alpha))
				camera.CFrame = camaraFijaCFrame
				task.wait()
				if alpha >= 1 then break end
			end
		end

		-- Traza una X centrada en (cx, cy): diagonal, salto por el costado, la
		-- otra diagonal. Devuelve donde quedo, para encadenar la siguiente.
		local function trazarEquis(cx, cy, radio, segTrazo, segSalto, desde, segLlegada)
			local arribaIzq = puntoPantalla(cx - radio, cy + radio)
			local abajoDer = puntoPantalla(cx + radio, cy - radio)
			local arribaDer = puntoPantalla(cx + radio, cy + radio)
			local abajoIzq = puntoPantalla(cx - radio, cy - radio)
			volarEntre(desde, arribaIzq, segLlegada)
			volarEntre(arribaIzq, abajoDer, segTrazo)
			volarEntre(abajoDer, arribaDer, segSalto)
			volarEntre(arribaDer, abajoIzq, segTrazo)
			return abajoIzq
		end

		local centroPantalla = puntoPantalla(0, 0)

		-- Una X por fila de la tabla, cada una mas rapida que la anterior.
		local donde = posFrente
		local segTrazo = GNARPY_SEG_TRAZO
		local segSalto = GNARPY_SEG_SALTO
		for indice, equis in GNARPY_EQUIS do
			-- A la primera llega despacio, alejandose del frente de la camara; a las
			-- demas salta con el ritmo que lleve en ese momento.
			local segLlegada = indice == 1 and GNARPY_SEG_ACERCARSE or segSalto
			donde = trazarEquis(equis.cx, equis.cy, equis.radio, segTrazo, segSalto, donde, segLlegada)
			segTrazo = segTrazo * GNARPY_ACELERACION
			segSalto = segSalto * GNARPY_ACELERACION
		end
		volarEntre(donde, centroPantalla, 0.4)
		mirarCamara(GNARPY_SEG_GIRO)

		-- Desde aca sigue lo que ya habia: se va hacia Mai y se la lleva al inicio.
		local posPartida = clonGnarpy:GetPivot().Position
		local posEncimaMai = hrp.Position + Vector3.new(0, 8, 0)
		local alejarTotal = 2
		local alejarInicio = tick()
		while true do
			local elapsed = tick() - alejarInicio
			local alpha = math.min(elapsed / alejarTotal, 1)
			local eased = alpha * alpha
			local posActual = posPartida:Lerp(posEncimaMai, eased)
			clonGnarpy:PivotTo(orientacionFija + posActual)
			camera.CFrame = camaraFijaCFrame
			task.wait()
			if alpha >= 1 then break end
		end
	end

	local posInicioMai = hrp.Position
	local posFinMai = hrp.Position + Vector3.new(0, 8, 0)
	local subirTotal = 2
	local subirInicio = tick()
	while true do
		local elapsed = tick() - subirInicio
		local alpha = math.min(elapsed / subirTotal, 1)
		local eased = alpha * alpha
		local posActual = posInicioMai:Lerp(posFinMai, eased)
		hrp.CFrame = CFrame.new(posActual) * (hrp.CFrame - hrp.CFrame.Position)
		task.wait()
		if alpha >= 1 then break end
	end

	local transparenciasOriginales = {}
	for _, part in ipairs(character:GetDescendants()) do
		if part:IsA("BasePart") then
			transparenciasOriginales[part] = part.Transparency
			part.Transparency = 1
		elseif part:IsA("Decal") then
			transparenciasOriginales[part] = part.Transparency
			part.Transparency = 1
		elseif part:IsA("BillboardGui") then
			part.Enabled = false
		end
	end

	Camara.cortar()

	local spawnLocation = workspace:FindFirstChild("SpawnPoint")
	if clonGnarpy and spawnLocation then
		local posGnarpy = clonGnarpy:GetPivot().Position
		local posSpawn = spawnLocation.Position + Vector3.new(0, 20, 0)
		local volarTotal = GNARPY_SEG_VUELTA
		local volarInicio = tick()

		-- El costado: perpendicular horizontal al eje que va de Mai al spawn. Los
		-- dos puntos de control de la curva se corren hacia alla, asi el vuelo se
		-- abre por fuera de las plataformas en vez de pasar por el centro.
		local hacia = posSpawn - posGnarpy
		local horizontal = Vector3.new(hacia.X, 0, hacia.Z)
		local lateral
		if horizontal.Magnitude > 1 then
			lateral = Vector3.new(-horizontal.Z, 0, horizontal.X).Unit
		else
			lateral = Vector3.new(1, 0, 0)
		end
		lateral = lateral * (GNARPY_LADO_OFFSET * GNARPY_LADO)
		local subida = Vector3.new(0, GNARPY_VUELTA_ALTO, 0)
		local control1 = posGnarpy + lateral + subida
		local control2 = posSpawn + lateral + subida

		-- Bezier cubica: la curva pasa por los extremos y se arquea hacia los
		-- controles sin tocarlos, que es justo la panza hacia afuera que queremos.
		local function curva(t)
			local u = 1 - t
			return posGnarpy * (u * u * u)
				+ control1 * (3 * u * u * t)
				+ control2 * (3 * u * t * t)
				+ posSpawn * (t * t * t)
		end

		-- La camara va montada: detras y un poco arriba del gato, mirando hacia
		-- donde vuela. Se ve la cabeza abajo en el cuadro, como si fueramos arriba.
		-- dirVuelo lo actualiza el bucle y la camara lo lee en cada frame.
		local dirVuelo = horizontal.Magnitude > 1 and horizontal.Unit or Vector3.new(0, 0, -1)
		local gnarpyCamConnection = RunService.RenderStepped:Connect(function()
			local gnarpyPos = clonGnarpy:GetPivot().Position
			local camPos = gnarpyPos
				- dirVuelo * GNARPY_CAM_ATRAS
				+ Vector3.new(0, GNARPY_CAM_ALTO, 0)
			camera.CFrame = CFrame.lookAt(camPos, gnarpyPos + dirVuelo * GNARPY_CAM_MIRAR)
		end)

		local posAnterior = posGnarpy
		while true do
			local elapsed = tick() - volarInicio
			local alpha = math.min(elapsed / volarTotal, 1)
			-- Suavizado de entrada y salida: arranca y llega despacio.
			local t = alpha * alpha * (3 - 2 * alpha)
			local posActual = curva(t)
			local delta = posActual - posAnterior
			if delta.Magnitude > 0.01 then
				dirVuelo = delta.Unit
			end
			clonGnarpy:PivotTo(CFrame.lookAt(posActual, posActual + dirVuelo))
			posAnterior = posActual
			task.wait()
			if alpha >= 1 then break end
		end

		gnarpyCamConnection:Disconnect()

		Estado.lastSafePlatform = parts[1]
		Estado.lastReachedIndex = 1
		actualizarCielo(1)
		if Estado.nivelLabel then
			Estado.nivelLabel.Text = "1"
		end
		hrp.CFrame = CFrame.new(spawnLocation.Position + Vector3.new(0, 8, 0))

		local camSpawnConnection = RunService.RenderStepped:Connect(function()
			local gnarpyPos = clonGnarpy:GetPivot().Position
			local camPos = gnarpyPos + (camaraRight * 15) + Vector3.new(0, 10, 0) + (camaraLook * -10)
			camera.CFrame = CFrame.new(camPos, gnarpyPos + Vector3.new(0, 2, 0))
		end)

		local posMaiArriba = spawnLocation.Position + Vector3.new(0, 8, 0)
		local posMaiAbajo = spawnLocation.Position + Vector3.new(0, 3, 0)
		local soltarTotal = 2
		local soltarInicio = tick()

		for part, originalTransparency in pairs(transparenciasOriginales) do
			if part and part.Parent then
				part.Transparency = originalTransparency
			end
		end
		for _, part in ipairs(character:GetDescendants()) do
			if part:IsA("BillboardGui") then
				part.Enabled = true
			end
		end

		while true do
			local elapsed = tick() - soltarInicio
			local alpha = math.min(elapsed / soltarTotal, 1)
			local eased = 1 - (1 - alpha) * (1 - alpha)
			local posActual = posMaiArriba:Lerp(posMaiAbajo, eased)
			hrp.CFrame = CFrame.new(posActual) * (hrp.CFrame - hrp.CFrame.Position)
			task.wait()
			if alpha >= 1 then break end
		end

		camSpawnConnection:Disconnect()

		local posGnarpyFinal = clonGnarpy:GetPivot().Position
		local posGnarpyArriba = posGnarpyFinal + Vector3.new(0, 50, 0)
		local irseTotal = 1
		local irseInicio = tick()
		while true do
			local elapsed = tick() - irseInicio
			local alpha = math.min(elapsed / irseTotal, 1)
			local eased = alpha * alpha
			local posActual = posGnarpyFinal:Lerp(posGnarpyArriba, eased)
			clonGnarpy:PivotTo(CFrame.new(posActual))
			task.wait()
			if alpha >= 1 then break end
		end

		clonGnarpy:Destroy()
	end

	-- Las wins ya se descontaron al inicio (antes de la animacion)
	-- Solo refrescar UI por seguridad
	if Estado.winsLabel then
		Estado.winsLabel.Text = "Wins: " .. Estado.winsActuales .. " / " .. Estado.winsMaximas
	end
	verificarKickCountdown()
	resetearColores()

	local msgGui = Instance.new("ScreenGui")
	msgGui.Name = "GnarpyMsgGui"
	msgGui.ResetOnSpawn = false
	msgGui.Parent = player.PlayerGui

	local msg = Instance.new("TextLabel")
	msg.Size = UDim2.new(0, 500, 0, 100)
	msg.Position = UDim2.new(0.5, -250, 0.4, 0)
	msg.BackgroundTransparency = 0.3
	msg.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	msg.TextColor3 = Color3.fromRGB(255, 50, 50)
	msg.TextStrokeTransparency = 0
	msg.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	msg.TextScaled = true
	msg.Font = Enum.Font.GothamBold
	msg.Text = "Hoy no mi ciela, -" .. cantidadWins .. " WIN gracias " .. (nombreQuitar or "")
	msg.BorderSizePixel = 0
	msg.Parent = msgGui

	task.wait(2)
	msgGui:Destroy()
	if sonidoGnarpy then sonidoGnarpy:Destroy() end
	desactivarCamara()
	hrp.Anchored = false
	humanoid.WalkSpeed = 23
	humanoid.JumpHeight = 12
	Estado.isMoving = false
	currentDirection = 0
	currentCantidadOriginal = 0
	currentMovimientosRestantes = 0

	if #Estado.colaEpica > 0 then
		local siguiente = table.remove(Estado.colaEpica, 1)
		if siguiente == "win" then
			task.spawn(function() donacionWinEpica("") end)
		elseif siguiente == "quitar" then
			task.spawn(function() donacionQuitarWin("") end)
		elseif siguiente == "dio" then
			task.spawn(donacionDioEpica)
		elseif siguiente == "cheemgod" then
			task.spawn(function() donacionCheemGod("", 4) end)
		elseif siguiente == "cheemgod10" then
			task.spawn(function() donacionCheemGod("", 10) end)
		elseif siguiente == "cheemgod30" then
			task.spawn(function() donacionCheemGod("", 30) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "cheemgod" then
			task.spawn(function() donacionCheemGod(siguiente.nombre, 4) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "cheemgod10" then
			task.spawn(function() donacionCheemGod(siguiente.nombre, 10) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "cheemgod30" then
			task.spawn(function() donacionCheemGod(siguiente.nombre, 30) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "win" then
			task.spawn(function() donacionWinEpica(siguiente.nombre) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "quitar" then
			task.spawn(function() donacionQuitarWin(siguiente.nombre, 1) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "quitar4" then
			task.spawn(function() donacionGatoBotas(siguiente.nombre, 4) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "quitar10" then
			task.spawn(function() donacionGatoBotas(siguiente.nombre, 10) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "quitar30" then
			task.spawn(function() donacionGatoBotas(siguiente.nombre, 30) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "ruleta" then
			task.spawn(function() ejecutarRuleta(siguiente.nombre) end)
		elseif type(siguiente) == "table" and siguiente.cantidad then
			Estado.currentNombreDonante = siguiente.nombre or ""
			task.spawn(function() moverNiveles(siguiente.cantidad) end)
		elseif type(siguiente) == "number" then
			task.spawn(function() moverNiveles(siguiente) end)
		end
	end
end

-- Donacion epica Dio Brando (-3 wins)
donacionDioEpica = function()
	if Estado.isMoving then return end
	Estado.isMoving = true
	Estado.zaWarudoActivo = true
	local character = player.Character or player.CharacterAdded:Wait()
	local hrp = character:WaitForChild("HumanoidRootPart")
	local humanoid = character:WaitForChild("Humanoid")
	local parts = getPlatforms()
	local rs = game:GetService("ReplicatedStorage")
	humanoid.WalkSpeed = 0
	humanoid.JumpHeight = 0
	hrp.Anchored = true

	local oscuroGui = Instance.new("ScreenGui")
	oscuroGui.Name = "ZaWarudoOscuroGui"
	oscuroGui.ResetOnSpawn = false
	oscuroGui.IgnoreGuiInset = true
	oscuroGui.DisplayOrder = 100
	oscuroGui.Parent = player.PlayerGui

	local oscuroFrame = Instance.new("Frame")
	oscuroFrame.Size = UDim2.new(1, 0, 1, 0)
	oscuroFrame.Position = UDim2.new(0, 0, 0, 0)
	oscuroFrame.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	oscuroFrame.BackgroundTransparency = 1
	oscuroFrame.BorderSizePixel = 0
	oscuroFrame.Parent = oscuroGui

	local oscurecerTotal = 2
	local oscurecerInicio = tick()
	while true do
		local elapsed = tick() - oscurecerInicio
		local alpha = math.min(elapsed / oscurecerTotal, 1)
		oscuroFrame.BackgroundTransparency = 1 - alpha
		task.wait()
		if alpha >= 1 then break end
	end

	local subGui = Instance.new("ScreenGui")
	subGui.Name = "ZaWarudoSubsGui"
	subGui.ResetOnSpawn = false
	subGui.IgnoreGuiInset = true
	subGui.DisplayOrder = 101
	subGui.Parent = player.PlayerGui

	local subLabel = Instance.new("TextLabel")
	subLabel.Size = UDim2.new(0, 900, 0, 100)
	subLabel.Position = UDim2.new(0.5, -450, 0.75, 0)
	subLabel.BackgroundTransparency = 1
	subLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	subLabel.TextStrokeTransparency = 0
	subLabel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	subLabel.TextScaled = true
	subLabel.Font = Enum.Font.GothamBold
	subLabel.Text = ""
	subLabel.Parent = subGui

	local subtitulos = {
		{0.0, 3.8, "Por fin...  "},
		{3.0, 5.2, "Lo logre..  "},
		{5.3, 8.5, "Invadirte, humillarte  "},
		{8.6, 12.0, "Hahahahaha...hahahaha     "},
	}
	task.spawn(function()
		local inicioReal = tick()
		for _, sub in ipairs(subtitulos) do
			local tiempoAparece, tiempoDesaparece, texto = sub[1], sub[2], sub[3]

			local esperarAparecer = tiempoAparece - (tick() - inicioReal)
			if esperarAparecer > 0 then task.wait(esperarAparecer) end

			local velocidadLetra = 0.06
			subLabel.Text = ""
			for i = 1, #texto do
				subLabel.Text = string.sub(texto, 1, i)
				task.wait(velocidadLetra)
			end

			local esperarDesaparecer = tiempoDesaparece - (tick() - inicioReal)
			if esperarDesaparecer > 0 then task.wait(esperarDesaparecer) end

			subLabel.Text = ""
		end
	end)

	local zaWarudoSound = Instance.new("Sound")
	zaWarudoSound.SoundId = "rbxassetid://75285433244979"
	zaWarudoSound.Volume = 1
	zaWarudoSound.Parent = workspace
	zaWarudoSound:Play()

	task.wait(12)

	local gotasModel = Instance.new("Model")
	gotasModel.Name = "GotasCongeladas"
	gotasModel.Parent = workspace

	local cantidadGotas = 400
	local radioGotas = 25

	for i = 1, cantidadGotas do
		local gota = Instance.new("Part")
		gota.Name = "Gota"
		gota.Shape = Enum.PartType.Ball
		local tam = math.random(15, 35) / 100
		gota.Size = Vector3.new(tam, tam * 1.8, tam)
		gota.Material = Enum.Material.Glass
		gota.Color = Color3.fromRGB(100, 180, 255)
		gota.Transparency = 0.3
		gota.Reflectance = 0.4
		gota.Anchored = true
		gota.CanCollide = false

		local anguloH = math.random() * math.pi * 2
		local anguloV = (math.random() - 0.5) * math.pi
		local dist = math.random() * radioGotas

		local x = math.cos(anguloH) * math.cos(anguloV) * dist
		local y = math.sin(anguloV) * dist + math.random(-5, 15)
		local z = math.sin(anguloH) * math.cos(anguloV) * dist

		gota.Position = hrp.Position + Vector3.new(x, y, z)
		gota.Parent = gotasModel
	end

	camera.CameraType = Enum.CameraType.Scriptable
	local lookMai = hrp.CFrame.LookVector
	local camFrenteMai = hrp.Position + (lookMai * 12) + Vector3.new(0, 3, 0)
	local camaraFrenteCFrame = CFrame.new(camFrenteMai, hrp.Position + Vector3.new(0, 2, 0))
	camera.CFrame = camaraFrenteCFrame

	local gritoSound = Instance.new("Sound")
	gritoSound.SoundId = "rbxassetid://139640565761464"
	gritoSound.Volume = 0.2
	gritoSound.Parent = workspace
	gritoSound:Play()

	task.wait(1.2)

	local quitarOscuroTotal = 0.8
	local quitarOscuroInicio = tick()
	while true do
		local elapsed = tick() - quitarOscuroInicio
		local alpha = math.min(elapsed / quitarOscuroTotal, 1)
		oscuroFrame.BackgroundTransparency = alpha
		camera.CFrame = camaraFrenteCFrame
		task.wait()
		if alpha >= 1 then break end
	end
	oscuroGui:Destroy()

	local esperaInicio = tick()
	while tick() - esperaInicio < 2 do
		camera.CFrame = camaraFrenteCFrame
		task.wait()
	end

	local giroTotal = 13
	local giroInicio = tick()
	local radioCamara = 12
	local alturaCamara = 3
	while true do
		local elapsed = tick() - giroInicio
		local alpha = math.min(elapsed / giroTotal, 1)

		local anguloActual = math.rad(-180) * alpha

		local lookMaiBase = hrp.CFrame.LookVector
		local rightMaiBase = hrp.CFrame.RightVector

		local offsetX = math.sin(anguloActual) * radioCamara
		local offsetZ = math.cos(anguloActual) * radioCamara

		local camOrbitPos = hrp.Position
			+ (rightMaiBase * offsetX)
			+ (lookMaiBase * offsetZ)
			+ Vector3.new(0, alturaCamara, 0)

		camera.CFrame = CFrame.new(camOrbitPos, hrp.Position + Vector3.new(0, 2, 0))
		task.wait()
		if alpha >= 1 then break end
	end

	if gotasModel then
		gotasModel:Destroy()
	end
	subGui:Destroy()
	if zaWarudoSound then
		zaWarudoSound:Destroy()
	end
	if gritoSound then
		gritoSound:Destroy()
	end

	local spawnLocation = workspace:FindFirstChild("SpawnPoint")
	if spawnLocation then
		Estado.lastSafePlatform = parts[1]
		Estado.lastReachedIndex = 1
		actualizarCielo(1)
		if Estado.nivelLabel then
			Estado.nivelLabel.Text = "1"
		end
		hrp.CFrame = CFrame.new(spawnLocation.Position + Vector3.new(0, 3, 0))
	end

	Estado.winsActuales = Estado.winsActuales - 3
	if Estado.winsLabel then
		Estado.winsLabel.Text = "Wins: " .. Estado.winsActuales .. " / " .. Estado.winsMaximas
		verificarKickCountdown()
	end
	resetearColores()

	camera.CameraType = Enum.CameraType.Custom
	hrp.Anchored = false
	humanoid.WalkSpeed = 23
	humanoid.JumpHeight = 12
	Estado.isMoving = false
	Estado.zaWarudoActivo = false
	currentDirection = 0
	currentCantidadOriginal = 0
	currentMovimientosRestantes = 0

	if #Estado.colaEpica > 0 then
		local siguiente = table.remove(Estado.colaEpica, 1)
		if siguiente == "win" then
			task.spawn(function() donacionWinEpica("") end)
		elseif siguiente == "quitar" then
			task.spawn(function() donacionQuitarWin("") end)
		elseif siguiente == "dio" then
			task.spawn(donacionDioEpica)
		elseif siguiente == "cheemgod" then
			task.spawn(function() donacionCheemGod("", 4) end)
		elseif siguiente == "cheemgod10" then
			task.spawn(function() donacionCheemGod("", 10) end)
		elseif siguiente == "cheemgod30" then
			task.spawn(function() donacionCheemGod("", 30) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "cheemgod" then
			task.spawn(function() donacionCheemGod(siguiente.nombre, 4) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "cheemgod10" then
			task.spawn(function() donacionCheemGod(siguiente.nombre, 10) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "cheemgod30" then
			task.spawn(function() donacionCheemGod(siguiente.nombre, 30) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "win" then
			task.spawn(function() donacionWinEpica(siguiente.nombre) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "quitar" then
			task.spawn(function() donacionQuitarWin(siguiente.nombre, 1) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "quitar4" then
			task.spawn(function() donacionGatoBotas(siguiente.nombre, 4) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "quitar10" then
			task.spawn(function() donacionGatoBotas(siguiente.nombre, 10) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "quitar30" then
			task.spawn(function() donacionGatoBotas(siguiente.nombre, 30) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "ruleta" then
			task.spawn(function() ejecutarRuleta(siguiente.nombre) end)
		elseif type(siguiente) == "table" and siguiente.cantidad then
			Estado.currentNombreDonante = siguiente.nombre or ""
			task.spawn(function() moverNiveles(siguiente.cantidad) end)
		elseif type(siguiente) == "number" then
			task.spawn(function() moverNiveles(siguiente) end)
		end
	end
end

-- =============================================
-- SISTEMA DE CHOQUE
-- =============================================

-- Determinar si una cantidad es valida para choque
local function esChoqueValido(cantidadActual, cantidadNueva)
	-- Choque tecla 1 vs 6: ambas 3/-3
	if (cantidadNueva == 3 or cantidadNueva == -3) and (cantidadActual == 3 or cantidadActual == -3) then
		if (cantidadActual > 0 and cantidadNueva < 0) or (cantidadActual < 0 and cantidadNueva > 0) then
			return true
		end
	end
	-- Choque tecla 2 vs 7: ambas 30/-30
	if (cantidadNueva == 30 or cantidadNueva == -30) and (cantidadActual == 30 or cantidadActual == -30) then
		if (cantidadActual > 0 and cantidadNueva < 0) or (cantidadActual < 0 and cantidadNueva > 0) then
			return true
		end
	end
	-- Choque tecla 3 vs 8: ambas 80/-80
	if (cantidadNueva == 80 or cantidadNueva == -80) and (cantidadActual == 80 or cantidadActual == -80) then
		if (cantidadActual > 0 and cantidadNueva < 0) or (cantidadActual < 0 and cantidadNueva > 0) then
			return true
		end
	end
	-- Choque tecla 4 vs 9: ambas 300/-300
	if (cantidadNueva == 300 or cantidadNueva == -300) and (cantidadActual == 300 or cantidadActual == -300) then
		if (cantidadActual > 0 and cantidadNueva < 0) or (cantidadActual < 0 and cantidadNueva > 0) then
			return true
		end
	end
	return false
end

-- Limpiar mascotas huerfanas del workspace
local nombresHuerfanas = {
	"AnnoyingDogEmpuje", "MaxwellEmpuje", "RainbowTrail",
	"EsferaEmpuje",
	"ChoqueBachichaAbanico", "ChoqueMinecatAbanico",
	"ChoqueCorazonesAbanico", "ChoqueCalaverasAbanico",
	"PerroBonitoEmpuje", "HelloKittyEmpuje", "KamehamehaEfecto",
	"KamehamehaEfectoAzul", "KamehamehaEfectoRosa",
	"IggyEmpuje", "BingusEmpuje", "WindEfecto",
	"JotaroEmpuje", "JotaroPose2Empuje", "StarPlatinumEmpuje",
	"DioEmpuje", "DioPose2Empuje", "TheWorldEmpuje",
}
local function limpiarMascotasHuerfanas(excluir1, excluir2)
	for _, nombre in ipairs(nombresHuerfanas) do
		for _, obj in ipairs(workspace:GetChildren()) do
			if obj.Name == nombre and obj ~= excluir1 and obj ~= excluir2 then
				obj:Destroy()
			end
		end
	end
end

-- Crear la mascota rival para el choque (posicionarla del lado opuesto)
local function crearMascotaRival(hrp, cantidadRival)
	local stepRival = cantidadRival > 0 and 1 or -1
	local esferaRival = crearEsferaEmpuje(hrp, stepRival, cantidadRival)
	if esferaRival then
		actualizarEsfera(esferaRival, hrp, stepRival)
	end
	return esferaRival
end

-- === CREAR VISUAL DEL CHOQUE 30: 3 Bachichas + 3 Minecats en abanico ===
local function crearVisualChoque30(hrp)
	local bachicha = esferas:FindFirstChild("CompletoBachicha")
	local minecat = esferas:FindFirstChild("Minecat")

	-- Grupo de 3 Bachichas (atras de Mai, empujando hacia adelante)
	local grupoBachicha = Instance.new("Model")
	grupoBachicha.Name = "ChoqueBachichaAbanico"
	grupoBachicha.Parent = workspace
	if bachicha then
		for i = 1, 3 do
			local clone = bachicha:Clone()
			clone.Name = "ChoqueBachicha_" .. i
			for _, desc in ipairs(clone:GetDescendants()) do
				if desc:IsA("JointInstance") then desc:Destroy()
				elseif desc:IsA("BasePart") then desc.Anchored = true desc.CanCollide = false end
			end
			clone.Parent = grupoBachicha
		end
	end

	-- Grupo de 3 Minecats (adelante de Mai, empujando hacia atras)
	local grupoMinecat = Instance.new("Model")
	grupoMinecat.Name = "ChoqueMinecatAbanico"
	grupoMinecat.Parent = workspace
	if minecat then
		for i = 1, 3 do
			local clone = minecat:Clone()
			clone.Name = "ChoqueMinecat_" .. i
			for _, desc in ipairs(clone:GetDescendants()) do
				if desc:IsA("JointInstance") then desc:Destroy()
				elseif desc:IsA("BasePart") then desc.Anchored = true desc.CanCollide = false end
			end
			clone.Parent = grupoMinecat
		end
	end

	-- Corazones sobre cada Bachicha
	local corazonesModel = Instance.new("Model")
	corazonesModel.Name = "ChoqueCorazonesAbanico"
	corazonesModel.Parent = workspace
	for j = 1, 3 do
		local partInvisible = Instance.new("Part")
		partInvisible.Name = "ChoqueCorazon_" .. j
		partInvisible.Size = Vector3.new(1, 1, 1)
		partInvisible.Transparency = 1
		partInvisible.Anchored = true
		partInvisible.CanCollide = false
		partInvisible.CastShadow = false
		partInvisible.Parent = corazonesModel
		local emitter = Instance.new("ParticleEmitter")
		emitter.Texture = "rbxassetid://116365749545069"
		emitter.Color = ColorSequence.new(Color3.fromRGB(255, 100, 150))
		emitter.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(0.5, 0.8), NumberSequenceKeypoint.new(1, 0)})
		emitter.Lifetime = NumberRange.new(0.5, 1.5)
		emitter.Rate = 5
		emitter.Speed = NumberRange.new(0.5, 2)
		emitter.SpreadAngle = Vector2.new(360, 360)
		emitter.LockedToPart = true
		emitter.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.7, 0), NumberSequenceKeypoint.new(1, 1)})
		emitter.Parent = partInvisible
	end

	-- Calaveras sobre cada Minecat
	local calaverasModel = Instance.new("Model")
	calaverasModel.Name = "ChoqueCalaverasAbanico"
	calaverasModel.Parent = workspace
	for j = 1, 3 do
		local partInvisible = Instance.new("Part")
		partInvisible.Name = "ChoqueCalavera_" .. j
		partInvisible.Size = Vector3.new(1, 1, 1)
		partInvisible.Transparency = 1
		partInvisible.Anchored = true
		partInvisible.CanCollide = false
		partInvisible.CastShadow = false
		partInvisible.Parent = calaverasModel
		local emitter = Instance.new("ParticleEmitter")
		emitter.Texture = "rbxassetid://73392334668289"
		emitter.Color = ColorSequence.new(Color3.fromRGB(120, 120, 120))
		emitter.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(0.5, 0.8), NumberSequenceKeypoint.new(1, 0)})
		emitter.Lifetime = NumberRange.new(0.1, 0.3)
		emitter.Rate = 20
		emitter.Speed = NumberRange.new(0, 0)
		emitter.SpreadAngle = Vector2.new(360, 360)
		emitter.LockedToPart = true
		emitter.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.7, 0), NumberSequenceKeypoint.new(1, 1)})
		emitter.Parent = partInvisible
	end

	-- Posicionar todo
	actualizarEsfera(grupoBachicha, hrp, 1)
	actualizarEsfera(grupoMinecat, hrp, -1)
	actualizarEsfera(corazonesModel, hrp, 1)
	actualizarEsfera(calaverasModel, hrp, -1)

	return grupoBachicha, grupoMinecat, corazonesModel, calaverasModel
end

-- Ejecutar la fase de choque: ambas mascotas visibles, Mai quieta, se consumen movimientos
local function ejecutarChoque(hrp, esferaOriginal, stepOriginal, movRestantesOriginal, cantidadRival, rainbowOriginal, nombreOriginal)
	local stepRival = cantidadRival > 0 and 1 or -1
	local movRestantesRival = math.abs(cantidadRival)
	local esChoque30 = (math.abs(cantidadRival) == 30)
	local esChoque80 = (math.abs(cantidadRival) == 80)
	local esChoque300 = (math.abs(cantidadRival) == 300)
	local esChoque3 = (math.abs(cantidadRival) == 3)
	-- Los choques de 3, 80 y 300 pelean en vivo: las donaciones que llegan entran
	-- a la pelea en curso. El de 3 lo hacia al reves, cortaba la pelea y armaba
	-- otra desde cero con mascota, sonido y reposicionamiento nuevos, y spameando
	-- donaciones de 3 eso era un tartamudeo. El de 30 todavia resuelve de una.
	local usaTugOfWar = esChoque300 or esChoque80 or esChoque3
	-- La barra se ve solo en los grandes. El de 3 usa la misma mecanica por
	-- dentro, pero sin indicador: son tres movimientos, no hay nada que medir.
	local muestraBarra = esChoque300 or esChoque80

	-- Limpiar mascotas huerfanas de choques anteriores (excluir la original actual)
	limpiarMascotasHuerfanas(esferaOriginal, rainbowOriginal)

	-- Reposicionar a Mai sobre la plataforma actual antes del choque
	local parts = getPlatforms()
	local platActual = parts[Estado.lastReachedIndex]
	if platActual then
		local nextIdx = math.clamp(Estado.lastReachedIndex + 1, 1, #parts)
		local nextPlat = parts[nextIdx]
		local lookPos = Vector3.new(nextPlat.Position.X, platActual.Position.Y + 4, nextPlat.Position.Z)
		hrp.CFrame = CFrame.lookAt(platActual.Position + Vector3.new(0, 4, 0), lookPos)
	end

	-- Variables para visual del choque
	local esferaRival = nil
	local rainbowRival = nil
	local choqueBachichas = nil
	local choqueMinecats = nil
	local choqueCorazones = nil
	local choqueCalaveras = nil
	local choquePerro = nil
	local choqueKitty = nil
	local choqueKameAzul = nil
	local choqueKameRosa = nil
	local choqueIggy = nil
	local choqueBingus = nil
	local choqueWindPos = nil
	local choqueWindNeg = nil
	local nombreRivalChoque80 = ""
	local nombreRivalChoque300 = ""

	if esChoque30 then
		-- CHOQUE 30: Destruir anillos originales y crear visual especial 3v3
		if esferaOriginal then esferaOriginal:Destroy() end
		if rainbowOriginal then rainbowOriginal:Destroy() end
		-- Destruir corazones y calaveras huerfanos del flujo normal
		local corazonesViejo = workspace:FindFirstChild("CorazonesOrbitando")
		if corazonesViejo then corazonesViejo:Destroy() end
		local calaverasViejo = workspace:FindFirstChild("CalaverasOrbitando")
		if calaverasViejo then calaverasViejo:Destroy() end

		choqueBachichas, choqueMinecats, choqueCorazones, choqueCalaveras = crearVisualChoque30(hrp)
	elseif esChoque80 then
		-- CHOQUE 80: PerroBonito vs HelloKitty con KAMEHAMEHAs, sin animación de entrada
		-- Destruir mascota original y su KAMEHAMEHA si existe
		if esferaOriginal then esferaOriginal:Destroy() end
		if rainbowOriginal then rainbowOriginal:Destroy() end
		local kameViejo = workspace:FindFirstChild("KamehamehaEfecto")
		if kameViejo then kameViejo:Destroy() end
		local nombrePerro = stepOriginal > 0 and (nombreOriginal or "") or (choqueNombreRival or "")
		local nombreKitty = stepOriginal < 0 and (nombreOriginal or "") or (choqueNombreRival or "")
		-- Crear PerroBonito (lado positivo, atras de Mai)
		local perro = game:GetService("ReplicatedStorage"):FindFirstChild("PerroBonito")
		if perro then
			choquePerro = perro:Clone()
			choquePerro.Name = "PerroBonitoEmpuje"
			for _, desc in ipairs(choquePerro:GetDescendants()) do
				if desc:IsA("JointInstance") then desc:Destroy()
				elseif desc:IsA("Script") or desc:IsA("LocalScript") or desc:IsA("ModuleScript") then desc:Destroy()
				elseif desc:IsA("BasePart") then desc.Anchored = true desc.CanCollide = false end
			end
			choquePerro.Parent = workspace
			choquePerro:ScaleTo(0.2)
			actualizarEsfera(choquePerro, hrp, 1)
		end
		-- Nombre del donante original en PerroBonito
		if nombrePerro ~= "" and choquePerro then
			local billNombre = Instance.new("BillboardGui")
			billNombre.Name = "NombreDonanteGui"
			billNombre.Size = UDim2.new(0, 200, 0, 40)
			billNombre.StudsOffset = Vector3.new(0, 5, 0)
			billNombre.AlwaysOnTop = true
			billNombre.MaxDistance = 200
			local lblNombre = Instance.new("TextLabel")
			lblNombre.Size = UDim2.new(1, 0, 1, 0)
			lblNombre.BackgroundTransparency = 1
			lblNombre.TextColor3 = Color3.fromRGB(255, 255, 100)
			lblNombre.TextStrokeTransparency = 0
			lblNombre.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
			lblNombre.TextScaled = true
			lblNombre.Font = Enum.Font.GothamBold
			lblNombre.Text = nombrePerro
			lblNombre.Parent = billNombre
			local parte = choquePerro:FindFirstChildWhichIsA("BasePart", true)
			if parte then billNombre.Parent = parte end
		end
		-- Crear HelloKitty (lado negativo, adelante de Mai)
		local kitty = game:GetService("ReplicatedStorage"):FindFirstChild("HelloKitty")
		if kitty then
			choqueKitty = kitty:Clone()
			choqueKitty.Name = "HelloKittyEmpuje"
			for _, desc in ipairs(choqueKitty:GetDescendants()) do
				if desc:IsA("JointInstance") then desc:Destroy()
				elseif desc:IsA("Script") or desc:IsA("LocalScript") or desc:IsA("ModuleScript") then desc:Destroy()
				elseif desc:IsA("BasePart") then desc.Anchored = true desc.CanCollide = false end
			end
			choqueKitty.Parent = workspace
			choqueKitty:ScaleTo(4.5)
			actualizarEsfera(choqueKitty, hrp, -1)
		end
		-- Nombre del rival en HelloKitty (lo captura nombreDonante global si acaba de llegar)
		local nombreRival = nombreKitty
		nombreRivalChoque80 = nombreRival
		if nombreRival ~= "" and choqueKitty then
			local billNombre = Instance.new("BillboardGui")
			billNombre.Name = "NombreDonanteGui"
			billNombre.Size = UDim2.new(0, 200, 0, 40)
			billNombre.StudsOffset = Vector3.new(0, 5, 0)
			billNombre.AlwaysOnTop = true
			billNombre.MaxDistance = 200
			local lblNombre = Instance.new("TextLabel")
			lblNombre.Size = UDim2.new(1, 0, 1, 0)
			lblNombre.BackgroundTransparency = 1
			lblNombre.TextColor3 = Color3.fromRGB(255, 255, 100)
			lblNombre.TextStrokeTransparency = 0
			lblNombre.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
			lblNombre.TextScaled = true
			lblNombre.Font = Enum.Font.GothamBold
			lblNombre.Text = nombreRival
			lblNombre.Parent = billNombre
			local parte = choqueKitty:FindFirstChildWhichIsA("BasePart", true)
			if parte then billNombre.Parent = parte end
		end
		-- KAMEHAMEHA azul (entre PerroBonito y Mai)
		local kameModel = game:GetService("ReplicatedStorage"):FindFirstChild("KAMEHAMEHA")
		if kameModel and choquePerro then
			choqueKameAzul = kameModel:Clone()
			choqueKameAzul.Name = "KamehamehaEfectoAzul"
			for _, desc in ipairs(choqueKameAzul:GetDescendants()) do
				if desc:IsA("JointInstance") then desc:Destroy()
				elseif desc:IsA("BasePart") then desc.Anchored = true desc.CanCollide = false end
			end
			choqueKameAzul.Parent = workspace
			if choqueKameAzul:FindFirstChildWhichIsA("BasePart") then choqueKameAzul:ScaleTo(0.2) end
			local perroPos = choquePerro:GetPivot().Position
			local maiPos = hrp.Position
			local medio = (perroPos + maiPos) / 2
			choqueKameAzul:PivotTo(CFrame.lookAt(medio, maiPos) * CFrame.Angles(0, math.rad(-90), 0))
		end

		-- KAMEHAMEHA rosa (entre HelloKitty y Mai)
		if kameModel and choqueKitty then
			choqueKameRosa = kameModel:Clone()
			choqueKameRosa.Name = "KamehamehaEfectoRosa"
			for _, desc in ipairs(choqueKameRosa:GetDescendants()) do
				if desc:IsA("JointInstance") then desc:Destroy()
				elseif desc:IsA("BasePart") then
					desc.Anchored = true
					desc.CanCollide = false
					desc.Color = Color3.fromRGB(255, 150, 200)
				elseif desc:IsA("ParticleEmitter") then
					desc.Color = ColorSequence.new(Color3.fromRGB(255, 150, 200))
				elseif desc:IsA("Beam") then
					desc.Color = ColorSequence.new(Color3.fromRGB(255, 150, 200))
				elseif desc:IsA("PointLight") or desc:IsA("SpotLight") then
					desc.Color = Color3.fromRGB(255, 150, 200)
				end
			end
			choqueKameRosa.Parent = workspace
			if choqueKameRosa:FindFirstChildWhichIsA("BasePart") then choqueKameRosa:ScaleTo(0.2) end
			local kittyPos = choqueKitty:GetPivot().Position
			local maiPos = hrp.Position
			local medio = (kittyPos + maiPos) / 2
			choqueKameRosa:PivotTo(CFrame.lookAt(medio, maiPos) * CFrame.Angles(0, math.rad(-90), 0))
		end
	elseif esChoque300 then
		-- CHOQUE 300: Iggy vs Bingus con Wind, sin animación de entrada
		if esferaOriginal then esferaOriginal:Destroy() end
		if rainbowOriginal then rainbowOriginal:Destroy() end
		local windViejo = workspace:FindFirstChild("WindEfecto")
		if windViejo then windViejo:Destroy() end
		local nombreIggy = stepOriginal > 0 and (nombreOriginal or "") or (choqueNombreRival or "")
		local nombreBingus = stepOriginal < 0 and (nombreOriginal or "") or (choqueNombreRival or "")
		-- Crear Iggy (lado positivo, atrás de Mai)
		local iggyModel = game:GetService("ReplicatedStorage"):FindFirstChild("Iggy")
		if iggyModel then
			choqueIggy = iggyModel:Clone()
			choqueIggy.Name = "IggyEmpuje"
			for _, desc in ipairs(choqueIggy:GetDescendants()) do
				if desc:IsA("JointInstance") then desc:Destroy()
				elseif desc:IsA("BasePart") then desc.Anchored = true desc.CanCollide = false end
			end
			choqueIggy.Parent = workspace
			actualizarEsfera(choqueIggy, hrp, 1)
			choqueIggy:PivotTo(choqueIggy:GetPivot() * CFrame.Angles(0, math.rad(-90), 0))
		end
		-- Nombre del donante original en Iggy
		if nombreIggy ~= "" and choqueIggy then
			local billNombre = Instance.new("BillboardGui")
			billNombre.Name = "NombreDonanteGui"
			billNombre.Size = UDim2.new(0, 200, 0, 40)
			billNombre.StudsOffset = Vector3.new(0, 5, 0)
			billNombre.AlwaysOnTop = true
			billNombre.MaxDistance = 200
			local lblNombre = Instance.new("TextLabel")
			lblNombre.Size = UDim2.new(1, 0, 1, 0)
			lblNombre.BackgroundTransparency = 1
			lblNombre.TextColor3 = Color3.fromRGB(255, 255, 100)
			lblNombre.TextStrokeTransparency = 0
			lblNombre.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
			lblNombre.TextScaled = true
			lblNombre.Font = Enum.Font.GothamBold
			lblNombre.Text = nombreIggy
			lblNombre.Parent = billNombre
			local parte = choqueIggy:FindFirstChildWhichIsA("BasePart", true)
			if parte then billNombre.Parent = parte end
		end

		-- Crear Bingus (lado negativo, adelante de Mai)
		local bingusModel = game:GetService("ReplicatedStorage"):FindFirstChild("bingus")
		if bingusModel then
			choqueBingus = bingusModel:Clone()
			choqueBingus.Name = "BingusEmpuje"
			choqueBingus:ScaleTo(0.01)
			for _, desc in ipairs(choqueBingus:GetDescendants()) do
				if desc:IsA("JointInstance") then desc:Destroy()
				elseif desc:IsA("BasePart") then desc.Anchored = true desc.CanCollide = false end
			end
			choqueBingus.Parent = workspace
			actualizarEsfera(choqueBingus, hrp, -1)
		end
		-- Nombre del rival en Bingus
		local nombreRival = nombreBingus
		if nombreRival ~= "" and choqueBingus then
			local billNombre = Instance.new("BillboardGui")
			billNombre.Name = "NombreDonanteGui"
			billNombre.Size = UDim2.new(0, 200, 0, 40)
			billNombre.StudsOffset = Vector3.new(0, 5, 0)
			billNombre.AlwaysOnTop = true
			billNombre.MaxDistance = 200
			local lblNombre = Instance.new("TextLabel")
			lblNombre.Size = UDim2.new(1, 0, 1, 0)
			lblNombre.BackgroundTransparency = 1
			lblNombre.TextColor3 = Color3.fromRGB(255, 255, 100)
			lblNombre.TextStrokeTransparency = 0
			lblNombre.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
			lblNombre.TextScaled = true
			lblNombre.Font = Enum.Font.GothamBold
			lblNombre.Text = nombreRival
			lblNombre.Parent = billNombre
			local parte = choqueBingus:FindFirstChildWhichIsA("BasePart", true)
			if parte then billNombre.Parent = parte end
		end
		nombreRivalChoque300 = nombreBingus
		-- Fuego positivo (Iggy, color original)
		local fuegoModel = game:GetService("ReplicatedStorage"):FindFirstChild("Fuego")
		if fuegoModel then
			choqueWindPos = fuegoModel:Clone()
			choqueWindPos.Name = "WindEfecto"
			for _, desc in ipairs(choqueWindPos:GetDescendants()) do
				if desc:IsA("BasePart") then
					desc.Anchored = true
					desc.CanCollide = false
				end
			end
			if choqueIggy then
				local iggyPos = choqueIggy:GetPivot().Position
				local maiPos = hrp.Position
				local medio = (iggyPos + maiPos) / 2
				choqueWindPos:PivotTo(CFrame.lookAt(medio, maiPos) * CFrame.Angles(math.rad(0), math.rad(0), 0))
			else
				choqueWindPos:PivotTo(hrp.CFrame)
			end
			choqueWindPos:ScaleTo(0.5)
			choqueWindPos.Parent = workspace
		end
		-- Fuego negativo (Bingus, azul)
		if fuegoModel then
			choqueWindNeg = fuegoModel:Clone()
			choqueWindNeg.Name = "WindEfecto"
			for _, desc in ipairs(choqueWindNeg:GetDescendants()) do
				if desc:IsA("BasePart") then
					desc.Anchored = true
					desc.CanCollide = false
					if desc.Name ~= "Ash1" then
						desc.Color = Color3.fromRGB(100, 150, 255)
					end
				elseif desc:IsA("ParticleEmitter") then
					if desc.Parent and desc.Parent.Name ~= "Ash1" then
						desc.Color = ColorSequence.new(Color3.fromRGB(100, 150, 255))
					end
				elseif desc:IsA("PointLight") or desc:IsA("SpotLight") then
					desc.Color = Color3.fromRGB(100, 150, 255)
				end
			end
			if choqueBingus then
				local bingusPos = choqueBingus:GetPivot().Position
				local maiPos = hrp.Position
				local medio = bingusPos:Lerp(maiPos, 0.0)
				choqueWindNeg:PivotTo(CFrame.lookAt(medio, maiPos) * CFrame.Angles(math.rad(0), math.rad(0), 0))
			else
				choqueWindNeg:PivotTo(hrp.CFrame * CFrame.Angles(0, math.rad(180), 0))
			end
			choqueWindNeg.Parent = workspace
		end
	else
		-- CHOQUE 3: Crear mascota rival normal (como antes)
		esferaRival = crearMascotaRival(hrp, cantidadRival)

		-- Crear rainbow para AnnoyingDog rival si aplica
		if esferaRival and esferaRival.Name == "AnnoyingDogEmpuje" then
			local rainbowModel = game:GetService("ReplicatedStorage"):FindFirstChild("Rainbow")
			if rainbowModel then
				rainbowRival = rainbowModel:Clone()
				rainbowRival.Name = "RainbowTrail"
				for _, desc in ipairs(rainbowRival:GetDescendants()) do
					if desc:IsA("BasePart") then
						desc.Anchored = true
						desc.CanCollide = false
					end
				end
				rainbowRival.Parent = workspace
			end
		end

		-- Sonido del rival
		local sonidoRival = nil
		if cantidadRival == 3 then
			sonidoRival = Instance.new("Sound")
			sonidoRival.SoundId = "rbxassetid://126080436228328"
			sonidoRival.Volume = Estado.volumenDonacion / 100
			sonidoRival.Parent = workspace
			sonidoRival:Play()
		elseif cantidadRival == -3 then
			sonidoRival = Instance.new("Sound")
			sonidoRival.SoundId = "rbxassetid://121986722857671"
			sonidoRival.Volume = Estado.volumenDonacion / 100
			sonidoRival.Parent = workspace
			sonidoRival:Play()
		end

		-- Actualizar posiciones iniciales de ambas mascotas
		actualizarEsfera(esferaOriginal, hrp, stepOriginal)
		if esferaRival then actualizarEsfera(esferaRival, hrp, stepRival) end
		if rainbowOriginal then actualizarEsfera(rainbowOriginal, hrp, stepOriginal) end
		if rainbowRival then actualizarEsfera(rainbowRival, hrp, stepRival) end
	end

	-- Velocidad de consumo = la misma que la donacion mas chica
	-- Las dos mascotas de la pelea, repartidas por lado, para los carteles de
	-- combo: las donaciones que suben van sobre una y las que bajan sobre la
	-- otra. Vale para los cuatro tipos de choque, con barra o sin ella; antes
	-- solo las de 80 y 300 las publicaban y por eso un choque de 3 o de 30
	-- dejaba a los dos lados compartiendo un unico cartel.
	local mascotaLadoPerro, mascotaLadoGato
	if esChoque300 then
		mascotaLadoPerro, mascotaLadoGato = choqueIggy, choqueBingus
	elseif esChoque80 then
		mascotaLadoPerro, mascotaLadoGato = choquePerro, choqueKitty
	elseif esChoque30 then
		mascotaLadoPerro, mascotaLadoGato = choqueBachichas, choqueMinecats
	elseif stepOriginal > 0 then
		mascotaLadoPerro, mascotaLadoGato = esferaOriginal, esferaRival
	else
		mascotaLadoPerro, mascotaLadoGato = esferaRival, esferaOriginal
	end
	Estado.mascotaTugPerro, Estado.mascotaTugGato = mascotaLadoPerro, mascotaLadoGato
	logCombo(string.format("PELEA mascotas perro=%s gato=%s",
		mascotaLadoPerro and mascotaLadoPerro.Name or "nada",
		mascotaLadoGato and mascotaLadoGato.Name or "nada"))

	local cantidadMenor = math.min(movRestantesOriginal, movRestantesRival)
	local durationPerConsume = calcularDuracion(cantidadMenor)
	-- TUG OF WAR: para choque 300, velocidad fija rapida 0.02s
	local dogPowerInicial = 0
	local catPowerInicial = 0
	if usaTugOfWar then
		-- Una pelea de 3 contra 3 a 0.02 por tic dura 0.06 segundos: no se ve.
		durationPerConsume = esChoque3 and 0.15 or 0.02
		dogPowerInicial = stepOriginal > 0 and movRestantesOriginal or movRestantesRival
		catPowerInicial = stepOriginal > 0 and movRestantesRival or movRestantesOriginal
		tugDogPower = dogPowerInicial
		tugCatPower = catPowerInicial
		tugMaxAlcanzado = math.max(dogPowerInicial, catPowerInicial)
		tugOfWarActivo = true
		-- Las rachas no arrancan de cero: el lado que ya venia moviendose entra
		-- con la que traia, y el que provoco el choque con 1, su primera donacion.
		-- Asi el numero que se ve en la pelea sigue al que se veia antes.
		if stepOriginal > 0 then
			comboTugPerro, comboTugGato = math.max(comboActual, 1), 1
		else
			comboTugPerro, comboTugGato = 1, math.max(comboActual, 1)
		end
		comboChoqueActivo = true
		logCombo(string.format("PELEA arranca tipo=%d perro=%d gato=%d barra=%s | combo perro=%d gato=%d",
			math.abs(cantidadRival), tugDogPower, tugCatPower, tostring(muestraBarra),
			comboTugPerro, comboTugGato))
		-- Abajo el cartel de la caminata: su mascota acaba de morir y los de la
		-- pelea ocupan ese lugar.
		Combo.ocultar()
		local nombreDogInicial = stepOriginal > 0 and (nombreOriginal or "") or (choqueNombreRival or "")
		local nombreCatInicial = stepOriginal < 0 and (nombreOriginal or "") or (choqueNombreRival or "")
		tugDogQueue = {{donante = nombreDogInicial, cantidad = dogPowerInicial}}
		tugCatQueue = {{donante = nombreCatInicial, cantidad = catPowerInicial}}
		-- El cartel muere con el personaje, asi que se rehace en cada pelea.
		crearTugOfWarGui()
		if tugFrame then tugFrame.Visible = muestraBarra end
		if tugDogLabel then tugDogLabel.Text = "Dog Power: " .. tugDogPower end
		if tugCatLabel then tugCatLabel.Text = "Cat Power: " .. tugCatPower end
		if tugBarraFill then
			local total = tugDogPower + tugCatPower
			local ratio = total > 0 and (tugDogPower / total) or 0.5
			tugBarraFill.Size = UDim2.new(ratio, 0, 1, 0)
		end
	end
	-- Mecanica del tug of war: baja el poder de los dos lados, consume la
	-- cabeza de cada cola, rota los nombres y ajusta la velocidad y la barra.
	-- Vivia dentro de la rama del choque 300 y por eso las de 80 no tenian
	-- barra: cada donacion nueva encadenaba otro choque, con mascota y
	-- cinematica nuevas, en vez de entrar a la pelea en curso. Recibe las dos
	-- mascotas para que la usen tanto el 300 (Iggy/Bingus) como el 80
	-- (PerroBonito/HelloKitty).
	local function consumirTug(mascotaDog, mascotaCat)
		-- Cada cartel de combo se cuelga de la mascota de su lado, y esas viven
		-- aca dentro. Se publican para que quien cuenta las donaciones las alcance.
		Estado.mascotaTugPerro = mascotaDog
		Estado.mascotaTugGato = mascotaCat
		-- TUG OF WAR: decrementar 1 por tick (las donaciones que lleguen suman externamente)
		tugDogPower = math.max(0, tugDogPower - 1)
		tugCatPower = math.max(0, tugCatPower - 1)
		-- TUG OF WAR: consumir 1 de la cabeza de cada queue y actualizar nombres en mascotas
		if tugDogQueue[1] then
			tugDogQueue[1].cantidad = tugDogQueue[1].cantidad - 1
			if tugDogQueue[1].cantidad <= 0 then table.remove(tugDogQueue, 1) end
		end
		if tugCatQueue[1] then
			tugCatQueue[1].cantidad = tugCatQueue[1].cantidad - 1
			if tugCatQueue[1].cantidad <= 0 then table.remove(tugCatQueue, 1) end
		end
		local nombreDogActual = tugDogQueue[1] and tugDogQueue[1].donante or ""
		local nombreCatActual = tugCatQueue[1] and tugCatQueue[1].donante or ""
		if mascotaDog then
			local billDog = mascotaDog:FindFirstChild("NombreDonanteGui", true)
			if billDog then
				local lblDog = billDog:FindFirstChildOfClass("TextLabel")
				if lblDog then lblDog.Text = nombreDogActual end
			end
		end
		if mascotaCat then
			local billCat = mascotaCat:FindFirstChild("NombreDonanteGui", true)
			if billCat then
				local lblCat = billCat:FindFirstChildOfClass("TextLabel")
				if lblCat then lblCat.Text = nombreCatActual end
			end
		end
		-- Velocidad basada en maxAlcanzado: arriba de 800 acelera mucho. Abajo de
		-- 10 es una pelea chica (3 contra 3) y necesita el tic lento, o termina
		-- antes de que se alcance a ver. Si le cae una donacion grande encima, sube
		-- de tramo solo y se acelera.
		if tugMaxAlcanzado <= 10 then durationPerConsume = 0.15
		elseif tugMaxAlcanzado >= 6000 then durationPerConsume = 0.001
		elseif tugMaxAlcanzado >= 4000 then durationPerConsume = 0.0015
		elseif tugMaxAlcanzado >= 2500 then durationPerConsume = 0.002
		elseif tugMaxAlcanzado >= 1500 then durationPerConsume = 0.003
		elseif tugMaxAlcanzado >= 800 then durationPerConsume = 0.005
		elseif tugMaxAlcanzado >= 600 then durationPerConsume = 0.013
		else durationPerConsume = 0.02
		end
		if tugDogLabel then tugDogLabel.Text = "Dog Power: " .. tugDogPower end
		if tugCatLabel then tugCatLabel.Text = "Cat Power: " .. tugCatPower end
		if tugBarraFill then
			local total = math.max(0, tugDogPower) + math.max(0, tugCatPower)
			local ratio = total > 0 and (math.max(0, tugDogPower) / total) or 0.5
			tugBarraFill.Size = UDim2.new(ratio, 0, 1, 0)
		end
	end
	-- Consumir movimientos simultaneamente (Mai quieta)
	local consumidos = 0
	local totalConsumir = math.min(movRestantesOriginal, movRestantesRival)

	while (usaTugOfWar and tugDogPower > 0 and tugCatPower > 0) or (not usaTugOfWar and consumidos < totalConsumir) do
		consumidos = consumidos + 1

		if esChoque30 then
			-- Actualizar visual choque 30
			if choqueBachichas then actualizarEsfera(choqueBachichas, hrp, 1) end
			if choqueMinecats then actualizarEsfera(choqueMinecats, hrp, -1) end
			if choqueCorazones then actualizarEsfera(choqueCorazones, hrp, 1) end
			if choqueCalaveras then actualizarEsfera(choqueCalaveras, hrp, -1) end
		elseif esChoque80 then
			consumirTug(choquePerro, choqueKitty)
			if choquePerro then actualizarEsfera(choquePerro, hrp, 1) end
			if choqueKitty then actualizarEsfera(choqueKitty, hrp, -1) end
			if choqueKameAzul and choquePerro then
				local perroPos = choquePerro:GetPivot().Position
				local maiPos = hrp.Position
				local medio = (perroPos + maiPos) / 2
				choqueKameAzul:PivotTo(CFrame.lookAt(medio, maiPos) * CFrame.Angles(0, math.rad(-90), 0))
			end
			if choqueKameRosa and choqueKitty then
				local kittyPos = choqueKitty:GetPivot().Position
				local maiPos = hrp.Position
				local medio = (kittyPos + maiPos) / 2
				choqueKameRosa:PivotTo(CFrame.lookAt(medio, maiPos) * CFrame.Angles(0, math.rad(-90), 0))
			end
		elseif esChoque300 then
			consumirTug(choqueIggy, choqueBingus)
			if choqueIggy then actualizarEsfera(choqueIggy, hrp, 1) end
			if choqueBingus then actualizarEsfera(choqueBingus, hrp, -1) end
			if choqueWindPos and choqueIggy then
				local iggyPos = choqueIggy:GetPivot().Position
				local maiPos = hrp.Position
				local medio = iggyPos:Lerp(maiPos, 0.3)
				choqueWindPos:PivotTo(CFrame.lookAt(medio, maiPos) * CFrame.Angles(math.rad(0), math.rad(0), 0))
			end
			if choqueWindNeg then
				local bingusPos = choqueBingus and choqueBingus:GetPivot().Position or hrp.Position + hrp.CFrame.LookVector * 4
				local maiPos = hrp.Position
				local medio = bingusPos:Lerp(maiPos, -0.3)
				choqueWindNeg:PivotTo(CFrame.lookAt(medio, maiPos) * CFrame.Angles(math.rad(0), math.rad(0), 0))
			end
		else
			-- El de 3 usa la misma mecanica que los grandes: baja el poder de los
			-- dos lados y se come las donaciones que van llegando, en vez de cortar.
			if usaTugOfWar then
				consumirTug(mascotaLadoPerro, mascotaLadoGato)
			end
			-- Actualizar posicion de ambas mascotas (siguen a Mai que esta quieta)
			actualizarEsfera(esferaOriginal, hrp, stepOriginal)
			if esferaRival then actualizarEsfera(esferaRival, hrp, stepRival) end
			if rainbowOriginal then actualizarEsfera(rainbowOriginal, hrp, stepOriginal) end
			if rainbowRival then actualizarEsfera(rainbowRival, hrp, stepRival) end
		end

		task.wait(durationPerConsume)
		-- Con barra no se encadena otro choque: la donacion entra a la pelea en
		-- curso sumando poder, y por eso ya no se reinicia la mascota.
		if choqueActivo and not usaTugOfWar then
			break
		end
	end

	-- Calcular resultado
	local restantesOriginal, restantesRival
	if usaTugOfWar then
		if stepOriginal > 0 then
			restantesOriginal = tugDogPower
			restantesRival = tugCatPower
		else
			restantesOriginal = tugCatPower
			restantesRival = tugDogPower
		end
	else
		restantesOriginal = movRestantesOriginal - consumidos
		restantesRival = movRestantesRival - consumidos
	end
	-- TUG OF WAR: ocultar GUI al terminar el choque con barra
	if usaTugOfWar then
		tugOfWarActivo = false
		tugDogPower = 0
		tugCatPower = 0
		if tugFrame then tugFrame.Visible = false end
		Combo.ocultar("perro")
		Combo.ocultar("gato")
		Estado.mascotaTugPerro = nil
		Estado.mascotaTugGato = nil
	end
	if esChoque30 then
		tugOfWarActivo = false
		tugDogPower = 0
		tugCatPower = 0
		if tugFrame then tugFrame.Visible = false end
		Combo.ocultar("perro")
		Combo.ocultar("gato")
		Estado.mascotaTugPerro = nil
		Estado.mascotaTugGato = nil
	end
	if esChoque30 then
		-- Destruir toda la visual del choque 30
		if choqueBachichas then choqueBachichas:Destroy() end
		if choqueMinecats then choqueMinecats:Destroy() end
		if choqueCorazones then choqueCorazones:Destroy() end
		if choqueCalaveras then choqueCalaveras:Destroy() end

		-- Recrear el anillo de 5 del ganador
		if restantesOriginal > 0 then
			local nuevaEsfera = crearEsferaEmpuje(hrp, stepOriginal, restantesOriginal * stepOriginal, stepOriginal * 30)
			actualizarEsfera(nuevaEsfera, hrp, stepOriginal)
			return restantesOriginal * stepOriginal, nuevaEsfera, nil
		elseif restantesRival > 0 then
			local nuevaEsfera = crearEsferaEmpuje(hrp, stepRival, restantesRival * stepRival, stepRival * 30)
			actualizarEsfera(nuevaEsfera, hrp, stepRival)
			return restantesRival * stepRival, nuevaEsfera, nil
		else
			return 0, nil, nil
		end
	elseif esChoque80 then
		-- Destruir toda la visual del choque 80
		if choquePerro then choquePerro:Destroy() end
		if choqueKitty then choqueKitty:Destroy() end
		if choqueKameAzul then choqueKameAzul:Destroy() end
		if choqueKameRosa then choqueKameRosa:Destroy() end

		-- Recrear mascota ganadora con KAMEHAMEHA
		if restantesOriginal > 0 then
			local nuevaEsfera = crearEsferaEmpuje(hrp, stepOriginal, restantesOriginal * stepOriginal, stepOriginal * 80)
			actualizarEsfera(nuevaEsfera, hrp, stepOriginal)
			-- Nombre del ganador original
			local nombreGanador80 = stepOriginal > 0 and (nombreOriginal or "") or (choqueNombreRival or "")
			if nombreGanador80 ~= "" then
				local billNombre = Instance.new("BillboardGui")
				billNombre.Name = "NombreDonanteGui"
				billNombre.Size = UDim2.new(0, 200, 0, 40)
				billNombre.StudsOffset = Vector3.new(0, 5, 0)
				billNombre.AlwaysOnTop = true
				billNombre.MaxDistance = 200
				local lblNombre = Instance.new("TextLabel")
				lblNombre.Size = UDim2.new(1, 0, 1, 0)
				lblNombre.BackgroundTransparency = 1
				lblNombre.TextColor3 = Color3.fromRGB(255, 255, 100)
				lblNombre.TextStrokeTransparency = 0
				lblNombre.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
				lblNombre.TextScaled = true
				lblNombre.Font = Enum.Font.GothamBold
				lblNombre.Text = nombreGanador80
				lblNombre.Parent = billNombre
				local parte = nuevaEsfera:FindFirstChildWhichIsA("BasePart", true)
				if parte then billNombre.Parent = parte end
			end
			-- Recrear KAMEHAMEHA del ganador
			local kameModel = game:GetService("ReplicatedStorage"):FindFirstChild("KAMEHAMEHA")
			local nuevoKame = nil
			if kameModel then
				nuevoKame = kameModel:Clone()
				nuevoKame.Name = "KamehamehaEfecto"
				for _, desc in ipairs(nuevoKame:GetDescendants()) do
					if desc:IsA("JointInstance") then desc:Destroy()
					elseif desc:IsA("BasePart") then desc.Anchored = true desc.CanCollide = false end
				end
				-- Si el ganador es HelloKitty (stepOriginal < 0), pintar rosa
				if stepOriginal < 0 then
					for _, desc in ipairs(nuevoKame:GetDescendants()) do
						if desc:IsA("BasePart") then desc.Color = Color3.fromRGB(255, 150, 200)
						elseif desc:IsA("ParticleEmitter") then desc.Color = ColorSequence.new(Color3.fromRGB(255, 150, 200))
						elseif desc:IsA("Beam") then desc.Color = ColorSequence.new(Color3.fromRGB(255, 150, 200))
						elseif desc:IsA("PointLight") or desc:IsA("SpotLight") then desc.Color = Color3.fromRGB(255, 150, 200) end
					end
				end
				nuevoKame.Parent = workspace
				if nuevoKame:FindFirstChildWhichIsA("BasePart") then nuevoKame:ScaleTo(0.2) end
			end
			return restantesOriginal * stepOriginal, nuevaEsfera, nuevoKame
		elseif restantesRival > 0 then
			local nuevaEsfera = crearEsferaEmpuje(hrp, stepRival, restantesRival * stepRival, stepRival * 80)
			actualizarEsfera(nuevaEsfera, hrp, stepRival)
			if nombreRivalChoque80 ~= "" then
				local billNombre = Instance.new("BillboardGui")
				billNombre.Name = "NombreDonanteGui"
				billNombre.Size = UDim2.new(0, 200, 0, 40)
				billNombre.StudsOffset = Vector3.new(0, 5, 0)
				billNombre.AlwaysOnTop = true
				billNombre.MaxDistance = 200
				local lblNombre = Instance.new("TextLabel")
				lblNombre.Size = UDim2.new(1, 0, 1, 0)
				lblNombre.BackgroundTransparency = 1
				lblNombre.TextColor3 = Color3.fromRGB(255, 255, 100)
				lblNombre.TextStrokeTransparency = 0
				lblNombre.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
				lblNombre.TextScaled = true
				lblNombre.Font = Enum.Font.GothamBold
				lblNombre.Text = nombreRivalChoque80
				lblNombre.Parent = billNombre
				local parte = nuevaEsfera:FindFirstChildWhichIsA("BasePart", true)
				if parte then billNombre.Parent = parte end
			end
			local kameModel = game:GetService("ReplicatedStorage"):FindFirstChild("KAMEHAMEHA")
			local nuevoKame = nil
			if kameModel then
				nuevoKame = kameModel:Clone()
				nuevoKame.Name = "KamehamehaEfecto"
				for _, desc in ipairs(nuevoKame:GetDescendants()) do
					if desc:IsA("JointInstance") then desc:Destroy()
					elseif desc:IsA("BasePart") then desc.Anchored = true desc.CanCollide = false end
				end
				if stepRival < 0 then
					for _, desc in ipairs(nuevoKame:GetDescendants()) do
						if desc:IsA("BasePart") then desc.Color = Color3.fromRGB(255, 150, 200)
						elseif desc:IsA("ParticleEmitter") then desc.Color = ColorSequence.new(Color3.fromRGB(255, 150, 200))
						elseif desc:IsA("Beam") then desc.Color = ColorSequence.new(Color3.fromRGB(255, 150, 200))
						elseif desc:IsA("PointLight") or desc:IsA("SpotLight") then desc.Color = Color3.fromRGB(255, 150, 200) end
					end
				end
				nuevoKame.Parent = workspace
				if nuevoKame:FindFirstChildWhichIsA("BasePart") then nuevoKame:ScaleTo(0.2) end
			end
			return restantesRival * stepRival, nuevaEsfera, nuevoKame
		else
			return 0, nil, nil
		end
	elseif esChoque300 then
		-- Destruir toda la visual del choque 300
		if choqueIggy then choqueIggy:Destroy() end
		if choqueBingus then choqueBingus:Destroy() end
		if choqueWindPos then choqueWindPos:Destroy() end
		if choqueWindNeg then choqueWindNeg:Destroy() end

		if restantesOriginal > 0 or restantesRival > 0 then
			local ganadorStep = restantesOriginal > 0 and stepOriginal or stepRival
			local ganadorRestantes = restantesOriginal > 0 and restantesOriginal or restantesRival
			local esPositivo = ganadorStep > 0

			local nuevaEsfera = nil
			if esPositivo then
				-- Ganador positivo: Iggy
				local iggyModel = game:GetService("ReplicatedStorage"):FindFirstChild("Iggy")
				if iggyModel then
					nuevaEsfera = iggyModel:Clone()
					nuevaEsfera.Name = "IggyEmpuje"
					for _, desc in ipairs(nuevaEsfera:GetDescendants()) do
						if desc:IsA("JointInstance") then desc:Destroy()
						elseif desc:IsA("BasePart") then desc.Anchored = true desc.CanCollide = false end
					end
					nuevaEsfera.Parent = workspace
					actualizarEsfera(nuevaEsfera, hrp, ganadorStep)
				end
			else
				-- Ganador negativo: Bingus
				local bingusModel = game:GetService("ReplicatedStorage"):FindFirstChild("bingus")
				if bingusModel then
					nuevaEsfera = bingusModel:Clone()
					nuevaEsfera.Name = "BingusEmpuje"
					nuevaEsfera:ScaleTo(0.01)
					for _, desc in ipairs(nuevaEsfera:GetDescendants()) do
						if desc:IsA("JointInstance") then desc:Destroy()
						elseif desc:IsA("BasePart") then desc.Anchored = true desc.CanCollide = false end
					end
					nuevaEsfera.Parent = workspace
					actualizarEsfera(nuevaEsfera, hrp, ganadorStep)
				end
			end
			-- Nombre del ganador
			local nombreGanador = esPositivo and (stepOriginal > 0 and (nombreOriginal or "") or (choqueNombreRival or "")) or (stepOriginal < 0 and (nombreOriginal or "") or (choqueNombreRival or ""))
			if nombreGanador ~= "" and nuevaEsfera then
				local billNombre = Instance.new("BillboardGui")
				billNombre.Name = "NombreDonanteGui"
				billNombre.Size = UDim2.new(0, 200, 0, 40)
				billNombre.StudsOffset = Vector3.new(0, 5, 0)
				billNombre.AlwaysOnTop = true
				billNombre.MaxDistance = 200
				local lblNombre = Instance.new("TextLabel")
				lblNombre.Size = UDim2.new(1, 0, 1, 0)
				lblNombre.BackgroundTransparency = 1
				lblNombre.TextColor3 = Color3.fromRGB(255, 255, 100)
				lblNombre.TextStrokeTransparency = 0
				lblNombre.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
				lblNombre.TextScaled = true
				lblNombre.Font = Enum.Font.GothamBold
				lblNombre.Text = nombreGanador
				lblNombre.Parent = billNombre
				local parte = nuevaEsfera:FindFirstChildWhichIsA("BasePart", true)
				if parte then billNombre.Parent = parte end
			end
			local windPart = game:GetService("ReplicatedStorage"):FindFirstChild("WindPart")
			local nuevoWind = nil
			if windPart then
				nuevoWind = windPart:Clone()
				nuevoWind.Name = "WindEfecto"
				for _, desc in ipairs(nuevoWind:GetDescendants()) do
					if desc:IsA("BasePart") then
						desc.Anchored = true
						desc.CanCollide = false
					end
				end
				if nuevoWind:IsA("Model") then
					nuevoWind:PivotTo(hrp.CFrame)
				else
					nuevoWind.CFrame = hrp.CFrame
				end
				for _, desc in ipairs(nuevoWind:GetDescendants()) do
					if desc.Name == "star" and desc:IsA("BasePart") then
						nuevoWind:ScaleTo(0.05)
					end
				end
				nuevoWind.Parent = workspace
				if nuevaEsfera then
					actualizarEsfera(nuevoWind, hrp, ganadorStep)
				end
			end
			return ganadorRestantes * ganadorStep, nuevaEsfera, nuevoWind
		else
			return 0, nil, nil
		end
	else
		-- Choque 3: logica original
		if restantesOriginal <= 0 then
			destruirEsfera(esferaOriginal)
			if rainbowOriginal then rainbowOriginal:Destroy() end
		end
		if restantesRival <= 0 then
			destruirEsfera(esferaRival)
			if rainbowRival then rainbowRival:Destroy() end
		end

		if restantesOriginal > 0 then
			return restantesOriginal * stepOriginal, esferaOriginal, rainbowOriginal
		elseif restantesRival > 0 then
			return restantesRival * stepRival, esferaRival, rainbowRival
		else
			return 0, nil, nil
		end
	end
end

-- Las donaciones que llegan mientras corre un choque no alcanzan a entrar a la
-- pelea: el tug of war existe solo para las de 300, y para las de 80 el choque
-- resuelve con las cantidades que tenia al empezar. Pero son fuerza real, asi
-- que se suman al resultado en su propia direccion, o se restan si venian del
-- lado que perdio. Antes se perdian: el choque re-encola el movimiento y el
-- arranque del movimiento nuevo las borraba.
--
-- Va envuelto aca y no en los cinco sitios que llaman a ejecutarChoque a
-- proposito: el mismo calculo repetido en varios lugares ya nos costo tres bugs.
local ejecutarChoqueCrudo = ejecutarChoque
ejecutarChoque = function(...)
	local resultado, esferaGanadora, rainbowGanador = ejecutarChoqueCrudo(...)
	-- Se acabo la pelea: esas mascotas estan por morir, asi que nadie mas debe
	-- colgarse de ellas. Va aca y no en cada salida del choque, que son varias.
	Estado.mascotaTugPerro = nil
	Estado.mascotaTugGato = nil
	Combo.ocultar("chica-arriba")
	Combo.ocultar("chica-abajo")
	-- El ganador se lleva la racha que acumulo en la pelea al movimiento que
	-- sigue, en vez de que el combo vuelva al numero de antes del choque. Se mira
	-- el resultado crudo, antes de sumarle lo que llego en vuelo: eso ya es del
	-- ganador y no cambia quien gano. Y se vuelve a mostrar aca porque si no, el
	-- cartel no reaparece hasta la proxima donacion.
	if comboChoqueActivo then
		comboChoqueActivo = false
		logCombo(string.format("PELEA termina resultado=%s gana=%s | combo perro=%d gato=%d",
			tostring(resultado),
			resultado > 0 and "perro" or (resultado < 0 and "gato" or "empate"),
			comboTugPerro, comboTugGato))
		if resultado > 0 then
			comboActual = comboTugPerro
		elseif resultado < 0 then
			comboActual = comboTugGato
		end
		if resultado ~= 0 then
			Combo.mostrar(comboActual)
		end
	end
	if sumaEnVuelo > 0 then
		local direccion = sumaDireccion ~= 0 and sumaDireccion or 1
		local aporte = sumaEnVuelo * direccion
		if DIAG_VUELO then
			warn(string.format("[VUELO] NETO choque: resultado=%s vuelo=%s -> %s",
				tostring(resultado), tostring(aporte), tostring(resultado + aporte)))
		end
		sumaEnVuelo = 0
		sumaDireccion = 0
		resultado = resultado + aporte
	end
	return resultado, esferaGanadora, rainbowGanador
end

-- Helper: crea sonido segun cantidad de donacion (positiva o negativa)
local function crearSonidoDonacion(cantidad)
	local sonido = Instance.new("Sound")
	sonido.Volume = Estado.volumenDonacion / 100
	if cantidad == 3 then
		sonido.SoundId = "rbxassetid://126080436228328"
	elseif cantidad == 30 then
		sonido.SoundId = "rbxassetid://70901515575152"
	elseif cantidad == 80 then
		sonido.SoundId = "rbxassetid://71442359024089"
	elseif cantidad == 300 or cantidad == 301 then
		sonido.SoundId = "rbxassetid://74016940266294"
	elseif cantidad == -3 then
		sonido.SoundId = "rbxassetid://121986722857671"
	elseif cantidad == -30 then
		sonido.SoundId = "rbxassetid://102707683080262"
	elseif cantidad == -80 then
		sonido.SoundId = "rbxassetid://108845616723931"
	elseif cantidad == -300 or cantidad == -301 then
		sonido.SoundId = "rbxassetid://139035852104396"
	else
		sonido:Destroy()
		return nil
	end
	sonido.Parent = workspace
	sonido:Play()
	return sonido
end

-- Funcion que ejecuta la cola
local function procesarCola(hrp, humanoid, parts)
	while #moveQueue > 0 do
		local item = table.remove(moveQueue, 1)
		local cantidad
		local forzarSaltarEntrada = false
		if type(item) == "table" then
			cantidad = item.cantidad
			Estado.siguienteTipoForzado = item.tipo
			forzarSaltarEntrada = item.saltarAnimacion or false
			if item.nombre then
				Estado.currentNombreDonante = item.nombre
			end
		else
			cantidad = item
		end
		currentDirection = cantidad > 0 and 1 or -1
		currentMovimientosRestantes = math.abs(cantidad)
		iniciarTramos(math.abs(cantidad), Estado.currentNombreDonante)
		if Estado.siguienteTipoForzado then
			currentCantidadOriginal = Estado.siguienteTipoForzado
		else
			currentCantidadOriginal = cantidad
		end
		local step = cantidad > 0 and 1 or -1
		local winPlatform = workspace:FindFirstChild("WinPlatform")
		local partsConWin = {}
		for _, p in ipairs(parts) do
			table.insert(partsConWin, p)
		end
		if winPlatform then
			table.insert(partsConWin, winPlatform)
		end

		local closestIndex = math.clamp(Estado.lastReachedIndex, 1, #partsConWin)
		local targetIndex = math.clamp(closestIndex + cantidad, 1, #partsConWin)
		-- El ritmo lo manda el TIPO de donacion, no lo que queda por caminar. Con lo
		-- que queda, al ganar un choque el sobrante cae en otro tramo de la tabla y
		-- la caminata cambia de velocidad a mitad de la misma donacion: una tanda de
		-- +3 camina a 0.15, gana el choque con 23 de sobra y de golpe pasa a 0.08.
		local durationPerStep = calcularDuracion(currentCantidadOriginal ~= 0 and currentCantidadOriginal or cantidad)
		local targetSinClamp = closestIndex + cantidad
		local movimientosSobrantes = 0
		if targetSinClamp < 1 then
			movimientosSobrantes = 1 - targetSinClamp
		end
		if DIAG_ESC then
			print(string.format("[ESC] item cantidad=%s desde=%s sinClamp=%s sobranNeg=%s",
				tostring(cantidad), tostring(closestIndex), tostring(targetSinClamp), tostring(movimientosSobrantes)))
		end

		local movimientosSobrantesWin = 0
		if targetSinClamp > #partsConWin then
			movimientosSobrantesWin = targetSinClamp - #partsConWin
		end

		-- ESCUDO: si Mai esta en plataforma 1 y donacion es negativa, consumir escudo
		if DIAG_ESC then
			print(string.format("[ESC] test INICIO: closest=%s cantidad=%s -> %s",
				tostring(closestIndex), tostring(cantidad), tostring(closestIndex <= 1 and cantidad < 0)))
		end
		if closestIndex <= 1 and cantidad < 0 then
			Estado.enEscudo = true
			if Estado.contadorWinMenosLabel then
				Estado.contadorWinMenosLabel.Visible = true
			end

			local movRestantes = math.abs(cantidad)
			local tipoForzadoActual = Estado.siguienteTipoForzado
			Estado.siguienteTipoForzado = nil
			if not tipoForzadoActual and math.abs(cantidad) ~= 3 and math.abs(cantidad) ~= 30 and math.abs(cantidad) ~= 80 and math.abs(cantidad) ~= 300 then
				tipoForzadoActual = currentCantidadOriginal
			end
			local esfera = crearEsferaEmpuje(hrp, step, cantidad, tipoForzadoActual)
			Estado.esferaActual = esfera

			-- Sonido de donacion
			local sonidoDonacion = nil
			if cantidad == -3 then
				sonidoDonacion = Instance.new("Sound")
				sonidoDonacion.SoundId = "rbxassetid://121986722857671"
				sonidoDonacion.Volume = Estado.volumenDonacion / 100
				sonidoDonacion.Parent = workspace
				sonidoDonacion:Play()
			elseif cantidad == -30 then
				sonidoDonacion = Instance.new("Sound")
				sonidoDonacion.SoundId = "rbxassetid://102707683080262"
				sonidoDonacion.Volume = Estado.volumenDonacion / 100
				sonidoDonacion.Parent = workspace
				sonidoDonacion:Play()
			elseif cantidad == -80 then
				sonidoDonacion = Instance.new("Sound")
				sonidoDonacion.SoundId = "rbxassetid://108845616723931"
				sonidoDonacion.Volume = Estado.volumenDonacion / 100
				sonidoDonacion.Parent = workspace
				sonidoDonacion:Play()
			elseif cantidad == -300 then
				sonidoDonacion = Instance.new("Sound")
				sonidoDonacion.SoundId = "rbxassetid://139035852104396"
				sonidoDonacion.Volume = Estado.volumenDonacion / 100
				sonidoDonacion.Parent = workspace
				sonidoDonacion:Play()
			end

			local rainbowClone = nil
			local calaverasModel = nil
			local kameClone = nil
			local corazonesModel = nil

			-- Calaveras para MinecatAnillo
			if esfera and esfera.Name == "MinecatAnillo" then
				calaverasModel = Instance.new("Model")
				calaverasModel.Name = "CalaverasOrbitando"
				calaverasModel.Parent = workspace
				for j = 1, 5 do
					local partInvisible = Instance.new("Part")
					partInvisible.Name = "Calavera_" .. j
					partInvisible.Size = Vector3.new(1, 1, 1)
					partInvisible.Transparency = 1
					partInvisible.Anchored = true
					partInvisible.CanCollide = false
					partInvisible.CastShadow = false
					partInvisible.Parent = calaverasModel
					local emitter = Instance.new("ParticleEmitter")
					emitter.Texture = "rbxassetid://73392334668289"
					emitter.Color = ColorSequence.new(Color3.fromRGB(120, 120, 120))
					emitter.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(0.5, 0.8), NumberSequenceKeypoint.new(1, 0)})
					emitter.Lifetime = NumberRange.new(0.1, 0.3)
					emitter.Rate = 20
					emitter.Speed = NumberRange.new(0, 0)
					emitter.SpreadAngle = Vector2.new(360, 360)
					emitter.LockedToPart = true
					emitter.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.7, 0), NumberSequenceKeypoint.new(1, 1)})
					emitter.Parent = partInvisible
				end
			end

			-- Anclar para animaciones grandes
			local anclada = math.abs(cantidad) >= 50
			if anclada then
				hrp.Anchored = true
			end

			-- Orientar a Mai mirando hacia adelante (hacia plataforma 2)
			local platSiguiente = parts[2]
			if platSiguiente then
				local lookPos = Vector3.new(platSiguiente.Position.X, hrp.Position.Y, platSiguiente.Position.Z)
				hrp.CFrame = CFrame.lookAt(hrp.Position, lookPos)
			end

			-- Animacion de entrada HelloKitty. El "not forzarSaltarEntrada" es lo que evita
			-- que se repita cuando el movimiento viene re-encolado por un choque: es
			-- la continuacion del mismo movimiento, no una donacion nueva. La rama de
			-- caminata ya lo hacia con saltarEntrada; este bloque no lo miraba.
			if esfera and esfera.Name == "HelloKittyEmpuje" and not forzarSaltarEntrada then
				local offsetFinal = hrp.CFrame.LookVector * 16
				local posicionFinal = hrp.Position + offsetFinal
				local posicionInicio = posicionFinal + Vector3.new(0, 50, 0)
				esfera:PivotTo(CFrame.lookAt(posicionInicio, hrp.Position))
				local bajadaTotal = 2.5
				local bajadaInicio = tick()
				while true do
					local elapsed = tick() - bajadaInicio
					local alpha = math.min(elapsed / bajadaTotal, 1)
					local eased = 1 - (1 - alpha) * (1 - alpha)
					local posActual = posicionInicio:Lerp(posicionFinal, eased)
					esfera:PivotTo(CFrame.lookAt(posActual, hrp.Position))
					if alpha >= 1 then break end
					task.wait()
				end
			end

			-- KAMEHAMEHA para HelloKitty
			if esfera and esfera.Name == "HelloKittyEmpuje" then
				local kameModel = game:GetService("ReplicatedStorage"):FindFirstChild("KAMEHAMEHA")
				if kameModel then
					kameClone = kameModel:Clone()
					kameClone.Name = "KamehamehaEfecto"
					for _, desc in ipairs(kameClone:GetDescendants()) do
						if desc:IsA("JointInstance") then desc:Destroy()
						elseif desc:IsA("BasePart") then
							desc.Anchored = true
							desc.CanCollide = false
							desc.Color = Color3.fromRGB(255, 150, 200)
						elseif desc:IsA("ParticleEmitter") then
							desc.Color = ColorSequence.new(Color3.fromRGB(255, 150, 200))
						elseif desc:IsA("Beam") then
							desc.Color = ColorSequence.new(Color3.fromRGB(255, 150, 200))
						elseif desc:IsA("PointLight") or desc:IsA("SpotLight") then
							desc.Color = Color3.fromRGB(255, 150, 200)
						end
					end
					kameClone.Parent = workspace
					if kameClone:FindFirstChildWhichIsA("BasePart") then kameClone:ScaleTo(0.2) end
				end
			end

			-- Animacion de entrada Dio. El "not forzarSaltarEntrada" es lo que evita
			-- que se repita cuando el movimiento viene re-encolado por un choque: es
			-- la continuacion del mismo movimiento, no una donacion nueva. La rama de
			-- caminata ya lo hacia con saltarEntrada; este bloque no lo miraba.
			if esfera and esfera.Name == "DioEmpuje" and not forzarSaltarEntrada then
				local offsetFinal = hrp.CFrame.LookVector * 12
				local posicionFinal = hrp.Position + offsetFinal
				local posicionInicio = posicionFinal + Vector3.new(0, 50, 0)
				local orientacion = CFrame.lookAt(posicionFinal, hrp.Position)
				esfera:PivotTo(CFrame.new(posicionInicio) * (orientacion - orientacion.Position))
				local bajadaTotal = 2.5
				local bajadaInicio = tick()
				while true do
					local elapsed = tick() - bajadaInicio
					local alpha = math.min(elapsed / bajadaTotal, 1)
					local eased = 1 - (1 - alpha) * (1 - alpha)
					local posActual = posicionInicio:Lerp(posicionFinal, eased)
					esfera:PivotTo(CFrame.new(posActual) * (orientacion - orientacion.Position))
					if alpha >= 1 then break end
					task.wait()
				end
				task.wait(0.5)

				-- DioPose2
				local npcsFolder = game:GetService("ReplicatedStorage"):FindFirstChild("NPCs")
				local dioPose2 = npcsFolder and npcsFolder:FindFirstChild("DioPose2")
				if dioPose2 then
					local posDio = esfera:GetPivot()
					esfera:Destroy()
					local clone2 = dioPose2:Clone()
					clone2.Name = "DioPose2Empuje"
					local hum2 = clone2:FindFirstChildWhichIsA("Humanoid")
					if hum2 then
						hum2.Health = math.huge
						hum2.MaxHealth = math.huge
						hum2.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
						hum2.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
					end
					for _, desc in ipairs(clone2:GetDescendants()) do
						if desc:IsA("Script") or desc:IsA("LocalScript") then desc.Enabled = false
						elseif desc:IsA("BasePart") then desc.Anchored = true desc.CanCollide = false end
					end
					clone2.Parent = workspace
					clone2:PivotTo(posDio)
					esfera = clone2
				end

				-- TheWorld
				local theWorld = nil
				local npcsFolder2 = game:GetService("ReplicatedStorage"):FindFirstChild("NPCs")
				local worldModel = npcsFolder2 and npcsFolder2:FindFirstChild("TheWorld")
				if worldModel then
					theWorld = worldModel:Clone()
					theWorld.Name = "TheWorldEmpuje"
					local humWorld = theWorld:FindFirstChildWhichIsA("Humanoid")
					if humWorld then
						humWorld.Health = math.huge
						humWorld.MaxHealth = math.huge
						humWorld.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
						humWorld.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
					end
					for _, desc in ipairs(theWorld:GetDescendants()) do
						if desc:IsA("Script") or desc:IsA("LocalScript") then desc.Enabled = false
						elseif desc:IsA("BasePart") then desc.Anchored = true desc.CanCollide = false end
					end
					theWorld.Parent = workspace
					local posDioActual = esfera:GetPivot().Position
					local worldInicio = posDioActual
					local worldFinal = posDioActual + (hrp.CFrame.RightVector * -4) + Vector3.new(0, 4, 0)
					local saltarTotal = 0.6
					local saltarInicio = tick()
					theWorld:PivotTo(CFrame.lookAt(worldInicio, hrp.Position))
					while true do
						local elapsed = tick() - saltarInicio
						local alpha = math.min(elapsed / saltarTotal, 1)
						local eased = 1 - (1 - alpha) * (1 - alpha)
						local posActual = worldInicio:Lerp(worldFinal, eased)
						local altura = math.sin(alpha * math.pi) * 4
						theWorld:PivotTo(CFrame.lookAt(posActual + Vector3.new(0, altura, 0), hrp.Position))
						if alpha >= 1 then break end
						task.wait()
					end
					task.wait(0.3)
				end

				-- Bingus
				local bingusModel = game:GetService("ReplicatedStorage"):FindFirstChild("bingus")
				local bingusClone = nil
				if bingusModel then
					bingusClone = bingusModel:Clone()
					bingusClone.Name = "BingusEmpuje"
					bingusClone:ScaleTo(0.01)
					for _, desc in ipairs(bingusClone:GetDescendants()) do
						if desc:IsA("JointInstance") then desc:Destroy()
						elseif desc:IsA("BasePart") then desc.Anchored = true desc.CanCollide = false end
					end
					bingusClone.Parent = workspace
					local iggyInicio = theWorld and theWorld:GetPivot().Position or esfera:GetPivot().Position
					local iggyFinal = hrp.Position + (hrp.CFrame.LookVector * 4)
					local lanzarTotal = 0.8
					local lanzarInicio = tick()
					while true do
						local elapsed = tick() - lanzarInicio
						local alpha = math.min(elapsed / lanzarTotal, 1)
						local eased = 1 - (1 - alpha) * (1 - alpha)
						local posActual = iggyInicio:Lerp(iggyFinal, eased)
						bingusClone:PivotTo(CFrame.lookAt(posActual, hrp.Position))
						if alpha >= 1 then break end
						task.wait()
					end
				end

				if esfera then esfera:Destroy() end
				if theWorld then theWorld:Destroy() end
				esfera = bingusClone

				local windPart = game:GetService("ReplicatedStorage"):FindFirstChild("WindPart")
				if windPart then
					local windClone = windPart:Clone()
					windClone.Name = "WindEfecto"
					for _, desc in ipairs(windClone:GetDescendants()) do
						if desc:IsA("BasePart") then
							desc.Anchored = true
							desc.CanCollide = false
						end
					end
					local windCF = CFrame.lookAt(hrp.Position, hrp.Position - hrp.CFrame.LookVector) * CFrame.Angles(math.rad(90), 0, 0)
					if windClone:IsA("Model") then
						windClone:PivotTo(windCF)
					else
						windClone.CFrame = windCF
					end
					for _, desc in ipairs(windClone:GetDescendants()) do
						if desc.Name == "star" and desc:IsA("BasePart") then
							windClone:ScaleTo(0.05)
						end
					end
					windClone.Parent = workspace
					rainbowClone = windClone
				end
			elseif esfera and esfera.Name == "DioEmpuje" and forzarSaltarEntrada then
				-- Camino rapido. La animacion de arriba no es solo un adorno: es la que
				-- convierte a Dio en Bingus, el gato. Saltarsela entera dejaba a Dio en
				-- pantalla cuando el movimiento venia re-encolado por un choque. Aca se
				-- crea Bingus directo, sin cinematica, igual que hace la rama de
				-- caminata en su variante con saltarEntrada.
				if esfera then esfera:Destroy() end
				local bingusModel = game:GetService("ReplicatedStorage"):FindFirstChild("bingus")
				if bingusModel then
					esfera = bingusModel:Clone()
					esfera.Name = "BingusEmpuje"
					esfera:ScaleTo(0.01)
					for _, desc in ipairs(esfera:GetDescendants()) do
						if desc:IsA("JointInstance") then desc:Destroy()
						elseif desc:IsA("BasePart") then desc.Anchored = true desc.CanCollide = false end
					end
					esfera.Parent = workspace
				end
				local windPart = game:GetService("ReplicatedStorage"):FindFirstChild("WindPart")
				if windPart then
					local windClone = windPart:Clone()
					windClone.Name = "WindEfecto"
					for _, desc in ipairs(windClone:GetDescendants()) do
						if desc:IsA("BasePart") then
							desc.Anchored = true
							desc.CanCollide = false
						end
					end
					windClone.Parent = workspace
					rainbowClone = windClone
				end
			end

			-- Camara frontal mostrando spawn y contador
			Camara.usar("escudo", function(cam)
				if hrp then
					local rightVector = hrp.CFrame.RightVector
					local lookVector = hrp.CFrame.LookVector
					local camPos = hrp.Position + (rightVector * 15) + Vector3.new(0, 10, 0) + (lookVector * 10)
					cam.CFrame = CFrame.new(camPos, hrp.Position + Vector3.new(0, 2, 0))
				end
			end)

			if esfera then actualizarEsfera(esfera, hrp, step) end
			if rainbowClone then actualizarEsfera(rainbowClone, hrp, step) end
			if calaverasModel then actualizarEsfera(calaverasModel, hrp, step) end
			if kameClone and esfera then
				local perroPos = esfera:GetPivot().Position
				local maiPos = hrp.Position
				local medio = (perroPos + maiPos) / 2
				local kameCF = CFrame.lookAt(medio, maiPos) * CFrame.Angles(0, math.rad(-90), 0)
				kameClone:PivotTo(kameCF)
			end

			-- El escudo no pasa por aplicarNombreDonante, asi que la referencia a la
			-- mascota viva se toma aca, ya pasada la animacion de entrada.
			Estado.esferaActual = esfera
			local movPorPasoEscudo = movimientosPorPasoEscudo(movRestantes, durationPerStep, #moveQueue)
			while movRestantes > 0 do
				if sumaEnVuelo > 0 then
					movRestantes = movRestantes + sumaEnVuelo
					sumaEnVuelo = 0
					movPorPasoEscudo = movimientosPorPasoEscudo(movRestantes, durationPerStep, #moveQueue)
				end
				local consumir = math.min(movPorPasoEscudo, movRestantes)
				Estado.contadorWinMenos = Estado.contadorWinMenos - consumir
				movRestantes = movRestantes - consumir
				currentMovimientosRestantes = movRestantes
				restantesEnVuelo = movRestantes + sumaEnVuelo

				if Estado.contadorWinMenosLabel then
					Estado.contadorWinMenosLabel.Text = tostring(math.max(0, Estado.contadorWinMenos))
				end

				local elapsed = 0
				while elapsed < durationPerStep do
					elapsed = elapsed + task.wait()
					if esfera then actualizarEsfera(esfera, hrp, step) end
					if rainbowClone then actualizarEsfera(rainbowClone, hrp, step) end
					if calaverasModel then actualizarEsfera(calaverasModel, hrp, step) end
					if kameClone and esfera then
						local perroPos = esfera:GetPivot().Position
						local maiPos = hrp.Position
						local medio = (perroPos + maiPos) / 2
						local kameCF = CFrame.lookAt(medio, maiPos) * CFrame.Angles(0, math.rad(-90), 0)
						kameClone:PivotTo(kameCF)
					end
					if tweenInterrupted then break end
					if choqueActivo then break end
				end

				if choqueActivo then
					-- Choque detectado en escudo: resolver y salir
					choqueActivo = false
					local cantidadRival = choqueCantidadRival
					choqueCantidadRival = 0

					-- Cortar sonido actual antes del choque
					if sonidoDonacion then
						sonidoDonacion:Stop()
						sonidoDonacion:Destroy()
						sonidoDonacion = nil
					end

					-- Ejecutar choque visual con movRestantes del escudo
					local resultado, esferaGanadora, rainbowGanador = ejecutarChoque(
						hrp, esfera, step, movRestantes, cantidadRival, rainbowClone, Estado.currentNombreDonante
					)
					-- Limpiar visual del escudo
					if esferaGanadora ~= esfera and esfera then destruirEsfera(esfera) end
					if rainbowClone and rainbowGanador ~= rainbowClone then rainbowClone:Destroy() end
					if calaverasModel then calaverasModel:Destroy() end
					if kameClone then kameClone:Destroy() end
					if sonidoDonacion then sonidoDonacion:Destroy() end

					-- Limpiar estado del escudo
					Camara.soltar("escudo")
					if Estado.contadorWinMenosLabel then Estado.contadorWinMenosLabel.Visible = false end
					if anclada then hrp.Anchored = false end
					Estado.enEscudo = false

					-- Si hay ganador, encolar movimientos restantes
					if resultado ~= 0 then
						if esferaGanadora then esferaGanadora:Destroy() end
						if rainbowGanador then rainbowGanador:Destroy() end
						local tipoGanador = math.abs(cantidadRival) * (resultado > 0 and 1 or -1)
						if math.abs(tipoGanador) == 300 then
							tipoGanador = resultado > 0 and 300 or -300
						end
						-- Actualizar nombre al ganador del choque
						local nombreGanadorChoque
						if resultado > 0 then
							nombreGanadorChoque = step > 0 and (Estado.currentNombreDonante or "") or (choqueNombreRival or "")
						else
							nombreGanadorChoque = step < 0 and (Estado.currentNombreDonante or "") or (choqueNombreRival or "")
						end
						Estado.currentNombreDonante = nombreGanadorChoque
						choqueNombreRival = ""
						currentCantidadOriginal = tipoGanador
						-- saltarAnimacion: es la continuacion del mismo movimiento, no una
						-- donacion nueva. Sin esto se repite la cinematica de entrada.
						table.insert(moveQueue, 1, {cantidad = resultado, tipo = tipoGanador, saltarAnimacion = true, nombre = nombreGanadorChoque})
						activarCamara(hrp)
					end
					-- Limpiar mascotas
					limpiarMascotasHuerfanas(nil, nil)
					currentMovimientosRestantes = 0
					break
				end

				-- Escudo roto: se va una win, el escudo se llena de nuevo y los
				-- movimientos que sobran siguen bajandolo en vez de perderse. El
				-- excedente se arrastra: si quedaban 3 y se consumieron 5, el escudo
				-- nuevo arranca en Max - 2.
				while Estado.contadorWinMenos <= 0 do
					Estado.winsActuales = Estado.winsActuales - 1
					Estado.contadorWinMenos = Estado.contadorWinMenos + Estado.contadorWinMenosMax
					if Estado.winsLabel then
						Estado.winsLabel.Text = "Wins: " .. Estado.winsActuales .. " / " .. Estado.winsMaximas
						verificarKickCountdown()
					end
					if Estado.contadorWinMenosLabel then
						Estado.contadorWinMenosLabel.Text = tostring(Estado.contadorWinMenos)
					end
				end

				if tweenInterrupted then break end
			end

			if not choqueActivo then
				Camara.soltar("escudo")
				if esfera then destruirEsfera(esfera) end
				if Estado.contadorWinMenosLabel then
					Estado.contadorWinMenosLabel.Visible = false
				end
				if rainbowClone then rainbowClone:Destroy() end
				if calaverasModel then calaverasModel:Destroy() end
				if kameClone then kameClone:Destroy() end
				if sonidoDonacion then sonidoDonacion:Destroy() end
				if anclada then hrp.Anchored = false end
				Estado.enEscudo = false
				currentMovimientosRestantes = 0
			end

		elseif false and Estado.enWinPlatform and cantidad > 0 then
			local winPlat = workspace:FindFirstChild("WinPlatform")
			if winPlat then
				hrp.Anchored = true
				local winPos = winPlat.Position + Vector3.new(0, 4, 0)
				hrp.CFrame = CFrame.new(winPos) * (hrp.CFrame - hrp.CFrame.Position)
			end
			-- Para donaciones grandes, crear la mascota final directamente
			local esfera = nil
			local kameClone = nil
			local rainbowClone = nil
			local corazonesModel = nil
			if cantidad == 80 then
				local perro = game:GetService("ReplicatedStorage"):FindFirstChild("PerroBonito")
				if perro then
					esfera = perro:Clone()
					esfera.Name = "PerroBonitoEmpuje"
					for _, desc in ipairs(esfera:GetDescendants()) do
						if desc:IsA("JointInstance") then desc:Destroy()
						elseif desc:IsA("Script") or desc:IsA("LocalScript") or desc:IsA("ModuleScript") then desc:Destroy()
						elseif desc:IsA("BasePart") then desc.Anchored = true desc.CanCollide = false end
					end
					esfera.Parent = workspace
					esfera:ScaleTo(0.2)
				end
				local kameModel = game:GetService("ReplicatedStorage"):FindFirstChild("KAMEHAMEHA")
				if kameModel then
					kameClone = kameModel:Clone()
					kameClone.Name = "KamehamehaEfecto"
					for _, desc in ipairs(kameClone:GetDescendants()) do
						if desc:IsA("JointInstance") then desc:Destroy()
						elseif desc:IsA("BasePart") then desc.Anchored = true desc.CanCollide = false end
					end
					kameClone.Parent = workspace
					if kameClone:FindFirstChildWhichIsA("BasePart") then kameClone:ScaleTo(0.2) end
				end
			elseif cantidad >= 200 or Estado.siguienteTipoForzado == 301 then
				local iggyModel = game:GetService("ReplicatedStorage"):FindFirstChild("Iggy")
				if iggyModel then
					esfera = iggyModel:Clone()
					esfera.Name = "IggyEmpuje"
					for _, desc in ipairs(esfera:GetDescendants()) do
						if desc:IsA("JointInstance") then desc:Destroy()
						elseif desc:IsA("BasePart") then desc.Anchored = true desc.CanCollide = false end
					end
					esfera.Parent = workspace
				end
				local windPart = game:GetService("ReplicatedStorage"):FindFirstChild("WindPart")
				local nuevoWind = nil
				if windPart then
					nuevoWind = windPart:Clone()
					nuevoWind.Name = "WindEfecto"
					for _, desc in ipairs(nuevoWind:GetDescendants()) do
						if desc:IsA("BasePart") then
							desc.Anchored = true
							desc.CanCollide = false
						end
					end
					for _, desc in ipairs(nuevoWind:GetDescendants()) do
						if desc.Name == "star" and desc:IsA("BasePart") then
						end
					end
					nuevoWind.Parent = workspace
				end
			else
				local tipoForzadoActual = Estado.siguienteTipoForzado
				Estado.siguienteTipoForzado = nil
				esfera = crearEsferaEmpuje(hrp, step, cantidad, tipoForzadoActual)
			end
			local sonidoDonacion = nil
			if cantidad == 3 then
				sonidoDonacion = Instance.new("Sound")
				sonidoDonacion.SoundId = "rbxassetid://126080436228328"
				sonidoDonacion.Volume = Estado.volumenDonacion / 100
				sonidoDonacion.Parent = workspace
				sonidoDonacion:Play()
			elseif cantidad == 30 then
				sonidoDonacion = Instance.new("Sound")
				sonidoDonacion.SoundId = "rbxassetid://70901515575152"
				sonidoDonacion.Volume = Estado.volumenDonacion / 100
				sonidoDonacion.Parent = workspace
				sonidoDonacion:Play()
			elseif cantidad == 80 then
				sonidoDonacion = Instance.new("Sound")
				sonidoDonacion.SoundId = "rbxassetid://71442359024089"
				sonidoDonacion.Volume = Estado.volumenDonacion / 100
				sonidoDonacion.Parent = workspace
				sonidoDonacion:Play()
			elseif cantidad == 300 then
				sonidoDonacion = Instance.new("Sound")
				sonidoDonacion.SoundId = "rbxassetid://74016940266294"
				sonidoDonacion.Volume = Estado.volumenDonacion / 100
				sonidoDonacion.Parent = workspace
				sonidoDonacion:Play()
			end
			if esfera and esfera.Name == "AnnoyingDogEmpuje" then
				local rainbowModel = game:GetService("ReplicatedStorage"):FindFirstChild("Rainbow")
				if rainbowModel then
					rainbowClone = rainbowModel:Clone()
					rainbowClone.Name = "RainbowTrail"
					for _, desc in ipairs(rainbowClone:GetDescendants()) do
						if desc:IsA("BasePart") then desc.Anchored = true desc.CanCollide = false end
					end
					rainbowClone.Parent = workspace
				end
			end
			if esfera and esfera.Name == "BachichaAnillo" then
				corazonesModel = Instance.new("Model")
				corazonesModel.Name = "CorazonesOrbitando"
				corazonesModel.Parent = workspace
				for j = 1, 5 do
					local partInvisible = Instance.new("Part")
					partInvisible.Name = "Corazon_" .. j
					partInvisible.Size = Vector3.new(1, 1, 1)
					partInvisible.Transparency = 1
					partInvisible.Anchored = true
					partInvisible.CanCollide = false
					partInvisible.CastShadow = false
					partInvisible.Parent = corazonesModel
					local emitter = Instance.new("ParticleEmitter")
					emitter.Texture = "rbxassetid://116365749545069"
					emitter.Color = ColorSequence.new(Color3.fromRGB(255, 100, 150))
					emitter.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(0.5, 0.8), NumberSequenceKeypoint.new(1, 0)})
					emitter.Lifetime = NumberRange.new(0.5, 1.5)
					emitter.Rate = 5
					emitter.Speed = NumberRange.new(0.5, 2)
					emitter.SpreadAngle = Vector2.new(360, 360)
					emitter.LockedToPart = true
					emitter.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.7, 0), NumberSequenceKeypoint.new(1, 1)})
					emitter.Parent = partInvisible
				end
			end
			if esfera then actualizarEsfera(esfera, hrp, step) end
			if rainbowClone then actualizarEsfera(rainbowClone, hrp, step) end
			if corazonesModel then actualizarEsfera(corazonesModel, hrp, step) end
			if kameClone and esfera then
				local perroPos = esfera:GetPivot().Position
				local maiPos = hrp.Position
				local medio = (perroPos + maiPos) / 2
				local kameCF = CFrame.lookAt(medio, maiPos) * CFrame.Angles(0, math.rad(-90), 0)
				kameClone:PivotTo(kameCF)
			end
			local movRestantes = math.abs(cantidad)
			while movRestantes > 0 do
				movRestantes = movRestantes - 1
				currentMovimientosRestantes = movRestantes
				if esfera then actualizarEsfera(esfera, hrp, step) end
				if rainbowClone then actualizarEsfera(rainbowClone, hrp, step) end
				if corazonesModel then actualizarEsfera(corazonesModel, hrp, step) end
				if kameClone and esfera then
					local perroPos = esfera:GetPivot().Position
					local maiPos = hrp.Position
					local medio = (perroPos + maiPos) / 2
					local kameCF = CFrame.lookAt(medio, maiPos) * CFrame.Angles(0, math.rad(-90), 0)
					kameClone:PivotTo(kameCF)
				end
				task.wait(durationPerStep)
				if tweenInterrupted then break end
				if choqueActivo then break end
			end

			if choqueActivo then
				-- Choque detectado en WinPlatform: resolver
				choqueActivo = false
				local cantidadRival = choqueCantidadRival
				choqueCantidadRival = 0

				-- Cortar sonido actual antes del choque
				if sonidoDonacion then
					sonidoDonacion:Stop()
					sonidoDonacion:Destroy()
					sonidoDonacion = nil
				end

				local resultado, esferaGanadora, rainbowGanador = ejecutarChoque(
					hrp, esfera, step, movRestantes, cantidadRival, rainbowClone, Estado.currentNombreDonante
				)

				if esferaGanadora ~= esfera and esfera then destruirEsfera(esfera) end
				if rainbowClone and rainbowGanador ~= rainbowClone then rainbowClone:Destroy() end
				if kameClone then kameClone:Destroy() end
				if corazonesModel then corazonesModel:Destroy() end
				if sonidoDonacion then sonidoDonacion:Destroy() end

				if esferaGanadora then esferaGanadora:Destroy() end
				if rainbowGanador then rainbowGanador:Destroy() end
				limpiarMascotasHuerfanas(nil, nil)

				-- Si gano el negativo, encolar movimientos y cancelar conteo
				if resultado < 0 then
					hrp.Anchored = false
					cancelarConteoFinal()
					local tipoGanador = math.abs(cantidadRival) * -1
					if math.abs(tipoGanador) == 300 then
						tipoGanador = resultado > 0 and 300 or -300
					end
					-- Actualizar nombre al ganador del choque (siempre rival si gana negativo desde WinPlatform)
					local nombreGanadorChoque = choqueNombreRival or ""
					Estado.currentNombreDonante = nombreGanadorChoque
					choqueNombreRival = ""
					table.insert(moveQueue, 1, {cantidad = resultado, tipo = tipoGanador, saltarAnimacion = true, nombre = nombreGanadorChoque})
					if DIAG_ESC then
						print(string.format("[ESC] choque re-encola resultado=%s tipo=%s lastReached=%s", tostring(resultado), tostring(tipoGanador), tostring(Estado.lastReachedIndex)))
					end

				elseif resultado > 0 then
					-- Gano el positivo, sigue en WinPlatform (movimientos ya consumidos)
					hrp.Anchored = false
				else
					-- Empate
					hrp.Anchored = false
				end
				currentMovimientosRestantes = 0
			else
				if esfera then destruirEsfera(esfera) end
				if rainbowClone then rainbowClone:Destroy() end
				if kameClone then kameClone:Destroy() end
				if corazonesModel then corazonesModel:Destroy() end
				if sonidoDonacion then sonidoDonacion:Destroy() end
				hrp.Anchored = false
				currentMovimientosRestantes = 0
			end
		else
			-- INICIO DEL FLUJO NORMAL
			local i = closestIndex + step
			local tipoForzadoActual = Estado.siguienteTipoForzado
			Estado.siguienteTipoForzado = nil
			if not tipoForzadoActual then
				local absCant = math.abs(cantidad)
				if absCant ~= 3 and absCant ~= 30 and absCant ~= 80 and absCant ~= 300 then
					tipoForzadoActual = currentCantidadOriginal
				end
			end
			local esfera = crearEsferaEmpuje(hrp, step, cantidad, tipoForzadoActual)
			Estado.esferaActual = esfera
			local saltarEntrada = (tipoForzadoActual ~= nil) or forzarSaltarEntrada
			-- Guardar nombre para esta donacion
			local nombreGuardado = Estado.currentNombreDonante or ""
			Estado.currentNombreDonante = nombreGuardado

			local function aplicarNombreDonante(modelo)
				-- La mascota se destruye y se recrea durante la animacion de entrada,
				-- y esta funcion se llama tras cada reemplazo. Asi que este es el
				-- punto fiable para quedarse con la mascota viva: la referencia que
				-- toma el vigilante que rota el nombre.
				if modelo then Estado.esferaActual = modelo end
				if nombreGuardado == "" or not modelo then return end
				-- Antes creaba un cartel nuevo en cada llamada, y como se llama tras
				-- cada reemplazo de mascota quedaban dos superpuestos: uno se
				-- actualizaba y el otro se quedaba con el nombre viejo. Si ya hay
				-- cartel, se reusa.
				local nombreVigente = Estado.currentNombreDonante
				if nombreVigente == nil or nombreVigente == "" then
					nombreVigente = nombreGuardado
				end
				local billPrevio = modelo:FindFirstChild("NombreDonanteGui", true)
				if billPrevio then
					local lblPrevio = billPrevio:FindFirstChildOfClass("TextLabel")
					if lblPrevio then lblPrevio.Text = nombreVigente end
					return
				end
				local billNombre = Instance.new("BillboardGui")
				billNombre.Name = "NombreDonanteGui"
				billNombre.Size = UDim2.new(0, 200, 0, 40)
				billNombre.StudsOffset = Vector3.new(0, 5, 0)
				billNombre.AlwaysOnTop = true
				billNombre.MaxDistance = 200

				local lblNombre = Instance.new("TextLabel")
				lblNombre.Size = UDim2.new(1, 0, 1, 0)
				lblNombre.BackgroundTransparency = 1
				lblNombre.TextColor3 = Color3.fromRGB(255, 255, 100)
				lblNombre.TextStrokeTransparency = 0
				lblNombre.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
				lblNombre.TextScaled = true
				lblNombre.Font = Enum.Font.GothamBold
				lblNombre.Text = nombreGuardado
				lblNombre.Parent = billNombre

				if modelo:IsA("BasePart") then
					billNombre.Parent = modelo
				elseif modelo:IsA("Model") then
					local parte = modelo:FindFirstChildWhichIsA("BasePart", true)
					if parte then
						billNombre.Parent = parte
					end
				end
			end
			local sonidoDonacion = nil
			if cantidad == 3 then
				sonidoDonacion = Instance.new("Sound")
				sonidoDonacion.SoundId = "rbxassetid://126080436228328"
				sonidoDonacion.Volume = Estado.volumenDonacion / 100
				sonidoDonacion.Parent = workspace
				sonidoDonacion:Play()
			elseif cantidad == 30 then
				sonidoDonacion = Instance.new("Sound")
				sonidoDonacion.SoundId = "rbxassetid://70901515575152"
				sonidoDonacion.Volume = Estado.volumenDonacion / 100
				sonidoDonacion.Parent = workspace
				sonidoDonacion:Play()
			elseif cantidad == 80 then
				sonidoDonacion = Instance.new("Sound")
				sonidoDonacion.SoundId = "rbxassetid://71442359024089"
				sonidoDonacion.Volume = Estado.volumenDonacion / 100
				sonidoDonacion.Parent = workspace
				sonidoDonacion:Play()
			elseif cantidad == 300 then
				sonidoDonacion = Instance.new("Sound")
				sonidoDonacion.SoundId = "rbxassetid://74016940266294"
				sonidoDonacion.Volume = Estado.volumenDonacion / 100
				sonidoDonacion.Parent = workspace
				sonidoDonacion:Play()
			elseif cantidad == -3 then
				sonidoDonacion = Instance.new("Sound")
				sonidoDonacion.SoundId = "rbxassetid://121986722857671"
				sonidoDonacion.Volume = Estado.volumenDonacion / 100
				sonidoDonacion.Parent = workspace
				sonidoDonacion:Play()
			elseif cantidad == -30 then
				sonidoDonacion = Instance.new("Sound")
				sonidoDonacion.SoundId = "rbxassetid://102707683080262"
				sonidoDonacion.Volume = Estado.volumenDonacion / 100
				sonidoDonacion.Parent = workspace
				sonidoDonacion:Play()
			elseif cantidad == -80 then
				sonidoDonacion = Instance.new("Sound")
				sonidoDonacion.SoundId = "rbxassetid://108845616723931"
				sonidoDonacion.Volume = Estado.volumenDonacion / 100
				sonidoDonacion.Parent = workspace
				sonidoDonacion:Play()
			elseif cantidad == -300 then
				sonidoDonacion = Instance.new("Sound")
				sonidoDonacion.SoundId = "rbxassetid://139035852104396"
				sonidoDonacion.Volume = Estado.volumenDonacion / 100
				sonidoDonacion.Parent = workspace
				sonidoDonacion:Play()	
			end

			local rainbowClone = nil
			if esfera and esfera.Name == "AnnoyingDogEmpuje" then
				local rainbowModel = game:GetService("ReplicatedStorage"):FindFirstChild("Rainbow")
				if rainbowModel then
					rainbowClone = rainbowModel:Clone()
					rainbowClone.Name = "RainbowTrail"
					for _, desc in ipairs(rainbowClone:GetDescendants()) do
						if desc:IsA("BasePart") then
							desc.Anchored = true
							desc.CanCollide = false
						end
					end
					rainbowClone.Parent = workspace
				end
			end
			local corazonesModel = nil
			if esfera and esfera.Name == "BachichaAnillo" then
				corazonesModel = Instance.new("Model")
				corazonesModel.Name = "CorazonesOrbitando"
				corazonesModel.Parent = workspace

				for j = 1, 5 do
					local partInvisible = Instance.new("Part")
					partInvisible.Name = "Corazon_" .. j
					partInvisible.Size = Vector3.new(1, 1, 1)
					partInvisible.Transparency = 1
					partInvisible.Anchored = true
					partInvisible.CanCollide = false
					partInvisible.CastShadow = false
					partInvisible.Parent = corazonesModel

					local emitter = Instance.new("ParticleEmitter")
					emitter.Texture = "rbxassetid://116365749545069"
					emitter.Color = ColorSequence.new(Color3.fromRGB(255, 100, 150))
					emitter.Size = NumberSequence.new({
						NumberSequenceKeypoint.new(0, 0.3),
						NumberSequenceKeypoint.new(0.5, 0.8),
						NumberSequenceKeypoint.new(1, 0),
					})
					emitter.Lifetime = NumberRange.new(0.5, 1.5)
					emitter.Rate = 5
					emitter.Speed = NumberRange.new(0.5, 2)
					emitter.SpreadAngle = Vector2.new(360, 360)
					emitter.LockedToPart = true
					emitter.Transparency = NumberSequence.new({
						NumberSequenceKeypoint.new(0, 0),
						NumberSequenceKeypoint.new(0.7, 0),
						NumberSequenceKeypoint.new(1, 1),
					})
					emitter.Parent = partInvisible
				end
			end
			local calaverasModel = nil
			if esfera and esfera.Name == "MinecatAnillo" then
				calaverasModel = Instance.new("Model")
				calaverasModel.Name = "CalaverasOrbitando"
				calaverasModel.Parent = workspace

				for j = 1, 5 do
					local partInvisible = Instance.new("Part")
					partInvisible.Name = "Calavera_" .. j
					partInvisible.Size = Vector3.new(1, 1, 1)
					partInvisible.Transparency = 1
					partInvisible.Anchored = true
					partInvisible.CanCollide = false
					partInvisible.CastShadow = false
					partInvisible.Parent = calaverasModel

					local emitter = Instance.new("ParticleEmitter")
					emitter.Texture = "rbxassetid://73392334668289"
					emitter.Color = ColorSequence.new(Color3.fromRGB(120, 120, 120))
					emitter.Size = NumberSequence.new({
						NumberSequenceKeypoint.new(0, 0.3),
						NumberSequenceKeypoint.new(0.5, 0.8),
						NumberSequenceKeypoint.new(1, 0),
					})
					emitter.Lifetime = NumberRange.new(0.1, 0.3)
					emitter.Rate = 20
					emitter.Speed = NumberRange.new(0, 0)
					emitter.SpreadAngle = Vector2.new(360, 360)
					emitter.LockedToPart = true
					emitter.Transparency = NumberSequence.new({
						NumberSequenceKeypoint.new(0, 0),
						NumberSequenceKeypoint.new(0.7, 0),
						NumberSequenceKeypoint.new(1, 1),
					})
					emitter.Parent = partInvisible
				end
			end

			if math.abs(cantidad) >= 50 then
				local lookIndex
				if step > 0 then
					lookIndex = math.clamp(closestIndex + 1, 1, #partsConWin)
				else
					lookIndex = math.clamp(closestIndex - 1, 1, #partsConWin)
					if lookIndex == closestIndex then
						lookIndex = math.clamp(closestIndex + 1, 1, #partsConWin)
					end
				end
				local targetPlat = partsConWin[lookIndex]
				if targetPlat then
					local lookPos = Vector3.new(
						targetPlat.Position.X,
						hrp.Position.Y,
						targetPlat.Position.Z
					)
					if step < 0 then
						local forwardIndex = math.clamp(closestIndex + 1, 1, #partsConWin)
						local forwardPlat = partsConWin[forwardIndex]
						if forwardPlat then
							lookPos = Vector3.new(
								forwardPlat.Position.X,
								hrp.Position.Y,
								forwardPlat.Position.Z
							)
						end
					end
					hrp.CFrame = CFrame.lookAt(hrp.Position, lookPos)
				end
				task.wait(0.1)
			end
			local anclada = math.abs(cantidad) >= 50
			if anclada then
				hrp.Anchored = true
			end
			if Estado.enWinPlatform and step > 0 then
				local winPlat = workspace:FindFirstChild("WinPlatform")
				if winPlat then
					hrp.Anchored = true
					anclada = true
					local winPos = winPlat.Position + Vector3.new(0, 4, 0)
					hrp.CFrame = CFrame.new(winPos) * (hrp.CFrame - hrp.CFrame.Position)
				end
			end
			if esfera and esfera.Name == "PerroBonitoEmpuje" and not saltarEntrada then
				local offsetFinal = -hrp.CFrame.LookVector * 11
				local posicionFinal = hrp.Position + offsetFinal
				local posicionInicio = posicionFinal + Vector3.new(0, 50, 0)
				local rotacion = CFrame.Angles(0, math.rad(-90), 0)

				esfera:PivotTo(CFrame.new(posicionInicio) * CFrame.lookAt(Vector3.zero, hrp.CFrame.LookVector) * rotacion)

				local bajadaTotal = 2.5
				local bajadaInicio = tick()
				while true do
					local elapsed = tick() - bajadaInicio
					local alpha = math.min(elapsed / bajadaTotal, 1)
					local eased = 1 - (1 - alpha) * (1 - alpha)
					local posActual = posicionInicio:Lerp(posicionFinal, eased)
					local lookCF = CFrame.lookAt(posActual, hrp.Position) * rotacion
					esfera:PivotTo(lookCF)
					if alpha >= 1 then break end
					task.wait()
				end

				local offsetCerca = -hrp.CFrame.LookVector * 11
				local offsetLejos = -hrp.CFrame.LookVector * 13
				local posCerca = hrp.Position + offsetCerca
				local posLejos = hrp.Position + offsetLejos
				local alejarTotal = 0.8
				local alejarInicio = tick()
				while true do
					local elapsed = tick() - alejarInicio
					local alpha = math.min(elapsed / alejarTotal, 1)
					local eased = alpha * alpha
					local posActual = posCerca:Lerp(posLejos, eased)
					local lookCF = CFrame.lookAt(posActual, hrp.Position) * rotacion
					esfera:PivotTo(lookCF)
					if alpha >= 1 then break end
					task.wait()
				end


			elseif esfera and esfera.Name == "JotaroEmpuje" and saltarEntrada then
				-- Saltar toda la cinemática y crear directo Iggy + viento
				if esfera then esfera:Destroy() end
				local iggyModel = game:GetService("ReplicatedStorage"):FindFirstChild("Iggy")
				if iggyModel then
					esfera = iggyModel:Clone()
					esfera.Name = "IggyEmpuje"
					for _, desc in ipairs(esfera:GetDescendants()) do
						if desc:IsA("JointInstance") then desc:Destroy()
						elseif desc:IsA("BasePart") then desc.Anchored = true desc.CanCollide = false end
					end
					esfera.Parent = workspace
					aplicarNombreDonante(esfera)
				end
				local windPart = game:GetService("ReplicatedStorage"):FindFirstChild("WindPart")
				if windPart then
					local windClone = windPart:Clone()
					windClone.Name = "WindEfecto"
					for _, desc in ipairs(windClone:GetDescendants()) do
						if desc:IsA("BasePart") then
							desc.Anchored = true
							desc.CanCollide = false
						end
					end
					if windClone:IsA("Model") then
						windClone:PivotTo(hrp.CFrame)
					else
						windClone.CFrame = hrp.CFrame
					end
					for _, desc in ipairs(windClone:GetDescendants()) do
						if desc.Name == "star" and desc:IsA("BasePart") then
							windClone:ScaleTo(0.05)
						end
					end
					windClone.Parent = workspace
					rainbowClone = windClone
				end
				if esfera then actualizarEsfera(esfera, hrp, step) end
				if rainbowClone then actualizarEsfera(rainbowClone, hrp, step) end

			elseif esfera and esfera.Name == "JotaroEmpuje" then
				local offsetFinal = -hrp.CFrame.LookVector * 12
				local posicionFinal = hrp.Position + offsetFinal
				local posicionInicio = posicionFinal + Vector3.new(0, 50, 0)

				local orientacion = CFrame.lookAt(posicionFinal, hrp.Position)
				esfera:PivotTo(CFrame.new(posicionInicio) * (orientacion - orientacion.Position))

				local bajadaTotal = 2.5
				local bajadaInicio = tick()
				while true do
					local elapsed = tick() - bajadaInicio
					local alpha = math.min(elapsed / bajadaTotal, 1)
					local eased = 1 - (1 - alpha) * (1 - alpha)
					local posActual = posicionInicio:Lerp(posicionFinal, eased)
					esfera:PivotTo(CFrame.new(posActual) * (orientacion - orientacion.Position))
					if alpha >= 1 then break end
					task.wait()
				end

				task.wait(0.5)

				local npcsFolder = game:GetService("ReplicatedStorage"):FindFirstChild("NPCs")
				local jotaroPose2 = npcsFolder and npcsFolder:FindFirstChild("JotaroPose2")
				if jotaroPose2 then
					local posJotaro = esfera:GetPivot()
					esfera:Destroy()
					local clone2 = jotaroPose2:Clone()
					clone2.Name = "JotaroPose2Empuje"
					local hum2 = clone2:FindFirstChildWhichIsA("Humanoid")
					if hum2 then
						hum2.Health = math.huge
						hum2.MaxHealth = math.huge
						hum2.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
						hum2.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
					end
					for _, desc in ipairs(clone2:GetDescendants()) do
						if desc:IsA("Script") or desc:IsA("LocalScript") then
							desc.Enabled = false
						elseif desc:IsA("BasePart") then
							desc.Anchored = true
							desc.CanCollide = false
						end
					end
					clone2.Parent = workspace
					clone2:PivotTo(posJotaro)
					esfera = clone2
					aplicarNombreDonante(esfera)
				end
				local starPlatinum = nil
				local npcsFolder2 = game:GetService("ReplicatedStorage"):FindFirstChild("NPCs")
				local starModel = npcsFolder2 and npcsFolder2:FindFirstChild("StarPlatinum")
				if starModel then
					starPlatinum = starModel:Clone()
					starPlatinum.Name = "StarPlatinumEmpuje"
					local humStar = starPlatinum:FindFirstChildWhichIsA("Humanoid")
					if humStar then
						humStar.Health = math.huge
						humStar.MaxHealth = math.huge
						humStar.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
						humStar.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
					end
					for _, desc in ipairs(starPlatinum:GetDescendants()) do
						if desc:IsA("Script") or desc:IsA("LocalScript") then
							desc.Enabled = false
						elseif desc:IsA("BasePart") then
							desc.Anchored = true
							desc.CanCollide = false
						end
					end
					starPlatinum.Parent = workspace

					local posJotaroActual = esfera:GetPivot().Position
					local starInicio = posJotaroActual
					local starFinal = posJotaroActual + (hrp.CFrame.RightVector * -4) + Vector3.new(0, 4, 0)
					local saltarTotal = 0.6
					local saltarInicio = tick()

					starPlatinum:PivotTo(CFrame.lookAt(starInicio, hrp.Position))

					while true do
						local elapsed = tick() - saltarInicio
						local alpha = math.min(elapsed / saltarTotal, 1)
						local eased = 1 - (1 - alpha) * (1 - alpha)
						local posActual = starInicio:Lerp(starFinal, eased)
						local altura = math.sin(alpha * math.pi) * 4
						local posConAltura = posActual + Vector3.new(0, altura, 0)
						starPlatinum:PivotTo(CFrame.lookAt(posConAltura, hrp.Position))
						if alpha >= 1 then break end
						task.wait()
					end

					task.wait(0.3)
				end
				local iggyModel = game:GetService("ReplicatedStorage"):FindFirstChild("Iggy")
				local iggyClone = nil
				if iggyModel then
					iggyClone = iggyModel:Clone()
					iggyClone.Name = "IggyEmpuje"
					for _, desc in ipairs(iggyClone:GetDescendants()) do
						if desc:IsA("JointInstance") then
							desc:Destroy()
						elseif desc:IsA("BasePart") then
							desc.Anchored = true
							desc.CanCollide = false
						end
					end
					iggyClone.Parent = workspace

					local iggyInicio = starPlatinum and starPlatinum:GetPivot().Position or esfera:GetPivot().Position
					local iggyFinal = hrp.Position + (-hrp.CFrame.LookVector * 4)
					local lanzarTotal = 0.8
					local lanzarInicio = tick()
					while true do
						local elapsed = tick() - lanzarInicio
						local alpha = math.min(elapsed / lanzarTotal, 1)
						local eased = 1 - (1 - alpha) * (1 - alpha)
						local posActual = iggyInicio:Lerp(iggyFinal, eased)
						iggyClone:PivotTo(CFrame.lookAt(posActual, hrp.Position) * CFrame.Angles(0, -math.pi / 2, 0))
						if alpha >= 1 then break end
						task.wait()
					end
				end

				if esfera then
					esfera:Destroy()
				end
				if starPlatinum then
					starPlatinum:Destroy()
				end

				if iggyClone then
					esfera = iggyClone
					aplicarNombreDonante(esfera)
				end
				local windPart = game:GetService("ReplicatedStorage"):FindFirstChild("WindPart")
				local windClone = nil
				if windPart then
					windClone = windPart:Clone()
					windClone.Name = "WindEfecto"
					for _, desc in ipairs(windClone:GetDescendants()) do
						if desc:IsA("BasePart") then
							desc.Anchored = true
							desc.CanCollide = false
						end
					end
					if windClone:IsA("Model") then
						windClone:PivotTo(hrp.CFrame)
					else
						windClone.CFrame = hrp.CFrame
					end
					for _, desc in ipairs(windClone:GetDescendants()) do
						if desc.Name == "star" and desc:IsA("BasePart") then
							windClone:ScaleTo(0.05)
						end
					end
					windClone.Parent = workspace
				end
				rainbowClone = windClone
				actualizarEsfera(esfera, hrp, step)
			elseif esfera and esfera.Name == "DioEmpuje" and saltarEntrada then
				-- Saltar toda la cinemática y crear directo Bingus + viento
				if esfera then esfera:Destroy() end
				local bingusModel = game:GetService("ReplicatedStorage"):FindFirstChild("bingus")
				if bingusModel then
					esfera = bingusModel:Clone()
					esfera.Name = "BingusEmpuje"
					esfera:ScaleTo(0.01)
					for _, desc in ipairs(esfera:GetDescendants()) do
						if desc:IsA("JointInstance") then desc:Destroy()
						elseif desc:IsA("BasePart") then desc.Anchored = true desc.CanCollide = false end
					end
					esfera.Parent = workspace
					aplicarNombreDonante(esfera)
				end
				local windPart = game:GetService("ReplicatedStorage"):FindFirstChild("WindPart")
				if windPart then
					local windClone = windPart:Clone()
					windClone.Name = "WindEfecto"
					for _, desc in ipairs(windClone:GetDescendants()) do
						if desc:IsA("BasePart") then
							desc.Anchored = true
							desc.CanCollide = false
						end
					end
					windClone.Parent = workspace
					rainbowClone = windClone
				end
				if esfera then actualizarEsfera(esfera, hrp, step) end
				if rainbowClone then actualizarEsfera(rainbowClone, hrp, step) end

			elseif esfera and esfera.Name == "DioEmpuje" then
				local offsetFinal = hrp.CFrame.LookVector * 12
				local posicionFinal = hrp.Position + offsetFinal
				local posicionInicio = posicionFinal + Vector3.new(0, 50, 0)

				local orientacion = CFrame.lookAt(posicionFinal, hrp.Position)
				esfera:PivotTo(CFrame.new(posicionInicio) * (orientacion - orientacion.Position))

				local bajadaTotal = 2.5
				local bajadaInicio = tick()
				while true do
					local elapsed = tick() - bajadaInicio
					local alpha = math.min(elapsed / bajadaTotal, 1)
					local eased = 1 - (1 - alpha) * (1 - alpha)
					local posActual = posicionInicio:Lerp(posicionFinal, eased)
					esfera:PivotTo(CFrame.new(posActual) * (orientacion - orientacion.Position))
					if alpha >= 1 then break end
					task.wait()
				end

				task.wait(0.5)

				local npcsFolder = game:GetService("ReplicatedStorage"):FindFirstChild("NPCs")
				local dioPose2 = npcsFolder and npcsFolder:FindFirstChild("DioPose2")
				if dioPose2 then
					local posDio = esfera:GetPivot()
					esfera:Destroy()
					local clone2 = dioPose2:Clone()
					clone2.Name = "DioPose2Empuje"
					local hum2 = clone2:FindFirstChildWhichIsA("Humanoid")
					if hum2 then
						hum2.Health = math.huge
						hum2.MaxHealth = math.huge
						hum2.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
						hum2.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
					end
					for _, desc in ipairs(clone2:GetDescendants()) do
						if desc:IsA("Script") or desc:IsA("LocalScript") then
							desc.Enabled = false
						elseif desc:IsA("BasePart") then
							desc.Anchored = true
							desc.CanCollide = false
						end
					end
					clone2.Parent = workspace
					clone2:PivotTo(posDio)
					esfera = clone2
					aplicarNombreDonante(esfera)


				end

				local theWorld = nil
				local npcsFolder2 = game:GetService("ReplicatedStorage"):FindFirstChild("NPCs")
				local worldModel = npcsFolder2 and npcsFolder2:FindFirstChild("TheWorld")
				if worldModel then
					theWorld = worldModel:Clone()
					theWorld.Name = "TheWorldEmpuje"
					local humWorld = theWorld:FindFirstChildWhichIsA("Humanoid")
					if humWorld then
						humWorld.Health = math.huge
						humWorld.MaxHealth = math.huge
						humWorld.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
						humWorld.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
					end
					for _, desc in ipairs(theWorld:GetDescendants()) do
						if desc:IsA("Script") or desc:IsA("LocalScript") then
							desc.Enabled = false
						elseif desc:IsA("BasePart") then
							desc.Anchored = true
							desc.CanCollide = false
						end
					end
					theWorld.Parent = workspace

					local posDioActual = esfera:GetPivot().Position
					local worldInicio = posDioActual
					local worldFinal = posDioActual + (hrp.CFrame.RightVector * -4) + Vector3.new(0, 4, 0)
					local saltarTotal = 0.6
					local saltarInicio = tick()

					theWorld:PivotTo(CFrame.lookAt(worldInicio, hrp.Position))

					while true do
						local elapsed = tick() - saltarInicio
						local alpha = math.min(elapsed / saltarTotal, 1)
						local eased = 1 - (1 - alpha) * (1 - alpha)
						local posActual = worldInicio:Lerp(worldFinal, eased)
						local altura = math.sin(alpha * math.pi) * 4
						local posConAltura = posActual + Vector3.new(0, altura, 0)
						theWorld:PivotTo(CFrame.lookAt(posConAltura, hrp.Position))
						if alpha >= 1 then break end
						task.wait()
					end

					task.wait(0.3)
				end

				local bingusModel = game:GetService("ReplicatedStorage"):FindFirstChild("bingus")
				local iggyClone = nil
				if bingusModel then
					iggyClone = bingusModel:Clone()
					iggyClone.Name = "BingusEmpuje"
					iggyClone:ScaleTo(0.01)
					for _, desc in ipairs(iggyClone:GetDescendants()) do
						if desc:IsA("JointInstance") then
							desc:Destroy()
						elseif desc:IsA("BasePart") then
							desc.Anchored = true
							desc.CanCollide = false
						end
					end
					iggyClone.Parent = workspace

					local iggyInicio = theWorld and theWorld:GetPivot().Position or esfera:GetPivot().Position
					local iggyFinal = hrp.Position + (hrp.CFrame.LookVector * 4)
					local lanzarTotal = 0.8
					local lanzarInicio = tick()
					while true do
						local elapsed = tick() - lanzarInicio
						local alpha = math.min(elapsed / lanzarTotal, 1)
						local eased = 1 - (1 - alpha) * (1 - alpha)
						local posActual = iggyInicio:Lerp(iggyFinal, eased)
						iggyClone:PivotTo(CFrame.lookAt(posActual, hrp.Position))
						if alpha >= 1 then break end
						task.wait()
					end
				end

				if esfera then
					esfera:Destroy()
				end
				if theWorld then
					theWorld:Destroy()
				end

				if iggyClone then
					esfera = iggyClone
					aplicarNombreDonante(esfera)
				end

				local windPart = game:GetService("ReplicatedStorage"):FindFirstChild("WindPart")
				local windClone = nil
				if windPart then
					windClone = windPart:Clone()
					windClone.Name = "WindEfecto"
					for _, desc in ipairs(windClone:GetDescendants()) do
						if desc:IsA("BasePart") then
							desc.Anchored = true
							desc.CanCollide = false
						end
					end
					if windClone:IsA("Model") then
						windClone:PivotTo(hrp.CFrame)
					else
						windClone.CFrame = hrp.CFrame
					end
					for _, desc in ipairs(windClone:GetDescendants()) do
						if desc.Name == "star" and desc:IsA("BasePart") then
							windClone:ScaleTo(0.05)
						end
					end
					windClone.Parent = workspace
				end

				rainbowClone = windClone
				actualizarEsfera(esfera, hrp, step)
				rainbowClone = windClone
				actualizarEsfera(esfera, hrp, step)
				if corazonesModel then
					actualizarEsfera(corazonesModel, hrp, step)
				end
				if calaverasModel then
					actualizarEsfera(calaverasModel, hrp, step)
				end
			elseif esfera and esfera.Name == "HelloKittyEmpuje" and not saltarEntrada then
				local offsetFinal = hrp.CFrame.LookVector * 16
				local posicionFinal = hrp.Position + offsetFinal
				local posicionInicio = posicionFinal + Vector3.new(0, 50, 0)

				esfera:PivotTo(CFrame.lookAt(posicionInicio, hrp.Position))

				local bajadaTotal = 2.5
				local bajadaInicio = tick()
				while true do
					local elapsed = tick() - bajadaInicio
					local alpha = math.min(elapsed / bajadaTotal, 1)
					local eased = 1 - (1 - alpha) * (1 - alpha)
					local posActual = posicionInicio:Lerp(posicionFinal, eased)
					esfera:PivotTo(CFrame.lookAt(posActual, hrp.Position))
					if alpha >= 1 then break end
					task.wait()
				end	
			end
			if esfera and (esfera.Name == "IggyEmpuje" or esfera.Name == "BingusEmpuje") and not rainbowClone then
				local windPart = game:GetService("ReplicatedStorage"):FindFirstChild("WindPart")
				if windPart then
					local windClone = windPart:Clone()
					windClone.Name = "WindEfecto"
					for _, desc in ipairs(windClone:GetDescendants()) do
						if desc:IsA("BasePart") then
							desc.Anchored = true
							desc.CanCollide = false
						end
					end
					windClone.Parent = workspace
					rainbowClone = windClone
					actualizarEsfera(rainbowClone, hrp, step)
				end
				actualizarEsfera(esfera, hrp, step)
			end
			local kameClone = nil
			if esfera and esfera.Name == "PerroBonitoEmpuje" then
				local kameModel = game:GetService("ReplicatedStorage"):FindFirstChild("KAMEHAMEHA")
				if kameModel then
					kameClone = kameModel:Clone()
					kameClone.Name = "KamehamehaEfecto"
					for _, desc in ipairs(kameClone:GetDescendants()) do
						if desc:IsA("JointInstance") then
							desc:Destroy()
						elseif desc:IsA("BasePart") then
							desc.Anchored = true
							desc.CanCollide = false
						end
					end
					kameClone.Parent = workspace
					local escala = 0.2
					if kameClone:FindFirstChildWhichIsA("BasePart") then
						kameClone:ScaleTo(escala)
					end
				end
			end
			if esfera and esfera.Name == "HelloKittyEmpuje" then
				local kameModel = game:GetService("ReplicatedStorage"):FindFirstChild("KAMEHAMEHA")
				if kameModel then
					kameClone = kameModel:Clone()
					kameClone.Name = "KamehamehaEfecto"
					for _, desc in ipairs(kameClone:GetDescendants()) do
						if desc:IsA("JointInstance") then
							desc:Destroy()
						elseif desc:IsA("BasePart") then
							desc.Anchored = true
							desc.CanCollide = false
							desc.Color = Color3.fromRGB(255, 150, 200)
						elseif desc:IsA("ParticleEmitter") then
							desc.Color = ColorSequence.new(Color3.fromRGB(255, 150, 200))
						elseif desc:IsA("Beam") then
							desc.Color = ColorSequence.new(Color3.fromRGB(255, 150, 200))
						elseif desc:IsA("PointLight") or desc:IsA("SpotLight") then
							desc.Color = Color3.fromRGB(255, 150, 200)
						end
					end
					kameClone.Parent = workspace
					local escala = 0.2
					if kameClone:FindFirstChildWhichIsA("BasePart") then
						kameClone:ScaleTo(escala)
					end
				end
			end
			aplicarNombreDonante(esfera)
			while (step > 0 and i <= targetIndex) or (step < 0 and i >= targetIndex) do
				-- Donaciones del mismo tipo que llegaron en vuelo: estiran el destino
				-- en vez de arrancar un movimiento nuevo. Lo que se pase del spawn o
				-- de la win va a los sobrantes, que ya tienen su propio manejo.
				if sumaEnVuelo > 0 then
					local extra = sumaEnVuelo
					sumaEnVuelo = 0
					local destinoSinAcotar = targetIndex + (step * extra)
					if destinoSinAcotar < 1 then
						movimientosSobrantes = movimientosSobrantes + (1 - destinoSinAcotar)
					elseif destinoSinAcotar > #partsConWin then
						movimientosSobrantesWin = movimientosSobrantesWin + (destinoSinAcotar - #partsConWin)
					end
					targetIndex = math.clamp(destinoSinAcotar, 1, #partsConWin)
				end

				-- ======= CHEQUEO DE CHOQUE =======
				if choqueActivo then
					choqueActivo = false
					local cantidadRival = choqueCantidadRival
					choqueCantidadRival = 0

					-- Cortar sonido actual antes del choque
					if sonidoDonacion then
						sonidoDonacion:Stop()
						sonidoDonacion:Destroy()
						sonidoDonacion = nil
					end

					local movRestantes = step > 0 and (targetIndex - i + 1) or (i - targetIndex + 1)
					if movRestantes < 0 then movRestantes = 0 end

					local resultado, esferaGanadora, rainbowGanador = ejecutarChoque(hrp, esfera, step, movRestantes, cantidadRival, rainbowClone, Estado.currentNombreDonante)

					if resultado == 0 then
						esfera = nil
						rainbowClone = nil
						if kameClone then kameClone:Destroy() kameClone = nil end
						if corazonesModel then corazonesModel:Destroy() corazonesModel = nil end
						if calaverasModel then calaverasModel:Destroy() calaverasModel = nil end
						if sonidoDonacion then sonidoDonacion:Destroy() sonidoDonacion = nil end
						limpiarMascotasHuerfanas(nil, nil)
						break
					else
						local nuevoStep = resultado > 0 and 1 or -1
						local nuevaCantidad = math.abs(resultado)

						if esferaGanadora ~= esfera then
							if kameClone then kameClone:Destroy() kameClone = nil end
							if corazonesModel then corazonesModel:Destroy() corazonesModel = nil end
							if calaverasModel then calaverasModel:Destroy() calaverasModel = nil end
							if sonidoDonacion then sonidoDonacion:Destroy() sonidoDonacion = nil end
						end

						esfera = esferaGanadora
						-- Si el ganador es PerroBonito/HelloKitty, el tercer retorno es KAMEHAMEHA
						if esferaGanadora and (esferaGanadora.Name == "PerroBonitoEmpuje" or esferaGanadora.Name == "HelloKittyEmpuje") then
							kameClone = rainbowGanador
							rainbowClone = nil
						else
							rainbowClone = rainbowGanador
							if rainbowClone then
								actualizarEsfera(rainbowClone, hrp, nuevoStep)
							end
						end

						limpiarMascotasHuerfanas(esfera, rainbowClone or kameClone)

						-- Recrear corazones/calaveras para el ganador si es anillo
						if esfera and esfera.Name == "BachichaAnillo" and not corazonesModel then
							corazonesModel = Instance.new("Model")
							corazonesModel.Name = "CorazonesOrbitando"
							corazonesModel.Parent = workspace
							for j = 1, 5 do
								local partInvisible = Instance.new("Part")
								partInvisible.Name = "Corazon_" .. j
								partInvisible.Size = Vector3.new(1, 1, 1)
								partInvisible.Transparency = 1
								partInvisible.Anchored = true
								partInvisible.CanCollide = false
								partInvisible.CastShadow = false
								partInvisible.Parent = corazonesModel
								local emitter = Instance.new("ParticleEmitter")
								emitter.Texture = "rbxassetid://116365749545069"
								emitter.Color = ColorSequence.new(Color3.fromRGB(255, 100, 150))
								emitter.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(0.5, 0.8), NumberSequenceKeypoint.new(1, 0)})
								emitter.Lifetime = NumberRange.new(0.5, 1.5)
								emitter.Rate = 5
								emitter.Speed = NumberRange.new(0.5, 2)
								emitter.SpreadAngle = Vector2.new(360, 360)
								emitter.LockedToPart = true
								emitter.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.7, 0), NumberSequenceKeypoint.new(1, 1)})
								emitter.Parent = partInvisible
							end
						end
						if esfera and esfera.Name == "MinecatAnillo" and not calaverasModel then
							calaverasModel = Instance.new("Model")
							calaverasModel.Name = "CalaverasOrbitando"
							calaverasModel.Parent = workspace
							for j = 1, 5 do
								local partInvisible = Instance.new("Part")
								partInvisible.Name = "Calavera_" .. j
								partInvisible.Size = Vector3.new(1, 1, 1)
								partInvisible.Transparency = 1
								partInvisible.Anchored = true
								partInvisible.CanCollide = false
								partInvisible.CastShadow = false
								partInvisible.Parent = calaverasModel
								local emitter = Instance.new("ParticleEmitter")
								emitter.Texture = "rbxassetid://73392334668289"
								emitter.Color = ColorSequence.new(Color3.fromRGB(120, 120, 120))
								emitter.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(0.5, 0.8), NumberSequenceKeypoint.new(1, 0)})
								emitter.Lifetime = NumberRange.new(0.1, 0.3)
								emitter.Rate = 20
								emitter.Speed = NumberRange.new(0, 0)
								emitter.SpreadAngle = Vector2.new(360, 360)
								emitter.LockedToPart = true
								emitter.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.7, 0), NumberSequenceKeypoint.new(1, 1)})
								emitter.Parent = partInvisible
							end
						end

						step = nuevoStep
						currentDirection = nuevoStep
						currentMovimientosRestantes = nuevaCantidad
						currentCantidadOriginal = nuevoStep * math.abs(cantidadRival)
						if math.abs(cantidadRival) == 300 then
							currentCantidadOriginal = nuevoStep * 301
						end
						closestIndex = Estado.lastReachedIndex
						-- El choque invirtio la direccion, asi que hay que rehacer las dos
						-- cuentas que se hacen al inicio de la iteracion:
						--   1. cuantos movimientos se pasan por debajo de la plataforma 1
						--      (sin esto la rama del escudo nunca se activa), y
						--   2. el destino acotado al rango real de plataformas (sin esto el
						--      bucle sigue girando por indices que no existen, con Mai ya
						--      parada en el spawn, antes de llegar al escudo).
						local destinoSinAcotar = closestIndex + (nuevoStep * nuevaCantidad)
						movimientosSobrantes = 0
						movimientosSobrantesWin = 0
						if destinoSinAcotar < 1 then
							movimientosSobrantes = 1 - destinoSinAcotar
						elseif destinoSinAcotar > #partsConWin then
							movimientosSobrantesWin = destinoSinAcotar - #partsConWin
						end
						targetIndex = math.clamp(destinoSinAcotar, 1, #partsConWin)
						if DIAG_ESC then
							print(string.format("[ESC] tras choque: nuevoStep=%s nuevaCantidad=%s sinAcotar=%s target=%s sobranNeg=%s sobranWin=%s",
								tostring(nuevoStep), tostring(nuevaCantidad), tostring(destinoSinAcotar), tostring(targetIndex), tostring(movimientosSobrantes), tostring(movimientosSobrantesWin)))
						end
						-- Por el tipo, no por el sobrante: ver el comentario del mismo
						-- calculo al empezar el movimiento. currentCantidadOriginal ya
						-- quedo arriba con el tipo del lado que gano.
						durationPerStep = calcularDuracion(currentCantidadOriginal ~= 0 and currentCantidadOriginal or nuevaCantidad)
						i = closestIndex + nuevoStep

						if not esfera then break end
						-- Reasegurar anclada para el nuevo movimiento
						if math.abs(resultado) >= 50 then
							hrp.Anchored = true
						end

						-- Crear sonido del ganador del choque
						sonidoDonacion = crearSonidoDonacion(currentCantidadOriginal)
					end
				end
				-- ======= FIN CHEQUEO DE CHOQUE =======

				local platform = partsConWin[i]

				if not platform then
					local elapsed = 0
					while elapsed < durationPerStep do
						elapsed = elapsed + task.wait()
						if esfera then actualizarEsfera(esfera, hrp, step) end
						if corazonesModel then actualizarEsfera(corazonesModel, hrp, step) end
						if rainbowClone then actualizarEsfera(rainbowClone, hrp, step) end
						if calaverasModel then actualizarEsfera(calaverasModel, hrp, step) end
						if kameClone and esfera then
							local perroPos = esfera:GetPivot().Position
							local maiPos = hrp.Position
							local medio = (perroPos + maiPos) / 2
							local kameCFrame = CFrame.lookAt(medio, maiPos) * CFrame.Angles(0, math.rad(-90), 0)
							kameClone:PivotTo(kameCFrame)
						end
						if tweenInterrupted then break end
						if choqueActivo then break end
					end
					currentMovimientosRestantes = step > 0 and (targetIndex - i) or (i - targetIndex)
					-- sumaEnVuelo entra en la cuenta aunque todavia no se haya absorbido:
					-- se absorbe al inicio del paso siguiente, y sin esto el nombre
					-- parpadearia hacia atras durante un paso.
					restantesEnVuelo = currentMovimientosRestantes + movimientosSobrantes + movimientosSobrantesWin + sumaEnVuelo
					if tweenInterrupted or choqueActivo then
						if tweenInterrupted then break end
						i = i
					else
						i = i + step
					end
				elseif platform then
					local targetPosition = platform.Position + Vector3.new(0, 4, 0)
					local nextIndex = math.min(i + 1, #partsConWin)
					local lookPos
					if nextIndex == i then
						lookPos = targetPosition + hrp.CFrame.LookVector * 5
					else
						local nextPlatform = partsConWin[nextIndex]
						lookPos = Vector3.new(
							nextPlatform.Position.X,
							targetPosition.Y,
							nextPlatform.Position.Z
						)
					end
					local targetCFrame = CFrame.lookAt(targetPosition, lookPos)

					if step < 0 and platform.Name ~= "WinPlatform" then
						descolorearDesde(i)
					end

					if true then
						local startCFrame = hrp.CFrame
						local elapsed = 0
						while elapsed < durationPerStep do
							if kameClone and esfera then
								local perroPos = esfera:GetPivot().Position
								local maiPos = hrp.Position
								local medio = (perroPos + maiPos) / 2
								local kameCFrame = CFrame.lookAt(medio, maiPos) * CFrame.Angles(0, math.rad(-90), 0)
								kameClone:PivotTo(kameCFrame)
							end
							elapsed = elapsed + task.wait()
							local alpha = math.min(elapsed / durationPerStep, 1)
							hrp.CFrame = startCFrame:Lerp(targetCFrame, alpha)
							if esfera then actualizarEsfera(esfera, hrp, step) end
							if corazonesModel then
								actualizarEsfera(corazonesModel, hrp, step)
							end
							if rainbowClone then
								actualizarEsfera(rainbowClone, hrp, step)
							end
							if calaverasModel then
								actualizarEsfera(calaverasModel, hrp, step)
							end
							if tweenInterrupted then break end
							if choqueActivo then break end
						end
						if kameClone and esfera then
							local perroPos = esfera:GetPivot().Position
							local maiPos = hrp.Position
							local medio = (perroPos + maiPos) / 2
							local kameCFrame = CFrame.lookAt(medio, maiPos) * CFrame.Angles(0, math.rad(-90), 0)
							kameClone:PivotTo(kameCFrame)
						end
						if not tweenInterrupted and not choqueActivo then
							hrp.CFrame = targetCFrame
						end
					else
						tweenInterrupted = false
						currentTween = TweenService:Create(hrp, TweenInfo.new(
							durationPerStep,
							Enum.EasingStyle.Quad,
							Enum.EasingDirection.Out
							), { CFrame = targetCFrame })
						local tweenDone = false
						currentTween.Completed:Connect(function()
							tweenDone = true
						end)
						currentTween:Play()
						while not tweenDone and not tweenInterrupted do
							if esfera then actualizarEsfera(esfera, hrp, step) end
							if corazonesModel then
								actualizarEsfera(corazonesModel, hrp, step)
							end
							if rainbowClone then
								actualizarEsfera(rainbowClone, hrp, step)
							end
							task.wait()
						end
						currentTween = nil
					end

					if esfera then actualizarEsfera(esfera, hrp, step) end
					if corazonesModel then
						actualizarEsfera(corazonesModel, hrp, step)
					end
					if rainbowClone then
						actualizarEsfera(rainbowClone, hrp, step)
					end
					if calaverasModel then
						actualizarEsfera(calaverasModel, hrp, step)
					end

					if not tweenInterrupted and not choqueActivo then
						if platform.Name == "WinPlatform" then
							Estado.lastReachedIndex = #partsConWin
							if Estado.nivelLabel then
								Estado.nivelLabel.Text = "500"
							end
							colorearHasta(#parts)
							iniciarConteoFinal()
						else
							Estado.lastSafePlatform = platform
							Estado.lastReachedIndex = i
							if Estado.nivelLabel then
								Estado.nivelLabel.Text = tostring(i)
							end
							cancelarConteoFinal()
							actualizarCielo(i)
							if step > 0 then
								colorearHasta(i)
							end
							tocarNota(i)
						end
					end
					if kameClone and esfera then
						local perroPos = esfera:GetPivot().Position
						local maiPos = hrp.Position
						local medio = (perroPos + maiPos) / 2
						local kameCFrame = CFrame.lookAt(medio, maiPos) * CFrame.Angles(0, math.rad(-90), 0)
						kameClone:PivotTo(kameCFrame)
					end
				end
				currentMovimientosRestantes = step > 0
					and (targetIndex - i)
					or  (i - targetIndex)
				-- Total que falta, para rotar el nombre: la caminata mas lo que se
				-- consumira despues en el escudo o en la win, mas lo que llego en
				-- vuelo y todavia no se absorbe.
				restantesEnVuelo = currentMovimientosRestantes + movimientosSobrantes + movimientosSobrantesWin + sumaEnVuelo
				if tweenInterrupted then
					break
				end
				if choqueActivo then
				else
					i = i + step
				end
			end
			-- Si Mai llego a plataforma 1 y quedan movimientos negativos, pasarlos al escudo
			if DIAG_ESC then
				print(string.format("[ESC] test LLEGADA: lastReached=%s step=%s sobranNeg=%s -> %s",
					tostring(Estado.lastReachedIndex), tostring(step), tostring(movimientosSobrantes),
					tostring(Estado.lastReachedIndex <= 1 and step < 0 and movimientosSobrantes > 0)))
			end
			if Estado.lastReachedIndex <= 1 and step < 0 and movimientosSobrantes > 0 then
				Estado.enEscudo = true
				if Estado.contadorWinMenosLabel then
					Estado.contadorWinMenosLabel.Visible = true
				end

				Camara.usar("escudo-llegada", function(cam)
					if hrp then
						local rightVector = hrp.CFrame.RightVector
						local lookVector = hrp.CFrame.LookVector
						local camPos = hrp.Position + (rightVector * 15) + Vector3.new(0, 10, 0) + (lookVector * 10)
						cam.CFrame = CFrame.new(camPos, hrp.Position + Vector3.new(0, 2, 0))
					end
				end)

				local movRestantesEscudo = movimientosSobrantes
				Estado.esferaActual = esfera
				local movPorPasoEscudo = movimientosPorPasoEscudo(movRestantesEscudo, durationPerStep, #moveQueue)
				while movRestantesEscudo > 0 do
					if sumaEnVuelo > 0 then
						movRestantesEscudo = movRestantesEscudo + sumaEnVuelo
						sumaEnVuelo = 0
						movPorPasoEscudo = movimientosPorPasoEscudo(movRestantesEscudo, durationPerStep, #moveQueue)
					end
					local consumir = math.min(movPorPasoEscudo, movRestantesEscudo)
					Estado.contadorWinMenos = Estado.contadorWinMenos - consumir
					movRestantesEscudo = movRestantesEscudo - consumir
					currentMovimientosRestantes = movRestantesEscudo
					restantesEnVuelo = movRestantesEscudo + sumaEnVuelo

					if Estado.contadorWinMenosLabel then
						Estado.contadorWinMenosLabel.Text = tostring(math.max(0, Estado.contadorWinMenos))
					end

					local elapsed = 0
					while elapsed < durationPerStep do
						elapsed = elapsed + task.wait()
						if esfera then actualizarEsfera(esfera, hrp, step) end
						if rainbowClone then actualizarEsfera(rainbowClone, hrp, step) end
						if calaverasModel then actualizarEsfera(calaverasModel, hrp, step) end
						if kameClone and esfera then
							local perroPos = esfera:GetPivot().Position
							local maiPos = hrp.Position
							local medio = (perroPos + maiPos) / 2
							local kameCF = CFrame.lookAt(medio, maiPos) * CFrame.Angles(0, math.rad(-90), 0)
							kameClone:PivotTo(kameCF)
						end
						if tweenInterrupted then break end
						if choqueActivo then break end
					end

					if choqueActivo then
						choqueActivo = false
						local cantidadRival = choqueCantidadRival
						choqueCantidadRival = 0

						-- Cortar sonido actual antes del choque
						if sonidoDonacion then
							sonidoDonacion:Stop()
							sonidoDonacion:Destroy()
							sonidoDonacion = nil
						end

						local resultado, esferaGanadora, rainbowGanador = ejecutarChoque(
							hrp, esfera, step, movRestantesEscudo, cantidadRival, rainbowClone, Estado.currentNombreDonante
						)

						if esferaGanadora ~= esfera and esfera then destruirEsfera(esfera) end
						if rainbowClone and rainbowGanador ~= rainbowClone then rainbowClone:Destroy() end
						if calaverasModel then calaverasModel:Destroy() calaverasModel = nil end
						if kameClone then kameClone:Destroy() kameClone = nil end
						if sonidoDonacion then sonidoDonacion:Destroy() sonidoDonacion = nil end

						Camara.soltar("escudo-llegada")
						if Estado.contadorWinMenosLabel then Estado.contadorWinMenosLabel.Visible = false end
						if anclada then hrp.Anchored = false end
						Estado.enEscudo = false

						if esferaGanadora then esferaGanadora:Destroy() end
						if rainbowGanador then rainbowGanador:Destroy() end
						limpiarMascotasHuerfanas(nil, nil)

						if resultado ~= 0 then
							local tipoGanador = math.abs(cantidadRival) * (resultado > 0 and 1 or -1)
							if math.abs(tipoGanador) == 300 then
								tipoGanador = resultado > 0 and 300 or -300
							end
							-- Actualizar nombre al ganador del choque
							local nombreGanadorChoque
							if resultado > 0 then
								nombreGanadorChoque = step > 0 and (Estado.currentNombreDonante or "") or (choqueNombreRival or "")
							else
								nombreGanadorChoque = step < 0 and (Estado.currentNombreDonante or "") or (choqueNombreRival or "")
							end
							Estado.currentNombreDonante = nombreGanadorChoque
							choqueNombreRival = ""
							table.insert(moveQueue, 1, {cantidad = resultado, tipo = tipoGanador, saltarAnimacion = true, nombre = nombreGanadorChoque})
							if DIAG_ESC then
								print(string.format("[ESC] choque re-encola resultado=%s tipo=%s lastReached=%s", tostring(resultado), tostring(tipoGanador), tostring(Estado.lastReachedIndex)))
							end
							activarCamara(hrp)
						end
						currentMovimientosRestantes = 0
						esfera = nil
						rainbowClone = nil
						kameClone = nil
						calaverasModel = nil
						corazonesModel = nil
						break
					end

					-- Escudo roto: se va una win, el escudo se llena de nuevo y los
					-- movimientos que sobran siguen bajandolo en vez de perderse. El
					-- excedente se arrastra: si quedaban 3 y se consumieron 5, el escudo
					-- nuevo arranca en Max - 2.
					while Estado.contadorWinMenos <= 0 do
						Estado.winsActuales = Estado.winsActuales - 1
						Estado.contadorWinMenos = Estado.contadorWinMenos + Estado.contadorWinMenosMax
						if Estado.winsLabel then
							Estado.winsLabel.Text = "Wins: " .. Estado.winsActuales .. " / " .. Estado.winsMaximas
							verificarKickCountdown()
						end
						if Estado.contadorWinMenosLabel then
							Estado.contadorWinMenosLabel.Text = tostring(Estado.contadorWinMenos)
						end
					end

					if tweenInterrupted then break end
				end
				if not choqueActivo then
					if Estado.contadorWinMenosLabel then
						Estado.contadorWinMenosLabel.Visible = false
					end
					Camara.soltar("escudo-llegada")
					Estado.enEscudo = false
					currentMovimientosRestantes = 0
				end
			end
			-- Si Mai llego a la WinPlatform y quedan movimientos positivos
			if Estado.enWinPlatform and step > 0 and movimientosSobrantesWin > 0 and esfera then
				local winPlat = workspace:FindFirstChild("WinPlatform")
				if winPlat then
					hrp.Anchored = true
					anclada = true
					local winPos = winPlat.Position + Vector3.new(0, 4, 0)
					hrp.CFrame = CFrame.new(winPos) * (hrp.CFrame - hrp.CFrame.Position)
				end

				local movRestantes = movimientosSobrantesWin
				while movRestantes > 0 do
					-- Donaciones del mismo tipo que llegan mientras corre el conteo de la
					-- win: la caminata ya termino, asi que este bucle es el unico que
					-- puede recogerlas. Sin esto se quedaban en sumaEnVuelo y se perdian.
					if sumaEnVuelo > 0 then
						movRestantes = movRestantes + sumaEnVuelo
						sumaEnVuelo = 0
					end
					-- El conteo final corre en otro hilo. Cuando termina, suma la win,
					-- apaga enWinPlatform y teletransporta a la plataforma 1.
					-- Si seguimos quemando movimientos aca, Mai queda anclada en plat 1
					-- viendo como se consumen sin moverse. Los devolvemos a la cola para
					-- que la muevan de verdad desde su posicion nueva.
					if not Estado.enWinPlatform then
						if anclada then
							hrp.Anchored = false
							anclada = false
						end
						table.insert(moveQueue, 1, {
							cantidad = movRestantes,
							tipo = currentCantidadOriginal,
							saltarAnimacion = true,
							nombre = Estado.currentNombreDonante,
						})
						currentMovimientosRestantes = 0
						break
					end

					movRestantes = movRestantes - 1
					currentMovimientosRestantes = movRestantes
					restantesEnVuelo = movRestantes + sumaEnVuelo

					local elapsed = 0
					while elapsed < durationPerStep do
						elapsed = elapsed + task.wait()
						if esfera then actualizarEsfera(esfera, hrp, step) end
						if rainbowClone then actualizarEsfera(rainbowClone, hrp, step) end
						if corazonesModel then actualizarEsfera(corazonesModel, hrp, step) end
						if calaverasModel then actualizarEsfera(calaverasModel, hrp, step) end
						if kameClone and esfera then
							local perroPos = esfera:GetPivot().Position
							local maiPos = hrp.Position
							local medio = (perroPos + maiPos) / 2
							local kameCFrame = CFrame.lookAt(medio, maiPos) * CFrame.Angles(0, math.rad(-90), 0)
							kameClone:PivotTo(kameCFrame)
						end
						if tweenInterrupted then break end
						if choqueActivo then break end
					end

					if choqueActivo then
						choqueActivo = false
						local cantidadRival = choqueCantidadRival
						choqueCantidadRival = 0

						-- Cortar sonido actual antes del choque
						if sonidoDonacion then
							sonidoDonacion:Stop()
							sonidoDonacion:Destroy()
							sonidoDonacion = nil
						end

						local resultado, esferaGanadora, rainbowGanador = ejecutarChoque(
							hrp, esfera, step, movRestantes, cantidadRival, rainbowClone, Estado.currentNombreDonante
						)

						if esferaGanadora ~= esfera and esfera then destruirEsfera(esfera) esfera = nil end
						if rainbowClone and rainbowGanador ~= rainbowClone then rainbowClone:Destroy() rainbowClone = nil end
						if kameClone then kameClone:Destroy() kameClone = nil end
						if corazonesModel then corazonesModel:Destroy() corazonesModel = nil end
						if calaverasModel then calaverasModel:Destroy() calaverasModel = nil end
						if sonidoDonacion then sonidoDonacion:Destroy() sonidoDonacion = nil end

						if esferaGanadora then esferaGanadora:Destroy() end
						if rainbowGanador then rainbowGanador:Destroy() end
						limpiarMascotasHuerfanas(nil, nil)

						if resultado < 0 then
							if anclada then hrp.Anchored = false end
							cancelarConteoFinal()
							local tipoGanador = math.abs(cantidadRival) * -1
							-- Actualizar nombre al ganador del choque
							local nombreGanadorChoque = choqueNombreRival or ""
							Estado.currentNombreDonante = nombreGanadorChoque
							choqueNombreRival = ""
							-- saltarAnimacion: es la continuacion del mismo movimiento, no una
							-- donacion nueva. Sin esto se repite la cinematica de entrada.
							table.insert(moveQueue, 1, {cantidad = resultado, tipo = tipoGanador, saltarAnimacion = true, nombre = nombreGanadorChoque})
						elseif resultado > 0 then
							-- positivo gano, movimientos consumidos
						end
						currentMovimientosRestantes = 0
						break
					end

					if #moveQueue > 0 then
						local siguiente = moveQueue[1]
						if type(siguiente) == "number" and siguiente < 0 then
							table.remove(moveQueue, 1)
							movRestantes = movRestantes + siguiente
							if movRestantes < 0 then
								local sobrante = movRestantes
								movRestantes = 0
								currentMovimientosRestantes = 0
								if esfera then destruirEsfera(esfera) esfera = nil end
								if rainbowClone then rainbowClone:Destroy() rainbowClone = nil end
								if kameClone then kameClone:Destroy() kameClone = nil end
								if corazonesModel then corazonesModel:Destroy() corazonesModel = nil end
								if calaverasModel then calaverasModel:Destroy() calaverasModel = nil end
								if sonidoDonacion then sonidoDonacion:Destroy() sonidoDonacion = nil end
								if anclada then hrp.Anchored = false end
								cancelarConteoFinal()
								table.insert(moveQueue, 1, sobrante)
								break
							end
						end
					end

					if tweenInterrupted then break end
				end
			end
			if anclada then
				hrp.Anchored = false
			end
			if esfera then destruirEsfera(esfera) end
			if rainbowClone then
				rainbowClone:Destroy()
			end
			if kameClone then
				kameClone:Destroy()
			end
			if corazonesModel then
				corazonesModel:Destroy()
			end
			if calaverasModel then
				calaverasModel:Destroy()
			end
			if sonidoDonacion then
				sonidoDonacion:Destroy()
			end
		end
	end
end

-- Funcion principal de movimiento
moverNiveles = function(cantidadOrTable: any)
	local cantidad
	local tablaCompleta = nil
	if type(cantidadOrTable) == "table" then
		tablaCompleta = cantidadOrTable
		cantidad = cantidadOrTable.cantidad
	else
		cantidad = cantidadOrTable
	end
	cantidad = cantidad :: number
	if Estado.isMoving then
		local newDirection = cantidad > 0 and 1 or -1
		local oldDirection = currentDirection

		if newDirection ~= oldDirection and math.abs(cantidad) > currentMovimientosRestantes then
			local ajustado = cantidad + (oldDirection * currentMovimientosRestantes)
			moveQueue = {}
			table.insert(moveQueue, ajustado)
			tweenInterrupted = true
			if currentTween then
				currentTween:Cancel()
				currentTween = nil
			end
			if Estado.nivelLabel then
				Estado.nivelLabel.Text = tostring(Estado.lastReachedIndex)
			end
		else
			if tablaCompleta then
				table.insert(moveQueue, tablaCompleta)
			else
				table.insert(moveQueue, cantidad)
			end
		end
		return
	end

	Estado.isMoving = true
	currentDirection = cantidad > 0 and 1 or -1
	currentMovimientosRestantes = math.abs(cantidad)
	if tablaCompleta then
		table.insert(moveQueue, tablaCompleta)
	else
		table.insert(moveQueue, cantidad)
	end

	local character = player.Character or player.CharacterAdded:Wait()
	local hrp = character:WaitForChild("HumanoidRootPart")
	local humanoid = character:WaitForChild("Humanoid")
	local parts = getPlatforms()

	humanoid.WalkSpeed = 0
	humanoid.JumpHeight = 6.5
	activarCamara(hrp)

	procesarCola(hrp, humanoid, parts)

	desactivarCamara()
	humanoid.WalkSpeed = 23
	humanoid.JumpHeight = 12
	Estado.isMoving = false
	-- Si quedaron movimientos en vuelo que ningun bucle alcanzo a absorber, se
	-- reencolan en vez de perderse. Pasa cuando la donacion llega justo entre
	-- dos etapas del movimiento y ningun bucle esta corriendo.
	if sumaEnVuelo > 0 then
		local direccion = currentDirection ~= 0 and currentDirection or 1
		local pendiente = sumaEnVuelo * direccion
		sumaEnVuelo = 0
		table.insert(Estado.colaEpica, {cantidad = pendiente, nombre = Estado.currentNombreDonante})
		warn(string.format("[VUELO] %d movimientos quedaron sin absorber: se reencolan", math.abs(pendiente)))
	end
	currentDirection = 0
	currentCantidadOriginal = 0
	currentMovimientosRestantes = 0
	Estado.currentNombreDonante = ""
	tramosEnVuelo = {}
	sumaEnVuelo = 0
	sumaDireccion = 0
	comboActual = 0
	-- Se acabo la tanda: las rachas de las chicas vuelven a cero y sus carteles
	-- bajan. Este reinicio estuvo fuera un rato porque antes cada +3 era un
	-- movimiento aparte y saltaba entre donacion y donacion, dejando la cuenta
	-- clavada en 1. Ahora que se acumulan, el fin del movimiento es el fin de la
	-- tanda de verdad, que es justo donde la racha tiene que cortarse.
	for cual, cuenta in comboChicas do
		if cuenta > 0 then
			comboChicas[cual] = 0
			Combo.ocultar(RANURA_CHICA[cual])
		end
	end
	Estado.esferaActual = nil
	choqueNombreRival = ""
	if #Estado.colaEpica > 0 then
		local siguiente = table.remove(Estado.colaEpica, 1)
		if siguiente == "win" then
			task.spawn(function() donacionWinEpica("") end)
		elseif siguiente == "quitar" then
			task.spawn(function() donacionQuitarWin("") end)
		elseif siguiente == "dio" then
			task.spawn(donacionDioEpica)
		elseif siguiente == "cheemgod" then
			task.spawn(function() donacionCheemGod("", 4) end)
		elseif siguiente == "cheemgod10" then
			task.spawn(function() donacionCheemGod("", 10) end)
		elseif siguiente == "cheemgod30" then
			task.spawn(function() donacionCheemGod("", 30) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "cheemgod" then
			task.spawn(function() donacionCheemGod(siguiente.nombre, 4) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "cheemgod10" then
			task.spawn(function() donacionCheemGod(siguiente.nombre, 10) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "cheemgod30" then
			task.spawn(function() donacionCheemGod(siguiente.nombre, 30) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "win" then
			task.spawn(function() donacionWinEpica(siguiente.nombre) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "quitar" then
			task.spawn(function() donacionQuitarWin(siguiente.nombre, 1) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "quitar4" then
			task.spawn(function() donacionGatoBotas(siguiente.nombre, 4) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "quitar10" then
			task.spawn(function() donacionGatoBotas(siguiente.nombre, 10) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "quitar30" then
			task.spawn(function() donacionGatoBotas(siguiente.nombre, 30) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "ruleta" then
			task.spawn(function() ejecutarRuleta(siguiente.nombre) end)
		elseif type(siguiente) == "table" and siguiente.cantidad then
			Estado.currentNombreDonante = siguiente.nombre or ""
			task.spawn(function() moverNiveles(siguiente.cantidad) end)
		elseif type(siguiente) == "number" then
			task.spawn(function() moverNiveles(siguiente) end)
		end
	end
end

-- CONTADOR DE NIVEL SOBRE LA CABEZA
local function crearContador()
	local character = player.Character or player.CharacterAdded:Wait()
	local head = character:WaitForChild("Head")

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "NivelGui"
	billboard.Size = UDim2.new(0, 100, 0, 50)
	billboard.StudsOffset = Vector3.new(0, 2, 0)
	billboard.AlwaysOnTop = true
	billboard.Parent = head

	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, 0, 1, 0)
	label.BackgroundTransparency = 1
	label.TextColor3 = Color3.fromRGB(255, 255, 255)
	label.TextStrokeTransparency = 0
	label.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	label.TextScaled = true
	label.Font = Enum.Font.GothamBold
	label.Text = "1"
	label.Parent = billboard

	return label
end

Estado.nivelLabel = crearContador()

-- CONTADOR DE WINS EN PANTALLA
local function crearContadorWins()
	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "WinsGui"
	screenGui.ResetOnSpawn = false
	screenGui.Parent = player.PlayerGui

	local frame = Instance.new("Frame")
	frame.Size = UDim2.new(0, 200, 0, 50)
	frame.Position = UDim2.new(0.5, -100, 0, -5)
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	frame.Parent = screenGui

	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, 0, 1, 0)
	label.BackgroundTransparency = 1
	label.TextColor3 = Color3.fromRGB(255, 215, 0)
	label.TextStrokeTransparency = 0
	label.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	label.TextScaled = true
	label.Font = Enum.Font.GothamBold
	label.Text = "Wins: 0 / 10"
	label.Parent = frame

	local dragging = false
	local dragOffset = Vector2.new(0, 0)

	frame.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			local mousePos = input.Position
			local framePos = frame.AbsolutePosition
			dragOffset = Vector2.new(mousePos.X - framePos.X, mousePos.Y - framePos.Y)
		end
	end)

	frame.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end)

	UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local mousePos = input.Position
			frame.Position = UDim2.new(0, mousePos.X - dragOffset.X, 0, mousePos.Y - dragOffset.Y)
		end
	end)

	return label
end

Estado.winsLabel = crearContadorWins()

-- CONTADOR DE CUENTA REGRESIVA
local function crearConteoFinal()
	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "ConteoGui"
	screenGui.ResetOnSpawn = false
	screenGui.Parent = player.PlayerGui

	local frame = Instance.new("Frame")
	frame.Size = UDim2.new(0, 200, 0, 80)
	frame.Position = UDim2.new(0.5, -100, 0, 55)
	frame.BackgroundTransparency = 0.5
	frame.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	frame.BorderSizePixel = 0
	frame.Visible = false
	frame.Parent = screenGui

	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, 0, 1, 0)
	label.BackgroundTransparency = 1
	label.TextColor3 = Color3.fromRGB(255, 50, 50)
	label.TextStrokeTransparency = 0
	label.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	label.TextScaled = true
	label.Font = Enum.Font.GothamBold
	label.Text = "10"
	label.Parent = frame

	return frame, label
end

Estado.conteoFrame, Estado.conteoLabel = crearConteoFinal()
local function crearKickCountdown()
	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "KickCountdownGui"
	screenGui.ResetOnSpawn = false
	screenGui.Parent = player.PlayerGui

	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(0, 300, 0, 150)
	label.Position = UDim2.new(0.5, -150, 0.5, -75)
	label.BackgroundTransparency = 1
	label.TextColor3 = Color3.fromRGB(255, 50, 50)
	label.TextStrokeTransparency = 0
	label.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	label.TextScaled = true
	label.Font = Enum.Font.GothamBold
	label.Text = "30"
	label.Visible = false
	label.Parent = screenGui

	Estado.kickCountdownFrame = screenGui
	Estado.kickCountdownLabel = label
end
crearKickCountdown()
local function iniciarKickCountdown()
	if Estado.kickCountdownActivo then return end
	Estado.kickCountdownActivo = true
	Estado.kickCountdownValor = 30
	if Estado.kickCountdownLabel then
		Estado.kickCountdownLabel.Text = "30"
		Estado.kickCountdownLabel.Visible = true
	end

	task.spawn(function()
		while Estado.kickCountdownActivo and Estado.kickCountdownValor > 0 do
			if Estado.kickCountdownLabel then
				Estado.kickCountdownLabel.Text = tostring(Estado.kickCountdownValor)
			end
			task.wait(1)
			Estado.kickCountdownValor = Estado.kickCountdownValor - 1
		end

		if Estado.kickCountdownActivo then
			if Estado.kickCountdownLabel then
				Estado.kickCountdownLabel.Text = "0"
			end
			task.wait(0.5)
			player:Kick("Se acabo el tiempo! Ganaste todas las wins!")
		end
	end)
end

local function cancelarKickCountdown()
	if not Estado.kickCountdownActivo then return end
	Estado.kickCountdownActivo = false
	Estado.kickCountdownValor = 30
	if Estado.kickCountdownLabel then
		Estado.kickCountdownLabel.Visible = false
		Estado.kickCountdownLabel.Text = "30"
	end
end

verificarKickCountdown = function()
	if Estado.winsActuales >= Estado.winsMaximas then
		iniciarKickCountdown()
	else
		cancelarKickCountdown()
	end
end
-- Descuenta wins inmediatamente al llegar la donacion (antes de animacion)
-- Cancela kickCountdown si las wins bajaron del limite
descontarWinsInmediato = function(cantidad)
	Estado.winsActuales = Estado.winsActuales - cantidad
	if Estado.winsLabel then
		Estado.winsLabel.Text = "Wins: " .. Estado.winsActuales .. " / " .. Estado.winsMaximas
	end
	verificarKickCountdown()
end

-- Medidas de la barra de choque. Estaba en 600x60 en medio de la pantalla y se
-- veia enorme; ahora va sobre la cabeza de Mai y mucho mas chica.
local ANCHO_BARRA = 260
local ALTO_BARRA = 26
local ALTURA_BARRA_STUDS = 4

-- TUG OF WAR GUI: barra sobre la cabeza de Mai con labels Dog Power y Cat Power
crearTugOfWarGui = function()
	-- La barra va sobre la cabeza de Mai, no en medio de la pantalla. Si todavia
	-- no hay personaje, no se puede colgar: se rehace al empezar la pelea.
	local personaje = player.Character
	local cabeza = personaje and (personaje:FindFirstChild("Head") or personaje:FindFirstChild("HumanoidRootPart"))
	if not cabeza then
		tugFrame = nil
		tugBarraFill = nil
		tugDogLabel = nil
		tugCatLabel = nil
		return
	end
	local anterior = cabeza:FindFirstChild("TugOfWarGui")
	if anterior then anterior:Destroy() end
	local screenGui = Instance.new("BillboardGui")
	screenGui.Name = "TugOfWarGui"
	screenGui.Size = UDim2.fromOffset(ANCHO_BARRA, ALTO_BARRA)
	screenGui.StudsOffset = Vector3.new(0, ALTURA_BARRA_STUDS, 0)
	screenGui.AlwaysOnTop = true
	screenGui.MaxDistance = 250
	screenGui.Parent = cabeza
	local frame = Instance.new("Frame")
	frame.Name = "TugFrame"
	frame.Size = UDim2.fromScale(1, 1)
	frame.Position = UDim2.fromScale(0, 0)
	frame.BackgroundColor3 = Color3.fromRGB(220, 60, 60)
	frame.BorderSizePixel = 0
	frame.Visible = false
	frame.Parent = screenGui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, math.floor(ALTO_BARRA / 2))
	corner.Parent = frame
	local barraFill = Instance.new("Frame")
	barraFill.Name = "BarraFill"
	barraFill.Size = UDim2.new(0.5, 0, 1, 0)
	barraFill.Position = UDim2.new(0, 0, 0, 0)
	barraFill.BackgroundColor3 = Color3.fromRGB(60, 200, 80)
	barraFill.BorderSizePixel = 0
	barraFill.Parent = frame
	local cornerFill = Instance.new("UICorner")
	cornerFill.CornerRadius = UDim.new(0, math.floor(ALTO_BARRA / 2))
	cornerFill.Parent = barraFill
	local dogLabel = Instance.new("TextLabel")
	dogLabel.Name = "DogLabel"
	dogLabel.Size = UDim2.new(0.5, 0, 1, 0)
	dogLabel.Position = UDim2.new(0, 0, 0, 0)
	dogLabel.BackgroundTransparency = 1
	dogLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	dogLabel.TextStrokeTransparency = 0
	dogLabel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	dogLabel.TextScaled = true
	dogLabel.Font = Enum.Font.GothamBold
	dogLabel.Text = "Dog Power: 0"
	dogLabel.ZIndex = 2
	dogLabel.Parent = frame
	local catLabel = Instance.new("TextLabel")
	catLabel.Name = "CatLabel"
	catLabel.Size = UDim2.new(0.5, 0, 1, 0)
	catLabel.Position = UDim2.new(0.5, 0, 0, 0)
	catLabel.BackgroundTransparency = 1
	catLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	catLabel.TextStrokeTransparency = 0
	catLabel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	catLabel.TextScaled = true
	catLabel.Font = Enum.Font.GothamBold
	catLabel.Text = "Cat Power: 0"
	catLabel.ZIndex = 2
	catLabel.Parent = frame
	tugFrame = frame
	tugBarraFill = barraFill
	tugDogLabel = dogLabel
	tugCatLabel = catLabel
end
crearTugOfWarGui()
-- CONTADOR WIN MENOS (arriba del spawn)
local function crearContadorWinMenos()
	local spawnPoint = workspace:WaitForChild("SpawnPoint", 10)
	if not spawnPoint then return end

	local anterior = spawnPoint:FindFirstChild("ContadorWinMenosGui")
	if anterior then
		anterior:Destroy()
	end

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "ContadorWinMenosGui"
	billboard.Size = UDim2.new(0, 300, 0, 120)
	billboard.StudsOffset = Vector3.new(0, 12, 0)
	billboard.AlwaysOnTop = true
	billboard.Parent = spawnPoint

	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, 0, 1, 0)
	label.BackgroundTransparency = 1
	label.TextColor3 = Color3.fromRGB(255, 80, 80)
	label.TextStrokeTransparency = 0
	label.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	label.TextScaled = true
	label.Font = Enum.Font.GothamBold
	label.Text = tostring(Estado.contadorWinMenos)
	label.Visible = false
	label.Parent = billboard

	Estado.contadorWinMenosLabel = label
end
crearContadorWinMenos()
player.CharacterAdded:Connect(function()
	task.wait(1.5)
	Estado.nivelLabel = crearContador()
	Estado.lastSafePlatform = nil
	Estado.lastReachedIndex = 1
	actualizarCielo(1)
	cancelarConteoFinal()
	Estado.winCooldown = false
	resetearColores()
	crearContadorWinMenos()
	crearTugOfWarGui()
	local character = player.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart")
	local spawnLocation = workspace:FindFirstChild("SpawnPoint")
	if hrp and spawnLocation then
		hrp.CFrame = CFrame.new(spawnLocation.Position + Vector3.new(0, 3, 0))
	end
end)

-- SISTEMA ANTI-CAIDA + CONTADOR
RunService.Heartbeat:Connect(function()
	local character = player.Character
	if not character then return end
	local hrp = character:FindFirstChild("HumanoidRootPart")
	if not hrp then return end

	if not Estado.isMoving and not Estado.winCooldown and not Estado.enConteoFinal and not Estado.enWinPlatform then
		local rayParams = RaycastParams.new()
		rayParams.FilterDescendantsInstances = {character}
		rayParams.FilterType = Enum.RaycastFilterType.Exclude
		local rayResult = workspace:Raycast(hrp.Position, Vector3.new(0, -10, 0), rayParams)
		if rayResult and rayResult.Instance then
			local hitPart = rayResult.Instance

			if hitPart.Name == "WinPlatform" then
				if Estado.nivelLabel then
					Estado.nivelLabel.Text = "500"
				end
				colorearHasta(#getPlatforms())
				iniciarConteoFinal()
			else
				local num = tonumber(hitPart.Name:match("%d+"))
				if num then
					Estado.lastReachedIndex = num
					Estado.lastSafePlatform = hitPart
					actualizarCielo(num)
					if Estado.nivelLabel then
						Estado.nivelLabel.Text = tostring(num)
					end
					cancelarConteoFinal()

					if num > highestColoredIndex then
						colorearHasta(num)
					end
					if num ~= Estado.lastNotaPlayed then
						tocarNota(num)
						Estado.lastNotaPlayed = num
					end
				end
			end
		end
	else
		if Estado.nivelLabel then
			Estado.nivelLabel.Text = tostring(Estado.lastReachedIndex)
		end
	end

	if not Estado.enWinPlatform and Estado.lastSafePlatform and hrp.Position.Y < Estado.lastSafePlatform.Position.Y - 15 then
		hrp.CFrame = CFrame.new(Estado.lastSafePlatform.Position + Vector3.new(0, 4, 0))
		cancelarConteoFinal()
	end
	if Estado.enWinPlatform and not Estado.isMoving then
		local winPlat = workspace:FindFirstChild("WinPlatform")
		if winPlat and hrp.Position.Y < winPlat.Position.Y - 15 then
			hrp.CFrame = CFrame.new(winPlat.Position + Vector3.new(0, 4, 0))
		end
	end
end)

-- MENU PRINCIPAL UNIFICADO
local function crearMenuPrincipal()
	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "MenuPrincipalGui"
	screenGui.ResetOnSpawn = false
	screenGui.Parent = player.PlayerGui
	do
		local guiNombre = Instance.new("ScreenGui")
		guiNombre.Name = "NombreDonanteGui"
		guiNombre.ResetOnSpawn = false
		guiNombre.Parent = player.PlayerGui

		local inputNombre = Instance.new("TextBox")
		inputNombre.Size = UDim2.new(0, 140, 0, 25)
		inputNombre.Position = UDim2.new(1, -150, 1, -35)
		inputNombre.BackgroundColor3 = Color3.fromRGB(40, 40, 40)
		inputNombre.BackgroundTransparency = 0.2
		inputNombre.TextColor3 = Color3.fromRGB(255, 255, 255)
		inputNombre.PlaceholderText = "Nombre donante..."
		inputNombre.PlaceholderColor3 = Color3.fromRGB(150, 150, 150)
		inputNombre.TextScaled = true
		inputNombre.Font = Enum.Font.GothamBold
		inputNombre.Text = ""
		inputNombre.BorderSizePixel = 0
		inputNombre.ClearTextOnFocus = true
		inputNombre.Parent = guiNombre

		inputNombre.FocusLost:Connect(function(enterPressed)
			if enterPressed then
				nombreDonante = inputNombre.Text
				inputNombre.Text = ""
			end
		end)
	end
	-- Boton para ocultar nombre en la ruleta
	do
		local ocultarBtn = Instance.new("TextButton")
		ocultarBtn.Size = UDim2.new(0, 140, 0, 25)
		ocultarBtn.Position = UDim2.new(1, -150, 1, -95)
		ocultarBtn.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
		ocultarBtn.BackgroundTransparency = 0.2
		ocultarBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
		ocultarBtn.TextScaled = true
		ocultarBtn.Font = Enum.Font.GothamBold
		ocultarBtn.Text = "Mostrar nombre"
		ocultarBtn.BorderSizePixel = 0
		ocultarBtn.Parent = screenGui

		ocultarBtn.MouseButton1Click:Connect(function()
			Estado.ocultarNombreRuleta = not Estado.ocultarNombreRuleta
			if Estado.ocultarNombreRuleta then
				ocultarBtn.Text = "Solo 'Gracias'"
				ocultarBtn.BackgroundColor3 = Color3.fromRGB(150, 100, 0)
			else
				ocultarBtn.Text = "Mostrar nombre"
				ocultarBtn.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
			end
		end)
	end
	do
		local limpiarBtn = Instance.new("TextButton")
		limpiarBtn.Size = UDim2.new(0, 140, 0, 25)
		limpiarBtn.Position = UDim2.new(1, -150, 1, -65)
		limpiarBtn.BackgroundColor3 = Color3.fromRGB(150, 50, 0)
		limpiarBtn.BackgroundTransparency = 0.2
		limpiarBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
		limpiarBtn.TextScaled = true
		limpiarBtn.Font = Enum.Font.GothamBold
		limpiarBtn.Text = "Limpiar Cola"
		limpiarBtn.BorderSizePixel = 0
		limpiarBtn.Parent = screenGui

		limpiarBtn.MouseButton1Click:Connect(function()
			Estado.colaEpica = {}
			moveQueue = {}
			Estado.colaDonacion3 = {}
			Estado.colaDonacion4 = {}
			Estado.colaDonacion8 = {}
			Estado.colaDonacion9 = {}
			Estado.colaNombresWin = {}
			Estado.colaNombresQuitar = {}
			Estado.colaNombresCheemGod = {}
			Estado.colaNombresCheemGod10 = {}
			Estado.colaNombresCheemGod30 = {}
			Estado.currentNombreDonante = ""
			limpiarBtn.Text = "Limpiado!"
			limpiarBtn.BackgroundColor3 = Color3.fromRGB(0, 150, 0)
			task.delay(1, function()
				limpiarBtn.Text = "Limpiar Cola"
				limpiarBtn.BackgroundColor3 = Color3.fromRGB(150, 50, 0)
			end)
		end)
	end
	local velocidadNivel = 1
	local velocidades = {
		[1] = 23,
		[2] = 30,
		[3] = 38,
		[4] = 46,
		[5] = 55,
	}
	local alturasSalto = {
		[1] = 12,
		[2] = 11,
		[3] = 9.5,
		[4] = 8,
		[5] = 7,
	}
	local autoSaltoActivo = false
	local subMenuActivo = nil
	esperandoTecla = nil
	teclasPanelGui = nil

	local function getNombreTecla(keyCode)
		local nombre = keyCode.Name
		if nombre == "One" then return "1"
		elseif nombre == "Two" then return "2"
		elseif nombre == "Three" then return "3"
		elseif nombre == "Four" then return "4"
		elseif nombre == "Five" then return "5"
		elseif nombre == "Six" then return "6"
		elseif nombre == "Seven" then return "7"
		elseif nombre == "Eight" then return "8"
		elseif nombre == "Nine" then return "9"
		elseif nombre == "Zero" then return "0"
		else return nombre end
	end

	local function buscarKeybind(accion)
		for _, kb in ipairs(keybinds) do
			if kb.accion == accion then return kb end
		end
		return nil
	end

	abrirPanelTeclas = function()
		if teclasPanelGui then teclasPanelGui:Destroy() end

		local gui = Instance.new("ScreenGui")
		gui.Name = "TeclasPanelGui"
		gui.ResetOnSpawn = false
		gui.DisplayOrder = 50
		gui.Parent = player.PlayerGui
		teclasPanelGui = gui

		local fondo = Instance.new("Frame")
		fondo.Size = UDim2.new(0, 420, 0, 520)
		fondo.Position = UDim2.new(0.5, -210, 0.5, -260)
		fondo.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
		fondo.BackgroundTransparency = 0.05
		fondo.BorderSizePixel = 0
		fondo.Parent = gui

		local titulo = Instance.new("TextLabel")
		titulo.Size = UDim2.new(1, -40, 0, 30)
		titulo.Position = UDim2.new(0, 10, 0, 5)
		titulo.BackgroundTransparency = 1
		titulo.TextColor3 = Color3.fromRGB(255, 215, 0)
		titulo.TextScaled = true
		titulo.Font = Enum.Font.GothamBold
		titulo.Text = "Configurar Teclas"
		titulo.TextXAlignment = Enum.TextXAlignment.Left
		titulo.Parent = fondo

		local btnX = Instance.new("TextButton")
		btnX.Size = UDim2.new(0, 30, 0, 30)
		btnX.Position = UDim2.new(1, -35, 0, 5)
		btnX.BackgroundColor3 = Color3.fromRGB(150, 0, 0)
		btnX.TextColor3 = Color3.fromRGB(255, 255, 255)
		btnX.TextScaled = true
		btnX.Font = Enum.Font.GothamBold
		btnX.Text = "X"
		btnX.BorderSizePixel = 0
		btnX.Parent = fondo

		btnX.MouseButton1Click:Connect(function()
			esperandoTecla = nil
			gui:Destroy()
			teclasPanelGui = nil
		end)

		local scroll = Instance.new("ScrollingFrame")
		scroll.Size = UDim2.new(1, -20, 1, -45)
		scroll.Position = UDim2.new(0, 10, 0, 40)
		scroll.BackgroundTransparency = 1
		scroll.BorderSizePixel = 0
		scroll.ScrollBarThickness = 6
		scroll.CanvasSize = UDim2.new(0, 0, 0, #keybinds * 35)
		scroll.Parent = fondo

		for idx, kb in ipairs(keybinds) do
			local fila = Instance.new("Frame")
			fila.Size = UDim2.new(1, 0, 0, 30)
			fila.Position = UDim2.new(0, 0, 0, (idx - 1) * 35)
			fila.BackgroundColor3 = idx % 2 == 0 and Color3.fromRGB(40, 40, 40) or Color3.fromRGB(50, 50, 50)
			fila.BackgroundTransparency = 0.3
			fila.BorderSizePixel = 0
			fila.Parent = scroll

			local nombreLabel = Instance.new("TextLabel")
			nombreLabel.Size = UDim2.new(0, 250, 1, 0)
			nombreLabel.Position = UDim2.new(0, 5, 0, 0)
			nombreLabel.BackgroundTransparency = 1
			nombreLabel.TextColor3 = Color3.fromRGB(220, 220, 220)
			nombreLabel.TextScaled = true
			nombreLabel.Font = Enum.Font.Gotham
			nombreLabel.Text = kb.nombre
			nombreLabel.TextXAlignment = Enum.TextXAlignment.Left
			nombreLabel.Parent = fila

			local teclaBtn = Instance.new("TextButton")
			teclaBtn.Size = UDim2.new(0, 80, 0, 24)
			teclaBtn.Position = UDim2.new(1, -90, 0.5, -12)
			teclaBtn.BackgroundColor3 = Color3.fromRGB(70, 70, 70)
			teclaBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
			teclaBtn.TextScaled = true
			teclaBtn.Font = Enum.Font.GothamBold
			teclaBtn.Text = getNombreTecla(kb.tecla)
			teclaBtn.BorderSizePixel = 1
			teclaBtn.BorderColor3 = Color3.fromRGB(100, 100, 100)
			teclaBtn.Parent = fila

			teclaBtn.MouseButton1Click:Connect(function()
				if esperandoTecla then
					esperandoTecla.boton.Text = getNombreTecla(esperandoTecla.kb.tecla)
					esperandoTecla.boton.BackgroundColor3 = Color3.fromRGB(70, 70, 70)
				end
				teclaBtn.Text = "..."
				teclaBtn.BackgroundColor3 = Color3.fromRGB(0, 100, 150)
				esperandoTecla = {kb = kb, boton = teclaBtn}
			end)
		end
	end

	cerrarPanelTeclas = function()
		esperandoTecla = nil
		if teclasPanelGui then
			teclasPanelGui:Destroy()
			teclasPanelGui = nil
		end
	end

	local botonMenu = Instance.new("TextButton")
	botonMenu.Name = "BotonMenu"
	botonMenu.Size = UDim2.new(0, 40, 0, 40)
	botonMenu.Position = UDim2.new(0, 10, 0.5, -20)
	botonMenu.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
	botonMenu.BackgroundTransparency = 0.3
	botonMenu.TextColor3 = Color3.fromRGB(255, 255, 255)
	botonMenu.TextScaled = true
	botonMenu.Font = Enum.Font.GothamBold
	botonMenu.Text = ">"
	botonMenu.BorderSizePixel = 0
	botonMenu.Parent = screenGui

	local panelIzq = Instance.new("Frame")
	panelIzq.Size = UDim2.new(0, 140, 0, 295)
	panelIzq.Position = UDim2.new(0, 10, 0.5, -50)
	panelIzq.BackgroundColor3 = Color3.fromRGB(25, 25, 25)
	panelIzq.BackgroundTransparency = 0.15
	panelIzq.BorderSizePixel = 0
	panelIzq.Visible = false
	panelIzq.Parent = screenGui

	local btnTP = Instance.new("TextButton")
	btnTP.Size = UDim2.new(1, 0, 0, 30)
	btnTP.Position = UDim2.new(0, 0, 0, 0)
	btnTP.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
	btnTP.TextColor3 = Color3.fromRGB(255, 215, 0)
	btnTP.TextScaled = true
	btnTP.Font = Enum.Font.GothamBold
	btnTP.Text = "Teletransporte"
	btnTP.BorderSizePixel = 0
	btnTP.Parent = panelIzq

	local btnVel = Instance.new("TextButton")
	btnVel.Size = UDim2.new(1, 0, 0, 30)
	btnVel.Position = UDim2.new(0, 0, 0, 33)
	btnVel.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
	btnVel.TextColor3 = Color3.fromRGB(255, 215, 0)
	btnVel.TextScaled = true
	btnVel.Font = Enum.Font.GothamBold
	btnVel.Text = "Velocidad"
	btnVel.BorderSizePixel = 0
	btnVel.Parent = panelIzq

	local btnSalto = Instance.new("TextButton")
	btnSalto.Size = UDim2.new(1, 0, 0, 30)
	btnSalto.Position = UDim2.new(0, 0, 0, 66)
	btnSalto.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
	btnSalto.TextColor3 = Color3.fromRGB(255, 215, 0)
	btnSalto.TextScaled = true
	btnSalto.Font = Enum.Font.GothamBold
	btnSalto.Text = "Auto Salto"
	btnSalto.BorderSizePixel = 0
	btnSalto.Parent = panelIzq

	local btnWins = Instance.new("TextButton")
	btnWins.Size = UDim2.new(1, 0, 0, 30)
	btnWins.Position = UDim2.new(0, 0, 0, 99)
	btnWins.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
	btnWins.TextColor3 = Color3.fromRGB(255, 215, 0)
	btnWins.TextScaled = true
	btnWins.Font = Enum.Font.GothamBold
	btnWins.Text = "Wins"
	btnWins.BorderSizePixel = 0
	btnWins.Parent = panelIzq

	local btnSonido = Instance.new("TextButton")
	btnSonido.Size = UDim2.new(1, 0, 0, 30)
	btnSonido.Position = UDim2.new(0, 0, 0, 132)
	btnSonido.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
	btnSonido.TextColor3 = Color3.fromRGB(255, 215, 0)
	btnSonido.TextScaled = true
	btnSonido.Font = Enum.Font.GothamBold
	btnSonido.Text = "Sonido"
	btnSonido.BorderSizePixel = 0
	btnSonido.Parent = panelIzq

	local btnFOV = Instance.new("TextButton")
	btnFOV.Size = UDim2.new(1, 0, 0, 30)
	btnFOV.Position = UDim2.new(0, 0, 0, 165)
	btnFOV.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
	btnFOV.TextColor3 = Color3.fromRGB(255, 215, 0)
	btnFOV.TextScaled = true
	btnFOV.Font = Enum.Font.GothamBold
	btnFOV.Text = "FOV"
	btnFOV.BorderSizePixel = 0
	btnFOV.Parent = panelIzq

	local btnTeclas = Instance.new("TextButton")
	btnTeclas.Size = UDim2.new(1, 0, 0, 30)
	btnTeclas.Position = UDim2.new(0, 0, 0, 198)
	local btnPlatImg = Instance.new("TextButton")
	btnPlatImg.Size = UDim2.new(1, 0, 0, 30)
	btnPlatImg.Position = UDim2.new(0, 0, 0, 231)
	btnPlatImg.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
	btnPlatImg.TextColor3 = Color3.fromRGB(255, 215, 0)
	btnPlatImg.TextScaled = true
	btnPlatImg.Font = Enum.Font.GothamBold
	btnPlatImg.Text = "Plat Imagen"
	btnPlatImg.BorderSizePixel = 0
	btnPlatImg.Parent = panelIzq
	btnTeclas.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
	btnTeclas.TextColor3 = Color3.fromRGB(255, 215, 0)
	btnTeclas.TextScaled = true
	btnTeclas.Font = Enum.Font.GothamBold
	btnTeclas.Text = "Teclas"
	btnTeclas.BorderSizePixel = 0
	btnTeclas.Parent = panelIzq
	-- SUB MENU TELETRANSPORTE
	local subTP = Instance.new("Frame")
	subTP.Size = UDim2.new(0, 250, 0, 90)
	subTP.Position = UDim2.new(0, 155, 0.5, -50)
	subTP.BackgroundColor3 = Color3.fromRGB(35, 35, 35)
	subTP.BackgroundTransparency = 0.15
	subTP.BorderSizePixel = 0
	subTP.Visible = false
	subTP.Parent = screenGui

	local actualLabel = Instance.new("TextLabel")
	actualLabel.Size = UDim2.new(1, 0, 0, 20)
	actualLabel.Position = UDim2.new(0, 0, 0, 5)
	actualLabel.BackgroundTransparency = 1
	actualLabel.TextColor3 = Color3.fromRGB(200, 200, 200)
	actualLabel.TextScaled = true
	actualLabel.Font = Enum.Font.Gotham
	actualLabel.Text = "Actual: 1"
	actualLabel.Parent = subTP

	local tpMenosBtn = Instance.new("TextButton")
	tpMenosBtn.Size = UDim2.new(0, 30, 0, 30)
	tpMenosBtn.Position = UDim2.new(0, 5, 0, 30)
	tpMenosBtn.BackgroundColor3 = Color3.fromRGB(150, 0, 0)
	tpMenosBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	tpMenosBtn.TextScaled = true
	tpMenosBtn.Font = Enum.Font.GothamBold
	tpMenosBtn.Text = "-"
	tpMenosBtn.BorderSizePixel = 0
	tpMenosBtn.Parent = subTP

	local inputBox = Instance.new("TextBox")
	inputBox.Size = UDim2.new(0, 60, 0, 30)
	inputBox.Position = UDim2.new(0, 40, 0, 30)
	inputBox.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
	inputBox.TextColor3 = Color3.fromRGB(255, 255, 255)
	inputBox.PlaceholderText = "N..."
	inputBox.PlaceholderColor3 = Color3.fromRGB(150, 150, 150)
	inputBox.TextScaled = true
	inputBox.Font = Enum.Font.Gotham
	inputBox.Text = ""
	inputBox.BorderSizePixel = 0
	inputBox.ClearTextOnFocus = true
	inputBox.Parent = subTP

	local tpMasBtn = Instance.new("TextButton")
	tpMasBtn.Size = UDim2.new(0, 30, 0, 30)
	tpMasBtn.Position = UDim2.new(0, 105, 0, 30)
	tpMasBtn.BackgroundColor3 = Color3.fromRGB(0, 150, 0)
	tpMasBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	tpMasBtn.TextScaled = true
	tpMasBtn.Font = Enum.Font.GothamBold
	tpMasBtn.Text = "+"
	tpMasBtn.BorderSizePixel = 0
	tpMasBtn.Parent = subTP

	local botonIr = Instance.new("TextButton")
	botonIr.Size = UDim2.new(0, 40, 0, 30)
	botonIr.Position = UDim2.new(0, 140, 0, 30)
	botonIr.BackgroundColor3 = Color3.fromRGB(0, 100, 150)
	botonIr.TextColor3 = Color3.fromRGB(255, 255, 255)
	botonIr.TextScaled = true
	botonIr.Font = Enum.Font.GothamBold
	botonIr.Text = "Ir"
	botonIr.BorderSizePixel = 0
	botonIr.Parent = subTP

	-- SUB MENU FOV
	local subFOV = Instance.new("Frame")
	subFOV.Size = UDim2.new(0, 180, 0, 45)
	subFOV.Position = UDim2.new(0, 155, 0.5, 49)
	subFOV.BackgroundColor3 = Color3.fromRGB(35, 35, 35)
	subFOV.BackgroundTransparency = 0.15
	subFOV.BorderSizePixel = 0
	subFOV.Visible = false
	subFOV.Parent = screenGui

	local fovMenos = Instance.new("TextButton")
	fovMenos.Size = UDim2.new(0, 35, 0, 30)
	fovMenos.Position = UDim2.new(0, 10, 0.5, -15)
	fovMenos.BackgroundColor3 = Color3.fromRGB(150, 0, 0)
	fovMenos.TextColor3 = Color3.fromRGB(255, 255, 255)
	fovMenos.TextScaled = true
	fovMenos.Font = Enum.Font.GothamBold
	fovMenos.Text = "-"
	fovMenos.BorderSizePixel = 0
	fovMenos.Parent = subFOV

	local fovLabel = Instance.new("TextLabel")
	fovLabel.Size = UDim2.new(0, 80, 0, 30)
	fovLabel.Position = UDim2.new(0, 50, 0.5, -15)
	fovLabel.BackgroundTransparency = 1
	fovLabel.TextColor3 = Color3.fromRGB(255, 215, 0)
	fovLabel.TextScaled = true
	fovLabel.Font = Enum.Font.GothamBold
	fovLabel.Text = "FOV: 70"
	fovLabel.Parent = subFOV

	local fovMas = Instance.new("TextButton")
	fovMas.Size = UDim2.new(0, 35, 0, 30)
	fovMas.Position = UDim2.new(0, 135, 0.5, -15)
	fovMas.BackgroundColor3 = Color3.fromRGB(0, 150, 0)
	fovMas.TextColor3 = Color3.fromRGB(255, 255, 255)
	fovMas.TextScaled = true
	fovMas.Font = Enum.Font.GothamBold
	fovMas.Text = "+"
	fovMas.BorderSizePixel = 0
	fovMas.Parent = subFOV

	-- SUB MENU PLATAFORMA IMAGEN
	local subPlatImg = Instance.new("Frame")
	subPlatImg.Size = UDim2.new(0, 250, 0, 120)
	subPlatImg.Position = UDim2.new(0, 155, 0.5, 50)
	subPlatImg.BackgroundColor3 = Color3.fromRGB(35, 35, 35)
	subPlatImg.BackgroundTransparency = 0.15
	subPlatImg.BorderSizePixel = 0
	subPlatImg.Visible = false
	subPlatImg.Parent = screenGui

	local platLabel = Instance.new("TextLabel")
	platLabel.Size = UDim2.new(0, 80, 0, 25)
	platLabel.Position = UDim2.new(0, 5, 0, 5)
	platLabel.BackgroundTransparency = 1
	platLabel.TextColor3 = Color3.fromRGB(200, 200, 200)
	platLabel.TextScaled = true
	platLabel.Font = Enum.Font.Gotham
	platLabel.Text = "Plataforma:"
	platLabel.TextXAlignment = Enum.TextXAlignment.Left
	platLabel.Parent = subPlatImg

	local platInput = Instance.new("TextBox")
	platInput.Size = UDim2.new(0, 60, 0, 25)
	platInput.Position = UDim2.new(0, 90, 0, 5)
	platInput.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
	platInput.TextColor3 = Color3.fromRGB(255, 255, 255)
	platInput.PlaceholderText = "1-500 (500=Win)"
	platInput.PlaceholderColor3 = Color3.fromRGB(150, 150, 150)
	platInput.TextScaled = true
	platInput.Font = Enum.Font.Gotham
	platInput.Text = ""
	platInput.BorderSizePixel = 0
	platInput.ClearTextOnFocus = true
	platInput.Parent = subPlatImg

	local imgLabel = Instance.new("TextLabel")
	imgLabel.Size = UDim2.new(0, 80, 0, 25)
	imgLabel.Position = UDim2.new(0, 5, 0, 38)
	imgLabel.BackgroundTransparency = 1
	imgLabel.TextColor3 = Color3.fromRGB(200, 200, 200)
	imgLabel.TextScaled = true
	imgLabel.Font = Enum.Font.Gotham
	imgLabel.Text = "ID Imagen:"
	imgLabel.TextXAlignment = Enum.TextXAlignment.Left
	imgLabel.Parent = subPlatImg

	local imgInput = Instance.new("TextBox")
	imgInput.Size = UDim2.new(0, 145, 0, 25)
	imgInput.Position = UDim2.new(0, 90, 0, 38)
	imgInput.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
	imgInput.TextColor3 = Color3.fromRGB(255, 255, 255)
	imgInput.PlaceholderText = "rbxassetid://..."
	imgInput.PlaceholderColor3 = Color3.fromRGB(150, 150, 150)
	imgInput.TextScaled = true
	imgInput.Font = Enum.Font.Gotham
	imgInput.Text = ""
	imgInput.BorderSizePixel = 0
	imgInput.ClearTextOnFocus = true
	imgInput.Parent = subPlatImg

	local aplicarImgBtn = Instance.new("TextButton")
	aplicarImgBtn.Size = UDim2.new(0, 110, 0, 25)
	aplicarImgBtn.Position = UDim2.new(0, 5, 0, 71)
	aplicarImgBtn.BackgroundColor3 = Color3.fromRGB(0, 150, 0)
	aplicarImgBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	aplicarImgBtn.TextScaled = true
	aplicarImgBtn.Font = Enum.Font.GothamBold
	aplicarImgBtn.Text = "Aplicar"
	aplicarImgBtn.BorderSizePixel = 0
	aplicarImgBtn.Parent = subPlatImg

	local quitarImgBtn = Instance.new("TextButton")
	quitarImgBtn.Size = UDim2.new(0, 110, 0, 25)
	quitarImgBtn.Position = UDim2.new(0, 125, 0, 71)
	quitarImgBtn.BackgroundColor3 = Color3.fromRGB(150, 0, 0)
	quitarImgBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	quitarImgBtn.TextScaled = true
	quitarImgBtn.Font = Enum.Font.GothamBold
	quitarImgBtn.Text = "Quitar"
	quitarImgBtn.BorderSizePixel = 0
	quitarImgBtn.Parent = subPlatImg

	local imgStatusLabel = Instance.new("TextLabel")
	imgStatusLabel.Size = UDim2.new(1, -10, 0, 18)
	imgStatusLabel.Position = UDim2.new(0, 5, 0, 99)
	imgStatusLabel.BackgroundTransparency = 1
	imgStatusLabel.TextColor3 = Color3.fromRGB(150, 255, 150)
	imgStatusLabel.TextScaled = true
	imgStatusLabel.Font = Enum.Font.Gotham
	imgStatusLabel.Text = ""
	imgStatusLabel.TextXAlignment = Enum.TextXAlignment.Left
	imgStatusLabel.Parent = subPlatImg

	aplicarImgBtn.MouseButton1Click:Connect(function()
		local numPlat = tonumber(platInput.Text)
		local idImg = imgInput.Text
		if not numPlat or numPlat < 1 or numPlat > 500 then
			imgStatusLabel.Text = "Plataforma invalida"
			imgStatusLabel.TextColor3 = Color3.fromRGB(255, 100, 100)
			return
		end
		if not idImg or idImg == "" then
			imgStatusLabel.Text = "ID vacio"
			imgStatusLabel.TextColor3 = Color3.fromRGB(255, 100, 100)
			return
		end
		numPlat = math.floor(numPlat)
		if not idImg:match("rbxassetid://") then
			idImg = "rbxassetid://" .. idImg
		end
		local plat
		if numPlat == 500 then
			plat = workspace:FindFirstChild("WinPlatform")
		else
			local parts = getPlatforms()
			plat = parts[numPlat]
		end
		if plat then
			local decalVieja = plat:FindFirstChildWhichIsA("Decal")
			if decalVieja then decalVieja:Destroy() end
			local decal = Instance.new("Decal")
			decal.Texture = idImg
			decal.Face = Enum.NormalId.Top
			decal.Parent = plat
			imgStatusLabel.Text = "Imagen en plat " .. numPlat
			imgStatusLabel.TextColor3 = Color3.fromRGB(150, 255, 150)
		end
	end)

	quitarImgBtn.MouseButton1Click:Connect(function()
		local numPlat = tonumber(platInput.Text)
		if not numPlat or numPlat < 1 or numPlat > 500 then
			imgStatusLabel.Text = "Plataforma invalida"
			imgStatusLabel.TextColor3 = Color3.fromRGB(255, 100, 100)
			return
		end
		numPlat = math.floor(numPlat)
		local plat
		if numPlat == 500 then
			plat = workspace:FindFirstChild("WinPlatform")
		else
			local parts = getPlatforms()
			plat = parts[numPlat]
		end
		if plat then
			local decal = plat:FindFirstChildWhichIsA("Decal")
			if decal then
				decal:Destroy()
				imgStatusLabel.Text = "Imagen quitada de " .. numPlat
				imgStatusLabel.TextColor3 = Color3.fromRGB(255, 200, 100)
			else
				imgStatusLabel.Text = "No tenia imagen"
				imgStatusLabel.TextColor3 = Color3.fromRGB(255, 100, 100)
			end
		end
	end)

	-- SUB MENU SONIDO
	local subSonido = Instance.new("Frame")
	subSonido.Size = UDim2.new(0, 220, 0, 163)
	subSonido.Position = UDim2.new(0, 155, 0.5, 16)
	subSonido.BackgroundColor3 = Color3.fromRGB(35, 35, 35)
	subSonido.BackgroundTransparency = 0.15
	subSonido.BorderSizePixel = 0
	subSonido.Visible = false
	subSonido.Parent = screenGui

	local volDLabel = Instance.new("TextLabel")
	volDLabel.Size = UDim2.new(0, 80, 0, 25)
	volDLabel.Position = UDim2.new(0, 5, 0, 5)
	volDLabel.BackgroundTransparency = 1
	volDLabel.TextColor3 = Color3.fromRGB(200, 200, 200)
	volDLabel.TextScaled = true
	volDLabel.Font = Enum.Font.Gotham
	volDLabel.Text = "VolumenD:"
	volDLabel.Parent = subSonido

	local volDMenos = Instance.new("TextButton")
	volDMenos.Size = UDim2.new(0, 30, 0, 25)
	volDMenos.Position = UDim2.new(0, 90, 0, 5)
	volDMenos.BackgroundColor3 = Color3.fromRGB(150, 0, 0)
	volDMenos.TextColor3 = Color3.fromRGB(255, 255, 255)
	volDMenos.TextScaled = true
	volDMenos.Font = Enum.Font.GothamBold
	volDMenos.Text = "-"
	volDMenos.BorderSizePixel = 0
	volDMenos.Parent = subSonido

	local volDValor = Instance.new("TextLabel")
	volDValor.Size = UDim2.new(0, 50, 0, 25)
	volDValor.Position = UDim2.new(0, 125, 0, 5)
	volDValor.BackgroundTransparency = 1
	volDValor.TextColor3 = Color3.fromRGB(255, 215, 0)
	volDValor.TextScaled = true
	volDValor.Font = Enum.Font.GothamBold
	volDValor.Text = "100%"
	volDValor.Parent = subSonido

	local volDMas = Instance.new("TextButton")
	volDMas.Size = UDim2.new(0, 30, 0, 25)
	volDMas.Position = UDim2.new(0, 180, 0, 5)
	volDMas.BackgroundColor3 = Color3.fromRGB(0, 150, 0)
	volDMas.TextColor3 = Color3.fromRGB(255, 255, 255)
	volDMas.TextScaled = true
	volDMas.Font = Enum.Font.GothamBold
	volDMas.Text = "+"
	volDMas.BorderSizePixel = 0
	volDMas.Parent = subSonido

	local volLabel = Instance.new("TextLabel")
	volLabel.Size = UDim2.new(0, 60, 0, 25)
	volLabel.Position = UDim2.new(0, 5, 0, 38)
	volLabel.BackgroundTransparency = 1
	volLabel.TextColor3 = Color3.fromRGB(200, 200, 200)
	volLabel.TextScaled = true
	volLabel.Font = Enum.Font.Gotham
	volLabel.Text = "Volumen:"
	volLabel.Parent = subSonido

	local volMenos = Instance.new("TextButton")
	volMenos.Size = UDim2.new(0, 30, 0, 25)
	volMenos.Position = UDim2.new(0, 70, 0, 38)
	volMenos.BackgroundColor3 = Color3.fromRGB(150, 0, 0)
	volMenos.TextColor3 = Color3.fromRGB(255, 255, 255)
	volMenos.TextScaled = true
	volMenos.Font = Enum.Font.GothamBold
	volMenos.Text = "-"
	volMenos.BorderSizePixel = 0
	volMenos.Parent = subSonido

	local volValor = Instance.new("TextLabel")
	volValor.Size = UDim2.new(0, 50, 0, 25)
	volValor.Position = UDim2.new(0, 105, 0, 38)
	volValor.BackgroundTransparency = 1
	volValor.TextColor3 = Color3.fromRGB(255, 215, 0)
	volValor.TextScaled = true
	volValor.Font = Enum.Font.GothamBold
	volValor.Text = "50%"
	volValor.Parent = subSonido

	local volMas = Instance.new("TextButton")
	volMas.Size = UDim2.new(0, 30, 0, 25)
	volMas.Position = UDim2.new(0, 160, 0, 38)
	volMas.BackgroundColor3 = Color3.fromRGB(0, 150, 0)
	volMas.TextColor3 = Color3.fromRGB(255, 255, 255)
	volMas.TextScaled = true
	volMas.Font = Enum.Font.GothamBold
	volMas.Text = "+"
	volMas.BorderSizePixel = 0
	volMas.Parent = subSonido

	local idLabel = Instance.new("TextLabel")
	idLabel.Size = UDim2.new(0, 30, 0, 25)
	idLabel.Position = UDim2.new(0, 5, 0, 71)
	idLabel.BackgroundTransparency = 1
	idLabel.TextColor3 = Color3.fromRGB(200, 200, 200)
	idLabel.TextScaled = true
	idLabel.Font = Enum.Font.Gotham
	idLabel.Text = "ID:"
	idLabel.Parent = subSonido

	local idInput = Instance.new("TextBox")
	idInput.Size = UDim2.new(0, 130, 0, 25)
	idInput.Position = UDim2.new(0, 40, 0, 71)
	idInput.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
	idInput.TextColor3 = Color3.fromRGB(255, 255, 255)
	idInput.PlaceholderText = "rbxassetid://..."
	idInput.PlaceholderColor3 = Color3.fromRGB(150, 150, 150)
	idInput.TextScaled = true
	idInput.Font = Enum.Font.Gotham
	idInput.Text = "102282748227216"
	idInput.BorderSizePixel = 0
	idInput.ClearTextOnFocus = true
	idInput.Parent = subSonido

	local idOkBtn = Instance.new("TextButton")
	idOkBtn.Size = UDim2.new(0, 40, 0, 25)
	idOkBtn.Position = UDim2.new(0, 175, 0, 71)
	idOkBtn.BackgroundColor3 = Color3.fromRGB(0, 150, 0)
	idOkBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	idOkBtn.TextScaled = true
	idOkBtn.Font = Enum.Font.GothamBold
	idOkBtn.Text = "Ok"
	idOkBtn.BorderSizePixel = 0
	idOkBtn.Parent = subSonido

	local probarBtn = Instance.new("TextButton")
	probarBtn.Size = UDim2.new(0.43, 0, 0, 25)
	probarBtn.Position = UDim2.new(0.05, 0, 0, 103)
	probarBtn.BackgroundColor3 = Color3.fromRGB(100, 100, 0)
	probarBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	probarBtn.TextScaled = true
	probarBtn.Font = Enum.Font.GothamBold
	probarBtn.Text = "Probar"
	probarBtn.BorderSizePixel = 0
	probarBtn.Parent = subSonido

	local muteBtn = Instance.new("TextButton")
	muteBtn.Size = UDim2.new(0.43, 0, 0, 25)
	muteBtn.Position = UDim2.new(0.52, 0, 0, 103)
	muteBtn.BackgroundColor3 = Color3.fromRGB(0, 150, 0)
	muteBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	muteBtn.TextScaled = true
	muteBtn.Font = Enum.Font.GothamBold
	muteBtn.Text = "Activado"
	muteBtn.BorderSizePixel = 0
	muteBtn.Parent = subSonido

	local idActualLabel = Instance.new("TextLabel")
	idActualLabel.Size = UDim2.new(0.9, 0, 0, 20)
	idActualLabel.Position = UDim2.new(0.05, 0, 0, 133)
	idActualLabel.BackgroundTransparency = 1
	idActualLabel.TextColor3 = Color3.fromRGB(150, 150, 150)
	idActualLabel.TextScaled = true
	idActualLabel.Font = Enum.Font.Gotham
	idActualLabel.Text = "Actual: ...7216"
	idActualLabel.Parent = subSonido

	-- SUB MENU VELOCIDAD
	local subVel = Instance.new("Frame")
	subVel.Size = UDim2.new(0, 180, 0, 45)
	subVel.Position = UDim2.new(0, 155, 0.5, -17)
	subVel.BackgroundColor3 = Color3.fromRGB(35, 35, 35)
	subVel.BackgroundTransparency = 0.15
	subVel.BorderSizePixel = 0
	subVel.Visible = false
	subVel.Parent = screenGui

	local botonMenos = Instance.new("TextButton")
	botonMenos.Size = UDim2.new(0, 35, 0, 30)
	botonMenos.Position = UDim2.new(0, 10, 0.5, -15)
	botonMenos.BackgroundColor3 = Color3.fromRGB(150, 0, 0)
	botonMenos.TextColor3 = Color3.fromRGB(255, 255, 255)
	botonMenos.TextScaled = true
	botonMenos.Font = Enum.Font.GothamBold
	botonMenos.Text = "-"
	botonMenos.BorderSizePixel = 0
	botonMenos.Parent = subVel

	local velLabel = Instance.new("TextLabel")
	velLabel.Size = UDim2.new(0, 80, 0, 30)
	velLabel.Position = UDim2.new(0, 50, 0.5, -15)
	velLabel.BackgroundTransparency = 1
	velLabel.TextColor3 = Color3.fromRGB(255, 215, 0)
	velLabel.TextScaled = true
	velLabel.Font = Enum.Font.GothamBold
	velLabel.Text = "Vel: 1"
	velLabel.Parent = subVel

	local botonMas = Instance.new("TextButton")
	botonMas.Size = UDim2.new(0, 35, 0, 30)
	botonMas.Position = UDim2.new(0, 135, 0.5, -15)
	botonMas.BackgroundColor3 = Color3.fromRGB(0, 150, 0)
	botonMas.TextColor3 = Color3.fromRGB(255, 255, 255)
	botonMas.TextScaled = true
	botonMas.Font = Enum.Font.GothamBold
	botonMas.Text = "+"
	botonMas.BorderSizePixel = 0
	botonMas.Parent = subVel

	-- SUB MENU AUTO SALTO
	local subSalto = Instance.new("Frame")
	subSalto.Size = UDim2.new(0, 180, 0, 45)
	subSalto.Position = UDim2.new(0, 155, 0.5, 16)
	subSalto.BackgroundColor3 = Color3.fromRGB(35, 35, 35)
	subSalto.BackgroundTransparency = 0.15
	subSalto.BorderSizePixel = 0
	subSalto.Visible = false
	subSalto.Parent = screenGui

	local checkBox = Instance.new("TextButton")
	checkBox.Size = UDim2.new(0, 30, 0, 30)
	checkBox.Position = UDim2.new(0, 10, 0.5, -15)
	checkBox.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
	checkBox.TextColor3 = Color3.fromRGB(255, 255, 255)
	checkBox.TextScaled = true
	checkBox.Font = Enum.Font.GothamBold
	checkBox.Text = ""
	checkBox.BorderSizePixel = 2
	checkBox.BorderColor3 = Color3.fromRGB(150, 150, 150)
	checkBox.Parent = subSalto

	local saltoLabel = Instance.new("TextLabel")
	saltoLabel.Size = UDim2.new(0, 120, 0, 30)
	saltoLabel.Position = UDim2.new(0, 50, 0.5, -15)
	saltoLabel.BackgroundTransparency = 1
	saltoLabel.TextColor3 = Color3.fromRGB(200, 200, 200)
	saltoLabel.TextScaled = true
	saltoLabel.Font = Enum.Font.Gotham
	saltoLabel.Text = "Desactivado"
	saltoLabel.Parent = subSalto

	-- SUB MENU WINS
	local subWins = Instance.new("Frame")
	subWins.Size = UDim2.new(0, 250, 0, 100)
	subWins.Position = UDim2.new(0, 155, 0.5, 0)
	subWins.BackgroundColor3 = Color3.fromRGB(35, 35, 35)
	subWins.BackgroundTransparency = 0.15
	subWins.BorderSizePixel = 0
	subWins.Visible = false
	subWins.Parent = screenGui

	local winsActLabel = Instance.new("TextLabel")
	winsActLabel.Size = UDim2.new(0, 50, 0, 25)
	winsActLabel.Position = UDim2.new(0, 5, 0, 5)
	winsActLabel.BackgroundTransparency = 1
	winsActLabel.TextColor3 = Color3.fromRGB(200, 200, 200)
	winsActLabel.TextScaled = true
	winsActLabel.Font = Enum.Font.Gotham
	winsActLabel.Text = "Actual:"
	winsActLabel.Parent = subWins

	local winsMenosBtn = Instance.new("TextButton")
	winsMenosBtn.Size = UDim2.new(0, 30, 0, 25)
	winsMenosBtn.Position = UDim2.new(0, 58, 0, 5)
	winsMenosBtn.BackgroundColor3 = Color3.fromRGB(150, 0, 0)
	winsMenosBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	winsMenosBtn.TextScaled = true
	winsMenosBtn.Font = Enum.Font.GothamBold
	winsMenosBtn.Text = "-"
	winsMenosBtn.BorderSizePixel = 0
	winsMenosBtn.Parent = subWins

	local winsInput = Instance.new("TextBox")
	winsInput.Size = UDim2.new(0, 50, 0, 25)
	winsInput.Position = UDim2.new(0, 93, 0, 5)
	winsInput.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
	winsInput.TextColor3 = Color3.fromRGB(255, 255, 255)
	winsInput.TextScaled = true
	winsInput.Font = Enum.Font.GothamBold
	winsInput.Text = tostring(Estado.winsActuales)
	winsInput.BorderSizePixel = 0
	winsInput.ClearTextOnFocus = true
	winsInput.Parent = subWins

	local winsMasBtn = Instance.new("TextButton")
	winsMasBtn.Size = UDim2.new(0, 30, 0, 25)
	winsMasBtn.Position = UDim2.new(0, 148, 0, 5)
	winsMasBtn.BackgroundColor3 = Color3.fromRGB(0, 150, 0)
	winsMasBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	winsMasBtn.TextScaled = true
	winsMasBtn.Font = Enum.Font.GothamBold
	winsMasBtn.Text = "+"
	winsMasBtn.BorderSizePixel = 0
	winsMasBtn.Parent = subWins

	local winsOkBtn = Instance.new("TextButton")
	winsOkBtn.Size = UDim2.new(0, 40, 0, 25)
	winsOkBtn.Position = UDim2.new(0, 183, 0, 5)
	winsOkBtn.BackgroundColor3 = Color3.fromRGB(0, 100, 150)
	winsOkBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	winsOkBtn.TextScaled = true
	winsOkBtn.Font = Enum.Font.GothamBold
	winsOkBtn.Text = "Ok"
	winsOkBtn.BorderSizePixel = 0
	winsOkBtn.Parent = subWins

	local winsMaxLabel = Instance.new("TextLabel")
	winsMaxLabel.Size = UDim2.new(0, 50, 0, 25)
	winsMaxLabel.Position = UDim2.new(0, 5, 0, 38)
	winsMaxLabel.BackgroundTransparency = 1
	winsMaxLabel.TextColor3 = Color3.fromRGB(200, 200, 200)
	winsMaxLabel.TextScaled = true
	winsMaxLabel.Font = Enum.Font.Gotham
	winsMaxLabel.Text = "Meta:"
	winsMaxLabel.Parent = subWins

	local maxMenosBtn = Instance.new("TextButton")
	maxMenosBtn.Size = UDim2.new(0, 30, 0, 25)
	maxMenosBtn.Position = UDim2.new(0, 58, 0, 38)
	maxMenosBtn.BackgroundColor3 = Color3.fromRGB(150, 0, 0)
	maxMenosBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	maxMenosBtn.TextScaled = true
	maxMenosBtn.Font = Enum.Font.GothamBold
	maxMenosBtn.Text = "-"
	maxMenosBtn.BorderSizePixel = 0
	maxMenosBtn.Parent = subWins

	local maxInput = Instance.new("TextBox")
	maxInput.Size = UDim2.new(0, 50, 0, 25)
	maxInput.Position = UDim2.new(0, 93, 0, 38)
	maxInput.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
	maxInput.TextColor3 = Color3.fromRGB(255, 255, 255)
	maxInput.TextScaled = true
	maxInput.Font = Enum.Font.GothamBold
	maxInput.Text = tostring(Estado.winsMaximas)
	maxInput.BorderSizePixel = 0
	maxInput.ClearTextOnFocus = true
	maxInput.Parent = subWins

	local maxMasBtn = Instance.new("TextButton")
	maxMasBtn.Size = UDim2.new(0, 30, 0, 25)
	maxMasBtn.Position = UDim2.new(0, 148, 0, 38)
	maxMasBtn.BackgroundColor3 = Color3.fromRGB(0, 150, 0)
	maxMasBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	maxMasBtn.TextScaled = true
	maxMasBtn.Font = Enum.Font.GothamBold
	maxMasBtn.Text = "+"
	maxMasBtn.BorderSizePixel = 0
	maxMasBtn.Parent = subWins

	local maxOkBtn = Instance.new("TextButton")
	maxOkBtn.Size = UDim2.new(0, 40, 0, 25)
	maxOkBtn.Position = UDim2.new(0, 183, 0, 38)
	maxOkBtn.BackgroundColor3 = Color3.fromRGB(0, 100, 150)
	maxOkBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	maxOkBtn.TextScaled = true
	maxOkBtn.Font = Enum.Font.GothamBold
	maxOkBtn.Text = "Ok"
	maxOkBtn.BorderSizePixel = 0
	maxOkBtn.Parent = subWins

	local resetWinsBtn = Instance.new("TextButton")
	resetWinsBtn.Size = UDim2.new(0.9, 0, 0, 25)
	resetWinsBtn.Position = UDim2.new(0.05, 0, 0, 70)
	resetWinsBtn.BackgroundColor3 = Color3.fromRGB(150, 100, 0)
	resetWinsBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	resetWinsBtn.TextScaled = true
	resetWinsBtn.Font = Enum.Font.GothamBold
	resetWinsBtn.Text = "Resetear Wins"
	resetWinsBtn.BorderSizePixel = 0
	resetWinsBtn.Parent = subWins

	-- LOGICA DE NAVEGACION
	local subMenus = {subTP, subVel, subSalto, subWins, subSonido, subFOV, subPlatImg}
	local botones = {btnTP, btnVel, btnSalto, btnWins, btnSonido, btnFOV, btnPlatImg}

	local function cerrarSubMenus()
		for _, sub in ipairs(subMenus) do
			sub.Visible = false
		end
		for _, btn in ipairs(botones) do
			btn.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
		end
		subMenuActivo = nil
	end

	local function abrirSubMenu(sub, btn)
		if subMenuActivo == sub then
			cerrarSubMenus()
			return
		end
		cerrarSubMenus()
		sub.Visible = true
		btn.BackgroundColor3 = Color3.fromRGB(90, 90, 90)
		subMenuActivo = sub
		if sub == subTP then
			actualLabel.Text = "Actual: " .. tostring(Estado.lastReachedIndex)
		end
	end

	botonMenu.MouseButton1Click:Connect(function()
		panelIzq.Visible = true
		botonMenu.Visible = false
	end)

	local function cerrarTodo()
		cerrarSubMenus()
		panelIzq.Visible = false
		botonMenu.Visible = true
	end

	local btnCerrar = Instance.new("TextButton")
	btnCerrar.Size = UDim2.new(1, 0, 0, 25)
	btnCerrar.Position = UDim2.new(0, 0, 0, 265)
	btnCerrar.BackgroundColor3 = Color3.fromRGB(150, 0, 0)
	btnCerrar.TextColor3 = Color3.fromRGB(255, 255, 255)
	btnCerrar.TextScaled = true
	btnCerrar.Font = Enum.Font.GothamBold
	btnCerrar.Text = "Cerrar"
	btnCerrar.BorderSizePixel = 0
	btnCerrar.Parent = panelIzq

	btnCerrar.MouseButton1Click:Connect(function()
		cerrarTodo()
	end)

	btnTP.MouseButton1Click:Connect(function()
		abrirSubMenu(subTP, btnTP)
	end)

	btnVel.MouseButton1Click:Connect(function()
		abrirSubMenu(subVel, btnVel)
	end)

	btnSalto.MouseButton1Click:Connect(function()
		abrirSubMenu(subSalto, btnSalto)
	end)
	btnTeclas.MouseButton1Click:Connect(function()
		cerrarSubMenus()
		abrirPanelTeclas()
	end)
	btnPlatImg.MouseButton1Click:Connect(function()
		abrirSubMenu(subPlatImg, btnPlatImg)
	end)

	UserInputService.InputBegan:Connect(function(input, gp)
		if gp then return end
		if esperandoTecla then return end
		if input.KeyCode == Enum.KeyCode.X then
			cerrarTodo()
		end
	end)

	local function crearHoldRepetido(boton, callback)
		local holding = false
		local holdThread = nil
		boton.MouseButton1Down:Connect(function()
			if holding then return end
			holding = true
			callback()
			holdThread = task.spawn(function()
				task.wait(0.4)
				local espera = 0.2
				while holding do
					callback()
					espera = math.max(0.05, espera * 0.85)
					task.wait(espera)
				end
			end)
		end)
		boton.MouseButton1Up:Connect(function()
			holding = false
		end)
		boton.MouseLeave:Connect(function()
			holding = false
		end)
	end

	-- LOGICA TELETRANSPORTE
	local function teletransportar(num)
		num = math.clamp(num, 1, 499)
		local parts = getPlatforms()
		local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if hrp and parts[num] then
			hrp.CFrame = CFrame.new(parts[num].Position + Vector3.new(0, 4, 0))
			Estado.lastReachedIndex = num
			Estado.lastSafePlatform = parts[num]
			if Estado.nivelLabel then
				Estado.nivelLabel.Text = tostring(num)
			end
			colorearHasta(num)
			if num < highestColoredIndex then
				descolorearDesde(num)
			end
			actualLabel.Text = "Actual: " .. tostring(num)
		end
	end

	botonIr.MouseButton1Click:Connect(function()
		local num = tonumber(inputBox.Text)
		if not num then return end
		num = math.clamp(math.floor(num), 1, 499)
		teletransportar(num)
		inputBox.Text = ""
	end)

	-- LOGICA FOV
	btnFOV.MouseButton1Click:Connect(function()
		abrirSubMenu(subFOV, btnFOV)
	end)

	fovMas.MouseButton1Click:Connect(function()
		if Estado.fovDonacion < 120 then
			Estado.fovDonacion = Estado.fovDonacion + 5
			fovLabel.Text = "FOV: " .. tostring(Estado.fovDonacion)
		end
	end)

	fovMenos.MouseButton1Click:Connect(function()
		if Estado.fovDonacion > 30 then
			Estado.fovDonacion = Estado.fovDonacion - 5
			fovLabel.Text = "FOV: " .. tostring(Estado.fovDonacion)
		end
	end)

	-- LOGICA SONIDO
	local volumenActual = 50

	btnSonido.MouseButton1Click:Connect(function()
		abrirSubMenu(subSonido, btnSonido)
	end)
	local volumenDonacionLocal = 100

	volDMas.MouseButton1Click:Connect(function()
		if volumenDonacionLocal < 100 then
			volumenDonacionLocal = volumenDonacionLocal + 10
			Estado.volumenDonacion = volumenDonacionLocal
			volDValor.Text = volumenDonacionLocal .. "%"
		end
	end)

	volDMenos.MouseButton1Click:Connect(function()
		if volumenDonacionLocal > 0 then
			volumenDonacionLocal = volumenDonacionLocal - 10
			Estado.volumenDonacion = volumenDonacionLocal
			volDValor.Text = volumenDonacionLocal .. "%"
		end
	end)

	volMas.MouseButton1Click:Connect(function()
		if volumenActual < 100 then
			volumenActual = volumenActual + 10
			sonidoBase.Volume = volumenActual / 100
			volValor.Text = volumenActual .. "%"
		end
	end)

	volMenos.MouseButton1Click:Connect(function()
		if volumenActual > 0 then
			volumenActual = volumenActual - 10
			sonidoBase.Volume = volumenActual / 100
			volValor.Text = volumenActual .. "%"
		end
	end)

	idOkBtn.MouseButton1Click:Connect(function()
		local id = idInput.Text
		if id and id ~= "" then
			if not id:match("rbxassetid://") then
				id = "rbxassetid://" .. id
			end
			sonidoBase.SoundId = id
			local shortId = id:sub(-4)
			idActualLabel.Text = "Actual: ..." .. shortId
		end
	end)

	probarBtn.MouseButton1Click:Connect(function()
		tocarNota(1)
	end)

	muteBtn.MouseButton1Click:Connect(function()
		sonidoActivoGlobal = not sonidoActivoGlobal
		if sonidoActivoGlobal then
			muteBtn.Text = "Activado"
			muteBtn.BackgroundColor3 = Color3.fromRGB(0, 150, 0)
		else
			muteBtn.Text = "Silenciado"
			muteBtn.BackgroundColor3 = Color3.fromRGB(150, 0, 0)
		end
	end)

	-- LOGICA VELOCIDAD
	local function aplicarVelocidad()
		local humanoid = player.Character and player.Character:FindFirstChild("Humanoid")
		if humanoid and not Estado.isMoving then
			humanoid.WalkSpeed = velocidades[velocidadNivel]
			humanoid.JumpHeight = alturasSalto[velocidadNivel]
		end
		velLabel.Text = "Vel: " .. tostring(velocidadNivel)
	end

	botonMas.MouseButton1Click:Connect(function()
		if velocidadNivel < 5 then
			velocidadNivel = velocidadNivel + 1
			aplicarVelocidad()
		end
	end)

	botonMenos.MouseButton1Click:Connect(function()
		if velocidadNivel > 1 then
			velocidadNivel = velocidadNivel - 1
			aplicarVelocidad()
		end
	end)

	-- LOGICA AUTO SALTO
	checkBox.MouseButton1Click:Connect(function()
		autoSaltoActivo = not autoSaltoActivo
		if autoSaltoActivo then
			checkBox.Text = "✓"
			checkBox.BackgroundColor3 = Color3.fromRGB(0, 150, 0)
			saltoLabel.Text = "Activado"
			saltoLabel.TextColor3 = Color3.fromRGB(100, 255, 100)
		else
			checkBox.Text = ""
			checkBox.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
			saltoLabel.Text = "Desactivado"
			saltoLabel.TextColor3 = Color3.fromRGB(200, 200, 200)
		end
	end)

	-- LOGICA WINS
	local function actualizarWinsUI()
		winsInput.Text = tostring(Estado.winsActuales)
		maxInput.Text = tostring(Estado.winsMaximas)
		if Estado.winsLabel then
			Estado.winsLabel.Text = "Wins: " .. Estado.winsActuales .. " / " .. Estado.winsMaximas
			verificarKickCountdown()
		end
	end

	crearHoldRepetido(winsMasBtn, function()
		Estado.winsActuales = Estado.winsActuales + 1
		actualizarWinsUI()
	end)

	crearHoldRepetido(winsMenosBtn, function()
		Estado.winsActuales = Estado.winsActuales - 1
		actualizarWinsUI()
	end)

	crearHoldRepetido(maxMasBtn, function()
		Estado.winsMaximas = Estado.winsMaximas + 1
		actualizarWinsUI()
	end)

	crearHoldRepetido(maxMenosBtn, function()
		Estado.winsMaximas = math.max(1, Estado.winsMaximas - 1)
		actualizarWinsUI()
	end)

	winsOkBtn.MouseButton1Click:Connect(function()
		local num = tonumber(winsInput.Text)
		if num then
			Estado.winsActuales = math.floor(num)
			actualizarWinsUI()
		end
	end)

	maxOkBtn.MouseButton1Click:Connect(function()
		local num = tonumber(maxInput.Text)
		if num then
			Estado.winsMaximas = math.max(1, math.floor(num))
			actualizarWinsUI()
		end
	end)

	resetWinsBtn.MouseButton1Click:Connect(function()
		Estado.winsActuales = 0
		actualizarWinsUI()
	end)

	btnWins.MouseButton1Click:Connect(function()
		abrirSubMenu(subWins, btnWins)
		actualizarWinsUI()
	end)

	-- HEARTBEAT
	RunService.Heartbeat:Connect(function()
		if not Estado.isMoving then
			local humanoid = player.Character and player.Character:FindFirstChild("Humanoid")
			if humanoid and humanoid.WalkSpeed ~= 0 and humanoid.WalkSpeed ~= velocidades[velocidadNivel] then
				humanoid.WalkSpeed = velocidades[velocidadNivel]
				humanoid.JumpHeight = alturasSalto[velocidadNivel]
			end
		end

		if autoSaltoActivo and not Estado.isMoving then
			local character = player.Character
			if not character then return end
			local hrp = character:FindFirstChild("HumanoidRootPart")
			local humanoid = character:FindFirstChild("Humanoid")
			if not hrp or not humanoid then return end

			if humanoid:GetState() == Enum.HumanoidStateType.Running then
				local rayParams = RaycastParams.new()
				rayParams.FilterDescendantsInstances = {character}
				rayParams.FilterType = Enum.RaycastFilterType.Exclude

				local frontRay = workspace:Raycast(
					hrp.Position + hrp.CFrame.LookVector * 3,
					Vector3.new(0, -8, 0),
					rayParams
				)

				if not frontRay then
					humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
				end
			end
		end
	end)

	task.spawn(function()
		while true do
			if subTP.Visible then
				actualLabel.Text = "Actual: " .. tostring(Estado.lastReachedIndex)
			end
			task.wait(1)
		end
	end)
end

crearMenuPrincipal()
-- === FINISH LINE (atravesable) ===
-- Antes esto clonaba la finish line del mapa y plantaba la copia en el centro de
-- la plataforma win, ocho studs arriba. Pero la original ya esta puesta donde
-- tiene que estar, asi que al jugar se veian dos, una encima de la otra: esa era
-- la "duplica que aparece solo al jugar". No hay nada que clonar.
--
-- Lo unico que el clon aportaba era ser atravesable, y eso se le hace a la de
-- siempre. Al ser un LocalScript el cambio es solo de este cliente, no toca el
-- modelo guardado.
do
	-- Barrido de las copias que dejaba la version anterior de este bloque.
	for _, x in ipairs(workspace:GetChildren()) do
		if x.Name == "FinishLineDecor" then
			x:Destroy()
		end
	end

	local finishLine = esferas:FindFirstChild("FinishLine")
	if finishLine then
		if finishLine:IsA("BasePart") then
			finishLine.CanCollide = false
			finishLine.Anchored = true
			finishLine.CanQuery = false
		end
		for _, desc in ipairs(finishLine:GetDescendants()) do
			if desc:IsA("BasePart") then
				desc.CanCollide = false
				desc.Anchored = true
				desc.CanQuery = false
			end
		end
	end
end

-- === MESHY (gato flotante) ===
do
	local meshyModel = esferas:FindFirstChild("Meshy")
	if meshyModel then
		for _, desc in ipairs(meshyModel:GetDescendants()) do
			if desc:IsA("BasePart") then
				desc.Anchored = true
				desc.CanCollide = false
				desc.CanQuery = false
				desc.CastShadow = false
			end
		end
		local meshyPosBase = meshyModel:GetPivot()
		local meshyAmplitud = 2
		local meshyVelocidad = 1.5
		RunService.Heartbeat:Connect(function()
			if meshyModel and meshyModel.Parent then
				local offsetY = math.sin(tick() * meshyVelocidad) * meshyAmplitud
				meshyModel:PivotTo(meshyPosBase * CFrame.Angles(math.rad(0), 0, 0) + Vector3.new(0, offsetY, 0))
			end
		end)
	end
end

-- === Bachicita (perro flotante) ===
do
	local bachichitaModel = esferas:FindFirstChild("Bachichita")
	if bachichitaModel then
		for _, desc in ipairs(bachichitaModel:GetDescendants()) do
			if desc:IsA("BasePart") then
				desc.Anchored = true
				desc.CanCollide = false
				desc.CanQuery = false
				desc.CastShadow = false
			end
		end
		local bachichitaPosBase = bachichitaModel:GetPivot()
		local bachichitaAmplitud = 2
		local bachichitaVelocidad = 1.5
		RunService.Heartbeat:Connect(function()
			if bachichitaModel and bachichitaModel.Parent then
				local offsetY = math.sin(tick() * bachichitaVelocidad) * bachichitaAmplitud
				bachichitaModel:PivotTo(bachichitaPosBase * CFrame.Angles(math.rad(0), 0, 0) + Vector3.new(0, offsetY, 0))
			end
		end)
	end
end
-- === IMAGEN EN PLATAFORMA 333 ===
do
	local plat333 = folder:FindFirstChild("Part_0333")
	if plat333 then
		local decal = Instance.new("Decal")
		decal.Texture = "rbxassetid://99303063201162"
		decal.Face = Enum.NormalId.Top
		decal.Parent = plat333
	end
end


-- === BARRA DE PROGRESO VERTICAL ===
do
	local barraGui = Instance.new("ScreenGui")
	barraGui.Name = "BarraProgresoGui"
	barraGui.ResetOnSpawn = false
	barraGui.Parent = player.PlayerGui

	local contenedor = Instance.new("Frame")
	contenedor.Name = "ContenedorBarra"
	contenedor.Size = UDim2.new(0, 40, 0, 300)
	contenedor.Position = UDim2.new(1, -60, 0.5, -170)
	contenedor.BackgroundTransparency = 1
	contenedor.Parent = barraGui

	-- Bandera arriba
	local bandera = Instance.new("TextLabel")
	bandera.Size = UDim2.new(0, 40, 0, 25)
	bandera.Position = UDim2.new(0, 0, 0, 0)
	bandera.BackgroundTransparency = 1
	bandera.TextColor3 = Color3.fromRGB(255, 255, 255)
	bandera.TextStrokeTransparency = 0
	bandera.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	bandera.TextScaled = true
	bandera.Font = Enum.Font.GothamBold
	bandera.Text = "🏁"
	bandera.Parent = contenedor

	-- Fondo de la barra
	local fondoBarra = Instance.new("Frame")
	fondoBarra.Name = "FondoBarra"
	fondoBarra.Size = UDim2.new(0, 30, 0, 230)
	fondoBarra.Position = UDim2.new(0.5, -15, 0, 28)
	fondoBarra.BackgroundColor3 = Color3.fromRGB(30, 30, 40)
	fondoBarra.BackgroundTransparency = 0.2
	fondoBarra.BorderSizePixel = 0
	fondoBarra.Parent = contenedor

	local bordeRedondeado = Instance.new("UICorner")
	bordeRedondeado.CornerRadius = UDim.new(0, 6)
	bordeRedondeado.Parent = fondoBarra

	-- Frame contenedor para el relleno (clipping)
	local clipFrame = Instance.new("Frame")
	clipFrame.Name = "ClipFrame"
	clipFrame.Size = UDim2.new(1, -4, 1, -4)
	clipFrame.Position = UDim2.new(0, 2, 0, 2)
	clipFrame.BackgroundTransparency = 1
	clipFrame.ClipsDescendants = true
	clipFrame.Parent = fondoBarra

	-- Relleno arcoíris (ImageLabel con gradiente)
	local relleno = Instance.new("Frame")
	relleno.Name = "Relleno"
	relleno.Size = UDim2.new(1, 0, 0, 0)
	relleno.Position = UDim2.new(0, 0, 1, 0)
	relleno.AnchorPoint = Vector2.new(0, 1)
	relleno.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	relleno.BorderSizePixel = 0
	relleno.Parent = clipFrame

	local bordeRelleno = Instance.new("UICorner")
	bordeRelleno.CornerRadius = UDim.new(0, 4)
	bordeRelleno.Parent = relleno

	local gradiente = Instance.new("UIGradient")
	gradiente.Rotation = 270
	gradiente.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 0, 0)),
		ColorSequenceKeypoint.new(0.15, Color3.fromRGB(255, 165, 0)),
		ColorSequenceKeypoint.new(0.3, Color3.fromRGB(255, 255, 0)),
		ColorSequenceKeypoint.new(0.45, Color3.fromRGB(0, 255, 0)),
		ColorSequenceKeypoint.new(0.6, Color3.fromRGB(0, 200, 255)),
		ColorSequenceKeypoint.new(0.75, Color3.fromRGB(100, 100, 255)),
		ColorSequenceKeypoint.new(0.9, Color3.fromRGB(200, 50, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 0, 100)),
	})
	gradiente.Parent = relleno

	-- Indicador de posición (bolita o marca)
	local indicador = Instance.new("Frame")
	indicador.Name = "Indicador"
	indicador.Size = UDim2.new(1, 6, 0, 4)
	indicador.Position = UDim2.new(0.5, 0, 1, 0)
	indicador.AnchorPoint = Vector2.new(0.5, 0.5)
	indicador.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	indicador.BorderSizePixel = 0
	indicador.Parent = fondoBarra

	local bordeIndicador = Instance.new("UICorner")
	bordeIndicador.CornerRadius = UDim.new(0, 2)
	bordeIndicador.Parent = indicador

	-- Texto abajo
	local textoNivel = Instance.new("TextLabel")
	textoNivel.Name = "TextoNivel"
	textoNivel.Size = UDim2.new(0, 60, 0, 25)
	textoNivel.Position = UDim2.new(0.5, -30, 1, -22)
	textoNivel.BackgroundTransparency = 1
	textoNivel.TextColor3 = Color3.fromRGB(255, 255, 255)
	textoNivel.TextStrokeTransparency = 0
	textoNivel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	textoNivel.TextScaled = true
	textoNivel.Font = Enum.Font.GothamBold
	textoNivel.Text = "1/500"
	textoNivel.Parent = contenedor

	-- Actualizar barra cada frame
	RunService.Heartbeat:Connect(function()
		local parts = getPlatforms()
		local total = #parts
		local actual = math.clamp(Estado.lastReachedIndex, 1, total)
		local porcentaje = actual / total

		local alturaClip = clipFrame.AbsoluteSize.Y
		relleno.Size = UDim2.new(1, 0, 0, alturaClip * porcentaje)

		local alturaFondo = fondoBarra.AbsoluteSize.Y
		indicador.Position = UDim2.new(0.5, 0, 1 - porcentaje, 0)

		textoNivel.Text = tostring(actual) .. "/500"
	end)

	-- === DRAG (mover manteniendo click) ===
	local dragging = false
	local dragOffset = Vector2.new(0, 0)

	contenedor.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			local mousePos = input.Position
			local framePos = contenedor.AbsolutePosition
			dragOffset = Vector2.new(mousePos.X - framePos.X, mousePos.Y - framePos.Y)
		end
	end)

	contenedor.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end)

	UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local mousePos = input.Position
			contenedor.Position = UDim2.new(0, mousePos.X - dragOffset.X, 0, mousePos.Y - dragOffset.Y)
		end
	end)
end
-- === DONACION CHEEMGOD (+wins variable: 4/10/30) ===
donacionCheemGod = function(nombreDonante, cantidadWins)
	if Estado.isMoving then return end
	Estado.isMoving = true
	-- Cinematica: fuera el HUD, que solo quede el contador de wins.
	local devolverPantalla = limpiarPantalla()
	cantidadWins = cantidadWins or 4

	local character = player.Character or player.CharacterAdded:Wait()
	local hrp = character:WaitForChild("HumanoidRootPart")
	local humanoid = character:WaitForChild("Humanoid")
	local parts = getPlatforms()
	local rs = game:GetService("ReplicatedStorage")

	humanoid.WalkSpeed = 0
	humanoid.JumpHeight = 0
	hrp.Anchored = true
	local sonidoCheemGod = Instance.new("Sound")
	sonidoCheemGod.SoundId = "rbxassetid://136230833655740"
	sonidoCheemGod.Volume = Estado.volumenDonacion / 100
	sonidoCheemGod.Parent = workspace
	sonidoCheemGod:Play()

	-- Cambiar cielo a CheemGodSky (igual al patrón de RainbowSky)
	local lighting = game:GetService("Lighting")
	local skyOriginalCheem = lighting:FindFirstChildWhichIsA("Sky")
	local cheemGodSky = rs:FindFirstChild("CheemGodSky")
	local cheemGodSkyClon = nil
	if cheemGodSky then
		if skyOriginalCheem then skyOriginalCheem.Parent = rs end
		cheemGodSkyClon = cheemGodSky:Clone()
		cheemGodSkyClon.Name = "CheemGodSkyActivo"
		cheemGodSkyClon.Parent = lighting
	end

	-- FASE 1: Pantalla oscura con texto
	local oscuroGui = Instance.new("ScreenGui")
	oscuroGui.Name = "CheemGodOscuroGui"
	oscuroGui.ResetOnSpawn = false
	oscuroGui.IgnoreGuiInset = true
	oscuroGui.DisplayOrder = 100
	oscuroGui.Parent = player.PlayerGui

	local oscuroFrame = Instance.new("Frame")
	oscuroFrame.Size = UDim2.new(1, 0, 1, 0)
	oscuroFrame.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	oscuroFrame.BackgroundTransparency = 1
	oscuroFrame.BorderSizePixel = 0
	oscuroFrame.Parent = oscuroGui

	-- Oscurecer lentamente
	local oscurecerTotal = 2
	local oscurecerInicio = tick()
	while true do
		local elapsed = tick() - oscurecerInicio
		local alpha = math.min(elapsed / oscurecerTotal, 1)
		oscuroFrame.BackgroundTransparency = 1 - alpha
		task.wait()
		if alpha >= 1 then break end
	end

	local textoLabel = Instance.new("TextLabel")
	textoLabel.Size = UDim2.new(0, 800, 0, 100)
	textoLabel.Position = UDim2.new(0.5, -400, 0.5, -50)
	textoLabel.BackgroundTransparency = 1
	textoLabel.TextColor3 = Color3.fromRGB(255, 215, 0)
	textoLabel.TextStrokeTransparency = 0
	textoLabel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	textoLabel.TextScaled = true
	textoLabel.Font = Enum.Font.GothamBold
	textoLabel.Text = ""
	textoLabel.Parent = oscuroGui

	-- Escribir texto letra por letra
	local textoCompleto = "El Dios " .. (nombreDonante or "") .. " cayó del cielo"
	task.spawn(function()
		for i = 1, #textoCompleto do
			textoLabel.Text = string.sub(textoCompleto, 1, i)
			task.wait(0.06)
		end
	end)

	task.wait(3)

	-- FASE 2: Mover cámara a punto vacío
	local spawnPoint = workspace:FindFirstChild("SpawnPoint")
	local puntoVacio = spawnPoint.Position + Vector3.new(400, 0, 0)

	camera.CameraType = Enum.CameraType.Scriptable
	local camPos = puntoVacio + Vector3.new(0, 5, 20)
	local camCFrame = CFrame.new(camPos, puntoVacio + Vector3.new(0, 3, 0))
	camera.CFrame = camCFrame

	-- Quitar oscuro
	local quitarOscuroTotal = 0.8
	local quitarOscuroInicio = tick()
	while true do
		local elapsed = tick() - quitarOscuroInicio
		local alpha = math.min(elapsed / quitarOscuroTotal, 1)
		oscuroFrame.BackgroundTransparency = alpha
		camera.CFrame = camCFrame
		task.wait()
		if alpha >= 1 then break end
	end
	textoLabel:Destroy()

	-- FASE 3: Guardias bajan desde arriba
	local function clonarNPC(nombre)
		local modelo = rs:FindFirstChild(nombre)
		if not modelo then return nil end
		local clone = modelo:Clone()
		clone.Name = nombre .. "Cinematica"
		local hum = clone:FindFirstChildWhichIsA("Humanoid")
		if hum then
			hum.Health = math.huge
			hum.MaxHealth = math.huge
			hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		end
		for _, desc in ipairs(clone:GetDescendants()) do
			if desc:IsA("Script") or desc:IsA("LocalScript") then
				desc.Enabled = false
			elseif desc:IsA("BasePart") then
				desc.CanCollide = false
				if desc.Name == "HumanoidRootPart" then
					desc.Anchored = true
				else
					desc.Anchored = false
				end
			end
		end
		clone.Parent = workspace
		return clone
	end

	local guardiaIzq = clonarNPC("Cheems")
	local guardiaDer = clonarNPC("Cheems1")

	-- Posiciones finales de los guardias
	local posIzqFinal = puntoVacio + Vector3.new(-6, 0, 0)
	local posDerFinal = puntoVacio + Vector3.new(6, 0, 0)
	local posIzqInicio = posIzqFinal + Vector3.new(0, 40, 0)
	local posDerInicio = posDerFinal + Vector3.new(0, 40, 0)

	local lookHaciaCamara = camPos
	if guardiaIzq then
		guardiaIzq:PivotTo(CFrame.lookAt(posIzqInicio, Vector3.new(lookHaciaCamara.X, posIzqInicio.Y, lookHaciaCamara.Z)))
	end
	if guardiaDer then
		guardiaDer:PivotTo(CFrame.lookAt(posDerInicio, Vector3.new(lookHaciaCamara.X, posDerInicio.Y, lookHaciaCamara.Z)))
	end

	-- Aplicar poses a los guardias
	local function aplicarPose(modelo, animId)
		if not modelo then return end
		local hum = modelo:FindFirstChildWhichIsA("Humanoid")
		if not hum then return end
		local animator = hum:FindFirstChildWhichIsA("Animator")
		if not animator then
			animator = Instance.new("Animator")
			animator.Parent = hum
		end
		local anim = Instance.new("Animation")
		anim.AnimationId = "rbxassetid://" .. animId
		local track = animator:LoadAnimation(anim)
		track.Looped = true
		track:Play()
		track:AdjustSpeed(0)
	end

	aplicarPose(guardiaIzq, "113449892296691")
	aplicarPose(guardiaDer, "126465509080476")

	-- Animación de bajada de guardias
	local bajadaTotal = 2.5
	local bajadaInicio = tick()
	while true do
		local elapsed = tick() - bajadaInicio
		local alpha = math.min(elapsed / bajadaTotal, 1)
		local eased = 1 - (1 - alpha) * (1 - alpha)

		if guardiaIzq then
			local pos = posIzqInicio:Lerp(posIzqFinal, eased)
			guardiaIzq:PivotTo(CFrame.lookAt(pos, Vector3.new(lookHaciaCamara.X, pos.Y, lookHaciaCamara.Z)))
		end
		if guardiaDer then
			local pos = posDerInicio:Lerp(posDerFinal, eased)
			guardiaDer:PivotTo(CFrame.lookAt(pos, Vector3.new(lookHaciaCamara.X, pos.Y, lookHaciaCamara.Z)))
		end
		camera.CFrame = camCFrame
		task.wait()
		if alpha >= 1 then break end
	end

	-- FASE 4: Esperar 3 segundos
	local esperaInicio = tick()
	while tick() - esperaInicio < 3 do
		camera.CFrame = camCFrame
		task.wait()
	end

	-- FASE 5: Flash + CheemGod aparece
	local flashGui = Instance.new("ScreenGui")
	flashGui.Name = "CheemGodFlashGui"
	flashGui.ResetOnSpawn = false
	flashGui.IgnoreGuiInset = true
	flashGui.DisplayOrder = 100
	flashGui.Parent = player.PlayerGui

	local flashFrame = Instance.new("Frame")
	flashFrame.Size = UDim2.new(1, 0, 1, 0)
	flashFrame.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	flashFrame.BackgroundTransparency = 0
	flashFrame.BorderSizePixel = 0
	flashFrame.Parent = flashGui

	local cheemGod = clonarNPC("CheemGod")
	if cheemGod then
		for _, desc in ipairs(cheemGod:GetDescendants()) do
			if desc:IsA("BasePart") then
				desc.Anchored = true
			end
		end
	end
	local posCheemGod = puntoVacio + Vector3.new(0, 0, 0)
	if cheemGod then
		cheemGod:PivotTo(CFrame.lookAt(posCheemGod, Vector3.new(lookHaciaCamara.X, posCheemGod.Y, lookHaciaCamara.Z)) * CFrame.Angles(0, math.rad(-90), 0))
	end
	if cheemGod and nombreDonante and nombreDonante ~= "" then
		local billNombre = Instance.new("BillboardGui")
		billNombre.Name = "NombreCheemGodGui"
		billNombre.Size = UDim2.new(0, 300, 0, 50)
		billNombre.StudsOffset = Vector3.new(0, 8, 0)
		billNombre.AlwaysOnTop = true
		billNombre.MaxDistance = 500
		local lblNombre = Instance.new("TextLabel")
		lblNombre.Size = UDim2.new(1, 0, 1, 0)
		lblNombre.BackgroundTransparency = 1
		lblNombre.TextColor3 = Color3.fromRGB(255, 215, 0)
		lblNombre.TextStrokeTransparency = 0
		lblNombre.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
		lblNombre.TextScaled = true
		lblNombre.Font = Enum.Font.GothamBold
		lblNombre.Text = nombreDonante
		lblNombre.Parent = billNombre
		local parteCheem = cheemGod:FindFirstChildWhichIsA("BasePart", true)
		if parteCheem then billNombre.Parent = parteCheem end
	end
	-- Quitar flash
	task.wait(0.3)
	local quitarFlashTotal = 1
	local quitarFlashInicio = tick()
	while true do
		local elapsed = tick() - quitarFlashInicio
		local alpha = math.min(elapsed / quitarFlashTotal, 1)
		flashFrame.BackgroundTransparency = alpha
		camera.CFrame = camCFrame
		task.wait()
		if alpha >= 1 then break end
	end
	flashGui:Destroy()

	-- Mostrar a CheemGod por 3 segundos
	local esperaGod = tick()
	while tick() - esperaGod < 3 do
		camera.CFrame = camCFrame
		task.wait()
	end

	-- FASE 6: Sumar wins y subir al obby
	Estado.winsActuales = Estado.winsActuales + cantidadWins
	if Estado.winsLabel then
		Estado.winsLabel.Text = "Wins: " .. Estado.winsActuales .. " / " .. Estado.winsMaximas
		verificarKickCountdown()
	end

	-- FASE 7: Mover Mai a WinPlatform con guardias (sin CheemGod)
	if cheemGod then cheemGod:Destroy() cheemGod = nil end
	oscuroGui:Destroy()
	activarCamara(hrp)
	hrp.Anchored = false

	local winPlatform = workspace:FindFirstChild("WinPlatform")
	local partsConWin = {}
	for _, p in ipairs(parts) do
		table.insert(partsConWin, p)
	end
	if winPlatform then
		table.insert(partsConWin, winPlatform)
	end

	local closestIndex = Estado.lastReachedIndex
	local targetIndex = #partsConWin
	local durationPerStep = 0.01
	local i = closestIndex + 1

	while i <= targetIndex do
		local platform = partsConWin[i]
		if platform then
			local targetPosition = platform.Position + Vector3.new(0, 4, 0)
			local nextIndex = math.min(i + 1, #partsConWin)
			local lookPos
			if nextIndex == i then
				lookPos = targetPosition + hrp.CFrame.LookVector * 5
			else
				local nextPlatform = partsConWin[nextIndex]
				lookPos = Vector3.new(nextPlatform.Position.X, targetPosition.Y, nextPlatform.Position.Z)
			end
			local targetCFrame = CFrame.lookAt(targetPosition, lookPos)

			local startCFrame = hrp.CFrame
			local elapsed = 0
			while elapsed < durationPerStep do
				elapsed = elapsed + task.wait()
				local alpha = math.min(elapsed / durationPerStep, 1)
				hrp.CFrame = startCFrame:Lerp(targetCFrame, alpha)

				-- Guardias a los lados de Mai
				if guardiaIzq then
					local izqPos = hrp.Position + (-hrp.CFrame.RightVector * 8)
					guardiaIzq:PivotTo(CFrame.lookAt(izqPos, izqPos + hrp.CFrame.LookVector))
				end
				if guardiaDer then
					local derPos = hrp.Position + (hrp.CFrame.RightVector * 8)
					guardiaDer:PivotTo(CFrame.lookAt(derPos, derPos + hrp.CFrame.LookVector))
				end
			end
			hrp.CFrame = targetCFrame

			if platform.Name == "WinPlatform" then
				Estado.lastReachedIndex = #partsConWin
				if Estado.nivelLabel then Estado.nivelLabel.Text = "500" end
				colorearHasta(#parts)
			else
				Estado.lastSafePlatform = platform
				Estado.lastReachedIndex = i
				if Estado.nivelLabel then Estado.nivelLabel.Text = tostring(i) end
				colorearHasta(i)
			end
		end
		i = i + 1
	end

	-- CheemGod aparece en WinPlatform frente a Mai
	local winPlat = workspace:FindFirstChild("WinPlatform")
	local cheemGodFinal = nil
	if winPlat then
		local rs2 = game:GetService("ReplicatedStorage")
		local cheemModel = rs2:FindFirstChild("CheemGod")
		if cheemModel then
			cheemGodFinal = cheemModel:Clone()
			cheemGodFinal.Name = "CheemGodFinal"
			local humCG = cheemGodFinal:FindFirstChildWhichIsA("Humanoid")
			if humCG then
				humCG.Health = math.huge
				humCG.MaxHealth = math.huge
				humCG.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
				humCG.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
			end
			for _, desc in ipairs(cheemGodFinal:GetDescendants()) do
				if desc:IsA("Script") or desc:IsA("LocalScript") then desc.Enabled = false
				elseif desc:IsA("BasePart") then desc.Anchored = true desc.CanCollide = false end
			end
			cheemGodFinal.Parent = workspace
			local cheemPos = winPlat.Position + hrp.CFrame.LookVector * 25 + Vector3.new(0, 4, 0)
			cheemGodFinal:PivotTo(CFrame.lookAt(cheemPos, hrp.Position) * CFrame.Angles(0, math.rad(-90), 0))

			if nombreDonante and nombreDonante ~= "" then
				local billNombre2 = Instance.new("BillboardGui")
				billNombre2.Name = "NombreCheemGodGui"
				billNombre2.Size = UDim2.new(0, 300, 0, 50)
				billNombre2.StudsOffset = Vector3.new(0, 8, 0)
				billNombre2.AlwaysOnTop = true
				billNombre2.MaxDistance = 500
				local lblNombre2 = Instance.new("TextLabel")
				lblNombre2.Size = UDim2.new(1, 0, 1, 0)
				lblNombre2.BackgroundTransparency = 1
				lblNombre2.TextColor3 = Color3.fromRGB(255, 215, 0)
				lblNombre2.TextStrokeTransparency = 0
				lblNombre2.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
				lblNombre2.TextScaled = true
				lblNombre2.Font = Enum.Font.GothamBold
				lblNombre2.Text = nombreDonante
				lblNombre2.Parent = billNombre2
				local parteCG = cheemGodFinal:FindFirstChildWhichIsA("BasePart", true)
				if parteCG then billNombre2.Parent = parteCG end
			end
		end
	end

	-- Guardias se mueven lentamente detrás de CheemGod
	if cheemGodFinal and guardiaIzq and guardiaDer then
		local cheemCF = cheemGodFinal:GetPivot()
		local cheemPos = cheemCF.Position
		local cheemLook = (hrp.Position - cheemPos).Unit
		local cheemRight = Vector3.new(0, 1, 0):Cross(cheemLook).Unit

		local izqInicio = guardiaIzq:GetPivot().Position
		local derInicio = guardiaDer:GetPivot().Position
		local izqFinal = cheemPos - cheemLook * 5 + cheemRight * -8
		local derFinal = cheemPos - cheemLook * 5 + cheemRight * 8

		local moverGuardiasTotal = 2.5
		local moverGuardiasInicio = tick()
		while true do
			local elapsed = tick() - moverGuardiasInicio
			local alpha = math.min(elapsed / moverGuardiasTotal, 1)
			local eased = 1 - (1 - alpha) * (1 - alpha)

			local izqPos = izqInicio:Lerp(izqFinal, eased)
			guardiaIzq:PivotTo(CFrame.lookAt(izqPos, cheemPos))

			local derPos = derInicio:Lerp(derFinal, eased)
			guardiaDer:PivotTo(CFrame.lookAt(derPos, cheemPos))

			if alpha >= 1 then break end
			task.wait()
		end
	end

	-- Cámara se mueve lentamente hasta quedar frente a CheemGod
	if cheemGodFinal then
		Camara.cortar()
		camera.CameraType = Enum.CameraType.Scriptable

		local camInicio = camera.CFrame
		local cheemPos = cheemGodFinal:GetPivot().Position
		local dirHaciaMai = (hrp.Position - cheemPos).Unit
		local camFinalPos = cheemPos + dirHaciaMai * 12 + Vector3.new(0, 3, 0)
		local camFinal = CFrame.new(camFinalPos, cheemPos + Vector3.new(0, 2, 0))

		local moverCamTotal = 2.5
		local moverCamInicio = tick()
		while true do
			local elapsed = tick() - moverCamInicio
			local alpha = math.min(elapsed / moverCamTotal, 1)
			local eased = 1 - (1 - alpha) * (1 - alpha)
			camera.CFrame = camInicio:Lerp(camFinal, eased)
			if alpha >= 1 then break end
			task.wait()
		end

		-- Subtítulo con efecto de tipeo
		local subGui = Instance.new("ScreenGui")
		subGui.Name = "CheemGodSubGui"
		subGui.ResetOnSpawn = false
		subGui.IgnoreGuiInset = true
		subGui.DisplayOrder = 101
		subGui.Parent = player.PlayerGui

		local subLabel = Instance.new("TextLabel")
		subLabel.Size = UDim2.new(0, 900, 0, 80)
		subLabel.Position = UDim2.new(0.5, -450, 0.8, 0)
		subLabel.BackgroundTransparency = 0.4
		subLabel.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
		subLabel.TextColor3 = Color3.fromRGB(255, 215, 0)
		subLabel.TextStrokeTransparency = 0
		subLabel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
		subLabel.TextScaled = true
		subLabel.Font = Enum.Font.GothamBold
		subLabel.Text = ""
		subLabel.Parent = subGui

		local textoCompleto = (nombreDonante or "CheemGod") .. ": Te otorgo estas " .. cantidadWins .. " wins, disfrútalas"
		for i = 1, #textoCompleto do
			subLabel.Text = string.sub(textoCompleto, 1, i)
			camera.CFrame = camFinal
			task.wait(0.06)
		end

		-- Mantener visible 2 segundos
		local esperaSub = tick()
		while tick() - esperaSub < 2 do
			camera.CFrame = camFinal
			task.wait()
		end

		subGui:Destroy()
	end

	-- Limpiar
	if guardiaIzq then guardiaIzq:Destroy() end
	if guardiaDer then guardiaDer:Destroy() end
	if cheemGod then cheemGod:Destroy() end
	if cheemGodFinal then cheemGodFinal:Destroy() end
	-- Win message
	local winMsgGui = Instance.new("ScreenGui")
	winMsgGui.Name = "CheemGodWinMsg"
	winMsgGui.ResetOnSpawn = false
	winMsgGui.Parent = player.PlayerGui

	local winMsg = Instance.new("TextLabel")
	winMsg.Size = UDim2.new(0, 500, 0, 100)
	winMsg.Position = UDim2.new(0.5, -250, 0.4, 0)
	winMsg.BackgroundTransparency = 0.3
	winMsg.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	winMsg.TextColor3 = Color3.fromRGB(255, 215, 0)
	winMsg.TextStrokeTransparency = 0
	winMsg.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	winMsg.TextScaled = true
	winMsg.Font = Enum.Font.GothamBold
	winMsg.Text = "+" .. cantidadWins .. " Wins!"
	winMsg.BorderSizePixel = 0
	winMsg.Parent = winMsgGui

	task.wait(3)
	winMsgGui:Destroy()

	desactivarCamara()
	resetearColores()

	local spawnLocation = workspace:FindFirstChild("SpawnPoint")
	if spawnLocation then
		Estado.lastSafePlatform = parts[1]
		Estado.lastReachedIndex = 1
		actualizarCielo(1)
		if Estado.nivelLabel then Estado.nivelLabel.Text = "1" end
		hrp.CFrame = CFrame.new(spawnLocation.Position + Vector3.new(0, 3, 0))
	end


	if sonidoCheemGod then sonidoCheemGod:Destroy() end

	-- Restaurar cielo original
	if cheemGodSkyClon then cheemGodSkyClon:Destroy() end
	if skyOriginalCheem then skyOriginalCheem.Parent = lighting end


	humanoid.WalkSpeed = 23
	humanoid.JumpHeight = 12
	Estado.isMoving = false
	currentDirection = 0
	currentCantidadOriginal = 0
	currentMovimientosRestantes = 0

	-- Se acabo la cinematica: el HUD vuelve como estaba.
	devolverPantalla()

	if #Estado.colaEpica > 0 then
		local siguiente = table.remove(Estado.colaEpica, 1)
		if siguiente == "win" then
			task.spawn(function() donacionWinEpica("") end)
		elseif siguiente == "quitar" then
			task.spawn(function() donacionQuitarWin("") end)
		elseif siguiente == "dio" then
			task.spawn(donacionDioEpica)
		elseif siguiente == "cheemgod" then
			task.spawn(function() donacionCheemGod("", 4) end)
		elseif siguiente == "cheemgod10" then
			task.spawn(function() donacionCheemGod("", 10) end)
		elseif siguiente == "cheemgod30" then
			task.spawn(function() donacionCheemGod("", 30) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "cheemgod" then
			task.spawn(function() donacionCheemGod(siguiente.nombre, 4) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "cheemgod10" then
			task.spawn(function() donacionCheemGod(siguiente.nombre, 10) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "cheemgod30" then
			task.spawn(function() donacionCheemGod(siguiente.nombre, 30) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "win" then
			task.spawn(function() donacionWinEpica(siguiente.nombre) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "quitar" then
			task.spawn(function() donacionQuitarWin(siguiente.nombre, 1) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "quitar4" then
			task.spawn(function() donacionGatoBotas(siguiente.nombre, 4) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "quitar10" then
			task.spawn(function() donacionGatoBotas(siguiente.nombre, 10) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "quitar30" then
			task.spawn(function() donacionGatoBotas(siguiente.nombre, 30) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "ruleta" then
			task.spawn(function() ejecutarRuleta(siguiente.nombre) end)
		elseif type(siguiente) == "table" and siguiente.cantidad then
			Estado.currentNombreDonante = siguiente.nombre or ""
			task.spawn(function() moverNiveles(siguiente.cantidad) end)
		elseif type(siguiente) == "number" then
			task.spawn(function() moverNiveles(siguiente) end)
		end
	end
end
-- === DONACION GATO CON BOTAS (-wins variable: 4/10/30) ===
donacionGatoBotas = function(nombreDonante, cantidadWins)
	if Estado.isMoving then return end
	Estado.isMoving = true
	-- Cinematica: fuera el HUD, que solo quede el contador de wins.
	local devolverPantalla = limpiarPantalla()
	cantidadWins = cantidadWins or 4

	local character = player.Character or player.CharacterAdded:Wait()
	local hrp = character:WaitForChild("HumanoidRootPart")
	local humanoid = character:WaitForChild("Humanoid")
	local parts = getPlatforms()
	local rs = game:GetService("ReplicatedStorage")

	humanoid.WalkSpeed = 0
	humanoid.JumpHeight = 0
	hrp.Anchored = true

	-- Sonido principal (silbido de Death). El id quedo sin poner desde siempre:
	-- "rbxassetid://INGRESA_ID_AQUI" no es un asset, asi que Roblox tiraba un
	-- error de carga en cada donacion. Mientras este vacio no suena nada y no se
	-- intenta bajar nada; al pegar el id de verdad empieza a sonar solo.
	local ID_SILBIDO = ""
	local sonidoSilbido = nil
	if ID_SILBIDO ~= "" then
		sonidoSilbido = Instance.new("Sound")
		sonidoSilbido.SoundId = ID_SILBIDO
		sonidoSilbido.Volume = Estado.volumenDonacion / 100
		sonidoSilbido.Parent = workspace
		sonidoSilbido:Play()
	end
	-- FASE 1: Pantalla a negro PRIMERO, luego mover cámara y revelar lobo

	-- Pantalla negra
	local oscuroGui = Instance.new("ScreenGui")
	oscuroGui.Name = "GatoBotasOscuroGui"
	oscuroGui.ResetOnSpawn = false
	oscuroGui.IgnoreGuiInset = true
	oscuroGui.DisplayOrder = 100
	oscuroGui.Parent = player.PlayerGui

	local oscuroFrame = Instance.new("Frame")
	oscuroFrame.Size = UDim2.new(1, 0, 1, 0)
	oscuroFrame.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	oscuroFrame.BackgroundTransparency = 1
	oscuroFrame.BorderSizePixel = 0
	oscuroFrame.Parent = oscuroGui

	-- 1) Oscurecer pantalla
	local oscurecerTotal = 1.5
	local oscurecerInicio = tick()
	while true do
		local elapsed = tick() - oscurecerInicio
		local alpha = math.min(elapsed / oscurecerTotal, 1)
		oscuroFrame.BackgroundTransparency = 1 - alpha
		task.wait()
		if alpha >= 1 then break end
	end

	-- 2) Crear label del subtítulo (sobre la pantalla negra)
	local textoLabel = Instance.new("TextLabel")
	textoLabel.Size = UDim2.new(0, 800, 0, 80)
	textoLabel.Position = UDim2.new(0.5, -400, 0.75, 0)
	textoLabel.BackgroundTransparency = 1
	textoLabel.TextColor3 = Color3.fromRGB(255, 50, 50)
	textoLabel.TextStrokeTransparency = 0
	textoLabel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	textoLabel.TextScaled = true
	textoLabel.Font = Enum.Font.GothamBold
	textoLabel.Text = ""
	textoLabel.Parent = oscuroGui

	local nombreCorto = nombreDonante or ""
	local textoCompleto = "Escuchas el silbido... " .. nombreCorto .. " trajo a la muerte"

	-- 3) Escribir texto letra por letra
	for i = 1, #textoCompleto do
		textoLabel.Text = string.sub(textoCompleto, 1, i)
		task.wait(0.05)
	end

	-- 4) Mantener visible un momento
	task.wait(1.5)

	-- 5) Borrar texto letra por letra (efecto inverso)
	for i = #textoCompleto, 0, -1 do
		textoLabel.Text = string.sub(textoCompleto, 1, i)
		task.wait(0.04)
	end
	textoLabel:Destroy()
	-- 6) Spawnear DeathWolf en el punto vacío (todavía en pantalla negra)
	local spawnPoint = workspace:FindFirstChild("SpawnPoint")
	local puntoVacio = spawnPoint.Position + Vector3.new(700, 0, 0)

	-- Lobo posicionado y cámara apuntando directo a su cara (modelo R5)
	local posLobo = puntoVacio + Vector3.new(0, 2, 0)
	-- Cámara al frente del lobo, a la altura de su cara (R5 = más bajo que R15)
	local alturaCara = 2.5
	local distanciaCam = 3
	local camPosLobo = posLobo + Vector3.new(0, alturaCara, distanciaCam)
	local camCFrameLobo = CFrame.new(camPosLobo, posLobo + Vector3.new(0, alturaCara, 0))

	local deathWolf = rs:FindFirstChild("DeathWolf")
	local clonDeathWolf = nil
	if deathWolf then
		clonDeathWolf = deathWolf:Clone()
		clonDeathWolf.Name = "DeathWolfCinematica"
		for _, desc in ipairs(clonDeathWolf:GetDescendants()) do
			if desc:IsA("JointInstance") then
				desc:Destroy()
			elseif desc:IsA("Script") or desc:IsA("LocalScript") then
				desc.Enabled = false
			elseif desc:IsA("BasePart") then
				desc.Anchored = true
				desc.CanCollide = false
			end
		end
		clonDeathWolf.Parent = workspace
		clonDeathWolf:PivotTo(CFrame.lookAt(posLobo, camPosLobo))
	end

	-- 7) Cámara enfoca a Mai mientras se desvanece la pantalla negra
	camera.CameraType = Enum.CameraType.Scriptable
	-- Cámara apuntando a la cara de Mai (de frente, un poco cerca para verla asustada)
	local function actualizarCamMai()
		local maiPos = hrp.Position
		local lookVec = hrp.CFrame.LookVector
		-- Cámara delante de Mai, mirándola a la cara
		local camPos = maiPos + (lookVec * 5) + Vector3.new(0, 1.5, 0)
		camera.CFrame = CFrame.new(camPos, maiPos + Vector3.new(0, 2.5, 0))
	end
	actualizarCamMai()

	-- 8) Desvanecer pantalla negra hasta semi-oscuro mostrando a Mai
	local oscuridadFinal = 0.55
	local quitarOscuroTotal = 1.5
	local quitarOscuroInicio = tick()
	while true do
		local elapsed = tick() - quitarOscuroInicio
		local alpha = math.min(elapsed / quitarOscuroTotal, 1)
		oscuroFrame.BackgroundTransparency = alpha * oscuridadFinal
		actualizarCamMai()
		task.wait()
		if alpha >= 1 then break end
	end

	-- 9) Mantener cámara en Mai un momento (que se vea su expresión asustada)
	local mostrarMaiInicio = tick()
	while tick() - mostrarMaiInicio < 1.2 do
		actualizarCamMai()
		task.wait()
	end

	-- 10) PARPADEO: flash blanco rápido para "cortar" la transición
	local flashFrame = Instance.new("Frame")
	flashFrame.Size = UDim2.new(1, 0, 1, 0)
	flashFrame.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	flashFrame.BackgroundTransparency = 1
	flashFrame.BorderSizePixel = 0
	flashFrame.ZIndex = 5
	flashFrame.Parent = oscuroGui

	-- Flash sube rápido
	local flashSubirTotal = 0.08
	local flashSubirInicio = tick()
	while true do
		local elapsed = tick() - flashSubirInicio
		local alpha = math.min(elapsed / flashSubirTotal, 1)
		flashFrame.BackgroundTransparency = 1 - alpha
		task.wait()
		if alpha >= 1 then break end
	end

	-- DURANTE EL FLASH BLANCO: cambiar cámara al lobo (corte invisible)
	camera.CFrame = camCFrameLobo

	-- Flash baja rápido revelando al lobo
	local flashBajarTotal = 0.15
	local flashBajarInicio = tick()
	while true do
		local elapsed = tick() - flashBajarInicio
		local alpha = math.min(elapsed / flashBajarTotal, 1)
		flashFrame.BackgroundTransparency = alpha
		camera.CFrame = camCFrameLobo
		task.wait()
		if alpha >= 1 then break end
	end
	flashFrame:Destroy()

	-- 11) Mostrar al lobo en ambiente oscuro por unos segundos
	local mostrarInicio = tick()
	while tick() - mostrarInicio < 3 do
		camera.CFrame = camCFrameLobo
		task.wait()
	end

	-- 12) FLASH BLANCO de transición (antes de aparecer la persecución)
	local flashFrame2 = Instance.new("Frame")
	flashFrame2.Size = UDim2.new(1, 0, 1, 0)
	flashFrame2.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	flashFrame2.BackgroundTransparency = 1
	flashFrame2.BorderSizePixel = 0
	flashFrame2.ZIndex = 5
	flashFrame2.Parent = oscuroGui

	-- Flash sube rápido
	local flash2SubirTotal = 0.08
	local flash2SubirInicio = tick()
	while true do
		local elapsed = tick() - flash2SubirInicio
		local alpha = math.min(elapsed / flash2SubirTotal, 1)
		flashFrame2.BackgroundTransparency = 1 - alpha
		task.wait()
		if alpha >= 1 then break end
	end

	-- DURANTE EL FLASH BLANCO: destruir lobo y limpiar oscuro (corte invisible)
	if clonDeathWolf then clonDeathWolf:Destroy() clonDeathWolf = nil end
	oscuroFrame.BackgroundTransparency = 1

	-- Flash baja rápido revelando la nueva escena
	local flash2BajarTotal = 0.15
	local flash2BajarInicio = tick()
	while true do
		local elapsed = tick() - flash2BajarInicio
		local alpha = math.min(elapsed / flash2BajarTotal, 1)
		flashFrame2.BackgroundTransparency = alpha
		task.wait()
		if alpha >= 1 then break end
	end
	flashFrame2:Destroy()
	oscuroGui:Destroy()

	-- FASE 2: Posicionar lobo lejos, Boots cerca, cámara enfocando a ambos

	-- Lobo: 15 plataformas adelante de Mai
	local indiceLoboInicio = math.min(Estado.lastReachedIndex + 15, #parts)
	local plataformaLoboInicio = parts[indiceLoboInicio]

	local loboCaminando = nil
	if deathWolf and plataformaLoboInicio then
		loboCaminando = deathWolf:Clone()
		loboCaminando.Name = "DeathWolfPersecucion"
		for _, desc in ipairs(loboCaminando:GetDescendants()) do
			if desc:IsA("JointInstance") then
				desc:Destroy()
			elseif desc:IsA("Script") or desc:IsA("LocalScript") then
				desc.Enabled = false
			elseif desc:IsA("BasePart") then
				desc.Anchored = true
				desc.CanCollide = false
			end
		end
		loboCaminando.Parent = workspace

		local posInicioLobo = plataformaLoboInicio.Position + Vector3.new(0, 5, 0)
		loboCaminando:PivotTo(CFrame.lookAt(posInicioLobo, hrp.Position))

		-- Aura de maldad (partículas oscuras)
		local parteCentral = loboCaminando:FindFirstChildWhichIsA("BasePart", true)
		if parteCentral then
			local aura = Instance.new("ParticleEmitter")
			aura.Name = "AuraMaldad"
			aura.Texture = "rbxassetid://243660364"
			aura.Color = ColorSequence.new(Color3.fromRGB(80, 0, 100))
			aura.Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.5, 2.5),
				NumberSequenceKeypoint.new(1, 0)
			})
			aura.Lifetime = NumberRange.new(1.5, 2.5)
			aura.Rate = 25
			aura.Speed = NumberRange.new(1, 3)
			aura.SpreadAngle = Vector2.new(180, 180)
			aura.LockedToPart = false
			aura.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.3),
				NumberSequenceKeypoint.new(0.7, 0.5),
				NumberSequenceKeypoint.new(1, 1)
			})
			aura.LightEmission = 0.2
			aura.Parent = parteCentral

			-- Luz roja siniestra
			local luz = Instance.new("PointLight")
			luz.Color = Color3.fromRGB(150, 0, 0)
			luz.Range = 15
			luz.Brightness = 2
			luz.Parent = parteCentral
		end
	end

	-- Boots: 4 plataformas antes del lobo (es decir, 11 plataformas adelante de Mai)
	local indiceBoots = math.min(Estado.lastReachedIndex + 11, #parts)
	local plataformaBoots = parts[indiceBoots]

	local boots = rs:FindFirstChild("Boots")
	local clonBoots = nil
	if boots and plataformaBoots then
		clonBoots = boots:Clone()
		clonBoots.Name = "BootsCinematica"
		for _, desc in ipairs(clonBoots:GetDescendants()) do
			if desc:IsA("Script") or desc:IsA("LocalScript") then
				desc.Enabled = false
			elseif desc:IsA("BasePart") then
				desc.Anchored = true
				desc.CanCollide = false
			end
		end
		clonBoots.Parent = workspace

		-- Tamaño correcto
		clonBoots:ScaleTo(0.15)

		-- Posicionar a Boots sobre la plataforma, mirando al lobo
		local posBoots = plataformaBoots.Position + Vector3.new(0, 3, 0)
		local posLoboMirar = plataformaLoboInicio.Position + Vector3.new(0, 3, 0)
		clonBoots:PivotTo(CFrame.lookAt(posBoots, posLoboMirar) * CFrame.Angles(math.rad(-90), math.rad(180), math.rad(-90)))

		-- Nombre del donante en Boots
		if nombreDonante and nombreDonante ~= "" then
			local billNombre = Instance.new("BillboardGui")
			billNombre.Name = "NombreDonanteGui"
			billNombre.Size = UDim2.new(0, 200, 0, 40)
			billNombre.StudsOffset = Vector3.new(0, 5, 0)
			billNombre.AlwaysOnTop = true
			billNombre.MaxDistance = 200
			local lblNombre = Instance.new("TextLabel")
			lblNombre.Size = UDim2.new(1, 0, 1, 0)
			lblNombre.BackgroundTransparency = 1
			lblNombre.TextColor3 = Color3.fromRGB(255, 255, 100)
			lblNombre.TextStrokeTransparency = 0
			lblNombre.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
			lblNombre.TextScaled = true
			lblNombre.Font = Enum.Font.GothamBold
			lblNombre.Text = nombreDonante
			lblNombre.Parent = billNombre
			if clonBoots.PrimaryPart then
				billNombre.Parent = clonBoots.PrimaryPart
			end
		end
	end

	-- Cámara: travelling desde Mai hacia Boots, enfocando al lobo todo el tiempo
	-- Usa una variable para controlar dónde está la cámara
	local seguirBoots = false  -- al inicio enfocamos desde Mai

	local camPersecucionConnection = RunService.RenderStepped:Connect(function()
		if loboCaminando then
			local posLobo = loboCaminando:GetPivot().Position
			if seguirBoots and clonBoots then
				-- Modo final: cámara cerca de Boots mostrando lobo al fondo
				local posBoots = clonBoots:GetPivot().Position
				local dirHaciaLobo = (posLobo - posBoots).Unit
				local camPos = posBoots - (dirHaciaLobo * 8) + Vector3.new(0, 4, 0) + (hrp.CFrame.RightVector * 5)
				camera.CFrame = CFrame.new(camPos, posLobo + Vector3.new(0, 2, 0))
			end
		end
	end)

	-- Punto de inicio: cámara DETRÁS de Mai (estilo "sobre el hombro"), mirando hacia Boots
	local posCamInicio = hrp.Position 
		+ (hrp.CFrame.LookVector * -6)   -- detrás de Mai
		+ Vector3.new(0, 5, 0)            -- altura del hombro/cabeza
		+ (hrp.CFrame.RightVector * 2)    -- ligeramente al costado derecho
	-- Mira hacia donde está Boots (que está adelante, mirando al lobo)
	local posBootsLook = clonBoots and clonBoots:GetPivot().Position or (hrp.Position + hrp.CFrame.LookVector * 50)
	camera.CFrame = CFrame.new(posCamInicio, posBootsLook + Vector3.new(0, 1, 0))

	-- Pausa breve para que se aprecie la perspectiva de Mai viendo a Boots
	task.wait(0.8)

	-- Travelling: avanzar desde detrás de Mai hasta cerca de Boots
	if clonBoots and loboCaminando then
		local camInicio = camera.CFrame
		local travelDuration = 3  -- duración del movimiento de cámara
		local travelInicio = tick()

		while true do
			local elapsed = tick() - travelInicio
			local alpha = math.min(elapsed / travelDuration, 1)
			-- Easing suave (acelera y desacelera)
			local eased = alpha < 0.5 
				and 2 * alpha * alpha 
				or 1 - math.pow(-2 * alpha + 2, 2) / 2

			-- Destino: cerca de Boots con el lobo al fondo
			local posBoots = clonBoots:GetPivot().Position
			local posLobo = loboCaminando:GetPivot().Position
			local dirHaciaLobo = (posLobo - posBoots).Unit
			local camDestino = posBoots - (dirHaciaLobo * 8) + Vector3.new(0, 4, 0) + (hrp.CFrame.RightVector * 5)
			local camDestinoCFrame = CFrame.new(camDestino, posLobo + Vector3.new(0, 2, 0))

			-- Lerp entre la posición inicial y el destino
			camera.CFrame = camInicio:Lerp(camDestinoCFrame, eased)

			task.wait()
			if alpha >= 1 then break end
		end
	end

	-- Activar modo "seguir Boots" para que la cámara quede fija ahí
	seguirBoots = true

	-- Mantener la toma final 1.5 segundos antes de empezar la huida
	task.wait(1.5)

	-- FASE 3: Boots corre desde su plataforma hasta Mai
	humanoid.WalkSpeed = 0
	hrp.Anchored = true

	-- Bajar wins inmediatamente
	Estado.winsActuales = Estado.winsActuales - cantidadWins
	if Estado.winsLabel then
		Estado.winsLabel.Text = "Wins: " .. Estado.winsActuales .. " / " .. Estado.winsMaximas
		verificarKickCountdown()
	end

	-- Cambiar cámara: continuidad desde el travelling, persecución detrás de Boots
	seguirBoots = false  -- desactivar el modo "fijo en Boots"

	-- Cámara cinematográfica: detrás de Boots manteniendo al lobo al fondo
	local seguirCarrera = true
	camPersecucionConnection:Disconnect()

	-- Capturar la posición ACTUAL de la cámara para empezar desde ahí (sin corte)
	local camPosInicialCarrera = camera.CFrame.Position

	camPersecucionConnection = RunService.RenderStepped:Connect(function()
		if seguirCarrera and clonBoots and hrp and loboCaminando then
			local posBoots = clonBoots:GetPivot().Position
			local posLobo = loboCaminando:GetPivot().Position
			local posMai = hrp.Position

			-- Dirección desde lobo hacia Mai (donde corre Boots)
			local dirCarrera = (posMai - posLobo)
			if dirCarrera.Magnitude > 0.1 then
				dirCarrera = dirCarrera.Unit
				-- Vector perpendicular para colocar la cámara al costado
				local rightCarrera = Vector3.new(-dirCarrera.Z, 0, dirCarrera.X)

				-- Cámara DETRÁS de Boots (entre el lobo y Boots), con elevación
				-- Esto deja: en primer plano Boots, al fondo el lobo persiguiendo
				local camDestino = posBoots
				- (dirCarrera * 9)        -- detrás de Boots (hacia el lobo)
					+ (rightCarrera * 6)      -- al costado para no tapar
					+ Vector3.new(0, 5, 0)    -- elevación moderada

				-- Mira al punto medio entre Boots y Mai (anticipando llegada)
				local puntoMira = posBoots:Lerp(posMai, 0.3) + Vector3.new(0, 1.5, 0)

				-- Lerp suave para evitar saltos bruscos
				local cfDestino = CFrame.new(camDestino, puntoMira)
				camera.CFrame = camera.CFrame:Lerp(cfDestino, 0.1)
			end
		end
	end)

	-- Boots llega hasta Mai en primera persona: de aca en adelante la camara ES
	-- Boots. Antes corria en linea recta 2.5 segundos mientras la camara lo
	-- seguia de atras; ahora salta plataforma por plataforma, sin saltearse
	-- ninguna, y tarda lo que tenga que tardar.
	seguirCarrera = false
	camPersecucionConnection:Disconnect()

	local GB_ALTURA_OJOS = 3.2       -- a que altura del piso van los ojos
	local GB_ALTO_SALTO = 4.5        -- cuanto se eleva en el aire cada salto
	local GB_SEG_SALTO = 0.42        -- lo que dura un salto
	local GB_SEG_ATERRIZAJE = 0.12   -- el golpe al caer, antes del siguiente
	local GB_BAJADA = 0.9            -- cuanto se hunde la camara al aterrizar
	local GB_LADEO = 3.5             -- grados que se inclina la cabeza en el aire
	local GB_MIRA_ADELANTE = 2       -- a cuantas plataformas mira mientras corre
	local GB_SEG_ENTRADA = 0.7       -- el paso de camara de afuera a los ojos
	local GB_SEG_EMPUJON = 0.22      -- la embestida final contra Mai
	local GB_FRENO = 4               -- a cuantos studs de Mai frena la embestida
	local GB_SEG_IMPACTO = 0.12      -- el instante clavado en el golpe
	local GB_MIRADA_ATRAS = 4        -- a cuantos saltos del final mira hacia atras
	local GB_SEG_MIRADA_ATRAS = 0.9  -- cuanto se queda mirando al lobo
	local GB_LOBO_DETRAS = 5         -- a cuantas plataformas lo persigue al principio
	local GB_LOBO_CERCA = 2          -- a cuantas termina pisandole los talones

	local indiceSalida = math.clamp(Estado.lastReachedIndex + 11, 1, #parts)
	local indiceLlegada = math.clamp(Estado.lastReachedIndex, 1, #parts)

	local function ojosEn(indice)
		local p = parts[math.clamp(indice, 1, #parts)]
		return p.Position + Vector3.new(0, GB_ALTURA_OJOS, 0)
	end

	-- A donde mira en cada tramo: unas plataformas mas adelante mientras haya, y
	-- a Mai cuando ya no queda ninguna de por medio.
	local function miraDesde(indice)
		local objetivo = indice - 1 - GB_MIRA_ADELANTE
		if objetivo <= indiceLlegada then
			return hrp.Position + Vector3.new(0, 2, 0)
		end
		return ojosEn(objetivo)
	end

	-- La cabeza gira con retraso en vez de apuntar de golpe. Y nunca se apunta a
	-- un punto pegado a la camara: CFrame.lookAt revienta si coinciden, asi que
	-- se guarda la ultima direccion buena y se proyecta hacia adelante.
	local miraActual = miraDesde(indiceSalida)
	local ultimaDir = Vector3.new(0, 0, -1)
	local function mirarDesde(pos, objetivo, ladeoAhora)
		miraActual = miraActual:Lerp(objetivo, 0.18)
		local dir = miraActual - pos
		if dir.Magnitude > 0.5 then
			ultimaDir = dir.Unit
		end
		return CFrame.lookAt(pos, pos + ultimaDir * 12) * CFrame.Angles(0, 0, math.rad(ladeoAhora))
	end

	-- El lobo persigue SIEMPRE por detras de la camara, y se va acercando. Antes
	-- apuntaba a una plataforma fija adelante de Mai, que esta justo en el camino
	-- de los saltos: terminaba parado en medio y se lo cruzaba de frente.
	-- avance va de 0 a 1 a lo largo del recorrido y es lo que lo acerca.
	local function avanzarLobo(indiceCamara, avance)
		if loboCaminando and loboCaminando.Parent then
			local separacion = GB_LOBO_DETRAS + (GB_LOBO_CERCA - GB_LOBO_DETRAS) * math.clamp(avance, 0, 1)
			local platObjetivo = parts[math.clamp(math.floor(indiceCamara + separacion + 0.5), 1, #parts)]
			if platObjetivo then
				local destino = platObjetivo.Position + Vector3.new(0, 5, 0)
				local actual = loboCaminando:GetPivot().Position
				local bamboleo = math.sin(tick() * 5) * 0.3
				loboCaminando:PivotTo(CFrame.lookAt(actual:Lerp(destino, 0.06) + Vector3.new(0, bamboleo, 0), hrp.Position))
			end
		end
	end

	-- Donde esta el lobo ahora, para poder girar la cabeza y verlo. Sin lobo, se
	-- mira igual hacia atras, por donde se vino.
	local function posDelLobo()
		if loboCaminando and loboCaminando.Parent then
			return loboCaminando:GetPivot().Position + Vector3.new(0, 2, 0)
		end
		return ojosEn(indiceSalida)
	end

	-- Entrada: la camara se mete en la cabeza de Boots desde donde haya quedado.
	do
		local desdeCF = camera.CFrame
		local inicio = tick()
		while true do
			local t = math.min((tick() - inicio) / GB_SEG_ENTRADA, 1)
			local suave = t * t * (3 - 2 * t)
			local destino = mirarDesde(ojosEn(indiceSalida), miraDesde(indiceSalida), 0)
			camera.CFrame = desdeCF:Lerp(destino, suave)
			avanzarLobo(indiceSalida, 0)
			if t >= 1 then break end
			task.wait()
		end
	end
	-- Ya somos Boots: el modelo sobra y ademas taparia la camara.
	if clonBoots then
		clonBoots:Destroy()
		clonBoots = nil
	end

	-- Un salto por plataforma. Frena en la plataforma ANTERIOR a la de Mai: si
	-- llegara a la suya, el ultimo salto aterriza encima de ella y la embestida
	-- sale desde adentro, que es lo que se veia como un traspaso.
	local totalSaltos = indiceSalida - (indiceLlegada + 1)
	local saltoActual = 0
	local ladeo = 1
	for indice = indiceSalida, indiceLlegada + 2, -1 do
		saltoActual = saltoActual + 1
		local avance = (totalSaltos > 0) and (saltoActual / totalSaltos) or 1
		local miraAtras = ((totalSaltos - saltoActual) == GB_MIRADA_ATRAS)
		local desde = ojosEn(indice)
		local hasta = ojosEn(indice - 1)
		local objetivo = miraDesde(indice)
		if miraAtras then
			objetivo = posDelLobo()
		end
		local inicio = tick()
		while true do
			local t = math.min((tick() - inicio) / GB_SEG_SALTO, 1)
			-- parabola: cero en los dos extremos y el alto justo en el medio
			local pos = desde:Lerp(hasta, t) + Vector3.new(0, GB_ALTO_SALTO * 4 * t * (1 - t), 0)
			camera.CFrame = mirarDesde(pos, miraAtras and posDelLobo() or objetivo, GB_LADEO * ladeo * math.sin(t * math.pi))
			avanzarLobo(indice, avance)
			if t >= 1 then break end
			task.wait()
		end
		-- El golpe al aterrizar. Sin esto los saltos se sienten flotando.
		local inicioAt = tick()
		while true do
			local t = math.min((tick() - inicioAt) / GB_SEG_ATERRIZAJE, 1)
			local pos = hasta - Vector3.new(0, GB_BAJADA * math.sin(t * math.pi), 0)
			camera.CFrame = mirarDesde(pos, miraAtras and posDelLobo() or objetivo, 0)
			avanzarLobo(indice - 1, avance)
			if t >= 1 then break end
			task.wait()
		end
		-- El vistazo hacia atras: se queda quieto mirando como el lobo le gana
		-- terreno, y recien despues sigue.
		if miraAtras then
			local inicioMirada = tick()
			while true do
				local t = math.min((tick() - inicioMirada) / GB_SEG_MIRADA_ATRAS, 1)
				camera.CFrame = mirarDesde(hasta, posDelLobo(), 0)
				avanzarLobo(indice - 1, avance)
				if t >= 1 then break end
				task.wait()
			end
		end
		-- La cabeza se inclina para el otro lado en el salto siguiente, como los pasos.
		ladeo = -ladeo
	end

	-- La embestida: se abalanza sobre Mai desde la plataforma de atras y frena a
	-- GB_FRENO studs, para empujarla y no atravesarla. Despues se clava un
	-- instante en el golpe, que es lo que lo hace leer como impacto.
	do
		local objetivo = hrp.Position + Vector3.new(0, 2, 0)
		local desde = camera.CFrame.Position
		local hacia = objetivo
		local dir = objetivo - desde
		if dir.Magnitude > GB_FRENO then
			hacia = objetivo - dir.Unit * GB_FRENO
		end
		local inicio = tick()
		while true do
			local t = math.min((tick() - inicio) / GB_SEG_EMPUJON, 1)
			camera.CFrame = mirarDesde(desde:Lerp(hacia, t * t), objetivo, 0)
			if t >= 1 then break end
			task.wait()
		end
		local inicioImpacto = tick()
		while tick() - inicioImpacto < GB_SEG_IMPACTO do
			camera.CFrame = mirarDesde(hacia, objetivo, 0)
			task.wait()
		end
	end

	-- FASE 4: Boots empuja a Mai - vuela rápido hacia atrás recorriendo plataformas (estilo +1 win pero al revés)
	seguirCarrera = false
	camPersecucionConnection:Disconnect()

	-- IMPORTANTE: desanclar Mai para que se pueda mover (la FASE 3 la dejó anclada)
	hrp.Anchored = false

	-- Cámara cinemática siguiendo a Mai (como activarCamara pero hacia atrás)
	camPersecucionConnection = RunService.RenderStepped:Connect(function()
		if hrp then
			local rightVector = hrp.CFrame.RightVector
			local upVector = Vector3.new(0, 1, 0)
			local camPos = hrp.Position
				+ (rightVector * 15)
				+ (upVector * 10)
				+ (hrp.CFrame.LookVector * -10)
			camera.CFrame = CFrame.new(camPos, hrp.Position + Vector3.new(0, 2, 0))
		end
	end)

	-- Mai vuela hacia atrás hasta el spawn (plataforma 1)
	local indiceFinal = 1
	local durationPerStep = 0.01  -- mismo valor que donacionWinEpica
	local i = Estado.lastReachedIndex - 1

	while i >= indiceFinal do
		local platform = parts[i]
		if platform then
			local targetPosition = platform.Position + Vector3.new(0, 4, 0)
			-- Look hacia adelante (hacia donde estaba antes, mantiene orientación normal)
			local nextIndex = math.min(i + 1, #parts)
			local nextPlatform = parts[nextIndex]
			local lookPos
			if nextPlatform then
				lookPos = Vector3.new(
					nextPlatform.Position.X,
					targetPosition.Y,
					nextPlatform.Position.Z
				)
			else
				lookPos = targetPosition + hrp.CFrame.LookVector * 5
			end
			local targetCFrame = CFrame.lookAt(targetPosition, lookPos)

			local startCFrame = hrp.CFrame
			local elapsed = 0
			while elapsed < durationPerStep do
				elapsed = elapsed + task.wait()
				local alpha = math.min(elapsed / durationPerStep, 1)
				hrp.CFrame = startCFrame:Lerp(targetCFrame, alpha)
			end
			hrp.CFrame = targetCFrame

			Estado.lastSafePlatform = platform
			Estado.lastReachedIndex = i
			if Estado.nivelLabel then Estado.nivelLabel.Text = tostring(i) end
			descolorearDesde(i)
		end
		i = i - 1
	end

	-- Pausa breve y teleport final al spawn
	task.wait(0.3)

	-- Teleportar a Mai al SpawnPoint exacto (igual que las otras donaciones negativas)
	local spawnLocation = workspace:FindFirstChild("SpawnPoint")
	if spawnLocation then
		Estado.lastSafePlatform = parts[1]
		Estado.lastReachedIndex = 1
		actualizarCielo(1)
		if Estado.nivelLabel then Estado.nivelLabel.Text = "1" end
		hrp.CFrame = CFrame.new(spawnLocation.Position + Vector3.new(0, 3, 0))
	end

	resetearColores()
	task.wait(0.3)

	-- Limpiar todo
	camPersecucionConnection:Disconnect()
	if loboCaminando then loboCaminando:Destroy() end
	if clonBoots then clonBoots:Destroy() end
	if sonidoSilbido then sonidoSilbido:Destroy() end

	-- Mensaje final
	local msgGui = Instance.new("ScreenGui")
	msgGui.Name = "GatoBotasMsgGui"
	msgGui.ResetOnSpawn = false
	msgGui.Parent = player.PlayerGui

	local msg = Instance.new("TextLabel")
	msg.Size = UDim2.new(0, 500, 0, 100)
	msg.Position = UDim2.new(0.5, -250, 0.4, 0)
	msg.BackgroundTransparency = 0.3
	msg.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	msg.TextColor3 = Color3.fromRGB(255, 50, 50)
	msg.TextStrokeTransparency = 0
	msg.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	msg.TextScaled = true
	msg.Font = Enum.Font.GothamBold
	msg.Text = "-" .. cantidadWins .. " WINS gracias " .. (nombreDonante or "")
	msg.BorderSizePixel = 0
	msg.Parent = msgGui

	task.wait(2)
	msgGui:Destroy()

	desactivarCamara()
	hrp.Anchored = false
	humanoid.WalkSpeed = 23
	humanoid.JumpHeight = 12
	Estado.isMoving = false
	currentDirection = 0
	currentCantidadOriginal = 0
	currentMovimientosRestantes = 0

	-- Procesar cola epica
	-- Se acabo la cinematica: el HUD vuelve como estaba.
	devolverPantalla()

	if #Estado.colaEpica > 0 then
		local siguiente = table.remove(Estado.colaEpica, 1)
		if siguiente == "win" then
			task.spawn(function() donacionWinEpica("") end)
		elseif siguiente == "quitar" then
			task.spawn(function() donacionQuitarWin("") end)
		elseif siguiente == "dio" then
			task.spawn(donacionDioEpica)
		elseif siguiente == "cheemgod" then
			task.spawn(function() donacionCheemGod("", 4) end)
		elseif siguiente == "cheemgod10" then
			task.spawn(function() donacionCheemGod("", 10) end)
		elseif siguiente == "cheemgod30" then
			task.spawn(function() donacionCheemGod("", 30) end)
		elseif siguiente == "gatobotas" then
			task.spawn(function() donacionGatoBotas("", 4) end)
		elseif siguiente == "gatobotas10" then
			task.spawn(function() donacionGatoBotas("", 10) end)
		elseif siguiente == "gatobotas30" then
			task.spawn(function() donacionGatoBotas("", 30) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "gatobotas" then
			task.spawn(function() donacionGatoBotas(siguiente.nombre, 4) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "gatobotas10" then
			task.spawn(function() donacionGatoBotas(siguiente.nombre, 10) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "gatobotas30" then
			task.spawn(function() donacionGatoBotas(siguiente.nombre, 30) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "cheemgod" then
			task.spawn(function() donacionCheemGod(siguiente.nombre, 4) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "cheemgod10" then
			task.spawn(function() donacionCheemGod(siguiente.nombre, 10) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "cheemgod30" then
			task.spawn(function() donacionCheemGod(siguiente.nombre, 30) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "win" then
			task.spawn(function() donacionWinEpica(siguiente.nombre) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "quitar" then
			task.spawn(function() donacionQuitarWin(siguiente.nombre, 1) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "quitar4" then
			task.spawn(function() donacionGatoBotas(siguiente.nombre, 4) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "quitar10" then
			task.spawn(function() donacionGatoBotas(siguiente.nombre, 10) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "quitar30" then
			task.spawn(function() donacionGatoBotas(siguiente.nombre, 30) end)
		elseif type(siguiente) == "table" and siguiente.tipo == "ruleta" then
			task.spawn(function() ejecutarRuleta(siguiente.nombre) end)
		elseif type(siguiente) == "table" and siguiente.cantidad then
			Estado.currentNombreDonante = siguiente.nombre or ""
			task.spawn(function() moverNiveles(siguiente.cantidad) end)
		elseif type(siguiente) == "number" then
			task.spawn(function() moverNiveles(siguiente) end)
		end
	end
end
-- === RULETA DE DONACION ===
local colaRuletasPendientes = {}

local premiosRuleta = {
	{nombre = "+3", cantidad = 3, imagen = "rbxassetid://100549755903436", peso = 31.25},
	{nombre = "-3", cantidad = -3, imagen = "rbxassetid://96507842622452", peso = 31.25},
	{nombre = "+30", cantidad = 30, imagen = "rbxassetid://99407562721028", peso = 10},
	{nombre = "-30", cantidad = -30, imagen = "rbxassetid://75038452957053", peso = 10},
	{nombre = "+80", cantidad = 80, imagen = "rbxassetid://134952585226393", peso = 6.25},
	{nombre = "-80", cantidad = -80, imagen = "rbxassetid://97734759183852", peso = 6.25},
	{nombre = "+300", cantidad = 300, imagen = "rbxassetid://128481482662550", peso = 2.5},
	{nombre = "-300", cantidad = -300, imagen = "rbxassetid://136828306704086", peso = 2.5},
}

local function elegirPremio()
	local total = 0
	for _, p in ipairs(premiosRuleta) do
		total = total + p.peso
	end
	local roll = math.random() * total
	local acumulado = 0
	for _, p in ipairs(premiosRuleta) do
		acumulado = acumulado + p.peso
		if roll <= acumulado then
			return p
		end
	end
	return premiosRuleta[1]
end

ejecutarRuleta = function(nombreRuleta)
	if Estado.ruletaActiva then
		table.insert(colaRuletasPendientes, nombreRuleta or "")
		return
	end
	Estado.ruletaActiva = true

	local premioFinal = elegirPremio()

	-- Crear GUI
	local ruletaGui = Instance.new("ScreenGui")
	ruletaGui.Name = "RuletaGui"
	ruletaGui.ResetOnSpawn = false
	ruletaGui.DisplayOrder = 80
	ruletaGui.Parent = player.PlayerGui

	-- Fondo oscuro
	local fondo = Instance.new("Frame")
	fondo.Size = UDim2.new(0, 620, 0, 180)
	fondo.Position = UDim2.new(0.5, -310, 0.5, -90)
	fondo.BackgroundColor3 = Color3.fromRGB(20, 20, 30)
	fondo.BackgroundTransparency = 0.15
	fondo.BorderSizePixel = 0
	fondo.Parent = ruletaGui

	local bordeRedondeado = Instance.new("UICorner")
	bordeRedondeado.CornerRadius = UDim.new(0, 12)
	bordeRedondeado.Parent = fondo

	-- Nombre del donante arriba
	local nombreLabel = Instance.new("TextLabel")
	nombreLabel.Size = UDim2.new(1, 0, 0, 25)
	nombreLabel.Position = UDim2.new(0, 0, 0, 5)
	nombreLabel.BackgroundTransparency = 1
	nombreLabel.TextColor3 = Color3.fromRGB(255, 215, 0)
	nombreLabel.TextStrokeTransparency = 0
	nombreLabel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	nombreLabel.TextScaled = true
	nombreLabel.Font = Enum.Font.GothamBold
	nombreLabel.Text = "Guao o Miau"
	nombreLabel.Parent = fondo
	-- Nombre del donante a la derecha (o solo "Gracias" si Mai oculto el nombre)
	local mostrarGracias = Estado.ocultarNombreRuleta or (nombreRuleta and nombreRuleta ~= "")
	if mostrarGracias then
		local graciasLabel = Instance.new("TextLabel")
		graciasLabel.Size = UDim2.new(0, 200, 0, 25)
		graciasLabel.Position = UDim2.new(1, -210, 0, 5)
		graciasLabel.BackgroundTransparency = 1
		graciasLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
		graciasLabel.TextStrokeTransparency = 0
		graciasLabel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
		graciasLabel.TextScaled = true
		graciasLabel.Font = Enum.Font.GothamBold
		if Estado.ocultarNombreRuleta then
			graciasLabel.Text = "Gracias"
		else
			graciasLabel.Text = "Gracias " .. nombreRuleta
		end
		graciasLabel.TextXAlignment = Enum.TextXAlignment.Right
		graciasLabel.Parent = fondo
	end

	-- Texto SPINNING / resultado
	local estadoLabel = Instance.new("TextLabel")
	estadoLabel.Size = UDim2.new(1, 0, 0, 20)
	estadoLabel.Position = UDim2.new(0, 0, 0, 28)
	estadoLabel.BackgroundTransparency = 1
	estadoLabel.TextColor3 = Color3.fromRGB(255, 100, 100)
	estadoLabel.TextStrokeTransparency = 0
	estadoLabel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	estadoLabel.TextScaled = true
	estadoLabel.Font = Enum.Font.GothamBold
	estadoLabel.Text = "SPINNING..."
	estadoLabel.Parent = fondo

	-- Indicador central (flecha)
	local flecha = Instance.new("Frame")
	flecha.Size = UDim2.new(0, 4, 0, 110)
	flecha.Position = UDim2.new(0.5, -2, 0, 50)
	flecha.BackgroundColor3 = Color3.fromRGB(255, 255, 0)
	flecha.BorderSizePixel = 0
	flecha.ZIndex = 10
	flecha.Parent = fondo

	-- Clip frame para las cartas
	local clipFrame = Instance.new("Frame")
	clipFrame.Size = UDim2.new(0, 580, 0, 110)
	clipFrame.Position = UDim2.new(0.5, -290, 0, 52)
	clipFrame.BackgroundTransparency = 1
	clipFrame.ClipsDescendants = true
	clipFrame.Parent = fondo

	-- Crear tira de cartas (muchas repeticiones para simular giro)
	local tira = Instance.new("Frame")
	tira.Size = UDim2.new(0, 0, 1, 0)
	tira.Position = UDim2.new(0, 0, 0, 0)
	tira.BackgroundTransparency = 1
	tira.Parent = clipFrame

	local anchoCard = 90
	local espacioCard = 5
	local totalCards = 60
	local cardsData = {}

	-- Llenar las cartas aleatoriamente, pero poner el premio final en la posición 45
	local posicionGanadora = 45
	for i = 1, totalCards do
		local premio
		if i == posicionGanadora then
			premio = premioFinal
		else
			premio = premiosRuleta[math.random(1, #premiosRuleta)]
		end
		cardsData[i] = premio
	end

	-- Crear las cartas visuales
	for i, premio in ipairs(cardsData) do
		local card = Instance.new("Frame")
		card.Size = UDim2.new(0, anchoCard, 0, 100)
		card.Position = UDim2.new(0, (i - 1) * (anchoCard + espacioCard), 0, 5)
		card.BackgroundColor3 = premio.cantidad > 0 and Color3.fromRGB(80, 45, 55) or Color3.fromRGB(45, 55, 80)
		card.BorderSizePixel = 0
		card.Parent = tira

		local bordeCard = Instance.new("UICorner")
		bordeCard.CornerRadius = UDim.new(0, 8)
		bordeCard.Parent = card

		-- Borde dorado si es el ganador
		if i == posicionGanadora then
			local stroke = Instance.new("UIStroke")
			stroke.Color = Color3.fromRGB(255, 215, 0)
			stroke.Thickness = 0
			stroke.Parent = card
		end

		local imagen = Instance.new("ImageLabel")
		imagen.Size = UDim2.new(0, 60, 0, 60)
		imagen.Position = UDim2.new(0.5, -30, 0, 5)
		imagen.BackgroundTransparency = 1
		imagen.Image = premio.imagen
		imagen.ScaleType = Enum.ScaleType.Fit
		imagen.Parent = card

		local textoCard = Instance.new("TextLabel")
		textoCard.Size = UDim2.new(1, 0, 0, 22)
		textoCard.Position = UDim2.new(0, 0, 1, -24)
		textoCard.BackgroundTransparency = 1
		textoCard.TextColor3 = Color3.fromRGB(255, 255, 255)
		textoCard.TextStrokeTransparency = 0
		textoCard.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
		textoCard.TextScaled = true
		textoCard.Font = Enum.Font.GothamBold
		textoCard.Text = premio.nombre
		textoCard.Parent = card
	end

	-- Ancho total de la tira
	local anchoTotal = totalCards * (anchoCard + espacioCard)
	tira.Size = UDim2.new(0, anchoTotal, 1, 0)

	-- Posición final: centrar la carta ganadora en el medio del clip
	local centroClip = 290
	local posicionFinalX = -((posicionGanadora - 1) * (anchoCard + espacioCard) + anchoCard / 2 - centroClip)

	-- Sonido de tick
	local sonidoTick = Instance.new("Sound")
	sonidoTick.SoundId = "rbxassetid://102282748227216"
	sonidoTick.Volume = 0.3
	sonidoTick.PlaybackSpeed = 2
	sonidoTick.Parent = workspace

	-- Animación de giro
	local duracionTotal = 4
	local inicio = tick()
	local ultimoCardIndex = 0

	while true do
		local elapsed = tick() - inicio
		local alpha = math.min(elapsed / duracionTotal, 1)
		-- Easing: empieza rápido, frena al final
		local eased = 1 - (1 - alpha) * (1 - alpha) * (1 - alpha)

		local posInicio = 0
		local posActual = posInicio + (posicionFinalX - posInicio) * eased
		tira.Position = UDim2.new(0, posActual, 0, 0)

		-- Tick sound cuando pasa una carta
		local cardActual = math.floor(math.abs(posActual) / (anchoCard + espacioCard))
		if cardActual ~= ultimoCardIndex then
			ultimoCardIndex = cardActual
			sonidoTick.PlaybackSpeed = 1.5 + (1 - alpha) * 2
			sonidoTick:Play()
		end

		if alpha >= 1 then break end
		task.wait()
	end

	-- Mostrar ganador
	estadoLabel.Text = premioFinal.nombre .. "!"
	estadoLabel.TextColor3 = Color3.fromRGB(255, 215, 0)

	-- Borde dorado en carta ganadora
	for _, child in ipairs(tira:GetChildren()) do
		if child:IsA("Frame") then
			local stroke = child:FindFirstChildWhichIsA("UIStroke")
			if stroke then
				stroke.Thickness = 3
			end
		end
	end

	sonidoTick:Destroy()

	-- Esperar y cerrar
	task.wait(2.5)
	ruletaGui:Destroy()
	Estado.ruletaActiva = false

	-- Si hay ruletas pendientes, ejecutar la siguiente despues de procesar premio
	local siguienteRuletaNombre = nil
	if #colaRuletasPendientes > 0 then
		siguienteRuletaNombre = table.remove(colaRuletasPendientes, 1)
	end

	-- La mascota resultante de la ruleta NUNCA muestra el nombre del donante
	-- (porque el donante no don\u00f3 esa mascota directamente, sino la ruleta)
	if Estado.isMoving then
		table.insert(Estado.colaEpica, {cantidad = premioFinal.cantidad, nombre = ""})
	else
		Estado.currentNombreDonante = ""
		task.spawn(function() moverNiveles(premioFinal.cantidad) end)
	end

	-- Disparar siguiente ruleta pendiente despues de procesar el premio actual
	if siguienteRuletaNombre then
		task.spawn(function() ejecutarRuleta(siguienteRuletaNombre) end)
	end
end
-- DETECCION DE TECLAS
UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then
		if esperandoTecla and input.UserInputType == Enum.UserInputType.Keyboard then
			local nuevaTecla = input.KeyCode
			local conflicto = nil
			for _, otroKb in ipairs(keybinds) do
				if otroKb ~= esperandoTecla.kb and otroKb.tecla == nuevaTecla then
					conflicto = otroKb
					break
				end
			end
			if conflicto and not esperandoTecla.confirmarConflicto then
				esperandoTecla.boton.Text = "Ya usada!"
				esperandoTecla.boton.BackgroundColor3 = Color3.fromRGB(200, 100, 0)
				esperandoTecla.confirmarConflicto = true
				esperandoTecla.teclaConflicto = nuevaTecla
				esperandoTecla.kbConflicto = conflicto
			elseif conflicto and esperandoTecla.confirmarConflicto and input.KeyCode == esperandoTecla.teclaConflicto then
				esperandoTecla.kbConflicto.tecla = nil
				esperandoTecla.kb.tecla = nuevaTecla
				esperandoTecla.boton.Text = getNombreTecla(nuevaTecla)
				esperandoTecla.boton.BackgroundColor3 = Color3.fromRGB(70, 70, 70)
				esperandoTecla = nil
				if teclasPanelGui then
					teclasPanelGui:Destroy()
					teclasPanelGui = nil
					abrirPanelTeclas()
				end
			else
				esperandoTecla.kb.tecla = nuevaTecla
				esperandoTecla.boton.Text = getNombreTecla(nuevaTecla)
				esperandoTecla.boton.BackgroundColor3 = Color3.fromRGB(70, 70, 70)
				esperandoTecla = nil
			end
		end
		return
	end

	if esperandoTecla and input.UserInputType == Enum.UserInputType.Keyboard then
		local nuevaTecla = input.KeyCode
		local conflicto = nil
		for _, otroKb in ipairs(keybinds) do
			if otroKb ~= esperandoTecla.kb and otroKb.tecla == nuevaTecla then
				conflicto = otroKb
				break
			end
		end
		if conflicto and not esperandoTecla.confirmarConflicto then
			esperandoTecla.boton.Text = "Ya usada!"
			esperandoTecla.boton.BackgroundColor3 = Color3.fromRGB(200, 100, 0)
			esperandoTecla.confirmarConflicto = true
			esperandoTecla.teclaConflicto = nuevaTecla
			esperandoTecla.kbConflicto = conflicto
		elseif conflicto and esperandoTecla.confirmarConflicto and input.KeyCode == esperandoTecla.teclaConflicto then
			esperandoTecla.kbConflicto.tecla = nil
			esperandoTecla.kb.tecla = nuevaTecla
			esperandoTecla.boton.Text = getNombreTecla(nuevaTecla)
			esperandoTecla.boton.BackgroundColor3 = Color3.fromRGB(70, 70, 70)
			esperandoTecla = nil
			if teclasPanelGui then
				teclasPanelGui:Destroy()
				teclasPanelGui = nil
				abrirPanelTeclas()
			end
		else
			esperandoTecla.kb.tecla = nuevaTecla
			esperandoTecla.boton.Text = getNombreTecla(nuevaTecla)
			esperandoTecla.boton.BackgroundColor3 = Color3.fromRGB(70, 70, 70)
			esperandoTecla = nil
		end
		return
	end

	-- Cerrar panel teclas con X
	if input.KeyCode == Enum.KeyCode.X then
		cerrarPanelTeclas()
	end

	-- Buscar que accion corresponde a la tecla presionada
	local accion = nil
	for _, kb in ipairs(keybinds) do
		if kb.tecla == input.KeyCode then
			accion = kb.accion
			break
		end
	end
	if not accion then return end

	-- La misma cuenta que en las donaciones de verdad, asi se puede probar con
	-- las teclas. Las que no son chicas mandan 0 y cortan la racha, igual que alla.
	contarDonacionChica(ACCION_A_DONACION[accion] or 0, "tecla " .. tostring(accion))

	if DIAG_VUELO then
		print(string.format("[VUELO] TECLA %s isMoving=%s dir=%s restantes=%s orig=%s tramos=%d tug=%s choque=%s",
			tostring(accion), tostring(Estado.isMoving), tostring(currentDirection),
			tostring(currentMovimientosRestantes), tostring(currentCantidadOriginal),
			#tramosEnVuelo, tostring(tugOfWarActivo), tostring(choqueActivo)))
	end

	if accion == "pos3" then
		if tugOfWarActivo then
			sumarPoderTug("perro", 3, nombreDonante, false)
		elseif Estado.isMoving then
			if currentDirection == -1 and currentMovimientosRestantes > 0 and currentCantidadOriginal == -3 then
				choqueActivo = true
				choqueCantidadRival = 3
			elseif currentDirection == 1 and currentMovimientosRestantes > 0 and currentCantidadOriginal == 3 and #tramosEnVuelo > 0 then
				-- Misma direccion y mismo tipo: se suma al movimiento en curso en vez
				-- de esperar turno en la cola. Sin esto el choque solo veia los pocos
				-- movimientos del que estaba corriendo, y veinte donaciones acumuladas
				-- perdian contra una sola del otro lado.
				acumularEnVuelo(3, nombreDonante, false)
			else
				table.insert(Estado.colaEpica, 3)
			end
		else
			moverNiveles(3)
		end
	elseif accion == "pos30" then
		if tugOfWarActivo then
			sumarPoderTug("perro", 30, nombreDonante, false)
		elseif Estado.isMoving then
			if currentDirection == -1 and currentMovimientosRestantes > 0 and currentCantidadOriginal == -30 then
				choqueActivo = true
				choqueCantidadRival = 30
			elseif currentDirection == 1 and currentMovimientosRestantes > 0 and currentCantidadOriginal == 30 and #tramosEnVuelo > 0 then
				-- Misma direccion y mismo tipo: se suma al movimiento en curso en vez
				-- de esperar turno en la cola. Sin esto el choque solo veia los pocos
				-- movimientos del que estaba corriendo, y veinte donaciones acumuladas
				-- perdian contra una sola del otro lado.
				acumularEnVuelo(30, nombreDonante, false)
			else
				table.insert(Estado.colaEpica, 30)
			end
		else
			moverNiveles(30)
		end
	elseif accion == "pos80" then
		-- Con barra activa la donacion entra a la pelea en curso sumando poder a
		-- su lado, en vez de encadenar otro choque con mascota nueva.
		if tugOfWarActivo then
			sumarPoderTug("perro", 80, nombreDonante)
		elseif Estado.isMoving then
			if currentDirection == -1 and currentMovimientosRestantes > 0 and currentCantidadOriginal == -80 then
				choqueActivo = true
				choqueCantidadRival = 80
			elseif currentDirection == 1 and currentMovimientosRestantes > 0 and currentCantidadOriginal == 80 and #tramosEnVuelo > 0 then
				-- Misma direccion y mismo tipo: se suma al movimiento en curso en vez
				-- de esperar turno, y el nombre rota cuando le toque su tanda.
				acumularEnVuelo(80, nombreDonante)
			else
				table.insert(Estado.colaEpica, 80)
				diagEncolada("teclado pos80", 80)
			end
		else
			-- El teclado es solo para pruebas: toma el nombre del cuadro
			-- "Nombre donante" para que se vea el cartel igual que en vivo.
			Estado.currentNombreDonante = nombreDonante or ""
			moverNiveles(80)
		end
	elseif accion == "pos300" then
		-- Si hay tug of war 300 activo, sumar al Dog Power en vez de choque encadenado
		if tugOfWarActivo then
			sumarPoderTug("perro", 300, nombreDonante)
		elseif Estado.isMoving then
			if currentDirection == -1 and currentMovimientosRestantes > 0 and (currentCantidadOriginal == -300 or currentCantidadOriginal == -301) then
				choqueActivo = true
				choqueCantidadRival = 300
			elseif currentDirection == 1 and currentMovimientosRestantes > 0 and (currentCantidadOriginal == 300 or currentCantidadOriginal == 301) and #tramosEnVuelo > 0 then
				-- Misma direccion y mismo tipo: se suma al movimiento en curso en vez
				-- de esperar turno, y el nombre rota cuando le toque su tanda.
				acumularEnVuelo(300, nombreDonante)
			else
				table.insert(Estado.colaEpica, 300)
				diagEncolada("teclado pos300", 300)
			end
		else
			-- El teclado es solo para pruebas: toma el nombre del cuadro
			-- "Nombre donante" para que se vea el cartel igual que en vivo.
			Estado.currentNombreDonante = nombreDonante or ""
			moverNiveles(300)
		end
	elseif accion == "win" then
		local nombre = ""
		if #Estado.colaNombresWin > 0 then
			nombre = table.remove(Estado.colaNombresWin, 1)
		end
		if Estado.isMoving then table.insert(Estado.colaEpica, {tipo = "win", nombre = nombre}) else donacionWinEpica(nombre) end
	elseif accion == "neg3" then
		if tugOfWarActivo then
			sumarPoderTug("gato", 3, nombreDonante, false)
		elseif Estado.isMoving then
			if currentDirection == 1 and currentMovimientosRestantes > 0 and currentCantidadOriginal == 3 then
				choqueActivo = true
				choqueCantidadRival = -3
			elseif currentDirection == -1 and currentMovimientosRestantes > 0 and currentCantidadOriginal == -3 and #tramosEnVuelo > 0 then
				-- Misma direccion y mismo tipo: se suma al movimiento en curso en vez
				-- de esperar turno en la cola. Sin esto el choque solo veia los pocos
				-- movimientos del que estaba corriendo, y veinte donaciones acumuladas
				-- perdian contra una sola del otro lado.
				acumularEnVuelo(3, nombreDonante, false)
			else
				table.insert(Estado.colaEpica, -3)
			end
		else
			moverNiveles(-3)
		end
	elseif accion == "neg30" then
		if tugOfWarActivo then
			sumarPoderTug("gato", 30, nombreDonante, false)
		elseif Estado.isMoving then
			if currentDirection == 1 and currentMovimientosRestantes > 0 and currentCantidadOriginal == 30 then
				choqueActivo = true
				choqueCantidadRival = -30
			elseif currentDirection == -1 and currentMovimientosRestantes > 0 and currentCantidadOriginal == -30 and #tramosEnVuelo > 0 then
				-- Misma direccion y mismo tipo: se suma al movimiento en curso en vez
				-- de esperar turno en la cola. Sin esto el choque solo veia los pocos
				-- movimientos del que estaba corriendo, y veinte donaciones acumuladas
				-- perdian contra una sola del otro lado.
				acumularEnVuelo(30, nombreDonante, false)
			else
				table.insert(Estado.colaEpica, -30)
			end
		else
			moverNiveles(-30)
		end
	elseif accion == "neg80" then
		-- Con barra activa la donacion entra a la pelea en curso sumando poder a
		-- su lado, en vez de encadenar otro choque con mascota nueva.
		if tugOfWarActivo then
			sumarPoderTug("gato", 80, nombreDonante)
		elseif Estado.isMoving then
			if currentDirection == 1 and currentMovimientosRestantes > 0 and currentCantidadOriginal == 80 then
				choqueActivo = true
				choqueCantidadRival = -80
			elseif currentDirection == -1 and currentMovimientosRestantes > 0 and currentCantidadOriginal == -80 and #tramosEnVuelo > 0 then
				-- Misma direccion y mismo tipo: se suma al movimiento en curso en vez
				-- de esperar turno, y el nombre rota cuando le toque su tanda.
				acumularEnVuelo(80, nombreDonante)
			else
				table.insert(Estado.colaEpica, -80)
				diagEncolada("teclado neg80", -80)
			end
		else
			-- El teclado es solo para pruebas: toma el nombre del cuadro
			-- "Nombre donante" para que se vea el cartel igual que en vivo.
			Estado.currentNombreDonante = nombreDonante or ""
			moverNiveles(-80)
		end
	elseif accion == "neg300" then
		-- Si hay tug of war 300 activo, sumar al Cat Power en vez de choque encadenado
		if tugOfWarActivo then
			sumarPoderTug("gato", 300, nombreDonante)
		elseif Estado.isMoving then
			if currentDirection == 1 and currentMovimientosRestantes > 0 and (currentCantidadOriginal == 300 or currentCantidadOriginal == 301) then
				choqueActivo = true
				choqueCantidadRival = -300
			elseif currentDirection == -1 and currentMovimientosRestantes > 0 and (currentCantidadOriginal == -300 or currentCantidadOriginal == -301) and #tramosEnVuelo > 0 then
				-- Misma direccion y mismo tipo: se suma al movimiento en curso en vez
				-- de esperar turno, y el nombre rota cuando le toque su tanda.
				acumularEnVuelo(300, nombreDonante)
			else
				table.insert(Estado.colaEpica, -300)
				diagEncolada("teclado neg300", -300)
			end
		else
			-- El teclado es solo para pruebas: toma el nombre del cuadro
			-- "Nombre donante" para que se vea el cartel igual que en vivo.
			Estado.currentNombreDonante = nombreDonante or ""
			moverNiveles(-300)
		end
	elseif accion == "quitar" then
		local nombre = ""
		if #Estado.colaNombresQuitar > 0 then
			nombre = table.remove(Estado.colaNombresQuitar, 1)
		end
		descontarWinsInmediato(1)
		if Estado.isMoving then 
			table.insert(Estado.colaEpica, {tipo = "quitar", nombre = nombre}) 
		else 
			donacionQuitarWin(nombre, 1) 
		end
	elseif accion == "dio" then
		if Estado.isMoving then table.insert(Estado.colaEpica, "dio") else donacionDioEpica() end
	elseif accion == "wpos4" then
		Estado.winsActuales = Estado.winsActuales + 4
		if Estado.winsLabel then Estado.winsLabel.Text = "Wins: " .. Estado.winsActuales .. " / " .. Estado.winsMaximas end
		verificarKickCountdown()
	elseif accion == "wpos10" then
		Estado.winsActuales = Estado.winsActuales + 10
		if Estado.winsLabel then Estado.winsLabel.Text = "Wins: " .. Estado.winsActuales .. " / " .. Estado.winsMaximas end
		verificarKickCountdown()
	elseif accion == "wpos30" then
		Estado.winsActuales = Estado.winsActuales + 30
		if Estado.winsLabel then Estado.winsLabel.Text = "Wins: " .. Estado.winsActuales .. " / " .. Estado.winsMaximas end
		verificarKickCountdown()
	elseif accion == "wneg4" then
		Estado.winsActuales = Estado.winsActuales - 4
		if Estado.winsLabel then Estado.winsLabel.Text = "Wins: " .. Estado.winsActuales .. " / " .. Estado.winsMaximas end
		verificarKickCountdown()
	elseif accion == "wneg10" then
		Estado.winsActuales = Estado.winsActuales - 10
		if Estado.winsLabel then Estado.winsLabel.Text = "Wins: " .. Estado.winsActuales .. " / " .. Estado.winsMaximas end
		verificarKickCountdown()
	elseif accion == "wneg30" then
		Estado.winsActuales = Estado.winsActuales - 30
		if Estado.winsLabel then Estado.winsLabel.Text = "Wins: " .. Estado.winsActuales .. " / " .. Estado.winsMaximas end
		verificarKickCountdown()
	elseif accion == "cheemgod" then
		local nombre = ""
		if #Estado.colaNombresCheemGod > 0 then
			nombre = table.remove(Estado.colaNombresCheemGod, 1)
		end
		if Estado.isMoving then
			table.insert(Estado.colaEpica, "cheemgod")
		else
			task.spawn(function() donacionCheemGod(nombre, 4) end)
		end
	elseif accion == "gatobotas" then
		descontarWinsInmediato(4)
		if Estado.isMoving then
			table.insert(Estado.colaEpica, "gatobotas")
		else
			task.spawn(function() donacionGatoBotas("", 4) end)
		end	
	elseif accion == "ruleta" then
		task.spawn(function() ejecutarRuleta("") end)
	elseif accion == "debug" then
		local parts = getPlatforms()
		local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if hrp and parts[498] then
			hrp.CFrame = CFrame.new(parts[498].Position + Vector3.new(0, 4, 0))
			Estado.lastReachedIndex = 498
			if Estado.nivelLabel then Estado.nivelLabel.Text = "498" end
		end
	end
end)

local DonacionUnificadaEvent = game:GetService("ReplicatedStorage"):WaitForChild("DonacionUnificadaEvent")
DonacionUnificadaEvent.OnClientEvent:Connect(function(nombre, tecla)
	local teclaNum = tonumber(tecla)
	nombre = nombre or ""
	if DIAG_VUELO then
		print(string.format("[VUELO] LLEGA tecla=%s nombre=%q isMoving=%s dir=%s restantes=%s orig=%s tramos=%d tug=%s choque=%s",
			tostring(teclaNum), tostring(nombre), tostring(Estado.isMoving), tostring(currentDirection),
			tostring(currentMovimientosRestantes), tostring(currentCantidadOriginal), #tramosEnVuelo,
			tostring(tugOfWarActivo), tostring(choqueActivo)))
	end
	-- Va aca arriba a proposito: cuenta la donacion antes de cualquier rama, asi
	-- la racha no depende de que Mai este quieta, caminando, en conteo o peleando.
	contarDonacionChica(teclaNum, "donacion " .. tostring(teclaNum))
	-- Si Mai está en conteo final O en cooldown post-win, encolar para procesar después del teleport
	if Estado.enConteoFinal or Estado.winCooldown then
		if teclaNum == 3 then
			table.insert(Estado.colaPostWin, {cantidad = 80, nombre = nombre, tipo = 80, saltarAnimacion = true})
		elseif teclaNum == 4 then
			table.insert(Estado.colaPostWin, {cantidad = 300, nombre = nombre, tipo = 301, saltarAnimacion = true})
		elseif teclaNum == 8 then
			table.insert(Estado.colaPostWin, {cantidad = -80, nombre = nombre, tipo = -80, saltarAnimacion = true})
		elseif teclaNum == 9 then
			table.insert(Estado.colaPostWin, {cantidad = -300, nombre = nombre, tipo = -301, saltarAnimacion = true})
		elseif teclaNum == 1 then
			table.insert(Estado.colaPostWin, {cantidad = 3, nombre = nombre})
		elseif teclaNum == 2 then
			table.insert(Estado.colaPostWin, {cantidad = 30, nombre = nombre})
		elseif teclaNum == 6 then
			table.insert(Estado.colaPostWin, {cantidad = -3, nombre = nombre})
		elseif teclaNum == 7 then
			table.insert(Estado.colaPostWin, {cantidad = -30, nombre = nombre})
		elseif teclaNum == 5 then
			table.insert(Estado.colaPostWin, {tipo = "win", nombre = nombre})
		elseif teclaNum == 0 then
			descontarWinsInmediato(1)
			table.insert(Estado.colaPostWin, {tipo = "quitar", nombre = nombre})
		elseif teclaNum == 10 then
			table.insert(Estado.colaPostWin, {tipo = "ruleta", nombre = nombre})
		elseif teclaNum == 11 then
			table.insert(Estado.colaPostWin, {tipo = "cheemgod", nombre = nombre})
		elseif teclaNum == 12 then
			table.insert(Estado.colaPostWin, {tipo = "cheemgod10", nombre = nombre})
		elseif teclaNum == 13 then
			table.insert(Estado.colaPostWin, {tipo = "cheemgod30", nombre = nombre})
		elseif teclaNum == 14 then
			descontarWinsInmediato(4)
			table.insert(Estado.colaPostWin, {tipo = "quitar4", nombre = nombre})
		elseif teclaNum == 15 then
			descontarWinsInmediato(10)
			table.insert(Estado.colaPostWin, {tipo = "quitar10", nombre = nombre})
		elseif teclaNum == 16 then
			descontarWinsInmediato(30)
			table.insert(Estado.colaPostWin, {tipo = "quitar30", nombre = nombre})
		elseif teclaNum == 17 then
			descontarWinsInmediato(4)
			table.insert(Estado.colaPostWin, {tipo = "quitar4", nombre = nombre})
		elseif teclaNum == 18 then
			descontarWinsInmediato(10)
			table.insert(Estado.colaPostWin, {tipo = "quitar10", nombre = nombre})
		elseif teclaNum == 19 then
			descontarWinsInmediato(30)
			table.insert(Estado.colaPostWin, {tipo = "quitar30", nombre = nombre})
		end
		return
	end

	if teclaNum == 3 then
		-- Con barra activa la donacion entra a la pelea en curso sumando poder a
		-- su lado, en vez de encadenar otro choque con mascota nueva.
		if tugOfWarActivo then
			sumarPoderTug("perro", 80, nombre)
		elseif Estado.isMoving then
			if currentDirection == -1 and currentMovimientosRestantes > 0 and currentCantidadOriginal == -80 then
				choqueActivo = true
				choqueCantidadRival = 80
				choqueNombreRival = nombre
			elseif currentDirection == 1 and currentMovimientosRestantes > 0 and (currentCantidadOriginal == 80 or currentCantidadOriginal == 81) and #tramosEnVuelo > 0 then
				-- Misma direccion y mismo tipo: se suma al movimiento en curso y el
				-- nombre de quien la mando rota cuando le toque su tanda.
				acumularEnVuelo(80, nombre)
			else
				table.insert(Estado.colaEpica, {cantidad = 80, nombre = nombre})
				diagEncolada("evento 3", 80)
			end
		else
			Estado.currentNombreDonante = nombre
			moverNiveles(80)
		end

	elseif teclaNum == 4 then
		-- Con barra activa la donacion entra a la pelea en curso sumando poder a
		-- su lado, en vez de encadenar otro choque con mascota nueva.
		if tugOfWarActivo then
			sumarPoderTug("perro", 300, nombre)
		elseif Estado.isMoving then
			if currentDirection == -1 and currentMovimientosRestantes > 0 and currentCantidadOriginal == -300 then
				choqueActivo = true
				choqueCantidadRival = 300
				choqueNombreRival = nombre
			elseif currentDirection == 1 and currentMovimientosRestantes > 0 and (currentCantidadOriginal == 300 or currentCantidadOriginal == 301) and #tramosEnVuelo > 0 then
				-- Misma direccion y mismo tipo: se suma al movimiento en curso y el
				-- nombre de quien la mando rota cuando le toque su tanda.
				acumularEnVuelo(300, nombre)
			else
				table.insert(Estado.colaEpica, {cantidad = 300, nombre = nombre})
				diagEncolada("evento 4", 300)
			end
		else
			Estado.currentNombreDonante = nombre
			moverNiveles(300)
		end

	elseif teclaNum == 8 then
		-- Con barra activa la donacion entra a la pelea en curso sumando poder a
		-- su lado, en vez de encadenar otro choque con mascota nueva.
		if tugOfWarActivo then
			sumarPoderTug("gato", 80, nombre)
		elseif Estado.isMoving then
			if currentDirection == 1 and currentMovimientosRestantes > 0 and currentCantidadOriginal == 80 then
				choqueActivo = true
				choqueCantidadRival = -80
				choqueNombreRival = nombre
			elseif currentDirection == -1 and currentMovimientosRestantes > 0 and (currentCantidadOriginal == -80 or currentCantidadOriginal == -81) and #tramosEnVuelo > 0 then
				-- Misma direccion y mismo tipo: se suma al movimiento en curso y el
				-- nombre de quien la mando rota cuando le toque su tanda.
				acumularEnVuelo(80, nombre)
			else
				table.insert(Estado.colaEpica, {cantidad = -80, nombre = nombre})
				diagEncolada("evento 8", -80)
			end
		else
			Estado.currentNombreDonante = nombre
			moverNiveles(-80)
		end

	elseif teclaNum == 9 then
		-- Con barra activa la donacion entra a la pelea en curso sumando poder a
		-- su lado, en vez de encadenar otro choque con mascota nueva.
		if tugOfWarActivo then
			sumarPoderTug("gato", 300, nombre)
		elseif Estado.isMoving then
			if currentDirection == 1 and currentMovimientosRestantes > 0 and currentCantidadOriginal == 300 then
				choqueActivo = true
				choqueCantidadRival = -300
				choqueNombreRival = nombre
			elseif currentDirection == -1 and currentMovimientosRestantes > 0 and (currentCantidadOriginal == -300 or currentCantidadOriginal == -301) and #tramosEnVuelo > 0 then
				-- Misma direccion y mismo tipo: se suma al movimiento en curso y el
				-- nombre de quien la mando rota cuando le toque su tanda.
				acumularEnVuelo(300, nombre)
			else
				table.insert(Estado.colaEpica, {cantidad = -300, nombre = nombre})
				diagEncolada("evento 9", -300)
			end
		else
			Estado.currentNombreDonante = nombre
			moverNiveles(-300)
		end

	elseif teclaNum == 10 then
		if Estado.ruletaActiva or Estado.isMoving then
			table.insert(Estado.colaEpica, {tipo = "ruleta", nombre = nombre})
		else
			task.spawn(function() ejecutarRuleta(nombre) end)
		end

	elseif teclaNum == 5 then
		if Estado.isMoving then
			table.insert(Estado.colaEpica, {tipo = "win", nombre = nombre})
		else
			donacionWinEpica(nombre)
		end

	elseif teclaNum == 0 then
		descontarWinsInmediato(1)
		if Estado.isMoving then
			table.insert(Estado.colaEpica, {tipo = "quitar", nombre = nombre})
		else
			donacionQuitarWin(nombre, 1)
		end

	elseif teclaNum == 11 then
		if Estado.isMoving then
			table.insert(Estado.colaEpica, {tipo = "cheemgod", nombre = nombre})
		else
			task.spawn(function() donacionCheemGod(nombre, 4) end)
		end

	elseif teclaNum == 12 then
		if Estado.isMoving then
			table.insert(Estado.colaEpica, {tipo = "cheemgod10", nombre = nombre})
		else
			task.spawn(function() donacionCheemGod(nombre, 10) end)
		end

	elseif teclaNum == 13 then
		if Estado.isMoving then
			table.insert(Estado.colaEpica, {tipo = "cheemgod30", nombre = nombre})
		else
			task.spawn(function() donacionCheemGod(nombre, 30) end)
		end

	elseif teclaNum == 14 then
		descontarWinsInmediato(4)
		if Estado.isMoving then
			table.insert(Estado.colaEpica, {tipo = "quitar4", nombre = nombre})
		else
			task.spawn(function() donacionGatoBotas(nombre, 4) end)
		end

	elseif teclaNum == 15 then
		descontarWinsInmediato(10)
		if Estado.isMoving then
			table.insert(Estado.colaEpica, {tipo = "quitar10", nombre = nombre})
		else
			task.spawn(function() donacionGatoBotas(nombre, 10) end)
		end

	elseif teclaNum == 16 then
		descontarWinsInmediato(30)
		if Estado.isMoving then
			table.insert(Estado.colaEpica, {tipo = "quitar30", nombre = nombre})
		else
			task.spawn(function() donacionGatoBotas(nombre, 30) end)
		end
	elseif teclaNum == 17 then
		descontarWinsInmediato(4)
		if Estado.isMoving then
			table.insert(Estado.colaEpica, {tipo = "quitar4", nombre = nombre})
		else
			task.spawn(function() donacionGatoBotas(nombre, 4) end)
		end

	elseif teclaNum == 18 then
		descontarWinsInmediato(10)
		if Estado.isMoving then
			table.insert(Estado.colaEpica, {tipo = "quitar10", nombre = nombre})
		else
			task.spawn(function() donacionGatoBotas(nombre, 10) end)
		end

	elseif teclaNum == 19 then
		descontarWinsInmediato(30)
		if Estado.isMoving then
			table.insert(Estado.colaEpica, {tipo = "quitar30", nombre = nombre})
		else
			task.spawn(function() donacionGatoBotas(nombre, 30) end)
		end
	elseif teclaNum == 1 then
		if tugOfWarActivo then
			sumarPoderTug("perro", 3, nombre, false)
		elseif Estado.isMoving then
			if currentDirection == -1 and currentMovimientosRestantes > 0 and currentCantidadOriginal == -3 then
				choqueActivo = true
				choqueCantidadRival = 3
				choqueNombreRival = nombre
			elseif currentDirection == 1 and currentMovimientosRestantes > 0 and currentCantidadOriginal == 3 and #tramosEnVuelo > 0 then
				-- Misma direccion y mismo tipo: se suma al movimiento en curso en vez
				-- de esperar turno en la cola. Sin esto el choque solo veia los pocos
				-- movimientos del que estaba corriendo, y veinte donaciones acumuladas
				-- perdian contra una sola del otro lado.
				acumularEnVuelo(3, nombre, false)
			else
				table.insert(Estado.colaEpica, {cantidad = 3, nombre = nombre})
			end
		else
			Estado.currentNombreDonante = nombre
			moverNiveles(3)
		end

	elseif teclaNum == 2 then
		if tugOfWarActivo then
			sumarPoderTug("perro", 30, nombre, false)
		elseif Estado.isMoving then
			if currentDirection == -1 and currentMovimientosRestantes > 0 and currentCantidadOriginal == -30 then
				choqueActivo = true
				choqueCantidadRival = 30
				choqueNombreRival = nombre
			elseif currentDirection == 1 and currentMovimientosRestantes > 0 and currentCantidadOriginal == 30 and #tramosEnVuelo > 0 then
				-- Misma direccion y mismo tipo: se suma al movimiento en curso en vez
				-- de esperar turno en la cola. Sin esto el choque solo veia los pocos
				-- movimientos del que estaba corriendo, y veinte donaciones acumuladas
				-- perdian contra una sola del otro lado.
				acumularEnVuelo(30, nombre, false)
			else
				table.insert(Estado.colaEpica, {cantidad = 30, nombre = nombre})
			end
		else
			Estado.currentNombreDonante = nombre
			moverNiveles(30)
		end

	elseif teclaNum == 6 then
		if tugOfWarActivo then
			sumarPoderTug("gato", 3, nombre, false)
		elseif Estado.isMoving then
			if currentDirection == 1 and currentMovimientosRestantes > 0 and currentCantidadOriginal == 3 then
				choqueActivo = true
				choqueCantidadRival = -3
				choqueNombreRival = nombre
			elseif currentDirection == -1 and currentMovimientosRestantes > 0 and currentCantidadOriginal == -3 and #tramosEnVuelo > 0 then
				-- Misma direccion y mismo tipo: se suma al movimiento en curso en vez
				-- de esperar turno en la cola. Sin esto el choque solo veia los pocos
				-- movimientos del que estaba corriendo, y veinte donaciones acumuladas
				-- perdian contra una sola del otro lado.
				acumularEnVuelo(3, nombre, false)
			else
				table.insert(Estado.colaEpica, {cantidad = -3, nombre = nombre})
			end
		else
			Estado.currentNombreDonante = nombre
			moverNiveles(-3)
		end

	elseif teclaNum == 7 then
		if tugOfWarActivo then
			sumarPoderTug("gato", 30, nombre, false)
		elseif Estado.isMoving then
			if currentDirection == 1 and currentMovimientosRestantes > 0 and currentCantidadOriginal == 30 then
				choqueActivo = true
				choqueCantidadRival = -30
				choqueNombreRival = nombre
			elseif currentDirection == -1 and currentMovimientosRestantes > 0 and currentCantidadOriginal == -30 and #tramosEnVuelo > 0 then
				-- Misma direccion y mismo tipo: se suma al movimiento en curso en vez
				-- de esperar turno en la cola. Sin esto el choque solo veia los pocos
				-- movimientos del que estaba corriendo, y veinte donaciones acumuladas
				-- perdian contra una sola del otro lado.
				acumularEnVuelo(30, nombre, false)
			else
				table.insert(Estado.colaEpica, {cantidad = -30, nombre = nombre})
			end
		else
			Estado.currentNombreDonante = nombre
			moverNiveles(-30)
		end
	end
end)

local ImagenPlatEvent = game:GetService("ReplicatedStorage"):WaitForChild("ImagenPlatEvent")
ImagenPlatEvent.OnClientEvent:Connect(function(plataforma, imagen)
	local numPlat = tonumber(plataforma)
	if not numPlat or numPlat < 1 or numPlat > 500 then return end
	local idImg = tostring(imagen)
	if not idImg:match("rbxassetid://") then
		idImg = "rbxassetid://" .. idImg
	end
	local plat
	if numPlat == 500 then
		plat = workspace:FindFirstChild("WinPlatform")
	else
		local parts = getPlatforms()
		plat = parts[numPlat]
	end
	if plat then
		local decalVieja = plat:FindFirstChildWhichIsA("Decal")
		if decalVieja then decalVieja:Destroy() end
		local decal = Instance.new("Decal")
		decal.Texture = idImg
		decal.Face = Enum.NormalId.Top
		decal.Parent = plat
	end
end)

if DIAG_CARGA then print("[CHECK] 2 - LocalScript cargado hasta el final") end

-- ===================== Rotacion del nombre en vuelo =====================
-- Un solo bucle en vez de parchear los veintitantos sitios donde se consume
-- un movimiento. Solo actua si de verdad se acumularon donaciones de varias
-- personas (#tramosEnVuelo > 1); con una sola, todo queda como antes.
task.spawn(function()
	local ultimoNombre = nil
	local ticks = 0
	while true do
		task.wait(0.05)
		if DIAG_VUELO and Estado.isMoving then
			ticks += 1
			if ticks % 20 == 0 then
				print(string.format("[VUELO] estado tramos=%d restantes=%s suma=%s dir=%s orig=%s tug=%s choque=%s esfera=%s",
					#tramosEnVuelo, tostring(restantesEnVuelo), tostring(sumaEnVuelo),
					tostring(currentDirection), tostring(currentCantidadOriginal),
					tostring(tugOfWarActivo), tostring(choqueActivo),
					tostring(Estado.esferaActual and Estado.esferaActual.Name or nil)))
			end
		end
		if Estado.isMoving and #tramosEnVuelo > 1 and not tugOfWarActivo and not choqueActivo then
			local nombre = nombreDelTramoActual(restantesEnVuelo)
			if nombre ~= ultimoNombre then
				ultimoNombre = nombre
				Estado.currentNombreDonante = nombre
				local ok = mostrarNombreEnMascota(Estado.esferaActual, nombre)
				if DIAG_VUELO then
					print(string.format("[VUELO] NOMBRE -> %q (restantes=%s tramos=%d cartel=%s)",
						tostring(nombre), tostring(restantesEnVuelo), #tramosEnVuelo, tostring(ok)))
				end
			end
		else
			ultimoNombre = nil
		end
	end
end)
