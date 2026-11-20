# Obby de Mai

Obby privado de 1000 niveles en Roblox, con integración de donaciones de TikTok vía Stream2Earn.
Hecho para una sola jugadora (Mai) y para que el stream pueda intervenir la partida en vivo.

## Cómo está armado esto

- El código vive en disco, en `src/`, y se sincroniza a Roblox Studio con **Rojo** (`rojo serve`).
- La **geometría de los niveles se queda en Studio**: `Workspace` no está mapeado en
  `default.project.json` a propósito. Rojo solo maneja scripts y datos.
- Mapeo de carpetas:
  - `src/ServerScriptService/` → lógica autoritativa del servidor
  - `src/ReplicatedStorage/` → módulos y datos compartidos cliente/servidor
  - `src/StarterPlayerScripts/` → código de cliente
  - `src/ServerStorage/` → recursos solo-servidor
  - `src/StarterGui/` → interfaz

## Reglas de código

- Luau, no Lua 5.1. `--!strict` en todo módulo nuevo; tipos explícitos en las APIs públicas.
- `task.wait`, `task.spawn`, `task.delay`. Nunca `wait()`, `spawn()`, `delay()`.
- Nada de `BodyVelocity` / `BodyPosition`: usa `LinearVelocity`, `AlignPosition` y el resto
  de constraints modernos.
- `:GetPropertyChangedSignal()` y eventos antes que loops de polling.
- Un módulo por responsabilidad, con `return` de una tabla tipada. Sin estado global suelto.
- Nombres y comentarios en español; identificadores de código en inglés.

## Seguridad cliente/servidor

- **El cliente nunca es autoridad.** El servidor valida todo: llegada a checkpoint, progreso de
  nivel, teletransportes, recompensas.
- Un `RemoteEvent` que el cliente dispara es un input, no un hecho. Validar siempre origen,
  tipo y rango de los argumentos antes de actuar.
- Los efectos de donación los aplica el servidor. El cliente solo recibe el resultado.
- Nada de `loadstring` ni de ejecutar strings que vengan de fuera.

## Arquitectura de niveles

- Un nivel es **data**, no un script: una entrada en una tabla
  (`{id, kit, dificultad, obstáculos, checkpoint}`).
- La geometría se construye desde kits reutilizables mediante un generador. No se escriben
  1000 scripts: se escriben kits y se generan los niveles.
- Si hace falta un nivel con lógica propia, va como excepción declarada en su entrada de data,
  nunca como un caso especial escondido en el generador.

## Donaciones (Stream2Earn)

- Un solo mapa `tipo de donación → efecto`, en un módulo de datos compartido.
- Un dispatcher lee ese mapa y aplica el efecto. Agregar un efecto nuevo = una fila nueva,
  nunca un `if` más en el dispatcher.
- Los efectos deben ser idempotentes y acotados en el tiempo: una donación repetida no puede
  dejar el juego en un estado roto.

## Flujo de trabajo

- Antes de un cambio grande: plan mode, y el plan se revisa antes de ejecutar.
- Después de tocar código: verificar en Studio, no asumir. Si el Studio MCP está conectado,
  correr el Luau de prueba y leer el output.
- Un cambio = un commit con mensaje en español.

## Cuando me equivoque

Si Claude comete un error de convención o de API, la regla correspondiente se agrega a este
archivo en el mismo turno, para que no se repita.
