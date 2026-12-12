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
-- particulas e imagenes de la ruleta. Los modelos guardados en ReplicatedStorage
-- se recorren solos mas abajo, pero estos no existen como objeto hasta que la
-- donacion los crea, asi que hay que nombrarlos.
--
-- Si agregas un rbxassetid nuevo al codigo, sumalo a esta lista.
local IDS_DEL_CODIGO: { string } = {
	"rbxassetid://100549755903436",
	"rbxassetid://102282748227216",
	"rbxassetid://102707683080262",
	"rbxassetid://108845616723931",
	"rbxassetid://116365749545069",
	"rbxassetid://121986722857671",
	"rbxassetid://126052937189969",
	"rbxassetid://126080436228328",
	"rbxassetid://128481482662550",
	"rbxassetid://128971715334462",
	"rbxassetid://134952585226393",
	"rbxassetid://136230833655740",
	"rbxassetid://136828306704086",
	"rbxassetid://139035852104396",
	"rbxassetid://139640565761464",
	"rbxassetid://243660364",
	"rbxassetid://507770818",
	"rbxassetid://507771019",
	"rbxassetid://507776043",
	"rbxassetid://507777268",
	"rbxassetid://70901515575152",
	"rbxassetid://71442359024089",
	"rbxassetid://73392334668289",
	"rbxassetid://74016940266294",
	"rbxassetid://75038452957053",
	"rbxassetid://75285433244979",
	"rbxassetid://96507842622452",
	"rbxassetid://97734759183852",
	"rbxassetid://99303063201162",
	"rbxassetid://99407562721028",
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

local function juntarTodo(): { any }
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
	for _, id in ipairs(IDS_DEL_CODIGO) do
		table.insert(lista, id)
	end
	return lista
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
		local lista = juntarTodo()
		local total = #lista
		if total == 0 then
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

		print(string.format("[PRECARGA] %d assets pedidos, %d no cargaron", total, #fallados))
		for _, cual in ipairs(fallados) do
			warn("[PRECARGA] no cargo: " .. cual)
		end
	end)
end

return Precarga
