--!nonstrict
-- Camara
-- Dueño único de la cámara del cliente.
--
-- El problema que resuelve: antes cada efecto creaba su propia conexión
-- RenderStepped y la guardaba en una variable local suya. Si el efecto salía
-- por un camino que no pasaba por su :Disconnect(), esa conexión seguía
-- escribiendo camera.CFrame en cada frame para siempre, y la cámara se veía
-- congelada aunque el resto del juego funcionara.
--
-- Acá solo puede haber UNA conexión viva a la vez. Pedir la cámara apaga
-- automáticamente a quien la tuviera antes.
--
-- Uso:
--     Camara.usar("choque", function(cam)
--         cam.CFrame = CFrame.new(...)
--     end, 70)
--
--     Camara.soltar("choque")   -- solo si sigue siendo tuya
--     Camara.normal()           -- devolvérsela al jugador, pase lo que pase

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local FOV_NORMAL = 70

-- Registro temporal para depurar. Poner en false para apagarlo.
local DIAG = false

local Camara = {}

local conexion = nil
local dueno = nil

local function anotar(accion: string, quien: string?)
	if not DIAG then
		return
	end
	print(string.format("[CAM] %-8s quien=%s  dueno_antes=%s",
		accion, tostring(quien), tostring(dueno)))
end

-- La cámara cambia de instancia cuando el personaje reaparece, así que se
-- consulta cada vez en lugar de guardarla.
local function actual()
	return workspace.CurrentCamera
end

-- Apaga la conexión activa, sea de quien sea, y deja la cámara donde está.
-- Para el código que va a tomar el control inmediatamente después.
function Camara.cortar()
	anotar("cortar", nil)
	if conexion then
		conexion:Disconnect()
		conexion = nil
	end
	dueno = nil
end

-- Toma el control de la cámara. `actualizar` recibe la cámara y el delta time,
-- y se llama en cada frame. `fov` es opcional.
function Camara.usar(nombre: string, actualizar: (Camera, number) -> (), fov: number?)
	anotar("usar", nombre)

	if conexion then
		conexion:Disconnect()
		conexion = nil
	end
	dueno = nil

	local cam = actual()
	if not cam then
		if DIAG then
			print("[CAM] usar ABORTADO: no hay CurrentCamera")
		end
		return
	end

	dueno = nombre
	cam.CameraType = Enum.CameraType.Scriptable
	if fov then
		cam.FieldOfView = fov
	end

	conexion = RunService.RenderStepped:Connect(function(dt)
		local c = actual()
		if not c then
			return
		end
		actualizar(c, dt)
	end)
end

-- Devuelve la cámara al jugador. No pregunta de quién era.
function Camara.normal()
	anotar("normal", nil)

	if conexion then
		conexion:Disconnect()
		conexion = nil
	end
	dueno = nil

	local cam = actual()
	if not cam then
		return
	end

	cam.CameraType = Enum.CameraType.Custom
	cam.FieldOfView = FOV_NORMAL

	local personaje = Players.LocalPlayer and Players.LocalPlayer.Character
	local humanoide = personaje and personaje:FindFirstChildOfClass("Humanoid")
	if humanoide then
		cam.CameraSubject = humanoide
	end
end

-- Suelta la cámara solo si todavía es tuya. Evita que la limpieza tardía de un
-- efecto viejo apague la cámara que otro efecto acaba de encender.
function Camara.soltar(nombre: string): boolean
	if dueno ~= nombre then
		anotar("soltar-NO", nombre)
		return false
	end
	anotar("soltar-SI", nombre)
	Camara.normal()
	return true
end

-- Quién la tiene ahora, o nil si está en modo normal. Útil para depurar.
function Camara.dueno(): string?
	return dueno
end

if DIAG then
	print("[CAM] modulo Camara cargado, registro activo")
end

return Camara
