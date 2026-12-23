-- Delta / Android one-paste loader for Drill City 512.
-- Join the game first, then run this in the Delta terminal.
local base = "https://raw.githubusercontent.com/Miors1-3/SENSATIONAL/main/drillcity_512/"
local version = "20261222b"

if type(getgenv) == "function" then
	local okEnv, envTable = pcall(getgenv)
	if okEnv and type(envTable) == "table" then envTable.__m_exec_name = "Delta" end
end

local function httpGet(url)
	local ok, body = pcall(function() return game:HttpGet(url) end)
	if ok and type(body) == "string" and #body > 0 then return body end
	local req = rawget(_G, "request") or rawget(_G, "http_request")
	if type(req) == "function" then
		local ok2, resp = pcall(req, { Url = url, Method = "GET" })
		if ok2 and type(resp) == "table" and type(resp.Body) == "string" then return resp.Body end
	end
	return nil
end

if not game:IsLoaded() then game.Loaded:Wait() end
local replicatedStorage = game:GetService("ReplicatedStorage")
for _ = 1, 80 do
	if replicatedStorage:FindFirstChild("DrillCityVanguardLink") then break end
	task.wait(0.25)
end

local source = httpGet(base .. "Sensational_VanguardNavPortable.lua?v=" .. version)
if not source then
	warn("DrillCity download failed")
	return
end

local loaderFn = loadstring or load
local chunk = loaderFn(source)
if type(chunk) ~= "function" then
	warn("DrillCity load failed")
	return
end
chunk()
