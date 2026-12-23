-- Legacy Sensational.lua URL now forwards to the maintained Drill City 512 loader.
-- The old 9A11B57A build targeted VanillaGuardLink (removed on place 512) and defaulted
-- to hook-heavy mode; it is archived at legacy/Sensational_9A11B57A.lua. Do not run it.
local okUrl, source = pcall(function()
	return game:HttpGet("https://raw.githubusercontent.com/Miors1-3/SENSATIONAL/main/drillcity_512/delta_loader.lua?v=20261222b")
end)
if not okUrl or type(source) ~= "string" then
	return
end

local compile = loadstring or load
local chunk = compile(source)
if type(chunk) == "function" then
	chunk()
end
