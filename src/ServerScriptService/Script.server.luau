-- Script en ServerScriptService
local Players = game:GetService("Players")

-- Whitelist de UserIDs permitidos
local whitelist = {
	1463044587,
	502864203,
	8089970747,-- Blocky
}

local function estaPermitido(userId)
	for _, id in ipairs(whitelist) do
		if id == userId then
			return true
		end
	end
	return false
end

Players.PlayerAdded:Connect(function(player)
	if not estaPermitido(player.UserId) then
		player:Kick("Esta experiencia es privada. No tienes acceso.")
	end
end)

-- Dance para NPC Blocky
task.spawn(function()
	task.wait(3)
	local npc = workspace:WaitForChild("Spawn"):WaitForChild("Model"):FindFirstChild("Blocky")
	if npc then
		local hrp = npc:FindFirstChild("HumanoidRootPart")
		if hrp then
			hrp.Anchored = false
		end

		local humanoid = npc:FindFirstChild("Humanoid")
		if humanoid then
			local animator = humanoid:FindFirstChild("Animator")
			if not animator then
				animator = Instance.new("Animator")
				animator.Parent = humanoid
			end
			local anim = Instance.new("Animation")
			anim.AnimationId = "rbxassetid://507770818"
			local track = animator:LoadAnimation(anim)
			track.Looped = true
			track:Play()
		end

		task.wait(0.5)
		if hrp then
			hrp.Anchored = true
		end
	end
end)

-- Dance para NPC Blocky
task.spawn(function()
	task.wait(3)
	local npc = workspace:WaitForChild("Spawn"):WaitForChild("Model"):FindFirstChild("Mai")
	if npc then
		local hrp = npc:FindFirstChild("HumanoidRootPart")
		if hrp then
			hrp.Anchored = false
		end

		local humanoid = npc:FindFirstChild("Humanoid")
		if humanoid then
			local animator = humanoid:FindFirstChild("Animator")
			if not animator then
				animator = Instance.new("Animator")
				animator.Parent = humanoid
			end
			local anim = Instance.new("Animation")
			anim.AnimationId = "rbxassetid://507777268"
			local track = animator:LoadAnimation(anim)
			track.Looped = true
			track:Play()
		end

		task.wait(0.5)
		if hrp then
			hrp.Anchored = true
		end
	end
end)

-- Dance para MVPs
task.spawn(function()
	task.wait(3)

	local mvps = {
		{nombreModelo = "WinterMVP", animId = "rbxassetid://507771019"},
		{nombreModelo = "HoneyMVP",  animId = "rbxassetid://507776043"},
		{nombreModelo = "FlippyMVP", animId = "rbxassetid://507777268"},
	}

	for _, mvp in ipairs(mvps) do
		local npc = workspace:FindFirstChild(mvp.nombreModelo)
		if npc then
			local hrp = npc:FindFirstChild("HumanoidRootPart")
			if hrp then
				hrp.Anchored = false
			end

			local humanoid = npc:FindFirstChild("Humanoid")
			if humanoid then
				local animator = humanoid:FindFirstChild("Animator")
				if not animator then
					animator = Instance.new("Animator")
					animator.Parent = humanoid
				end
				local anim = Instance.new("Animation")
				anim.AnimationId = mvp.animId
				local track = animator:LoadAnimation(anim)
				track.Looped = true
				track:Play()
			end

			task.wait(0.5)
			if hrp then
				hrp.Anchored = true
			end
		end
	end
end)

-- Dance para NPCNuevo
task.spawn(function()
	task.wait(3)
	local npc = workspace:FindFirstChild("NPCNuevo")
	if npc then
		local hrp = npc:FindFirstChild("HumanoidRootPart")
		if hrp then
			hrp.Anchored = false
		end
		local humanoid = npc:FindFirstChild("Humanoid")
		if humanoid then
			local animator = humanoid:FindFirstChild("Animator")
			if not animator then
				animator = Instance.new("Animator")
				animator.Parent = humanoid
			end
			local anim = Instance.new("Animation")
			anim.AnimationId = "rbxassetid://507777268"
			local track = animator:LoadAnimation(anim)
			track.Looped = true
			track:Play()
		end
		task.wait(0.5)
		if hrp then
			hrp.Anchored = true
		end
	end
end)