--!strict
-- DonanteServer
-- Puente entre el servidor de donaciones (Vercel) y el juego.
-- Consulta tres endpoints por separado y reenvía lo que llega a los jugadores permitidos.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- ===================== Configuración =====================

local BASE_URL = "https://donate-server-peach.vercel.app/api"

local ENDPOINTS = {
	donacion = BASE_URL .. "/donacion",
	donante = BASE_URL .. "/donante",
	imagen = BASE_URL .. "/imagen",
}

-- Cada cuánto se consulta cada endpoint, en segundos.
-- Presupuesto de peticiones por minuto: 120 + 30 + 60 = 210.
-- El límite de HttpService es 500 por minuto por servidor.
-- Antes: 3 peticiones cada 0.3s, entre 200 y 600 por minuto según la latencia.
local INTERVALOS = {
	donacion = 0.5,
	donante = 2,
	imagen = 1,
}

-- Ante fallos el intervalo se duplica hasta este techo, y vuelve al normal al primer éxito.
local BACKOFF_MAXIMO = 15

-- Solo estos jugadores reciben los eventos.
local IDS_PERMITIDOS: { [number]: boolean } = {
	[502864203] = true,
	[1463044587] = true,
}

-- ===================== RemoteEvents =====================

local function obtenerRemote(nombre: string): RemoteEvent
	local existente = ReplicatedStorage:FindFirstChild(nombre)
	if existente and existente:IsA("RemoteEvent") then
		return existente
	end

	local remote = Instance.new("RemoteEvent")
	remote.Name = nombre
	remote.Parent = ReplicatedStorage
	return remote
end

local remoteDonacion = obtenerRemote("DonacionUnificadaEvent")
local remoteNombre = obtenerRemote("NombreDonanteEvent")
local remoteImagen = obtenerRemote("ImagenPlatEvent")

-- ===================== Utilidades =====================

local function paraCadaPermitido(callback: (Player) -> ())
	for _, player in Players:GetPlayers() do
		if IDS_PERMITIDOS[player.UserId] then
			callback(player)
		end
	end
end

local function pedirJson(url: string): (boolean, any)
	return pcall(function()
		return HttpService:JSONDecode(HttpService:GetAsync(url, true))
	end)
end

-- Cada endpoint corre en su propio hilo. Así una respuesta lenta de /imagen
-- no retrasa la entrega de las donaciones.
local function iniciarPoller(nombre: string, url: string, intervalo: number, manejar: (any) -> ())
	task.spawn(function()
		local espera = intervalo
		local fallosSeguidos = 0

		while true do
			local ok, datos = pedirJson(url)

			if ok and datos ~= nil then
				if fallosSeguidos > 0 then
					warn(string.format("[Donante] %s se recuperó tras %d fallos", nombre, fallosSeguidos))
				end
				fallosSeguidos = 0
				espera = intervalo

				local okManejo, err = pcall(manejar, datos)
				if not okManejo then
					warn(string.format("[Donante] error procesando %s: %s", nombre, tostring(err)))
				end
			else
				fallosSeguidos += 1
				espera = math.min(espera * 2, BACKOFF_MAXIMO)

				-- No inundar el Output: avisa el primer fallo y luego cada 10.
				if fallosSeguidos == 1 or fallosSeguidos % 10 == 0 then
					warn(string.format(
						"[Donante] %s falló (%d seguidos): %s — reintento en %.1fs",
						nombre, fallosSeguidos, tostring(datos), espera
					))
				end
			end

			task.wait(espera)
		end
	end)
end

-- ===================== Pollers =====================

-- Cola FIFO de donaciones. Cada elemento se consume una sola vez.
iniciarPoller("donacion", ENDPOINTS.donacion, INTERVALOS.donacion, function(datos)
	local donaciones = datos.donaciones
	if type(donaciones) ~= "table" then
		return
	end

	for _, donacion in ipairs(donaciones) do
		if type(donacion) == "table" and donacion.nombre and donacion.tecla then
			paraCadaPermitido(function(player)
				remoteDonacion:FireClient(player, donacion.nombre, donacion.tecla)
			end)
		end
	end
end)

-- Nombre del donante actual.
iniciarPoller("donante", ENDPOINTS.donante, INTERVALOS.donante, function(datos)
	local nombre = datos.nombre
	if type(nombre) == "string" and nombre ~= "" then
		paraCadaPermitido(function(player)
			remoteNombre:FireClient(player, nombre)
		end)
	end
end)

-- Imagen que va sobre una plataforma.
iniciarPoller("imagen", ENDPOINTS.imagen, INTERVALOS.imagen, function(datos)
	if datos.plataforma and datos.imagen then
		paraCadaPermitido(function(player)
			remoteImagen:FireClient(player, datos.plataforma, datos.imagen)
		end)
	end
end)

print("[Donante] Pollers iniciados:", INTERVALOS.donacion .. "s donacion,",
	INTERVALOS.donante .. "s donante,", INTERVALOS.imagen .. "s imagen")
