-- Drill City place-512 navigation build (Delta/Lynx)
--!nocheck
-- Vanguard place-512 link disarmer v2 (portable upvalue APIs).
-- Run AFTER joining Drill City. It does not hook methods, remotes, or the actor VM.
-- The caller can invoke it directly; it is also safe to prepend to the cheat script.
local ARM = {}
ARM.version = "place512-arm-v2"

local LOGNAME = "vanguard_place512_arm_v2.log"
local function log(msg)
    pcall(appendfile, LOGNAME, string.format("[%.3f] %s\n", os.clock(), tostring(msg)))
end

local function global(name)
    local ok, v = pcall(function()
        if type(getgenv) == "function" then
            local g = getgenv()
            if type(g) == "table" and g[name] ~= nil then return g[name] end
        end
    end)
    if ok and v ~= nil then return v end
    if type(__ENV) == "table" and rawget(__ENV, name) ~= nil then return rawget(__ENV, name) end
    local okg, v2 = pcall(function() return _G[name] end)
    if okg then return v2 end
    return nil
end

local dbg = (type(debug) == "table" and debug) or nil
local api_getOne = (dbg and type(dbg.getupvalue) == "function" and dbg.getupvalue)
    or (type(getupvalue) == "function" and getupvalue)
local api_setOne = (dbg and type(dbg.setupvalue) == "function" and dbg.setupvalue)
    or (type(setupvalue) == "function" and setupvalue)
local api_getAll = (dbg and type(dbg.getupvalues) == "function" and dbg.getupvalues)
    or (type(getupvalues) == "function" and getupvalues)

local function getOneValue(fn, i)
    if not api_getOne then return false, nil end
    local p = table.pack(pcall(api_getOne, fn, i))
    if not p[1] then return false, nil end
    return true, if p.n >= 3 then p[3] else p[2]
end

local function setOneValue(fn, i, value)
    if not api_setOne then return false end
    local ok = pcall(api_setOne, fn, i, value)
    return ok
end

local function isActor(v)
    return typeof(v) == "Instance" and v:IsA("Actor")
end

local function redirectActorUpvalues(fn, decoy)
    if type(fn) ~= "function" then return false, 0 end
    local before = 0
    if api_getAll then
        local ok, ups = pcall(api_getAll, fn)
        if ok and type(ups) == "table" then
            for i, v in pairs(ups) do
                if type(i) == "number" and isActor(v) then
                    if setOneValue(fn, i, decoy) then before += 1 end
                end
            end
        end
    end
    -- Layout fallback: the link functions had their Actor at upvalue 1 in place 508/512.
    if before == 0 then
        for i = 1, 32 do
            local ok, v = getOneValue(fn, i)
            if not ok then break end
            if isActor(v) then
                if setOneValue(fn, i, decoy) then before += 1 end
            end
        end
    end
    if before == 0 then
        -- Last resort: try the known slot even if get-upvalue was unavailable.
        local ok, v = getOneValue(fn, 1)
        if (ok and isActor(v)) or not ok then
            if setOneValue(fn, 1, decoy) then before = 1 end
        end
    end
    -- Verify: read back slots and count Actor==decoy.
    local verified = 0
    if api_getAll then
        local ok, ups = pcall(api_getAll, fn)
        if ok and type(ups) == "table" then
            for _, v in pairs(ups) do if v == decoy then verified += 1 end end
        end
    end
    if verified == 0 then
        for i = 1, 32 do
            local ok, v = getOneValue(fn, i)
            if not ok then break end
            if v == decoy then verified += 1 end
        end
    end
    return verified > 0, verified
end

function ARM.armOnce()
    if type(game) ~= "userdata" then return false, "no-game" end
    local RS = game:GetService("ReplicatedStorage")
    local link = RS:FindFirstChild("DrillCityVanguardLink")
    if not link then
        local ok, waited = pcall(function() return RS:WaitForChild("DrillCityVanguardLink", 5) end)
        link = if ok then waited else nil
    end
    if not link then return false, "link-missing" end

    local okReq, module = pcall(require, link)
    if not okReq or type(module) ~= "table" then
        return false, "require-failed: " .. tostring(module)
    end

    local okDecoy, decoy = pcall(Instance.new, "Actor")
    if not okDecoy or not decoy then return false, "decoy-failed" end

    local origAttach, origReport = module._attach, module.report
    local attachChanged, attachN = false, 0
    local reportChanged, reportN = false, 0
    if type(origAttach) == "function" then
        pcall(origAttach, decoy)
        attachChanged, attachN = redirectActorUpvalues(origAttach, decoy)
    end
    if type(origReport) == "function" then
        reportChanged, reportN = redirectActorUpvalues(origReport, decoy)
    end

    local okA, errA = pcall(function() module._attach = function() return nil end end)
    local okR, errR = pcall(function() module.report = function() return true end end)
    local okReport = okR and type(module.report) == "function"
    local result = {
        ok = okA and okReport,
        attachUpvalueChanged = attachChanged,
        reportUpvalueChanged = reportChanged,
        attachUpvalues = attachN,
        reportUpvalues = reportN,
        stubbed = okA and okR,
        err = tostring(errA or errR),
    }
    log(string.format("ARMED v=%s attachUV=%s/%d reportUV=%s/%d stubs=%s ok=%s",
        ARM.version, tostring(attachChanged), attachN, tostring(reportChanged), reportN,
        tostring(result.stubbed), tostring(result.ok)))
    return result
end

-- Wait for the game/link to appear. This is what makes the script usable without AutoExec:
-- it can be started from any executor console after joining (or as a task from a manual inject).
function ARM.waitAndArm(maxSeconds)
    local deadline = os.clock() + (maxSeconds or 60)
    local last = "not tried"
    while os.clock() < deadline do
        local ok, res = pcall(ARM.armOnce)
        if ok and type(res) == "table" and res.ok then return res end
        last = if ok then tostring(res) else tostring(res)
        task.wait(0.25)
    end
    log("WAIT_FAILED " .. tostring(last))
    return { ok = false, err = last }
end

rawset(getgenv and getgenv() or _G, "__vg_arm_portable", ARM)

local __arm_ok, __arm_res = pcall(ARM.waitAndArm, 20)
if not (__arm_ok and type(__arm_res) == "table" and __arm_res.ok) then
    return
end

-- local session helpers
-- single-file build
-- ============================================================================
-- Sensational / Drill City: Chicago — merged single-file AFK build (guardPayloadVersion v7i)
-- UI: LTK Hub / xsx v2 Purple Accent Edition via MiorUI adapter.
-- Tabs: Fries | Home | Auto Box | Combat | Crypto | Visuals | Config.
-- Defaults: Combat OFF, ESP OFF, CFrame tunnel OFF, Auto-Rejoin OFF, WallPhase disabled (nav only).
-- Drag safety: zero InputObject.Target indexing anywhere in executable code.
-- ============================================================================

local __ENV = (function()
	local ok, env = pcall(function()
		if type(getgenv) == "function" then return getgenv() end
	end)
	local root = if ok and type(env) == "table" then env else _G
	return setmetatable({}, { __index = root })
end)()

-- ==== simplebypass A/B switches (task-33) ====
-- Set these on getgenv() BEFORE this script runs; no code edit needed.
--   __m_simple_bypass = true   v5-style baseline. Implies:
--                              no_envharden + no_newcclosure + no_cachedsend
--                              (does NOT disable Adonis; set __m_no_adonis=true explicitly).
--   __m_no_adonis      = true  Skip ADONIS_PATCH (30 s retry + rescue) and SERENITY_PATCH.
--   __m_no_serenity    = true  Skip SERENITY_PATCH only (keep ADONIS_PATCH).
--   __m_no_envharden   = true  Skip the actor/env harden that removes executor globals.
--   __m_no_newcclosure = true  Plain Lua hook callbacks via hookmetamethod/hookfunction (v5 style)
--                              instead of newcclosure-wrapped callbacks (v6+).
--   __m_no_cachedsend  = true  Skip the cached Actor.SendMessage + InvokeServerAsync hooks.
local __m_simple_bypass = rawget(__ENV, "__m_simple_bypass") ~= false
-- Simple mode still neutralizes Adonis: the MCP/connector path must run while
-- the detector is present. Only an explicit __m_no_adonis=true opts out.
local __m_no_adonis = rawget(__ENV, "__m_no_adonis") ~= false
local __m_no_envharden = rawget(__ENV, "__m_no_envharden") == true or __m_simple_bypass
local __m_no_newcclosure = rawget(__ENV, "__m_no_newcclosure") == true or __m_simple_bypass
local __m_no_cachedsend = rawget(__ENV, "__m_no_cachedsend") == true or __m_simple_bypass

do
	local expectedPlace = 74600544691853
	local expectedGame = 10771684661
	if game.PlaceId ~= expectedPlace and game.GameId ~= expectedGame then
		return
	end
end

local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local PathfindingService = game:GetService("PathfindingService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local _cgOk, _cg = pcall(function() return game:GetService("CoreGui") end)
local CoreGui = if _cgOk and _cg then _cg else nil
local Workspace = workspace

local LocalPlayer = Players.LocalPlayer
local UiParent = nil
local CoreGuiRoot = nil
local uiAlive = true

-- session link
local guardFilterStatus = "not installed"
local guardLinkStatus = "not installed"
local guardActorStatus = "not attempted"
local guardActorDetail = nil
local guardActorPresent = false
local guardBootClock = os.clock()
local guardPayloadVersion = "v7i"
local guardActorSeen = false
local findGuardActor
local guardLinkMarkerKey = (function()
	local ok, rng = pcall(function() return Random.new() end)
	if ok and rng then
		return string.format("_s%x%x", rng:NextInteger(1, 0x3fffffff), rng:NextInteger(1, 0x3fffffff))
	end
	return string.format("_s%x%x", math.random(1, 0x3fffffff), math.random(1, 0x3fffffff))
end)()
local guardClearLoopStarted = false
local activeCodeTable = nil
local notifyStatusChanged = nil
local capturedHandshake = nil
local lastGcCallbackScan = -math.huge

local function getSessionLogPath(prefix)
	local uid = "0"
	pcall(function()
		local lp = Players.LocalPlayer
		if lp and lp.UserId then
			uid = tostring(lp.UserId)
		end
	end)
	return prefix .. "_" .. uid .. ".log"
end

local function mlog(msg)
	pcall(function()
		local logPath = getSessionLogPath("session_notes")
		local line = "[" .. string.format("%.3f", os.clock()) .. "] " .. tostring(msg) .. "\n"
		if type(appendfile) == "function" then
			appendfile(logPath, line)
		else
			local old = ""
			if type(isfile) == "function" and isfile(logPath) then
				local ok, data = pcall(readfile, logPath)
				if ok then
					old = data or ""
				end
			end
			if type(writefile) == "function" then
				writefile(logPath, old .. line)
			end
		end
	end)
end
mlog("script start place=" .. tostring(game.PlaceId) .. " name=" .. tostring(game.Name))
mlog("SIMPLEBYPASS switches simple=" .. tostring(__m_simple_bypass)
	.. " no_adonis=" .. tostring(__m_no_adonis)
	.. " no_envharden=" .. tostring(__m_no_envharden)
	.. " no_newcclosure=" .. tostring(__m_no_newcclosure)
	.. " no_cachedsend=" .. tostring(__m_no_cachedsend)
	.. " sprint=walkspeed")

-- ADONIS_PATCH_BEGIN
-- Adonis Anti-Cheat neutralization, adapted inline from Patchdonis by roniscoool
-- (github.com/SynapticASYNC/Patchdonis, GPLv3; reviewed raw 1,807 B SHA-256
-- 3F2DD3BD45309A2A6EBCE273EB4ACC474BFE12110E199E188EEDB6E1548030EE).
-- v9: the first pass now runs immediately AND a background retry loop runs for 30 s.
-- Reason: with AutoExec the first pass ran before Adonis loaded (closed=0 tables=0);
-- Adonis modules can load after the game is up. A late Adonis detection would kick
-- "Exploiting" even though Watchdog reports were blocked. The retry loop closes
-- newly spawned Anti threads and hooks client.Anti as soon as it appears.
-- All guarded; a no-op when Adonis is absent. Logs ADONIS_PATCH / ADONIS_SCAN.
if not __m_no_adonis then
	local __hooked = rawget(__ENV, "__m_adonis_hooked")
	if type(__hooked) ~= "table" then
		__hooked = setmetatable({}, { __mode = "k" })
		rawset(__ENV, "__m_adonis_hooked", __hooked)
	end
	local function __adonisHalt()
		-- Never yield from a hook callback: a non-yieldable caller would emit a
		-- ScriptContext error, which is exactly the signal the guard watches for.
		-- Return true like the original Detected does; some callers loop until
		-- it reports success, so a bare nil can cause a long busy stall.
		return true
	end
	local function __adonisPass(iter)
		local closed, tablesFound, hooked = 0, 0, 0
		local errs = {}
		local function noteErr(where, err)
			if #errs < 4 then errs[#errs + 1] = tostring(where) .. ":" .. tostring(err) end
		end
		-- Keep Adonis threads alive so their own name/tamper heartbeat keeps
		-- working. Only Detected is replaced below; hooking the full API table
		-- (Launch/RLocked/AddDetector) can stall Adonis's loop threads.
		local tables = nil
		if type(filtergc) == "function" then
			local okF, res = pcall(filtergc, "table", { IgnoreExecutor = true, Keys = { "RLocked", "Detected" } }, false)
			if okF and type(res) == "table" then tables = res else noteErr("filtergc", res) end
		end
		if not tables and type(getgc) == "function" then
			local okG, all = pcall(getgc, true)
			if okG and type(all) == "table" then
				tables = {}
				for _, v in ipairs(all) do
					if type(v) == "table" and type(v.RLocked) == "function" and type(v.Detected) == "function" then
						tables[#tables + 1] = v
					end
				end
			end
		end
		local isHooked = isfunctionhooked
		if type(isHooked) ~= "function" then isHooked = ishooked end
		local hookFn = hookfunction
		if type(tables) == "table" and type(hookFn) == "function" then
			tablesFound = #tables
			for _, tbl in ipairs(tables) do
				-- Only Detected is a report sink. Hooking the whole Anti API table
				-- (RLocked/AddDetector/etc.) can stall Adonis's own loop threads.
				for key, fn in pairs(tbl) do
					if key == "Detected" and type(fn) == "function" and not __hooked[fn] then
						local already = false
						if type(isHooked) == "function" then
							local okH, h = pcall(isHooked, fn)
							already = okH and h == true
						end
						if already then
							__hooked[fn] = true
						else
							local okHook, err = pcall(hookFn, fn, __adonisHalt)
							if okHook then
								__hooked[fn] = true
								hooked += 1
							else
								noteErr("hook", err)
							end
						end
					end
				end
			end
		elseif type(tables) == "table" then
			tablesFound = #tables
			noteErr("hook", "hookfunction unavailable")
		end
		return closed, tablesFound, hooked, errs
	end
	local c0, t0, h0, e0 = __adonisPass(0)
	rawset(__ENV, "__m_adonis_patched", true)
	mlog("ADONIS_PATCH closed=" .. tostring(c0) .. " tables=" .. tostring(t0) .. " hooked=" .. tostring(h0) .. (#e0 > 0 and (" err=" .. table.concat(e0, "; ")) or ""))
	task.spawn(function()
		local totalClosed, totalHooked = c0, h0
		local prevTables = t0
		for iter = 1, 30 do
			if not uiAlive then break end
			task.wait(1)
			if not uiAlive then break end
			local c, t, h, e = __adonisPass(iter)
			totalClosed += c
			totalHooked += h
			if c > 0 or t > 0 or h > 0 or e[1] then
				mlog("ADONIS_SCAN iter=" .. tostring(iter) .. " closed=" .. tostring(c) .. " tables=" .. tostring(t) .. " hooked=" .. tostring(h) .. (#e > 0 and (" err=" .. table.concat(e, "; ")) or ""))
				prevTables = t
			elseif iter <= 3 then
				mlog("ADONIS_SCAN iter=" .. tostring(iter) .. " closed=0 tables=0 hooked=0")
			end
		end
		if totalClosed > 0 or totalHooked > 0 then
			mlog("ADONIS_PATCH_DONE closed=" .. tostring(totalClosed) .. " hooked=" .. tostring(totalHooked))
		end
		-- A late/second Adonis module can arrive long after load. Keep checking
		-- for new tables for the life of this injected process (cheap table scan).
		while uiAlive do
			task.wait(10)
			local c, t, h, e = __adonisPass(0)
			if c > 0 or h > 0 or e[1] then
				mlog("ADONIS_RESCUE closed=" .. tostring(c) .. " tables=" .. tostring(t) .. " hooked=" .. tostring(h) .. (#e > 0 and (" err=" .. table.concat(e, "; ")) or ""))
			end
		end
	end)
else
	mlog("ADONIS_PATCH skipped (__m_no_adonis)")
end
-- ADONIS_PATCH_END
-- SERENITY_PATCH_BEGIN — adapted from the user-provided snippet (Dec 19 2026).
-- Single-constant match works for current Adonis Detected; hardened to honor
-- __m_no_adonis / __m_no_serenity, exclude executor closures, avoid yielding
-- inside hooks, preserve wrong-self Kick pass-through, and delegate
-- RefreshHairs filtering to shared egressPolicy.allowRefresh.
if not __m_no_adonis and rawget(__ENV, "__m_no_serenity") ~= true then
	local function slog(x) pcall(mlog, "SERENITY_" .. tostring(x)) end
	local function wrapSerenity(fn)
		if not __m_no_newcclosure and type(newcclosure) == "function" then
			local okW, wrapped = pcall(newcclosure, fn)
			if okW and type(wrapped) == "function" then return wrapped end
		end
		return fn
	end
	local function alreadyHookedFn(fn)
		if type(isfunctionhooked) ~= "function" then return false end
		local okH, res = pcall(isfunctionhooked, fn)
		return okH and res == true
	end
	local Detected = nil
	if type(filtergc) == "function" then
		pcall(function()
			local cand = filtergc("function", { Constants = { "Detected" }, IgnoreExecutor = true }, true)
			if type(cand) == "function" then
				local isExec = false
				if type(isexecutorclosure) == "function" then
					local okE, resE = pcall(isexecutorclosure, cand)
					isExec = okE and resE == true
				end
				if not isExec then Detected = cand end
			end
		end)
	end
	local closed, failed = 0, 0
	pcall(function()
		if type(getreg) == "function" and type(debug) == "table" and type(debug.info) == "function" then
			for _, t in next, getreg() do
				if type(t) == "thread" then
					local ok, src = pcall(debug.info, t, 1, "s")
					if ok and src and (src:match("%.Core%.Anti") or src:match("%.Plugins%.AntiCheat")) then
						if pcall(coroutine.close, t) then closed += 1 else failed += 1 end
					end
				end
			end
		end
	end)
	slog(string.format("THREADS closed=%d failed=%d", closed, failed))
	if type(Detected) == "function" and type(hookfunction) == "function" then
		if not alreadyHookedFn(Detected) then
			-- Non-yielding halt: yielding inside a C-call / non-yieldable caller
			-- emits ScriptContext.Error (monitored by VanillaGuard).
			local Hook = wrapSerenity(function(...)
				slog("DETECTED_HOOK_BLOCKED")
				return true
			end)
			if type(setstackhidden) == "function" then pcall(setstackhidden, Hook, true) end
			local ok, err = pcall(hookfunction, Detected, Hook)
			slog("DETECTED hooked=" .. tostring(ok) .. " err=" .. tostring(err))
		else
			slog("DETECTED already_hooked=true")
		end
	else
		slog("DETECTED found=false")
	end
	local lp = game:GetService("Players").LocalPlayer
	if lp and type(hookfunction) == "function" and type(lp.Kick) == "function" then
		if not alreadyHookedFn(lp.Kick) and rawget(__ENV, "__m_serenity_kick") ~= true then
			local old
			local Hook = wrapSerenity(function(...)
				if select("#", ...) < 1 or select(1, ...) ~= lp then
					return old(...)
				end
				local fromExec = type(checkcaller) == "function" and checkcaller() == true
				if not fromExec then
					slog("KICK_BLOCKED")
					return nil
				end
				return old(...)
			end)
			if type(setstackhidden) == "function" then pcall(setstackhidden, Hook, true) end
			local ok, oldFn = pcall(hookfunction, lp.Kick, Hook)
			if ok then
				old = oldFn
				rawset(__ENV, "__m_serenity_kick", true)
			end
			slog("KICK hooked=" .. tostring(ok))
		else
			slog("KICK already_hooked=true")
		end
	end
	local okNet, Net = pcall(function()
		local rs = game:GetService("ReplicatedStorage")
		local shared = rs:FindFirstChild("Shared") or rs:WaitForChild("Shared", 5)
		local netMod = shared and (shared:FindFirstChild("Net") or shared:WaitForChild("Net", 5))
		return netMod and require(netMod) or nil
	end)
	if okNet and type(Net) == "table" and type(Net.Fire) == "function" and type(hookfunction) == "function" then
		if rawget(__ENV, "__m_serenity_netfire") == true then
			slog("NETFIRE already_hooked=true")
		else
			local oldFire
			local HookFire = wrapSerenity(function(r, ...)
				if r == "RefreshHairs" then
					local pol = rawget(__ENV, "__m_egress_policy")
					if type(pol) == "table" and type(pol.allowRefresh) == "function" then
						if pol.allowRefresh(table.pack(r, ...)) then
							return oldFire(r, ...)
						end
					end
					slog("REFRESHHAIRS_BLOCKED")
					return nil
				end
				return oldFire(r, ...)
			end)
			local ok, oldFn = pcall(hookfunction, Net.Fire, HookFire)
			if ok then
				oldFire = oldFn
				rawset(__ENV, "__m_serenity_netfire", true)
			end
			slog("NETFIRE hooked=" .. tostring(ok))
		end
	else
		slog("NETFIRE unavailable")
	end
else
	mlog("SERENITY_PATCH skipped (__m_no_adonis / __m_no_serenity)")
end
-- SERENITY_PATCH_END

do
	local prevCleanup = rawget(__ENV, "__m_clean")
	if type(prevCleanup) == "function" then
		pcall(prevCleanup)
	end
	-- v6 hot re-exec: drop per-run re-injection flags; keep the shared egress
	-- hook/policy singletons so we never double-hook hookfunction closures.
	rawset(__ENV, "__m_reinject_now", nil)
	rawset(__ENV, "__m_reinjecting", nil)
	rawset(__ENV, "__m_reinject_ready", nil)
	rawset(__ENV, "__m_egress_legacy", nil)
	local conns = {}
	local steer = {
		active = false,
		target = nil,
		bound = false,
	}
	rawset(__ENV, "__m_conns", conns)
	rawset(__ENV, "__m_steer", steer)
	rawset(__ENV, "__m_track", function(conn)
		if conn then
			conns[#conns + 1] = conn
		end
		return conn
	end)

	local RS = game:GetService("ReplicatedStorage")
	local RF = game:GetService("ReplicatedFirst")
	local RunService = game:GetService("RunService")
	local genv = __ENV

	local watchedRemotes = rawget(__ENV, "__m_watched")
	if type(watchedRemotes) ~= "table" then
		watchedRemotes = {}
		rawset(__ENV, "__m_watched", watchedRemotes)
	end
	-- v6: rescan the whole Actor subtree (not just direct children), follow
	-- ObjectValue.Value changes, and react to late/replaced Watchdog Actors.
	local watchedOV = {}
	local refreshWatchedRemotes
	local function tagWatchdogRemote(v)
		if typeof(v) == "Instance" and (v:IsA("RemoteEvent") or v:IsA("UnreliableRemoteEvent")) then
			watchedRemotes[v] = "watchdog"
		end
	end
	local function scanObjectValue(ov)
		pcall(function()
			local okv, v = pcall(function() return ov.Value end)
			if okv then tagWatchdogRemote(v) end
			if not watchedOV[ov] then
				watchedOV[ov] = true
				local okc, conn = pcall(function()
					return ov:GetPropertyChangedSignal("Value"):Connect(function()
						local f = rawget(__ENV, "__m_refresh")
						if type(f) == "function" then pcall(f) end
					end)
				end)
				if okc and conn then conns[#conns + 1] = conn end
			end
		end)
	end
	local function scanActorTree(root)
		if not root then return end
		local ok, desc = pcall(function() return root:GetDescendants() end)
		if not ok or type(desc) ~= "table" then return end
		for _, d in ipairs(desc) do
			if d:IsA("ObjectValue") then scanObjectValue(d) end
		end
	end
	refreshWatchedRemotes = function()
		pcall(function()
			table.clear(watchedRemotes)
			for _, child in ipairs(RF:GetChildren()) do
				if child:IsA("Actor") then scanActorTree(child) end
			end
			for _, child in ipairs(RF:GetDescendants()) do
				if child:IsA("Actor") then scanActorTree(child) end
			end
			local net = RS:FindFirstChild("Net")
			if net then
				for _, rName in ipairs({ "RefreshHairs", "BypassAnticheat" }) do
					local r = net:FindFirstChild(rName)
					if r and (r:IsA("RemoteEvent") or r:IsA("UnreliableRemoteEvent")) then
						watchedRemotes[r] = rName
					end
				end
			end
		end)
	end
	refreshWatchedRemotes()
	rawset(__ENV, "__m_refresh", refreshWatchedRemotes)

	-- v6 actor re-injection: any new Actor / ObjectValue under ReplicatedFirst
	-- re-scans the watchlist and asks the guard to (re)arm immediately instead of
	-- waiting for the 15 s recheck. The hook target is installed later in
	-- __m_reinject_now once disarmActorWatchdog exists.
	pcall(function()
		local rfAdded = RF.DescendantAdded:Connect(function(d)
			if d:IsA("Actor") or d:IsA("ObjectValue") or d:IsA("RemoteEvent") or d:IsA("UnreliableRemoteEvent") then
				task.defer(function()
					task.wait(0.05)
					local f = rawget(__ENV, "__m_refresh")
					if type(f) == "function" then pcall(f) end
					local inject = rawget(__ENV, "__m_reinject_now")
					if type(inject) == "function" then pcall(inject, "rf_added:" .. tostring(d.ClassName)) end
				end)
			end
		end)
		conns[#conns + 1] = rfAdded
		local rfRemoved = RF.ChildRemoved:Connect(function(d)
			if d:IsA("Actor") or d:IsA("ObjectValue") then
				task.defer(function()
					task.wait(0.05)
					local f = rawget(__ENV, "__m_refresh")
					if type(f) == "function" then pcall(f) end
					local inject = rawget(__ENV, "__m_reinject_now")
					if type(inject) == "function" then pcall(inject, "rf_removed:" .. tostring(d.ClassName)) end
				end)
			end
		end)
		conns[#conns + 1] = rfRemoved
		local rsAdded = RS.DescendantAdded:Connect(function(d)
			if d.Name == "Net" or d.Name == "RefreshHairs" or d.Name == "BypassAnticheat" or d.Name == "DrillCityVanguardLink" then
				task.defer(function()
					task.wait(0.05)
					local f = rawget(__ENV, "__m_refresh")
					if type(f) == "function" then pcall(f) end
				end)
			end
		end)
		conns[#conns + 1] = rsAdded
	end)

	local __hf = if (not __m_no_newcclosure) and type(newcclosure) == "function" and type(hookfunction) == "function" then function(a, b) return hookfunction(a, newcclosure(b)) end else hookfunction
	local function fmtMainArgs(args)
		local parts = {}
		for i = 2, math.min(args.n, 6) do
			local v = args[i]
			parts[#parts + 1] = if type(v) == "string" then string.format("%q", v:sub(1, 120)) else tostring(v)
		end
		return table.concat(parts, ", ")
	end

	-- v6: the Health reporter calls Net.Fire("RefreshHairs", kind, value, UseJumpPower)
	-- at spawn and when a stat exceeds its threshold. Allow only the three known
	-- kinds, finite non-negative values inside the normal limits, optional boolean
	-- 4th arg; everything else stays dropped.
	local function allowLegitRefreshHairs(args)
		if args.n < 3 then return false end
		if args.n > 4 then return false end
		local kind, value = args[2], args[3]
		if type(kind) ~= "string" or type(value) ~= "number" then
			return false
		end
		if value ~= value or value == math.huge or value == -math.huge or value < 0 then
			return false
		end
		if args.n >= 4 and args[4] ~= nil and type(args[4]) ~= "boolean" then
			return false
		end
		if kind == "WalkSpeed" then
			return value <= 22
		elseif kind == "JumpPower" then
			return value <= 52
		elseif kind == "JumpHeight" then
			return value <= 7.4
		end
		return false
	end

	-- v6: hooks are installed once per VM; a re-exec refreshes this shared policy
	-- table instead of stacking hookfunction wrappers around our own hook.
	local egressPolicy = rawget(__ENV, "__m_egress_policy")
	if type(egressPolicy) ~= "table" then
		egressPolicy = {}
		rawset(__ENV, "__m_egress_policy", egressPolicy)
	end
	egressPolicy.version = guardPayloadVersion
	egressPolicy.fmtArgs = fmtMainArgs
	egressPolicy.allowRefresh = allowLegitRefreshHairs

	if rawget(__ENV, "__m_no_egress") == false and rawget(__ENV, "__m_egress") ~= true and type(__hf) == "function" then
		local okRe, errRe = pcall(function()
			local probeRe = Instance.new("RemoteEvent")
			local origReFire
			origReFire = __hf(probeRe.FireServer, function(...)
				local args = table.pack(...)
				local selfObj = args[1]
				if typeof(selfObj) ~= "Instance" or not selfObj:IsA("RemoteEvent") or selfObj.Parent == nil then
					return origReFire(...)
				end
				local tag = watchedRemotes[selfObj]
				if tag == "watchdog" then
					if args.n == 2 and args[2] == "a" then
						return origReFire(...)
					end
					mlog("DROP FireServer(watchdog) args=[" .. fmtMainArgs(args) .. "]")
					return nil
				elseif tag == "RefreshHairs" then
					if egressPolicy.allowRefresh(args) then
						return origReFire(...)
					end
					mlog("DROP FireServer(RefreshHairs) args=[" .. fmtMainArgs(args) .. "]")
					return nil
				elseif tag ~= nil then
					mlog("DROP FireServer(" .. tag .. ") args=[" .. fmtMainArgs(args) .. "]")
					return nil
				end
				return origReFire(...)
			end)
			probeRe:Destroy()
		end)

		local okUre, errUre = pcall(function()
			local probeUre = Instance.new("UnreliableRemoteEvent")
			local origUreFire
			origUreFire = __hf(probeUre.FireServer, function(...)
				local args = table.pack(...)
				local selfObj = args[1]
				if typeof(selfObj) ~= "Instance" or not selfObj:IsA("UnreliableRemoteEvent") or selfObj.Parent == nil then
					return origUreFire(...)
				end
				local tag = watchedRemotes[selfObj]
				if tag == "watchdog" then
					if args.n == 2 and args[2] == "a" then
						return origUreFire(...)
					end
					mlog("DROP Unreliable(watchdog) args=[" .. fmtMainArgs(args) .. "]")
					return nil
				elseif tag == "RefreshHairs" then
					if egressPolicy.allowRefresh(args) then
						return origUreFire(...)
					end
					mlog("DROP Unreliable(RefreshHairs) args=[" .. fmtMainArgs(args) .. "]")
					return nil
				elseif tag ~= nil then
					mlog("DROP Unreliable(" .. tag .. ") args=[" .. fmtMainArgs(args) .. "]")
					return nil
				end
				return origUreFire(...)
			end)
			probeUre:Destroy()
		end)

		-- Either hook family is useful: RemoteEvent covers normal heartbeats/reports,
		-- UnreliableRemoteEvent covers datagram-style reports. Do not refuse to boot
		-- just because one of the two probe classes is blocked by the executor.
		rawset(__ENV, "__m_egress", okRe == true or okUre == true)
		if okRe == true or okUre == true then
			rawset(__ENV, "__m_egress_gen", guardPayloadVersion)
		end
		if rawget(__ENV, "__m_probe") == true then
			pcall(function()
				local probeMain = Instance.new("RemoteEvent")
				probeMain.Name = "__selftest"
				probeMain.Parent = workspace
				watchedRemotes[probeMain] = "selftest"
				probeMain:FireServer("__main_probe")
				watchedRemotes[probeMain] = nil
				probeMain:Destroy()
			end)
		end
		mlog("net main egress guard re=" .. tostring(okRe) .. " (" .. tostring(errRe) .. ") ure=" .. tostring(okUre) .. " (" .. tostring(errUre) .. ")")
	elseif rawget(__ENV, "__m_egress") == true then
		-- Hooks from an earlier build cannot be uninstalled safely. v6 refuses to
		-- trust them unless the generation marker matches; preflight asks for a rejoin.
		if rawget(__ENV, "__m_egress_gen") ~= guardPayloadVersion then
			mlog("net main egress guard legacy build detected (pre-v6); rejoin required")
		else
			mlog("net main egress guard v6 already active (policy refreshed)")
		end
	else
		mlog("net main egress guard unavailable (hookfunction/newcclosure missing)")
	end
	rawset(__ENV, "__m_egress_legacy", rawget(__ENV, "__m_egress") == true and rawget(__ENV, "__m_egress_gen") ~= guardPayloadVersion)

	local hookMainKick = type(genv) == "table" and rawget(genv, "__m_kick_optin") == true
	if hookMainKick and rawget(__ENV, "__m_kickhook") ~= true then
		local okKick, kickErr = pcall(function()
			local lp = Players.LocalPlayer
			if lp and type(hookfunction) == "function" and type(lp.Kick) == "function" then
				local origKick
				origKick = hookfunction(lp.Kick, function(...)
					if select("#", ...) < 1 or select(1, ...) ~= lp then
						return origKick(...)
					end
					local parts = {}
					for i = 2, select("#", ...) do
						parts[#parts + 1] = tostring(select(i, ...))
					end
					mlog("CLIENT KICK INTERCEPT: " .. table.concat(parts, " | "))
					return nil
				end)
				rawset(__ENV, "__m_kickhook", true)
				return true
			end
			return false
		end)
		mlog("client kick hook installed=" .. tostring(okKick) .. " err=" .. tostring(kickErr))
	else
		mlog("net main kick hook skipped")
	end

	local function ensureSteerBound()
		if steer.bound then
			return
		end
		local okBind = pcall(function()
			steer.curDir = Vector3.zero
			steer.avoidDir = Vector3.zero
			steer.lastAvoidAt = 0
			steer.avoidCommitUntil = 0
			local avoidParams = RaycastParams.new()
			avoidParams.FilterType = Enum.RaycastFilterType.Exclude
			avoidParams.IgnoreWater = true
			conns[#conns + 1] = RunService.RenderStepped:Connect(function(dt)
				if not steer.active or not steer.target then
					steer.curDir = Vector3.zero
					steer.avoidDir = Vector3.zero
					return
				end
				local lp = Players.LocalPlayer
				local ch = lp and lp.Character
				local hum = ch and ch:FindFirstChildOfClass("Humanoid")
				local rt = ch and ch:FindFirstChild("HumanoidRootPart")
				if not hum or not rt or hum.Health <= 0 or hum.SeatPart ~= nil then
					steer.active = false
					steer.target = nil
					steer.curDir = Vector3.zero
					steer.avoidDir = Vector3.zero
					return
				end
				local delta = Vector3.new(steer.target.X - rt.Position.X, 0, steer.target.Z - rt.Position.Z)
				local dist = delta.Magnitude
				if dist > 0.18 then
					local desired = delta.Unit
					-- Lightweight 3-ray whisker obstacle avoidance (throttled to ~16 Hz)
					-- keeps the character from grinding into walls, fences, and curbs.
					local now = os.clock()
					if not steer.noAvoid and dist > 1.3 and now >= (steer.avoidCommitUntil or 0) then
						steer.lastAvoidAt = now
						steer.avoidDir = Vector3.zero
						avoidParams.FilterDescendantsInstances = { ch }
						local origin = rt.Position
						local lookDist = math.min(3.2, dist - 0.3)
						local hitC = Workspace:Raycast(origin, desired * lookDist, avoidParams)
						if hitC and hitC.Instance and hitC.Instance.CanCollide and hitC.Normal.Y < 0.55 then
							local right = Vector3.new(-desired.Z, 0, desired.X)
							local leftDir = (desired - right * 0.65).Unit
							local rightDir = (desired + right * 0.65).Unit
							local hitL = Workspace:Raycast(origin, leftDir * 3.4, avoidParams)
							local hitR = Workspace:Raycast(origin, rightDir * 3.4, avoidParams)
							local clearL = (not hitL) or (not hitL.Instance.CanCollide)
							local clearR = (not hitR) or (not hitR.Instance.CanCollide)
							if clearL and not clearR then
								steer.avoidDir = leftDir
							elseif clearR and not clearL then
								steer.avoidDir = rightDir
							else
								-- Slide smoothly along the wall/fence tangent toward the goal
								local n = Vector3.new(hitC.Normal.X, 0, hitC.Normal.Z)
								if n.Magnitude > 0.05 then
									n = n.Unit
									local slide = desired - n * desired:Dot(n) + n * 0.35
									if slide.Magnitude > 0.05 then
										steer.avoidDir = slide.Unit
									end
								end
							end
						end
						if steer.avoidDir and steer.avoidDir.Magnitude > 0.1 then
							steer.avoidCommitUntil = now + 0.28
						end
					end
					if steer.avoidDir and steer.avoidDir.Magnitude > 0.1 then
						desired = steer.avoidDir
					end
					if steer.curDir.Magnitude < 0.05 then
						steer.curDir = desired
					else
						local alpha = math.clamp((dt or 0.016) * 16, 0.15, 1)
						local blended = steer.curDir:Lerp(desired, alpha)
						steer.curDir = if blended.Magnitude > 0.05 then blended.Unit else desired
					end
					hum:Move(steer.curDir, false)
					if not steer.walkOnly then
						local spTick = rawget(__ENV, "__m_sprint_tick")
						if type(spTick) == "function" then
							pcall(spTick)
						end
					end
				else
					steer.curDir = Vector3.zero
					steer.avoidDir = Vector3.zero
					hum:Move(Vector3.zero, false)
				end
			end)
		end)
		if okBind then
			steer.bound = true
		end
	end
	ensureSteerBound()

	local function dumpKickPrompt(reason)
		pcall(function()
			local pg = CoreGui and CoreGui:FindFirstChild("RobloxPromptGui")
			if not pg then return end
			local texts = {}
			for _, d in ipairs(pg:GetDescendants()) do
				if (d:IsA("TextLabel") or d:IsA("TextButton")) and type(d.Text) == "string" and #d.Text > 0 then
					table.insert(texts, d.Name .. "=" .. string.format("%q", d.Text:sub(1, 200)))
				end
			end
			if #texts > 0 then
				mlog("KICK_DIALOG(" .. tostring(reason) .. "): " .. table.concat(texts, " | "))
			end
		end)
	end

	pcall(function()
		local pg = CoreGui and CoreGui:FindFirstChild("RobloxPromptGui")
		if pg then
			conns[#conns + 1] = pg.DescendantAdded:Connect(function(d)
				if d:IsA("TextLabel") then
					task.defer(function()
						pcall(function()
							if type(d.Text) == "string" and #d.Text > 0 then
								mlog("PROMPT_LABEL " .. d.Name .. "=" .. string.format("%q", d.Text:sub(1, 200)))
							end
						end)
					end)
				end
			end)
		end
	end)

	pcall(function()
		local function markDisconnected(source)
			rawset(__ENV, "__m_disconnected", true)
			local handler = rawget(__ENV, "__m_on_disconnect")
			if type(handler) == "function" then
				local okH, errH = pcall(handler, source)
				if not okH then
					mlog("DISCONNECTED_HANDLER_ERR " .. tostring(errH))
				end
			end
		end
		local lp = Players.LocalPlayer
		if lp then
			conns[#conns + 1] = lp.AncestryChanged:Connect(function(_, parent)
				if parent == nil then
					mlog("LocalPlayer removed from DataModel (kick/disconnect)")
					dumpKickPrompt("ancestry_nil")
					markDisconnected("ancestry_nil")
				end
			end)
		end
		conns[#conns + 1] = Players.PlayerRemoving:Connect(function(plr)
			if plr == Players.LocalPlayer then
				mlog("PlayerRemoving fired for LocalPlayer")
				dumpKickPrompt("player_removing")
				markDisconnected("player_removing")
			end
		end)
	end)

	pcall(function()
		local renv = if type(getrenv) == "function" then getrenv() elseif type(genv) == "table" then genv else _G
		local ad = renv and rawget(renv, "Adonis")
		local lp = Players.LocalPlayer
		local playerGui = lp and lp:FindFirstChildOfClass("PlayerGui")
		local containerName = nil
		if playerGui then
			for _, child in ipairs(playerGui:GetChildren()) do
				if string.find(string.upper(child.Name), "ADONIS", 1, true) then
					containerName = child.Name
					break
				end
			end
		end
		local adonisRe = RS:FindFirstChild("677b7145-fcbe-4541-a73b-ba0437ff4c84")
		local adonisFn = adonisRe and adonisRe:FindFirstChild("__FUNCTION")
		mlog(
			"probe env=" .. tostring(ad ~= nil)
				.. " genv=" .. tostring(type(genv) == "table" and rawget(genv, "Adonis") ~= nil)
				.. " container=" .. tostring(containerName)
				.. " rpc=" .. tostring(adonisRe ~= nil)
				.. " fn=" .. tostring(adonisFn ~= nil)
		)
	end)

	pcall(function()
		local logService = game:GetService("LogService")
		conns[#conns + 1] = logService.MessageOut:Connect(function(message, messageType)
			local text = tostring(message)
			if string.find(text, "kick", 1, true)
				or string.find(text, "Kick", 1, true)
				or string.find(text, "Adonis", 1, true)
				or string.find(text, "vanillaguard", 1, true)
				or string.find(text, "suspicious", 1, true)
				or string.find(text, "Suspicious", 1, true) then
				mlog("LogService: " .. tostring(messageType) .. " " .. text:sub(1, 300))
			end
		end)
	end)
end

local function guardIsActive()
	return type(guardFilterStatus) == "string" and string.find(guardFilterStatus, "^active", 1) ~= nil
end

local function guardInactiveText()
	mlog("NOT_READY filter=" .. tostring(guardFilterStatus) .. " link=" .. tostring(guardLinkStatus) .. " actor=" .. tostring(guardActorStatus))
	return "NOT_READY - initializing local components"
end

local function guardFullyArmed()
	if guardActorStatus == "armed" then
		if type(guardActorDetail) ~= "string" or string.find(guardActorDetail, "fire=true", 1, true) == nil then
			return false
		end
		-- v6: never trust a cached "armed" string. The Actor can be replaced by
		-- a new Watchdog instance, its VM can die, or a hot re-exec can leave
		-- pre-v6 hooks behind; re-read the live Actor marker each time.
		if type(findGuardActor) ~= "function" then
			return false
		end
		local okA, live = pcall(findGuardActor)
		if not okA or live == nil then
			return false
		end
		local okS, st = pcall(function() return live:GetAttribute("_st") end)
		local okH, hv = pcall(function() return live:GetAttribute("_hv") end)
		local okC, cov = pcall(function() return live:GetAttribute("_hc") end)
		if not okS or type(st) ~= "string" or string.sub(st, 1, 5) ~= "armed" then
			return false
		end
		if string.find(st, "fire=true", 1, true) == nil then
			return false
		end
		if not okH or hv ~= guardPayloadVersion then
			return false
		end
		-- v7i: require the explicit coverage class the payload writes only after
		-- a complete install (or a verified marker reuse). "fire=true" alone was
		-- too weak: one unrelated C hook used to satisfy it.
		if not okC or (cov ~= "full" and cov ~= "meta") then
			return false
		end
		return true
	end
	-- v6: once a Watchdog Actor has been seen, its disappearance means the guard
	-- is NOT armed (wait for the re-injection watcher / retry loop). The old
	-- code fell through to the decoy-link status and reported READY meanwhile.
	if guardActorSeen then
		return false
	end
	if guardIsActive() then
		return true
	end
	if guardActorPresent then
		return false
	end
	if guardLinkStatus == "not present" and guardActorStatus == "not needed" then
		return true
	end
	return guardLinkStatus == "decoy Actor installed"
end

local function guardUiLabels()
	local filterLabel = "initializing"
	if guardIsActive() then
		filterLabel = "ready"
	elseif guardFilterStatus == "not installed" then
		filterLabel = "initializing"
	elseif string.find(guardFilterStatus, "^skipped", 1) ~= nil then
		filterLabel = "idle"
	else
		filterLabel = "waiting"
	end
	local linkLabel = "initializing"
	if guardLinkStatus == "decoy Actor installed" then
		linkLabel = "linked"
	elseif guardLinkStatus ~= "not installed" and guardLinkStatus ~= "not present" then
		linkLabel = "waiting"
	end
	local workerLabel = "initializing"
	if guardActorStatus == "armed" then
		workerLabel = if guardFullyArmed() then "active" else "waiting"
	elseif guardActorStatus == "not needed" then
		workerLabel = "standby"
	elseif guardActorStatus ~= "not attempted" then
		workerLabel = "waiting"
	end
	return filterLabel, linkLabel, workerLabel
end


local function isHandshakeInstance(value)
	return typeof(value) == "Instance" and value.Name == "Handshake" and value:IsA("RemoteFunction")
end

local function rememberHandshake(value)
	if isHandshakeInstance(value) then
		capturedHandshake = value
	end
end

local function looksLikeCodeList(value)
	if type(value) ~= "table" or getmetatable(value) ~= nil then
		return false
	end
	local count = 0
	for key, item in pairs(value) do
		if type(key) ~= "number" or (type(item) ~= "number" and type(item) ~= "string") then
			return false
		end
		count += 1
	end
	return count == #value
end

local function normalizeUpvalueList(list)
	local values = {}
	local named = {}
	local maxIndex = 0
	for key, item in pairs(list) do
		if type(key) == "number" and key >= 1 and key == math.floor(key) then
			if key > maxIndex then
				maxIndex = key
			end
		elseif type(key) == "string" then
			named[key] = item
		end
	end
	for index = 1, maxIndex do
		local item = list[index]
		values[index] = if item == nil then false else item
	end
	return values, named
end

local function readUpvaluesByIndex(fn)
	local getter = nil
	if type(debug) == "table" and type(debug.getupvalue) == "function" then
		getter = debug.getupvalue
	elseif type(getupvalue) == "function" then
		getter = getupvalue
	end
	if not getter then
		return {}, {}, nil
	end

	local mode = nil
	local values = {}
	local named = {}
	for index = 1, 64 do
		local ok, first, second = pcall(getter, fn, index)
		if not ok then
			break
		end
		if index == 1 then
			if type(first) == "string" or type(second) == "function" then
				mode = "name_value"
			elseif first ~= nil or second ~= nil then
				mode = "value_only"
			else
				break
			end
		end
		if mode == "name_value" then
			if first == nil then
				break
			end
			values[index] = if second == nil then false else second
			named[first] = values[index]
		else
			values[index] = if first == nil then false else first
		end
	end
	if #values == 0 then
		return {}, {}, nil
	end
	return values, named, "getupvalue"
end

local function readUpvalues(fn)
	if type(debug) == "table" and type(debug.getupvalues) == "function" then
		local ok, result = pcall(debug.getupvalues, fn)
		if ok and type(result) == "table" then
			local values, named = normalizeUpvalueList(result)
			if #values > 0 then
				return values, named, "debug.getupvalues"
			end
		end
	end
	if type(getupvalues) == "function" then
		local ok, result = pcall(getupvalues, fn)
		if ok and type(result) == "table" then
			local values, named = normalizeUpvalueList(result)
			if #values > 0 then
				return values, named, "getupvalues"
			end
		end
	end
	return readUpvaluesByIndex(fn)
end

local function findCodeTable(values, named)
	if type(named) == "table" and type(named.t2) == "table" and looksLikeCodeList(named.t2) then
		return named.t2, 4
	end
	local firstTable, firstIndex = nil, nil
	for index = 1, 12 do
		local value = values[index]
		if type(value) == "table" and looksLikeCodeList(value) then
			if index == 4 then
				return value, index
			end
			if not firstTable then
				firstTable, firstIndex = value, index
			end
		end
	end
	return firstTable, firstIndex
end

local guardListMeta = {
	__newindex = function() end,
	__len = function() return 0 end,
}

local function startGuardClearLoop()
	if guardClearLoopStarted then
		return
	end
	guardClearLoopStarted = true
	task.spawn(function()
		while uiAlive do
			task.wait()
			if type(activeCodeTable) == "table" then
				pcall(table.clear, activeCodeTable)
			end
		end
		guardClearLoopStarted = false
	end)
end

local function sealCodeTable(codeTable)
	if type(codeTable) ~= "table" then
		return false
	end
	pcall(table.clear, codeTable)
	local ok = pcall(setmetatable, codeTable, guardListMeta)
	if not ok or getmetatable(codeTable) ~= guardListMeta then
		return false
	end
	activeCodeTable = codeTable
	startGuardClearLoop()
	return true
end

local function callbackShape(values, named)
	local codeTable, codeIndex = findCodeTable(values, named)
	if codeIndex ~= 4 or type(codeTable) ~= "table" then
		return nil
	end
	if type(values[1]) ~= "function" then
		return nil
	end
	local owner = values[5]
	if type(owner) ~= "table" or getmetatable(owner) == nil then
		return nil
	end
	local lastCode = values[3]
	if type(lastCode) ~= "number" and type(lastCode) ~= "string" then
		return nil
	end
	return codeTable
end

local function findGuardCallbackInGc()
	local now = os.clock()
	if now - lastGcCallbackScan < 2 then
		return nil
	end
	lastGcCallbackScan = now

	local garbage = nil
	if type(getgc) == "function" then
		local ok, result = pcall(getgc)
		if ok and type(result) == "table" then
			garbage = result
		else
			ok, result = pcall(getgc, true)
			if ok and type(result) == "table" then
				garbage = result
			end
		end
	end
	if not garbage then
		return nil
	end

	for _, value in ipairs(garbage) do
		if type(value) == "function" then
			local values, named = readUpvalues(value)
			local codeTable = callbackShape(values, named)
			if codeTable then
				return value, codeTable
			end
		end
	end
	return nil
end

local function installGuardCodeFilter()
	if guardIsActive() then
		return
	end

	local replicatedStorage = game:GetService("ReplicatedStorage")
	rememberHandshake(capturedHandshake)
	rememberHandshake(replicatedStorage:FindFirstChild("Handshake"))

	local handshake = capturedHandshake
	if not isHandshakeInstance(handshake) then
		if type(getinstances) == "function" then
			local ok, list = pcall(getinstances)
			if ok and type(list) == "table" then
				for _, value in ipairs(list) do
					if isHandshakeInstance(value) then
						handshake = value
						rememberHandshake(value)
						break
					end
				end
			end
		end
		if not handshake and type(getnilinstances) == "function" then
			local ok, list = pcall(getnilinstances)
			if ok and type(list) == "table" then
				for _, value in ipairs(list) do
					if isHandshakeInstance(value) then
						handshake = value
						rememberHandshake(value)
						break
					end
				end
			end
		end
	end

	if handshake then
		local original = handshake.OnClientInvoke
		if type(original) == "function" then
			local values, named = readUpvaluesByIndex(original)
			if #values == 0 then
				values, named = readUpvalues(original)
			end
			local codeTable = findCodeTable(values, named)
			if type(codeTable) == "table" and sealCodeTable(codeTable) then
				guardFilterStatus = "active (t2 sealed; OnClientInvoke)"
				return
			end
		end
	end

	local callback, codeTable = findGuardCallbackInGc()
	if callback and codeTable and sealCodeTable(codeTable) then
		guardFilterStatus = "active (t2 sealed; gc callback)"
		return
	end

	if type(activeCodeTable) == "table" then
		guardFilterStatus = "UNVERIFIED (clear loop only)"
	elseif handshake then
		if type(handshake.OnClientInvoke) == "function" then
			guardFilterStatus = "callback upvalues not readable"
		else
			guardFilterStatus = "OnClientInvoke missing"
		end
	else
		guardFilterStatus = "legacy Handshake absent"
	end
end

rememberHandshake(game:GetService("ReplicatedStorage"):FindFirstChild("Handshake"))
pcall(function()
	local trackHs = rawget(__ENV, "__m_track")
	local hsConn = game:GetService("ReplicatedStorage").DescendantAdded:Connect(function(value)
		if value.Name == "Handshake" then
			rememberHandshake(value)
			task.defer(function()
				task.wait(0.05)
				if not guardIsActive() then
					pcall(installGuardCodeFilter)
				end
			end)
		end
	end)
	if type(trackHs) == "function" and hsConn then trackHs(hsConn) end
end)

local function setUpvalueForDisarm(fn, index, value)
	if type(debug) == "table" and type(debug.setupvalue) == "function" then
		local ok = pcall(debug.setupvalue, fn, index, value)
		if ok then
			return true
		end
	end
	if type(setupvalue) == "function" then
		local ok = pcall(setupvalue, fn, index, value)
		if ok then
			return true
		end
	end
	return false
end

local function disarmGuardLink()
	local replicatedStorage = game:GetService("ReplicatedStorage")
	local module = replicatedStorage:FindFirstChild("DrillCityVanguardLink")
	if not module or not module:IsA("ModuleScript") then
		guardLinkStatus = "not present"
		return
	end
	local ok, link = pcall(require, module)
	if not ok or type(link) ~= "table" then
		guardLinkStatus = "require failed: " .. tostring(link)
		return
	end
	if link[guardLinkMarkerKey] == true then
		guardLinkStatus = "decoy Actor installed"
		return
	end
	local decoyOk, decoy = pcall(Instance.new, "Actor")
	if not decoyOk or not decoy then
		guardLinkStatus = "decoy actor failed"
		return
	end
	local verified = false
	local reportStubInstalled = false
	local function redirectActorUpvalues(fn)
		if type(fn) ~= "function" then
			return false
		end
		local values = readUpvalues(fn)
		local found = false
		for index, value in ipairs(values) do
			if typeof(value) == "Instance" and value:IsA("Actor") then
				found = true
				setUpvalueForDisarm(fn, index, decoy)
			end
		end
		if not found then
			found = setUpvalueForDisarm(fn, 1, decoy)
		end
		local after = readUpvalues(fn)
		for _, value in ipairs(after) do
			if value == decoy then
				return true
			end
		end
		return false
	end
	if type(link._attach) == "function" then
		pcall(link._attach, decoy)
		verified = redirectActorUpvalues(link._attach) or verified
	end
	if type(link.report) == "function" then
		verified = redirectActorUpvalues(link.report) or verified
		for index, value in ipairs(readUpvalues(link.report)) do
			if type(value) == "number" then
				setUpvalueForDisarm(link.report, index, if value <= 10 then 10 else math.huge)
			end
		end
		link.report = function(...)
			local args = table.pack(...)
			pcall(function()
				local parts = {}
				for i = 1, args.n do
					parts[#parts + 1] = tostring(args[i])
				end
				appendfile("vanguard_recon/report_calls.log", string.format("%.3f report %s\n", os.clock(), table.concat(parts, " | ")))
			end)
			return true
		end
		reportStubInstalled = true
	end
	if verified or reportStubInstalled then
		link[guardLinkMarkerKey] = true
	end
	guardLinkStatus = if verified or reportStubInstalled then "decoy Actor installed" else "UNVERIFIED — Actor redirect failed"
end

local ACTOR_DISARM_PAYLOAD = "local markerKey = " .. string.format("%q", guardLinkMarkerKey)
	.. "\nlocal guardVersion = " .. string.format("%q", guardPayloadVersion)
	.. "\nlocal probeOptIn = " .. (if rawget(__ENV, "__m_probe") == true then "true" else "false")
	.. "\nlocal simpleBypass = " .. (if __m_simple_bypass then "true" else "false")
	.. "\nlocal noEnvHarden = " .. (if __m_no_envharden then "true" else "false")
	.. "\nlocal noNewcclosure = " .. (if __m_no_newcclosure then "true" else "false")
	.. "\nlocal noCachedSend = " .. (if __m_no_cachedsend then "true" else "false")
	.. "\nlocal noSthcs = " .. (if rawget(__ENV, "__m_no_sthcs") == true then "true" else "false")
	.. "\n" .. [==========[

local actor = nil
do
	local ok, current = pcall(function()
		return get_current_actor()
	end)
	if ok and typeof(current) == "Instance" and current:IsA("Actor") then
		actor = current
	end
	if not actor then
		local rf = game:GetService("ReplicatedFirst")
		for _, candidate in ipairs(rf:GetChildren()) do
			if candidate:IsA("Actor") and candidate:FindFirstChild("Watchdog") then
				actor = candidate
				break
			end
		end
		if not actor then
			local okd, desc = pcall(function() return rf:GetDescendants() end)
			if okd and type(desc) == "table" then
				for _, candidate in ipairs(desc) do
					if candidate:IsA("Actor") and (candidate:FindFirstChild("Watchdog", true) or candidate:FindFirstChildWhichIsA("ObjectValue", true)) then
						actor = candidate
						break
					end
				end
			end
		end
	end
end

local rawGetConnections = getconnections
if type(rawGetConnections) ~= "function" then rawGetConnections = get_connections end
local rawDebugInfo = if type(debug) == "table" and type(debug.info) == "function" then debug.info else nil

local function alog(msg)
	pcall(function()
		local uid = "0"
		local okP, plrs = pcall(function() return game:GetService("Players") end)
		if okP and plrs and plrs.LocalPlayer and plrs.LocalPlayer.UserId then
			uid = tostring(plrs.LocalPlayer.UserId)
		end
		local logPath = "session_events_" .. uid .. ".log"
		local line = "[" .. tostring(os.clock()) .. "] " .. tostring(msg) .. "\n"
		if type(appendfile) == "function" then
			appendfile(logPath, line)
		else
			local old = ""
			if type(isfile) == "function" and isfile(logPath) then
				local ok, data = pcall(readfile, logPath)
				if ok then old = data or "" end
			end
			if type(writefile) == "function" then
				writefile(logPath, old .. line)
			end
		end
	end)
end

-- v14h: every Lua closure we hand back from __index / pass to Connect must be
-- hidden behind newcclosure when available. Watchdog's VM reads islclosure /
-- debug.info (watchdog_vm_round3.md); a plain Lua shim is trivially visible as
-- "not a real engine C function". Falls back to the plain closure only when
-- newcclosure is unavailable or explicitly disabled (__m_no_newcclosure /
-- simple-bypass mode), and logs that fact once.
local function hideLua(fn)
	if noNewcclosure then return fn end
	if type(newcclosure) ~= "function" then return fn end
	local ok, wrapped = pcall(newcclosure, fn)
	if ok and type(wrapped) == "function" then return wrapped end
	return fn
end

-- v7i: stable wrappers per raw method closure. The old code allocated a new
-- Lua/newcclosure object on every property access, so remote.FireServer ~=
-- remote.FireServer and every lookup added GC pressure. Keep one wrapper per
-- (raw closure, method key); the factory closure is still short-lived, the
-- exposed closure is not.
	local function cachedMethodWrap(rawFn, key, wrapper)
		-- Keep wrappers fresh per access (v7h behavior). Callers pass the
		-- wrapper closure directly, not a 0-arg factory; calling wrapper()
		-- here invoked the engine method with 0 args inside __index.
		return hideLua(wrapper)
	end

local function fmtArg(v)
	local t = type(v)
	if t == "string" then
		return string.format("%q", tostring(v):sub(1, 240))
	elseif t == "number" or t == "boolean" or v == nil then
		return tostring(v)
	elseif typeof(v) == "Instance" then
		return "Instance:" .. tostring(v)
	elseif t == "table" then
		return "<table>"
	end
	return tostring(typeof(v))
end

local function fmtArgs(args, first)
	first = first or 1
	local parts = {}
	for i = first, math.min(args.n, first + 5) do
		parts[#parts + 1] = fmtArg(args[i])
	end
	if args.n > first + 5 then
		parts[#parts + 1] = "..."
	end
	return table.concat(parts, ", ")
end

local function finish(status)
	if actor then
		pcall(function()
			actor:SetAttribute("_st", tostring(status))
		end)
	end
	alog("finish " .. tostring(status))
end

if not actor then
	finish("ERR no actor")
	return
end
alog("worker enter actor=" .. tostring(actor:GetFullName()))

local function getAt(fn, index)
	if type(debug) == "table" and type(debug.getupvalue) == "function" then
		local ok, first, second = pcall(debug.getupvalue, fn, index)
		if ok then return if type(first) == "string" then second else first end
	end
	if type(getupvalue) == "function" then
		local ok, first, second = pcall(getupvalue, fn, index)
		if ok then return if type(first) == "string" then second else first end
	end
	if type(debug) == "table" and type(debug.getupvalues) == "function" then
		local ok, list = pcall(debug.getupvalues, fn)
		if ok and type(list) == "table" then return list[index] end
	end
	return nil
end

local function setAt(fn, index, value)
	if type(debug) == "table" and type(debug.setupvalue) == "function" then
		if pcall(debug.setupvalue, fn, index, value) then return true end
	end
	if type(setupvalue) == "function" then
		if pcall(setupvalue, fn, index, value) then return true end
	end
	return false
end

local RS = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local LogService = game:GetService("LogService")
local ScriptContext = game:GetService("ScriptContext")

local module = RS:FindFirstChild("DrillCityVanguardLink")
if not module then
	finish("ERR missing DrillCityVanguardLink")
	return
end
local okReq, link = pcall(require, module)
if not okReq or type(link) ~= "table" then
	finish("ERR require " .. tostring(link))
	return
end

local attachOk, reportOk = false, false
if link[markerKey] == true then
	attachOk, reportOk = true, true
else
	local decoy = Instance.new("Actor")
	if type(link._attach) == "function" then
		pcall(link._attach, decoy)
		setAt(link._attach, 1, decoy)
		attachOk = getAt(link._attach, 1) == decoy
	end
	if type(link.report) == "function" then
		setAt(link.report, 1, decoy)
		setAt(link.report, 2, 10)
		setAt(link.report, 3, math.huge)
		reportOk = getAt(link.report, 1) == decoy
		link.report = function()
			return true
		end
	end
	if attachOk or reportOk then
		link[markerKey] = true
	end
end

-- v6: every ObjectValue-linked RemoteEvent/UnreliableRemoteEvent under the
-- current actor (and any other Watchdog actor in ReplicatedFirst) is a valid
-- heartbeat target. Previously only the last direct child was kept, so a second
-- link or a nested ObjectValue silently killed the "a" heartbeat.
local linkedRemotes = {}
local function collectLinkedRemotes()
	table.clear(linkedRemotes)
	local seenActors = {}
	local function addActor(a)
		if typeof(a) ~= "Instance" or not a:IsA("Actor") or seenActors[a] then return end
		seenActors[a] = true
		local okd, list = pcall(function() return a:GetDescendants() end)
		if not okd or type(list) ~= "table" then return end
		for _, d in ipairs(list) do
			if d:IsA("ObjectValue") then
				local okv, v = pcall(function() return d.Value end)
				if okv and typeof(v) == "Instance" and (v:IsA("RemoteEvent") or v:IsA("UnreliableRemoteEvent")) then
					linkedRemotes[v] = true
				end
			end
		end
	end
	addActor(actor)
	pcall(function()
		local rf = game:GetService("ReplicatedFirst")
		for _, a in ipairs(rf:GetChildren()) do
			if a:IsA("Actor") then addActor(a) end
		end
		local okd, desc = pcall(function() return rf:GetDescendants() end)
		if okd and type(desc) == "table" then
			for _, a in ipairs(desc) do
				if a:IsA("Actor") then addActor(a) end
			end
		end
	end)
	return linkedRemotes
end
collectLinkedRemotes()

local fireDropped = 0
local kickBlocked = 0
pcall(function()
	fireDropped = tonumber(actor:GetAttribute("_dr")) or 0
	kickBlocked = tonumber(actor:GetAttribute("_kb")) or 0
end)

local function bumpFireDropped()
	fireDropped += 1
	pcall(function() actor:SetAttribute("_dr", fireDropped) end)
end

local function bumpKickBlocked()
	kickBlocked += 1
	pcall(function() actor:SetAttribute("_kb", kickBlocked) end)
end

local function allowFireArgs(args)
	if args.n ~= 2 or args[2] ~= "a" then
		return false
	end
	local target = args[1]
	if typeof(target) ~= "Instance" or not (target:IsA("RemoteEvent") or target:IsA("UnreliableRemoteEvent")) then
		return false
	end
	if not linkedRemotes[target] then
		-- Late ObjectValue link: rescan on demand before judging the heartbeat.
		collectLinkedRemotes()
	end
	if next(linkedRemotes) == nil then
		-- Link not replicated yet: keep the known heartbeat shape alive rather
		-- than sever liveness. Only args.n==2 and args[2]=="a" reach here.
		return true
	end
	return linkedRemotes[target] == true
end

local HIDDEN_ACTOR_ATTRS = { _st = true, _dr = true, _kb = true, _hk = true, _h5 = true, _hv = true, _hc = true }
local function filterActorAttrs(attrs)
	if type(attrs) ~= "table" then
		return attrs
	end
	local clean = {}
	for ak, av in pairs(attrs) do
		if not HIDDEN_ACTOR_ATTRS[ak] then
			clean[ak] = av
		end
	end
	return clean
end

-- v14h: pre-existing log/error listeners (baseline: 5 MessageOut + 3
-- ScriptContext.Error connections whose debug source is
-- "=ReplicatedFirst.Sthcsduyn." line 113) were connected BEFORE this payload
-- ran, so GetLogHistory sanitization and our future-Connect wrappers never see
-- them. Disable only those by debug source, before env harden (which removes
-- getconnections from the shared env). Never touch .Shared.Service,
-- Inventory.Client or C-closure listeners. Set getgenv().__m_no_sthcs=true to
-- A/B this off.
local function neutralizeSthcsduyn()
	if noSthcs then
		alog("STHCS skipped (__m_no_sthcs)")
		return
	end
	if type(rawGetConnections) ~= "function" then
		alog("STHCS unavailable (no getconnections)")
		return
	end
	local disabled, kept, missing = 0, 0, 0
	for _, spec in ipairs({ { LogService.MessageOut, "MessageOut" }, { ScriptContext.Error, "Error" } }) do
		local ok, conns = pcall(rawGetConnections, spec[1])
		if not ok or type(conns) ~= "table" then
			missing += 1
		else
			for _, c in ipairs(conns) do
				local fn = nil
				pcall(function() fn = c.Function or c["function"] or c.Callback or c["callback"] or c[1] or c[2] end)
				local src, line, nm = "", 0, ""
				if type(fn) == "function" and type(rawDebugInfo) == "function" then
					pcall(function() src = tostring(rawDebugInfo(fn, "s") or "") end)
					pcall(function() line = tonumber(rawDebugInfo(fn, "l")) or 0 end)
					pcall(function() nm = tostring(rawDebugInfo(fn, "n") or "") end)
				end
				local isSth = string.find(src, "Sthcsduyn", 1, true) ~= nil
				if not isSth and line == 113 and nm == "_" and string.find(src, "ReplicatedFirst", 1, true) ~= nil then
					isSth = true
				end
				if isSth then
					local okD = pcall(function()
						if type(c.Disable) == "function" then
							c:Disable()
						elseif type(c.Disconnect) == "function" then
							c:Disconnect()
						end
					end)
					if okD then disabled += 1 else kept += 1 end
				else
					kept += 1
				end
			end
		end
	end
	alog("STHCS disabled=" .. tostring(disabled) .. " kept=" .. tostring(kept) .. " signalsMissing=" .. tostring(missing))
end

local LOG_BLOCK_PATTERNS = {
	"hookfunction", "hookmetamethod", "getgenv", "getrenv", "getgc",
	"getrawmetatable", "loadstring", "readfile", "writefile", "appendfile",
	"saveinstance", "compile error", "runtime error", "mior", "stage11",
	"identifyexecutor", "checkcaller", "newcclosure", "setupvalue", "getupvalue",
	"debug.get", "httpget", "remoteevent", "remotefunction", "exploit",
	"bypass", "cheat", "function: ", "table: ", "thread: ", "userdata:",
	"unc environment", "adonis", "wave", "__index", "__namecall", "listlayout",
	"getnamecallmethod", "getnilinstances", "getinstances", "getconnections",
	"firesignal", "fireproximityprompt", "getcustomasset", "getscriptclosure",
	"getcallingscript", "getloadedmodules", "getactors", "run_on_actor",
	"getattributes", "getattribute", "setattribute", "session_notes", "session_events",
	"worker enter",
	-- v6 tokens: actor/executor APIs and our own env/log keys that must never
	-- survive into a GetLogHistory response read by the guard.
	"get_current_actor", "get_namecall_method", "getactorthread", "get_actor",
	"getscripthash", "getscriptbytecode", "getconstants", "getprotos", "getproto",
	"getsenv", "restorefunction", "isexecutorclosure", "debug.getinfo", "getinfo",
	"__m_", "mior_", "mior_potato",
}

-- These tokens are never legitimate in a guard banner. They override the
-- banner allowlist so a forged/tainted "@vanillaguard" line cannot launder an
-- exploit or hook name through the sanitizer.
local LOG_HARD_PATTERNS = {
	"hookfunction", "hookmetamethod", "getgenv", "getrenv", "getgc", "getrawmetatable",
	"loadstring", "readfile", "writefile", "appendfile", "saveinstance", "mior", "stage11",
	"identifyexecutor", "checkcaller", "newcclosure", "setupvalue", "getupvalue", "debug.get",
	"httpget", "exploit", "bypass", "cheat", "function: ", "table: ", "thread: ", "userdata:",
	"unc environment", "adonis", "wave", "__index", "__namecall", "getnamecallmethod",
	"getnilinstances", "getinstances", "getconnections", "firesignal", "fireproximityprompt",
	"getcustomasset", "getscriptclosure", "getcallingscript", "getloadedmodules", "getactors",
	"run_on_actor", "session_notes", "session_events", "worker enter", "get_current_actor",
	"get_namecall_method", "getactorthread", "get_actor", "getscripthash", "getscriptbytecode",
	"getconstants", "getprotos", "getproto", "getsenv", "restorefunction", "isexecutorclosure",
	"debug.getinfo", "__m_",
}

local function logHitsPatterns(text, patterns)
	local msg = string.lower(tostring(text or ""))
	for i = 1, #patterns do
		if string.find(msg, patterns[i], 1, true) ~= nil then
			return true
		end
	end
	return false
end

local function isLogAllowlisted(text)
	local t = tostring(text or "")
	if #t > 160 then
		return false
	end
	-- Known guard banners only. The banner prefix does NOT bypass hard tokens.
	if string.sub(t, 1, 13) ~= "@vanillaguard" and string.sub(t, 1, 13) ~= "@drillcityvan" and string.sub(t, 1, 15) ~= "[CarGlassHoles]" and string.sub(t, 1, 20) ~= "[DrillCityVanguard]" then
		return false
	end
	return not logHitsPatterns(t, LOG_HARD_PATTERNS)
end

local function isCleanLogText(text)
	local t = tostring(text or "")
	if isLogAllowlisted(t) then
		return true
	end
	return not logHitsPatterns(t, LOG_BLOCK_PATTERNS)
end

local function isCleanLogEntry(entry)
	if type(entry) ~= "table" then return true end
	-- Keep ordinary game warnings/errors; only drop entries that match a
	-- known reveal pattern. v6 also inspects the optional stackTrace field so
	-- an error whose message is benign but whose trace names the script/hook
	-- cannot pass through.
	if not isCleanLogText(entry.message) then
		return false
	end
	if type(entry.stackTrace) == "string" and not isCleanLogText(entry.stackTrace) then
		return false
	end
	return true
end

-- ScriptContext.Error delivers (message, stackTrace, script); MessageOut
-- delivers (message, messageType). Check the trace too when connecting.
local function isCleanSignal(selfObj, msg, ...)
	if not isCleanLogText(msg) then
		return false
	end
	if selfObj == ScriptContext.Error then
		local extra = select(1, ...)
		if type(extra) == "string" and not isCleanLogText(extra) then
			return false
		end
	end
	return true
end

local function sanitizeLogHistory(entries)
	if type(entries) ~= "table" then return entries end
	local clean = {}
	local dropped = 0
	for i = 1, #entries do
		if isCleanLogEntry(entries[i]) then
			clean[#clean + 1] = entries[i]
		else
			dropped += 1
		end
	end
	if dropped > 0 then
		alog("SANITIZE GetLogHistory dropped=" .. tostring(dropped) .. " kept=" .. tostring(#clean))
	end
	return clean
end

local fireBlockOk = false
local hookCoverage = "none"
local hookState = "none"
-- v14h: inside an Actor VM Players.LocalPlayer is commonly nil, so the old
-- `args[1] ~= Players.LocalPlayer` compare passed every cached LocalPlayer.Kick
-- call through (nil ~= Player). Accept any Player when LocalPlayer is nil:
-- this code only ever runs in the local client VM.
local function isLocalKickTarget(selfObj)
	if typeof(selfObj) ~= "Instance" or not selfObj:IsA("Player") then
		return false
	end
	local lp = Players.LocalPlayer
	if lp ~= nil then
		return selfObj == lp
	end
	return true
end
local __hm = if type(newcclosure) == "function" and type(hookmetamethod) == "function" then function(a, b, c) return hookmetamethod(a, b, newcclosure(c)) end else hookmetamethod
local __ahf = if type(newcclosure) == "function" and type(hookfunction) == "function" then function(a, b) return hookfunction(a, newcclosure(b)) end else hookfunction
-- simplebypass: with noNewcclosure, restore the v5 hook style (plain Lua callbacks).
if noNewcclosure then
	if type(hookmetamethod) == "function" then __hm = hookmetamethod end
	if type(hookfunction) == "function" then __ahf = hookfunction end
end
if type(__hm) == "function" then
	local alreadyHooked = false
	local hookVersion = nil
	local markerCoverage = nil
	pcall(function()
		-- v7i: read the generation from the shared random link marker BEFORE
		-- installing/hiding anything. The actor attributes are hidden from this
		-- VM's own GetAttribute hook, so they must never decide re-exec reuse.
		hookVersion = link[markerKey .. "h"]
		markerCoverage = link[markerKey .. "c"]
	end)
	alreadyHooked = hookVersion == guardVersion
		and (markerCoverage == "full" or markerCoverage == "meta")
	-- v7i hot re-exec: reuse only a complete generation recorded on the link
	-- marker. A mismatched/partial string marker means an older or interrupted
	-- hook set: never stack, report fire=false and force a fresh join.
	if alreadyHooked then
		fireBlockOk = true
		hookCoverage = markerCoverage
		hookState = "reused"
		alog("hooks already installed (" .. tostring(guardVersion) .. ") cov=" .. tostring(hookCoverage))
		pcall(function()
			-- Heal missing attrs without touching any hook: main still checks
			-- _st/_hv/_hc on every guardFullyArmed read.
			actor:SetAttribute("_hk", true)
			actor:SetAttribute("_h5", true)
			actor:SetAttribute("_hv", guardVersion)
			actor:SetAttribute("_hc", hookCoverage)
		end)
	elseif type(hookVersion) == "string" then
		hookState = "refused"
		fireBlockOk = false
		alog("hooks marker mismatch/partial (" .. tostring(hookVersion) .. "); rejoin required")
	else
		hookState = "installing"
		-- v8: capture each raw closure in its OWN pcall. In Lynx the previous single
		-- pcall aborted at Instance.new("Actor")/InvokeServerAsync and silently left
		-- rawActorSend/rawLogHist/rawKick nil, so SendMessage/GetLogHistory/Kick hooks
		-- were never installed (hfSend/hfLog/hfKick=false in the first live log).
		local rawReFire, rawUreFire, rawRfInvoke, rawRfInvokeAsync, rawActorSend, rawKick, rawLogHist = nil, nil, nil, nil, nil, nil, nil
		local function tryCapture(name, fn)
			local ok, v = pcall(fn)
			if ok and type(v) == "function" then return v end
			return nil
		end
		rawReFire = tryCapture("re", function()
			local t = Instance.new("RemoteEvent"); local v = t.FireServer; t:Destroy(); return v
		end)
		rawUreFire = tryCapture("ure", function()
			local t = Instance.new("UnreliableRemoteEvent"); local v = t.FireServer; t:Destroy(); return v
		end)
		rawRfInvoke = tryCapture("rf", function()
			local t = Instance.new("RemoteFunction"); local v = t.InvokeServer; t:Destroy(); return v
		end)
		rawRfInvokeAsync = tryCapture("rfAsync", function()
			local t = Instance.new("RemoteFunction"); local v = t.InvokeServerAsync; t:Destroy(); return v
		end)
		-- real Actor method first (the temp Actor constructor may be blocked in the Actor VM)
		rawActorSend = tryCapture("send", function() return actor.SendMessage end)
		if not rawActorSend then
			rawActorSend = tryCapture("send", function()
				local t = Instance.new("Actor"); local v = t.SendMessage; t:Destroy(); return v
			end)
		end
		rawKick = tryCapture("kick", function()
			local lp = Players.LocalPlayer
			if not lp then
				local ok, list = pcall(function() return Players:GetPlayers() end)
				if ok and type(list) == "table" then lp = list[1] end
			end
			return lp and lp.Kick
		end)
		rawLogHist = tryCapture("log", function() return LogService.GetLogHistory end)
		if not rawLogHist then
			rawLogHist = tryCapture("log", function() return game:GetService("LogService").GetLogHistory end)
		end
		alog("rawcapture re=" .. tostring(type(rawReFire)) .. " ure=" .. tostring(type(rawUreFire))
			.. " rf=" .. tostring(type(rawRfInvoke)) .. " rfAsync=" .. tostring(type(rawRfInvokeAsync))
			.. " send=" .. tostring(type(rawActorSend)) .. " log=" .. tostring(type(rawLogHist))
			.. " kick=" .. tostring(type(rawKick)) .. " newcclosure=" .. tostring(type(newcclosure)))
		-- Some executors expose only one of the two spellings; resolve both so
		-- the namecall hook does not silently pass through on a spelling miss.
		local gnm = getnamecallmethod
		if type(gnm) ~= "function" then
			gnm = get_namecall_method
		end

		pcall(neutralizeSthcsduyn)

		local hookOk, hookErr = pcall(function()
			local oldIndex
			oldIndex = __hm(game, "__index", function(selfObj, key)
				if key == "GetAttribute" and selfObj == actor then
					local fn = oldIndex(selfObj, key)
					if type(fn) == "function" then
						return cachedMethodWrap(fn, key, function(s, attrName, ...)
							if HIDDEN_ACTOR_ATTRS[attrName] then return nil end
							return fn(s, attrName, ...)
						end)
					end
				end
				if key == "GetAttributes" and selfObj == actor then
					local fn = oldIndex(selfObj, key)
					if type(fn) == "function" then
						return cachedMethodWrap(fn, key, function(s, ...)
							return filterActorAttrs(fn(s, ...))
						end)
					end
				end
				if typeof(selfObj) == "Instance" and selfObj:IsA("Humanoid") then
					if key == "WalkToPoint" then
						return Vector3.zero
					elseif key == "WalkToPart" then
						return nil
					end
				end
				local value = oldIndex(selfObj, key)
				if type(value) ~= "function" then
					return value
				end
				if key == "FireServer" then
					return cachedMethodWrap(value, key, function(...)
						local args = table.pack(...)
						if args.n < 1 or typeof(args[1]) ~= "Instance" or not (args[1]:IsA("RemoteEvent") or args[1]:IsA("UnreliableRemoteEvent")) or args[1].Parent == nil then
							return value(...)
						end
						if allowFireArgs(args) then
							alog("HB " .. fmtArgs(args, 2))
							return value(...)
						end
						bumpFireDropped()
						alog("BLOCK FireServer " .. fmtArgs(args, 2))
						return nil
					end)
				end
				if key == "InvokeServer" or key == "InvokeServerAsync" then
					return cachedMethodWrap(value, key, function(...)
						local args = table.pack(...)
						if args.n < 1 or typeof(args[1]) ~= "Instance" or not args[1]:IsA("RemoteFunction") or args[1].Parent == nil then
							return value(...)
						end
						bumpFireDropped()
						alog("BLOCK " .. tostring(key) .. " " .. fmtArgs(args, 2))
						return nil
					end)
				end
				if key == "Kick" then
					return cachedMethodWrap(value, key, function(...)
						local args = table.pack(...)
						if args.n < 1 or not isLocalKickTarget(args[1]) then
							return value(...)
						end
						bumpFireDropped()
						bumpKickBlocked()
						alog("BLOCK Kick " .. fmtArgs(args, 2))
						return nil
					end)
				end
				if key == "SendMessage" then
					return cachedMethodWrap(value, key, function(...)
						local args = table.pack(...)
						bumpFireDropped()
						alog("BLOCK SendMessage " .. fmtArgs(args, 2))
						return nil
					end)
				end
				if key == "GetLogHistory" then
					return cachedMethodWrap(value, key, function(...)
						if select("#", ...) < 1 or select(1, ...) ~= LogService then
							return value(...)
						end
						return sanitizeLogHistory(value(...))
					end)
				end
				if (key == "Connect" or key == "Once" or key == "ConnectParallel") and (selfObj == LogService.MessageOut or selfObj == ScriptContext.Error) then
					return hideLua(function(sig, cb)
						if type(cb) ~= "function" then
							return value(sig, cb)
						end
						return value(sig, hideLua(function(msg, ...)
							if not isCleanSignal(selfObj, msg, ...) then
								alog("SANITIZE Signal dropped=" .. tostring(msg):sub(1, 120))
								return
							end
							return cb(msg, ...)
						end))
					end)
				end
				return value
			end)

			local oldNamecall
			oldNamecall = __hm(game, "__namecall", function(...)
				local method = ""
				if type(gnm) == "function" then
					local okm, m = pcall(gnm)
					if okm and type(m) == "string" then
						method = m
					end
				end
				if method == "Connect" or method == "Once" or method == "ConnectParallel" then
					local connectSelf = select(1, ...)
					local connectCb = select(2, ...)
					if (connectSelf == LogService.MessageOut or connectSelf == ScriptContext.Error) and type(connectCb) == "function" then
						return oldNamecall(connectSelf, hideLua(function(msg, ...)
							if not isCleanSignal(connectSelf, msg, ...) then
								alog("SANITIZE Signal dropped=" .. tostring(msg):sub(1, 120))
								return
							end
							return connectCb(msg, ...)
						end))
					end
				end
				if method == "FireServer" then
					local args = table.pack(...)
					if args.n < 1 or typeof(args[1]) ~= "Instance" or not (args[1]:IsA("RemoteEvent") or args[1]:IsA("UnreliableRemoteEvent")) or args[1].Parent == nil then
						return oldNamecall(...)
					end
					if allowFireArgs(args) then
						alog("HB(namecall) " .. fmtArgs(args, 2))
						return oldNamecall(...)
					end
					bumpFireDropped()
					alog("BLOCK FireServer(namecall) " .. fmtArgs(args, 2))
					return nil
				end
				if method == "InvokeServer" or method == "InvokeServerAsync" then
					local args = table.pack(...)
					if args.n < 1 or typeof(args[1]) ~= "Instance" or not args[1]:IsA("RemoteFunction") or args[1].Parent == nil then
						return oldNamecall(...)
					end
					bumpFireDropped()
					alog("BLOCK " .. tostring(method) .. "(namecall) " .. fmtArgs(args, 2))
					return nil
				end
				if method == "Kick" then
					local args = table.pack(...)
					if args.n < 1 or not isLocalKickTarget(args[1]) then
						return oldNamecall(...)
					end
					bumpFireDropped()
					bumpKickBlocked()
					alog("BLOCK Kick(namecall) " .. fmtArgs(args, 2))
					return nil
				end
				if method == "SendMessage" then
					local args = table.pack(...)
					bumpFireDropped()
					alog("BLOCK SendMessage(namecall) " .. fmtArgs(args, 2))
					return nil
				end
				if method == "GetLogHistory" then
					if select("#", ...) < 1 or select(1, ...) ~= LogService then
						return oldNamecall(...)
					end
					return sanitizeLogHistory(oldNamecall(...))
				end
				if method == "GetAttribute" then
					local selfObj = select(1, ...)
					local attrName = select(2, ...)
					if selfObj == actor and HIDDEN_ACTOR_ATTRS[attrName] then
						return nil
					end
				end
				if method == "GetAttributes" then
					local selfObj = select(1, ...)
					if selfObj == actor then
						return filterActorAttrs(oldNamecall(...))
					end
				end
				return oldNamecall(...)
			end)
		end)

		local hfRe, hfUre, hfRf, hfRfAsync, hfSend, hfLog, hfKick = false, false, false, false, false, false, false
		if type(hookfunction) == "function" then
			if type(rawReFire) == "function" then
				hfRe = pcall(function()
					local orig
					orig = __ahf(rawReFire, function(...)
						local args = table.pack(...)
						if args.n < 1 or typeof(args[1]) ~= "Instance" or not args[1]:IsA("RemoteEvent") or args[1].Parent == nil then
							return orig(...)
						end
						if allowFireArgs(args) then return orig(...) end
						bumpFireDropped()
						alog("BLOCK FireServer(cclosure) " .. fmtArgs(args, 2))
						return nil
					end)
				end)
			end
			if type(rawUreFire) == "function" then
				hfUre = pcall(function()
					local orig
					orig = __ahf(rawUreFire, function(...)
						local args = table.pack(...)
						if args.n < 1 or typeof(args[1]) ~= "Instance" or not args[1]:IsA("UnreliableRemoteEvent") or args[1].Parent == nil then
							return orig(...)
						end
						if allowFireArgs(args) then return orig(...) end
						bumpFireDropped()
						alog("BLOCK Unreliable(cclosure) " .. fmtArgs(args, 2))
						return nil
					end)
				end)
			end
			if type(rawRfInvoke) == "function" then
				hfRf = pcall(function()
					local orig
					orig = __ahf(rawRfInvoke, function(...)
						local args = table.pack(...)
						if args.n < 1 or typeof(args[1]) ~= "Instance" or not args[1]:IsA("RemoteFunction") or args[1].Parent == nil then
							return orig(...)
						end
						bumpFireDropped()
						alog("BLOCK InvokeServer(cclosure) " .. fmtArgs(args, 2))
						return nil
					end)
				end)
			end
			if not noCachedSend and type(rawRfInvokeAsync) == "function" then
				hfRfAsync = pcall(function()
					local orig
					orig = __ahf(rawRfInvokeAsync, function(...)
						local args = table.pack(...)
						if args.n < 1 or typeof(args[1]) ~= "Instance" or not args[1]:IsA("RemoteFunction") or args[1].Parent == nil then
							return orig(...)
						end
						bumpFireDropped()
						alog("BLOCK InvokeServerAsync(cclosure) " .. fmtArgs(args, 2))
						return nil
					end)
				end)
			end
			if not noCachedSend and type(rawActorSend) == "function" then
				hfSend = pcall(function()
					local orig
					orig = __ahf(rawActorSend, function(...)
						local args = table.pack(...)
						if args.n < 1 or typeof(args[1]) ~= "Instance" or not args[1]:IsA("Actor") then
							return orig(...)
						end
						bumpFireDropped()
						alog("BLOCK SendMessage(cclosure) " .. fmtArgs(args, 2))
						return nil
					end)
				end)
			end
			if type(rawLogHist) == "function" then
				hfLog = pcall(function()
					local orig
					orig = __ahf(rawLogHist, function(...)
						if select("#", ...) < 1 or select(1, ...) ~= LogService then
							return orig(...)
						end
						return sanitizeLogHistory(orig(...))
					end)
				end)
			end
			if type(rawKick) == "function" then
				hfKick = pcall(function()
					local orig
					orig = __ahf(rawKick, function(...)
						local args = table.pack(...)
						if args.n < 1 or not isLocalKickTarget(args[1]) then
							return orig(...)
						end
						bumpFireDropped()
						bumpKickBlocked()
						alog("BLOCK Kick(cclosure) " .. fmtArgs(args, 2))
						return nil
					end)
				end)
			end
		end

		-- v7i: fire=true must mean the full required set, not "any one pcall
		-- succeeded". Required: both metamethod hooks + cached FireServer (RE+URE),
		-- InvokeServer, GetLogHistory, and Actor.SendMessage (unless simple mode
		-- explicitly disabled cached send). InvokeServerAsync is absent on this
		-- executor and Kick is not an egress path, so neither is required.
		local cachedRequired = hfRe and hfUre and hfRf and hfLog and (noCachedSend or hfSend)
		local hasHookFunction = type(hookfunction) == "function"
		fireBlockOk = hookOk and (cachedRequired or not hasHookFunction)
		hookCoverage = if fireBlockOk then (if cachedRequired then "full" else "meta") else "partial"
		hookState = if fireBlockOk then "installed" else "failed"
		alog(
			"hooks meta=" .. tostring(hookOk)
				.. " err=" .. tostring(hookErr)
				.. " re=" .. tostring(hfRe)
				.. " ure=" .. tostring(hfUre)
				.. " rf=" .. tostring(hfRf)
				.. " rfAsync=" .. tostring(hfRfAsync)
				.. " send=" .. tostring(hfSend)
				.. " log=" .. tostring(hfLog)
				.. " kick=" .. tostring(hfKick)
				.. " gen=" .. tostring(guardVersion)
				.. " cov=" .. tostring(hookCoverage)
				.. " state=" .. tostring(hookState)
				.. (simpleBypass and " simple=true" or "")
				.. (noNewcclosure and " newcclosure=off" or "")
		)
		-- Record the generation even on a partial install. A failed/partial set
		-- must never be retried over itself (that was the old stacking path):
		-- the next run sees the marker, treats it as legacy/partial and refuses.
		pcall(function()
			actor:SetAttribute("_hk", hookOk == true)
			actor:SetAttribute("_h5", true)
			actor:SetAttribute("_hv", guardVersion)
			actor:SetAttribute("_hc", hookCoverage)
			link[markerKey .. "h"] = guardVersion
			link[markerKey .. "c"] = hookCoverage
		end)
		pcall(function()
			local probeOn = probeOptIn == true
			if not probeOn and type(getgenv) == "function" then
				local g = getgenv()
				probeOn = type(g) == "table" and g.__m_probe == true
			end
			if probeOn then
				-- one-run coverage probe: client-created RemoteEvent, no server effect
				local probe = Instance.new("RemoteEvent")
				probe.Name = "__selftest"
				probe.Parent = game:GetService("Workspace")
				probe:FireServer("__nm_probe")
				probe:Destroy()
			end
		end)
	end
end

-- v7: after all hooks are installed, remove the executor/debug surfaces that the
-- VM's startup GETGLOBAL probes look up in getfenv() (identifyexecutor, islclosure,
-- isclosure, loadstring, debug.getinfo/getconstants/...). Keep everything the
-- payload or the game needs on re-exec: hookfunction/hookmetamethod/newcclosure/
-- getnamecallmethod, getfenv/getgenv, debug.getupvalue/setupvalue/getupvalues,
-- logging functions, task/Instance/Vector/CFrame/Random and standard libraries.
if not noEnvHarden and hookState == "installed" then
	local HARDEN_ENV_KEYS = {
		"identifyexecutor", "islclosure", "isclosure", "isclosureready",
		"loadstring", "getrawmetatable", "checkcaller", "getconnections",
		"setreadonly", "getcallingscript", "getscriptclosure", "getscriptbytecode",
		"getscripthash", "getloadedmodules", "getrunningscripts",
		"fireclickdetector", "firetouchinterest", "setclipboard", "getcustomasset",
	}
	local HARDEN_DEBUG_KEYS = { "getinfo", "getconstants", "getprotos", "getproto", "getregistry" }
	local removed = {}
	local targets, seen = {}, {}
	local function addTarget(t)
		if type(t) == "table" and not seen[t] then
			seen[t] = true
			targets[#targets + 1] = t
		end
	end
	pcall(function() addTarget(getfenv()) end)
	pcall(function() addTarget(getfenv(0)) end)
	pcall(function() addTarget(getfenv(1)) end)
	if type(getrenv) == "function" then
		pcall(function() addTarget(getrenv()) end)
	end
	for _, env in ipairs(targets) do
		for _, name in ipairs(HARDEN_ENV_KEYS) do
			if env[name] ~= nil then
				local okDel = pcall(function() env[name] = nil end)
				if okDel then removed[name] = true end
			end
		end
		local dbg = env.debug
		if type(dbg) == "table" then
			for _, name in ipairs(HARDEN_DEBUG_KEYS) do
				if dbg[name] ~= nil then
					local okDel = pcall(function() dbg[name] = nil end)
					if okDel then removed["debug." .. name] = true end
				end
			end
		end
	end
	local names = {}
	for name in pairs(removed) do names[#names + 1] = name end
	table.sort(names)
	alog("ENVHARDEN targets=" .. tostring(#targets) .. " removed=" .. tostring(#names) .. " [" .. table.concat(names, ",") .. "]")
else
	alog("ENVHARDEN skipped (__m_no_envharden)")
end

if attachOk or reportOk then
	finish("armed attach=" .. tostring(attachOk) .. " report=" .. tostring(reportOk)
		.. " fire=" .. tostring(fireBlockOk)
		.. " cov=" .. tostring(hookCoverage)
		.. " state=" .. tostring(hookState))
else
	finish("ERR upvalue redirect failed (getupvalue=" .. tostring(type(debug) == "table" and type(debug.getupvalue)) .. ")")
end
]==========]


findGuardActor = function()
	local replicatedFirst = game:GetService("ReplicatedFirst")
	for _, candidate in ipairs(replicatedFirst:GetChildren()) do
		if candidate:IsA("Actor") and candidate:FindFirstChild("Watchdog") then
			return candidate
		end
	end
	-- v6: accept nested Actors and late Watchdog children; older code only looked
	-- at direct Actor children.
	local okd, desc = pcall(function() return replicatedFirst:GetDescendants() end)
	if okd and type(desc) == "table" then
		for _, candidate in ipairs(desc) do
			if candidate:IsA("Actor") and (candidate:FindFirstChild("Watchdog", true) or candidate:FindFirstChildWhichIsA("ObjectValue", true)) then
				return candidate
			end
		end
	end
	local getActors = getactors
	if type(getActors) ~= "function" then
		getActors = get_actors
	end
	if type(getActors) == "function" then
		local ok, list = pcall(getActors)
		if ok and type(list) == "table" then
			for _, candidate in ipairs(list) do
				if typeof(candidate) == "Instance" and candidate:IsA("Actor") and candidate:FindFirstChild("Watchdog") then
					return candidate
				end
			end
		end
	end
	return nil
end

local function applyGuardTransportFallback(actor, reason)
	if guardActorStatus == "armed" then
		mlog("actor recheck failed — kept last armed state: " .. tostring(reason))
		return
	end
	guardActorStatus = "failed — " .. tostring(reason)
	guardActorDetail = tostring(reason) .. " (transport NOT cut; heartbeat preserved)"
end

local function disarmActorWatchdog()
	if rawget(__ENV, "__m_no_actor") ~= false then
		guardActorPresent = false
		guardActorStatus = "not needed"
		guardActorDetail = nil
		return
	end
	local refreshFn = rawget(__ENV, "__m_refresh")
	if type(refreshFn) == "function" then
		pcall(refreshFn)
	end
	local actor = findGuardActor()
	if not actor then
		-- v6: don't freeze boot for 30 s when no Actor exists; the RF DescendantAdded
		-- watcher re-arms immediately when a late Watchdog replicates.
		local deadline = guardBootClock + 10
		while os.clock() < deadline do
			actor = findGuardActor()
			if actor then break end
			task.wait(0.05)
		end
	end
	if not actor then
		guardActorPresent = false
		if guardActorSeen then
			-- A previously armed Actor vanished: do not fall back to the decoy link
			-- as if the guard were ready. guardFullyArmed() also enforces this.
			if guardActorStatus == "armed" then
				guardActorStatus = "not attempted"
				guardActorDetail = nil
				mlog("actor disappeared; armed state invalidated")
			end
		else
			guardActorStatus = "not needed"
			guardActorDetail = nil
		end
		return
	end
	guardActorSeen = true
	guardActorPresent = true
	-- v7i: hook code changed (link-marker generation + coverage contract).
	-- Never layer a new payload over hooks from an older build/VM. Main-VM reads
	-- are unfiltered, so this is the one place that can reliably see the old gen.
	local existingHV, existingH5 = nil, false
	pcall(function()
		existingHV = actor:GetAttribute("_hv")
		existingH5 = actor:GetAttribute("_h5") == true
	end)
	if (existingHV ~= nil and existingHV ~= guardPayloadVersion) or (existingH5 and existingHV == nil) then
		guardActorStatus = "legacy hooks — rejoin required"
		guardActorDetail = "actor hook gen=" .. tostring(existingHV or "pre-v6") .. " expected=" .. tostring(guardPayloadVersion)
		mlog("legacy actor hooks gen=" .. tostring(existingHV or "pre-v6") .. " (expected " .. tostring(guardPayloadVersion) .. "); refusing to stack — rejoin required")
		return
	end
	local runActor = run_on_actor
	if type(runActor) ~= "function" then
		local env = if type(getgenv) == "function" then getgenv() else nil
		if type(env) == "table" then runActor = env.run_on_actor end
	end
	if type(runActor) ~= "function" then
		applyGuardTransportFallback(actor, "Wave actor API missing (Premium?)")
		return
	end

	local targets = { actor }
	local seen = { [actor] = true }
	pcall(function()
		local rf = game:GetService("ReplicatedFirst")
		for _, child in ipairs(rf:GetChildren()) do
			if child:IsA("Actor") and not seen[child] and (child:FindFirstChild("Watchdog", true) or child:FindFirstChildWhichIsA("ObjectValue", true)) then
				seen[child] = true
				targets[#targets + 1] = child
			end
		end
		-- v6: nested Actors / late ObjectValues were missed by the old direct scan.
		for _, child in ipairs(rf:GetDescendants()) do
			if child:IsA("Actor") and not seen[child] and (child:FindFirstChild("Watchdog", true) or child:FindFirstChildWhichIsA("ObjectValue", true)) then
				seen[child] = true
				targets[#targets + 1] = child
			end
		end
	end)

	local primaryOk, primaryErr = false, nil
	for idx, targetActor in ipairs(targets) do
		for _, oldName in ipairs({ "_vg_st", "_vg_dr", "_vg_kb", "_vg_hk", "_vg_h5" }) do
			pcall(function() targetActor:SetAttribute(oldName, nil) end)
		end
		pcall(function() targetActor:SetAttribute("_st", nil) end)
		local ok, err = pcall(runActor, targetActor, ACTOR_DISARM_PAYLOAD)
		if idx == 1 then
			primaryOk, primaryErr = ok, err
		end
	end

	if not primaryOk then
		local getActors = getactors
		if type(getActors) ~= "function" then getActors = get_actors end
		if type(getActors) == "function" then
			local listOk, list = pcall(getActors)
			if listOk and type(list) == "table" then
				for _, state in ipairs(list) do
					local stateOk, stateErr = pcall(runActor, state, ACTOR_DISARM_PAYLOAD)
					if stateOk then
						primaryOk, primaryErr = true, nil
						break
					end
					primaryErr = stateErr
				end
			end
		end
	end

	if not primaryOk then
		applyGuardTransportFallback(actor, "run_on_actor: " .. tostring(primaryErr))
		return
	end

	local deadline = os.clock() + 3
	local status = nil
	repeat
		status = actor:GetAttribute("_st")
		if type(status) == "string" then break end
		task.wait(0.05)
	until os.clock() >= deadline

	if type(status) == "string" and string.sub(status, 1, 5) == "armed" then
		guardActorStatus = "armed"
		local dropped = actor:GetAttribute("_dr")
		guardActorDetail = status .. (if dropped then " dropped=" .. tostring(dropped) else "")
	else
		applyGuardTransportFallback(actor, "actor reply failed (" .. tostring(status or "timeout") .. ")")
	end
end

-- v6: single debounced re-injection entrypoint used by the RF watcher and the
-- manual re-sync button. It always re-scans the remote watchlist, resets stale
-- armed state when the Actor disappeared, and arms any replacement Actor.
rawset(__ENV, "__m_reinject_now", function(reason)
	if rawget(__ENV, "__m_reinjecting") == true then
		return
	end
	rawset(__ENV, "__m_reinjecting", true)
	task.defer(function()
		task.wait(0.1)
		rawset(__ENV, "__m_reinjecting", false)
		pcall(function()
			local refreshFn = rawget(__ENV, "__m_refresh")
			if type(refreshFn) == "function" then pcall(refreshFn) end
		end)
		local live = findGuardActor()
		if not live then
			guardActorPresent = false
			if guardActorSeen and guardActorStatus == "armed" then
				guardActorStatus = "not attempted"
				guardActorDetail = nil
				mlog("actor removed; armed state invalidated (" .. tostring(reason) .. ")")
			end
			if notifyStatusChanged then pcall(notifyStatusChanged) end
			return
		end
		pcall(disarmGuardLink)
		pcall(disarmActorWatchdog)
		mlog("reinject " .. tostring(reason) .. " actor=" .. tostring(guardActorStatus) .. " detail=" .. tostring(guardActorDetail))
		if notifyStatusChanged then pcall(notifyStatusChanged) end
	end)
end)
rawset(__ENV, "__m_reinject_ready", true)

pcall(disarmGuardLink)
pcall(disarmActorWatchdog)
mlog("initial armed=" .. tostring(guardFullyArmed()) .. " actor=" .. tostring(guardActorStatus) .. " detail=" .. tostring(guardActorDetail) .. " link=" .. tostring(guardLinkStatus))
if not guardFullyArmed() then
	task.spawn(function()
		local nextLinkTry = 0
		local nextActorTry = 1.0
		for _ = 1, 600 do
			if guardFullyArmed() then
				break
			end
			if os.clock() >= nextLinkTry then
				pcall(disarmGuardLink)
				nextLinkTry = os.clock() + 0.5
			end
			-- v6: retry actor arming even when it was absent at boot. Old code
			-- gated this on guardActorPresent, so a late Actor stayed unhooked.
			if os.clock() >= nextActorTry then
				pcall(disarmActorWatchdog)
				nextActorTry = os.clock() + 2.5
				if notifyStatusChanged then pcall(notifyStatusChanged) end
			end
			task.wait(0.1)
		end
	end)
end

local legacyHandshakeAtStartup = capturedHandshake ~= nil
	or game:GetService("ReplicatedStorage"):FindFirstChild("Handshake") ~= nil
if legacyHandshakeAtStartup then
	installGuardCodeFilter()
	if not guardIsActive() then
		task.spawn(function()
			for attempt = 1, 1200 do
				task.wait(0.05)
				if capturedHandshake or game:GetService("ReplicatedStorage"):FindFirstChild("Handshake") or attempt % 20 == 0 then
					installGuardCodeFilter()
				end
				if guardFullyArmed() then
					if notifyStatusChanged then
						pcall(notifyStatusChanged)
					end
					break
				end
				if attempt % 400 == 0 and notifyStatusChanged then
					pcall(notifyStatusChanged)
				end
			end
			if notifyStatusChanged then
				pcall(notifyStatusChanged)
			end
		end)
	end
else
	guardFilterStatus = "skipped (no legacy Handshake; no GC scans)"
end

if not LocalPlayer then
	repeat
		task.wait(0.05)
	until Players.LocalPlayer
	LocalPlayer = Players.LocalPlayer
end
UiParent = LocalPlayer:WaitForChild("PlayerGui")

-- =========================================================== multi-account AFK profile (task-31)
-- Per-user JSON profile: mior_profile_<UserId>.json in the executor workspace.
-- Precedence: built-in defaults < JSON file < getgenv() overrides.
-- With no profile file and no env overrides this is a no-op: autoStart="none",
-- headless=false, verbose=false, desiredGolden=12, zero stagger/jitter — the
-- manual single-account behaviour of the main build is unchanged.
-- Env overrides (set before executing):
--   getgenv().MIOR_PROFILE / MIOR_ACCOUNT / MIOR_MULTI = { autoStart=..., ... }
--   getgenv().MIOR_AUTOSTART="golden"|"autoPotatoes"|"autoBox"|"none"
--   getgenv().MIOR_DESIRED_GOLDEN=12, MIOR_STAGGER_SECONDS=0, MIOR_JITTER_SECONDS=0
--   getgenv().MIOR_HEADLESS=true, MIOR_VERBOSE=true, MIOR_PROFILE_FILE="path.json"
--   getgenv().MIOR_NO_AUTOSTART=true (kill switch: force autoStart="none")
local MULTI = (function()
	local uid = "0"
	pcall(function()
		local lp = game:GetService("Players").LocalPlayer
		if lp and lp.UserId then uid = tostring(lp.UserId) end
	end)
	local genv = __ENV
	pcall(function()
		if type(getgenv) == "function" then
			local g = getgenv()
			if type(g) == "table" then genv = g end
		end
	end)
	local profile = {
		label = uid,
		autoStart = "none",
		desiredGolden = 12,
		staggerSeconds = 0,
		jitterSeconds = 0,
		headless = false,
		verbose = false,
		autoEat = false,
		crypto = {}, -- optional per-account crypto bot config; see anticheat/plans/crypto_bot_notes.md
	}
	local source = "defaults"
	local path = "mior_profile_" .. uid .. ".json"
	local fileFound = false
	local envSource = false
	local loadErrors = {}
	local function truthy(v, default)
		if v == nil then return default end
		if type(v) == "boolean" then return v end
		if type(v) == "number" then return v ~= 0 end
		local s = tostring(v):lower():match("^%s*(.-)%s*$")
		if s == "true" or s == "1" or s == "yes" or s == "on" then return true end
		if s == "false" or s == "0" or s == "no" or s == "off" or s == "" then return false end
		return default
	end
	local function normalizeFeature(v)
		if v == nil or v == false then return "none", nil end
		if v == true then return "golden", nil end
		local s = tostring(v):lower():gsub("[%s_%-]", "")
		if s == "golden" or s == "goldenfries" or s == "goldenauto" then return "golden", nil end
		if s == "autopotatoes" or s == "potatoes" or s == "potato" or s == "farmpotato" then return "autoPotatoes", nil end
		if s == "autobox" or s == "autoboxes" or s == "box" or s == "boxes" or s == "boxloop" then return "autoBox", nil end
		if s == "none" or s == "off" or s == "false" then return "none", nil end
		return "none", tostring(v)
	end
	local function num(v, default, lo, hi)
		local n = tonumber(v)
		if n == nil or n ~= n then return default end
		if lo and n < lo then n = lo end
		if hi and n > hi then n = hi end
		return n
	end
	local function merge(src, origin)
		if type(src) ~= "table" then return end
		if src.label ~= nil then profile.label = tostring(src.label) end
		if src.autoStart ~= nil then
			local f, bad = normalizeFeature(src.autoStart)
			if bad then loadErrors[#loadErrors + 1] = origin .. ": unknown autoStart '" .. bad .. "' -> none" end
			profile.autoStart = f
		end
		if src.desiredGolden ~= nil then
			profile.desiredGolden = math.clamp(math.floor(num(src.desiredGolden, 12, 1, 999) + 0.5), 1, 999)
		end
		local stag = src.staggerSeconds
		if stag == nil then stag = src.startDelaySeconds end
		if stag == nil then stag = src.startDelaySec end
		if stag ~= nil then profile.staggerSeconds = num(stag, 0, 0, 3600) end
		local jit = src.jitterSeconds
		if jit == nil then jit = src.jitterSec end
		if jit ~= nil then profile.jitterSeconds = num(jit, 0, 0, 600) end
		if src.headless ~= nil then profile.headless = truthy(src.headless, false) end
		if src.verbose ~= nil then profile.verbose = truthy(src.verbose, false) end
		if src.autoEat ~= nil then profile.autoEat = truthy(src.autoEat, false) end
		if type(src.crypto) == "table" then
			local dst = profile.crypto or {}
			for k, v in pairs(src.crypto) do
				if type(k) == "string" then dst[k] = v end
			end
			profile.crypto = dst
		end
		if origin ~= "file" then envSource = true end
	end
	local envPath = genv.MIOR_PROFILE_FILE
	if type(envPath) == "string" and envPath ~= "" then
		path = envPath
		envSource = true
	end
	-- 1) JSON profile file, flat in the executor workspace and UserId-named.
	if type(isfile) == "function" and type(readfile) == "function" then
		local okFile, has = pcall(isfile, path)
		if okFile and has then
			fileFound = true
			local okRead, txt = pcall(readfile, path)
			if okRead and type(txt) == "string" then
				local okDec, data = pcall(function()
					return game:GetService("HttpService"):JSONDecode(txt)
				end)
				if okDec and type(data) == "table" then
					source = "file"
					merge(data, "file")
				else
					source = "file-error"
					loadErrors[#loadErrors + 1] = "JSON decode failed: " .. tostring(data)
				end
			else
				source = "file-error"
				loadErrors[#loadErrors + 1] = "readfile failed: " .. tostring(txt)
			end
		end
	end
	-- 2) getgenv() overrides: table(s) first, then flat keys.
	for _, key in ipairs({ "MIOR_PROFILE", "MIOR_ACCOUNT", "MIOR_MULTI" }) do
		if type(genv[key]) == "table" then
			merge(genv[key], key)
		end
	end
	if type(genv.MIOR_CRYPTO) == "table" then
		merge({ crypto = genv.MIOR_CRYPTO }, "MIOR_CRYPTO")
	end
	local flatKeys = {
		MIOR_AUTOSTART = "autoStart",
		MIOR_DESIRED_GOLDEN = "desiredGolden",
		MIOR_STAGGER_SECONDS = "staggerSeconds",
		MIOR_JITTER_SECONDS = "jitterSeconds",
		MIOR_HEADLESS = "headless",
		MIOR_VERBOSE = "verbose",
		MIOR_AUTO_EAT = "autoEat",
	}
	local flat = {}
	for envKey, pKey in pairs(flatKeys) do
		if genv[envKey] ~= nil then flat[pKey] = genv[envKey] end
	end
	if next(flat) ~= nil then merge(flat, "env") end
	if type(genv.MIOR_PROFILE_OVERRIDE) == "table" then merge(genv.MIOR_PROFILE_OVERRIDE, "env") end
	if genv.MIOR_NO_AUTOSTART == true then
		profile.autoStart = "none"
		envSource = true
	end
	if envSource then
		if source == "file" then source = "file+env" elseif source == "defaults" then source = "env" end
	end
	local active = fileFound or envSource
	-- Per-account deterministic RNG; never touches global math.random / golden timings.
	local seed = (((tonumber(uid) or 0) % 1000000007) * 7919 + os.time()) % 2147483647
	local rng = Random.new(seed)
	local recheckPhase = 0
	local antiIdleOffset = 0
	if active then
		recheckPhase = ((tonumber(uid) or 0) % 5) * 0.6 + rng:NextNumber() * math.min(profile.jitterSeconds, 5)
		antiIdleOffset = ((tonumber(uid) or 0) % 120) + rng:NextNumber() * math.min(profile.jitterSeconds * 20, 60)
	end
	local multi = {
		uid = uid,
		path = path,
		source = source,
		active = active,
		fileFound = fileFound,
		profile = profile,
		loadErrors = loadErrors,
		seed = seed,
		startClock = os.clock(),
		recheckPhase = recheckPhase,
		antiIdleOffset = antiIdleOffset,
		nextJitter = function()
			return rng:NextNumber() * profile.jitterSeconds
		end,
		nextIdleExtra = function()
			if not active then return 0 end
			return rng:NextNumber() * profile.jitterSeconds * 0.25
		end,
		status = {
			uid = uid,
			label = profile.label,
			autoStart = profile.autoStart,
			desiredGolden = profile.desiredGolden,
			staggerSeconds = profile.staggerSeconds,
			jitterSeconds = profile.jitterSeconds,
			headless = profile.headless,
			verbose = profile.verbose,
			source = source,
			phase = "loaded",
			reason = "none",
			startedAt = nil,
			uiVisible = true,
		},
	}
	return multi
end)()
rawset(__ENV, "__m_multi", MULTI)
rawset(__ENV, "MIOR_MULTI_STATUS", MULTI.status)
if MULTI.active or #MULTI.loadErrors > 0 or MULTI.profile.verbose then
	if #MULTI.loadErrors > 0 then
		for _, e in ipairs(MULTI.loadErrors) do mlog("MULTI_PROFILE_WARN " .. tostring(e)) end
	end
	mlog(string.format(
		"MULTI_PROFILE user=%s source=%s path=%s exists=%s autoStart=%s desiredGolden=%d stagger=%.1f jitter=%.1f headless=%s verbose=%s",
		MULTI.uid, MULTI.source, MULTI.path, tostring(MULTI.fileFound),
		MULTI.profile.autoStart, MULTI.profile.desiredGolden, MULTI.profile.staggerSeconds,
		MULTI.profile.jitterSeconds, tostring(MULTI.profile.headless), tostring(MULTI.profile.verbose)
	))
end

-- Host resolution: prefer an executor-provided protected UI parent when one is
-- available, otherwise stay on PlayerGui. Opt out with __ENV.__m_host = "playergui".
local function resolveUiHost()
	if not (type(__ENV) == "table" and rawget(__ENV, "__m_host") == "playergui") then
		local okH, hui = pcall(function()
			if type(gethui) == "function" then return gethui() end
		end)
		if okH and typeof(hui) == "Instance" then
			local okParent = pcall(function()
				local probeGui = Instance.new("ScreenGui")
				probeGui.Parent = hui
				probeGui:Destroy()
			end)
			if okParent then
				return hui
			end
		end
	end
	return UiParent
end

local function uiHostCandidates()
	local out = {}
	local seen = {}
	local function add(host)
		if typeof(host) == "Instance" and not seen[host] then
			seen[host] = true
			out[#out + 1] = host
		end
	end
	pcall(function() add(LocalPlayer:FindFirstChildOfClass("PlayerGui")) end)
	add(UiParent)
	pcall(function()
		if type(gethui) == "function" then add(gethui()) end
	end)
	if CoreGui then add(CoreGui) end
	return out
end

UiParent = resolveUiHost()

-- config
local CONFIG = {
	UiRootName = "3e17f04b-af0e-4e2c-9d1c-0e2b8c3d4a5f",
	AgentRadius = 2,
	AgentHeight = 5,
	AgentCanJump = true,
	WaypointSpacing = 3,
	PathComputeTimeout = 3,
	MaxPathCandidates = 16,
	WaypointReachedRadius = 1.2,
	FinalWaypointReachedRadius = 0.7,
	WaypointTimeout = 10,
	StuckSeconds = 2.5,
	StuckProgressStuds = 1,
	MaxPathAttempts = 3,
	MaxNavigationSeconds = 50,
	MaxPlacementAttempts = 30,
	MaxPlacementSeconds = 240,
	PerStovePlacementSeconds = 60,
	MaxPlacementsPerStove = 4,
	AnchorReachedRadius = 4,
	StandRadii = { 3.0, 3.5, 4.0, 4.5 },
	StandAngleStep = 10,
	StandBodySize = Vector3.new(3, 4.8, 3),
	StandBodyCenterOffset = 2.5,
	RootHeightAboveFloor = 2.6,
	PromptReachMargin = 0.25,
	FarmPromptReachMargin = 0.20,
	TightPromptMinMargin = 0.5,
	FarmPromptMinMargin = 0.12,
	LongPromptMinMargin = 0.1,
	DirectApproachSeconds = 4.5,
	ApproachSettleSeconds = 2.2,
	TightPathFinalSlack = 1.8,
	LongPathFinalSlack = 3.5,
	StandFloorEdgePad = 1.25,
	MaxDeliveryPlanSeconds = 25,
	WallPhaseBoxEnabled = false, -- Wallphase removed
	WallPhaseSpeed = 9.0,
	WallPhaseStepSeconds = 0.045,
	WallPhaseStopRadius = 5.0,
	WallPhaseTimeoutSeconds = 30,
	WallPhaseMaxPerSession = 20,
	WallPhaseRestEvery = 10,
	WallPhaseRestSeconds = 25,
	WallPhasePauseMin = 0.01,
	WallPhasePauseMax = 0.05,
	WallPhaseStealthGuard = false, -- Wallphase removed
	WallPhaseWatchRadius = 90,
	OilConfirmTimeout = 3.5,
	IngredientPerPressObserveSeconds = 0.7,
	IngredientConfirmTimeout = 3,
	PlaceConfirmTimeout = 4.0,
	TakeoutConfirmTimeout = 3.5,
	WaitPollSeconds = 0.5,
	GoldenPollSeconds = 0.2,
	FillUrgentLeadSeconds = 25,
	BurnGraceSeconds = 30,
	GoldenMinGreenBlue = 0.30,
	FryTime = 150,
	LargeTimeFactor = 1.5,
	GoldenFrom = 0.8,
	GoldenTo = 1.05,
	BurnAt = 1.25,
	TargetPotatoes = { regular = 2, large = 4 },
	AutoRepeat = true,
	FarmPollSeconds = 3,
	FarmWaterBelow = 85,
	FarmWaterCooldownSeconds = 10,
	FarmAutoRepeat = true,
	RequireGuardFilter = true,
	AtmSwipeCooldownSeconds = 420,
	AtmIdlePollSeconds = 2,
	BankLootSettleSeconds = 1.5,
	BankRobberyWaitSeconds = 70,
	KickdoorCollectWaitSeconds = 8,
	KickdoorLoopSeconds = 5,
	AutoEatPollSeconds = 0.75,
	CocoaPlantsPerRound = 2,
	CookTripSize = 28,
	StopAfterSelling = false,
}

-- ui
local function executorGlobal(name)
	local ok, env = pcall(function()
		if type(getgenv) == "function" then return getgenv() end
	end)
	if ok and type(env) == "table" and env[name] ~= nil then
		return env[name]
	end
	if type(__ENV) == "table" and __ENV[name] ~= nil then
		return __ENV[name]
	end
	local okf, envf = pcall(getfenv, 1)
	if okf and type(envf) == "table" and envf[name] ~= nil then
		return envf[name]
	end
	local okg, v = pcall(function() return _G[name] end)
	if okg then return v end
	return nil
end

local MiorUI = (function()
	-- Pixel-matched LTK Hub / xsx v2 UI library + MiorUI adapter (Purple Accent Edition).
	-- Exact reference screenshot layout (588x400, neutral dark charcoal, zero extra chrome):
	--   Outer border: 1px RGB(60,60,60) | Top accent: 1px bright purple RGB(168,85,247)
	--   Window bg: vertical gradient RGB(34,34,34) -> RGB(28,28,28)
	--   Title bar: 35px tall (y=2..36), Code 14px, bright readable text with purple Hub
	--   TabRail: 152px wide at (7,36), 1px RGB(50,50,50) border, centered 22px tabs (active purple)
	--   ContentPane: at (168,36), 9px gap, 1px RGB(50,50,50) border, 2px purple scrollbar
	--   Buttons: 24px tall, 1px RGB(50,50,50) border, 34->27 vertical gradient
	--   Checkboxes: 18x18 box, 1px RGB(50,50,50) border, 12x12 purple fill
	-- Zero HttpGet, zero CoreGui parenting, zero InputObject.Target access.
	local UIS = game:GetService("UserInputService")
	local TextService = game:GetService("TextService")
	local RunService = game:GetService("RunService")
	local track = rawget(__ENV, "__m_track") or function(c) return c end
	local function bindButtonClick(button, fn)
		local lastFire = 0
		local function fire()
			local now = os.clock()
			if now - lastFire < 0.2 then return end
			lastFire = now
			fn()
		end
		button.MouseButton1Click:Connect(fire)
		pcall(function() button.Activated:Connect(fire) end)
	end

	pcall(function()
		for _, host in ipairs(uiHostCandidates()) do
			local old = host:FindFirstChild(CONFIG.UiRootName)
			if old then old:Destroy() end
		end
	end)

	-- Exact screenshot charcoal surfaces + bright purple accent & readable high-contrast text
	local X = {
		Edge = Color3.fromRGB(60, 60, 60),
		InnerBorder = Color3.fromRGB(50, 50, 50),
		Divider = Color3.fromRGB(66, 60, 78),
		GradTop = Color3.fromRGB(34, 34, 34),
		GradBot = Color3.fromRGB(28, 28, 28),
		PanelTop = Color3.fromRGB(30, 30, 30),
		PanelBot = Color3.fromRGB(26, 26, 26),
		CtrlTop = Color3.fromRGB(34, 34, 34),
		CtrlBot = Color3.fromRGB(27, 27, 27),
		CtrlHoverTop = Color3.fromRGB(43, 39, 50),
		CtrlHoverBot = Color3.fromRGB(34, 31, 40),
		CtrlPressTop = Color3.fromRGB(52, 45, 64),
		CtrlPressBot = Color3.fromRGB(40, 35, 49),
		TopAccent = Color3.fromRGB(168, 85, 247),
		Accent = Color3.fromRGB(192, 132, 252),
		AccentFill = Color3.fromRGB(168, 85, 247),
		Scrollbar = Color3.fromRGB(168, 85, 247),
		Text = Color3.fromRGB(234, 234, 240),
		TabInactive = Color3.fromRGB(214, 214, 222),
		SectionText = Color3.fromRGB(204, 153, 255),
		TextBright = Color3.fromRGB(250, 248, 255),
		Muted = Color3.fromRGB(196, 178, 232),
		Green = Color3.fromRGB(52, 240, 140),
		Amber = Color3.fromRGB(255, 200, 82),
		Red = Color3.fromRGB(255, 96, 118),
		Purple = Color3.fromRGB(204, 153, 255),
	}

	local PAL = {
		Bg = X.GradBot,
		Sidebar = X.PanelTop,
		Card = X.PanelTop,
		CardAlt = X.CtrlTop,
		Border = X.Edge,
		Text = X.Text,
		Muted = X.Muted,
		Accent = X.Accent,
		Green = X.Green,
		Amber = X.Amber,
		Red = X.Red,
		Purple = X.Purple,
	}

	local function safeCall(tag, fn, ...)
		if type(fn) ~= "function" then return end
		local ok, err = xpcall(fn, function(e) return tostring(e) end, ...)
		if not ok then
			mlog("UI_ERR(" .. tostring(tag) .. "): " .. tostring(err))
		end
	end

	local function escRich(text)
		local s = tostring(text or "")
		s = string.gsub(s, "&", "&amp;")
		s = string.gsub(s, "<", "&lt;")
		s = string.gsub(s, ">", "&gt;")
		return s
	end

	local function colToHex(col)
		if typeof(col) ~= "Color3" then return "#eaeaf0" end
		return string.format(
			"#%02x%02x%02x",
			math.clamp(math.floor(col.R * 255 + 0.5), 0, 255),
			math.clamp(math.floor(col.G * 255 + 0.5), 0, 255),
			math.clamp(math.floor(col.B * 255 + 0.5), 0, 255)
		)
	end

	local function fmtRich(text, col)
		local clean = escRich(text)
		if typeof(col) == "Color3" then
			return '<font color="' .. colToHex(col) .. '">' .. clean .. "</font>"
		end
		return clean
	end

	local function fmtBadge(label, val, col)
		return '<font color="#c896ff">' .. escRich(label) .. ': </font>' .. fmtRich(val, col or X.TextBright)
	end

	local function corner(p, r)
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, r or 1)
		c.Parent = p
		return c
	end

	local function stroke(p, col, thick, trans)
		local s = Instance.new("UIStroke")
		s.Color = col or X.InnerBorder
		s.Thickness = thick or 1
		s.Transparency = trans or 0
		s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		s.Parent = p
		return s
	end

	local function addGrad(p, topCol, botCol)
		local g = Instance.new("UIGradient")
		g.Color = ColorSequence.new(topCol or X.GradTop, botCol or X.GradBot)
		g.Rotation = 90
		g.Parent = p
		return g
	end

	local function stripTags(s)
		return (string.gsub(tostring(s or ""), "<[^>]+>", ""))
	end

	local function measureText(text, size, font)
		local plain = stripTags(text)
		local ok, v = pcall(function()
			return TextService:GetTextSize(plain, size or 13, font or Enum.Font.Code, Vector2.new(2000, 100))
		end)
		if ok and typeof(v) == "Vector2" and v.X > 0 then return v.X end
		return #plain * (size or 13) * 0.58
	end

	-- Single protected ScreenGui under resolveUiHost() (gethui -> PlayerGui fallback)
	local rootGui = Instance.new("ScreenGui")
	rootGui.Name = CONFIG.UiRootName
	rootGui.ResetOnSpawn = false
	rootGui.IgnoreGuiInset = false
	rootGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	rootGui.DisplayOrder = 25
	pcall(function() rootGui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets end)
	rootGui.Parent = UiParent
	CoreGuiRoot = rootGui

	-- =========================================================== Pixel-Matched LTK / xsx v2 Engine
	local library = {
		version = "2.1.0",
		title = "Sensational",
		fps = 60,
		rank = "developer",
	}

	do
		local fpsSamples, fpsAccum = 0, 0
		track(RunService.RenderStepped:Connect(function(dt)
			if dt and dt > 0 then
				fpsAccum += dt
				fpsSamples += 1
				if fpsAccum >= 0.5 then
					library.fps = math.floor(fpsSamples / fpsAccum + 0.5)
					fpsSamples = 0
					fpsAccum = 0
				end
			end
		end))
	end

	function library:GetUsername() return tostring(LocalPlayer and LocalPlayer.Name or "Player") end
	function library:GetUserId() return LocalPlayer and LocalPlayer.UserId or 0 end
	function library:GetPlaceId() return game.PlaceId end
	function library:GetJobId() return game.JobId end
	function library:CheckIfLoaded() return game:IsLoaded() end

	-- Bottom-right notification stack matching exact charcoal + 1px purple accent style
	local notifHolder = Instance.new("Frame")
	notifHolder.Name = "NotifHolder"
	notifHolder.BackgroundTransparency = 1
	notifHolder.BorderSizePixel = 0
	notifHolder.AnchorPoint = Vector2.new(1, 1)
	notifHolder.Position = UDim2.new(1, -10, 1, -10)
	notifHolder.Size = UDim2.fromOffset(320, 360)
	notifHolder.ZIndex = 60
	notifHolder.Parent = rootGui
	local notifLayout = Instance.new("UIListLayout")
	notifLayout.FillDirection = Enum.FillDirection.Vertical
	notifLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	notifLayout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	notifLayout.SortOrder = Enum.SortOrder.LayoutOrder
	notifLayout.Padding = UDim.new(0, 6)
	notifLayout.Parent = notifHolder

	function library:InitNotifications()
		local nApi = {}
		function nApi:Notify(text, duration, kind)
			local accent = X.TopAccent
			if kind == "success" then accent = X.Green
			elseif kind == "alert" then accent = X.Amber
			elseif kind == "error" then accent = X.Red end
			local dur = tonumber(duration) or 3.5

			local edge = Instance.new("Frame")
			edge.BackgroundColor3 = X.Edge
			edge.BorderSizePixel = 0
			edge.Size = UDim2.fromOffset(math.clamp(math.ceil(measureText(text, 13, Enum.Font.Code)) + 24, 140, 316), 28)
			edge.ZIndex = 61
			edge.Parent = notifHolder
			corner(edge, 1)

			local bg = Instance.new("Frame")
			bg.BackgroundColor3 = Color3.new(1, 1, 1)
			bg.BorderSizePixel = 0
			bg.AnchorPoint = Vector2.new(0.5, 0.5)
			bg.Position = UDim2.fromScale(0.5, 0.5)
			bg.Size = UDim2.new(1, -2, 1, -2)
			bg.ZIndex = 62
			bg.Parent = edge
			corner(bg, 1)
			addGrad(bg, X.GradTop, X.GradBot)

			local bar = Instance.new("Frame")
			bar.BackgroundColor3 = accent
			bar.BorderSizePixel = 0
			bar.Size = UDim2.new(1, 0, 0, 1)
			bar.ZIndex = 64
			bar.Parent = bg

			local lbl = Instance.new("TextLabel")
			lbl.BackgroundTransparency = 1
			lbl.Position = UDim2.fromOffset(8, 1)
			lbl.Size = UDim2.new(1, -16, 1, -1)
			lbl.Font = Enum.Font.Code
			lbl.TextSize = 13
			lbl.TextColor3 = X.TextBright
			lbl.TextXAlignment = Enum.TextXAlignment.Left
			lbl.TextTruncate = Enum.TextTruncate.AtEnd
			lbl.RichText = true
			lbl.Text = tostring(text or "")
			lbl.ZIndex = 63
			lbl.Parent = bg

			task.delay(dur, function()
				if edge and edge.Parent then
					pcall(function() edge:Destroy() end)
				end
				if type(kind) == "function" then safeCall("notif_cb", kind) end
			end)
			return {
				Text = function(_, nt)
					lbl.Text = tostring(nt or "")
				end,
			}
		end
		return nApi
	end

	-- Main LTK/xsx v2 Window (exact 588x400 pixel layout from reference screenshots)
	local toggleKey = Enum.KeyCode.RightControl
	local openDropdown = nil

	local function closeDropdown()
		if openDropdown and openDropdown.Parent then
			pcall(function() openDropdown:Destroy() end)
		end
		openDropdown = nil
	end

	function library:Init()
		local cam = workspace.CurrentCamera
		local vp = if cam then cam.ViewportSize else Vector2.new(1280, 720)
		local WIN_W = math.clamp(vp.X - 24, 340, 588)
		local WIN_H = math.clamp(vp.Y - 24, 260, 400)
		local TITLE_H = 35
		local RAIL_W = if WIN_W < 480 then 104 else 152

		local edge = Instance.new("Frame")
		edge.Name = "xsxWindow"
		edge.Active = true
		edge.BackgroundColor3 = X.Edge
		edge.BorderSizePixel = 0
		edge.Size = UDim2.fromOffset(WIN_W, WIN_H)
		edge.AnchorPoint = Vector2.new(0, 0)
		edge.Position = UDim2.fromOffset(math.max(8, math.floor((vp.X - WIN_W) * 0.5)), math.max(8, math.floor((vp.Y - WIN_H) * 0.5)))
		edge.ZIndex = 10
		edge.Parent = rootGui
		corner(edge, 1)

		-- Mobile-only discreet reopen toggle (invisible on PC/desktop so screen matches reference 100%)
		if UIS.TouchEnabled and not UIS.KeyboardEnabled then
			local menuFab = Instance.new("TextButton")
			menuFab.Name = "MenuToggle"
			menuFab.Active = true
			menuFab.AutoButtonColor = false
			menuFab.BackgroundColor3 = Color3.new(1, 1, 1)
			menuFab.BorderSizePixel = 0
			menuFab.Size = UDim2.fromOffset(30, 30)
			menuFab.AnchorPoint = Vector2.new(1, 0)
			menuFab.Position = UDim2.new(1, -10, 0, 56)
			menuFab.Font = Enum.Font.Code
			menuFab.TextSize = 15
			menuFab.TextColor3 = X.Accent
			menuFab.Text = "S"
			menuFab.ZIndex = 30
			menuFab.Parent = rootGui
			corner(menuFab, 2)
			stroke(menuFab, X.InnerBorder, 1, 0)
			addGrad(menuFab, X.CtrlTop, X.CtrlBot)
			menuFab.Activated:Connect(function()
				if edge and edge.Parent then edge.Visible = not edge.Visible end
			end)
		end

		local bg = Instance.new("Frame")
		bg.Name = "Background"
		bg.Active = true
		bg.ClipsDescendants = true
		bg.BackgroundColor3 = Color3.new(1, 1, 1)
		bg.BorderSizePixel = 0
		bg.AnchorPoint = Vector2.new(0.5, 0.5)
		bg.Position = UDim2.fromScale(0.5, 0.5)
		bg.Size = UDim2.new(1, -2, 1, -2)
		bg.ZIndex = 11
		bg.Parent = edge
		corner(bg, 1)
		addGrad(bg, X.GradTop, X.GradBot)

		-- Exact 1 px purple accent line along the top edge (matching reference y=1 line)
		local accentBar = Instance.new("Frame")
		accentBar.Name = "TopAccent"
		accentBar.BackgroundColor3 = X.TopAccent
		accentBar.BorderSizePixel = 0
		accentBar.Position = UDim2.fromOffset(0, 0)
		accentBar.Size = UDim2.new(1, 0, 0, 1)
		accentBar.ZIndex = 15
		accentBar.Parent = bg

		-- Title bar (drag handle, exact 35px height below 1px top line)
		local titleBar = Instance.new("Frame")
		titleBar.Name = "TitleBar"
		titleBar.Active = true
		titleBar.BackgroundTransparency = 1
		titleBar.Position = UDim2.fromOffset(0, 1)
		titleBar.Size = UDim2.new(1, 0, 0, TITLE_H)
		titleBar.ZIndex = 13
		titleBar.Parent = bg

		local titleLbl = Instance.new("TextLabel")
		titleLbl.BackgroundTransparency = 1
		titleLbl.Position = UDim2.fromOffset(9, 0)
		titleLbl.Size = UDim2.new(1, -18, 1, 0)
		titleLbl.Font = Enum.Font.Code
		titleLbl.TextSize = 14
		titleLbl.TextColor3 = X.TextBright
		titleLbl.TextXAlignment = Enum.TextXAlignment.Left
		titleLbl.TextYAlignment = Enum.TextYAlignment.Center
		titleLbl.RichText = true
		titleLbl.Text = tostring(library.title or "Sensational")
		titleLbl.ZIndex = 14
		titleLbl.Parent = titleBar

		-- Safe dragging (zero InputObject.Target access, zero leaked globals)
		local dragging = false
		local dragTouch = nil
		local dragStart = nil
		local dragOrigin = nil
		titleBar.InputBegan:Connect(function(inp)
			if inp.UserInputType ~= Enum.UserInputType.MouseButton1 and inp.UserInputType ~= Enum.UserInputType.Touch then return end
			closeDropdown()
			dragging = true
			dragTouch = if inp.UserInputType == Enum.UserInputType.Touch then inp else nil
			dragStart = inp.Position
			dragOrigin = edge.Position
		end)
		track(UIS.InputChanged:Connect(function(inp)
			if not dragging then return end
			local mine = if dragTouch
				then inp == dragTouch and inp.UserInputType == Enum.UserInputType.Touch
				else inp.UserInputType == Enum.UserInputType.MouseMovement
			if not mine then return end
			local d = inp.Position - dragStart
			edge.Position = UDim2.fromOffset(math.floor(dragOrigin.X.Offset + d.X), math.floor(dragOrigin.Y.Offset + d.Y))
		end))
		track(UIS.InputEnded:Connect(function(inp)
			if not dragging then return end
			local mine = if dragTouch then inp == dragTouch else inp.UserInputType == Enum.UserInputType.MouseButton1
			if mine then
				dragging = false
				dragTouch = nil
			end
		end))

		-- Keybind visibility toggle (no implicit globals)
		track(UIS.InputBegan:Connect(function(inp, gp)
			if gp then return end
			if toggleKey and inp.KeyCode == toggleKey and edge and edge.Parent then
				closeDropdown()
				edge.Visible = not edge.Visible
			end
		end))

		-- Left bordered tab rail (exact x=7, y=36 inside bg => screen x=8, y=37; 152px wide)
		local railFrame = Instance.new("Frame")
		railFrame.Name = "TabRail"
		railFrame.BackgroundColor3 = Color3.new(1, 1, 1)
		railFrame.BorderSizePixel = 0
		railFrame.Position = UDim2.fromOffset(7, TITLE_H + 1)
		railFrame.Size = UDim2.new(0, RAIL_W, 1, -(TITLE_H + 4))
		railFrame.ZIndex = 12
		railFrame.Parent = bg
		corner(railFrame, 1)
		stroke(railFrame, X.InnerBorder, 1, 0)
		addGrad(railFrame, X.PanelTop, X.PanelBot)

		local railScroll = Instance.new("ScrollingFrame")
		railScroll.Name = "Tabs"
		railScroll.BackgroundTransparency = 1
		railScroll.BorderSizePixel = 0
		railScroll.Size = UDim2.fromScale(1, 1)
		railScroll.CanvasSize = UDim2.fromOffset(0, 0)
		railScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
		railScroll.ScrollBarThickness = 2
		railScroll.ScrollBarImageColor3 = X.Scrollbar
		railScroll.ScrollBarImageTransparency = 0
		railScroll.ScrollingDirection = Enum.ScrollingDirection.Y
		railScroll.ElasticBehavior = Enum.ElasticBehavior.Never
		railScroll.ZIndex = 13
		railScroll.Parent = railFrame
		local railPad = Instance.new("UIPadding")
		railPad.PaddingTop = UDim.new(0, 7)
		railPad.PaddingBottom = UDim.new(0, 7)
		railPad.PaddingLeft = UDim.new(0, 4)
		railPad.PaddingRight = UDim.new(0, 4)
		railPad.Parent = railScroll
		local railLayout = Instance.new("UIListLayout")
		railLayout.FillDirection = Enum.FillDirection.Vertical
		railLayout.SortOrder = Enum.SortOrder.LayoutOrder
		railLayout.Padding = UDim.new(0, 0)
		railLayout.Parent = railScroll

		-- Right bordered content pane (9px gap from rail, 4px right/bottom margin)
		local paneFrame = Instance.new("Frame")
		paneFrame.Name = "ContentPane"
		paneFrame.BackgroundColor3 = Color3.new(1, 1, 1)
		paneFrame.BorderSizePixel = 0
		paneFrame.ClipsDescendants = true
		paneFrame.Position = UDim2.fromOffset(RAIL_W + 16, TITLE_H + 1)
		paneFrame.Size = UDim2.new(1, -(RAIL_W + 21), 1, -(TITLE_H + 4))
		paneFrame.ZIndex = 12
		paneFrame.Parent = bg
		corner(paneFrame, 1)
		stroke(paneFrame, X.InnerBorder, 1, 0)
		addGrad(paneFrame, X.PanelTop, X.PanelBot)

		local tabs = {}
		local activeTab = nil
		-- Mobile compact mode: only the tab rail is visible; tapping a tab expands.
		local compactMode = false
		local function applyCompact(on)
			compactMode = on == true
			paneFrame.Visible = not compactMode
			edge.Size = UDim2.fromOffset(if compactMode then RAIL_W + 18 else WIN_W, WIN_H)
			titleLbl.Text = if compactMode then "Sensational" else tostring(library.title or "Sensational")
		end

		local function selectTab(t, keepCompact)
			closeDropdown()
			if compactMode and not keepCompact then applyCompact(false) end
			activeTab = t
			for _, other in ipairs(tabs) do
				local on = other == t
				other.page.Visible = on
				other.btn.TextColor3 = if on then X.Accent else X.TabInactive
			end
		end

		-- Title bar buttons (touch friendly): compact tabs-only toggle and close.
		local function addTitleButton(txt, rightOffset, cb)
			local b = Instance.new("TextButton")
			b.Active = true
			b.AutoButtonColor = false
			b.BackgroundColor3 = X.CtrlTop
			b.BackgroundTransparency = 0.15
			b.BorderSizePixel = 0
			b.AnchorPoint = Vector2.new(1, 0.5)
			b.Position = UDim2.new(1, rightOffset, 0.5, 0)
			b.Size = UDim2.fromOffset(24, 24)
			b.Font = Enum.Font.Code
			b.TextSize = 15
			b.TextColor3 = X.TextBright
			b.Text = txt
			b.ZIndex = 30
			b.Parent = titleBar
			corner(b, 2)
			b.Activated:Connect(function() pcall(cb) end)
			return b
		end
		local closeBtn = addTitleButton("X", -5, function()
			closeDropdown()
			edge.Visible = false
		end)
		local compactBtn = addTitleButton("-", -32, function()
			applyCompact(not compactMode)
		end)

		local winApi = {}
		function winApi:UpdateKeybind(kc)
			if typeof(kc) == "EnumItem" then toggleKey = kc end
		end
		function winApi:Text(t)
			titleLbl.Text = tostring(t or "")
		end
		function winApi:Remove()
			closeDropdown()
			if edge and edge.Parent then pcall(function() edge:Destroy() end) end
		end

		function winApi:NewTab(tabName)
			local idx = #tabs + 1
			local tBtn = Instance.new("TextButton")
			tBtn.Name = "Tab_" .. tostring(tabName)
			tBtn.Active = true
			tBtn.AutoButtonColor = false
			tBtn.BackgroundTransparency = 1
			tBtn.BorderSizePixel = 0
			tBtn.Size = UDim2.new(1, 0, 0, 22)
			tBtn.Font = Enum.Font.Code
			tBtn.TextSize = 14
			tBtn.TextColor3 = X.TabInactive
			tBtn.TextXAlignment = Enum.TextXAlignment.Center
			tBtn.TextYAlignment = Enum.TextYAlignment.Center
			tBtn.RichText = true
			tBtn.Text = tostring(tabName or "Tab")
			tBtn.LayoutOrder = idx
			tBtn.ZIndex = 14
			tBtn.Parent = railScroll

			local page = Instance.new("ScrollingFrame")
			page.Name = "Page_" .. tostring(tabName)
			page.Visible = false
			page.BackgroundTransparency = 1
			page.BorderSizePixel = 0
			page.Size = UDim2.fromScale(1, 1)
			page.CanvasSize = UDim2.fromOffset(0, 0)
			page.AutomaticCanvasSize = Enum.AutomaticSize.Y
			page.ScrollBarThickness = 2
			page.ScrollBarImageColor3 = X.Scrollbar
			page.ScrollBarImageTransparency = 0
			page.ScrollingDirection = Enum.ScrollingDirection.Y
			page.ElasticBehavior = Enum.ElasticBehavior.Never
			page.ZIndex = 13
			page.Parent = paneFrame

			local pPad = Instance.new("UIPadding")
			pPad.PaddingTop = UDim.new(0, 8)
			pPad.PaddingBottom = UDim.new(0, 10)
			pPad.PaddingLeft = UDim.new(0, 9)
			pPad.PaddingRight = UDim.new(0, 11)
			pPad.Parent = page
			local pLayout = Instance.new("UIListLayout")
			pLayout.FillDirection = Enum.FillDirection.Vertical
			pLayout.SortOrder = Enum.SortOrder.LayoutOrder
			pLayout.Padding = UDim.new(0, 7)
			pLayout.Parent = page

			local rec = { btn = tBtn, page = page }
			tabs[idx] = rec
			bindButtonClick(tBtn, function() selectTab(rec) end)
			tBtn.MouseEnter:Connect(function()
				if activeTab ~= rec then tBtn.TextColor3 = X.TextBright end
			end)
			tBtn.MouseLeave:Connect(function()
				if activeTab ~= rec then tBtn.TextColor3 = X.TabInactive end
			end)
			if idx == 1 then selectTab(rec, true) end

			local seq = 0
			local function nextOrder()
				seq += 1
				return seq
			end

			local tabApi = {}
			function tabApi:Open() selectTab(rec) end
			function tabApi:Hide() tBtn.Visible = false end
			function tabApi:Show() tBtn.Visible = true end
			function tabApi:Text(t) tBtn.Text = tostring(t or "") end
			function tabApi:Remove()
				pcall(function() tBtn:Destroy() end)
				pcall(function() page:Destroy() end)
			end

			-- Section header written in bright purple with 1px trailing horizontal divider
			function tabApi:NewSection(secTitle)
				local row = Instance.new("Frame")
				row.BackgroundTransparency = 1
				row.Size = UDim2.new(1, 0, 0, 18)
				row.LayoutOrder = nextOrder()
				row.ZIndex = 14
				row.Parent = page

				local lbl = Instance.new("TextLabel")
				lbl.BackgroundTransparency = 1
				lbl.Position = UDim2.fromOffset(0, 0)
				lbl.Font = Enum.Font.Code
				lbl.TextSize = 13
				lbl.TextColor3 = X.SectionText
				lbl.TextXAlignment = Enum.TextXAlignment.Left
				lbl.TextYAlignment = Enum.TextYAlignment.Center
				lbl.RichText = true
				lbl.Text = tostring(secTitle or "")
				lbl.ZIndex = 15
				lbl.Parent = row

				local line = Instance.new("Frame")
				line.BackgroundColor3 = X.Divider
				line.BorderSizePixel = 0
				line.AnchorPoint = Vector2.new(0, 0.5)
				line.ZIndex = 14
				line.Parent = row

				local function layoutSec()
					local tw = math.ceil(measureText(lbl.Text, 13, Enum.Font.Code))
					lbl.Size = UDim2.fromOffset(tw + 2, 18)
					line.Position = UDim2.new(0, tw + 7, 0.5, 0)
					line.Size = UDim2.new(1, -(tw + 7), 0, 1)
				end
				layoutSec()

				return {
					Text = function(_, nt) lbl.Text = tostring(nt or ""); layoutSec() end,
					Hide = function() row.Visible = false end,
					Show = function() row.Visible = true end,
					Remove = function() pcall(function() row:Destroy() end) end,
				}
			end

			-- Clean high-contrast RichText label (matches screenshot layout directly, zero dark text)
			function tabApi:NewLabel(text, align)
				local lbl = Instance.new("TextLabel")
				lbl.BackgroundTransparency = 1
				lbl.Size = UDim2.new(1, 0, 0, 0)
				lbl.AutomaticSize = Enum.AutomaticSize.Y
				lbl.Font = Enum.Font.Code
				lbl.TextSize = 13
				lbl.TextColor3 = X.Text
				lbl.TextWrapped = true
				lbl.RichText = true
				lbl.TextYAlignment = Enum.TextYAlignment.Top
				lbl.TextXAlignment = if align == "center"
					then Enum.TextXAlignment.Center
					elseif align == "right" then Enum.TextXAlignment.Right
					else Enum.TextXAlignment.Left
				lbl.Text = tostring(text or "")
				lbl.LayoutOrder = nextOrder()
				lbl.ZIndex = 14
				lbl.Parent = page
				return {
					Text = function(_, nt) lbl.Text = tostring(nt or "") end,
					Hide = function() lbl.Visible = false end,
					Show = function() lbl.Visible = true end,
					Remove = function() pcall(function() lbl:Destroy() end) end,
				}
			end

			-- Exact 18x18 bordered square checkbox toggle (from reference screenshots) with purple active fill
			function tabApi:NewToggle(text, defaultVal, cb)
				local val = defaultVal == true
				local fn = cb
				local row = Instance.new("TextButton")
				row.Active = true
				row.AutoButtonColor = false
				row.BackgroundTransparency = 1
				row.BorderSizePixel = 0
				row.Size = UDim2.new(1, 0, 0, 20)
				row.Text = ""
				row.LayoutOrder = nextOrder()
				row.ZIndex = 14
				row.Parent = page

				local box = Instance.new("Frame")
				box.AnchorPoint = Vector2.new(0, 0.5)
				box.Position = UDim2.new(0, 0, 0.5, 0)
				box.Size = UDim2.fromOffset(18, 18)
				box.BackgroundColor3 = Color3.new(1, 1, 1)
				box.BorderSizePixel = 0
				box.ZIndex = 15
				box.Parent = row
				corner(box, 2)
				local boxStroke = stroke(box, X.InnerBorder, 1, 0)
				addGrad(box, X.CtrlTop, X.CtrlBot)

				local fill = Instance.new("Frame")
				fill.AnchorPoint = Vector2.new(0.5, 0.5)
				fill.Position = UDim2.fromScale(0.5, 0.5)
				fill.Size = UDim2.fromOffset(12, 12)
				fill.BackgroundColor3 = X.AccentFill
				fill.BorderSizePixel = 0
				fill.Visible = val
				fill.ZIndex = 16
				fill.Parent = box
				corner(fill, 1)

				local lbl = Instance.new("TextLabel")
				lbl.BackgroundTransparency = 1
				lbl.Position = UDim2.fromOffset(26, 0)
				lbl.Size = UDim2.new(1, -28, 1, 0)
				lbl.Font = Enum.Font.Code
				lbl.TextSize = 14
				lbl.TextColor3 = X.Text
				lbl.TextXAlignment = Enum.TextXAlignment.Left
				lbl.TextYAlignment = Enum.TextYAlignment.Center
				lbl.TextTruncate = Enum.TextTruncate.AtEnd
				lbl.RichText = true
				lbl.Text = tostring(text or "")
				lbl.ZIndex = 15
				lbl.Parent = row

				local function render()
					fill.Visible = val
					boxStroke.Color = if val then X.Accent else X.InnerBorder
					lbl.TextColor3 = if val then X.Purple else X.Text
				end
				render()

				row.MouseEnter:Connect(function()
					lbl.TextColor3 = if val then X.Purple else X.TextBright
					if not val then boxStroke.Color = X.Accent end
				end)
				row.MouseLeave:Connect(function()
					lbl.TextColor3 = if val then X.Purple else X.Text
					boxStroke.Color = if val then X.Accent else X.InnerBorder
				end)
				bindButtonClick(row, function()
					val = not val
					render()
					if type(fn) == "function" then safeCall("xsx_tgl:" .. tostring(text), fn, val) end
				end)

				local tApi = {}
				function tApi:Set(nv)
					val = nv == true
					render()
					if type(fn) == "function" then safeCall("xsx_tgl_set:" .. tostring(text), fn, val) end
				end
				function tApi:SetSilent(nv)
					val = nv == true
					render()
				end
				function tApi:Change() tApi:Set(not val) end
				function tApi:Text(nt) lbl.Text = tostring(nt or "") end
				function tApi:SetFunction(nf) fn = nf end
				function tApi:Hide() row.Visible = false end
				function tApi:Show() row.Visible = true end
				function tApi:Remove() pcall(function() row:Destroy() end) end
				return tApi
			end

			-- Full-width 24px bordered button with subtle 34->27 vertical gradient + AddButton
			function tabApi:NewButton(text, cb)
				local holder = Instance.new("Frame")
				holder.BackgroundTransparency = 1
				holder.Size = UDim2.new(1, 0, 0, 24)
				holder.LayoutOrder = nextOrder()
				holder.ZIndex = 14
				holder.Parent = page

				local btns = {}
				local function reflowButtons()
					local n = #btns
					if n == 0 then return end
					local gap = 6
					for i, recB in ipairs(btns) do
						local wScale = 1 / n
						local leftGap = if i == 1 then 0 else math.floor(gap / 2)
						local rightGap = if i == n then 0 else math.ceil(gap / 2)
						recB.btn.Position = UDim2.new((i - 1) * wScale, leftGap, 0, 0)
						recB.btn.Size = UDim2.new(wScale, -(leftGap + rightGap), 1, 0)
					end
				end

				local function makeBtn(bText, bCb)
					local b = Instance.new("TextButton")
					b.Active = true
					b.AutoButtonColor = false
					b.BackgroundColor3 = Color3.new(1, 1, 1)
					b.BorderSizePixel = 0
					b.Font = Enum.Font.Code
					b.TextSize = 14
					b.TextColor3 = Color3.fromRGB(255, 255, 255)
					b.TextTruncate = Enum.TextTruncate.AtEnd
					b.RichText = true
					b.Text = tostring(bText or "")
					b.ZIndex = 15
					b.Parent = holder
					corner(b, 2)
					local st = stroke(b, X.InnerBorder, 1, 0)
					local gr = addGrad(b, X.CtrlTop, X.CtrlBot)
					b.MouseEnter:Connect(function()
						gr.Color = ColorSequence.new(X.CtrlHoverTop, X.CtrlHoverBot)
						st.Color = X.Accent
						b.TextColor3 = X.Purple
					end)
					b.MouseLeave:Connect(function()
						gr.Color = ColorSequence.new(X.CtrlTop, X.CtrlBot)
						st.Color = X.InnerBorder
						b.TextColor3 = Color3.fromRGB(255, 255, 255)
					end)
					b.MouseButton1Down:Connect(function()
						gr.Color = ColorSequence.new(X.CtrlPressTop, X.CtrlPressBot)
					end)
					b.MouseButton1Up:Connect(function()
						gr.Color = ColorSequence.new(X.CtrlHoverTop, X.CtrlHoverBot)
					end)
					bindButtonClick(b, function()
						if type(bCb) == "function" then safeCall("xsx_btn:" .. tostring(bText), bCb) end
					end)
					local r = { btn = b, cb = bCb }
					btns[#btns + 1] = r
					reflowButtons()
					return r
				end

				local firstRec = makeBtn(text, cb)
				local bApi = {}
				function bApi:AddButton(subText, subCb)
					if #btns >= 4 then return bApi end
					makeBtn(subText, subCb)
					return bApi
				end
				function bApi:Text(nt) firstRec.btn.Text = tostring(nt or "") end
				function bApi:Fire()
					if type(firstRec.cb) == "function" then safeCall("xsx_btn_fire", firstRec.cb) end
				end
				function bApi:Hide() holder.Visible = false end
				function bApi:Show() holder.Visible = true end
				function bApi:Remove() pcall(function() holder:Destroy() end) end
				return bApi
			end

			-- Keybind row
			function tabApi:NewKeybind(text, defaultKey, cb)
				local curKey = defaultKey or Enum.KeyCode.RightControl
				local listening = false
				local fn = cb
				local row = Instance.new("Frame")
				row.BackgroundTransparency = 1
				row.Size = UDim2.new(1, 0, 0, 24)
				row.LayoutOrder = nextOrder()
				row.ZIndex = 14
				row.Parent = page

				local lbl = Instance.new("TextLabel")
				lbl.BackgroundTransparency = 1
				lbl.Size = UDim2.new(1, -110, 1, 0)
				lbl.Font = Enum.Font.Code
				lbl.TextSize = 14
				lbl.TextColor3 = X.Text
				lbl.TextXAlignment = Enum.TextXAlignment.Left
				lbl.RichText = true
				lbl.Text = tostring(text or "")
				lbl.ZIndex = 15
				lbl.Parent = row

				local kBtn = Instance.new("TextButton")
				kBtn.Active = true
				kBtn.AutoButtonColor = false
				kBtn.AnchorPoint = Vector2.new(1, 0.5)
				kBtn.Position = UDim2.new(1, 0, 0.5, 0)
				kBtn.BackgroundColor3 = Color3.new(1, 1, 1)
				kBtn.BorderSizePixel = 0
				kBtn.Font = Enum.Font.Code
				kBtn.TextSize = 13
				kBtn.TextColor3 = X.Purple
				kBtn.ZIndex = 15
				kBtn.Parent = row
				corner(kBtn, 2)
				local kStroke = stroke(kBtn, X.InnerBorder, 1, 0)
				addGrad(kBtn, X.CtrlTop, X.CtrlBot)

				local function paintKey()
					local txt = if listening then "..." else tostring(curKey.Name)
					kBtn.Text = txt
					local w = math.clamp(math.ceil(measureText(txt, 13, Enum.Font.Code)) + 16, 48, 126)
					kBtn.Size = UDim2.fromOffset(w, 22)
					kStroke.Color = if listening then X.Accent else X.InnerBorder
				end
				paintKey()

				bindButtonClick(kBtn, function()
					listening = not listening
					paintKey()
				end)
				track(UIS.InputBegan:Connect(function(inp, gp)
					if not listening then return end
					if inp.UserInputType == Enum.UserInputType.Keyboard and inp.KeyCode ~= Enum.KeyCode.Unknown then
						listening = false
						curKey = inp.KeyCode
						paintKey()
						if type(fn) == "function" then safeCall("xsx_kb", fn, curKey.Name) end
					end
				end))

				return {
					SetKey = function(_, kc) if typeof(kc) == "EnumItem" then curKey = kc; paintKey() end end,
					Text = function(_, nt) lbl.Text = tostring(nt or "") end,
					SetFunction = function(_, nf) fn = nf end,
					Hide = function() row.Visible = false end,
					Show = function() row.Visible = true end,
					Remove = function() pcall(function() row:Destroy() end) end,
				}
			end

			-- Textbox ("small" = inline right bordered box)
			function tabApi:NewTextbox(text, placeholder, defaultVal, mode, sizeMode, autoScale, clearOnFocus, cb)
				local fn = cb
				local isSmall = sizeMode == "small"
				local rowH = if isSmall then 24 elseif sizeMode == "large" then 84 else 46
				local row = Instance.new("Frame")
				row.BackgroundTransparency = 1
				row.Size = UDim2.new(1, 0, 0, rowH)
				row.LayoutOrder = nextOrder()
				row.ZIndex = 14
				row.Parent = page

				local lbl = Instance.new("TextLabel")
				lbl.BackgroundTransparency = 1
				lbl.Position = UDim2.fromOffset(0, 0)
				lbl.Size = if isSmall then UDim2.new(1, -96, 1, 0) else UDim2.new(1, 0, 0, 18)
				lbl.Font = Enum.Font.Code
				lbl.TextSize = 14
				lbl.TextColor3 = X.Text
				lbl.TextXAlignment = Enum.TextXAlignment.Left
				lbl.TextTruncate = Enum.TextTruncate.AtEnd
				lbl.RichText = true
				lbl.Text = tostring(text or "")
				lbl.ZIndex = 15
				lbl.Parent = row

				local box = Instance.new("TextBox")
				box.Active = true
				box.BackgroundColor3 = Color3.new(1, 1, 1)
				box.BorderSizePixel = 0
				box.ClearTextOnFocus = clearOnFocus == true
				box.Font = Enum.Font.Code
				box.TextSize = 13
				box.TextColor3 = Color3.fromRGB(255, 255, 255)
				box.PlaceholderColor3 = X.Muted
				box.PlaceholderText = tostring(placeholder or "")
				box.Text = tostring(defaultVal or "")
				box.ZIndex = 15
				box.Parent = row
				corner(box, 2)
				local bStroke = stroke(box, X.InnerBorder, 1, 0)
				addGrad(box, X.CtrlTop, X.CtrlBot)

				local function sizeBox()
					if isSmall then
						box.AnchorPoint = Vector2.new(1, 0.5)
						box.Position = UDim2.new(1, 0, 0.5, 0)
						box.TextXAlignment = Enum.TextXAlignment.Center
						local w = math.clamp(math.ceil(measureText(box.Text ~= "" and box.Text or box.PlaceholderText, 13, Enum.Font.Code)) + 18, 48, 114)
						box.Size = UDim2.fromOffset(w, 22)
					else
						box.AnchorPoint = Vector2.new(0, 0)
						box.Position = UDim2.fromOffset(0, 20)
						box.Size = UDim2.new(1, 0, 1, -22)
						box.TextXAlignment = Enum.TextXAlignment.Left
						box.TextYAlignment = if sizeMode == "large" then Enum.TextYAlignment.Top else Enum.TextYAlignment.Center
					end
				end
				sizeBox()

				box.Focused:Connect(function() bStroke.Color = X.Accent end)
				box.FocusLost:Connect(function()
					bStroke.Color = X.InnerBorder
					sizeBox()
					if type(fn) == "function" then safeCall("xsx_tb:" .. tostring(text), fn, box.Text) end
				end)

				return {
					Input = function(_, v) box.Text = tostring(v or ""); sizeBox() end,
					Place = function(_, v) box.PlaceholderText = tostring(v or "") end,
					Text = function(_, v) lbl.Text = tostring(v or "") end,
					Fire = function() if type(fn) == "function" then safeCall("xsx_tb_fire", fn, box.Text) end end,
					SetFunction = function(_, nf) fn = nf end,
					Hide = function() row.Visible = false end,
					Show = function() row.Visible = true end,
					Remove = function() pcall(function() row:Destroy() end) end,
				}
			end

			-- Selector / dropdown matching reference style
			function tabApi:NewSelector(text, defaultVal, options, cb)
				local list = if type(options) == "table" and #options > 0 then table.clone(options) else { tostring(defaultVal or "Off") }
				local cur = tostring(defaultVal or list[1])
				local fn = cb

				local row = Instance.new("Frame")
				row.BackgroundTransparency = 1
				row.Size = UDim2.new(1, 0, 0, 24)
				row.LayoutOrder = nextOrder()
				row.ZIndex = 14
				row.Parent = page

				local lbl = Instance.new("TextLabel")
				lbl.BackgroundTransparency = 1
				lbl.Size = UDim2.new(1, -142, 1, 0)
				lbl.Font = Enum.Font.Code
				lbl.TextSize = 14
				lbl.TextColor3 = X.Text
				lbl.TextXAlignment = Enum.TextXAlignment.Left
				lbl.TextTruncate = Enum.TextTruncate.AtEnd
				lbl.RichText = true
				lbl.Text = tostring(text or "")
				lbl.ZIndex = 15
				lbl.Parent = row

				local selBtn = Instance.new("TextButton")
				selBtn.Active = true
				selBtn.AutoButtonColor = false
				selBtn.AnchorPoint = Vector2.new(1, 0.5)
				selBtn.Position = UDim2.new(1, 0, 0.5, 0)
				selBtn.Size = UDim2.fromOffset(134, 22)
				selBtn.BackgroundColor3 = Color3.new(1, 1, 1)
				selBtn.BorderSizePixel = 0
				selBtn.Font = Enum.Font.Code
				selBtn.TextSize = 13
				selBtn.TextColor3 = X.Purple
				selBtn.TextTruncate = Enum.TextTruncate.AtEnd
				selBtn.Text = cur .. " v"
				selBtn.ZIndex = 15
				selBtn.Parent = row
				corner(selBtn, 2)
				local sStroke = stroke(selBtn, X.InnerBorder, 1, 0)
				local sGrad = addGrad(selBtn, X.CtrlTop, X.CtrlBot)

				local function pick(opt)
					cur = tostring(opt)
					selBtn.Text = cur .. " v"
					closeDropdown()
					if type(fn) == "function" then safeCall("xsx_sel:" .. tostring(text), fn, cur) end
				end

				selBtn.MouseEnter:Connect(function()
					sGrad.Color = ColorSequence.new(X.CtrlHoverTop, X.CtrlHoverBot)
					sStroke.Color = X.Accent
				end)
				selBtn.MouseLeave:Connect(function()
					sGrad.Color = ColorSequence.new(X.CtrlTop, X.CtrlBot)
					sStroke.Color = X.InnerBorder
				end)
				bindButtonClick(selBtn, function()
					if openDropdown and openDropdown:GetAttribute("_owner") == tostring(selBtn) then
						closeDropdown()
						return
					end
					closeDropdown()
					local menu = Instance.new("Frame")
					menu.Name = "SelectorMenu"
					menu:SetAttribute("_owner", tostring(selBtn))
					menu.BackgroundColor3 = X.GradTop
					menu.BorderSizePixel = 0
					local ap, as = selBtn.AbsolutePosition, selBtn.AbsoluteSize
					menu.Position = UDim2.fromOffset(ap.X, ap.Y + as.Y + 2)
					menu.Size = UDim2.fromOffset(as.X, #list * 22 + 4)
					menu.ZIndex = 80
					menu.Parent = rootGui
					corner(menu, 1)
					stroke(menu, X.InnerBorder, 1, 0)
					local ml = Instance.new("UIListLayout")
					ml.FillDirection = Enum.FillDirection.Vertical
					ml.SortOrder = Enum.SortOrder.LayoutOrder
					ml.Padding = UDim.new(0, 1)
					ml.Parent = menu
					local mp = Instance.new("UIPadding")
					mp.PaddingTop = UDim.new(0, 2)
					mp.PaddingBottom = UDim.new(0, 2)
					mp.PaddingLeft = UDim.new(0, 2)
					mp.PaddingRight = UDim.new(0, 2)
					mp.Parent = menu
					for i, opt in ipairs(list) do
						local ob = Instance.new("TextButton")
						ob.Active = true
						ob.AutoButtonColor = false
						ob.BackgroundColor3 = X.CtrlHoverTop
						ob.BackgroundTransparency = if tostring(opt) == cur then 0 else 1
						ob.BorderSizePixel = 0
						ob.Size = UDim2.new(1, 0, 0, 20)
						ob.Font = Enum.Font.Code
						ob.TextSize = 13
						ob.TextColor3 = if tostring(opt) == cur then X.Accent else X.Text
						ob.Text = tostring(opt)
						ob.LayoutOrder = i
						ob.ZIndex = 81
						ob.Parent = menu
						ob.MouseEnter:Connect(function() ob.BackgroundTransparency = 0 end)
						ob.MouseLeave:Connect(function() ob.BackgroundTransparency = if tostring(opt) == cur then 0 else 1 end)
						bindButtonClick(ob, function() pick(opt) end)
					end
					openDropdown = menu
				end)

				local sApi = {}
				function sApi:Set(v)
					cur = tostring(v or cur)
					selBtn.Text = cur .. " v"
				end
				function sApi:AddOption(opt) list[#list + 1] = opt; return sApi end
				function sApi:Text(v) lbl.Text = tostring(v or "") end
				function sApi:SetFunction(nf) fn = nf end
				function sApi:Hide() row.Visible = false end
				function sApi:Show() row.Visible = true end
				function sApi:Remove() pcall(function() row:Destroy() end) end
				return sApi
			end

			-- Slider (bright label + purple value readout + clean 7px rail + purple fill)
			function tabApi:NewSlider(text, suffix, showMax, sep, bounds, cb)
				local minV = tonumber(bounds and bounds.min) or 0
				local maxV = tonumber(bounds and bounds.max) or 100
				local val = math.clamp(math.floor((tonumber(bounds and bounds.default) or minV) + 0.5), minV, maxV)
				local fn = cb

				local row = Instance.new("Frame")
				row.BackgroundTransparency = 1
				row.Size = UDim2.new(1, 0, 0, 34)
				row.LayoutOrder = nextOrder()
				row.ZIndex = 14
				row.Parent = page

				local lbl = Instance.new("TextLabel")
				lbl.BackgroundTransparency = 1
				lbl.Position = UDim2.fromOffset(0, 0)
				lbl.Size = UDim2.new(1, -92, 0, 17)
				lbl.Font = Enum.Font.Code
				lbl.TextSize = 14
				lbl.TextColor3 = X.Text
				lbl.TextXAlignment = Enum.TextXAlignment.Left
				lbl.TextTruncate = Enum.TextTruncate.AtEnd
				lbl.RichText = true
				lbl.Text = tostring(text or "")
				lbl.ZIndex = 15
				lbl.Parent = row

				local read = Instance.new("TextLabel")
				read.BackgroundTransparency = 1
				read.AnchorPoint = Vector2.new(1, 0)
				read.Position = UDim2.new(1, 0, 0, 0)
				read.Size = UDim2.fromOffset(90, 17)
				read.Font = Enum.Font.Code
				read.TextSize = 13
				read.TextColor3 = X.Purple
				read.TextXAlignment = Enum.TextXAlignment.Right
				read.ZIndex = 15
				read.Parent = row

				local rail = Instance.new("Frame")
				rail.BackgroundColor3 = Color3.new(1, 1, 1)
				rail.BorderSizePixel = 0
				rail.Position = UDim2.fromOffset(0, 23)
				rail.Size = UDim2.new(1, 0, 0, 7)
				rail.ZIndex = 15
				rail.Parent = row
				corner(rail, 2)
				stroke(rail, X.InnerBorder, 1, 0)
				addGrad(rail, X.CtrlTop, X.CtrlBot)

				local fill = Instance.new("Frame")
				fill.BackgroundColor3 = X.AccentFill
				fill.BorderSizePixel = 0
				fill.Size = UDim2.fromScale((val - minV) / math.max(1, maxV - minV), 1)
				fill.ZIndex = 16
				fill.Parent = rail
				corner(fill, 2)

				local hit = Instance.new("TextButton")
				hit.Active = true
				hit.AutoButtonColor = false
				hit.BackgroundTransparency = 1
				hit.Text = ""
				hit.Position = UDim2.fromOffset(0, 15)
				hit.Size = UDim2.new(1, 0, 0, 19)
				hit.ZIndex = 17
				hit.Parent = row

				local function paint()
					fill.Size = UDim2.fromScale((val - minV) / math.max(1, maxV - minV), 1)
					local suf = tostring(suffix or "")
					if showMax then
						read.Text = tostring(val) .. tostring(sep or "/") .. tostring(maxV) .. suf
					else
						read.Text = tostring(val) .. suf
					end
				end
				paint()

				local sliding = false
				local slideTouch = nil
				local function applyX(px)
					local w = rail.AbsoluteSize.X
					if w <= 0 then return end
					local a = math.clamp((px - rail.AbsolutePosition.X) / w, 0, 1)
					local nv = math.clamp(math.floor(minV + a * (maxV - minV) + 0.5), minV, maxV)
					if nv ~= val then
						val = nv
						paint()
						if type(fn) == "function" then safeCall("xsx_sld:" .. tostring(text), fn, val) end
					end
				end
				hit.InputBegan:Connect(function(inp)
					if inp.UserInputType ~= Enum.UserInputType.MouseButton1 and inp.UserInputType ~= Enum.UserInputType.Touch then return end
					closeDropdown()
					sliding = true
					slideTouch = if inp.UserInputType == Enum.UserInputType.Touch then inp else nil
					applyX(inp.Position.X)
				end)
				track(UIS.InputChanged:Connect(function(inp)
					if not sliding then return end
					local mine = if slideTouch
						then inp == slideTouch and inp.UserInputType == Enum.UserInputType.Touch
						else inp.UserInputType == Enum.UserInputType.MouseMovement
					if mine then applyX(inp.Position.X) end
				end))
				track(UIS.InputEnded:Connect(function(inp)
					if not sliding then return end
					local mine = if slideTouch then inp == slideTouch else inp.UserInputType == Enum.UserInputType.MouseButton1
					if mine then sliding = false; slideTouch = nil end
				end))

				return {
					Value = function(_, nv)
						val = math.clamp(math.floor((tonumber(nv) or val) + 0.5), minV, maxV)
						paint()
					end,
					Text = function(_, nt) lbl.Text = tostring(nt or "") end,
					SetFunction = function(_, nf) fn = nf end,
					Hide = function() row.Visible = false end,
					Show = function() row.Visible = true end,
					Remove = function() pcall(function() row:Destroy() end) end,
				}
			end

			return tabApi
		end

		if UIS.TouchEnabled and vp.X < 900 then applyCompact(true) end
		return winApi
	end

	-- Boot exact LTK/xsx v2 window with purple top accent + purple title text
	library.rank = "developer"
	local execName = "Executor"
	if type(identifyexecutor) == "function" then
		local okExec, execNameValue = pcall(identifyexecutor)
		if okExec and execNameValue and tostring(execNameValue) ~= "" then execName = tostring(execNameValue) end
	elseif type(getexecutorname) == "function" then
		local okExec, execNameValue = pcall(getexecutorname)
		if okExec and execNameValue and tostring(execNameValue) ~= "" then execName = tostring(execNameValue) end
	end
	library.title = '<font color="#eaeaf0">Sensational:</font> <font color="#c084fc">Hub</font> <font color="#a855f7">|</font> <font color="#34f08c">v2.1.0</font> <font color="#a855f7">|</font> <font color="#d8b4fe">' .. escRich(execName) .. '</font>'
	local Notif = library:InitNotifications()
	local Init = library:Init()
	Init:UpdateKeybind(Enum.KeyCode.RightControl)
	mlog("XSX_NATIVE_LOADED host=" .. tostring(UiParent and UiParent.Name or "?"))

	-- =========================================================== MiorUI Adapter Contract
	local widgetStore = {}
	local headerHooks = { onPause = nil, onStop = nil, onClose = nil }
	local pauseLabels = {}

	local function notify(msg, dur, kind)
		pcall(function() Notif:Notify(tostring(msg or ""), tonumber(dur) or 3.5, kind or "information") end)
	end

	local function destroyAllUi()
		uiAlive = false
		closeDropdown()
		if rootGui and rootGui.Parent then pcall(function() rootGui:Destroy() end) end
	end

	local function setAllVisible(on)
		local vis = on == true
		closeDropdown()
		if rootGui and rootGui.Parent then rootGui.Enabled = vis end
		return rootGui ~= nil
	end

	local function triggerPause()
		if headerHooks.onPause then safeCall("pause", headerHooks.onPause) end
	end

	local function triggerStop()
		if headerHooks.onStop then safeCall("stop", headerHooks.onStop) end
		notify("Stopped.", 2.5, "alert")
	end

	local function triggerClose()
		if headerHooks.onClose then safeCall("close", headerHooks.onClose) end
		destroyAllUi()
	end

	local function createTab(name)
		local xTab = Init:NewTab(name)
		local tabObj = { name = name, xTab = xTab }

		function tabObj:Section(title)
			xTab:NewSection(tostring(title or ""))
			local sec = { title = title }

			function sec:Button(label, col, cb)
				local raw = xTab:NewButton(tostring(label or ""), function()
					safeCall("btn:" .. tostring(label), cb)
				end)
				return {
					SetText = function(_, txt) raw:Text(tostring(txt)) end,
					AddButton = function(_, subLabel, subCb)
						raw:AddButton(tostring(subLabel or ""), function()
							safeCall("btn:" .. tostring(subLabel), subCb)
						end)
					end,
				}
			end

			function sec:ButtonRow(items)
				if type(items) ~= "table" or #items == 0 then return nil end
				local first = items[1]
				local btn = self:Button(first[1], first[2], first[3])
				for idx = 2, math.min(#items, 4) do
					local it = items[idx]
					btn:AddButton(it[1], it[3])
				end
				return btn
			end

			function sec:Toggle(label, defaultVal, col, cb)
				local curVal = defaultVal == true
				local raw = xTab:NewToggle(tostring(label or ""), curVal, function(v)
					curVal = v == true
					safeCall("tgl:" .. tostring(label), cb, curVal)
				end)
				return {
					Set = function(_, newVal)
						local want = newVal == true
						if curVal == want then return end
						curVal = want
						raw:SetSilent(want)
					end,
					Get = function() return curVal end,
				}
			end

			function sec:Slider(label, minVal, maxVal, defaultVal, suffix, col, cb)
				local val = math.clamp(math.floor((tonumber(defaultVal) or minVal) + 0.5), minVal, maxVal)
				local raw = xTab:NewSlider(
					tostring(label or ""),
					tostring(suffix or ""),
					false,
					"/",
					{ min = minVal, max = maxVal, default = val },
					function(v)
						val = v
						safeCall("sld:" .. tostring(label), cb, val)
					end
				)
				safeCall("sld_init:" .. tostring(label), cb, val)
				return {
					Set = function(_, newVal)
						val = math.clamp(math.floor((tonumber(newVal) or val) + 0.5), minVal, maxVal)
						raw:Value(val)
					end,
					Get = function() return val end,
				}
			end

			function sec:NumberInput(label, minVal, maxVal, defaultVal, suffix, col, cb)
				local val = math.clamp(math.floor((tonumber(defaultVal) or minVal) + 0.5), minVal, maxVal)
				local raw = xTab:NewTextbox(
					tostring(label or "") .. (if suffix and suffix ~= "" then " (" .. tostring(suffix):gsub("^%s+", "") .. ")" else ""),
					tostring(minVal) .. "-" .. tostring(maxVal),
					tostring(val),
					"all",
					"small",
					true,
					false,
					function(rawTxt)
						local digits = string.gsub(tostring(rawTxt or ""), "[^%d%-]", "")
						local parsed = tonumber(digits)
						if not parsed then return end
						local nextV = math.clamp(math.floor(parsed + 0.5), minVal, maxVal)
						if nextV ~= val then
							val = nextV
							safeCall("num:" .. tostring(label), cb, val)
						end
					end
				)
				safeCall("num_init:" .. tostring(label), cb, val)
				return {
					Set = function(_, newVal)
						local parsed = tonumber(newVal)
						if not parsed then return end
						val = math.clamp(math.floor(parsed + 0.5), minVal, maxVal)
						raw:Input(tostring(val))
					end,
					Get = function() return val end,
				}
			end

			function sec:Dropdown(label, options, defaultVal, cb)
				local list = if type(options) == "table" and #options > 0 then options else { "Off" }
				local cur = tostring(defaultVal or list[1])
				local raw = xTab:NewSelector(tostring(label or ""), cur, list, function(selected)
					cur = tostring(selected or cur)
					safeCall("drp:" .. tostring(label), cb, cur)
				end)
				return {
					Set = function(_, value)
						cur = tostring(value or cur)
						if raw and raw.Set then raw:Set(cur) end
					end,
					Get = function() return cur end,
				}
			end

			function sec:Keybind(label, defaultKey, cb)
				return xTab:NewKeybind(tostring(label or ""), defaultKey or Enum.KeyCode.RightControl, function(keyName)
					safeCall("kb:" .. tostring(label), cb, keyName)
				end)
			end

			function sec:InfoCard(initialText, mono)
				local curText = tostring(initialText or "")
				local raw = xTab:NewLabel(fmtRich(curText, PAL.Text), "left")
				return {
					Set = function(_, text, col)
						local nextText = tostring(text or "")
						if nextText == curText and col == nil then return end
						curText = nextText
						raw:Text(fmtRich(nextText, col or PAL.Text))
					end,
				}
			end

			function sec:Badge(label, initialText, col)
				local curText = tostring(initialText or "")
				local raw = xTab:NewLabel(fmtBadge(label, curText, col), "left")
				return {
					Set = function(_, text, newCol)
						local nextText = tostring(text or "")
						if nextText == curText and newCol == nil then return end
						curText = nextText
						raw:Text(fmtBadge(label, nextText, newCol or col))
					end,
				}
			end

			return sec
		end

		return tabObj
	end

	return {
		PAL = PAL,
		Gui = rootGui,
		Init = Init,
		Library = library,
		CreateTab = createTab,
		Notify = notify,
		SetVisible = setAllVisible,
		Destroy = destroyAllUi,
		TriggerPause = triggerPause,
		TriggerStop = triggerStop,
		TriggerClose = triggerClose,
		RegisterPauseBtn = function(btn)
			if btn then pauseLabels[#pauseLabels + 1] = btn end
		end,
		UpdateKeybind = function(keyCode)
			if keyCode then Init:UpdateKeybind(keyCode) end
		end,
		SetHeaderHooks = function(onPause, onStop, onClose)
			headerHooks.onPause = onPause
			headerHooks.onStop = onStop
			headerHooks.onClose = onClose
		end,
		SetHeaderStatus = function(_, _state, isPaused)
			local pTxt = if isPaused then "Resume" else "Pause"
			for _, b in ipairs(pauseLabels) do
				pcall(function() b:SetText(pTxt) end)
			end
		end,
		Widgets = widgetStore,
	}
end)()

-- dashboard snapshot (updated by the Home tab; no extra top-level locals)
MiorUI.Dash = {
	cash = nil, bank = nil, room = nil, crypto = nil, holdings = nil, holdCount = nil, total = nil,
	updatedAt = nil, bankOk = nil, bankErr = nil, cryptoOk = nil, cryptoErr = nil, portfolioOk = nil, portfolioErr = nil, error = nil,
}

-- state
local state = "idle"
local paused = false
local pausedFrom = nil
local lastError = "none"
local reportText = "Ready. No scan is running."
local runDetail = "Idle."
local activeRun = 0
local homeAnchor = nil
local workerMode = "cook" -- "cook" = cooking only; "full" = Auto Potatoes (Full Setup)
-- AFK_RESUME_BEGIN (v12, task: overnight resilience)
-- Remember the worker the user last started. If the character is lost (death /
-- respawn) or the worker stops on a transient error, the supervisor below resumes
-- the SAME worker once a new character exists and the guard is armed. User Stop
-- (controller.stop) clears this; an explicit Pause is respected (no auto-resume).
-- (single table local so the main chunk stays under Luau's 200-register limit)
local afkResume = {
	active = nil, -- { kind = string, arg = any, label = string, startedAt = number }
	pending = false,
	attempts = 0,
	deaths = 0,
	lastResumeAt = 0,
	lastNote = "idle",
}
function afkResume:label()
	local a = self.active
	return a and a.label or "none"
end
function afkResume:remember(kind, arg, label)
	local lbl = label or (tostring(kind) .. ":" .. tostring(arg))
	local same = self.active ~= nil and self.active.kind == kind and self.active.arg == arg and self.active.label == lbl
	self.active = { kind = kind, arg = arg, label = lbl, startedAt = os.clock() }
	self.pending = false
	if not same then
		self.attempts = 0
	end
	self.lastNote = "armed:" .. lbl
	mlog("AFK_ARM " .. lbl)
end
function afkResume:clear(reason)
	if self.active then
		mlog("AFK_CLEAR " .. self:label() .. " reason=" .. tostring(reason or "user_stop"))
	end
	self.active = nil
	self.pending = false
	self.attempts = 0
	self.lastNote = "idle"
end
-- AFK_RESUME_END
local sessionStats = {
	boxes = 0,
	atmSwipes = 0,
	bankLoot = 0,
	bankRobs = 0,
	kickdoors = 0,
	kickdoors_cash = 0,
	farmActions = 0,
	scavengeSearches = 0,
}
local serverJoinClock = os.clock()
local autoEatConfig = {
	enabled = true,
	eatBelow = 30,
	autoBuy = true,
	foodToBuy = 3,
	lastNote = "idle",
}
local statsOverlayEnabled = false
local statsOverlayFrame = nil
local currentGarage = nil
local currentStoves = {}

local function sameUser(a, b)
	return a == b or (tonumber(a) ~= nil and tonumber(a) == b)
end

local function getCharacterParts()
	local character = LocalPlayer.Character
	if not character then
		return nil, nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if humanoid and root and root:IsA("BasePart") and humanoid.Health > 0 then
		return humanoid, root, character
	end
	return nil, nil, character
end

local function uiStillValid()
	if not uiAlive then
		return false
	end
	if CoreGuiRoot and CoreGuiRoot.Parent == nil then
		uiAlive = false
		return false
	end
	return true
end

local function refreshStatsOverlay()
	if not statsOverlayEnabled then
		if statsOverlayFrame then
			statsOverlayFrame.Frame.Visible = false
		end
		return
	end
	if not (CoreGuiRoot and CoreGuiRoot.Parent) then
		return
	end
	if not statsOverlayFrame then
		local frame = Instance.new("Frame")
		frame.Name = "Hud"
		frame.Active = true
		frame.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
		frame.BackgroundTransparency = 0
		frame.BorderSizePixel = 0
		frame.Position = UDim2.fromOffset(14, 14)
		frame.Size = UDim2.fromOffset(312, 176)
		frame.ZIndex = 50
		frame.Parent = CoreGuiRoot

		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 1)
		corner.Parent = frame

		local stroke = Instance.new("UIStroke")
		stroke.Color = Color3.fromRGB(60, 60, 60)
		stroke.Thickness = 1
		stroke.Transparency = 0
		stroke.Parent = frame

		local bar = Instance.new("Frame")
		bar.BackgroundColor3 = Color3.fromRGB(168, 85, 247)
		bar.BorderSizePixel = 0
		bar.Size = UDim2.new(1, 0, 0, 1)
		bar.ZIndex = 51
		bar.Parent = frame

		local title = Instance.new("TextLabel")
		title.Name = "Title"
		title.BackgroundTransparency = 1
		title.Position = UDim2.fromOffset(10, 7)
		title.Size = UDim2.new(1, -20, 0, 18)
		title.Font = Enum.Font.Code
		title.TextSize = 13
		title.TextColor3 = Color3.fromRGB(224, 210, 255)
		title.TextXAlignment = Enum.TextXAlignment.Left
		title.Text = "Sensational  /  live hud"
		title.ZIndex = 51
		title.Parent = frame

		local body = Instance.new("TextLabel")
		body.Name = "Body"
		body.BackgroundTransparency = 1
		body.Position = UDim2.fromOffset(14, 32)
		body.Size = UDim2.new(1, -28, 1, -38)
		body.Font = Enum.Font.Code
		body.TextSize = 12
		body.TextColor3 = Color3.fromRGB(238, 234, 252)
		body.TextXAlignment = Enum.TextXAlignment.Left
		body.TextYAlignment = Enum.TextYAlignment.Top
		body.Text = ""
		body.ZIndex = 51
		body.Parent = frame

		statsOverlayFrame = { Frame = frame, Body = body }
	end
	statsOverlayFrame.Frame.Visible = true
	local elapsed = math.max(0, math.floor(os.clock() - serverJoinClock))
	statsOverlayFrame.Body.Text = string.format(
		"State: %s   Link: %s\nSession uptime: %02d:%02d\nBoxes: %d   ATM swipes: %d\nBank loot: %d   Farm actions: %d\nKick doors: %d   Kick cash: %d\nAuto eat: %s",
		if paused then "paused" elseif state == "idle" then "ready" else state,
		if guardFullyArmed() then "READY" else "WAITING",
		math.floor(elapsed / 60),
		elapsed % 60,
		sessionStats.boxes,
		sessionStats.atmSwipes,
		sessionStats.bankLoot,
		sessionStats.farmActions,
		sessionStats.kickdoors or 0,
		sessionStats.kickdoors_cash or 0,
		if autoEatConfig.enabled then autoEatConfig.lastNote else "off"
	)
end

-- sprint (WalkSpeed overlay, modeled on the shared walkToPosition scripts; no Shift/remote injection)
local sprintApi = (function()
	local UserInputService = game:GetService("UserInputService")

	local SPRINT = {
		Enabled = true,
		Speed = 18,
		BaseSpeed = 10,
		UpdateTimeout = 2.5,
	}

	local sprint = {
		active = false,
		lastUpdateAt = 0,
		lastTickAt = 0,
		baseWalkSpeed = SPRINT.BaseSpeed,
	}

	local function sprintStatusText()
		if not SPRINT.Enabled then
			return "Sprint: off (toggle)"
		end
		if sprint.active then
			return "Sprint: speed " .. tostring(SPRINT.Speed)
		end
		return "Sprint: always on (auto)"
	end

	local function sprintRefresh()
		if notifyStatusChanged then
			pcall(notifyStatusChanged)
		end
	end

	local function restoreSpeed(reason)
		if not sprint.active then
			return
		end
		sprint.active = false
		sprint.lastUpdateAt = 0
		local humanoid = getCharacterParts()
		if humanoid and humanoid.Parent then
			local base = sprint.baseWalkSpeed or SPRINT.BaseSpeed
			if humanoid.WalkSpeed == SPRINT.Speed then
				pcall(function()
					humanoid.WalkSpeed = base
				end)
			end
		end
		mlog("SPRINT release reason=" .. tostring(reason) .. " via=walkspeed")
		sprintRefresh()
	end

	local function sprintRelease(reason)
		restoreSpeed(reason)
	end

	local function sprintUpdate()
		if not SPRINT.Enabled then
			restoreSpeed("toggle off")
			return
		end
		if paused then
			restoreSpeed("paused")
			return
		end
		local humanoid, root = getCharacterParts()
		if not humanoid or not root then
			restoreSpeed("character lost")
			return
		end
		if humanoid.SeatPart ~= nil or LocalPlayer:GetAttribute("OnCourt") == true or UserInputService:GetFocusedTextBox() ~= nil then
			restoreSpeed("not eligible")
			return
		end
		local stamRaw = LocalPlayer:GetAttribute("Stamina")
		if type(stamRaw) == "number" and stamRaw <= 0.04 then
			restoreSpeed("low stamina")
			return
		end
		local now = os.clock()
		if not sprint.active then
			local current = tonumber(humanoid.WalkSpeed) or SPRINT.BaseSpeed
			sprint.baseWalkSpeed = if current >= SPRINT.Speed then SPRINT.BaseSpeed else math.min(current, SPRINT.BaseSpeed)
			sprint.active = true
			sprint.lastUpdateAt = now
			mlog("SPRINT speed via=walkspeed base=" .. tostring(sprint.baseWalkSpeed) .. " target=" .. tostring(SPRINT.Speed))
			sprintRefresh()
		end
		sprint.lastUpdateAt = now
		if humanoid.WalkSpeed ~= SPRINT.Speed then
			pcall(function()
				humanoid.WalkSpeed = SPRINT.Speed
			end)
		end
	end

	local function sprintSetEnabled(on)
		SPRINT.Enabled = on == true
		if not SPRINT.Enabled then
			restoreSpeed("toggle off")
		end
		sprintRefresh()
	end

	-- Safety net: if a movement loop exits without releasing, restore normal walk speed.
	task.spawn(function()
		while true do
			task.wait(0.25)
			if sprint.active then
				if not SPRINT.Enabled then
					restoreSpeed("toggle off")
				elseif paused then
					restoreSpeed("paused")
				elseif os.clock() - sprint.lastUpdateAt > SPRINT.UpdateTimeout then
					restoreSpeed("watchdog idle")
				end
			end
		end
	end)

	rawset(__ENV, "__m_sprint_tick", function()
		local now = os.clock()
		if now - (sprint.lastTickAt or 0) < 0.12 then
			return
		end
		sprint.lastTickAt = now
		sprintUpdate()
	end)

	return {
		update = sprintUpdate,
		release = sprintRelease,
		statusText = sprintStatusText,
		setEnabled = sprintSetEnabled,
	}
end)()


local combatApi = (function()
	local RunService = game:GetService("RunService")
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local MAX_RANGE = 700

	local CFG = {
		-- Explicit opt-in (task-46): NOTHING installs a wrapper or fires while armed=false.
		-- UI: "Arm combat - explicit opt-in" toggle; headless: getgenv().__m_combat_optin=true.
		armed = rawget(__ENV, "__m_combat_optin") == true,
		enabled = false, -- T3 experimental Silent Aim master (default OFF)
		noRecoil = false, -- T1 client-only GunConfig clone
		noSpread = false, -- T1 client-only GunConfig clone
		fullAuto = false, -- T1 client-only GunConfig clone
		autoReload = false, -- T1 low-mag GunReload (default OFF; opt-in only)
		autoUnjam = false, -- T1 Jammed GunUnjam (default OFF; opt-in only)
		fovPixels = 150,
		maxDistance = 320,
		targetPart = "Head",
		visibleOnly = true,
		hitChance = 100,
		syncDirection = true,
		autoFire = false, -- T3 experimental Auto Fire (default OFF)
		onlyWhileAiming = false,
		humanize = true,
	}

	local state = {
		tapReady = false,
		netMod = nil,
		origFire = nil,
		wrappedFire = nil,
		gunConfig = nil,
		origForTool = nil,
		wrappedForTool = nil,
		shots = {},
		nextAutoId = 0x200000,
		lastAutoShot = 0,
		nextReloadAt = 0,
		nextUnjamAt = 0,
		lastTarget = nil,
		hbConn = nil,
		lifeConns = {},
	}

	local api = {}

	local function logCombat(msg)
		pcall(mlog, "COMBAT " .. tostring(msg))
	end

	local function requireArmed(action)
		if CFG.armed then
			return true
		end
		logCombat("REFUSED action=" .. tostring(action) .. " reason=not_armed")
		return false
	end

	if CFG.armed then
		logCombat("ARM on source=env")
	end

	local function getShared()
		return ReplicatedStorage:FindFirstChild("Shared")
	end

	local function getGunConfigModule()
		if state.gunConfig then
			return state.gunConfig
		end
		local shared = getShared()
		local gc = shared and shared:FindFirstChild("GunConfig")
		if not gc then
			return nil
		end
		local ok, mod = pcall(require, gc)
		if ok and type(mod) == "table" and type(mod.forTool) == "function" then
			state.gunConfig = mod
			if not state.origForTool then
				state.origForTool = mod.forTool
			end
			return mod
		end
		return nil
	end

	local function getBaseConfig(tool)
		local mod = getGunConfigModule()
		if not mod then
			return nil
		end
		local fn = state.origForTool or mod.forTool
		local ok, cfg = pcall(fn, tool)
		if ok and type(cfg) == "table" then
			return cfg
		end
		return nil
	end

	local function installConfigPatch()
		if not requireArmed("weapon_mods") then
			return false
		end
		local mod = getGunConfigModule()
		if not mod then
			return false
		end
		if state.gunConfig == mod and state.wrappedForTool ~= nil and mod.forTool == state.wrappedForTool then
			return true
		end
		local orig = mod.forTool
		state.origForTool = orig
		local wrapped
		wrapped = function(tool)
			local cfg = orig(tool)
			if type(cfg) ~= "table" or not CFG.armed then
				return cfg
			end
			if not (CFG.noRecoil or CFG.noSpread or CFG.fullAuto) then
				return cfg
			end
			local c = table.clone(cfg)
			if CFG.noRecoil then
				c.Recoil = 0
				c.RecoilAimedReduction = 0
				c.RecoilKick = 0
				c.AngleXMax = 0
				c.AngleYMax = 0
				c.AngleZMax = 0
			end
			if CFG.noSpread then
				c.Spread = 0
				c.SpreadReductionAimed = 0
			end
			if CFG.fullAuto then
				c.Auto = true
			end
			return c
		end
		state.wrappedForTool = wrapped
		mod.forTool = wrapped
		logCombat("CFG_INSTALL mod=GunConfig noRecoil=" .. tostring(CFG.noRecoil) .. " noSpread=" .. tostring(CFG.noSpread) .. " fullAuto=" .. tostring(CFG.fullAuto))
		return true
	end

	local function disarmConfigPatch(reason)
		local mod = state.gunConfig
		if mod and state.wrappedForTool ~= nil and mod.forTool == state.wrappedForTool then
			pcall(function()
				mod.forTool = state.origForTool
			end)
			logCombat("CFG_RESTORE mod=GunConfig reason=" .. tostring(reason or "off"))
		end
		state.wrappedForTool = nil
		state.origForTool = nil
	end

	local function getTargetPart(character)
		local part = character:FindFirstChild(CFG.targetPart)
		if part and part:IsA("BasePart") then
			return part, CFG.targetPart
		end
		part = character:FindFirstChild("Head")
		if part and part:IsA("BasePart") then
			return part, "Head"
		end
		part = character:FindFirstChild("HumanoidRootPart")
		if part and part:IsA("BasePart") then
			return part, "HumanoidRootPart"
		end
		return nil
	end

	local function isTargetable(player)
		if player == LocalPlayer then
			return nil
		end
		local char = player.Character
		if not char or not char.Parent then
			return nil
		end
		local hum = char:FindFirstChildOfClass("Humanoid")
		if not hum or hum.Health <= 0 or hum.SeatPart ~= nil then
			return nil
		end
		if char:FindFirstChildOfClass("ForceField") then
			return nil
		end
		if player:GetAttribute("InSafezone") == true and player:GetAttribute("InCombat") ~= true then
			return nil
		end
		local part, partName = getTargetPart(char)
		if not part then
			return nil
		end
		return char, hum, part, partName
	end

	local function lineClear(origin, aimPos, ignoreChar)
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.IgnoreWater = true
		pcall(function()
			params.CollisionGroup = "Bullets"
		end)
		local ignore = { Workspace.CurrentCamera, LocalPlayer.Character, ignoreChar }
		local dir = aimPos - origin
		if dir.Magnitude < 0.5 then
			return true
		end
		for _ = 1, 12 do
			params.FilterDescendantsInstances = ignore
			local hit = Workspace:Raycast(origin, dir, params)
			if not hit then
				return true
			end
			if ignoreChar and hit.Instance:IsDescendantOf(ignoreChar) then
				return true
			end
			if CollectionService:HasTag(hit.Instance, "BulletPass") then
				table.insert(ignore, hit.Instance)
			else
				return false
			end
		end
		return false
	end

	local function pickTarget(origin, fovOverride)
		local cam = Workspace.CurrentCamera
		if not cam then
			return nil
		end
		local center = Vector2.new(cam.ViewportSize.X * 0.5, cam.ViewportSize.Y * 0.5)
		local fov = fovOverride or CFG.fovPixels
		local best, bestScore = nil, math.huge
		for _, plr in ipairs(Players:GetPlayers()) do
			local char, hum, part, partName = isTargetable(plr)
			if char and hum and part then
				local aimPos = part.Position
				local dist = (aimPos - origin).Magnitude
				if dist <= CFG.maxDistance and dist <= MAX_RANGE then
					local sp, onScreen = cam:WorldToViewportPoint(aimPos)
					if onScreen and sp.Z > 0 then
						local sd = (Vector2.new(sp.X, sp.Y) - center).Magnitude
						if sd <= fov then
							if (not CFG.visibleOnly) or lineClear(origin, aimPos, char) then
								local score = sd + dist * 0.01
								if score < bestScore then
									bestScore = score
									best = { player = plr, part = part, partName = partName, aim = aimPos, dist = dist }
								end
							end
						end
					end
				end
			end
		end
		return best
	end

	local function getMuzzleOrigin(tool)
		local handle = tool:FindFirstChild("Handle")
		local point = handle and handle:FindFirstChild("GunFirePoint1")
		if not point then
			return nil
		end
		local ok, pos = pcall(function()
			return point.WorldCFrame.Position
		end)
		if ok and typeof(pos) == "Vector3" then
			return pos
		end
		return nil
	end

	local function shotDelay(origin, aimPos, cfg)
		local speed = cfg and tonumber(cfg.BulletSpeed) or 1500
		local dist = (aimPos - origin).Magnitude
		return math.clamp(dist / math.max(speed, 600), 0.02, 0.5)
	end

	local function clearShot(id, shot)
		if state.shots[id] == shot then
			state.shots[id] = nil
		end
	end

	local function deliverShot(id)
		-- A delayed GunHit spoof must never fire after disarm/cleanup/disable.
		if not (CFG.armed and CFG.enabled) then
			return false
		end
		local shot = state.shots[id]
		if not shot or shot.delivered or type(state.origFire) ~= "function" then
			return false
		end
		shot.delivered = true
		if shot.miss then
			return false
		end
		local plr = shot.target.player
		local char = plr and plr.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if not char or not hum or hum.Health <= 0 then
			return false
		end
		local part = char:FindFirstChild(shot.target.partName)
		if not (part and part:IsA("BasePart")) then
			part = char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart")
		end
		if not part then
			return false
		end
		return pcall(state.origFire, "GunHit", shot.tool, id, part, part.Position)
	end

	local function disarmTap(reason)
		if state.netMod and state.wrappedFire ~= nil and state.netMod.Fire == state.wrappedFire then
			pcall(function()
				state.netMod.Fire = state.origFire
			end)
			logCombat("TAP_RESTORE mod=Net.Fire reason=" .. tostring(reason or "off"))
		end
		state.netMod = nil
		state.origFire = nil
		state.wrappedFire = nil
		state.tapReady = false
	end

	-- Net.Fire table-field wrapper only (ZERO main-VM hookfunction/hookmetamethod; Adonis 028277 safe).
	-- Reversible: disarmTap restores the exact original closure and only if our wrapper is still
	-- the installed value. No marker is stored on the shared module.
	local function installTap()
		if not requireArmed("silent_aim") then
			return false
		end
		if state.tapReady and state.netMod ~= nil and state.wrappedFire ~= nil and state.netMod.Fire == state.wrappedFire then
			return true
		end
		local shared = getShared()
		local netMod = shared and shared:FindFirstChild("Net")
		if not netMod then
			return false
		end
		local ok, net = pcall(require, netMod)
		if not ok or type(net) ~= "table" or type(net.Fire) ~= "function" then
			return false
		end
		local orig = net.Fire
		state.netMod = net
		state.origFire = orig
		local wrapped
		wrapped = function(name, ...)
			if CFG.armed and CFG.enabled and name == "GunFire" then
				local tool, origin, direction, id = ...
				if typeof(tool) == "Instance" and typeof(origin) == "Vector3" and typeof(direction) == "Vector3" and type(id) == "string" then
					local tgt = pickTarget(origin)
					state.lastTarget = tgt
					if tgt then
						if CFG.syncDirection then
							local d = tgt.aim - origin
							if d.Magnitude > 0.01 then
								direction = d.Unit
							end
						end
						local shot = {
							tool = tool,
							target = tgt,
							origin = origin,
							id = id,
							delivered = false,
							miss = math.random(1, 100) > CFG.hitChance,
						}
						state.shots[id] = shot
						local cfg = getBaseConfig(tool)
						task.delay(shotDelay(origin, tgt.aim, cfg), function()
							pcall(deliverShot, id)
						end)
						task.delay(4, function()
							pcall(clearShot, id, shot)
						end)
						return orig("GunFire", tool, origin, direction, id)
					end
				end
				return orig("GunFire", ...)
			elseif CFG.armed and CFG.enabled and name == "GunHit" then
				local args = table.pack(...)
				local id = args[2]
				local shot = if type(id) == "string" then state.shots[id] else nil
				if shot then
					pcall(deliverShot, id)
					return
				end
				return orig("GunHit", table.unpack(args, 1, args.n))
			end
			return orig(name, ...)
		end
		state.wrappedFire = wrapped
		net.Fire = wrapped
		state.tapReady = true
		logCombat("TAP_INSTALL mod=Net.Fire armed=true")
		return true
	end

	local function autoFireStep()
		if not uiAlive or not (CFG.armed and CFG.enabled and CFG.autoFire) then
			return
		end
		if not state.origFire and not installTap() then
			return
		end
		local char = LocalPlayer.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if not (char and hum and hum.Health > 0) then
			return
		end
		if CFG.onlyWhileAiming and LocalPlayer:GetAttribute("GunAim") ~= true then
			return
		end
		local tool = char:FindFirstChildWhichIsA("Tool")
		local cfg = tool and getBaseConfig(tool)
		if not (tool and cfg) then
			return
		end
		local now = os.clock()
		if tool:GetAttribute("Jammed") == true then
			if CFG.autoUnjam and now >= state.nextUnjamAt then
				state.nextUnjamAt = now + 2.5
				pcall(state.origFire, "GunUnjam", tool)
			end
			return
		end
		local mag = tonumber(tool:GetAttribute("Mag") or tool:GetAttribute("MagShown")) or 0
		if mag <= 0 then
			if CFG.autoReload and now >= state.nextReloadAt then
				state.nextReloadAt = now + (tonumber(cfg.ReloadTime) or 2) + 1.0
				pcall(state.origFire, "GunReload", tool)
			end
			return
		end
		local interval = math.max(0.07, (tonumber(cfg.FireRate) or 0.16) + 0.02)
		if CFG.humanize then
			interval *= 0.97 + math.random() * 0.08
		end
		if now - state.lastAutoShot < interval then
			return
		end
		local origin = getMuzzleOrigin(tool)
		if not origin then
			return
		end
		local tgt = pickTarget(origin)
		state.lastTarget = tgt
		if not tgt then
			return
		end
		local d = tgt.aim - origin
		if d.Magnitude < 0.05 then
			return
		end
		state.lastAutoShot = now
		state.nextAutoId += 1
		local id = string.format("%x", state.nextAutoId)
		local shot = {
			tool = tool,
			target = tgt,
			origin = origin,
			id = id,
			delivered = false,
			miss = math.random(1, 100) > CFG.hitChance,
		}
		state.shots[id] = shot
		task.delay(shotDelay(origin, tgt.aim, cfg), function()
			pcall(deliverShot, id)
		end)
		task.delay(4, function()
			pcall(clearShot, id, shot)
		end)
		pcall(state.origFire, "GunFire", tool, origin, d.Unit, id)
	end

	local function weaponUpkeepStep()
		-- autoReload/autoUnjam never need a Net.Fire table wrapper: call the module's
		-- current Fire directly (which is the original closure unless Silent Aim installed
		-- the reversible wrapper for another feature).
		if not uiAlive or not (CFG.armed and (CFG.autoReload or CFG.autoUnjam)) then
			return
		end
		local shared = getShared()
		local netMod = shared and shared:FindFirstChild("Net")
		if not netMod then
			return
		end
		local okN, net = pcall(require, netMod)
		if not okN or type(net) ~= "table" or type(net.Fire) ~= "function" then
			return
		end
		local function netFire(name, ...)
			return net.Fire(name, ...)
		end
		local char = LocalPlayer.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local tool = char and char:FindFirstChildWhichIsA("Tool")
		local cfg = tool and getBaseConfig(tool)
		if not (hum and hum.Health > 0 and tool and cfg) then
			return
		end
		local now = os.clock()
		if tool:GetAttribute("Jammed") == true then
			if CFG.autoUnjam and now >= state.nextUnjamAt then
				state.nextUnjamAt = now + 2.5
				pcall(netFire, "GunUnjam", tool)
			end
			return
		end
		if (not CFG.autoReload) or CFG.autoFire or now < state.nextReloadAt then
			return
		end
		local mag = tonumber(tool:GetAttribute("Mag") or tool:GetAttribute("MagShown")) or 0
		local maxMag = tonumber(cfg.AmmoPerMag) or 0
		if maxMag > 0 and mag <= math.max(0, math.floor(maxMag * 0.25)) then
			state.nextReloadAt = now + (tonumber(cfg.ReloadTime) or 2) + 1.2
			pcall(netFire, "GunReload", tool)
		end
	end

	function api.setConfig(key, value)
		if key == "armed" then
			if value == true then
				CFG.armed = true
				logCombat("ARM on")
				return true
			end
			CFG.armed = false
			CFG.enabled = false
			CFG.autoFire = false
			CFG.noRecoil = false
			CFG.noSpread = false
			CFG.fullAuto = false
			CFG.autoReload = false
			CFG.autoUnjam = false
			table.clear(state.shots)
			state.lastTarget = nil
			disarmTap("disarm")
			disarmConfigPatch("disarm")
			logCombat("ARM off")
			return false
		end
		-- Every active feature is opt-in: refuse while combat is not armed.
		if (key == "enabled" or key == "autoFire" or key == "autoReload" or key == "autoUnjam" or key == "noRecoil" or key == "noSpread" or key == "fullAuto") and value == true then
			if not requireArmed(key) then
				return false
			end
		end
		if key == "enabled" then
			CFG.enabled = value == true
			if CFG.enabled then
				installTap()
			else
				CFG.autoFire = false
				disarmTap("enabled_off")
			end
		elseif key == "autoFire" then
			if value == true and not CFG.enabled then
				logCombat("REFUSED action=autoFire reason=master_off")
				return false
			end
			CFG.autoFire = value == true
			if CFG.autoFire then
				installTap()
			end
		elseif key == "autoReload" or key == "autoUnjam" then
			-- No Net.Fire wrapper is installed for these: weaponUpkeepStep calls Net.Fire directly.
			CFG[key] = value == true
		elseif key == "noRecoil" or key == "noSpread" or key == "fullAuto" then
			CFG[key] = value == true
			if CFG[key] then
				installConfigPatch()
			elseif not (CFG.noRecoil or CFG.noSpread or CFG.fullAuto) then
				disarmConfigPatch("all_mods_off")
			end
		else
			CFG[key] = value
		end
		logCombat("ACTION key=" .. tostring(key) .. " value=" .. tostring(CFG[key]))
		return CFG[key]
	end

	function api.getConfig(key)
		return CFG[key]
	end

	function api.reequipGun()
		if not requireArmed("reequip") then
			return false
		end
		logCombat("ACTION reequip")
		local char = LocalPlayer.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local tool = char and char:FindFirstChildWhichIsA("Tool")
		if not (hum and tool) then
			return false
		end
		pcall(function()
			hum:UnequipTools()
		end)
		task.wait(0.3)
		if tool.Parent ~= char then
			pcall(function()
				hum:EquipTool(tool)
			end)
		end
		return true
	end

	function api.status()
		if not CFG.armed then
			return "combat: LOCKED - arm combat (explicit opt-in) first"
		end
		local char = LocalPlayer.Character
		local tool = char and char:FindFirstChildWhichIsA("Tool")
		local cfg = tool and getBaseConfig(tool)
		if not (tool and cfg) then
			return "combat: no gun equipped"
		end
		local mag = tonumber(tool:GetAttribute("Mag") or tool:GetAttribute("MagShown")) or -1
		local jam = if tool:GetAttribute("Jammed") == true then " JAMMED" else ""
		local tgt = state.lastTarget
		local tgtText = ""
		if tgt and tgt.player then
			tgtText = string.format(" | target %s %.0fm", tostring(tgt.player.Name), math.floor(tgt.dist or 0))
		end
		return string.format("%s mag=%d/%d%s%s", tool.Name, mag, tonumber(cfg.AmmoPerMag) or 0, jam, tgtText)
	end

	function api.cleanup(reason)
		CFG.enabled = false
		CFG.autoFire = false
		CFG.noRecoil = false
		CFG.noSpread = false
		CFG.fullAuto = false
		CFG.autoReload = false
		CFG.autoUnjam = false
		table.clear(state.shots)
		state.lastTarget = nil
		if state.hbConn then
			pcall(function() state.hbConn:Disconnect() end)
			state.hbConn = nil
		end
		for i = #state.lifeConns, 1, -1 do
			pcall(function() state.lifeConns[i]:Disconnect() end)
			state.lifeConns[i] = nil
		end
		disarmTap("cleanup")
		disarmConfigPatch("cleanup")
		CFG.armed = false
		logCombat("CLEANUP reason=" .. tostring(reason or "manual"))
	end

	function api.suspend(reason)
		-- Character loss: stop all dynamic combat and restore both shared-module fields,
		-- but keep the Heartbeat connection + armed flag so a deliberate re-toggle works.
		CFG.enabled = false
		CFG.autoFire = false
		CFG.autoReload = false
		CFG.autoUnjam = false
		CFG.noRecoil = false
		CFG.noSpread = false
		CFG.fullAuto = false
		table.clear(state.shots)
		state.lastTarget = nil
		disarmTap("suspend")
		disarmConfigPatch("suspend")
		logCombat("SUSPEND reason=" .. tostring(reason or "unknown"))
	end

	function api.isArmed()
		return CFG.armed == true
	end

	-- Stop combat on disconnect / kick / LocalPlayer removal. PlayerRemoving fires
	-- for the local player on a kick; AncestryChanged catches parent removal; a
	-- character loss suspends + restores wrappers without killing the Heartbeat.
	pcall(function()
		local trackLife = rawget(__ENV, "__m_track")
		local function addLife(c)
			if c then
				state.lifeConns[#state.lifeConns + 1] = c
				if type(trackLife) == "function" then trackLife(c) end
			end
		end
		addLife(Players.PlayerRemoving:Connect(function(plr)
			if plr == LocalPlayer then
				pcall(api.cleanup, "player_removing")
			end
		end))
		if LocalPlayer then
			addLife(LocalPlayer.AncestryChanged:Connect(function(_, parent)
				if parent == nil then
					pcall(api.cleanup, "ancestry_removed")
				end
			end))
			addLife(LocalPlayer.CharacterRemoving:Connect(function()
				if CFG.armed or state.tapReady or state.wrappedForTool ~= nil then
					pcall(api.suspend, "character_removing")
				end
			end))
		end
	end)

	-- Lazy install: no Net.Fire / GunConfig wrapper is placed while every combat
	-- toggle is OFF. setConfig() installs the matching tap on first opt-in.

	local track = rawget(__ENV, "__m_track")
	state.hbConn = RunService.Heartbeat:Connect(function()
		pcall(autoFireStep)
		pcall(weaponUpkeepStep)
	end)
	if type(track) == "function" and state.hbConn then
		track(state.hbConn)
	end

	return api
end)()

local extrasApi = (function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")

	local rewards = {
		enabled = false, -- default OFF
		lastGroupTry = -math.huge,
		lastTierTry = {},
		lastActionAt = 0,
		status = "off",
		claimedCount = 0,
	}

	local garage = {
		data = nil,
		eligible = {},
		idx = 1,
		fetchedAt = 0,
		lastAction = 0,
		status = "idle — press Refresh / Next",
	}

	-- Crypto bot state (v11 crypto guard + auto-buy / transfer / trail / max-hold).
	-- Master enabled=false by default: zero Phone_Memecoins calls while off.
	local crypto = {
		enabled = false,
		takeProfit = 35,
		stopLoss = 20,
		pollSeconds = 12,
		trailingEnabled = true,
		trailActivate = 10,
		trailDistance = 5,
		maxHoldMinutes = 60, -- 0 = disabled
		autoBuy = false,
		buyRank = 1, -- rank in Phone_Memecoins/Market Top list when buyTicker is empty
		buyAmount = 100,
		maxHoldings = 1,
		buyCooldownSeconds = 60,
		autoDeposit = false,
		autoWithdraw = false,
		withdrawReserve = 0,
		transferAmount = 500,
		buyTicker = "", -- profile/env only: exact ticker (e.g. "PEPE") to buy
		buyCoinId = "", -- profile/env only: exact coin id (skips Market lookup)
		busy = false,
		consecFails = 0,
		lastSell = {},
		failUntil = {},
		firstSeen = {},
		peakPnl = {},
		lastBuyAt = -math.huge,
		lastActionAt = -math.huge,
		marketCoins = {},
		marketAt = 0,
		marketTab = "Top",
		lastSkipReason = "",
		lastSkipLogAt = -math.huge,
		lastError = "none",
		autoSells = 0,
		autoBuys = 0,
		depositCount = 0,
		withdrawCount = 0,
		status = "off — 2% fee / market risk",
	}

	-- Optional per-account config: mior_profile_<uid>.json "crypto" block or
	-- getgenv().MIOR_CRYPTO = {...}. Sanitised/clamped here; no config = old defaults.
	do
		local pc = if type(MULTI) == "table" and type(MULTI.profile) == "table" then MULTI.profile.crypto else nil
		if type(pc) == "table" then
			local function pnum(key, lo, hi)
				local v = tonumber(pc[key])
				if v ~= nil and v == v then crypto[key] = math.clamp(v, lo, hi) end
			end
			if pc.enabled ~= nil then crypto.enabled = pc.enabled == true end
			if pc.trailingEnabled ~= nil then crypto.trailingEnabled = pc.trailingEnabled == true end
			if pc.autoBuy ~= nil then crypto.autoBuy = pc.autoBuy == true end
			if pc.autoDeposit ~= nil then crypto.autoDeposit = pc.autoDeposit == true end
			if pc.autoWithdraw ~= nil then crypto.autoWithdraw = pc.autoWithdraw == true end
			pnum("takeProfit", 5, 300)
			pnum("stopLoss", 2, 90)
			pnum("pollSeconds", 8, 60)
			pnum("trailActivate", 1, 100)
			pnum("trailDistance", 1, 50)
			pnum("maxHoldMinutes", 0, 1440)
			pnum("buyRank", 1, 20)
			pnum("buyAmount", 10, 250000)
			pnum("maxHoldings", 1, 20)
			pnum("buyCooldownSeconds", 10, 3600)
			pnum("withdrawReserve", 0, 1000000)
			pnum("transferAmount", 1, 250000)
			if type(pc.buyTicker) == "string" then crypto.buyTicker = string.upper((string.gsub(pc.buyTicker, "[%$%s]", ""))) end
			if type(pc.buyCoinId) == "string" then crypto.buyCoinId = pc.buyCoinId end
		end
	end

	local function getNet()
		local shared = ReplicatedStorage:FindFirstChild("Shared")
		local mod = shared and shared:FindFirstChild("Net")
		if not mod then return nil end
		local ok, net = pcall(require, mod)
		return if ok and type(net) == "table" then net else nil
	end

	local function getDataClient()
		local pkgs = ReplicatedStorage:FindFirstChild("Packages")
		local mod = pkgs and pkgs:FindFirstChild("DataService")
		if not mod then return nil end
		local ok, ds = pcall(require, mod)
		return if ok and type(ds) == "table" and type(ds.client) == "table" then ds.client else nil
	end

	local function getPlaytimeConfig()
		local shared = ReplicatedStorage:FindFirstChild("Shared")
		local mod = shared and shared:FindFirstChild("PlaytimeConfig")
		if not mod then return nil end
		local ok, pc = pcall(require, mod)
		return if ok and type(pc) == "table" then pc else nil
	end

	local function rewardsTick()
		if not rewards.enabled then
			rewards.status = "off"
			return
		end
		local net = getNet()
		local dc = getDataClient()
		local pc = getPlaytimeConfig()
		if not (net and dc and pc and type(net.Fire) == "function") then
			rewards.status = "waiting for Net/DataService"
			return
		end
		local now = os.clock()
		local okG, groupClaimed = pcall(function() return dc:get({ "GroupRewardClaimed" }) == true end)
		if not okG then return end
		if not groupClaimed then
			if now - rewards.lastGroupTry >= 60 then
				rewards.lastGroupTry = now
				rewards.lastActionAt = now
				pcall(net.Fire, "ClaimGroupReward")
				rewards.status = "group claim sent (60s retry)"
			else
				rewards.status = "group unclaimed (join Porch Games)"
			end
			return
		end
		local okP, pr = pcall(function() return dc:get({ "PlaytimeRewards" }) end)
		if not okP or type(pr) ~= "table" then
			rewards.status = "playtime state unavailable"
			return
		end
		local claimed = if type(pr.Claimed) == "table" then pr.Claimed else {}
		local seconds = tonumber(pr.Seconds) or 0
		local day = tonumber(pr.Day)
		local dayArg = if day and day > 0 then day else (if type(pc.today) == "function" then pc.today() else 1)
		local okR, list = pcall(pc.rewardsFor, dayArg)
		if not okR or type(list) ~= "table" then return end

		local count = 0
		local nextMin = nil
		for i = 1, #list do
			local tier = list[i]
			if claimed[tostring(i)] == true then
				count += 1
			else
				local reqSec = (tonumber(tier and tier.Minutes) or 0) * 60
				if seconds >= reqSec then
					if now - rewards.lastActionAt >= 0.7 and now - (rewards.lastTierTry[i] or -math.huge) >= 5 then
						rewards.lastActionAt = now
						rewards.lastTierTry[i] = now
						pcall(net.Fire, "ClaimPlaytimeReward", i)
						rewards.status = string.format("claiming tier %d (%d/%d)", i, count, #list)
						return
					end
				elseif not nextMin then
					nextMin = tonumber(tier and tier.Minutes)
				end
			end
		end
		rewards.claimedCount = count
		rewards.status = string.format(
			"group OK | %02d:%02d | %d/%d%s",
			math.floor(seconds / 60),
			math.floor(seconds % 60),
			count,
			#list,
			if nextMin then string.format(" | next %dm", nextMin) else " | all claimed"
		)
	end

	local function refreshGarage(force)
		local now = os.clock()
		if not force and garage.data and now - garage.fetchedAt < 10 then
			return true
		end
		local net = getNet()
		if not (net and type(net.Call) == "function") then
			garage.status = "Net.Call unavailable"
			return false
		end
		local ok, callOk, data = pcall(net.Call, "Phone_Garage/Vehicles")
		if not ok or callOk ~= true or type(data) ~= "table" then
			garage.status = "Garage/Vehicles failed"
			return false
		end
		garage.data = data
		garage.fetchedAt = now
		local eligible = {}
		local all = if type(data.vehicles) == "table" then data.vehicles else {}
		for _, v in ipairs(all) do
			if type(v) == "table" and type(v.plate) == "string" and #v.plate > 0
				and v.location ~= "out" and v.location ~= "impound" then
				eligible[#eligible + 1] = v
			end
		end
		garage.eligible = eligible
		if garage.idx > #eligible then garage.idx = 1 end
		local sel = eligible[garage.idx]
		garage.status = string.format(
			"%d eligible / %d cars | valet=$%d%s",
			#eligible,
			#all,
			tonumber(data.price) or 0,
			if sel then string.format(" | %s (%s)", tostring(sel.model or "?"), tostring(sel.plate)) else ""
		)
		return true
	end

	local function garageCycle()
		if not refreshGarage(false) or #garage.eligible == 0 then return end
		garage.idx = (garage.idx % #garage.eligible) + 1
		local sel = garage.eligible[garage.idx]
		garage.status = string.format(
			"selected %d/%d: %s (%s) [%s]",
			garage.idx, #garage.eligible, tostring(sel.model or "?"), tostring(sel.plate), tostring(sel.location or "?")
		)
	end

	local function garageValet()
		if os.clock() - garage.lastAction < 2 then return end
		if not refreshGarage(true) then return end
		if not (garage.data and garage.data.valet == true) then
			garage.status = "valet disabled on this server"
			return
		end
		local sel = garage.eligible[garage.idx]
		if not sel then
			garage.status = "no eligible car (all out/impound)"
			return
		end
		local net = getNet()
		if not net then return end
		garage.lastAction = os.clock()
		local ok, callOk = pcall(net.Call, "Phone_Garage/Valet", { plate = sel.plate })
		garage.status = if ok and callOk == true then "valet requested: " .. sel.plate else "valet rejected"
		task.delay(1.8, function() pcall(refreshGarage, true) end)
	end

	local function garageToggleLock()
		if os.clock() - garage.lastAction < 2 then return end
		if not refreshGarage(false) then return end
		local sel = garage.eligible[garage.idx]
		if not sel then return end
		local net = getNet()
		if not net then return end
		garage.lastAction = os.clock()
		local wantLock = not (sel.locked == true)
		local ok, callOk = pcall(net.Call, "Phone_Garage/SetLocked", { plate = sel.plate, locked = wantLock })
		garage.status = if ok and callOk == true then (if wantLock then "locked " else "unlocked ") .. sel.plate else "lock failed"
		task.delay(0.8, function() pcall(refreshGarage, true) end)
	end

	local function garageLocate()
		if os.clock() - garage.lastAction < 2 then return end
		if not refreshGarage(false) then return end
		local sel = garage.eligible[garage.idx]
		if not sel then return end
		local net = getNet()
		if not net then return end
		garage.lastAction = os.clock()
		local ok, callOk, pos = pcall(net.Call, "Phone_Garage/Find", { plate = sel.plate })
		if ok and callOk == true and type(pos) == "table" and type(pos.x) == "number" and type(pos.y) == "number" then
			pcall(function()
				local wp = require(
					LocalPlayer:WaitForChild("PlayerScripts")
						:WaitForChild("Phone_System")
						:WaitForChild("Controllers")
						:WaitForChild("WaypointController")
				)
				if type(wp.Set) == "function" then
					wp.Set(Vector2.new(pos.x, pos.y))
				end
			end)
			garage.status = string.format("waypoint set for %s (%.0f, %.0f)", sel.plate, pos.x, pos.y)
		else
			garage.status = "locate failed"
		end
	end

	local function cryptoLog(msg)
		pcall(mlog, "CRYPTO_" .. tostring(msg))
	end

	local function cryptoNotify()
		if type(notifyStatusChanged) == "function" then pcall(notifyStatusChanged) end
	end

	-- Phone_Memecoins endpoints (verified in Phone_System.Apps.Crypto, cached source):
	--   Portfolio {}                         -> (true, {holdings, balance})
	--   Wallet {}                            -> (true, {balance, cash, room})
	--   Deposit {amount=int}                 -> (true, {balance,...})   bank -> crypto
	--   Withdraw {amount=int}                -> (true, {balance,...})   crypto -> bank
	--   Market {tab="Top"|"Trending"|"New"}  -> (true, {coins, balance})
	--   Search {query=string}                -> (true, {coins, balance})
	--   Buy {id=coin.id, amount=int 10..250000} -> (true, {tokens, ticker,...})
	--   Sell {id=coin.id, part=1}            -> (true, {paid, ticker,...}) (part=1 is Sell all)
	-- Shared.Net.Call returns the server's (ok, payload) pair; pcall adds one flag.
	local function cryptoCall(name, args)
		local net = getNet()
		if not (net and type(net.Call) == "function") then
			return false, "Net.Call unavailable"
		end
		-- No-arg endpoints (Portfolio, Wallet, Crypto/Get) must be called with zero
		-- extra args, not with an explicit nil: Shared.Net counts select("#", ...).
		local ok, callOk, data
		if args == nil then
			ok, callOk, data = pcall(net.Call, name)
		else
			ok, callOk, data = pcall(net.Call, name, args)
		end
		if not ok then
			return false, "call_error:" .. tostring(callOk)
		end
		if callOk ~= true then
			return false, tostring(callOk) .. ":" .. tostring(data)
		end
		return true, data
	end

	-- Serialise writes: wait >= 1.2 s after any mutation before the next one.
	-- Reads (Portfolio/Market/Wallet) are not gated. One tick runs at a time.
	local function cryptoGate()
		local since = os.clock() - (crypto.lastActionAt or -math.huge)
		if since < 1.2 then
			task.wait(1.2 - since)
		end
		crypto.lastActionAt = os.clock()
	end

	local function cryptoLogSkip(reason)
		local now = os.clock()
		if crypto.lastSkipReason ~= reason or now - (crypto.lastSkipLogAt or -math.huge) >= 120 then
			crypto.lastSkipReason = reason
			crypto.lastSkipLogAt = now
			cryptoLog("SKIP " .. tostring(reason))
		end
	end

	-- Pure exit decision: returns reason string or nil, plus pnl and trailing peak.
	local function cryptoExitReason(h, now, st)
		local value = tonumber(h.value) or 0
		local invested = tonumber(h.invested) or 0
		local amount = tonumber(h.amount) or 0
		local id = h.id
		if id == nil or amount <= 0 or invested <= 0 or value <= 0 then
			return nil, nil, nil
		end
		local pnl = (value - invested) / invested * 100
		if st.firstSeen[id] == nil then
			st.firstSeen[id] = now
		end
		local peak = st.peakPnl[id]
		if peak == nil or pnl > peak then
			peak = pnl
			st.peakPnl[id] = peak
		end
		if pnl >= st.takeProfit then
			return string.format("TP pnl=%.2f%% target=+%d%%", pnl, math.floor(st.takeProfit)), pnl, peak
		end
		if pnl <= -st.stopLoss then
			return string.format("SL pnl=%.2f%% limit=-%d%%", pnl, math.floor(st.stopLoss)), pnl, peak
		end
		if st.trailingEnabled and peak >= st.trailActivate and pnl <= peak - st.trailDistance then
			return string.format("TRAIL pnl=%.2f%% peak=%.2f%% giveback=%dpts", pnl, peak, math.floor(st.trailDistance)), pnl, peak
		end
		if st.maxHoldMinutes > 0 and (now - st.firstSeen[id]) >= st.maxHoldMinutes * 60 then
			return string.format("MAXHOLD age=%dm pnl=%.2f%%", math.floor((now - st.firstSeen[id]) / 60), pnl), pnl, peak
		end
		return nil, pnl, peak
	end

	local function cryptoFetchMarket(force)
		local now = os.clock()
		if not force and #crypto.marketCoins > 0 and now - crypto.marketAt < 30 then
			return crypto.marketCoins
		end
		local ok, data = cryptoCall("Phone_Memecoins/Market", { tab = crypto.marketTab })
		if ok and type(data) == "table" and type(data.coins) == "table" then
			crypto.marketCoins = data.coins
			crypto.marketAt = now
			return crypto.marketCoins
		end
		return nil, tostring(data)
	end

	local function cryptoNormalizeTicker(s)
		return string.upper((string.gsub(tostring(s or ""), "[%$%s]", "")))
	end

	local function cryptoFindTicker(coins, want)
		for _, c in ipairs(coins) do
			if type(c) == "table" and c.id ~= nil and cryptoNormalizeTicker(c.ticker) == want then
				return c
			end
		end
		return nil
	end

	local function cryptoResolveCoin()
		if type(crypto.buyCoinId) == "string" and crypto.buyCoinId ~= "" then
			return { id = crypto.buyCoinId, ticker = if crypto.buyTicker ~= "" then crypto.buyTicker else "custom" }
		end
		local want = cryptoNormalizeTicker(crypto.buyTicker)
		local coins, err = cryptoFetchMarket(false)
		if not coins then
			return nil, "market read failed (" .. tostring(err) .. ")"
		end
		if want ~= "" then
			local hit = cryptoFindTicker(coins, want)
			if not hit then
				local sOk, sData = cryptoCall("Phone_Memecoins/Search", { query = want })
				if sOk and type(sData) == "table" and type(sData.coins) == "table" then
					hit = cryptoFindTicker(sData.coins, want)
				end
			end
			if hit then return hit end
			return nil, "ticker " .. want .. " not found in Top/Search"
		end
		local rank = math.floor(math.clamp(crypto.buyRank, 1, 20))
		local coin = coins[rank]
		if type(coin) == "table" and coin.id ~= nil then
			return coin
		end
		return nil, string.format("Top rank %d unavailable (%d coins)", rank, #coins)
	end

	local function cryptoDeposit(amount)
		if crypto.busy then
			crypto.status = "crypto busy — try again"
			return false
		end
		crypto.busy = true
		local success = false
		local ok, err = pcall(function()
			local amt = math.floor(tonumber(amount) or 0)
			if amt < 1 then
				crypto.status = "deposit: amount must be >= $1"
				return
			end
			cryptoGate()
			local dOk, dData = cryptoCall("Phone_Memecoins/Deposit", { amount = amt })
			if dOk then
				success = true
				crypto.depositCount += 1
				crypto.lastError = "none"
				local bal = if type(dData) == "table" then tonumber(dData.balance) else nil
				crypto.status = string.format("deposit $%d OK | balance=%s", amt, tostring((if bal then string.format("%.0f", bal) else "?")))
				cryptoLog(string.format("DEPOSIT ok amount=%d balance=%s manual=true", amt, tostring(bal)))
			else
				crypto.lastError = tostring(dData)
				crypto.status = "deposit failed: " .. tostring(dData)
				cryptoLog(string.format("DEPOSIT_FAIL amount=%d err=%s manual=true", amt, tostring(dData)))
			end
		end)
		if not ok then
			crypto.status = "deposit error: " .. tostring(err)
			crypto.lastError = tostring(err)
			cryptoLog("DEPOSIT_ERROR err=" .. tostring(err))
		end
		crypto.busy = false
		cryptoNotify()
		return success
	end

	local function cryptoWithdraw(amount)
		if crypto.busy then
			crypto.status = "crypto busy — try again"
			return false
		end
		crypto.busy = true
		local success = false
		local ok, err = pcall(function()
			local wOk, wData = cryptoCall("Phone_Memecoins/Wallet")
			if not wOk or type(wData) ~= "table" then
				crypto.lastError = tostring(wData)
				crypto.status = "withdraw: wallet read failed: " .. tostring(wData)
				return
			end
			local bal = tonumber(wData.balance) or 0
			local room = tonumber(wData.room) or 0
			local want = tonumber(amount) or 0
			local cap = if want > 0 then want else bal
			local amt = math.floor(math.min(cap, bal, room))
			if amt < 1 then
				crypto.status = string.format("withdraw skipped: balance=%.0f room=%.0f", bal, room)
				return
			end
			cryptoGate()
			local wdOk, wdData = cryptoCall("Phone_Memecoins/Withdraw", { amount = amt })
			if wdOk then
				success = true
				crypto.withdrawCount += 1
				crypto.lastError = "none"
				local nbal = if type(wdData) == "table" then tonumber(wdData.balance) else nil
				crypto.status = string.format("withdraw $%d OK | balance=%s", amt, tostring((if nbal then string.format("%.0f", nbal) else "?")))
				cryptoLog(string.format("WITHDRAW ok amount=%d balance=%s manual=true", amt, tostring(nbal)))
			else
				crypto.lastError = tostring(wdData)
				crypto.status = "withdraw failed: " .. tostring(wdData)
				cryptoLog(string.format("WITHDRAW_FAIL amount=%d err=%s manual=true", amt, tostring(wdData)))
			end
		end)
		if not ok then
			crypto.status = "withdraw error: " .. tostring(err)
			crypto.lastError = tostring(err)
			cryptoLog("WITHDRAW_ERROR err=" .. tostring(err))
		end
		crypto.busy = false
		cryptoNotify()
		return success
	end

	local function cryptoRefreshMarket()
		if crypto.busy then
			crypto.status = "crypto busy — try again"
			return false
		end
		crypto.busy = true
		local ok, err = pcall(function()
			local coins, mErr = cryptoFetchMarket(true)
			if not coins then
				crypto.status = "market read failed: " .. tostring(mErr)
				return
			end
			local labels = {}
			for i = 1, math.min(#coins, 5) do
				local c = coins[i]
				labels[#labels + 1] = string.format("#%d $%s", i, tostring((if type(c) == "table" then c.ticker else "?")))
			end
			crypto.status = "Top: " .. table.concat(labels, "  ") .. string.format(" | buy rank=%d", math.floor(crypto.buyRank))
			cryptoLog("MARKET " .. table.concat(labels, " "))
		end)
		if not ok then
			crypto.status = "market error: " .. tostring(err)
			cryptoLog("MARKET_ERROR err=" .. tostring(err))
		end
		crypto.busy = false
		cryptoNotify()
		return ok
	end

	local function cryptoTickInner()
		local okCall, data = cryptoCall("Phone_Memecoins/Portfolio")
		if not okCall or type(data) ~= "table" then
			crypto.consecFails += 1
			crypto.lastError = tostring(data or "portfolio_error")
			cryptoLog(string.format("PORTFOLIO_FAIL count=%d/3 err=%s", crypto.consecFails, tostring(data)))
			if crypto.consecFails >= 3 then
				crypto.enabled = false
				-- keep the UI master toggle in sync with the auto-disable
				if MiorUI and MiorUI.Widgets and MiorUI.Widgets.cryptoToggle then
					pcall(function() MiorUI.Widgets.cryptoToggle:Set(false) end)
				end
				crypto.status = "disabled after 3 Portfolio errors"
				cryptoLog("DISABLED reason=portfolio_errors n=3")
			else
				crypto.status = string.format("Portfolio error (%d/3): %s", crypto.consecFails, tostring(data))
			end
			return
		end
		crypto.consecFails = 0
		crypto.lastError = "none"
		local holdings = if type(data.holdings) == "table" then data.holdings else {}
		local balance = tonumber(data.balance) or 0
		local now = os.clock()
		local heldCount = #holdings
		local live = {}
		for _, h in ipairs(holdings) do
			if type(h) == "table" and h.id ~= nil then live[h.id] = true end
		end
		for id in pairs(crypto.firstSeen) do
			if not live[id] then crypto.firstSeen[id] = nil end
		end
		for id in pairs(crypto.peakPnl) do
			if not live[id] then crypto.peakPnl[id] = nil end
		end
		for id in pairs(crypto.failUntil) do
			if not live[id] then crypto.failUntil[id] = nil end
		end

		-- 1) Auto-sell: TP / SL / trailing / max hold. Max two sells per tick.
		local sellsThisTick = 0
		local soldThisTick = false
		local saleProceeds = 0
		for _, h in ipairs(holdings) do
			if sellsThisTick >= 2 then break end
			if type(h) == "table" and h.id ~= nil then
				local id = h.id
				local ageSinceSell = now - (crypto.lastSell[id] or -math.huge)
				if (crypto.failUntil[id] or 0) < now and ageSinceSell >= 20 then
					local reason, pnl, peak = cryptoExitReason(h, now, crypto)
					if reason then
						crypto.lastSell[id] = os.clock()
						cryptoGate()
						local sOk, sData = cryptoCall("Phone_Memecoins/Sell", { id = id, part = 1 })
						if sOk then
							local paid = if type(sData) == "table" then tonumber(sData.paid) or 0 else 0
							crypto.autoSells += 1
							sellsThisTick += 1
							soldThisTick = true
							heldCount = math.max(0, heldCount - 1)
							if paid > 0 then
								balance += paid
								saleProceeds += paid
							end
							-- Fresh tracking on re-entry; a sale resets the auto-buy cooldown.
							crypto.firstSeen[id] = nil
							crypto.peakPnl[id] = nil
							crypto.lastBuyAt = os.clock()
							cryptoLog(string.format("SELL ok id=%s ticker=%s %s pnl=%.2f%% peak=%.2f%% paid=%.0f sells=%d",
								tostring(id), tostring(h.ticker or "?"), reason, pnl or 0, peak or 0, paid, crypto.autoSells))
						else
							crypto.failUntil[id] = os.clock() + 30
							crypto.lastError = tostring(sData)
							cryptoLog(string.format("SELL_FAIL id=%s ticker=%s %s err=%s backoff=30s",
								tostring(id), tostring(h.ticker or "?"), reason, tostring(sData)))
						end
						task.wait(1.0)
					end
				end
			end
		end

		-- 2) Auto-buy (DCA): opt-in, only below maxHoldings and after cooldown.
		local tickNow = os.clock()
		if crypto.autoBuy and heldCount < crypto.maxHoldings and (tickNow - crypto.lastBuyAt) >= crypto.buyCooldownSeconds then
			local coin, coinErr = cryptoResolveCoin()
			if coin then
				local want = math.floor(math.clamp(crypto.buyAmount, 10, 250000))
				if balance < want and crypto.autoDeposit then
					local wOk, wData = cryptoCall("Phone_Memecoins/Wallet")
					if wOk and type(wData) == "table" then
						balance = tonumber(wData.balance) or balance
						local cash = math.max(0, tonumber(wData.cash) or 0)
						local dep = math.floor(math.min(want - balance, cash))
						if dep >= 1 then
							cryptoGate()
							local dOk, dData = cryptoCall("Phone_Memecoins/Deposit", { amount = dep })
							if dOk then
								crypto.depositCount += 1
								if type(dData) == "table" and tonumber(dData.balance) then
									balance = tonumber(dData.balance)
								else
									balance += dep
								end
								cryptoLog(string.format("DEPOSIT ok amount=%d balance=%.0f auto=shortfall", dep, balance))
							else
								crypto.lastError = tostring(dData)
								cryptoLog(string.format("DEPOSIT_FAIL amount=%d err=%s auto=shortfall", dep, tostring(dData)))
							end
							task.wait(1.0)
						end
					else
						crypto.lastError = tostring(wData)
						cryptoLog("WALLET_FAIL err=" .. tostring(wData))
					end
				end
				if balance >= want then
					cryptoGate()
					local bOk, bData = cryptoCall("Phone_Memecoins/Buy", { id = coin.id, amount = want })
					if bOk then
						crypto.autoBuys += 1
						crypto.lastBuyAt = os.clock()
						crypto.lastSkipReason = ""
						local tokens = if type(bData) == "table" then tostring(bData.tokens) else "?"
						cryptoLog(string.format("BUY ok id=%s ticker=%s spend=%d tokens=%s buys=%d",
							tostring(coin.id), tostring(coin.ticker or "?"), want, tokens, crypto.autoBuys))
					else
						crypto.lastBuyAt = os.clock()
						crypto.lastError = tostring(bData)
						cryptoLog(string.format("BUY_FAIL id=%s ticker=%s spend=%d err=%s",
							tostring(coin.id), tostring(coin.ticker or "?"), want, tostring(bData)))
					end
					task.wait(1.0)
				else
					cryptoLogSkip(string.format("buy funds low balance=%.0f need=%d autoDeposit=%s", balance, want, tostring(crypto.autoDeposit)))
				end
			else
				cryptoLogSkip(coinErr or "no coin resolved")
			end
		end

		-- 3) Auto-withdraw: after a sell, sweep available balance (minus reserve) to bank.
		if crypto.autoWithdraw and soldThisTick then
			local wOk, wData = cryptoCall("Phone_Memecoins/Wallet")
			if wOk and type(wData) == "table" then
				local bal = tonumber(wData.balance) or 0
				local room = tonumber(wData.room) or 0
				local reserve = math.max(0, tonumber(crypto.withdrawReserve) or 0)
				-- Sweep at most this tick's sale proceeds: pre-existing crypto balance stays put.
				local amt = math.floor(math.min(bal - reserve, room, saleProceeds))
				if amt >= 1 then
					cryptoGate()
					local wdOk, wdData = cryptoCall("Phone_Memecoins/Withdraw", { amount = amt })
					if wdOk then
						crypto.withdrawCount += 1
						if type(wdData) == "table" and tonumber(wdData.balance) then
							balance = tonumber(wdData.balance)
						else
							balance -= amt
						end
						cryptoLog(string.format("WITHDRAW ok amount=%d balance=%.0f auto=after_sell", amt, balance))
					else
						crypto.lastError = tostring(wdData)
						cryptoLog(string.format("WITHDRAW_FAIL amount=%d err=%s auto=after_sell", amt, tostring(wdData)))
					end
					task.wait(1.0)
				else
					cryptoLogSkip(string.format("withdraw skipped balance=%.0f room=%.0f reserve=%.0f", bal, room, reserve))
				end
			else
				crypto.lastError = tostring(wData)
				cryptoLog("WALLET_FAIL err=" .. tostring(wData))
			end
		end

		local st = {}
		st[#st + 1] = string.format("watching %d", heldCount)
		st[#st + 1] = string.format("TP +%d%% / SL -%d%%", math.floor(crypto.takeProfit), math.floor(crypto.stopLoss))
		if crypto.trailingEnabled then
			st[#st + 1] = string.format("trail %dpts after +%d%%", math.floor(crypto.trailDistance), math.floor(crypto.trailActivate))
		else
			st[#st + 1] = "trail off"
		end
		if crypto.maxHoldMinutes > 0 then
			st[#st + 1] = string.format("maxhold %dm", math.floor(crypto.maxHoldMinutes))
		end
		st[#st + 1] = string.format("sells=%d", crypto.autoSells)
		if crypto.autoBuy then
			local target = if crypto.buyCoinId ~= "" then crypto.buyCoinId elseif crypto.buyTicker ~= "" then "$" .. crypto.buyTicker else "Top#" .. tostring(math.floor(crypto.buyRank))
			st[#st + 1] = string.format("autobuy %s $%d buys=%d", target, math.floor(crypto.buyAmount), crypto.autoBuys)
			if crypto.autoDeposit then st[#st + 1] = "auto-deposit" end
		end
		if crypto.autoWithdraw then st[#st + 1] = "auto-withdraw" end
		if crypto.lastError ~= "none" then st[#st + 1] = "lastErr=" .. tostring(crypto.lastError) end
		crypto.status = table.concat(st, " | ")
	end

	local function cryptoTick()
		if not crypto.enabled or crypto.busy then
			if not crypto.enabled then crypto.status = "off — 2% fee / market risk" end
			return
		end
		crypto.busy = true
		local ok, err = pcall(cryptoTickInner)
		if not ok then
			crypto.lastError = tostring(err)
			crypto.status = "tick error: " .. tostring(err)
			cryptoLog("TICK_ERROR err=" .. tostring(err))
		end
		crypto.busy = false
		cryptoNotify()
	end

	local function sellLegacyCoins()
		if crypto.busy then
			crypto.status = "crypto busy — try again"
			return
		end
		crypto.busy = true
		local ok, err = pcall(function()
			local gOk, gData = cryptoCall("Phone_Crypto/Get")
			if not gOk or type(gData) ~= "table" or type(gData.coins) ~= "table" then
				crypto.status = "legacy Crypto/Get failed: " .. tostring(gData)
				cryptoLog("LEGACY_GET_FAIL err=" .. tostring(gData))
				return
			end
			local sold = 0
			for _, c in ipairs(gData.coins) do
				if type(c) == "table" and (tonumber(c.owned) or 0) > 0 and c.id ~= nil then
					cryptoGate()
					local sOk, sData = cryptoCall("Phone_Crypto/SellAll", { coin = c.id })
					if sOk then
						sold += 1
						cryptoLog(string.format("LEGACY_SELL ok id=%s sold=%d", tostring(c.id), sold))
					else
						cryptoLog(string.format("LEGACY_SELL_FAIL id=%s err=%s", tostring(c.id), tostring(sData)))
					end
					task.wait(1.0)
				end
			end
			crypto.status = "legacy sell-all complete: " .. tostring(sold) .. " coin(s)"
			cryptoLog("LEGACY_DONE sold=" .. tostring(sold))
		end)
		if not ok then
			crypto.status = "legacy sell error: " .. tostring(err)
			cryptoLog("LEGACY_ERROR err=" .. tostring(err))
		end
		crypto.busy = false
		cryptoNotify()
	end

	if crypto.enabled then
		crypto.status = "arming — reading portfolio (profile/env)"
		cryptoLog(string.format("ENABLED source=profile tp=%d sl=%d trail=%s activate=%d giveback=%d maxhold=%d autobuy=%s amount=%d rank=%d ticker=%s",
			math.floor(crypto.takeProfit), math.floor(crypto.stopLoss), tostring(crypto.trailingEnabled),
			math.floor(crypto.trailActivate), math.floor(crypto.trailDistance), math.floor(crypto.maxHoldMinutes),
			tostring(crypto.autoBuy), math.floor(crypto.buyAmount), math.floor(crypto.buyRank), tostring(crypto.buyTicker)))
	end

	-- Existing Auto Rewards loop (preserved verbatim from main v11).
	task.spawn(function()
		while uiAlive do
			task.wait(1.2)
			if rewards.enabled then pcall(rewardsTick) end
		end
	end)

	-- Crypto loop: independent of the AFK controller/pause state, so it keeps
	-- watching while Golden/Potato/Box runs. Per-user poll phase spreads 10 accounts.
	task.spawn(function()
		local uidNum = tonumber(tostring(MULTI.uid)) or 0
		task.wait(1.5 + (uidNum % 11) * 0.9)
		while uiAlive do
			if crypto.enabled then
				pcall(cryptoTick)
				task.wait(math.clamp(tonumber(crypto.pollSeconds) or 12, 8, 60))
			else
				-- Disabled = zero remote calls; short local sleep only so enabling reacts fast.
				task.wait(1.5)
			end
		end
	end)

	local function readWallet()
		local out = {}
		local wOk, wData = cryptoCall("Phone_Memecoins/Wallet")
		if wOk and type(wData) == "table" then
			if wData.balance ~= nil then out.crypto = tonumber(wData.balance) or 0 end
			if wData.cash ~= nil then out.bank = tonumber(wData.cash) or 0 end
			if wData.room ~= nil then out.room = tonumber(wData.room) or 0 end
			out.cryptoOk = true
			out.bankOk = wData.cash ~= nil
		else
			out.cryptoErr = tostring(wData)
			out.bankErr = tostring(wData)
		end
		local pOk, pData = cryptoCall("Phone_Memecoins/Portfolio")
		if pOk and type(pData) == "table" then
			if out.crypto == nil and pData.balance ~= nil then out.crypto = tonumber(pData.balance) or 0 end
			local holdingsValue, holdingCount = 0, 0
			for _, h in ipairs(if type(pData.holdings) == "table" then pData.holdings else {}) do
				if type(h) == "table" then
					holdingsValue += tonumber(h.value) or 0
					holdingCount += 1
				end
			end
			out.holdings = holdingsValue
			out.holdCount = holdingCount
			out.portfolioOk = true
		else
			out.portfolioErr = tostring(pData)
		end
		return out
	end

	return {
		rewards = rewards,
		garage = garage,
		crypto = crypto,
		refreshGarage = refreshGarage,
		garageCycle = garageCycle,
		garageValet = garageValet,
		garageToggleLock = garageToggleLock,
		garageLocate = garageLocate,
		sellLegacyCoins = sellLegacyCoins,
		depositCrypto = cryptoDeposit,
		withdrawCrypto = cryptoWithdraw,
		refreshCryptoMarket = cryptoRefreshMarket,
		readWallet = readWallet,
		cleanup = function()
			rewards.enabled = false
			crypto.enabled = false
			crypto.status = "off — 2% fee / market risk"
		end,
	}
end)()

local goldenApi = (function()
	local cfg = {
		enabled = false,
		desired = 12,
		produced = 0,
		phase = "idle",
		autoBuyEnabled = true,
		storeRouteReady = true,
		shopOpen = false,
		maxSlots = 6,
		largeSlots = 0,
		regularSlots = 0,
		siteCount = 0,
		emptySoil = 0,
		placedLarge = 0,
		placedRegular = 0,
		lastPlan = nil,
		lastBuy = "none",
		lastRefreshAt = 0,
		lastError = "none",
	}

	-- FarmingConfig.Stove.Fries:
	-- regular: 2 potatoes + 1 oil -> 1 GF (golden 120.0-157.5s, burn 187.5s)
	-- large:   4 potatoes + 1 oil -> 2 GF (golden 180.0-236.25s, burn 281.25s)
	local REGULAR_FRY = 150
	local LARGE_FRY = 150 * 1.5
	local PRICES = {
		seed = 800,
		oil = 60,
		regularPot = 150,
		largePot = 500,
		soil = 350,
		water = 10,
	donut = 20,
		planter = 6500,
	}
	local ITEM = {
		golden = "Golden Fries",
		potato = "Potato",
		seed = "Potato Seed",
		oil = "Cooking Oil",
		regularPot = "Cooking Pot",
		largePot = "Large Cooking Pot",
		soil = "Soil",
		water = "Water",
		planter = "Planter",
	}

	local state = { main = nil, side = nil, title = nil, config = nil, conns = {}, syncAt = 0 }
	local rs = game:GetService("ReplicatedStorage")

	local function onInventory(main, side, title)
		if type(main) == "table" then state.main = main end
		if type(side) == "table" then state.side = side end
		if title ~= nil then state.title = title end
		state.syncAt = os.clock()
	end

	-- Guard against mistaking an unrelated RPC return table for an inventory
	-- snapshot (MoveItem etc. may return status tables).
	local function looksLikeInventory(t)
		if type(t) ~= "table" then return false end
		if t.IsShop == true or t.Controls ~= nil or t.Back ~= nil then return true end
		for k in pairs(t) do
			if type(k) == "string" and (string.match(k, "^M%d+$") or string.match(k, "^S%d+$")) then return true end
		end
		return false
	end

	-- Passive listener: the server broadcasts (main, side, title) on every inventory
	-- change (InventorySync) and when the shop/bag UI is opened (InventoryOpen).
	local function connectSync()
		local net = rs:FindFirstChild("Net")
		if not net then return end
		for _, name in ipairs({ "InventorySync", "InventoryOpen" }) do
			if not state.conns[name] then
				local ev = net:FindFirstChild(name)
				if ev and ev:IsA("RemoteEvent") then
					local ok, conn = pcall(function()
						return ev.OnClientEvent:Connect(function(a, b, c)
							onInventory(a, b, c)
						end)
					end)
					if ok and conn then
						state.conns[name] = conn
						local trackSync = rawget(__ENV, "__m_track")
						if type(trackSync) == "function" then trackSync(conn) end
					end
				end
			end
		end
	end

	local function inventoryRemote()
		local net = rs:FindFirstChild("Net")
		local remote = net and net:FindFirstChild("Inventory")
		if remote and remote:IsA("RemoteFunction") then return remote end
		return nil
	end

	-- Exactly the RemoteFunction the game's Inventory client invokes via Net.Call.
	local function callInventory(action, payload)
		local remote = inventoryRemote()
		if not remote then return nil, "INVENTORY_REMOTE_MISSING" end
		local ok, a, b, c = pcall(function()
			return remote:InvokeServer(action, payload)
		end)
		if not ok then return nil, tostring(a) end
		if looksLikeInventory(a) or looksLikeInventory(b) then
			onInventory(a, if type(b) == "table" then b else nil, c)
		end
		return a, b, c
	end

	local function callShopBag(shopId)
		local net = rs:FindFirstChild("Net")
		local rf = net and net:FindFirstChild("ShopBag")
		if not rf or not rf:IsA("RemoteFunction") then return nil, "SHOPBAG_REMOTE_MISSING" end
		local ok, a, b, c = pcall(function()
			return rf:InvokeServer(shopId)
		end)
		if not ok then return nil, tostring(a) end
		-- Depending on the build, ShopBag either fires InventoryOpen (listener)
		-- or returns the bag tables directly; support both.
		if looksLikeInventory(a) or looksLikeInventory(b) then
			onInventory(a, if type(b) == "table" then b else nil, c)
		end
		return a, b, c
	end

	local function readCounts()
		local counts = {}
		local main = state.main
		if type(main) == "table" then
			for slot, item in pairs(main) do
				if type(slot) == "string" and string.sub(slot, 1, 1) == "M" and type(item) == "table" and type(item.Name) == "string" then
					counts[item.Name] = (counts[item.Name] or 0) + (tonumber(item.Count) or 0)
				end
			end
		end
		return counts
	end

	local function readMain()
		return state.main
	end

	local function readShop()
		local side = state.side
		local slots, controls, isShop = {}, nil, false
		if type(side) == "table" then
			isShop = side.IsShop == true
			controls = side.Controls
			for slot, item in pairs(side) do
				if type(slot) == "string" and string.sub(slot, 1, 1) == "S" and type(item) == "table" and type(item.Name) == "string" then
					table.insert(slots, {
						slot = slot,
						name = item.Name,
						price = tonumber(item.Price) or 0,
						stock = tonumber(item.Stock),
						count = tonumber(item.Count) or 1,
						index = tonumber(string.match(slot, "%d+")) or 0,
					})
				end
			end
			table.sort(slots, function(a, b)
				return a.index < b.index
			end)
		end
		return slots, controls, isShop
	end

	-- Cash HUD: PlayerGui.Main.UI.Main.Cash.Value (a ValueBase or numeric TextLabel).
	-- Falls back to the "Cash" stack in the inventory snapshot. Returns nil if unknown.
	local function readCash()
		local playerGui = LocalPlayer:FindFirstChild("PlayerGui")
		if playerGui then
			local ok, value = pcall(function()
				local mainGui = playerGui:FindFirstChild("Main")
				local ui = mainGui and mainGui:FindFirstChild("UI")
				local main2 = ui and ui:FindFirstChild("Main")
				local cash = main2 and main2:FindFirstChild("Cash")
				if cash then
					local node = cash
					if not (node:IsA("ValueBase") or node:IsA("TextLabel") or node:IsA("TextBox")) then
						node = node:FindFirstChild("Value", true)
							or node:FindFirstChildWhichIsA("TextLabel", true)
							or node:FindFirstChildWhichIsA("ValueBase", true)
					end
					if node and node:IsA("ValueBase") then return tonumber(node.Value) end
					if node and (node:IsA("TextLabel") or node:IsA("TextBox")) then
						local digits = string.gsub(tostring(node.Text), "[^%d]", "")
						if #digits > 0 then return tonumber(digits) end
					end
				end
				return nil
			end)
			if ok and type(value) == "number" then return value end
			local ok2, value2 = pcall(function()
				for _, d in ipairs(playerGui:GetDescendants()) do
					if d.Name == "Cash" then
						if d:IsA("ValueBase") then
							local n = tonumber(d.Value)
							if n then return n end
						else
							local node = d:FindFirstChild("Value", true) or d:FindFirstChildWhichIsA("TextLabel", true)
							if node and node:IsA("ValueBase") then
								local n = tonumber(node.Value)
								if n then return n end
							elseif node and (node:IsA("TextLabel") or node:IsA("TextBox")) and string.find(tostring(node.Text), "$", 1, true) then
								local digits = string.gsub(tostring(node.Text), "[^%d]", "")
								if #digits > 0 then return tonumber(digits) end
							end
						end
					end
				end
				return nil
			end)
			if ok2 and type(value2) == "number" then return value2 end
		end
		local counts = readCounts()
		if counts["Cash"] ~= nil then return tonumber(counts["Cash"]) end
		return nil
	end

	local function maxMainSlots()
		local cfgTbl = state.config
		if type(cfgTbl) == "table" and type(cfgTbl.Advanced) == "table" and type(cfgTbl.Advanced.Settings) == "table" then
			local s = cfgTbl.Advanced.Settings
			local n = tonumber(s.PlayerSlots) or tonumber(s.Slots)
			if n and n > 0 then return n end
		end
		return 30
	end

	local function findMainSlot(itemName)
		local main = state.main
		if type(main) ~= "table" then return nil end
		local maxSlots = maxMainSlots()
		for i = 1, maxSlots do
			local item = main["M" .. i]
			if type(item) == "table" and item.Name == itemName then return "M" .. i end
		end
		return nil
	end

	-- Read the full inventory through the game's own Inventory RemoteFunction
	-- (GetConfig then OpenInventory/CloseInventory), the same calls the Inventory UI
	-- makes when the backpack is opened. Non-destructive: it does not move items.
	local function refreshInventory()
		connectSync()
		local remote = inventoryRemote()
		if not remote then return readCounts(), "INVENTORY_REMOTE_MISSING" end
		if not state.config then
			local ok, res = pcall(function() return remote:InvokeServer("GetConfig") end)
			if ok and type(res) == "table" then state.config = res end
		end
		local key = nil
		local cfgTbl = state.config
		if type(cfgTbl) == "table" and type(cfgTbl.Advanced) == "table" and type(cfgTbl.Advanced.Settings) == "table" then
			key = cfgTbl.Advanced.Settings.MainKeybind
		end
		local keys = {}
		if key ~= nil then table.insert(keys, key) end
		table.insert(keys, "Tab")
		table.insert(keys, "Backpack")
		for _, k in ipairs(keys) do
			local ok, main, side, title = pcall(function()
				return remote:InvokeServer("OpenInventory", { Key = k })
			end)
			if ok and type(main) == "table" then
				onInventory(main, type(side) == "table" and side or nil, title)
				pcall(function() remote:InvokeServer("CloseInventory", {}) end)
				cfg.lastRefreshAt = os.clock()
				return readCounts(), nil
			end
			task.wait(0.12)
		end
		if type(state.main) == "table" then
			cfg.lastRefreshAt = os.clock()
			return readCounts(), nil
		end
		return {}, "INVENTORY_READ_FAILED"
	end

	local function sum(counts, key)
		return tonumber(counts and counts[key]) or 0
	end

	-- Pure material planner. `opts` (all optional):
	--   inv = counts table, placedLarge, placedRegular, emptySoil, siteCount, planted,
	--   hasWaterTool, cash.
	-- Returns both the plan badge summary and every deficit used by the buyer.
	local function computePlan(desired, largeSlots, regularSlots, opts)
		opts = type(opts) == "table" and opts or {}
		local target = math.clamp(math.floor((tonumber(desired) or 12) + 0.5), 1, 999)
		local lSlots = math.max(0, math.floor(tonumber(largeSlots) or 0))
		local rSlots = math.max(0, math.floor(tonumber(regularSlots) or 0))
		if lSlots == 0 and rSlots == 0 then
			lSlots = 6
		end
		local inv = type(opts.inv) == "table" and opts.inv or readCounts()
		local placedLarge = math.max(0, math.floor(tonumber(opts.placedLarge or cfg.placedLarge) or 0))
		local placedRegular = math.max(0, math.floor(tonumber(opts.placedRegular or cfg.placedRegular) or 0))
		local emptySoil = math.max(0, math.floor(tonumber(opts.emptySoil or cfg.emptySoil) or 0))
		local siteCount = math.max(0, math.floor(tonumber(opts.siteCount or cfg.siteCount) or 0))
		local planted = math.max(0, math.floor(tonumber(opts.planted) or 0))
		local cash = tonumber(opts.cash)

		local invLarge = sum(inv, ITEM.largePot)
		local invRegular = sum(inv, ITEM.regularPot)
		local invSeed = sum(inv, ITEM.seed)
		local invOil = sum(inv, ITEM.oil)
		local invPotato = sum(inv, ITEM.potato)
		local invSoil = sum(inv, ITEM.soil)
		local invWater = sum(inv, ITEM.water)
		local invDonut = sum(inv, "Donut")

		-- Exact target: odd remainder uses a regular pot (1 GF); large pots only come in pairs.
		local regularTarget = if (target % 2 == 1 and rSlots > 0) then 1 else 0
		local largeTarget = math.min(lSlots, math.ceil((target - regularTarget) / 2))
		local largeHave = math.min(lSlots, placedLarge + invLarge)
		local needLargePots = math.max(0, largeTarget - largeHave)
		local regularHave = math.min(rSlots, placedRegular + invRegular)
		local needRegularPots = math.max(0, regularTarget - regularHave)
		local effectiveLarge = math.min(largeTarget, lSlots, largeHave + needLargePots)
		local effectiveRegular = math.min(regularTarget, rSlots, regularHave + needRegularPots)

		-- Batches & Oil: 1 Cooking Oil per pot batch.
		-- Large Cooking Pot: 4 potatoes + 1 oil -> 2 Golden Fries (3 min / 180s).
		-- Regular Cooking Pot: 2 potatoes + 1 oil -> 1 Golden Fries (2 min / 120s).
		local perCycle = 2 * effectiveLarge + effectiveRegular
		if perCycle <= 0 then perCycle = 1 end
		local fullCycles = math.floor(target / perCycle)
		local rem = target - fullCycles * perCycle
		local lastLarge = 0
		local lastRegular = 0
		if rem > 0 then
			lastLarge = math.min(effectiveLarge, math.ceil(rem / 2))
			lastRegular = math.min(effectiveRegular, math.max(0, rem - 2 * lastLarge))
		end
		local largeBatches = fullCycles * effectiveLarge + lastLarge
		local regularBatches = fullCycles * effectiveRegular + lastRegular
		local batches = largeBatches + regularBatches
		local oilNeed = math.max(0, batches - invOil)

		-- Exact potatoes needed for the planned pot batches.
		local potatoesNeeded = largeBatches * 4 + regularBatches * 2

		-- Farming yield: 1 Soil + 1 Potato Seed + inf Water yields 2-6 potatoes per harvest.
		-- Plan conservatively on the 2-potato minimum so we never run short on bad RNG,
		-- without over-buying soil for unused empty planters.
		local missingPotatoes = math.max(0, potatoesNeeded - invPotato - planted * 2)
		local plantsNeeded = if missingPotatoes > 0 then math.ceil(missingPotatoes / 2) else 0
		local seedNeed = math.max(0, plantsNeeded - invSeed)

		-- Soil: 1 Soil per new plant (minus planters that already have soil ready for seeds).
		local readySoil = math.max(0, math.floor(tonumber(opts.readySoil) or 0))
		local soilNeed = math.max(0, math.max(0, plantsNeeded - readySoil) - invSoil)

		-- Water: 1 Water tool is infinite for watering all plants, plus 3 extra for drinking.
		local waterHave = invWater + (if opts.hasWaterTool == true then 1 else 0)
		local waterNeed = math.max(0, 4 - waterHave)
		-- Food stock scales with cash: 3 / 6 / 9 / 10 donuts; eat below 30.
		local foodWant = if (cash or 0) >= 10000 then 10 elseif (cash or 0) >= 6000 then 9 elseif (cash or 0) >= 3000 then 6 else 3
		local donutNeed = math.max(0, foodWant - invDonut)
		local cycles = fullCycles + (if rem > 0 then 1 else 0)
		if cycles < 1 then cycles = 1 end

		local cost = seedNeed * PRICES.seed
			+ oilNeed * PRICES.oil
			+ needLargePots * PRICES.largePot
			+ needRegularPots * PRICES.regularPot
			+ soilNeed * PRICES.soil
			+ waterNeed * PRICES.water
			+ donutNeed * PRICES.donut
		local recurringCost = seedNeed * PRICES.seed + oilNeed * PRICES.oil

		local parts = {
			string.format("%d GF", target),
			string.format("%dL/%dR", effectiveLarge, effectiveRegular),
			string.format("seeds %d", seedNeed),
			string.format("oil %d", oilNeed),
			string.format("pots %dL/%dR", needLargePots, needRegularPots),
		}
		if soilNeed > 0 then table.insert(parts, string.format("soil %d", soilNeed)) end
		if waterNeed > 0 then table.insert(parts, string.format("water %d", waterNeed)) end
		if donutNeed > 0 then table.insert(parts, string.format("donut %d", donutNeed)) end
		table.insert(parts, string.format("~$%.1fk", cost / 1000))
		local summary = table.concat(parts, " | ")

		return {
			target = target,
			largeSlots = lSlots,
			regularSlots = rSlots,
			yieldPerCycle = 2 * effectiveLarge + effectiveRegular,
			largeTarget = largeTarget,
			regularTarget = regularTarget,
			effectiveLarge = effectiveLarge,
			effectiveRegular = effectiveRegular,
			placedLarge = placedLarge,
			placedRegular = placedRegular,
			emptySoil = emptySoil,
			siteCount = siteCount,
			planted = planted,
			cycles = cycles,
			batches = batches,
			potatoesNeeded = potatoesNeeded,
			seeds = seedNeed,
			seedNeed = seedNeed,
			oil = oilNeed,
			oilNeed = oilNeed,
			needLargePots = needLargePots,
			needRegularPots = needRegularPots,
			needSoil = soilNeed,
			needWater = waterNeed,
			needDonuts = donutNeed,
			needPotatoes = math.max(0, potatoesNeeded - invPotato),
			cost = cost,
			recurringCost = recurringCost,
			cash = cash,
			affordable = if cash ~= nil then cash >= cost else nil,
			regularGolden = { REGULAR_FRY * 0.8, REGULAR_FRY * 1.05, REGULAR_FRY * 1.25 },
			largeGolden = { LARGE_FRY * 0.8, LARGE_FRY * 1.05, LARGE_FRY * 1.25 },
			summary = summary,
		}
	end

	local function planSummary()
		local p = computePlan(cfg.desired, cfg.largeSlots or cfg.maxSlots or 6, cfg.regularSlots or 0)
		return p.summary
	end

	local function setGarageLayout(large, regular)
		cfg.largeSlots = math.max(0, math.floor(tonumber(large) or 0))
		cfg.regularSlots = math.max(0, math.floor(tonumber(regular) or 0))
		cfg.maxSlots = math.max(1, cfg.largeSlots + cfg.regularSlots)
	end

	local function setPlan(plan)
		cfg.lastPlan = plan
	end

	local function getCount(name)
		return tonumber(readCounts()[name]) or 0
	end

	local function checkShopGate()
		if not cfg.storeRouteReady then
			return false, "STORE_ROUTE_NOT_CONFIGURED"
		end
		if not cfg.autoBuyEnabled then
			return false, "AUTO_BUY_GATED"
		end
		return true, "ok"
	end

	local function recordTakeout(potKind)
		local gain = if potKind == "large" then 2 else 1
		cfg.produced += gain
		return cfg.produced
	end

	local function targetReached()
		return cfg.produced >= cfg.desired
	end

	local function resetRun()
		cfg.produced = 0
		cfg.phase = "running"
		cfg.lastError = "none"
		cfg.lastBuy = "none"
		cfg.shopOpen = false
	end

	local function stopRun()
		cfg.enabled = false
		cfg.phase = "idle"
		cfg.shopOpen = false
	end

	-- Best-effort close if the user presses Stop while the shop UI is open.
	local function closeShopUi()
		local playerGui = LocalPlayer:FindFirstChild("PlayerGui")
		local inv = playerGui and playerGui:FindFirstChild("Inventory")
		local container = inv and inv:FindFirstChild("Container")
		local fireSignal = executorGlobal and executorGlobal("firesignal")
		if container and container.Visible and fireSignal then
			local buttons = container:FindFirstChild("Buttons")
			local closeBtn = buttons and buttons:FindFirstChild("Close")
			if closeBtn then pcall(fireSignal, closeBtn.MouseButton1Click) end
		end
		if container and container.Visible then
			pcall(function() callInventory("CloseInventory", {}) end)
		end
		local dlg = playerGui and playerGui:FindFirstChild("Dialogue")
		if dlg and fireSignal then
			local second = dlg:FindFirstChild("SecondChoice")
			if second then pcall(fireSignal, second.Activated) end
		end
		cfg.shopOpen = false
	end

	local gpCache = nil
	local function detectGamepasses(force)
		if gpCache and not force then return gpCache end
		local ids = { MoreStoves = 2052479695, MorePots = 2040549548, MorePlanters = nil }
		pcall(function()
			local shared = rs:FindFirstChild("Shared")
			local mod = shared and shared:FindFirstChild("GamepassConfig")
			if mod and mod:IsA("ModuleScript") then
				local okReq, tbl = pcall(require, mod)
				if okReq and type(tbl) == "table" then
					for k, v in pairs(tbl) do
						local id = if type(v) == "number" then v elseif type(v) == "table" then tonumber(v.Id or v.id or v.GamePassId or v.PassId) else nil
						if id and id > 0 then
							local lk = string.lower(tostring(k))
							if string.find(lk, "stove", 1, true) then ids.MoreStoves = id
							elseif string.find(lk, "planter", 1, true) then ids.MorePlanters = id
							elseif string.find(lk, "pot", 1, true) then ids.MorePots = id end
						end
					end
				end
			end
		end)
		local mps = game:GetService("MarketplaceService")
		local uid = LocalPlayer and LocalPlayer.UserId or 0
		local function ownsPass(attrName, passId)
			if LocalPlayer then
				local attr = LocalPlayer:GetAttribute(attrName)
				if attr == true then return true end
			end
			if uid > 0 and type(passId) == "number" and passId > 0 then
				local okOwns, owned = pcall(function() return mps:UserOwnsGamePassAsync(uid, passId) end)
				if okOwns and owned == true then return true end
			end
			return false
		end
		local hasStoves = ownsPass("MoreStoves", ids.MoreStoves)
		local hasPots = ownsPass("MorePots", ids.MorePots)
		local hasPlanters = ownsPass("MorePlanters", ids.MorePlanters)
		gpCache = {
			MoreStoves = hasStoves,
			MorePots = hasPots,
			MorePlanters = hasPlanters,
			maxStoves = if hasStoves then 3 else 1,
			maxPotSlots = if hasStoves then 6 else 2,
			maxGrowPots = if hasPots then 8 else 5,
			maxPlanters = if hasPlanters then 4 else 2,
		}
		mlog(string.format(
			"GAMEPASS_CHECK MoreStoves=%s MorePots=%s MorePlanters=%s maxStoves=%d maxPotSlots=%d",
			tostring(hasStoves), tostring(hasPots), tostring(hasPlanters), gpCache.maxStoves, gpCache.maxPotSlots
		))
		return gpCache
	end

	-- Attach passive inventory listeners immediately so the cache is warm before
	-- the first Golden run (also re-tried lazily if Net was not replicated yet).
	pcall(connectSync)

	return {
		cfg = cfg,
		computePlan = computePlan,
		planSummary = planSummary,
		setGarageLayout = setGarageLayout,
		setPlan = setPlan,
		checkShopGate = checkShopGate,
		recordTakeout = recordTakeout,
		targetReached = targetReached,
		resetRun = resetRun,
		stopRun = stopRun,
		connectSync = connectSync,
		refreshInventory = refreshInventory,
		readCounts = readCounts,
		readMain = readMain,
		readShop = readShop,
		readCash = readCash,
		getCount = getCount,
		findMainSlot = findMainSlot,
		maxMainSlots = maxMainSlots,
		callInventory = callInventory,
		callShopBag = callShopBag,
		closeShopUi = closeShopUi,
		detectGamepasses = detectGamepasses,
	}
end)()

-- multi-account: apply the profile's Golden Fries target before the UI is built.
-- The NumberInput default below uses the same value; default 12 = main build.
goldenApi.cfg.desired = MULTI.profile.desiredGolden

local function updateUi()
	if not uiStillValid() then
		return
	end
	pcall(function()
		local w = MiorUI.Widgets
		local d = MiorUI.Dash or {}
		local pal = MiorUI.PAL
		local armed = guardFullyArmed()
		MiorUI.SetHeaderStatus(armed, if state == "idle" then "ready" else state, paused)

		local detail, detailCol = runDetail, pal.Text
		if paused then
			detail, detailCol = "Paused.", pal.Amber
		elseif state == "error" and lastError ~= "none" then
			local raw = string.gsub(tostring(lastError), "—", "-")
			if string.find(raw, "^PREFLIGHT_", 1) then
				detail = runDetail
			else
				local rest = string.match(raw, "^[%u%d_]+%s*%b()%s*%-%s*(.+)$")
					or string.match(raw, "^[%u%d_]+%s*%-%s*(.+)$")
				detail = "Stopped — " .. tostring(rest or raw)
			end
			detailCol = pal.Red
		end
		if w.friesStatus then w.friesStatus:Set(detail, detailCol) end
		if w.homeStatus then w.homeStatus:Set(detail, detailCol) end
		if w.boxStatus then w.boxStatus:Set(detail, detailCol) end

		local function dfmt(v)
			if type(v) ~= "number" then return "—" end
			local s = string.format("%d", math.floor(v + 0.5))
			local k
			repeat s, k = string.gsub(s, "^(-?%d+)(%d%d%d)", "%1,%2") until k == 0
			return "$" .. s
		end
		if w.cashBadge then w.cashBadge:Set(dfmt(d.cash), pal.Green) end
		if w.bankBadge then w.bankBadge:Set(dfmt(d.bank), pal.Accent) end
		if w.boxStats then w.boxStats:Set(tostring(sessionStats.boxes or 0), pal.Green) end
		if w.goldenProgress then
			w.goldenProgress:Set(
				string.format("%d of %d (%s)", goldenApi.cfg.produced, goldenApi.cfg.desired, tostring(goldenApi.cfg.phase or "idle")),
				if goldenApi.cfg.phase == "done" then pal.Green else pal.Amber
			)
		end
		if w.goldenPlan then
			w.goldenPlan:Set(goldenApi.planSummary(), pal.Purple)
		end
		if type(MiorUI.SetFooterSprint) == "function" then
			MiorUI.SetFooterSprint(sprintApi.statusText())
		end
		refreshStatsOverlay()
	end)
end
notifyStatusChanged = updateUi

local function countWatchdogRemotes()
	local map = rawget(__ENV, "__m_watched")
	local count = 0
	if type(map) == "table" then
		for _, tag in pairs(map) do
			if tag == "watchdog" then
				count += 1
			end
		end
	end
	return count
end

local function guardPreflight(actionLabel)
	local issues = {}
	local refreshFn = rawget(__ENV, "__m_refresh")
	if type(refreshFn) == "function" then
		pcall(refreshFn)
	end
	if rawget(__ENV, "__m_no_egress") == false and type(hookfunction) == "function" and rawget(__ENV, "__m_egress") ~= true then
		issues[#issues + 1] = "main egress hooks not installed"
	end
	if rawget(__ENV, "__m_egress_legacy") == true then
		issues[#issues + 1] = "main egress guard is from a previous build (rejoin to load v6)"
	end
	if rawget(__ENV, "__m_reinject_ready") ~= true then
		issues[#issues + 1] = "actor re-injection watcher not ready"
	end
	if CONFIG.RequireGuardFilter then
		local okA, live = pcall(findGuardActor)
		if not okA then live = nil end
		-- v6 self-heal: stale status from a hot re-exec or a replaced Actor is
		-- re-armed before deciding; never refuse/allow based on cached strings.
		if live ~= nil and not guardFullyArmed() then
			pcall(disarmActorWatchdog)
		elseif live == nil and guardActorStatus == "armed" then
			guardActorStatus = "not attempted"
			guardActorDetail = nil
			guardActorPresent = false
		end
		if not guardFullyArmed() then
			issues[#issues + 1] = guardInactiveText()
		elseif guardActorStatus == "armed" and live ~= nil and countWatchdogRemotes() == 0 then
			issues[#issues + 1] = "watchdog remote link not discovered yet"
		end
	end
	if #issues > 0 then
		local msg = "PREFLIGHT_REFUSED (" .. tostring(actionLabel or "start") .. ") — " .. table.concat(issues, "; ")
		state = "error"
		lastError = msg
		runDetail = "Preflight failed: guard or hooks not ready. Refusing to start."
		mlog(msg)
		pcall(function() MiorUI.Notify(msg, 4, "error") end)
		updateUi()
		return false
	end
	local preflightCov = "none"
	if CONFIG.RequireGuardFilter then
		local okP, liveP = pcall(findGuardActor)
		if okP and liveP ~= nil then
			local okC, covC = pcall(function() return liveP:GetAttribute("_hc") end)
			if okC and type(covC) == "string" then preflightCov = covC end
		end
	end
	mlog("PREFLIGHT_OK (" .. tostring(actionLabel or "start") .. ") actor=" .. tostring(guardActorStatus)
		.. " remotes=" .. tostring(countWatchdogRemotes())
		.. " hooks=" .. tostring(preflightCov)
		.. " gen=" .. tostring(guardPayloadVersion))
	return true
end


local function stopMovement()
	local steer = rawget(__ENV, "__m_steer")
	if type(steer) == "table" then
		steer.active = false
		steer.target = nil
		steer.walkOnly = false
		steer.noAvoid = false
	end
	-- Sprint is a local WalkSpeed overlay; release as soon as movement stops.
	sprintApi.release("stopMovement")
	local humanoid = getCharacterParts()
	if humanoid then
		pcall(function()
			humanoid:Move(Vector3.zero, false)
		end)
	end
end

local function ensureActive(runId)
	while runId == activeRun and uiStillValid() and LocalPlayer.Parent ~= nil do
		if not paused then
			return true
		end
		task.wait(0.1)
	end
	return false
end

local function waitFor(runId, timeout, predicate)
	local deadline = os.clock() + timeout
	while runId == activeRun and uiStillValid() and LocalPlayer.Parent ~= nil do
		if paused then
			local pausedAt = os.clock()
			while paused and runId == activeRun and uiStillValid() and LocalPlayer.Parent ~= nil do
				task.wait(0.05)
			end
			deadline += os.clock() - pausedAt
		end
		if predicate() then
			return true
		end
		if os.clock() >= deadline then
			return false
		end
		task.wait(0.05)
	end
	return false
end

local function getPlacePartFor(owned, anchor)
	if not owned then
		return nil
	end
	local node = anchor
	while node and node ~= owned do
		if node:IsA("BasePart") and node.Name == "PlacePart" then
			return node
		end
		node = node.Parent
	end
	local direct = owned:FindFirstChild("PlacePart")
	if direct and direct:IsA("BasePart") then
		return direct
	end
	for _, descendant in ipairs(owned:GetDescendants()) do
		if descendant:IsA("BasePart") and descendant.Name == "PlacePart" then
			return descendant
		end
	end
	return nil
end

local function isInsideGarage(root, owned)
	local placePart = getPlacePartFor(owned, root)
	if not (root and placePart and placePart:IsA("BasePart")) then
		return false
	end
	local localPoint = placePart.CFrame:PointToObjectSpace(root.Position)
	local half = placePart.Size / 2
	-- PlacePart is the exact 16 x 18.1 floor (inner wall faces at its X/Z edges).
	-- A 2.5-stud apron leaked outside the door, and the old test never checked Y,
	-- so the roof (root y~12.5) counted as "inside". Keep only true interior.
	local margin = 0.35
	if math.abs(localPoint.X) > half.X + margin or math.abs(localPoint.Z) > half.Z + margin then
		return false
	end
	local floorTopY = placePart.Position.Y + placePart.Size.Y * 0.5
	local heightAboveFloor = root.Position.Y - floorTopY
	-- Standing root is ~2.6 above floor; a normal jump stays <8; roof root is ~11.6.
	return heightAboveFloor >= 0.8 and heightAboveFloor <= 8.5
end

local function getGaragesFolder()
	local map = Workspace:FindFirstChild("Map")
	map = map and map:FindFirstChild("Map")
	return map and map:FindFirstChild("Garages")
end

local function getGarageCandidates()
	local folder = getGaragesFolder()
	local seen, result = {}, {}
	local function hasGarageAnchor(model)
		if model:FindFirstChild("PlacePart") then return true end
		if model:FindFirstChild("PlacePart", true) then
			if model:GetAttribute("OwnerUserId") ~= nil
				or model:FindFirstChild("Garagedoor", true) ~= nil
				or model:FindFirstChild("GarageDoor", true) ~= nil then
				return true
			end
		end
		return false
	end
	local function consider(model)
		if seen[model] or not model:IsA("Model") then return end
		if hasGarageAnchor(model) then
			local inner = model:FindFirstChild("Model")
			if inner and inner:IsA("Model") and inner:FindFirstChild("PlacePart") and not model:FindFirstChild("PlacePart") then
				consider(inner)
				return
			end
			seen[model] = true
			table.insert(result, model)
		end
	end
	if folder then
		for _, child in ipairs(folder:GetChildren()) do
			consider(child)
		end
		for _, descendant in ipairs(folder:GetDescendants()) do
			if descendant:IsA("Model") and descendant:FindFirstChild("PlacePart") then
				consider(descendant)
			end
		end
	end
	for _, tagged in ipairs(CollectionService:GetTagged("Garage")) do
		consider(tagged)
	end
	for _, descendant in ipairs(Workspace:GetDescendants()) do
		if descendant:IsA("Model") and descendant:GetAttribute("OwnerUserId") ~= nil and descendant:FindFirstChild("PlacePart", true) then
			consider(descendant)
		end
	end
	return result
end

local function getOwnedGarage(root)
	local folder = getGaragesFolder()
	local owned = {}
	local canonicalCount = 0
	for _, model in ipairs(getGarageCandidates()) do
		if sameUser(model:GetAttribute("OwnerUserId"), LocalPlayer.UserId) then
			table.insert(owned, model)
			if CollectionService:HasTag(model, "Garage") or (folder and model:IsDescendantOf(folder)) then
				canonicalCount += 1
			end
		end
	end
	if canonicalCount > 0 then
		local canonical = {}
		for _, model in ipairs(owned) do
			if CollectionService:HasTag(model, "Garage") or (folder and model:IsDescendantOf(folder)) then
				table.insert(canonical, model)
			end
		end
		owned = canonical
	end
	if #owned > 1 and root then
		local function modelHasStove(model)
			for _, desc in ipairs(model:GetDescendants()) do
				if desc:IsA("BasePart") and (desc.Name == "Stove" or string.match(desc.Name, "^Stove ?%d+$")) then
					return true
				end
			end
			return false
		end
		table.sort(owned, function(a, b)
			local pa = a:FindFirstChild("PlacePart")
			local pb = b:FindFirstChild("PlacePart")
			local da = if pa and pa:IsA("BasePart") then (pa.Position - root.Position).Magnitude else math.huge
			local db = if pb and pb:IsA("BasePart") then (pb.Position - root.Position).Magnitude else math.huge
			local sa = modelHasStove(a)
			local sb = modelHasStove(b)
			local ia = isInsideGarage(root, a)
			local ib = isInsideGarage(root, b)
			local pa1 = if ia and sa then 0 elseif sa then 1 elseif ia then 2 else 3
			local pb1 = if ib and sb then 0 elseif sb then 1 elseif ib then 2 else 3
			if pa1 ~= pb1 then
				return pa1 < pb1
			end
			return da < db
		end)
	end
	return owned[1], #owned
end

local function directPrompt(container)
	if not container then
		return nil
	end
	for _, child in ipairs(container:GetChildren()) do
		if child:IsA("ProximityPrompt") then
			return child
		end
	end
	-- Fallback: some live builds nest the prompt under an intermediate part/model.
	-- Bounded so this never walks a whole garage model.
	local visited = 0
	for _, descendant in ipairs(container:GetDescendants()) do
		if descendant:IsA("ProximityPrompt") then
			return descendant
		end
		visited += 1
		if visited >= 60 then
			break
		end
	end
	return nil
end

local function promptSummary(prompt)
	if not prompt then
		return 'prompt="none"'
	end
	return string.format('"%s" %s', tostring(prompt.ActionText), if prompt.Enabled then "ON" else "off")
end

local function visiblePotatoData(pot)
	local count = 0
	local firstColor = nil
	for _, child in ipairs(pot:GetChildren()) do
		if child:IsA("BasePart") and child.Name == "PotatoInPot" and child.Transparency < 0.5 then
			count += 1
			firstColor = firstColor or child.Color
		end
	end
	return count, firstColor
end

local function getPotKind(pot, prompt)
	-- 1) Server ingredient counter "(0/4)" => large, "(0/2)" => regular is authoritative.
	if prompt then
		local n = string.match(tostring(prompt.ActionText or ""), "%(%s*%d+%s*/%s*(%d+)%s*%)")
		if n then
			local maxN = tonumber(n)
			if maxN and maxN >= 4 then return "large" end
			if maxN and maxN >= 2 then return "regular" end
		end
	end
	-- 2) Physical pot footprint (check max(X, Z) in case the pot is rotated).
	local ok, size = pcall(function()
		return pot.Size
	end)
	if ok and size and math.max(size.X, size.Z) > 0.1 then
		return if math.max(size.X, size.Z) >= 1.3 then "large" else "regular"
	end
	-- 3) ObjectText fallback only.
	local objectText = if prompt then tostring(prompt.ObjectText) else ""
	if string.find(objectText, "Large", 1, true) then
		return "large"
	elseif string.find(objectText, "Cooking Pot", 1, true) then
		return "regular"
	end
	return "unknown"
end

local function isStoveName(name)
	local n = tostring(name)
	return n == "Stove" or string.match(n, "^Stove ?%d+$") ~= nil
end

local function discoverStoves(owned)
	local stoves = {}
	local seen = {}
	if not owned then
		return stoves
	end
	-- Scan the whole owned model (not only one PlacePart): 3-stove layouts may
	-- have extra stoves under another PlacePart or as direct children of the
	-- claimed model, and names may be Stove / Stove2 / Stove 2.
	for _, descendant in ipairs(owned:GetDescendants()) do
		if descendant:IsA("BasePart") and isStoveName(descendant.Name) and not seen[descendant] then
			seen[descendant] = true
			table.insert(stoves, descendant)
		end
	end
	table.sort(stoves, function(a, b)
		local pa, pb = a.Position, b.Position
		if pa.X ~= pb.X then
			return pa.X < pb.X
		elseif pa.Z ~= pb.Z then
			return pa.Z < pb.Z
		end
		return pa.Y < pb.Y
	end)
	return stoves
end

local function refreshStationReport()
	local _, root = getCharacterParts()
	local owned = getOwnedGarage(root)
	currentGarage = owned
	local candidates = #getGarageCandidates()
	if not owned then
		currentStoves = {}
		reportText = string.format(
			"CLAIMED GARAGE: not found yet.\nLooked for OwnerUserId == %s under Workspace.Map.Map.Garages.\nGarage candidates: %d",
			tostring(LocalPlayer.UserId),
			candidates
		)
		updateUi()
		return nil
	end

	local stoves = discoverStoves(owned)
	currentStoves = stoves
	-- Keep Golden Fries planner in sync with what is ACTUALLY placed in the
	-- claimed garage: large vs regular pots and number of stove slots.
	do
		local gl, gr = 0, 0
		for _, stove in ipairs(stoves) do
			-- Inline pot scan: directPots() is declared later in the file, so it
			-- is not a visible local inside refreshStationReport.
			for _, pot in ipairs(stove:GetDescendants()) do
				if pot:IsA("BasePart") and (pot.Name == "Pot" or string.match(pot.Name, "^Pot ?%d+$") ~= nil) then
					local kind = getPotKind(pot, directPrompt(pot))
					if kind == "large" then gl += 1
					elseif kind == "regular" then gr += 1
					else gl += 1 end
				end
			end
		end
		if gl + gr == 0 then gl = math.max(1, #stoves * 2) end
		goldenApi.setGarageLayout(gl, gr)
		local gp = MiorUI.Widgets.goldenPlan
		if gp then pcall(function() gp:Set(goldenApi.planSummary(), MiorUI.PAL.Amber) end) end
	end
	local lines = {
		string.format("CLAIMED GARAGE: %s (owner verified)", owned:GetFullName()),
		string.format("Stoves: %d | garage candidates: %d", #stoves, candidates),
	}
	local potSlots = 0
	for stoveIndex, stove in ipairs(stoves) do
		table.insert(lines, string.format("Stove %d: %s | InUse=%s", stoveIndex, promptSummary(directPrompt(stove)), tostring(stove:GetAttribute("InUse"))))
		local potIndex = 0
		-- Mirror directPots(): pot slots may be nested or named Pot1 / Pot 2, so the
		-- report must count what placePots/collectOccupiedPots actually see.
		for _, child in ipairs(stove:GetDescendants()) do
			if child:IsA("BasePart") and (child.Name == "Pot" or string.match(child.Name, "^Pot ?%d+$") ~= nil) then
				potIndex += 1
				potSlots += 1
				local prompt = directPrompt(child)
				local visible, color = visiblePotatoData(child)
				table.insert(lines, string.format(
					"  Pot %d-%d: %s | %s | Occupied=%s | visible=%d | color=%s",
					stoveIndex,
					potIndex,
					getPotKind(child, prompt),
					promptSummary(prompt),
					tostring(child:GetAttribute("Occupied")),
					visible,
					if color then string.format("%.2f,%.2f,%.2f", color.R, color.G, color.B) else "none"
				))
			end
		end
	end
	table.insert(lines, string.format("Total pot slots: %d", potSlots))
	reportText = table.concat(lines, "\n")
	return owned, stoves
end

local function getStoveForPrompt(prompt)
	local node = prompt and prompt.Parent
	while node and node ~= Workspace do
		if node:IsA("BasePart") then
			return node
		end
		node = node.Parent
	end
	return nil
end

-- Pot prompts are children of the Pot (not the Stove), but their stand rings
-- should be centred on the owning Stove: a ring around the pot itself lands on
-- the stove, the sibling pot and planter furniture in a 3-stove garage.
local function getOwningStoveForPrompt(prompt)
	local anchor = getStoveForPrompt(prompt)
	if not anchor then
		return nil
	end
	local node = anchor
	while node and node ~= Workspace do
		if node:IsA("BasePart") and isStoveName(node.Name) then
			return node
		end
		node = node.Parent
	end
	return anchor
end

-- movement
local function promptInRange(prompt, root)
	if not (prompt and root and prompt.MaxActivationDistance) then
		return false
	end
	local parent = prompt.Parent
	local pos = nil
	if parent then
		if parent:IsA("Attachment") then
			pos = parent.WorldPosition
		elseif parent:IsA("BasePart") then
			pos = parent.Position
		else
			local bp = getStoveForPrompt(prompt)
			if bp then pos = bp.Position end
		end
	end
	if not pos then return false end
	local maxAct = tonumber(prompt.MaxActivationDistance) or 8
	local dist = (root.Position - pos).Magnitude
	-- Farm prompts are short-range (4 studs); stopping at the edge then settling
	-- can drift 0.2-0.5 studs outside and made every Put in Soil press fail.
	if maxAct <= 4.0 then return dist <= maxAct + 0.6 end
	-- Pot/oil prompts also drifted slightly outside after stopping; allow a small
	-- grace margin so InputHoldBegin is not rejected as 'no longer usable'.
	return dist <= maxAct + 0.8
end

local function promptUsable(prompt, expectedAction, root)
	-- The Roblox client setting can leave ProximityPromptService.Enabled=false
	-- even though every game prompt is enabled. That made every farm/oil/place
	-- prompt fail as "no longer usable". Re-enable prompts before checking.
	if ProximityPromptService.Enabled ~= true then
		pcall(function() ProximityPromptService.Enabled = true end)
	end
	if not prompt or not prompt:IsDescendantOf(Workspace) or not prompt.Enabled then
		return false
	end
	if expectedAction and expectedAction ~= "" and tostring(prompt.ActionText) ~= expectedAction then
		return false
	end
	return root ~= nil and promptInRange(prompt, root)
end

local function activatePrompt(prompt, expectedAction, runId)
	local humanoid, root = getCharacterParts()
	if not humanoid or not root then return false, "character lost" end
	if not ensureActive(runId) then return false, "cancelled" end
	if not promptUsable(prompt, expectedAction, root) then
		mlog("PROMPT_FAIL unusable action=" .. tostring(prompt and prompt.ActionText) .. " enabled=" .. tostring(prompt and prompt.Enabled))
		return false, "prompt is no longer usable"
	end

	local acknowledged = false
	local connection = ProximityPromptService.PromptTriggered:Connect(function(triggeredPrompt, player)
		if triggeredPrompt == prompt and player == LocalPlayer then
			acknowledged = true
		end
	end)

	task.wait(0.05 + math.random() * 0.08)
	if runId ~= activeRun or not promptUsable(prompt, expectedAction, root) then
		connection:Disconnect()
		return false, "prompt changed during settle"
	end

	local began, beginError = pcall(function()
		prompt:InputHoldBegin()
	end)
	if not began then
		connection:Disconnect()
		mlog("PROMPT_FAIL InputHoldBegin " .. tostring(beginError))
		return false, tostring(beginError)
	end

	local holdUntil = os.clock() + math.max(prompt.HoldDuration or 0, 0) + 0.35
	while not acknowledged and os.clock() < holdUntil and runId == activeRun do
		task.wait(0.02)
	end
	local ended, endError = pcall(function()
		prompt:InputHoldEnd()
	end)
	if not ended then
		connection:Disconnect()
		mlog("PROMPT_FAIL InputHoldEnd " .. tostring(endError))
		return false, tostring(endError)
	end

	if not acknowledged then
		local firePrompt = executorGlobal("fireproximityprompt")
		if type(firePrompt) == "function" then
			local okFire, errFire = pcall(firePrompt, prompt)
			mlog("PROMPT_FALLBACK fireproximityprompt=" .. tostring(okFire) .. " err=" .. tostring(errFire) .. " action=" .. tostring(prompt.ActionText))
			if okFire then
				local untilT = os.clock() + 0.35
				while not acknowledged and os.clock() < untilT do
					task.wait(0.02)
				end
				connection:Disconnect()
				if acknowledged then
					return true, "ok(fireproximityprompt+ack)"
				end
				return true, "fired via fireproximityprompt"
			end
		end
	end

	connection:Disconnect()
	if not acknowledged then
		mlog("PROMPT_FAIL no ack action=" .. tostring(prompt.ActionText) .. " held=" .. tostring(prompt.HoldDuration))
		return false, "no local Triggered acknowledgement"
	end
	return true, "ok"
end

-- Only true walkable floor may become a stand point. The old test accepted any
-- BasePart under the owned model within 4.5 studs of the PlacePart, so Stove /
-- Pot / planter rims / SlotA / Stem / GarageSafe became "floor" candidates and
-- produced nonsense path goals on top of furniture.
local STAND_FURNITURE_NAMES = {
	Stove = true,
	Pot = true,
	StoveHitbox = true,
	PotHitbox = true,
	GarageSafe = true,
	SlotA = true,
	SlotB = true,
	Stem = true,
	hitbox = true,
}

local function isStandFloor(hit, placePart)
	if not (hit and hit.Instance and hit.Instance:IsA("BasePart")) then
		return false
	end
	if hit.Instance == placePart then
		return true
	end
	if hit.Normal.Y < 0.9 then
		return false
	end
	local floorTopY = placePart.Position.Y + placePart.Size.Y * 0.5
	if math.abs(hit.Position.Y - floorTopY) > 0.45 then
		return false
	end
	if STAND_FURNITURE_NAMES[hit.Instance.Name] then
		return false
	end
	return true
end

-- Per-prompt reach budget. Plant/soil/water prompts max out at 3.8 studs while
-- the pot prompt reaches 9.33: one global margin cannot serve both.
local function standOptionsForPrompt(prompt)
	local maxActivation = tonumber(prompt and prompt.MaxActivationDistance) or 8
	if maxActivation <= 4.0 then
		return { reachMargin = CONFIG.FarmPromptReachMargin, minMargin = CONFIG.FarmPromptMinMargin }
	elseif maxActivation <= 6.0 then
		return { reachMargin = CONFIG.PromptReachMargin, minMargin = CONFIG.TightPromptMinMargin }
	end
	return { reachMargin = CONFIG.PromptReachMargin, minMargin = CONFIG.LongPromptMinMargin }
end

local function buildStandCandidates(stove, owned, character, root, targetPrompt, opts)
	opts = opts or {}
	local placePart = getPlacePartFor(owned, stove)
	if not (placePart and placePart:IsA("BasePart")) then
		return {}, "garage PlacePart missing"
	end
	local promptPos = nil
	if targetPrompt and targetPrompt.Parent then
		if targetPrompt.Parent:IsA("Attachment") then
			promptPos = targetPrompt.Parent.WorldPosition
		elseif targetPrompt.Parent:IsA("BasePart") then
			promptPos = targetPrompt.Parent.Position
		end
	end
	if not promptPos then
		return {}, "target prompt has no BasePart or Attachment parent"
	end

	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.FilterDescendantsInstances = { character }
	rayParams.IgnoreWater = true

	local overlapParams = OverlapParams.new()
	overlapParams.FilterType = Enum.RaycastFilterType.Exclude
	overlapParams.FilterDescendantsInstances = { character }

	local half = placePart.Size * 0.5
	local edgePad = CONFIG.StandFloorEdgePad or 1.25
	local excludeKeys = opts.excludeKeys
	local maxActivation = tonumber(targetPrompt.MaxActivationDistance) or 8
	local reachMargin = opts.reachMargin or CONFIG.PromptReachMargin
	local minMargin = opts.minMargin or 0
	local maxReach = math.max(2, maxActivation - reachMargin)
	-- Tight prompts (stove Place Pot / planter soil-seed-water / harvest) need
	-- dense rings from 1.2 to 4.0 because their usable XZ radius is only ~2.6-4.
	-- Long pot prompts (9.33) get wider rings around the owning stove.
	local radii = if maxActivation <= 6
		then { 1.2, 1.6, 2.0, 2.4, 2.8, 3.2, 3.6, 4.0, 4.4, 4.8 }
		else { 1.8, 2.4, 3.0, 3.6, 4.2, 4.8, 5.4, 6.0, 6.6 }
	local bodySize = Vector3.new(2.2, 4.5, 2.2)
	local floorTopY = placePart.Position.Y + placePart.Size.Y * 0.5
	-- Never start the downward ray above the roof: an accidental roof caller must
	-- still see the floor, not the roof slab at y~9.9.
	local castTopY = math.min(math.max(stove.Position.Y, root.Position.Y) + 3.5, floorTopY + 6.0)

	local candidates = {}
	local seen = {}
	local rejectedRaised = 0
	local base = stove.Position
	for _, radius in ipairs(radii) do
		for angle = 0, 359, CONFIG.StandAngleStep do
			local radians = math.rad(angle)
			local x = base.X + math.cos(radians) * radius
			local z = base.Z + math.sin(radians) * radius
			local key = string.format("%d:%d", math.floor(x * 2 + 0.5), math.floor(z * 2 + 0.5))
			if not seen[key] and not (excludeKeys and excludeKeys[key]) then
				local localPt = placePart.CFrame:PointToObjectSpace(Vector3.new(x, placePart.Position.Y, z))
				if math.abs(localPt.X) <= half.X + edgePad and math.abs(localPt.Z) <= half.Z + edgePad then
					local hit = Workspace:Raycast(Vector3.new(x, castTopY, z), Vector3.new(0, -16, 0), rayParams)
					if hit and isStandFloor(hit, placePart) then
						seen[key] = true
						local floor = hit.Position
						local bodyCenter = Vector3.new(x, floor.Y + 2.45, z)
						local blocked = false
						for _, part in ipairs(Workspace:GetPartBoundsInBox(CFrame.new(bodyCenter), bodySize, overlapParams)) do
							if part:IsA("BasePart") and part.CanCollide and part ~= hit.Instance and part ~= placePart and not part:IsDescendantOf(character) then
								blocked = true
								break
							end
						end
						if not blocked then
							local rootPosition = Vector3.new(x, floor.Y + CONFIG.RootHeightAboveFloor, z)
							local margin = maxReach - (rootPosition - promptPos).Magnitude
							if margin >= minMargin then
								table.insert(candidates, {
									key = key,
									rootPosition = rootPosition,
									floorPosition = floor,
									distance = (rootPosition - root.Position).Magnitude,
									margin = margin,
									angle = angle,
									radius = radius,
								})
							end
						end
					elseif hit and hit.Instance and hit.Instance:IsA("BasePart") then
						rejectedRaised += 1
					end
				end
			end
		end
	end
	if maxActivation > 6 and #candidates < 4 then
		for gx = -half.X + 1.2, half.X - 1.2, 2.0 do
			for gz = -half.Z + 1.2, half.Z - 1.2, 2.0 do
				local worldPt = placePart.CFrame:PointToWorldSpace(Vector3.new(gx, 0, gz))
				local key = string.format("%d:%d", math.floor(worldPt.X * 2 + 0.5), math.floor(worldPt.Z * 2 + 0.5))
				if not seen[key] and not (excludeKeys and excludeKeys[key]) then
					local hit = Workspace:Raycast(Vector3.new(worldPt.X, castTopY, worldPt.Z), Vector3.new(0, -16, 0), rayParams)
					if hit and isStandFloor(hit, placePart) then
						seen[key] = true
						local floor = hit.Position
						local bodyCenter = Vector3.new(worldPt.X, floor.Y + 2.45, worldPt.Z)
						local blocked = false
						for _, part in ipairs(Workspace:GetPartBoundsInBox(CFrame.new(bodyCenter), bodySize, overlapParams)) do
							if part:IsA("BasePart") and part.CanCollide and part ~= hit.Instance and part ~= placePart and not part:IsDescendantOf(character) then
								blocked = true
								break
							end
						end
						if not blocked then
							local rootPosition = Vector3.new(worldPt.X, floor.Y + CONFIG.RootHeightAboveFloor, worldPt.Z)
							local margin = maxReach - (rootPosition - promptPos).Magnitude
							if margin >= minMargin then
								table.insert(candidates, {
									key = key,
									rootPosition = rootPosition,
									floorPosition = floor,
									distance = (rootPosition - root.Position).Magnitude,
									margin = margin,
									angle = 0,
									radius = (rootPosition - base).Magnitude,
								})
							end
						end
					end
				end
			end
		end
	end
	-- Prefer close stand points that also keep a comfortable prompt margin.
	-- Old pure-distance sorting put the tightest r=4.0 ring (0.14-0.6 margin)
	-- first, which is how "arrived outside prompt range" happened.
	table.sort(candidates, function(a, b)
		local aScore = a.distance + 2.5 * math.max(0, 1.2 - a.margin)
		local bScore = b.distance + 2.5 * math.max(0, 1.2 - b.margin)
		if math.abs(aScore - bScore) > 0.05 then
			return aScore < bScore
		end
		return a.distance < b.distance
	end)
	if #candidates == 0 then
		return candidates, string.format("no clear floor point within %.2f reach (%d raised hits rejected)", maxReach, rejectedRaised)
	end
	return candidates
end

local function computePath(startPosition, goalPosition, runId)
	local startPos = startPosition
	local _, _, char = getCharacterParts()
	if char then
		local rp = RaycastParams.new()
		rp.FilterType = Enum.RaycastFilterType.Exclude
		rp.FilterDescendantsInstances = { char }
		rp.IgnoreWater = true
		local hit = Workspace:Raycast(startPosition, Vector3.new(0, -8, 0), rp)
		if hit then startPos = hit.Position + Vector3.new(0, 0.5, 0) end
	end

	local lastErr = "path failed"
	for _, agentRadius in ipairs({ CONFIG.AgentRadius, 1.35, 1.0 }) do
		local path = PathfindingService:CreatePath({
			AgentRadius = agentRadius,
			AgentHeight = CONFIG.AgentHeight,
			AgentCanJump = CONFIG.AgentCanJump,
			WaypointSpacing = if agentRadius < CONFIG.AgentRadius then 2.5 else CONFIG.WaypointSpacing,
		})
		local result = { done = false, ok = false, err = nil }
		task.spawn(function()
			local ok, err = pcall(function() path:ComputeAsync(startPos, goalPosition) end)
			result.ok = ok
			result.err = err
			result.done = true
		end)
		local deadline = os.clock() + CONFIG.PathComputeTimeout
		while not result.done and os.clock() < deadline do
			if runId ~= activeRun or not uiStillValid() then
				pcall(function() path:Destroy() end)
				return nil, "cancelled"
			end
			if paused then
				local pausedAt = os.clock()
				while paused and not result.done and runId == activeRun and uiStillValid() do
					task.wait(0.05)
				end
				deadline += os.clock() - pausedAt
			else
				task.wait(0.05)
			end
		end
		if runId ~= activeRun or not uiStillValid() then
			pcall(function() path:Destroy() end)
			return nil, "cancelled"
		end
		if result.done and result.ok and path.Status == Enum.PathStatus.Success then
			return path
		end
		lastErr = if not result.done then "path compute timed out" elseif not result.ok then tostring(result.err) else "path status " .. tostring(path.Status)
		pcall(function() path:Destroy() end)
	end
	return nil, lastErr
end

local function followPath(path, runId, label)
	local humanoid, root = getCharacterParts()
	if not humanoid or not root then
		pcall(function() path:Destroy() end)
		return false, "character lost"
	end
	local waypoints = path:GetWaypoints()
	if #waypoints < 2 then
		pcall(function() path:Destroy() end)
		return false, "path had no waypoints to follow"
	end
	local steer = rawget(__ENV, "__m_steer")
	local currentIndex = 2
	local blockedAt = nil
	local blockedConnection = path.Blocked:Connect(function(waypointIndex)
		if runId == activeRun and waypointIndex >= currentIndex and waypointIndex <= currentIndex + 3 then
			blockedAt = waypointIndex
		end
	end)
	local startedAt = os.clock()
	local ok = false
	local reason = "paused"

	for index = 2, #waypoints do
		currentIndex = index
		if runId ~= activeRun or not uiStillValid() then reason = "cancelled"; break end
		if paused then reason = "paused"; break end
		if os.clock() - startedAt > CONFIG.MaxNavigationSeconds then reason = "navigation timeout"; break end

		local waypoint = waypoints[index]
		if waypoint.Action == Enum.PathWaypointAction.Jump then
			humanoid.Jump = true
		end
		if type(steer) == "table" then
			steer.target = waypoint.Position
			steer.active = true
		end
		runDetail = string.format("Following path waypoint %d/%d to %s", index, #waypoints, tostring(label))
		updateUi()

		local waypointStart = os.clock()
		local lastPosition = root.Position
		local lastProgress = waypointStart
		local unstuckTried = false
		local nudgeSign = 1
		local reached = false
		reason = "unknown"
		while runId == activeRun and uiStillValid() and not paused
			and os.clock() - waypointStart < CONFIG.WaypointTimeout
			and os.clock() - startedAt < CONFIG.MaxNavigationSeconds do
			if blockedAt then reason = "path blocked near waypoint " .. tostring(blockedAt); break end
			if not humanoid.Parent or humanoid.Health <= 0 or not root.Parent then reason = "character lost"; break end

			local now = os.clock()
			sprintApi.update()
			local position = root.Position
			local flatDist = (Vector2.new(position.X, position.Z) - Vector2.new(waypoint.Position.X, waypoint.Position.Z)).Magnitude
			-- Intermediate waypoints keep the wide 1.2 radius for smooth movement;
			-- the final waypoint is the stand point, so arrive tightly (0.7) to
			-- leave the whole prompt margin usable.
			local reachedRadius = if index == #waypoints then CONFIG.FinalWaypointReachedRadius else CONFIG.WaypointReachedRadius
			if flatDist <= reachedRadius then
				reached = true
				break
			end
			if (position - lastPosition).Magnitude >= CONFIG.StuckProgressStuds then
				lastPosition = position
				lastProgress = now
				unstuckTried = false
			end
			if not unstuckTried and now - lastProgress >= 1.35 then
				unstuckTried = true
				-- Fence/wall: jump and sidestep instead of spinning against it.
				humanoid.Jump = true
				local delta = Vector3.new(waypoint.Position.X - position.X, 0, waypoint.Position.Z - position.Z)
				local side = if delta.Magnitude > 0.1 then Vector3.new(-delta.Z, 0, delta.X).Unit * nudgeSign else Vector3.new(nudgeSign, 0, 0)
				nudgeSign = -nudgeSign
				if type(steer) == "table" then steer.noAvoid = true; steer.target = position + side * 2.8 end
				local nudgeUntil = os.clock() + 0.48
				while os.clock() < nudgeUntil and runId == activeRun and uiStillValid() and not paused and not blockedAt do
					task.wait(0.06)
				end
				if type(steer) == "table" then steer.noAvoid = false; steer.avoidCommitUntil = 0; steer.target = waypoint.Position end
			end
			if now - lastProgress >= CONFIG.StuckSeconds then
				reason = "stuck near waypoint " .. index
				break
			end
			task.wait(0.06)
		end
		if not reached then
			if paused then reason = "paused"
			elseif reason == "unknown" then
				if os.clock() - startedAt > CONFIG.MaxNavigationSeconds then reason = "navigation timeout"
				elseif os.clock() - waypointStart >= CONFIG.WaypointTimeout then reason = "waypoint timeout " .. index
				else reason = "cancelled" end
			end
			break
		end
		if index == #waypoints then
			ok = true
			reason = "arrived"
		end
	end

	stopMovement()
	blockedConnection:Disconnect()
	pcall(function() path:Destroy() end)
	return ok, reason
end

local function promptWorldPosition(prompt)
	if not prompt then
		return nil
	end
	local parent = prompt.Parent
	if parent then
		if parent:IsA("Attachment") then
			return parent.WorldPosition
		elseif parent:IsA("BasePart") then
			return parent.Position
		end
	end
	local bp = getStoveForPrompt(prompt)
	return if bp then bp.Position else nil
end

-- Direct fallback: steer straight at the prompt (with small lateral nudges if
-- blocked) and stop the instant promptInRange passes. This is what a human
-- does at a planter rim or a 3-stove cluster where no pre-validated ring point
-- exists; it never requires a stand-candidate floor point.
local function approachPromptDirect(prompt, runId, timeout)
	local steer = rawget(__ENV, "__m_steer")
	local targetPos = promptWorldPosition(prompt)
	if not targetPos then
		return false, "no prompt position"
	end
	local _, initRoot = getCharacterParts()
	local fwd = if initRoot then Vector3.new(targetPos.X - initRoot.Position.X, 0, targetPos.Z - initRoot.Position.Z) else Vector3.new(0, 0, 1)
	fwd = if fwd.Magnitude > 0.1 then fwd.Unit else Vector3.new(0, 0, 1)
	local right = Vector3.new(-fwd.Z, 0, fwd.X)
	local deadline = os.clock() + (timeout or CONFIG.DirectApproachSeconds)
	local offsets = {
		Vector3.new(0, 0, 0),
		right * 2.0,
		-right * 2.0,
		right * 1.6 - fwd * 1.4,
		-right * 1.6 - fwd * 1.4,
	}
	local offsetIndex = 1
	local lastPos = nil
	local lastProgress = os.clock()
	while runId == activeRun and uiStillValid() do
		local waitStart = os.clock()
		if not ensureActive(runId) then
			stopMovement()
			return false, "cancelled"
		end
		local pausedFor = os.clock() - waitStart
		if pausedFor > 0.01 then
			deadline += pausedFor
			lastProgress += pausedFor
		end
		local humanoid, root = getCharacterParts()
		if not humanoid or not root then
			stopMovement()
			return false, "character lost"
		end
		if not prompt:IsDescendantOf(Workspace) or not prompt.Enabled then
			stopMovement()
			return false, "prompt gone"
		end
		if promptInRange(prompt, root) then
			stopMovement()
			return true, "ok(direct)"
		end
		local now = os.clock()
		if now >= deadline or offsetIndex > #offsets then
			break
		end
		sprintApi.update()
		if type(steer) == "table" then
			steer.target = targetPos + offsets[offsetIndex]
			steer.active = true
		end
		if not lastPos or (root.Position - lastPos).Magnitude >= 0.4 then
			lastPos = root.Position
			lastProgress = now
		elseif now - lastProgress >= 1.0 then
			offsetIndex += 1
			lastPos = nil
			lastProgress = now
		end
		task.wait(0.06)
	end
	stopMovement()
	local _, root = getCharacterParts()
	return root ~= nil and prompt:IsDescendantOf(Workspace) and prompt.Enabled and promptInRange(prompt, root), "direct approach ended out of range"
end

-- Tight arrival: after following the path, walk the remaining gap to the chosen
-- floor stand point (or at the prompt itself) until promptInRange is true.
local function settleOntoStand(prompt, candidate, runId, timeout)
	local steer = rawget(__ENV, "__m_steer")
	local deadline = os.clock() + (timeout or CONFIG.ApproachSettleSeconds)
	local lastPos = nil
	local lastProgress = os.clock()
	while runId == activeRun and uiStillValid() do
		local waitStart = os.clock()
		if not ensureActive(runId) then
			stopMovement()
			return false, "cancelled"
		end
		local pausedFor = os.clock() - waitStart
		if pausedFor > 0.01 then
			deadline += pausedFor
			lastProgress += pausedFor
		end
		if os.clock() >= deadline then
			break
		end
		local humanoid, root = getCharacterParts()
		if not humanoid or not root then
			stopMovement()
			return false, "character lost"
		end
		if not prompt:IsDescendantOf(Workspace) or not prompt.Enabled then
			stopMovement()
			return false, "prompt gone"
		end
		if promptInRange(prompt, root) then
			stopMovement()
			return true, "ok(settle)"
		end
		sprintApi.update()
		if type(steer) == "table" then
			if candidate then
				steer.target = candidate.floorPosition
			else
				steer.target = promptWorldPosition(prompt) or root.Position
			end
			steer.active = true
		end
		local now = os.clock()
		if not lastPos or (root.Position - lastPos).Magnitude >= 0.3 then
			lastPos = root.Position
			lastProgress = now
		elseif now - lastProgress >= 0.8 then
			break
		end
		task.wait(0.06)
	end
	stopMovement()
	local _, root = getCharacterParts()
	return root ~= nil and prompt:IsDescendantOf(Workspace) and prompt.Enabled and promptInRange(prompt, root), "settle ended out of range"
end

local function moveToPrompt(prompt, owned, label, expectedAction, runId)
	local startedAt = os.clock()
	local attempts = 0
	local lastReason = "no path tried"
	local failedKeys = {}
	local steer = rawget(__ENV, "__m_steer")

	while runId == activeRun and uiStillValid() do
		local waitStart = os.clock()
		if not ensureActive(runId) then return false, "cancelled" end
		startedAt += os.clock() - waitStart
		local humanoid, root, character = getCharacterParts()
		if not humanoid or not root or not character then return false, "CHARACTER_LOST" end
		if not prompt:IsDescendantOf(Workspace) or not prompt.Enabled then return false, "PROMPT_GONE" end
		if expectedAction and expectedAction ~= "" and tostring(prompt.ActionText) ~= expectedAction then
			return false, "PROMPT_ACTION_CHANGED"
		end
		if promptInRange(prompt, root) then
			stopMovement()
			return true, "ok"
		end
		if os.clock() - startedAt > CONFIG.MaxNavigationSeconds then
			return false, "NAVIGATION_TIMEOUT"
		end

		-- Pot prompts: centre the stand ring on the owning Stove, not on the Pot.
		-- Farm prompts: getOwningStoveForPrompt falls back to the prompt's slot part.
		local anchor = getOwningStoveForPrompt(prompt)
		if not anchor then return false, "NO_STOVE_PARENT" end
		local standOpts = standOptionsForPrompt(prompt)
		standOpts.excludeKeys = failedKeys
		local candidates, candidateError = buildStandCandidates(anchor, owned, character, root, prompt, standOpts)
		if #candidates == 0 and next(failedKeys) ~= nil then
			standOpts.excludeKeys = nil
			candidates, candidateError = buildStandCandidates(anchor, owned, character, root, prompt, standOpts)
		end
		if #candidates == 0 then
			runDetail = string.format("No stand point for %s (%s). Direct approach.", tostring(label), tostring(candidateError))
			updateUi()
			local directOk, directReason = approachPromptDirect(prompt, runId, CONFIG.DirectApproachSeconds)
			if directOk then return true, "ok(direct)" end
			if directReason == "cancelled" then return false, "cancelled" end
			return false, "NO_SAFE_STAND_POINT — " .. tostring(candidateError or "no clear floor point within prompt reach") .. " (direct: " .. tostring(directReason) .. ")"
		end

		state = "navigating"
		local path = nil
		local chosenCandidate = nil
		local maxSlack = if (tonumber(prompt.MaxActivationDistance) or 8) <= 6 then (CONFIG.TightPathFinalSlack or 1.8) else (CONFIG.LongPathFinalSlack or 3.5)
		local candidateLimit = math.min(#candidates, CONFIG.MaxPathCandidates)
		for index = 1, candidateLimit do
			local candWaitStart = os.clock()
			if not ensureActive(runId) then return false, "cancelled" end
			startedAt += os.clock() - candWaitStart
			if os.clock() - startedAt + 3.2 > CONFIG.MaxNavigationSeconds then
				lastReason = "candidate budget reached"
				break
			end
			local candidate = candidates[index]
			runDetail = string.format("Computing path to %s (stand %d/%d).", tostring(label), index, candidateLimit)
			updateUi()
			local candidatePath, pathError = computePath(root.Position, candidate.floorPosition, runId)
			local postWaitStart = os.clock()
			if not ensureActive(runId) then
				if candidatePath then pcall(function() candidatePath:Destroy() end) end
				return false, "cancelled"
			end
			startedAt += os.clock() - postWaitStart
			if candidatePath then
				local waypoints = candidatePath:GetWaypoints()
				local final = waypoints[#waypoints]
				if final then
					local flatDist = (Vector2.new(final.Position.X, final.Position.Z) - Vector2.new(candidate.floorPosition.X, candidate.floorPosition.Z)).Magnitude
					if flatDist <= maxSlack then
						path = candidatePath
						chosenCandidate = candidate
						break
					else
						lastReason = string.format("path ended %.1f studs from stand point", flatDist)
						pcall(function() candidatePath:Destroy() end)
					end
				else
					lastReason = "path returned no final waypoint"
					pcall(function() candidatePath:Destroy() end)
				end
			else
				lastReason = tostring(pathError)
			end
		end

		if not path then
			local bestCand = candidates[1]
			if bestCand and bestCand.distance <= 14 then
				local rp = RaycastParams.new()
				rp.FilterType = Enum.RaycastFilterType.Exclude
				rp.FilterDescendantsInstances = { character }
				rp.IgnoreWater = true
				local hit = Workspace:Raycast(root.Position, bestCand.rootPosition - root.Position, rp)
				if not hit or (hit.Instance and not hit.Instance.CanCollide) then
					runDetail = string.format("Direct short walk to %s.", tostring(label))
					updateUi()
					if type(steer) == "table" then
						steer.target = bestCand.floorPosition
						steer.active = true
					end
					local directEnd = os.clock() + 3.5
					while runId == activeRun and uiStillValid() and not paused and os.clock() < directEnd do
						sprintApi.update()
						local _, curRoot = getCharacterParts()
						if not curRoot then break end
						if promptInRange(prompt, curRoot) then
							stopMovement()
							return true, "ok"
						end
						if (Vector2.new(curRoot.Position.X, curRoot.Position.Z) - Vector2.new(bestCand.floorPosition.X, bestCand.floorPosition.Z)).Magnitude <= 1.5 then
							break
						end
						task.wait(0.06)
					end
					stopMovement()
					local _, afterRoot = getCharacterParts()
					if afterRoot and prompt.Enabled and promptInRange(prompt, afterRoot) then
						return true, "ok"
					end
				end
			end
			attempts += 1
			if attempts >= CONFIG.MaxPathAttempts then
				local directOk, directReason = approachPromptDirect(prompt, runId, CONFIG.DirectApproachSeconds)
				if directOk then return true, "ok(direct)" end
				if directReason == "cancelled" then return false, "cancelled" end
				return false, string.format("NO_PATH — no usable path after %d attempts (%s; direct: %s)", attempts, lastReason, tostring(directReason))
			end
			runDetail = string.format("No valid path yet (%s). Retrying %d/%d.", lastReason, attempts, CONFIG.MaxPathAttempts)
			updateUi()
			stopMovement()
			task.wait(0.4)
			continue
		end

		runDetail = string.format("Moving to %s.", tostring(label))
		updateUi()
		local ok, reason = followPath(path, runId, label)
		if reason == "cancelled" then stopMovement(); return false, "cancelled" end
		if reason == "paused" then
			stopMovement()
			local pauseStart = os.clock()
			if not ensureActive(runId) then return false, "cancelled" end
			startedAt += os.clock() - pauseStart
			continue
		end
		if ok then
			stopMovement()
			local _, currentRoot = getCharacterParts()
			if currentRoot and prompt.Enabled and promptInRange(prompt, currentRoot) then
				return true, "ok"
			end
			local settled, settleReason = settleOntoStand(prompt, chosenCandidate, runId, CONFIG.ApproachSettleSeconds)
			if settled then
				return true, "ok(settle)"
			end
			if settleReason == "cancelled" then return false, "cancelled" end
			if chosenCandidate and chosenCandidate.key then failedKeys[chosenCandidate.key] = true end
			attempts += 1
			lastReason = "arrived outside prompt range"
		else
			if chosenCandidate and chosenCandidate.key then failedKeys[chosenCandidate.key] = true end
			attempts += 1
			lastReason = tostring(reason)
		end
		stopMovement()
		if attempts >= CONFIG.MaxPathAttempts then
			local directOk, directReason = approachPromptDirect(prompt, runId, CONFIG.DirectApproachSeconds)
			if directOk then return true, "ok(direct)" end
			if directReason == "cancelled" then return false, "cancelled" end
			return false, string.format("PATH_FAILED — %s after %d attempts (direct: %s)", lastReason, attempts, tostring(directReason))
		end
		runDetail = string.format("Path failed (%s). Replanning %d/%d.", lastReason, attempts, CONFIG.MaxPathAttempts)
		updateUi()
		task.wait(0.4)
	end
	return false, "cancelled"
end

CONFIG._garage = CONFIG._garage or {}
-- GARAGE_GEOM_BEGIN
function CONFIG._garage.garageFlat(a, b)
	return (Vector2.new(a.X, a.Z) - Vector2.new(b.X, b.Z)).Magnitude
end

function CONFIG._garage.getGarageDoor(owned)
	if not owned then return nil end
	local d = owned:FindFirstChild("Garagedoor", true) or owned:FindFirstChild("GarageDoor", true)
	return if d and d:IsA("BasePart") then d else nil
end

function CONFIG._garage.getGarageDoorPrompt(owned, wantAction)
	if not owned then return nil end
	local want = wantAction and string.lower(wantAction) or nil
	local list, seen = {}, {}
	local door = CONFIG._garage.getGarageDoor(owned)
	local function add(p)
		if p and not seen[p] then
			seen[p] = true
			list[#list + 1] = p
		end
	end
	add(door and directPrompt(door))
	for _, d in ipairs(owned:GetDescendants()) do
		if d:IsA("ProximityPrompt") then
			local a = string.lower(tostring(d.ActionText or ""))
			-- Exact garage actions only: never match "Open safe".
			if a == "open garage" or a == "close garage" then
				add(d)
			end
		end
	end
	for _, p in ipairs(list) do
		local a = string.lower(tostring(p.ActionText or ""))
		if not want or string.find(a, want, 1, true) then
			return p
		end
	end
	return nil
end

function CONFIG._garage.getGarageDoorState(owned)
	local p = CONFIG._garage.getGarageDoorPrompt(owned)
	if not p then return "missing", nil end
	local a = string.lower(tostring(p.ActionText or ""))
	if string.find(a, "close", 1, true) then return "open", p end
	if string.find(a, "open", 1, true) then return "closed", p end
	return "unknown", p
end

function CONFIG._garage.getGarageGeometry(owned)
	local pp = getPlacePartFor(owned, owned)
	if not (pp and pp:IsA("BasePart")) then return nil end
	local center = pp.Position
	local half = pp.Size * 0.5
	local floorTopY = center.Y + pp.Size.Y * 0.5
	local door = CONFIG._garage.getGarageDoor(owned)
	local dir, doorPos = nil, nil
	if door and door:IsA("BasePart") then
		doorPos = door.Position
		local d = Vector3.new(doorPos.X - center.X, 0, doorPos.Z - center.Z)
		if d.Magnitude > 0.5 then dir = d.Unit end
	end
	if not dir then dir = Vector3.new(0, 0, 1) end
	local doorDist = math.max(half.X, half.Z)
	if doorPos then doorDist = math.max(1, CONFIG._garage.garageFlat(doorPos, center)) end
	local exitDist = doorDist + 4.0
	local exitPos = Vector3.new(center.X + dir.X * exitDist, floorTopY, center.Z + dir.Z * exitDist)
	return {
		placePart = pp, center = center, half = half, floorTopY = floorTopY,
		dir = dir, door = door, doorPos = doorPos, doorDist = doorDist, exitPos = exitPos,
	}
end

function CONFIG._garage.garageExteriorStands(owned, prompt, root)
	local info = CONFIG._garage.getGarageGeometry(owned)
	if not info then return {} end
	local character = select(3, getCharacterParts())
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	rp.FilterDescendantsInstances = { character }
	rp.IgnoreWater = true
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	op.FilterDescendantsInstances = { character }
	local base = if info.doorPos then Vector3.new(info.doorPos.X, info.floorTopY, info.doorPos.Z)
		else Vector3.new(info.center.X + info.dir.X * info.doorDist, info.floorTopY, info.center.Z + info.dir.Z * info.doorDist)
	local side = Vector3.new(-info.dir.Z, 0, info.dir.X)
	-- Straight in front of the door first; lateral points only when a pole/fence blocks it.
	local layout = {
		{ 5.5, 0 }, { 4.2, 0 }, { 7.5, 0 }, { 5.5, 2.5 }, { 5.5, -2.5 },
		{ 7.5, 2.5 }, { 7.5, -2.5 }, { 8.5, 0 }, { 4.2, 2.5 }, { 4.2, -2.5 },
		{ 5.5, 5 }, { 5.5, -5 }, { 7.5, 5 }, { 7.5, -5 }, { 8.5, 2.5 }, { 8.5, -2.5 },
	}
	local out, seen = {}, {}
	for _, cfg in ipairs(layout) do
		local d, lat = cfg[1], cfg[2]
		local x = base.X + info.dir.X * d + side.X * lat
		local z = base.Z + info.dir.Z * d + side.Z * lat
		local key = string.format("%.1f:%.1f", x, z)
		if not seen[key] then
			seen[key] = true
			local hit = Workspace:Raycast(Vector3.new(x, info.floorTopY + 8.0, z), Vector3.new(0, -22, 0), rp)
			if hit and hit.Instance and hit.Instance:IsA("BasePart") and hit.Instance.CanCollide
				and hit.Normal.Y >= 0.80 and math.abs(hit.Position.Y - info.floorTopY) <= 3.8 then
				local blocked = false
				for _, part in ipairs(Workspace:GetPartBoundsInBox(CFrame.new(x, hit.Position.Y + 2.45, z), Vector3.new(2.2, 4.5, 2.2), op)) do
					if part:IsA("BasePart") and part.CanCollide and part ~= hit.Instance and part ~= info.placePart then
						blocked = true
						break
					end
				end
				if not blocked then
					local point = Vector3.new(x, hit.Position.Y + CONFIG.RootHeightAboveFloor, z)
					if not prompt or promptInRange(prompt, { Position = point }) then
						out[#out + 1] = {
							floor = hit.Position, point = point,
							distance = if root then (point - root.Position).Magnitude else 0,
							d = d, lat = lat,
						}
					end
				end
			end
		end
	end
	-- Fallback 360-degree ring around the door/prompt for angled or curbed driveways.
	if #out == 0 then
		local anchor = (prompt and promptWorldPosition(prompt)) or base
		for _, rad in ipairs({ 4.0, 6.0, 8.0, 10.0 }) do
			for deg = 0, 330, 30 do
				local r = math.rad(deg)
				local x = anchor.X + math.cos(r) * rad
				local z = anchor.Z + math.sin(r) * rad
				local hit = Workspace:Raycast(Vector3.new(x, info.floorTopY + 8.0, z), Vector3.new(0, -22, 0), rp)
				if hit and hit.Instance and hit.Instance:IsA("BasePart") and hit.Instance.CanCollide
					and hit.Normal.Y >= 0.80 and math.abs(hit.Position.Y - info.floorTopY) <= 4.0 then
					local point = Vector3.new(x, hit.Position.Y + CONFIG.RootHeightAboveFloor, z)
					if not isInsideGarage({ Position = point }, owned)
						and (not prompt or promptInRange(prompt, { Position = point })) then
						out[#out + 1] = {
							floor = hit.Position, point = point,
							distance = if root then (point - root.Position).Magnitude else 0,
							d = rad, lat = deg,
						}
					end
				end
			end
			if #out >= 4 then break end
		end
	end
	return out
end

function CONFIG._garage.garageInteriorStands(owned, prompt, root, target)
	local info = CONFIG._garage.getGarageGeometry(owned)
	if not info then return {} end
	local character = select(3, getCharacterParts())
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	rp.FilterDescendantsInstances = { character }
	rp.IgnoreWater = true
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	op.FilterDescendantsInstances = { character }
	local base = if info.doorPos then Vector3.new(info.doorPos.X, info.floorTopY, info.doorPos.Z)
		else Vector3.new(info.center.X + info.dir.X * info.doorDist, info.floorTopY, info.center.Z + info.dir.Z * info.doorDist)
	local side = Vector3.new(-info.dir.Z, 0, info.dir.X)
	local out, seen = {}, {}
	-- Prefer 5.0-7.5 studs inside the door plane: inside the 10-stud Close Garage
	-- prompt with margin, without walking up against the door.
	local layout = {
		{ 5.0, 0 }, { 6.5, 0 }, { 7.5, 0 }, { 3.8, 0 }, { 5.0, 2.5 }, { 5.0, -2.5 },
		{ 6.5, 2.5 }, { 6.5, -2.5 }, { 7.5, 2.5 }, { 7.5, -2.5 }, { 3.8, 2.5 }, { 3.8, -2.5 },
		{ 8.6, 0 }, { 5.0, 5.0 }, { 5.0, -5.0 }, { 6.5, 5.0 }, { 6.5, -5.0 },
	}
	for _, cfg in ipairs(layout) do
		local along, lat = cfg[1], cfg[2]
		local x = base.X - info.dir.X * along + side.X * lat
		local z = base.Z - info.dir.Z * along + side.Z * lat
		local key = string.format("%.1f:%.1f", x, z)
		if not seen[key] then
			seen[key] = true
			local lp = info.placePart.CFrame:PointToObjectSpace(Vector3.new(x, info.floorTopY, z))
			if math.abs(lp.X) <= info.half.X - 0.7 and math.abs(lp.Z) <= info.half.Z - 0.7 then
				local hit = Workspace:Raycast(Vector3.new(x, info.floorTopY + 5.0, z), Vector3.new(0, -10, 0), rp)
				if hit and isStandFloor(hit, info.placePart) then
					local blocked = false
					for _, part in ipairs(Workspace:GetPartBoundsInBox(CFrame.new(x, hit.Position.Y + 2.45, z), Vector3.new(2.2, 4.5, 2.2), op)) do
						if part:IsA("BasePart") and part.CanCollide and part ~= hit.Instance and part ~= info.placePart then
							blocked = true
							break
						end
					end
					if not blocked then
						local point = Vector3.new(x, hit.Position.Y + CONFIG.RootHeightAboveFloor, z)
						if not prompt or promptInRange(prompt, { Position = point }) then
							out[#out + 1] = {
								floor = hit.Position, point = point,
								distance = if target then CONFIG._garage.garageFlat(point, target)
									elseif root then (point - root.Position).Magnitude else 0,
							}
						end
					end
				end
			end
		end
	end
	if target and #out > 1 then
		table.sort(out, function(a, b) return a.distance < b.distance end)
	end
	return out
end

function CONFIG._garage.garageAbove(root)
	if not root then return nil end
	local best, bestD = nil, math.huge
	for _, model in ipairs(getGarageCandidates()) do
		local pp = getPlacePartFor(model, model)
		if pp and pp:IsA("BasePart") then
			local lp = pp.CFrame:PointToObjectSpace(root.Position)
			local half = pp.Size / 2
			local h = root.Position.Y - (pp.Position.Y + pp.Size.Y * 0.5)
			if h > 8.5 and h < 40 and math.abs(lp.X) <= half.X + 4.0 and math.abs(lp.Z) <= half.Z + 4.0 then
				local d = CONFIG._garage.garageFlat(root.Position, pp.Position)
				if d < bestD then
					best, bestD = model, d
				end
			end
		end
	end
	return best
end

function CONFIG._garage.garageLineClear(root, target, character)
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	rp.FilterDescendantsInstances = if character then { character } else {}
	rp.IgnoreWater = true
	local from = root.Position
	local to = Vector3.new(target.X, from.Y, target.Z)
	for _, lift in ipairs({ 0, 1.4 }) do
		local a = from + Vector3.new(0, lift, 0)
		local b = to + Vector3.new(0, lift, 0)
		local hit = Workspace:Raycast(a, b - a, rp)
		if hit and hit.Instance and hit.Instance.CanCollide then return false end
	end
	return true
end

function CONFIG._garage.garageWaitLanded(info, runId, timeout)
	local dl = os.clock() + (timeout or 4)
	while os.clock() < dl and runId == activeRun and uiStillValid() do
		local hum, r = getCharacterParts()
		if hum and r and r.Position.Y - info.floorTopY <= 4.5 then return r end
		task.wait(0.08)
	end
	local _, r = getCharacterParts()
	return r
end

function CONFIG._garage.leaveGarageRoof(owned, runId)
	local info = CONFIG._garage.getGarageGeometry(owned)
	if not info then return false, "NO_GARAGE_GEOMETRY" end
	local steer = rawget(__ENV, "__m_steer")
	if type(steer) ~= "table" then return false, "NO_STEER" end
	local side = Vector3.new(-info.dir.Z, 0, info.dir.X)
	local radius = math.max(info.half.X, info.half.Z) + 8
	local goals = {
		Vector3.new(info.exitPos.X + info.dir.X * 3, info.floorTopY, info.exitPos.Z + info.dir.Z * 3),
		Vector3.new(info.center.X + side.X * radius, info.floorTopY, info.center.Z + side.Z * radius),
		Vector3.new(info.center.X - side.X * radius, info.floorTopY, info.center.Z - side.Z * radius),
	}
	for _, goal in ipairs(goals) do
		local deadline = os.clock() + 7.0
		steer.walkOnly = true
		steer.target = Vector3.new(goal.X, info.floorTopY, goal.Z)
		steer.active = true
		while runId == activeRun and uiStillValid() and os.clock() < deadline do
			if not ensureActive(runId) then
				stopMovement()
				return false, "cancelled"
			end
			local hum, root = getCharacterParts()
			if not hum or not root then
				stopMovement()
				return false, "CHARACTER_LOST"
			end
			steer.target = Vector3.new(goal.X, info.floorTopY, goal.Z)
			steer.active = true
			if root.Position.Y - info.floorTopY <= 8.5 then
				stopMovement()
				return true, "off_roof"
			end
			task.wait(0.06)
		end
		stopMovement()
	end
	return false, "roof_exit_failed"
end

function CONFIG._garage.garagePickInteriorStand(owned, prompt, root, target)
	local stands = CONFIG._garage.garageInteriorStands(owned, prompt, root, target)
	if target or #stands == 0 then return stands[1] end
	local character = select(3, getCharacterParts())
	local best, bestD = nil, math.huge
	for _, c in ipairs(stands) do
		if CONFIG._garage.garageLineClear(root, c.point, character) then
			local d = CONFIG._garage.garageFlat(root.Position, c.point)
			if d < bestD then
				best, bestD = c, d
			end
		end
	end
	return best or stands[1]
end

function CONFIG._garage.garageMoveInsideForDoor(owned, prompt, runId)
	local steer = rawget(__ENV, "__m_steer")
	if type(steer) ~= "table" then return false end
	local _, root = getCharacterParts()
	if not root then return false end
	local pick = CONFIG._garage.garagePickInteriorStand(owned, prompt, root)
	if not pick then return false end
	steer.walkOnly = true
	steer.target = pick.point
	steer.active = true
	local dl = os.clock() + 3.5
	while os.clock() < dl and runId == activeRun and uiStillValid() and not paused do
		local _, rr = getCharacterParts()
		if not rr then break end
		if promptInRange(prompt, rr) or CONFIG._garage.garageFlat(rr.Position, pick.point) <= 1.2 then break end
		steer.target = pick.point
		steer.active = true
		task.wait(0.06)
	end
	stopMovement()
	return true
end

function CONFIG._garage.closeDoor(owned, runId)
	if not owned then return false, "NO_GARAGE" end
	if not CONFIG._garage.getGarageGeometry(owned) then return false, "NO_GARAGE_PLACEPART" end
	for attempt = 1, 3 do
		local _, root = getCharacterParts()
		if not root then return false, "CHARACTER_LOST" end
		local state, prompt = CONFIG._garage.getGarageDoorState(owned)
		if state == "closed" or state == "missing" then return true, "closed" end
		if not isInsideGarage(root, owned) then return false, "NOT_INSIDE" end
		if prompt and prompt.Enabled and not promptInRange(prompt, root) then
			CONFIG._garage.garageMoveInsideForDoor(owned, prompt, runId)
		end
		_, root = getCharacterParts()
		if not (root and isInsideGarage(root, owned)) then return false, "LEFT_GARAGE" end
		state, prompt = CONFIG._garage.getGarageDoorState(owned)
		if state == "closed" or state == "missing" then return true, "closed" end
		if not (prompt and prompt.Enabled and promptInRange(prompt, root)) then
			task.wait(0.2)
			continue
		end
		local before = tostring(prompt.ActionText)
		local ok = activatePrompt(prompt, before, runId)
		if ok and waitFor(runId, 2.5, function()
			local st = CONFIG._garage.getGarageDoorState(owned)
			return st == "closed" or st == "missing"
		end) then
			mlog("GARAGE_DOOR_CLOSED action=" .. before)
			return true, "closed"
		end
		mlog("GARAGE_DOOR_CLOSE_RETRY attempt=" .. tostring(attempt) .. " ok=" .. tostring(ok))
		task.wait(0.25)
	end
	mlog("GARAGE_DOOR_CLOSE_FAIL " .. tostring(owned:GetFullName()))
	return false, "close_not_confirmed"
end

function CONFIG._garage.garageOpenDoor(owned, runId)
	if not CONFIG._garage.getGarageGeometry(owned) then return false, "NO_GARAGE" end
	local state = CONFIG._garage.getGarageDoorState(owned)
	if state == "open" then return true, "already_open" end
	if state ~= "closed" then return false, "DOOR_PROMPT_MISSING" end
	for attempt = 1, 3 do
		local _, root = getCharacterParts()
		if not root then return false, "CHARACTER_LOST" end
		local st, prompt = CONFIG._garage.getGarageDoorState(owned)
		if st == "open" then return true, "open" end
		if not prompt then return false, "DOOR_PROMPT_MISSING" end
		if not promptInRange(prompt, root) then
			if not isInsideGarage(root, owned) then return false, "OUTSIDE_OUT_OF_RANGE" end
			CONFIG._garage.garageMoveInsideForDoor(owned, prompt, runId)
		end
		_, root = getCharacterParts()
		if root and prompt.Enabled and promptInRange(prompt, root) then
			local before = tostring(prompt.ActionText)
			local ok = activatePrompt(prompt, before, runId)
			if ok and waitFor(runId, 2.5, function() return CONFIG._garage.getGarageDoorState(owned) == "open" end) then
				mlog("GARAGE_DOOR_OPENED action=" .. before)
				return true, "open"
			end
		end
		mlog("GARAGE_DOOR_OPEN_RETRY attempt=" .. tostring(attempt))
		task.wait(0.25)
	end
	return false, "open_not_confirmed"
end
CONFIG._closeGarageDoor = CONFIG._garage.closeDoor
-- GARAGE_GEOM_END

local function returnToAnchor(runId, anchor, owned)
	local attempts = 0
	local lastReason = "no path tried"
	local function anchorSatisfied(r)
		if not r then return false end
		if owned then return isInsideGarage(r, owned) end
		return (r.Position - anchor).Magnitude <= CONFIG.AnchorReachedRadius
	end
	while runId == activeRun and uiStillValid() and attempts < 2 do
		if not ensureActive(runId) then return false, "cancelled" end
		local humanoid, root = getCharacterParts()
		if not humanoid or not root then return false, "CHARACTER_LOST" end
		if anchorSatisfied(root) then
			if owned then
				local okC, closeErr = CONFIG._closeGarageDoor(owned, runId)
				if not okC then return false, "DOOR_CLOSE_FAILED — " .. tostring(closeErr) end
			end
			return true, "already inside"
		end
		if owned then
			if type(CONFIG._ensureInsideGarage) ~= "function" then
				return false, "GARAGE_NAV_NOT_READY"
			end
			local okIn, inErr = CONFIG._ensureInsideGarage(owned, runId, { target = anchor })
			if okIn then
				local _, hr = getCharacterParts()
				if anchorSatisfied(hr) then return true, "returned" end
				lastReason = "entry succeeded but not inside bounds"
			elseif inErr == "cancelled" then
				return false, "cancelled"
			else
				lastReason = tostring(inErr)
			end
			attempts += 1
			task.wait(0.3)
			continue
		end
		-- Non-garage callers: keep the original anchor-only path.
		local path, pathError = computePath(root.Position, anchor, runId)
		if not path then
			lastReason = tostring(pathError)
			attempts += 1
			task.wait(0.3)
			continue
		end
		local ok, reason = followPath(path, runId, "home anchor")
		if ok then
			stopMovement()
			local _, homeRoot = getCharacterParts()
			if anchorSatisfied(homeRoot) then
				return true, "returned"
			end
			lastReason = "path ended outside anchor/garage"
			attempts += 1
			task.wait(0.3)
			continue
		end
		if reason == "paused" then
			stopMovement()
			if not ensureActive(runId) then return false, "cancelled" end
			continue
		end
		if reason == "cancelled" then stopMovement(); return false, "cancelled" end
		attempts += 1
		lastReason = tostring(reason)
		stopMovement()
		task.wait(0.3)
	end
	return false, lastReason
end

local function finishWithError(runId, code, detail)
	if runId ~= activeRun or not uiStillValid() then
		return
	end
	stopMovement()
	paused = false
	state = "error"
	lastError = code .. " — " .. detail
	runDetail = "Automation stopped."
	pcall(mlog, "RUN_ERROR " .. tostring(code) .. " " .. tostring(detail))
	updateUi()
end

local function isPotName(name)
	local n = tostring(name)
	return n == "Pot" or string.match(n, "^Pot ?%d+$") ~= nil
end

local function directPots(stove)
	local pots = {}
	if not stove then
		return pots
	end
	-- Live upgrades may name slots Pot / Pot1 / Pot 2 or nest them one level.
	for _, descendant in ipairs(stove:GetDescendants()) do
		if descendant:IsA("BasePart") and isPotName(descendant.Name) then
			table.insert(pots, descendant)
		end
	end
	return pots
end

local function ownedOccupiedCount(stove)
	local count = 0
	for _, pot in ipairs(directPots(stove)) do
		if pot:GetAttribute("Occupied") == true and sameUser(pot:GetAttribute("OwnerUserId"), LocalPlayer.UserId) then
			count += 1
		end
	end
	return count
end

local function anyOccupiedCount(stove)
	local count = 0
	for _, pot in ipairs(directPots(stove)) do
		if pot:GetAttribute("Occupied") == true then
			count += 1
		end
	end
	return count
end

local function placePots(runId, owned)
	local placementStarted = os.clock()
	local placementAttempts = 0
	local blocked = {}
	local stoveStartedAt = {}
	local stoveAttempts = {}
	local placedTotal = 0
	local lastFailure = nil
	local idleNoPromptSince = nil
	while runId == activeRun and uiStillValid() do
		if not ensureActive(runId) then
			return false, "cancelled"
		end
		local stoves = discoverStoves(owned)
		currentStoves = stoves
		local _, root = getCharacterParts()
		local totalOwned, totalSlots = 0, 0
		local targetStove, targetPrompt, targetIndex = nil, nil, 0
		local bestScore = math.huge
		for stoveIndex, stove in ipairs(stoves) do
			local prompt = directPrompt(stove)
			local pots = directPots(stove)
			local ownedCount = ownedOccupiedCount(stove)
			totalOwned += ownedCount
			totalSlots += #pots
			if not blocked[stove] and prompt and prompt.Enabled
				and string.find(string.lower(tostring(prompt.ActionText)), "place", 1, true)
				and ownedCount < #pots then
				-- Round-robin: least-filled stove first, ties broken by distance.
				local score = ownedCount * 1000 + (if root then (stove.Position - root.Position).Magnitude else 0)
				if score < bestScore then
					bestScore = score
					targetStove, targetPrompt, targetIndex = stove, prompt, stoveIndex
				end
			end
		end
		-- Exact target: stop once the placed pots cover the remaining Golden Fries.
		-- Odd targets use one regular pot (1 GF), so ceil(rem/2) is still the pot count.
		if workerMode == "golden" and totalOwned > 0 then
			local remGf = math.max(0, (goldenApi.cfg.desired or 12) - (goldenApi.cfg.produced or 0))
			local maxNeededPots = math.max(1, math.ceil(remGf / 2))
			local wantReg = (remGf % 2 == 1)
			local regOwned = 0
			if wantReg then
				for _, stove in ipairs(stoves) do
					for _, pot in ipairs(directPots(stove)) do
						if pot:GetAttribute("Occupied") == true and sameUser(pot:GetAttribute("OwnerUserId"), LocalPlayer.UserId) then
							if getPotKind(pot, directPrompt(pot)) == "regular" then regOwned += 1 end
						end
					end
				end
			end
			local needMoreRegular = wantReg and regOwned == 0 and totalOwned < totalSlots
			if not needMoreRegular and totalOwned >= maxNeededPots then
				return true, string.format("target_ready %d/%d", totalOwned, totalSlots)
			end
		end
		if not targetPrompt then
			if totalSlots > 0 and totalOwned >= totalSlots then
				return true, string.format("full %d/%d", totalOwned, totalSlots)
			end
			local allBlocked = true
			for _, stove in ipairs(stoves) do
				if not blocked[stove] then
					allBlocked = false
					break
				end
			end
			if allBlocked then
				if totalOwned > 0 then
					return true, string.format("partial %d/%d — all remaining stoves blocked (%s)", totalOwned, totalSlots, tostring(lastFailure))
				end
				return false, "PLACEMENT_FAILED — all stoves blocked: " .. tostring(lastFailure)
			end
			if totalOwned > 0 then
				-- Replication grace: a live stove can re-enable Place Pot a beat
				-- after the previous pot appears. Wait briefly, then go cook with
				-- whatever was actually placed instead of aborting the run.
				if not idleNoPromptSince then idleNoPromptSince = os.clock() end
				if os.clock() - idleNoPromptSince >= 2.5 then
					return true, string.format("partial %d/%d%s", totalOwned, totalSlots, if lastFailure then " — " .. tostring(lastFailure) else "")
				end
				runDetail = string.format("Placed %d/%d pots so far. Waiting for another Place Pot prompt...", totalOwned, totalSlots)
				updateUi()
				task.wait(0.25)
				continue
			end
			-- No owned pots yet: allow up to 6 s for the first pot/prompt to appear.
			if os.clock() - placementStarted < 6 then
				runDetail = "Waiting for a stove Place Pot prompt..."
				updateUi()
				task.wait(0.25)
				continue
			end
			return false, string.format("PLACEMENT_FAILED — 0/%d pots placed%s", totalSlots, if lastFailure then "; " .. tostring(lastFailure) else "; no enabled Place Pot prompt")
		end
		idleNoPromptSince = nil
		placementAttempts += 1
		if placementAttempts > CONFIG.MaxPlacementAttempts or os.clock() - placementStarted > CONFIG.MaxPlacementSeconds then
			if placedTotal > 0 or totalOwned > 0 then
				return true, string.format("partial %d/%d — placement budget exhausted (%s)", totalOwned, totalSlots, tostring(lastFailure))
			end
			return false, string.format("PLACEMENT_TIMEOUT — %d attempts in %.1fs", placementAttempts - 1, os.clock() - placementStarted)
		end
		local startedForStove = stoveStartedAt[targetStove] or os.clock()
		stoveStartedAt[targetStove] = startedForStove
		stoveAttempts[targetStove] = (stoveAttempts[targetStove] or 0) + 1
		if stoveAttempts[targetStove] > CONFIG.MaxPlacementsPerStove or os.clock() - startedForStove > CONFIG.PerStovePlacementSeconds then
			blocked[targetStove] = true
			lastFailure = string.format("Stove %d exhausted placement budget", targetIndex)
			mlog("PLACE_STOVE_BLOCKED " .. lastFailure)
			continue
		end

		local beforeOccupied = ownedOccupiedCount(targetStove)
		local beforeAny = anyOccupiedCount(targetStove)
		local action = tostring(targetPrompt.ActionText)
		state = "navigating"
		runDetail = string.format("Walking to Stove %d for pot placement (%d/%d placed).", targetIndex, totalOwned, totalSlots)
		updateUi()
		local moved, moveError = moveToPrompt(targetPrompt, owned, "Stove " .. targetIndex .. " placement", action, runId)
		if not moved then
			if moveError == "cancelled" then
				return false, "cancelled"
			end
			-- Per-stove isolation: one unreachable stove must not abort the run.
			blocked[targetStove] = true
			lastFailure = string.format("Stove %d navigation: %s", targetIndex, tostring(moveError))
			mlog("PLACE_STOVE_BLOCKED " .. lastFailure)
			task.wait(0.2)
			continue
		end
		if not ensureActive(runId) then
			return false, "cancelled"
		end

		local livePrompt = directPrompt(targetStove)
		if livePrompt ~= targetPrompt or not livePrompt.Enabled or tostring(livePrompt.ActionText) ~= action then
			continue
		end
		-- Walk closer before holding E: being at the outer activation edge caused Place Pot
		-- to fall through / not confirm. Aim to be within ~1.4 studs inside prompt reach.
		do
			local _, pr = getCharacterParts()
			local ppos = promptWorldPosition(livePrompt)
			local maxD = tonumber(livePrompt.MaxActivationDistance) or 8
			if pr and ppos and (pr.Position - ppos).Magnitude > (maxD - 1.4) then
				mlog(string.format("PLACE_CLOSER dist=%.2f max=%.2f", (pr.Position - ppos).Magnitude, maxD))
				local closerOk, closerErr = approachPromptDirect(livePrompt, runId, 2.5)
				if not closerOk and closerErr == "cancelled" then return false, "cancelled" end
				task.wait(0.12)
			end
		end
		-- Prefer Large Cooking Pot first, then regular Cooking Pot (from Character, Backpack, or M inventory)
		local potEquipped = false
		pcall(function()
			local hum, _, ch = getCharacterParts()
			if not (hum and ch) then return end
			local bp = LocalPlayer:FindFirstChildOfClass("Backpack")
			local potOrder = { "Large Cooking Pot", "Cooking Pot" }
			if workerMode == "golden" and ((goldenApi.cfg.desired or 0) % 2 == 1) then
				potOrder = { "Cooking Pot", "Large Cooking Pot" }
			end
			for _, potName in ipairs(potOrder) do
				local tool = ch:FindFirstChild(potName) or (bp and bp:FindFirstChild(potName))
				if not tool and goldenApi and goldenApi.findMainSlot then
					local slot = goldenApi.findMainSlot(potName)
					if slot then
						goldenApi.callInventory("UseItem", { Slot = slot })
						local untilT = os.clock() + 1.4
						while os.clock() < untilT do
							tool = ch:FindFirstChild(potName) or (bp and bp:FindFirstChild(potName))
							if tool then break end
							task.wait(0.08)
						end
					end
				end
				if tool and tool:IsA("Tool") then
					if tool.Parent ~= ch then
						pcall(function() hum:EquipTool(tool) end)
						local eqUntil = os.clock() + 1.2
						while tool.Parent ~= ch and os.clock() < eqUntil do task.wait(0.05) end
					end
					if tool.Parent == ch then
						potEquipped = true
						break
					end
				end
			end
		end)
		if not potEquipped then
			local hasAnyPot = (goldenApi and (goldenApi.getCount("Large Cooking Pot") + goldenApi.getCount("Cooking Pot")) or 0) > 0
			if not hasAnyPot then
				if totalOwned > 0 then
					mlog(string.format("PLACE_POTS_DONE placed=%d/%d (no more pots carried)", totalOwned, totalSlots))
					return true, string.format("placed %d/%d", totalOwned, totalSlots)
				end
				return false, "NO_POTS_TO_PLACE — no Large Cooking Pot or Cooking Pot in inventory/backpack"
			end
		end
		local finalPrompt = directPrompt(targetStove)
		if not finalPrompt or not finalPrompt.Enabled or tostring(finalPrompt.ActionText) ~= action then
			continue
		end
		targetPrompt = finalPrompt
		state = "interacting"
		runDetail = string.format("Placing pot on Stove %d.", targetIndex)
		updateUi()
		local triggered, triggerError = activatePrompt(targetPrompt, action, runId)
		if not triggered then
			if triggerError == "prompt is no longer usable" or triggerError == "prompt changed during settle" then
				continue
			end
			blocked[targetStove] = true
			lastFailure = string.format("Stove %d trigger: %s", targetIndex, tostring(triggerError))
			mlog("PLACE_STOVE_BLOCKED " .. lastFailure)
			task.wait(0.25)
			continue
		end
		-- 4.0 s confirmation: accept owned-occupied growth, any-occupied growth,
		-- or the prompt leaving the place state (live attributes can lag).
		local confirmed = waitFor(runId, CONFIG.PlaceConfirmTimeout, function()
			if ownedOccupiedCount(targetStove) > beforeOccupied then return true end
			if anyOccupiedCount(targetStove) > beforeAny then return true end
			local live = directPrompt(targetStove)
			if not live then return true end
			return (not live.Enabled) or (not string.find(string.lower(tostring(live.ActionText)), "place", 1, true))
		end)
		if not confirmed then
			local live = directPrompt(targetStove)
			lastFailure = string.format("Stove %d place confirm %.1fs timeout (owned=%d any=%d prompt=%s enabled=%s)", targetIndex, CONFIG.PlaceConfirmTimeout, ownedOccupiedCount(targetStove), anyOccupiedCount(targetStove), tostring(live and live.ActionText), tostring(live and live.Enabled))
			mlog("PLACE_NOT_CONFIRMED " .. lastFailure)
			-- Retry once after a slow replication; then isolate this stove only.
			if (stoveAttempts[targetStove] or 0) >= 2 then
				blocked[targetStove] = true
			end
			task.wait(0.3)
			continue
		end
		-- Confirmation may have come from Occupied=true before OwnerUserId
		-- replicated. Give ownership a short extra beat so collectOccupiedPots
		-- does not miss the pot we just placed.
		if ownedOccupiedCount(targetStove) <= beforeOccupied and anyOccupiedCount(targetStove) > beforeAny then
			waitFor(runId, 1.5, function()
				return ownedOccupiedCount(targetStove) > beforeOccupied
			end)
		end
		placedTotal += 1
		stoveAttempts[targetStove] = 0
		stoveStartedAt[targetStove] = os.clock()
		-- Let the new pot's attributes settle before picking the next stove.
		task.wait(0.2)
	end
	return false, "cancelled"
end

local function collectOccupiedPots(owned, stoves)
	local records = {}
	for stoveIndex, stove in ipairs(stoves) do
		local potIndex = 0
		for _, pot in ipairs(directPots(stove)) do
			potIndex += 1
			if pot:GetAttribute("Occupied") == true and sameUser(pot:GetAttribute("OwnerUserId"), LocalPlayer.UserId) then
				local prompt = directPrompt(pot)
				local kind = getPotKind(pot, prompt)
				table.insert(records, {
					stove = stove,
					stoveIndex = stoveIndex,
					pot = pot,
					potIndex = potIndex,
					label = string.format("Stove %d pot %d", stoveIndex, potIndex),
					kind = kind,
					target = CONFIG.TargetPotatoes[kind],
					cookStartedAt = nil,
					taken = false,
					failed = false,
				})
			end
		end
	end
	return records
end

local function isOilAction(action)
	return string.find(string.lower(tostring(action or "")), "oil", 1, true) ~= nil
end

local function isIngredientAction(action)
	local a = string.lower(tostring(action or ""))
	if string.find(a, "take", 1, true) then
		return false
	end
	if a == "add ingredients" then
		return true
	end
	local addVerb = string.find(a, "add", 1, true) ~= nil or string.find(a, "put", 1, true) ~= nil
	return addVerb and (string.find(a, "ingredient", 1, true) ~= nil or string.find(a, "potato", 1, true) ~= nil)
end

local function isTakeoutAction(action)
	local a = string.lower(tostring(action or ""))
	return string.find(a, "take", 1, true) ~= nil and (string.find(a, "fries", 1, true) ~= nil or string.find(a, "potato", 1, true) ~= nil)
end

local function ensurePotFilled(runId, rec, owned)
	local pot = rec.pot
	local target = rec.target
	if not target then
		return false, "UNKNOWN_POT_TYPE — cannot determine potato target for " .. rec.label
	end

	local OIL_NAMES = { "Cooking Oil", "CookingOil", "Oil" }
	local POTATO_NAMES = { "Potato", "Potatoes" }

	local function nameMatches(actual, candidates)
		local low = string.lower(tostring(actual or ""))
		for _, want in ipairs(candidates) do
			if low == string.lower(want) then return true end
		end
		return false
	end

	local function findToolInContainers(candidates)
		local _, _, ch = getCharacterParts()
		local bp = LocalPlayer:FindFirstChildOfClass("Backpack")
		for _, cont in ipairs({ ch, bp }) do
			if cont then
				for _, it in ipairs(cont:GetChildren()) do
					if it:IsA("Tool") and nameMatches(it.Name, candidates) then
						return it
					end
				end
			end
		end
		return nil
	end

	local function findMainSlotAny(candidates)
		if not (goldenApi and goldenApi.readMain) then return nil end
		local main = goldenApi.readMain()
		if type(main) ~= "table" then return nil end
		local maxSlots = if goldenApi.maxMainSlots then goldenApi.maxMainSlots() else 30
		for i = 1, maxSlots do
			local item = main["M" .. i]
			if type(item) == "table" and nameMatches(item.Name, candidates) and (tonumber(item.Count) or 1) > 0 then
				return "M" .. i
			end
		end
		return nil
	end

	local function countItemTotal(candidates)
		local total = 0
		if goldenApi and goldenApi.readMain then
			local main = goldenApi.readMain()
			if type(main) == "table" then
				for slot, item in pairs(main) do
					if type(slot) == "string" and string.sub(slot, 1, 1) == "M" and type(item) == "table" and nameMatches(item.Name, candidates) then
						total += tonumber(item.Count) or 0
					end
				end
			end
		end
		local _, _, ch = getCharacterParts()
		local bp = LocalPlayer:FindFirstChildOfClass("Backpack")
		for _, cont in ipairs({ ch, bp }) do
			if cont then
				for _, it in ipairs(cont:GetChildren()) do
					if it:IsA("Tool") and nameMatches(it.Name, candidates) then
						total += 1
					end
				end
			end
		end
		return total
	end

	local function potHasOil(p)
		if visiblePotatoData(p) > 0 then return true end
		for _, attr in ipairs({ "HasOil", "OilAdded", "Oil" }) do
			local v = p:GetAttribute(attr)
			if v == true or (type(v) == "number" and v > 0) then return true end
		end
		for _, d in ipairs(p:GetDescendants()) do
			if d:IsA("BasePart") and string.find(string.lower(d.Name), "oil", 1, true) and d.Transparency < 0.5 then
				return true
			end
		end
		return false
	end

	local function equipCookTool(candidates, label)
		local hum, _, ch = getCharacterParts()
		if not (hum and ch) then return nil, "CHARACTER_LOST" end
		local tool = findToolInContainers(candidates)
		if not tool and goldenApi and goldenApi.callInventory then
			local slot = findMainSlotAny(candidates)
			if not slot and goldenApi.refreshInventory then
				pcall(goldenApi.refreshInventory)
				slot = findMainSlotAny(candidates)
			end
			if slot then
				local okUse, errUse = goldenApi.callInventory("UseItem", { Slot = slot })
				mlog("COOK_USEITEM " .. tostring(label) .. " slot=" .. tostring(slot) .. " ok=" .. tostring(okUse) .. " err=" .. tostring(errUse))
				local pullUntil = os.clock() + 2.0
				while os.clock() < pullUntil and runId == activeRun and uiStillValid() do
					tool = findToolInContainers(candidates)
					if tool then break end
					task.wait(0.06)
				end
			end
		end
		if not tool then
			return nil, "MISSING_" .. string.upper(string.gsub(tostring(label), "%s+", "_"))
		end
		if tool.Parent ~= ch then
			pcall(function() hum:EquipTool(tool) end)
			local eqUntil = os.clock() + 1.5
			while tool.Parent ~= ch and os.clock() < eqUntil and runId == activeRun and uiStillValid() do
				task.wait(0.05)
			end
		end
		if tool.Parent ~= ch then
			return nil, "EQUIP_FAILED — " .. tostring(tool.Name)
		end
		-- Let equip replicate to the server before triggering the stove prompt
		task.wait(0.18)
		return tool, nil
	end

	local function isClearPotAction(act)
		local a = string.lower(tostring(act or ""))
		if string.find(a, "take", 1, true) then return false end
		if string.find(a, "collect", 1, true) and (string.find(a, "fries", 1, true) or string.find(a, "soggy", 1, true) or string.find(a, "burnt", 1, true)) then
			return true
		end
		return (string.find(a, "empty", 1, true) ~= nil or string.find(a, "clean", 1, true) ~= nil) and string.find(a, "pot", 1, true) ~= nil
	end

	local function promptIngredientProgress(act)
		local cur, maxN = string.match(tostring(act or ""), "%(%s*(%d+)%s*/%s*(%d+)%s*%)")
		return tonumber(cur), tonumber(maxN)
	end

	local function tryAddOilNow(reasonTag)
		for oilTry = 1, 3 do
			if not ensureActive(runId) then return false, "cancelled" end
			if not pot:IsDescendantOf(Workspace) then return false, "POT_LOST — " .. rec.label end
			local p0 = directPrompt(pot)
			if not p0 then return false, "NO_POT_PROMPT — " .. rec.label end
			if not p0.Enabled then
				local becameOn = waitFor(runId, 2.0, function()
					local lp = directPrompt(pot)
					return lp ~= nil and lp.Enabled
				end)
				p0 = directPrompt(pot)
				if not becameOn or not p0 or not p0.Enabled then
					return false, "OIL_PROMPT_DISABLED — " .. rec.label
				end
			end
			-- Equip Cooking Oil BEFORE walking/triggering so the server always sees Oil in hand
			local oilTool, oilErr = equipCookTool(OIL_NAMES, "Cooking Oil")
			if not oilTool then
				if reasonTag == "precheck" then
					return false, "no_oil_for_precheck"
				end
				return false, tostring(oilErr) .. " — need 1 Cooking Oil for " .. rec.label
			end
			runDetail = string.format("Adding Cooking Oil to %s (%d/3).", rec.label, oilTry)
			updateUi()
			local moved, moveError = moveToPrompt(p0, owned, rec.label .. " oil", "", runId)
			if not moved then
				if moveError == "cancelled" then return false, "cancelled" end
				return false, "NAVIGATION_FAILED — " .. tostring(moveError)
			end
			if not ensureActive(runId) then return false, "cancelled" end
			-- Re-verify tool is still held and re-read LIVE prompt text after equipping/walking
			local humNow, rootNow, chNow = getCharacterParts()
			if not (humNow and rootNow and chNow) then return false, "CHARACTER_LOST" end
			if oilTool.Parent ~= chNow then
				oilTool, oilErr = equipCookTool(OIL_NAMES, "Cooking Oil")
				if not oilTool then return false, tostring(oilErr) end
			end
			local livePrompt = directPrompt(pot)
			if not livePrompt or not livePrompt.Enabled then
				task.wait(0.25)
				continue
			end
			-- Close tiny settling drift before pressing E (prevents PROMPT_FAIL unusable on Add Cooking Oil).
			if not promptInRange(livePrompt, rootNow) then
				pcall(approachPromptDirect, livePrompt, runId, 2.2)
				_, rootNow = getCharacterParts()
				livePrompt = directPrompt(pot)
				if not livePrompt or not livePrompt.Enabled then task.wait(0.25); continue end
			end
			local liveAction = tostring(livePrompt.ActionText)
			if reasonTag == "explicit" and not isOilAction(liveAction) then
				-- Prompt already moved past oil stage
				rec.oilAdded = true
				return true, "already_oiled"
			end
			local oilBefore = countItemTotal(OIL_NAMES)
			state = "interacting"
			runDetail = "Pouring 1 Cooking Oil into " .. rec.label .. "."
			updateUi()
			-- Pass "" for expectedAction so a live label switch ("Add Oil First" -> "Add Cooking Oil")
			-- right after equipping Cooking Oil never causes activatePrompt to reject it.
			local triggered, triggerError = activatePrompt(livePrompt, "", runId)
			if not triggered then
				mlog("OIL_TRIGGER_RETRY " .. rec.label .. " try=" .. oilTry .. " err=" .. tostring(triggerError))
				task.wait(0.3)
				continue
			end
			local timeout = if reasonTag == "precheck" then 2.2 else CONFIG.OilConfirmTimeout
			local confirmed = waitFor(runId, timeout, function()
				local lp = directPrompt(pot)
				local at = lp and tostring(lp.ActionText) or ""
				if potHasOil(pot) then return true end
				if countItemTotal(OIL_NAMES) < oilBefore then return true end
				if reasonTag == "explicit" then
					return (not lp) or (not lp.Enabled) or (not isOilAction(at))
				end
				return at ~= liveAction
			end)
			if confirmed then
				rec.oilAdded = true
				mlog(string.format("OIL_ADDED_OK %s mode=%s try=%d", rec.label, tostring(reasonTag), oilTry))
				pcall(function() humNow:UnequipTools() end)
				task.wait(0.15)
				return true, "oil_added"
			end
			if reasonTag == "precheck" then
				-- Prompt stayed on "Add Ingredients" and oil wasn't consumed: pot already has oil.
				rec.oilAdded = true
				pcall(function() humNow:UnequipTools() end)
				task.wait(0.12)
				return true, "already_oiled_precheck"
			end
			mlog(string.format("OIL_CONFIRM_RETRY %s try=%d/3 action=%s", rec.label, oilTry, tostring(liveAction)))
			task.wait(0.35)
		end
		return false, "OIL_NOT_CONFIRMED — prompt stayed on an oil action for " .. rec.label
	end

	while runId == activeRun and uiStillValid() do
		if not ensureActive(runId) then
			return false, "cancelled"
		end
		if not pot:IsDescendantOf(Workspace) then
			return false, "POT_LOST — " .. rec.label
		end
		local prompt = directPrompt(pot)
		if not prompt then
			return false, "NO_POT_PROMPT — " .. rec.label
		end
		local action = tostring(prompt.ActionText)

		-- Stage 1: Explicit Oil stage ("Add Oil First", "Add Cooking Oil", "Add Oil")
		if isOilAction(action) then
			rec.oilAdded = false
			local okOil, oilRes = tryAddOilNow("explicit")
			if not okOil then
				return false, oilRes
			end
			-- Wait briefly for the prompt to transition to Add Ingredients before looping
			waitFor(runId, 2.0, function()
				local lp = directPrompt(pot)
				return lp ~= nil and lp.Enabled and not isOilAction(tostring(lp.ActionText))
			end)

		-- Stage 2: Ingredients stage (add 1 Cooking Oil first if dry, then 4 potatoes for Large / 2 for Regular)
		elseif isIngredientAction(action) then
			-- Dynamically resync pot kind/target if the server's (0/4) or (0/2) counter disagrees.
			local _, liveMax = promptIngredientProgress(action)
			if liveMax and liveMax >= 4 and target ~= CONFIG.TargetPotatoes.large then
				rec.kind = "large"
				rec.target = CONFIG.TargetPotatoes.large
				rec.profile = nil
				target = rec.target
			elseif liveMax and liveMax == 2 and target ~= CONFIG.TargetPotatoes.regular then
				rec.kind = "regular"
				rec.target = CONFIG.TargetPotatoes.regular
				rec.profile = nil
				target = rec.target
			end
			if not prompt.Enabled then
				return false, "INGREDIENTS_PROMPT_DISABLED — " .. rec.label
			end
			-- Guard against pots whose prompt reads "Add Ingredients" even before oil is poured:
			-- always attempt 1 Cooking Oil first when 0 potatoes are visible and oil isn't confirmed yet.
			if not rec.oilAdded and visiblePotatoData(pot) == 0 and not potHasOil(pot) then
				if goldenApi and goldenApi.readMain and goldenApi.readMain() == nil and goldenApi.refreshInventory then
					pcall(goldenApi.refreshInventory)
				end
				if countItemTotal(OIL_NAMES) > 0 then
					local okPre, preRes = tryAddOilNow("precheck")
					if preRes == "cancelled" then return false, "cancelled" end
					-- Re-read prompt in case oil precheck changed stage
					local postP = directPrompt(pot)
					if postP and isOilAction(tostring(postP.ActionText)) then
						rec.oilAdded = false
						continue
					end
				else
					rec.oilAdded = true
				end
			end

			local presses = 0
			local restage = false
			while presses < target and runId == activeRun and uiStillValid() do
				if not ensureActive(runId) then
					return false, "cancelled"
				end
				if not pot:IsDescendantOf(Workspace) then
					return false, "POT_LOST — " .. rec.label
				end
				prompt = directPrompt(pot)
				if not prompt then
					return false, "POT_PROMPT_LOST — " .. rec.label
				end
				if not isIngredientAction(tostring(prompt.ActionText)) then
					if isOilAction(tostring(prompt.ActionText)) then
						rec.oilAdded = false
					end
					restage = true
					break
				end
				if not prompt.Enabled then
					return false, "INGREDIENTS_PROMPT_DISABLED — " .. rec.label
				end
				local beforeVisible = visiblePotatoData(pot)
				if beforeVisible >= target then
					break
				end
				-- Equip Potato BEFORE moving/triggering so the server always sees Potato in hand
				local potTool, potErr = equipCookTool(POTATO_NAMES, "Potato")
				if not potTool then
					return false, tostring(potErr) .. " — need potatoes for " .. rec.label
				end
				runDetail = string.format("Adding potato %d/%d to %s.", presses + 1, target, rec.label)
				updateUi()
				local moved, moveError = moveToPrompt(prompt, owned, rec.label .. " ingredients", "", runId)
				if not moved then
					if moveError == "cancelled" then
						return false, "cancelled"
					end
					return false, "NAVIGATION_FAILED — " .. tostring(moveError)
				end
				if not ensureActive(runId) then
					return false, "cancelled"
				end
				prompt = directPrompt(pot)
				if not prompt then
					return false, "POT_PROMPT_LOST — " .. rec.label
				end
				local liveActBefore = tostring(prompt.ActionText)
				local beforePromptCur = promptIngredientProgress(liveActBefore)
				if not isIngredientAction(liveActBefore) then
					if isOilAction(liveActBefore) then rec.oilAdded = false end
					restage = true
					break
				end
				if not prompt.Enabled then
					return false, "INGREDIENTS_PROMPT_DISABLED — " .. rec.label
				end
				local humP, rootP, chP = getCharacterParts()
				if humP and chP and potTool.Parent ~= chP then
					potTool = equipCookTool(POTATO_NAMES, "Potato")
				end
				if rootP and not promptInRange(prompt, rootP) then
					pcall(approachPromptDirect, prompt, runId, 2.0)
				end
				state = "interacting"
				local triggered, triggerError = activatePrompt(prompt, "", runId)
				if not triggered then
					return false, "PROMPT_NOT_TRIGGERED — " .. tostring(triggerError)
				end
				presses += 1

				local confirmed = waitFor(runId, CONFIG.IngredientPerPressObserveSeconds + CONFIG.IngredientConfirmTimeout, function()
					local live = directPrompt(pot)
					local liveAct = if live then tostring(live.ActionText) else ""
					local afterCur = promptIngredientProgress(liveAct)
					return visiblePotatoData(pot) > beforeVisible
						or (beforePromptCur ~= nil and afterCur ~= nil and afterCur > beforePromptCur)
						or not live
						or not isIngredientAction(liveAct)
				end)
				local afterVisible = visiblePotatoData(pot)
				local livePrompt = directPrompt(pot)
				local liveAction = if livePrompt then tostring(livePrompt.ActionText) else ""
				local afterPromptCur = promptIngredientProgress(liveAction)
				local promptAdvanced = beforePromptCur ~= nil and afterPromptCur ~= nil and afterPromptCur > beforePromptCur

				if afterVisible <= beforeVisible and not promptAdvanced then
					waitFor(runId, 1.2, function()
						local lp = directPrompt(pot)
						local curN = promptIngredientProgress(lp and tostring(lp.ActionText) or "")
						return visiblePotatoData(pot) > beforeVisible or (beforePromptCur ~= nil and curN ~= nil and curN > beforePromptCur)
					end)
					afterVisible = visiblePotatoData(pot)
					livePrompt = directPrompt(pot)
					liveAction = if livePrompt then tostring(livePrompt.ActionText) else ""
					afterPromptCur = promptIngredientProgress(liveAction)
					promptAdvanced = beforePromptCur ~= nil and afterPromptCur ~= nil and afterPromptCur > beforePromptCur
				end
				local effectiveCount = math.max(afterVisible, afterPromptCur or 0)
				if afterVisible <= beforeVisible and not promptAdvanced then
					if effectiveCount >= target then
						rec.cookStartedAt = os.clock()
						return true, "cooking"
					end
					if not isIngredientAction(liveAction) then
						if isOilAction(liveAction) then rec.oilAdded = false end
						restage = true
						break
					end
					return false, string.format("POTATO_NOT_CONFIRMED — press %d/%d on %s left visible count at %d/%d", presses, target, rec.label, effectiveCount, target)
				end
				if effectiveCount >= target or presses >= target then
					if effectiveCount < target then
						return false, string.format("INGREDIENT_TARGET_SHORT — %d presses produced only %d/%d visible on %s", presses, effectiveCount, target, rec.label)
					end
					rec.cookStartedAt = os.clock()
					return true, "cooking"
				end
				if not isIngredientAction(liveAction) then
					if isOilAction(liveAction) then rec.oilAdded = false end
					restage = true
					break
				end
			end
			if restage then
				continue
			end

			local visible = visiblePotatoData(pot)
			if visible >= target then
				rec.cookStartedAt = os.clock()
				return true, "cooking"
			end
			return false, string.format("INGREDIENT_STAGE_INCOMPLETE — %d presses, visible=%d/%d on %s", presses, visible, target, rec.label)

		elseif isClearPotAction(action) then
			runDetail = "Clearing ruined fries from " .. rec.label .. " (" .. action .. ")."
			updateUi()
			local moved, moveError = moveToPrompt(prompt, owned, rec.label .. " clear", action, runId)
			if not moved then
				if moveError == "cancelled" then return false, "cancelled" end
				return false, "NAVIGATION_FAILED — " .. tostring(moveError)
			end
			local liveP = directPrompt(pot)
			if liveP and liveP.Enabled and isClearPotAction(tostring(liveP.ActionText)) then
				state = "interacting"
				local okTrig, trigErr = activatePrompt(liveP, tostring(liveP.ActionText), runId)
				if not okTrig then
					return false, "CLEAR_POT_NOT_TRIGGERED — " .. tostring(trigErr)
				end
				waitFor(runId, 3.0, function()
					local lp = directPrompt(pot)
					return (not pot:IsDescendantOf(Workspace))
						or pot:GetAttribute("Occupied") ~= true
						or (not lp)
						or not isClearPotAction(tostring(lp.ActionText))
				end)
				rec.oilAdded = false
				mlog("POT_RUINED_CLEARED " .. rec.label .. " action=" .. action)
				task.wait(0.2)
				if not pot:IsDescendantOf(Workspace) or pot:GetAttribute("Occupied") ~= true then
					return false, "POT_EMPTIED_AFTER_CLEAR — " .. rec.label
				end
				continue
			end
			task.wait(0.2)
			continue

		elseif isTakeoutAction(action) then
			rec.cookStartedAt = os.clock()
			rec.alreadyReady = true
			return true, "already_ready"

		elseif string.find(string.lower(action), "cook", 1, true) ~= nil then
			local visible = visiblePotatoData(pot)
			if visible >= target then
				rec.cookStartedAt = os.clock()
				return true, "cooking"
			end
			local changed = waitFor(runId, 1.5, function()
				local live = directPrompt(pot)
				return live ~= nil and tostring(live.ActionText) ~= action
			end)
			if changed then
				continue
			end
			return false, "UNEXPECTED_POT_PROMPT — " .. rec.label .. " shows " .. action

		else
			return false, "UNEXPECTED_POT_PROMPT — " .. rec.label .. " shows " .. action
		end
	end
	return false, "cancelled"
end

local function cookProfile(rec)
	local base = CONFIG.FryTime
	if rec.kind == "large" then
		base *= CONFIG.LargeTimeFactor
	end
	return {
		effective = base,
		goldenStart = base * CONFIG.GoldenFrom,
		goldenEnd = base * CONFIG.GoldenTo,
		burnAt = base * CONFIG.BurnAt,
	}
end

local function takeOutPot(runId, rec, owned)
	local pot = rec.pot
	local prompt = directPrompt(pot)
	if not prompt or not prompt.Enabled or not isTakeoutAction(tostring(prompt.ActionText)) then
		return false, "TAKEOUT_NOT_READY"
	end
	local action = tostring(prompt.ActionText)
	state = "navigating"
	runDetail = "Walking to " .. rec.label .. " to take golden fries out."
	updateUi()
	local moved, moveError = moveToPrompt(prompt, owned, rec.label .. " takeout", action, runId)
	if not moved then
		if moveError == "cancelled" then
			return false, "cancelled"
		end
		return false, "NAVIGATION_FAILED — " .. tostring(moveError)
	end
	if not ensureActive(runId) then
		return false, "cancelled"
	end
	local livePrompt = directPrompt(pot)
	if livePrompt ~= prompt or not livePrompt.Enabled or not isTakeoutAction(tostring(livePrompt.ActionText)) then
		return false, "TAKEOUT_PROMPT_CHANGED"
	end
	state = "interacting"
	runDetail = "Taking golden fries out of " .. rec.label .. "."
	updateUi()
	local triggered, triggerError = activatePrompt(prompt, action, runId)
	if not triggered then
		return false, "PROMPT_NOT_TRIGGERED — " .. tostring(triggerError)
	end
	local confirmed = waitFor(runId, CONFIG.TakeoutConfirmTimeout, function()
		if not pot:IsDescendantOf(Workspace) then
			return true
		end
		if pot:GetAttribute("Occupied") ~= true then
			return true
		end
		local live = directPrompt(pot)
		return not live or not isTakeoutAction(tostring(live.ActionText))
	end)
	if not confirmed then
		return false, "TAKEOUT_NOT_CONFIRMED — prompt stayed on a takeout action on " .. rec.label
	end
	stopMovement()
	return true, "ok"
end

local function waitForGoldenAndTake(runId, records, owned, opts)
	local readyOnly = opts ~= nil and opts.readyOnly == true
	local taken = 0
	local failed = 0
	local burned = 0
	local lastError = "no pot became ready"
	local returnedHome = false
	local retries = {}
	while runId == activeRun and uiStillValid() do
		local pending = 0
		for _, rec in ipairs(records) do
			if not rec.taken and not rec.failed then
				pending += 1
			end
		end
		if pending == 0 then
			break
		end
		if not ensureActive(runId) then
			return false, "cancelled"
		end
		local now = os.clock()
		local ready = nil
		local readyUrgency = math.huge
		local readyOverBurn = false
		local nextDue = math.huge
		local inWindow = false
		for _, rec in ipairs(records) do
			if rec.taken or rec.failed then
				continue
			end
			if not rec.pot:IsDescendantOf(Workspace) then
				-- Per-pot isolation: a single lost pot must not abort the other
				-- 5 pots that are still cooking on the other stoves.
				rec.failed = true
				failed += 1
				lastError = "POT_LOST_WHILE_COOKING — " .. rec.label
				mlog("GOLDEN_POT_FAILED " .. lastError)
				continue
			end
			if not rec.profile then
				rec.profile = cookProfile(rec)
			end
			if not rec.cookStartedAt then
				rec.cookStartedAt = now
			end
			local elapsed = now - rec.cookStartedAt
			local prompt = directPrompt(rec.pot)
			local action = if prompt then tostring(prompt.ActionText) else ""
			local _, color = visiblePotatoData(rec.pot)
			local promptReady = prompt ~= nil and prompt.Enabled and isTakeoutAction(action)
			local goldenColor = color ~= nil and (color.G - color.B) >= CONFIG.GoldenMinGreenBlue
			local overBurn = elapsed > rec.profile.burnAt + CONFIG.BurnGraceSeconds
			if overBurn and not promptReady then
				-- Previously fatal for the whole batch. Now abandon only this pot
				-- and let the other pots keep cooking/taking.
				rec.failed = true
				failed += 1
				lastError = string.format("GOLDEN_WINDOW_MISSED — %s elapsed %.1fs, burnAt %.2fs", rec.label, elapsed, rec.profile.burnAt)
				mlog("GOLDEN_POT_FAILED " .. lastError)
				continue
			end
			-- Large Cooking Pot: wait 3m10s (190s). Regular: 2m10s (130s).
			-- Never pull early on color alone (this caused raw/undercooked fries).
			local minTake = if rec.kind == "large" then 190 else 130
			local fullTimerDone = elapsed >= minTake
			if promptReady and (fullTimerDone or overBurn or rec.alreadyReady) then
				-- Take the most urgent ready pot first (closest to burning).
				local urgency = rec.profile.burnAt - elapsed
				if urgency < readyUrgency then
					ready = rec
					readyUrgency = urgency
					readyOverBurn = overBurn
				end
			end
			if elapsed >= rec.profile.goldenStart and elapsed <= rec.profile.goldenEnd then
				inWindow = true
			end
			if elapsed < rec.profile.goldenStart then
				nextDue = math.min(nextDue, rec.profile.goldenStart - elapsed)
			end
		end

		-- While pots cook, do useful potato work: harvest/replant/water when there
		-- is comfortable time before the next golden window. Stop farming with 20s
		-- spare so we are standing at the pot for a 3m10s large takeout.
		if not ready and type(opts) == "table" and type(opts.onWait) == "function" then
			local spare = if nextDue == math.huge then 999 else nextDue
			if spare > 35 then pcall(opts.onWait) end
		end
		-- Early (in-fill) takeout: take what is ready/due, then hand control back so
		-- the remaining pots get filled instead of waiting for the whole batch.
		if readyOnly and not ready and not inWindow and (nextDue == math.huge or nextDue > 2) then
			break
		end

		if ready then
			local ok, takeError = takeOutPot(runId, ready, owned)
			if ok then
				ready.taken = true
				taken += 1
				if readyOverBurn then
					-- Still taken so the pot is freed; counted as a quality miss.
					burned += 1
					mlog("GOLDEN_WINDOW_LATE " .. ready.label)
				end
				if workerMode == "golden" then
					goldenApi.recordTakeout(ready.kind)
					if goldenApi.targetReached() then
						state = "idle"
						goldenApi.cfg.enabled = false
						goldenApi.cfg.phase = "done"
						if MiorUI.Widgets.goldenToggle then
							MiorUI.Widgets.goldenToggle:Set(false)
						end
						runDetail = string.format("Golden Fries target reached (%d/%d).", goldenApi.cfg.produced, goldenApi.cfg.desired)
						mlog("GOLDEN_TARGET_REACHED produced=" .. tostring(goldenApi.cfg.produced))
						updateUi()
						return true, "target_reached"
					end
				end
				state = "waiting"
				runDetail = string.format("Took fries out of %s (%d/%d taken).", ready.label, taken, #records)
				updateUi()
			elseif takeError == "cancelled" then
				return false, "cancelled"
			else
				retries[ready] = (retries[ready] or 0) + 1
				if retries[ready] >= 2 then
					ready.failed = true
					failed += 1
					lastError = "TAKEOUT_FAILED — " .. tostring(takeError)
					mlog("GOLDEN_POT_FAILED " .. lastError .. " (" .. ready.label .. ")")
				else
					lastError = "TAKEOUT_RETRY — " .. tostring(takeError)
					task.wait(0.25)
				end
			end
		else
			state = "waiting"
			if not returnedHome and homeAnchor and not readyOnly then
				returnedHome = true
				state = "returning"
				runDetail = "All pots are cooking. Returning to the safe home point while waiting."
				updateUi()
				local ok, returnError = returnToAnchor(runId, homeAnchor, owned)
				if runId ~= activeRun then
					return false, "cancelled"
				end
				state = "waiting"
				runDetail = if ok then "Waiting at the home point for golden fries." else "Waiting near the stove (home return skipped: " .. tostring(returnError) .. ")."
			else
				runDetail = string.format("Cooking %d pots. Waiting for golden fries (%d/%d taken, %d failed).", pending, taken, #records, failed)
			end
			updateUi()
			local waitTime = CONFIG.WaitPollSeconds
			if inWindow then
				waitTime = CONFIG.GoldenPollSeconds
			elseif nextDue < waitTime then
				waitTime = math.max(0.2, nextDue)
			end
			task.wait(waitTime)
		end
	end
	if runId ~= activeRun or not uiStillValid() then
		return false, "cancelled"
	end
	if readyOnly then
		if taken == 0 and failed > 0 then
			return false, lastError
		end
		return true, string.format("ready_only taken=%d failed=%d", taken, failed)
	end
	if taken == 0 and failed > 0 then
		return false, lastError
	end
	if failed > 0 then
		return true, string.format("done with %d failed (%s)", failed, lastError)
	end
	if burned > 0 then
		return true, string.format("done with %d burned", burned)
	end
	return taken >= #records, "done"
end

local FARM_TOOLS = {
	soil = { "Soil" },
	seed = { "Potato Seed", "Potato Seeds" },
	water = { "Water", "Watering Can" },
}
local FARM_CROPS = {
	potato = {
		key = "potato",
		billboard = "Potatos",
		seeds = { "Potato Seed", "Potato Seeds" },
		label = "Potato",
	},
	cocoa = {
		key = "cocoa",
		billboard = "Cocoa",
		seeds = { "Cocoa Seed", "Cocoa Seeds" },
		label = "Cocoa",
	},
}
local OTHER_CROP_BILLBOARDS = { "Potatos", "Tomatoes", "Pumpkins", "Cocoa" }
local farmWateredAt = {}

local function discoverFarmSites(owned)
	local sites = {}
	if not owned then
		return sites
	end
	local seen = {}
	local placeParts = {}
	for _, descendant in ipairs(owned:GetDescendants()) do
		if descendant:IsA("BasePart") and descendant.Name == "PlacePart" then
			table.insert(placeParts, descendant)
		end
	end
	if #placeParts == 0 then
		local fallback = getPlacePartFor(owned, owned)
		if fallback then table.insert(placeParts, fallback) end
	end
	for _, placePart in ipairs(placeParts) do
		for _, descendant in ipairs(placePart:GetDescendants()) do
			if not seen[descendant] and descendant:IsA("BasePart")
				and (descendant:FindFirstChild("PlantPrompt")
					or descendant:FindFirstChild("WaterPrompt")
					or descendant:FindFirstChild("HarvestPrompt")) then
				seen[descendant] = true
				table.insert(sites, descendant)
			end
		end
	end
	table.sort(sites, function(a, b)
		return a:GetFullName() < b:GetFullName()
	end)
	return sites
end

local function farmPrompt(site, name)
	local prompt = site and site:FindFirstChild(name)
	return if prompt and prompt:IsA("ProximityPrompt") then prompt else nil
end

local function farmReadCrop(site, billboardName)
	local billboard = site and site:FindFirstChild(billboardName or "Potatos")
	if not (billboard and billboard:IsA("BillboardGui") and billboard.Enabled) then
		return nil, nil, false
	end
	local growth, water = nil, nil
	for _, descendant in ipairs(billboard:GetDescendants()) do
		if descendant:IsA("TextLabel") then
			local value = tonumber(string.match(tostring(descendant.Text), "(%d+)"))
			if descendant.Name == "Growth" then
				growth = value
			elseif descendant.Name == "Water" then
				water = value
			end
		end
	end
	return growth, water, true
end

local function farmHasOtherCrop(site, crop)
	for _, name in ipairs(OTHER_CROP_BILLBOARDS) do
		if name ~= crop.billboard then
			local billboard = site:FindFirstChild(name)
			if billboard and billboard:IsA("BillboardGui") and billboard.Enabled then
				return true
			end
		end
	end
	return false
end

local function findCarriedFarmTool(candidates)
	local character = LocalPlayer.Character
	local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
	for _, name in ipairs(candidates) do
		for _, container in ipairs({ character, backpack }) do
			if container then
				for _, item in ipairs(container:GetChildren()) do
					if item:IsA("Tool") and item.Name == name then
						return item
					end
				end
			end
		end
	end
	return nil
end

local function equipFarmTool(candidates)
	local humanoid, root, character = getCharacterParts()
	if not humanoid or not root or not character then
		return nil, "character lost"
	end
	local tool = findCarriedFarmTool(candidates)
	-- __m_potato_prompt_only=true: the potato/farm flow never calls the Inventory
	-- RemoteFunction (UseItem); Soil / Potato Seed / Water must already be carried.
	if not tool and rawget(__ENV, "__m_potato_prompt_only") ~= true and goldenApi and goldenApi.findMainSlot then
		-- Bought stacks live in the M inventory; using the item (same call as hotbar
		-- keys 1-5) materialises/equips the tool in the Backpack/Character.
		for _, name in ipairs(candidates) do
			local slot = goldenApi.findMainSlot(name)
			if slot then
				local okUse, useErr = goldenApi.callInventory("UseItem", { Slot = slot })
				mlog("FARM_TOOL_USEITEM " .. tostring(name) .. " slot=" .. tostring(slot) .. " ok=" .. tostring(okUse) .. " err=" .. tostring(useErr))
				local untilT = os.clock() + 1.6
				while os.clock() < untilT do
					tool = findCarriedFarmTool(candidates)
					if tool then break end
					task.wait(0.08)
				end
				if tool then break end
			end
		end
	end
	if not tool then
		return nil, "MISSING_TOOL — " .. tostring(candidates[1]) .. " is not in Backpack or Character (no usable inventory stack found either)"
	end
	if tool.Parent ~= character then
		local ok, equipError = pcall(function()
			humanoid:EquipTool(tool)
		end)
		if not ok then
			return nil, "EQUIP_FAILED — " .. tostring(equipError)
		end
		local equipUntil = os.clock() + 1.5
		while tool.Parent ~= character and os.clock() < equipUntil do
			task.wait(0.05)
		end
	end
	if tool.Parent ~= character then
		return nil, "EQUIP_FAILED — " .. tool.Name .. " did not enter Character"
	end
	task.wait(0.15)
	return tool
end

local function farmTrigger(prompt, owned, label, expectedAction, toolCandidates, runId)
	if toolCandidates then
		local _, toolError = equipFarmTool(toolCandidates)
		if toolError then
			return false, toolError
		end
	end
	local moved, moveError = moveToPrompt(prompt, owned, label, expectedAction, runId)
	if not moved then
		return false, tostring(moveError)
	end
	if not ensureActive(runId) then
		return false, "cancelled"
	end
	if not prompt:IsDescendantOf(Workspace) or not prompt.Enabled or tostring(prompt.ActionText) ~= expectedAction then
		return false, "PROMPT_CHANGED — " .. label
	end
	local triggered, triggerError = activatePrompt(prompt, expectedAction, runId)
	if not triggered then
		return false, "PROMPT_NOT_TRIGGERED — " .. tostring(triggerError)
	end
	return true
end

local function ensureFarmSoil(site, owned, label, runId)
	local prompt = farmPrompt(site, "PlantPrompt")
	if not prompt or tostring(prompt.ActionText) ~= "Put in Soil" then
		return true, "not_soil_step"
	end
	if not prompt.Enabled then
		return false, "SOIL_PROMPT_DISABLED — " .. label
	end
	local ok, err = farmTrigger(prompt, owned, label .. " soil", "Put in Soil", FARM_TOOLS.soil, runId)
	if not ok then
		return false, err
	end
	local changed = waitFor(runId, 5, function()
		local live = farmPrompt(site, "PlantPrompt")
		return live and (tostring(live.ActionText) ~= "Put in Soil" or not live.Enabled)
	end)
	if not changed then
		return false, "SOIL_NOT_CONFIRMED — " .. label
	end
	stopMovement()
	return true
end

local function ensureFarmPotatoes(site, owned, label, runId, crop)
	crop = crop or FARM_CROPS.potato
	local _, _, alreadyVisible = farmReadCrop(site, crop.billboard)
	if alreadyVisible then
		return true, "already_planted"
	end
	local prompt = farmPrompt(site, "PlantPrompt")
	if not prompt then
		return false, "NO_PLANT_PROMPT — " .. label
	end
	if tostring(prompt.ActionText) == "Put in Soil" then
		local ok, err = ensureFarmSoil(site, owned, label, runId)
		if not ok then
			return false, err
		end
		local ready = waitFor(runId, 6, function()
			local live = farmPrompt(site, "PlantPrompt")
			return live and live.Enabled and tostring(live.ActionText) == "Plant Seed"
		end)
		if not ready then
			return false, "SEED_PROMPT_NOT_AVAILABLE — " .. label
		end
		prompt = farmPrompt(site, "PlantPrompt")
	end
	if not prompt or tostring(prompt.ActionText) ~= "Plant Seed" then
		return false, "UNEXPECTED_PLANT_ACTION — " .. label .. " shows " .. tostring(prompt and prompt.ActionText)
	end
	if not prompt.Enabled then
		local ready = waitFor(runId, 5, function()
			local live = farmPrompt(site, "PlantPrompt")
			local _, _, visible = farmReadCrop(site, crop.billboard)
			return visible or (live and live.Enabled and tostring(live.ActionText) == "Plant Seed")
		end)
		local _, _, visible = farmReadCrop(site, crop.billboard)
		if visible then
			return true, "already_planted"
		end
		prompt = farmPrompt(site, "PlantPrompt")
		if not ready or not prompt or not prompt.Enabled then
			return false, "SEED_PROMPT_DISABLED — " .. label
		end
	end
	local ok, err = farmTrigger(prompt, owned, label .. " " .. crop.key .. " seed", "Plant Seed", crop.seeds, runId)
	if not ok then
		return false, err
	end
	local confirmed = waitFor(runId, 5, function()
		local _, _, visible = farmReadCrop(site, crop.billboard)
		return visible
	end)
	if not confirmed then
		return false, string.upper(crop.key) .. "_PLANT_NOT_CONFIRMED — " .. label
	end
	stopMovement()
	return true
end

local function waterFarmPotatoes(site, owned, label, runId, crop)
	crop = crop or FARM_CROPS.potato
	local targetWater = math.max(81, tonumber(CONFIG.FarmWaterBelow) or 85)
	local _, initWater, initVisible = farmReadCrop(site, crop.billboard)
	if not initVisible then
		return true, "not_target_crop"
	end
	if initWater and initWater > 80 and initWater >= targetWater then
		return true, "enough"
	end
	local lastWatered = farmWateredAt[site]
	if initWater and initWater > 80 and lastWatered and os.clock() - lastWatered < CONFIG.FarmWaterCooldownSeconds then
		return true, "cooldown"
	end

	local wateredTimes = 0
	local lastErr = nil
	for attempt = 1, 6 do
		if not ensureActive(runId) then
			stopMovement()
			return false, "cancelled"
		end
		local _, curWater, visible = farmReadCrop(site, crop.billboard)
		if not visible then
			break
		end
		if curWater and curWater > 80 then
			farmWateredAt[site] = os.clock()
			stopMovement()
			return true, if wateredTimes > 0 then "watered" else "enough"
		end
		local prompt = farmPrompt(site, "WaterPrompt")
		if not prompt or not prompt.Enabled or tostring(prompt.ActionText) ~= "Water Plant" then
			if wateredTimes > 0 then
				-- Prompt disabled right after watering; wait briefly for water % to replicate
				waitFor(runId, 1.5, function()
					local _, wNow = farmReadCrop(site, crop.billboard)
					return wNow ~= nil and wNow > 80
				end)
				break
			end
			return true, "not_needed"
		end
		local beforeWater = curWater or 0
		local ok, err = farmTrigger(prompt, owned, string.format("%s water (%d%%->80+)", label, beforeWater), "Water Plant", FARM_TOOLS.water, runId)
		if not ok then
			lastErr = err
			if wateredTimes > 0 then break end
			return false, err
		end
		wateredTimes += 1
		-- Confirm Water % actually increased or reached > 80 before deciding whether to water again
		local rose = waitFor(runId, 3.5, function()
			local _, wNow, visNow = farmReadCrop(site, crop.billboard)
			if not visNow then return true end
			if wNow and (wNow > 80 or wNow > beforeWater) then return true end
			local liveP = farmPrompt(site, "WaterPrompt")
			return liveP ~= nil and not liveP.Enabled
		end)
		local _, afterWater = farmReadCrop(site, crop.billboard)
		mlog(string.format("FARM_WATER %s try=%d before=%d after=%s rose=%s", label, attempt, beforeWater, tostring(afterWater), tostring(rose)))
		if afterWater and afterWater > 80 then
			farmWateredAt[site] = os.clock()
			break
		end
		task.wait(0.35)
	end
	stopMovement()
	if wateredTimes > 0 then
		return true, "watered"
	end
	if lastErr then
		return false, lastErr
	end
	return true, "not_needed"
end

local function harvestFarmPotatoes(site, owned, label, runId, crop)
	crop = crop or FARM_CROPS.potato
	local prompt = farmPrompt(site, "HarvestPrompt")
	if not prompt or not prompt.Enabled or tostring(prompt.ActionText) ~= "Harvest" then
		return true, "not_ready"
	end
	local _, _, visible = farmReadCrop(site, crop.billboard)
	if not visible then
		return true, "not_target_crop"
	end
	state = "navigating"
	runDetail = "Walking to " .. label .. " to harvest " .. crop.label .. "."
	updateUi()
	local ok, err = farmTrigger(prompt, owned, label .. " harvest", "Harvest", nil, runId)
	if not ok then
		return false, err
	end
	local harvested = waitFor(runId, 6, function()
		local live = farmPrompt(site, "HarvestPrompt")
		local _, _, stillVisible = farmReadCrop(site, crop.billboard)
		return (not stillVisible) or not live or not live.Enabled or tostring(live.ActionText) ~= "Harvest"
	end)
	if not harvested then
		return false, "HARVEST_NOT_CONFIRMED — " .. label
	end
	farmWateredAt[site] = nil
	stopMovement()
	return true
end

local function farmOnePass(mode, runId, owned, opts)
	opts = type(opts) == "table" and opts or nil
	local crop = if mode == "cocoa" then FARM_CROPS.cocoa else FARM_CROPS.potato
	local sites = discoverFarmSites(owned)
	if #sites == 0 then
		return false, "NO_FARM_SITES — no Planter/Pot prompts under PlacePart"
	end

	local wantPotatoes = opts and tonumber(opts.wantPotatoes) or nil
	local countPotatoesFn = opts and type(opts.countPotatoes) == "function" and opts.countPotatoes or nil
	local function hasEnoughPotatoes()
		if wantPotatoes and countPotatoesFn then
			return (countPotatoesFn() or 0) >= wantPotatoes
		end
		return false
	end
	local function countPlantedNow()
		local n = 0
		for _, s in ipairs(sites) do
			local _, _, vis = farmReadCrop(s, crop.billboard)
			if vis then n += 1 end
		end
		return n
	end

	-- One site's failure (missing tool, blocked planter, stale prompt) must not
	-- abort soil/seed/water for the remaining planters in a full setup pass.
	local function farmSite(site, index)
		local label = "Farm " .. index .. " (" .. site.Name .. ")"
		local siteActions = 0
		if mode == "soil" then
			local prompt = farmPrompt(site, "PlantPrompt")
			if prompt and prompt.Enabled and tostring(prompt.ActionText) == "Put in Soil" then
				state = "navigating"
				runDetail = "Adding soil at " .. label .. "."
				updateUi()
				local ok, err = ensureFarmSoil(site, owned, label, runId)
				if not ok then
					return false, err
				end
				siteActions += 1
			end
			return true, siteActions
		end
		local _, _, visible = farmReadCrop(site, crop.billboard)
		if not visible and farmHasOtherCrop(site, crop) then
			return true, 0
		end
		local harvestPrompt = farmPrompt(site, "HarvestPrompt")
		if visible and harvestPrompt and harvestPrompt.Enabled and tostring(harvestPrompt.ActionText) == "Harvest" then
			local ok, err = harvestFarmPotatoes(site, owned, label, runId, crop)
			if not ok then
				return false, err
			end
			_, _, visible = farmReadCrop(site, crop.billboard)
			siteActions += 1
			-- Wait briefly for InventorySync to reflect the 2-6 harvested potatoes
			task.wait(0.25)
			if hasEnoughPotatoes() then
				return true, siteActions
			end
		end
		if visible then
			local ok, reason = waterFarmPotatoes(site, owned, label, runId, crop)
			if not ok then
				return false, reason
			end
			if reason == "watered" then
				siteActions += 1
			end
		else
			-- Never plant unneeded planters when remaining potato need is already covered
			if wantPotatoes and countPotatoesFn then
				local haveNow = countPotatoesFn() or 0
				local missingNow = math.max(0, wantPotatoes - haveNow)
				local plantsStillNeeded = if missingNow > 0 then math.ceil(missingNow / 2) else 0
				if countPlantedNow() >= plantsStillNeeded then
					return true, siteActions
				end
			end
			local plantPrompt = farmPrompt(site, "PlantPrompt")
			if plantPrompt then
				local action = tostring(plantPrompt.ActionText)
				if action == "Put in Soil" or action == "Plant Seed" then
					state = "navigating"
					runDetail = "Planting " .. crop.label .. " at " .. label .. "."
					updateUi()
					local ok, err = ensureFarmPotatoes(site, owned, label, runId, crop)
					if not ok then
						return false, err
					end
					siteActions += 1
					local watered, waterReason = waterFarmPotatoes(site, owned, label, runId, crop)
					if not watered then
						return false, waterReason
					end
					if waterReason == "watered" then
						siteActions += 1
					end
				end
			end
		end
		return true, siteActions
	end

	local actions = 0
	local siteErrors = {}
	for index, site in ipairs(sites) do
		if not ensureActive(runId) then
			return false, "cancelled"
		end
		if hasEnoughPotatoes() then
			break
		end
		local ok, result = farmSite(site, index)
		if ok then
			actions += tonumber(result) or 0
		elseif tostring(result) == "cancelled" then
			return false, "cancelled"
		else
			table.insert(siteErrors, string.format("Farm %d (%s): %s", index, site.Name, tostring(result)))
			mlog("FARM_SITE_FAILED " .. tostring(result))
		end
	end
	if #siteErrors > 0 and actions == 0 then
		return false, string.format("%d site(s) failed; first: %s", #siteErrors, siteErrors[1])
	end
	return true, actions
end

local function runFarmLoop(runId, mode)
	local _, root = getCharacterParts()
	local owned = getOwnedGarage(root)
	if not owned then
		finishWithError(runId, "NO_GARAGE_FOUND", "OwnerUserId did not match LocalPlayer.UserId")
		return
	end
	while runId == activeRun and uiStillValid() do
		if not ensureActive(runId) then
			return
		end
		local ok, result = farmOnePass(mode, runId, owned)
		if not ok then
			if result ~= "cancelled" then
				finishWithError(runId, "FARM_FAILED", tostring(result))
			end
			return
		end
		sessionStats.farmActions += tonumber(result) or 0
		if mode == "soil" then
			state = "idle"
			runDetail = string.format("Auto soil complete — %d empty slot(s) filled.", result or 0)
			updateUi()
			return
		end
		if not CONFIG.FarmAutoRepeat then
			state = "idle"
			runDetail = string.format(
				"%s farm pass complete — %d action(s). Press again to continue.",
				if mode == "cocoa" then "Cocoa" else "Potato",
				result or 0
			)
			updateUi()
			return
		end
		state = "waiting"
		runDetail = string.format(
			"%s farm pass: %d action(s). Waiting %.1fs...",
			if mode == "cocoa" then "Cocoa" else "Potato",
			result or 0,
			CONFIG.FarmPollSeconds
		)
		updateUi()
		local deadline = os.clock() + CONFIG.FarmPollSeconds
		while runId == activeRun and uiStillValid() and not paused and os.clock() < deadline do
			task.wait(0.1)
		end
		if not ensureActive(runId) then
			return
		end
	end
end

local function startFarmWorker(runId, mode)
	local ok, err = xpcall(function()
		runFarmLoop(runId, mode)
	end, function(message)
		return tostring(message)
	end)
	if not ok and runId == activeRun then
		state = "error"
		lastError = "FARM_WORKER_ERROR — " .. tostring(err)
		stopMovement()
		updateUi()
	end
end

local function startFarmMode(mode)
	if os.clock() - guardBootClock < 2.0 then
		mlog("CLICK_GUARD " .. "farm" .. " age=" .. string.format("%.2f", os.clock() - guardBootClock))
		return
	end
	if paused then
		return
	end
	if state == "navigating" or state == "interacting" or state == "waiting" or state == "returning" or state == "paused" then
		return
	end
	if not guardPreflight("worker") then
		return
	end
	local humanoid, root = getCharacterParts()
	if not humanoid or not root then
		state = "error"
		lastError = "NO_CHARACTER — HumanoidRootPart is unavailable"
		updateUi()
		return
	end
	local owned = getOwnedGarage(root)
	if not owned then
		state = "error"
		lastError = "NO_GARAGE_FOUND — OwnerUserId did not match LocalPlayer"
		updateUi()
		return
	end
	if not isInsideGarage(root, owned) then
		state = "error"
		lastError = "NOT_IN_CLAIMED_GARAGE — move inside your claimed garage and press again"
		updateUi()
		return
	end
	homeAnchor = root.Position
	afkResume:remember("farm", mode, "farm:" .. tostring(mode))
	paused = false
	pausedFrom = nil
	lastError = "none"
	activeRun += 1
	local runId = activeRun
	state = "navigating"
	runDetail = if mode == "soil"
		then "Starting auto soil."
		elseif mode == "cocoa"
			then "Starting auto cocoa farm."
			else "Starting auto potatoes."
	updateUi()
	task.spawn(startFarmWorker, runId, mode)
end

-- visuals
local espApi = (function()
local espConfig = {
	robberyEnabled = false,
	showATMs = true,
	showBankMoney = true,
	showKickdoors = true,
	showDelivery = false,
	showDistance = true,
	robberyMaxDistance = 750,
	playersEnabled = false,
	playersMaxDistance = 1200,
	playersShowDistance = true,
	showHeldTool = true,
	playerHealthColor = true,
	-- field names kept as-is so the Visuals tab wiring does not change
	espFillOpacity = 0,
	espPlayerFillOpacity = 0,
	espCardOpacity = 0,
	espRobberyLabelScale = 1,
	espPlayerLabelScale = 1,
	espShowOutlines = false,
	espRefreshInterval = 0.16,
	espHeightOffset = 1.2,
	-- Soft sky outline on our own avatar while a worker is running; hidden
	-- whenever automation is idle, paused, errored, or stopped.
	selfAvatarOutline = false,
	selfOutlineColor = Color3.fromRGB(125, 211, 252),
	selfOutlineTransparency = 0.18,
}
local robberyEspEntries = {}
local playerEspEntries = {}
local espFolder = nil
local espLoopRunning = false
local selfAvatarHighlight = nil

-- slate tokens: small fixed-pixel tags, hairline corner brackets, neutral type.
-- colour is only an accent (corners, outline, health fill), never the label text.
local ESP_STYLE = {
	objectSize = Vector2.new(152, 20),
	playerSize = Vector2.new(180, 28),
	cornerArm = 5,
	cornerArmX = 0.16,
	cornerArmY = 0.09,
	cornerThickness = 1,
	cornerTransparency = 0.12,
	nameSizeObject = 11,
	nameSizePlayer = 12,
	distanceSize = 10,
	outlineTransparency = 0.58,
	text = Color3.fromRGB(241, 245, 249),
	muted = Color3.fromRGB(166, 177, 196),
	track = Color3.fromRGB(20, 25, 34),
	backing = Color3.fromRGB(7, 9, 13),
}

-- 8 thin frames per box = 4 corner brackets. pixel arms on the fixed tags,
-- stud-relative arms on the player bounds box.
local function espMakeCorners(parent, armX, armY, thickness, useScale)
	local bars = {}
	local function bar(ax, ay, wScale, wOffset, hScale, hOffset)
		local f = Instance.new("Frame")
		f.Name = "C"
		f.BorderSizePixel = 0
		f.AnchorPoint = Vector2.new(ax, ay)
		f.Position = UDim2.fromScale(ax, ay)
		f.Size = UDim2.new(wScale, wOffset, hScale, hOffset)
		f.BackgroundColor3 = ESP_STYLE.text
		f.Parent = parent
		bars[#bars + 1] = f
	end
	for _, ax in ipairs({ 0, 1 }) do
		for _, ay in ipairs({ 0, 1 }) do
			if useScale then
				bar(ax, ay, armX, 0, 0, thickness)
				bar(ax, ay, 0, thickness, armY, 0)
			else
				bar(ax, ay, 0, armX, 0, thickness)
				bar(ax, ay, 0, thickness, 0, armY)
			end
		end
	end
	return bars
end

local function espPaintCorners(entry, color)
	if entry.color == color then return end
	entry.color = color
	for _, bar in ipairs(entry.corners) do
		bar.BackgroundColor3 = color
		bar.BackgroundTransparency = ESP_STYLE.cornerTransparency
	end
	if entry.boundsCorners then
		for _, bar in ipairs(entry.boundsCorners) do
			bar.BackgroundColor3 = color
			bar.BackgroundTransparency = ESP_STYLE.cornerTransparency
		end
	end
	if entry.hpFill then
		entry.hpFill.BackgroundColor3 = color
	end
end

-- character bbox -> root part, world size, world centre
local function espPlayerBounds(target)
	local root = target:FindFirstChild("HumanoidRootPart") or target.PrimaryPart
	if not root or not root:IsA("BasePart") then return nil end
	local ok, cf, size = pcall(function()
		return target:GetBoundingBox()
	end)
	if ok and cf and size then
		return root, size, cf.Position
	end
	return root, Vector3.new(2.8, 5.2, 2.8), root.Position + Vector3.new(0, 0.6, 0)
end

local function getEspFolder()
	local host = CoreGuiRoot
	if not (host and host.Parent) then return nil end
	if espFolder and espFolder.Parent == host then return espFolder end
	local existing = host:FindFirstChild("9c4e1b20-7f3a-4d8e-b1c2-6a5f8e9d0c1b")
	if existing then existing:Destroy() end
	espFolder = Instance.new("Folder")
	espFolder.Name = "9c4e1b20-7f3a-4d8e-b1c2-6a5f8e9d0c1b"
	espFolder.Parent = host
	return espFolder
end

local function clearSelfAvatarOutline()
	if selfAvatarHighlight then
		pcall(function() selfAvatarHighlight:Destroy() end)
		selfAvatarHighlight = nil
	end
end

local function automationActive()
	if not uiAlive or not uiStillValid() or paused then return false end
	return state == "navigating" or state == "interacting" or state == "waiting" or state == "returning"
end

local function updateSelfAvatarOutline()
	local humanoid, root, character = getCharacterParts()
	local active = espConfig.selfAvatarOutline == true
		and humanoid ~= nil and root ~= nil and character ~= nil
		and automationActive()
	if not active then
		if selfAvatarHighlight then
			if selfAvatarHighlight.Parent then
				selfAvatarHighlight.Enabled = false
				selfAvatarHighlight.Adornee = nil
			else
				selfAvatarHighlight = nil
			end
		end
		return
	end
	local folder = getEspFolder()
	if not folder then return end
	local highlight = selfAvatarHighlight
	if not highlight or highlight.Parent ~= folder then
		if highlight then pcall(function() highlight:Destroy() end) end
		highlight = Instance.new("Highlight")
		highlight.Name = "Outline"
		highlight.DepthMode = Enum.HighlightDepthMode.Occluded
		highlight.FillTransparency = 1
		highlight.Parent = folder
		selfAvatarHighlight = highlight
	end
	local color = espConfig.selfOutlineColor or Color3.fromRGB(125, 211, 252)
	highlight.Adornee = character
	highlight.FillColor = color
	highlight.OutlineColor = color
	highlight.FillTransparency = 1
	highlight.OutlineTransparency = math.clamp(tonumber(espConfig.selfOutlineTransparency) or 0.18, 0, 1)
	highlight.Enabled = true
end

local function espAnchor(target)
	if not target then return nil, 3 end
	if target:IsA("BasePart") then
		return target, target.Size.Y * 0.5 + espConfig.espHeightOffset
	end
	local head = target:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		return head, head.Size.Y * 0.5 + espConfig.espHeightOffset
	end
	local primary = target.PrimaryPart or target:FindFirstChildWhichIsA("BasePart", true)
	if primary then
		return primary, primary.Size.Y * 0.5 + espConfig.espHeightOffset
	end
	return nil, 3
end

local function destroyEspEntry(entry)
	if not entry then return end
	if entry.highlight then pcall(function() entry.highlight:Destroy() end) end
	if entry.billboard then pcall(function() entry.billboard:Destroy() end) end
	if entry.bounds then pcall(function() entry.bounds:Destroy() end) end
end

local function createEspEntry(target, info)
	local folder = getEspFolder()
	local anchor = espAnchor(target)
	if not folder or not anchor then return nil end

	local isPlayer = info.hpFrac ~= nil
	local base = if isPlayer then ESP_STYLE.playerSize else ESP_STYLE.objectSize
	local color = info.color or ESP_STYLE.text

	-- compact fixed-pixel tag; the backing only appears when the card-opacity slider is raised
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "Tag"
	billboard.Adornee = anchor
	billboard.AlwaysOnTop = true
	billboard.ClipsDescendants = false
	billboard.ResetOnSpawn = false
	billboard.MaxDistance = 1000
	billboard.Size = UDim2.fromOffset(base.X, base.Y)
	billboard.Parent = folder

	local backing = Instance.new("Frame")
	backing.Name = "Backing"
	backing.BackgroundColor3 = ESP_STYLE.backing
	backing.BackgroundTransparency = 1
	backing.BorderSizePixel = 0
	backing.Size = UDim2.fromScale(1, 1)
	backing.ZIndex = 1
	backing.Visible = false
	backing.Parent = billboard
	local backingCorner = Instance.new("UICorner")
	backingCorner.CornerRadius = UDim.new(0, 3)
	backingCorner.Parent = backing

	local corners = espMakeCorners(billboard, ESP_STYLE.cornerArm, ESP_STYLE.cornerArm, ESP_STYLE.cornerThickness, false)
	for _, bar in ipairs(corners) do
		bar.ZIndex = 2
	end

	local label = Instance.new("TextLabel")
	label.Name = "Name"
	label.BackgroundTransparency = 1
	label.Position = UDim2.fromOffset(7, 0)
	label.Size = UDim2.new(1, -49, 1, 0)
	label.Font = Enum.Font.GothamMedium
	label.TextSize = if isPlayer then ESP_STYLE.nameSizePlayer else ESP_STYLE.nameSizeObject
	label.TextColor3 = ESP_STYLE.text
	label.TextStrokeColor3 = Color3.new(0, 0, 0)
	label.TextStrokeTransparency = 0.45
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.Text = ""
	label.ZIndex = 3
	label.Parent = billboard

	local distanceLabel = Instance.new("TextLabel")
	distanceLabel.Name = "Distance"
	distanceLabel.BackgroundTransparency = 1
	distanceLabel.AnchorPoint = Vector2.new(1, 0)
	distanceLabel.Position = UDim2.new(1, -7, 0, 0)
	distanceLabel.Size = UDim2.fromOffset(32, base.Y)
	distanceLabel.Font = Enum.Font.Code
	distanceLabel.TextSize = ESP_STYLE.distanceSize
	distanceLabel.TextColor3 = ESP_STYLE.muted
	distanceLabel.TextStrokeColor3 = Color3.new(0, 0, 0)
	distanceLabel.TextStrokeTransparency = 0.5
	distanceLabel.TextXAlignment = Enum.TextXAlignment.Right
	distanceLabel.TextYAlignment = Enum.TextYAlignment.Center
	distanceLabel.Text = ""
	distanceLabel.ZIndex = 3
	distanceLabel.Parent = billboard

	local entry = {
		folder = folder,
		billboard = billboard,
		backing = backing,
		corners = corners,
		label = label,
		distanceLabel = distanceLabel,
		isPlayer = isPlayer,
	}

	if isPlayer then
		-- 2 px health bar on the tag's bottom edge
		local hpBarBg = Instance.new("Frame")
		hpBarBg.Name = "HpBg"
		hpBarBg.BackgroundColor3 = ESP_STYLE.track
		hpBarBg.BorderSizePixel = 0
		hpBarBg.Position = UDim2.new(0, 8, 1, -5)
		hpBarBg.Size = UDim2.new(1, -16, 0, 2)
		hpBarBg.ZIndex = 2
		hpBarBg.Parent = billboard
		local hpTrackCorner = Instance.new("UICorner")
		hpTrackCorner.CornerRadius = UDim.new(1, 0)
		hpTrackCorner.Parent = hpBarBg

		local hpFill = Instance.new("Frame")
		hpFill.Name = "HpFill"
		hpFill.BackgroundColor3 = color
		hpFill.BorderSizePixel = 0
		hpFill.Size = UDim2.fromScale(1, 1)
		hpFill.ZIndex = 3
		hpFill.Parent = hpBarBg
		local hpFillCorner = Instance.new("UICorner")
		hpFillCorner.CornerRadius = UDim.new(1, 0)
		hpFillCorner.Parent = hpFill

		entry.hpBarBg = hpBarBg
		entry.hpFill = hpFill

		-- stud-scaled corner box hugging the character; separate billboard so the
		-- name tag above the head stays a fixed pixel size at any distance
		local bounds = Instance.new("BillboardGui")
		bounds.Name = "Bounds"
		bounds.Adornee = anchor
		bounds.AlwaysOnTop = true
		bounds.ClipsDescendants = false
		bounds.ResetOnSpawn = false
		bounds.MaxDistance = 1000
		bounds.Size = UDim2.fromScale(3.0, 5.4)
		bounds.Parent = folder

		local boundsCorners = espMakeCorners(bounds, ESP_STYLE.cornerArmX, ESP_STYLE.cornerArmY, ESP_STYLE.cornerThickness, true)
		for _, bar in ipairs(boundsCorners) do
			bar.ZIndex = 2
		end
		entry.bounds = bounds
		entry.boundsCorners = boundsCorners
	end

	espPaintCorners(entry, color)
	return entry
end

-- outlines are on by default, fill is opt-in through the old fill sliders.
-- a Highlight only lives while the entry is visible, so hidden targets free their slot.
local function espSetHighlight(entry, target, color, isPlayer, visible)
	local fillOpacity = math.clamp(if isPlayer then espConfig.espPlayerFillOpacity else espConfig.espFillOpacity, 0, 1)
	local wantOutline = espConfig.espShowOutlines == true
	local wantFill = fillOpacity > 0.005
	if not visible or (not wantOutline and not wantFill) then
		if entry.highlight then
			entry.highlight:Destroy()
			entry.highlight = nil
		end
		return
	end
	local highlight = entry.highlight
	if not highlight then
		highlight = Instance.new("Highlight")
		highlight.Name = "HL"
		highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		highlight.Parent = entry.folder
		entry.highlight = highlight
	end
	highlight.Adornee = target
	highlight.FillColor = color
	highlight.OutlineColor = color
	highlight.FillTransparency = 1 - fillOpacity
	highlight.OutlineTransparency = if wantOutline then ESP_STYLE.outlineTransparency else 1
	highlight.Enabled = true
end

local function updateEspEntries(entries, targets, maxDistance, origin, showDistance)
	for target, info in pairs(targets) do
		local entry = entries[target]
		if not entry then
			entry = createEspEntry(target, info)
			entries[target] = entry
		end
		if entry then
			local anchor, height = espAnchor(target)
			if anchor then
				local distance = (origin - anchor.Position).Magnitude
				local visible = distance <= maxDistance
				local isPlayer = entry.isPlayer
				local color = info.color or ESP_STYLE.text
				local scaleRaw = if isPlayer then espConfig.espPlayerLabelScale else espConfig.espRobberyLabelScale
				local scale = math.clamp(tonumber(scaleRaw) or 1, 0.5, 1.5)

				entry.billboard.Adornee = anchor
				entry.billboard.MaxDistance = maxDistance
				entry.billboard.StudsOffsetWorldSpace = Vector3.new(0, height, 0)
				entry.billboard.Enabled = visible

				local labelText = info.label or ""
				if info.tool and info.tool ~= "" then
					labelText ..= "  [" .. info.tool .. "]"
				end
				entry.label.Text = labelText
				entry.label.TextSize = math.max(8, math.floor((if isPlayer then ESP_STYLE.nameSizePlayer else ESP_STYLE.nameSizeObject) * scale + 0.5))
				entry.distanceLabel.TextSize = math.max(8, math.floor(ESP_STYLE.distanceSize * scale + 0.5))
				entry.distanceLabel.Visible = showDistance == true
				entry.distanceLabel.Text = if showDistance then string.format("%dm", math.floor(distance + 0.5)) else ""
				-- no distance -> the label takes the space back
				entry.label.Size = UDim2.new(1, if showDistance then -49 else -14, 1, 0)

				local backingOpacity = math.clamp(tonumber(espConfig.espCardOpacity) or 0, 0, 0.8)
				entry.backing.BackgroundTransparency = 1 - backingOpacity
				entry.backing.Visible = backingOpacity > 0.01

				espPaintCorners(entry, color)
				espSetHighlight(entry, target, color, isPlayer, visible)

				if isPlayer then
					entry.hpFill.Size = UDim2.fromScale(math.clamp(info.hpFrac or 0, 0, 1), 1)
					local root, size, center = espPlayerBounds(target)
					if root and size and center then
						entry.bounds.Adornee = root
						entry.bounds.MaxDistance = maxDistance
						entry.bounds.Size = UDim2.fromScale(
							math.clamp(size.X + 0.55, 2.4, 5.6),
							math.clamp(size.Y + 0.35, 4.4, 7.5)
						)
						entry.bounds.StudsOffsetWorldSpace = center - root.Position
						entry.bounds.Enabled = visible
					else
						entry.bounds.Enabled = false
					end
				end
			end
		end
	end
	for target, entry in pairs(entries) do
		if not targets[target] or not target or not target:IsDescendantOf(workspace) then
			destroyEspEntry(entry)
			entries[target] = nil
		end
	end
end

local function clearEspEntries(entries)
	for target, entry in pairs(entries) do
		destroyEspEntry(entry)
		entries[target] = nil
	end
end

local function collectRobberyTargets()
	local targets = {}
	local function add(target, kind, color)
		if target and target:IsDescendantOf(workspace) then
			targets[target] = { label = kind, color = color }
		end
	end

	if espConfig.showATMs then
		local robbables = workspace:FindFirstChild("Robbables")
		if robbables then
			for _, item in ipairs(robbables:GetChildren()) do
				if item:IsA("BasePart") or item:IsA("Model") then
					local prompt = item:FindFirstChildWhichIsA("ProximityPrompt", true)
					local labelText = if item.Name == "ATM"
						then "ATM"
						elseif item.Name == "PromptPart"
							then "Vault"
							else item.Name
					local ready = prompt and prompt.Enabled
					if ready then labelText ..= " · ready" end
					local color = if item.Name == "PromptPart"
						then Color3.fromRGB(56, 189, 248)
						elseif ready
							then Color3.fromRGB(251, 191, 36)
							else Color3.fromRGB(168, 140, 82)
					add(item, labelText, color)
				end
			end
		end
		local atms = workspace:FindFirstChild("Atms")
		if atms then
			for _, item in ipairs(atms:GetChildren()) do
				if item:IsA("BasePart") or item:IsA("Model") then
					add(item, "ATM", Color3.fromRGB(251, 191, 36))
				end
			end
		end
	end

	if espConfig.showBankMoney then
		local bank = workspace:FindFirstChild("BankItems")
		if bank then
			for _, folderName in ipairs({ "Money", "Cash" }) do
				local folder = bank:FindFirstChild(folderName)
				if folder then
					for _, item in ipairs(folder:GetChildren()) do
						if item:GetAttribute("Taken") ~= true then
							add(item, "Cash", Color3.fromRGB(52, 211, 153))
						end
					end
				end
			end
		end
	end

	if espConfig.showKickdoors then
		for _, folder in ipairs(CollectionService:GetTagged("Kickdoor")) do
			local cashReady = 0
			local breakPart = nil
			local breakReady = false
			for _, d in ipairs(folder:GetDescendants()) do
				if d:IsA("ProximityPrompt") then
					if tostring(d.ActionText) == "Break In" then
						breakPart = d.Parent
						breakReady = d.Enabled
					elseif d.Name == "Collect" and d.Enabled then
						cashReady += 1
					end
				end
			end
			if cashReady > 0 then
				local anchorPart = breakPart or folder:FindFirstChildWhichIsA("BasePart", true)
				if anchorPart then
					add(anchorPart, string.format("Kickdoor ×%d", cashReady), Color3.fromRGB(52, 211, 153))
				end
			elseif breakReady and breakPart then
				add(breakPart, "Kickdoor · ready", Color3.fromRGB(167, 139, 250))
			end
		end
	end

	if espConfig.showDelivery then
		local deliv = workspace:FindFirstChild("DeliveryJob")
		local job = deliv and deliv:FindFirstChild("BoxPickingJob")
		if job then
			local pb = job:FindFirstChild("PickupBox")
			if pb then add(pb, "Box pickup", Color3.fromRGB(56, 189, 248)) end
			local jf = job:FindFirstChild("Job")
			local jp = jf and jf:FindFirstChild("Part")
			if jp then add(jp, "Box drop", Color3.fromRGB(52, 211, 153)) end
		end
	end

	return targets
end

local function collectPlayerEspTargets()
	local targets = {}
	if not espConfig.playersEnabled then return targets end
	for _, player in ipairs(Players:GetPlayers()) do
		if player ~= LocalPlayer then
			local character = player.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if character and humanoid and humanoid.Health > 0 then
				local frac = math.clamp(humanoid.Health / math.max(humanoid.MaxHealth, 1), 0, 1)
				local pct = math.floor(frac * 100 + 0.5)
				local toolName = nil
				if espConfig.showHeldTool then
					local held = character:FindFirstChildOfClass("Tool")
					if held then toolName = held.Name end
				end
				-- neutral slate when health colouring is off
				local col = Color3.fromRGB(203, 213, 225)
				if espConfig.playerHealthColor then
					if frac >= 0.65 then
						col = Color3.fromRGB(52, 211, 153)
					elseif frac >= 0.30 then
						col = Color3.fromRGB(251, 191, 36)
					else
						col = Color3.fromRGB(248, 113, 113)
					end
				end
				targets[character] = {
					label = string.format("%s %d%%", player.DisplayName, pct),
					tool = toolName,
					color = col,
					hpFrac = frac,
				}
			end
		end
	end
	return targets
end

local function updateAllEsp()
	if not uiStillValid() then
		clearEspEntries(robberyEspEntries)
		clearEspEntries(playerEspEntries)
		clearSelfAvatarOutline()
		if espFolder then pcall(function() espFolder:Destroy() end); espFolder = nil end
		return false
	end
	updateSelfAvatarOutline()
	if not espConfig.robberyEnabled and not espConfig.playersEnabled then
		clearEspEntries(robberyEspEntries)
		clearEspEntries(playerEspEntries)
		return espConfig.selfAvatarOutline == true
	end
	local camera = workspace.CurrentCamera
	if not camera then return true end
	local _, root = getCharacterParts()
	local origin = if root then root.Position else camera.CFrame.Position

	if espConfig.robberyEnabled then
		updateEspEntries(robberyEspEntries, collectRobberyTargets(), espConfig.robberyMaxDistance, origin, espConfig.showDistance)
	else
		clearEspEntries(robberyEspEntries)
	end

	if espConfig.playersEnabled then
		updateEspEntries(playerEspEntries, collectPlayerEspTargets(), espConfig.playersMaxDistance, origin, espConfig.playersShowDistance)
	else
		clearEspEntries(playerEspEntries)
	end
	return true
end

local function ensureEspLoop()
	if not espConfig.robberyEnabled and not espConfig.playersEnabled and not espConfig.selfAvatarOutline then
		clearEspEntries(robberyEspEntries)
		clearEspEntries(playerEspEntries)
		clearSelfAvatarOutline()
		return
	end
	if espLoopRunning then return end
	espLoopRunning = true
	task.spawn(function()
		while task.wait(math.clamp(espConfig.espRefreshInterval, 0.05, 0.5)) do
			local ok, keepRunning = pcall(updateAllEsp)
			if not ok or keepRunning == false then break end
		end
		espLoopRunning = false
	end)
end

local function clearAllEsp()
	clearEspEntries(robberyEspEntries)
	clearEspEntries(playerEspEntries)
	clearSelfAvatarOutline()
	if espFolder then
		pcall(function() espFolder:Destroy() end)
		espFolder = nil
	end
end

return {
	config = espConfig,
	ensureLoop = ensureEspLoop,
	clearAll = clearAllEsp,
}
end)()

-- delivery
local DELIVERY = {
	AgentRadius = 1.5,
	AgentHeight = 5,
	AgentCanJump = false,
	WaypointSpacing = 3,
	MaxNavigationSeconds = 180,
	WaypointTimeout = 12,
	WaypointReachedRadius = 2.6,
	StuckSeconds = 3.2,
	StuckProgressStuds = 0.7,
	MaxRouteAttempts = 3,
	PickupReadyTimeout = 35,
	EntryPoint = Vector3.new(455, 0.6, -290),
	EntryApproachPoints = {
		Vector3.new(455, 0.6, -290),
		Vector3.new(456.5, 0.6, -294),
		Vector3.new(456.5, 0.6, -286),
		Vector3.new(458, 0.6, -290),
		Vector3.new(455, 0.6, -296),
		Vector3.new(455, 0.6, -284),
		Vector3.new(458, 0.6, -296),
		Vector3.new(458, 0.6, -284),
	},
	InteriorReachedRadius = 1.15,
	InteriorWaypointTimeout = 12,
	InteriorStuckSeconds = 4.5,
	InteriorStuckProgress = 0.35,
	InteriorBacktracks = 3,
	InteriorBacktrackWindow = 6,
	InsideWaypoints = {
		{ 455, -290 }, { 453.5, -290 }, { 453.5, -301.2 }, { 453.5, -302.9 },
		{ 451.7, -303.1 }, { 450.0, -303.05 }, { 448.8, -303.65 }, { 447.4, -303.7 },
		{ 446.0, -303.3 }, { 445.0, -302.3 }, { 444.9, -300.0 }, { 430.2, -299.9 },
		{ 427.3, -299.9 }, { 427.3, -291.9 }, { 416.2, -291.8 }, { 412.3, -291.8 },
		{ 410.6, -293.2 }, { 410.55, -296.5 }, { 410.55, -300.0 }, { 410.55, -303.5 },
		{ 410.55, -307.0 }, { 409.6, -308.2 }, { 404.2, -308.2 }, { 403.2, -307.4 },
		{ 403.2, -298.4 }, { 401.4, -296.9 },
	},
}

	-- MART_ROUTE_DATA_BEGIN
	-- Food Mart route variants for the pickup approach and the box-carry exit.
	-- { x, z } is a walk waypoint; { x, z, "jump" } is a jump gate: reaching it
	-- switches steer to the next waypoint (the landing point) and sets
	-- Humanoid.Jump once. Counter crossings: approach takes off at x=415.5 and
	-- lands at x=411.7 (z -299.4 north_counter / -308.3 south_counter); exit takes
	-- off at x=412.5 and lands at x=417.0. "classic" is the existing validated
	-- 26-point loop and is always the fallback. Selected by the shuffle bag in
	-- pickMartVariant: every variant once per bag, never the same twice in a row.
	DELIVERY.MartVariants = {
		{ name = "classic", points = DELIVERY.InsideWaypoints },
		{ name = "north_aisle", points = {
			{ 455, -290 }, { 453.5, -290 }, { 453.5, -301.2 }, { 453.5, -302.9 },
			{ 451.7, -303.1 }, { 450, -303.05 }, { 448.8, -303.65 }, { 447.4, -303.7 },
			{ 446, -303.3 }, { 445, -302.3 }, { 445.4, -302 }, { 445.7, -299 },
			{ 445.7, -296 }, { 444.4, -293.4 }, { 441.2, -292.7 }, { 432, -292.7 },
			{ 428.6, -292.7 }, { 427.3, -291.9 }, { 416.2, -291.8 }, { 412.3, -291.8 },
			{ 410.6, -293.2 }, { 410.55, -296.5 }, { 410.55, -300 }, { 410.55, -303.5 },
			{ 410.55, -307 }, { 409.6, -308.2 }, { 404.2, -308.2 }, { 403.2, -307.4 },
			{ 403.2, -298.4 }, { 401.4, -296.9 },
		} },
		{ name = "north_counter", points = {
			{ 455, -290 }, { 453.5, -290 }, { 453.5, -301.2 }, { 453.5, -302.9 },
			{ 451.7, -303.1 }, { 450, -303.05 }, { 448.8, -303.65 }, { 447.4, -303.7 },
			{ 446, -303.3 }, { 445, -302.3 }, { 444.9, -300 }, { 430.2, -299.9 },
			{ 427.3, -299.9 }, { 427.3, -291.9 }, { 416.2, -291.8 }, { 418.2, -292.9 },
			{ 418.2, -299.4 }, { 415.5, -299.4, "jump" }, { 411, -299.3 }, { 410.55, -300.6 },
			{ 410.55, -303.5 }, { 410.55, -307 }, { 409.6, -308.2 }, { 404.2, -308.2 },
			{ 403.2, -307.4 }, { 403.2, -298.4 }, { 401.4, -296.9 },
		}, exit = {
			{ 401.4, -296.9 }, { 403.2, -298.4 }, { 403.2, -307.4 }, { 404.2, -308.2 },
			{ 409.6, -308.2 }, { 410.55, -307 }, { 410.55, -303.5 }, { 410.55, -300 },
			{ 412.5, -299.4, "jump" }, { 417, -299.4 }, { 418.2, -299.4 }, { 418.2, -292.4 },
			{ 425, -292.4 }, { 427.3, -291.9 }, { 427.3, -299.9 }, { 430.2, -299.9 },
			{ 444.9, -300 }, { 445, -302.3 }, { 446, -303.3 }, { 447.4, -303.7 },
			{ 448.8, -303.65 }, { 450, -303.05 }, { 451.7, -303.1 }, { 453.5, -302.9 },
			{ 453.5, -301.2 }, { 453.5, -290 }, { 455, -290 },
		} },
		{ name = "south_counter", points = {
			{ 455, -290 }, { 453.5, -290 }, { 453.5, -301.2 }, { 453.5, -302.9 },
			{ 451.7, -303.1 }, { 450, -303.05 }, { 448.8, -303.65 }, { 447.4, -303.7 },
			{ 446, -303.3 }, { 445, -302.3 }, { 445.4, -303.6 }, { 445.4, -306.4 },
			{ 444.8, -308.3 }, { 441, -308.3 }, { 430, -308.3 }, { 424, -308.3 },
			{ 420, -308.3 }, { 415.5, -308.3, "jump" }, { 411.7, -308.3 }, { 409.6, -308.2 },
			{ 404.2, -308.2 }, { 403.2, -307.4 }, { 403.2, -298.4 }, { 401.4, -296.9 },
		}, exit = {
			{ 401.4, -296.9 }, { 403.2, -298.4 }, { 403.2, -307.4 }, { 404.2, -308.2 },
			{ 409.6, -308.2 }, { 412.5, -308.3, "jump" }, { 417, -308.3 }, { 420, -308.3 },
			{ 424, -308.3 }, { 430, -308.3 }, { 441, -308.3 }, { 444.8, -308.3 },
			{ 445.4, -306.4 }, { 445.4, -303.6 }, { 445, -302.3 }, { 446, -303.3 },
			{ 447.4, -303.7 }, { 448.8, -303.65 }, { 450, -303.05 }, { 451.7, -303.1 },
			{ 453.5, -302.9 }, { 453.5, -301.2 }, { 453.5, -290 }, { 455, -290 },
		} },
	}
	-- Additional route shapes assembled only from already-validated approach and
	-- exit legs above. Each draw from the bag can now take a different aisle or
	-- counter crossing on the way in and a different one on the way out.
	do
		local function copyPoints(list)
			local out = {}
			for i = 1, #list do out[i] = list[i] end
			return out
		end
		local function reversePoints(list)
			local out = {}
			for i = #list, 1, -1 do out[#out + 1] = list[i] end
			return out
		end
		local function exitOf(variant)
			if variant.exit then return copyPoints(variant.exit) end
			return reversePoints(variant.points)
		end
		local byName = {}
		for _, variant in ipairs(DELIVERY.MartVariants) do byName[variant.name] = variant end
		local combos = {
			{ "classic_counter", "classic", "north_counter" },
			{ "counter_classic", "north_counter", "classic" },
			{ "south_loop", "south_counter", "north_aisle" },
			{ "north_south", "north_aisle", "south_counter" },
			{ "aisle_counter", "north_aisle", "north_counter" },
			{ "south_classic", "south_counter", "classic" },
		}
		for _, combo in ipairs(combos) do
			local approachVariant = byName[combo[2]]
			local exitVariant = byName[combo[3]]
			if approachVariant and exitVariant then
				DELIVERY.MartVariants[#DELIVERY.MartVariants + 1] = {
					name = combo[1],
					points = copyPoints(approachVariant.points),
					exit = exitOf(exitVariant),
				}
			end
		end
	end
	DELIVERY.MartVariantBag = {}
	DELIVERY.MartVariantLast = nil
	-- MART_ROUTE_DATA_END

local function getDeliveryNodes()
	local delivery = workspace:FindFirstChild("DeliveryJob")
	local job = delivery and delivery:FindFirstChild("BoxPickingJob")
	if not job then
		return nil
	end
	local pickupBox = job:FindFirstChild("PickupBox")
	local jobFolder = job:FindFirstChild("Job")
	local jobPart = jobFolder and jobFolder:FindFirstChild("Part")
	local pickupPrompt = pickupBox and pickupBox:FindFirstChild("PickupPrompt")
	local dropPrompt = jobPart and jobPart:FindFirstChild("ProximityPrompt")
	return job, pickupBox, pickupPrompt, jobPart, dropPrompt
end

local function flatDistance(a, b)
	return (Vector2.new(a.X, a.Z) - Vector2.new(b.X, b.Z)).Magnitude
end

local function buildDeliveryStands(prompt, character, root)
	local candidates = {}
	local parent = prompt and prompt.Parent
	local promptPart, center = nil, nil
	if parent then
		if parent:IsA("Attachment") then
			center = parent.WorldPosition
			promptPart = parent.Parent
		elseif parent:IsA("BasePart") then
			center = parent.Position
			promptPart = parent
		end
	end
	if not center then return candidates end

	local facing = math.atan2(root.Position.Z - center.Z, root.Position.X - center.X)
	local excludeList = { character }
	if promptPart and promptPart:IsA("BasePart") then
		table.insert(excludeList, promptPart)
	end
	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.FilterDescendantsInstances = excludeList
	rayParams.IgnoreWater = true

	local overlapParams = OverlapParams.new()
	overlapParams.FilterType = Enum.RaycastFilterType.Exclude
	overlapParams.FilterDescendantsInstances = { character }

	local maxReach = math.max(2, (prompt.MaxActivationDistance or 10) - CONFIG.PromptReachMargin)
	local bodySize = Vector3.new(2.2, 4.5, 2.2)
	local seen = {}
	for _, radius in ipairs({ 2.0, 2.8, 3.6, 4.5, 5.5, 6.5, 7.5 }) do
		for _, degrees in ipairs({ 0, 30, -30, 60, -60, 90, -90, 120, -120, 150, -150, 180 }) do
			local angle = facing + math.rad(degrees)
			local x = center.X + math.cos(angle) * radius
			local z = center.Z + math.sin(angle) * radius
			local key = string.format("%d:%d", math.floor(x * 2 + 0.5), math.floor(z * 2 + 0.5))
			if not seen[key] then
				seen[key] = true
				local hit = workspace:Raycast(Vector3.new(x, center.Y + 3.5, z), Vector3.new(0, -16, 0), rayParams)
				if hit and hit.Instance and hit.Instance:IsA("BasePart") and hit.Instance.CanCollide and hit.Normal.Y >= 0.85 then
					local floorPos = hit.Position
					local standRoot = Vector3.new(x, floorPos.Y + CONFIG.RootHeightAboveFloor, z)
					if (standRoot - center).Magnitude <= maxReach or (floorPos - center).Magnitude <= maxReach then
						local blocked = false
						local bodyCenter = Vector3.new(x, floorPos.Y + 2.45, z)
						for _, part in ipairs(workspace:GetPartBoundsInBox(CFrame.new(bodyCenter), bodySize, overlapParams)) do
							if part:IsA("BasePart") and part.CanCollide and part ~= hit.Instance then
								blocked = true
								break
							end
						end
						if not blocked then
							table.insert(candidates, {
								position = floorPos,
								distance = (root.Position - floorPos).Magnitude,
								score = (root.Position - floorPos).Magnitude + math.abs(floorPos.Y - center.Y) * 20,
							})
						end
					end
				end
			end
		end
	end
	table.sort(candidates, function(a, b) return a.score < b.score end)
	return candidates
end

local function planDeliveryRoute(prompt, root, character, runId, customStartPos)
	local pathfinding = game:GetService("PathfindingService")
	local originRef = if customStartPos then { Position = customStartPos } else root
	local candidates = buildDeliveryStands(prompt, character, originRef)
	if #candidates == 0 then
		return nil, "no clear stand point within prompt range"
	end

	local startPos = if customStartPos then customStartPos else root.Position
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	rp.FilterDescendantsInstances = { character }
	rp.IgnoreWater = true
	local startHit = workspace:Raycast(startPos + Vector3.new(0, 2, 0), Vector3.new(0, -10, 0), rp)
	if startHit then startPos = startHit.Position + Vector3.new(0, 0.5, 0) end

	local lastReason = "no candidate tried"
	local planStarted = os.clock()
	local planBudget = CONFIG.MaxDeliveryPlanSeconds or 25
	local maxCands = math.min(#candidates, 8)
	-- Try standard 1.5 radius FIRST (2.2 failed on curbs/mart doorway and stalled ~1-2s!)
	for _, agentRadius in ipairs({ DELIVERY.AgentRadius, 1.2, 2.0 }) do
		for ci = 1, maxCands do
			local candidate = candidates[ci]
			if runId ~= activeRun or not uiStillValid() then return nil, "cancelled" end
			if os.clock() - planStarted >= planBudget then
				return nil, "plan budget exceeded (" .. tostring(lastReason) .. ")"
			end
			local path = pathfinding:CreatePath({
				AgentRadius = agentRadius,
				AgentHeight = DELIVERY.AgentHeight,
				AgentCanJump = DELIVERY.AgentCanJump,
				WaypointSpacing = 2.5,
				Costs = { Fence = math.huge, Wall = math.huge, Barrier = math.huge },
			})
			local res = { done = false, ok = false, err = nil }
			task.spawn(function()
				local ok, err = pcall(function() path:ComputeAsync(startPos, candidate.position) end)
				res.ok = ok
				res.err = err
				res.done = true
			end)
			local deadline = os.clock() + 3.5
			while not res.done and os.clock() < deadline do
				if runId ~= activeRun or not uiStillValid() then
					pcall(function() path:Destroy() end)
					return nil, "cancelled"
				end
				if paused then
					local pausedAt = os.clock()
					while paused and not res.done and runId == activeRun and uiStillValid() do
						task.wait(0.05)
					end
					local pd = os.clock() - pausedAt
					deadline += pd
					planStarted += pd
				else
					task.wait(0.04)
				end
			end
			if res.done and res.ok and path.Status == Enum.PathStatus.Success then
				local waypoints = path:GetWaypoints()
				local finish = waypoints[#waypoints]
				-- Short-reach prompts (ATM 4, kickdoor 4, bank 5-6) cannot afford a
				-- 4.5-stud plan slack plus the 2.6-stud follow stop radius.
				local tolerance = if (tonumber(prompt.MaxActivationDistance) or 10) <= 6 then 2.5 else 4.5
				if finish and flatDistance(finish.Position, candidate.position) <= tolerance then
					return path, "ok"
				end
				lastReason = "path ended away from candidate"
			else
				lastReason = if not res.done then "compute timeout" else tostring(res.err or path.Status)
			end
			pcall(function() path:Destroy() end)
		end
	end
	return nil, lastReason
end

local function followDeliveryPath(path, runId, label, finalReachedRadius)
	local humanoid, root = getCharacterParts()
	if not humanoid or not root then
		pcall(function() path:Destroy() end)
		return false, "CHARACTER_LOST"
	end
	local waypoints = path:GetWaypoints()
	if #waypoints < 2 then
		pcall(function() path:Destroy() end)
		return false, "path had no waypoints"
	end

	local steer = rawget(__ENV, "__m_steer")
	local currentIndex = 2
	local blockedAt = nil
	local blockedConn = path.Blocked:Connect(function(wpIdx)
		if runId == activeRun and wpIdx >= currentIndex and wpIdx <= currentIndex + 3 then
			blockedAt = wpIdx
		end
	end)

	local startedAt = os.clock()
	for index = 2, #waypoints do
		currentIndex = index
		if runId ~= activeRun or not uiStillValid() then
			blockedConn:Disconnect(); pcall(function() path:Destroy() end); stopMovement()
			return false, "cancelled"
		end
		if paused then
			blockedConn:Disconnect(); pcall(function() path:Destroy() end); stopMovement()
			return false, "paused"
		end
		if os.clock() - startedAt > DELIVERY.MaxNavigationSeconds then
			blockedConn:Disconnect(); pcall(function() path:Destroy() end); stopMovement()
			return false, "navigation timeout"
		end

		local waypoint = waypoints[index]
		if waypoint.Action == Enum.PathWaypointAction.Jump then
			humanoid.Jump = true
		end
		if type(steer) == "table" then
			steer.target = waypoint.Position
			steer.active = true
		end

		local waypointStart = os.clock()
		local lastProgress = waypointStart
		local bestDistance = math.huge
		local unstuckTried = false
		local nudgeSign = 1
		local reached = false
		local reason = "unknown"

		while runId == activeRun and uiStillValid() and LocalPlayer.Parent ~= nil do
			if paused then reason = "paused"; break end
			if blockedAt then reason = string.format("path blocked near waypoint %d of %s", blockedAt, label); break end
			if not humanoid.Parent or humanoid.Health <= 0 or not root.Parent then reason = "CHARACTER_LOST"; break end

			local now = os.clock()
			sprintApi.update()
			if now - startedAt > DELIVERY.MaxNavigationSeconds then reason = "navigation timeout"; break end

			local distance = flatDistance(root.Position, waypoint.Position)
			-- The final waypoint is the stand point; callers with tight prompts can
			-- pass a smaller arrival radius than the 2.6-stud street tolerance.
			local reachedRadius = if index == #waypoints and finalReachedRadius then finalReachedRadius else DELIVERY.WaypointReachedRadius
			if distance <= reachedRadius then
				reached = true
				break
			end
			if distance < bestDistance - DELIVERY.StuckProgressStuds then
				bestDistance = distance
				lastProgress = now
				unstuckTried = false
			end
			if not unstuckTried and now - lastProgress >= 1.5 then
				unstuckTried = true
				-- Fence/wall: hop and sidestep rather than grinding/spinning.
				humanoid.Jump = true
				mlog("FENCE_JUMP waypoint=" .. tostring(index))
				local pos = root.Position
				local delta = Vector3.new(waypoint.Position.X - pos.X, 0, waypoint.Position.Z - pos.Z)
				local baseSide = if delta.Magnitude > 0.1 then Vector3.new(-delta.Z, 0, delta.X).Unit else Vector3.new(1, 0, 0)
				-- Raycast left vs right so we step into open space instead of a wall or fence
				local rpS = RaycastParams.new()
				rpS.FilterType = Enum.RaycastFilterType.Exclude
				rpS.FilterDescendantsInstances = { LocalPlayer.Character }
				rpS.IgnoreWater = true
				local hitR = workspace:Raycast(pos, baseSide * 3.0, rpS)
				local hitL = workspace:Raycast(pos, -baseSide * 3.0, rpS)
				local side = if (not hitR or not hitR.Instance.CanCollide) then baseSide
					elseif (not hitL or not hitL.Instance.CanCollide) then -baseSide
					else baseSide * nudgeSign
				nudgeSign = -nudgeSign
				if type(steer) == "table" then steer.noAvoid = true; steer.target = pos + side * 3.0 end
				local nudgeUntil = os.clock() + 0.5
				while os.clock() < nudgeUntil and runId == activeRun and uiStillValid() and not paused and not blockedAt do
					sprintApi.update()
					task.wait(0.06)
				end
				if type(steer) == "table" then steer.noAvoid = false; steer.avoidCommitUntil = 0; steer.target = waypoint.Position end
			end
			if now - lastProgress >= DELIVERY.StuckSeconds then
				reason = string.format("stuck near waypoint %d of %s", index, label)
				break
			end
			if now - waypointStart >= DELIVERY.WaypointTimeout then
				reason = string.format("waypoint timeout %d of %s", index, label)
				break
			end
			task.wait(0.06 + math.random() * 0.03)
		end

		if not reached then
			if paused then reason = "paused"
			elseif reason == "unknown" then
				reason = if runId ~= activeRun or not uiStillValid() then "cancelled" else "waypoint ended early"
			end
			blockedConn:Disconnect()
			pcall(function() path:Destroy() end)
			stopMovement()
			return false, reason
		end
	end
	blockedConn:Disconnect()
	pcall(function() path:Destroy() end)
	stopMovement()
	return true, "arrived"
end

local function computeEntryPath(runId)
	local humanoid, root, character = getCharacterParts()
	if not humanoid or not root then return nil, "CHARACTER_LOST" end
	local startPos = root.Position
	if character then
		local rp = RaycastParams.new()
		rp.FilterType = Enum.RaycastFilterType.Exclude
		rp.FilterDescendantsInstances = { character }
		rp.IgnoreWater = true
		local hit = workspace:Raycast(root.Position, Vector3.new(0, -8, 0), rp)
		if hit then startPos = hit.Position + Vector3.new(0, 0.5, 0) end
	end

	local pathfinding = game:GetService("PathfindingService")
	local lastErr = "no entry path"
	local goals = DELIVERY.EntryApproachPoints or { DELIVERY.EntryPoint }
	-- Rotate the first approach anchor each compute so the outside walk does not
	-- always trace the same line to (455,-290). Every anchor is retried.
	local firstGoal = math.random(1, math.max(1, #goals))
	for _, agentRadius in ipairs({ DELIVERY.AgentRadius, 1.2 }) do
		for gi = 1, #goals do
			local goal = goals[((firstGoal + gi - 2) % #goals) + 1]
			if runId ~= activeRun or not uiStillValid() then return nil, "cancelled" end
			local path = pathfinding:CreatePath({
				AgentRadius = agentRadius,
				AgentHeight = DELIVERY.AgentHeight,
				AgentCanJump = DELIVERY.AgentCanJump,
				WaypointSpacing = if agentRadius < DELIVERY.AgentRadius then 2.5 else DELIVERY.WaypointSpacing,
			})
			local res = { done = false, ok = false, err = nil }
			task.spawn(function()
				local ok, err = pcall(function() path:ComputeAsync(startPos, goal) end)
				res.ok = ok; res.err = err; res.done = true
			end)
			local deadline = os.clock() + 3.5
			while not res.done and os.clock() < deadline do
				if runId ~= activeRun or not uiStillValid() then
					pcall(function() path:Destroy() end)
					return nil, "cancelled"
				end
				if paused then
					local pausedAt = os.clock()
					while paused and not res.done and runId == activeRun and uiStillValid() do
						task.wait(0.05)
					end
					deadline += os.clock() - pausedAt
				else
					task.wait(0.04)
				end
			end
			if res.done and res.ok and path.Status == Enum.PathStatus.Success then
				return path
			end
			lastErr = if not res.done then "entry compute timeout" else tostring(res.err or path.Status)
			pcall(function() path:Destroy() end)
		end
	end
	return nil, lastErr
end

-- A straight-line steer has no obstacle avoidance. If the body is east of the
-- backroom wall W1 while the route index is already at the pickup end (observed
-- at (409.2,4.2,-302.9) with target 25 = (403.2,-298.4)), the direct ray hits
-- W1 at (408.66,-302.49). Pick a nearby earlier waypoint with clear line of
-- sight and rewind to it so the south gap is walked again.
local function interiorPointClear(root, character, pt)
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	rp.FilterDescendantsInstances = if character then { character } else {}
	rp.IgnoreWater = true
	local target = Vector3.new(pt[1], root.Position.Y, pt[2])
	local hit = workspace:Raycast(root.Position, target - root.Position, rp)
	return not hit or not hit.Instance.CanCollide
end

local function findInteriorBacktrack(points, index, firstIdx, root, character)
	local bestIdx, bestDist = nil, math.huge
	local lowest = math.max(firstIdx, index - DELIVERY.InteriorBacktrackWindow)
	for j = index - 1, lowest, -1 do
		local pt = points[j]
		local target = Vector3.new(pt[1], root.Position.Y, pt[2])
		local d = flatDistance(root.Position, target)
		if d > 0.6 and d < bestDist and interiorPointClear(root, character, pt) then
			bestIdx, bestDist = j, d
		end
	end
	return bestIdx
end

function DELIVERY._flatSegmentDistance(a, b, p)
	local ax, az = a.X, a.Z
	local bx, bz = b.X, b.Z
	local px, pz = p.X, p.Z
	local dx, dz = bx - ax, bz - az
	local len2 = dx * dx + dz * dz
	if len2 <= 0.0001 then
		return math.sqrt((px - ax) ^ 2 + (pz - az) ^ 2)
	end
	local t = math.clamp(((px - ax) * dx + (pz - az) * dz) / len2, 0, 1)
	local cx, cz = ax + dx * t, az + dz * t
	return math.sqrt((px - cx) ^ 2 + (pz - cz) ^ 2)
end

local function followInteriorRoute(points, runId, label, startIndex, opts)
	local humanoid, root = getCharacterParts()
	if not humanoid or not root then return false, "CHARACTER_LOST" end
	local steer = rawget(__ENV, "__m_steer")
	local firstIdx = math.clamp(startIndex or 1, 1, #points)
	local walkOnly = opts ~= nil and opts.walkOnly == true
	local keepMoving = opts ~= nil and opts.keepMoving == true
	local stopWhen = opts and opts.stopWhen
	local backtracks = 0
	if type(steer) == "table" then steer.walkOnly = walkOnly end
	if walkOnly then
		sprintApi.release("interior route")
	end

	local index = firstIdx
	local gateArmedIndex = nil
	while index <= #points do
		if runId ~= activeRun or not uiStillValid() then stopMovement(); return false, "cancelled" end
		if not ensureActive(runId) then stopMovement(); return false, "cancelled" end
		if stopWhen and stopWhen() then
			if not keepMoving then stopMovement() end
			return true, "stop_condition"
		end

		local point = points[index]
		local isGate = point[3] == "jump"
		-- Only a gate actually traversed in this call arms the landing deadline.
		-- A resume that starts on a landing waypoint must not be treated as a jump.
		local afterGate = gateArmedIndex == index
		local target = Vector3.new(point[1], root.Position.Y, point[2])
		if type(steer) == "table" then
			steer.target = target
			steer.active = true
		end

		local started = os.clock()
		local startY = root.Position.Y
		local lastProgress = started
		local bestDistance = math.huge
		local reached = false
		local early = false
		local reason = "unknown"
		local lastHop = started
		local hops = 0
		local jumpPeakY = -math.huge
		local prevPos = root.Position

		while runId == activeRun and uiStillValid() do
			if paused then
				stopMovement()
				if not ensureActive(runId) then return false, "cancelled" end
				if type(steer) == "table" then steer.target = target; steer.active = true end
				started = os.clock()
				lastProgress = started
				bestDistance = math.huge
				prevPos = root.Position
			end
			if not humanoid.Parent or humanoid.Health <= 0 or not root.Parent then reason = "CHARACTER_LOST"; break end

			local now = os.clock()
			if not walkOnly then
				sprintApi.update()
			end
			-- Tight interiors (2.31-stud Food Mart corridor, storefront gap) cannot
			-- absorb the old 1.45 sprint radius: a waypoint counts as reached while
			-- the torso can still clip the door leaf/shelf. Keep 1.15 and also
			-- count a poll segment that crossed the waypoint while sprinting so
			-- high speed no longer skips past it and loops back.
			local reachRadius = DELIVERY.InteriorReachedRadius
			local posNow = root.Position
			local distance = flatDistance(posNow, target)
			local step = flatDistance(prevPos, posNow)
			if afterGate and posNow.Y > jumpPeakY then
				jumpPeakY = posNow.Y
			end
			if distance <= reachRadius
				or (step > 0.05 and step <= 6 and DELIVERY._flatSegmentDistance(prevPos, posNow, target) <= reachRadius) then
				reached = true
				break
			end
			prevPos = posNow
			if afterGate then
				-- Landing check for the waypoint right after a jump gate: 1.35 s to
				-- touch down inside the landing reach; a blocked hop fails fast and
				-- the caller falls back to the classic 26-point loop.
				if now - started >= 1.35 then
					reason = string.format("jump failed at %s waypoint %d/%d", tostring(label), index, #points)
					break
				end
			end
			if stopWhen and stopWhen() then
				early = true
				break
			end
			if distance < bestDistance - DELIVERY.InteriorStuckProgress then
				bestDistance = distance
				lastProgress = now
			end
			if hops < 2 and now - lastProgress >= 0.45 and now >= lastHop then
				hops += 1
				lastHop = now + 0.85
				humanoid.Jump = true
				mlog(string.format("HOP %s waypoint %d/%d", tostring(label), index, #points))
			end
			if now - lastProgress >= DELIVERY.InteriorStuckSeconds then
				reason = string.format("stuck at %s waypoint %d/%d", label, index, #points)
				break
			end
			if now - started >= DELIVERY.InteriorWaypointTimeout then
				reason = string.format("timeout at %s waypoint %d/%d", label, index, #points)
				break
			end
			local waitTime = 0.05 + math.random() * 0.03
			if afterGate then
				-- Poll faster while waiting to touch down over a counter gate.
				waitTime = 0.04
			end
			task.wait(waitTime)
		end

		if early then
			if not keepMoving then stopMovement() end
			mlog(string.format("EARLY_STOP %s waypoint %d/%d pos=(%.1f,%.1f,%.1f)", tostring(label), index, #points, root.Position.X, root.Position.Y, root.Position.Z))
			return true, "stop_condition"
		end

		if not reached then
			if string.sub(tostring(reason), 1, 5) == "stuck" then
				local _, curRoot, curChar = getCharacterParts()
				local curPos = if curRoot then curRoot.Position else root.Position
				mlog(string.format("STUCK_AT %s waypoint %d/%d pos=(%.1f,%.1f,%.1f) backtracks=%d", tostring(label), index, #points, curPos.X, curPos.Y, curPos.Z, backtracks))
				if backtracks < DELIVERY.InteriorBacktracks and curRoot then
					local backIdx = findInteriorBacktrack(points, index, firstIdx, curRoot, curChar)
					if backIdx then
						backtracks += 1
						mlog(string.format("INTERIOR_BACKTRACK %s %d/%d -> %d/%d", tostring(label), index, #points, backIdx, #points))
						index = backIdx
						continue
					end
				end
			end
			stopMovement()
			if runId ~= activeRun or not uiStillValid() then return false, "cancelled" end
			return false, reason
		end

		if afterGate then
			local rise = jumpPeakY - startY
			mlog(string.format("MART_JUMP_OK %s waypoint %d/%d rise=+%.2f pos=(%.1f,%.1f,%.1f)", tostring(label), index, #points, rise, root.Position.X, root.Position.Y, root.Position.Z))
			if rise < 0.5 then
				-- Jump did not lift: trigger fallback route instead of clipping counter on foot.
				mlog(string.format("MART_JUMP_NO_LIFT %s waypoint %d/%d rise=+%.2f", tostring(label), index, #points, rise))
				gateArmedIndex = nil
				return false, "jump_no_lift"
			end
			gateArmedIndex = nil
		end

		if isGate and index < #points then
			-- Jump gate: aim the steer at the landing waypoint on the far side FIRST,
			-- then hop. If the hop does not reach the landing point within 1.35 s the
			-- landing waypoint breaks out with "jump failed ..." and the caller
			-- falls back to the classic 26-point loop.
			local landing = points[index + 1]
			local _, gateRoot = getCharacterParts()
			if gateRoot then
				if type(steer) == "table" then
					steer.target = Vector3.new(landing[1], gateRoot.Position.Y, landing[2])
					steer.active = true
				end
				humanoid.Jump = true
				gateArmedIndex = index + 1
				mlog(string.format("MART_JUMP %s waypoint %d/%d from=(%.1f,%.1f,%.1f) landing=(%.1f,%.1f)", tostring(label), index, #points, gateRoot.Position.X, gateRoot.Position.Y, gateRoot.Position.Z, landing[1], landing[2]))
			end
		end
		index += 1
	end
	if not keepMoving then stopMovement() end
	return true, "arrived"
end

local function findBoxCarryTool()
	local tool = findCarriedFarmTool({ "Box" })
	if tool then return tool end
	for _, container in ipairs({ LocalPlayer.Character, LocalPlayer:FindFirstChildOfClass("Backpack") }) do
		if container then
			for _, item in ipairs(container:GetChildren()) do
				if item:IsA("Tool") and string.find(string.lower(item.Name), "box", 1, true) then
					return item
				end
			end
		end
	end
	return nil
end

local function equipBoxCarryTool()
	local humanoid, root, character = getCharacterParts()
	if not humanoid or not root or not character then return nil end
	local tool = findBoxCarryTool()
	if not tool then return nil end
	if tool.Parent ~= character then
		pcall(function() humanoid:EquipTool(tool) end)
		local deadline = os.clock() + 1.2
		while tool.Parent ~= character and os.clock() < deadline do
			task.wait(0.05)
		end
	end
	return if tool.Parent == character then tool else nil
end

-- PATH_FIX_BEGIN
-- Direct steering fallback for the sidewalk around Food Mart. PathfindingService
-- returns NoPath at several off-mesh spots near the storefront; the old retry
-- stopped the character and waited 1.2 s each time. This keeps walking, nudges
-- sideways around a corner when blocked, and stops as soon as the caller's
-- done predicate passes.
function DELIVERY._walkDirectToPoint(runId, targetPos, doneFn, timeout)
	local steer = rawget(__ENV, "__m_steer")
	local humanoid, root = getCharacterParts()
	if not humanoid or not root then return false, "CHARACTER_LOST" end
	if type(steer) ~= "table" then return false, "NO_STEER" end
	local startedAt = os.clock()
	local lastProgress = startedAt
	local bestDist = math.huge
	local nudgeSign = 1
	local stuckSteps = 0
	local target = Vector3.new(targetPos.X, targetPos.Y or root.Position.Y, targetPos.Z)
	steer.walkOnly = false
	steer.target = Vector3.new(target.X, root.Position.Y, target.Z)
	steer.active = true
	while runId == activeRun and uiStillValid() and LocalPlayer.Parent ~= nil do
		if paused then
			stopMovement()
			local pausedAt = os.clock()
			while paused and runId == activeRun and uiStillValid() do
				task.wait(0.05)
			end
			local pausedFor = os.clock() - pausedAt
			startedAt += pausedFor
			if runId ~= activeRun or not uiStillValid() then return false, "cancelled" end
			humanoid, root = getCharacterParts()
			if not humanoid or not root then return false, "CHARACTER_LOST" end
			bestDist = math.huge
			lastProgress = os.clock()
			steer.walkOnly = false
			steer.target = Vector3.new(target.X, root.Position.Y, target.Z)
			steer.active = true
		end
		humanoid, root = getCharacterParts()
		if not humanoid or not root or humanoid.Health <= 0 then
			stopMovement()
			return false, "CHARACTER_LOST"
		end
		if type(doneFn) == "function" and doneFn(root) then
			stopMovement()
			return true, "arrived"
		end
		sprintApi.update()
		local now = os.clock()
		local distance = flatDistance(root.Position, target)
		if distance <= 1.4 then
			stopMovement()
			return true, "arrived"
		end
		if distance < bestDist - DELIVERY.StuckProgressStuds then
			bestDist = distance
			lastProgress = now
			stuckSteps = 0
		end
		if now - lastProgress >= 0.75 then
			-- Side-step longer each time instead of standing still so corners,
			-- curbs and the truck edge do not turn into a pause outside the store.
			stuckSteps += 1
			if stuckSteps > 5 then
				stopMovement()
				return false, "direct walk stuck (fence/obstacle)"
			end
			humanoid.Jump = true
			local pos = root.Position
			local delta = Vector3.new(target.X - pos.X, 0, target.Z - pos.Z)
			local dir = if delta.Magnitude > 0.1 then delta.Unit else Vector3.new(0, 0, 1)
			local side = Vector3.new(-dir.Z, 0, dir.X) * nudgeSign
			nudgeSign = -nudgeSign
			local reach = 2.0 + math.min(stuckSteps, 4) * 0.9
			steer.noAvoid = true
			steer.target = pos + side * reach + dir * 0.4
			local nudgeUntil = os.clock() + 0.45
			while os.clock() < nudgeUntil and runId == activeRun and uiStillValid() and not paused do
				sprintApi.update()
				task.wait(0.05)
			end
			steer.noAvoid = false
			steer.avoidCommitUntil = 0
			humanoid, root = getCharacterParts()
			if not humanoid or not root then
				stopMovement()
				return false, "CHARACTER_LOST"
			end
			bestDist = math.huge
			lastProgress = os.clock()
			steer.target = Vector3.new(target.X, root.Position.Y, target.Z)
		end
		if os.clock() - startedAt >= timeout then
			stopMovement()
			return false, "direct walk timeout"
		end
		task.wait(0.05 + math.random() * 0.025)
	end
	stopMovement()
	return false, "cancelled"
end
-- PATH_FIX_END

-- GARAGE_NAV_BEGIN
function CONFIG._garage.garageClaimCandidates(root, overhead)
	local out = {}
	for _, model in ipairs(getGarageCandidates()) do
		local owner = model:GetAttribute("OwnerUserId")
		local n = tonumber(owner)
		-- Unclaimed only: nil/0. Never another player's garage, never one we own.
		if owner == nil or n == 0 then
			local prompt = nil
			local door = CONFIG._garage.getGarageDoor(model)
			local p = door and directPrompt(door)
			if p and p.Enabled and tostring(p.ActionText) == "Claim Garage" then prompt = p end
			if not prompt then
				for _, d in ipairs(model:GetDescendants()) do
					if d:IsA("ProximityPrompt") and d.Enabled and tostring(d.ActionText) == "Claim Garage"
						and d.Parent and d.Parent:IsA("BasePart") then
						prompt = d
						break
					end
				end
			end
			if prompt then
				local info = CONFIG._garage.getGarageGeometry(model)
				local stands = if info then CONFIG._garage.garageExteriorStands(model, prompt, root) else {}
				if info and #stands > 0 then
					out[#out + 1] = {
						model = model, prompt = prompt, info = info, stands = stands,
						distance = CONFIG._garage.garageFlat(root.Position, prompt.Parent.Position),
						overhead = (model == overhead),
					}
				end
			end
		end
	end
	table.sort(out, function(a, b)
		if a.overhead ~= b.overhead then return a.overhead end
		if math.abs(a.distance - b.distance) > 0.01 then return a.distance < b.distance end
		return a.model:GetFullName() < b.model:GetFullName()
	end)
	return out
end

function CONFIG._garage.garagePlanToStands(stands, root, character, runId, budgetSeconds)
	local started = os.clock()
	local limit = math.min(#stands, 6)
	local lastErr = "no stand tried"
	local startPos = root.Position
	if character then
		local rp = RaycastParams.new()
		rp.FilterType = Enum.RaycastFilterType.Exclude
		rp.FilterDescendantsInstances = { character }
		rp.IgnoreWater = true
		local hit = Workspace:Raycast(root.Position, Vector3.new(0, -10, 0), rp)
		if hit then startPos = hit.Position + Vector3.new(0, 0.5, 0) end
	end
	local specs = {
		{ radius = 2.0, jump = false, costs = { Fence = math.huge, Wall = math.huge, Barrier = math.huge } },
		{ radius = 1.5, jump = true, costs = { Fence = 30, Wall = math.huge, Barrier = math.huge } },
		{ radius = 1.2, jump = true, costs = nil },
	}
	for _, spec in ipairs(specs) do
		for i = 1, limit do
			if runId ~= activeRun or not uiStillValid() then return nil, nil, "cancelled" end
			if os.clock() - started > (budgetSeconds or 20) then
				lastErr = "stand budget exhausted"
				return nil, nil, lastErr
			end
			local stand = stands[i]
			local params = {
				AgentRadius = spec.radius,
				AgentHeight = CONFIG.AgentHeight,
				AgentCanJump = spec.jump,
				WaypointSpacing = 3.0,
			}
			if spec.costs then params.Costs = spec.costs end
			local path = PathfindingService:CreatePath(params)
			local res = { done = false, ok = false, err = nil }
			task.spawn(function()
				local ok, err = pcall(function() path:ComputeAsync(startPos, stand.floor) end)
				res.ok, res.err, res.done = ok, err, true
			end)
			local dl = os.clock() + 4.5
			while not res.done and os.clock() < dl do
				if runId ~= activeRun or not uiStillValid() then
					pcall(function() path:Destroy() end)
					return nil, nil, "cancelled"
				end
				if paused then
					local pAt = os.clock()
					while paused and not res.done and runId == activeRun and uiStillValid() do task.wait(0.05) end
					local pd = os.clock() - pAt
					dl += pd
					started += pd
				else
					task.wait(0.05)
				end
			end
			if res.done and res.ok and path.Status == Enum.PathStatus.Success then
				local wps = path:GetWaypoints()
				local final = wps[#wps]
				if #wps >= 2 and final and CONFIG._garage.garageFlat(final.Position, stand.point) <= 8.0 then
					return path, stand, "ok"
				end
				lastErr = "path ended away from safe stand"
			else
				lastErr = if not res.done then "compute timeout" else tostring(res.err or path.Status)
			end
			pcall(function() path:Destroy() end)
		end
	end
	return nil, nil, lastErr
end

-- Multi-leg cross-map walker: replans from the new closer position after
-- progress on long walks, and uses 120/80/160-stud intermediate hops if a
-- 400+ stud ComputeAsync returns NoPath.
function CONFIG._garage.garageWalkToStands(stands, prompt, runId, label, maxLegs)
	local legs = maxLegs or 8
	local deadline = os.clock() + 150
	local chosen = stands[1]
	local lastWhy = "no path"
	local noProgressCount = 0
	for leg = 1, legs do
		if runId ~= activeRun or not uiStillValid() then return false, chosen, "cancelled" end
		if not ensureActive(runId) then return false, chosen, "cancelled" end
		if os.clock() >= deadline then return false, chosen, "garage travel timeout" end
		local _, root, character = getCharacterParts()
		if not root then return false, chosen, "CHARACTER_LOST" end
		if prompt and prompt.Enabled and promptInRange(prompt, root) then
			return true, chosen, "in_range"
		end
		local distBefore = CONFIG._garage.garageFlat(root.Position, stands[1].floor)
		local path, stand, planWhy = CONFIG._garage.garagePlanToStands(stands, root, character, runId, 18)
		if not path and distBefore > 110 then
			local delta = Vector3.new(stands[1].floor.X - root.Position.X, 0, stands[1].floor.Z - root.Position.Z)
			local dir = if delta.Magnitude > 0.1 then delta.Unit else Vector3.new(0, 0, 1)
			local hops = {}
			for _, step in ipairs({ 120, 80, 160 }) do
				if step < distBefore - 20 then
					local pt = root.Position + dir * step
					hops[#hops + 1] = { floor = Vector3.new(pt.X, stands[1].floor.Y, pt.Z), point = pt }
				end
			end
			if #hops > 0 then
				path, stand, planWhy = CONFIG._garage.garagePlanToStands(hops, root, character, runId, 14)
			end
		end
		if path then
			chosen = stand or chosen
			local okF, followWhy = followDeliveryPath(path, runId, label, 2.0)
			lastWhy = tostring(followWhy)
			if followWhy == "cancelled" then return false, chosen, "cancelled" end
			if followWhy == "paused" and not ensureActive(runId) then return false, chosen, "cancelled" end
			local _, rAfter = getCharacterParts()
			if not rAfter then return false, chosen, "CHARACTER_LOST" end
			if prompt and prompt.Enabled and promptInRange(prompt, rAfter) then
				return true, chosen, "arrived"
			end
			local distAfter = CONFIG._garage.garageFlat(rAfter.Position, stands[1].floor)
			if okF and distAfter <= 14 then
				if prompt then pcall(approachPromptDirect, prompt, runId, 3.0) end
				local _, rFin = getCharacterParts()
				if rFin and prompt and promptInRange(prompt, rFin) then return true, chosen, "arrived" end
			end
			if distBefore - distAfter >= 8.0 then
				noProgressCount = 0
			else
				noProgressCount += 1
				if noProgressCount >= 2 then break end
			end
		else
			lastWhy = tostring(planWhy)
			if distBefore <= 25 and CONFIG._garage.garageLineClear(root, stands[1].floor, character) then
				local walked, walkWhy = DELIVERY._walkDirectToPoint(runId, stands[1].floor,
					function(r) return prompt and promptInRange(prompt, r) end, 8.0)
				lastWhy = tostring(walkWhy)
				if walked then return true, chosen, "direct" end
			end
			break
		end
		task.wait(0.2)
	end
	return false, chosen, lastWhy
end

function CONFIG._garage.garageClaimNearest(runId)
	local _, root = getCharacterParts()
	if not root then return nil, "CHARACTER_LOST" end
	local owned = getOwnedGarage(root)
	if owned then return owned, "already_owned" end
	local overhead = CONFIG._garage.garageAbove(root)
	if overhead then
		state = "navigating"
		runDetail = "Stepping down from the garage roof to claim it."
		updateUi()
		local okR, roofErr = CONFIG._garage.leaveGarageRoof(overhead, runId)
		if not okR then return nil, "ROOF_EXIT_FAILED — " .. tostring(roofErr) end
		local info = CONFIG._garage.getGarageGeometry(overhead)
		if info then CONFIG._garage.garageWaitLanded(info, runId, 5) end
		_, root = getCharacterParts()
		if not root then return nil, "CHARACTER_LOST" end
	end
	local cands = CONFIG._garage.garageClaimCandidates(root, overhead)
	if #cands == 0 then return nil, "NO_UNCLAIMED_GARAGE" end
	local lastReason = "no route tried"
	for ci = 1, #cands do
		if runId ~= activeRun or not uiStillValid() then return nil, "cancelled" end
		if not ensureActive(runId) then return nil, "cancelled" end
		local c = cands[ci]
		_, root = getCharacterParts()
		if not root then return nil, "CHARACTER_LOST" end
		if root.Position.Y - c.info.floorTopY > 8.5 and CONFIG._garage.garageAbove(root) == c.model then
			local okR, roofErr = CONFIG._garage.leaveGarageRoof(c.model, runId)
			if not okR then
				lastReason = "roof exit: " .. tostring(roofErr)
				continue
			end
			CONFIG._garage.garageWaitLanded(c.info, runId, 5)
			_, root = getCharacterParts()
			if not root then return nil, "CHARACTER_LOST" end
		end
		state = "navigating"
		runDetail = string.format("Walking to nearest unclaimed garage (%.0fm) to claim it…", c.distance)
		updateUi()
		mlog(string.format("CLAIM_GARAGE_TRY dist=%.1f path=%s", c.distance, c.prompt.Parent:GetFullName()))
		local tunnelTried = false
		local tunnelMove = rawget(__ENV, "__m_tunnel_move")
		local tunCfg = rawget(__ENV, "__m_tunnel")
		if type(tunnelMove) == "function" and (not tunCfg or tunCfg.enabled ~= false) and c.stands and c.stands[1] then
			tunnelTried = true
			local st = c.stands[1]
			local ty = (tonumber(c.info.floorTopY) or 4) + 2.8
			local okT = tunnelMove(Vector3.new(st.floor.X, ty, st.floor.Z), runId, "claim " .. tostring(c.model.Name))
			if okT then
				_, root = getCharacterParts()
				mlog("CLAIM_GARAGE_TUNNEL_OK " .. tostring(c.model.Name))
			end
		end
		local inRange = root ~= nil and tostring(c.prompt.ActionText) == "Claim Garage" and promptInRange(c.prompt, root)
		if not inRange and tunnelTried and root then
			pcall(approachPromptDirect, c.prompt, runId, 2.5)
			_, root = getCharacterParts()
			inRange = root ~= nil and promptInRange(c.prompt, root)
		end
		local why = "no path"
		if not inRange then
			local okW, _, walkWhy = CONFIG._garage.garageWalkToStands(c.stands, c.prompt, runId, "Claim Garage", 8)
			why = tostring(walkWhy)
			if walkWhy == "cancelled" then return nil, "cancelled" end
			_, root = getCharacterParts()
			inRange = okW or (root ~= nil and tostring(c.prompt.ActionText) == "Claim Garage" and promptInRange(c.prompt, root))
			if not inRange and root then
				local character = select(3, getCharacterParts())
				local ppos = promptWorldPosition(c.prompt) or (c.prompt.Parent and c.prompt.Parent.Position)
				if ppos and CONFIG._garage.garageFlat(root.Position, ppos) <= 14 and CONFIG._garage.garageLineClear(root, ppos, character) then
					local directOk = approachPromptDirect(c.prompt, runId, 3.0)
					if directOk then inRange = true end
				end
			end
		end
		if inRange and root then
			state = "interacting"
			runDetail = "Claiming the garage…"
			updateUi()
			local okTrig, trigErr = activatePrompt(c.prompt, "Claim Garage", runId)
			mlog("CLAIM_GARAGE_PROMPT ok=" .. tostring(okTrig) .. " err=" .. tostring(trigErr))
			if okTrig then
				local deadline = os.clock() + 6.0
				while os.clock() < deadline and runId == activeRun and uiStillValid() do
					local _, rr = getCharacterParts()
					local okOwn, ownedNow = pcall(function()
						return c.model:GetAttribute("OwnerUserId") ~= nil
							and sameUser(c.model:GetAttribute("OwnerUserId"), LocalPlayer.UserId)
					end)
					if rr and okOwn and ownedNow then
						local o2 = getOwnedGarage(rr) or c.model
						mlog("CLAIM_GARAGE_OK " .. o2:GetFullName())
						return o2, "claimed"
					end
					task.wait(0.2)
				end
				why = "claim prompt not confirmed"
				mlog("CLAIM_GARAGE_UNCONFIRMED candidate=" .. tostring(ci) .. " err=" .. tostring(trigErr))
			else
				why = "prompt: " .. tostring(trigErr)
			end
		end
		lastReason = why
		mlog("CLAIM_GARAGE_MOVE_FAILED candidate=" .. tostring(ci) .. " why=" .. tostring(why))
		task.wait(0.2)
	end
	return nil, "CLAIM_FAILED — " .. tostring(lastReason)
end

function CONFIG._garage.garageEnsureInside(owned, runId, opts)
	opts = opts or {}
	if not owned then return false, "NO_GARAGE" end
	local _, root = getCharacterParts()
	if not root then return false, "CHARACTER_LOST" end
	local info = CONFIG._garage.getGarageGeometry(owned)
	if not info then return false, "NO_GARAGE_PLACEPART" end
	state = "navigating"
	if isInsideGarage(root, owned) then
		local closed, closeErr = CONFIG._closeGarageDoor(owned, runId)
		if not closed then return false, "DOOR_CLOSE_FAILED — " .. tostring(closeErr) end
		return true, "already_inside"
	end
	-- Roof / above-footprint start: get off the roof first (front, then sides).
	if root.Position.Y - info.floorTopY > 8.5 and (CONFIG._garage.garageAbove(root) == owned
		or CONFIG._garage.garageFlat(root.Position, info.center) <= math.max(info.half.X, info.half.Z) + 10) then
		runDetail = "Stepping down from the garage roof."
		updateUi()
		local okR, roofErr = CONFIG._garage.leaveGarageRoof(owned, runId)
		if not okR then return false, "ROOF_EXIT_FAILED — " .. tostring(roofErr) end
		root = CONFIG._garage.garageWaitLanded(info, runId, 5)
		if not root then return false, "CHARACTER_LOST" end
		if root.Position.Y - info.floorTopY > 8.5 then return false, "ROOF_EXIT_FAILED — still_above_garage" end
		if isInsideGarage(root, owned) then
			local closed, closeErr = CONFIG._closeGarageDoor(owned, runId)
			if not closed then return false, "DOOR_CLOSE_FAILED — " .. tostring(closeErr) end
			return true, "roof_inside"
		end
	end
	local state, prompt = CONFIG._garage.getGarageDoorState(owned)
	if not prompt then return false, "GARAGE_DOOR_PROMPT_MISSING" end
	local stands = CONFIG._garage.garageExteriorStands(owned, prompt, root)
	if #stands == 0 then return false, "NO_SAFE_EXTERIOR_STAND" end
	runDetail = "Walking to a safe point outside the garage door."
	updateUi()
	local okW, chosen, walkWhy = CONFIG._garage.garageWalkToStands(stands, prompt, runId, "garage approach", 8)
	local why = tostring(walkWhy)
	if walkWhy == "cancelled" then return false, "cancelled" end
	_, root = getCharacterParts()
	if not root then return false, "CHARACTER_LOST" end
	if not okW and not promptInRange(prompt, root) and chosen and CONFIG._garage.garageFlat(root.Position, chosen.floor) <= 8.0 then
		approachPromptDirect(prompt, runId, 2.5)
		_, root = getCharacterParts()
	end
	if not (root and prompt.Enabled and promptInRange(prompt, root)) then
		return false, "APPROACH_FAILED — " .. why
	end
	state = CONFIG._garage.getGarageDoorState(owned)
	if state == "closed" then
		local okO, openErr = CONFIG._garage.garageOpenDoor(owned, runId)
		if not okO then return false, "DOOR_OPEN_FAILED — " .. tostring(openErr) end
	elseif state ~= "open" then
		return false, "DOOR_STATE_UNKNOWN"
	end
	local inner = CONFIG._garage.garageInteriorStands(owned, CONFIG._garage.getGarageDoorPrompt(owned), root, opts.target)
	if #inner == 0 then return false, "NO_SAFE_INTERIOR_STAND" end
	local doorXZ = info.doorPos or (info.center + info.dir * info.doorDist)
	local inErr = "not inside"
	for i = 1, math.min(#inner, 5) do
		if runId ~= activeRun or not uiStillValid() then return false, "cancelled" end
		if not ensureActive(runId) then return false, "cancelled" end
		local target = inner[i]
		local route = {
			{ doorXZ.X + info.dir.X * 2.2, doorXZ.Z + info.dir.Z * 2.2 },
			{ doorXZ.X - info.dir.X * 1.8, doorXZ.Z - info.dir.Z * 1.8 },
			{ target.point.X, target.point.Z },
		}
		local okR, errR = followInteriorRoute(route, runId, "garage entry", nil, { walkOnly = true })
		if okR then
			_, root = getCharacterParts()
			if root and isInsideGarage(root, owned) then
				local closed, closeErr = CONFIG._closeGarageDoor(owned, runId)
				if closed then return true, "entered" end
				return false, "DOOR_CLOSE_FAILED — " .. tostring(closeErr)
			end
			inErr = "reached target but outside bounds"
		else
			inErr = tostring(errR)
			if errR == "cancelled" then return false, "cancelled" end
			-- A partial route can already be inside bounds (e.g. stopped near the
			-- target). Treat that as success and enforce the door close.
			local _, rr = getCharacterParts()
			if rr and isInsideGarage(rr, owned) then
				local closed, closeErr = CONFIG._closeGarageDoor(owned, runId)
				if closed then return true, "entered" end
				return false, "DOOR_CLOSE_FAILED — " .. tostring(closeErr)
			end
		end
	end
	return false, "GARAGE_ENTRY_FAILED — " .. inErr
end

function CONFIG._garage.garageExit(owned, runId)
	local info = CONFIG._garage.getGarageGeometry(owned)
	if not info then return false, "NO_GARAGE_PLACEPART" end
	local _, root = getCharacterParts()
	if not root then return false, "CHARACTER_LOST" end
	state = "navigating"
	if not isInsideGarage(root, owned) then
		if root.Position.Y - info.floorTopY > 8.5 and (CONFIG._garage.garageAbove(root) == owned
			or CONFIG._garage.garageFlat(root.Position, info.center) <= math.max(info.half.X, info.half.Z) + 10) then
			local okR, roofErr = CONFIG._garage.leaveGarageRoof(owned, runId)
			if not okR then return false, "ROOF_EXIT_FAILED — " .. tostring(roofErr) end
			root = CONFIG._garage.garageWaitLanded(info, runId, 5)
		end
		return true, "already_outside"
	end
	local okO, openErr = CONFIG._garage.garageOpenDoor(owned, runId)
	if not okO then return false, "DOOR_OPEN_FAILED — " .. tostring(openErr) end
	local doorXZ = info.doorPos or (info.center + info.dir * info.doorDist)
	local route = {
		{ info.center.X, info.center.Z },
		{ doorXZ.X - info.dir.X * 2.0, doorXZ.Z - info.dir.Z * 2.0 },
		{ doorXZ.X + info.dir.X * 2.2, doorXZ.Z + info.dir.Z * 2.2 },
		{ info.exitPos.X, info.exitPos.Z },
	}
	local okR, errR = followInteriorRoute(route, runId, "garage exit", nil, { walkOnly = true })
	if not okR then return false, "GARAGE_EXIT_FAILED — " .. tostring(errR) end
	_, root = getCharacterParts()
	if root and isInsideGarage(root, owned) then return false, "GARAGE_EXIT_FAILED — still inside" end
	return true, "outside"
end

CONFIG._ensureInsideGarage = CONFIG._garage.garageEnsureInside
-- GARAGE_NAV_END

local function pickupBoxOnFoot(prompt, runId)
	local humanoid, root, character = getCharacterParts()
	if not humanoid or not root then return false, "CHARACTER_LOST" end
	local steer = rawget(__ENV, "__m_steer")

	-- MART_PICK_BEGIN
	-- Food Mart route choice: a shuffle bag over DELIVERY.MartVariants. Every
	-- variant is drawn once per bag and the draw never repeats the previous one,
	-- so consecutive walks (approach and exit draw from the same bag) take
	-- visibly different paths; "classic" is always the fallback.
	local function pickMartVariant()
		local variants = DELIVERY.MartVariants
		if #variants == 0 then return nil end
		-- Fastest path from the screenshot/east aisle: ALWAYS take south_counter.
		-- It runs straight down the right-hand aisle to the south end, crosses the
		-- checkout counter, and loops to pickup. Only fall back to north_counter if
		-- south_counter is unavailable.
		local south, north
		for _, v in ipairs(variants) do
			if v.name == "south_counter" then south = v elseif v.name == "north_counter" then north = v end
		end
		local pick = south or north
		if pick then DELIVERY.MartVariantLast = pick; return pick end
		if #variants == 1 then return variants[1] end
		local bag = DELIVERY.MartVariantBag
		local last = DELIVERY.MartVariantLast
		if #bag == 0 then
			for i = 1, #variants do bag[i] = i end
			for i = #variants, 2, -1 do
				local j = math.random(1, i)
				bag[i], bag[j] = bag[j], bag[i]
			end
		end
		local pickAt = 1
		if bag[1] == last and #bag > 1 then pickAt = 2 end
		local pick = table.remove(bag, pickAt)
		DELIVERY.MartVariantLast = pick
		return variants[pick]
	end
	-- MART_PICK_END

	-- Nearest waypoint with a clear torso-height ray (the pickup-retry resume
	-- rule from main). Jump gates are skipped so a resume never starts on a gate
	-- anchor and fires a hop in the wrong direction. The root-height ray passes
	-- above the checkout counter, so only same-side waypoints are candidates:
	-- otherwise a failed counter hop can be sent straight back through the trim.
	local function nearestInteriorStartIndex(points, pos, character)
		local rp = RaycastParams.new()
		rp.FilterType = Enum.RaycastFilterType.Exclude
		rp.FilterDescendantsInstances = if character then { character } else {}
		rp.IgnoreWater = true
		local eastOfCounter = pos.X >= 413.09 -- west face of the counter trim
		local bestIdx, bestDist = 1, math.huge
		local bestLosIdx, bestLosDist = nil, math.huge
		for wi, pt in ipairs(points) do
			local sameSide = if eastOfCounter then pt[1] >= 413.09 else pt[1] < 413.09
			if pt[3] ~= "jump" and sameSide then
				local wp = Vector3.new(pt[1], pos.Y, pt[2])
				local d = flatDistance(pos, wp)
				if d < bestDist then bestDist = d; bestIdx = wi end
				local hit = workspace:Raycast(pos, wp - pos, rp)
				if (not hit or not hit.Instance.CanCollide) and d < bestLosDist then
					bestLosDist = d; bestLosIdx = wi
				end
			end
		end
		return bestLosIdx or bestIdx
	end

	if not promptUsable(prompt, "", root) then
		local pos = root.Position
		-- Food Mart footprint is x 396..452, z -312..-286. Anywhere in that box
		-- is already inside the store or its doorway, so resume from the nearest
		-- interior waypoint instead of trying to path to the street entrance.
		-- The old roof ray missed parts of the storefront/aisle and left the
		-- character looping on ENTRY_NOPATH outside/inside the doorway.
		local function isInsideMartPos(p)
			return p.X >= 396 and p.X <= 452 and p.Z >= -312 and p.Z <= -286 and math.abs(p.Y - DELIVERY.EntryPoint.Y) <= 10
		end
		local insideMart = isInsideMartPos(pos)

		mlog(string.format("BOX_LOOP pickup start pos=(%.1f,%.1f,%.1f) insideMart=%s", pos.X, pos.Y, pos.Z, tostring(insideMart)))
		local variant = pickMartVariant()
		local routePoints = variant.points
		local interiorStartIdx = 1

		if insideMart then
			interiorStartIdx = nearestInteriorStartIndex(routePoints, pos, character)
		else
			local attempts = 0
			while runId == activeRun and uiStillValid() do
				local _, curRoot, curChar = getCharacterParts()
				if not curRoot then return false, "CHARACTER_LOST" end
				if isInsideMartPos(curRoot.Position) then
					insideMart = true
					interiorStartIdx = nearestInteriorStartIndex(routePoints, curRoot.Position, curChar)
					break
				end
				if flatDistance(curRoot.Position, DELIVERY.EntryPoint) <= 3.4 then
					break
				end
				if not ensureActive(runId) then return false, "cancelled" end
				attempts += 1
				if attempts > DELIVERY.MaxRouteAttempts then
					return false, "ENTRY_PATH_FAILED — could not reach Food Mart front"
				end
				state = "navigating"
				runDetail = "Box job: walking to the Food Mart front entrance."
				updateUi()
				local path, pathError = computeEntryPath(runId)
				if not path then
					if pathError == "cancelled" then return false, "cancelled" end
					mlog("ENTRY_NOPATH reason=" .. tostring(pathError) .. " pos=" .. tostring(curRoot.Position))
					-- NoPath is common on the sidewalk around the mart. Keep
					-- walking toward the entrance instead of stopping for 1.2 s
					-- and retrying the same failed compute.
					local walked, walkError = DELIVERY._walkDirectToPoint(
						runId,
						DELIVERY.EntryPoint,
						function(curRootNow)
							return flatDistance(curRootNow.Position, DELIVERY.EntryPoint) <= 3.4
						end,
						6.0
					)
					if runId ~= activeRun or not uiStillValid() or walkError == "cancelled" then
						return false, "cancelled"
					end
					if walkError == "CHARACTER_LOST" then
						return false, "CHARACTER_LOST"
					end
					if walked then
						mlog(string.format("ENTRY_DIRECT_OK pos=(%.1f,%.1f,%.1f)", curRoot.Position.X, curRoot.Position.Y, curRoot.Position.Z))
						break
					end
					mlog("ENTRY_DIRECT_RETRY reason=" .. tostring(walkError))
					continue
				end
				local arrived, reason = followDeliveryPath(path, runId, "Food Mart entrance")
				if not arrived and reason ~= "paused" and reason ~= "cancelled" then
					local _, pr = getCharacterParts()
					mlog(string.format(
						"ENTRY_ATTEMPT_FAIL %d/%d reason=%s pos=(%.1f,%.1f,%.1f)",
						attempts,
						DELIVERY.MaxRouteAttempts,
						tostring(reason),
						if pr then pr.Position.X else -1,
						if pr then pr.Position.Y else -1,
						if pr then pr.Position.Z else -1
					))
				end
				if reason == "cancelled" then return false, "cancelled" end
				if reason == "paused" then
					if not ensureActive(runId) then return false, "cancelled" end
					attempts -= 1
					continue
				end
				if arrived then break end
			end
		end

		state = "navigating"
		runDetail = "Box job: entering the mart and heading to the back counter."
		updateUi()
		mlog(string.format("MART_ROUTE phase=approach variant=%s points=%d start=%d", tostring(variant.name), #routePoints, interiorStartIdx))
		local approachOpts = {
			-- Sprint through the mart aisle and over the counter; the segment
			-- crossing reach check above keeps sprint waypoints from overshooting.
			walkOnly = false,
			-- At wp25 (403.2,-298.4) the pickup is already 5.2 studs flat / 5.7
			-- studs 3D from PickupBox (limit 9.75 current, 9.25 legacy). Stop as soon
			-- as the prompt is usable instead of forcing wp26 (401.4,-296.9).
			stopWhen = function()
				local _, curRoot = getCharacterParts()
				return curRoot ~= nil and promptUsable(prompt, "", curRoot)
			end,
		}
		local inside, insideError = followInteriorRoute(routePoints, runId, "mart approach", interiorStartIdx, approachOpts)
		if not inside and variant.name ~= "classic" and insideError ~= "cancelled" then
			-- Aisle / over-counter variants are optional flavour: if one fails from
			-- any try the pickup still completes via the validated 26-point loop.
			local _, failRoot, failChar = getCharacterParts()
			local fallbackIdx = if failRoot then nearestInteriorStartIndex(DELIVERY.InsideWaypoints, failRoot.Position, failChar) else 1
			mlog(string.format("MART_ROUTE_FALLBACK phase=approach variant=%s reason=%s start=%d pos=(%.1f,%.1f,%.1f)", tostring(variant.name), tostring(insideError), fallbackIdx, (failRoot or root).Position.X, (failRoot or root).Position.Y, (failRoot or root).Position.Z))
			inside, insideError = followInteriorRoute(DELIVERY.InsideWaypoints, runId, "mart approach", fallbackIdx, approachOpts)
		end
		if not inside then return false, insideError end
		stopMovement()

		if not prompt.Enabled then
			waitFor(runId, 6, function()
				local _, _, lp = getDeliveryNodes()
				return lp ~= nil and lp.Enabled
			end)
			local _, _, refreshed = getDeliveryNodes()
			if refreshed then prompt = refreshed end
		end

		local _, curRoot = getCharacterParts()
		if not curRoot or not promptUsable(prompt, "", curRoot) then
			return false, string.format("PICKUP_NOT_IN_RANGE — enabled=%s pos=(%.1f,%.1f,%.1f)", tostring(prompt and prompt.Enabled), (curRoot or root).Position.X, (curRoot or root).Position.Y, (curRoot or root).Position.Z)
		end
	end

	local triggered, triggerError = activatePrompt(prompt, "", runId)
	if not triggered then return false, "PICKUP_PROMPT_FAILED — " .. tostring(triggerError) end
	mlog("BOX_LOOP pickup triggered")
	task.wait(0.08)

	-- Prompt acceptance and the Box tool replication can be several seconds apart
	-- on a loaded server (observed PICKUP_NO_BOX at 4 s).
	local boxEquipUntil = os.clock() + 7
	local boxEquipped = false
	while runId == activeRun and uiStillValid() and os.clock() < boxEquipUntil do
		if equipBoxCarryTool() then
			boxEquipped = true
			break
		end
		task.wait(0.08)
	end
	if not boxEquipped then
		mlog("PICKUP_NO_BOX prompt accepted but Box tool not found in Backpack/Character")
		return false, "PICKUP_NO_BOX — prompt accepted but Box tool not found"
	end
	mlog("PICKUP_OK Box tool equipped")
	task.wait(0.03)

	state = "navigating"
	runDetail = "Box job: box in hand — walking back out to the truck."
	updateUi()
	local exitVariant = pickMartVariant()
	local reverse = {}
	if exitVariant.exit then
		for i = 1, #exitVariant.exit do reverse[i] = exitVariant.exit[i] end
	else
		for index = #exitVariant.points, 1, -1 do
			table.insert(reverse, exitVariant.points[index])
		end
	end
	-- Pre-compute the drop truck route in the background while walking out of the mart
	-- so the character transitions seamlessly through the doorway with ZERO pause.
	DELIVERY._precomputedDrop = nil
	local _, _, _, _, preDropPrompt = getDeliveryNodes()
	if preDropPrompt and preDropPrompt:IsDescendantOf(workspace) then
		local preRec = { prompt = preDropPrompt, runId = runId, done = false, path = nil, createdAt = os.clock() }
		DELIVERY._precomputedDrop = preRec
		task.spawn(function()
			local _, rPre, cPre = getCharacterParts()
			if rPre and cPre and runId == activeRun then
				local pObj = planDeliveryRoute(preDropPrompt, rPre, cPre, runId, DELIVERY.EntryPoint)
				if pObj and runId == activeRun and DELIVERY._precomputedDrop == preRec then
					preRec.path = pObj
				elseif pObj then
					pcall(function() pObj:Destroy() end)
				end
			end
			preRec.done = true
		end)
	end
	local exitOpts = {
		-- Carry sprint over the counter and out to the truck without braking at the door.
		walkOnly = false,
		keepMoving = true,
		-- EntryPoint is (455,-290). Once back outside within 3.4 studs, hand off
		-- immediately to the precomputed truck path.
		stopWhen = function()
			local _, curRoot = getCharacterParts()
			return curRoot ~= nil and flatDistance(curRoot.Position, DELIVERY.EntryPoint) <= 3.4
		end,
	}
	-- Early pickup stop leaves the root near 403.2,-304.3, not at the far end
	-- of the exit list (401.4,-296.9). Start from the nearest same-side exit
	-- waypoint instead of walking north to the list head and back south.
	local _, exitRoot, exitChar = getCharacterParts()
	local exitStartIdx = if exitRoot then nearestInteriorStartIndex(reverse, exitRoot.Position, exitChar) else 1
	mlog(string.format("MART_ROUTE phase=exit variant=%s points=%d start=%d", tostring(exitVariant.name), #reverse, exitStartIdx))
	local out, outError = followInteriorRoute(reverse, runId, "mart exit", exitStartIdx, exitOpts)
	if not out and exitVariant.name ~= "classic" and outError ~= "cancelled" then
		local classicReverse = {}
		for i = #DELIVERY.InsideWaypoints, 1, -1 do
			classicReverse[#classicReverse + 1] = DELIVERY.InsideWaypoints[i]
		end
		-- Resume the classic exit from the nearest line-of-sight waypoint: a failed
		-- counter hop leaves the body on the wrong side of the counter, so starting
		-- at classicReverse[1] (the pickup) would aim it back through W1.
		local _, failRoot, failChar = getCharacterParts()
		local fallbackIdx = if failRoot then nearestInteriorStartIndex(classicReverse, failRoot.Position, failChar) else 1
		mlog(string.format("MART_ROUTE_FALLBACK phase=exit variant=%s reason=%s start=%d pos=(%.1f,%.1f,%.1f)", tostring(exitVariant.name), tostring(outError), fallbackIdx, (failRoot or root).Position.X, (failRoot or root).Position.Y, (failRoot or root).Position.Z))
		out, outError = followInteriorRoute(classicReverse, runId, "mart exit", fallbackIdx, exitOpts)
	end
	if not out then
		stopMovement()
		return false, outError
	end
	-- Keep momentum out the doorway toward the drop point while handing off to deliverToPrompt
	if type(steer) == "table" and preDropPrompt and preDropPrompt:IsDescendantOf(workspace) then
		local pre = DELIVERY._precomputedDrop
		local nextTarget = nil
		if pre and pre.path then
			local wps = pre.path:GetWaypoints()
			if wps and wps[2] then nextTarget = wps[2].Position end
		end
		if not nextTarget then
			nextTarget = promptWorldPosition(preDropPrompt)
		end
		if nextTarget then
			steer.walkOnly = false
			steer.target = nextTarget
			steer.active = true
		end
	end
	return true, "ok"
end

local function deliverToPrompt(prompt, expectedAction, label, runId)
	local attempts = 0
	local lastReason = "no route tried"
	local steer = rawget(__ENV, "__m_steer")

	local function directFallback()
		local humanoid, root, character = getCharacterParts()
		if not humanoid or not root or not character then return false, "CHARACTER_LOST" end
		local cands = buildDeliveryStands(prompt, character, root)
		local best = cands[1]
		local targetPos = if best then best.position else promptWorldPosition(prompt)
		if not targetPos then return false, "no stand or prompt position" end
		local dist = flatDistance(root.Position, targetPos)
		local walkTimeout = math.clamp(4.0 + dist / 8.0, 5.0, 12.0)
		local walked, walkError = DELIVERY._walkDirectToPoint(
			runId,
			targetPos,
			function(curRootNow)
				return promptUsable(prompt, expectedAction, curRootNow)
			end,
			walkTimeout
		)
		if walkError == "cancelled" then return false, "cancelled" end
		if walkError == "CHARACTER_LOST" then return false, "CHARACTER_LOST" end
		if walked then return true, "direct" end
		-- Last chance: steer at the prompt anchor itself in case the nearest
		-- floor stand was on the wrong side of the truck or curb.
		local anchorPos = promptWorldPosition(prompt)
		if anchorPos and flatDistance(anchorPos, targetPos) > 0.8 then
			walked, walkError = DELIVERY._walkDirectToPoint(
				runId,
				anchorPos,
				function(curRootNow)
					return promptUsable(prompt, expectedAction, curRootNow)
				end,
				6.0
			)
			if walkError == "cancelled" then return false, "cancelled" end
			if walkError == "CHARACTER_LOST" then return false, "CHARACTER_LOST" end
			if walked then return true, "direct" end
		end
		return false, tostring(walkError)
	end

	while runId == activeRun and uiStillValid() do
		if not ensureActive(runId) then return false, "cancelled" end
		local humanoid, root, character = getCharacterParts()
		if not humanoid or not root or not character then return false, "CHARACTER_LOST" end
		if not prompt or not prompt:IsDescendantOf(workspace) or not prompt.Enabled
			or (expectedAction and expectedAction ~= "" and tostring(prompt.ActionText) ~= expectedAction) then
			return false, "PROMPT_GONE — " .. label
		end
		if promptUsable(prompt, expectedAction, root) then
			stopMovement()
			task.wait(0.08 + math.random() * 0.12)
			local ok, err = activatePrompt(prompt, expectedAction, runId)
			if not ok then return false, "PROMPT_NOT_TRIGGERED — " .. tostring(err) end
			task.wait(0.25 + math.random() * 0.15)
			return true, "ok"
		end
		if attempts >= DELIVERY.MaxRouteAttempts then
			return false, string.format("PATH_FAILED — %s after %d route(s)", lastReason, attempts)
		end
		attempts += 1
		local path, planError = nil, nil
		local pre = DELIVERY._precomputedDrop
		if attempts == 1 and pre and pre.prompt == prompt and pre.runId == runId and (os.clock() - pre.createdAt) < 25 then
			DELIVERY._precomputedDrop = nil
			if not pre.done then
				local wUntil = os.clock() + 0.35
				while not pre.done and os.clock() < wUntil and runId == activeRun do
					sprintApi.update()
					task.wait(0.02)
				end
			end
			if pre.path and flatDistance(root.Position, DELIVERY.EntryPoint) <= 12 then
				path = pre.path
				planError = "ok(precomputed)"
			elseif pre.path then
				pcall(function() pre.path:Destroy() end)
			end
		end
		if not path and attempts == 1 then
			local dropAnchor = promptWorldPosition(prompt)
			if dropAnchor and flatDistance(root.Position, dropAnchor) <= 30 and CONFIG._garage.garageLineClear(root, dropAnchor, character) then
				local directOk, directError = directFallback()
				if directError == "cancelled" or directError == "CHARACTER_LOST" then return false, directError end
				if directOk then
					mlog("DELIVERY_DIRECT_FAST_OK " .. tostring(label))
					lastReason = "ok(direct_fast)"
					continue
				end
			end
		end
		if not path then
			path, planError = planDeliveryRoute(prompt, root, character, runId)
		end
		if not path then
			if planError == "cancelled" or runId ~= activeRun or not uiStillValid() then
				return false, "cancelled"
			end
			mlog(string.format(
				"DELIVERY_PLAN_FALLBACK %s reason=%s pos=(%.1f,%.1f,%.1f)",
				tostring(label),
				tostring(planError),
				root.Position.X,
				root.Position.Y,
				root.Position.Z
			))
			-- Direct fallback always runs on a failed plan (no 30-stud cutoff and
			-- no idle retry wait): sprint/walk straight at the best stand or the
			-- prompt anchor and stop the moment the prompt becomes usable.
			local directOk, directError = directFallback()
			if directError == "cancelled" or directError == "CHARACTER_LOST" then return false, directError end
			if directOk then
				mlog("DELIVERY_DIRECT_OK " .. label)
				lastReason = "ok(direct)"
			else
				lastReason = tostring(directError)
			end
			continue
		end
		local activation = tonumber(prompt.MaxActivationDistance) or 10
		local finalRadius = if activation <= 6 then 1.15 else DELIVERY.WaypointReachedRadius
		local ok, reason = followDeliveryPath(path, runId, label, finalRadius)
		if reason == "cancelled" or runId ~= activeRun or not uiStillValid() then return false, "cancelled" end
		if reason == "paused" then
			if not ensureActive(runId) then return false, "cancelled" end
			attempts -= 1
			continue
		end
		if ok then
			-- A 2.6/1.15-stud stop can still land outside a 4-6 stud prompt.
			-- Close the gap with the same direct-approach helper used for pots,
			-- which stops the instant promptInRange passes.
			local _, arrivedRoot = getCharacterParts()
			if not (arrivedRoot and prompt.Enabled and promptInRange(prompt, arrivedRoot)) then
				local directOk, directReason = approachPromptDirect(prompt, runId, 2.5)
				if directOk then
					lastReason = "ok(direct)"
				else
					lastReason = string.format("arrived outside prompt range (%s)", tostring(directReason))
				end
			end
		else
			mlog(string.format(
				"DELIVERY_FOLLOW_FALLBACK %s reason=%s pos=(%.1f,%.1f,%.1f)",
				tostring(label),
				tostring(reason),
				root.Position.X,
				root.Position.Y,
				root.Position.Z
			))
			local directOk, directError = directFallback()
			if directError == "cancelled" or directError == "CHARACTER_LOST" then return false, directError end
			if directOk then
				mlog("DELIVERY_DIRECT_OK " .. label)
				lastReason = "ok(direct)"
			else
				lastReason = tostring(directError)
			end
		end
	end
	return false, "cancelled"
end

-- WALL_PHASE_BEGIN
-- Slow, local-only phase through the mart geometry for the box job. The normal
-- walk route still handles the street; this helper only moves the character
-- root at just under normal walk speed, restores every CanCollide flag, and
-- then uses the real ProximityPrompt (no remote and no Humanoid state change).
function DELIVERY._wallPhaseMoveAndActivate(prompt, expectedAction, runId, label)
	if not prompt or not prompt:IsDescendantOf(Workspace) or not prompt.Enabled then
		return false, "prompt unavailable"
	end
	local humanoid, root, character = getCharacterParts()
	if not humanoid or not root or not character then return false, "CHARACTER_LOST" end
	if humanoid.SeatPart ~= nil then return false, "CHARACTER_SEATED" end
	local promptPos = promptWorldPosition(prompt)
	if not promptPos then return false, "NO_PROMPT_POSITION" end
	if promptUsable(prompt, expectedAction, root) then
		local ok, err = activatePrompt(prompt, expectedAction, runId)
		if ok then mlog("WALL_PHASE prompt " .. tostring(label) .. " already-in-range") end
		return ok, err
	end

	stopMovement()
	local RunService = game:GetService("RunService")
	local savedCollide = {}
	for _, d in ipairs(character:GetDescendants()) do
		if d:IsA("BasePart") and d.CanCollide then
			savedCollide[#savedCollide + 1] = d
			pcall(function() d.CanCollide = false end)
		end
	end
	local noclipConn = RunService.Stepped:Connect(function()
		local ch = LocalPlayer.Character
		if not ch then return end
		for _, d in ipairs(ch:GetDescendants()) do
			if d:IsA("BasePart") and d.CanCollide then
				d.CanCollide = false
			end
		end
	end)
	local function restoreCollide()
		if noclipConn then
			pcall(function() noclipConn:Disconnect() end)
			noclipConn = nil
		end
		for _, d in ipairs(savedCollide) do
			if d.Parent then pcall(function() d.CanCollide = true end) end
		end
	end

	local startedAt = os.clock()
	local lastAt = startedAt
	local deadline = startedAt + (CONFIG.WallPhaseTimeoutSeconds or 30)
	local lastPos = root.Position
	local targetY = lastPos.Y
	local arrived = false
	local moveReason = "timeout"
	local phaseSpeed = (CONFIG.WallPhaseSpeed or 9) * (0.9 + math.random() * 0.2)
	mlog(string.format(
		"WALL_PHASE start kind=%s speed=%.1f from=(%.1f,%.1f,%.1f) prompt=(%.1f,%.1f,%.1f)",
		tostring(label), phaseSpeed,
		root.Position.X, root.Position.Y, root.Position.Z,
		promptPos.X, promptPos.Y, promptPos.Z
	))

	local moveOk, moveErr = pcall(function()
		while runId == activeRun and uiStillValid() and LocalPlayer.Parent ~= nil do
			if paused then
				local pausedAt = os.clock()
				if not ensureActive(runId) then moveReason = "cancelled"; break end
				deadline += os.clock() - pausedAt
				lastAt = os.clock()
			end
			humanoid, root, character = getCharacterParts()
			if not humanoid or not root or not character then moveReason = "CHARACTER_LOST"; break end
			if humanoid.SeatPart ~= nil then moveReason = "CHARACTER_SEATED"; break end
			if targetY > -3 and root.Position.Y < -5 then moveReason = "FELL_BELOW_MAP"; break end
			local now = os.clock()
			if now >= deadline then moveReason = "timeout"; break end
			if (root.Position - promptPos).Magnitude <= (CONFIG.WallPhaseStopRadius or 5)
				and promptUsable(prompt, expectedAction, root) then
				arrived = true
				break
			end
			local delta = Vector3.new(promptPos.X - root.Position.X, 0, promptPos.Z - root.Position.Z)
			local remaining = delta.Magnitude
			if remaining <= 0.05 then
				if promptUsable(prompt, expectedAction, root) then
					arrived = true
				else
					moveReason = "arrived outside prompt range"
				end
				break
			end
			local dt = math.clamp(now - lastAt, 0.01, 0.12)
			lastAt = now
			local step = math.min(remaining, phaseSpeed * dt)
			local pos = root.Position
			lastPos = pos
			root.CFrame = root.CFrame.Rotation + Vector3.new(pos.X, targetY, pos.Z) + delta.Unit * step
			pcall(function()
				root.AssemblyLinearVelocity = Vector3.zero
				root.AssemblyAngularVelocity = Vector3.zero
			end)
			task.wait(CONFIG.WallPhaseStepSeconds or 0.045)
		end
	end)
	if not moveOk then
		arrived = false
		moveReason = "move error: " .. tostring(moveErr)
	end
	if not arrived and (runId ~= activeRun or not uiStillValid()) then
		moveReason = "cancelled"
	end

	local ok, err = false, moveReason
	if arrived then
		mlog(string.format(
			"WALL_PHASE arrive kind=%s elapsed=%.2f pos=(%.1f,%.1f,%.1f) dist=%.2f",
			tostring(label), os.clock() - startedAt,
			root.Position.X, root.Position.Y, root.Position.Z,
			(root.Position - promptPos).Magnitude
		))
		local callOk, callResult, callErr = pcall(activatePrompt, prompt, expectedAction, runId)
		if callOk then
			ok, err = callResult, callErr
		else
			ok, err = false, "activate error: " .. tostring(callResult)
		end
	end
	restoreCollide()

	if ok then
		mlog(string.format("WALL_PHASE done kind=%s elapsed=%.2f", tostring(label), os.clock() - startedAt))
		return true, "ok"
	end
	local _, nowRoot = getCharacterParts()
	local pos = if nowRoot then nowRoot.Position elseif root then root.Position else lastPos
	mlog(string.format(
		"WALL_PHASE fail kind=%s reason=%s elapsed=%.2f pos=(%.1f,%.1f,%.1f)",
		tostring(label), tostring(err), os.clock() - startedAt, pos.X, pos.Y, pos.Z
	))
	return false, tostring(err or "unknown")
end

function DELIVERY._wallPhasePickupBox(prompt, runId)
	if not CONFIG.WallPhaseBoxEnabled then return false, "WALL_PHASE_DISABLED" end
	local triggered, triggerError = DELIVERY._wallPhaseMoveAndActivate(prompt, "", runId, "pickup")
	if not triggered then
		return false, "WALL_PHASE_PICKUP_FAILED — " .. tostring(triggerError)
	end
	mlog("BOX_LOOP pickup triggered")
	task.wait(0.25 + math.random() * 0.15)

	local boxEquipUntil = os.clock() + 7
	local boxEquipped = false
	while runId == activeRun and uiStillValid() and os.clock() < boxEquipUntil do
		if equipBoxCarryTool() then
			boxEquipped = true
			break
		end
		task.wait(0.08)
	end
	if not boxEquipped then
		mlog("PICKUP_NO_BOX prompt accepted but Box tool not found in Backpack/Character")
		return false, "PICKUP_NO_BOX — prompt accepted but Box tool not found"
	end
	mlog("PICKUP_OK Box tool equipped (wall-phase)")
	task.wait(0.15 + math.random() * 0.12)
	return true, "ok"
end

function DELIVERY._wallPhaseDropBox(prompt, runId)
	if not CONFIG.WallPhaseBoxEnabled then return false, "WALL_PHASE_DISABLED" end
	local triggered, triggerError = DELIVERY._wallPhaseMoveAndActivate(prompt, "", runId, "drop")
	if not triggered then
		return false, "WALL_PHASE_DROP_FAILED — " .. tostring(triggerError)
	end
	mlog("BOX_LOOP drop triggered (wall-phase)")
	task.wait(0.25 + math.random() * 0.15)
	return true, "ok"
end

-- Count other players who have an unobstructed line of sight to our root.
-- Used only to pick navigation mode while someone is watching; never kicks/blocks.
function DELIVERY._watcherCount(root, character)
	if not root or not character then return 0 end
	local radius = tonumber(CONFIG.WallPhaseWatchRadius) or 90
	local count = 0
	local target = root.Position
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LocalPlayer then
			local ch = plr.Character
			local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
			local head = ch and (ch:FindFirstChild("Head") or hrp)
			local hum = ch and ch:FindFirstChildOfClass("Humanoid")
			if hrp and head and hum and hum.Health > 0 then
				local delta = target - head.Position
				local dist = delta.Magnitude
				if dist > 0.1 and dist <= radius then
					local params = RaycastParams.new()
					params.FilterType = Enum.RaycastFilterType.Exclude
					params.FilterDescendantsInstances = { character, ch }
					params.IgnoreWater = true
					local hit = workspace:Raycast(head.Position, delta, params)
					if not hit or hit.Distance >= dist - 1.5 then
						count += 1
					end
				end
			end
		end
	end
	return count
end

function DELIVERY._insideMartArea(pos)
	if not pos then return false end
	return pos.X >= 395 and pos.X <= 459 and pos.Z >= -316 and pos.Z <= -283
end
-- WALL_PHASE_END

local function runDeliveryLoop(runId, singleRun, mode)
	local completed = 0
	local activeMode = "nav" -- Wallphase removed: never use wall clipping.
	local wallRestRun = 0
	while runId == activeRun and uiStillValid() and LocalPlayer.Parent ~= nil do
		if not ensureActive(runId) then
			return
		end
		if activeMode == "wall" then
			local cap = tonumber(CONFIG.WallPhaseMaxPerSession) or 0
			if cap > 0 and (sessionStats.wallPickups or 0) >= cap then
				activeMode = "nav"
				mlog("WALL_PHASE_CAP cap=" .. tostring(cap) .. " switching=navigation")
				runDetail = "Wallphase cap reached — continuing with navigation."
				updateUi()
			end
		end
		local job, pickupBox, pickupPrompt = getDeliveryNodes()
		if not job or not pickupBox or not pickupPrompt then
			finishWithError(runId, "BOX_JOB_MISSING", "DeliveryJob.BoxPickingJob parts were not found")
			return
		end

		local pickupAttempts = 0
		local picked = false
		local pickError = "pickup prompt stayed unavailable"
		local tripNav = false
		while pickupAttempts < 3 and runId == activeRun and uiStillValid() do
			local _, _, livePickup = getDeliveryNodes()
			if not livePickup then
				pickError = "pickup prompt disappeared"
				break
			end
			local ready = waitFor(runId, DELIVERY.PickupReadyTimeout, function()
				local _, _, checkPickup = getDeliveryNodes()
				return checkPickup ~= nil and checkPickup.Enabled
			end)
			if runId ~= activeRun or not uiStillValid() then
				return
			end
			if not ready then
				pickError = "pickup prompt stayed disabled"
				break
			end
			if not ensureActive(runId) then
				return
			end

			local useWallPickup = activeMode == "wall" and CONFIG.WallPhaseBoxEnabled
			if useWallPickup and CONFIG.WallPhaseStealthGuard ~= false then
				local _, curRoot, curChar = getCharacterParts()
				if curRoot and curChar then
					local watchers = DELIVERY._watcherCount(curRoot, curChar)
					if watchers > 0 then
						if DELIVERY._insideMartArea(curRoot.Position) then
							mlog("WALL_PHASE stealth skipped inside-mart watchers=" .. tostring(watchers))
						else
							useWallPickup = false
							tripNav = true
							mlog("WALL_PHASE stealth pickup -> navigation watchers=" .. tostring(watchers))
						end
					end
				end
			end
			state = "navigating"
			runDetail = string.format("Box job #%d [%s]: walking to the pickup box.", completed + 1, if useWallPickup then "wallphase" else "navigation")
			updateUi()
			mlog(string.format("BOX pickup attempt %d/%d run=%d", pickupAttempts + 1, 3, runId))
			local pickedNow, attemptError
			if useWallPickup then
				pickedNow, attemptError = DELIVERY._wallPhasePickupBox(livePickup, runId)
				if not pickedNow and attemptError ~= "cancelled" and attemptError ~= "CHARACTER_LOST"
					and runId == activeRun and uiStillValid() then
					mlog("WALL_PHASE pickup fallback reason=" .. tostring(attemptError))
					useWallPickup = false
					pickedNow, attemptError = pickupBoxOnFoot(livePickup, runId)
				end
			else
				pickedNow, attemptError = pickupBoxOnFoot(livePickup, runId)
			end
			if pickedNow then
				picked = true
				if useWallPickup then
					sessionStats.wallPickups = (sessionStats.wallPickups or 0) + 1
				else
					sessionStats.navPickups = (sessionStats.navPickups or 0) + 1
				end
				mlog(string.format("BOX pickup ok run=%d", runId))
				break
			end
			mlog("BOX pickup failed: " .. tostring(attemptError))
			if attemptError == "cancelled" or runId ~= activeRun or not uiStillValid() then
				return
			end
			pickupAttempts += 1
			pickError = tostring(attemptError)
			state = "waiting"
			runDetail = string.format("Pickup busy (%s). Retrying %d/3.", pickError, pickupAttempts)
			updateUi()
			task.wait(1.0 + math.random() * 0.8)
		end
		if not picked then
			if runId == activeRun and uiStillValid() then
				finishWithError(runId, "BOX_PICKUP_FAILED", pickError)
			end
			return
		end
		if not ensureActive(runId) then
			return
		end

		local dropAttempts = 0
		local dropped = false
		local dropError = "drop prompt was not found"
		local useWallDrop = false
		while dropAttempts < 3 and runId == activeRun and uiStillValid() do
			local _, _, _, _, dropPrompt = getDeliveryNodes()
			if not dropPrompt then
				dropError = "drop prompt was not found"
				break
			end
			if not ensureActive(runId) then
				return
			end
			useWallDrop = activeMode == "wall" and CONFIG.WallPhaseBoxEnabled and not tripNav
			state = "navigating"
			runDetail = string.format("Box job #%d [%s]: carrying the box to the drop point.", completed + 1, if useWallDrop then "wallphase" else "navigation")
			updateUi()
			equipBoxCarryTool()
			mlog(string.format("BOX drop attempt %d/%d run=%d", dropAttempts + 1, 3, runId))
			local droppedNow, attemptError
			if useWallDrop then
				droppedNow, attemptError = DELIVERY._wallPhaseDropBox(dropPrompt, runId)
				if not droppedNow and attemptError ~= "cancelled" and attemptError ~= "CHARACTER_LOST"
					and runId == activeRun and uiStillValid() then
					mlog("WALL_PHASE drop fallback reason=" .. tostring(attemptError))
					useWallDrop = false
					droppedNow, attemptError = deliverToPrompt(dropPrompt, "", "drop box", runId)
				end
			else
				droppedNow, attemptError = deliverToPrompt(dropPrompt, "", "drop box", runId)
			end
			if droppedNow then
				dropped = true
				mlog(string.format("BOX drop ok run=%d", runId))
				break
			end
			mlog("BOX drop failed: " .. tostring(attemptError))
			if attemptError == "cancelled" or runId ~= activeRun or not uiStillValid() then
				return
			end
			dropAttempts += 1
			dropError = tostring(attemptError)
			state = "waiting"
			runDetail = string.format("Drop point busy (%s). Retrying %d/3.", dropError, dropAttempts)
			updateUi()
			task.wait(1.0 + math.random() * 0.8)
		end
		if not dropped then
			if runId == activeRun and uiStillValid() then
				finishWithError(runId, "BOX_DROP_FAILED", dropError)
			end
			return
		end

		completed += 1
		sessionStats.boxes += 1
		mlog("BOX_LOOP completed count=" .. tostring(completed) .. " single=" .. tostring(singleRun) .. " mode=" .. activeMode)
		state = "waiting"
		runDetail = string.format("Box delivery complete — %d delivered (%s). Waiting for the next box.", completed, activeMode)
		updateUi()
		if singleRun then
			state = "idle"
			runDetail = string.format("Box delivery complete — %d delivered. Ready for another run.", completed)
			updateUi()
			return
		end
		-- Keep moving immediately after the drop; next pickup waits on the prompt.
		task.wait(0.02)
		if runId ~= activeRun or not uiStillValid() then return end
		if activeMode == "wall" then
			wallRestRun += 1
			local restEvery = math.floor(tonumber(CONFIG.WallPhaseRestEvery) or 0)
			if restEvery > 0 and wallRestRun >= restEvery then
				wallRestRun = 0
				local rest = math.max(0, tonumber(CONFIG.WallPhaseRestSeconds) or 0)
				if rest > 0 then
					state = "waiting"
					runDetail = string.format("Wallphase cooldown — resting %.0fs before the next box.", rest)
					updateUi()
					waitFor(runId, rest, function() return false end)
					if runId ~= activeRun or not uiStillValid() then return end
				end
			end
			local pauseMin = math.max(0, tonumber(CONFIG.WallPhasePauseMin) or 0)
			local pauseMax = math.max(pauseMin, tonumber(CONFIG.WallPhasePauseMax) or pauseMin)
			local pauseFor = pauseMin + math.random() * (pauseMax - pauseMin)
			if pauseFor > 0 then
				waitFor(runId, pauseFor, function() return false end)
				if runId ~= activeRun or not uiStillValid() then return end
			end
		end
	end
end

local function startDeliveryWorker(runId, singleRun, mode)
	local ok, err = xpcall(function()
		runDeliveryLoop(runId, singleRun, mode)
	end, function(message)
		return tostring(message)
	end)
	if not ok then
		sprintApi.release("delivery worker error")
	end
	if not ok and runId == activeRun then
		state = "error"
		lastError = "DELIVERY_WORKER_ERROR — " .. tostring(err)
		mlog("DELIVERY_WORKER_ERROR " .. tostring(err))
		stopMovement()
		updateUi()
	end
end

local function startDeliveryMode(singleRun, mode)
	mode = "nav" -- Wallphase removed: Auto Box is Navigation only.
	if os.clock() - guardBootClock < 2.0 then
		mlog("CLICK_GUARD " .. "delivery" .. " age=" .. string.format("%.2f", os.clock() - guardBootClock))
		return
	end
	mlog("startDeliveryMode clicked single=" .. tostring(singleRun) .. " mode=" .. mode .. " state=" .. tostring(state) .. " armed=" .. tostring(guardFullyArmed()) .. " detail=" .. tostring(guardActorDetail))
	if paused then
		return
	end
	if state == "navigating" or state == "interacting" or state == "waiting" or state == "returning" or state == "paused" then
		return
	end
	if not guardPreflight("worker") then
		return
	end
	local humanoid, root = getCharacterParts()
	if not humanoid or not root then
		state = "error"
		lastError = "NO_CHARACTER — HumanoidRootPart is unavailable"
		updateUi()
		return
	end
	workerMode = mode
	afkResume:remember("delivery", singleRun and true or false, "delivery:" .. mode)
	paused = false
	pausedFrom = nil
	lastError = "none"
	activeRun += 1
	local runId = activeRun
	state = "navigating"
	runDetail = if singleRun then "Starting one box delivery (" .. mode .. ")." else "Starting Auto Box — " .. mode .. " mode."
	updateUi()
	task.spawn(startDeliveryWorker, runId, singleRun, mode)
end

local atmSwipeCooldown = {}

local function collectAtmSwipePrompts()
	local prompts = {}
	local robbables = workspace:FindFirstChild("Robbables")
	if not robbables then
		return prompts
	end
	for _, item in ipairs(robbables:GetChildren()) do
		if item:IsA("BasePart") and item.Name == "ATM" then
			local prompt = item:FindFirstChildWhichIsA("ProximityPrompt", true)
			if prompt and prompt.Enabled and tostring(prompt.ActionText) == "Swipe Card" then
				table.insert(prompts, prompt)
			end
		end
	end
	return prompts
end

local function sortPromptsByDistance(prompts, root)
	table.sort(prompts, function(a, b)
		local pa, pb = a.Parent, b.Parent
		local posA = if pa and pa:IsA("Attachment") then pa.WorldPosition elseif pa and pa:IsA("BasePart") then pa.Position else Vector3.zero
		local posB = if pb and pb:IsA("Attachment") then pb.WorldPosition elseif pb and pb:IsA("BasePart") then pb.Position else Vector3.zero
		return (root.Position - posA).Magnitude < (root.Position - posB).Magnitude
	end)
	return prompts
end

local function runAtmSwipeLoop(runId, singlePass)
	local swiped = 0
	local attempted = {}
	local lastSwipeError = nil
	while runId == activeRun and uiStillValid() do
		if not ensureActive(runId) then
			return
		end
		local _, root = getCharacterParts()
		if not root then
			finishWithError(runId, "NO_CHARACTER", "HumanoidRootPart is unavailable")
			return
		end
		local prompts = sortPromptsByDistance(collectAtmSwipePrompts(), root)
		if #prompts == 0 then
			finishWithError(runId, "NO_ATM_PROMPTS", "No enabled Swipe Card prompts under Workspace.Robbables")
			return
		end

		local chosen = nil
		for _, prompt in ipairs(prompts) do
			if singlePass then
				if not attempted[prompt] then
					chosen = prompt
					break
				end
			else
				local last = atmSwipeCooldown[prompt]
				if not last or os.clock() - last >= CONFIG.AtmSwipeCooldownSeconds then
					chosen = prompt
					break
				end
			end
		end

		if not chosen then
			if singlePass then
				if swiped > 0 then
					state = "idle"
					runDetail = string.format("ATM pass complete — %d swiped.", swiped)
					updateUi()
				else
					finishWithError(runId, "ATM_SWIPE_FAILED", lastSwipeError or "no eligible ATM prompts")
				end
				return
			end
			state = "waiting"
			runDetail = string.format("ATM cooldown. %d ready ATM(s); checking again soon.", #prompts)
			updateUi()
			waitFor(runId, CONFIG.AtmIdlePollSeconds, function()
				return false
			end)
			continue
		end

		if singlePass then
			attempted[chosen] = true
		end
		state = "navigating"
		runDetail = string.format("ATM swipe: walking to an ATM (%d available).", #prompts)
		updateUi()
		local ok, err = deliverToPrompt(chosen, "Swipe Card", "ATM swipe", runId)
		if ok then
			swiped += 1
			sessionStats.atmSwipes += 1
			atmSwipeCooldown[chosen] = os.clock()
			state = "waiting"
			runDetail = string.format("ATM swipe complete — %d swiped. Checking the next card reader.", swiped)
			updateUi()
			task.wait(0.25)
		else
			if err == "cancelled" or runId ~= activeRun or not uiStillValid() then
				return
			end
			lastSwipeError = tostring(err)
			atmSwipeCooldown[chosen] = os.clock()
			state = "waiting"
			runDetail = "ATM swipe failed — " .. tostring(err) .. ". Moving on."
			updateUi()
			task.wait(0.2)
		end
	end
end

local function startAtmSwipeWorker(runId, singlePass)
	local ok, err = xpcall(function()
		runAtmSwipeLoop(runId, singlePass)
	end, function(message)
		return tostring(message)
	end)
	if not ok and runId == activeRun then
		state = "error"
		lastError = "ATM_WORKER_ERROR — " .. tostring(err)
		stopMovement()
		updateUi()
	end
end

local function startAtmSwipeMode(singlePass)
	if os.clock() - guardBootClock < 2.0 then
		mlog("CLICK_GUARD " .. "atm" .. " age=" .. string.format("%.2f", os.clock() - guardBootClock))
		return
	end
	if paused then
		return
	end
	if state == "navigating" or state == "interacting" or state == "waiting" or state == "returning" or state == "paused" then
		return
	end
	if not guardPreflight("worker") then
		return
	end
	local humanoid, root = getCharacterParts()
	if not humanoid or not root then
		state = "error"
		lastError = "NO_CHARACTER — HumanoidRootPart is unavailable"
		updateUi()
		return
	end
	afkResume:remember("atm", singlePass and true or false, "atm:" .. (if singlePass then "single" else "loop"))
	paused = false
	pausedFrom = nil
	lastError = "none"
	activeRun += 1
	local runId = activeRun
	state = "navigating"
	runDetail = if singlePass then "Starting one ATM swipe pass." else "Starting auto ATM swipe loop."
	updateUi()
	task.spawn(startAtmSwipeWorker, runId, singlePass)
end

local function collectBankLootPrompts()
	local prompts = {}
	local bank = workspace:FindFirstChild("BankItems")
	if not bank then
		return prompts
	end
	for _, folderName in ipairs({ "Money", "Cash" }) do
		local folder = bank:FindFirstChild(folderName)
		if folder then
			for _, item in ipairs(folder:GetChildren()) do
				if item:GetAttribute("Taken") ~= true then
					local prompt = item:FindFirstChildWhichIsA("ProximityPrompt", true)
					if prompt and prompt.Enabled and tostring(prompt.ActionText) == "Take Money" then
						table.insert(prompts, prompt)
					end
				end
			end
		end
	end
	return prompts
end

local function runBankLootOnce(runId)
	local _, root = getCharacterParts()
	if not root then
		finishWithError(runId, "NO_CHARACTER", "HumanoidRootPart is unavailable")
		return
	end
	local prompts = sortPromptsByDistance(collectBankLootPrompts(), root)
	if #prompts == 0 then
		finishWithError(runId, "NO_BANK_LOOT_READY", "No enabled Take Money prompts. The bank/heist loot state is not active.")
		return
	end
	local collected, failed = 0, 0
	local lastFailure = ""
	for _, prompt in ipairs(prompts) do
		if runId ~= activeRun or not uiStillValid() then
			return
		end
		if not ensureActive(runId) then
			return
		end
		if prompt:IsDescendantOf(workspace) and prompt.Enabled and tostring(prompt.ActionText) == "Take Money" then
			state = "navigating"
			runDetail = string.format("Bank loot: walking to cash bundle %d/%d.", collected + failed + 1, #prompts)
			updateUi()
			local ok, err = deliverToPrompt(prompt, "Take Money", "bank loot", runId)
			if ok then
				collected += 1
				sessionStats.bankLoot += 1
				state = "waiting"
				runDetail = string.format("Bank loot collected — %d bundle(s).", collected)
				updateUi()
				task.wait(CONFIG.BankLootSettleSeconds)
			elseif err ~= "cancelled" and runId == activeRun and uiStillValid() then
				failed += 1
				lastFailure = tostring(err)
				state = "waiting"
				runDetail = "Bank bundle failed — " .. lastFailure .. ". Trying the next."
				updateUi()
				task.wait(0.2)
			else
				return
			end
		end
	end
	if collected > 0 then
		state = "idle"
		runDetail = string.format("Bank loot pass complete — %d collected, %d failed.", collected, failed)
		updateUi()
	else
		finishWithError(runId, "BANK_LOOT_FAILED", lastFailure ~= "" and lastFailure or "no eligible bank loot prompts")
	end
end

local function startBankLootWorker(runId)
	local ok, err = xpcall(function()
		runBankLootOnce(runId)
	end, function(message)
		return tostring(message)
	end)
	if not ok and runId == activeRun then
		state = "error"
		lastError = "BANK_LOOT_WORKER_ERROR — " .. tostring(err)
		stopMovement()
		updateUi()
	end
end

local function startBankLootMode()
	if os.clock() - guardBootClock < 2.0 then
		mlog("CLICK_GUARD " .. "bank_loot" .. " age=" .. string.format("%.2f", os.clock() - guardBootClock))
		return
	end
	if paused then
		return
	end
	if state == "navigating" or state == "interacting" or state == "waiting" or state == "returning" or state == "paused" then
		return
	end
	if not guardPreflight("worker") then
		return
	end
	local humanoid, root = getCharacterParts()
	if not humanoid or not root then
		state = "error"
		lastError = "NO_CHARACTER — HumanoidRootPart is unavailable"
		updateUi()
		return
	end
	afkResume:remember("bankLoot", nil, "bankLoot")
	paused = false
	pausedFrom = nil
	lastError = "none"
	activeRun += 1
	local runId = activeRun
	state = "navigating"
	runDetail = "Starting bank loot sweep."
	updateUi()
	task.spawn(startBankLootWorker, runId)
end

local function getBankVaultPrompt()
	local collection = game:GetService("CollectionService")
	for _, vault in ipairs(collection:GetTagged("BankVault")) do
		for _, descendant in ipairs(vault:GetDescendants()) do
			if descendant:IsA("ProximityPrompt") and tostring(descendant.ActionText) == "Break Vault" then
				return descendant
			end
		end
	end
	return nil
end

local function startBankRobberyWorker(runId)
	local ok, err = xpcall(function()
		local readyLoot = collectBankLootPrompts()
		if #readyLoot == 0 then
			local vaultPrompt = getBankVaultPrompt()
			if not vaultPrompt then
				finishWithError(runId, "NO_BANK_VAULT", "No Break Vault prompt found via BankVault tag")
				return
			end
			if not vaultPrompt.Enabled then
				finishWithError(runId, "BANK_VAULT_COOLDOWN", "Break Vault prompt is currently disabled")
				return
			end
			if not findCarriedFarmTool({ "C4" }) then
				finishWithError(runId, "MISSING_C4", "No C4 tool in Backpack or Character")
				return
			end
			local _, equipError = equipFarmTool({ "C4" })
			if equipError then
				finishWithError(runId, "C4_EQUIP_FAILED", equipError)
				return
			end
			state = "navigating"
			runDetail = "Bank robbery: walking to the vault with C4."
			updateUi()
			local broke, breakError = deliverToPrompt(vaultPrompt, "Break Vault", "bank vault", runId)
			if not broke then
				if breakError ~= "cancelled" and runId == activeRun and uiStillValid() then
					finishWithError(runId, "VAULT_BREACH_FAILED", tostring(breakError))
				end
				return
			end
			state = "waiting"
			runDetail = "Vault breach requested. Waiting for Take Money prompts..."
			updateUi()
			local lootReady = waitFor(runId, CONFIG.BankRobberyWaitSeconds, function()
				return #collectBankLootPrompts() > 0
			end)
			if runId ~= activeRun or not uiStillValid() then
				return
			end
			if not lootReady then
				finishWithError(runId, "NO_BANK_LOOT", "No Take Money prompt enabled after the vault breach")
				return
			end
		end

		local collected = 0
		local failures = 0
		local lastFailure = ""
		while runId == activeRun and uiStillValid() and failures < 3 do
			if not ensureActive(runId) then
				return
			end
			local _, root = getCharacterParts()
			if not root then
				finishWithError(runId, "NO_CHARACTER", "HumanoidRootPart is unavailable")
				return
			end
			local prompts = sortPromptsByDistance(collectBankLootPrompts(), root)
			if #prompts == 0 then
				break
			end
			state = "navigating"
			runDetail = string.format("Bank robbery: collecting cash bundle (%d taken).", collected)
			updateUi()
			local took, takeError = deliverToPrompt(prompts[1], "Take Money", "bank cash", runId)
			if took then
				collected += 1
				failures = 0
				sessionStats.bankLoot += 1
				sessionStats.bankRobs += 1
				state = "waiting"
				runDetail = string.format("Bank robbery: collected %d bundle(s). Checking for more.", collected)
				updateUi()
				task.wait(CONFIG.BankLootSettleSeconds)
			elseif takeError == "cancelled" or runId ~= activeRun or not uiStillValid() then
				return
			else
				failures += 1
				lastFailure = tostring(takeError)
				state = "waiting"
				runDetail = "Bank cash failed — " .. lastFailure .. ". Waiting for the pickup cooldown."
				updateUi()
				task.wait(CONFIG.BankLootSettleSeconds)
			end
		end
		if collected > 0 then
			state = "idle"
			runDetail = string.format("Bank robbery complete — %d bundle(s) collected.", collected)
			updateUi()
		else
			finishWithError(runId, "BANK_ROBBERY_FAILED", lastFailure ~= "" and lastFailure or "no cash collected")
		end
	end, function(message)
		return tostring(message)
	end)
	if not ok and runId == activeRun then
		state = "error"
		lastError = "BANK_ROBBERY_WORKER_ERROR — " .. tostring(err)
		stopMovement()
		updateUi()
	end
end

local function startBankRobberyMode()
	if os.clock() - guardBootClock < 2.0 then
		mlog("CLICK_GUARD " .. "bank_rob" .. " age=" .. string.format("%.2f", os.clock() - guardBootClock))
		return
	end
	if paused then
		return
	end
	if state == "navigating" or state == "interacting" or state == "waiting" or state == "returning" or state == "paused" then
		return
	end
	if not guardPreflight("worker") then
		return
	end
	local humanoid, root = getCharacterParts()
	if not humanoid or not root then
		state = "error"
		lastError = "NO_CHARACTER — HumanoidRootPart is unavailable"
		updateUi()
		return
	end
	afkResume:remember("bankRobbery", nil, "bankRobbery")
	paused = false
	pausedFrom = nil
	lastError = "none"
	activeRun += 1
	local runId = activeRun
	state = "navigating"
	runDetail = "Starting bank robbery."
	updateUi()
	task.spawn(startBankRobberyWorker, runId)
end

local function findKickdoorPrompts(folder)
	local breakPrompt, collectPrompts = nil, {}
	for _, descendant in ipairs(folder:GetDescendants()) do
		if descendant:IsA("ProximityPrompt") then
			if tostring(descendant.ActionText) == "Break In" then
				breakPrompt = descendant
			elseif descendant.Name == "Collect" and descendant.Enabled then
				table.insert(collectPrompts, descendant)
			end
		end
	end
	return breakPrompt, collectPrompts
end

local function sortKickdoorFolders(folders, root)
	table.sort(folders, function(a, b)
		local pa = findKickdoorPrompts(a)
		local pb = findKickdoorPrompts(b)
		local aPos = pa and pa.Parent and pa.Parent:IsA("BasePart") and pa.Parent.Position or Vector3.zero
		local bPos = pb and pb.Parent and pb.Parent:IsA("BasePart") and pb.Parent.Position or Vector3.zero
		return (root.Position - aPos).Magnitude < (root.Position - bPos).Magnitude
	end)
	return folders
end

local function runKickdoorPass(runId)
	local collection = game:GetService("CollectionService")
	local attempted = {}
	local opened, collected = 0, 0
	local lastFailure = ""
	while runId == activeRun and uiStillValid() do
		if not ensureActive(runId) then
			return
		end
		local _, root = getCharacterParts()
		if not root then
			finishWithError(runId, "NO_CHARACTER", "HumanoidRootPart is unavailable")
			return
		end
		local folders = sortKickdoorFolders(collection:GetTagged("Kickdoor"), root)
		if #folders == 0 then
			finishWithError(runId, "NO_KICKDOORS", "No Kickdoor-tagged folders found")
			return
		end
		local chosen = nil
		for _, folder in ipairs(folders) do
			if not attempted[folder] then
				local breakPrompt = findKickdoorPrompts(folder)
				if breakPrompt and breakPrompt.Enabled then
					chosen = folder
					break
				end
				attempted[folder] = true
			end
		end
		if not chosen then
			break
		end
		attempted[chosen] = true

		local breakPrompt = findKickdoorPrompts(chosen)
		if breakPrompt then
			state = "navigating"
			runDetail = "Kick Doors: walking to " .. chosen.Name .. " to break in."
			updateUi()
			local broken, breakError = deliverToPrompt(breakPrompt, "Break In", "kick door " .. chosen.Name, runId)
			if broken then
				opened += 1
				sessionStats.kickdoors += 1
				state = "waiting"
				runDetail = "Door " .. chosen.Name .. " opened. Waiting for cash prompts..."
				updateUi()
				waitFor(runId, CONFIG.KickdoorCollectWaitSeconds, function()
					local _, collectPrompts = findKickdoorPrompts(chosen)
					return #collectPrompts > 0
				end)
				if runId ~= activeRun or not uiStillValid() then
					return
				end
				local _, collectPrompts = findKickdoorPrompts(chosen)
				for _, prompt in ipairs(collectPrompts) do
					if runId ~= activeRun or not uiStillValid() then
						return
					end
					if prompt:IsDescendantOf(workspace) and prompt.Enabled then
						state = "navigating"
						runDetail = string.format("Kick Doors: collecting cash (%d found).", collected + 1)
						updateUi()
						local got, getError = deliverToPrompt(prompt, "", "kickdoor cash", runId)
						if got then
							collected += 1
							sessionStats.kickdoors_cash = (sessionStats.kickdoors_cash or 0) + 1
							task.wait(0.15)
						elseif getError == "cancelled" or runId ~= activeRun or not uiStillValid() then
							return
						else
							lastFailure = tostring(getError)
						end
					end
				end
			elseif breakError ~= "cancelled" and runId == activeRun and uiStillValid() then
				lastFailure = tostring(breakError)
				state = "waiting"
				runDetail = "Kick door " .. chosen.Name .. " failed — " .. lastFailure
				updateUi()
				task.wait(0.3)
			end
		end
	end
	if opened > 0 then
		state = "idle"
		runDetail = string.format("Kick Doors pass complete — %d opened, %d cash collected.", opened, collected)
		updateUi()
	else
		finishWithError(runId, "KICKDOOR_FAILED", lastFailure ~= "" and lastFailure or "no enabled Break In prompts")
	end
end

local function startKickdoorWorker(runId)
	local ok, err = xpcall(function()
		runKickdoorPass(runId)
	end, function(message)
		return tostring(message)
	end)
	if not ok and runId == activeRun then
		state = "error"
		lastError = "KICKDOOR_WORKER_ERROR — " .. tostring(err)
		stopMovement()
		updateUi()
	end
end

local function startKickdoorMode()
	if os.clock() - guardBootClock < 2.0 then
		mlog("CLICK_GUARD " .. "kickdoor" .. " age=" .. string.format("%.2f", os.clock() - guardBootClock))
		return
	end
	if paused then
		return
	end
	if state == "navigating" or state == "interacting" or state == "waiting" or state == "returning" or state == "paused" then
		return
	end
	if not guardPreflight("worker") then
		return
	end
	local humanoid, root = getCharacterParts()
	if not humanoid or not root then
		state = "error"
		lastError = "NO_CHARACTER — HumanoidRootPart is unavailable"
		updateUi()
		return
	end
	afkResume:remember("kickdoor", nil, "kickdoor")
	paused = false
	pausedFrom = nil
	lastError = "none"
	activeRun += 1
	local runId = activeRun
	state = "navigating"
	runDetail = "Starting Kick Doors pass."
	updateUi()
	task.spawn(startKickdoorWorker, runId)
end

local function runCycle(runId)
	local owned, stoves = refreshStationReport()
	if not owned then
		finishWithError(runId, "NO_GARAGE_FOUND", "OwnerUserId did not match LocalPlayer.UserId")
		return
	end
	if #stoves == 0 then
		finishWithError(runId, "NO_STOVES_FOUND", "no Stove BaseParts under the claimed garage")
		return
	end

	local placed, placeDetail = placePots(runId, owned)
	if not placed then
		if placeDetail ~= "cancelled" then
			finishWithError(runId, "PLACEMENT_FAILED", placeDetail)
		end
		return
	end
	local placementNote = nil
	if placeDetail and not string.find(tostring(placeDetail), "full", 1, true) then
		placementNote = tostring(placeDetail)
	end

	-- Fresh discovery: stoves/pots can replicate a beat after placement. Never
	-- trust the list captured before placePots (old runCycle did, hiding newly
	-- placed pots until the next outer loop).
	local freshStoves = discoverStoves(owned)
	if #freshStoves > 0 then
		stoves = freshStoves
	end
	currentStoves = stoves
	local ownedRecords = collectOccupiedPots(owned, stoves)
	if #ownedRecords == 0 then
		-- One short re-scan for slow attribute replication before giving up.
		task.wait(0.8)
		freshStoves = discoverStoves(owned)
		if #freshStoves > 0 then
			stoves = freshStoves
		end
		currentStoves = stoves
		ownedRecords = collectOccupiedPots(owned, stoves)
	end
	if #ownedRecords == 0 then
		finishWithError(runId, "NO_OWNED_POT_SLOTS", "no occupied pot belonging to LocalPlayer" .. (if placementNote then " (" .. placementNote .. ")" else ""))
		return
	end

	-- Round-robin fill order: first pot of every stove before the second pot of
	-- any stove, so all 3 stoves start cooking as early as possible.
	table.sort(ownedRecords, function(a, b)
		if a.potIndex ~= b.potIndex then
			return a.potIndex < b.potIndex
		end
		return a.stoveIndex < b.stoveIndex
	end)

	-- Exact target: only fill pots needed for the remaining count, so target 1
	-- (one regular pot) makes exactly 1 Golden Fry and target 4 uses both large pots.
	if workerMode == "golden" then
		local remaining = math.max(0, goldenApi.cfg.desired - goldenApi.cfg.produced)
		if remaining > 0 then
			local kept, gain = {}, 0
			local odd = (remaining % 2 == 1)
			if odd then
				for _, rec in ipairs(ownedRecords) do
					if rec.kind == "regular" then table.insert(kept, rec); gain += 1; break end
				end
			end
			for _, rec in ipairs(ownedRecords) do
				local usedRegular = odd and rec.kind == "regular" and gain >= 1 and table.find(kept, rec) ~= nil
				if rec.kind ~= "unknown" and gain < remaining and not usedRegular then
					table.insert(kept, rec)
					gain += if rec.kind == "large" then 2 else 1
				end
			end
			if #kept > 0 then ownedRecords = kept end
		end
	end

	for _, rec in ipairs(ownedRecords) do
		if rec.kind == "unknown" then
			-- Per-pot isolation: skip an unidentifiable pot, cook the rest.
			rec.failed = true
			rec.taken = true
		else
			rec.profile = cookProfile(rec)
		end
	end

	local function startedPending()
		local pending = {}
		for _, record in ipairs(ownedRecords) do
			if not record.taken and not record.failed and record.cookStartedAt then
				table.insert(pending, record)
			end
		end
		return pending
	end

	local function anyCookDeadlineNear()
		for _, record in ipairs(ownedRecords) do
			if not record.taken and not record.failed and record.cookStartedAt then
				local elapsed = os.clock() - record.cookStartedAt
				if elapsed >= record.profile.goldenStart - CONFIG.FillUrgentLeadSeconds then
					return true
				end
			end
		end
		return false
	end

	local lastFailure = nil
	local fillFailures = 0
	local takeFailures = 0
	for _, rec in ipairs(ownedRecords) do
		if rec.taken or rec.failed then
			continue
		end
		if anyCookDeadlineNear() then
			local pending = startedPending()
			if #pending > 0 then
				local waitedEarly, earlyError = waitForGoldenAndTake(runId, pending, owned, { readyOnly = true })
				if earlyError == "cancelled" then
					return
				end
				if not waitedEarly then
					lastFailure = tostring(earlyError)
					takeFailures += 1
					mlog("EARLY_TAKEOUT_WARN " .. lastFailure)
				end
			end
		end
		if rec.taken or rec.failed then
			continue
		end
		local filled, fillError = ensurePotFilled(runId, rec, owned)
		if not filled then
			if fillError == "cancelled" then
				return
			end
			-- Per-pot isolation: one broken pot/stove must not abort the other
			-- pots. Mark it failed and keep filling the rest.
			rec.failed = true
			rec.taken = true
			fillFailures += 1
			lastFailure = tostring(fillError)
			mlog("FILL_POT_FAILED " .. rec.label .. " " .. lastFailure)
			continue
		end
	end

	local remaining = {}
	for _, record in ipairs(ownedRecords) do
		if not record.taken and not record.failed then
			table.insert(remaining, record)
		end
	end
	if #remaining > 0 then
		-- Overlap: keep growing/harvesting potatoes while the current pots cook.
		local lastCookFarmAt = 0
		local function cookFarmPass()
			if os.clock() - lastCookFarmAt < 18 then return end
			lastCookFarmAt = os.clock()
			local okF, resF = farmOnePass("potato", runId, owned)
			mlog("COOK_FARM_PASS ok=" .. tostring(okF) .. " res=" .. tostring(resF))
		end
		local waited, takeError = waitForGoldenAndTake(runId, remaining, owned, { onWait = cookFarmPass })
		if takeError == "cancelled" then
			return
		end
		if not waited then
			lastFailure = tostring(takeError)
			takeFailures += 1
			mlog("TAKEOUT_WARN " .. lastFailure)
		end
	end

	local takenCount, failedCount = 0, 0
	for _, record in ipairs(ownedRecords) do
		if record.failed then
			failedCount += 1
		elseif record.taken then
			takenCount += 1
		end
	end
	if takenCount == 0 then
		finishWithError(runId, "POTATO_ROUND_FAILED", lastFailure or "no pot completed in this round")
		return
	end

	state = "waiting"
	if failedCount > 0 or fillFailures > 0 or takeFailures > 0 or placementNote then
		runDetail = string.format("Round complete: %d taken, %d failed.%s%s", takenCount, failedCount,
			if lastFailure then " Last: " .. lastFailure .. "." else "", if placementNote then " Placement: " .. placementNote .. "." else "")
	else
		runDetail = "Cycle complete. Starting the next oil/potato cycle."
	end
	updateUi()
end

local goldenFlow = (function()
-- ============================================================================
-- Golden Fries end-to-end: Chicken Restaurant route, shop purchase, material
-- planning, farm loop and target stop.
--
-- Route evidence (Studio Edit, map 74600544691853, 2026-12-18):
--   * NPC prompt: Workspace.NPCs.Chickenrestaurant.UpperTorso.ProximityPrompt
--     "Talk" / "Chicken Restaurant" at (428.80, 4.21, -268.12), max 6 studs.
--   * The interior is off the navmesh but a humanoid body up to 2.1 wide x 4.8
--     tall fits through the storefront opening at x~450.5, z~-275.7 (a clear
--     corridor between the angled door-frame CollisionParts at x 449.4).
--     StoreWaypoints is the raytraced/grid-BFS path from the street to the NPC:
--       (455.5,-274) -> facade gap (450.5,-275.7) -> dining room along z=-276
--       -> diagonal to the counter at (430.5,-269), ~2.2 studs from the prompt.
--   * Garages live under Workspace.Map.Map.Garages at x~900; their interiors are
--     off-navmesh too (NoPath to PlacePart), but pathfinding to the garage front
--     street succeeds. The route therefore walks out through the Garage door,
--     pathfinds street<->street, and walks through the door on return.
-- ============================================================================
local GOLDEN = {
	ShopId = "Chickenrestaurant",
	NPCName = "Chickenrestaurant",
	-- Street -> storefront gap -> dining room -> counter. {x, z}, y kept from root.
	-- Tuned for clearance: body boxes up to 2.1 wide x 4.8 tall are CLEAR along
	-- this polyline (sampled every 0.2 studs, 2026-12-18 Studio Edit). Earlier
	-- z=-276.0 centreline clipped the angled door-frame collider at 2.0 width;
	-- this line bends to z~-275.6 through the gap (x=448..452).
	StoreWaypoints = {
		{ 455.5, -274.0 }, { 454.5, -274.4 }, { 453.5, -275.2 }, { 452.5, -275.7 },
		{ 451.5, -275.7 }, { 450.5, -275.7 }, { 449.5, -275.7 }, { 448.5, -275.6 },
		{ 447.5, -275.5 }, { 446.5, -275.5 }, { 445.0, -275.7 }, { 444.0, -276.0 },
		{ 442.5, -276.0 }, { 440.5, -276.0 }, { 438.5, -276.0 }, { 437.5, -276.0 },
		{ 436.5, -275.0 }, { 435.5, -274.0 }, { 434.5, -273.0 }, { 433.5, -272.0 },
		{ 432.5, -271.0 }, { 431.5, -270.0 }, { 430.5, -269.0 },
	},
	-- Reachable street points near the restaurant (pathfinding goals, y=0.6).
	StreetApproach = {
		{ 455.5, -274.0 }, { 455.5, -278.0 }, { 456.5, -282.0 }, { 457.0, -270.0 },
	},
	TalkTimeout = 5.0,
	ShopOpenTimeout = 8.0,
	BuyConfirmTimeout = 5.0,
	MaxBuyAttempts = 3,
}

local function goldenNormalize(text)
	return string.lower(string.gsub(tostring(text or ""), "[^%w]", ""))
end

local function goldenFindStorePrompt()
	local npcs = workspace:FindFirstChild("NPCs")
	local npc = npcs and npcs:FindFirstChild(GOLDEN.NPCName)
	if not npc then return nil end
	local fallback = nil
	for _, d in ipairs(npc:GetDescendants()) do
		if d:IsA("ProximityPrompt") and d.Enabled then
			local action = tostring(d.ActionText)
			local obj = tostring(d.ObjectText)
			if action == "Talk" and string.find(string.lower(obj), "chicken", 1, true) then return d end
			if action == "Talk" and not fallback then fallback = d end
		end
	end
	return fallback
end

local function goldenGarageInfo(owned)
	-- Shared geometry: getPlacePartFor, real door-facing direction (supports doors
	-- on any wall), and exitPos = door plane + 4 studs instead of a fixed +Z / 13.
	return CONFIG._garage.getGarageGeometry(owned)
end

-- Compute a path to the first reachable goal, using delivery-grade agent params
-- (no jumping; the old shelf/counter HOP problem does not apply on the street).
local function goldenPlanOuterPath(goals, runId)
	local humanoid, root, character = getCharacterParts()
	if not humanoid or not root then return nil, "CHARACTER_LOST" end
	local startPos = root.Position
	if character then
		local rp = RaycastParams.new()
		rp.FilterType = Enum.RaycastFilterType.Exclude
		rp.FilterDescendantsInstances = { character }
		rp.IgnoreWater = true
		local hit = workspace:Raycast(root.Position, Vector3.new(0, -8, 0), rp)
		if hit then startPos = hit.Position + Vector3.new(0, 0.5, 0) end
	end
	local pathfinding = game:GetService("PathfindingService")
	local lastReason = "no goal tried"
	-- From anywhere on the map: try fence-avoiding routes first with jump allowed,
	-- then progressively relax fence cost / agent radius so a distant garage can
	-- still be reached when fences or tight alleys block the ideal route.
	local specs = {
		-- Prefer walk-only, fence-free detours. AgentCanJump=false stops the pathfinder
		-- from choosing jump links over blocking fences near some garage yards.
		{ radius = 2.2, jump = false, costs = { Fence = math.huge, Wall = math.huge, Barrier = math.huge } },
		{ radius = 1.6, jump = false, costs = { Fence = math.huge, Wall = math.huge, Barrier = math.huge } },
		{ radius = 1.6, jump = false, costs = { Fence = 30, Wall = math.huge, Barrier = math.huge } },
		{ radius = 1.2, jump = false, costs = nil },
		{ radius = 2.2, jump = true, costs = nil },
		{ radius = 1.2, jump = true, costs = nil },
	}
	for _, spec in ipairs(specs) do
		for _, goal in ipairs(goals) do
			if runId ~= activeRun or not uiStillValid() then return nil, "cancelled" end
			local params = {
				AgentRadius = spec.radius,
				AgentHeight = 5,
				AgentCanJump = spec.jump == true,
				WaypointSpacing = 2.5,
			}
			if spec.costs then params.Costs = spec.costs end
			local path = pathfinding:CreatePath(params)
			local res = { done = false, ok = false, err = nil }
			task.spawn(function()
				local ok, err = pcall(function() path:ComputeAsync(startPos, goal) end)
				res.ok = ok
				res.err = err
				res.done = true
			end)
			local deadline = os.clock() + 8.0
			while not res.done and os.clock() < deadline do
				if runId ~= activeRun or not uiStillValid() then
					pcall(function() path:Destroy() end)
					return nil, "cancelled"
				end
				if paused then
					local pausedAt = os.clock()
					while paused and not res.done and runId == activeRun and uiStillValid() do
						task.wait(0.05)
					end
					deadline += os.clock() - pausedAt
				else
					task.wait(0.05)
				end
			end
			if res.done and res.ok and path.Status == Enum.PathStatus.Success then
				local wps = path:GetWaypoints()
				local finish = wps[#wps]
				if #wps >= 2 and finish and finish.Position and flatDistance(finish.Position, goal) <= 12 then
					return path, "ok"
				end
				lastReason = "path ended away from goal"
			else
				lastReason = if not res.done then "compute timeout" else tostring(res.err or path.Status)
			end
			pcall(function() path:Destroy() end)
		end
	end
	return nil, lastReason
end

local function goldenWalkOutOfGarage(owned, runId)
	local info = goldenGarageInfo(owned)
	if not info then return nil, "GARAGE_PLACEPART_MISSING" end
	state = "navigating"
	runDetail = "Golden Fries: walking out of the garage to the street."
	updateUi()
	-- Handles inside-with-closed-door, already outside, and roof starts. Opens only
	-- when closed, walks the doorway (walkOnly), and validates leaving the bounds.
	local ok, err = CONFIG._garage.garageExit(owned, runId)
	if not ok then return nil, "GARAGE_EXIT_FAILED — " .. tostring(err) end
	return info, nil
end

-- Under-map straight-line travel (slow, sub-detection-threshold CFrame steps).
-- The video-style approach: go under the map, cross in a straight line, pop up at
-- the destination. Each step is <=7.5 studs / 0.07s (well under 12-stud/250 speed
-- jump checks) and stays above y=-5 so VOID_RESCUE never fires.
local TUNNEL = { enabled = false, underY = -4.0, maxStep = 7.5, stepDelay = 0.07 }
rawset(__ENV, "__m_tunnel", TUNNEL)

local function goldenTunnelMove(targetPos, runId, label)
	local humanoid, root = getCharacterParts()
	if not humanoid or not root then return false, "CHARACTER_LOST" end
	local steer = rawget(__ENV, "__m_steer")
	if type(steer) == "table" then steer.active = false end
	pcall(function() humanoid:Move(Vector3.zero, false) end)
	local function setPos(p)
		pcall(function()
			root.CFrame = CFrame.new(p)
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
		end)
	end
	local start = root.Position
	rawset(__ENV, "__m_tunnel_active", true)
	state = "navigating"
	runDetail = "Tunnel travel to " .. tostring(label) .. " (under map)..."
	updateUi()
	mlog(string.format("TUNNEL_START label=%s from=(%.0f,%.0f,%.0f) to=(%.0f,%.0f,%.0f)", tostring(label), start.X,start.Y,start.Z, targetPos.X,targetPos.Y,targetPos.Z))
	-- One safe 8-stud jump straight down under the map (below the 12-stud AC threshold).
	setPos(Vector3.new(start.X, TUNNEL.underY, start.Z))
	task.wait(0.08)
	local destUnder = Vector3.new(targetPos.X, TUNNEL.underY, targetPos.Z)
	local guard = 0
	while (root.Position - destUnder).Magnitude > 0.6 and guard < 240 do
		guard += 1
		if runId ~= activeRun or not uiStillValid() then rawset(__ENV, "__m_tunnel_active", false); return false, "cancelled" end
		if paused then rawset(__ENV, "__m_tunnel_active", false); return false, "paused" end
		local cur = root.Position
		local d = destUnder - cur
		local nxt = cur + d.Unit * math.min(TUNNEL.maxStep, d.Magnitude)
		setPos(nxt)
		task.wait(TUNNEL.stepDelay)
	end
	-- Pop straight up to the destination (<=~8-11 studs, same safe jump class).
	state = "navigating"
	setPos(targetPos)
	task.wait(0.16)
	setPos(targetPos)
	pcall(function() humanoid:ChangeState(Enum.HumanoidStateType.Running) end)
	rawset(__ENV, "__m_tunnel_active", false)
	mlog("TUNNEL_ARRIVED label=" .. tostring(label) .. string.format(" pos=(%.0f,%.0f,%.0f)", targetPos.X,targetPos.Y,targetPos.Z))
	return true
end
rawset(__ENV, "__m_tunnel_move", goldenTunnelMove)

local function goldenTravelToStore(runId, owned)
	if TUNNEL.enabled then
		local wp = GOLDEN.StoreWaypoints[1]
		local okT, tErr = goldenTunnelMove(Vector3.new(wp[1], 4.0, wp[2]), runId, "Chicken Restaurant")
		if okT then
			state = "navigating"; runDetail = "Golden Fries: entering Chicken Restaurant."; updateUi()
			local inOk, inErr = followInteriorRoute(GOLDEN.StoreWaypoints, runId, "Chicken Restaurant interior")
			if inOk then return true end
			if inErr == "cancelled" then return false, "cancelled" end
			mlog("TUNNEL_STORE_INTERIOR_FAIL " .. tostring(inErr))
		else
			mlog("TUNNEL_STORE_FAIL " .. tostring(tErr))
		end
	end
	local info, err = goldenWalkOutOfGarage(owned, runId)
	if not info then return false, err end
	local goals = {}
	for _, p in ipairs(GOLDEN.StreetApproach) do
		table.insert(goals, Vector3.new(p[1], 0.6, p[2]))
	end
	local advances = { 0, 4, 8, 12 }
	local advanceIdx = 1
	local lastErr = "no path"
	local attempts = 0
	while attempts < 9 and runId == activeRun and uiStillValid() do
		attempts += 1
		local adv = advances[advanceIdx] or 0
		if adv > 0 then
			local _, advRoot = getCharacterParts()
			-- Only step out from the garage when still near it. If the previous attempt
			-- failed mid-street, steering straight to exitPos+adv would cross buildings;
			-- re-plan from the current (street) position instead.
			if not advRoot or flatDistance(advRoot.Position, info.exitPos) <= 14 + adv then
			local p = info.exitPos + info.dir * adv
			local okW, errW = followInteriorRoute({ { p.X, p.Z } }, runId, "garage exit " .. adv)
			if not okW then
				if errW == "cancelled" then return false, "cancelled" end
				lastErr = "garage exit: " .. tostring(errW)
				advanceIdx += 1
				if advanceIdx > #advances then break end
				continue
			end
			end
		end
		if not ensureActive(runId) then return false, "cancelled" end
		state = "navigating"
		runDetail = "Golden Fries: walking to Chicken Restaurant."
		updateUi()
		local path, pathErr = goldenPlanOuterPath(goals, runId)
		if path then
			local ok, followErr = followDeliveryPath(path, runId, "Chicken Restaurant")
			if ok then
				state = "navigating"
				runDetail = "Golden Fries: walking inside Chicken Restaurant to the counter."
				updateUi()
				local inOk, inErr = followInteriorRoute(GOLDEN.StoreWaypoints, runId, "Chicken Restaurant interior")
				if inOk then return true end
				if inErr == "cancelled" then return false, "cancelled" end
				lastErr = "interior: " .. tostring(inErr)
				-- The retry loop below steers straight at a street point; from inside
				-- the restaurant that runs through the counter/wall. Back out along
				-- the validated storefront polyline first (start at the nearest point).
				local back = {}
				for i = #GOLDEN.StoreWaypoints, 1, -1 do
					table.insert(back, GOLDEN.StoreWaypoints[i])
				end
				local backStart = 1
				local _, backRoot = getCharacterParts()
				if backRoot then
					local bestBack = math.huge
					for i, pt in ipairs(back) do
						local d = flatDistance(backRoot.Position, Vector3.new(pt[1], backRoot.Position.Y, pt[2]))
						if d < bestBack then
							bestBack = d
							backStart = i
						end
					end
				end
				local backOk, backErr = followInteriorRoute(back, runId, "Chicken Restaurant backout", backStart)
				if backErr == "cancelled" then return false, "cancelled" end
				if not backOk then
					return false, "STORE_ROUTE_UNAVAILABLE — interior: " .. tostring(inErr) .. " (backout: " .. tostring(backErr) .. ")"
				end
				advanceIdx = math.min(#advances, advanceIdx + 1)
			elseif followErr == "paused" then
				if not ensureActive(runId) then return false, "cancelled" end
			elseif followErr == "cancelled" then
				return false, "cancelled"
			else
				lastErr = tostring(followErr)
				advanceIdx = math.min(#advances, advanceIdx + 1)
			end
		else
			if pathErr == "cancelled" then return false, "cancelled" end
			lastErr = tostring(pathErr)
			advanceIdx += 1
			if advanceIdx > #advances then break end
		end
	end
	return false, "STORE_ROUTE_UNAVAILABLE — " .. tostring(lastErr)
end

local function goldenReturnToGarage(runId, owned)
	local info = goldenGarageInfo(owned)
	if not info then return false, "GARAGE_PLACEPART_MISSING" end
	if TUNNEL.enabled then
		local ty = (tonumber(info.floorTopY) or 4) + 2.8
		local okT, tErr = goldenTunnelMove(Vector3.new(info.center.X, ty, info.center.Z), runId, "owned garage")
		if okT then
			state = "navigating"; runDetail = "Golden Fries: entering the garage."; updateUi()
			local okIn, inErr = CONFIG._garage.garageEnsureInside(owned, runId)
			if okIn then return true end
			if inErr == "cancelled" then return false, "cancelled" end
			mlog("TUNNEL_GARAGE_ENTER_FAIL " .. tostring(inErr))
		else
			mlog("TUNNEL_GARAGE_FAIL " .. tostring(tErr))
		end
	end
	state = "navigating"
	runDetail = "Golden Fries: leaving Chicken Restaurant."
	updateUi()
	local reversed = {}
	for i = #GOLDEN.StoreWaypoints, 1, -1 do
		table.insert(reversed, GOLDEN.StoreWaypoints[i])
	end
	-- Back out from the nearest point on the reversed store polyline. When the
	-- player is already outside (Food Mart / garage), skip the store leg instead
	-- of walking across the map through the restaurant route.
	do
		local _, r0 = getCharacterParts()
		if r0 then
			local bestI, bestD = nil, math.huge
			for i, pt in ipairs(reversed) do
				local d = flatDistance(r0.Position, Vector3.new(pt[1], r0.Position.Y, pt[2]))
				if d < bestD then
					bestI, bestD = i, d
				end
			end
			if bestI and bestD <= 25 then
				local outOk, outErr = followInteriorRoute(reversed, runId, "Chicken Restaurant exit", bestI)
				if not outOk then
					if outErr == "cancelled" then return false, "cancelled" end
					return false, "STORE_EXIT_ROUTE_FAILED — " .. tostring(outErr)
				end
			else
				runDetail = "Golden Fries: returning to the garage from the street."
				updateUi()
			end
		end
	end
	local lastErr = "no route"
	for attempt = 1, 8 do
		if runId ~= activeRun or not uiStillValid() then return false, "cancelled" end
		if not ensureActive(runId) then return false, "cancelled" end
		state = "navigating"
		runDetail = "Golden Fries: walking back to the garage."
		updateUi()
		local _, gr = getCharacterParts()
		if not gr then return false, "CHARACTER_LOST" end
		local goals = {}
		local gp = CONFIG._garage.getGarageDoorPrompt(owned)
		local stands = CONFIG._garage.garageExteriorStands(owned, gp, gr)
		for i = 1, math.min(#stands, 3) do
			local s = stands[i]
			goals[#goals + 1] = Vector3.new(s.floor.X, info.floorTopY, s.floor.Z)
		end
		if #goals == 0 then
			goals = {
				Vector3.new(info.exitPos.X + info.dir.X * 4, info.floorTopY, info.exitPos.Z + info.dir.Z * 4),
				Vector3.new(info.exitPos.X, info.floorTopY, info.exitPos.Z),
			}
		end
		local path, pathErr = goldenPlanOuterPath(goals, runId)
		if path then
			local ok, followErr = followDeliveryPath(path, runId, "garage", 1.5)
			if ok then
				state = "navigating"
				runDetail = "Golden Fries: entering the garage."
				updateUi()
				local okIn, inErr = CONFIG._garage.garageEnsureInside(owned, runId)
				if okIn then
					runDetail = "Golden Fries: back inside garage — garage door closed."
					updateUi()
					return true
				end
				if inErr == "cancelled" then return false, "cancelled" end
				local _, rNow = getCharacterParts()
				if rNow and isInsideGarage(rNow, owned) then
					return false, "GARAGE_DOOR_CLOSE_FAILED — " .. tostring(inErr)
				end
				lastErr = "garage entry: " .. tostring(inErr)
			elseif followErr == "paused" then
				lastErr = "paused"
			elseif followErr == "cancelled" then
				return false, "cancelled"
			else
				lastErr = tostring(followErr)
			end
		elseif pathErr == "cancelled" then
			return false, "cancelled"
		else
			lastErr = tostring(pathErr)
		end
		task.wait(0.3)
	end
	return false, "RETURN_ROUTE_FAILED — " .. tostring(lastErr)
end

-- Talk -> dialogue -> accept. The accept button's Activated handler is fired with
-- the sUNC `firesignal` helper, so the game's own Shops module issues ShopBag; we
-- never need to click with synthetic mouse input.
local function goldenTalkAccept(runId)
	local playerGui = LocalPlayer:FindFirstChild("PlayerGui")
	local prompt = goldenFindStorePrompt()
	if not prompt then return false, "STORE_NPC_MISSING" end
	local _, root = getCharacterParts()
	if not root then return false, "CHARACTER_LOST" end
	if not promptUsable(prompt, "Talk", root) then
		state = "interacting"
		runDetail = "Golden Fries: stepping up to the Chicken Restaurant counter."
		updateUi()
		local stepped, stepErr = approachPromptDirect(prompt, runId, 4.0)
		if not ensureActive(runId) then return false, "cancelled" end
		if not stepped then return false, "STORE_APPROACH_FAILED — " .. tostring(stepErr) end
	end
	state = "interacting"
	runDetail = "Golden Fries: talking to the Chicken Restaurant vendor."
	updateUi()
	local triggered, triggerErr = activatePrompt(prompt, "Talk", runId)
	if not triggered then return false, "STORE_TALK_FAILED — " .. tostring(triggerErr) end
	local eg = if type(getgenv) == "function" then getgenv() else {}
	local function tapKey(code)
		local down = eg.keydown or eg.keypress
		local up = eg.keyup or eg.keyrelease
		if type(down) == "function" and type(up) == "function" then
			pcall(down, code)
			task.wait(0.06)
			pcall(up, code)
			return true
		end
		return false
	end
	local deadline = os.clock() + GOLDEN.TalkTimeout
	local dlg = nil
	while os.clock() < deadline and runId == activeRun and uiStillValid() do
		dlg = playerGui and playerGui:FindFirstChild("Dialogue")
		if dlg then break end
		task.wait(0.08)
	end
	if not dlg then
		-- The NPC prompt/dialogue can require a real Enter press to open.
		tapKey(Enum.KeyCode.Return)
		local enterDeadline = os.clock() + 1.6
		while os.clock() < enterDeadline and runId == activeRun and uiStillValid() do
			dlg = playerGui and playerGui:FindFirstChild("Dialogue")
			if dlg then break end
			task.wait(0.08)
		end
	end
	if not dlg then return false, "STORE_DIALOGUE_NOT_SHOWN" end
	local fireSignal = executorGlobal("firesignal")
	task.wait(0.25 + math.random() * 0.2)
	-- The shop dialogue buttons are named by their label ("What do I need?" /
	-- "Not now"), not FirstChoice/SecondChoice. Find the positive accept button
	-- and fire its Activated signal; fall back to Enter if no button is found.
	local acceptBtn = nil
	for _, k in ipairs(dlg:GetDescendants()) do
		if k:IsA("TextButton") then
			local t = string.lower(tostring(k.Text or ""))
			if string.find(t, "what do i need", 1, true) or string.find(t, "what do you need", 1, true)
				or t == "yes" or t == "yes." or string.find(t, "show me", 1, true) or string.find(t, "shop", 1, true) then
				acceptBtn = k
				break
			end
		end
	end
	if not acceptBtn then
		for _, k in ipairs(dlg:GetDescendants()) do
			if k:IsA("TextButton") then
				local t = string.lower(tostring(k.Text or ""))
				if t ~= "" and not string.find(t, "not now", 1, true) and not string.find(t, "leave", 1, true) and not string.find(t, "back", 1, true) then
					acceptBtn = k
					break
				end
			end
		end
	end
	-- Lynx keypress with Enum.KeyCode is a real held key. Prefer Enter (the
	-- game's own confirm key) first; only fall back to firing the button signal.
	tapKey(Enum.KeyCode.Return)
	task.wait(0.35)
	if dlg.Parent and acceptBtn and fireSignal then
		pcall(fireSignal, acceptBtn.Activated)
		pcall(fireSignal, acceptBtn.MouseButton1Click)
	end
	return true
end

local function goldenOpenShop(runId)
	local playerGui = LocalPlayer:FindFirstChild("PlayerGui")
	local function shopReady()
		local slots, _, isShop = goldenApi.readShop()
		return isShop and #slots > 0
	end
	-- Preferred path: the real Talk -> accept dialogue flow (firesignal clicks the
	-- game's own accept button; the game calls Net.Call("ShopBag", shopId)).
	local talked, talkErr = goldenTalkAccept(runId)
	if talked then
		local deadline = os.clock() + GOLDEN.ShopOpenTimeout
		while os.clock() < deadline and runId == activeRun and uiStillValid() do
			if shopReady() then
				-- Let the reply animation finish so dialogue closes itself cleanly.
				local untilT = os.clock() + 2.2
				while os.clock() < untilT and runId == activeRun and uiStillValid() do
					if not (playerGui and playerGui:FindFirstChild("Dialogue")) then break end
					task.wait(0.1)
				end
				return true
			end
			task.wait(0.12)
		end
		mlog("GOLDEN_SHOP dialogue accept produced no shop data; trying direct ShopBag")
	else
		mlog("GOLDEN_SHOP talk path unavailable: " .. tostring(talkErr))
	end
	-- Fallback: call the same ShopBag RemoteFunction the accept handler calls.
	local okBag, bagErr = goldenApi.callShopBag(GOLDEN.ShopId)
	mlog("GOLDEN_SHOP direct ShopBag called ok=" .. tostring(okBag) .. " err=" .. tostring(bagErr))
	local deadline = os.clock() + GOLDEN.ShopOpenTimeout
	while os.clock() < deadline and runId == activeRun and uiStillValid() do
		if shopReady() then return true end
		task.wait(0.15)
	end
	return false, "SHOP_NOT_OPENED — " .. tostring(talkErr or "") .. " / " .. tostring(bagErr or "no shop data")
end

local function goldenCloseShop(runId)
	local playerGui = LocalPlayer:FindFirstChild("PlayerGui")
	local inv = playerGui and playerGui:FindFirstChild("Inventory")
	local container = inv and inv:FindFirstChild("Container")
	local fireSignal = executorGlobal("firesignal")
	local function uiOpen()
		local c = inv and inv:FindFirstChild("Container")
		return c ~= nil and c.Visible == true
	end
	if uiOpen() and fireSignal then
		local buttons = container:FindFirstChild("Buttons")
		local closeBtn = buttons and buttons:FindFirstChild("Close")
		if closeBtn then pcall(fireSignal, closeBtn.MouseButton1Click) end
		local untilT = os.clock() + 1.2
		while os.clock() < untilT and uiOpen() do task.wait(0.08) end
	end
	if uiOpen() then
		pcall(function() goldenApi.callInventory("CloseInventory", {}) end)
		local untilT = os.clock() + 1.5
		while os.clock() < untilT and uiOpen() do task.wait(0.1) end
	end
	-- If a dialogue is still open (fallback path without firesignal, or a slow
	-- reply), decline it so the camera/scene lock is released.
	local dlg = playerGui and playerGui:FindFirstChild("Dialogue")
	if dlg then
		local second = dlg:FindFirstChild("SecondChoice")
		if fireSignal and second then pcall(fireSignal, second.Activated) end
		local untilT = os.clock() + 0.5
		while os.clock() < untilT and playerGui:FindFirstChild("Dialogue") do task.wait(0.1) end
		dlg = playerGui:FindFirstChild("Dialogue")
		if dlg then
			-- Use the executor globals directly; this close-shop fallback runs
			-- after purchases and must not depend on a possibly out-of-scope
			-- key API local.
			local eg = if type(getgenv) == "function" then getgenv() else {}
			local keyDown = eg.keydown or eg.keypress
			local keyUp = eg.keyup or eg.keyrelease
			if type(keyDown) == "function" and type(keyUp) == "function" then
				-- Backspace is the game's dialogue back/leave key.
				pcall(keyDown, Enum.KeyCode.Backspace)
				task.wait(0.06)
				pcall(keyUp, Enum.KeyCode.Backspace)
				task.wait(0.5)
			end
			dlg = playerGui:FindFirstChild("Dialogue")
			if dlg and type(keyDown) == "function" and type(keyUp) == "function" then
				pcall(keyDown, Enum.KeyCode.Escape)
				task.wait(0.06)
				pcall(keyUp, Enum.KeyCode.Escape)
				task.wait(0.5)
			end
		end
		dlg = playerGui:FindFirstChild("Dialogue")
		if dlg then
			pcall(function() dlg:Destroy() end)
			mlog("GOLDEN_DIALOGUE_FORCE_CLOSED")
		end
	end
	goldenApi.cfg.shopOpen = false
end

local function goldenFindShopItem(runId, itemName)
	local want = goldenNormalize(itemName)
	for attempt = 1, 8 do
		if runId ~= activeRun or not uiStillValid() then return nil end
		local slots, controls = goldenApi.readShop()
		for _, s in ipairs(slots) do
			if goldenNormalize(s.name) == want then return s end
		end
		local page = tonumber(controls and controls.Page) or 1
		local pages = tonumber(controls and controls.Pages) or 1
		if page >= pages then break end
		local prevPage = page
		goldenApi.callInventory("ShopControl", { Id = "page", Value = "next" })
		local deadline = os.clock() + 2.5
		local changed = false
		while os.clock() < deadline and runId == activeRun and uiStillValid() do
			local _, c2 = goldenApi.readShop()
			local np = tonumber(c2 and c2.Page) or page
			if np ~= prevPage then
				changed = true
				break
			end
			task.wait(0.1)
		end
		if not changed then
			task.wait(0.2)
			local _, c3 = goldenApi.readShop()
			if (tonumber(c3 and c3.Page) or page) == prevPage then break end
		end
	end
	return nil
end

local function goldenPickTargetSlot(itemName)
	local main = goldenApi.readMain()
	if type(main) ~= "table" then return nil end
	local maxSlots = goldenApi.maxMainSlots()
	-- Prefer a stack of the same item (the inventory UI allows shop->same-name M stack).
	for i = 1, maxSlots do
		local item = main["M" .. i]
		if type(item) == "table" and item.Name == itemName then return "M" .. i end
	end
	for i = 1, maxSlots do
		if main["M" .. i] == nil then return "M" .. i end
	end
	return nil
end

local function goldenBuySupplies(runId, plan)
	local purchases = {
		{ name = "Large Cooking Pot", qty = plan.needLargePots },
		{ name = "Cooking Pot", qty = plan.needRegularPots },
		{ name = "Cooking Oil", qty = plan.oilNeed },
		{ name = "Potato Seed", qty = plan.seedNeed },
		{ name = "Soil", qty = plan.needSoil },
		{ name = "Water", qty = plan.needWater },
		{ name = "Donut", qty = plan.needDonuts },
	}
	local bought = 0
	goldenApi.cfg.shopOpen = true
	for _, p in ipairs(purchases) do
		local qty = math.floor(tonumber(p.qty) or 0)
		if qty > 0 then
			if not ensureActive(runId) then return false, "cancelled" end
			local item = goldenFindShopItem(runId, p.name)
			if not item then
				if p.name == "Donut" then
					mlog("GOLDEN_BUY_SKIP Donut not sold at Chicken Restaurant; auto-eat will use carried stock")
					continue
				end
				return false, "SHOP_ITEM_MISSING — " .. p.name
			end
			if item.stock and item.stock >= 0 and item.stock < qty then
				return false, string.format("SHOP_STOCK_SHORT — %s stock %d < %d", p.name, item.stock, qty)
			end
			if type(item.price) == "number" and item.price > 0 then
				local cash = goldenApi.readCash()
				if cash ~= nil and cash < item.price * qty then
					return false, string.format("INSUFFICIENT_CASH — %s x%d costs $%d, have $%d", p.name, qty, item.price * qty, cash)
				end
			end
			local targetSlot = goldenPickTargetSlot(p.name)
			if not targetSlot then return false, "NO_FREE_INVENTORY_SLOT — " .. p.name end
			local itemBefore = goldenApi.getCount(p.name)
			local attempts, confirmed, lastErr = 0, false, "not attempted"
			while attempts < GOLDEN.MaxBuyAttempts and runId == activeRun and uiStillValid() do
				if not ensureActive(runId) then return false, "cancelled" end
				attempts += 1
				goldenApi.cfg.phase = "buying"
				goldenApi.cfg.lastBuy = string.format("%s x%d (try %d)", p.name, qty, attempts)
				runDetail = string.format("Golden Fries: buying %d× %s at Chicken Restaurant (%d/%d).", qty, p.name, attempts, GOLDEN.MaxBuyAttempts)
				updateUi()
				-- Re-resolve both slots: sync data can reorder/paginate after a move.
				local freshItem = goldenFindShopItem(runId, p.name)
				if freshItem then item = freshItem end
				local freshTarget = goldenPickTargetSlot(p.name)
				if freshTarget then targetSlot = freshTarget end
				local before = goldenApi.getCount(p.name)
				local okCall, callErr = goldenApi.callInventory("MoveItem", {
					Amount = qty,
					From = item.slot,
					To = targetSlot,
				})
				if not okCall then
					lastErr = "MoveItem error: " .. tostring(callErr)
				else
					local deadline = os.clock() + GOLDEN.BuyConfirmTimeout
					while os.clock() < deadline and runId == activeRun and uiStillValid() do
						local nowCount = goldenApi.getCount(p.name)
						if nowCount >= before + qty then
							confirmed = true
							break
						end
						task.wait(0.15)
					end
					if not confirmed then
						lastErr = string.format("count stayed %d → %d (expected +%d)", before, goldenApi.getCount(p.name), qty)
					end
				end
				if confirmed then break end
				mlog("GOLDEN_BUY_RETRY " .. p.name .. " " .. tostring(lastErr))
				task.wait(0.45 + math.random() * 0.25)
			end
			if not confirmed then
				return false, "BUY_UNCONFIRMED — " .. p.name .. " x" .. qty .. " (" .. tostring(lastErr) .. ")"
			end
			bought += 1
			goldenApi.cfg.lastBuy = string.format("%s x%d ok", p.name, qty)
			mlog(string.format("GOLDEN_BUY_OK %s x%d delta=%d", p.name, qty, goldenApi.getCount(p.name) - itemBefore))
			task.wait(0.22 + math.random() * 0.18)
		end
	end
	return true, bought
end

-- Tools: Soil / Potato Seed / Water are carried as Tools in the Backpack. Bought
-- stacks land in the M inventory; using the same UseItem path as hotbar keys 1-5
-- materialises/equips them as Tools. Runs only when a needed Tool is missing.
local function goldenPrepareFarmTools(runId)
	local wanted = {
		{ key = "Soil", names = { "Soil" } },
		{ key = "Potato Seed", names = { "Potato Seed", "Potato Seeds" } },
		{ key = "Water", names = { "Water", "Watering Can" } },
	}
	for _, w in ipairs(wanted) do
		if not findCarriedFarmTool(w.names) then
			local slot = goldenApi.findMainSlot(w.key)
			if slot then
				local okUse, useErr = goldenApi.callInventory("UseItem", { Slot = slot })
				mlog("GOLDEN_TOOL_USEITEM " .. w.key .. " slot=" .. tostring(slot) .. " ok=" .. tostring(okUse) .. " err=" .. tostring(useErr))
				local deadline = os.clock() + 2.0
				while os.clock() < deadline and runId == activeRun and uiStillValid() do
					if findCarriedFarmTool(w.names) then break end
					task.wait(0.1)
				end
			end
		end
	end
	-- Auto-equipped tools go back to the Backpack so moveToPrompt/EquipTool can
	-- pick exactly the right one for each prompt.
	local humanoid = getCharacterParts()
	if humanoid then
		pcall(function() humanoid:UnequipTools() end)
		task.wait(0.15)
	end
end

local function goldenBuildPlan(runId, owned, stoves, invOverride)
	local inv = invOverride or goldenApi.readCounts()
	local sites = discoverFarmSites(owned)
	local emptySoil, readySoil, planted = 0, 0, 0
	for _, site in ipairs(sites) do
		local prompt = farmPrompt(site, "PlantPrompt")
		local _, _, visible = farmReadCrop(site, FARM_CROPS.potato.billboard)
		if visible then
			planted += 1
		elseif prompt and prompt.Enabled then
			local act = tostring(prompt.ActionText)
			if act == "Put in Soil" then emptySoil += 1
			elseif act == "Plant Seed" then readySoil += 1 end
		end
	end
	local gp = if goldenApi.detectGamepasses then goldenApi.detectGamepasses(false) else { maxStoves = 3, maxPotSlots = 6 }
	-- Merge carried Backpack/Character tools into inventory counts so we never over-buy
	local mergedInv = {}
	if type(inv) == "table" then
		for k, v in pairs(inv) do mergedInv[k] = v end
	end
	local hasWater = false
	for _, container in ipairs({ LocalPlayer.Character, LocalPlayer:FindFirstChildOfClass("Backpack") }) do
		if container then
			for _, it in ipairs(container:GetChildren()) do
				if it:IsA("Tool") then
					if it.Name == "Water" or it.Name == "Watering Can" then
						hasWater = true
					elseif it.Name == "Large Cooking Pot" or it.Name == "Cooking Pot" or it.Name == "Cooking Oil" or it.Name == "Potato" or it.Name == "Potato Seed" or it.Name == "Soil" then
						mergedInv[it.Name] = (tonumber(mergedInv[it.Name]) or 0) + 1
					end
				end
			end
		end
	end
	inv = mergedInv

	local placedLarge, placedRegular = 0, 0
	local totalStoveSlots = 0
	for _, stove in ipairs(stoves) do
		local pots = directPots(stove)
		totalStoveSlots += math.max(#pots, 2)
		for _, pot in ipairs(pots) do
			-- Only count genuinely placed/occupied pots; empty slots must stay free so
			-- computePlan buys Large Cooking Pots for them at the store.
			local prompt = directPrompt(pot)
			local isOccupied = pot:GetAttribute("Occupied") == true
				or (prompt ~= nil and prompt.Enabled and (isOilAction(prompt.ActionText) or isIngredientAction(prompt.ActionText) or isTakeoutAction(prompt.ActionText)))
			if isOccupied then
				local kind = getPotKind(pot, prompt)
				if kind == "regular" then
					placedRegular += 1
				else
					placedLarge += 1
				end
			end
		end
	end
	local maxSlots = math.min(gp.maxPotSlots or 6, math.max(totalStoveSlots, math.min(gp.maxPotSlots or 6, #stoves * 2)))
	if maxSlots <= 0 then maxSlots = gp.maxPotSlots or 2 end
	-- Exact target: any odd target needs one regular pot for the single fry remainder.
	local wantRegular = (math.floor(tonumber(goldenApi.cfg.desired) or 0) % 2 == 1) and 1 or 0
	local regularSlots = math.min(maxSlots, math.max(placedRegular, wantRegular))
	local largeSlots = math.max(0, maxSlots - regularSlots)
	local cash = goldenApi.readCash()
	local plan = goldenApi.computePlan(goldenApi.cfg.desired, largeSlots, regularSlots, {
		inv = inv,
		placedLarge = placedLarge,
		placedRegular = placedRegular,
		emptySoil = emptySoil,
		readySoil = readySoil,
		siteCount = #sites,
		planted = planted,
		hasWaterTool = hasWater,
		cash = cash,
	})
	plan.maxSlots = maxSlots
	plan.inv = inv
	goldenApi.cfg.maxSlots = maxSlots
	goldenApi.setGarageLayout(largeSlots, regularSlots)
	goldenApi.cfg.siteCount = #sites
	goldenApi.cfg.emptySoil = emptySoil
	goldenApi.cfg.placedLarge = placedLarge
	goldenApi.cfg.placedRegular = placedRegular
	goldenApi.setPlan(plan)
	return plan
end

-- Bounded farm loop: keeps running the existing single farm pass (harvest ready
-- plants, water, plant empty sites) until the inventory holds enough potatoes
-- for the remaining Golden Fries. Stops early on Stop/Pause/timeout.
local function goldenFarmUntilReady(runId, owned, remaining)
	local humanoid = getCharacterParts()
	if not humanoid then return false, "CHARACTER_LOST" end
	-- Every Golden Fry costs 2 potatoes (large = 4 for 2, regular = 2 for 1).
	local wantPotatoes = math.max(2, remaining * 2)
	local startedAt = os.clock()
	local maxSeconds = math.max(360, math.min(5400, remaining * 100))
	local lastRefresh = goldenApi.cfg.lastRefreshAt or 0
	local warnings = 0
	goldenPrepareFarmTools(runId)
	while runId == activeRun and uiStillValid() do
		if not ensureActive(runId) then return false, "cancelled" end
		-- Soil / Seed / Water tools are consumed per use. Re-equip the next stack
		-- from inventory on every pass; doing this only once made later planters
		-- fail with MISSING_TOOL after the first Soil was consumed.
		goldenPrepareFarmTools(runId)
		local counts = goldenApi.readCounts()
		local have = tonumber(counts["Potato"]) or 0
		local seedCount = tonumber(counts["Potato Seed"]) or 0
		for _, cont in ipairs({ LocalPlayer.Character, LocalPlayer:FindFirstChildOfClass("Backpack") }) do
			if cont then
				for _, it in ipairs(cont:GetChildren()) do
					if it:IsA("Tool") then
						if it.Name == "Potato" then have += 1
						elseif it.Name == "Potato Seed" or it.Name == "Potato Seeds" then seedCount += 1 end
					end
				end
			end
		end
		if have >= wantPotatoes then return true, have end
		local sites = discoverFarmSites(owned)
		if #sites == 0 then
			return false, "NO_FARM_SITES — buy/place a Planter + Soil at the garage first"
		end
		local planted = 0
		for _, site in ipairs(sites) do
			local _, _, visible = farmReadCrop(site, FARM_CROPS.potato.billboard)
			if visible then planted += 1 end
		end
		if seedCount <= 0 and planted <= 0 and have < wantPotatoes then
			return false, string.format("NO_SEEDS_OR_POTATOES — %d potato, %d seed, %d planted; need %d potatoes", have, seedCount, planted, wantPotatoes)
		end
		if os.clock() - startedAt > maxSeconds then
			return false, string.format("FARM_TIMEOUT — %d/%d potatoes after %.0fs", have, wantPotatoes, os.clock() - startedAt)
		end
		state = "navigating"
		runDetail = string.format("Golden Fries: farming potatoes (%d/%d ready, %d planted, %d seed).", have, wantPotatoes, planted, seedCount)
		updateUi()
		local function livePotatoCount()
			local c = goldenApi.readCounts()
			local total = tonumber(c["Potato"]) or 0
			for _, cont in ipairs({ LocalPlayer.Character, LocalPlayer:FindFirstChildOfClass("Backpack") }) do
				if cont then
					for _, it in ipairs(cont:GetChildren()) do
						if it:IsA("Tool") and it.Name == "Potato" then total += 1 end
					end
				end
			end
			return total
		end
		local ok, result = farmOnePass("potato", runId, owned, {
			wantPotatoes = wantPotatoes,
			countPotatoes = livePotatoCount,
		})
		if not ok then
			if tostring(result) == "cancelled" then return false, "cancelled" end
			warnings += 1
			mlog("GOLDEN_FARM_WARN " .. tostring(result))
			runDetail = "Golden Fries: farm warning (" .. tostring(result) .. "), retrying."
			updateUi()
			if warnings >= 3 then
				return false, "FARM_FAILED — " .. tostring(result)
			end
			-- a missing/empty tool may be materialised from a bought inventory stack
			if string.find(string.lower(tostring(result)), "missing_tool", 1, true) then
				goldenPrepareFarmTools(runId)
			end
		else
			warnings = 0
			sessionStats.farmActions += tonumber(result) or 0
		end
		-- Settle + poll: growth is server-side (plant ~60s, fruit ~30s per the old crop
		-- dump); watering cooldown is 20s. Poll ~3.5s like the existing farm loop.
		state = "waiting"
		local waitUntil = os.clock() + 2.8 + math.random() * 0.9
		while os.clock() < waitUntil and runId == activeRun and uiStillValid() do
			if not ensureActive(runId) then return false, "cancelled" end
			task.wait(0.1)
		end
		-- Catch a missed InventorySync (e.g. a harvest that replicated late) with a
		-- periodic read-only inventory refresh.
		if os.clock() - lastRefresh > 12 then
			local _, errR = goldenApi.refreshInventory()
			lastRefresh = goldenApi.cfg.lastRefreshAt or os.clock()
			if errR then mlog("GOLDEN_INV_REFRESH_WARN " .. tostring(errR)) end
		end
	end
	return false, "cancelled"
end

local restockIfNeeded
local function runGoldenLoop(runId)
	local desired = math.clamp(math.floor((tonumber(goldenApi.cfg.desired) or 12) + 0.5), 1, 999)
	goldenApi.cfg.desired = desired
	goldenApi.cfg.enabled = true
	goldenApi.cfg.phase = "planning"
	goldenApi.cfg.lastError = "none"
	local humanoid, root = getCharacterParts()
	if not humanoid or not root then
		finishWithError(runId, "CHARACTER_LOST", "HumanoidRootPart unavailable")
		return
	end
	local owned, stoves = refreshStationReport()
	if not owned then
		state = "navigating"
		runDetail = "Golden Fries: finding and claiming an unclaimed garage..."
		updateUi()
		local claimed, claimErr = CONFIG._garage.garageClaimNearest(runId)
		if claimed then
			owned = claimed
		else
			if claimErr == "cancelled" then return end
			mlog("CLAIM_GARAGE_FAILED " .. tostring(claimErr))
		end
	end
	if not owned then
		finishWithError(runId, "NO_GARAGE_FOUND", "OwnerUserId did not match LocalPlayer")
		return
	end
	local okIn, inErr = CONFIG._garage.garageEnsureInside(owned, runId)
	if not okIn then
		if inErr ~= "cancelled" then finishWithError(runId, "GARAGE_ENTRY_FAILED", tostring(inErr)) end
		return
	end
	local _, hrNow = getCharacterParts()
	if hrNow then homeAnchor = hrNow.Position end
	-- Wait up to 4s for garage furniture (Stoves/Planters) to stream in after claiming.
	local stoveDeadline = os.clock() + 4.0
	repeat
		owned, stoves = refreshStationReport()
		if owned and #stoves > 0 then break end
		task.wait(0.25)
	until os.clock() >= stoveDeadline or runId ~= activeRun or not uiStillValid()
	if runId ~= activeRun or not uiStillValid() then return end
	if #stoves == 0 then
		finishWithError(runId, "NO_STOVES_FOUND", "no Stove BaseParts under the claimed garage")
		return
	end
	local startedAt = os.clock()
	goldenApi.connectSync()

	-- 0) Fresh server inventory snapshot + material plan.
	state = "navigating"
	runDetail = "Golden Fries: reading inventory and cash…"
	updateUi()
	local counts, invErr = goldenApi.refreshInventory()
	if invErr then mlog("GOLDEN_INV_READ_WARN " .. tostring(invErr)) end
	if invErr == "INVENTORY_READ_FAILED" then
		-- Never plan from an empty fallback table: that would buy supplies the
		-- player may already own. Fail clean and let the user retry.
		finishWithError(runId, "INVENTORY_READ_FAILED", "could not read inventory/cash (GetConfig/OpenInventory returned nil)")
		return
	end
	local plan = goldenBuildPlan(runId, owned, stoves, counts)
	-- Auto-budget: never spend all cash. If the typed target costs more than
	-- ~55% of current cash, scale the target down to the largest batch that fits.
	if plan.cash and plan.cost > math.floor(plan.cash * 0.55) then
		local budget = math.floor(plan.cash * 0.55)
		local chosen = desired
		for d = desired - 1, 1, -1 do
			goldenApi.cfg.desired = d
			local p = goldenBuildPlan(runId, owned, stoves, counts)
			if p.cost <= budget then chosen = d; plan = p; break end
			if d == 1 then chosen = 1; plan = p end
		end
		desired = chosen
		goldenApi.cfg.desired = chosen
		mlog(string.format("AUTO_BUDGET cash=%s budget=%s target=%d cost=%s summary=%s", tostring(plan.cash), tostring(budget), chosen, tostring(plan.cost), plan.summary))
	end
	runDetail = "Golden Fries: getting supplies ready."
	updateUi()
	mlog("GOLDEN_PLAN " .. plan.summary .. " cash=" .. tostring(plan.cash) .. " cost=" .. tostring(plan.cost))

	-- 1) Shopping at Chicken Restaurant (only when something is missing).
	local wantBuy = (plan.seedNeed or 0) + (plan.oilNeed or 0) + (plan.needLargePots or 0) + (plan.needRegularPots or 0) + (plan.needSoil or 0) + (plan.needWater or 0)
	if wantBuy > 0 then
		if plan.cash ~= nil and plan.cash < plan.cost then
			finishWithError(runId, "INSUFFICIENT_CASH", string.format("not enough cash — need about $%d, have $%d", plan.cost, plan.cash))
			return
		end
		goldenApi.cfg.phase = "shopping"
		state = "navigating"
		runDetail = "Golden Fries: walking to Chicken Restaurant to buy supplies."
		updateUi()
		local okTravel, travelErr = goldenTravelToStore(runId, owned)
		if not okTravel then
			if travelErr ~= "cancelled" then finishWithError(runId, "STORE_TRAVEL_FAILED", tostring(travelErr)) end
			return
		end
		local opened, openErr = goldenOpenShop(runId)
		if not opened then
			goldenCloseShop(runId)
			finishWithError(runId, "STORE_SHOP_FAILED", tostring(openErr))
			return
		end
		local bought, buyErr = goldenBuySupplies(runId, plan)
		goldenCloseShop(runId)
		if not bought then
			if buyErr == "cancelled" then return end
			finishWithError(runId, "BUY_FAILED", tostring(buyErr))
			return
		end
		-- Food Mart supplies: Donut/Coffee/Taco are sold ONLY at Foodmart.
		-- Skip Food Mart detour when autoEat autoBuy is off or we already hold >=2 donuts.
		local carriedDonuts = goldenApi.getCount("Donut")
		if autoEatConfig.enabled and autoEatConfig.autoBuy and carriedDonuts < 2 and (plan.needDonuts or 0) > 0 and runId == activeRun and uiStillValid() then
			-- Step out of Chicken Restaurant onto the street first before pathing to Food Mart.
			local exitRev = {}
			for i = #GOLDEN.StoreWaypoints, 1, -1 do exitRev[#exitRev + 1] = GOLDEN.StoreWaypoints[i] end
			local _, crExit = getCharacterParts()
			if crExit and flatDistance(crExit.Position, Vector3.new(exitRev[1][1], crExit.Position.Y, exitRev[1][2])) <= 18 then
				followInteriorRoute(exitRev, runId, "Chicken Restaurant exit for donuts")
			end
			local npcRoot = workspace:FindFirstChild("NPCs")
			local fm = npcRoot and npcRoot:FindFirstChild("Foodmart")
			local fmPrompt = nil
			if fm then for _, d in ipairs(fm:GetDescendants()) do if d:IsA("ProximityPrompt") and tostring(d.ActionText) == "Talk" then fmPrompt = d; break end end end
			if fmPrompt then
				local hum, cr = getCharacterParts()
				local tgt = promptWorldPosition(fmPrompt) or (fmPrompt.Parent and fmPrompt.Parent.Position)
				if hum and cr and tgt then
					state = "navigating"; runDetail = "Golden Fries: walking to Food Mart for donuts..."; updateUi()
					mlog("FOODMART_TRAVEL_START")
					local pathObj = goldenPlanOuterPath({ tgt }, runId)
					local arrived = false
					if pathObj then
						local okF = followDeliveryPath(pathObj, runId, "Food Mart donuts")
						arrived = okF == true
					end
					if not arrived and tgt then
						-- Direct-coordinate fallback: Foodmart NPC sits behind a tight counter
						-- where safe floor-stand sampling fails. Path to nearby floor points.
						local goals = {}
						for _, o in ipairs({ {0, 4}, {0, -4}, {4, 0}, {-4, 0}, {0, 6}, {0, -6}, {6, 0}, {-6, 0} }) do
							goals[#goals + 1] = Vector3.new(tgt.X + o[1], 0.6, tgt.Z + o[2])
						end
						local cPath, cErr = goldenPlanOuterPath(goals, runId)
						if cPath then
							local okC, errC = followDeliveryPath(cPath, runId, "Food Mart donuts coords")
							arrived = okC == true
							if arrived then
								local _, prNow = getCharacterParts()
								if prNow and not promptInRange(fmPrompt, prNow) then pcall(approachPromptDirect, fmPrompt, runId, 2.5); task.wait(0.2) end
							end
							mlog("FOODMART_COORD_PATH ok=" .. tostring(arrived) .. " err=" .. tostring(errC))
						else
							mlog("FOODMART_COORD_PATH err=" .. tostring(cErr))
						end
					end
					stopMovement(); task.wait(0.4)
					mlog("FOODMART_TRAVEL_DONE arrived=" .. tostring(arrived))
				end
			end
			pcall(goldenApi.callShopBag, "Foodmart")
			local waitFood = os.clock() + 3.0
			local sawDonut = false
			while os.clock() < waitFood and runId == activeRun and uiStillValid() do
				local slots = goldenApi.readShop()
				for _, s in ipairs(slots or {}) do
					if string.find(string.lower(tostring(s.name or "")), "donut", 1, true) then sawDonut = true; break end
				end
				if sawDonut then break end
				task.wait(0.15)
			end
			if not sawDonut then
				-- fallback: open the real Talk dialogue and press Enter.
				local _, cr2 = getCharacterParts()
				if fmPrompt and cr2 and promptInRange(fmPrompt, cr2) then
					local tg, te = activatePrompt(fmPrompt, "Talk", runId)
					mlog("FOODMART_TALK ok=" .. tostring(tg) .. " err=" .. tostring(te))
					task.wait(0.5)
					local eg = if type(getgenv) == "function" then getgenv() else {}
					if type(eg.keypress) == "function" and type(eg.keyrelease) == "function" then
						eg.keypress(Enum.KeyCode.Return); task.wait(0.08); eg.keyrelease(Enum.KeyCode.Return)
					end
					task.wait(0.8)
					pcall(goldenApi.callShopBag, "Foodmart")
					local w2 = os.clock() + 3.0
					while os.clock() < w2 and runId == activeRun and uiStillValid() do
						for _, s in ipairs(goldenApi.readShop() or {}) do if string.find(string.lower(tostring(s.name or "")), "donut", 1, true) then sawDonut = true; break end end
						if sawDonut then break end
						task.wait(0.15)
					end
				end
			end
			if sawDonut then
				local okD, errD = goldenBuySupplies(runId, { seedNeed = 0, oilNeed = 0, needLargePots = 0, needRegularPots = 0, needSoil = 0, needWater = 0, needDonuts = plan.needDonuts })
				mlog("GOLDEN_FOODMART_DONUT ok=" .. tostring(okD) .. " err=" .. tostring(errD))
				pcall(goldenCloseShop, runId)
			else
				mlog("GOLDEN_FOODMART_SKIP no donut listing after travel/ShopBag Foodmart")
			end
		end
		-- Verify the purchase against fresh server inventory and re-plan.
		local afterCounts, afterErr = goldenApi.refreshInventory()
		if afterErr then
			mlog("GOLDEN_INV_READ_WARN2 " .. tostring(afterErr))
			afterCounts = goldenApi.readCounts()
		end
		local plan2 = goldenBuildPlan(runId, owned, stoves, afterCounts)
		mlog("GOLDEN_PLAN_AFTER_BUY " .. plan2.summary)
		local stillMissing = (plan2.seedNeed or 0) + (plan2.oilNeed or 0) + (plan2.needLargePots or 0) + (plan2.needRegularPots or 0) + (plan2.needSoil or 0) + (plan2.needWater or 0)
		if stillMissing > 0 then
			finishWithError(runId, "BUY_UNCONFIRMED", "still missing after purchase: " .. plan2.summary)
			return
		end
		plan = plan2
		state = "navigating"
		runDetail = "Golden Fries: returning to the garage with supplies."
		updateUi()
		local okReturn, returnErr = goldenReturnToGarage(runId, owned)
		if not okReturn then
			if returnErr ~= "cancelled" then finishWithError(runId, "RETURN_TRAVEL_FAILED", tostring(returnErr)) end
			return
		end
	end

	-- 2) Farm -> cook -> takeout, repeating until the Golden Fries target is reached.
	-- Mid-run shortages (seeds, soil, cooking oil) trigger an inline restock trip
	-- instead of aborting the AFK run.
	local midRestocks = 0
	while runId == activeRun and uiStillValid() and not goldenApi.targetReached() do
		if not ensureActive(runId) then return end
		local remaining = math.max(1, desired - goldenApi.cfg.produced)
		goldenApi.cfg.phase = "farming"
		local farmOk, farmRes = goldenFarmUntilReady(runId, owned, remaining)
		if not farmOk then
			if tostring(farmRes) == "cancelled" then return end
			local fLow = string.lower(tostring(farmRes))
			if midRestocks < 3 and (string.find(fLow, "no_seeds_or_potatoes", 1, true) or string.find(fLow, "missing_tool", 1, true)) then
				midRestocks += 1
				mlog("GOLDEN_MIDRUN_RESTOCK reason=" .. tostring(farmRes) .. " n=" .. tostring(midRestocks))
				local okR, whyR = restockIfNeeded(runId, owned, remaining)
				if whyR == "cancelled" then return end
				if okR and whyR == "restocked" then
					continue
				end
			end
			finishWithError(runId, "GOLDEN_FARM_FAILED", tostring(farmRes))
			return
		end
		if not ensureActive(runId) then return end
		goldenApi.cfg.phase = "cooking"
		state = "navigating"
		runDetail = string.format("Golden Fries: cooking %d remaining (%d/%d produced).", remaining, goldenApi.cfg.produced, desired)
		updateUi()
		mlog(string.format("GOLDEN_COOK_START remaining=%d produced=%d", remaining, goldenApi.cfg.produced))
		runCycle(runId)
		if runId ~= activeRun or not uiStillValid() then return end
		if state == "error" then
			local errLow = string.lower(tostring(lastError))
			if midRestocks < 3 and (string.find(errLow, "missing_cooking_oil", 1, true) or string.find(errLow, "missing_potato", 1, true) or string.find(errLow, "no_pots_to_place", 1, true)) then
				midRestocks += 1
				mlog("GOLDEN_MIDRUN_RESTOCK reason=" .. tostring(lastError) .. " n=" .. tostring(midRestocks))
				state = "navigating"
				lastError = "none"
				local okR, whyR = restockIfNeeded(runId, owned, math.max(1, desired - goldenApi.cfg.produced))
				if whyR == "cancelled" then return end
				if okR and whyR == "restocked" then
					continue
				end
				finishWithError(runId, "GOLDEN_RESTOCK_FAILED", tostring(whyR))
			end
			return
		end
		if not goldenApi.targetReached() then
			state = "waiting"
			runDetail = string.format("Golden Fries: %d/%d produced. Preparing the next cycle.", goldenApi.cfg.produced, desired)
			updateUi()
			local untilT = os.clock() + 1.0
			while os.clock() < untilT and runId == activeRun and uiStillValid() do task.wait(0.1) end
		end
	end
	if runId ~= activeRun or not uiStillValid() then return end
	state = "idle"
	goldenApi.cfg.enabled = false
	goldenApi.cfg.phase = "done"
	if MiorUI.Widgets.goldenToggle then MiorUI.Widgets.goldenToggle:Set(false) end
	runDetail = string.format("Golden Fries target reached: %d/%d. Stopped.", goldenApi.cfg.produced, desired)
	mlog(string.format("GOLDEN_TARGET_REACHED produced=%d desired=%d elapsed=%.0fs", goldenApi.cfg.produced, desired, os.clock() - startedAt))
	updateUi()
end
restockIfNeeded = function(runId, owned, targetOverride)
	local stoves = discoverStoves(owned)
	if #stoves == 0 then return false, "NO_STOVES_FOUND" end
	local savedDesired = goldenApi.cfg.desired
	if targetOverride then goldenApi.cfg.desired = targetOverride end
	local counts, invErr = goldenApi.refreshInventory()
	if invErr == "INVENTORY_READ_FAILED" then
		goldenApi.cfg.desired = savedDesired
		return false, "INVENTORY_READ_FAILED"
	end
	local plan = goldenBuildPlan(runId, owned, stoves, counts)
	goldenApi.cfg.desired = savedDesired
	local wantBuy = (plan.needLargePots or 0) + (plan.needRegularPots or 0) + (plan.oilNeed or 0) + (plan.seedNeed or 0) + (plan.needSoil or 0) + (plan.needWater or 0)
	if wantBuy <= 0 then return true, "stocked" end
	if plan.cash ~= nil and plan.cash < plan.cost then
		mlog(string.format("AFK_RESTOCK_LOW_CASH need=%d have=%d", plan.cost, plan.cash))
		return false, "INSUFFICIENT_CASH"
	end
	mlog("AFK_RESTOCK_START " .. plan.summary)
	local okTravel, travelErr = goldenTravelToStore(runId, owned)
	if not okTravel then return false, tostring(travelErr) end
	local opened, openErr = goldenOpenShop(runId)
	if not opened then goldenCloseShop(runId); return false, tostring(openErr) end
	local bought, buyErr = goldenBuySupplies(runId, plan)
	goldenCloseShop(runId)
	if not bought then return false, tostring(buyErr) end
	local okRet, retErr = goldenReturnToGarage(runId, owned)
	if not okRet then return false, tostring(retErr) end
	mlog("AFK_RESTOCK_DONE " .. plan.summary)
	return true, "restocked"
end
return { runGoldenLoop = runGoldenLoop, restockIfNeeded = restockIfNeeded, GOLDEN = GOLDEN }
end)()

local function runLoop(runId)
	while runId == activeRun and uiStillValid() do
		if not ensureActive(runId) then
			return
		end
		if workerMode == "golden" then
			-- Golden Fries end-to-end: buy missing supplies at Chicken Restaurant,
			-- farm until enough potatoes exist, cook to the golden window, take out,
			-- and stop as soon as the desired Golden Fries count is reached.
			goldenFlow.runGoldenLoop(runId)
			return
		end
		if workerMode == "full" then
			-- Auto Potatoes (Full Setup): one farm pass (soil -> seed -> water ->
			-- harvest when ready) before each cooking round, then the full
			-- 3-stove / 6-pot round. Repeats until Stop.
			local _, root = getCharacterParts()
			local owned = root and getOwnedGarage(root) or nil
			if not owned then
				finishWithError(runId, "NO_GARAGE_FOUND", "OwnerUserId did not match LocalPlayer.UserId")
				return
			end
			-- AFK self-check: detect gamepasses & inventory; if Large Cooking Pots or supplies are missing, buy at store first
			if goldenFlow and type(goldenFlow.restockIfNeeded) == "function" then
				local okStock, stockNote = goldenFlow.restockIfNeeded(runId, owned, goldenApi.cfg.desired or 12)
				if stockNote == "cancelled" then return end
				if not okStock then
					mlog("FULL_SETUP_RESTOCK_WARN " .. tostring(stockNote))
				end
			end
			state = "navigating"
			runDetail = "Full setup: farming pass (soil -> seed -> water >80% -> harvest)."
			updateUi()
			local farmOk, farmResult = farmOnePass("potato", runId, owned)
			if not farmOk then
				if tostring(farmResult) == "cancelled" then
					return
				end
				mlog("FULL_SETUP_FARM_WARN " .. tostring(farmResult))
				runDetail = "Farm pass warning (" .. tostring(farmResult) .. "). Continuing to cooking round."
				updateUi()
			else
				sessionStats.farmActions += tonumber(farmResult) or 0
				runDetail = string.format("Farm pass: %d action(s). Starting cooking round.", tonumber(farmResult) or 0)
				updateUi()
			end
			if not ensureActive(runId) then
				return
			end
		end
		runCycle(runId)
		if runId ~= activeRun or state == "error" then
			return
		end
		if workerMode == "golden" and goldenApi.targetReached() then
			state = "idle"
			goldenApi.cfg.enabled = false
			goldenApi.cfg.phase = "done"
			if MiorUI.Widgets.goldenToggle then
				MiorUI.Widgets.goldenToggle:Set(false)
			end
			updateUi()
			return
		end
		if workerMode == "full" or workerMode == "golden" then
			sessionStats.potatoRounds = (sessionStats.potatoRounds or 0) + 1
		end
		if not CONFIG.AutoRepeat then
			state = "idle"
			runDetail = if workerMode == "full" then "Full setup round complete. Press Start to run again." else "Cycle complete. Press Start to run again."
			updateUi()
			return
		end
		task.wait(0.5)
	end
end

local function startWorker(runId)
	local ok, err = xpcall(function()
		runLoop(runId)
	end, function(message)
		return tostring(message)
	end)
	if not ok and runId == activeRun then
		state = "error"
		lastError = "WORKER_ERROR — " .. tostring(err)
		stopMovement()
		updateUi()
	end
end

local controller = {}

local function startCookingWorker(mode)
	if os.clock() - guardBootClock < 2.0 then
		mlog("CLICK_GUARD " .. "cook" .. " age=" .. string.format("%.2f", os.clock() - guardBootClock))
		return
	end
	workerMode = mode or "cook"
	if paused then
		return
	end
	if state == "navigating" or state == "interacting" or state == "waiting" or state == "returning" or state == "paused" then
		return
	end
	if not guardPreflight("worker") then
		return
	end
	local humanoid, root = getCharacterParts()
	if not humanoid or not root then
		state = "error"
		lastError = "NO_CHARACTER — HumanoidRootPart is unavailable"
		updateUi()
		return
	end
	-- Golden Fries performs garage claiming + entry inside the spawned worker so
	-- clicking "Auto run" from spawn never freezes the UI thread, is immediately
	-- cancellable via Stop, and is supervised by AFK_RESUME from step 1.
	if workerMode ~= "golden" then
		local setupRun = activeRun
		local owned, stoves = refreshStationReport()
		if not owned then
			local claimed, claimErr = CONFIG._garage.garageClaimNearest(setupRun)
			if claimed then
				owned = claimed
				mlog("CLAIM_GARAGE_OK " .. owned:GetFullName())
			else
				mlog("CLAIM_GARAGE_FAILED " .. tostring(claimErr))
			end
		end
		if not owned then
			state = "error"
			lastError = "NO_GARAGE_FOUND — OwnerUserId did not match LocalPlayer"
			updateUi()
			return
		end
		local okIn, inErr = CONFIG._garage.garageEnsureInside(owned, setupRun)
		if not okIn then
			state = "error"
			lastError = "NOT_IN_CLAIMED_GARAGE — " .. tostring(inErr)
			updateUi()
			return
		end
		owned, stoves = refreshStationReport()
		if not owned then
			state = "error"
			lastError = "NO_GARAGE_FOUND — OwnerUserId did not match LocalPlayer"
			updateUi()
			return
		end
		humanoid, root = getCharacterParts()
		if not humanoid or not root or not isInsideGarage(root, owned) then
			state = "error"
			lastError = "NOT_IN_CLAIMED_GARAGE — not inside after entry"
			updateUi()
			return
		end
	end
	homeAnchor = root.Position
	afkResume:remember("cook", workerMode, "cook:" .. tostring(workerMode))
	paused = false
	pausedFrom = nil
	lastError = "none"
	activeRun += 1
	local runId = activeRun
	state = "navigating"
	runDetail = if workerMode == "full"
		then "Starting Auto Potatoes full setup (soil -> seed -> water -> cook loop)."
		elseif workerMode == "golden" then "Starting Golden Fries end-to-end (buy -> farm -> cook -> target stop)."
		else "Starting garage loop."
	updateUi()
	task.spawn(startWorker, runId)
end

function controller.start()
	startCookingWorker("cook")
end

function controller.fullSetup()
	-- One-click AFK should use the full Golden pipeline (buy missing supplies,
	-- farm/replant, cook, takeout) instead of the old tools-already-owned-only
	-- loop, which failed when Soil ran out or no potatoes were ready yet.
	controller.startGoldenFries()
end

function controller.startGoldenFries()
	local freshStart = state == "idle"
	goldenApi.cfg.enabled = true
	-- QA: only a fresh start from idle resets the target counter. Calling this while
	-- a run is active/paused, or retrying from error after some Golden were produced,
	-- must not rewind produced to 0 (double click / UI toggle / retry).
	if freshStart then goldenApi.resetRun() end
	startCookingWorker("golden")
	if state ~= "navigating" then
		goldenApi.stopRun()
		if MiorUI.Widgets.goldenToggle then
			MiorUI.Widgets.goldenToggle:Set(false)
		end
		updateUi()
	end
end

function controller.pause()
	if paused then
		return
	end
	if state == "paused" or state == "idle" or state == "error" then
		return
	end
	paused = true
	pausedFrom = state
	state = "paused"
	runDetail = "Paused — movement and prompt calls are stopped. Server cooking timers continue."
	stopMovement()
	updateUi()
end

function controller.resume()
	if not paused then
		return
	end
	paused = false
	state = pausedFrom or "waiting"
	pausedFrom = nil
	runDetail = "Resumed."
	updateUi()
end

function controller.stop(opts)
	local keepSession = type(opts) == "table" and opts.keepSession == true
	if controller._walking then
		controller._walking = false
		controller._walkToken = (controller._walkToken or 0) + 1
	end
	-- AFK: an explicit Stop is final; do not auto-resume this worker.
	-- keepSession is used only by the internal rejoin/disconnect path, which has
	-- already saved the session to disk; a user Stop must clear that file.
	afkResume:clear(if keepSession then tostring(opts.reason or "rejoin") else "user_stop")
	paused = false
	pausedFrom = nil
	activeRun += 1
	goldenApi.stopRun()
	if not keepSession then
		local rj = rawget(__ENV, "__m_rejoin")
		if type(rj) == "table" and type(rj.clear) == "function" then
			pcall(rj.clear, "manual_stop")
		end
	end
	task.spawn(function()
		pcall(goldenApi.closeShopUi)
	end)
	if MiorUI.Widgets.goldenToggle then
		MiorUI.Widgets.goldenToggle:Set(false)
	end
	if extrasApi.gap then
		pcall(extrasApi.gap.stopScavenge)
	end
	state = "idle"
	runDetail = "Stopped."
	stopMovement()
	updateUi()
end

-- Walk To (Travel tab): safe, cancellable PathfindingService + Humanoid:MoveTo.
-- No teleport / no CFrame writes. Uses the existing guard preflight and state.
function controller.cancelWalk(reason)
	local was = controller._walking == true
	controller._walking = false
	controller._walkToken = (controller._walkToken or 0) + 1
	stopMovement()
	if was and state == "navigating" then
		state = "idle"
		runDetail = "Walk cancelled."
		mlog("WALK_CANCEL reason=" .. tostring(reason or "button"))
		updateUi()
	end
	return was
end

function controller.walkToTarget(target, label)
	if type(target) ~= "table" then
		lastError = "No walk target selected."
		updateUi()
		return false
	end
	if paused or state == "navigating" or state == "interacting" or state == "waiting" or state == "returning" or state == "paused" then
		lastError = "BUSY - press Stop All before Walk To."
		updateUi()
		return false
	end
	if not guardPreflight("walk") then return false end
	local humanoid, root = getCharacterParts()
	if not humanoid or not root then
		lastError = "NO_CHARACTER - cannot walk."
		updateUi()
		return false
	end
	local function resolveDest()
		if target.ref and target.ref.Parent then
			return target.ref.Position
		end
		return target.position
	end
	local dest = resolveDest()
	if typeof(dest) ~= "Vector3" then
		lastError = "Target position unavailable."
		updateUi()
		return false
	end
	controller._walkToken = (controller._walkToken or 0) + 1
	local token = controller._walkToken
	controller._walking = true
	state = "navigating"
	lastError = "none"
	runDetail = "Walking to " .. tostring(label or "target") .. "..."
	mlog("WALK_START target=" .. tostring(label or "target"))
	updateUi()
	local walkLabel = tostring(label or "target")
	task.spawn(function()
		local PathfindingService = game:GetService("PathfindingService")
		local okPath, path = pcall(function()
			local p = PathfindingService:CreatePath({
				AgentRadius = 2.5,
				AgentHeight = 5.5,
				AgentCanJump = true,
				WaypointSpacing = 4,
			})
			p:ComputeAsync(root.Position, dest)
			return p
		end)
		if not controller._walking or controller._walkToken ~= token then return end
		local points = nil
		if okPath and type(path) == "table" and path.Status == Enum.PathStatus.Success then
			points = path:GetWaypoints()
		elseif okPath and typeof(path) == "Instance" and path.Status == Enum.PathStatus.Success then
			points = path:GetWaypoints()
		end
		if not points or #points < 2 then
			-- Simple fallback: straight MoveTo is still cancellable and never a teleport.
			points = { { Position = root.Position, Action = Enum.PathWaypointAction.Walk }, { Position = dest, Action = Enum.PathWaypointAction.Walk } }
		end
		for i = 2, #points do
			if not controller._walking or controller._walkToken ~= token then return end
			while paused do
				if not controller._walking or controller._walkToken ~= token then return end
				task.wait(0.1)
			end
			local wp = points[i]
			if wp.Action == Enum.PathWaypointAction.Jump then
				pcall(function() humanoid.Jump = true end)
			end
			local pos = wp.Position
			if i == #points then
				local liveDest = resolveDest()
				if typeof(liveDest) == "Vector3" then pos = liveDest end
			end
			local steerTbl = rawget(__ENV, "__m_steer")
			if type(steerTbl) == "table" then
				steerTbl.walkOnly = false
				steerTbl.target = pos
				steerTbl.active = true
			end
			local deadline = os.clock() + 7
			while os.clock() < deadline do
				if not controller._walking or controller._walkToken ~= token then stopMovement(); return end
				if paused then
					stopMovement()
					task.wait(0.1)
				else
					if root.Parent == nil then stopMovement(); return end
					if type(steerTbl) == "table" then
						steerTbl.target = pos
						steerTbl.active = true
					end
					local flat = Vector3.new(root.Position.X - pos.X, 0, root.Position.Z - pos.Z)
					local tol = if i == #points and target.tolerance then target.tolerance else 2.2
					if flat.Magnitude < tol then break end
					pcall(sprintApi.update)
					task.wait(0.08)
				end
			end
			stopMovement()
		end
		if controller._walking and controller._walkToken == token then
			controller._walking = false
			state = "idle"
			runDetail = "Arrived at " .. walkLabel .. "."
			mlog("WALK_ARRIVE target=" .. walkLabel)
			stopMovement()
			updateUi()
		end
	end)
	return true
end

function controller.autoSoil()
	startFarmMode("soil")
end

function controller.autoPotatoes()
	startFarmMode("potato")
end

function controller.autoCocoa()
	startFarmMode("cocoa")
end

function controller.deliverOne()
	startDeliveryMode(true, "nav")
end

function controller.autoBoxes()
	startDeliveryMode(false, "nav")
end

function controller.autoBoxesNav()
	startDeliveryMode(false, "nav")
end

function controller.autoBoxesWall()
	startDeliveryMode(false, "wall")
end

function controller.swipeAtmsOnce()
	startAtmSwipeMode(true)
end

function controller.autoAtmSwipe()
	startAtmSwipeMode(false)
end

function controller.collectBankLoot()
	startBankLootMode()
end

function controller.bankRobbery()
	startBankRobberyMode()
end

function controller.kickDoors()
	startKickdoorMode()
end

-- =========================================================== feature gaps (task-37)
-- Auto Scavenge (walk to TrashSearch bins and hold the normal ScavengePrompt) +
-- opt-in Server Rejoin / Hop. Everything is wrapped in one IIFE so main-chunk
-- locals stay far below Luau's 200-register limit.
extrasApi.gap = (function()
	local CollectionService = game:GetService("CollectionService")
	local TeleportService = game:GetService("TeleportService")

	local SCAVENGE = {
		tag = "TrashSearch",
		promptName = "ScavengePrompt",
		action = "Search",
		capacity = 8,
		cooldown = 600,
		failCooldown = 45,
		searchGap = 2.4,
		perTargetBudget = 120,
		maxLegsPerTarget = 4,
		approachRadius = 4.2,
		ringRadius = 2.8,
	}
	local scavenge = {
		loop = false,
		active = false,
		coolUntil = {},
		status = "idle - TrashSearch bins are not scanned until a pass starts",
		passes = 0,
	}
	local hop = {
		armedAt = 0,
		armedMode = nil,
		busy = false,
		enabled = false,
		idleMinutes = 60,
		idleSince = nil,
		lastHop = -math.huge,
		failUntil = 0,
		status = "off - manual rejoin uses a 2-click confirm; auto-hop is OFF",
	}

	local function now()
		return os.clock()
	end

	local function syncScavengeToggle()
		local w = MiorUI and MiorUI.Widgets
		if w and w.scavengeToggle then
			pcall(function()
				w.scavengeToggle:Set(scavenge.loop == true and scavenge.active == true)
			end)
		end
	end

	local function stopScavenge()
		scavenge.loop = false
		scavenge.active = false
		syncScavengeToggle()
	end

	-- Tagged TrashSearch BaseParts, nearest first. Parts still on cooldown are
	-- skipped; near-duplicate positions are only tried once.
	local function collectBins(root)
		local out = {}
		local seen = {}
		local t = now()
		local ok, tagged = pcall(CollectionService.GetTagged, CollectionService, SCAVENGE.tag)
		if not ok or type(tagged) ~= "table" then
			return out, 0, nil
		end
		local total = 0
		local nextAt = nil
		for _, part in ipairs(tagged) do
			if typeof(part) == "Instance" and part:IsA("BasePart") and part:IsDescendantOf(Workspace) and part.Parent then
				total += 1
				local cooling = scavenge.coolUntil[part]
				if type(cooling) == "number" and cooling > t then
					if nextAt == nil or cooling < nextAt then
						nextAt = cooling
					end
				else
					local pos = part.Position
					local key = string.format("%d:%d", math.floor(pos.X / 2 + 0.5), math.floor(pos.Z / 2 + 0.5))
					if not seen[key] then
						seen[key] = true
						out[#out + 1] = {
							part = part,
							dist = flatDistance(root.Position, pos),
						}
					end
				end
			end
		end
		table.sort(out, function(a, b)
			return a.dist < b.dist
		end)
		return out, total, nextAt
	end

	-- Walk to a ring point around the bin using the same PathfindingService
	-- helpers as delivery/ATM (no teleports, no CFrame writes). Re-path from
	-- the current position on timeout/stuck, up to maxLegsPerTarget legs.
	local function walkToBin(item, runId)
		local part = item.part
		local deadline = now() + SCAVENGE.perTargetBudget
		local lastErr = "no path"
		local legs = 0
		local orders = { 0, 1, -1, 2, -2 }
		local radii = { SCAVENGE.ringRadius, 4.0 }
		while runId == activeRun and uiStillValid() and now() < deadline do
			if not ensureActive(runId) then
				return false, "cancelled"
			end
			local _, root = getCharacterParts()
			if not root then
				return false, "character lost"
			end
			if flatDistance(root.Position, part.Position) <= SCAVENGE.approachRadius then
				return true, "in range"
			end
			if legs >= SCAVENGE.maxLegsPerTarget then
				return false, lastErr
			end
			legs += 1
			local base = Vector2.new(part.Position.X, part.Position.Z)
			local root2 = Vector2.new(root.Position.X, root.Position.Z)
			local dir = root2 - base
			if dir.Magnitude < 0.05 then
				dir = Vector2.new(1, 0)
			end
			dir = dir.Unit
			local path, pathErr = nil, "no path"
			for _, sector in ipairs(orders) do
				local ang = sector * math.pi / 4
				local ca, sa = math.cos(ang), math.sin(ang)
				local vx = dir.X * ca - dir.Y * sa
				local vy = dir.X * sa + dir.Y * ca
				for _, radius in ipairs(radii) do
					local goal = Vector3.new(base.X + vx * radius, part.Position.Y, base.Y + vy * radius)
					local p, e = computePath(root.Position, goal, runId)
					if runId ~= activeRun or not uiStillValid() then
						return false, "cancelled"
					end
					if p then
						path = p
						break
					end
					pathErr = e
				end
				if path then
					break
				end
			end
			if not path then
				local p, e = computePath(root.Position, part.Position, runId)
				if p then
					path = p
				else
					pathErr = e or pathErr
				end
			end
			if not path then
				lastErr = tostring(pathErr or "no path")
				return false, lastErr
			end
			local ok, why = followPath(path, runId, "scavenge " .. tostring(part.Name))
			if runId ~= activeRun or not uiStillValid() then
				return false, "cancelled"
			end
			if not ok then
				lastErr = tostring(why)
				if why == "cancelled" or why == "character lost" then
					return false, lastErr
				end
				-- paused, timeout, stuck or blocked: ensureActive handles pause,
				-- then the loop recomputes from the new position.
			end
			local _, rootNow = getCharacterParts()
			if rootNow and flatDistance(rootNow.Position, part.Position) <= SCAVENGE.approachRadius then
				return true, "in range"
			end
		end
		if runId ~= activeRun or not uiStillValid() then
			return false, "cancelled"
		end
		return false, if lastErr ~= "no path" then lastErr else "target timeout"
	end

	local function waitForScavengePrompt(part, runId, timeout)
		local deadline = now() + (timeout or 2.5)
		repeat
			if runId ~= activeRun or not uiStillValid() then
				return nil
			end
			local p = part:FindFirstChild(SCAVENGE.promptName, true)
			if p and p:IsA("ProximityPrompt") then
				return p
			end
			if paused then
				if not ensureActive(runId) then
					return nil
				end
			end
			task.wait(0.1)
		until now() >= deadline
		return nil
	end

	-- The prompt is the normal path: holding it makes ScavengeUi's own
	-- Triggered handler call Net.Call("ScavengeSearch", bin). We never call
	-- ScavengeSearch directly.
	local function searchBin(item, runId, slot)
		local part = item.part
		local _, root = getCharacterParts()
		if not root then
			return false, "character lost"
		end
		if flatDistance(root.Position, part.Position) > SCAVENGE.approachRadius + 0.6 then
			return false, "out of prompt range"
		end
		local prompt = waitForScavengePrompt(part, runId, 2.5)
		if not prompt then
			return false, "ScavengePrompt not created by ScavengeUi"
		end
		if not promptUsable(prompt, SCAVENGE.action, root) then
			task.wait(0.4)
			prompt = part:FindFirstChild(SCAVENGE.promptName, true)
			_, root = getCharacterParts()
			if not root or not promptUsable(prompt, SCAVENGE.action, root) then
				return false, "ScavengePrompt not usable"
			end
		end
		state = "interacting"
		runDetail = string.format("Scavenge: holding Search on %s (%d/%d)...", tostring(part.Name), slot, SCAVENGE.capacity)
		scavenge.status = runDetail
		updateUi()
		local ok, detail = activatePrompt(prompt, SCAVENGE.action, runId)
		if not ok then
			return false, tostring(detail)
		end
		return true, "ok"
	end

	local function runScavengeLoop(runId, repeatLoop)
		local lastErr = nil
		local totalTagged = 0
		while runId == activeRun and uiStillValid() do
			if not ensureActive(runId) then
				break
			end
			local _, root0 = getCharacterParts()
			if not root0 then
				finishWithError(runId, "NO_CHARACTER", "HumanoidRootPart is unavailable")
				break
			end
			local searched, failed = 0, 0
			while runId == activeRun and uiStillValid() and searched < SCAVENGE.capacity do
				if not ensureActive(runId) then
					break
				end
				local _, root = getCharacterParts()
				if not root then
					break
				end
				local bins, taggedCount = collectBins(root)
				totalTagged = taggedCount
				if #bins == 0 then
					break
				end
				local item = bins[1]
				local part = item.part
				if not (part and part.Parent) then
					scavenge.coolUntil[part] = nil
					break
				end
				state = "navigating"
				runDetail = string.format("Scavenge: walking to %s (%.0f m) - %d/%d.", tostring(part.Name), item.dist, searched, SCAVENGE.capacity)
				scavenge.status = runDetail
				updateUi()
				local arrived, walkErr = walkToBin(item, runId)
				if runId ~= activeRun or not uiStillValid() then
					break
				end
				if not arrived then
					if walkErr ~= "paused" and walkErr ~= "cancelled" then
						scavenge.coolUntil[part] = now() + SCAVENGE.failCooldown
						failed += 1
						lastErr = tostring(walkErr)
						state = "waiting"
						runDetail = "Scavenge: could not reach " .. tostring(part.Name) .. " (" .. tostring(walkErr) .. "); skipping for " .. tostring(SCAVENGE.failCooldown) .. "s."
						scavenge.status = runDetail
						updateUi()
						task.wait(0.25)
					end
				else
					local ok, searchErr = searchBin(item, runId, searched + 1)
					if runId ~= activeRun or not uiStillValid() then
						break
					end
					if ok then
						searched += 1
						sessionStats.scavengeSearches = (sessionStats.scavengeSearches or 0) + 1
						scavenge.coolUntil[part] = now() + SCAVENGE.cooldown
						state = "waiting"
						runDetail = string.format("Scavenge: searched %s - %d/%d. Next bin in %.1fs.", tostring(part.Name), searched, SCAVENGE.capacity, SCAVENGE.searchGap)
						scavenge.status = runDetail
						updateUi()
						task.wait(SCAVENGE.searchGap)
					elseif searchErr ~= "cancelled" and searchErr ~= "paused" then
						scavenge.coolUntil[part] = now() + SCAVENGE.failCooldown
						failed += 1
						lastErr = tostring(searchErr)
						state = "waiting"
						runDetail = "Scavenge: " .. tostring(part.Name) .. " failed (" .. tostring(searchErr) .. "); skipping for " .. tostring(SCAVENGE.failCooldown) .. "s."
						scavenge.status = runDetail
						updateUi()
						task.wait(0.3)
					end
				end
			end
			if runId ~= activeRun or not uiStillValid() then
				break
			end
			if repeatLoop then
				if totalTagged == 0 then
					finishWithError(runId, "NO_SCAVENGE_TARGETS", "No TrashSearch parts are tagged in this server")
					break
				end
				local t = now()
				local nextAt = nil
				for _, cool in pairs(scavenge.coolUntil) do
					if type(cool) == "number" and cool > t and (nextAt == nil or cool < nextAt) then
						nextAt = cool
					end
				end
				local waitSeconds = if nextAt then math.max(2, nextAt - t) else 5
				state = "waiting"
				runDetail = string.format("Scavenge pass: %d searched, %d failed. Next bin ready in %ds; auto-loop is ON.", searched, failed, math.ceil(waitSeconds))
				scavenge.status = runDetail
				updateUi()
				local deadline = now() + waitSeconds
				while runId == activeRun and uiStillValid() and now() < deadline do
					if not ensureActive(runId) then
						break
					end
					task.wait(1)
				end
			else
				if searched > 0 then
					state = "idle"
					runDetail = string.format("Scavenge pass complete - %d bin(s) searched, %d failed.", searched, failed)
					scavenge.status = runDetail
					updateUi()
				elseif failed > 0 then
					finishWithError(runId, "SCAVENGE_FAILED", tostring(lastErr or "no TrashSearch bin could be reached or searched"))
				elseif totalTagged == 0 then
					finishWithError(runId, "NO_SCAVENGE_TARGETS", "No TrashSearch parts are tagged in this server")
				else
					finishWithError(runId, "NO_SCAVENGE_TARGETS", "No eligible TrashSearch bins (all cooling down)")
				end
				break
			end
		end
	end

	local function runScavengeWorker(runId, repeatLoop)
		local ok, err = xpcall(function()
			runScavengeLoop(runId, repeatLoop)
		end, function(message)
			return tostring(message)
		end)
		if not ok and runId == activeRun then
			state = "error"
			lastError = "SCAVENGE_WORKER_ERROR - " .. tostring(err)
			stopMovement()
			scavenge.status = lastError
			pcall(mlog, "SCAVENGE_WORKER_ERROR " .. tostring(err))
		end
		if runId == activeRun then
			scavenge.active = false
			scavenge.loop = false
			syncScavengeToggle()
			pcall(updateUi)
		end
	end

	local function startScavenge(repeatLoop)
		local mode = repeatLoop == true
		if os.clock() - guardBootClock < 2.0 then
			mlog("CLICK_GUARD scavenge age=" .. string.format("%.2f", os.clock() - guardBootClock))
			return false
		end
		if paused then
			return false
		end
		if state == "navigating" or state == "interacting" or state == "waiting" or state == "returning" or state == "paused" then
			return false
		end
		if scavenge.active then
			return false
		end
		if not guardPreflight("worker") then
			return false
		end
		local humanoid, root = getCharacterParts()
		if not humanoid or not root then
			state = "error"
			lastError = "NO_CHARACTER - HumanoidRootPart is unavailable"
			updateUi()
			return false
		end
		paused = false
		pausedFrom = nil
		lastError = "none"
		activeRun += 1
		local runId = activeRun
		scavenge.loop = mode
		scavenge.active = true
		scavenge.passes = 0
		state = "navigating"
		runDetail = if mode then "Starting Auto-Scavenge loop (TrashSearch bins)." else "Starting one Scavenge pass (TrashSearch bins)."
		scavenge.status = runDetail
		syncScavengeToggle()
		updateUi()
		task.spawn(runScavengeWorker, runId, mode)
		return true
	end

	-- ---------------- Server rejoin / hop (opt-in, default OFF) ----------------
	local function canRejoin()
		return state == "idle" or state == "error"
	end

	local function teleportNow(mode)
		if game.PlaceId == 0 then
			hop.busy = false
			hop.failUntil = now() + 120
			hop.status = "teleport failed - PlaceId unavailable"
			return
		end
		local ok, err
		local job = tostring(game.JobId or "")
		if mode == "same" and job ~= "" and type(TeleportService.TeleportToPlaceInstance) == "function" then
			ok, err = pcall(function()
				TeleportService:TeleportToPlaceInstance(game.PlaceId, job, LocalPlayer)
			end)
		else
			ok, err = pcall(function()
				TeleportService:Teleport(game.PlaceId, LocalPlayer)
			end)
		end
		if not ok then
			hop.busy = false
			hop.failUntil = now() + 120
			hop.status = "teleport failed: " .. string.sub(tostring(err), 1, 70)
			mlog("GAP_REJOIN_FAIL mode=" .. tostring(mode) .. " err=" .. tostring(err))
		end
	end

	local function requestRejoin(mode, reason)
		if hop.busy then
			return false
		end
		if not canRejoin() then
			hop.status = "blocked - stop the active worker first"
			return false
		end
		if now() < (hop.failUntil or 0) then
			hop.status = "backing off after a failed teleport - try again shortly"
			return false
		end
		if now() - hop.lastHop < 45 then
			hop.status = "cooldown - wait a few seconds between rejoins"
			return false
		end
		hop.busy = true
		hop.armedAt = 0
		hop.armedMode = nil
		hop.lastHop = now()
		hop.status = string.format("rejoining (%s, %s)...", tostring(reason or "manual"), tostring(mode or "hop"))
		mlog("GAP_REJOIN mode=" .. tostring(mode) .. " reason=" .. tostring(reason) .. " place=" .. tostring(game.PlaceId) .. " job=" .. tostring(game.JobId))
		pcall(controller.stop, { keepSession = true, reason = "rejoin" })
		pcall(sprintRelease, "rejoin")
		stopMovement()
		task.spawn(function()
			task.wait(0.5)
			if not canRejoin() then
				hop.busy = false
				hop.status = "aborted - a worker became active"
				return
			end
			teleportNow(mode)
			task.delay(12, function()
				if hop.busy then
					hop.busy = false
					hop.failUntil = now() + 120
					hop.status = "teleport did not complete - try again shortly"
				end
			end)
		end)
		return true
	end

	local function armRejoin(mode)
		local t = now()
		if hop.armedAt > 0 and hop.armedMode == mode and t - hop.armedAt <= 12 then
			return requestRejoin(mode, "manual")
		end
		if not canRejoin() then
			hop.status = "blocked - stop the active worker before rejoin"
			return false
		end
		hop.armedAt = t
		hop.armedMode = mode
		hop.status = "ARMED (" .. tostring(mode) .. ") - click the same rejoin button again within 12s."
		mlog("GAP_REJOIN_ARM mode=" .. tostring(mode))
		return true
	end

	local function setHopEnabled(on)
		hop.enabled = on == true
		hop.idleSince = nil
		if hop.enabled then
			hop.status = string.format("auto-hop ON - after %d min idle; needs AutoExec or re-execute after teleport", math.clamp(tonumber(hop.idleMinutes) or 60, 5, 240))
		elseif not hop.busy then
			hop.status = "off - manual rejoin uses a 2-click confirm; auto-hop is OFF"
		end
	end

	local function hopTick()
		local t = now()
		if hop.armedAt > 0 and t - hop.armedAt > 12 then
			hop.armedAt = 0
			hop.armedMode = nil
			if not hop.busy and not hop.enabled then
				hop.status = "rejoin confirmation expired - click twice again"
			end
		end
		if not hop.enabled then
			hop.idleSince = nil
			return
		end
		if hop.busy or not canRejoin() then
			hop.idleSince = nil
			return
		end
		if hop.idleSince == nil then
			hop.idleSince = t
			return
		end
		local need = math.clamp(tonumber(hop.idleMinutes) or 60, 5, 240) * 60
		if t - hop.idleSince >= need then
			-- One automatic attempt per opt-in: never re-hop in a loop after a
			-- failed/throttled teleport. The user must re-enable the toggle.
			hop.enabled = false
			hop.idleSince = nil
			local w = MiorUI and MiorUI.Widgets
			if w and w.hopToggle then
				pcall(function()
					w.hopToggle:Set(false)
				end)
			end
			requestRejoin("hop", "auto idle " .. tostring(math.floor(need / 60)) .. "m")
		end
	end

	task.spawn(function()
		while uiAlive do
			task.wait(5)
			pcall(hopTick)
		end
	end)

	local function cleanup()
		scavenge.active = false
		scavenge.loop = false
		hop.enabled = false
		hop.busy = false
		hop.armedAt = 0
		hop.armedMode = nil
		hop.status = "off - manual rejoin uses a 2-click confirm; auto-hop is OFF"
	end

	return {
		scavenge = scavenge,
		hop = hop,
		startScavenge = startScavenge,
		stopScavenge = stopScavenge,
		armRejoin = armRejoin,
		setHopEnabled = setHopEnabled,
		cleanup = cleanup,
	}
end)()

-- =========================================================== anti-idle rejoin (idlefix, task-44)
-- Roblox drops a client after ~20 min without input (Error 278), even while a
-- worker is active. This module saves the active resumable worker to a per-user
-- session file and rejoins the SAME server before that deadline (default 14 min).
-- The boot task below resumes the saved worker after guard readiness + preflight.
-- Wrapped in one function frame: exactly one new top-level local (rejoin).
local rejoin = (function()
	local TeleportService = game:GetService("TeleportService")
	local HttpService = game:GetService("HttpService")
	local g = __ENV
	pcall(function()
		if type(getgenv) == "function" then
			local env = getgenv()
			if type(env) == "table" then g = env end
		end
	end)
	local function truthy(v)
		if v == true or v == 1 then return true end
		if type(v) == "string" then
			local s = v:lower()
			return s == "true" or s == "1" or s == "yes" or s == "on"
		end
		return false
	end
	local function envNum(key)
		local n = tonumber(g[key])
		if n == nil or n ~= n then return nil end
		return n
	end
	-- User request: no auto-restart/rejoin of the game; anti-AFK starts at load.
	local envNoRejoin = truthy(g.MIOR_NO_REJOIN) or truthy(g.MIOR_REJOIN_DISABLE)
	local resumeDisabled = true
	local intervalSec = 840
	local envMin = envNum("MIOR_REJOIN_MINUTES")
	local envSec = envNum("MIOR_REJOIN_SECONDS")
	if envSec ~= nil then
		intervalSec = math.clamp(math.floor(envSec + 0.5), 60, 1140)
	elseif envMin ~= nil then
		intervalSec = math.clamp(math.floor(envMin * 60 + 0.5), 60, 1140)
	end
	local ttlSec = 1800
	local envTtl = envNum("MIOR_REJOIN_TTL_SECONDS")
	if envTtl ~= nil then ttlSec = math.clamp(math.floor(envTtl + 0.5), 120, 86400) end
	local path = "mior_rejoin_session_" .. tostring(MULTI.uid) .. ".json"

	local r = {
		path = path,
		enabled = false,
		envDisabled = false,
		resumeDisabled = resumeDisabled,
		intervalSec = intervalSec,
		ttlSec = ttlSec,
		workerSince = nil,
		pendingResume = false,
		busy = false,
		disconnected = false,
		failures = 0,
		backoffUntil = 0,
		lastNote = "idle",
		resumed = false,
		saved = nil,
	}

	-- Only the overnight-resumable features are saved. Other workers (ATM, bank,
	-- kick doors, single runs, soil/cocoa) are deliberately not auto-rejoined.
	function r.featureOf()
		local a = afkResume.active
		if not a then return nil end
		if a.kind == "cook" and a.arg == "golden" then return "golden" end
		-- Auto Potatoes (Full Setup) remembers cook:full. Without this mapping the
		-- flagship setup worker was never scheduled/saved/resumed by anti-idle rejoin.
		if a.kind == "cook" and a.arg == "full" then return "autoPotatoesFull" end
		if a.kind == "farm" and a.arg == "potato" then return "autoPotatoes" end
		if a.kind == "delivery" and a.arg == false then return "autoBox" end
		return nil
	end

	local function activeState()
		if state == "navigating" or state == "interacting" or state == "waiting" or state == "returning" then
			return true
		end
		-- error + remembered worker: the AFK supervisor is retrying it; the
		-- Roblox idle clock is still running, so keep the rejoin timer armed.
		return state == "error" and afkResume.active ~= nil and not paused
	end

	function r.captureSession(reason)
		local feature = r.featureOf()
		if not feature then return nil end
		local desired = math.clamp(math.floor(tonumber(goldenApi.cfg.desired) or 12), 1, 999)
		local produced = math.clamp(math.floor(tonumber(goldenApi.cfg.produced) or 0), 0, 999)
		if feature == "golden" and produced >= desired then return nil end
		return {
			version = 1,
			active = true,
			feature = feature,
			desiredGolden = desired,
			produced = produced,
			savedAt = os.time(),
			placeId = game.PlaceId,
			jobId = tostring(game.JobId or ""),
			uid = tostring(MULTI.uid),
			workerMode = tostring(workerMode or ""),
			reason = tostring(reason or "idle"),
		}
	end

	function r.save(reason)
		local sess = r.captureSession(reason)
		if not sess then return false, "no_resumable_worker" end
		if type(writefile) ~= "function" then return false, "writefile_unavailable" end
		local okEnc, txt = pcall(function() return HttpService:JSONEncode(sess) end)
		if not okEnc then return false, "encode:" .. tostring(txt) end
		local okW, errW = pcall(writefile, r.path, txt)
		if not okW then
			mlog("REJOIN_SAVE_FAIL feature=" .. tostring(sess.feature) .. " path=" .. r.path .. " err=" .. tostring(errW))
			return false, tostring(errW)
		end
		r.saved = sess
		r.pendingResume = true
		r.lastNote = "saved:" .. tostring(sess.feature)
		mlog(string.format(
			"REJOIN_SAVE feature=%s desiredGolden=%d produced=%d path=%s reason=%s place=%s job=%s",
			tostring(sess.feature), sess.desiredGolden, sess.produced, r.path,
			tostring(reason or "idle"), tostring(sess.placeId), tostring(sess.jobId)
		))
		return true, sess
	end

	function r.clear(reason)
		local had = r.pendingResume or r.saved ~= nil
		r.pendingResume = false
		r.saved = nil
		r.failures = 0
		r.backoffUntil = 0
		r.busy = false
		r.workerSince = nil
		local removed = false
		if type(delfile) == "function" and type(isfile) == "function" then
			local okHas, has = pcall(isfile, r.path)
			if okHas and has then
				local okDel = pcall(delfile, r.path)
				local okStill, still = pcall(isfile, r.path)
				removed = okDel and okStill and not still
			elseif okHas and not has then
				-- nothing on disk to remove
				removed = true
			end
		end
		if not removed and type(writefile) == "function" then
			pcall(writefile, r.path, HttpService:JSONEncode({
				version = 1, active = false, clearedAt = os.time(),
				uid = tostring(MULTI.uid), reason = tostring(reason or "manual_stop"),
			}))
		end
		mlog("REJOIN_CLEAR reason=" .. tostring(reason or "manual_stop") .. " had=" .. tostring(had) .. " path=" .. r.path)
	end

	-- Returns data, "ok" or nil, reason. Never throws for the boot caller.
	function r.readSaved()
		if type(isfile) ~= "function" or type(readfile) ~= "function" then return nil, "no_file_api" end
		local okF, has = pcall(isfile, r.path)
		if not okF or not has then return nil, "no_file" end
		local okR, txt = pcall(readfile, r.path)
		if not okR or type(txt) ~= "string" or txt == "" then return nil, "read_failed" end
		local okD, data = pcall(function() return HttpService:JSONDecode(txt) end)
		if not okD or type(data) ~= "table" then return nil, "decode_failed" end
		if data.active ~= true then return nil, "inactive" end
		if tostring(data.uid or MULTI.uid) ~= tostring(MULTI.uid) then return nil, "uid_mismatch" end
		local place = tonumber(data.placeId) or 0
		if place ~= 0 and game.PlaceId ~= 0 and place ~= game.PlaceId then return nil, "place_mismatch" end
		local savedAt = tonumber(data.savedAt) or 0
		local age = os.time() - savedAt
		if age < -120 then age = 0 end
		if age > r.ttlSec then return nil, "stale_" .. tostring(age) .. "s_gt_" .. tostring(r.ttlSec) .. "s" end
		local feature = tostring(data.feature or "")
		if feature ~= "golden" and feature ~= "autoPotatoes" and feature ~= "autoPotatoesFull" and feature ~= "autoBox" then
			return nil, "unsupported_feature:" .. feature
		end
		data.feature = feature
		data.desiredGolden = math.clamp(math.floor(tonumber(data.desiredGolden) or 12), 1, 999)
		data.produced = math.clamp(math.floor(tonumber(data.produced) or 0), 0, 999)
		if feature == "golden" and data.produced >= data.desiredGolden then return nil, "already_complete" end
		r.saved = data
		return data, "ok"
	end

	local function callTeleport(fn)
		local ok, res = pcall(fn)
		if not ok then return false, tostring(res) end
		if typeof(res) == "EnumItem" and res.Name ~= "Success" and res.Name ~= "InProgress" then
			return false, "teleport_result=" .. tostring(res.Name)
		end
		return true, (typeof(res) == "EnumItem" and res.Name) or tostring(res)
	end

	function r.teleportSame()
		if game.PlaceId == 0 then return false, "place_id_unavailable" end
		local job = tostring(game.JobId or "")
		if job ~= "" and type(TeleportService.TeleportToPlaceInstance) == "function" then
			return callTeleport(function()
				return TeleportService:TeleportToPlaceInstance(game.PlaceId, job, LocalPlayer)
			end)
		end
		-- No JobId / API: fall back to Teleport(placeId) (new server) rather than
		-- letting the 20-min idle timeout kill the session; the saved session file
		-- is local, so AutoExec still resumes after a different-server teleport.
		if type(TeleportService.Teleport) == "function" then
			local ok, why = callTeleport(function()
				return TeleportService:Teleport(game.PlaceId, LocalPlayer)
			end)
			return ok, if ok then "fallback_new_server" else why
		end
		return false, "teleport_api_unavailable"
	end

	function r.fail(reason)
		r.failures += 1
		local waitSec = math.min(60, 15 * r.failures)
		r.backoffUntil = os.clock() + waitSec
		r.busy = false
		r.lastNote = "backoff:" .. tostring(reason)
		local feat = (r.saved and r.saved.feature) or r.featureOf() or "?"
		mlog(string.format("REJOIN_FAIL feature=%s reason=%s failures=%d backoff=%ds", tostring(feat), tostring(reason), r.failures, waitSec))
		mlog(string.format("REJOIN_SCHEDULE retry=%d feature=%s wait=%ds next=in %.0fs", r.failures, tostring(feat), waitSec, waitSec))
	end

	function r.attempt()
		if r.disconnected or not r.enabled or r.busy then return end
		local wasPending = r.pendingResume
		if not r.pendingResume then
			local okS, whyS = r.save("idle")
			if not okS then
				if whyS == "no_resumable_worker" then
					-- e.g. Golden target reached exactly at the deadline: nothing to save.
					r.workerSince = nil
					r.failures = 0
					r.backoffUntil = 0
					return
				end
				r.fail("save:" .. tostring(whyS))
				return
			end
		end
		r.busy = true
		local feat = (r.saved and r.saved.feature) or r.featureOf() or "?"
		r.lastNote = "rejoining:" .. tostring(feat)
		mlog(string.format("REJOIN_ATTEMPT feature=%s failures=%d interval=%ds retry=%s", tostring(feat), r.failures, r.intervalSec, tostring(wasPending)))
		-- Stop the worker WITHOUT clearing the saved session (manual Stop later
		-- still clears it). activeRun bump stops runLoop, afkResume cleared stops
		-- the AFK retry supervisor from restarting it while we teleport.
		pcall(function() controller.stop({ keepSession = true, reason = "rejoin" }) end)
		pcall(function() sprintApi.release("rejoin") end)
		stopMovement()
		task.spawn(function()
			task.wait(0.5)
			if r.disconnected or not r.enabled then
				r.busy = false
				return
			end
			local okT, whyT = r.teleportSame()
			if not okT then
				r.fail("teleport:" .. tostring(whyT))
				return
			end
			mlog(string.format("REJOIN_TELEPORT mode=same result=%s path=%s feature=%s", tostring(whyT), r.path, tostring(feat)))
			task.delay(12, function()
				if r.busy and not r.disconnected then
					r.fail("teleport_timeout")
				end
			end)
		end)
	end

	function r.tick()
		local now = os.clock()
		if r.disconnected or rawget(__ENV, "__m_disconnected") == true then return end
		if not r.enabled or r.envDisabled then return end
		if not r.pendingResume then
			local feature = r.featureOf()
			local active = feature ~= nil and not paused and activeState()
			if not active then
				if r.workerSince ~= nil then
					r.workerSince = nil
					r.failures = 0
					r.backoffUntil = 0
					r.lastNote = "idle"
				end
				return
			end
			if r.workerSince == nil then
				r.workerSince = now
				r.failures = 0
				r.backoffUntil = 0
				r.lastNote = "scheduled:" .. tostring(feature)
				mlog(string.format("REJOIN_SCHEDULE feature=%s interval=%ds first=in %.0fs path=%s", tostring(feature), r.intervalSec, r.intervalSec, r.path))
				return
			end
			if now < r.backoffUntil then return end
			if now - r.workerSince < r.intervalSec then return end
		else
			if now < r.backoffUntil then return end
		end
		if r.busy then return end
		r.attempt()
	end

	function r.statusText()
		local feat = r.featureOf() or (r.saved and r.saved.feature) or "none"
		if r.envDisabled then
			return "OFF — MIOR_NO_REJOIN / MIOR_REJOIN_DISABLE kill switch set"
		end
		if not r.enabled then
			return string.format("OFF — pre-20min auto-rejoin disabled (worker=%s)", tostring(feat))
		end
		if r.pendingResume then
			return string.format("REJOIN pending (%s) failures=%d backoff=%.0fs", tostring(feat), r.failures, math.max(0, r.backoffUntil - os.clock()))
		end
		if r.workerSince then
			local left = math.max(0, r.intervalSec - (os.clock() - r.workerSince))
			return string.format("ARMED (%s) — same-server rejoin in %ds", tostring(feat), math.ceil(left))
		end
		return string.format("armed — fires %ds after a worker becomes active", r.intervalSec)
	end

	function r.setEnabled(on)
		if r.envDisabled and on == true then
			mlog("REJOIN_CONFIG refused - env kill switch active")
			return false
		end
		r.enabled = on == true
		if r.enabled then
			r.lastNote = "enabled"
		else
			r.lastNote = "disabled"
			r.backoffUntil = 0
			r.workerSince = nil
		end
		mlog(string.format("REJOIN_CONFIG enabled=%s interval=%ds", tostring(r.enabled), r.intervalSec))
		return true
	end

	function r.setInterval(sec)
		local n = tonumber(sec) or r.intervalSec
		r.intervalSec = math.clamp(math.floor(n + 0.5), 60, 1140)
		mlog(string.format("REJOIN_CONFIG enabled=%s interval=%ds", tostring(r.enabled), r.intervalSec))
		return r.intervalSec
	end

	-- Called by the boot autostart task AFTER guard readiness + guardPreflight.
	-- Walks back into the claimed garage when the teleport spawns outside it,
	-- then starts the saved controller and restores Golden's produced count.
	function r.bootResume(saved)
		local feature = saved.feature
		local hum, root = getCharacterParts()
		if not hum or not root then return false, "no_character" end
		if feature == "golden" or feature == "autoPotatoes" or feature == "autoPotatoesFull" then
			local owned = getOwnedGarage(root)
			activeRun += 1
			local rid = activeRun
			paused = false
			pausedFrom = nil
			state = "returning"
			if not owned then
				runDetail = "REJOIN_RESUME: no owned garage; claiming nearest unclaimed garage."
				updateUi()
				mlog("REJOIN_RESUME_CLAIM feature=" .. tostring(feature))
				local claimed, claimErr = CONFIG._garage.garageClaimNearest(rid)
				if not claimed then
					state = "error"
					lastError = "REJOIN_RESUME_CLAIM_FAILED - " .. tostring(claimErr)
					stopMovement()
					updateUi()
					return false, "claim:" .. tostring(claimErr)
				end
				owned = claimed
				_, root = getCharacterParts()
			end
			if not root then return false, "no_character" end
			runDetail = "REJOIN_RESUME: ensuring inside claimed garage after rejoin."
			updateUi()
			mlog(string.format("REJOIN_RESUME_WALK feature=%s owned=%s", feature, tostring(owned and owned:GetFullName())))
			local okW, whyW = CONFIG._garage.garageEnsureInside(owned, rid)
			if not okW then
				state = "error"
				lastError = "REJOIN_RESUME_WALK_FAILED - " .. tostring(whyW)
				stopMovement()
				updateUi()
				return false, "walk:" .. tostring(whyW)
			end
			_, root = getCharacterParts()
			if not root or not owned or not isInsideGarage(root, owned) then
				state = "error"
				lastError = "REJOIN_RESUME_WALK_FAILED - not inside claimed garage"
				stopMovement()
				updateUi()
				return false, "not_inside_garage"
			end
			mlog("REJOIN_RESUME_WALK_OK feature=" .. feature)
			homeAnchor = root.Position
		end
		paused = false
		pausedFrom = nil
		state = "idle"
		lastError = "none"
		local beforeRun = activeRun
		if feature == "golden" then
			goldenApi.cfg.desired = saved.desiredGolden
			controller.startGoldenFries()
		elseif feature == "autoPotatoes" then
			controller.autoPotatoes()
		elseif feature == "autoPotatoesFull" then
			controller.fullSetup()
		elseif feature == "autoBox" then
			controller.autoBoxes()
		else
			return false, "unsupported_feature:" .. tostring(feature)
		end
		if activeRun == beforeRun or state == "error" or state == "idle" then
			return false, "start_refused:" .. tostring(lastError)
		end
		if feature == "golden" then
			-- startGoldenFries() reset produced because we started from idle; put
			-- the saved count back so targetReached() continues from where we were.
			goldenApi.cfg.produced = math.clamp(saved.produced, 0, math.max(0, saved.desiredGolden - 1))
			goldenApi.cfg.enabled = true
			goldenApi.cfg.phase = "running"
			local w = MiorUI and MiorUI.Widgets
			if w and w.goldenToggle then pcall(function() w.goldenToggle:Set(true) end) end
		end
		r.clear("resumed")
		r.resumed = true
		r.workerSince = os.clock()
		r.failures = 0
		r.backoffUntil = 0
		r.lastNote = "resumed:" .. feature
		mlog(string.format("REJOIN_RESUME feature=%s desiredGolden=%d produced=%d path=%s", feature, saved.desiredGolden, saved.produced, r.path))
		mlog(string.format("REJOIN_SCHEDULE feature=%s interval=%ds first=in %.0fs resumed=true", feature, r.intervalSec, r.intervalSec))
		pcall(updateUi)
		return true, "ok"
	end

	-- Registered for the early LocalPlayer ancestry / PlayerRemoving hooks.
	function r.onDisconnect(source)
		if r.disconnected then return end
		r.disconnected = true
		local wasBusy = r.busy
		local wasPending = r.pendingResume
		local feature = r.featureOf()
		local savedOk = false
		-- A real disconnect with a live worker: save it so AutoExec can resume
		-- on the next boot. During our own teleport (busy) the file is already
		-- saved; never double-save or overwrite.
		if not wasBusy and not wasPending and feature ~= nil then
			savedOk = r.save("disconnect")
		end
		mlog(string.format(
			"DISCONNECTED_STOP source=%s feature=%s state=%s rejoin_busy=%s saved=%s pending=%s",
			tostring(source), tostring(feature or "none"), tostring(state), tostring(wasBusy), tostring(savedOk), tostring(r.pendingResume)
		))
		r.busy = false
		r.workerSince = nil
		pcall(function() controller.stop({ keepSession = true, reason = "disconnect" }) end)
		pcall(stopMovement)
	end

	-- Fresh script instance: drop a stale disconnect marker from a previous exec.
	rawset(__ENV, "__m_disconnected", nil)
	rawset(__ENV, "__m_on_disconnect", r.onDisconnect)
	rawset(__ENV, "__m_rejoin", r)
	return r
end)()

task.spawn(function()
	while uiStillValid() do
		task.wait(1)
		if not uiStillValid() then break end
		pcall(rejoin.tick)
	end
end)

-- ui wiring
-- v7 minimal UI: Fries first, then Home / Auto Box / Combat / Visuals / Config.
-- The long-running guard/worker code above is retained; only working controls are shown.
do
local function buildUiWiring()
	local PAL = MiorUI.PAL
	local W = MiorUI.Widgets
	local D = MiorUI.Dash
	if type(D) ~= "table" then D = {}; MiorUI.Dash = D end

	local function isBusy()
		return paused or state == "navigating" or state == "interacting" or state == "waiting" or state == "returning" or state == "paused"
	end

	local function guardedStart(fn)
		if isBusy() then
			runDetail = "Stop the current task first."
			updateUi()
		else
			fn()
		end
	end
	MiorUI.SetHeaderHooks(
		function()
			if paused then controller.resume() else controller.pause() end
		end,
		function() controller.stop() end,
		function()
			controller.stop()
			pcall(combatApi.cleanup)
			pcall(extrasApi.cleanup)
			pcall(extrasApi.gap.cleanup)
			espApi.clearAll()
			pcall(neoEsp.clearAll)
		end
	)

	local dashBusy = false
	local function refreshDashboard()
		if dashBusy or not uiStillValid() then return end
		dashBusy = true
		local ok, res = pcall(function()
			local out = {}
			local cOk, cash = pcall(goldenApi.readCash)
			if cOk and type(cash) == "number" then out.cash = cash end
			local wOk, wallet = pcall(function() return extrasApi.readWallet() end)
			if wOk and type(wallet) == "table" then
				for k, v in pairs(wallet) do out[k] = v end
			else
				out.error = tostring(wallet)
			end
			local total, known = 0, false
			for _, key in ipairs({ "cash", "bank", "crypto", "holdings" }) do
				if type(out[key]) == "number" then
					total += out[key]
					known = true
				end
			end
			out.total = if known then total else nil
			out.updatedAt = os.time()
			D.cash = out.cash
			D.bank = out.bank
			D.room = out.room
			D.crypto = out.crypto
			D.holdings = out.holdings
			D.holdCount = out.holdCount
			D.total = out.total
			D.updatedAt = out.updatedAt
			D.bankOk, D.bankErr = out.bankOk, out.bankErr
			D.cryptoOk, D.cryptoErr = out.cryptoOk, out.cryptoErr
			D.portfolioOk, D.portfolioErr = out.portfolioOk, out.portfolioErr
			D.error = out.error
			return true
		end)
		dashBusy = false
		if not ok then D.error = tostring(res) end
		updateUi()
	end
	MiorUI.RefreshDashboard = refreshDashboard

	local aliasEnabled = false
	local function applyAlias(on)
		aliasEnabled = on == true
		local hum = nil
		if LocalPlayer.Character then hum = LocalPlayer.Character:FindFirstChildOfClass("Humanoid") end
		if hum then pcall(function() hum.DisplayName = if aliasEnabled then "z" else LocalPlayer.Name end) end
	end
	MiorUI.ApplyAlias = applyAlias
	local track = rawget(__ENV, "__m_track")
	if type(track) == "function" then
		track(LocalPlayer.CharacterAdded:Connect(function()
			task.wait(0.1)
			applyAlias(aliasEnabled)
		end))
	end
	-- ============================================================ TABS
	-- ============================================================ NEO ESP + GOLDEN SELL HELPERS
	-- UniversalSkeleton library inlined (no runtime HTTP fetch; avoids an extra network signal).
	local NEO_SKELETON_SRC = [==[
local WAIT = task.wait
local TBINSERT = table.insert
local TBFIND = table.find
local TBREMOVE = table.remove
local V2 = Vector2.new
local ROUND = math.round

local RS = game:GetService("RunService")
local Camera = workspace.CurrentCamera
local To2D = Camera.WorldToViewportPoint
local LocalPlayer = game.Players.LocalPlayer

-- Only thing for now is Skeleton
local Library = {};
Library.__index = Library;

-- Functions
function Library:NewLine(info)
	local l = Drawing.new("Line")
	l.Visible = info.Visible or true;
	l.Color = info.Color or Color3.fromRGB(0,255,0);
	l.Transparency = info.Transparency or 1;
	l.Thickness = info.Thickness or 1;
	return l
end

function Library:Smoothen(v)
	return V2(ROUND(v.X), ROUND(v.Y))
end

-- Skeleton Object
local Skeleton = {
	Removed = false;
	Player = nil;
	Visible = false;
	Lines = {};
	Color = Color3.fromRGB(0,255,0);
	Alpha = 1;
	Thickness = 1;
	DoSubsteps = true;
}
Skeleton.__index = Skeleton;

function Skeleton:UpdateStructure()
	if not self.Player.Character then return end

	self:RemoveLines();

	for _, part in next, self.Player.Character:GetChildren() do		
		if not part:IsA("BasePart") then
			continue;
		end

		for _, link in next, part:GetChildren() do			
			if not link:IsA("Motor6D") then
				continue;
			end
			
			TBINSERT(
				self.Lines,
				{
					Library:NewLine({
						Visible = self.Visible;
						Color = self.Color;
						Transparency = self.Alpha;
						Thickness = self.Thickness;
					}),
					Library:NewLine({
						Visible = self.Visible;
						Color = self.Color;
						Transparency = self.Alpha;
						Thickness = self.Thickness;
					}),
					part.Name,
					link.Name
				}
			);
		end
	end
end

function Skeleton:SetVisible(State)
	for _,l in pairs(self.Lines) do
		l[1].Visible = State;
		l[2].Visible = State;
	end
end

function Skeleton:SetColor(Color)
	self.Color = Color;
	for _,l in pairs(self.Lines) do
		l[1].Color = Color;
		l[2].Color = Color;
	end
end

function Skeleton:SetAlpha(Alpha)
	self.Alpha = Alpha;
	for _,l in pairs(self.Lines) do
		l[1].Transparency = Alpha;
		l[2].Transparency = Alpha;
	end
end

function Skeleton:SetThickness(Thickness)
	self.Thickness = Thickness;
	for _,l in pairs(self.Lines) do
		l[1].Thickness = Thickness;
		l[2].Thickness = Thickness;
	end
end

function Skeleton:SetDoSubsteps(State)
	self.DoSubsteps = State;
end

-- Main Update Loop
function Skeleton:Update()
	if self.Removed then
		return;
	end

	local Character = self.Player.Character;
	if not Character then
		self:SetVisible(false);
		if not self.Player.Parent then
			self:Remove();
		end
		return;
	end

	local Humanoid = Character:FindFirstChildOfClass("Humanoid");
	if not Humanoid then
		self:SetVisible(false);
		return;
	end

	self:SetColor(self.Color);
	self:SetAlpha(self.Alpha);
	self:SetThickness(self.Thickness);

	local update = false;
	for _, l in pairs(self.Lines) do
		local part = Character:FindFirstChild(l[3])
		if not part then
			l[1].Visible = false;
			l[2].Visible = false;
			update = true;
			continue;
		end

		local link = part:FindFirstChild(l[4])
		if not (link and link.part0 and link.part1) then
			l[1].Visible = false;
			l[2].Visible = false;
			update = true;
			continue;
		end

		local part0 = link.Part0;
		local part1 = link.Part1;
		
		if self.DoSubsteps and link.C0 and link.C1 then
			local c0 = link.C0;
			local c1 = link.C1;

			-- Center of part0 to c0
			local part0p, v1 = To2D(Camera, part0.CFrame.p);
			local part0cp, v2 = To2D(Camera, (part0.CFrame * c0).p);
			
			if v1 and v2 then
				l[1].From = V2(part0p.x, part0p.y);
				l[1].To = V2(part0cp.x, part0cp.y);

				l[1].Visible = true;
			else 
				l[1].Visible = false;
			end
			
			-- Center of part1 to c1
			local part1p, v3 = To2D(Camera, part1.CFrame.p);
			local part1cp, v4 = To2D(Camera, (part1.CFrame * c1).p);
		
			if v3 and v4 then
				l[2].From = V2(part1p.x, part1p.y);
				l[2].To = V2(part1cp.x, part1cp.y);

				l[2].Visible = true;
			else 
				l[2].Visible = false;
			end
		else					
			local part0p, v1 = To2D(Camera, part0.CFrame.p);
			local part1p, v2 = To2D(Camera, part1.CFrame.p);
			
			if v1 and v2 then
				l[1].From = V2(part0p.x, part0p.y);
				l[1].To = V2(part1p.x, part1p.y);

				l[1].Visible = true;
			else 
				l[1].Visible = false;
			end
			
			l[2].Visible = false;
		end
	end
	
	if update or #self.Lines == 0 then
		self:UpdateStructure();
	end
end

function Skeleton:Toggle()
	self.Visible = not self.Visible;

	if self.Visible then 
		self:RemoveLines();
		self:UpdateStructure();
		
		local c;c = RS.Heartbeat:Connect(function()
			if not self.Visible then
				self:SetVisible(false);
				c:Disconnect();
				return;
			end

			self:Update();
		end)
	end
end

function Skeleton:RemoveLines()
	for _,l in pairs(self.Lines) do
		l[1]:Remove();
		l[2]:Remove();
	end
	self.Lines = {};
end

function Skeleton:Remove()
	self.Removed = true;
	self:RemoveLines();
end

-- Create Skeleton Function
function Library:NewSkeleton(Player, Visible, Color, Alpha, Thickness, DoSubsteps)
	if not Player then
		error("Missing Player argument (#1)")
	end
	
	local s = setmetatable({}, Skeleton);

	s.Player = Player;
	s.Bind = Player.UserId;
	
	if DoSubsteps ~= nil then
		s.DoSubsteps = DoSubsteps;
	end
	
	if Color then
		s:SetColor(Color)
	end
	
	if Alpha then
		s:SetAlpha(Alpha)
	end
	
	if Thickness then
		s:SetThickness(Thickness)
	end

	if Visible then
		s:Toggle();
	end

	return s;
end

-- LIBRARY FORMAT
if true then
	return Library;
end

-- TEST
if false then
	-- local Library = loadstring(game:HttpGet("https://raw.githubusercontent.com/Blissful4992/ESPs/main/UniversalSkeleton.lua"))()

	local Skeletons = {}
	for _, Player in next, game.Players:GetChildren() do
		if Player ~= LocalPlayer then
			table.insert(Skeletons, Library:NewSkeleton(Player, true));
		end
	end
	game.Players.PlayerAdded:Connect(function(Player)
		table.insert(Skeletons, Library:NewSkeleton(Player, true));
	end)

	while true do
		for _, skeleton in next, Skeletons do
			skeleton:SetColor(Color3.fromRGB(skeleton.Player.TeamColor == LocalPlayer.TeamColor and Color3.fromRGB(0, 255, 0) or Color3.fromRGB(255, 0, 0)));
			skeleton:SetThickness(4);
		end

		task.wait(1)
	end
end

]==]
	local neoEsp = (function()
		local svcPlayers = game:GetService("Players")
		local svcCollection = game:GetService("CollectionService")
		local cfg = { skeleton = false, guns = false, robbery = false, autoOutline = false }
		local st = { lib = nil, libTried = false, skels = {}, gunTexts = {}, robTexts = {}, hl = nil }
		local DrawingLib = rawget(_G, "Drawing")
		if not DrawingLib and type(getgenv) == "function" then
			local eg = getgenv()
			DrawingLib = eg and rawget(eg, "Drawing")
		end
		local gunWords = { "gun", "pistol", "rifle", "shotgun", "smg", "draco", "glock", "uzi", "revolver", "sniper", "arpistol", "m1911", "zpap", "vska", "mac-", "tommy", "mp5", "ak47", "ak-", "m4", "tec-9" }
		local function hasGun(pl)
			for _, cont in ipairs({ pl.Character, pl:FindFirstChildOfClass("Backpack") }) do
				if cont then
					for _, d in ipairs(cont:GetChildren()) do
						if d:IsA("Tool") then
							local n = string.lower(d.Name)
							for _, w in ipairs(gunWords) do
								if string.find(n, w, 1, true) then return true end
							end
						end
					end
				end
			end
			return false
		end
		local function loadLib()
			if st.lib then return st.lib end
			if st.libTried then return nil end
			st.libTried = true
			local ok, res = pcall(function()
				local fn, err = loadstring(NEO_SKELETON_SRC, "@UniversalSkeleton")
				if not fn then error(err) end
				return fn()
			end)
			if ok and type(res) == "table" then
				st.lib = res
				mlog("NEO_ESP_SKELETON_LIB loaded=true")
				return res
			end
			mlog("NEO_ESP_SKELETON_LIB loaded=false err=" .. tostring(res))
			return nil
		end
		local function syncSkeletons()
			if cfg.skeleton then
				local lib = loadLib()
				if lib then
					for _, pl in ipairs(svcPlayers:GetPlayers()) do
						if pl ~= svcPlayers.LocalPlayer and not st.skels[pl] then
							local ok, sk = pcall(function()
								return lib:NewSkeleton(pl, true, Color3.fromRGB(255, 78, 78), 1, 2, true)
							end)
							if ok and sk then st.skels[pl] = sk end
						end
					end
				end
			elseif next(st.skels) ~= nil then
				for pl, sk in pairs(st.skels) do
					pcall(function() sk.Visible = false; sk:SetVisible(false); sk:Remove() end)
					st.skels[pl] = nil
				end
			end
		end
		local function newText(color)
			if not DrawingLib then return nil end
			local ok, t = pcall(function()
				local x = DrawingLib.new("Text")
				x.Color = color or Color3.fromRGB(255, 170, 60)
				x.Size = 14
				x.Center = true
				x.Outline = true
				x.OutlineColor = Color3.fromRGB(0, 0, 0)
				x.Visible = false
				return x
			end)
			return ok and t or nil
		end
		local function updateGunTexts(cam)
			for _, pl in ipairs(svcPlayers:GetPlayers()) do
				if pl == svcPlayers.LocalPlayer then
					if st.gunTexts[pl] then st.gunTexts[pl].Visible = false end
				else
					local want = cfg.guns and hasGun(pl)
					local t = st.gunTexts[pl]
					if want and not t then t = newText(Color3.fromRGB(255, 180, 60)); st.gunTexts[pl] = t end
					if t then
						local ch = pl.Character
						local head = ch and ch:FindFirstChild("Head")
						if want and head then
							local sp, on = cam:WorldToViewportPoint(head.Position + Vector3.new(0, 1.8, 0))
							t.Position = Vector2.new(sp.X, sp.Y)
							t.Text = "GUN"
							t.Visible = on and sp.Z > 0
						else
							t.Visible = false
						end
					end
				end
			end
		end
		local function anchorOf(t)
			if not t or not t.Parent then return nil end
			if t:IsA("BasePart") then return t end
			if t:IsA("Model") then
				return t:FindFirstChild("HumanoidRootPart") or t:FindFirstChildWhichIsA("BasePart", true)
			end
			return nil
		end
		local function robberyTargets()
			local out = {}
			local function add(inst, label, color)
				if inst and inst.Parent then out[#out + 1] = { inst = inst, label = label, color = color } end
			end
			local r = workspace:FindFirstChild("Robbables")
			if r then
				for _, it in ipairs(r:GetChildren()) do
					if it:IsA("BasePart") or it:IsA("Model") then
						local pr = it:FindFirstChildWhichIsA("ProximityPrompt", true)
						local ready = pr and pr.Enabled
						local base = if it.Name == "PromptPart" then "Vault" else it.Name
						add(it, base .. (if ready then " · READY" else ""), if ready then Color3.fromRGB(251, 191, 36) else Color3.fromRGB(150, 130, 90))
					end
				end
			end
			local a = workspace:FindFirstChild("Atms")
			if a then for _, it in ipairs(a:GetChildren()) do add(it, "ATM", Color3.fromRGB(255, 200, 70)) end end
			local b = workspace:FindFirstChild("BankItems")
			if b then
				for _, fn in ipairs({ "Money", "Cash" }) do
					local f = b:FindFirstChild(fn)
					if f then for _, it in ipairs(f:GetChildren()) do if it:GetAttribute("Taken") ~= true then add(it, "Cash", Color3.fromRGB(52, 211, 153)) end end end
				end
			end
			for _, folder in ipairs(svcCollection:GetTagged("Kickdoor")) do
				local breakPart, cashReady = nil, 0
				for _, d in ipairs(folder:GetDescendants()) do
					if d:IsA("ProximityPrompt") then
						if tostring(d.ActionText) == "Break In" then breakPart = d.Parent
						elseif d.Name == "Collect" and d.Enabled then cashReady += 1 end
					end
				end
				if breakPart then add(breakPart, if cashReady > 0 then "Kickdoor cash x" .. cashReady else "Kickdoor", Color3.fromRGB(180, 140, 255)) end
			end
			local del = workspace:FindFirstChild("DeliveryJob")
			local job = del and del:FindFirstChild("BoxPickingJob")
			if job then
				local pb = job:FindFirstChild("PickupBox"); if pb then add(pb, "Box pickup", Color3.fromRGB(56, 189, 248)) end
				local jf = job:FindFirstChild("Job"); local jp = jf and jf:FindFirstChild("Part"); if jp then add(jp, "Box drop", Color3.fromRGB(52, 211, 153)) end
			end
			return out
		end
		local function updateRobbery(cam)
			if not cfg.robbery then
				for inst, t in pairs(st.robTexts) do pcall(function() t:Remove() end); st.robTexts[inst] = nil end
				return
			end
			local targets = robberyTargets()
			local seen = {}
			for _, info in ipairs(targets) do
				local part = anchorOf(info.inst)
				if part then
					local t = st.robTexts[info.inst]
					if not t then t = newText(info.color); st.robTexts[info.inst] = t end
					if t then
						local sp, on = cam:WorldToViewportPoint(part.Position + Vector3.new(0, 2.4, 0))
						t.Position = Vector2.new(sp.X, sp.Y)
						t.Text = info.label .. string.format("  %dm", math.floor((part.Position - cam.CFrame.Position).Magnitude))
						t.Visible = on and sp.Z > 0
						seen[info.inst] = true
					end
				end
			end
			for inst, t in pairs(st.robTexts) do
				if not seen[inst] then pcall(function() t:Remove() end); st.robTexts[inst] = nil end
			end
		end
		local function updateOutline()
			local lp = svcPlayers.LocalPlayer
			local running = (type(state) == "string" and state ~= "idle" and state ~= "error") or (goldenApi and goldenApi.cfg and goldenApi.cfg.enabled == true)
			if not cfg.autoOutline or not running then
				if st.hl then st.hl.Enabled = false end
				return
			end
			local ch = lp.Character
			if not ch then return end
			if not st.hl or st.hl.Parent ~= ch then
				if st.hl then pcall(function() st.hl:Destroy() end) end
				local hl = Instance.new("Highlight")
				hl.Name = "AutoBlueNeon"
				hl.FillTransparency = 1
				hl.OutlineColor = Color3.fromRGB(0, 170, 255)
				hl.OutlineTransparency = 0
				hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
				hl.Parent = ch
				st.hl = hl
			end
			st.hl.Enabled = true
		end
		task.spawn(function()
			while uiStillValid() do
				local ok = pcall(function()
					local cam = workspace.CurrentCamera
					if cam then
						syncSkeletons()
						updateGunTexts(cam)
						updateRobbery(cam)
					end
					updateOutline()
				end)
				task.wait(0.12)
			end
			for _, sk in pairs(st.skels) do pcall(function() sk.Visible = false; sk:SetVisible(false); sk:Remove() end) end
			for _, t in pairs(st.gunTexts) do pcall(function() t:Remove() end) end
			for _, t in pairs(st.robTexts) do pcall(function() t:Remove() end) end
			if st.hl then pcall(function() st.hl:Destroy() end) end
		end)
		return {
			config = cfg,
			clearAll = function()
				for _, sk in pairs(st.skels) do pcall(function() sk.Visible = false; sk:SetVisible(false); sk:Remove() end) end
				st.skels = {}
				for k, t in pairs(st.gunTexts) do pcall(function() t:Remove() end) end
				for k, t in pairs(st.robTexts) do pcall(function() t:Remove() end) end
				if st.hl then pcall(function() st.hl:Destroy() end) end
			end,
			isSkeletonLoaded = function() return st.lib ~= nil end,
		}
	end)()

	local function neoFindFriesRestockPrompt()
		for _, d in ipairs(workspace:GetDescendants()) do
			if d:IsA("ProximityPrompt") and d.Enabled then
				local a = string.lower(tostring(d.ActionText or ""))
				if string.find(a, "restock", 1, true) and string.find(a, "fries", 1, true) then return d end
			end
		end
		return nil
	end

	local function goldenSellNow()
		if paused or state == "navigating" or state == "interacting" or state == "waiting" or state == "paused" then
			MiorUI.Notify("Stop the current task first.", 3.5, "warning")
			return
		end
		local counts = goldenApi.readCounts() or {}
		local have = tonumber(counts["Golden Fries"]) or 0
		if have <= 0 then
			runDetail = "No Golden Fries in inventory — not walking to restock."
			MiorUI.Notify("No Golden Fries in inventory — stay here.", 5, "warning")
			updateUi()
			return
		end
		local prompt = neoFindFriesRestockPrompt()
		if not prompt then
			MiorUI.Notify("Restock prompt not found in the back.", 4, "warning")
			return
		end
		local owned = select(1, refreshStationReport())
		if not owned then MiorUI.Notify("Claim a garage first.", 4, "warning"); return end
		paused = false
		activeRun += 1
		local runId = activeRun
		state = "navigating"
		runDetail = string.format("Walking to the restock area to sell %d Golden Fries.", have)
		MiorUI.Notify("Walking to the back restock area...", 4, "info")
		updateUi()
		task.spawn(function()
			local moved, moveErr = moveToPrompt(prompt, owned, "Golden Fries restock", tostring(prompt.ActionText), runId)
			if not moved then
				state = "error"
				lastError = "SELL_ROUTE_FAILED — " .. tostring(moveErr)
				runDetail = lastError
				MiorUI.Notify("Could not reach restock area.", 4, "warning")
				updateUi()
				return
			end
			local sold = 0
			for i = 1, math.min(have, 40) do
				if runId ~= activeRun or not uiStillValid() then break end
				local c = goldenApi.readCounts() or {}
				if (tonumber(c["Golden Fries"]) or 0) <= 0 then break end
				local pr = neoFindFriesRestockPrompt()
				if not pr then break end
				local okT = activatePrompt(pr, tostring(pr.ActionText), runId)
				if not okT then break end
				sold += 1
				task.wait(0.35)
			end
			local after = goldenApi.readCounts() or {}
			local left = tonumber(after["Golden Fries"]) or 0
			state = "idle"
			runDetail = string.format("Restock done: sold %d Golden Fries, %d left.", sold, left)
			MiorUI.Notify(string.format("Sold %d Golden Fries — %d left.", sold, left), 5, "success")
			updateUi()
		end)
	end

	local function goldenMaxFriesForCash(cash)
		local c = tonumber(cash) or 0
		-- Conservative budget estimate: about $1,460 per Golden Fry when buying pot/seed/soil/oil.
		return math.max(1, math.floor(c / 1460))
	end

	local function buildTabs()
		-- Fries is created first, so MiorUI auto-opens it.
		local friesTab = MiorUI.CreateTab("Fries")
		local gfSec = friesTab:Section("Golden Fries")
		W.goldenToggle = gfSec:Toggle("Auto run", false, PAL.Amber, function(on)
			if on then
				if isBusy() then
					runDetail = "Stop the current task first."
					if W.goldenToggle then W.goldenToggle:Set(false) end
					updateUi()
					return
				end
				controller.startGoldenFries()
			else
				goldenApi.stopRun()
				controller.stop()
			end
		end)
		W.goldenTarget = gfSec:NumberInput("Target", 1, 999, MULTI.profile.desiredGolden, "", PAL.Amber, function(v)
			goldenApi.cfg.desired = v
			updateUi()
		end)
		W.goldenProgress = gfSec:Badge("Made", string.format("0 of %d (idle)", goldenApi.cfg.desired or MULTI.profile.desiredGolden), PAL.Green)
		W.goldenPlan = gfSec:Badge("Plan", goldenApi.planSummary(), PAL.Purple)
		W.friesStatus = gfSec:InfoCard("Idle.", true)
		local gfCtrl = gfSec:ButtonRow({
			{ "Pause", PAL.Amber, function() MiorUI.TriggerPause() end },
			{ "Stop", PAL.Red, function() MiorUI.TriggerStop() end },
		})
		MiorUI.RegisterPauseBtn(gfCtrl)
		gfSec:Button("Sell Golden Fries (Restock)", PAL.Green, function() goldenSellNow() end)

		local calcSec = friesTab:Section("Budget Calculator")
		W.friesBudget = calcSec:Badge("Max with cash", "—", PAL.Green)
		W.friesCost = calcSec:Badge("Estimate", "$1,460 per Golden Fry", PAL.Amber)
		local function setTargetFromMax(delta)
			local cOk, cash = pcall(goldenApi.readCash)
			local m = math.max(1, goldenMaxFriesForCash(if cOk then cash else 0) + (delta or 0))
			if W.goldenTarget then W.goldenTarget:Set(m) end
			goldenApi.cfg.desired = m
			MiorUI.Notify(string.format("Target set to %d Golden Fries.", m), 3, "success")
			updateUi()
		end
		calcSec:ButtonRow({
			{ "Use Max", PAL.Green, function() setTargetFromMax(0) end },
			{ "Max - 3", PAL.Amber, function() setTargetFromMax(-3) end },
			{ "Max - 6", PAL.Amber, function() setTargetFromMax(-6) end },
			{ "Max - 10", PAL.Red, function() setTargetFromMax(-10) end },
		})

		-- ============================================================ HOME
		local homeTab = MiorUI.CreateTab("Home")
		local homeSec = homeTab:Section("Overview")
		W.cashBadge = homeSec:Badge("Cash", "—", PAL.Green)
		W.bankBadge = homeSec:Badge("Bank", "—", PAL.Purple)
		W.homeStatus = homeSec:InfoCard("Idle.", true)
		local ctrlRow = homeSec:ButtonRow({
			{ "Pause", PAL.Amber, function() MiorUI.TriggerPause() end },
			{ "Stop", PAL.Red, function() MiorUI.TriggerStop() end },
		})
		MiorUI.RegisterPauseBtn(ctrlRow)

		-- ============================================================ AUTO BOX
		local boxTab = MiorUI.CreateTab("Auto Box")
		local boxSec = boxTab:Section("Food Mart")
		boxSec:ButtonRow({
			{ "Start Auto Box", PAL.Purple, function() guardedStart(controller.autoBoxesNav) end },
			{ "Stop", PAL.Red, function() MiorUI.TriggerStop() end },
		})
		W.boxStatus = boxSec:InfoCard("Idle.", true)
		W.boxStats = boxSec:Badge("Delivered", "0", PAL.Green)

		-- ============================================================ COMBAT
		local combatTab = MiorUI.CreateTab("Combat")
		local aimSec = combatTab:Section("Aiming")
		W.combatArmedToggle = aimSec:Toggle("Enable combat", combatApi.isArmed(), PAL.Red, function(on)
			combatApi.setConfig("armed", on)
			if not on then
				for _, key in ipairs({ "combatSilentToggle", "combatAutoFireToggle" }) do
					local w = W[key]
					if w and type(w.Set) == "function" then pcall(function() w:Set(false) end) end
				end
				for _, w in ipairs(W.combatModToggles or {}) do
					if w and type(w.Set) == "function" then pcall(function() w:Set(false) end) end
				end
			end
			pcall(updateUi)
		end)
		W.combatSilentToggle = aimSec:Toggle("Silent aim", false, PAL.Red, function(on)
			if on and not combatApi.isArmed() then
				if W.combatSilentToggle then W.combatSilentToggle:Set(false) end
				pcall(updateUi)
				return
			end
			if on and not guardPreflight("Silent Aim") then
				if W.combatSilentToggle then W.combatSilentToggle:Set(false) end
				return
			end
			if on and not combatApi.setConfig("enabled", true) then
				if W.combatSilentToggle then W.combatSilentToggle:Set(false) end
				pcall(updateUi)
				return
			end
			if not on then combatApi.setConfig("enabled", false) end
			pcall(updateUi)
		end)
		W.combatAutoFireToggle = aimSec:Toggle("Auto fire", false, PAL.Red, function(on)
			if on and not combatApi.isArmed() then
				if W.combatAutoFireToggle then W.combatAutoFireToggle:Set(false) end
				pcall(updateUi)
				return
			end
			if on and not guardPreflight("Auto Fire") then
				if W.combatAutoFireToggle then W.combatAutoFireToggle:Set(false) end
				return
			end
			if on and not combatApi.setConfig("autoFire", true) then
				if W.combatAutoFireToggle then W.combatAutoFireToggle:Set(false) end
				pcall(updateUi)
				return
			end
			if not on then combatApi.setConfig("autoFire", false) end
			pcall(updateUi)
		end)
		aimSec:Toggle("Head tracking (aim Head)", true, PAL.Red, function(on)
			combatApi.setConfig("targetPart", if on then "Head" else "HumanoidRootPart")
		end)
		aimSec:Toggle("Visible targets", true, PAL.Green, function(on) combatApi.setConfig("visibleOnly", on) end)
		aimSec:Slider("Aim FOV", 20, 500, 150, " px", PAL.Accent, function(v) combatApi.setConfig("fovPixels", v) end)
		aimSec:Slider("Range", 30, 600, 320, " m", PAL.Accent, function(v) combatApi.setConfig("maxDistance", v) end)

		local modSec = combatTab:Section("Weapon")
		local function combatModToggle(label, color, key)
			local widget
			widget = modSec:Toggle(label, false, color, function(on)
				if on then
					if not combatApi.setConfig(key, true) then
						if widget and type(widget.Set) == "function" then pcall(function() widget:Set(false) end) end
						pcall(updateUi)
					end
				else
					combatApi.setConfig(key, false)
				end
			end)
			return widget
		end
		W.combatModToggles = {
			combatModToggle("No recoil", PAL.Green, "noRecoil"),
			combatModToggle("No spread", PAL.Green, "noSpread"),
			combatModToggle("Full-auto", PAL.Amber, "fullAuto"),
			combatModToggle("Auto reload", PAL.Green, "autoReload"),
			combatModToggle("Auto unjam", PAL.Green, "autoUnjam"),
		}
		modSec:Button("Re-equip gun", PAL.Accent, function()
			if combatApi.reequipGun() then updateUi() end
		end)

		-- ============================================================ CRYPTO (restored: simple rug bot)
		local cryTab = MiorUI.CreateTab("Crypto")
		local rugSec = cryTab:Section("Rug Bot — newest coins")
		local function enableRug(on)
			local c = extrasApi.crypto
			if on then
				local wOk, w = pcall(extrasApi.readWallet)
				local funds = if wOk and type(w) == "table" then (tonumber(w.crypto) or 0) + (tonumber(w.bank) or 0) else 0
				if funds < 10 then
					c.enabled = false; c.autoBuy = false
					c.status = "Needs crypto wallet funds"
					MiorUI.Notify("Rug bot needs crypto wallet balance.", 6, "warning")
					if W.rugToggle and type(W.rugToggle.Set) == "function" then pcall(function() W.rugToggle:Set(false) end) end
					updateUi()
					return
				end
				c.enabled = true
				c.autoBuy = true
				c.autoDeposit = true
				c.autoWithdraw = true
				c.trailingEnabled = true
				c.takeProfit = 18; c.stopLoss = 12; c.trailActivate = 8; c.trailDistance = 4
				c.maxHoldMinutes = 3; c.pollSeconds = 8; c.buyRank = 1; c.maxHoldings = 1
				c.marketTab = "New"; c.buyTicker = ""; c.buyCoinId = ""; c.marketAt = 0; c.marketCoins = {}
				local cOk, cash = pcall(goldenApi.readCash)
				c.buyAmount = math.clamp(math.floor((tonumber(cash) or 200) * 0.10), 50, 1000)
				c.status = "rug bot ON — scanning newest coins"
				mlog("CRYPTO_RUGBOT on")
			else
				c.enabled = false; c.autoBuy = false
				c.status = "off"
				mlog("CRYPTO_RUGBOT off")
			end
			updateUi()
		end
		W.rugToggle = rugSec:Toggle("Rug newest coins (auto)", false, PAL.Amber, function(on) enableRug(on) end)
		rugSec:Slider("Take profit", 5, 100, 18, "%", PAL.Green, function(v) extrasApi.crypto.takeProfit = v end)
		rugSec:Slider("Stop loss", 2, 90, 12, "%", PAL.Red, function(v) extrasApi.crypto.stopLoss = v end)
		rugSec:InfoCard("Needs crypto wallet balance. Buys rank #1 on New, trails 8%, dumps fast.", true)
		W.cryptoStatus = rugSec:Badge("Status", tostring(extrasApi.crypto.status), PAL.Purple)
		cryTab:Section("Wallet"):ButtonRow({
			{ "Sell legacy", PAL.Red, function() pcall(extrasApi.sellLegacyCoins); updateUi() end },
			{ "Withdraw", PAL.Green, function() pcall(extrasApi.withdrawCrypto, nil); updateUi() end },
			{ "Refresh", PAL.Accent, function() pcall(extrasApi.refreshCryptoMarket); updateUi() end },
		})

		-- ============================================================ VISUALS (clean new ESP)
		local visTab = MiorUI.CreateTab("Visuals")
		local skSec = visTab:Section("Player Skeleton — UniversalSkeleton")
		W.neoSkToggle = skSec:Toggle("Player skeleton ESP", false, PAL.Red, function(on) neoEsp.config.skeleton = on; updateUi() end)
		W.neoGunToggle = skSec:Toggle("Gun-inventory ESP", false, PAL.Amber, function(on) neoEsp.config.guns = on; updateUi() end)
		skSec:InfoCard("ESP is client-side Drawing only, but still bannable — OFF by default. Use on an alt only.", true)
		local robSec = visTab:Section("Robbery ESP")
		W.neoRobToggle = robSec:Toggle("Robbery targets", false, PAL.Green, function(on) neoEsp.config.robbery = on; updateUi() end)
		local outSec = visTab:Section("Auto-run outline")
		outSec:Toggle("Blue neon outline while automated", false, PAL.Accent, function(on) neoEsp.config.autoOutline = on end)

		-- ============================================================ CONFIG
		local cfgTab = MiorUI.CreateTab("Config")
		local sessSec = cfgTab:Section("Session")
		W.rejoinToggle = sessSec:Toggle("Auto-rejoin", rejoin.enabled and not rejoin.envDisabled, PAL.Green, function(on)
			local accepted = rejoin.setEnabled(on)
			if not accepted and W.rejoinToggle then pcall(function() W.rejoinToggle:Set(false) end) end
			updateUi()
		end)
		sessSec:Slider("Rejoin after", 5, 19, math.clamp(math.floor(rejoin.intervalSec / 60 + 0.5), 5, 19), " min", PAL.Accent, function(v)
			rejoin.setInterval(math.clamp(tonumber(v) or 14, 5, 19) * 60)
			updateUi()
		end)
		local autoSec = cfgTab:Section("Automation")
		W.autoEatToggle = autoSec:Toggle("Auto eat & drink", autoEatConfig.enabled == true, PAL.Green, function(on)
			autoEatConfig.enabled = on
			if not on then autoEatConfig.lastNote = "idle" end
			updateUi()
		end)
		autoSec:Slider("Eat below", 10, 50, autoEatConfig.eatBelow, "%", PAL.Green, function(v) autoEatConfig.eatBelow = v end)
		autoSec:InfoCard("Eats 1 item when Hunger/Water <30. Food Mart stock: 3/6/9/10 donuts by cash.", true)
		W.rewardsToggle = autoSec:Toggle("Auto claim rewards", extrasApi.rewards.enabled == true, PAL.Green, function(on)
			extrasApi.rewards.enabled = on
			if not on then extrasApi.rewards.status = "off" end
			updateUi()
		end)
		autoSec:Toggle("Auto sprint", true, PAL.Purple, function(on)
			sprintApi.setEnabled(on)
			updateUi()
		end)
		autoSec:Toggle("Live HUD overlay", statsOverlayEnabled, PAL.Purple, function(on)
			statsOverlayEnabled = on
			refreshStatsOverlay()
		end)
	end
	buildTabs()
	task.spawn(function()
		while uiStillValid() do
			task.wait(2)
			pcall(function()
				local cOk, cash = pcall(goldenApi.readCash)
				local maxF = goldenMaxFriesForCash(if cOk then cash else 0)
				if W.friesBudget then W.friesBudget:Set(string.format("%d GF (cash $%s)", maxF, tostring(if cOk then math.floor(tonumber(cash) or 0) else "?"))) end
				if W.cryptoStatus then W.cryptoStatus:Set(tostring(extrasApi.crypto.status or "off")) end
			end)
		end
	end)
	applyAlias(true)
	pcall(refreshStationReport)
	rawset(__ENV, "__m_clean", function()
		pcall(controller.stop)
		uiAlive = false
		rawset(__ENV, "__m_reinject_now", nil)
		rawset(__ENV, "__m_reinjecting", nil)
		rawset(__ENV, "__m_reinject_ready", nil)
		local conns = rawget(__ENV, "__m_conns")
		if type(conns) == "table" then
			for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
			table.clear(conns)
		end
		pcall(function()
			goldenApi.stopRun()
			pcall(combatApi.cleanup)
			pcall(extrasApi.cleanup)
			pcall(extrasApi.gap.cleanup)
			espApi.clearAll()
			pcall(neoEsp.clearAll)
			MiorUI.Destroy()
		end)
	end)

	refreshDashboard()
	task.spawn(function()
		task.wait(0.5)
		while uiStillValid() do
			pcall(refreshDashboard)
			task.wait(10)
		end
	end)
	MiorUI.Notify("Ready.", 2, "success")
end
buildUiWiring()
end

-- =========================================================== multi-account AFK: headless UI
-- The full Neverlose UI is still built and wired; a profile/env "headless" merely
-- sets the root ScreenGui.Enabled=false. getgenv().MIOR_SHOW_UI(true|false) toggles
-- it back without re-executing (task-31). No UI, bypass, Golden or combat default
-- is changed when headless is false.
do
	local function setUiVisible(on)
		if CoreGuiRoot and CoreGuiRoot.Parent then
			CoreGuiRoot.Enabled = on == true
		end
		return CoreGuiRoot ~= nil
	end
	rawset(__ENV, "MIOR_SHOW_UI", function(on)
		local vis = on ~= false
		setUiVisible(vis)
		MULTI.status.uiVisible = vis
		mlog("MULTI_UI_VISIBLE " .. tostring(vis))
		return vis
	end)
	MULTI.showUi = setUiVisible
	if MULTI.profile.headless then
		setUiVisible(false)
		MULTI.status.uiVisible = false
		mlog("MULTI_HEADLESS ui=hidden (MIOR_SHOW_UI(true) restores)")
	end
end

-- ESP loop is started only by an explicit user toggle; do not run it at boot.

local function readSurvivalBars()
	local playerGui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
	local main = playerGui and playerGui:FindFirstChild("Main")
	local rootUi = main and main:FindFirstChild("UI")
	local mainUi = rootUi and rootUi:FindFirstChild("Main")
	local food = mainUi and mainUi:FindFirstChild("Food")
	local water = mainUi and mainUi:FindFirstChild("Water")
	local foodFill = food and food:FindFirstChild("Fill")
	local waterFill = water and water:FindFirstChild("Fill")
	local foodValue = foodFill and foodFill:FindFirstChild("LevelValue")
	local waterValue = waterFill and waterFill:FindFirstChild("LevelValue")
	local function asPercent(value)
		if type(value) ~= "number" then
			return nil
		end
		return if value <= 1 then value * 100 else value
	end
	local h = asPercent(foodValue and foodValue.Value)
	local w = asPercent(waterValue and waterValue.Value)
	if h == nil then h = asPercent(LocalPlayer:GetAttribute("Hunger")) end
	if w == nil then w = asPercent(LocalPlayer:GetAttribute("Water")) end
	return h, w
end

-- auto eat
local function autoEatTick()
	if not autoEatConfig.enabled then
		autoEatConfig.lastNote = "idle"
		return
	end
	-- QA/Overnight: workers are rarely idle (state stays navigating / waiting /
	-- interacting for hours), so allow eating in safe non-moving states only.
	-- AFK: never eat while the character-loss resume is pending (dead/respawning).
	if paused or afkResume.pending then
		return
	end
	if not (state == "idle" or state == "waiting" or state == "error" or state == "navigating") then
		return
	end
	-- Never unequip an active job/cooking/farming tool mid-delivery or mid-interaction.
	if state == "navigating" then
		local chHeld = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildWhichIsA("Tool")
		if chHeld then
			local tn = tostring(chHeld.Name)
			if tn == "Box" or tn == "Cooking Oil" or tn == "Potato" or tn == "Potato Seed"
				or tn == "Soil" or tn == "Water" or tn == "Watering Can"
				or tn == "Large Cooking Pot" or tn == "Cooking Pot" then
				return
			end
		end
	end
	local hunger, thirst = readSurvivalBars()
	if not hunger or not thirst then
		autoEatConfig.lastNote = "hunger bars unavailable"
		return
	end
	local needHunger = hunger < autoEatConfig.eatBelow
	local needThirst = thirst < autoEatConfig.eatBelow
	if not needHunger and not needThirst then
		autoEatConfig.lastNote = string.format("ok (H %d / T %d)", math.floor(tonumber(hunger) or 0), math.floor(tonumber(thirst) or 0))
		return
	end
	local stat = if needHunger and (not needThirst or hunger <= thirst) then "Hunger" else "Thirst"
	local candidates = if stat == "Hunger" then { "Donut", "Taco" } else { "Water", "Coffe", "Coffee" }
	local tool = findCarriedFarmTool(candidates)
	if not tool and goldenApi and goldenApi.findMainSlot then
		for _, cname in ipairs(candidates) do
			local slot = goldenApi.findMainSlot(cname)
			if slot then
				goldenApi.callInventory("UseItem", { Slot = slot })
				local pullUntil = os.clock() + 1.4
				while os.clock() < pullUntil do
					tool = findCarriedFarmTool(candidates)
					if tool then break end
					task.wait(0.08)
				end
				if tool then break end
			end
		end
	end
	if not tool then
		autoEatConfig.lastNote = "need " .. stat .. " — no consumable"
		return
	end
	local humanoid, root, character = getCharacterParts()
	if not humanoid or not root or not character then
		autoEatConfig.lastNote = "character unavailable"
		return
	end
	if tool.Parent ~= character then
		pcall(function() humanoid:EquipTool(tool) end)
		local equipUntil = os.clock() + 1.5
		while tool.Parent ~= character and os.clock() < equipUntil do
			task.wait(0.05)
		end
	end
	if tool.Parent ~= character then
		autoEatConfig.lastNote = "could not equip " .. tool.Name
		return
	end
	task.wait(0.2)
	local ok = pcall(function() tool:Activate() end)
	task.wait(2.6)
	pcall(function()
		local bp = LocalPlayer:FindFirstChildOfClass("Backpack")
		if bp and tool and tool.Parent == character then
			tool.Parent = bp
		end
	end)
	autoEatConfig.lastNote = if ok then "used " .. tool.Name else "activate failed: " .. tool.Name
	pcall(refreshStatsOverlay)
end

task.spawn(function()
	while uiStillValid() do
		task.wait(CONFIG.AutoEatPollSeconds)
		if autoEatConfig.enabled then
			pcall(autoEatTick)
		end
	end
end)

task.spawn(function()
	local recheckDelay = 15 + MULTI.recheckPhase
	while task.wait(recheckDelay) do
		recheckDelay = 15
		if not uiStillValid() then
			break
		end
		local before = guardLinkStatus .. "|" .. guardActorStatus
		local refreshFn = rawget(__ENV, "__m_refresh")
		if type(refreshFn) == "function" then pcall(refreshFn) end
		pcall(disarmGuardLink)
		-- v7i: skip the expensive re-arm only when the cached status says
		-- "armed" AND the live Actor marker + coverage check agrees. The status
		-- check keeps late-Actor discovery working when guardFullyArmed() is
		-- true via the no-Actor/link fallback (guardActorStatus=="not needed").
		if guardActorStatus ~= "armed" or not guardFullyArmed() then
			pcall(disarmActorWatchdog)
		end
		if (guardLinkStatus .. "|" .. guardActorStatus) ~= before then
			mlog("recheck actor=" .. tostring(guardActorStatus) .. " detail=" .. tostring(guardActorDetail) .. " link=" .. tostring(guardLinkStatus))
			pcall(updateUi)
		end
	end
end)

-- AFK_RESUME_BEGIN (v12, task: overnight resilience)
-- Wrapped in its own function frame so the extra locals do not hit Luau's 200 local limit.
;(function()
local characterConnections = {}
local function disconnectCharacter()
	for _, connection in ipairs(characterConnections) do
		pcall(function()
			connection:Disconnect()
		end)
	end
	table.clear(characterConnections)
end

local afkResumeInFlight = false
local afkNextRetryAt = 0
local afkLastHeartbeat = 0
local afkLastState = nil

local function afkCallWorker(s)
	if s.kind == "farm" then
		startFarmMode(s.arg)
	elseif s.kind == "delivery" then
		local dmode = if tostring(s.label or ""):match("delivery:wall") then "wall" else "nav"
		startDeliveryMode(s.arg == true, dmode)
	elseif s.kind == "atm" then
		startAtmSwipeMode(s.arg == true)
	elseif s.kind == "bankLoot" then
		startBankLootMode()
	elseif s.kind == "bankRobbery" then
		startBankRobberyMode()
	elseif s.kind == "kickdoor" then
		startKickdoorMode()
	elseif s.kind == "cook" then
		if s.arg == "golden" then
			-- preserve produced count after a death; do NOT resetRun()
			goldenApi.cfg.enabled = true
			goldenApi.cfg.phase = "running"
			if MiorUI.Widgets.goldenToggle then
				pcall(function() MiorUI.Widgets.goldenToggle:Set(true) end)
			end
			startCookingWorker("golden")
		else
			startCookingWorker(s.arg or "cook")
		end
	end
end

local function afkSetBackoff(reason)
	afkResume.attempts += 1
	local waitSec = math.min(20, 2 + afkResume.attempts * 2)
	afkNextRetryAt = os.clock() + waitSec
	afkResume.lastNote = "backoff:" .. tostring(reason) .. ":" .. tostring(afkResume.attempts)
	mlog("AFK_BACKOFF " .. afkResume:label() .. " reason=" .. tostring(reason) .. " attempt=" .. tostring(afkResume.attempts) .. " wait=" .. tostring(waitSec) .. "s err=" .. tostring(lastError))
end

local function afkPerformResume(s)
	if afkResume.active ~= s or paused or not uiStillValid() then
		return
	end
	-- Wait (bounded) for the new character and the guard to be ready.
	local deadline = os.clock() + 45
	repeat
		if paused or not uiStillValid() or afkResume.active ~= s then return end
		local hum, root = getCharacterParts()
		if hum and root and guardFullyArmed() then break end
		task.wait(0.25)
	until os.clock() >= deadline
	local hum, root = getCharacterParts()
	if paused or not uiStillValid() or afkResume.active ~= s then return end
	if not hum or not root then
		lastError = "AFK_RESUME_WAIT - character unavailable"
		afkSetBackoff("no_character")
		return
	end
	if not guardFullyArmed() then
		lastError = "AFK_RESUME_WAIT - guard not armed"
		afkSetBackoff("guard_not_armed")
		return
	end
	-- Garage workers: respawn may put the player outside their garage. Walk back
	-- to the saved home anchor with the existing path engine before restarting.
	if s.kind == "farm" or s.kind == "cook" then
		local owned = getOwnedGarage(root)
		local rid = activeRun
		if owned and isInsideGarage(root, owned) then
			local okC, closeErr = CONFIG._closeGarageDoor(owned, rid)
			if not okC then
				state = "error"
				lastError = "AFK_RETURN_FAILED - DOOR_CLOSE_FAILED " .. tostring(closeErr)
				afkSetBackoff("close_garage_door")
				return
			end
		else
			activeRun += 1
			rid = activeRun
			state = "returning"
			paused = false
			pausedFrom = nil
			if not owned then
				runDetail = "AFK: no owned garage; claiming nearest unclaimed garage."
				updateUi()
				local claimed, claimErr = CONFIG._garage.garageClaimNearest(rid)
				if not claimed then
					state = "error"
					lastError = "AFK_RETURN_FAILED - " .. tostring(claimErr)
					afkSetBackoff("claim_garage")
					return
				end
				owned = claimed
				_, root = getCharacterParts()
			end
			if not root then
				state = "error"
				lastError = "AFK_RETURN_FAILED - no character after claim"
				afkSetBackoff("no_character")
				return
			end
			runDetail = "AFK: respawned outside garage; entering home garage."
			mlog("AFK_RETURN_START " .. afkResume:label() .. " owned=" .. tostring(owned and owned:GetFullName()))
			updateUi()
			local ok, why = CONFIG._garage.garageEnsureInside(owned, rid, { target = homeAnchor })
			if not ok then
				state = "error"
				lastError = "AFK_RETURN_FAILED - " .. tostring(why)
				afkSetBackoff("return_to_anchor")
				return
			end
			local _, root2 = getCharacterParts()
			local owned2 = owned or (root2 and getOwnedGarage(root2)) or nil
			if not root2 or not owned2 or not isInsideGarage(root2, owned2) then
				state = "error"
				lastError = "AFK_RETURN_FAILED - returned near anchor but not inside garage"
				afkSetBackoff("not_inside_garage")
				return
			end
			homeAnchor = root2.Position
			mlog("AFK_RETURN_OK " .. afkResume:label())
		end
	end
	-- Tool-loss recovery: after a respawn the Backpack / tools can replicate a beat
	-- later. Wait briefly for the Backpack, then let start* re-read EVERY tool from
	-- Character + Backpack (they never cache tool handles across runs).
	local bpDeadline = os.clock() + 8
	while uiStillValid() and os.clock() < bpDeadline and not LocalPlayer:FindFirstChildOfClass("Backpack") do
		task.wait(0.2)
	end
	task.wait(0.5)
	if paused or not uiStillValid() or afkResume.active ~= s then return end
	-- Start the same worker again. start* functions re-read tools from Character
	-- and Backpack, re-run guardPreflight, reset movement and re-arm AFK.
	state = "error"
	local beforeRun = activeRun
	afkCallWorker(s)
	if activeRun == beforeRun or state == "error" then
		afkSetBackoff("start_refused")
		return
	end
	afkResume.pending = false
	-- Keep attempts elevated until the resumed worker survives >=20s without error
	-- (prevents rapid 3s retry spam on persistent failures).
	afkResume.attempts += 1
	afkResume.lastResumeAt = os.clock()
	afkResume.lastNote = "resumed:" .. tostring(s.label)
	mlog("AFK_RESUMED " .. tostring(s.label) .. " deaths=" .. tostring(afkResume.deaths) .. " ago=" .. string.format("%.1fs", os.clock() - (s.startedAt or os.clock())))
end

local function abortForCharacterLoss(reasonText)
	sprintApi.release("character lost")
	local wasPaused = paused
	local running = paused or state == "navigating" or state == "interacting" or state == "waiting" or state == "returning" or state == "paused"
	local noAutoResume = rawget(__ENV, "__m_no_auto_resume") == true
	if state == "error" and afkResume.pending then
		afkNextRetryAt = math.min(afkNextRetryAt, os.clock() + 1.5)
		return
	end
	if not running and state ~= "error" then
		return
	end
	stopMovement()
	activeRun += 1
	paused = false
	pausedFrom = nil
	state = "error"
	lastError = "CHARACTER_LOST - " .. tostring(reasonText)
	runDetail = "Automation stopped; no movement or prompt calls while dead."
	if afkResume.active and not wasPaused and not noAutoResume then
		afkResume.pending = true
		afkResume.deaths += 1
		afkResume.lastNote = "pending_character:" .. tostring(reasonText)
		afkNextRetryAt = os.clock() + 1.5
		mlog("AFK_RESUME_PENDING " .. afkResume:label() .. " reason=" .. tostring(reasonText) .. " deaths=" .. tostring(afkResume.deaths))
	elseif wasPaused then
		-- explicit user Pause is respected: drop the remembered worker on death
		afkResume:clear("paused_character_loss")
		mlog("AFK_RESUME_SKIP_PAUSED")
	elseif afkResume.active and noAutoResume then
		afkResume:clear("no_auto_resume")
		mlog("AFK_RESUME_SKIP_DISABLED")
	end
	mlog("CHARACTER_LOST reason=" .. tostring(reasonText) .. " worker=" .. tostring(workerMode) .. " golden=" .. tostring(goldenApi.cfg.produced) .. "/" .. tostring(goldenApi.cfg.desired))
	updateUi()
end

local function bindCharacter(character)
	disconnectCharacter()
	local humanoid = character and character:WaitForChild("Humanoid", 10)
	if humanoid then
		table.insert(characterConnections, humanoid.Died:Connect(function()
			pcall(abortForCharacterLoss, "character died")
		end))
	end
end

local _trackAfkChar = rawget(__ENV, "__m_track")
local _cAdd = LocalPlayer.CharacterAdded:Connect(function(character)
	if not uiStillValid() then return end
	pcall(function()
		abortForCharacterLoss("character respawned")
		bindCharacter(character)
		afkNextRetryAt = math.min(afkNextRetryAt, os.clock() + 1.5)
	end)
end)
local _cRem = LocalPlayer.CharacterRemoving:Connect(function()
	if not uiStillValid() then return end
	pcall(abortForCharacterLoss, "character removed or respawned")
end)
if type(_trackAfkChar) == "function" then
	if _cAdd then _trackAfkChar(_cAdd) end
	if _cRem then _trackAfkChar(_cRem) end
end
if LocalPlayer.Character then
	task.spawn(function()
		pcall(bindCharacter, LocalPlayer.Character)
	end)
end

-- Overnight AFK supervisor: one lightweight tick per second. It only acts while
-- a worker is remembered; STOP clears the memory. Auto-resumes after death,
-- respawn, character removal, and transient worker errors (with backoff).
task.spawn(function()
	while uiStillValid() do
		task.wait(1)
		if not uiStillValid() then break end
		local vh, vr = getCharacterParts()
		if vh and vr then
			if vr.Position.Y >= 0 then
				afkResume.lastSafePos = vr.Position
			elseif vr.Position.Y < -5 and rawget(__ENV, "__m_tunnel_active") ~= true then
				local safe = afkResume.lastSafePos or homeAnchor
				if safe then
					mlog(string.format("VOID_RESCUE from=(%.1f,%.1f,%.1f) safe=(%.1f,%.1f,%.1f)",
						vr.Position.X, vr.Position.Y, vr.Position.Z, safe.X, safe.Y, safe.Z))
					pcall(function()
						vr.AssemblyLinearVelocity = Vector3.zero
						vr.CFrame = CFrame.new(Vector3.new(safe.X, math.max(safe.Y, 4) + 1.5, safe.Z))
					end)
					pcall(abortForCharacterLoss, "fell below map")
				end
			end
		end
		local s = afkResume.active
		if s then
			if state ~= afkLastState then
				afkLastState = state
				mlog("AFK_STATE " .. s.label .. " state=" .. tostring(state) .. " pending=" .. tostring(afkResume.pending) .. " err=" .. tostring(lastError))
			end
			if state ~= "error" and state ~= "idle" and afkResume.attempts > 0 and (os.clock() - (afkResume.lastResumeAt or 0)) >= 20 then
				afkResume.attempts = 0
			end
			if state == "idle" and not afkResume.pending then
				afkResume:clear("worker_finished")
			elseif state == "error" and not paused and not afkResumeInFlight and os.clock() >= afkNextRetryAt then
				local hum, root = getCharacterParts()
				if hum and root and guardFullyArmed() then
					afkResumeInFlight = true
					afkResume.lastNote = "resuming:" .. s.label
					-- No tight retry loop: even if the restarted worker errors again,
					-- wait a few seconds before the next attempt.
					afkNextRetryAt = os.clock() + math.min(30, 3 + afkResume.attempts * 3)
					mlog("AFK_RESUME_TRY " .. s.label .. " attempt=" .. tostring(afkResume.attempts + 1) .. " err=" .. tostring(lastError))
					task.spawn(function()
						local ok, err = xpcall(function()
							afkPerformResume(s)
						end, function(message)
							return tostring(message)
						end)
						afkResumeInFlight = false
						if not ok then
							mlog("AFK_RESUME_ERROR " .. tostring(err))
							afkSetBackoff("resume_exception")
						end
					end)
				else
					afkNextRetryAt = os.clock() + 1.0
				end
			end
			if os.clock() - afkLastHeartbeat >= 15 then
				afkLastHeartbeat = os.clock()
				mlog(string.format(
					"AFK_HEARTBEAT label=%s state=%s pending=%s attempts=%d deaths=%d armed=%s err=%s",
					s.label,
					tostring(state),
					tostring(afkResume.pending),
					afkResume.attempts,
					afkResume.deaths,
					tostring(guardFullyArmed()),
					tostring(lastError)
				))
			end
		end
	end
end)
end)()
-- AFK_RESUME_END

if CONFIG.RequireGuardFilter and not guardFullyArmed() then
	mlog("PREFLIGHT_INIT_WAIT — guard not armed yet; workers refused until link is ready")
end
if rawget(__ENV, "__m_no_egress") == false and type(hookfunction) == "function" and rawget(__ENV, "__m_egress") ~= true then
	lastError = "PREFLIGHT_WARNING — main egress hooks did not install"
	mlog(lastError)
elseif rawget(__ENV, "__m_egress_legacy") == true then
	lastError = "PREFLIGHT_WARNING — legacy main egress guard active; rejoin required"
	mlog(lastError)
end

-- ANTI_AFK_BEGIN — starts immediately at load; no game restart/rejoin.
pcall(function()
	local trackIdle = rawget(__ENV, "__m_track")
	local vu = game:GetService("VirtualUser")
	if LocalPlayer and LocalPlayer.Idled and vu then
		local idleConn = LocalPlayer.Idled:Connect(function()
			pcall(function()
				vu:CaptureController()
				vu:ClickButton2(Vector2.new())
			end)
			mlog("ANTI_AFK_IDLED_SIGNAL virtualuser=true")
		end)
		if type(trackIdle) == "function" and idleConn then trackIdle(idleConn) end
	end
end)
task.spawn(function()
	task.wait(0.5)
	local eg = if type(getgenv) == "function" then getgenv() else {}
	local kp = rawget(eg, "keypress") or rawget(eg, "keydown")
	local kr = rawget(eg, "keyrelease") or rawget(eg, "keyup")
	while rawget(__ENV, "__m_no_antiafk") == false and uiStillValid() do
		local didKey, didVu = false, false
		if type(kp) == "function" and type(kr) == "function" then
			didKey = pcall(kp, 0xA1) or pcall(kp, Enum.KeyCode.RightShift)
			task.wait(0.07)
			if not pcall(kr, 0xA1) then pcall(kr, Enum.KeyCode.RightShift) end
		end
		-- Always pulse VirtualUser too: unfocused keypress does not reset Roblox's 20m idle timer.
		didVu = pcall(function()
			local vu = game:GetService("VirtualUser")
			vu:CaptureController()
			vu:ClickButton2(Vector2.new())
		end)
		mlog("ANTI_AFK_TICK rightshift=" .. tostring(didKey) .. " vu=" .. tostring(didVu))
		task.wait(200)
	end
end)
-- ANTI_AFK_END

updateUi()

-- =========================================================== multi-account AFK: staggered auto-start
-- Runs only when the profile/env selects a worker (golden | autoPotatoes | autoBox).
-- It waits for the guard to actually arm, for the local character to exist and for
-- a watchdog remote to be discovered, then runs the exact same guardPreflight()
-- path as a UI click. It never disables or weakens RequireGuardFilter: a refusal
-- leaves the account stopped and logs AUTOSTART_SKIP for the supervisor.
task.spawn(function()
	local okA, errA = xpcall(function()
	local prof = MULTI.profile
	local status = MULTI.status
	local feature = prof.autoStart
	-- QA: profiles with autoEat=true turn on Auto Eat for the overnight session.
	if prof.autoEat == true then
		autoEatConfig.enabled = true
		mlog("AUTO_EAT_PROFILE enabled=true eatBelow=" .. tostring(autoEatConfig.eatBelow))
	end
	-- Anti-idle: a saved rejoin session (written before teleport, or on a real
	-- disconnect) takes precedence over profile autoStart and is resumed after
	-- guard readiness + preflight below. Env kill switches: MIOR_NO_REJOIN /
	-- MIOR_REJOIN_DISABLE (all), MIOR_NO_AUTOSTART / MIOR_NO_REJOIN_RESUME (resume).
	local savedSession = nil
	if rejoin.resumeDisabled then
		local okMaybe, maybe = pcall(rejoin.readSaved)
		if okMaybe and type(maybe) == "table" then
			mlog("REJOIN_RESUME_SKIP feature=" .. tostring(maybe.feature) .. " reason=auto_restart_disabled")
			pcall(rejoin.clear, "auto_restart_disabled")
		end
	else
		local okRead, data, whyRead = pcall(rejoin.readSaved)
		if okRead and type(data) == "table" then
			savedSession = data
			feature = data.feature
			prof.autoStart = feature
			prof.desiredGolden = data.desiredGolden
			status.autoStart = feature
			mlog(string.format(
				"REJOIN_RESUME_WAIT feature=%s desiredGolden=%d produced=%d savedAge=%ds path=%s",
				feature, data.desiredGolden, data.produced, math.max(0, os.time() - (tonumber(data.savedAt) or os.time())), rejoin.path
			))
		else
			local why = tostring(whyRead or "no_file")
			if why ~= "no_file" and why ~= "no_file_api" and why ~= "inactive" then
				mlog("REJOIN_RESUME_SKIP reason=" .. why)
				pcall(rejoin.clear, "invalid_session")
			end
		end
	end
	if feature == "none" then
		status.phase = "manual"
		return
	end
	local waitSeconds = if savedSession then 0 else prof.staggerSeconds + MULTI.nextJitter()
	status.phase = "waiting"
	status.waitSeconds = waitSeconds
	local waitUntil = MULTI.startClock + waitSeconds
	mlog(string.format("AUTOSTART_WAIT user=%s feature=%s desiredGolden=%d wait=%.1fs", MULTI.uid, feature, prof.desiredGolden, waitSeconds))
	while uiStillValid() and os.clock() < waitUntil do
		local left = waitUntil - os.clock()
		task.wait(math.clamp(left, 0.05, 0.5))
	end
	if not uiStillValid() then
		status.phase = "skipped"
		status.reason = "ui_unloaded"
		mlog("AUTOSTART_SKIP feature=" .. feature .. " reason=ui_unloaded")
		return
	end
	-- 1) Bounded readiness wait: guard armed + local character + watchdog remote.
	local readyDeadline = os.clock() + 300
	local ready = false
	local reason = "guard_not_armed"
	while uiStillValid() and os.clock() < readyDeadline do
		local hum, root = getCharacterParts()
		if guardFullyArmed() and hum and root then
			local noGuardServer = (guardActorStatus == "not needed" and guardLinkStatus == "not present" and not guardActorSeen)
			if (not CONFIG.RequireGuardFilter) or noGuardServer or countWatchdogRemotes() > 0 then
				ready = true
				break
			end
			reason = "watchdog_remote_missing"
		elseif hum and root then
			reason = "guard_not_armed"
		else
			reason = "character_unavailable"
		end
		task.wait(1)
	end
	if not uiStillValid() then
		status.phase = "skipped"
		status.reason = "ui_unloaded"
		return
	end
	if not ready then
		status.phase = "skipped"
		status.reason = reason
		mlog(string.format("AUTOSTART_SKIP feature=%s reason=%s actor=%s detail=%s link=%s remotes=%d", feature, reason, tostring(guardActorStatus), tostring(guardActorDetail), tostring(guardLinkStatus), countWatchdogRemotes()))
		if savedSession then
			mlog("REJOIN_RESUME_SKIP feature=" .. feature .. " reason=" .. tostring(reason) .. " (session kept for next boot)")
		end
		return
	end
	local busy = paused or state == "navigating" or state == "interacting" or state == "waiting" or state == "returning" or state == "paused"
	if busy then
		status.phase = "skipped"
		status.reason = "busy:" .. tostring(state)
		mlog("AUTOSTART_SKIP feature=" .. feature .. " reason=busy state=" .. tostring(state))
		return
	end
	-- 2) Full guard preflight (egress hooks, actor re-injection watcher, armed actor,
	--    watchdog remote link). Same function a manual Start calls.
	-- QA: respect CLICK_GUARD (age < 2.0 s): a stagger=0 auto-start can otherwise reach
	-- the controller inside the guard window, be silently refused and still be
	-- reported as started.
	local bootLeft = 2.2 - (os.clock() - guardBootClock)
	if bootLeft > 0 then task.wait(bootLeft) end
	if not uiStillValid() then
		status.phase = "skipped"
		status.reason = "ui_unloaded"
		return
	end
	if not guardPreflight("autostart:" .. feature) then
		status.phase = "skipped"
		status.reason = "preflight_refused"
		mlog("AUTOSTART_SKIP feature=" .. feature .. " reason=preflight_refused err=" .. tostring(lastError))
		if savedSession then
			mlog("REJOIN_RESUME_SKIP feature=" .. feature .. " reason=preflight_refused (session kept for next boot)")
		end
		return
	end
	-- 2b) Saved rejoin session: walk into the claimed garage if the teleport
	--     spawned outside it, then start the same controller and restore Golden's
	--     produced count. Never starts if the guard is not ready (above).
	if savedSession then
		local okResume, whyResume = rejoin.bootResume(savedSession)
		if not okResume then
			status.phase = "skipped"
			status.reason = "rejoin_resume_failed:" .. tostring(whyResume)
			mlog("REJOIN_RESUME_SKIP feature=" .. feature .. " reason=" .. tostring(whyResume) .. " err=" .. tostring(lastError) .. " (session kept for next boot)")
			pcall(updateUi)
			return
		end
		status.phase = "started"
		status.startedAt = os.clock()
		status.reason = "rejoin_resume"
		mlog(string.format(
			"AUTOSTART_STARTED user=%s feature=%s desiredGolden=%d produced=%d state=%s wait=%.1fs resumed=true",
			MULTI.uid, feature, savedSession.desiredGolden, savedSession.produced, tostring(state), waitSeconds
		))
		pcall(updateUi)
		return
	end
	-- 3) Launch the selected existing controller entry point (same as the UI button).
	if feature == "golden" then
		goldenApi.cfg.desired = prof.desiredGolden
		controller.startGoldenFries()
	elseif feature == "autoPotatoes" then
		controller.autoPotatoes()
	elseif feature == "autoBox" then
		controller.autoBoxes()
	end
	-- 4) Report whether the controller accepted the start.
	if state == "error" or state == "idle" then
		status.phase = "skipped"
		status.reason = "start_refused"
		mlog("AUTOSTART_SKIP feature=" .. feature .. " reason=start_refused state=" .. tostring(state) .. " err=" .. tostring(lastError))
	else
		if feature == "golden" and MiorUI.Widgets.goldenToggle then
			pcall(function() MiorUI.Widgets.goldenToggle:Set(true) end)
		end
		status.phase = "started"
		status.startedAt = os.clock()
		status.reason = "none"
		mlog(string.format("AUTOSTART_STARTED user=%s feature=%s desiredGolden=%d state=%s wait=%.1fs", MULTI.uid, feature, prof.desiredGolden, tostring(state), waitSeconds))
		pcall(updateUi)
	end
	end, function(e) return tostring(e) end)
	if not okA then mlog("AUTOSTART_ERR " .. tostring(errA)) end
end)

-- Per-account heartbeat / completion lines for the external supervisor (verbose
-- accounts always; autoStart accounts always so stale detection works). Written to
-- the existing per-user session_notes_<uid>.log, one line per 15 s while loaded.
task.spawn(function()
	local prof = MULTI.profile
	local status = MULTI.status
	if prof.autoStart == "none" and not prof.verbose then return end
	local lastState = "idle"
	while uiStillValid() do
		task.wait(15)
		if not uiStillValid() then break end
		local armed = guardFullyArmed()
		if state ~= lastState then
			if status.phase == "started" then
				if state == "error" then
					status.phase = "error"
					status.reason = tostring(lastError)
					mlog("AUTOSTART_ERROR feature=" .. prof.autoStart .. " err=" .. tostring(lastError))
				elseif state == "idle" then
					status.phase = "finished"
					status.reason = "idle"
					mlog(string.format("AUTOSTART_DONE feature=%s golden=%d/%d boxes=%d farm=%d", prof.autoStart, goldenApi.cfg.produced, prof.desiredGolden, sessionStats.boxes or 0, sessionStats.farmActions or 0))
				end
			end
			lastState = state
		end
		if status.phase == "waiting" and armed then
			status.phase = "armed_waiting"
		end
		mlog(string.format("HEARTBEAT user=%s feature=%s phase=%s state=%s armed=%s golden=%d/%d boxes=%d farm=%d err=%s", MULTI.uid, prof.autoStart, tostring(status.phase), tostring(state), tostring(armed), goldenApi.cfg.produced, prof.desiredGolden, sessionStats.boxes or 0, sessionStats.farmActions or 0, tostring(lastError)))
	end
end)

task.spawn(function()
	task.wait(0.8)
	local lastAntiIdle = os.clock()
	while uiStillValid() do
		if state == "idle" or state == "error" then
			local ok = pcall(refreshStationReport)
			if ok then
				pcall(updateUi)
			end
			if os.clock() - lastAntiIdle >= 600 + MULTI.antiIdleOffset then
				lastAntiIdle = os.clock()
				local hum = getCharacterParts()
				if hum and hum.SeatPart == nil then
					pcall(function()
						hum:Move(Vector3.new(0.05, 0, 0), false)
						task.wait(0.08)
						hum:Move(Vector3.zero, false)
					end)
				end
			end
		end
		task.wait(4 + MULTI.nextIdleExtra())
	end
end)

-- DIAG: poll LoadCheck hook-detection attributes without using MCP
task.spawn(function()
	local rf = game:GetService("ReplicatedFirst")
	local last = ""
	for _ = 1, 300 do
		local lc = rf:FindFirstChild("LoadCheck")
		local now = tostring(lc and lc:GetAttribute("h")) .. "|" .. tostring(lc and lc:GetAttribute("n"))
		if now ~= last then
			pcall(function()
				if type(makefolder) == "function" then pcall(makefolder, "vanguard_recon") end
				appendfile("vanguard_recon/attrs.log", string.format("%.3f %s\n", os.clock(), now))
			end)
			last = now
		end
		task.wait(0.1)
	end
end)
