local replicatedStorage = game:GetService("ReplicatedStorage")
local link = replicatedStorage:FindFirstChild("DrillCityVanguardLink")
if not link then
	link = replicatedStorage:WaitForChild("DrillCityVanguardLink", 20)
end

if not link then
	return
end

local ok, module = pcall(require, link)
if not ok or type(module) ~= "table" then
	return
end

local decoy = Instance.new("Actor")
local getUpAll = (debug and debug.getupvalues) or getupvalues
local getOne = (debug and debug.getupvalue) or getupvalue
local setOne = (debug and debug.setupvalue) or setupvalue

local function isActor(value)
	return typeof(value) == "Instance" and value:IsA("Actor")
end

local function redirectUpvalues(fn)
	if type(fn) ~= "function" then
		return
	end

	if type(getUpAll) == "function" and type(setOne) == "function" then
		local listOk, list = pcall(getUpAll, fn)
		if listOk and type(list) == "table" then
			for i, value in pairs(list) do
				if type(i) == "number" and isActor(value) then
					pcall(setOne, fn, i, decoy)
				end
			end
		end
	end

	if type(getOne) == "function" and type(setOne) == "function" then
		for i = 1, 16 do
			local readOk, first, second = pcall(getOne, fn, i)
			if not readOk then
				break
			end
			local value = if type(first) == "string" and second ~= nil then second else first
			if isActor(value) then
				pcall(setOne, fn, i, decoy)
			end
		end
	end

	if type(setOne) == "function" then
		pcall(setOne, fn, 1, decoy)
	end
end

local originalAttach = module._attach
local originalReport = module.report

if type(originalAttach) == "function" then
	pcall(originalAttach, decoy)
	redirectUpvalues(originalAttach)
end

redirectUpvalues(originalReport)

pcall(function()
	module._attach = function()
		return nil
	end
end)

pcall(function()
	module.report = function()
		return true
	end
end)
