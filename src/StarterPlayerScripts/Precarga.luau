--!strict
-- Precarga
-- Le pide a Roblox que se baje todo antes de que haga falta.
--
-- Sin esto cada asset se descarga la primera vez que se usa, o sea en plena
-- donacion: el sonido entra tarde, la imagen aparece en blanco un instante y el
-- modelo se ve medio segundo despues de lo que deberia. Aca se piden todos al
-- entrar, mientras no esta pasando nada.
--
-- No bloquea el juego. Corre en segundo plano y el juego anda normal mientras
-- tanto; lo unico que cambia es que para cuando llega la primera donacion ya
-- esta todo en memoria.

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

-- ===================== Ajustes =====================

-- Cartel con el contador mientras carga. Se borra solo al terminar.
local MOSTRAR_CARTEL = true
-- De a cuantos se piden. PreloadAsync espera a toda la tanda, asi que una sola
-- llamada con todo junto no deja ver el avance ni suelta el hilo nunca.
local POR_TANDA = 15

-- Ids que el codigo crea en el momento: sonidos de donacion, texturas de
-- particulas, imagenes de la ruleta y animaciones. Los objetos guardados en
-- ReplicatedStorage se recorren solos mas abajo, pero estos no existen como
-- objeto hasta que la donacion los crea, asi que hay que nombrarlos.
--
-- Van separados POR TIPO a proposito. Antes era una sola lista de strings que
-- se le pasaba cruda a PreloadAsync, y ahi esta el problema: con un string
-- suelto Roblox no sabe que tipo de asset es, lo intenta como imagen, y los 14
-- sonidos fallaban con "Asset type does not match requested type". Parecian 30
-- assets rotos y no habia ninguno: el sonido 70901515575152 carga perfecto y
-- dura 4.35 segundos, probado a mano en la barra de comandos. Ahora cada id se
-- envuelve en un objeto de su tipo antes de pedirlo, asi Roblox sabe que buscar
-- y el reporte de fallos dice la verdad.
--
-- Si agregas un rbxassetid nuevo al codigo, sumalo a la lista que corresponda.
local SONIDOS: { string } = {
	"rbxassetid://70901515575152",   -- donacion +30
	"rbxassetid://71442359024089",   -- donacion +80
	"rbxassetid://74016940266294",   -- donacion +300
	"rbxassetid://102707683080262",  -- donacion -30
	"rbxassetid://108845616723931",  -- donacion -80
	"rbxassetid://121986722857671",  -- donacion -3
	"rbxassetid://126080436228328",  -- donacion +3
	"rbxassetid://139035852104396",  -- donacion -300
	"rbxassetid://102282748227216",  -- sonido base
	"rbxassetid://126052937189969",  -- win
	"rbxassetid://128971715334462",  -- Gnarpy
	"rbxassetid://136230833655740",  -- CheemGod
	"rbxassetid://139640565761464",  -- el grito
	"rbxassetid://75285433244979",   -- Za Warudo
}

local IMAGENES: { string } = {
	"rbxassetid://100549755903436",  -- ruleta +3
	"rbxassetid://96507842622452",   -- ruleta -3
	"rbxassetid://99407562721028",   -- ruleta +30
	"rbxassetid://75038452957053",   -- ruleta -30
	"rbxassetid://134952585226393",  -- ruleta +80
	"rbxassetid://97734759183852",   -- ruleta -80
	"rbxassetid://128481482662550",  -- ruleta +300
	"rbxassetid://136828306704086",  -- ruleta -300
	"rbxassetid://116365749545069",  -- textura de particula
	"rbxassetid://73392334668289",   -- particula de las calaveras
	"rbxassetid://243660364",        -- aura
	-- Va el id de la IMAGEN, no el del Decal. 99303063201162 es el Decal
	-- (AssetTypeId 13) y Texture pide la imagen de adentro (tipo 1).
	"rbxassetid://106834271684974", -- calcomania
}

-- Animaciones de Roblox, tipo 24, que es el unico que sirve en AnimationId.
-- Los emotes del catalogo son tipo 61 y NO sirven, por mas que se compren.
local ANIMACIONES: { string } = {
	"rbxassetid://507770818",   -- R15Laugh, de Roblox
	"rbxassetid://507771019",
	"rbxassetid://507776043",
	"rbxassetid://507777268",
}

local Precarga = {}

-- ===================== Juntar lo que hay que bajar =====================

-- Lo que vale la pena precargar: lo que tiene archivo detras. Un Model o un
-- Folder no se bajan, se bajan sus mallas, texturas y sonidos.
local function tieneArchivo(x: Instance): boolean
	return x:IsA("MeshPart") or x:IsA("SpecialMesh") or x:IsA("Decal")
		or x:IsA("Texture") or x:IsA("Sound") or x:IsA("Animation")
		or x:IsA("ParticleEmitter") or x:IsA("Beam") or x:IsA("Trail")
		or x:IsA("ImageLabel") or x:IsA("ImageButton") or x:IsA("Sky")
end

local function juntarTodo(): ({ any }, Folder)
	local lista: { any } = {}
	-- Las mascotas, los cielos y todo lo que el juego clona vive aca.
	for _, d in ipairs(ReplicatedStorage:GetDescendants()) do
		if tieneArchivo(d) then
			table.insert(lista, d)
		end
	end
	-- El mapa: plataformas, decorados y lo que ya este puesto en la escena.
	for _, d in ipairs(workspace:GetDescendants()) do
		if tieneArchivo(d) then
			table.insert(lista, d)
		end
	end
	-- Cada id envuelto en un objeto de su tipo: es la unica forma de que
	-- PreloadAsync sepa que esta pidiendo. El deposito se borra al terminar.
	local deposito = Instance.new("Folder")
	deposito.Name = "PrecargaTemporal"
	deposito.Parent = ReplicatedStorage
	local soporteImagenes = Instance.new("Part")
	soporteImagenes.Name = "SoporteImagenes"
	soporteImagenes.Transparency = 1
	soporteImagenes.Anchored = true
	soporteImagenes.CanCollide = false
	soporteImagenes.Parent = deposito

	for _, id in ipairs(SONIDOS) do
		local obj = Instance.new("Sound")
		obj.SoundId = id
		obj.Parent = deposito
		table.insert(lista, obj)
	end
	for _, id in ipairs(IMAGENES) do
		local obj = Instance.new("Decal")
		obj.Texture = id
		obj.Parent = soporteImagenes
		table.insert(lista, obj)
	end
	for _, id in ipairs(ANIMACIONES) do
		local obj = Instance.new("Animation")
		obj.AnimationId = id
		obj.Parent = deposito
		table.insert(lista, obj)
	end
	return lista, deposito
end

-- ===================== Cartel =====================

local function crearCartel(): TextLabel?
	if not MOSTRAR_CARTEL then
		return nil
	end
	local player = Players.LocalPlayer
	local padre = player and player:FindFirstChildOfClass("PlayerGui")
	if not padre then
		return nil
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "PrecargaGui"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.Parent = padre

	local texto = Instance.new("TextLabel")
	texto.Name = "Texto"
	texto.AnchorPoint = Vector2.new(0, 1)
	texto.Position = UDim2.new(0, 12, 1, -12)
	texto.Size = UDim2.fromOffset(240, 22)
	texto.BackgroundTransparency = 1
	texto.Font = Enum.Font.GothamMedium
	texto.TextSize = 14
	texto.TextXAlignment = Enum.TextXAlignment.Left
	texto.TextColor3 = Color3.fromRGB(230, 235, 245)
	texto.Text = "Cargando..."
	texto.Parent = gui

	local borde = Instance.new("UIStroke")
	borde.Thickness = 2
	borde.Color = Color3.fromRGB(10, 12, 16)
	borde.Parent = texto

	return texto
end

-- ===================== Arranque =====================

-- Corre en segundo plano. Devuelve enseguida: el juego no espera.
function Precarga.iniciar()
	task.spawn(function()
		local lista, deposito = juntarTodo()
		local total = #lista
		if total == 0 then
			deposito:Destroy()
			return
		end
		local cartel = crearCartel()
		local listos = 0
		local fallados: { string } = {}

		for inicio = 1, total, POR_TANDA do
			local tanda = {}
			for i = inicio, math.min(inicio + POR_TANDA - 1, total) do
				table.insert(tanda, lista[i])
			end
			-- pcall porque un id invalido hace tirar error a PreloadAsync y se
			-- llevaria por delante toda la precarga que falta.
			pcall(function()
				ContentProvider:PreloadAsync(tanda, function(id: string, estado: Enum.AssetFetchStatus)
					if estado ~= Enum.AssetFetchStatus.Success then
						table.insert(fallados, string.format("%s (%s)", id, estado.Name))
					end
				end)
			end)
			listos = math.min(inicio + POR_TANDA - 1, total)
			if cartel and cartel.Parent then
				cartel.Text = string.format("Cargando assets... %d/%d", listos, total)
			end
		end

		if cartel and cartel.Parent then
			local gui = cartel.Parent
			cartel.Text = string.format("Assets listos (%d)", total)
			task.wait(2)
			if gui then
				gui:Destroy()
			end
		end

		deposito:Destroy()
		print(string.format("[PRECARGA] %d assets pedidos, %d no cargaron", total, #fallados))
		for _, cual in ipairs(fallados) do
			warn("[PRECARGA] no cargo: " .. cual)
		end
	end)
end

return Precarga
