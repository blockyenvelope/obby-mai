--!nonstrict
-- Estado
-- Estado compartido del cliente del obby.
--
-- Antes estas variables vivían como locales sueltas al inicio de LocalScript,
-- donde cualquier función las leía y escribía. Al estar acá, cada módulo que
-- se extraiga del LocalScript puede pedir el mismo estado con:
--
--     local Estado = require(script.Parent.Estado)
--
-- Es una tabla compartida: todos los que la requieren ven la misma instancia,
-- así que escribir Estado.winsActuales desde un módulo se ve desde todos.
--
-- Nota: nombreDonante NO está acá a propósito. Dos funciones
-- (donacionCheemGod y donacionGatoBotas) lo reciben como parámetro con el
-- mismo nombre, así que moverlo requiere renombrar esos parámetros primero.

local Estado = {}

-- ===================== Movimiento y progreso =====================

Estado.isMoving = false
Estado.lastSafePlatform = nil
Estado.lastReachedIndex = 1
Estado.siguienteTipoForzado = nil
-- Mascota de empuje que esta viva ahora. La usa el vigilante que rota el
-- nombre del donante cuando varias donaciones del mismo tipo se acumulan.
Estado.esferaActual = nil
-- Las dos mascotas de un choque con barra. Cada lado lleva su propio cartel de
-- combo y se cuelga de la suya, asi que hay que poder llegar a ellas desde
-- donde se cuentan las donaciones.
Estado.mascotaTugPerro = nil
Estado.mascotaTugGato = nil

-- Interruptor del log de combos. Lo leen el LocalScript y el modulo Combo, asi
-- que con cambiarlo aca se prenden o apagan los dos a la vez.
Estado.DIAG_COMBO = false

-- ===================== Wins =====================

Estado.winsActuales = 0
Estado.winsMaximas = 10
Estado.enWinPlatform = false
Estado.winCooldown = false

-- ===================== Conteo final =====================

Estado.enConteoFinal = false
Estado.conteoFinalValor = 10
-- Donaciones que llegan durante el conteo final.
Estado.colaPostWin = {}

-- ===================== Cuenta regresiva de kick =====================

Estado.kickCountdownActivo = false
Estado.kickCountdownValor = 30

-- ===================== Efectos activos =====================

Estado.enEscudo = false
Estado.zaWarudoActivo = false

-- ===================== Ruleta =====================

Estado.ruletaActiva = false
Estado.ocultarNombreRuleta = false

-- ===================== Contador de win-menos =====================

Estado.contadorWinMenos = 1000
Estado.contadorWinMenosMax = 1000

-- ===================== Ajustes =====================

Estado.fovDonacion = 70
Estado.volumenDonacion = 100

-- ===================== Audio =====================

Estado.lastNotaPlayed = 0

-- ===================== Donante =====================

Estado.currentNombreDonante = ""

-- ===================== Referencias a la GUI =====================
-- Se llenan cuando se crea cada elemento.

Estado.nivelLabel = nil
Estado.winsLabel = nil
Estado.conteoFrame = nil
Estado.conteoLabel = nil
Estado.contadorWinMenosLabel = nil
Estado.kickCountdownFrame = nil
Estado.kickCountdownLabel = nil

-- ===================== Colas de donaciones =====================

Estado.colaEpica = {}
Estado.colaDonacion3 = {}
Estado.colaDonacion4 = {}
Estado.colaDonacion8 = {}
Estado.colaDonacion9 = {}
Estado.colaDonacionRuleta = {}
Estado.colaNombresWin = {}
Estado.colaNombresQuitar = {}
Estado.colaNombresCheemGod = {}
Estado.colaNombresCheemGod10 = {}
Estado.colaNombresCheemGod30 = {}

return Estado
