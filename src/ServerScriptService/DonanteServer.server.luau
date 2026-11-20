local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local remoteNombre = Instance.new("RemoteEvent")
remoteNombre.Name = "NombreDonanteEvent"
remoteNombre.Parent = ReplicatedStorage

local remoteDonacion = Instance.new("RemoteEvent")
remoteDonacion.Name = "DonacionUnificadaEvent"
remoteDonacion.Parent = ReplicatedStorage

local remoteImagen = Instance.new("RemoteEvent")
remoteImagen.Name = "ImagenPlatEvent"
remoteImagen.Parent = ReplicatedStorage

local URL_IMAGEN = "https://donate-server-peach.vercel.app/api/imagen"
local URL_DONANTE = "https://donate-server-peach.vercel.app/api/donante"
local URL_DONACION = "https://donate-server-peach.vercel.app/api/donacion"

local idsPermitidos = {502864203, 1463044587}

local function disparoAPermitidos(callback)
	for _, player in ipairs(game.Players:GetPlayers()) do
		for _, id in ipairs(idsPermitidos) do
			if player.UserId == id then
				callback(player)
				break
			end
		end
	end
end

while true do
	-- Polling /api/donacion (cola FIFO con array de donaciones)
	local ok2, resultado2 = pcall(function()
		local response = HttpService:GetAsync(URL_DONACION, true)
		return HttpService:JSONDecode(response)
	end)
	if ok2 and resultado2 and resultado2.donaciones and #resultado2.donaciones > 0 then
		for _, donacion in ipairs(resultado2.donaciones) do
			disparoAPermitidos(function(player)
				remoteDonacion:FireClient(player, donacion.nombre, donacion.tecla)
			end)
		end
	end

	-- Polling /api/donante (nombre del donante)
	local ok, resultado = pcall(function()
		local response = HttpService:GetAsync(URL_DONANTE, true)
		return HttpService:JSONDecode(response)
	end)
	if ok and resultado and resultado.nombre and resultado.nombre ~= "" then
		disparoAPermitidos(function(player)
			remoteNombre:FireClient(player, resultado.nombre)
		end)
	end

	-- Polling /api/imagen (cambio de imagen en plataforma)
	local ok3, resultado3 = pcall(function()
		local response = HttpService:GetAsync(URL_IMAGEN, true)
		return HttpService:JSONDecode(response)
	end)
	if ok3 and resultado3 and resultado3.plataforma and resultado3.imagen then
		disparoAPermitidos(function(player)
			remoteImagen:FireClient(player, resultado3.plataforma, resultado3.imagen)
		end)
	end

	task.wait(0.3)
end