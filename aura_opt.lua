local VERSION = "1.0"
local BUILD_TAG = "Aura " .. VERSION
local DEFAULT_CFG_URL = "https://translate-russian-ff6002.netlify.app/api/configs"
local DEFAULT_CLIENT_KEY = ""

local function safeService(name)
    local ok, svc = pcall(function() return game:GetService(name) end)
    return ok and svc or nil
end
local function _get(o, k) return o[k] end
local function _set(o, k, v) o[k] = v end
local function _call(o, m, ...) return o[m](o, ...) end
local function _call1(o, m, a) return o[m](o, a) end

local function safeGet(o, k)
    if not o then return nil end
    local ok, v = pcall(_get, o, k)
    return ok and v or nil
end
local function safeSet(o, k, v)
    if o then pcall(_set, o, k, v) end
end
local function safeCall(o, m, ...)
    if not o then return false, nil end
    return pcall(_call, o, m, ...)
end
local function safeFindChild(o, name)
    if not o then return nil end
    local ok, res = pcall(_call1, o, "FindFirstChild", name)
    return ok and res or nil
end
local function safeFindClass(o, cls)
    if not o then return nil end
    local ok, res = pcall(_call1, o, "FindFirstChildOfClass", cls)
    return ok and res or nil
end
local function newInst(cls, props)
    local obj = Instance.new(cls)
    local parent = props and props.Parent
    if props then
        for k, v in pairs(props) do
            if k ~= "Parent" then safeSet(obj, k, v) end
        end
    end
    if parent ~= nil then obj.Parent = parent end
    return obj
end

local Services = {
    Players = safeService("Players"),
    UserInputService = safeService("UserInputService"),
    TweenService = safeService("TweenService"),
    GuiService = safeService("GuiService"),
    SoundService = safeService("SoundService"),
    ContentProvider = safeService("ContentProvider"),
    Stats = safeService("Stats"),
    RunService = safeService("RunService"),
    CoreGui = safeService("CoreGui"),
}

local localPlayer = Services.Players and safeGet(Services.Players, "LocalPlayer") or nil
local USER_ID = localPlayer and safeGet(localPlayer, "UserId") or 0

local function finite(n) return type(n) == "number" and n == n and math.abs(n) < math.huge end
local function roundInt(n) return n >= 0 and math.floor(n + 0.5) or math.ceil(n - 0.5) end
local function wrapDeg(n) return ((n + 180) % 360) - 180 end
local function clampPitch(n) return math.clamp(n, -89, 89) end
local function trimStr(s) return type(s) == "string" and (s:match("^%s*(.-)%s*$") or "") or "" end
local function cloneTbl(t)
    if type(t) ~= "table" then return t end
    local out = {}
    for k, v in pairs(t) do out[k] = cloneTbl(v) end
    return out
end
local function nowTime()
    if type(globals) == "table" and type(globals.realtime) == "function" then
        local ok, r = pcall(globals.realtime)
        if ok and finite(r) then return r end
    end
    return os.clock and os.clock() or 0
end
local _cachedHttpFn = false
local function resolveHttpRequest()
    if _cachedHttpFn ~= false then return _cachedHttpFn end
    local candidates = {
        request,
        http_request,
        type(http) == "table" and http.request or nil,
        type(client) == "table" and client.request or nil,
        type(syn) == "table" and syn.request or nil,
    }
    for i = 1, #candidates do
        if type(candidates[i]) == "function" then
            _cachedHttpFn = candidates[i]
            return _cachedHttpFn
        end
    end
    _cachedHttpFn = nil
    return nil
end
local function curTick()
    if type(globals) == "table" and type(globals.tickcount) == "function" then
        local ok, tc = pcall(globals.tickcount)
        if ok and finite(tc) then return tc end
    end
    return math.floor(nowTime() * 64)
end
local function screenDims()
    if type(render) == "table" and type(render.screen_size) == "function" then
        local ok, w, h = pcall(render.screen_size)
        if ok and finite(w) and finite(h) and w > 0 and h > 0 then return w, h end
    end
    local cam = workspace and safeGet(workspace, "CurrentCamera")
    local vp = cam and safeGet(cam, "ViewportSize")
    if vp and finite(vp.X) and finite(vp.Y) and vp.X > 0 and vp.Y > 0 then return vp.X, vp.Y end
    return 1280, 720
end
local function getGuiParent()
    if localPlayer then
        local pg = safeFindClass(localPlayer, "PlayerGui") or safeFindChild(localPlayer, "PlayerGui")
        if pg then return pg end
    end
    return Services.CoreGui
end
local function keyHeld(k)
    if type(k) ~= "string" or k == "" or k == "None" then return false end
    if type(input) == "table" and type(input.is_typing) == "function" and input.is_typing() then return false end
    if type(input) == "table" and type(input.is_key_down) == "function" then
        local ok, v = pcall(input.is_key_down, k)
        return ok and v == true
    end
    return false
end
local function resolvePlayer(target)
    if target == nil then return nil end
    if type(target) == "number" and type(entity) == "table" and type(entity.get_players) == "function" then
        local ok, list = pcall(entity.get_players, false)
        if ok and type(list) == "table" then
            for i = 1, #list do
                local p = list[i]
                if type(entity.get_player_slot) == "function" then
                    local okS, sl = pcall(entity.get_player_slot, p)
                    if okS and sl == target then return p end
                end
            end
        end
        return nil
    elseif type(target) == "string" and Services.Players then
        return safeFindChild(Services.Players, target)
    end
    return target
end
local _reportedErrs = {}
local function safeRun(tag, fn, ...)
    local ok, res = pcall(fn, ...)
    if not ok then
        if not _reportedErrs[tag] then
            _reportedErrs[tag] = true
            warn("[Aura Error][" .. tostring(tag) .. "] " .. tostring(res))
        end
        return false, nil
    end
    return true, res
end
local function pcall1(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, res = pcall(fn, ...)
    return ok and res or nil
end

local SHOT_CACHE_SECONDS = 8

local function pruneShotEntries(entries, now)
    for key, entry in pairs(entries) do
        if now >= entry.expiresAt then entries[key] = nil end
    end
end

local function takeShotEntry(entries, id, now)
    if not id then return nil end
    local key = tostring(id)
    local entry = entries[key]
    entries[key] = nil
    if entry and now < entry.expiresAt then return entry end
    return nil
end

local function playerKeyAndNameRaw(target)
    local p = resolvePlayer(target)
    if p and type(p) ~= "number" and type(p) ~= "string" then
        local uid = safeGet(p, "UserId")
        local nm = safeGet(p, "Name")
        if finite(uid) and uid > 0 then return "u:" .. tostring(uid), tostring(nm or "Target"), p end
        local slot = type(entity) == "table" and pcall1(entity.get_player_slot, p) or nil
        local key = slot and ("s:" .. tostring(slot)) or ("n:" .. tostring(nm or p))
        return key, tostring(nm or "Target"), p
    end
    if type(target) == "number" then return "s:" .. tostring(target), "Slot #" .. tostring(target), nil end
    return tostring(target), tostring(target), nil
end
local _keyCache = setmetatable({}, { __mode = "k" })
local function playerKeyAndName(target)
    local tt = type(target)
    if target ~= nil and tt ~= "number" and tt ~= "string" then
        local c = _keyCache[target]
        if c then return c[1], c[2], c[3] end
        local k, n, p = playerKeyAndNameRaw(target)
        if type(k) == "string" and k:sub(1, 2) == "u:" then _keyCache[target] = { k, n, p } end
        return k, n, p
    end
    return playerKeyAndNameRaw(target)
end
local function toVec3(a, b, c)
    if a == nil then return nil end
    if typeof and typeof(a) == "Vector3" then return a end
    if finite(a) and finite(b) and finite(c) then return Vector3.new(a, b, c) end
    if type(a) ~= "number" then
        local x = safeGet(a, "X") or safeGet(a, "x")
        local y = safeGet(a, "Y") or safeGet(a, "y")
        local z = safeGet(a, "Z") or safeGet(a, "z")
        if finite(x) and finite(y) and finite(z) then return Vector3.new(x, y, z) end
        if type(a) == "table" and finite(a[1]) and finite(a[2]) and finite(a[3]) then
            return Vector3.new(a[1], a[2], a[3])
        end
    end
    return nil
end
local function getHeadOrEyePos(p)
    if not p then return nil end
    if type(entity) == "table" and type(entity.get_player_hitbox_position) == "function" then
        local okH, a, b, c = pcall(entity.get_player_hitbox_position, p, "head")
        local v = okH and toVec3(a, b, c) or nil
        if v then return v end
    end
    if type(entity) == "table" and type(entity.get_player_position) == "function" then
        local okP, a, b, c = pcall(entity.get_player_position, p)
        local v = okP and toVec3(a, b, c) or nil
        if v then return v + Vector3.new(0, 1.5, 0) end
    end
    return nil
end
local function getEyePos()
    if type(client) == "table" and type(client.eye_position) == "function" then
        local okE, a, b, c = pcall(client.eye_position)
        local v = okE and toVec3(a, b, c) or nil
        if v then return v end
    end
    return getHeadOrEyePos(localPlayer)
end

local _fastTick = nil
local function tickNow() return _fastTick or curTick() end
local function beginFrame() _fastTick = curTick() end
local function endFrame() _fastTick = nil end

local _getHeadRaw = getHeadOrEyePos
local _headTick, _headCache = nil, setmetatable({}, { __mode = "k" })
getHeadOrEyePos = function(p)
    if p == nil then return nil end
    local tc = tickNow()
    if _headTick ~= tc then _headTick = tc; table.clear(_headCache) end
    local v = _headCache[p]
    if v == nil then
        v = _getHeadRaw(p) or false
        _headCache[p] = v
    end
    return v or nil
end

-- resolvePlayer(slot) scanned every player with an API call each time; the slot -> player
-- map is now built once per tick, on the first lookup.
local _resolvePlayerRaw = resolvePlayer
local _slotTick, _slotMap = nil, {}
resolvePlayer = function(target)
    if type(target) ~= "number" then return _resolvePlayerRaw(target) end
    if type(entity) ~= "table" or type(entity.get_players) ~= "function" then return nil end
    local tc = tickNow()
    if _slotTick ~= tc then
        _slotTick = tc
        table.clear(_slotMap)
        local ok, list = pcall(entity.get_players, false)
        if ok and type(list) == "table" and type(entity.get_player_slot) == "function" then
            for i = 1, #list do
                local okS, sl = pcall(entity.get_player_slot, list[i])
                if okS and sl ~= nil and sl == sl and _slotMap[sl] == nil then _slotMap[sl] = list[i] end
            end
        end
    end
    return _slotMap[target]
end

local _aliveTick, _aliveCache = nil, setmetatable({}, { __mode = "k" })
local function aliveCached(e)
    if e == nil or type(entity) ~= "table" or type(entity.is_alive) ~= "function" then return false, nil end
    local tc = tickNow()
    if _aliveTick ~= tc then _aliveTick = tc; table.clear(_aliveCache) end
    local v = _aliveCache[e]
    if v == nil then
        local ok, al = pcall(entity.is_alive, e)
        v = ok and (al == true and 1 or 0) or -1
        _aliveCache[e] = v
    end
    if v == -1 then return false, nil end
    return true, v == 1
end

local _getEyePosRaw = getEyePos
local _eyeTick, _eyeVal = nil, nil
getEyePos = function()
    local tc = tickNow()
    if _eyeTick ~= tc then _eyeTick, _eyeVal = tc, _getEyePosRaw() end
    return _eyeVal
end

local _enTick, _enList = nil, nil
local function getEnemiesCached()
    local tc = tickNow()
    if _enTick == tc then return _enList end
    _enTick, _enList = tc, nil
    if type(entity) == "table" and type(entity.get_enemies) == "function" then
        local ok, list = pcall(entity.get_enemies)
        if ok and type(list) == "table" then _enList = list end
    end
    return _enList
end

-- rage.get_target is read by several modules; one call per tick is enough.
local getRageTargetCached
do
    local cacheTick, cacheVal = nil, nil
    getRageTargetCached = function()
        local tc = tickNow()
        if cacheTick == tc then return cacheVal end
        cacheTick, cacheVal = tc, nil
        if type(rage) == "table" and type(rage.get_target) == "function" then
            local ok, t = pcall(rage.get_target)
            if ok then cacheVal = t end
        end
        return cacheVal
    end
end

-- Thompson-sampling helpers, shared by the AI resolver and AI anti-aim.
local function randNormal()
    local u = math.max(math.random(), 1e-9)
    return math.sqrt(-2 * math.log(u)) * math.cos(2 * math.pi * math.random())
end

-- Marsaglia-Tsang gamma sampler.
local function randGamma(k)
    if k < 1 then return randGamma(k + 1) * math.random() ^ (1 / k) end
    local d = k - 1 / 3
    local c = 1 / math.sqrt(9 * d)
    while true do
        local x, v
        repeat
            x = randNormal()
            v = 1 + c * x
        until v > 0
        v = v * v * v
        local u = math.max(math.random(), 1e-12)
        if u < 1 - 0.0331 * x ^ 4 or math.log(u) < 0.5 * x * x + d * (1 - v + math.log(v)) then
            return d * v
        end
    end
end

local function randBeta(a, b)
    local x = randGamma(a)
    return x / (x + randGamma(b))
end

local Perf = {
    tick = 0, paint = 0, res = 0, rage = 0, aa = 0, peek = 0,
    clear = 0, r3d = 0, fx = 0, chams = 0, hud = 0, draws3d = 0, budget3d = 220,
    tickPeak = 0, paintPeak = 0, tickPeakCur = 0, paintPeakCur = 0, peakResetAt = 0,
}

local AA_STATES = {"Global", "Standing", "Moving", "Slow", "Crouching", "Crouch moving", "Air", "Air crouch"}
local RES_MODES = {"Adaptive", "AI", "Anim + Wall", "Brute-force", "Native+"}
local RES_PITCH = {"Auto", "Brute", "Down", "Up", "Zero", "Off"}
local AA_PITCH = {"Fixed", "Switch", "Jitter", "Random", "Off"}
local AA_YAW_BASE = {"camera", "at_targets", "world"}
local AA_YAW_MOD = {"Off", "Center", "3-Way", "5-Way", "Spin", "Sway", "Random", "Sequence", "Sine"}
local AA_ROLL_MOD = {"Off", "Static", "Follow Inv", "Opposite Inv", "Jitter", "Sway"}
local AA_FAKEPITCH = {"Off", "Down", "Up", "Zero", "Custom", "Jitter"}
local AA_DESYNC_MOD = {"Limits", "Explicit"}
local AA_INVERTER = {"Left", "Right", "Alternate", "Timed"}
local DEF_TRIGGERS = {"Manual", "On shot", "Charged", "Auto Peek"}
local CHAM_MATS = {"Solid", "Flat", "Glow", "Wireframe", "Glass", "ForceField", "Neon", "Metalic", "Bubble", "Pulse"}
local CHAM_COLORS = {
    Aura = Color3.fromRGB(115, 175, 255),
    Emerald = Color3.fromRGB(95, 225, 145),
    Crimson = Color3.fromRGB(240, 82, 98),
    Amber = Color3.fromRGB(250, 188, 66),
    Violet = Color3.fromRGB(172, 125, 255),
    Cyan = Color3.fromRGB(85, 225, 255),
    White = Color3.fromRGB(240, 244, 252),
}
local CHAM_COLOR_NAMES = {"Accent", "Aura", "Emerald", "Crimson", "Amber", "Violet", "Cyan", "White"}
local CHINA_HAT_COLORS = {"Original", table.unpack(CHAM_COLOR_NAMES)}
local VIEWMODEL_COLORS = {"Original", "Graphite", table.unpack(CHAM_COLOR_NAMES)}
local VIEWMODEL_MATERIALS = {"Matte", "Metal", "Neon"}
local function buildChamsPaletteList()
    local out = {"Off"}
    local raw = nil
    if type(chams) == "table" then
        if type(chams.get_palettes) == "function" then
            local okP, res = pcall(chams.get_palettes)
            if okP and type(res) == "table" then raw = res end
        end
        if not raw and type(chams.palettes) == "table" then raw = chams.palettes end
    end
    if type(raw) == "table" then
        local seen = { Off = true }
        for _, v in ipairs(raw) do
            if type(v) == "string" and v ~= "" and not seen[v] then
                seen[v] = true
                out[#out + 1] = v
            end
        end
    end
    return out
end
local CHAM_PALETTES = buildChamsPaletteList()
local function buildSoundPresetList()
    local out, seen = {}, {}
    local function add(n)
        if type(n) == "string" and n ~= "" and not seen[n] then
            seen[n] = true
            out[#out + 1] = n
        end
    end
    for _, n in ipairs({ "skeet", "gamesense", "neverlose", "fatality", "bell", "rust" }) do add(n) end
    if type(sounds) == "table" and type(sounds.get_hitsound_names) == "function" then
        local okN, list = pcall(sounds.get_hitsound_names)
        if okN and type(list) == "table" then
            for i = 1, #list do add(list[i]) end
        end
    end
    for _, n in ipairs({
        "skeet", "neverlose", "fatality", "bell", "bubble", "pop", "ding", "sparkle",
        "laser", "bip", "punch", "crack", "bite", "bonk", "arcade", "metallic",
        "zap", "click", "coin", "glass", "retro", "hit",
    }) do add(n) end
    return out
end
local SOUND_PRESETS = buildSoundPresetList()
local LOCAL_PART_STYLES = { "Orbit", "Snow", "Vortex", "Embers", "Starfield" }
local HIT_PART_STYLES = { "Burst", "Sparks", "Shockwave", "Headburst" }
local PARTICLE_COLORS = { "Accent", "Rainbow", "Cyber", "Fire", "Ice", "Gold" }
local WING_STYLES = { "Angel", "Demon", "Cyber", "Crystal" }
local JET_FLAMES = { "Fire", "Ice", "Accent", "Rainbow" }
local TRAIL_POS = { "Feet", "Body" }
local KILL_FX_STYLES = { "Lightning", "Soul", "Both" }
local CLANTAG_PRESETS = {"Aura", "Penablox", "Gamesense", "Neverlose", "Custom"}
local CLANTAG_ANIMS = {"marquee", "typewriter", "static", "flash", "glitch", "pulse", "wave", "scramble", "reverse", "blink", "bounce"}
local KILL_SAY_LINES = {
    "1",
    "sit down",
    "aura.lua",
    "predict issue",
    "clean tap",
    "resolved",
}

local ACCENTS = {
    Aura = Color3.fromRGB(115, 175, 255),
    Emerald = Color3.fromRGB(95, 225, 145),
    Crimson = Color3.fromRGB(240, 82, 98),
    Amber = Color3.fromRGB(250, 188, 66),
    Violet = Color3.fromRGB(172, 125, 255),
}
local ACCENT_NAMES = {"Aura", "Emerald", "Crimson", "Amber", "Violet"}

local function defaultProfile()
    return {
        enabled = false,
        pitchMode = "Fixed", pitchA = -89, pitchB = 89, pitchStep = 4,
        yawBase = "at_targets", yawOffset = 180, yawMode = "Center", yawAmp = 28, yawStep = 3, spinSpeed = 8,
        yawSeq = "-30, 30, 0", sineHz = 3,
        rollMode = "Off", rollAmount = 0, rollStep = 4,
        fakePitchMode = "Off", fakePitchA = -70, fakePitchB = 70, fakePitchOff = 0, fakePitchStep = 4,
        desyncMode = "Limits", left = 86, right = 86, real = -86, fake = 86,
        inverter = "Alternate", desyncStep = 3, invMs = 150, invRand = 10,
        freestanding = true,
        fakeLag = true, lagLimit = 14, lagVar = 10,
        defensive = {
            enabled = false, trigger = "Charged", duration = 5, cooldown = 32,
            pitchMode = "Switch", pitchA = 89, pitchB = -89,
            yawOffset = 180, yawAmp = 120, step = 1,
            rollAmount = 100, fakePitch = true,
            shift = true, shiftTicks = 12, flush = true, teleport = true,
        },
    }
end

local function defaultSettings()
    local profiles = {}
    for i = 1, #AA_STATES do profiles[AA_STATES[i]] = defaultProfile() end
    profiles.Global.enabled = true
    return {
        resolver = {
            enabled = true,
            mode = "Adaptive",
            pitchMode = "Auto",
            baimAfter = 3,
            cycleAfter = 1,
            safePoints = true,
            defensiveHold = true,
            dtHold = true,
            memorySec = 15,
        },
        rage = {
            enabled = true,
            minDmgKey = "C", minDmgMode = "Toggle", minDmgVal = 5,
            airOverride = true, airDmg = 20, airHc = 40,
            lethalBaim = true, lethalHp = 45,
            forceBaimKey = "B", forceBaimMode = "Toggle",
            forceSafeKey = "V", forceSafeMode = "Toggle",
            wallbangGate = true, minWallbangDmg = 18, wbLethal = true, wbOnlyLethal = false, wbHc = 0,
            aiPeek = false, aiPeekKey = "None", aiPeekRange = 6, aiPeekPoints = 4, aiPeekMinDmg = 25,
            aiPeekBody = true, aiPeekDT = true, aiPeekReturnMs = 120, aiPeekShow = true,
        },
        aa = {
            enabled = false,
            slowSpeed = 6,
            hysteresis = 3,
            showFake = false,
            respectManual = true,
            manualLeftKey = "Z", manualRightKey = "X", manualBackKey = "None",
            defensiveKey = "Q",
            airFreeze = false, airFreezeKey = "F", airFreezeChoke = 14,
            airFreezeShift = true, airFreezeTeleport = true,
            antiBrute = true, abMode = "Flip + vary", abReset = 8,
            aiAA = false, aiHold = 6, antiRes = false, antiResSides = true,
            profiles = profiles,
        },
        visuals = {
            watermark = true,
            keybinds = true,
            indicators = true,
            arrows = true,
            peekBanner = true,
            hitmarker = true,
            logs = true,
            customScope = true,
            aspect = 100,
            r3dTarget = true,
            r3dServerHead = false,
            r3dTracers = true,
            r3dMissTracers = true,
            r3dRings = true,
            r3dPred = true,
            predTicks = 14,
            chams = false,
            chamsMat = "Glow",
            chamsVis = "Accent",
            chamsVisTrans = 12,
            chamsOccMat = "Wireframe",
            chamsOccCol = "Crimson",
            chamsOccTrans = 35,
            chamsPalette = "Off",
            chamsHealth = true,
            chamsPlist = true,
            hitChams = true,
            localChams = false,
            localChamsMat = "ForceField",
            localChamsCol = "Accent",
            localChamsTrans = 25,
            defChams = true,
            viewmodelChams = false,
            viewmodelArmsColor = "Graphite",
            viewmodelWeaponColor = "Accent",
            viewmodelMaterial = "Matte",
            viewmodelName = "",
            localParticles = false,
            localPartStyle = "Orbit",
            localPartColor = "Accent",
            localPartCount = 16,
            localPartRadius = 4,
            hitParticles = true,
            hitPartStyle = "Burst",
            hitPartColor = "Accent",
            hitPartCount = 14,
            wings = false,
            wingStyle = "Angel",
            wingColor = "Accent",
            wingScale = 100,
            wingSpeed = 100,
            wingOutline = true,
            chinaHat = false,
            chinaHatColor = "Original",
            jetpack = false, jetScale = 100, jetFlame = "Fire",
            trail = false, trailLife = 60, trailWidth = 3, trailColor = "Accent", trailPos = "Feet",
            killFx = true, killFxStyle = "Both", killFxColor = "Accent", killFxFlash = true, killFxSound = true,
        },
        misc = {
            overrideHitSnd = false, hitPreset = "skeet", hitCustomId = "", hitVol = 100, hitPitch = 100,
            overrideKillSnd = false, killPreset = "neverlose", killVol = 100,
            spatialHitSnd = false,
            killSay = false,
            chatCmds = false,
            noclip = false, noclipKey = "N", noclipMode = "Toggle",
            clantag = false, clantagPreset = "Aura", clantagCustom = "aura.lua", clantagAnim = "marquee", clantagSpeed = 300,
            perfMode = false, autoPerf = true, clear3d = true,
        },
    }
end

local function mergeTable(dst, src)
    if type(dst) ~= "table" or type(src) ~= "table" then return dst end
    for k, dv in pairs(dst) do
        local sv = src[k]
        if type(dv) == "table" then
            if type(sv) == "table" then mergeTable(dv, sv) end
        elseif type(sv) == type(dv) then
            dst[k] = sv
        end
    end
    return dst
end

local sanitizeSettings
do
    local KEY_MODES = {"Toggle", "Hold"}
    local AB_MODES = {"Flip side", "Flip + vary"}
    local DEF_PITCH = {"Fixed", "Switch", "Random"}
    local HIT_PRESET_OPTS = {"Custom", table.unpack(SOUND_PRESETS)}

    local SETTINGS_RULES = {
        resolver = {
            enums = { mode = RES_MODES, pitchMode = RES_PITCH },
            ranges = { baimAfter = {0, 6}, cycleAfter = {1, 5}, memorySec = {3, 60} },
        },
        rage = {
            enums = { minDmgMode = KEY_MODES, forceBaimMode = KEY_MODES, forceSafeMode = KEY_MODES },
            ranges = {
                minDmgVal = {1, 120}, airDmg = {1, 120}, airHc = {0, 100}, lethalHp = {5, 100}, minWallbangDmg = {1, 100}, wbHc = {0, 100},
                aiPeekRange = {2, 12}, aiPeekPoints = {2, 6}, aiPeekMinDmg = {1, 120}, aiPeekReturnMs = {0, 500},
            },
        },
        aa = {
            enums = { abMode = AB_MODES },
            ranges = { slowSpeed = {0, 30}, hysteresis = {1, 12}, airFreezeChoke = {1, 14}, abReset = {0, 30}, aiHold = {2, 20} },
        },
        visuals = {
            enums = {
                chamsMat = CHAM_MATS, chamsVis = CHAM_COLOR_NAMES, chamsOccMat = CHAM_MATS, chamsOccCol = CHAM_COLOR_NAMES,
                chamsPalette = CHAM_PALETTES, localChamsMat = CHAM_MATS, localChamsCol = CHAM_COLOR_NAMES,
                viewmodelArmsColor = VIEWMODEL_COLORS, viewmodelWeaponColor = VIEWMODEL_COLORS, viewmodelMaterial = VIEWMODEL_MATERIALS,
                localPartStyle = LOCAL_PART_STYLES, localPartColor = PARTICLE_COLORS,
                hitPartStyle = HIT_PART_STYLES, hitPartColor = PARTICLE_COLORS,
                wingStyle = WING_STYLES, wingColor = PARTICLE_COLORS, chinaHatColor = CHINA_HAT_COLORS,
                jetFlame = JET_FLAMES, trailColor = PARTICLE_COLORS, trailPos = TRAIL_POS,
                killFxStyle = KILL_FX_STYLES, killFxColor = PARTICLE_COLORS,
            },
            ranges = {
                predTicks = {4, 32}, aspect = {40, 100}, chamsVisTrans = {0, 95}, chamsOccTrans = {0, 95}, localChamsTrans = {0, 95},
                localPartCount = {6, 32}, localPartRadius = {2, 10}, hitPartCount = {6, 28},
                wingScale = {50, 180}, wingSpeed = {0, 250}, jetScale = {50, 160}, trailLife = {20, 250}, trailWidth = {1, 8},
            },
        },
        misc = {
            enums = { hitPreset = HIT_PRESET_OPTS, killPreset = SOUND_PRESETS, clantagPreset = CLANTAG_PRESETS, clantagAnim = CLANTAG_ANIMS, noclipMode = KEY_MODES },
            ranges = { hitVol = {10, 300}, hitPitch = {50, 200}, killVol = {10, 300}, clantagSpeed = {100, 1000} },
        },
    }
    local PROFILE_RULES = {
        enums = {
            pitchMode = AA_PITCH, yawBase = AA_YAW_BASE, yawMode = AA_YAW_MOD, rollMode = AA_ROLL_MOD,
            fakePitchMode = AA_FAKEPITCH, desyncMode = AA_DESYNC_MOD, inverter = AA_INVERTER,
        },
        ranges = {
            pitchA = {-89, 89}, pitchB = {-89, 89}, pitchStep = {1, 32},
            yawOffset = {-180, 180}, yawAmp = {0, 180}, yawStep = {1, 32}, spinSpeed = {-30, 30}, sineHz = {1, 20},
            rollAmount = {-100, 100}, rollStep = {1, 32},
            fakePitchA = {-70, 70}, fakePitchB = {-70, 70}, fakePitchOff = {-20, 20}, fakePitchStep = {1, 32},
            left = {0, 86}, right = {0, 86}, real = {-86, 86}, fake = {-86, 86},
            desyncStep = {1, 32}, invMs = {30, 1000}, invRand = {0, 50}, lagLimit = {0, 14}, lagVar = {0, 100},
        },
    }
    local DEFENSIVE_RULES = {
        enums = { trigger = DEF_TRIGGERS, pitchMode = DEF_PITCH },
        ranges = {
            duration = {1, 16}, cooldown = {0, 256}, pitchA = {-89, 89}, pitchB = {-89, 89},
            yawOffset = {-180, 180}, yawAmp = {0, 180}, step = {1, 16}, rollAmount = {-100, 100}, shiftTicks = {1, 14},
        },
    }

    local function applyRules(tbl, rules, defaults)
        for k, list in pairs(rules.enums) do
            if not table.find(list, tbl[k]) then tbl[k] = defaults[k] end
        end
        for k, r in pairs(rules.ranges) do
            local v = tbl[k]
            if not finite(v) then v = defaults[k] end
            tbl[k] = math.clamp(roundInt(v), r[1], r[2])
        end
    end

    function sanitizeSettings(raw)
        local out = defaultSettings()
        if type(raw) == "table" then mergeTable(out, raw) end
        local def = defaultSettings()
        for section, rules in pairs(SETTINGS_RULES) do applyRules(out[section], rules, def[section]) end
        local defProf = defaultProfile()
        for _, state in ipairs(AA_STATES) do
            local p = out.aa.profiles[state]
            applyRules(p, PROFILE_RULES, defProf)
            applyRules(p.defensive, DEFENSIVE_RULES, defProf.defensive)
            p.yawSeq = trimStr(p.yawSeq):sub(1, 96)
        end
        local v, m = out.visuals, out.misc
        v.viewmodelName = trimStr(v.viewmodelName)
        m.hitCustomId = trimStr(m.hitCustomId):sub(1, 64)
        m.clantagCustom = m.clantagCustom:sub(1, 32)
        out.aa.profiles.Global.enabled = true
        return out
    end
end

local Settings = defaultSettings()
-- autoPerf is switched by Visuals.paint when FPS stays low (misc.autoPerf).
local autoPerf = false
local function perfOn() return autoPerf or Settings.misc.perfMode == true end
local alive = true
local Resolver, RageCtrl, AntiAim, Visuals, AudioChat, ConfigMgr = {}, {}, {}, {}, {}, {}
local AiPeek = {}
local Noclip = { active = false }

do
    local DB_KEY = "aura.v1.library." .. tostring(USER_ID)
    local PREF_KEY = "aura.v1.prefs." .. tostring(USER_ID)
    local b64chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
    local ruMap = {
        ["й"]="q",["ц"]="w",["у"]="e",["к"]="r",["е"]="t",["н"]="y",["г"]="u",["ш"]="i",["щ"]="o",["з"]="p",["х"]="[",["ъ"]="]",
        ["ф"]="a",["ы"]="s",["в"]="d",["а"]="f",["п"]="g",["р"]="h",["о"]="j",["л"]="k",["д"]="l",["ж"]=";",["э"]="'",
        ["я"]="z",["ч"]="x",["с"]="c",["м"]="v",["и"]="b",["т"]="n",["ь"]="m",["б"]=",",["ю"]=".",["ё"]="`",
        ["Й"]="Q",["Ц"]="W",["У"]="E",["К"]="R",["Е"]="T",["Н"]="Y",["Г"]="U",["Ш"]="I",["Щ"]="O",["З"]="P",["Х"]="{",["Ъ"]="}",
        ["Ф"]="A",["Ы"]="S",["В"]="D",["А"]="F",["П"]="G",["Р"]="H",["О"]="J",["Л"]="K",["Д"]="L",["Ж"]=":",["Э"]="\"",
        ["Я"]="Z",["Ч"]="X",["С"]="C",["М"]="V",["И"]="B",["Т"]="N",["Ь"]="M",["Б"]="<",["Ю"]=">",["Ё"]="~",
    }

    ConfigMgr.library = { sets = {}, autoload = nil, last = nil, stamps = {} }
    ConfigMgr.loadedName = nil
    ConfigMgr.prefs = { lang = "ru", accent = "Aura", menuKey = "RightShift", winX = -1, winY = -1, cloudUrl = "" }
    ConfigMgr.status = "Local ready"
    ConfigMgr.cloudStatus = "Syncing..."
    ConfigMgr.cloudOk = false
    ConfigMgr.maxCloudSlots = 8
    ConfigMgr.onCloudUpdated = nil

    local function encodeJson(v)
        if type(json) == "table" and type(json.stringify) == "function" then
            local ok, s = pcall(json.stringify, v)
            if ok and type(s) == "string" then return s end
        end
        return nil
    end
    local function decodeJson(s)
        if type(s) ~= "string" or s == "" then return nil end
        if type(json) == "table" and type(json.parse) == "function" then
            local ok, v = pcall(json.parse, s)
            if ok and type(v) == "table" then return v end
        end
        return nil
    end
    -- Table-driven base64: the old bit-string version froze the game for a moment on every
    -- cloud save/load (all configs are encoded or decoded at once).
    local b64Enc, b64Dec = {}, {}
    for i = 1, #b64chars do
        b64Enc[i - 1] = b64chars:sub(i, i)
        b64Dec[b64chars:byte(i)] = i - 1
    end
    local function b64Encode(data)
        local out = {}
        for i = 1, #data, 3 do
            local a, b, c = data:byte(i, i + 2)
            local v = a * 65536 + (b or 0) * 256 + (c or 0)
            out[#out + 1] = b64Enc[math.floor(v / 262144) % 64] .. b64Enc[math.floor(v / 4096) % 64]
                .. (b and b64Enc[math.floor(v / 64) % 64] or "=") .. (c and b64Enc[v % 64] or "=")
        end
        return table.concat(out)
    end
    local function b64Decode(data)
        local out, acc, bits = {}, 0, 0
        for i = 1, #data do
            local v = b64Dec[data:byte(i)]
            if v then
                acc, bits = acc * 64 + v, bits + 6
                if bits >= 8 then
                    bits = bits - 8
                    local p = 2 ^ bits
                    out[#out + 1] = string.char(math.floor(acc / p))
                    acc = acc % p
                end
            end
        end
        return table.concat(out)
    end
    local function cleanCfgName(name)
        if type(name) ~= "string" then return nil end
        local s = trimStr(name):gsub("[%z\1-\31\127]", ""):sub(1, 32)
        return s ~= "" and s or nil
    end
    local function diffTable(val, base)
        if type(val) ~= "table" then
            if val ~= base then return val end
            return nil
        end
        local out = {}
        for k, v in pairs(val) do
            local bv = (type(base) == "table") and base[k] or nil
            local d = diffTable(v, bv)
            if d ~= nil then out[k] = d end
        end
        return next(out) ~= nil and out or nil
    end

    function ConfigMgr.getCloudUrl()
        local custom = trimStr(ConfigMgr.prefs.cloudUrl or "")
        if custom ~= "" then return custom end
        return trimStr(DEFAULT_CFG_URL)
    end

    function ConfigMgr.savePrefs()
        if type(database) == "table" and type(database.write) == "function" then
            pcall(database.write, PREF_KEY, ConfigMgr.prefs)
            if type(database.flush) == "function" then pcall(database.flush) end
        end
    end

    function ConfigMgr.loadPrefs()
        if type(database) == "table" and type(database.read) == "function" then
            local ok, p = pcall(database.read, PREF_KEY)
            if ok and type(p) == "table" then mergeTable(ConfigMgr.prefs, p) end
        end
    end

    local function persistLibrary()
        if type(database) == "table" and type(database.write) == "function" then
            pcall(database.write, DB_KEY, ConfigMgr.library)
            if type(database.flush) == "function" then pcall(database.flush) end
        end
    end

    function ConfigMgr.loadLocal()
        ConfigMgr.loadPrefs()
        if type(database) == "table" and type(database.read) == "function" then
            local ok, lib = pcall(database.read, DB_KEY)
            if ok and type(lib) == "table" and type(lib.sets) == "table" then
                ConfigMgr.library.sets = lib.sets
                ConfigMgr.library.autoload = lib.autoload
                ConfigMgr.library.last = lib.last
                ConfigMgr.library.stamps = type(lib.stamps) == "table" and lib.stamps or {}
            end
        end
        if not next(ConfigMgr.library.sets) then
            ConfigMgr.library.sets["Default"] = defaultSettings()
            ConfigMgr.library.last = "Default"
            persistLibrary()
        end
        -- Configs saved before timestamps existed get stamp 0: older than any new save,
        -- but still pushed once so the cloud copy gets rewritten.
        for nm in pairs(ConfigMgr.library.sets) do
            if ConfigMgr.library.stamps[nm] == nil then ConfigMgr.library.stamps[nm] = 0 end
        end
        local initName = ConfigMgr.library.autoload or ConfigMgr.library.last
        if initName and ConfigMgr.library.sets[initName] then
            Settings = sanitizeSettings(ConfigMgr.library.sets[initName])
            ConfigMgr.loadedName = initName
            ConfigMgr.status = "Loaded: " .. initName
        end
    end

    function ConfigMgr.list()
        local out = {}
        for k in pairs(ConfigMgr.library.sets) do out[#out + 1] = k end
        table.sort(out)
        return out
    end

    function ConfigMgr.exportCode(name, src)
        local target = src or (name and ConfigMgr.library.sets[name]) or Settings
        local diff = diffTable(sanitizeSettings(target), defaultSettings()) or {}
        local stamp = (not src and name) and ConfigMgr.library.stamps[name] or nil
        local payload = encodeJson({ kind = "aura", version = 1, n = cleanCfgName(name) or "Aura", t = stamp, d = diff })
        if not payload then return nil end
        return "AU1:" .. b64Encode(payload)
    end

    function ConfigMgr.importCode(code)
        if type(code) ~= "string" or #code > 180000 then return false, "Invalid code" end
        code = trimStr(code)
        if code:sub(1, 1) ~= "{" then
            code = trimStr(code:gsub('^["\'`]+', ""):gsub('["\'`]+$', ""))
        end
        local mapped = (code:gsub("[\192-\255][\128-\191]*", ruMap))
        if code:sub(1, 4) == "AU1:" or mapped:sub(1, 4) == "AU1:" then
            code = mapped
        end
        local body = code:match("^AU1:(.+)$") or code
        local rawJson = body:sub(1, 1) == "{" and body or b64Decode(body)
        local tbl = decodeJson(rawJson)
        if type(tbl) ~= "table" or tbl.kind == "antiresolver" then return false, "Invalid code" end
        if tbl.kind ~= nil and tbl.kind ~= "aura" then return false, "Foreign config format" end
        local data = type(tbl.d) == "table" and tbl.d or tbl
        local nm = cleanCfgName(tbl.n) or "Imported"
        local stamp = tonumber(tbl.t)
        return true, sanitizeSettings(data), nm, (stamp and finite(stamp)) and stamp or nil
    end

    function ConfigMgr.importAsNew(code)
        local ok, cfg, nm = ConfigMgr.importCode(code)
        if not ok then return false, cfg end
        if #ConfigMgr.list() >= ConfigMgr.maxCloudSlots then
            return false, "Max " .. tostring(ConfigMgr.maxCloudSlots) .. " configs"
        end
        local base, name, n = nm:sub(1, 28), nm, 1
        while ConfigMgr.library.sets[name] do
            n = n + 1
            name = base .. " " .. tostring(n)
        end
        ConfigMgr.library.sets[name] = cfg
        ConfigMgr.library.stamps[name] = os.time()
        persistLibrary()
        ConfigMgr.status = "Imported: " .. name
        ConfigMgr.cloudSave()
        return true, ConfigMgr.status, name
    end

    local cloudSaveQueued, cloudSaveInFlight, lastCloudSaveAt = false, false, 0

    function ConfigMgr.cloudSave()
        if not alive or cloudSaveInFlight then return end
        local reqFn = resolveHttpRequest()
        if not reqFn or type(json) ~= "table" or type(json.stringify) ~= "function" then
            ConfigMgr.cloudStatus = "Local only (no HTTP)"
            return
        end
        if not finite(USER_ID) or USER_ID <= 0 then
            ConfigMgr.cloudStatus = "Local only (no UserId)"
            return
        end
        local url = ConfigMgr.getCloudUrl()
        if url == "" then
            ConfigMgr.cloudStatus = "Cloud URL not set"
            return
        end
        local gap = nowTime() - lastCloudSaveAt
        if gap < 2.2 then
            cloudSaveQueued = true
            if type(task) == "table" and type(task.delay) == "function" then
                task.delay(2.3 - gap, function()
                    if cloudSaveQueued and alive then cloudSaveQueued = false; ConfigMgr.cloudSave() end
                end)
            end
            return
        end
        cloudSaveInFlight, cloudSaveQueued, lastCloudSaveAt = true, false, nowTime()
        ConfigMgr.cloudStatus = "Saving cloud..."
        local names = ConfigMgr.list()
        local encodedSets, count = {}, 0
        for i = 1, #names do
            if count >= ConfigMgr.maxCloudSlots then break end
            local nm = names[i]
            local okE, code = pcall(ConfigMgr.exportCode, nm)
            if okE and type(code) == "string" and #code <= 8192 then
                encodedSets[nm] = code
                count = count + 1
            end
        end
        local body = encodeJson({
            action = "save",
            user_id = USER_ID,
            app = "aura",
            library = {
                sets = encodedSets,
                last = (ConfigMgr.library.last and encodedSets[ConfigMgr.library.last]) and ConfigMgr.library.last or nil,
                autoload = (ConfigMgr.library.autoload and encodedSets[ConfigMgr.library.autoload]) and ConfigMgr.library.autoload or nil,
            },
        })
        if type(body) ~= "string" then
            cloudSaveInFlight = false
            ConfigMgr.cloudStatus = "Encode failed"
            return
        end
        local headers = { ["Content-Type"] = "application/json" }
        if DEFAULT_CLIENT_KEY ~= "" then headers["X-AR-Client"] = DEFAULT_CLIENT_KEY end
        local function work()
            local okReq, resp = pcall(reqFn, { Url = url, Method = "POST", Headers = headers, Body = body })
            cloudSaveInFlight = false
            if not alive then return end
            if okReq and type(resp) == "table" then
                local status = tonumber(resp.StatusCode or resp.status_code or resp.Status or resp.status) or 0
                local raw = resp.Body or resp.body or ""
                if status >= 200 and status < 300 then
                    local d = decodeJson(raw)
                    if type(d) == "table" and d.ok then
                        ConfigMgr.cloudOk = true
                        ConfigMgr.cloudStatus = "Cloud synced (" .. tostring(d.count or count) .. "/" .. tostring(ConfigMgr.maxCloudSlots) .. ")"
                    else
                        ConfigMgr.cloudStatus = "Cloud bad JSON"
                    end
                elseif status == 429 then
                    ConfigMgr.cloudStatus = "Cloud cooldown"
                    cloudSaveQueued = true
                    if type(task) == "table" and type(task.delay) == "function" then
                        task.delay(2.5, function() if cloudSaveQueued and alive then cloudSaveQueued = false; ConfigMgr.cloudSave() end end)
                    end
                else
                    ConfigMgr.cloudStatus = "Cloud HTTP " .. tostring(status)
                end
            else
                ConfigMgr.cloudStatus = "Cloud offline"
            end
            if ConfigMgr.onCloudUpdated then pcall(ConfigMgr.onCloudUpdated, false) end
            if cloudSaveQueued and alive then cloudSaveQueued = false; ConfigMgr.cloudSave() end
        end
        if type(task) == "table" and type(task.spawn) == "function" then task.spawn(work) else pcall(work) end
    end

    function ConfigMgr.cloudLoad(applyAutoload)
        local reqFn = resolveHttpRequest()
        if not reqFn or type(json) ~= "table" or type(json.stringify) ~= "function" then
            ConfigMgr.cloudStatus = "Local only (no HTTP)"
            return
        end
        if not finite(USER_ID) or USER_ID <= 0 then
            ConfigMgr.cloudStatus = "Local only (no UserId)"
            return
        end
        local url = ConfigMgr.getCloudUrl()
        if url == "" then
            ConfigMgr.cloudStatus = "Cloud URL not set"
            return
        end
        ConfigMgr.cloudStatus = "Loading cloud..."
        local body = encodeJson({ action = "load", user_id = USER_ID, app = "aura" })
        if type(body) ~= "string" then return end
        local headers = { ["Content-Type"] = "application/json" }
        if DEFAULT_CLIENT_KEY ~= "" then headers["X-AR-Client"] = DEFAULT_CLIENT_KEY end
        local function work()
            local okReq, resp = pcall(reqFn, { Url = url, Method = "POST", Headers = headers, Body = body })
            if not alive then return end
            if not okReq or type(resp) ~= "table" then
                ConfigMgr.cloudStatus = "Cloud offline"
                if ConfigMgr.onCloudUpdated then pcall(ConfigMgr.onCloudUpdated, false) end
                return
            end
            local status = tonumber(resp.StatusCode or resp.status_code or resp.Status or resp.status) or 0
            local raw = resp.Body or resp.body or ""
            if status < 200 or status >= 300 then
                ConfigMgr.cloudStatus = "Cloud HTTP " .. tostring(status)
                if ConfigMgr.onCloudUpdated then pcall(ConfigMgr.onCloudUpdated, false) end
                return
            end
            local data = decodeJson(raw)
            if type(data) ~= "table" or not data.ok or type(data.library) ~= "table" then
                ConfigMgr.cloudStatus = "Cloud bad response"
                if ConfigMgr.onCloudUpdated then pcall(ConfigMgr.onCloudUpdated, false) end
                return
            end
            ConfigMgr.cloudOk = true
            local remote = data.library
            local lib = ConfigMgr.library
            local replaced, onRemote, needPush = {}, {}, false
            if type(remote.sets) == "table" then
                for nm, encoded in pairs(remote.sets) do
                    local cleanNm = cleanCfgName(nm)
                    if cleanNm and type(encoded) == "string" then
                        local okD, cfgVal, _, stamp = ConfigMgr.importCode(encoded)
                        if okD and type(cfgVal) == "table" then
                            onRemote[cleanNm] = true
                            local localStamp = lib.stamps[cleanNm]
                            if lib.sets[cleanNm] == nil or (stamp and (not localStamp or stamp > localStamp)) then
                                lib.sets[cleanNm] = cfgVal
                                lib.stamps[cleanNm] = stamp
                                replaced[cleanNm] = true
                            elseif stamp ~= localStamp then
                                needPush = true
                            end
                        end
                    end
                end
            end
            for nm in pairs(lib.sets) do
                if not onRemote[nm] then needPush = true end
            end
            if type(remote.last) == "string" and ConfigMgr.library.sets[remote.last] then
                ConfigMgr.library.last = remote.last
            end
            if type(remote.autoload) == "string" and ConfigMgr.library.sets[remote.autoload] then
                ConfigMgr.library.autoload = remote.autoload
            end
            persistLibrary()
            ConfigMgr.cloudStatus = "Cloud synced (" .. tostring(#ConfigMgr.list()) .. "/" .. tostring(ConfigMgr.maxCloudSlots) .. ")"
            local autoApplied = false
            local autoNm = ConfigMgr.library.autoload
            if applyAutoload and autoNm and ConfigMgr.library.sets[autoNm]
                and (replaced[autoNm] or autoNm ~= ConfigMgr.loadedName) then
                Settings = sanitizeSettings(ConfigMgr.library.sets[autoNm])
                ConfigMgr.library.last = autoNm
                ConfigMgr.loadedName = autoNm
                ConfigMgr.status = "Loaded: " .. autoNm
                persistLibrary()
                autoApplied = true
            end
            if needPush then ConfigMgr.cloudSave() end
            if ConfigMgr.onCloudUpdated then pcall(ConfigMgr.onCloudUpdated, autoApplied) end
        end
        if type(task) == "table" and type(task.spawn) == "function" then task.spawn(work) else pcall(work) end
    end

    function ConfigMgr.save(name)
        name = cleanCfgName(name) or ""
        if name == "" then return false, "Empty name" end
        if not ConfigMgr.library.sets[name] and #ConfigMgr.list() >= ConfigMgr.maxCloudSlots then
            return false, "Max " .. tostring(ConfigMgr.maxCloudSlots) .. " configs"
        end
        ConfigMgr.library.sets[name] = sanitizeSettings(Settings)
        ConfigMgr.library.stamps[name] = os.time()
        ConfigMgr.library.last = name
        ConfigMgr.loadedName = name
        persistLibrary()
        ConfigMgr.status = "Saved: " .. name
        ConfigMgr.cloudSave()
        return true, ConfigMgr.status
    end

    function ConfigMgr.load(name)
        local raw = ConfigMgr.library.sets[name]
        if not raw then return false, "Config not found" end
        ConfigMgr.library.last = name
        ConfigMgr.loadedName = name
        persistLibrary()
        ConfigMgr.status = "Loaded: " .. name
        return true, sanitizeSettings(raw)
    end

    function ConfigMgr.delete(name)
        if not ConfigMgr.library.sets[name] then return false, "Not found" end
        ConfigMgr.library.sets[name] = nil
        ConfigMgr.library.stamps[name] = nil
        if ConfigMgr.library.autoload == name then ConfigMgr.library.autoload = nil end
        if ConfigMgr.library.last == name then ConfigMgr.library.last = nil end
        persistLibrary()
        ConfigMgr.status = "Deleted: " .. name
        ConfigMgr.cloudSave()
        return true, ConfigMgr.status
    end

    function ConfigMgr.toggleAutoload(name)
        if not ConfigMgr.library.sets[name] then return false, "Save config first" end
        if ConfigMgr.library.autoload == name then
            ConfigMgr.library.autoload = nil
            persistLibrary()
            ConfigMgr.cloudSave()
            return true, "Autoload: off"
        end
        ConfigMgr.library.autoload = name
        persistLibrary()
        ConfigMgr.cloudSave()
        return true, "Autoload: " .. name
    end
end

do
    Resolver.states = {}
    Resolver.overrides = {}
    Resolver.stats = { hits = 0, misses = 0, shots = 0 }
    Resolver.statusText = "Resolver: Active"
    Resolver.targetText = "Target: None"

    local nativeSetter, savedNativeRes, nativeDisabled
    local overridePass = 0
    local OVERRIDE_REFRESH_SECONDS = 1
    local RELEASE_RETRY_SECONDS = 0.25
    local DEFENSIVE_HOLD_TICKS = 5
    local BRUTE_ANGLES = { 58, -58, 0, 86, -86 }
    local pendingShots = {}
    local nextShotSweep = 0
    local pendingReleases = {}
    local nextReleaseScan = 0

    local function ensureNativeDisabled(wantCustom)
        local setter = type(rage) == "table" and rage.set_resolver_enabled or nil
        if type(setter) ~= "function" then return end
        if setter ~= nativeSetter then
            nativeSetter, savedNativeRes, nativeDisabled = setter, nil, false
        end
        if wantCustom then
            local current
            if type(rage.is_resolver_enabled) == "function" then
                local ok, cur = pcall(rage.is_resolver_enabled)
                if ok and type(cur) == "boolean" then current = cur end
            end
            if savedNativeRes == nil then savedNativeRes = current end
            if current == false then
                nativeDisabled = true
            elseif current == true or not nativeDisabled then
                local ok, result = pcall(setter, false)
                nativeDisabled = ok and result ~= false
            end
        else
            if savedNativeRes ~= nil then
                local ok, result = pcall(setter, savedNativeRes)
                if not ok or result == false then return end
                savedNativeRes = nil
            end
            nativeDisabled = false
        end
    end

    local function beginOverrides(st, enemy, setter, enabled, now, rosterIndex)
        local applied = st.applied
        if not applied or applied.enemy ~= enemy or applied.api ~= plist or applied.setter ~= setter then
            applied = {
                enemy = enemy, api = plist, setter = setter, values = {}, refreshAt = {},
                firstRefreshDelay = OVERRIDE_REFRESH_SECONDS * (0.5 + ((rosterIndex - 1) % 8) / 16),
            }
            st.applied = applied
        elseif (enabled and not applied.enabled) or applied.pass < overridePass - 1 then
            table.clear(applied.refreshAt)
        end
        applied.pass, applied.enabled, applied.now = overridePass, enabled, now
        return applied
    end

    local NUM_TOLERANCE = { ["Override yaw offset"] = 4, ["Force pitch value"] = 3 }
    local function applyOverride(applied, name, value)
        local expires = applied.refreshAt[name]
        local prev = applied.values[name]
        local tol = NUM_TOLERANCE[name]
        if tol and type(value) == "number" then
            value = roundInt(value)
            if type(prev) == "number" and expires and applied.now < expires
                and math.abs(prev - value) < tol and (prev >= 0) == (value >= 0) then
                return true
            end
        end
        if prev == value and expires and applied.now < expires then return true end
        local ok, result = pcall(applied.setter, applied.enemy, name, value)
        if not ok or result == false then return false end
        local delay = applied.values[name] == nil and applied.firstRefreshDelay or OVERRIDE_REFRESH_SECONDS
        applied.values[name] = value
        applied.refreshAt[name] = applied.now + delay
        return true
    end

    local function releaseAutomaticOverrides(applied, manual)
        local released = true
        local function neutralize(name, value)
            local previous = applied.values[name]
            if previous ~= nil and previous ~= value and not applyOverride(applied, name, value) then released = false end
        end

        if not (manual and manual.useManualYaw) then
            neutralize("Force body yaw", false)
            neutralize("Override yaw offset", 0)
        end
        if not (manual and manual.pitch and manual.pitch ~= "Auto") then
            neutralize("Force pitch", false)
            neutralize("Force pitch value", 0)
        end
        if not (manual and manual.baim) then neutralize("Override prefer body aim", "-") end
        if not (manual and manual.safe) then neutralize("Override safe point", "-") end
        return released
    end

    local function getState(key, p, name)
        local st = Resolver.states[key]
        if not st then
            st = {
                key = key, player = p, name = name,
                misses = 0, hits = 0, stage = 1,
                lastSide = 1, lockedSide = nil, dtLockUntil = 0,
                lastRawYaw = nil, lastRawPitch = nil, stablePitch = nil,
                defUntilTick = 0, defLastJumpTick = nil, wallSide = nil, wallProbeTick = 0,
                lastYaw = 0, lastMode = "Anim", pitchHistory = {}, sortedPitch = {},
                lastMissAt = nil, bannedAngles = {},
                goodYaw = nil, goodUntil = 0, goodFromBrute = false, pitchStage = 1,
                yawHist = {}, desyncHist = {}, defJumps = {}, aaClass = "Static", classCand = nil, classCount = 0,
                jPrevYaw = nil, jPhase = 0, jFlipTick = nil, jRun = nil, jDesync = {}, jInvert = false,
                inDef = false,
            }
            Resolver.states[key] = st
        elseif p then
            st.player = p
            st.name = name
        end
        return st
    end

    function Resolver.peekOverride(target)
        return Resolver.overrides[(playerKeyAndName(target))]
    end

    function Resolver.getOverride(target)
        local key = playerKeyAndName(target)
        if not Resolver.overrides[key] then
            Resolver.overrides[key] = {
                whitelist = false,
                priority = false,
                baim = false,
                safe = false,
                pitch = "Auto",
                yawOffset = 0,
                useManualYaw = false,
            }
        end
        return Resolver.overrides[key], key
    end

    local function detectWallSide(st, enemy, tc)
        if type(trace) ~= "table" or type(trace.line) ~= "function" then return st.wallSide end
        if tc - st.wallProbeTick < 4 then return st.wallSide end
        st.wallProbeTick = tc
        local myEye = getEyePos()
        local enPos = getHeadOrEyePos(enemy)
        if not myEye or not enPos then return nil end
        local flat = Vector3.new(enPos.X - myEye.X, 0, enPos.Z - myEye.Z)
        if flat.Magnitude < 1 then return nil end
        local dir = flat.Unit
        local right = Vector3.new(-dir.Z, 0, dir.X)
        local okL, fL = pcall(trace.line, enPos, enPos - right * 4.5)
        local okR, fR = pcall(trace.line, enPos, enPos + right * 4.5)
        local dL = (okL and finite(fL)) and fL or 1
        local dR = (okR and finite(fR)) and fR or 1
        if math.abs(dL - dR) < 0.12 then
            st.wallSide = nil
        else
            st.wallSide = (dL < dR) and -1 or 1
        end
        return st.wallSide
    end

    local function expireMisses(st, tNow, memorySec)
        if st.lastMissAt and tNow - st.lastMissAt >= memorySec then
            st.misses, st.stage, st.lastMissAt = 0, 1, nil
        end
    end

    local BAN_TOLERANCE = 15

    local function sideOf(yaw)
        if not finite(yaw) or math.abs(yaw) < 1 then return 0 end
        return yaw > 0 and 1 or -1
    end

    local function isBanned(st, yaw, now)
        for bannedYaw, expiresAt in pairs(st.bannedAngles) do
            if now >= expiresAt then
                st.bannedAngles[bannedYaw] = nil
            elseif math.abs(yaw - bannedYaw) <= BAN_TOLERANCE then
                return true
            end
        end
        return false
    end

    local function hitMemoryValid(st, now)
        return st.goodYaw ~= nil and now < (st.goodUntil or 0) and not isBanned(st, st.goodYaw, now)
    end

    local function nextBruteStage(st, now, missedYaw)
        local n = #BRUTE_ANGLES
        local side = sideOf(missedYaw)
        if side ~= 0 then
            for i = 1, n do
                local a = BRUTE_ANGLES[i]
                if sideOf(a) == -side and math.abs(a) == 58 and not isBanned(st, a, now) then return i end
            end
        end
        for step = 1, n do
            local i = ((st.stage - 1 + step) % n) + 1
            if not isBanned(st, BRUTE_ANGLES[i], now) then return i end
        end
        table.clear(st.bannedAngles)
        return (st.stage % n) + 1
    end

    local HIST_LEN = 16
    local JITTER_MIN_DELTA = 12
    local DEF_WINDOW_TICKS = 64
    local CLASS_CONFIRM = 3
    local BENCH_CLASSES = { "Static", "Jitter", "Defensive", "Yaw AA", "Delta" }

    Resolver.bench = { byClass = {}, byMode = {} }

    local function pushHist(list, v, maxLen)
        list[#list + 1] = v
        if #list > maxLen then table.remove(list, 1) end
    end

    local function classifyAA(st, tc)
        if tc < st.defUntilTick then return "Defensive" end
        local jumps = 0
        for i = #st.defJumps, 1, -1 do
            if tc - st.defJumps[i] > DEF_WINDOW_TICKS then table.remove(st.defJumps, i) else jumps = jumps + 1 end
        end
        if jumps >= 2 then return "Defensive" end

        local h = st.yawHist
        if #h < 6 then return st.aaClass or "Static" end
        local big, flips, same, lastSign, absSum = 0, 0, 0, 0, 0
        for i = 2, #h do
            local d = wrapDeg(h[i] - h[i - 1])
            absSum = absSum + math.abs(d)
            if math.abs(d) >= JITTER_MIN_DELTA then
                big = big + 1
                local sgn = d > 0 and 1 or -1
                if lastSign ~= 0 then
                    if sgn ~= lastSign then flips = flips + 1 else same = same + 1 end
                end
                lastSign = sgn
            end
        end
        if big >= 4 and flips >= math.max(2, (flips + same) * 0.7) then return "Jitter" end
        if big >= 4 or absSum >= 90 then return "Yaw AA" end
        local dh = st.desyncHist
        if #dh >= 6 then
            local lo, hi = math.huge, -math.huge
            for i = 1, #dh do lo, hi = math.min(lo, dh[i]), math.max(hi, dh[i]) end
            if hi - lo >= 30 then return "Delta" end
        end
        return "Static"
    end

    local function updateJitterPhase(st, rawYaw, tc, desyncSigned)
        local prev = st.jPrevYaw
        st.jPrevYaw = rawYaw
        if prev == nil then return end
        local d = wrapDeg(rawYaw - prev)
        if math.abs(d) >= JITTER_MIN_DELTA then
            local phase = d > 0 and 1 or -1
            if phase ~= st.jPhase then
                if st.jPhase ~= 0 and st.jFlipTick then
                    local run = tc - st.jFlipTick
                    if run >= 1 and run <= 16 then st.jRun = st.jRun and (st.jRun * 0.7 + run * 0.3) or run end
                end
                st.jFlipTick = tc
            end
            st.jPhase = phase
        end
        if st.jPhase ~= 0 and finite(desyncSigned) then
            local avg = st.jDesync[st.jPhase]
            st.jDesync[st.jPhase] = avg and (avg * 0.75 + desyncSigned * 0.25) or desyncSigned
        end
    end

    local function predictJitterYaw(st, tc)
        if st.jPhase == 0 or not st.jFlipTick then return nil end
        local run = math.max(1, roundInt(st.jRun or 1))
        local since = tc - st.jFlipTick
        local phase = (since + 1 >= run) and -st.jPhase or st.jPhase
        local d, other = st.jDesync[phase], st.jDesync[-phase]
        local side
        if d and math.abs(d) >= 8 then
            side = d >= 0 and 1 or -1
        elseif other and math.abs(other) >= 8 then
            side = other >= 0 and -1 or 1
        else
            side = -phase
        end
        if st.jInvert then side = -side end
        local mag = (d and math.abs(d) >= 8) and math.clamp(math.abs(d), 35, 86) or 58
        return side * mag, phase
    end

    local function modeKey(tag)
        if type(tag) ~= "string" then return "Unknown" end
        if tag:sub(1, 5) == "Brute" then return "Brute" end
        if tag:sub(1, 6) == "Jitter" then return "Jitter" end
        if tag:sub(1, 4) == "Wall" then return "Wall" end
        if tag:sub(1, 2) == "AI" then return "AI" end
        return tag
    end

    local function benchAdd(cls, mode, isHit)
        for _, pair in ipairs({ { Resolver.bench.byClass, cls }, { Resolver.bench.byMode, mode } }) do
            local bucket = pair[1][pair[2]]
            if not bucket then bucket = { h = 0, m = 0 }; pair[1][pair[2]] = bucket end
            if isHit then bucket.h = bucket.h + 1 else bucket.m = bucket.m + 1 end
        end
    end

    function Resolver.resetBench()
        Resolver.bench = { byClass = {}, byMode = {} }
    end

    function Resolver.benchLines()
        local lines, sum, n = {}, 0, 0
        for _, c in ipairs(BENCH_CLASSES) do
            local b = Resolver.bench.byClass[c]
            local total = b and (b.h + b.m) or 0
            if total > 0 then
                local pct = b.h / total * 100
                sum, n = sum + pct, n + 1
                lines[#lines + 1] = string.format("%s: %.1f%% (%d/%d)", c, pct, b.h, total)
            else
                lines[#lines + 1] = c .. ": —"
            end
        end
        table.insert(lines, 1, n > 0 and string.format("Bench avg: %.2f%% (%d/5 classes)", sum / n, n) or "Bench avg: no shots yet")
        return lines
    end

    function Resolver.benchChat()
        local parts, sum, n = {}, 0, 0
        for _, c in ipairs(BENCH_CLASSES) do
            local b = Resolver.bench.byClass[c]
            local total = b and (b.h + b.m) or 0
            if total > 0 then
                local pct = b.h / total * 100
                sum, n = sum + pct, n + 1
                parts[#parts + 1] = string.format("%s %.0f%%", c, pct)
            end
        end
        if n == 0 then return "[Aura] bench: no shots yet" end
        return string.format("[Aura] avg %.1f%% | %s", sum / n, table.concat(parts, ", "))
    end

    -- Pitch cycling inspired by zetch.
    local PITCH_BRUTE = { -89, 0, 89 }
    local PITCH_BRUTE_AFTER = 2

    local function computePitch(st, pitch, mode, changedAbruptly)
        if mode == "Brute" or (mode == "Auto" and st.misses >= PITCH_BRUTE_AFTER) then
            return PITCH_BRUTE[st.pitchStage] or -89
        end
        if mode == "Off" then return nil end
        if mode == "Down" then return -89 end
        if mode == "Up" then return 89 end
        if mode == "Zero" then return 0 end
        if pitch == nil then return nil end
        local hist = st.pitchHistory
        hist[#hist + 1] = clampPitch(pitch)
        if #hist > 7 then table.remove(hist, 1) end
        if math.abs(pitch) > 89 or changedAbruptly then
            local sorted = st.sortedPitch
            for i = 1, #hist do sorted[i] = hist[i] end
            for i = #hist + 1, #sorted do sorted[i] = nil end
            table.sort(sorted)
            st.stablePitch = sorted[math.ceil(#sorted * 0.5)] or clampPitch(pitch)
            return st.stablePitch
        end
        st.stablePitch = st.stablePitch or clampPitch(pitch)
        return nil
    end

    -- AI resolver: Thompson sampling over yaw strategies ("arms"), learned per AA class.
    -- Global stats over all enemies persist in database; each enemy also keeps its own decaying stats.
    local AI_DB_KEY = "aura.v1.ai." .. tostring(USER_ID)
    local AI_PRIOR = {
        est = {3, 1}, inv = {1, 1}, jit = {3, 1},
        L58 = {2, 1}, R58 = {2, 1}, L29 = {1, 1}, R29 = {1, 1}, zero = {1, 1.5},
    }
    local AI_FIXED = { L58 = -58, R58 = 58, L29 = -29, R29 = 29, zero = 0 }
    local AI_FIXED_ORDER = { "L58", "R58", "L29", "R29", "zero" }
    local AI_GLOBAL_WEIGHT = 8
    local AI_GLOBAL_CAP = 300
    local AI_ENEMY_DECAY = 0.85
    local AI_HOLD_SEC = 3

    local AiRes = { global = {}, dirty = false, nextSave = 0 }
    Resolver.ai = AiRes

    local function aiRecord(tbl, ctx, arm)
        local byCtx = tbl[ctx]
        if not byCtx then byCtx = {}; tbl[ctx] = byCtx end
        local rec = byCtx[arm]
        if not rec then rec = {0, 0}; byCtx[arm] = rec end
        return rec, byCtx
    end

    function AiRes.params(st, ctx, arm)
        local pr = AI_PRIOR[arm]
        local a, b = pr[1], pr[2]
        local g = AiRes.global[ctx] and AiRes.global[ctx][arm]
        if g then
            local n = g[1] + g[2]
            local k = n > AI_GLOBAL_WEIGHT and AI_GLOBAL_WEIGHT / n or 1
            a, b = a + g[1] * k, b + g[2] * k
        end
        local e = st.aiStats and st.aiStats[ctx] and st.aiStats[ctx][arm]
        if e then a, b = a + e[1], b + e[2] end
        return a, b
    end

    function AiRes.pick(st, ctx, avail)
        local best, bestV
        for _, arm in ipairs(avail) do
            local v = randBeta(AiRes.params(st, ctx, arm))
            if not bestV or v > bestV then best, bestV = arm, v end
        end
        return best
    end

    function AiRes.learn(st, ctx, arm, reward, missed)
        if not (ctx and arm and AI_PRIOR[arm]) then return end
        st.aiStats = st.aiStats or {}
        local e, byCtx = aiRecord(st.aiStats, ctx, arm)
        for _, rec in pairs(byCtx) do
            rec[1], rec[2] = rec[1] * AI_ENEMY_DECAY, rec[2] * AI_ENEMY_DECAY
        end
        local g = aiRecord(AiRes.global, ctx, arm)
        if missed then
            e[2], g[2] = e[2] + 1, g[2] + 1
        else
            e[1], g[1] = e[1] + reward, g[1] + reward
        end
        if g[1] + g[2] > AI_GLOBAL_CAP then g[1], g[2] = g[1] * 0.5, g[2] * 0.5 end
        AiRes.dirty = true
    end

    function AiRes.save()
        if not AiRes.dirty or type(database) ~= "table" or type(database.write) ~= "function" then return end
        AiRes.dirty = false
        pcall(database.write, AI_DB_KEY, AiRes.global)
        if type(database.flush) == "function" then pcall(database.flush) end
    end

    function AiRes.load()
        if type(database) ~= "table" or type(database.read) ~= "function" then return end
        local ok, raw = pcall(database.read, AI_DB_KEY)
        if not ok or type(raw) ~= "table" then return end
        for _, ctx in ipairs(BENCH_CLASSES) do
            local src = raw[ctx]
            if type(src) == "table" then
                for arm in pairs(AI_PRIOR) do
                    local rec = src[arm]
                    if type(rec) == "table" and finite(rec[1]) and finite(rec[2]) and rec[1] >= 0 and rec[2] >= 0 then
                        local dst = aiRecord(AiRes.global, ctx, arm)
                        dst[1], dst[2] = math.min(rec[1], AI_GLOBAL_CAP), math.min(rec[2], AI_GLOBAL_CAP)
                    end
                end
            end
        end
    end

    function AiRes.reset()
        AiRes.global = {}
        for _, st in pairs(Resolver.states) do st.aiStats, st.ai = nil, nil end
        AiRes.dirty = true
        AiRes.save()
    end

    function AiRes.summary()
        local parts = {}
        for _, ctx in ipairs(BENCH_CLASSES) do
            local byCtx = AiRes.global[ctx]
            local bestArm, bestMean = nil, -1
            if byCtx then
                for arm, rec in pairs(byCtx) do
                    local pr = AI_PRIOR[arm]
                    if pr and rec[1] + rec[2] >= 1 then
                        local mean = (pr[1] + rec[1]) / (pr[1] + pr[2] + rec[1] + rec[2])
                        if mean > bestMean then bestArm, bestMean = arm, mean end
                    end
                end
            end
            if bestArm then parts[#parts + 1] = string.format("%s→%s %.0f%%", ctx, bestArm, bestMean * 100) end
        end
        return #parts > 0 and ("AI: " .. table.concat(parts, " · ")) or "AI: no data yet"
    end

    AiRes.load()

    local function animEstimate(lbyDelta, animDesync)
        if lbyDelta and animDesync and math.abs(lbyDelta - animDesync) <= 24 then
            return math.clamp((lbyDelta * 0.85 + (lbyDelta + animDesync) * 0.5) * 0.5, -86, 86)
        elseif lbyDelta and math.abs(lbyDelta) >= 15 then
            return math.clamp(lbyDelta * 0.85, -86, 86)
        elseif animDesync and math.abs(animDesync) >= 12 then
            return (animDesync >= 0 and 1 or -1) * math.clamp(math.abs(animDesync), 25, 86)
        end
        return nil
    end

    local function aiArmYaw(arm, est, jitYaw)
        if arm == "est" then return est end
        if arm == "inv" then return est and -est end
        if arm == "jit" then return jitYaw end
        return AI_FIXED[arm]
    end

    -- Holds the chosen strategy until it misses, the AA class changes or AI_HOLD_SEC passes.
    local function aiChoose(st, tNow, tc, lbyDelta, animDesync, rawPitch, pitchJump)
        local cfg = Settings.resolver
        if st.inDef and st.misses == 0 then
            st.lastMode = "AI Hold"
            local heldPitch = cfg.pitchMode == "Auto" and st.stablePitch or computePitch(st, nil, cfg.pitchMode)
            return st.lastYaw, "AI Hold", heldPitch
        end
        local ctx = st.aaClass or "Static"
        local est = animEstimate(lbyDelta, animDesync)
        if est and math.abs(est) < 10 then est = nil end
        local jitYaw = ctx == "Jitter" and predictJitterYaw(st, tc) or nil
        local d = st.ai
        local yaw = d and d.ctx == ctx and tNow < d.untilAt and aiArmYaw(d.arm, est, jitYaw) or nil
        if yaw == nil then
            local avail = {}
            if est then avail[1], avail[2] = "est", "inv" end
            if jitYaw then avail[#avail + 1] = "jit" end
            for _, arm in ipairs(AI_FIXED_ORDER) do avail[#avail + 1] = arm end
            d = { arm = AiRes.pick(st, ctx, avail), ctx = ctx, untilAt = tNow + AI_HOLD_SEC }
            st.ai = d
            yaw = aiArmYaw(d.arm, est, jitYaw)
        end
        local tag = "AI " .. d.arm
        st.lastYaw, st.lastMode = yaw, tag
        return yaw, tag, computePitch(st, rawPitch, cfg.pitchMode, pitchJump)
    end

    -- light = angles only (no anim state): used for enemies that are not processed this tick.
    local function sampleEnemy(st, enemy, tc, info, light)
        if st.sampleTick == tc then return end
        st.sampleTick = tc
        local cfg = Settings.resolver

        if st.lastSampleTick and (tc - st.lastSampleTick > 2 or tc < st.lastSampleTick) then
            table.clear(st.yawHist); table.clear(st.desyncHist)
            st.jPrevYaw, st.jPhase, st.jFlipTick, st.jRun = nil, 0, nil, nil
            table.clear(st.jDesync)
            st.lastRawYaw, st.lastRawPitch = nil, nil
        end
        st.lastSampleTick = tc

        local rawPitch, rawYaw
        if type(entity) == "table" and type(entity.get_player_angles_deg) == "function" then
            local okA, pDeg, yDeg = pcall(entity.get_player_angles_deg, enemy)
            if okA and finite(pDeg) and finite(yDeg) then rawPitch, rawYaw = pDeg, wrapDeg(yDeg) end
        end
        local pitchJump = false
        if rawPitch ~= nil then
            local yawJump = st.lastRawYaw ~= nil and math.abs(wrapDeg(rawYaw - st.lastRawYaw)) > 125
            pitchJump = st.lastRawPitch ~= nil and math.abs(rawPitch - st.lastRawPitch) > 105
            if yawJump or pitchJump then
                pushHist(st.defJumps, tc, 8)
                if cfg.defensiveHold then
                    if not st.defLastJumpTick or tc - st.defLastJumpTick >= DEFENSIVE_HOLD_TICKS then
                        st.defUntilTick = tc + DEFENSIVE_HOLD_TICKS
                    end
                    st.defLastJumpTick = tc
                end
            end
            st.lastRawYaw, st.lastRawPitch = rawYaw, rawPitch
        end
        st.inDef = cfg.defensiveHold and (tc < st.defUntilTick) or false
        st.rawPitch, st.pitchJump = rawPitch, pitchJump

        local anim = (not light and type(entity) == "table") and pcall1(entity.get_anim_state, enemy) or nil
        local animDesync = (anim and finite(anim.desync)) and anim.desync or (info and finite(info.desync_delta) and info.desync_delta) or nil
        local lbyDelta = (anim and finite(anim.eye_angles_y) and finite(anim.goal_feet_yaw))
            and wrapDeg(anim.eye_angles_y - anim.goal_feet_yaw) or nil
        st.animDesync, st.lbyDelta = animDesync, lbyDelta
        local desyncSigned = lbyDelta or animDesync

        if rawYaw ~= nil then
            pushHist(st.yawHist, rawYaw, HIST_LEN)
            updateJitterPhase(st, rawYaw, tc, desyncSigned)
        end
        if finite(desyncSigned) then pushHist(st.desyncHist, desyncSigned, HIST_LEN) end
        if tc < st.defUntilTick then
            st.aaClass = "Defensive"
        elseif not st.classTick or tc - st.classTick >= 4 or tc < st.classTick then
            st.classTick = tc
            local cls = classifyAA(st, tc)
            if cls == st.classCand then st.classCount = st.classCount + 1 else st.classCand, st.classCount = cls, 1 end
            if cls == "Defensive" or st.classCount >= 2 then st.aaClass = cls end
        end
    end

    local function chooseYawOffset(st, enemy, info, isActive, tNow, tc)
        local cfg = Settings.resolver
        local baseOffset = 0
        local tag = "Anim"
        sampleEnemy(st, enemy, tc, info)
        local rawPitch, pitchJump, inDef = st.rawPitch, st.pitchJump, st.inDef
        local lbyDelta = st.lbyDelta
        local animDesync = st.animDesync or (info and finite(info.desync_delta) and info.desync_delta) or nil
        if cfg.mode == "AI" then
            return aiChoose(st, tNow, tc, lbyDelta, animDesync, rawPitch, pitchJump)
        end

        if st.aaClass == "Jitter" and cfg.mode ~= "Brute-force" and st.misses < 3 and not inDef then
            local off, phase = predictJitterYaw(st, tc)
            if off then
                tag = phase > 0 and "Jitter+" or "Jitter-"
                st.lastYaw, st.lastMode = off, tag
                return off, tag, computePitch(st, rawPitch, cfg.pitchMode, pitchJump)
            end
        end

        if cfg.dtHold and st.lockedSide and tNow < st.dtLockUntil then
            tag = "DT Lock"
            local lockYaw = (st.goodYaw and sideOf(st.goodYaw) == st.lockedSide) and st.goodYaw or st.lockedSide * 58
            st.lastYaw, st.lastMode = lockYaw, tag
            return lockYaw, tag, computePitch(st, rawPitch, cfg.pitchMode, pitchJump)
        end

        if inDef and st.misses == 0 then
            tag = "Def Hold"
            st.lastMode = tag
            local heldPitch = cfg.pitchMode == "Auto" and st.stablePitch or computePitch(st, nil, cfg.pitchMode)
            return st.lastYaw, tag, heldPitch
        end

        if cfg.mode == "Brute-force" and st.misses == 0 and hitMemoryValid(st, tNow) then
            tag = "Memory"
            baseOffset = st.goodYaw
        elseif cfg.mode == "Brute-force" or st.misses > 0 then
            tag = "Brute #" .. tostring(st.stage)
            baseOffset = BRUTE_ANGLES[st.stage] or 0
        else
            if cfg.mode == "Anim + Wall" and isActive then
                local wSide = detectWallSide(st, enemy, tc)
                if wSide then
                    baseOffset = wSide * 58
                    tag = wSide < 0 and "Wall-L" or "Wall-R"
                end
            end

            if tag == "Anim" and st.goodFromBrute and hitMemoryValid(st, tNow) then
                baseOffset = st.goodYaw
                tag = "Memory"
            end

            if tag == "Anim" then
                if lbyDelta and animDesync and math.abs(lbyDelta - animDesync) <= 24 then
                    local average = (lbyDelta + animDesync) * 0.5
                    baseOffset = math.clamp((lbyDelta * 0.85 + average) * 0.5, -86, 86)
                    if math.abs(baseOffset) >= 12 then st.lastSide = baseOffset >= 0 and 1 or -1 end
                    tag = "Anim Agreement"
                elseif lbyDelta and math.abs(lbyDelta) >= 15 then
                    local sign = lbyDelta >= 0 and 1 or -1
                    st.lastSide = sign
                    baseOffset = math.clamp(lbyDelta * 0.85, -86, 86)
                    tag = "LBY"
                elseif animDesync and math.abs(animDesync) >= 12 then
                    local sign = animDesync >= 0 and 1 or -1
                    st.lastSide = sign
                    baseOffset = sign * math.clamp(math.abs(animDesync), 25, 86)
                    tag = "AnimDesync"
                elseif hitMemoryValid(st, tNow) then
                    baseOffset = st.goodYaw
                    tag = "Memory"
                else
                    baseOffset = st.lastSide * 58
                    tag = "Base"
                end
            end
        end

        st.lastYaw, st.lastMode = baseOffset, tag
        return baseOffset, tag, computePitch(st, rawPitch, cfg.pitchMode, pitchJump)
    end

    function Resolver.clear()
        Resolver.states = {}
        Resolver.stats = { hits = 0, misses = 0, shots = 0 }
        table.clear(pendingShots)
        nextShotSweep = 0
        nextReleaseScan = 0
        if type(plist) == "table" and type(plist.reset_all) == "function" then
            local ok, result = pcall(plist.reset_all)
            if ok and result ~= false then table.clear(pendingReleases) end
        end
    end

    function Resolver.stop()
        table.clear(pendingShots)
        table.clear(pendingReleases)
        nextShotSweep = 0
        nextReleaseScan = 0
        if type(plist) == "table" and type(plist.reset_all) == "function" then
            pcall(plist.reset_all)
        end
        ensureNativeDisabled(false)
        AiRes.save()
    end

    function Resolver.onFire(ev)
        Resolver.stats.shots = Resolver.stats.shots + 1
        if ev.id then
            local target = ev.player or ev.target
            local entry = nil
            if target then
                local st = Resolver.states[(playerKeyAndName(target))]
                local aiActive = Settings.resolver.mode == "AI" and st ~= nil and st.ai ~= nil and st.lastMode ~= "AI Hold"
                entry = {
                    target = target, expiresAt = nowTime() + SHOT_CACHE_SECONDS,
                    yaw = st and ((st.applied and st.applied.values["Override yaw offset"]) or st.lastYaw) or nil,
                    nativeSide = (Settings.resolver.mode == "Native+" and type(rage) == "table")
                        and (function()
                            local info = pcall1(rage.get_resolver_info, target)
                            return type(info) == "table" and finite(info.side) and info.side or nil
                        end)() or nil,
                    mode = st and st.lastMode or nil,
                    cls = st and st.aaClass or nil,
                    aiArm = aiActive and st.ai.arm or nil,
                    aiCtx = aiActive and st.ai.ctx or nil,
                }
            end
            pendingShots[tostring(ev.id)] = entry
        end
    end

    function Resolver.onFeedback(ev, isHit)
        local tNow = nowTime()
        local cached = takeShotEntry(pendingShots, ev.id, tNow)
        local targetRef = ev.player or ev.target or (cached and cached.target)
        local outcome = isHit and "hits" or "misses"
        Resolver.stats[outcome] = Resolver.stats[outcome] + 1
        if not targetRef then return end
        local key, nm, p = playerKeyAndName(targetRef)
        local st = getState(key, p, nm)
        local cfg = Settings.resolver
        local shotYaw = cached and cached.yaw
        if not finite(shotYaw) then shotYaw = st.lastYaw end
        if (shotYaw == 0 or shotYaw == nil) and cached and finite(cached.nativeSide) and cached.nativeSide ~= 0 then
            shotYaw = cached.nativeSide * 58
        end
        local shotMode = (cached and cached.mode) or st.lastMode
        local shotCls = (cached and cached.cls) or st.aaClass or "Static"

        if isHit then
            benchAdd(shotCls, modeKey(shotMode), true)
            if cached and cached.aiArm then
                local head = string.lower(tostring(ev.hitbox or "")):find("head", 1, true) ~= nil
                AiRes.learn(st, cached.aiCtx, cached.aiArm, head and 1 or 0.5, false)
                if st.ai and st.ai.arm == cached.aiArm then st.ai.untilAt = tNow + AI_HOLD_SEC end
            end
            st.hits = st.hits + 1
            st.misses, st.lastMissAt = 0, nil
            local side = sideOf(shotYaw)
            if side ~= 0 then
                st.lockedSide = side
                st.dtLockUntil = tNow + 1.2
                st.lastSide = side
                st.goodYaw, st.goodUntil = shotYaw, tNow + cfg.memorySec
                st.goodFromBrute = type(cached and cached.mode) == "string" and cached.mode:sub(1, 5) == "Brute"
            end
            for bannedYaw in pairs(st.bannedAngles) do
                if math.abs(bannedYaw - shotYaw) <= BAN_TOLERANCE then st.bannedAngles[bannedYaw] = nil end
            end
        else
            local reason = string.lower(tostring(ev.reason or "resolver"))
            if reason == "resolver" or reason == "unknown" then
                benchAdd(shotCls, modeKey(shotMode), false)
                if cached and cached.aiArm then
                    AiRes.learn(st, cached.aiCtx, cached.aiArm, 0, true)
                    if st.ai and st.ai.arm == cached.aiArm then st.ai = nil end
                end
                if modeKey(shotMode) == "Jitter" then st.jInvert = not st.jInvert end
                expireMisses(st, tNow, cfg.memorySec)
                st.misses = st.misses + 1
                st.lastMissAt = tNow
                st.bannedAngles[roundInt(shotYaw)] = tNow + cfg.memorySec
                if st.goodYaw and math.abs(st.goodYaw - shotYaw) <= BAN_TOLERANCE then
                    st.goodYaw, st.goodUntil = nil, 0
                end
                if st.lockedSide and st.lockedSide == sideOf(shotYaw) then
                    st.lockedSide, st.dtLockUntil = nil, 0
                end
                if st.misses % math.max(1, cfg.cycleAfter) == 0 then
                    st.stage = nextBruteStage(st, tNow, shotYaw)
                end
                if cfg.pitchMode == "Brute"
                    or (cfg.pitchMode == "Auto" and st.misses > PITCH_BRUTE_AFTER and (st.misses - PITCH_BRUTE_AFTER) % 2 == 0) then
                    st.pitchStage = (st.pitchStage % #PITCH_BRUTE) + 1
                end
            end
        end
    end

    local statusSig, lastWantCustom = { en = nil }, nil
    local STATE_TTL = 60
    local nextStatePrune = 0

    function Resolver.tick()
        if not alive then return end
        overridePass = overridePass + 1
        local now, tick = nowTime(), nil
        if now >= nextShotSweep then
            nextShotSweep = now + 1
            pruneShotEntries(pendingShots, now)
        end
        if AiRes.dirty and now >= AiRes.nextSave then
            AiRes.nextSave = now + 20
            AiRes.save()
        end
        if now >= nextStatePrune then
            nextStatePrune = now + 10
            for key, st in pairs(Resolver.states) do
                if now - (st.seenAt or 0) > STATE_TTL and not Resolver.overrides[key] then
                    Resolver.states[key] = nil
                    pendingReleases[key] = nil
                end
            end
        end
        local cfg = Settings.resolver

        local hs, ms = Resolver.stats.hits, Resolver.stats.misses
        if cfg.enabled ~= statusSig.en or cfg.mode ~= statusSig.mode or hs ~= statusSig.h or ms ~= statusSig.m then
            statusSig.en, statusSig.mode, statusSig.h, statusSig.m = cfg.enabled, cfg.mode, hs, ms
            Resolver.statusText = cfg.enabled
                and string.format("Resolver: %s | H:%d M:%d", cfg.mode, Resolver.stats.hits, Resolver.stats.misses)
                or "Resolver: Native"
        end

        local wantCustom = cfg.enabled and cfg.mode ~= "Native+"
        if wantCustom ~= lastWantCustom or overridePass % 32 == 0 then
            lastWantCustom = wantCustom
            ensureNativeDisabled(wantCustom)
            if cfg.enabled and cfg.mode == "Native+" and type(rage) == "table"
                and type(rage.set_resolver_enabled) == "function"
                and pcall1(rage.is_resolver_enabled) == false then
                pcall(rage.set_resolver_enabled, true)
            end
        end

        if cfg.enabled then
            nextReleaseScan = 0
        elseif not next(Resolver.overrides) then
            if not next(pendingReleases) or now < nextReleaseScan then return end
            nextReleaseScan = now + RELEASE_RETRY_SECONDS
        end

        if type(entity) ~= "table" or type(entity.get_enemies) ~= "function" then return end
        local enemies = getEnemiesCached(); local okE = enemies ~= nil
        if not okE or type(enemies) ~= "table" then return end
        local setter = type(plist) == "table" and plist.set or nil
        local activeCur = cfg.enabled and getRageTargetCached() or nil
        local activeTargetRef = type(activeCur) == "table" and (activeCur.player or activeCur.slot) or activeCur
        local activeKey = activeTargetRef and select(1, playerKeyAndName(activeTargetRef)) or nil
        if not activeKey then Resolver.targetText = "Target: None" end

        local nEnemies = #enemies
        local rrIndex = nEnemies > 0 and (overridePass % nEnemies) + 1 or 0
        if perfOn() and overridePass % 2 == 1 then rrIndex = 0 end

        for i = 1, nEnemies do
            local enemy = enemies[i]
            local key, nm, p = playerKeyAndName(enemy)
            if cfg.enabled and i ~= rrIndex and key ~= activeKey and not Resolver.overrides[key] then
                local okS, isAlS = aliveCached(enemy)
                if okS and isAlS then
                    tick = tick or curTick()
                    if not perfOn() or tick % 2 == 0 then
                        local stS = getState(key, p or enemy, nm)
                        stS.seenAt = now
                        sampleEnemy(stS, enemy, tick, nil, true)
                    end
                end
                continue
            end
            local ov = Resolver.overrides[key]
            local lastApplied = not cfg.enabled and pendingReleases[key]
            if lastApplied and lastApplied.enemy == enemy
                and lastApplied.api == plist and lastApplied.setter == setter then
                lastApplied.now = now
                if releaseAutomaticOverrides(lastApplied, ov) then
                    pendingReleases[key] = nil
                else
                    nextReleaseScan = 0
                end
            end
            if not cfg.enabled and not ov then continue end
            local hasManual = ov and (ov.whitelist or ov.priority or ov.baim or ov.safe or ov.useManualYaw or (ov.pitch and ov.pitch ~= "Auto"))

            local okA, isAl = aliveCached(enemy)
            if okA and isAl then
                local st = getState(key, p or enemy, nm)
                st.seenAt = now
                expireMisses(st, now, cfg.memorySec)
                local isActive = key == activeKey
                if type(setter) == "function" and (cfg.enabled or ov) then
                    local applied = beginOverrides(st, enemy, setter, cfg.enabled, now, i)
                    if ov then
                        applyOverride(applied, "Whitelist", ov.whitelist == true)
                        applyOverride(applied, "High priority", ov.priority == true)
                    end
                    if cfg.enabled or hasManual then
                        if cfg.enabled then pendingReleases[key] = applied end
                        local info = nil
                        if cfg.enabled then
                            tick = tick or curTick()
                            if not st.infoTick or tick - st.infoTick >= (perfOn() and 4 or 2) or tick < st.infoTick then
                                st.infoTick = tick
                                st.lastInfo = pcall1(entity.get_info, enemy)
                            end
                            info = st.lastInfo
                        end

                        local yawOff, modeTag, pitchForce = 0, "Manual", nil
                        if ov and ov.useManualYaw then
                            yawOff = ov.yawOffset
                        elseif cfg.enabled then
                            tick = tick or curTick()
                            yawOff, modeTag, pitchForce = chooseYawOffset(st, enemy, info, isActive, now, tick)
                        end

                        local forceBody = cfg.enabled or (ov ~= nil and ov.useManualYaw == true)
                        if cfg.enabled and cfg.mode == "Native+" and st.misses == 0 and not (ov and ov.useManualYaw) then
                            forceBody, yawOff, modeTag = false, 0, "Native"
                            st.lastMode = "Native"
                        end
                        applyOverride(applied, "Force body yaw", forceBody)
                        applyOverride(applied, "Override yaw offset", yawOff)

                        if ov and ov.pitch and ov.pitch ~= "Auto" then
                            local pVal = ov.pitch == "Down" and -89 or (ov.pitch == "Up" and 89 or 0)
                            applyOverride(applied, "Force pitch", true)
                            applyOverride(applied, "Force pitch value", pVal)
                        elseif pitchForce ~= nil then
                            applyOverride(applied, "Force pitch", true)
                            applyOverride(applied, "Force pitch value", pitchForce)
                        else
                            applyOverride(applied, "Force pitch", false)
                        end

                        local forceBaim = (ov and ov.baim) or (cfg.enabled and cfg.baimAfter > 0 and st.misses >= cfg.baimAfter)
                        applyOverride(applied, "Override prefer body aim", forceBaim and "Force" or "-")

                        local inAir = info and info.is_in_air == true
                        local forceSafe = (ov and ov.safe) or (cfg.enabled and cfg.safePoints and (inAir or st.misses > 0 or st.inDef))
                        applyOverride(applied, "Override safe point", forceSafe and "Force" or "-")

                        if isActive and overridePass % 8 == 0 then
                            Resolver.targetText = string.format("%s · %s [%s] (%d°) · M:%d", nm:sub(1, 12), modeTag, st.aaClass or "?", roundInt(yawOff), st.misses)
                        end
                    else
                        releaseAutomaticOverrides(applied, ov)
                    end
                end
            end
        end
    end
end

do
    RageCtrl.state = { dmg = nil, hc = nil, baim = false, safe = false, dtPct = 0, choke = 0, speed = 0, wallDmg = nil }
    -- Which rage keys are switched on right now (for the keybind list).
    RageCtrl.keys = { dmg = false, baim = false, safe = false }
    local dmgToggle, baimToggle, safeToggle = false, false, false
    local prevDmgK, prevBaimK, prevSafeK = false, false, false
    local owned = { dmg = false, hc = false, baim = false, safe = false }
    local wbCache = { tgt = nil, part = nil, tick = -100, val = nil }

    local function setMinDmg(val)
        if type(rage) ~= "table" then return end
        local fn = rage.override_min_damage or rage.override_min_dmg
        if type(fn) == "function" then pcall(fn, val) end
    end

    function RageCtrl.resetToggles()
        dmgToggle, baimToggle, safeToggle = false, false, false
        prevDmgK, prevBaimK, prevSafeK = false, false, false
    end

    function RageCtrl.stop()
        if owned.dmg then setMinDmg(nil) end
        if owned.hc and type(rage) == "table" and type(rage.override_hitchance) == "function" then pcall(rage.override_hitchance, nil) end
        if owned.baim and type(rage) == "table" and type(rage.override_force_baim) == "function" then pcall(rage.override_force_baim, false) end
        if owned.safe and type(rage) == "table" and type(rage.override_force_safe_point) == "function" then pcall(rage.override_force_safe_point, false) end
        owned = { dmg = false, hc = false, baim = false, safe = false }
        RageCtrl.state.dmg, RageCtrl.state.hc = nil, nil
        RageCtrl.state.baim, RageCtrl.state.safe = false, false
    end

    local function evalKey(keyName, mode, toggleVal, prevDown)
        local down = keyHeld(keyName)
        if mode == "Hold" then return down, down end
        if down and not prevDown then toggleVal = not toggleVal end
        return toggleVal, down
    end

    function RageCtrl.tick()
        if not alive then return end
        if type(rage) == "table" and type(rage.get_double_tap_charge) == "function" then
            local okD, ch = pcall(rage.get_double_tap_charge)
            if okD and finite(ch) then RageCtrl.state.dtPct = math.clamp(roundInt((ch / 14) * 100), 0, 100) end
        elseif type(rage) == "table" and type(rage.is_double_tap_charged) == "function" then
            local okD, c = pcall(rage.is_double_tap_charged)
            if okD then RageCtrl.state.dtPct = c and 100 or 0 end
        end
        if type(globals) == "table" and type(globals.choke_ticks) == "function" then
            local okC, ck = pcall(globals.choke_ticks)
            if okC and finite(ck) then RageCtrl.state.choke = roundInt(ck) end
        end
        if type(movement) == "table" and type(movement.get_speed) == "function" then
            local okS, sp = pcall(movement.get_speed)
            if okS and finite(sp) then RageCtrl.state.speed = roundInt(sp) end
        end

        local cfg = Settings.rage
        if not cfg.enabled then
            RageCtrl.state.wbInfo = nil
            RageCtrl.keys.dmg, RageCtrl.keys.baim, RageCtrl.keys.safe = false, false, false
            if owned.dmg or owned.hc or owned.baim or owned.safe then RageCtrl.stop() end
            return
        end

        dmgToggle, prevDmgK = evalKey(cfg.minDmgKey, cfg.minDmgMode, dmgToggle, prevDmgK)
        baimToggle, prevBaimK = evalKey(cfg.forceBaimKey, cfg.forceBaimMode, baimToggle, prevBaimK)
        safeToggle, prevSafeK = evalKey(cfg.forceSafeKey, cfg.forceSafeMode, safeToggle, prevSafeK)
        local dmgOn, baimOn, safeOn = dmgToggle, baimToggle, safeToggle
        RageCtrl.keys.dmg, RageCtrl.keys.baim, RageCtrl.keys.safe = dmgOn == true, baimOn == true, safeOn == true

        local isAir = false
        if type(movement) == "table" and type(movement.is_grounded) == "function" then
            local okG, gr = pcall(movement.is_grounded)
            if okG and gr == false then isAir = true end
        end

        local tgt, tgtHp = nil, nil
        RageCtrl.state.wallDmg = nil
        if type(rage) == "table" then
            local t = getRageTargetCached()
            if t then
                tgt = type(t) == "table" and (t.player or t.slot) or t
                local hitPart = type(t) == "table" and t.part_name or "head"
                if tgt and type(entity) == "table" and type(entity.get_player_health) == "function" then
                    local okH, hp = pcall(entity.get_player_health, tgt)
                    if okH and finite(hp) then tgtHp = hp end
                end
                if cfg.wallbangGate and tgt and type(rage.get_damage) == "function" then
                    local tcNow = curTick()
                    if wbCache.tgt == tgt and wbCache.part == hitPart and tcNow >= wbCache.tick and tcNow - wbCache.tick < (perfOn() and 4 or 2) then
                        RageCtrl.state.wallDmg = wbCache.val
                    else
                        local eye = getEyePos()
                        local val = nil
                        if eye then
                            local okD, simDmg, isWb = pcall(rage.get_damage, eye, tgt, hitPart)
                            if okD and finite(simDmg) then val = { dmg = roundInt(simDmg), wb = isWb == true } end
                        end
                        wbCache.tgt, wbCache.part, wbCache.tick, wbCache.val = tgt, hitPart, tcNow, val
                        RageCtrl.state.wallDmg = val
                    end
                end
            end
        end

        local wantDmg = dmgOn and cfg.minDmgVal or ((cfg.airOverride and isAir) and cfg.airDmg or nil)
        local wall = RageCtrl.state.wallDmg
        local isWb = cfg.wallbangGate and wall ~= nil and wall.wb == true
        RageCtrl.state.wbInfo = nil
        if isWb then
            -- Lethal: the shot through the wall kills, so it is never filtered out.
            local lethal = tgtHp ~= nil and tgtHp > 0 and wall.dmg >= tgtHp
            local hpNeed = tgtHp and tgtHp > 0 and math.ceil(tgtHp) or nil
            if not wantDmg then
                if cfg.wbOnlyLethal and hpNeed then
                    -- Through walls only to finish: min damage = enemy health.
                    wantDmg = hpNeed
                elseif wall.dmg < cfg.minWallbangDmg and not (cfg.wbLethal and lethal) then
                    wantDmg = (cfg.wbLethal and hpNeed) and math.min(cfg.minWallbangDmg, hpNeed) or cfg.minWallbangDmg
                end
            end
            RageCtrl.state.wbInfo = { dmg = wall.dmg, lethal = lethal }
        end
        local wantHc = (cfg.airOverride and isAir) and cfg.airHc or nil
        if isWb and cfg.wbHc > 0 and (wantHc == nil or cfg.wbHc > wantHc) then wantHc = cfg.wbHc end
        local wantBaim = (baimOn or (cfg.lethalBaim and tgtHp ~= nil and tgtHp > 0 and tgtHp <= cfg.lethalHp)) == true
        local wantSafe = safeOn == true

        if wantDmg ~= nil then
            if not owned.dmg or RageCtrl.state.dmg ~= wantDmg then setMinDmg(wantDmg) end
            owned.dmg = true
        elseif owned.dmg then
            setMinDmg(nil)
            owned.dmg = false
        end

        if type(rage) == "table" and type(rage.override_hitchance) == "function" then
            if wantHc ~= nil then
                if not owned.hc or RageCtrl.state.hc ~= wantHc then pcall(rage.override_hitchance, wantHc) end
                owned.hc = true
            elseif owned.hc then
                pcall(rage.override_hitchance, nil)
                owned.hc = false
            end
        end

        if type(rage) == "table" and type(rage.override_force_baim) == "function" then
            if wantBaim ~= owned.baim then pcall(rage.override_force_baim, wantBaim) end
            owned.baim = wantBaim
        end

        if type(rage) == "table" and type(rage.override_force_safe_point) == "function" then
            if wantSafe ~= owned.safe then pcall(rage.override_force_safe_point, wantSafe) end
            owned.safe = wantSafe
        end

        RageCtrl.state.dmg = wantDmg
        RageCtrl.state.hc = wantHc
        RageCtrl.state.baim = wantBaim
        RageCtrl.state.safe = wantSafe
    end
end

do
    AntiAim.owned = false
    AntiAim.stateName = "Global"
    AntiAim.profileName = "Global"
    AntiAim.lastDef = false
    AntiAim.lastAirFreeze = false
    AntiAim.lastFreeSide = nil
    AntiAim.serverExposed = false
    AntiAim.lastManual = nil
    AntiAim.lastRealSide = "Left"

    local candState, candCount, epochTick, lastTick = "Global", 0, 0, -1
    local lastCharacter = nil
    local timedInv = { state = false, nextAt = 0 }
    local defense, readyAt, flushReq = nil, 0, false
    local shotTick, afWasOn = nil, false
    local prevManL, prevManR, prevManB, prevDefK = false, false, false, false
    local defRequested = false
    local freeCache = { tick = -1, side = nil, exposed = false }
    local localDead = false
    local MANUAL_YAW = { Left = -90, Right = 90, Back = 180 }

    local aaSent, aaSentTick = {}, -1
    local AA_REASSERT_TICKS = 32
    local function aaSet(name, a, b)
        local fn = type(aa) == "table" and aa[name] or nil
        if type(fn) ~= "function" then return end
        local prev = aaSent[name]
        if prev and prev[1] == a and prev[2] == b then return end
        if pcall(fn, a, b) then
            if prev then prev[1], prev[2] = a, b else aaSent[name] = { a, b } end
        end
    end

    function AntiAim.release()
        table.clear(aaSent)
        if AntiAim.owned and type(aa) == "table" then
            if type(aa.override_extended_angles) == "function" then pcall(aa.override_extended_angles, nil) end
            if type(aa.override_extended_angles_enabled) == "function" then pcall(aa.override_extended_angles_enabled, nil) end
            if type(aa.override_fake_pitch) == "function" then pcall(aa.override_fake_pitch, nil) end
            if type(aa.override_fake_pitch_angle) == "function" then pcall(aa.override_fake_pitch_angle, nil) end
            if type(aa.override_show_fake) == "function" then pcall(aa.override_show_fake, false) end
            if type(aa.reset) == "function" then pcall(aa.reset) end
        end
        AntiAim.owned = false
        AntiAim.lastDef, AntiAim.lastAirFreeze = false, false
        AntiAim.lastFreeSide, AntiAim.serverExposed = nil, false
        defense, flushReq, afWasOn = nil, false, false
    end

    function AntiAim.onShot()
        if not Settings.aa.enabled then return end
        shotTick = curTick()
        if AntiAim.lastAirFreeze and type(aa) == "table" and type(aa.unchoke) == "function" then
            flushReq = true
            pcall(aa.unchoke)
        end
    end

    local function detectLocalState()
        local isAir = false
        local isDuck = false
        local speed = 0
        if type(movement) == "table" then
            if type(movement.is_grounded) == "function" then
                local okG, g = pcall(movement.is_grounded)
                if okG and g == false then isAir = true end
            end
            if type(movement.is_ducking) == "function" then
                local okD, d = pcall(movement.is_ducking)
                if okD and d == true then isDuck = true end
            end
            if type(movement.get_speed) == "function" then
                local okS, s = pcall(movement.get_speed)
                if okS and finite(s) then speed = s end
            end
        end
        if isAir then return isDuck and "Air crouch" or "Air" end
        if isDuck then return speed > 2 and "Crouch moving" or "Crouching" end
        if speed > Settings.aa.slowSpeed then return "Moving" end
        if speed > 1.5 then return "Slow" end
        return "Standing"
    end

    local function hitBelongsToEnemy(hitEnt, enemySet)
        if hitEnt == nil then return false end
        if enemySet[hitEnt] then return true end
        local p = resolvePlayer(hitEnt)
        if p and enemySet[p] then return true end
        if type(entity) == "table" and type(entity.is_enemy) == "function" then
            local okE, ie = pcall(entity.is_enemy, hitEnt)
            if okE and ie == true then return true end
        end
        local cur = hitEnt
        for _ = 1, 3 do
            if type(cur) == "number" or type(cur) == "string" then break end
            local par = safeGet(cur, "Parent")
            if not par or par == workspace then break end
            if enemySet[par] then return true end
            local pp = resolvePlayer(par)
            if pp and enemySet[pp] then return true end
            if type(entity) == "table" and type(entity.is_enemy) == "function" then
                local okP, ieP = pcall(entity.is_enemy, par)
                if okP and ieP == true then return true end
            end
            cur = par
        end
        return false
    end

    local function rayClearToEnemy(fromPos, toPos, enemySet)
        local okF, frac, hitEnt = pcall(trace.line, fromPos, toPos)
        if not okF then return false, 0 end
        local f = finite(frac) and frac or 0
        if f >= 0.98 or hitBelongsToEnemy(hitEnt, enemySet) then
            return true, 1
        end
        return false, f
    end

    local distOf = {}
    local function byDist(a, b) return (distOf[a] or math.huge) < (distOf[b] or math.huge) end

    -- The ragebot target's head (or the nearest head), plus, with needList, the alive enemies
    -- sorted nearest first. Without needList the enemy scan is skipped when there is a target.
    local function closestEnemyHead(needList)
        local enemies = {}
        local tgtHead = nil
        local cur = getRageTargetCached()
        if cur then
            local p = type(cur) == "table" and (cur.player or resolvePlayer(cur.slot)) or resolvePlayer(cur)
            tgtHead = p and getHeadOrEyePos(p) or nil
            if tgtHead and not needList then return tgtHead, enemies end
        end
        local myEye = getEyePos()
        local bestPos, bestD2 = nil, math.huge
        table.clear(distOf)
        local list = getEnemiesCached()
        if list then
            for i = 1, #list do
                local e = list[i]
                local okA, al = aliveCached(e)
                if okA and al then
                    if needList then enemies[#enemies + 1] = e end
                    local pos = myEye and getHeadOrEyePos(e)
                    if pos then
                        local d2 = (pos.X - myEye.X)^2 + (pos.Z - myEye.Z)^2
                        distOf[e] = d2
                        if d2 < bestD2 then bestD2, bestPos = d2, pos end
                    end
                end
            end
        end
        if #enemies > 1 then table.sort(enemies, byDist) end
        return tgtHead or bestPos, enemies
    end

    -- Traces are only needed for freestanding, the Auto Peek trigger or the head-status visuals.
    local function needTraces(cfg)
        local v = Settings.visuals
        if v.peekBanner or v.r3dServerHead then return true end
        if not cfg.enabled then return false end
        if cfg.aiAA or cfg.antiRes then return true end
        for _, name in ipairs(AA_STATES) do
            local p = cfg.profiles[name]
            if p and (name == "Global" or p.enabled)
                and (p.freestanding or (p.defensive.enabled and p.defensive.trigger == "Auto Peek")) then
                return true
            end
        end
        return false
    end

    local function freeCacheFresh(tick, maxAge)
        return freeCache.tick >= 0 and tick >= freeCache.tick and tick - freeCache.tick < maxAge
    end

    local function evalServerPeekAndFreestand(enemyPos, enemies, tick, maxAge)
        if freeCacheFresh(tick, maxAge) then
            return freeCache.side, freeCache.exposed
        end
        freeCache.tick = tick
        if type(trace) ~= "table" or type(trace.line) ~= "function" then
            freeCache.side, freeCache.exposed = nil, false
            return nil, false
        end
        local myEye = getEyePos()
        local info = type(aa) == "table" and pcall1(aa.get_info) or nil
        local srvHead = (type(info) == "table") and toVec3(info.server_head_pos) or nil
        local headPos = nil
        if srvHead and srvHead.Magnitude > 0.5 and (not myEye or (srvHead - myEye).Magnitude < 35) then
            headPos = srvHead
        else
            headPos = myEye
        end
        if not headPos then
            freeCache.side, freeCache.exposed = nil, false
            return nil, false
        end

        local enemySet = {}
        if type(enemies) == "table" then
            for i = 1, #enemies do enemySet[enemies[i]] = true end
        end

        local exposed = false
        if type(enemies) == "table" and #enemies > 0 then
            for i = 1, math.min(#enemies, 5) do
                local ePos = getHeadOrEyePos(enemies[i])
                if ePos and rayClearToEnemy(headPos, ePos, enemySet) then
                    exposed = true
                    break
                end
            end
        elseif enemyPos then
            exposed = rayClearToEnemy(headPos, enemyPos, enemySet)
        end

        local side = nil
        if enemyPos then
            local flat = Vector3.new(enemyPos.X - headPos.X, 0, enemyPos.Z - headPos.Z)
            if flat.Magnitude >= 1 then
                local dir = flat.Unit
                local right = Vector3.new(-dir.Z, 0, dir.X)
                local _, vL = rayClearToEnemy(headPos - right * 1.4, enemyPos, enemySet)
                local _, vR = rayClearToEnemy(headPos + right * 1.4, enemyPos, enemySet)
                if math.abs(vL - vR) >= 0.12 then
                    side = (vL < vR) and "Left" or "Right"
                end
            end
        end
        freeCache.side, freeCache.exposed = side, exposed
        return side, exposed
    end

    -- Random step timing inspired by zetch.
    local randMemo = {}
    local seqCache = {}
    local function parseSeq(str)
        if type(str) ~= "string" then return nil end
        local cached = seqCache[str]
        if cached then return cached end
        local out = {}
        for num in str:gmatch("-?%d+%.?%d*") do
            local v = tonumber(num)
            if v and #out < 16 then out[#out + 1] = math.clamp(v, -180, 180) end
        end
        seqCache[str] = out
        return out
    end

    local function waveVal(mode, a, b, amp, step, phase, spinSpeed, key, seq)
        local half = math.floor(phase / math.max(1, step))
        if mode == "Random" then
            local k = key or "default"
            local rec = randMemo[k]
            if not rec or rec.half ~= half then
                local lo, hi = a or -(amp or 45), b or (amp or 45)
                rec = { half = half, v = lo + math.random() * (hi - lo) }
                randMemo[k] = rec
            end
            return rec.v
        end
        if mode == "Sequence" then
            local list = parseSeq(seq)
            if list and #list > 0 then return list[half % #list + 1] end
            return 0
        end
        if mode == "Fixed" or mode == "Off" then return a or 0
        elseif mode == "Switch" then return (half % 2 == 0) and a or b
        elseif mode == "Center" then return (half % 2 == 0) and -amp or amp
        elseif mode == "3-Way" then local m = half % 3; return m == 0 and -amp or (m == 1 and 0 or amp)
        elseif mode == "5-Way" then local m = half % 5; return (m - 2) * (amp * 0.5)
        elseif mode == "Spin" then return wrapDeg(phase * (spinSpeed or 6))
        elseif mode == "Sway" then return math.sin(phase / math.max(1, step) * 0.5) * amp
        elseif mode == "Jitter" then return (half % 2 == 0) and (a or -amp) or (b or amp) end
        return 0
    end

    -- AI anti-aim: Thompson sampling over AA styles ("arms"), learned per movement context.
    -- Success: the server head stayed exposed to an enemy for AIAA_SAFE_SEC and we took no damage.
    -- Failure: damage or death while the style was active (big hits and deaths weigh more), and the
    -- style is switched at once. Stats persist in database; each update fades the context's older
    -- results a little, so the choice follows the resolvers of the current lobby.
    local AIAA_ARMS = {
        static_l = { yawMode = "Off", amp = 0, step = 1, inverter = "Left", desync = 58 },
        static_r = { yawMode = "Off", amp = 0, step = 1, inverter = "Right", desync = 58 },
        center = { yawMode = "Center", amp = 28, step = 2, inverter = "Alternate", desync = 58 },
        wide = { yawMode = "Center", amp = 55, step = 3, inverter = "Alternate", desync = 86 },
        ["3way"] = { yawMode = "3-Way", amp = 35, step = 2, inverter = "Timed", desync = 70 },
        ["5way"] = { yawMode = "5-Way", amp = 42, step = 2, inverter = "Alternate", desync = 64 },
        random = { yawMode = "Random", amp = 45, step = 3, inverter = "Timed", desync = 72 },
        sway = { yawMode = "Sway", amp = 40, step = 4, inverter = "Left", desync = 86 },
        antires = { anti = true },
    }
    local AIAA_ORDER = { "static_l", "static_r", "center", "wide", "3way", "5way", "random", "sway", "antires" }
    local AIAA_CTX = {
        Global = "Stand", Standing = "Stand", Slow = "Stand", Moving = "Move",
        Crouching = "Crouch", ["Crouch moving"] = "Crouch", Air = "Air", ["Air crouch"] = "Air",
    }
    local AIAA_CTX_ORDER = { "Stand", "Move", "Crouch", "Air" }
    local AIAA_DB_KEY = "aura.v1.aiaa." .. tostring(USER_ID)
    local AIAA_SAFE_SEC = 1.5
    local AIAA_DECAY = 0.97
    local AIAA_CAP = 200

    local aiAA = { stats = {}, cur = {}, dirty = false, nextSave = 0, exposedFor = 0, holdLeft = 0, lastT = nil, activeAt = -10 }
    AntiAim.aiArm, AntiAim.aiCtx = nil, nil

    local function aiAARec(ctx, arm)
        local byCtx = aiAA.stats[ctx]
        if not byCtx then byCtx = {}; aiAA.stats[ctx] = byCtx end
        local rec = byCtx[arm]
        if not rec then rec = { 0, 0 }; byCtx[arm] = rec end
        return rec, byCtx
    end

    local function aiAAPick(ctx, exclude)
        local byCtx = aiAA.stats[ctx]
        local best, bestV
        for _, arm in ipairs(AIAA_ORDER) do
            if arm ~= exclude then
                local rec = byCtx and byCtx[arm]
                local v = randBeta(1 + (rec and rec[1] or 0), 1 + (rec and rec[2] or 0))
                if not bestV or v > bestV then best, bestV = arm, v end
            end
        end
        return best
    end

    local function aiAALearn(ctx, arm, success, weight)
        local rec, byCtx = aiAARec(ctx, arm)
        for _, r in pairs(byCtx) do r[1], r[2] = r[1] * AIAA_DECAY, r[2] * AIAA_DECAY end
        if success then rec[1] = rec[1] + weight else rec[2] = rec[2] + weight end
        if rec[1] + rec[2] > AIAA_CAP then rec[1], rec[2] = rec[1] * 0.5, rec[2] * 0.5 end
        aiAA.dirty = true
    end

    -- Damage or death shortly after AI AA was driving the angles counts against the active style.
    local function aiAAFail(weight)
        local ctx = AntiAim.aiCtx
        local arm = ctx and aiAA.cur[ctx]
        if not arm or nowTime() - aiAA.activeAt > 0.5 then return end
        aiAALearn(ctx, arm, false, weight)
        aiAA.cur[ctx] = aiAAPick(ctx, arm)
        aiAA.exposedFor, aiAA.holdLeft = 0, Settings.aa.aiHold
    end

    function AntiAim.aiSave()
        if not aiAA.dirty or type(database) ~= "table" or type(database.write) ~= "function" then return end
        aiAA.dirty = false
        pcall(database.write, AIAA_DB_KEY, aiAA.stats)
        if type(database.flush) == "function" then pcall(database.flush) end
    end

    function AntiAim.aiReset()
        aiAA.stats, aiAA.cur, aiAA.dirty = {}, {}, true
        aiAA.exposedFor, aiAA.holdLeft = 0, 0
        AntiAim.aiSave()
    end

    -- "Now" line plus the best style per context, split in two lines for the menu.
    function AntiAim.aiSummary()
        local parts = {}
        for _, ctx in ipairs(AIAA_CTX_ORDER) do
            local byCtx = aiAA.stats[ctx]
            local bestArm, bestMean = nil, -1
            if byCtx then
                for _, arm in ipairs(AIAA_ORDER) do
                    local rec = byCtx[arm]
                    if rec and rec[1] + rec[2] >= 1 then
                        local mean = (1 + rec[1]) / (2 + rec[1] + rec[2])
                        if mean > bestMean then bestArm, bestMean = arm, mean end
                    end
                end
            end
            parts[#parts + 1] = bestArm and string.format("%s → %s %.0f%%", ctx, bestArm, bestMean * 100) or (ctx .. " → —")
        end
        local now = AntiAim.aiArm and string.format("AI AA: %s [%s]", AntiAim.aiArm, AntiAim.aiCtx or "?") or "AI AA: idle"
        return now, parts[1] .. " · " .. parts[2], parts[3] .. " · " .. parts[4]
    end

    do
        local ok, raw = false, nil
        if type(database) == "table" and type(database.read) == "function" then ok, raw = pcall(database.read, AIAA_DB_KEY) end
        if ok and type(raw) == "table" then
            for _, ctx in ipairs(AIAA_CTX_ORDER) do
                local src = raw[ctx]
                if type(src) == "table" then
                    for _, arm in ipairs(AIAA_ORDER) do
                        local rec = src[arm]
                        if type(rec) == "table" and finite(rec[1]) and finite(rec[2]) and rec[1] >= 0 and rec[2] >= 0 then
                            local dst = aiAARec(ctx, arm)
                            dst[1], dst[2] = math.min(rec[1], AIAA_CAP), math.min(rec[2], AIAA_CAP)
                        end
                    end
                end
            end
        end
    end

    -- Picks this tick's AI style (or nil when AI AA is off) and scores exposure windows.
    local function aiAAStep(cfg, exposed)
        if not cfg.aiAA then
            AntiAim.aiArm, AntiAim.aiCtx, aiAA.lastT = nil, nil, nil
            return nil
        end
        local now = nowTime()
        local dt = aiAA.lastT and math.clamp(now - aiAA.lastT, 0, 0.25) or 0
        aiAA.lastT, aiAA.activeAt = now, now
        local ctx = AIAA_CTX[AntiAim.stateName] or "Stand"
        if ctx ~= AntiAim.aiCtx then aiAA.exposedFor = 0 end
        AntiAim.aiCtx = ctx
        if not aiAA.cur[ctx] then
            aiAA.cur[ctx] = aiAAPick(ctx)
            aiAA.holdLeft = cfg.aiHold
        end
        if exposed then
            aiAA.exposedFor = aiAA.exposedFor + dt
            if aiAA.exposedFor >= AIAA_SAFE_SEC then
                aiAA.exposedFor = 0
                aiAALearn(ctx, aiAA.cur[ctx], true, 1)
                aiAA.holdLeft = aiAA.holdLeft - AIAA_SAFE_SEC
                if aiAA.holdLeft <= 0 then
                    -- Held long enough without a hit: sample again (the same style may win).
                    aiAA.cur[ctx] = aiAAPick(ctx)
                    aiAA.holdLeft = cfg.aiHold
                end
            end
        end
        if now >= aiAA.nextSave then
            aiAA.nextSave = now + 20
            AntiAim.aiSave()
        end
        AntiAim.aiArm = aiAA.cur[ctx]
        return AIAA_ARMS[aiAA.cur[ctx]]
    end

    -- Anti-resolver: makes the real head position hard to predict for enemy resolvers.
    --  * real and fake desync on opposite sides, so animation (LBY / anim desync) guesses pick
    --    the wrong side;
    --  * magnitudes kept between the angles resolvers brute-force (0, ±29, ±58, ±86);
    --  * side, magnitude and yaw jitter side re-rolled after an irregular number of ticks, so
    --    jitter-phase prediction and per-angle hit memory go stale;
    --  * forced side flip when the head becomes exposed, when we take damage and on enemy shots
    --    (if the place sends shot events), so the shooter's resolver works from an old angle.
    local ANTIRES_MAGS = { 16, 41, 45, 71, 75 }
    local ANTIRES_FAKE = 70
    local ar = { side = 1, mag = 45, yawSide = 1, yawK = 1, nextTick = 0, lastExposed = false,
        pendingFlip = false, rerolls = 0, shots = 0, lastShotTick = -100, dir = "Back" }
    -- Auto sides: the body turns back / left / right of the target. A left <-> right turn is a
    -- yaw jump big enough that resolvers treat it as defensive and hold the old angle, while
    -- the desync side flips at the same moment.
    local ANTIRES_DIR_YAW = { Back = 0, Left = -90, Right = 90 }
    local function pickDir(forceChange)
        if forceChange then
            if ar.dir == "Back" then return (math.random() < 0.5) and "Left" or "Right" end
            return (ar.dir == "Left") and "Right" or "Left"
        end
        local r = math.random()
        return r < 0.5 and "Back" or (r < 0.75 and "Left" or "Right")
    end
    AntiAim.antiResOn = false

    local function antiResReroll(tc, flip)
        ar.side = flip and -ar.side or ((math.random() < 0.5) and -1 or 1)
        -- Sides change on every forced flip, and only now and then on the timed re-rolls.
        if flip then ar.dir = pickDir(true) elseif math.random() < 0.2 then ar.dir = pickDir(false) end
        local mag = ar.mag
        while mag == ar.mag do mag = ANTIRES_MAGS[math.random(1, #ANTIRES_MAGS)] end
        ar.mag = mag
        ar.yawSide = (math.random() < 0.5) and -1 or 1
        ar.yawK = 0.5 + math.random() * 0.5
        ar.nextTick = tc + math.random(3, 11)
        ar.rerolls = ar.rerolls + 1
    end

    -- Returns real side (-1/1), desync magnitude and yaw jitter offset for this tick.
    local function antiResStep(tc, exposed, amp)
        if ar.pendingFlip or (exposed and not ar.lastExposed) then
            ar.pendingFlip = false
            antiResReroll(tc, true)
        elseif tc >= ar.nextTick or tc < ar.nextTick - 64 then
            antiResReroll(tc, false)
        end
        ar.lastExposed = exposed
        return ar.side, ar.mag, ar.yawSide * amp * ar.yawK
    end

    -- Called for enemy shot events: flip while our head is exposed (debounced, one per 3 ticks).
    function AntiAim.onEnemyShot()
        ar.shots = ar.shots + 1
        local tc = curTick()
        if not AntiAim.antiResOn or not AntiAim.serverExposed or tc - ar.lastShotTick < 3 then return end
        ar.lastShotTick = tc
        ar.pendingFlip = true
    end

    function AntiAim.antiResStatus()
        if not AntiAim.antiResOn then return "Anti-resolver: idle" end
        local dir = Settings.aa.antiResSides and (" · " .. ar.dir) or ""
        return string.format("Anti-resolver: %s %d°%s · re-rolls %d · enemy shots %d",
            ar.side < 0 and "L" or "R", ar.mag, dir, ar.rerolls, ar.shots)
    end

    local ab = { stage = 0, flip = false, lastTrigger = 0, lastTriggerTick = -100, lastHp = nil, carry = false, keepUntil = -10 }
    local AB_MAGS = { 86, 44, 72, 60 }
    local AB_DEBOUNCE_TICKS = 6
    AntiAim.abStage = 0

    local function localHealth()
        local lp = (type(entity) == "table" and type(entity.get_local_player) == "function") and pcall1(entity.get_local_player) or localPlayer
        if not lp or type(entity) ~= "table" or type(entity.get_player_health) ~= "function" then return nil end
        local ok, hp = pcall(entity.get_player_health, lp)
        return (ok and finite(hp)) and hp or nil
    end

    local function triggerAntiBrute(reason, tc)
        if tc - ab.lastTriggerTick < AB_DEBOUNCE_TICKS then return end
        ab.lastTriggerTick = tc
        ab.stage = ab.stage + 1
        ab.flip = not ab.flip
        ab.lastTrigger = nowTime()
        AntiAim.abStage = ab.stage
        if Settings.aa.antiBrute and type(Visuals.log) == "function" then
            Visuals.log(string.format("[AB] %s -> stage %d", reason, ab.stage), Color3.fromRGB(255, 190, 70))
        end
    end

    function AntiAim.resetAntiBrute()
        ab.stage, ab.flip, ab.lastTrigger, ab.lastTriggerTick, ab.lastHp, ab.carry = 0, false, 0, -100, nil, false
        AntiAim.abStage = 0
    end

    function AntiAim.onLocalDeath()
        aiAAFail(2)
        ar.pendingFlip = true
        triggerAntiBrute("killed", curTick())
        ab.carry = ab.stage > 0
    end

    -- A stage earned by dying survives the respawn; the reset timer restarts from the spawn.
    function AntiAim.onLocalSpawn()
        if not ab.carry then return end
        local now = nowTime()
        ab.carry = false
        ab.keepUntil = now + 3
        ab.lastTrigger = now
        ab.lastHp = nil
    end

    function AntiAim.onRoundStart()
        if ab.carry or nowTime() < ab.keepUntil then return end
        AntiAim.resetAntiBrute()
    end

    local function trackDamage(tc)
        local hp = localHealth()
        if hp and ab.lastHp and hp < ab.lastHp and hp > 0 then
            aiAAFail((ab.lastHp - hp) >= 60 and 1.5 or 1)
            ar.pendingFlip = true
            triggerAntiBrute(string.format("took %d dmg", roundInt(ab.lastHp - hp)), tc)
        end
        ab.lastHp = hp
    end

    local function checkEdgeKey(keyName, prev)
        local d = keyHeld(keyName)
        return d, (d and not prev)
    end

    local function toggleManual(dir)
        if type(aa) ~= "table" or type(aa.set_manual) ~= "function" then return end
        local cur = type(aa.get_manual) == "function" and pcall1(aa.get_manual) or nil
        pcall(aa.set_manual, (cur == dir) and nil or dir)
    end

    function AntiAim.tick()
        if not alive or type(aa) ~= "table" then return end
        local cfg = Settings.aa

        local pL, pR, pB, pDef
        prevManL, pL = checkEdgeKey(cfg.manualLeftKey, prevManL)
        prevManR, pR = checkEdgeKey(cfg.manualRightKey, prevManR)
        prevManB, pB = checkEdgeKey(cfg.manualBackKey, prevManB)
        prevDefK, pDef = checkEdgeKey(cfg.defensiveKey, prevDefK)
        if pL then toggleManual("Left") end
        if pR then toggleManual("Right") end
        if pB then toggleManual("Back") end
        if pDef then defRequested = true end

        local tc = curTick()
        if tc ~= lastTick then pcall(trackDamage, tc) end
        local wantTraces = needTraces(cfg)
        if not cfg.enabled then
            if AntiAim.owned then AntiAim.release() end
            if not wantTraces then
                AntiAim.serverExposed = false
                return
            end
            -- AA is off: the traces only feed the head-status banner and 3D visuals, so they are
            -- refreshed less often and the enemy scan runs only when they are refreshed.
            local age = perfOn() and 12 or 6
            if not freeCacheFresh(tc, age) then
                local enPosOff, enemiesOff = closestEnemyHead(true)
                evalServerPeekAndFreestand(enPosOff, enemiesOff, tc, age)
            end
            AntiAim.serverExposed = freeCache.exposed
            return
        end
        local traceAge = perfOn() and 6 or 3
        local enPos, enemiesList = closestEnemyHead(wantTraces and not freeCacheFresh(tc, traceAge))
        local fSide, exposed = nil, false
        if wantTraces then fSide, exposed = evalServerPeekAndFreestand(enPos, enemiesList, tc, traceAge) end
        AntiAim.serverExposed = exposed

        if localPlayer and type(entity) == "table" and type(entity.is_alive) == "function" then
            local okAl, al = aliveCached(localPlayer)
            if okAl and not al then
                localDead = true
                if AntiAim.owned then AntiAim.release() end
                return
            end
            if okAl and al and localDead then
                localDead = false
                AntiAim.onLocalSpawn()
            end
        end

        -- Respawn and spectator handling inspired by zetch.
        local character = localPlayer and safeGet(localPlayer, "Character")
        if character ~= lastCharacter then
            if AntiAim.owned then AntiAim.release() end
            lastCharacter = character
        end
        local team = localPlayer and safeGet(localPlayer, "Team")
        local teamName = team and safeGet(team, "Name")
        if type(teamName) == "string" and string.lower(teamName):find("spectat", 1, true) then
            if AntiAim.owned then AntiAim.release() end
            return
        end

        if not AntiAim.owned then
            AntiAim.owned = true
            epochTick = tc
            pcall(aa.reset)
            table.clear(aaSent)
        end
        if tc == lastTick then return end
        lastTick = tc

        local rawState = detectLocalState()
        if rawState == candState then candCount = candCount + 1 else candState, candCount = rawState, 1 end
        if candCount >= cfg.hysteresis then AntiAim.stateName = rawState end
        local stProf = cfg.profiles[AntiAim.stateName]
        local profName = (stProf and stProf.enabled) and AntiAim.stateName or "Global"
        local prof = cfg.profiles[profName]
        if profName ~= AntiAim.profileName then
            if defense and not prof.defensive.enabled then defense = nil end
            AntiAim.profileName = profName
        end

        local elapsed = tc - epochTick
        local shotNow = shotTick and (tc - shotTick <= 2)
        shotTick = nil

        if defense and (tc >= defense.untilTick or not prof.defensive.enabled) then
            local dc = defense.cfg
            defense = nil
            readyAt = tc + dc.cooldown
            if dc.flush then flushReq = true end
            if dc.teleport and type(aa.force_teleport) == "function" then pcall(aa.force_teleport) end
        end

        local d = prof.defensive
        if d.enabled and not defense and tc >= readyAt then
            local charged = type(rage) == "table" and pcall1(rage.is_double_tap_charged) == true
            local trig = (d.trigger == "Manual" and defRequested)
                or (d.trigger == "On shot" and shotNow)
                or (d.trigger == "Charged" and charged)
                or (d.trigger == "Auto Peek" and exposed)
            if trig and (not d.shift or charged) then
                if d.shift and type(rage) == "table" and type(rage.shift_ticks) == "function" then
                    pcall(rage.shift_ticks, d.shiftTicks)
                end
                defense = { untilTick = tc + d.duration, start = tc, cfg = cloneTbl(d) }
            end
        end
        defRequested = false

        local manualDir = nil
        if cfg.respectManual and type(aa.get_manual) == "function" then
            local okM, md = pcall(aa.get_manual)
            if okM and type(md) == "string" then manualDir = md end
        end

        local pitch = (prof.pitchMode == "Off") and nil or clampPitch(waveVal(prof.pitchMode, prof.pitchA, prof.pitchB, math.abs(prof.pitchA - prof.pitchB) * 0.5, prof.pitchStep, elapsed, nil, "pitch"))
        -- AI anti-aim replaces the profile's yaw modifier, inverter and desync with its current style.
        local aiArm = aiAAStep(cfg, exposed)
        -- Anti-resolver runs when AI AA picks it, or on its own when AI AA is off.
        local antiOn = (aiArm ~= nil and aiArm.anti == true) or (aiArm == nil and cfg.antiRes == true)
        AntiAim.antiResOn = antiOn
        local styleArm = (aiArm and not aiArm.anti) and aiArm or nil
        local arSide, arMag, arYaw
        if antiOn then arSide, arMag, arYaw = antiResStep(tc, exposed, math.max(prof.yawAmp, 20)) end
        local yawMod
        if antiOn then
            yawMod = arYaw
        elseif styleArm then
            yawMod = waveVal(styleArm.yawMode, -styleArm.amp, styleArm.amp, styleArm.amp, styleArm.step, elapsed, nil, "aiyaw")
        elseif prof.yawMode == "Sine" then
            -- Time-based sway inspired by iq.lua.
            yawMod = math.sin(nowTime() * math.pi * 2 * math.clamp(prof.sineHz or 3, 0.2, 20)) * prof.yawAmp
        else
            yawMod = waveVal(prof.yawMode, -prof.yawAmp, prof.yawAmp, prof.yawAmp, prof.yawStep, elapsed, prof.spinSpeed, "yaw", prof.yawSeq)
        end

        -- baseYaw: direction that yaw offsets are measured from (target, manual side or plain base).
        local yawBase, baseYaw = prof.yawBase, 0
        if yawBase == "at_targets" then
            local myEye = enPos and getEyePos()
            local camYaw = nil
            if myEye and type(client) == "table" and type(client.get_camera_angles_deg) == "function" then
                local okCam, _, cy = pcall(client.get_camera_angles_deg)
                if okCam and finite(cy) then camYaw = cy end
            end
            if myEye and camYaw then
                local dx, dz = enPos.X - myEye.X, enPos.Z - myEye.Z
                local tgtYaw = math.deg(math.atan2(-dx, -dz))
                baseYaw = wrapDeg(tgtYaw - camYaw)
            end
            yawBase = "camera"
        end
        local yaw = baseYaw + prof.yawOffset + yawMod
        if antiOn and cfg.antiResSides and not manualDir then yaw = yaw + ANTIRES_DIR_YAW[ar.dir] end

        local manualYaw = manualDir and MANUAL_YAW[manualDir]
        if manualYaw then
            yaw, yawBase = manualYaw, "camera"
            baseYaw = wrapDeg(manualYaw - 180)
        end

        local invMode = styleArm and styleArm.inverter or prof.inverter
        local invStep = styleArm and styleArm.step or prof.desyncStep
        local inverted = invMode == "Right"
            or (invMode == "Alternate" and (math.floor(elapsed / math.max(1, invStep)) % 2 == 1))
        if invMode == "Timed" then
            -- Timed inverter inspired by iq.lua.
            local nowT = nowTime()
            if nowT >= timedInv.nextAt or nowT < timedInv.nextAt - 5 then
                timedInv.state = not timedInv.state
                local base = math.clamp(prof.invMs or 150, 30, 2000) / 1000
                local rnd = math.clamp(prof.invRand or 10, 0, 90) / 100
                timedInv.nextAt = nowT + base * (1 + (math.random() * 2 - 1) * rnd)
            end
            inverted = timedInv.state
        end
        local usedFree = nil
        if antiOn then
            -- Freestanding is predictable (resolvers check wall sides), so anti-resolver owns the side.
            inverted = arSide < 0
        elseif prof.freestanding and not manualDir and fSide then
            usedFree = fSide
            inverted = (fSide == "Right")
        end

        if ab.stage > 0 and cfg.abReset > 0 and nowTime() - ab.lastTrigger > cfg.abReset then
            ab.stage, ab.flip = 0, false
            AntiAim.abStage = 0
        end
        local abMag = nil
        -- With AI AA on, the AI does the switching after hits, so anti-brute is not applied on top.
        if cfg.antiBrute and ab.stage > 0 and not aiArm and not antiOn then
            if ab.flip and not usedFree then inverted = not inverted end
            if cfg.abMode == "Flip + vary" then abMag = AB_MAGS[(ab.stage - 1) % #AB_MAGS + 1] end
        end

        local rollVal = nil
        if prof.rollMode == "Static" then rollVal = prof.rollAmount
        elseif prof.rollMode == "Follow Inv" then rollVal = inverted and math.abs(prof.rollAmount) or -math.abs(prof.rollAmount)
        elseif prof.rollMode == "Opposite Inv" then rollVal = inverted and -math.abs(prof.rollAmount) or math.abs(prof.rollAmount)
        elseif prof.rollMode == "Jitter" then rollVal = ((math.floor(elapsed / math.max(1, prof.rollStep)) % 2 == 0) and 1 or -1) * prof.rollAmount
        elseif prof.rollMode == "Sway" then rollVal = math.sin(elapsed / math.max(1, prof.rollStep) * 0.5) * prof.rollAmount end

        local fpVal, fpOffOverride = nil, nil
        if prof.fakePitchMode == "Down" then fpVal = -70
        elseif prof.fakePitchMode == "Up" then fpVal = 70
        elseif prof.fakePitchMode == "Zero" then fpVal = 0
        elseif prof.fakePitchMode == "Custom" then fpVal = prof.fakePitchA
        elseif prof.fakePitchMode == "Jitter" then fpVal = (math.floor(elapsed / math.max(1, prof.fakePitchStep)) % 2 == 0) and prof.fakePitchA or prof.fakePitchB end

        if defense then
            local dc, ph = defense.cfg, tc - defense.start
            pitch = clampPitch(waveVal(dc.pitchMode, dc.pitchA, dc.pitchB, 89, dc.step, ph, nil, "defpitch"))
            yaw = baseYaw + dc.yawOffset + ((math.floor(ph / math.max(1, dc.step)) % 2 == 0) and -dc.yawAmp or dc.yawAmp)
            if dc.rollAmount ~= 0 then rollVal = (ph % 2 == 0) and dc.rollAmount or -dc.rollAmount end
            if dc.fakePitch then
                fpVal = (ph % 2 == 0) and 70 or -70
                fpOffOverride = (ph % 2 == 0) and 20 or -20
            end
        end

        local isAirNow = (rawState == "Air" or rawState == "Air crouch")
        local afKey = keyHeld(cfg.airFreezeKey)
        local afActive = cfg.airFreeze and isAirNow and afKey
        if afActive and not defense then
            pitch = (tc % 2 == 0) and 89 or -89
            yaw = yaw + ((tc % 2 == 0) and 110 or -110)
            rollVal = (tc % 2 == 0) and 100 or -100
        end
        if afWasOn and not afActive then
            flushReq = true
            if cfg.airFreezeTeleport and type(aa.force_teleport) == "function" then pcall(aa.force_teleport) end
            if cfg.airFreezeShift and type(rage) == "table" and type(rage.shift_ticks) == "function" then pcall(rage.shift_ticks, 12) end
        end
        afWasOn = afActive

        AntiAim.lastDef = (defense ~= nil)
        AntiAim.lastAirFreeze = afActive
        AntiAim.lastFreeSide = usedFree
        AntiAim.lastManual = manualDir
        AntiAim.lastRealSide = inverted and "Right" or "Left"

        if flushReq and type(aa.unchoke) == "function" then pcall(aa.unchoke) end

        if tc - aaSentTick >= AA_REASSERT_TICKS or tc < aaSentTick then
            table.clear(aaSent)
            aaSentTick = tc
        end
        aaSet("override_yaw_modifier", "Disabled")
        aaSet("override_yaw_offset", 0)
        aaSet("override_pitch", pitch)
        aaSet("override_yaw", wrapDeg(yaw), yawBase)
        aaSet("override_body_yaw", true)
        aaSet("override_inverter", inverted)

        if antiOn and type(aa.override_desync) == "function" then
            -- Real on our side, fake on the other one.
            local sign = inverted and -1 or 1
            aaSet("override_desync", arMag * sign, -ANTIRES_FAKE * sign)
        elseif not aiArm and not antiOn and prof.desyncMode == "Explicit" and type(aa.override_desync) == "function" then
            local sign = inverted and -1 or 1
            local real, fake = prof.real, prof.fake
            if abMag then
                local peak = math.max(1, math.abs(real), math.abs(fake))
                real = math.clamp(real * abMag / peak, -86, 86)
                fake = math.clamp(fake * abMag / peak, -86, 86)
            end
            aaSet("override_desync", real * sign, fake * sign)
        else
            local left, right = prof.left, prof.right
            if styleArm then
                left, right = styleArm.desync, styleArm.desync
            elseif antiOn then
                left, right = arMag, arMag
            elseif abMag then
                left, right = abMag, abMag
            end
            aaSet("override_desync_limits", left, right)
        end

        if afActive then
            aaSet("override_fake_lag", true)
            aaSet("override_fake_lag_limit", cfg.airFreezeChoke)
            aaSet("override_fake_lag_variability", 0)
        elseif prof.fakeLag then
            aaSet("override_fake_lag", not flushReq)
            aaSet("override_fake_lag_limit", flushReq and 0 or prof.lagLimit)
            aaSet("override_fake_lag_variability", prof.lagVar)
        else
            aaSet("override_fake_lag", false)
        end

        if type(aa.override_extended_angles) == "function" then
            if type(aa.override_extended_angles_enabled) == "function" then
                aaSet("override_extended_angles_enabled", rollVal ~= nil)
            end
            aaSet("override_extended_angles", rollVal and math.clamp(rollVal, -100, 100) or nil)
        end
        if type(aa.override_fake_pitch) == "function" then
            aaSet("override_fake_pitch", fpVal)
            if type(aa.override_fake_pitch_angle) == "function" then
                aaSet("override_fake_pitch_angle", fpVal and (fpOffOverride or prof.fakePitchOff) or nil)
            end
        end
        if type(aa.override_show_fake) == "function" then aaSet("override_show_fake", cfg.showFake == true) end

        flushReq = false
    end
end

do
    AiPeek.state = "idle"
    AiPeek.status = ""
    AiPeek.best = nil
    AiPeek.points = {}
    AiPeek.origin = nil
    -- True while the local character has a Humanoid that AI peek can walk.
    AiPeek.canMove = false

    -- Movement: Humanoid:MoveTo walks the character to the peek point and back. The default
    -- controls leave MoveTo alone while no movement key is pressed; pressing one cancels the peek.
    local driving, lastGoal, lastGoalAt = false, nil, 0

    local function getHumanoid()
        local ch = localPlayer and safeGet(localPlayer, "Character")
        local hum = ch and safeFindClass(ch, "Humanoid")
        local root = ch and (safeFindChild(ch, "HumanoidRootPart") or safeGet(hum, "RootPart"))
        if hum and (safeGet(hum, "Health") or 0) <= 0 then return nil, nil end
        return hum, root
    end

    local function walkSpeed()
        local hum = getHumanoid()
        local ws = hum and safeGet(hum, "WalkSpeed")
        return (finite(ws) and ws > 1) and ws or 16
    end

    -- Tell the character to walk towards `pos` (eye-level Vector3). True if it was told to move.
    local function driveTowards(pos)
        local hum, root = getHumanoid()
        local rp = root and safeGet(root, "Position")
        if not hum or not rp then return false end
        local goal = Vector3.new(pos.X, rp.Y, pos.Z)
        local now = nowTime()
        -- MoveTo keeps walking on its own; re-issue only for a new goal or every 0.5 s.
        if driving and lastGoal and (lastGoal - goal).Magnitude < 0.05 and now - lastGoalAt < 0.5 then return true end
        if not pcall(function() hum:MoveTo(goal) end) then return false end
        driving, lastGoal, lastGoalAt = true, goal, now
        return true
    end

    local function driveStop()
        if not driving then return end
        driving, lastGoal = false, nil
        local hum, root = getHumanoid()
        local rp = root and safeGet(root, "Position")
        if hum and rp then pcall(function() hum:MoveTo(rp) end) end
    end

    local MOVE_KEYS = { "W", "A", "S", "D" }
    local function playerMoving()
        for i = 1, #MOVE_KEYS do
            if keyHeld(MOVE_KEYS[i]) then return true end
        end
        return false
    end

    local PARTS_HEAD = { "head" }
    local PARTS_BODY = { "head", "chest", "pelvis" }
    local KNEE = Vector3.new(0, 3.2, 0)
    local FLOOR_PROBE = Vector3.new(0, 7, 0)
    local scanTick, stateAt, shotAt = -100, 0, nil

    local function traceFrac(a, b)
        local ok, frac = pcall(trace.line, a, b)
        return (ok and finite(frac)) and frac or 0
    end

    -- Clear at head and knee height, and there is floor under the end point.
    local function walkable(fromEye, toEye)
        if traceFrac(fromEye, toEye) < 0.98 then return false end
        if traceFrac(fromEye - KNEE, toEye - KNEE) < 0.98 then return false end
        return traceFrac(toEye, toEye - FLOOR_PROBE) < 0.98
    end

    local function damageFrom(eye, enemy, cfg)
        local best = 0
        for _, part in ipairs(cfg.aiPeekBody and PARTS_BODY or PARTS_HEAD) do
            local ok, dmg = pcall(rage.get_damage, eye, enemy, part)
            if ok and finite(dmg) and dmg > best then best = dmg end
            if best >= cfg.aiPeekMinDmg then break end
        end
        return best
    end

    local function enough(dmg, enemy, cfg)
        if dmg <= 0 then return false end
        if dmg >= cfg.aiPeekMinDmg then return true end
        local hp = type(entity) == "table" and pcall1(entity.get_player_health, enemy) or nil
        return finite(hp) and hp > 0 and dmg >= hp
    end

    -- Ragebot target first, then the nearest other enemy.
    local function peekTargets(eye)
        local out = {}
        local cur = getRageTargetCached()
        local tgt = type(cur) == "table" and (cur.player or resolvePlayer(cur.slot)) or (cur and resolvePlayer(cur)) or nil
        if tgt then out[1] = tgt end
        local list, nearest, nearestD = getEnemiesCached(), nil, math.huge
        if list then
            for i = 1, #list do
                local e = list[i]
                local okA, al = aliveCached(e)
                local pos = okA and al and e ~= tgt and getHeadOrEyePos(e) or nil
                if pos and (pos - eye).Magnitude < nearestD then nearest, nearestD = e, (pos - eye).Magnitude end
            end
        end
        if nearest then out[#out + 1] = nearest end
        return out
    end

    local function scan(cfg, originEye)
        table.clear(AiPeek.points)
        local targets = peekTargets(originEye)
        local aim = targets[1] and getHeadOrEyePos(targets[1])
        if not aim then return nil, "no targets" end
        local flat = Vector3.new(aim.X - originEye.X, 0, aim.Z - originEye.Z)
        if flat.Magnitude < 1 then return nil, "too close" end
        local right = Vector3.new(-flat.Unit.Z, 0, flat.Unit.X)
        for _, e in ipairs(targets) do
            if enough(damageFrom(originEye, e, cfg), e, cfg) then return nil, "visible" end
        end
        local best = nil
        for side = -1, 1, 2 do
            local prevEye = originEye
            for i = 1, cfg.aiPeekPoints do
                local dist = cfg.aiPeekRange * i / cfg.aiPeekPoints
                local eye = originEye + right * (side * dist)
                if not walkable(prevEye, eye) then break end
                prevEye = eye
                local hitE, hitDmg = nil, 0
                for _, e in ipairs(targets) do
                    local dmg = damageFrom(eye, e, cfg)
                    if dmg > hitDmg and enough(dmg, e, cfg) then hitE, hitDmg = e, dmg end
                end
                AiPeek.points[#AiPeek.points + 1] = { pos = eye, ok = hitE ~= nil }
                if hitE then
                    local score = hitDmg - dist * 4
                    if not best or score > best.score then
                        best = { pos = eye, dmg = hitDmg, dist = dist, side = side, enemy = hitE, score = score }
                    end
                    break
                end
            end
        end
        return best, best and "ready" or "no damage"
    end

    local backDeadline = nil
    local function setState(s) AiPeek.state, stateAt, backDeadline = s, nowTime(), nil end

    local function finish()
        driveStop()
        AiPeek.state, AiPeek.origin, AiPeek.best, AiPeek.status = "idle", nil, nil, ""
        table.clear(AiPeek.points)
        shotAt = nil
    end

    local function arrived(eye, target)
        return Vector3.new(target.X - eye.X, 0, target.Z - eye.Z).Magnitude < 0.6
    end

    function AiPeek.onShot()
        if AiPeek.state == "go" or AiPeek.state == "hold" then shotAt = nowTime() end
    end

    -- idle -> scan (key held) -> go -> hold (shoot) -> back -> scan ... ; release -> back -> idle
    function AiPeek.tick()
        if not alive then return end
        local cfg = Settings.rage
        local held = cfg.enabled and cfg.aiPeek and keyHeld(cfg.aiPeekKey)
            and type(rage) == "table" and type(rage.get_damage) == "function"
            and type(trace) == "table" and type(trace.line) == "function"
        local eye = getEyePos()
        if not eye then
            if AiPeek.state ~= "idle" then finish() end
            return
        end
        local now, tc = nowTime(), curTick()
        AiPeek.canMove = getHumanoid() ~= nil

        -- The player took over with movement keys: drop the peek where we are.
        if AiPeek.state ~= "idle" and AiPeek.state ~= "scan" and playerMoving() then
            finish()
            if held then AiPeek.origin, scanTick = eye, -100; setState("scan") end
            return
        end

        if not held then
            if AiPeek.state == "idle" then return end
            if AiPeek.canMove and AiPeek.origin and AiPeek.state ~= "scan" then
                if AiPeek.state ~= "back" then setState("back") end
            else
                finish()
                return
            end
        elseif AiPeek.state == "idle" then
            AiPeek.origin = eye
            scanTick = -100
            setState("scan")
        end

        local st = AiPeek.state
        if st == "scan" then
            AiPeek.origin = eye
            if tc - scanTick >= (perfOn() and 8 or 4) or tc < scanTick then
                scanTick = tc
                AiPeek.best, AiPeek.status = scan(cfg, eye)
            end
            local dtOk = not cfg.aiPeekDT or pcall1(rage.is_double_tap_charged) == true
            if AiPeek.best and dtOk and AiPeek.canMove then
                shotAt = nil
                setState("go")
            end
        elseif st == "go" then
            if shotAt then
                driveStop()
                setState("hold")
            elseif now - stateAt > math.clamp(AiPeek.best.dist / walkSpeed() + 0.35, 0.4, 2) then
                setState("back")
            elseif arrived(eye, AiPeek.best.pos) then
                driveStop()
                setState("hold")
            elseif not driveTowards(AiPeek.best.pos) then
                setState("back")
            end
        elseif st == "hold" then
            if (shotAt and (now - shotAt) * 1000 >= cfg.aiPeekReturnMs) or (not shotAt and now - stateAt > 0.5) then
                setState("back")
            end
        elseif st == "back" then
            if not backDeadline then
                local backDist = Vector3.new(AiPeek.origin.X - eye.X, 0, AiPeek.origin.Z - eye.Z).Magnitude
                backDeadline = now + math.clamp(backDist / walkSpeed() + 0.6, 0.6, 2.5)
            end
            if arrived(eye, AiPeek.origin) or now > backDeadline or not driveTowards(AiPeek.origin) then
                driveStop()
                if held then
                    AiPeek.best, scanTick = nil, -100
                    setState("scan")
                else
                    finish()
                end
            end
        end
    end

    function AiPeek.describe()
        local st = AiPeek.state
        if st == "idle" then return "Peek: idle" end
        if st == "scan" then
            local b = AiPeek.best
            if b then
                return string.format("Peek: ready · %d dmg · %s %.1f", roundInt(b.dmg), b.side < 0 and "L" or "R", b.dist)
            end
            return "Peek: " .. tostring(AiPeek.status ~= "" and AiPeek.status or "scanning")
        end
        return "Peek: " .. st
    end

    function AiPeek.draw()
        if AiPeek.state == "idle" or not Settings.rage.aiPeekShow or type(render3d) ~= "table" then return end
        local good, bad = Color3.fromRGB(95, 240, 165), Color3.fromRGB(238, 78, 86)
        local acc = ACCENTS[ConfigMgr.prefs.accent] or ACCENTS.Aura
        if type(render3d.sphere) == "function" then
            for _, p in ipairs(AiPeek.points) do
                pcall(render3d.sphere, p.pos, 0.16, p.ok and good or bad, 0.4, true)
            end
        end
        local origin, best = AiPeek.origin, AiPeek.best
        if origin and type(render3d.ring) == "function" then
            pcall(render3d.ring, origin - Vector3.new(0, 4.4, 0), 0.8, 0.06, acc, 0.3, true)
        end
        if origin and best then
            if type(render3d.line) == "function" then pcall(render3d.line, origin, best.pos, good, 2, 0.2, true) end
            if type(render3d.sphere) == "function" then pcall(render3d.sphere, best.pos, 0.32, good, 0.1, true) end
        end
    end

    function AiPeek.stop()
        finish()
    end
end

-- Noclip: while active, every part of the local character stops colliding right before each
-- physics step (RunService.Stepped). The Humanoid keeps standing on floors through its own
-- ground raycasts, so only walls and props are passed through. Parts are restored on release.
do
    local conn, toggled, prevDown = nil, false, false
    local touched = setmetatable({}, { __mode = "k" })
    local parts, partsChar, partsAt = {}, nil, 0

    local function refreshParts(ch, now)
        if ch == partsChar and now < partsAt then return end
        partsChar, partsAt = ch, now + 0.5
        table.clear(parts)
        for _, d in ipairs(ch:GetDescendants()) do
            if d:IsA("BasePart") then parts[#parts + 1] = d end
        end
    end

    local function step()
        if not Noclip.active then return end
        local ch = localPlayer and safeGet(localPlayer, "Character")
        if not ch then return end
        refreshParts(ch, nowTime())
        for i = 1, #parts do
            local part = parts[i]
            if part.CanCollide then
                touched[part] = true
                part.CanCollide = false
            end
        end
    end

    local function restore()
        for part in pairs(touched) do
            if part.Parent then pcall(function() part.CanCollide = true end) end
        end
        table.clear(touched)
    end

    local function setActive(want)
        if want == Noclip.active then return end
        Noclip.active = want
        if type(movement) == "table" and type(movement.set_noclip) == "function" then
            pcall(movement.set_noclip, want)
        end
        if want then
            if not conn and Services.RunService then
                local ok, c = pcall(function() return Services.RunService.Stepped:Connect(function() pcall(step) end) end)
                if ok then conn = c end
            end
        else
            if conn then pcall(function() conn:Disconnect() end); conn = nil end
            restore()
        end
    end

    function Noclip.tick()
        local cfg = Settings.misc
        if not cfg.noclip then
            toggled, prevDown = false, false
            setActive(false)
            return
        end
        local down = keyHeld(cfg.noclipKey)
        if cfg.noclipMode == "Hold" then
            toggled = down
        elseif down and not prevDown then
            toggled = not toggled
        end
        prevDown = down
        setActive(toggled)
    end

    function Noclip.stop()
        toggled, prevDown = false, false
        setActive(false)
    end
end

do
    local accentCol = ACCENTS.Aura

    -- Every 3D draw in this block goes through a per-frame budget, so cosmetics can never
    -- flood the frame. Gameplay visuals are drawn first in paint, cosmetics last.
    -- (the argument below is the global render3d; the local shadows it from here on)
    local r3dLeft = math.huge
    local render3d = (function(real)
        if type(real) ~= "table" then return nil end
        local proxy = { clear = real.clear }
        for _, name in ipairs({ "line", "sphere", "box", "wire_box", "ring" }) do
            local fn = real[name]
            if type(fn) == "function" then
                proxy[name] = function(...)
                    if r3dLeft <= 0 then return nil end
                    r3dLeft = r3dLeft - 1
                    return fn(...)
                end
            end
        end
        return proxy
    end)(render3d)

    local traces, rings, hitFlash = {}, {}, {}
    local localPartPool, hitParticles = {}, {}
    local logs, dmgFloat = {}, nil
    local fpsAvg, lastPaint = 60, nil
    local hmUntil, hmCol = 0, accentCol
    local indY = 0

    local hud = {
        wmAlpha = 0, wmY = -12, wmW = nil,
        arrowsAlpha = 0, arrows = { Left = 0, Right = 0, Back = 0 }, arrowFree = 0,
        indAlpha = 0, stateCur = nil, statePrev = nil, stateT = 1, stateLine = 0,
        tags = {}, metaCol = nil, activeTags = {}, items = {},
        kbAlpha = 0, kbList = {}, kbH = 0,
    }
    local TAG_ORDER = { "AF", "DEF", "PEEK", "DMG", "WB", "BAIM", "SAFE", "HC", "DT", "CHK", "AB", "AI", "AR", "FS" }
    local widthCache, widthCacheSize = {}, 0
    local WHITE = Color3.new(1, 1, 1)

    local function ease(cur, target, speed, dt)
        return cur + (target - cur) * (1 - math.exp(-speed * math.clamp(dt, 0, 0.1)))
    end
    local function lerpCol(a, b, k) return a:Lerp(b, math.clamp(k, 0, 1)) end
    local function setTransparency(d, a) d.Transparency = a end
    local function drawFaded(fn, alpha, ...)
        local ok, d = pcall(fn, ...)
        if ok and d and alpha < 0.995 then
            pcall(setTransparency, d, math.clamp(alpha, 0, 1))
        end
    end
    local function textWidth(text, size, font)
        local key = text .. "|" .. size
        local cached = widthCache[key]
        if cached then return cached end
        local w = nil
        if type(render) == "table" and type(render.measure_text) == "function" then
            local ok, a = pcall(render.measure_text, text, size, font)
            if ok then
                if finite(a) then w = a
                elseif a ~= nil then
                    local v = safeGet(a, "X") or safeGet(a, "x")
                    if finite(v) then w = v end
                end
            end
        end
        w = w or (#text * size * 0.55)
        if widthCacheSize > 256 then widthCache, widthCacheSize = {}, 0 end
        widthCache[key], widthCacheSize = w, widthCacheSize + 1
        return w
    end
    local nextChamsSync = 0
    local activeShots = {}
    local nextShotSweep = 0

    local chamsSig = setmetatable({}, { __mode = "k" })
    local chamsAt = setmetatable({}, { __mode = "k" })
    local chamsGlobalSig = nil
    local chamsEnabledSent = false
    local chamsReassertAt = 0
    local CHAMS_REASSERT = 6
    -- Unchanged chams are still re-applied every CHAMS_REASSERT seconds, but at most one player
    -- per sync: re-applying everyone in the same frame caused a hitch every 6 seconds.
    local chamsNow, chamsReassertLeft = 0, 0
    local function applyChams(p, sig, vis, occ)
        if chamsSig[p] == sig then
            if chamsReassertLeft <= 0 or chamsNow - (chamsAt[p] or 0) < CHAMS_REASSERT then return end
            chamsReassertLeft = chamsReassertLeft - 1
        end
        if pcall(chams.apply_to_player, p, vis, occ) then chamsSig[p], chamsAt[p] = sig, chamsNow end
    end

    function Visuals.setAccent(c) accentCol = c or ACCENTS.Aura end

    local function pushLog(text, col)
        table.insert(logs, 1, { text = text, col = col, untilAt = nowTime() + 4.0 })
        while #logs > 6 do table.remove(logs) end
    end

    function Visuals.log(text, col)
        if Settings.visuals.logs then pushLog(text, col or accentCol) end
    end

    function Visuals.onFire(ev)
        local p = ev.player or resolvePlayer(ev.target)
        local fromPos = getEyePos()
        local toPos = toVec3(ev.point) or (p and getHeadOrEyePos(p)) or nil
        if ev.id then
            activeShots[tostring(ev.id)] = {
                from = fromPos, to = toPos, player = p, hitbox = ev.hitbox,
                expiresAt = nowTime() + SHOT_CACHE_SECONDS,
            }
        end
    end

    function Visuals.onFeedback(ev, isHit)
        local cfg = Settings.visuals
        local t = nowTime()
        local cached = takeShotEntry(activeShots, ev.id, t)

        local p = ev.player or resolvePlayer(ev.target) or (cached and cached.player)
        local fromPos = (cached and cached.from) or getEyePos()
        local toPos = toVec3(ev.point) or (p and getHeadOrEyePos(p)) or (cached and cached.to)
        local hb = tostring(ev.hitbox or (cached and cached.hitbox) or "body")
        local isHead = string.lower(hb):find("head", 1, true) ~= nil

        if isHit then
            local hpLeft = tonumber(ev.health_remaining)
            if hpLeft and hpLeft <= 0 then
                Visuals.onKill((p and getHeadOrEyePos(p)) or toPos)
            end
            local col = isHead and Color3.fromRGB(255, 200, 70) or accentCol
            if cfg.r3dTracers and fromPos and toPos then
                traces[#traces + 1] = { p1 = fromPos, p2 = toPos, col = col, untilAt = t + 1.1 }
            end
            if cfg.r3dRings and toPos then
                rings[#rings + 1] = { pos = toPos, col = col, startAt = t, dur = 0.7 }
            end
            if cfg.hitParticles and toPos then
                local st = cfg.hitPartStyle or "Burst"
                local cnt = math.clamp(roundInt(cfg.hitPartCount or 14), 6, 28)
                local cap = 48
                if perfOn() then cnt, cap = math.max(4, math.floor(cnt / 2)), 20 end
                local life = (st == "Shockwave") and 0.55 or 0.68
                for i = 1, cnt do
                    if #hitParticles >= cap then table.remove(hitParticles, 1) end
                    local ang = (i / cnt) * math.pi * 2 + (math.random() - 0.5) * 0.45
                    local elev = (st == "Headburst" or isHead) and (0.25 + math.random() * 0.9) or ((math.random() - 0.3) * 1.1)
                    local spd = (st == "Sparks" and 12 or 8.5) + math.random() * 7.5
                    local horiz = math.cos(elev) * spd
                    local vy = math.sin(elev) * spd + ((st == "Headburst") and 3.5 or 1.5)
                    hitParticles[#hitParticles + 1] = {
                        x = toPos.X, y = toPos.Y, z = toPos.Z,
                        vx = math.cos(ang) * horiz, vy = vy, vz = math.sin(ang) * horiz,
                        grav = (st == "Shockwave") and 4 or ((st == "Sparks") and 16 or 12),
                        drag = (st == "Sparks") and 0.94 or 0.92,
                        size = (st == "Sparks" and 0.09 or 0.14) + math.random() * 0.08,
                        phase = i / cnt,
                        style = st,
                        colMode = cfg.hitPartColor or "Accent",
                        isHead = isHead,
                        startAt = t,
                        dur = life + math.random() * 0.15,
                    }
                end
                if st == "Shockwave" then
                    rings[#rings + 1] = { pos = toPos - Vector3.new(0, 0.4, 0), col = accentCol, startAt = t, dur = 0.55 }
                end
            end
            if cfg.hitChams and p and type(chams) == "table" and type(chams.apply_to_player) == "function" then
                pcall(chams.apply_to_player, p, { color = col, material = "Neon", transparency = 0.1 })
                hitFlash[p] = t + 0.9
                chamsSig[p] = nil
            end
            if cfg.hitmarker then
                hmUntil, hmCol = t + 0.45, col
                local dmg = tonumber(ev.damage)
                dmgFloat = { text = (dmg and dmg > 0) and ("-" .. tostring(roundInt(dmg))) or (isHead and "HEAD" or "HIT"), col = col, startAt = t }
            end
            if cfg.logs then
                local _, nm = playerKeyAndName(p or ev.target)
                local dmg = tonumber(ev.damage)
                pushLog(string.format("[HIT] %s · %s%s", nm, hb, dmg and (" -" .. tostring(roundInt(dmg))) or ""), col)
            end
        else
            local col = Color3.fromRGB(238, 78, 86)
            if cfg.r3dTracers and cfg.r3dMissTracers and fromPos and toPos then
                traces[#traces + 1] = { p1 = fromPos, p2 = toPos, col = col, untilAt = t + 1.0 }
            end
            if cfg.r3dRings and cfg.r3dMissTracers and toPos then
                rings[#rings + 1] = { pos = toPos, col = col, startAt = t, dur = 0.6 }
            end
            if cfg.hitChams and p and type(chams) == "table" and type(chams.apply_to_player) == "function" then
                pcall(chams.apply_to_player, p, { color = col, material = "Wireframe", transparency = 0.25 })
                hitFlash[p] = t + 0.7
                chamsSig[p] = nil
            end
            if cfg.logs then
                local _, nm = playerKeyAndName(p or ev.target)
                pushLog(string.format("[MISS] %s · %s", nm, tostring(ev.reason or "resolver")), col)
            end
        end
    end

    local lastDefState, hadEnemiesChams, hadLocalChams = false, false, false
    local predCache = { tick = -1, ticks = nil, items = {} }

    local function resolveChamsCol(name)
        if name == "Accent" then return accentCol end
        return CHAM_COLORS[name] or ACCENTS[name] or accentCol
    end

    do
        local materials = { Matte = Enum.Material.SmoothPlastic, Metal = Enum.Material.Metal, Neon = Enum.Material.Neon }
        local graphite = Color3.fromRGB(54, 57, 64)
        local armsNames = {
            arm = true, arms = true, viewarms = true, fpsarms = true, firstpersonarms = true,
            leftarm = true, rightarm = true, larm = true, rarm = true,
            leftupperarm = true, rightupperarm = true, leftlowerarm = true, rightlowerarm = true,
            hand = true, hands = true, lefthand = true, righthand = true, lhand = true, rhand = true,
            sleeve = true, sleeves = true, leftsleeve = true, rightsleeve = true,
            glove = true, gloves = true, leftglove = true, rightglove = true,
        }
        local weaponNames = { weapon = true, gun = true, viewweapon = true, fpsweapon = true, vmweapon = true }
        local tracked, camera, nextScan = {}, nil, 0
        local groupCache = setmetatable({}, { __mode = "k" })

        local function modelName(object)
            return object.Name:lower():gsub("[^%w]", "")
        end

        local function isViewmodelRoot(object, customName)
            if customName ~= "" then return object.Name == customName end
            local name = modelName(object)
            return armsNames[name] or weaponNames[name] or name:match("^viewmodel") or object.Name:lower():match("^v[_%-]")
        end

        local function partGroup(part, root)
            local object = part
            while object do
                local name = modelName(object)
                if armsNames[name] then return "arms" end
                if weaponNames[name] or object:IsA("Tool") then return "weapon" end
                if object == root then break end
                object = object.Parent
            end
            return "weapon"
        end

        local function restore(object, properties)
            for key, entry in pairs(properties) do
                if safeGet(object, key) == entry.applied then safeSet(object, key, entry.original) end
            end
        end

        local function apply(object, key, value)
            local current = safeGet(object, key)
            if current == nil then return end

            local properties = tracked[object]
            if not properties then
                properties = {}
                tracked[object] = properties
            end
            local entry = properties[key]
            if not entry then
                entry = { original = current }
                properties[key] = entry
            elseif current ~= entry.applied then
                entry.original = current
            end
            entry.applied = value
            if current ~= value then safeSet(object, key, value) end
        end

        function Visuals.clearViewmodelChams()
            for object, properties in pairs(tracked) do restore(object, properties) end
            table.clear(tracked)
            table.clear(groupCache)
            camera, nextScan = nil, 0
            Visuals.viewmodelFound = false
        end

        local function resolveColor(option)
            if option == "Original" then return nil end
            if option == "Graphite" then return graphite end
            return resolveChamsCol(option)
        end

        function Visuals.syncViewmodelChams(cfg, t)
            local activeCamera = cfg.viewmodelChams and safeGet(workspace, "CurrentCamera") or nil
            if activeCamera ~= camera then
                Visuals.clearViewmodelChams()
                camera = activeCamera
            end
            if not camera or t < nextScan then return end
            nextScan = t + (perfOn() and 1 or 0.4)

            local colors = { arms = resolveColor(cfg.viewmodelArmsColor), weapon = resolveColor(cfg.viewmodelWeaponColor) }
            local material = materials[cfg.viewmodelMaterial] or materials.Matte
            local customName = trimStr(cfg.viewmodelName)
            local seen, found = {}, false
            local function stylePart(part, root)
                if not part:IsA("BasePart") then return end
                found = true
                local group = groupCache[part]
                if not group then
                    group = partGroup(part, root)
                    groupCache[part] = group
                end
                local color = colors[group]
                if not color then return end

                local surface = part:FindFirstChildOfClass("SurfaceAppearance")
                if surface then
                    seen[surface] = true
                    apply(surface, "Color", color)
                else
                    seen[part] = true
                    apply(part, "Color", color)
                    apply(part, "Material", material)
                end
            end

            for _, root in ipairs(camera:GetChildren()) do
                if isViewmodelRoot(root, customName) then
                    stylePart(root, root)
                    for _, object in ipairs(root:GetDescendants()) do stylePart(object, root) end
                end
            end
            for object, properties in pairs(tracked) do
                if not seen[object] then
                    restore(object, properties)
                    tracked[object] = nil
                end
            end
            Visuals.viewmodelFound = found
        end
    end

    local function resetPlayerChams(plr)
        if not plr or type(chams) ~= "table" then return end
        chamsSig[plr] = nil
        if type(chams.reset) == "function" then pcall(chams.reset, plr) end
    end

    local function syncChams(t)
        if type(chams) ~= "table" then return end
        local cfg = Settings.visuals
        chamsNow, chamsReassertLeft = t, 1
        local reassertGlobal = false
        if t >= chamsReassertAt then
            chamsReassertAt = t + CHAMS_REASSERT
            reassertGlobal = true
        end
        for p, exp in pairs(hitFlash) do
            if t >= exp then
                hitFlash[p] = nil
                resetPlayerChams(p)
            end
        end

        local wantAny = cfg.chams or cfg.localChams or (next(hitFlash) ~= nil)
        if not wantAny then
            if hadEnemiesChams or hadLocalChams then
                if type(chams.clear_overrides) == "function" then pcall(chams.clear_overrides) end
                if type(chams.set_enabled) == "function" then pcall(chams.set_enabled, false) end
                hadEnemiesChams, hadLocalChams = false, false
                for k in pairs(chamsSig) do chamsSig[k] = nil end
                chamsGlobalSig, chamsEnabledSent = nil, false
            end
            return
        end

        if (not chamsEnabledSent or reassertGlobal) and type(chams.set_enabled) == "function" then
            pcall(chams.set_enabled, true)
            chamsEnabledSent = true
        end

        if cfg.chams then
            hadEnemiesChams = true
            local visCol = resolveChamsCol(cfg.chamsVis)
            local occCol = resolveChamsCol(cfg.chamsOccCol)
            local visTr = math.clamp((cfg.chamsVisTrans or 12) / 100, 0, 0.95)
            local occTr = math.clamp((cfg.chamsOccTrans or 35) / 100, 0, 0.95)
            local pal = (type(cfg.chamsPalette) == "string" and cfg.chamsPalette ~= "" and cfg.chamsPalette ~= "Off") and cfg.chamsPalette or nil
            local matOrPal = pal or cfg.chamsMat
            local occCfg = { color = occCol, material = cfg.chamsOccMat, transparency = occTr }

            local baseSig = table.concat({ tostring(visCol), tostring(matOrPal), visTr, tostring(occCol),
                tostring(cfg.chamsOccMat), occTr, tostring(cfg.chamsHealth), tostring(cfg.chamsMat) }, "|")
            if chamsGlobalSig ~= baseSig or reassertGlobal then
                if chamsGlobalSig ~= baseSig then
                    for k in pairs(chamsSig) do chamsSig[k] = nil end
                end
                chamsGlobalSig = baseSig
                if not cfg.chamsHealth then
                    pcall(chams.override_visible, visCol, matOrPal, visTr)
                else
                    pcall(chams.override_visible, nil)
                end
                pcall(chams.override_occluded, occCol, cfg.chamsOccMat, occTr)
            end

            if type(entity) == "table" and type(entity.get_enemies) == "function" then
                local list = getEnemiesCached(); local okE = list ~= nil
                if okE and type(list) == "table" then
                    for i = 1, #list do
                        local e = list[i]
                        if not hitFlash[e] then
                            local key = playerKeyAndName(e)
                            local ov = cfg.chamsPlist and key and Resolver.overrides and Resolver.overrides[key] or nil
                            if ov and ov.whitelist then
                                applyChams(e, "wl", { color = Color3.fromRGB(130, 145, 165), material = "Glass", transparency = 0.65 }, { color = Color3.fromRGB(100, 115, 135), material = "Wireframe", transparency = 0.72 })
                            elseif ov and ov.priority then
                                applyChams(e, "prio", { color = Color3.fromRGB(255, 190, 55), material = "Pulse", transparency = 0.08 }, { color = Color3.fromRGB(255, 125, 45), material = "Glow", transparency = 0.2 })
                            elseif cfg.chamsHealth then
                                local okH, hp = pcall(entity.get_player_health, e)
                                local frac = math.clamp((okH and finite(hp) and hp or 100) / 100, 0, 1)
                                local bucket = math.floor(frac * 10 + 0.5)
                                local q = bucket / 10
                                local hpCol = Color3.fromRGB(roundInt((1 - q) * 240), roundInt(q * 235), 75)
                                applyChams(e, "hp" .. bucket, { color = hpCol, material = cfg.chamsMat, palette = pal, transparency = visTr }, occCfg)
                            elseif pal then
                                applyChams(e, "pal", { color = visCol, material = cfg.chamsMat, palette = pal, transparency = visTr }, occCfg)
                            end
                        end
                    end
                end
            end
        elseif hadEnemiesChams then
            hadEnemiesChams = false
            chamsGlobalSig = nil
            pcall(chams.override_visible, nil)
            pcall(chams.override_occluded, nil)
            if type(entity) == "table" and type(entity.get_enemies) == "function" then
                local list = getEnemiesCached(); local okE = list ~= nil
                if okE and type(list) == "table" then
                    for i = 1, #list do
                        if not hitFlash[list[i]] then resetPlayerChams(list[i]) end
                    end
                end
            end
        end

        local lp = (type(entity) == "table" and type(entity.get_local_player) == "function") and pcall1(entity.get_local_player) or localPlayer
        if cfg.localChams and lp then
            hadLocalChams = true
            local lCol = resolveChamsCol(cfg.localChamsCol)
            local lMat = cfg.localChamsMat
            local lTr = math.clamp((cfg.localChamsTrans or 25) / 100, 0, 0.95)
            if cfg.defChams and AntiAim.lastAirFreeze then
                lCol, lMat, lTr = Color3.fromRGB(85, 225, 255), "Pulse", 0.15
            elseif cfg.defChams and AntiAim.lastDef then
                lCol, lMat, lTr = Color3.fromRGB(255, 185, 65), "Neon", 0.12
            end
            applyChams(lp, table.concat({ tostring(lCol), tostring(lMat), lTr }, "|"), { color = lCol, material = lMat, transparency = lTr })
        elseif hadLocalChams then
            hadLocalChams = false
            resetPlayerChams(lp)
        end
    end

    local function isScopedRaw()
        if type(weapon) == "table" and type(weapon.is_scoped) == "function" then
            local ok, sc = pcall(weapon.is_scoped)
            if ok and sc == true then return true end
        end
        if type(client) == "table" and type(client.get_weapon) == "function" then
            local okW, w = pcall(client.get_weapon)
            if okW and type(w) == "table" and w.is_scoped == true then return true end
        end
        return false
    end
    local scopedTick, scopedVal = nil, false
    local function isScopedNow()
        local tc = tickNow()
        if scopedTick ~= tc then scopedTick, scopedVal = tc, isScopedRaw() end
        return scopedVal
    end

    local function resolveParticleCol(mode, phase, idx, t, isCrit)
        if mode == "Rainbow" then
            return Color3.fromHSV((t * 0.28 + (phase or 0)) % 1, 0.85, 1)
        elseif mode == "Cyber" then
            return (idx % 2 == 0) and Color3.fromRGB(0, 235, 255) or Color3.fromRGB(235, 75, 255)
        elseif mode == "Fire" then
            return (idx % 3 == 0) and Color3.fromRGB(255, 215, 75) or ((idx % 2 == 0) and Color3.fromRGB(255, 120, 40) or Color3.fromRGB(255, 65, 45))
        elseif mode == "Ice" then
            return (idx % 2 == 0) and Color3.fromRGB(145, 235, 255) or Color3.fromRGB(220, 248, 255)
        elseif mode == "Gold" then
            return (idx % 2 == 0) and Color3.fromRGB(255, 210, 70) or Color3.fromRGB(255, 240, 175)
        end
        if isCrit then return Color3.fromRGB(255, 215, 95) end
        return accentCol
    end

    local function getLocalCenterPos()
        local lp = (type(entity) == "table" and type(entity.get_local_player) == "function") and pcall1(entity.get_local_player) or localPlayer
        if lp and type(entity) == "table" then
            if type(entity.get_player_hitbox_position) == "function" then
                local okH, a, b, c = pcall(entity.get_player_hitbox_position, lp, "pelvis")
                local v = okH and toVec3(a, b, c) or nil
                if v then return v end
            end
            if type(entity.get_player_position) == "function" then
                local okP, a, b, c = pcall(entity.get_player_position, lp)
                local v = okP and toVec3(a, b, c) or nil
                if v then return v end
            end
        end
        local eye = getEyePos()
        return eye and (eye - Vector3.new(0, 2.2, 0)) or nil
    end

    local function ensureLocalPool(count)
        for i = #localPartPool + 1, count do
            localPartPool[i] = {
                phase = (i / math.max(1, count)) * math.pi * 2,
                tilt = ((i % 5) - 2) * 0.25,
                hOff = ((i % 7) / 6) * 4.4 - 2.0,
                rMul = 0.55 + ((i * 37) % 100) / 140,
                spd = 0.8 + ((i * 53) % 100) / 110,
                size = 0.08 + ((i * 19) % 10) * 0.008,
                fall = ((i * 71) % 100) / 100,
            }
        end
    end

    local function renderLocalParticles(cfg, t, dt)
        if not cfg.localParticles or type(render3d) ~= "table" then return end
        local center = getLocalCenterPos()
        if not center then return end
        local count = math.clamp(roundInt(cfg.localPartCount or 16), 6, 32)
        if perfOn() then count = math.max(6, math.floor(count / 2)) end
        local rad = math.clamp(cfg.localPartRadius or 4, 2, 10)
        local st = cfg.localPartStyle or "Orbit"
        local colMode = cfg.localPartColor or "Accent"
        ensureLocalPool(count)
        local canSphere = type(render3d.sphere) == "function"
        local canBox = type(render3d.wire_box) == "function"
        local canLine = type(render3d.line) == "function"

        for i = 1, count do
            local pt = localPartPool[i]
            local col = resolveParticleCol(colMode, pt.phase / (math.pi * 2), i, t, false)
            local px, py, pz
            local tr = 0.15 + 0.2 * (0.5 + 0.5 * math.sin(t * 3 + pt.phase))
            local sz = pt.size

            if st == "Orbit" then
                local dir = (i % 2 == 0) and 1 or -1
                local ang = pt.phase + t * (1.8 * pt.spd) * dir
                local r = math.max(1.7, rad * (0.65 + 0.35 * math.sin(t * 0.8 + pt.phase)))
                px = center.X + math.cos(ang) * r
                pz = center.Z + math.sin(ang) * r
                py = center.Y + math.sin(ang * 2 + pt.tilt * 4) * 1.4 + pt.tilt * 0.8
            elseif st == "Snow" then
                pt.fall = (pt.fall + dt * (0.28 * pt.spd)) % 1
                local ang = pt.phase + t * 0.35
                local r = 1.6 + (rad - 1.5) * pt.rMul * 0.85
                px = center.X + math.cos(ang) * r + math.sin(t * 1.9 + pt.phase) * 0.35
                pz = center.Z + math.sin(ang) * r + math.cos(t * 1.7 + pt.phase) * 0.35
                py = center.Y + 3.2 - pt.fall * 5.6
                tr = math.max(0.15, math.abs(pt.fall - 0.5) * 1.2)
            elseif st == "Vortex" then
                pt.fall = (pt.fall + dt * (0.55 * pt.spd)) % 1
                local ang = pt.phase + t * 3.4 + pt.fall * math.pi * 2.5
                local r = math.max(1.5, rad * (0.35 + pt.fall * 0.7))
                px = center.X + math.cos(ang) * r
                pz = center.Z + math.sin(ang) * r
                py = center.Y - 2.3 + pt.fall * 4.8
                tr = math.max(0.1, pt.fall * 0.75)
                if canLine then
                    local prevAng = ang - 0.35
                    local tail = Vector3.new(center.X + math.cos(prevAng) * r, py - 0.25, center.Z + math.sin(prevAng) * r)
                    pcall(render3d.line, tail, Vector3.new(px, py, pz), col, 1.5, tr, false)
                end
            elseif st == "Embers" then
                pt.fall = (pt.fall + dt * (0.45 * pt.spd)) % 1
                local ang = pt.phase + math.sin(t * 1.4 + pt.phase) * 0.6
                local r = math.max(1.5, rad * pt.rMul * (0.55 + pt.fall * 0.5))
                px = center.X + math.cos(ang) * r
                pz = center.Z + math.sin(ang) * r
                py = center.Y - 2.4 + pt.fall * 5.0
                tr = math.clamp(pt.fall * 0.85, 0.1, 0.88)
                sz = pt.size * (1.15 - pt.fall * 0.55)
                if canLine then
                    pcall(render3d.line, Vector3.new(px, py - 0.28, pz), Vector3.new(px, py, pz), col, 1.4, tr, false)
                end
            else
                local pulse = 0.5 + 0.5 * math.sin(t * (2.6 * pt.spd) + pt.phase)
                local ang = pt.phase + t * 0.22
                local r = math.max(1.8, rad * pt.rMul)
                px = center.X + math.cos(ang) * r
                pz = center.Z + math.sin(ang) * r
                py = center.Y + pt.hOff + math.sin(t * 1.3 + pt.phase) * 0.4
                tr = 0.12 + (1 - pulse) * 0.65
                sz = pt.size * (0.65 + pulse * 0.7)
            end

            local pos = Vector3.new(px, py, pz)
            if (st == "Starfield" or (st == "Orbit" and i % 3 == 0)) and canBox then
                pcall(render3d.wire_box, CFrame.new(pos) * CFrame.Angles(t * 1.8 + pt.phase, t * 2.2, 0), Vector3.new(sz * 2, sz * 2, sz * 2), col, tr, false)
            elseif canSphere then
                pcall(render3d.sphere, pos, sz, col, tr, false)
            elseif canBox then
                pcall(render3d.wire_box, CFrame.new(pos), Vector3.new(sz * 2, sz * 2, sz * 2), col, tr, false)
            end
        end
    end

    local function renderHitParticles(t, dt)
        if #hitParticles == 0 or type(render3d) ~= "table" then return end
        local canSphere = type(render3d.sphere) == "function"
        local canBox = type(render3d.wire_box) == "function"
        local canLine = type(render3d.line) == "function"
        local step = math.clamp(dt, 0.001, 0.05)

        for i = #hitParticles, 1, -1 do
            local hp = hitParticles[i]
            local age = t - hp.startAt
            if age >= hp.dur then
                table.remove(hitParticles, i)
            else
                local frac = age / hp.dur
                local damp = math.pow(hp.drag, step * 60)
                hp.vx = hp.vx * damp
                hp.vz = hp.vz * damp
                hp.vy = (hp.vy - hp.grav * step) * damp
                hp.x = hp.x + hp.vx * step
                hp.y = hp.y + hp.vy * step
                hp.z = hp.z + hp.vz * step

                local pos = Vector3.new(hp.x, hp.y, hp.z)
                local col = resolveParticleCol(hp.colMode, hp.phase, i, t, hp.isHead)
                local tr = math.clamp(0.08 + frac * 0.88, 0.08, 0.96)
                local sz = hp.size * (1 - frac * 0.65)

                if hp.style == "Sparks" and canLine then
                    local tail = Vector3.new(hp.x - hp.vx * 0.045, hp.y - hp.vy * 0.045, hp.z - hp.vz * 0.045)
                    pcall(render3d.line, tail, pos, col, 2.0, tr, true)
                    if canSphere then pcall(render3d.sphere, pos, sz * 0.65, col, tr, true) end
                elseif (hp.style == "Burst" or hp.style == "Headburst") and i % 2 == 0 and canBox then
                    pcall(render3d.wire_box, CFrame.new(pos) * CFrame.Angles(age * 7 + hp.phase, age * 5, 0), Vector3.new(sz * 2.1, sz * 2.1, sz * 2.1), col, tr, true)
                elseif canSphere then
                    pcall(render3d.sphere, pos, sz, col, tr, true)
                elseif canBox then
                    pcall(render3d.wire_box, CFrame.new(pos), Vector3.new(sz * 2, sz * 2, sz * 2), col, tr, true)
                end
            end
        end
    end

    local function getLocalSpineCF()
        local lp = (type(entity) == "table" and type(entity.get_local_player) == "function") and pcall1(entity.get_local_player) or localPlayer
        local chest = nil
        if lp and type(entity) == "table" and type(entity.get_player_hitbox_position) == "function" then
            local okC, cx, cy, cz = pcall(entity.get_player_hitbox_position, lp, "chest")
            if okC then chest = toVec3(cx, cy, cz) end
        end
        local ch = (lp and safeGet(lp, "Character")) or (localPlayer and safeGet(localPlayer, "Character"))
        if ch then
            local torso = safeFindChild(ch, "UpperTorso") or safeFindChild(ch, "Torso") or safeFindChild(ch, "HumanoidRootPart")
            local cf = torso and safeGet(torso, "CFrame")
            if cf and typeof and typeof(cf) == "CFrame" then
                if chest then
                    return (cf - cf.Position) + chest
                end
                return cf
            end
        end
        if lp and type(entity) == "table" and type(entity.get_player_hitbox_position) == "function" then
            local okL, lx, ly, lz = pcall(entity.get_player_hitbox_position, lp, "left_arm")
            local okR, rx, ry, rz = pcall(entity.get_player_hitbox_position, lp, "right_arm")
            local lv = okL and toVec3(lx, ly, lz) or nil
            local rv = okR and toVec3(rx, ry, rz) or nil
            local base = chest or getLocalCenterPos()
            if base and lv and rv and (rv - lv).Magnitude > 0.2 then
                local right = (rv - lv).Unit
                local up = Vector3.new(0, 1, 0)
                local back = right:Cross(up)
                if back.Magnitude > 0.01 then
                    if type(CFrame.fromMatrix) == "function" then
                        return CFrame.fromMatrix(base, right, up, back.Unit)
                    end
                    return CFrame.new(base) * CFrame.Angles(0, math.atan2(back.X, back.Z), 0)
                end
            end
        end
        local base = chest or getLocalCenterPos()
        if not base then return nil end
        local yaw = 0
        if lp and type(entity) == "table" and type(entity.get_player_angles_deg) == "function" then
            local okA, _, y = pcall(entity.get_player_angles_deg, lp)
            if okA and finite(y) then yaw = y end
        elseif type(client) == "table" and type(client.get_camera_angles_deg) == "function" then
            local okA, _, y = pcall(client.get_camera_angles_deg)
            if okA and finite(y) then yaw = y end
        end
        return CFrame.new(base) * CFrame.Angles(0, math.rad(-yaw), 0)
    end

    local jet = { power = 0.2 }
    local FLAME_STOPS = {
        Fire = { Color3.fromRGB(255, 246, 205), Color3.fromRGB(255, 165, 55), Color3.fromRGB(255, 70, 35) },
        Ice = { Color3.fromRGB(235, 252, 255), Color3.fromRGB(120, 210, 255), Color3.fromRGB(55, 110, 255) },
    }
    local function flameColor(mode, k, t)
        if mode == "Rainbow" then return Color3.fromHSV((t * 0.5 + k * 0.35) % 1, 0.8, 1) end
        if mode == "Accent" then return WHITE:Lerp(accentCol, math.clamp(0.25 + k * 0.9, 0, 1)) end
        local st = FLAME_STOPS[mode] or FLAME_STOPS.Fire
        if k < 0.5 then return st[1]:Lerp(st[2], k * 2) end
        return st[2]:Lerp(st[3], (k - 0.5) * 2)
    end

    local function firstPersonNear(pos, dist)
        local cam = safeGet(workspace, "CurrentCamera")
        local cp = cam and safeGet(safeGet(cam, "CFrame"), "Position")
        return cp ~= nil and (cp - pos).Magnitude < dist
    end

    local renderJetpack

    local trail = { pts = {} }
    local killFx = {}
    local KILL_FX_DUR = 1.4
    Visuals.lastKillFxAt = -10

    function Visuals.onKill(pos)
        local cfg = Settings.visuals
        if not cfg.killFx or not pos then return end
        local t = nowTime()
        Visuals.lastKillFxAt = t
        if #killFx >= 6 then table.remove(killFx, 1) end
        killFx[#killFx + 1] = { pos = pos, start = t, seed = math.random() * 1000, bolt = nil, boltAt = 0 }
        if cfg.killFxFlash then hud.flashAt = t end
        if cfg.killFxSound and type(sounds) == "table" and type(sounds.play_spatial) == "function" then
            pcall(sounds.play_spatial, cfg.killFxStyle == "Soul" and "sparkle" or "zap", pos, 1, 1)
        end
    end

    local function buildBolt(top, bottom, segs, spread)
        local pts = { top }
        for i = 1, segs - 1 do
            local k = i / segs
            local off = spread * (1 - math.abs(k - 0.5) * 1.2)
            pts[#pts + 1] = top:Lerp(bottom, k) + Vector3.new((math.random() * 2 - 1) * off, 0, (math.random() * 2 - 1) * off)
        end
        pts[#pts + 1] = bottom
        return pts
    end

    local function renderKillFx(cfg, t)
        if #killFx == 0 or type(render3d) ~= "table" then return end
        local canLine, canSphere, canRing = type(render3d.line) == "function", type(render3d.sphere) == "function", type(render3d.ring) == "function"
        local style = cfg.killFxStyle or "Both"
        for i = #killFx, 1, -1 do
            local fx = killFx[i]
            local age = t - fx.start
            if age > KILL_FX_DUR then
                table.remove(killFx, i)
            else
                local col = resolveParticleCol(cfg.killFxColor or "Accent", fx.seed % 1, i, t, false)
                local ground = fx.pos - Vector3.new(0, 2.6, 0)
                if canRing and age < 0.6 then
                    local k = age / 0.6
                    pcall(render3d.ring, ground, 0.5 + k * 5, 0.12, col, k * 0.9, false)
                end
                if style ~= "Soul" and canLine and age < 0.5 then
                    if not fx.bolt or t >= fx.boltAt then
                        fx.bolt = buildBolt(fx.pos + Vector3.new(0, 35, 0), ground, 8, 1.6)
                        fx.boltAt = t + 0.05
                    end
                    local flicker = (math.floor(age * 30) % 2 == 0) and 0 or 0.35
                    local tr = math.clamp(age / 0.5 * 0.8 + flicker, 0, 0.95)
                    local glowTr = math.min(0.95, tr + 0.35)
                    local glow = not perfOn()
                    for j = 2, #fx.bolt do
                        if glow then pcall(render3d.line, fx.bolt[j - 1], fx.bolt[j], col, 9, glowTr, false) end
                        pcall(render3d.line, fx.bolt[j - 1], fx.bolt[j], WHITE, 4, tr, false)
                    end
                end
                if style ~= "Lightning" and canSphere then
                    local k = math.clamp(age / KILL_FX_DUR, 0, 1)
                    local rise = (1 - (1 - k) ^ 2) * 6
                    local orb = fx.pos + Vector3.new(math.sin(age * 6 + fx.seed) * 0.35, rise, math.cos(age * 5 + fx.seed) * 0.35)
                    pcall(render3d.sphere, orb, 0.45 * (1 - k * 0.4), col, 0.2 + k * 0.7, false)
                    pcall(render3d.sphere, orb, 0.8 * (1 - k * 0.3), col, 0.75 + k * 0.2, false)
                    if canLine then
                        pcall(render3d.line, fx.pos + Vector3.new(0, rise * 0.4, 0), orb, col, 3, 0.5 + k * 0.45, false)
                    end
                    for o = 1, 3 do
                        local a = age * 7 + o * 2.094
                        pcall(render3d.sphere, orb + Vector3.new(math.cos(a) * 0.7, math.sin(age * 4 + o) * 0.2, math.sin(a) * 0.7),
                            0.1, col, 0.3 + k * 0.6, false)
                    end
                end
            end
        end
    end

    local function renderTrail(cfg, t)
        if not cfg.trail or type(render3d) ~= "table" or type(render3d.line) ~= "function" then
            if #trail.pts > 0 then table.clear(trail.pts) end
            return
        end
        local life = math.clamp((cfg.trailLife or 60) / 100, 0.2, 2.5)
        local center = getLocalCenterPos()
        local pos = nil
        if center then
            pos = (cfg.trailPos == "Body") and center or (center - Vector3.new(0, 2.3, 0))
            local last = trail.pts[#trail.pts]
            if last and (pos - last.p).Magnitude > 12 then table.clear(trail.pts); last = nil end
            if not last or (pos - last.p).Magnitude > 0.45 then
                trail.pts[#trail.pts + 1] = { p = pos, t = t }
                local maxPts = perfOn() and 16 or 40
                while #trail.pts > maxPts do table.remove(trail.pts, 1) end
            end
        end
        while trail.pts[1] and t - trail.pts[1].t > life do table.remove(trail.pts, 1) end
        local n = #trail.pts
        if n < 1 then return end
        local width = cfg.trailWidth or 3
        local mode = cfg.trailColor or "Accent"
        for i = 2, n do
            local a, b = trail.pts[i - 1], trail.pts[i]
            local age = math.clamp((t - b.t) / life, 0, 1)
            pcall(render3d.line, a.p, b.p, resolveParticleCol(mode, i / n, i, t, false),
                math.max(1, width * (1 - age * 0.6)), math.clamp(0.1 + age * 0.85, 0, 0.97), false)
        end
        if pos and (pos - trail.pts[n].p).Magnitude > 0.05 then
            pcall(render3d.line, trail.pts[n].p, pos, resolveParticleCol(mode, 1, n + 1, t, false), width, 0.1, false)
        end
    end

    local function renderBackWings(cfg, t)
        if not cfg.wings or type(render3d) ~= "table" then return end
        local spine = getLocalSpineCF()
        if not spine then return end
        local canBox = type(render3d.box) == "function"
        local canWire = type(render3d.wire_box) == "function"
        local canLine = type(render3d.line) == "function"
        local canSphere = type(render3d.sphere) == "function"
        if not (canBox or canWire) then return end

        local sc = math.clamp((cfg.wingScale or 100) / 100, 0.5, 1.8)
        local spd = (cfg.wingSpeed or 100) / 100
        local st = cfg.wingStyle or "Angel"
        local colMode = cfg.wingColor or "Accent"
        local outline = cfg.wingOutline ~= false and not perfOn()
        local hubCF = spine * CFrame.new(0, 0.2 * sc, 0.65 * sc)
        local flapBase = math.sin(t * 3.1 * spd)

        if st == "Cyber" then
            local coreCol = resolveParticleCol(colMode, 0, 1, t, false)
            local coreCF = hubCF * CFrame.Angles(0, 0, t * 1.6 * math.max(0.3, spd))
            if canWire then pcall(render3d.wire_box, coreCF, Vector3.new(0.42 * sc, 0.42 * sc, 0.18 * sc), coreCol, 0.15, false) end
            if canSphere then pcall(render3d.sphere, hubCF.Position, 0.14 * sc, coreCol, 0.2, false) end
        end

        for side = -1, 1, 2 do
            local bladeCount = (st == "Angel") and 6 or ((st == "Crystal") and 5 or ((st == "Demon") and 4 or 5))
            local shoulderCF = hubCF * CFrame.new(side * 0.28 * sc, 0.12 * sc, 0)
            local prevTip = nil

            for i = 1, bladeCount do
                local wave = math.sin(t * 3.1 * spd - i * 0.34)
                local col = resolveParticleCol(colMode, i / bladeCount, i + (side > 0 and 1 or 0), t, false)
                local tipCol = resolveParticleCol(colMode, (i + 0.5) / bladeCount, i + 1, t, false)

                if st == "Angel" then
                    local len = (2.15 - (i - 1) * 0.26) * sc
                    local span = (0.36 - (i - 1) * 0.02) * sc
                    local roll = side * (0.28 + (i - 1) * 0.22 + wave * 0.16)
                    local sweep = side * (-0.36 - flapBase * 0.14 - i * 0.04)
                    local bladeRoot = shoulderCF * CFrame.new(0, -(i - 1) * 0.14 * sc, (i - 1) * 0.04 * sc)
                        * CFrame.Angles(0, sweep, roll)
                    local bladeCF = bladeRoot * CFrame.new(side * len * 0.5, 0, 0)
                    local sz = Vector3.new(len, span, 0.07 * sc)
                    if canBox then pcall(render3d.box, bladeCF, sz, col, 0.28 + i * 0.04, false) end
                    if outline and canWire then pcall(render3d.wire_box, bladeCF, sz, tipCol, 0.2, false) end
                    local tipPos = (bladeRoot * CFrame.new(side * len, 0, 0)).Position
                    if canLine and prevTip then pcall(render3d.line, prevTip, tipPos, tipCol, 1.4, 0.35, false) end
                    prevTip = tipPos
                elseif st == "Demon" then
                    local len = (2.35 - (i - 1) * 0.25) * sc
                    local roll = side * (-0.38 + (i - 1) * 0.36 + wave * 0.18)
                    local sweep = side * (-0.42 - flapBase * 0.16)
                    local ribRoot = shoulderCF * CFrame.new(0, 0.18 * sc, 0) * CFrame.Angles(0, sweep, roll)
                    local midPos = (ribRoot * CFrame.new(side * len * 0.52, 0.28 * sc, 0)).Position
                    local tipPos = (ribRoot * CFrame.new(side * len, -0.08 * sc, 0.12 * sc)).Position
                    if canLine then
                        pcall(render3d.line, shoulderCF.Position, midPos, col, 2.2, 0.12, false)
                        pcall(render3d.line, midPos, tipPos, tipCol, 2.0, 0.15, false)
                        if prevTip then pcall(render3d.line, prevTip, tipPos, col, 1.6, 0.28, false) end
                    end
                    local memCF = ribRoot * CFrame.new(side * len * 0.55, 0.04 * sc, 0.04 * sc)
                    local sz = Vector3.new(len * 0.88, 0.28 * sc, 0.05 * sc)
                    if canBox then pcall(render3d.box, memCF, sz, col, 0.42, false) end
                    if outline and canWire then pcall(render3d.wire_box, memCF, sz, tipCol, 0.22, false) end
                    if canSphere then pcall(render3d.sphere, tipPos, 0.07 * sc, tipCol, 0.18, false) end
                    prevTip = tipPos
                elseif st == "Cyber" then
                    local len = (2.0 - (i - 1) * 0.24) * sc
                    local roll = side * (0.18 + (i - 1) * 0.25 + wave * 0.12)
                    local sweep = side * (-0.32 - flapBase * 0.1)
                    local strutRoot = shoulderCF * CFrame.new(side * 0.14 * sc, -(i - 1) * 0.12 * sc, 0) * CFrame.Angles(0, sweep, roll)
                    local segA = strutRoot * CFrame.new(side * len * 0.34, 0, 0)
                    local segB = strutRoot * CFrame.new(side * len * 0.82, 0, 0)
                    local szA = Vector3.new(len * 0.46, 0.22 * sc, 0.08 * sc)
                    local szB = Vector3.new(len * 0.36, 0.15 * sc, 0.06 * sc)
                    if canBox then
                        pcall(render3d.box, segA, szA, col, 0.34, false)
                        pcall(render3d.box, segB, szB, tipCol, 0.25, false)
                    end
                    if outline and canWire then
                        pcall(render3d.wire_box, segA, szA, tipCol, 0.14, false)
                        pcall(render3d.wire_box, segB, szB, col, 0.12, false)
                    end
                    if canLine then
                        pcall(render3d.line, hubCF.Position, (strutRoot * CFrame.new(side * len, 0, 0)).Position, tipCol, 1.3, 0.38, false)
                    end
                else
                    local dist = (0.85 + (i - 1) * 0.34) * sc
                    local roll = side * (-0.25 + (i - 1) * 0.34 + wave * 0.14)
                    local sweep = side * (-0.38 - flapBase * 0.12)
                    local hover = math.sin(t * 2.4 * spd + i) * 0.08 * sc
                    local shardCF = shoulderCF * CFrame.Angles(0, sweep, roll)
                        * CFrame.new(side * dist, hover, 0)
                        * CFrame.Angles(0.35, t * 0.8 * side, 0.785)
                    local sz = Vector3.new((0.68 - (i - 1) * 0.06) * sc, 0.26 * sc, 0.26 * sc)
                    if canBox then pcall(render3d.box, shardCF, sz, col, 0.3, false) end
                    if outline and canWire then pcall(render3d.wire_box, shardCF, sz, tipCol, 0.15, false) end
                end
            end
        end
    end

    renderJetpack = function(cfg, t, dt)
        if not cfg.jetpack or type(render3d) ~= "table" or type(render3d.box) ~= "function" then return end
        local spine = getLocalSpineCF()
        if not spine or firstPersonNear(spine.Position, 2.6) then return end
        local sc = math.clamp((cfg.jetScale or 100) / 100, 0.5, 1.6)

        local grounded = true
        if type(movement) == "table" and type(movement.is_grounded) == "function" then
            local ok, g = pcall(movement.is_grounded)
            if ok and g == false then grounded = false end
        end
        local speed = RageCtrl.state.speed or 0
        local target = AntiAim.lastAirFreeze and 1.15 or ((not grounded) and 0.9 or (speed > 6 and 0.4 or 0.15))
        jet.power = jet.power + (target - jet.power) * (1 - math.exp(-8 * math.clamp(dt, 0, 0.1)))
        local p = jet.power

        local canWire, canSphere, canLine = type(render3d.wire_box) == "function", type(render3d.sphere) == "function", type(render3d.line) == "function"
        local base = spine * CFrame.new(0, 0.1 * sc, 0.78 * sc)
        pcall(render3d.box, base, Vector3.new(1.15 * sc, 1.25 * sc, 0.42 * sc), Color3.fromRGB(26, 28, 36), 0.05, false)
        if canWire then pcall(render3d.wire_box, base, Vector3.new(1.17 * sc, 1.27 * sc, 0.44 * sc), accentCol, 0.25, false) end

        for side = -1, 1, 2 do
            local tank = base * CFrame.new(side * 0.36 * sc, 0, 0.36 * sc)
            pcall(render3d.box, tank, Vector3.new(0.36 * sc, 1.15 * sc, 0.36 * sc), Color3.fromRGB(40, 43, 54), 0.05, false)
            pcall(render3d.box, tank * CFrame.new(0, 0.25 * sc, 0), Vector3.new(0.38 * sc, 0.08 * sc, 0.38 * sc), accentCol, 0.1, false)
            local nozzle = tank * CFrame.new(0, -0.66 * sc, 0)
            pcall(render3d.box, nozzle, Vector3.new(0.26 * sc, 0.16 * sc, 0.26 * sc), Color3.fromRGB(70, 74, 88), 0.05, false)

            local origin = (nozzle * CFrame.new(0, -0.1 * sc, 0)).Position
            local flicker = 0.85 + 0.15 * math.sin(t * 38 + side * 1.7) + 0.08 * math.random()
            local len = (0.35 + 1.6 * p) * sc * flicker
            if canSphere then
                for i = 1, 5 do
                    local k = (i - 1) / 4
                    local radius = (0.16 + 0.07 * p) * sc * (1 - k * 0.75)
                    pcall(render3d.sphere, origin - Vector3.new(0, len * k, 0), radius, flameColor(cfg.jetFlame, k, t),
                        math.clamp(0.15 + k * 0.6 + (1 - p) * 0.2, 0, 0.95), false)
                end
            end
            if canLine then
                pcall(render3d.line, origin, origin - Vector3.new(0, len * 0.8, 0), flameColor(cfg.jetFlame, 0, t), 3, 0.2, false)
            end
        end
    end

    local chinaHatModel, chinaHatTint
    local chinaHatOriginalFill = Color3.fromRGB(126, 65, 218)
    local chinaHatOriginalRim = Color3.fromRGB(207, 149, 255)

    local function addChinaHatPart(model, class, props)
        props.Parent = model
        props.Anchored = true
        props.CanCollide = false
        props.CanTouch = false
        props.CanQuery = false
        props.CastShadow = false
        return newInst(class, props)
    end

    local function buildChinaHat()
        local model = newInst("Model", { Name = "AuraChinaHat" })
        local root = addChinaHatPart(model, "Part", {
            Name = "Pivot", Size = Vector3.new(0.05, 0.05, 0.05), CFrame = CFrame.new(), Transparency = 1,
        })
        model.PrimaryPart = root

        local count, radius = 20, 1.9
        local peak = Vector3.new(0, 0.72, 0)
        local rimColor = ColorSequence.new(chinaHatOriginalRim)
        local rimAlpha = NumberSequence.new(0.1)
        local rim = {}
        for i = 1, count do
            local angle = (i - 1) * 2 * math.pi / count
            rim[i] = newInst("Attachment", {
                Parent = root, Position = Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius),
            })
        end

        local function addPanelHalf(edge, middle)
            local up, back = peak - middle, middle - edge
            local normal = up.Unit:Cross(back.Unit)
            addChinaHatPart(model, "WedgePart", {
                Size = Vector3.new(0.01, up.Magnitude, back.Magnitude),
                CFrame = CFrame.fromMatrix((peak + edge) / 2, normal, up.Unit, back.Unit),
                Material = Enum.Material.Neon, Color = chinaHatOriginalFill, Transparency = 0.58,
            })
        end

        for i = 1, count do
            local a, b = rim[i], rim[i % count + 1]
            local middle = (a.Position + b.Position) / 2
            addPanelHalf(a.Position, middle)
            addPanelHalf(b.Position, middle)
            newInst("Beam", {
                Parent = root, Attachment0 = a, Attachment1 = b, Color = rimColor, Transparency = rimAlpha,
                Width0 = 0.035, Width1 = 0.035, FaceCamera = true, Segments = 1,
                LightInfluence = 0, LightEmission = 0.3,
            })
        end
        return model
    end

    local function getChinaHatBrim()
        local character = safeGet(localPlayer, "Character")
        local humanoid = safeFindClass(character, "Humanoid")
        local hp = safeGet(humanoid, "Health")
        if finite(hp) and hp <= 0 then return end

        local head = safeFindChild(character, "Head")
        local position = toVec3(safeGet(head, "Position"))
        if not position then
            local player = (type(entity) == "table" and pcall1(entity.get_local_player)) or localPlayer
            if not player then return end
            if not finite(hp) and type(entity) == "table" and type(entity.is_alive) == "function" then
                local ok, isAlive = aliveCached(player)
                if ok and isAlive == false then return end
            end
            position = getHeadOrEyePos(player)
        end
        if not position then return end

        local camera = safeGet(workspace, "CurrentCamera")
        local cameraPosition = safeGet(safeGet(camera, "CFrame"), "Position")
        if cameraPosition and (cameraPosition - position).Magnitude < 2.25 then return end

        local headHeight = safeGet(safeGet(head, "Size"), "Y")
        return position + Vector3.new(0, (finite(headHeight) and headHeight / 2 or 0.5) + 0.04, 0)
    end

    local function renderChinaHat(cfg)
        local brim = cfg.chinaHat and getChinaHatBrim()
        if not brim then
            if chinaHatModel and chinaHatModel.Parent then chinaHatModel.Parent = nil end
            return
        end
        if not chinaHatModel then chinaHatModel = buildChinaHat() end

        local tint = cfg.chinaHatColor ~= "Original" and resolveChamsCol(cfg.chinaHatColor) or nil
        if tint ~= chinaHatTint then
            local fill = tint or chinaHatOriginalFill
            local rim = ColorSequence.new(tint and tint:Lerp(WHITE, 0.35) or chinaHatOriginalRim)
            for _, object in ipairs(chinaHatModel:GetDescendants()) do
                if object:IsA("WedgePart") then
                    object.Color = fill
                elseif object:IsA("Beam") then
                    object.Color = rim
                end
            end
            chinaHatTint = tint
        end

        if chinaHatModel.PrimaryPart.Position ~= brim then chinaHatModel:PivotTo(CFrame.new(brim)) end
        if not chinaHatModel.Parent then chinaHatModel.Parent = workspace end
    end

    Visuals.fps = 60

    -- Auto performance mode: on after 2 s below 40 FPS, off after 15 s above 57 FPS.
    local fpsWatch = { low = nil, high = nil }
    local function updateAutoPerf(t)
        if not Settings.misc.autoPerf then
            autoPerf, fpsWatch.low, fpsWatch.high = false, nil, nil
            return
        end
        if fpsAvg < 40 then
            fpsWatch.low, fpsWatch.high = fpsWatch.low or t, nil
        elseif fpsAvg > 57 then
            fpsWatch.low, fpsWatch.high = nil, fpsWatch.high or t
        else
            fpsWatch.low, fpsWatch.high = nil, nil
        end
        if not autoPerf and fpsWatch.low and t - fpsWatch.low > 2 then autoPerf = true end
        if autoPerf and fpsWatch.high and t - fpsWatch.high > 15 then autoPerf = false end
    end

    function Visuals.paint()
        if not alive then return end
        local cfg = Settings.visuals
        local t = nowTime()
        if t >= nextShotSweep then
            nextShotSweep = t + 1
            pruneShotEntries(activeShots, t)
        end
        local gft = (type(globals) == "table" and type(globals.frametime) == "function") and pcall1(globals.frametime) or nil
        local frameDt = (finite(gft) and gft > 0) and gft or (lastPaint and (t - lastPaint) or 0.016)
        lastPaint = t
        if frameDt > 0.0005 and frameDt < 0.5 then fpsAvg = fpsAvg * 0.9 + (1 / frameDt) * 0.1 end
        Visuals.fps = fpsAvg
        updateAutoPerf(t)
        local r3dBudget = perfOn() and 70 or 220
        r3dLeft = r3dBudget

        -- c0..c5 split the frame for the profiler in Misc (Clear / 3D / FX / Chams; HUD is timed by the caller).
        local c0 = os.clock()
        if type(render) == "table" and type(render.clear) == "function" then pcall(render.clear) end
        if Settings.misc.clear3d and render3d and type(render3d.clear) == "function" then pcall(render3d.clear) end
        local c1 = os.clock()
        safeRun("Viewmodel Chams", Visuals.syncViewmodelChams, cfg, t)
        safeRun("China Hat", renderChinaHat, cfg)
        local c2 = os.clock()
        local cosmeticsTime = 0

        if type(render3d) == "table" then
            if type(render3d.line) == "function" then
                for i = #traces, 1, -1 do
                    local tr = traces[i]
                    if t >= tr.untilAt then
                        table.remove(traces, i)
                    else
                        pcall(render3d.line, tr.p1, tr.p2, tr.col, 1.5, math.clamp(1 - (tr.untilAt - t), 0, 0.85), true)
                    end
                end
            end
            if type(render3d.ring) == "function" then
                for i = #rings, 1, -1 do
                    local rg = rings[i]
                    local age = t - rg.startAt
                    if age >= rg.dur then
                        table.remove(rings, i)
                    else
                        local frac = age / rg.dur
                        pcall(render3d.ring, rg.pos, 0.4 + frac * 2.2, 0.09, rg.col, frac * 0.85, true)
                    end
                end
            end
            if cfg.r3dTarget then
                local tgt = getRageTargetCached()
                local aimPt = type(tgt) == "table" and toVec3(tgt.aim_point) or nil
                if aimPt then
                    if type(render3d.wire_box) == "function" then
                        pcall(render3d.wire_box, CFrame.new(aimPt), Vector3.new(1.1, 1.1, 1.1), accentCol, 0.15, true)
                    end
                    if type(render3d.sphere) == "function" then
                        pcall(render3d.sphere, aimPt, 0.35, accentCol, 0.35, true)
                    end
                    local tp = type(tgt) == "table" and (tgt.player or resolvePlayer(tgt.slot)) or nil
                    if tp and type(render3d.ring) == "function" and type(entity) == "table" and type(entity.get_player_position) == "function" then
                        local okP, a, b, c = pcall(entity.get_player_position, tp)
                        local baseP = okP and toVec3(a, b, c) or nil
                        if baseP then
                            local pulse = 2.0 + math.sin(t * 5) * 0.35
                            pcall(render3d.ring, baseP - Vector3.new(0, 2.2, 0), pulse, 0.08, accentCol, 0.25, true)
                        end
                    end
                end
            end
            if cfg.r3dServerHead and type(aa) == "table" and type(aa.get_info) == "function" then
                local info = pcall1(aa.get_info)
                local srvH = type(info) == "table" and toVec3(info.server_head_pos) or nil
                local myEye = getEyePos()
                if srvH and srvH.Magnitude > 0.5 and (not myEye or (srvH - myEye).Magnitude < 35) then
                    local shCol = AntiAim.serverExposed and Color3.fromRGB(255, 85, 95) or Color3.fromRGB(95, 240, 165)
                    if type(render3d.sphere) == "function" then pcall(render3d.sphere, srvH, 0.48, shCol, 0.45, true) end
                    if type(render3d.ring) == "function" then pcall(render3d.ring, srvH - Vector3.new(0, 0.4, 0), 1.0, 0.06, shCol, 0.25, true) end
                end
                if type(info) == "table" and myEye and type(render3d.line) == "function" then
                    local base = myEye - Vector3.new(0, 2.2, 0)
                    if finite(info.real_yaw) then
                        local rRad = math.rad(info.real_yaw)
                        local rEnd = base + Vector3.new(-math.sin(rRad), 0, -math.cos(rRad)) * 3.4
                        pcall(render3d.line, base, rEnd, accentCol, 2, 0.15, true)
                    end
                    if finite(info.fake_yaw) then
                        local fRad = math.rad(info.fake_yaw)
                        local fEnd = base + Vector3.new(-math.sin(fRad), 0, -math.cos(fRad)) * 3.0
                        pcall(render3d.line, base, fEnd, Color3.fromRGB(95, 225, 255), 1.6, 0.35, true)
                    end
                end
            end
            if cfg.r3dPred and type(movement) == "table" and type(movement.predict_position) == "function"
                and type(entity) == "table" then
                local tcNow = curTick()
                local predEvery = perfOn() and 8 or 4
                local predMax = perfOn() and 2 or 5
                if predCache.tick < 0 or tcNow < predCache.tick or tcNow - predCache.tick >= predEvery or predCache.ticks ~= cfg.predTicks then
                    predCache.tick, predCache.ticks = tcNow, cfg.predTicks
                    table.clear(predCache.items)
                    local list = getEnemiesCached()
                    if list then
                        for i = 1, #list do
                            if #predCache.items >= predMax then break end
                            local e = list[i]
                            local okA, al = aliveCached(e)
                            if okA and al then
                                local okSp, sp = pcall(movement.get_speed, e)
                                if okSp and finite(sp) and sp > 6 then
                                    local okCur, ca, cb, cc = pcall(entity.get_player_position, e)
                                    local okFut, fa, fb, fc = pcall(movement.predict_position, e, cfg.predTicks)
                                    local curP = okCur and toVec3(ca, cb, cc) or nil
                                    local futP = okFut and toVec3(fa, fb, fc) or nil
                                    if curP and futP then predCache.items[#predCache.items + 1] = { curP, futP } end
                                end
                            end
                        end
                    end
                end
                local predCol = Color3.fromRGB(90, 225, 255)
                for _, it in ipairs(predCache.items) do
                    if type(render3d.line) == "function" then pcall(render3d.line, it[1], it[2], predCol, 1.5, 0.25, true) end
                    if type(render3d.sphere) == "function" then pcall(render3d.sphere, it[2], 0.45, predCol, 0.35, true) end
                end
            end
            -- Cosmetics last: they only get what is left of the 3D budget.
            local c3 = os.clock()
            renderKillFx(cfg, t)
            renderHitParticles(t, frameDt)
            renderTrail(cfg, t)
            renderBackWings(cfg, t)
            renderJetpack(cfg, t, frameDt)
            renderLocalParticles(cfg, t, frameDt)
            cosmeticsTime = os.clock() - c3
        end
        local c4 = os.clock()

        local defNow = (AntiAim.lastDef == true) or (AntiAim.lastAirFreeze == true)
        if defNow ~= lastDefState then
            lastDefState = defNow
            nextChamsSync = 0
        end
        if t >= nextChamsSync then
            nextChamsSync = t + (perfOn() and 0.5 or 0.2)
            syncChams(t)
        end
        local c5 = os.clock()
        Perf.clear = Perf.clear * 0.95 + (c1 - c0) * 50
        Perf.fx = Perf.fx * 0.95 + ((c2 - c1) + cosmeticsTime) * 50
        Perf.r3d = Perf.r3d * 0.95 + ((c4 - c2) - cosmeticsTime) * 50
        Perf.chams = Perf.chams * 0.95 + (c5 - c4) * 50
        Perf.draws3d = Perf.draws3d * 0.9 + (r3dBudget - math.max(r3dLeft, 0)) * 0.1
        Perf.budget3d = r3dBudget
        Visuals.hudAt = c5

        if type(render) ~= "table" or type(render.text) ~= "function" then return end
        local sw, sh = screenDims()
        if hud.flashAt and type(render.rect_filled) == "function" then
            local fa = t - hud.flashAt
            if fa < 0.3 then
                drawFaded(render.rect_filled, (1 - fa / 0.3) * 0.22, 0, 0, sw, sh, accentCol, 0, 1)
            else
                hud.flashAt = nil
            end
        end
        local cx, cy = math.floor(sw * 0.5), math.floor(sh * 0.5)
        local scoped = isScopedNow()

        if cfg.customScope and scoped and type(render.gradient) == "function" then
            local gap, len = 10, math.floor(math.min(sw, sh) * 0.22)
            local colIn, colOut = accentCol, Color3.fromRGB(14, 16, 22)
            pcall(render.gradient, cx - gap - len, cy - 1, len, 2, colOut, colIn, false, 0, 18)
            pcall(render.gradient, cx + gap, cy - 1, len, 2, colIn, colOut, false, 0, 18)
            pcall(render.gradient, cx - 1, cy - gap - len, 2, len, colOut, colIn, true, 0, 18)
            pcall(render.gradient, cx - 1, cy + gap, 2, len, colIn, colOut, true, 0, 18)
        end

        hud.wmAlpha = ease(hud.wmAlpha, cfg.watermark and 1 or 0, 9, frameDt)
        hud.wmY = ease(hud.wmY, cfg.watermark and 14 or -12, 11, frameDt)
        if hud.wmAlpha > 0.01 then
            if not hud.wmText or t >= (hud.wmNext or 0) then
                hud.wmNext = t + 0.25
                local ping = 0
                if Services.Stats then
                    local okP, pv = pcall(function() return Services.Stats.Network.ServerStatsItem["Data Ping"]:GetValue() end)
                    if okP and finite(pv) then ping = math.max(0, roundInt(pv)) end
                end
                if not hud.srvTxt or t >= (hud.srvNext or 0) then
                    hud.srvNext = t + 3
                    local srv = type(client) == "table" and pcall1(client.get_server_info) or nil
                    hud.srvTxt = type(srv) == "table" and string.format(" | %d tick%s", srv.tickrate or 64, srv.nospread and " [NS]" or "") or ""
                end
                local text = string.format("aura // %s // %d fps // %d ms%s", VERSION, roundInt(fpsAvg), ping, hud.srvTxt)
                if text ~= hud.wmText then
                    hud.wmText = text
                    local mw = nil
                    if type(render.measure_text) == "function" then
                        local okM, a = pcall(render.measure_text, text, 12, 2)
                        if okM then
                            if finite(a) then mw = a
                            elseif a ~= nil then
                                local mxV = safeGet(a, "X") or safeGet(a, "x")
                                if finite(mxV) then mw = mxV end
                            end
                        end
                    end
                    hud.wmMeasured = mw
                end
            end
            local wm, mw = hud.wmText, hud.wmMeasured
            local targetW = mw and math.max(190, math.floor(mw) + 22) or 260
            hud.wmW = hud.wmW and ease(hud.wmW, targetW, 12, frameDt) or targetW
            local w = math.floor(hud.wmW + 0.5)
            local x = sw - w - 14
            local y = math.floor(hud.wmY + 0.5)
            local A = hud.wmAlpha
            local barCol = lerpCol(accentCol, WHITE, (0.5 + 0.5 * math.sin(t * 2.4)) * 0.3)
            if type(render.rect_filled) == "function" then
                drawFaded(render.rect_filled, A, x, y, w, 24, Color3.fromRGB(16, 18, 26), 5, 10)
                drawFaded(render.rect_filled, A, x + 5, y + 4, 3, 16, barCol, 2, 11)
            end
            if type(render.rect) == "function" then
                drawFaded(render.rect, A, x, y, w, 24, Color3.fromRGB(50, 56, 74), 5, 1, 11)
            end
            drawFaded(render.text, A, x + 14, y + 6, wm, Color3.fromRGB(235, 240, 250), 12, true, false, 2, 12)
        end

        if cfg.hitmarker and t < hmUntil and type(render.line) == "function" then
            local rem = math.clamp((hmUntil - t) / 0.45, 0, 1)
            local inner, outer = 4 + math.floor((1 - rem) * 4), 10 + math.floor((1 - rem) * 5)
            pcall(render.line, cx - outer, cy - outer, cx - inner, cy - inner, hmCol, 2, 20)
            pcall(render.line, cx + outer, cy - outer, cx + inner, cy - inner, hmCol, 2, 20)
            pcall(render.line, cx - outer, cy + outer, cx - inner, cy + inner, hmCol, 2, 20)
            pcall(render.line, cx + outer, cy + outer, cx + inner, cy + inner, hmCol, 2, 20)
            if dmgFloat then
                local lift = math.floor((1 - rem) * 16)
                pcall(render.text, cx + 14, cy - 18 - lift, dmgFloat.text, dmgFloat.col, 13, true, false, 0, 21)
            end
        end

        do
            local show = cfg.arrows and not (cfg.customScope and scoped)
            local side = AntiAim.lastManual or (AntiAim.owned and AntiAim.lastRealSide) or nil
            hud.arrowsAlpha = ease(hud.arrowsAlpha, show and 1 or 0, 10, frameDt)
            hud.arrowFree = ease(hud.arrowFree, AntiAim.lastFreeSide and 1 or 0, 10, frameDt)
            for _, sd in ipairs({ "Left", "Right", "Back" }) do
                hud.arrows[sd] = ease(hud.arrows[sd], side == sd and 1 or 0, 14, frameDt)
            end
            if hud.arrowsAlpha > 0.01 then
                local A = hud.arrowsAlpha
                local actCol = lerpCol(accentCol, Color3.fromRGB(90, 220, 255), hud.arrowFree)
                local dimCol = Color3.fromRGB(105, 110, 125)
                local L, R, B = hud.arrows.Left, hud.arrows.Right, hud.arrows.Back
                drawFaded(render.text, A, math.floor(cx - 48 - 4 * L + 0.5), cy - 8, "<", lerpCol(dimCol, actCol, L), 16, true, true, 0, 15)
                drawFaded(render.text, A, math.floor(cx + 48 + 4 * R + 0.5), cy - 8, ">", lerpCol(dimCol, actCol, R), 16, true, true, 0, 15)
                drawFaded(render.text, A, cx, math.floor(cy + 34 + 3 * B + 0.5), "v", lerpCol(dimCol, accentCol, B), 14, true, true, 0, 15)
            end
        end

        hud.indAlpha = ease(hud.indAlpha, cfg.indicators and 1 or 0, 10, frameDt)
        if hud.indAlpha > 0.01 then
            local A = hud.indAlpha
            local targetY = cy + 52
            if type(tween) == "table" and type(tween.lerp) == "function" and indY > 0 then
                local okL, ny = pcall(tween.lerp, indY, targetY, 16, frameDt)
                indY = (okL and finite(ny)) and ny or targetY
            else
                indY = targetY
            end
            local y = math.floor(indY + (1 - A) * 8 + 0.5)
            local breathe = 0.5 + 0.5 * math.sin(t * 2.2)
            drawFaded(render.text, A, cx, y, "AURA", lerpCol(accentCol, WHITE, breathe * 0.3), 12, true, true, 0, 15)
            y = y + 14

            local stateName = Settings.aa.enabled and string.upper(AntiAim.stateName) or nil
            if stateName ~= hud.stateCur then
                hud.statePrev, hud.stateCur, hud.stateT = hud.stateCur, stateName, 0
            end
            hud.stateT = math.min(1, hud.stateT + frameDt * 6)
            local k = 1 - (1 - hud.stateT) ^ 3
            hud.stateLine = ease(hud.stateLine, hud.stateCur and 1 or 0, 12, frameDt)
            local stateCol = Color3.fromRGB(220, 226, 238)
            if hud.statePrev and k < 1 then
                drawFaded(render.text, A * (1 - k), cx, math.floor(y - 5 * k + 0.5), hud.statePrev, stateCol, 11, true, true, 2, 15)
            end
            if hud.stateCur then
                drawFaded(render.text, A * k, cx, math.floor(y + 5 * (1 - k) + 0.5), hud.stateCur, stateCol, 11, true, true, 2, 15)
            end
            y = y + math.floor(13 * hud.stateLine + 0.5)

            local active = hud.activeTags
            table.clear(active)
            if AntiAim.lastAirFreeze then active.AF = "AF" end
            if AntiAim.lastDef then active.DEF = "DEF" end
            if AiPeek.state ~= "idle" then
                local pb = AiPeek.best
                if AiPeek.state ~= "scan" then
                    active.PEEK = "PEEK>"
                else
                    active.PEEK = pb and ("PEEK:" .. tostring(roundInt(pb.dmg))) or "PEEK"
                end
            end
            if RageCtrl.state.dmg then active.DMG = "DMG:" .. tostring(RageCtrl.state.dmg) end
            local wb = RageCtrl.state.wbInfo
            if wb then active.WB = "WB:" .. tostring(wb.dmg) .. (wb.lethal and "!" or "") end
            if RageCtrl.state.baim then active.BAIM = "BAIM" end
            if RageCtrl.state.safe then active.SAFE = "SAFE" end
            if RageCtrl.state.hc then active.HC = "HC:" .. tostring(RageCtrl.state.hc) end
            if RageCtrl.state.dtPct > 0 then
                active.DT = RageCtrl.state.dtPct >= 99 and "DT" or ("DT:" .. tostring(RageCtrl.state.dtPct) .. "%")
            end
            if RageCtrl.state.choke > 0 then active.CHK = "CHK:" .. tostring(RageCtrl.state.choke) end
            if Settings.aa.antiBrute and AntiAim.abStage > 0 and not AntiAim.aiArm and not AntiAim.antiResOn then active.AB = "AB:" .. tostring(AntiAim.abStage) end
            if Settings.aa.enabled and AntiAim.aiArm then active.AI = "AI:" .. AntiAim.aiArm end
            if Settings.aa.enabled and AntiAim.antiResOn then active.AR = "AR" end
            if AntiAim.lastFreeSide then active.FS = "FS:" .. (AntiAim.lastFreeSide == "Left" and "L" or "R") end

            local targetMeta = AntiAim.lastAirFreeze and Color3.fromRGB(85, 225, 255)
                or (AntiAim.lastDef and Color3.fromRGB(255, 195, 70) or Color3.fromRGB(175, 182, 200))
            hud.metaCol = hud.metaCol and lerpCol(hud.metaCol, targetMeta, 1 - math.exp(-12 * math.clamp(frameDt, 0, 0.1))) or targetMeta

            local items, total, gap = hud.items, 0, 6
            table.clear(items)
            local sepW = textWidth("·", 10, 2)
            for _, key in ipairs(TAG_ORDER) do
                local txt = active[key]
                local st = hud.tags[key]
                if txt and not st then
                    st = { a = 0, text = txt, x = nil, w = 0 }
                    hud.tags[key] = st
                end
                if st then
                    if txt then st.text = txt end
                    st.a = ease(st.a, txt and 1 or 0, 14, frameDt)
                    if not txt and st.a < 0.02 then
                        hud.tags[key] = nil
                    else
                        st.w = textWidth(st.text, 10, 2)
                        items[#items + 1] = st
                        total = total + (st.w + gap * 2 + sepW) * st.a
                    end
                end
            end
            if #items > 0 and perfOn() then
                -- One text call instead of one per tag and separator.
                local parts = {}
                for i, st in ipairs(items) do parts[i] = st.text end
                drawFaded(render.text, A, cx, y, table.concat(parts, " · "), hud.metaCol, 10, true, true, 2, 15)
            elseif #items > 0 then
                total = total - (gap * 2 + sepW) * items[#items].a
                local cursor = cx - total / 2
                for i, st in ipairs(items) do
                    local center = cursor + st.w * st.a / 2
                    st.x = st.x and ease(st.x, center, 16, frameDt) or center
                    drawFaded(render.text, A * st.a, math.floor(st.x + 0.5), math.floor(y + (1 - st.a) * 4 + 0.5),
                        st.text, hud.metaCol, 10, true, true, 2, 15)
                    cursor = cursor + st.w * st.a
                    if i < #items then
                        local sepA = math.min(st.a, items[i + 1].a)
                        local sx = cursor + (gap + sepW / 2) * sepA
                        drawFaded(render.text, A * sepA, math.floor(sx + 0.5), y, "·", hud.metaCol, 10, true, true, 2, 15)
                        cursor = cursor + (gap * 2 + sepW) * st.a
                    end
                end
            end
        end

        -- Mini keybind list: binds that are switched on right now, with their value.
        do
            local list = hud.kbList
            table.clear(list)
            if cfg.keybinds then
                local rg, keys = Settings.rage, RageCtrl.keys
                if rg.enabled and keys.dmg then
                    list[#list + 1] = "Min damage"
                    list[#list + 1] = tostring(rg.minDmgVal) .. (rg.minDmgMode == "Hold" and " [hold]" or " [on]")
                end
                if rg.enabled and keys.baim then
                    list[#list + 1] = "Force body aim"
                    list[#list + 1] = rg.forceBaimMode == "Hold" and "[hold]" or "[on]"
                end
                if rg.enabled and keys.safe then
                    list[#list + 1] = "Force safe point"
                    list[#list + 1] = rg.forceSafeMode == "Hold" and "[hold]" or "[on]"
                end
                if Settings.aa.enabled and AntiAim.lastManual then
                    list[#list + 1] = "Manual AA"
                    list[#list + 1] = tostring(AntiAim.lastManual)
                end
                if Settings.aa.enabled and AntiAim.lastDef then
                    list[#list + 1] = "Defensive"
                    list[#list + 1] = "[active]"
                end
                if Settings.aa.enabled and AntiAim.lastAirFreeze then
                    list[#list + 1] = "Air freeze"
                    list[#list + 1] = "[hold]"
                end
                if Noclip.active then
                    list[#list + 1] = "Noclip"
                    list[#list + 1] = Settings.misc.noclipMode == "Hold" and "[hold]" or "[on]"
                end
                if rg.enabled and AiPeek.state ~= "idle" then
                    list[#list + 1] = "AI peek"
                    list[#list + 1] = tostring(AiPeek.state)
                end
            end
            local n = #list / 2
            hud.kbAlpha = ease(hud.kbAlpha, n > 0 and 1 or 0, 12, frameDt)
            if n > 0 then hud.kbH = ease(hud.kbH, 24 + n * 16, 16, frameDt) end
            if hud.kbAlpha > 0.01 and type(render.rect_filled) == "function" then
                local A = hud.kbAlpha
                local w, x, y = 190, 14, math.floor(sh * 0.42)
                local h = math.floor(hud.kbH + 0.5)
                drawFaded(render.rect_filled, A, x, y, w, h, Color3.fromRGB(16, 18, 26), 5, 10)
                drawFaded(render.rect_filled, A, x + 6, y, w - 12, 2, accentCol, 1, 11)
                if type(render.rect) == "function" then
                    drawFaded(render.rect, A, x, y, w, h, Color3.fromRGB(50, 56, 74), 5, 1, 11)
                end
                drawFaded(render.text, A, x + math.floor(w / 2), y + 5, "keybinds", Color3.fromRGB(235, 240, 250), 12, true, true, 2, 12)
                for i = 1, n do
                    local ry = y + 22 + (i - 1) * 16
                    if ry + 12 <= y + h then
                        local val = list[i * 2]
                        drawFaded(render.text, A, x + 9, ry, list[i * 2 - 1], Color3.fromRGB(205, 212, 226), 11, true, false, 2, 12)
                        drawFaded(render.text, A, x + w - 9 - math.floor(textWidth(val, 11, 2) + 0.5), ry, val, accentCol, 11, true, false, 2, 12)
                    end
                end
            end
        end

        if cfg.peekBanner and type(render.indicator) == "function" then
            if AntiAim.serverExposed then
                pcall(render.indicator, 255, 95, 95, 255, "HEAD EXPOSED")
            else
                pcall(render.indicator, 100, 235, 145, 255, "HEAD SAFE")
            end
        end

        if cfg.logs then
            for i = #logs, 1, -1 do
                if t >= logs[i].untilAt then table.remove(logs, i)
                else pcall(render.text, 14, 14 + (i - 1) * 16, logs[i].text, logs[i].col, 12, true, false, 2, 12) end
            end
        end
    end

    function Visuals.stop()
        Visuals.clearViewmodelChams()
        table.clear(activeShots)
        if chinaHatModel then
            chinaHatModel:Destroy()
            chinaHatModel, chinaHatTint = nil, nil
        end
        traces, rings, hitFlash, logs = {}, {}, {}, {}
        localPartPool, hitParticles = {}, {}
        hadEnemiesChams, hadLocalChams, lastDefState = false, false, false
        chamsGlobalSig, chamsEnabledSent = nil, false
        if type(chams) == "table" and type(chams.clear_overrides) == "function" then
            pcall(chams.set_enabled, false)
            pcall(chams.clear_overrides)
        end
        if type(render3d) == "table" and type(render3d.clear) == "function" then pcall(render3d.clear) end
        if type(render) == "table" and type(render.clear) == "function" then pcall(render.clear) end
    end
end

do
    local lastCtSig = nil
    local VERIFIED_SOUND_IDS = {
        skeet = "rbxassetid://5633695679",
        gamesense = "rbxassetid://4817809188",
        neverlose = "rbxassetid://6534948092",
        bell = "rbxassetid://6534947240",
        rust = "rbxassetid://1255040462",
        fatality = "rbxassetid://6534947869",
    }
    local resolvedOverrides = {}
    local soundPool, poolIdx = {}, 0
    AudioChat.workingPresets = cloneTbl(SOUND_PRESETS)
    AudioChat.onPresetsProbed = nil

    local function toAssetUri(s)
        if type(s) ~= "string" then return nil end
        s = trimStr(s)
        if s == "" then return nil end
        if s:match("^%d+$") then return "rbxassetid://" .. s end
        return s
    end

    local function resolveNativePreset(name)
        if type(sounds) == "table" then
            if type(sounds.resolve_id) == "function" then
                local okR, id = pcall(sounds.resolve_id, name)
                if okR and type(id) == "string" and id ~= "" then return toAssetUri(id) end
            end
            if type(sounds.presets) == "table" and type(sounds.presets[name]) == "string" then
                return toAssetUri(sounds.presets[name])
            end
        end
        return nil
    end

    local function resolveSoundAsset(idOrName, useCustom)
        local cfg = Settings.misc
        if useCustom and cfg.hitPreset == "Custom" then
            local custom = toAssetUri(cfg.hitCustomId)
            if custom then return custom end
            return VERIFIED_SOUND_IDS.skeet
        end
        local key = tostring(idOrName or "skeet")
        if resolvedOverrides[key] then return resolvedOverrides[key] end
        return resolveNativePreset(key) or VERIFIED_SOUND_IDS[key] or toAssetUri(key) or VERIFIED_SOUND_IDS.skeet
    end

    local function getPoolSound()
        local parent = Services.SoundService or getGuiParent()
        if not parent then return nil end
        if #soundPool == 0 then
            for i = 1, 6 do
                local okS, snd = pcall(newInst, "Sound", {
                    Name = "AuraHitSnd_" .. tostring(i),
                    Looped = false, PlayOnRemove = false,
                    Volume = 1.0, PlaybackSpeed = 1.0, Parent = parent,
                })
                if okS and snd then soundPool[#soundPool + 1] = snd end
            end
        end
        if #soundPool == 0 then return nil end
        poolIdx = poolIdx % #soundPool + 1
        local s = soundPool[poolIdx]
        if s and not safeGet(s, "Parent") then safeSet(s, "Parent", parent) end
        return s
    end

    local function checkAssetLoads(uri)
        if type(uri) ~= "string" or uri == "" then return false end
        local cp = Services.ContentProvider
        local parent = Services.SoundService or getGuiParent()
        if not cp or not parent then return true end
        local okS, snd = pcall(newInst, "Sound", {
            Name = "AuraProbeSnd", SoundId = uri, Volume = 0, Looped = false, Parent = parent,
        })
        if not okS or not snd then return true end
        local okLoad = true
        pcall(function()
            cp:PreloadAsync({ snd }, function(_, status)
                if Enum and Enum.AssetFetchStatus and status ~= Enum.AssetFetchStatus.Success then
                    okLoad = false
                end
            end)
        end)
        local len = safeGet(snd, "TimeLength")
        if okLoad and finite(len) and len <= 0 then
            local isLoaded = safeGet(snd, "IsLoaded")
            if isLoaded == false then okLoad = false end
        end
        pcall(snd.Destroy, snd)
        return okLoad
    end

    function AudioChat.probePresets()
        if not Services.ContentProvider or type(task) ~= "table" or type(task.spawn) ~= "function" then return end
        task.spawn(function()
            local okList = {}
            for i = 1, #SOUND_PRESETS do
                if not alive then return end
                local name = SOUND_PRESETS[i]
                local nat = resolveNativePreset(name)
                local fb = VERIFIED_SOUND_IDS[name]
                if nat and checkAssetLoads(nat) then
                    resolvedOverrides[name] = nat
                    okList[#okList + 1] = name
                elseif fb and checkAssetLoads(fb) then
                    resolvedOverrides[name] = fb
                    okList[#okList + 1] = name
                elseif (not nat) and fb then
                    resolvedOverrides[name] = fb
                    okList[#okList + 1] = name
                end
            end
            if not alive or #okList == 0 then return end
            AudioChat.workingPresets = okList
            if Settings.misc.hitPreset ~= "Custom" and not table.find(okList, Settings.misc.hitPreset) then
                Settings.misc.hitPreset = okList[1]
            end
            if not table.find(okList, Settings.misc.killPreset) then
                Settings.misc.killPreset = okList[1]
            end
            AudioChat.applySounds()
            if type(AudioChat.onPresetsProbed) == "function" then pcall(AudioChat.onPresetsProbed) end
        end)
    end

    function AudioChat.testHitsound()
        local cfg = Settings.misc
        local uri = resolveSoundAsset(cfg.hitPreset, true)
        local vol = cfg.hitVol / 100
        local pitch = cfg.hitPitch / 100
        local s = getPoolSound()
        if s and uri then
            safeSet(s, "SoundId", uri)
            safeSet(s, "TimePosition", 0)
            safeSet(s, "Volume", vol)
            safeSet(s, "PlaybackSpeed", pitch)
            if Services.ContentProvider and safeGet(s, "IsLoaded") == false and type(task) == "table" and type(task.spawn) == "function" then
                task.spawn(function()
                    pcall(Services.ContentProvider.PreloadAsync, Services.ContentProvider, { s })
                    if alive then safeSet(s, "TimePosition", 0); safeCall(s, "Play") end
                end)
            else
                safeCall(s, "Play")
            end
            return
        end
        if type(sounds) == "table" and type(sounds.play) == "function" then
            pcall(sounds.play, uri or cfg.hitPreset, vol, pitch)
        end
    end

    function AudioChat.applySounds()
        if type(sounds) ~= "table" then return end
        local cfg = Settings.misc
        if cfg.overrideHitSnd and type(sounds.override_hitsound) == "function" then
            local id = resolveSoundAsset(cfg.hitPreset, true)
            pcall(sounds.override_hitsound, id, cfg.hitVol / 100, cfg.hitPitch / 100)
        elseif type(sounds.reset_hitsound) == "function" then
            pcall(sounds.reset_hitsound)
        end
        if cfg.overrideKillSnd and type(sounds.override_killsound) == "function" then
            local kid = resolveSoundAsset(cfg.killPreset, false)
            pcall(sounds.override_killsound, kid, cfg.killVol / 100, 1.0)
        elseif type(sounds.reset_killsound) == "function" then
            pcall(sounds.reset_killsound)
        end
    end

    local GLITCH_CHARS = { "1", "|", "@", "#", "!", "_", "/", "4", "3", "$" }
    local SCRAMBLE_CHARS = "abcdefghijklmnopqrstuvwxyz0123456789#$%&@"

    local function titleCase(str) return (str:gsub("^%l", string.upper)) end

    local CT_FRAMES = {
        flash = function(tag)
            return { string.upper(tag), string.lower(tag), titleCase(string.lower(tag)), string.lower(tag), string.upper(tag), "" }
        end,
        glitch = function(tag)
            local out = {}
            for i = 1, 8 do
                if i % 2 == 1 or #tag < 2 then
                    out[#out + 1] = tag
                else
                    local pos = math.random(1, #tag)
                    out[#out + 1] = tag:sub(1, pos - 1) .. GLITCH_CHARS[math.random(1, #GLITCH_CHARS)] .. tag:sub(pos + 1)
                end
            end
            return out
        end,
        pulse = function(tag)
            local out = {}
            for i = 1, #tag do out[#out + 1] = tag:sub(1, i) end
            for i = 2, #tag do out[#out + 1] = tag:sub(i) end
            out[#out + 1] = ""
            return out
        end,
        wave = function(tag)
            local low, out = string.lower(tag), {}
            for i = 1, #low do
                out[#out + 1] = low:sub(1, i - 1) .. string.upper(low:sub(i, i)) .. low:sub(i + 1)
            end
            return out
        end,
        scramble = function(tag)
            local out = {}
            for revealed = 0, #tag do
                local f = tag:sub(1, revealed)
                for _ = revealed + 1, #tag do
                    local k = math.random(1, #SCRAMBLE_CHARS)
                    f = f .. SCRAMBLE_CHARS:sub(k, k)
                end
                out[#out + 1] = f
            end
            for _ = 1, 4 do out[#out + 1] = tag end
            return out
        end,
        reverse = function(tag)
            local out = {}
            for i = #tag, 1, -1 do out[#out + 1] = tag:sub(i) end
            for i = 2, #tag do out[#out + 1] = tag:sub(i) end
            out[#out + 1] = ""
            return out
        end,
        blink = function(tag)
            return { tag, tag, "", tag, tag, "" }
        end,
        bounce = function(tag)
            local width = math.min(32, #tag + 6)
            local span = width - #tag
            local out = {}
            for i = 0, span do out[#out + 1] = string.rep(" ", i) .. tag end
            for i = span - 1, 1, -1 do out[#out + 1] = string.rep(" ", i) .. tag end
            return out
        end,
    }

    function AudioChat.applyClantag()
        if type(clantag) ~= "table" then return end
        local cfg = Settings.misc
        if not cfg.clantag then
            if lastCtSig ~= nil and type(clantag.reset) == "function" then pcall(clantag.reset) end
            lastCtSig = nil
            return
        end
        local tagText = cfg.clantagPreset == "Custom" and (trimStr(cfg.clantagCustom) ~= "" and trimStr(cfg.clantagCustom) or "aura.lua") or cfg.clantagPreset
        local speed = math.clamp(cfg.clantagSpeed / 1000, 0.08, 2.0)
        local sig = tagText .. "|" .. cfg.clantagAnim .. "|" .. tostring(speed)
        if sig == lastCtSig then return end
        lastCtSig = sig
        local gen = CT_FRAMES[cfg.clantagAnim]
        if gen and type(clantag.set_frames) == "function" then
            local tag = tagText:sub(1, 32)
            local frames = gen(tag)
            for i = 1, #frames do frames[i] = frames[i]:sub(1, 32) end
            pcall(clantag.set_frames, frames, speed)
        elseif type(clantag.set) == "function" then
            local anim = gen and "marquee" or cfg.clantagAnim
            pcall(clantag.set, tagText, anim, speed)
        end
    end

    function AudioChat.onHit(ev)
        local cfg = Settings.misc
        if cfg.spatialHitSnd and type(sounds) == "table" and type(sounds.play_spatial) == "function" then
            local pos = ev.point or getHeadOrEyePos(ev.player or resolvePlayer(ev.target))
            if pos then pcall(sounds.play_spatial, "sparkle", pos, 0.85, 1.15) end
        end
    end

    function AudioChat.onDeath(ev)
        local cfg = Settings.misc
        if not cfg.killSay or type(chat) ~= "table" or type(chat.say) ~= "function" then return end
        local myName = (type(client) == "table" and pcall1(client.get_local_player_name)) or (localPlayer and safeGet(localPlayer, "Name"))
        if ev.attacker and myName and tostring(ev.attacker) == tostring(myName) then
            pcall(chat.say, KILL_SAY_LINES[math.random(1, #KILL_SAY_LINES)])
        end
    end

    local nextChatReplyAt = 0
    local CHAT_REPLY_COOLDOWN = 10

    function AudioChat.onChat(sender, text)
        local cfg = Settings.misc
        if not cfg.chatCmds or type(chat) ~= "table" or type(chat.say) ~= "function" then return end
        if text == "!aura" or text == "!stats" or text == "!bench" then
            local myName = (type(client) == "table" and pcall1(client.get_local_player_name)) or (localPlayer and safeGet(localPlayer, "Name"))
            local fromSelf = myName and sender ~= nil and (sender == localPlayer or tostring(safeGet(sender, "Name") or sender) == tostring(myName))
            local now = nowTime()
            if not fromSelf and now < nextChatReplyAt then return end
            nextChatReplyAt = now + CHAT_REPLY_COOLDOWN
            if text == "!bench" then
                pcall(chat.say, Resolver.benchChat())
            else
                pcall(chat.say, string.format("[Aura] H:%d M:%d", Resolver.stats.hits, Resolver.stats.misses))
            end
        end
    end

    function AudioChat.stop()
        if type(sounds) == "table" then
            if type(sounds.reset_hitsound) == "function" then pcall(sounds.reset_hitsound) end
            if type(sounds.reset_killsound) == "function" then pcall(sounds.reset_killsound) end
        end
        for i = #soundPool, 1, -1 do
            pcall(soundPool[i].Destroy, soundPool[i])
            soundPool[i] = nil
        end
        if type(clantag) == "table" and type(clantag.reset) == "function" then pcall(clantag.reset) end
        lastCtSig = nil
    end
end

--[[
    Fatality-Dark Interface, adapted for Aura
    Author: 4lpaca
    License: MIT
    Github: https://github.com/4lpaca-pin/Fatality
]]
local function createFatalityUI(parent, accent, toggleKey, wrapLabel, displayOption)
    local inputService = Services.UserInputService
    local tweenService = Services.TweenService
    local textService = game:GetService("TextService")
    local black = Color3.fromRGB(16, 16, 16)
    local dark = Color3.fromRGB(19, 19, 19)
    local panel = Color3.fromRGB(24, 24, 24)
    local border = Color3.fromRGB(29, 29, 29)
    local white = Color3.fromRGB(255, 255, 255)
    local font = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.SemiBold)
    local light, dim = 0.15, 0.5
    local accentObjects, serviceConnections, searchEntries = {}, {}, {}
    local dropdownRefreshers = {}

    local function create(class, owner, props)
        props.Parent = owner
        props.BorderSizePixel = 0
        if class == "TextButton" or class == "ImageButton" or class == "TextBox" then
            props.Active = true
            props.Interactable = true
        end
        return newInst(class, props)
    end

    local function tw(object, duration, props, style, direction)
        if not tweenService or not object then return end
        pcall(function()
            tweenService:Create(object, TweenInfo.new(duration, style or Enum.EasingStyle.Quint,
                direction or Enum.EasingDirection.Out), props):Play()
        end)
    end
    local hoverCol = Color3.fromRGB(30, 30, 30)
    local function hoverable(object, baseColor)
        object.MouseEnter:Connect(function() tw(object, 0.12, { BackgroundColor3 = hoverCol }) end)
        object.MouseLeave:Connect(function() tw(object, 0.18, { BackgroundColor3 = baseColor }) end)
    end

    local function corner(owner, radius)
        newInst("UICorner", { Parent = owner, CornerRadius = UDim.new(0, radius) })
    end

    local function stroke(owner)
        newInst("UIStroke", { Parent = owner, Color = border, ApplyStrokeMode = Enum.ApplyStrokeMode.Border })
    end

    local function padding(owner, x, y)
        newInst("UIPadding", {
            Parent = owner, PaddingLeft = UDim.new(0, x), PaddingRight = UDim.new(0, x),
            PaddingTop = UDim.new(0, y), PaddingBottom = UDim.new(0, y),
        })
    end

    local function list(owner, gap, horizontal)
        newInst("UIListLayout", {
            Parent = owner, Padding = UDim.new(0, gap), SortOrder = Enum.SortOrder.LayoutOrder,
            FillDirection = horizontal and Enum.FillDirection.Horizontal or Enum.FillDirection.Vertical,
            VerticalAlignment = horizontal and Enum.VerticalAlignment.Center or Enum.VerticalAlignment.Top,
        })
    end

    local function ordered(owner, props)
        props.LayoutOrder = #owner:GetChildren()
        return props
    end

    local function caption(class, owner, value, props)
        if not props.Font then props.FontFace = font end
        props.Text = value
        props.TextColor3 = props.TextColor3 or white
        props.TextSize = props.TextSize or 13
        props.TextXAlignment = props.TextXAlignment or Enum.TextXAlignment.Left
        props.TextTruncate = Enum.TextTruncate.AtEnd
        if props.BackgroundColor3 == nil then props.BackgroundTransparency = 1 end
        return create(class, owner, props)
    end

    local function tint(object, property)
        accentObjects[object] = property
        object[property] = accent
    end

    local gui = newInst("ScreenGui", {
        Name = "AuraFatality", Parent = parent, ResetOnSpawn = false, IgnoreGuiInset = true,
        DisplayOrder = 2147483647, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    })
    local surface = create("Frame", gui, { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 })
    local window = create("Frame", surface, {
        AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromScale(0.96, 0.94), BackgroundColor3 = dark, Active = true,
    })
    newInst("UISizeConstraint", { Parent = window, MaxSize = Vector2.new(750, 500) })
    local windowScale = newInst("UIScale", { Parent = window, Scale = 1 })
    corner(window, 5)
    stroke(window)

    create("ImageLabel", window, {
        AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.new(1, 47, 1, 47), BackgroundTransparency = 1,
        Image = "rbxassetid://6014261993", ImageTransparency = 0.75, ImageColor3 = black,
        ScaleType = Enum.ScaleType.Slice, SliceCenter = Rect.new(49, 49, 450, 450), ZIndex = 0,
    })
    local header = create("Frame", window, { Size = UDim2.new(1, 0, 0, 40), BackgroundColor3 = Color3.fromRGB(21, 21, 21) })
    corner(header, 5)
    create("Frame", header, { Position = UDim2.new(0, 0, 1, -1), Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = border })
    local heading = caption("TextLabel", header, "AURA", {
        Position = UDim2.fromOffset(10, 0), Size = UDim2.new(0, 75, 1, 0), TextSize = 21, Active = true,
        TextStrokeTransparency = 0.64,
    })
    tint(heading, "TextStrokeColor3")
    local nav = create("ScrollingFrame", header, {
        Position = UDim2.fromOffset(92, 0), Size = UDim2.new(1, -132, 1, 0), BackgroundTransparency = 1,
        CanvasSize = UDim2.fromOffset(0, 0), AutomaticCanvasSize = Enum.AutomaticSize.X,
        Active = true, ScrollingDirection = Enum.ScrollingDirection.X, ScrollBarThickness = 2,
        ScrollBarImageColor3 = Color3.fromRGB(75, 75, 75),
    })
    list(nav, 4, true)
    local avatar = create("ImageLabel", header, {
        AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0),
        Size = UDim2.fromOffset(24, 24), BackgroundColor3 = black,
        Image = "rbxthumb://type=AvatarHeadShot&id=" .. tostring(USER_ID) .. "&w=150&h=150",
    })
    corner(avatar, 12)

    local pages = create("Frame", window, {
        Position = UDim2.fromOffset(7, 49), Size = UDim2.new(1, -14, 1, -81), BackgroundTransparency = 1,
    })
    local footer = create("Frame", window, {
        Position = UDim2.new(0, 0, 1, -25), Size = UDim2.new(1, 0, 0, 25), BackgroundColor3 = Color3.fromRGB(21, 21, 21),
    })
    corner(footer, 5)
    create("Frame", footer, { Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = border })
    local searchButton = create("ImageButton", footer, {
        Position = UDim2.fromOffset(10, 5), Size = UDim2.fromOffset(16, 16), BackgroundTransparency = 1,
        Image = "rbxassetid://10734943674", ImageTransparency = dim,
        Modal = true,
    })
    local status = caption("TextLabel", footer, BUILD_TAG, {
        Position = UDim2.fromOffset(36, 0), Size = UDim2.new(1, -47, 1, 0), TextTransparency = dim,
    })

    local function scroller(owner, props)
        props.Active = true
        props.BackgroundTransparency = 1
        props.CanvasSize = UDim2.fromOffset(0, 0)
        props.AutomaticCanvasSize = Enum.AutomaticSize.Y
        props.ScrollingDirection = Enum.ScrollingDirection.Y
        props.ScrollBarThickness = 3
        props.ScrollBarImageColor3 = Color3.fromRGB(75, 75, 75)
        return create("ScrollingFrame", owner, props)
    end

    local popup, popupAnchor, binding, slider, drag, selectedTab
    local ui = { open = true }

    local function closePopup()
        if not popup then return end
        local closing = popup
        popup, popupAnchor = nil, nil
        closing:Destroy()
    end

    local function openPopup(anchor, width, height, preferAbove)
        closePopup()
        local viewport, point, size = surface.AbsoluteSize, anchor.AbsolutePosition - surface.AbsolutePosition, anchor.AbsoluteSize
        width, height = math.min(width, viewport.X - 8), math.min(height, viewport.Y - 8)
        local below = point.Y + size.Y + 5
        local above = point.Y - height - 5
        local y = (preferAbove or below + height > viewport.Y) and above or below
        popup = create("Frame", surface, {
            Position = UDim2.fromOffset(math.clamp(point.X, 4, viewport.X - width - 4), math.clamp(y, 4, viewport.Y - height - 4)),
            Size = UDim2.fromOffset(width, height), BackgroundColor3 = dark, ZIndex = 10, Active = true,
        })
        stroke(popup)
        corner(popup, 2)
        popupAnchor = anchor
        popup.ClipsDescendants = true
        local finalPos, finalSize = popup.Position, popup.Size
        local growUp = (preferAbove or below + height > viewport.Y)
        popup.Size = UDim2.fromOffset(width, 0)
        if growUp then popup.Position = finalPos + UDim2.fromOffset(0, height) end
        tw(popup, 0.16, { Size = finalSize, Position = finalPos })
        return popup
    end

    local function cancelBinding()
        if binding then
            binding.redraw()
            binding = nil
        end
    end

    local closeToken = nil
    function ui.setOpen(value)
        if ui.open == value then return end
        ui.open = value
        if value then
            closeToken = nil
            window.Visible = true
            windowScale.Scale = 0.94
            tw(windowScale, 0.24, { Scale = 1 }, Enum.EasingStyle.Back)
        else
            closePopup()
            cancelBinding()
            slider, drag = nil, nil
            local token = {}
            closeToken = token
            tw(windowScale, 0.12, { Scale = 0.94 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
            task.delay(0.12, function()
                if closeToken == token and not ui.open then window.Visible = false end
            end)
        end
        if ui.onOpenChanged then ui.onOpenChanged(value) end
    end

    local keyCodes = {}
    for _, key in ipairs(Enum.KeyCode:GetEnumItems()) do keyCodes[key.Name] = key end
    local function menuKey(value, fallback)
        return keyCodes[value] and value ~= "Unknown" and value or fallback
    end
    function ui.setToggleKey(value)
        toggleKey = menuKey(value, toggleKey)
        return toggleKey
    end
    toggleKey = menuKey(toggleKey, "RightShift")

    local mouseKeys = {
        [Enum.UserInputType.MouseButton1] = "MB1", [Enum.UserInputType.MouseButton2] = "MB2",
        [Enum.UserInputType.MouseButton3] = "MB3",
    }
    local function primary(inputObject)
        local kind = inputObject.UserInputType
        return kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch
    end
    local function moved(inputObject, pointer)
        return inputObject == pointer or (pointer.UserInputType == Enum.UserInputType.MouseButton1
            and inputObject.UserInputType == Enum.UserInputType.MouseMovement)
    end
    local function connect(signal, callback)
        serviceConnections[#serviceConnections + 1] = signal:Connect(callback)
    end
    connect(inputService.InputBegan, function(inputObject, processed)
        local code = inputObject.KeyCode
        if binding then
            local name = code ~= Enum.KeyCode.Unknown and code.Name or mouseKeys[inputObject.UserInputType]
            if name then
                local current = binding
                binding = nil
                current.set((name == "Backspace" or name == "Delete") and "None" or name)
                current.redraw()
                return
            end
        end
        if not processed and code.Name == toggleKey and not inputService:GetFocusedTextBox() then
            ui.setOpen(not ui.open)
        elseif popup and primary(inputObject) then
            local point, size, position = inputObject.Position, popup.AbsoluteSize, popup.AbsolutePosition
            if point.X < position.X or point.Y < position.Y or point.X >= position.X + size.X or point.Y >= position.Y + size.Y then
                closePopup()
            end
        end
    end)
    connect(inputService.InputChanged, function(inputObject)
        if slider and moved(inputObject, slider.pointer) then slider.update(inputObject.Position.X) end
        if drag and moved(inputObject, drag.pointer) then
            local delta = inputObject.Position - drag.start
            local viewport, half = surface.AbsoluteSize, window.AbsoluteSize / 2
            window.Position = UDim2.fromOffset(
                math.clamp(drag.center.X + delta.X, half.X, math.max(half.X, viewport.X - half.X)),
                math.clamp(drag.center.Y + delta.Y, half.Y, math.max(half.Y, viewport.Y - half.Y))
            )
        end
    end)
    connect(inputService.InputEnded, function(inputObject)
        if slider and inputObject == slider.pointer then slider = nil end
        if drag and inputObject == drag.pointer then
            drag = nil
            local viewport = surface.AbsoluteSize
            if ui.onMoved and viewport.X > 0 and viewport.Y > 0 then
                local center = window.AbsolutePosition - surface.AbsolutePosition + window.AbsoluteSize / 2
                pcall(ui.onMoved, center.X / viewport.X, center.Y / viewport.Y)
            end
        end
    end)

    function ui.setPosition(fx, fy)
        if not (finite(fx) and finite(fy)) or fx < 0 or fy < 0 then return end
        window.Position = UDim2.fromScale(math.clamp(fx, 0, 1), math.clamp(fy, 0, 1))
        task.delay(0.1, function()
            local viewport, half = surface.AbsoluteSize, window.AbsoluteSize / 2
            if viewport.X <= 0 or viewport.Y <= 0 then return end
            local center = window.AbsolutePosition - surface.AbsolutePosition + half
            window.Position = UDim2.fromOffset(
                math.clamp(center.X, half.X, math.max(half.X, viewport.X - half.X)),
                math.clamp(center.Y, half.Y, math.max(half.Y, viewport.Y - half.Y))
            )
        end)
    end
    heading.InputBegan:Connect(function(inputObject)
        if primary(inputObject) then
            closePopup()
            drag = {
                pointer = inputObject, start = inputObject.Position,
                center = window.AbsolutePosition - surface.AbsolutePosition + window.AbsoluteSize / 2,
            }
        end
    end)

    local function selectTab(tab)
        closePopup()
        cancelBinding()
        if selectedTab == tab then return end
        if selectedTab then
            selectedTab.page.Visible = false
            tw(selectedTab.button, 0.18, { BackgroundTransparency = 1 })
            tw(selectedTab.label, 0.18, { TextTransparency = dim })
            tw(selectedTab.icon, 0.18, { ImageTransparency = dim, ImageColor3 = white })
        end
        selectedTab = tab
        tab.page.Visible = true
        tab.page.Position = UDim2.fromOffset(0, 10)
        tw(tab.page, 0.22, { Position = UDim2.fromOffset(0, 0) })
        tw(tab.button, 0.18, { BackgroundTransparency = 0 })
        tw(tab.label, 0.18, { TextTransparency = light })
        tw(tab.icon, 0.18, { ImageTransparency = light, ImageColor3 = accent })
    end

    function ui.setAccent(color)
        accent = color
        closePopup()
        for object, property in pairs(accentObjects) do object[property] = color end
        if selectedTab then selectedTab.icon.ImageColor3 = color end
    end

    function ui.refreshDropdowns()
        for _, refresh in ipairs(dropdownRefreshers) do refresh() end
    end

    local function row(content, height)
        return create("Frame", content, ordered(content, {
            Size = UDim2.new(1, 0, 0, height or 17), BackgroundTransparency = 1,
        }))
    end

    local function control(parentRow, value, width, height)
        local button = caption("TextButton", parentRow, value, {
            AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.new(0, width, height, 0),
            BackgroundColor3 = black, TextXAlignment = Enum.TextXAlignment.Center, TextTransparency = dim,
        })
        corner(button, 2)
        hoverable(button, black)
        return button
    end

    local function addSection(tab, owner, title)
        local section = create("Frame", owner, ordered(owner, {
            Size = UDim2.new(1, -4, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = dark,
        }))
        corner(section, 2)
        list(section, 2)
        local sectionTitle = caption("TextLabel", section, title, { Size = UDim2.new(1, 0, 0, 17), TextSize = 15, LayoutOrder = 0 })
        padding(sectionTitle, 7, 0)
        local content = create("Frame", section, {
            Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = panel, LayoutOrder = 1,
        })
        stroke(content)
        corner(content, 2)
        padding(content, 9, 8)
        list(content, 5)

        local sec = {}
        function sec.setTitle(value) sectionTitle.Text = tostring(value or "") end

        local function handle(label, parentRow, widget, initial, normalize, render, callback)
            local h, current = {}, initial
            function h.get() return current end
            function h.set(value, silent)
                current = normalize(value)
                render(current)
                if callback and not silent then callback(current) end
            end
            function h.setLabel(value) widget.Text = tostring(value or "") end
            function h.setVisible(value)
                parentRow.Visible = value == true
                if not parentRow.Visible then
                    if popupAnchor and popupAnchor:IsDescendantOf(parentRow) then closePopup() end
                    if binding == h then cancelBinding() end
                end
            end
            render(current)
            searchEntries[#searchEntries + 1] = { label = widget, row = parentRow, section = sectionTitle, column = owner, tab = tab }
            return wrapLabel(h, label, "setLabel")
        end

        local function labelFor(parentRow, value, width)
            return caption("TextLabel", parentRow, value, {
                Size = UDim2.new(1, -width, 1, 0), TextTransparency = light,
            })
        end

        function sec.toggle(label, default, callback)
            local r = row(content)
            local value = control(r, "", 15, 0.9)
            local check = create("ImageLabel", value, {
                AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.72, 0.72),
                BackgroundTransparency = 1, Image = "rbxassetid://10709790644",
            })
            tint(check, "ImageColor3")
            local first, lastV = true, nil
            local h = handle(label, r, labelFor(r, label, 22), default == true, function(v) return v == true end, function(v)
                if first then
                    first, lastV = false, v
                    check.ImageTransparency = v and light or 1
                    return
                end
                if v == lastV then return end
                lastV = v
                if v then
                    check.Size = UDim2.fromScale(0.35, 0.35)
                    tw(check, 0.22, { Size = UDim2.fromScale(0.72, 0.72), ImageTransparency = light }, Enum.EasingStyle.Back)
                else
                    tw(check, 0.14, { Size = UDim2.fromScale(0.45, 0.45), ImageTransparency = 1 })
                end
            end, callback)
            value.Activated:Connect(function() h.set(not h.get()) end)
            return h
        end

        function sec.slider(label, minValue, maxValue, default, unit, callback)
            local r = row(content)
            local track = control(r, "", 85, 0.66)
            local fill = create("Frame", track, { BackgroundColor3 = accent })
            corner(fill, 2)
            tint(fill, "BackgroundColor3")
            local number = caption("TextLabel", track, "", { Size = UDim2.fromScale(1, 1), TextSize = 10, TextXAlignment = Enum.TextXAlignment.Center })
            local range = maxValue - minValue
            local function normalize(v) return math.clamp(roundInt(tonumber(v) or minValue), minValue, maxValue) end
            local first = true
            local h = handle(label, r, labelFor(r, label, 92), normalize(default), normalize, function(v)
                local size = UDim2.fromScale(range > 0 and (v - minValue) / range or 0, 1)
                if first then first = false; fill.Size = size else tw(fill, 0.1, { Size = size }) end
                number.Text = tostring(v) .. (unit or "")
            end, callback)
            local function update(x)
                local width = track.AbsoluteSize.X
                if width <= 0 then return end
                local value = normalize(minValue + range * (x - track.AbsolutePosition.X) / width)
                if value ~= h.get() then h.set(value) end
            end
            track.InputBegan:Connect(function(inputObject)
                if not primary(inputObject) then return end
                slider = { pointer = inputObject, update = update }
                update(inputObject.Position.X)
            end)
            return h
        end

        function sec.dropdown(label, options, default, callback, showRawOptions)
            local r = row(content)
            local button = control(r, "", 100, 0.95)
            local value = caption("TextLabel", button, "", {
                Position = UDim2.fromOffset(5, 0), Size = UDim2.new(1, -22, 1, 0), TextSize = 12, TextTransparency = light,
            })
            create("ImageLabel", button, {
                AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -4, 0.5, 0), Size = UDim2.fromOffset(11, 11),
                BackgroundTransparency = 1, Image = "rbxassetid://10709790948", ImageTransparency = dim,
            })
            local choices = table.clone(options or {})
            local function normalize(v)
                if table.find(choices, v) then return v end
                return choices[1]
            end
            local function optionText(v)
                if v == nil then return "—" end
                local name = tostring(v)
                return showRawOptions and name or displayOption(name)
            end
            local function renderOption(v) value.Text = optionText(v) end
            local h = handle(label, r, labelFor(r, label, 107), normalize(default), normalize, renderOption,
                callback and function(v) if v ~= nil then callback(v) end end)
            dropdownRefreshers[#dropdownRefreshers + 1] = function() renderOption(h.get()) end
            function h.isOpen() return popup ~= nil and popupAnchor == button end
            function h.setOptions(items, selection)
                if popupAnchor == button then closePopup() end
                choices = table.clone(items or {})
                if selection == nil then selection = h.get() end
                h.set(selection, true)
            end
            button.Activated:Connect(function()
                if #choices == 0 then return end
                local dropdown = openPopup(button, 175, math.min(#choices * 22 + 8, 200))
                local entries = scroller(dropdown, { Size = UDim2.fromScale(1, 1) })
                padding(entries, 5, 4)
                list(entries, 2)
                for _, choice in ipairs(choices) do
                    local entry = caption("TextButton", entries, optionText(choice), ordered(entries, {
                        Size = UDim2.new(1, -4, 0, 20), BackgroundColor3 = panel, TextTransparency = light,
                    }))
                    if choice == h.get() then entry.TextColor3 = accent end
                    padding(entry, 5, 0)
                    corner(entry, 2)
                    entry.Activated:Connect(function()
                        closePopup()
                        h.set(choice)
                    end)
                end
            end)
            return h
        end

        function sec.keybind(label, default, callback, keyboardOnly)
            local r = row(content)
            local button = control(r, "", 75, 0.85)
            local function normalize(v)
                return type(v) == "string" and v ~= "" and v or "None"
            end
            local h = handle(label, r, labelFor(r, label, 82), normalize(default), normalize, function(v)
                button.Text = v
            end, callback)
            function h.redraw() button.Text = h.get() end
            if keyboardOnly then
                local set = h.set
                function h.set(value, silent) set(menuKey(value, h.get()), silent) end
            end
            button.Activated:Connect(function()
                local wasBinding = binding == h
                cancelBinding()
                if wasBinding then return end
                binding = h
                button.Text = "..."
            end)
            return h
        end

        function sec.textbox(label, placeholder, default, callback)
            local r = row(content, 40)
            local name = labelFor(r, label, 0)
            name.Size = UDim2.new(1, 0, 0, 17)
            local box = caption("TextBox", r, "", {
                Position = UDim2.fromOffset(0, 19), Size = UDim2.new(1, 0, 0, 21),
                BackgroundColor3 = black, ClearTextOnFocus = false, PlaceholderText = placeholder or "",
            })
            padding(box, 5, 0)
            corner(box, 2)
            local function normalize(v) return tostring(v or "") end
            local h = handle(label, r, name, normalize(default), normalize, function(v)
                if box.Text ~= v then box.Text = v end
            end, callback)
            box:GetPropertyChangedSignal("Text"):Connect(function()
                if h.get() ~= box.Text then h.set(box.Text) end
            end)
            return h
        end

        function sec.button(label, callback)
            local r = row(content, 23)
            local button = caption("TextButton", r, label, {
                Size = UDim2.fromScale(1, 1), BackgroundColor3 = black, TextXAlignment = Enum.TextXAlignment.Center,
            })
            corner(button, 2)
            stroke(button)
            hoverable(button, black)
            button.Activated:Connect(function(...)
                button.BackgroundColor3 = Color3.fromRGB(42, 42, 42)
                tw(button, 0.25, { BackgroundColor3 = black })
                callback(...)
            end)
            return handle(label, r, button, nil, function(v) return v end, function() end)
        end

        function sec.label(value)
            local r = row(content)
            local label = labelFor(r, tostring(value or ""), 0)
            return { set = function(text)
                local v = tostring(text or "")
                if label.Text ~= v then label.Text = v end
            end }
        end

        return sec
    end

    function ui.addTab(title, iconId)
        local page = create("Frame", pages, { Size = UDim2.fromScale(1, 1), Visible = false, BackgroundTransparency = 1 })
        local button = caption("TextButton", nav, "", ordered(nav, {
            Size = UDim2.fromOffset(0, 31), BackgroundColor3 = Color3.fromRGB(30, 30, 30),
        }))
        corner(button, 2)
        padding(button, 7, 0)
        list(button, 5, true)
        local icon = create("ImageLabel", button, {
            Size = UDim2.fromOffset(13, 13), Image = "rbxassetid://" .. iconId, BackgroundTransparency = 1, LayoutOrder = 0,
        })
        local label = caption("TextLabel", button, title, { Font = Enum.Font.GothamBold, Size = UDim2.fromOffset(0, 24), LayoutOrder = 1 })
        local function setLabel(value)
            label.Text = tostring(value or "")
            local width = math.ceil(textService:GetTextSize(label.Text, label.TextSize, label.Font, Vector2.new(1000, 24)).X)
            label.Size = UDim2.fromOffset(width + 1, 24)
            button.Size = UDim2.fromOffset(width + 33, 31)
        end
        setLabel(title)
        local tab = { page = page, button = button, icon = icon, label = label, columns = {} }
        if not selectedTab then
            selectTab(tab)
        else
            button.BackgroundTransparency, label.TextTransparency, icon.ImageTransparency = 1, dim, dim
        end
        button.Activated:Connect(function() selectTab(tab) end)

        return {
            setLabel = setLabel,
            section = function(value, side)
                local key = side == "Right" and "Right" or "Left"
                if not tab.columns[key] then
                    local column = scroller(page, { Size = UDim2.fromScale(1, 1) })
                    tab.columns[key] = column
                    list(column, 5)
                    column:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
                        if popupAnchor and popupAnchor:IsDescendantOf(column) then closePopup() end
                    end)
                    if tab.columns.Left and tab.columns.Right then
                        tab.columns.Left.Size = UDim2.new(0.5, -3, 1, 0)
                        tab.columns.Right.Size = UDim2.new(0.5, -3, 1, 0)
                        tab.columns.Right.Position = UDim2.new(0.5, 3, 0, 0)
                    end
                end
                return addSection(tab, tab.columns[key], value)
            end,
        }
    end

    local function lowerSearchText(value)
        return string.lower((string.gsub(value, "[\208\209][\128-\191]", function(char)
            local code = utf8.codepoint(char)
            if code == 0x401 then return "ё" end
            if code >= 0x410 and code <= 0x42F then return utf8.char(code + 32) end
            return char
        end)))
    end

    searchButton.Activated:Connect(function()
        local search = openPopup(searchButton, 295, 295, true)
        local query = caption("TextBox", search, "", {
            Position = UDim2.fromOffset(5, 5), Size = UDim2.new(1, -10, 0, 24), BackgroundColor3 = black,
            PlaceholderText = displayOption("Search / Поиск"), ClearTextOnFocus = false,
        })
        corner(query, 2)
        padding(query, 5, 0)
        local results = scroller(search, { Position = UDim2.fromOffset(5, 34), Size = UDim2.new(1, -10, 1, -39) })
        list(results, 5)
        local function refresh()
            for _, child in ipairs(results:GetChildren()) do if child:IsA("TextButton") then child:Destroy() end end
            local filter = lowerSearchText(query.Text)
            for _, entry in ipairs(searchEntries) do
                local path = entry.tab.label.Text .. "  ›  " .. entry.section.Text
                if entry.row.Visible and string.find(lowerSearchText(entry.label.Text .. " " .. path), filter, 1, true) then
                    local result = caption("TextButton", results, entry.label.Text, ordered(results, {
                        Size = UDim2.new(1, -4, 0, 39), BackgroundColor3 = panel, TextTransparency = light,
                        TextYAlignment = Enum.TextYAlignment.Top,
                    }))
                    padding(result, 5, 4)
                    corner(result, 2)
                    caption("TextLabel", result, path, {
                        Position = UDim2.fromOffset(0, 16), Size = UDim2.new(1, 0, 0, 16), TextSize = 11, TextTransparency = dim,
                    })
                    result.Activated:Connect(function()
                        selectTab(entry.tab)
                        local column = entry.column
                        local y = column.CanvasPosition.Y + entry.row.AbsolutePosition.Y - column.AbsolutePosition.Y
                        column.CanvasPosition = Vector2.new(0, math.clamp(y - 8, 0, math.max(0, column.AbsoluteCanvasSize.Y - column.AbsoluteWindowSize.Y)))
                    end)
                end
            end
        end
        query:GetPropertyChangedSignal("Text"):Connect(refresh)
        refresh()
        query:CaptureFocus()
    end)

    local toasts = create("Frame", surface, {
        AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 10), Size = UDim2.fromOffset(260, 0),
        AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, ZIndex = 12,
    })
    list(toasts, 5)
    function ui.notify(message)
        local toast = caption("TextLabel", toasts, tostring(message), ordered(toasts, {
            Size = UDim2.new(1, 0, 0, 0), BackgroundColor3 = panel, TextColor3 = accent,
            BackgroundTransparency = 1, TextTransparency = 1, ClipsDescendants = true,
        }))
        corner(toast, 4)
        stroke(toast)
        padding(toast, 8, 0)
        tw(toast, 0.22, { Size = UDim2.new(1, 0, 0, 29), BackgroundTransparency = 0, TextTransparency = 0 })
        task.delay(2.5, function()
            if not toast.Parent then return end
            tweenService:Create(toast, TweenInfo.new(0.2), { BackgroundTransparency = 1, TextTransparency = 1 }):Play()
            task.delay(0.2, function() if toast.Parent then toast:Destroy() end end)
        end)
    end
    function ui.setStatus(value) if status.Text ~= value then status.Text = value end end
    function ui.destroy()
        for _, connection in ipairs(serviceConnections) do connection:Disconnect() end
        gui:Destroy()
    end
    return ui
end

do
    ConfigMgr.loadLocal()
    Visuals.setAccent(ACCENTS[ConfigMgr.prefs.accent] or ACCENTS.Aura)

    local RU = {
        ["Rage"] = "Рейдж", ["Anti-Aim"] = "Антиаимы",
        ["Visuals"] = "Визуалы", ["Misc"] = "Разное", ["Configs"] = "Конфиги",
        ["Resolver Engine"] = "Движок резольвера", ["Rage Extra"] = "Умный Ragebot",
        ["Enable Resolver"] = "Включить резольвер", ["Resolver mode"] = "Режим резольвера",
        ["Pitch mode"] = "Обработка pitch", ["BAim after misses"] = "BAim после промахов",
        ["Cycle after misses"] = "Смена угла после", ["Force safe points"] = "Safe Points",
        ["Hold on defensive"] = "Фикс enemy defensive", ["DT side lock"] = "Фикс угла в DT",
        ["Memory decay"] = "Память резольвера", ["Reset resolver"] = "Сбросить резольвер", ["Reset benchmark"] = "Сбросить бенчмарк",
        ["Enable Rage Extra"] = "Включить Rage Extra", ["MinDmg override key"] = "Клавиша MinDmg",
        ["Key mode (DMG)"] = "Режим клавиши DMG", ["Override MinDmg"] = "Значение MinDmg",
        ["In-Air override"] = "Настройки в воздухе", ["Air MinDmg"] = "MinDmg в воздухе",
        ["Air Hitchance"] = "Hitchance в воздухе", ["Lethal BAim"] = "Летальный BAim",
        ["Lethal HP threshold"] = "Порог HP для BAim", ["Force BAim key"] = "Клавиша Force BAim",
        ["Key mode (BAIM)"] = "Режим клавиши BAIM", ["Force Safe key"] = "Клавиша Safe Point",
        ["Key mode (SAFE)"] = "Режим клавиши SAFE", ["Wallbang MinDmg gate"] = "Фильтр прострела",
        ["Min wallbang dmg"] = "Мин. урон в прострел", ["Allow lethal wallbang"] = "Прострел на добивание всегда",
        ["Wallbang only if lethal"] = "Прострел только на добивание", ["Wallbang hitchance"] = "Хитшанс в прострел",
        ["State & Controls"] = "Состояния и клавиши", ["Angles & Defensive"] = "Углы и Дефенсив",
        ["Enable AA Builder"] = "Включить AA Builder", ["Edit state"] = "Состояние",
        ["Use own profile"] = "Свой профиль состояния", ["Slow speed limit"] = "Порог медл. шага",
        ["State delay"] = "Задержка смены", ["Show Fake ghost"] = "Показывать Show Fake",
        ["Respect Manual AA"] = "Уважать Manual AA", ["Manual Left key"] = "Клавиша влево",
        ["Manual Right key"] = "Клавиша вправо", ["Manual Back key"] = "Клавиша назад",
        ["Defensive key"] = "Клавиша дефенсива", ["Air-Freeze (Choke)"] = "Air-Freeze (Зависание)",
        ["Air-Freeze key"] = "Клавиша Air-Freeze", ["Air-Freeze choke"] = "Чок в Air-Freeze",
        ["Air-Freeze DT shift"] = "DT сдвиг в Air-Freeze", ["Air-Freeze Teleport"] = "Телепорт при выходе",
        ["Anti-bruteforce"] = "Анти-брутфорс", ["Anti-brute mode"] = "Режим анти-брута",
        ["Anti-brute reset"] = "Сброс анти-брута",
        ["AA preset"] = "Пресет AA", ["Apply preset"] = "Применить пресет",
        ["Section"] = "Секция", ["Pitch A"] = "Pitch A", ["Pitch B"] = "Pitch B", ["Pitch step"] = "Шаг pitch",
        ["Yaw base"] = "База yaw", ["Yaw offset"] = "Смещение yaw", ["Yaw modifier"] = "Модификатор yaw", ["Yaw sequence"] = "Последовательность yaw",
        ["Yaw amplitude"] = "Амплитуда yaw", ["Yaw step"] = "Шаг yaw", ["Spin speed"] = "Скорость спина",
        ["Freestanding (Server)"] = "Фристендинг (Server Head)", ["Roll mode"] = "Режим Roll",
        ["Roll amount"] = "Сила Roll", ["Roll step"] = "Шаг Roll",
        ["Fake Pitch mode"] = "Режим Fake Pitch", ["Fake Pitch A"] = "Fake Pitch A",
        ["Fake Pitch B"] = "Fake Pitch B", ["Fake Pitch offset"] = "Смещение Fake Pitch",
        ["Fake Pitch step"] = "Шаг Fake Pitch", ["Desync mode"] = "Режим Desync",
        ["Left limit"] = "Desync слева", ["Right limit"] = "Desync справа",
        ["Real angle"] = "Реальный угол", ["Fake angle"] = "Фейковый угол",
        ["Inverter"] = "Инвертер", ["Inverter step"] = "Шаг инвертера",
        ["Inverter flip"] = "Переворот инвертера", ["Flip randomness"] = "Разброс переворота",
        ["Sine frequency"] = "Частота синуса",
        ["Fake Lag"] = "Fake Lag", ["Choke limit"] = "Лимит тиков", ["Choke variation"] = "Разброс",
        ["Defensive enabled"] = "Дефенсив включён", ["Def trigger"] = "Триггер дефенсива",
        ["Def duration"] = "Длительность", ["Def cooldown"] = "Перезарядка",
        ["Def pitch mode"] = "Деф. pitch", ["Def yaw offset"] = "Деф. yaw",
        ["Def yaw amp"] = "Деф. амплитуда", ["Def step"] = "Деф. шаг",
        ["Def Roll"] = "Деф. Roll", ["Def Fake Pitch"] = "Деф. Fake Pitch",
        ["Def DT shift"] = "Деф. DT сдвиг", ["Def shift ticks"] = "Тиков сдвига",
        ["Def unchoke"] = "Сброс чока", ["Def teleport"] = "Телепорт",
        ["2D HUD & Overlays"] = "2D HUD и оверлеи", ["3D World & Chams"] = "3D Мир и Chams",
        ["Watermark"] = "Ватермарк", ["Keybind list"] = "Список кейбиндов", ["Crosshair indicators"] = "Индикаторы у прицела",
        ["AA Arrows"] = "Стрелки AA", ["Server Peek Warning"] = "Статус головы (Server Peek)",
        ["Hitmarker"] = "Хитмаркер", ["Hit/Miss logs"] = "Логи попаданий",
        ["Custom Gradient Scope"] = "Градиентный прицел (Scope)",
        ["Aspect ratio"] = "Соотношение сторон", ["Aspect preset"] = "Пресет соотношения",
        ["Target 3D box"] = "3D бокс цели", ["3D Server Head & Angles"] = "3D Серверная голова и углы", ["Shot 3D tracers"] = "3D линии выстрелов",
        ["Show miss 3D"] = "Показывать миссы в 3D", ["Impact 3D rings"] = "3D кольца попаданий",
        ["Enemy path predict"] = "Прогноз движения врагов", ["Predict ticks"] = "Тиков прогноза",
        ["Enemy Chams"] = "Чамсы врагов", ["Chams material"] = "Материал Chams",
        ["Visible color"] = "Цвет видимых", ["Visible alpha"] = "Прозрачн. видимых",
        ["Chams occluded"] = "Материал за стеной", ["Occluded color"] = "Цвет за стеной",
        ["Occluded alpha"] = "Прозрачн. за стеной", ["Shader palette"] = "Палитра шейдера",
        ["Health color chams"] = "Цвет по HP", ["Priority / Whitelist"] = "Цвета Priority / Whitelist",
        ["Hit/Miss reactive chams"] = "Реактивная подсветка хитов",
        ["Local Chams"] = "Локальные чамсы", ["Local material"] = "Лок. материал",
        ["Local color"] = "Лок. цвет", ["Local alpha"] = "Лок. прозрачность",
        ["Defensive reactive chams"] = "Реакция на Defensive / AF",
        ["Viewmodel Chams"] = "Чамсы от первого лица", ["Enable Viewmodel Chams"] = "Включить чамсы",
        ["Arms color"] = "Цвет рук", ["Weapon color"] = "Цвет оружия", ["Viewmodel material"] = "Материал",
        ["Viewmodel name"] = "Имя модели в камере", ["Viewmodel not found"] = "Модель в камере не найдена",
        ["Local Particles"] = "Партиклы от себя", ["Particle style"] = "Стиль партиклов",
        ["Particle color"] = "Цвет партиклов", ["Particle count"] = "Кол-во партиклов",
        ["Particle radius"] = "Радиус партиклов",
        ["Hit Particles"] = "Hit партиклы", ["Hit particle style"] = "Стиль Hit партиклов",
        ["Hit particle color"] = "Цвет Hit партиклов", ["Hit particle count"] = "Кол-во Hit партиклов",
        ["Back Wings"] = "Крылья на спине", ["Wing style"] = "Стиль крыльев",
        ["Wing color"] = "Цвет крыльев", ["Wing size"] = "Размер крыльев",
        ["Flap speed"] = "Скорость взмаха", ["Wing outline"] = "Обводка крыльев",
        ["China Hat"] = "Коническая шляпа", ["China Hat color"] = "Цвет шляпы",
        ["Jetpack"] = "Джетпак", ["Jetpack size"] = "Размер джетпака", ["Flame color"] = "Цвет пламени",
        ["Trail"] = "Трейл", ["Trail color"] = "Цвет трейла", ["Trail position"] = "Позиция трейла",
        ["Trail length"] = "Длина трейла", ["Trail width"] = "Толщина трейла",
        ["Kill effects"] = "Килл-эффекты", ["Kill effect style"] = "Стиль килл-эффекта",
        ["Kill effect color"] = "Цвет килл-эффекта", ["Kill screen flash"] = "Вспышка экрана при килле",
        ["Kill sound"] = "Звук килла",
        ["Audio & Chat"] = "Звуки и Чат", ["Clantag & Theme"] = "Клантег и Тема",
        ["Override Hitsound"] = "Заменить Hitsound", ["Hitsound preset"] = "Пресет Hitsound",
        ["Custom Sound ID"] = "Свой Sound ID", ["Hitsound volume"] = "Громкость Hitsound",
        ["Hitsound pitch"] = "Тон Hitsound", ["Test Hitsound"] = "Тест звука",
        ["Override Killsound"] = "Заменить Killsound", ["Killsound preset"] = "Пресет Killsound",
        ["Killsound volume"] = "Громкость Killsound", ["3D Spatial Hit sound"] = "3D звук на цели",
        ["Kill Say"] = "Kill Say в чат", ["Chat commands (!stats)"] = "Команды в чат (!stats, !bench)",
        ["Noclip"] = "Ноклип", ["Noclip key"] = "Клавиша ноклипа", ["Noclip key mode"] = "Режим клавиши ноклипа",
        ["Enable Clantag"] = "Включить клантег", ["Clantag preset"] = "Пресет клантега",
        ["Custom clantag"] = "Свой клантег", ["Clantag animation"] = "Анимация клантега",
        ["Clantag speed"] = "Скорость клантега", ["Performance mode"] = "Режим производительности", ["Language"] = "Язык интерфейса",
        ["Accent color"] = "Цвет акцента", ["Menu toggle key"] = "Клавиша меню",
        ["Cloud Configs"] = "Облачные конфиги",
        ["Saved configs"] = "Сохранённые конфиги", ["Config name"] = "Имя конфига",
        ["Save"] = "Сохранить", ["Load"] = "Загрузить",
        ["Toggle Autoload"] = "Автозагрузка (вкл/выкл)", ["Delete"] = "Удалить",
        ["Sync from Cloud"] = "Синхр. с облаком",
        ["Player list"] = "Список игроков", ["Player"] = "Игрок", ["Refresh players"] = "Обновить список",
        ["Whitelist"] = "Не стрелять (whitelist)", ["High priority"] = "Приоритетная цель",
        ["Force body aim"] = "Только в тело", ["Force safe point"] = "Только safe point",
        ["Force pitch"] = "Фикс pitch", ["Override yaw"] = "Свой yaw", ["Override yaw value"] = "Угол yaw",
        ["Reset player"] = "Сбросить игрока", ["AA pitch mode"] = "Режим pitch",
        ["Config code"] = "Код конфига", ["Export code"] = "Экспорт в код", ["Import code"] = "Импорт из кода",
        ["Reset AI memory"] = "Сбросить память AI",
        ["AI Anti-Aim"] = "AI антиаим", ["AI style hold"] = "AI: держать стиль", ["Reset AI AA"] = "Сбросить AI антиаим",
        ["Anti-resolver"] = "Анти-резольвер", ["Anti-resolver: auto sides"] = "Анти-резольвер: авто-стороны",
        ["Enable AI Peek"] = "Включить AI Peek", ["AI Peek key"] = "Клавиша AI Peek",
        ["Peek distance"] = "Дальность пика", ["Scan points"] = "Точек на сторону",
        ["Peek min damage"] = "Мин. урон для пика", ["Scan body"] = "Учитывать тело",
        ["Require DT"] = "Только с заряженным DT", ["Return delay"] = "Задержка возврата",
        ["Show peek points"] = "Показывать точки", ["Movement not connected"] = "движение не подключено",
        ["Auto performance mode"] = "Авто-режим производительности", ["Clear 3D every frame"] = "Очищать 3D каждый кадр",
    }

    local EN = {
        ["Rage Extra"] = "Ragebot Extras",
        ["BAim after misses"] = "Misses before body aim", ["Cycle after misses"] = "Misses before switching angles",
        ["Hold on defensive"] = "Hold angle during defensive mode", ["DT side lock"] = "Lock side during double tap",
        ["Memory decay"] = "Resolver memory duration", ["Enable Rage Extra"] = "Enable Ragebot extras",
        ["MinDmg override key"] = "Minimum damage override key", ["Key mode (DMG)"] = "Damage override key mode",
        ["Override MinDmg"] = "Minimum damage override", ["In-Air override"] = "Airborne override",
        ["Air MinDmg"] = "Airborne minimum damage", ["Air Hitchance"] = "Airborne hit chance",
        ["Lethal BAim"] = "Body aim at low health", ["Lethal HP threshold"] = "Body aim health threshold",
        ["Force BAim key"] = "Force body aim key", ["Key mode (BAIM)"] = "Body aim key mode",
        ["Force Safe key"] = "Force safe point key", ["Key mode (SAFE)"] = "Safe point key mode",
        ["Wallbang MinDmg gate"] = "Filter low-damage wallbangs", ["Min wallbang dmg"] = "Minimum wallbang damage",
        ["Allow lethal wallbang"] = "Always allow lethal wallbangs", ["Wallbang only if lethal"] = "Wallbang only to finish",
        ["Wallbang hitchance"] = "Wallbang hit chance",
        ["Enable AA Builder"] = "Enable anti-aim builder", ["Edit state"] = "State to edit",
        ["Use own profile"] = "Use a separate profile", ["Slow speed limit"] = "Slow-walk speed limit",
        ["Show Fake ghost"] = "Show fake-angle ghost", ["Respect Manual AA"] = "Respect manual anti-aim",
        ["Manual Left key"] = "Manual left key", ["Manual Right key"] = "Manual right key", ["Manual Back key"] = "Manual back key",
        ["Air-Freeze (Choke)"] = "Air Freeze", ["Air-Freeze key"] = "Air Freeze key",
        ["Air-Freeze choke"] = "Air Freeze choke limit", ["Air-Freeze DT shift"] = "Air Freeze tick shift",
        ["Air-Freeze Teleport"] = "Teleport on Air Freeze release",
        ["Anti-bruteforce"] = "Anti-brute-force", ["Anti-brute mode"] = "Anti-brute-force mode",
        ["Anti-brute reset"] = "Anti-brute-force reset delay",
        ["AI Anti-Aim"] = "AI anti-aim (learning)", ["AI style hold"] = "AI style hold time",
        ["Reset AI AA"] = "Reset AI anti-aim memory", ["Anti-resolver"] = "Anti-resolver (unpredictable desync)",
        ["Anti-resolver: auto sides"] = "Anti-resolver: turn left / right",
        ["Fake Pitch mode"] = "Fake pitch mode", ["Fake Pitch A"] = "Fake pitch A", ["Fake Pitch B"] = "Fake pitch B",
        ["Fake Pitch offset"] = "Fake pitch offset", ["Fake Pitch step"] = "Fake pitch step",
        ["Defensive enabled"] = "Enable defensive mode", ["Def trigger"] = "Defensive trigger",
        ["Def duration"] = "Defensive duration", ["Def cooldown"] = "Defensive cooldown",
        ["Def pitch mode"] = "Defensive pitch mode", ["Def yaw offset"] = "Defensive yaw offset",
        ["Def yaw amp"] = "Defensive yaw amplitude", ["Def step"] = "Defensive step",
        ["Def Roll"] = "Defensive roll", ["Def Fake Pitch"] = "Defensive fake pitch",
        ["Def DT shift"] = "Defensive tick shift", ["Def shift ticks"] = "Ticks to shift",
        ["Def unchoke"] = "Flush choked ticks", ["Def teleport"] = "Defensive teleport",
        ["Hit/Miss logs"] = "Hit and miss logs", ["Custom Gradient Scope"] = "Gradient scope overlay",
        ["Target 3D box"] = "3D target box", ["3D Server Head & Angles"] = "3D server head and angles",
        ["Shot 3D tracers"] = "3D shot tracers", ["Show miss 3D"] = "Show tracers for missed shots",
        ["Impact 3D rings"] = "3D impact rings", ["Enemy path predict"] = "Enemy path prediction",
        ["Predict ticks"] = "Prediction ticks", ["Visible alpha"] = "Visible transparency",
        ["Chams occluded"] = "Occluded material", ["Occluded alpha"] = "Occluded transparency",
        ["Health color chams"] = "Color chams by health", ["Priority / Whitelist"] = "Priority and whitelist colors",
        ["Hit/Miss reactive chams"] = "Highlight on hit", ["Local alpha"] = "Local transparency",
        ["Defensive reactive chams"] = "Defensive and Air Freeze highlight",
        ["Viewmodel name"] = "Viewmodel name in camera", ["Viewmodel not found"] = "No viewmodel found in camera",
        ["Local Particles"] = "Local particle effects", ["Hit Particles"] = "Hit particle effects",
        ["Hit particle style"] = "Hit effect style", ["Hit particle color"] = "Hit effect color",
        ["Kill screen flash"] = "Screen flash on kill",
        ["Override Hitsound"] = "Override hit sound", ["Hitsound preset"] = "Hit sound preset",
        ["Custom Sound ID"] = "Custom sound asset ID", ["Hitsound volume"] = "Hit sound volume",
        ["Hitsound pitch"] = "Hit sound pitch", ["Test Hitsound"] = "Test hit sound",
        ["Override Killsound"] = "Override kill sound", ["Killsound preset"] = "Kill sound preset",
        ["Killsound volume"] = "Kill sound volume", ["3D Spatial Hit sound"] = "Spatial hit sound",
        ["Kill Say"] = "Send a chat message on kill", ["Chat commands (!stats)"] = "Chat commands (!stats, !bench)",
        ["Toggle Autoload"] = "Toggle auto-load", ["Sync from Cloud"] = "Sync from cloud",
        ["AA pitch mode"] = "Anti-aim pitch mode", ["Whitelist"] = "Whitelist (don't shoot)",
        ["High priority"] = "High priority target", ["Override yaw value"] = "Yaw offset value",
        ["Scan points"] = "Scan points per side", ["Require DT"] = "Require charged double tap",
    }
    local EN_OPTIONS = {
        ["Slow"] = "Slow walking", ["Crouch moving"] = "Crouch walking",
        ["Air"] = "Airborne", ["Air crouch"] = "Airborne crouch",
        ["Anim + Wall"] = "Anim. + wall", ["Brute-force"] = "Brute force", AI = "AI (learning)",
        camera = "Camera", at_targets = "At targets", world = "World",
        ["Follow Inv"] = "Follow inverter", ["Opposite Inv"] = "Opposite inverter",
        ["Flip + vary"] = "Flip and vary", ["On shot"] = "When firing", ["Charged"] = "When charged",
        ForceField = "Force field", Metalic = "Metallic", Headburst = "Head burst",
        marquee = "Marquee", typewriter = "Typewriter", static = "Static", flash = "Flash", glitch = "Glitch",
        pulse = "Pulse", wave = "Wave", scramble = "Scramble", reverse = "Reverse", blink = "Blink", bounce = "Bounce",
        ["Search / Поиск"] = "Search settings",
    }
    local EN_MESSAGES = {
        ["Local ready"] = "Local configs ready", ["Local only (no HTTP)"] = "Local only (HTTP unavailable)",
        ["Local only (no UserId)"] = "Local only (no user ID)", ["Cloud URL not set"] = "Cloud URL is not set",
        ["Saving cloud..."] = "Saving to the cloud...", ["Loading cloud..."] = "Loading from the cloud...",
        ["Encode failed"] = "Could not encode the config", ["Cloud bad JSON"] = "Invalid JSON from the cloud",
        ["Cloud cooldown"] = "Cloud sync rate limit reached", ["Cloud bad response"] = "Invalid cloud response",
        ["Empty name"] = "Enter a config name", ["Not found"] = "Config not found",
        ["Save config first"] = "Save the config first", ["Autoload: off"] = "Auto-load disabled",
    }

    local REV_RU, REV_EN = {}, {}
    for en, ru in pairs(RU) do REV_RU[ru] = en end
    for key, label in pairs(EN) do REV_EN[label] = key end
    local function isRu() return ConfigMgr.prefs.lang == "ru" end
    local function T(k)
        local labels = isRu() and RU or EN
        return labels[k] or k
    end
    local function displayOption(value) return (not isRu() and EN_OPTIONS[value]) or value end
    local function displayMessage(value) return (not isRu() and EN_MESSAGES[value]) or value end

    local locItems = {}
    local function regLoc(obj, key, method)
        if obj and type(key) == "string" and key ~= "" then
            locItems[#locItems + 1] = { obj = obj, key = key, method = method or "setLabel" }
        end
        return obj
    end
    local function regAutoLoc(obj, displayText, method)
        if not obj or type(displayText) ~= "string" or displayText == "" then return obj end
        local labels = isRu() and REV_RU or REV_EN
        local key = labels[displayText] or (RU[displayText] and displayText)
        if key then return regLoc(obj, key, method or "setLabel") end
        return obj
    end

    local function notifyToast(msg)
        if type(client) == "table" and type(client.log) == "function" then pcall(client.log, "[Aura] " .. tostring(msg)) end
        if type(notify) == "function" then pcall(notify, BUILD_TAG, tostring(msg), 2.5, false) end
    end

    local playerGui = localPlayer:WaitForChild("PlayerGui")
    local ui = createFatalityUI(playerGui, ACCENTS[ConfigMgr.prefs.accent] or ACCENTS.Aura, ConfigMgr.prefs.menuKey, regAutoLoc, displayOption)
    ConfigMgr.prefs.menuKey = ui.setToggleKey(ConfigMgr.prefs.menuKey)
    ui.setPosition(ConfigMgr.prefs.winX, ConfigMgr.prefs.winY)
    ui.onMoved = function(fx, fy)
        ConfigMgr.prefs.winX, ConfigMgr.prefs.winY = fx, fy
        ConfigMgr.savePrefs()
    end

    local mouse = Services.UserInputService
    local savedMouseIcon
    local function syncCursorUnlock(open)
        if open and savedMouseIcon == nil then
            savedMouseIcon = mouse.MouseIconEnabled
        end

        if type(input) == "table" then
            if type(input.set_cursor_unlocked) == "function" then pcall(input.set_cursor_unlocked, open)
            elseif open and type(input.unlock_cursor) == "function" then pcall(input.unlock_cursor)
            elseif not open and type(input.lock_cursor) == "function" then pcall(input.lock_cursor) end
        end

        if open then
            mouse.MouseIconEnabled = true
        elseif savedMouseIcon ~= nil then
            mouse.MouseIconEnabled = savedMouseIcon
            savedMouseIcon = nil
        end
    end
    ui.onOpenChanged = syncCursorUnlock
    syncCursorUnlock(true)

    local notifyToastOrig = notifyToast
    notifyToast = function(msg)
        msg = displayMessage(msg)
        notifyToastOrig(msg)
        ui.notify(msg)
    end

    local function applyLangAndAccent()
        local acc = ACCENTS[ConfigMgr.prefs.accent] or ACCENTS.Aura
        Visuals.setAccent(acc)
        ui.setAccent(acc)
        for _, item in ipairs(locItems) do item.obj[item.method](T(item.key)) end
        ui.refreshDropdowns()
    end

    local tRage = regLoc(ui.addTab(T("Rage"), "10709818534"), "Rage")
    local tAA   = regLoc(ui.addTab(T("Anti-Aim"), "10709811445"), "Anti-Aim")
    local tVis  = regLoc(ui.addTab(T("Visuals"), "10723346959"), "Visuals")
    local tMsc  = regLoc(ui.addTab(T("Misc"), "10734950309"), "Misc")
    local tCfg  = regLoc(ui.addTab(T("Configs"), "10723387563"), "Configs")

    local W = {}
    local editState, selectedCfg = "Global", ConfigMgr.library.last or ConfigMgr.list()[1]
    local syncAll, syncAAVis, syncRageVis, syncVisVis, refreshCfgUI, refreshPlayerList

    do
        local sL = regLoc(tRage.section(T("Resolver Engine"), "Left", 1.0), "Resolver Engine", "setTitle")
        local sR = regLoc(tRage.section(T("Rage Extra"), "Right", 1.0), "Rage Extra", "setTitle")

        W.rEn = regLoc(sL.toggle(T("Enable Resolver"), Settings.resolver.enabled, function(v) Settings.resolver.enabled = v end))
        W.rMode = regLoc(sL.dropdown(T("Resolver mode"), RES_MODES, Settings.resolver.mode, function(v) Settings.resolver.mode = v end))
        W.rPitch = regLoc(sL.dropdown(T("Pitch mode"), RES_PITCH, Settings.resolver.pitchMode, function(v) Settings.resolver.pitchMode = v end))
        W.rBaimAfter = regLoc(sL.slider(T("BAim after misses"), 0, 6, Settings.resolver.baimAfter, "", function(v) Settings.resolver.baimAfter = v end))
        W.rCycleAfter = regLoc(sL.slider(T("Cycle after misses"), 1, 5, Settings.resolver.cycleAfter, "", function(v) Settings.resolver.cycleAfter = v end))
        W.rSafe = regLoc(sL.toggle(T("Force safe points"), Settings.resolver.safePoints, function(v) Settings.resolver.safePoints = v end))
        W.rDefHold = regLoc(sL.toggle(T("Hold on defensive"), Settings.resolver.defensiveHold, function(v) Settings.resolver.defensiveHold = v end))
        W.rDtHold = regLoc(sL.toggle(T("DT side lock"), Settings.resolver.dtHold, function(v) Settings.resolver.dtHold = v end))
        W.rMem = regLoc(sL.slider(T("Memory decay"), 3, 60, Settings.resolver.memorySec, "s", function(v) Settings.resolver.memorySec = v end))
        W.rStatusLbl = sL.label(Resolver.statusText)
        W.rTargetLbl = sL.label(Resolver.targetText)
        regLoc(sL.button(T("Reset resolver"), function() Resolver.clear(); notifyToast("Resolver reset") end))
        W.rAiLbl = sL.label("")
        regLoc(sL.button(T("Reset AI memory"), function() Resolver.ai.reset(); notifyToast("AI memory reset") end))
        W.rBench = {}
        for i = 1, 6 do W.rBench[i] = sL.label("") end
        regLoc(sL.button(T("Reset benchmark"), function() Resolver.resetBench(); notifyToast("Benchmark reset") end))

        W.rgEn = regLoc(sR.toggle(T("Enable Rage Extra"), Settings.rage.enabled, function(v)
            Settings.rage.enabled = v; if not v then RageCtrl.stop() end; syncRageVis()
        end))
        W.rgDmgK = regLoc(sR.keybind(T("MinDmg override key"), Settings.rage.minDmgKey, function(k) Settings.rage.minDmgKey = k end))
        W.rgDmgM = regLoc(sR.dropdown(T("Key mode (DMG)"), {"Toggle", "Hold"}, Settings.rage.minDmgMode, function(v) Settings.rage.minDmgMode = v end))
        W.rgDmgV = regLoc(sR.slider(T("Override MinDmg"), 1, 120, Settings.rage.minDmgVal, "", function(v) Settings.rage.minDmgVal = v end))
        W.rgAir = regLoc(sR.toggle(T("In-Air override"), Settings.rage.airOverride, function(v) Settings.rage.airOverride = v; syncRageVis() end))
        W.rgAirD = regLoc(sR.slider(T("Air MinDmg"), 1, 120, Settings.rage.airDmg, "", function(v) Settings.rage.airDmg = v end))
        W.rgAirH = regLoc(sR.slider(T("Air Hitchance"), 0, 100, Settings.rage.airHc, "%", function(v) Settings.rage.airHc = v end))
        W.rgLethal = regLoc(sR.toggle(T("Lethal BAim"), Settings.rage.lethalBaim, function(v) Settings.rage.lethalBaim = v; syncRageVis() end))
        W.rgLethalH = regLoc(sR.slider(T("Lethal HP threshold"), 5, 100, Settings.rage.lethalHp, " hp", function(v) Settings.rage.lethalHp = v end))
        W.rgBaimK = regLoc(sR.keybind(T("Force BAim key"), Settings.rage.forceBaimKey, function(k) Settings.rage.forceBaimKey = k end))
        W.rgBaimM = regLoc(sR.dropdown(T("Key mode (BAIM)"), {"Toggle", "Hold"}, Settings.rage.forceBaimMode, function(v) Settings.rage.forceBaimMode = v end))
        W.rgSafeK = regLoc(sR.keybind(T("Force Safe key"), Settings.rage.forceSafeKey, function(k) Settings.rage.forceSafeKey = k end))
        W.rgSafeM = regLoc(sR.dropdown(T("Key mode (SAFE)"), {"Toggle", "Hold"}, Settings.rage.forceSafeMode, function(v) Settings.rage.forceSafeMode = v end))
        W.rgWb = regLoc(sR.toggle(T("Wallbang MinDmg gate"), Settings.rage.wallbangGate, function(v) Settings.rage.wallbangGate = v; syncRageVis() end))
        W.rgWbD = regLoc(sR.slider(T("Min wallbang dmg"), 1, 100, Settings.rage.minWallbangDmg, "", function(v) Settings.rage.minWallbangDmg = v end))
        W.rgWbL = regLoc(sR.toggle(T("Allow lethal wallbang"), Settings.rage.wbLethal, function(v) Settings.rage.wbLethal = v end))
        W.rgWbO = regLoc(sR.toggle(T("Wallbang only if lethal"), Settings.rage.wbOnlyLethal, function(v) Settings.rage.wbOnlyLethal = v end))
        W.rgWbH = regLoc(sR.slider(T("Wallbang hitchance"), 0, 100, Settings.rage.wbHc, "%", function(v) Settings.rage.wbHc = v end))
    end

    do
        local sK = regLoc(tRage.section(T("AI Peek"), "Right"), "AI Peek", "setTitle")
        W.pkEn = regLoc(sK.toggle(T("Enable AI Peek"), Settings.rage.aiPeek, function(v) Settings.rage.aiPeek = v; syncRageVis() end))
        W.pkKey = regLoc(sK.keybind(T("AI Peek key"), Settings.rage.aiPeekKey, function(k) Settings.rage.aiPeekKey = k end))
        W.pkRange = regLoc(sK.slider(T("Peek distance"), 2, 12, Settings.rage.aiPeekRange, " st", function(v) Settings.rage.aiPeekRange = v end))
        W.pkPts = regLoc(sK.slider(T("Scan points"), 2, 6, Settings.rage.aiPeekPoints, "", function(v) Settings.rage.aiPeekPoints = v end))
        W.pkDmg = regLoc(sK.slider(T("Peek min damage"), 1, 120, Settings.rage.aiPeekMinDmg, "", function(v) Settings.rage.aiPeekMinDmg = v end))
        W.pkBody = regLoc(sK.toggle(T("Scan body"), Settings.rage.aiPeekBody, function(v) Settings.rage.aiPeekBody = v end))
        W.pkDT = regLoc(sK.toggle(T("Require DT"), Settings.rage.aiPeekDT, function(v) Settings.rage.aiPeekDT = v end))
        W.pkRet = regLoc(sK.slider(T("Return delay"), 0, 500, Settings.rage.aiPeekReturnMs, " ms", function(v) Settings.rage.aiPeekReturnMs = v end))
        W.pkShow = regLoc(sK.toggle(T("Show peek points"), Settings.rage.aiPeekShow, function(v) Settings.rage.aiPeekShow = v end))
        W.pkStatus = sK.label("")
    end

    do
        local sP = regLoc(tRage.section(T("Player list"), "Right"), "Player list", "setTitle")
        local plRefs, plSel, plSig = {}, nil, nil

        local function selectedRef() return plSel and plRefs[plSel] end
        local function setOv(field, value)
            local ref = selectedRef()
            if ref ~= nil then Resolver.getOverride(ref)[field] = value end
        end

        local syncPlayer
        W.plPick = regLoc(sP.dropdown(T("Player"), {}, nil, function(v) plSel = v; syncPlayer() end, true))
        regLoc(sP.button(T("Refresh players"), function() refreshPlayerList(true) end))
        W.plWl = regLoc(sP.toggle(T("Whitelist"), false, function(v) setOv("whitelist", v) end))
        W.plPrio = regLoc(sP.toggle(T("High priority"), false, function(v) setOv("priority", v) end))
        W.plBaim = regLoc(sP.toggle(T("Force body aim"), false, function(v) setOv("baim", v) end))
        W.plSafe = regLoc(sP.toggle(T("Force safe point"), false, function(v) setOv("safe", v) end))
        W.plPitch = regLoc(sP.dropdown(T("Force pitch"), {"Auto", "Down", "Up", "Zero"}, "Auto", function(v) setOv("pitch", v) end))
        W.plYawOn = regLoc(sP.toggle(T("Override yaw"), false, function(v) setOv("useManualYaw", v); syncPlayer() end))
        W.plYaw = regLoc(sP.slider(T("Override yaw value"), -86, 86, 0, "°", function(v) setOv("yawOffset", v) end))
        W.plReset = regLoc(sP.button(T("Reset player"), function()
            local ref = selectedRef()
            if ref == nil then return end
            local ov = Resolver.getOverride(ref)
            ov.whitelist, ov.priority, ov.baim, ov.safe = false, false, false, false
            ov.pitch, ov.yawOffset, ov.useManualYaw = "Auto", 0, false
            syncPlayer()
        end))

        syncPlayer = function()
            local ref = selectedRef()
            local ov = ref ~= nil and Resolver.peekOverride(ref) or nil
            W.plWl.set(ov ~= nil and ov.whitelist == true, true)
            W.plPrio.set(ov ~= nil and ov.priority == true, true)
            W.plBaim.set(ov ~= nil and ov.baim == true, true)
            W.plSafe.set(ov ~= nil and ov.safe == true, true)
            W.plPitch.set(ov and ov.pitch or "Auto", true)
            W.plYawOn.set(ov ~= nil and ov.useManualYaw == true, true)
            W.plYaw.set(ov and ov.yawOffset or 0, true)
            for _, w in ipairs({ W.plWl, W.plPrio, W.plBaim, W.plSafe, W.plPitch, W.plYawOn, W.plReset }) do
                w.setVisible(ref ~= nil)
            end
            W.plYaw.setVisible(ov ~= nil and ov.useManualYaw == true)
        end

        refreshPlayerList = function(force)
            if W.plPick.isOpen() then return end
            local names, refs = {}, {}
            if type(entity) == "table" and type(entity.get_enemies) == "function" then
                local ok, list = pcall(entity.get_enemies)
                if ok and type(list) == "table" then
                    for i = 1, #list do
                        local _, nm = playerKeyAndName(list[i])
                        if nm and refs[nm] == nil then
                            refs[nm] = list[i]
                            names[#names + 1] = nm
                        end
                    end
                end
            end
            table.sort(names)
            plRefs = refs
            local sig = table.concat(names, "\n")
            if force or sig ~= plSig then
                plSig = sig
                if plSel and refs[plSel] == nil then plSel = nil end
                plSel = plSel or names[1]
                W.plPick.setOptions(names, plSel)
                syncPlayer()
            end
        end
    end

    local function curProf() return Settings.aa.profiles[editState] end
    local function curDef() return curProf().defensive end
    do
        local sL = regLoc(tAA.section(T("State & Controls"), "Left", 1.0), "State & Controls", "setTitle")
        local sR = regLoc(tAA.section(T("Angles & Defensive"), "Right", 1.0), "Angles & Defensive", "setTitle")

        W.aaEn = regLoc(sL.toggle(T("Enable AA Builder"), Settings.aa.enabled, function(v) Settings.aa.enabled = v; if not v then AntiAim.release() end end))
        W.aaState = regLoc(sL.dropdown(T("Edit state"), AA_STATES, editState, function(v) editState = v; syncAll() end))
        W.aaOwn = regLoc(sL.toggle(T("Use own profile"), curProf().enabled, function(v) curProf().enabled = v; syncAAVis() end))
        W.aaSlow = regLoc(sL.slider(T("Slow speed limit"), 0, 30, Settings.aa.slowSpeed, "", function(v) Settings.aa.slowSpeed = v end))
        W.aaHyst = regLoc(sL.slider(T("State delay"), 1, 12, Settings.aa.hysteresis, " t", function(v) Settings.aa.hysteresis = v end))
        W.aaFake = regLoc(sL.toggle(T("Show Fake ghost"), Settings.aa.showFake, function(v) Settings.aa.showFake = v end))
        W.aaMan = regLoc(sL.toggle(T("Respect Manual AA"), Settings.aa.respectManual, function(v) Settings.aa.respectManual = v end))
        W.aaManL = regLoc(sL.keybind(T("Manual Left key"), Settings.aa.manualLeftKey, function(k) Settings.aa.manualLeftKey = k end))
        W.aaManR = regLoc(sL.keybind(T("Manual Right key"), Settings.aa.manualRightKey, function(k) Settings.aa.manualRightKey = k end))
        W.aaManB = regLoc(sL.keybind(T("Manual Back key"), Settings.aa.manualBackKey, function(k) Settings.aa.manualBackKey = k end))
        W.aaDefK = regLoc(sL.keybind(T("Defensive key"), Settings.aa.defensiveKey, function(k) Settings.aa.defensiveKey = k end))
        W.aaAf = regLoc(sL.toggle(T("Air-Freeze (Choke)"), Settings.aa.airFreeze, function(v) Settings.aa.airFreeze = v; syncAAVis() end))
        W.aaAfK = regLoc(sL.keybind(T("Air-Freeze key"), Settings.aa.airFreezeKey, function(k) Settings.aa.airFreezeKey = k end))
        W.aaAfC = regLoc(sL.slider(T("Air-Freeze choke"), 1, 14, Settings.aa.airFreezeChoke, " t", function(v) Settings.aa.airFreezeChoke = v end))
        W.aaAfS = regLoc(sL.toggle(T("Air-Freeze DT shift"), Settings.aa.airFreezeShift, function(v) Settings.aa.airFreezeShift = v end))
        W.aaAfT = regLoc(sL.toggle(T("Air-Freeze Teleport"), Settings.aa.airFreezeTeleport, function(v) Settings.aa.airFreezeTeleport = v end))
        W.aaAb = regLoc(sL.toggle(T("Anti-bruteforce"), Settings.aa.antiBrute, function(v)
            Settings.aa.antiBrute = v; if not v then AntiAim.resetAntiBrute() end; syncAAVis()
        end))
        W.aaAbMode = regLoc(sL.dropdown(T("Anti-brute mode"), {"Flip side", "Flip + vary"}, Settings.aa.abMode, function(v) Settings.aa.abMode = v end))
        W.aaAbReset = regLoc(sL.slider(T("Anti-brute reset"), 0, 30, Settings.aa.abReset, "s", function(v) Settings.aa.abReset = v end))
        W.aaAi = regLoc(sL.toggle(T("AI Anti-Aim"), Settings.aa.aiAA, function(v) Settings.aa.aiAA = v; syncAAVis() end))
        W.aaAiHold = regLoc(sL.slider(T("AI style hold"), 2, 20, Settings.aa.aiHold, "s", function(v) Settings.aa.aiHold = v end))
        W.aaAiNow = sL.label("")
        W.aaAiBest1 = sL.label("")
        W.aaAiBest2 = sL.label("")
        W.aaAiReset = regLoc(sL.button(T("Reset AI AA"), function() AntiAim.aiReset(); notifyToast("AI AA memory reset") end))
        W.aaAntiRes = regLoc(sL.toggle(T("Anti-resolver"), Settings.aa.antiRes, function(v) Settings.aa.antiRes = v end))
        W.aaAntiResSides = regLoc(sL.toggle(T("Anti-resolver: auto sides"), Settings.aa.antiResSides, function(v) Settings.aa.antiResSides = v end))
        W.aaAntiResLbl = sL.label("")


        local DEF_FLICK = {
            enabled = true, duration = 6, cooldown = 40,
            pitchMode = "Switch", pitchA = 89, pitchB = -89,
            yawOffset = 180, yawAmp = 140, step = 1,
            rollAmount = 100, fakePitch = true,
            shift = true, shiftTicks = 12, flush = true, teleport = false,
        }
        local function withDef(trigger, extra)
            local d = cloneTbl(DEF_FLICK)
            d.trigger = trigger
            if extra then for k, v in pairs(extra) do d[k] = v end end
            return d
        end
        local AA_PRESETS = {
            ["Aura Jitter"] = {
                aa = { antiBrute = true, abMode = "Flip + vary", abReset = 8, hysteresis = 3 },
                states = {
                    Global = { pitchMode = "Fixed", pitchA = -89, yawBase = "at_targets", yawOffset = 180,
                        yawMode = "Center", yawAmp = 34, yawStep = 2,
                        desyncMode = "Limits", left = 86, right = 86, inverter = "Alternate", desyncStep = 3,
                        freestanding = false, fakeLag = true, lagLimit = 14, lagVar = 25 },
                    Standing = { enabled = true, yawMode = "3-Way", yawAmp = 28, yawStep = 2,
                        inverter = "Alternate", desyncStep = 5, freestanding = true, lagLimit = 14, lagVar = 10 },
                    Moving = { enabled = true, yawMode = "Center", yawAmp = 38, yawStep = 1,
                        inverter = "Alternate", desyncStep = 3, lagLimit = 14, lagVar = 40 },
                    Slow = { enabled = true, yawMode = "3-Way", yawAmp = 30, yawStep = 2,
                        inverter = "Alternate", desyncStep = 3, freestanding = true, lagLimit = 10, lagVar = 20 },
                    Crouching = { enabled = true, yawMode = "Center", yawAmp = 22, yawStep = 3,
                        inverter = "Alternate", desyncStep = 4, freestanding = true },
                    ["Crouch moving"] = { enabled = true, yawMode = "Center", yawAmp = 30, yawStep = 2,
                        inverter = "Alternate", desyncStep = 3 },
                    Air = { enabled = true, yawMode = "Random", yawAmp = 45, yawStep = 1, inverter = "Alternate", desyncStep = 2,
                        lagLimit = 14, lagVar = 50, defensive = withDef("Charged", { cooldown = 48, duration = 5 }) },
                    ["Air crouch"] = { enabled = true, yawMode = "Random", yawAmp = 40, yawStep = 1, inverter = "Alternate", desyncStep = 2,
                        lagLimit = 14, lagVar = 50, defensive = withDef("Charged", { cooldown = 48, duration = 5 }) },
                },
            },
            ["Defensive Peek"] = {
                aa = { antiBrute = true, abMode = "Flip + vary", abReset = 10, hysteresis = 2 },
                states = {
                    Global = { pitchMode = "Fixed", pitchA = -89, yawBase = "at_targets", yawOffset = 180,
                        yawMode = "Center", yawAmp = 28, yawStep = 2,
                        desyncMode = "Limits", left = 86, right = 86, inverter = "Alternate", desyncStep = 3,
                        freestanding = true, fakeLag = true, lagLimit = 14, lagVar = 20,
                        defensive = withDef("Auto Peek") },
                    Moving = { enabled = true, yawMode = "Center", yawAmp = 34, yawStep = 2,
                        inverter = "Alternate", desyncStep = 3, freestanding = false, lagLimit = 14, lagVar = 35,
                        defensive = withDef("Auto Peek", { duration = 7, cooldown = 32 }) },
                    Slow = { enabled = true, yawMode = "Center", yawAmp = 26, yawStep = 2,
                        inverter = "Alternate", desyncStep = 3, freestanding = true,
                        defensive = withDef("Auto Peek", { duration = 7, cooldown = 32 }) },
                    Air = { enabled = true, yawMode = "Random", yawAmp = 45, yawStep = 1, inverter = "Alternate", desyncStep = 2,
                        lagLimit = 14, lagVar = 50, defensive = withDef("Charged", { cooldown = 36 }) },
                    ["Air crouch"] = { enabled = true, yawMode = "Random", yawAmp = 40, yawStep = 1, inverter = "Alternate", desyncStep = 2,
                        lagLimit = 14, lagVar = 50, defensive = withDef("Charged", { cooldown = 36 }) },
                },
            },
            ["Chaos"] = {
                aa = { antiBrute = true, abMode = "Flip + vary", abReset = 6, hysteresis = 2 },
                states = {
                    Global = { pitchMode = "Fixed", pitchA = -89, yawBase = "at_targets", yawOffset = 180,
                        yawMode = "Random", yawAmp = 50, yawStep = 2,
                        desyncMode = "Limits", left = 86, right = 72, inverter = "Alternate", desyncStep = 2,
                        rollMode = "Jitter", rollAmount = 100, rollStep = 3,
                        fakePitchMode = "Jitter", fakePitchA = -70, fakePitchB = 70, fakePitchStep = 3,
                        freestanding = false, fakeLag = true, lagLimit = 14, lagVar = 60,
                        defensive = withDef("Charged", { cooldown = 56, duration = 4 }) },
                    Standing = { enabled = true, yawMode = "5-Way", yawAmp = 44, yawStep = 2,
                        inverter = "Alternate", desyncStep = 3, freestanding = true,
                        rollMode = "Jitter", rollAmount = 100, rollStep = 3 },
                },
            },
            ["Timed Sine"] = {
                aa = { antiBrute = true, abMode = "Flip + vary", abReset = 8, hysteresis = 3 },
                states = {
                    Global = { pitchMode = "Fixed", pitchA = -89, yawBase = "at_targets", yawOffset = 180,
                        yawMode = "Sine", yawAmp = 25, sineHz = 3,
                        desyncMode = "Limits", left = 86, right = 86, inverter = "Timed", invMs = 150, invRand = 10,
                        freestanding = false, fakeLag = true, lagLimit = 14, lagVar = 20 },
                    Standing = { enabled = true, yawMode = "Sine", yawAmp = 18, sineHz = 2,
                        inverter = "Timed", invMs = 220, invRand = 15, freestanding = true },
                    Air = { enabled = true, yawMode = "Sine", yawAmp = 35, sineHz = 5,
                        inverter = "Timed", invMs = 90, invRand = 20,
                        defensive = withDef("Charged", { cooldown = 48, duration = 5 }) },
                    ["Air crouch"] = { enabled = true, yawMode = "Sine", yawAmp = 30, sineHz = 5,
                        inverter = "Timed", invMs = 90, invRand = 20,
                        defensive = withDef("Charged", { cooldown = 48, duration = 5 }) },
                },
            },
            ["Meta 86"] = {
                states = {
                    Global = { pitchMode = "Fixed", pitchA = -89, yawBase = "at_targets", yawMode = "Center", yawAmp = 26,
                        rollMode = "Opposite Inv", rollAmount = 100,
                        desyncMode = "Limits", left = 86, right = 86, inverter = "Alternate",
                        freestanding = true, fakeLag = true, lagLimit = 14 },
                },
            },
            ["Tank Def"] = {
                states = {
                    Global = { pitchMode = "Fixed", pitchA = -89, yawMode = "5-Way", yawAmp = 42,
                        fakePitchMode = "Jitter", fakePitchA = -70, fakePitchB = 70,
                        defensive = { enabled = true, trigger = "Charged", shift = true } },
                },
            },
        }
        local AA_PRESET_NAMES = { "Aura Jitter", "Timed Sine", "Defensive Peek", "Chaos", "Meta 86", "Tank Def" }
        local selectedPreset = AA_PRESET_NAMES[1]

        local function applyPreset(name)
            local def = AA_PRESETS[name]
            if not def then return end
            local profs = Settings.aa.profiles
            for _, st in ipairs(AA_STATES) do profs[st] = defaultProfile() end
            for st, over in pairs(def.states) do
                if profs[st] then mergeTable(profs[st], cloneTbl(over)) end
            end
            profs.Global.enabled = true
            if def.aa then mergeTable(Settings.aa, def.aa) end
            Settings.aa.enabled = true
            AntiAim.resetAntiBrute()
            editState = "Global"
            W.aaState.set("Global", true)
            syncAll()
            notifyToast("Applied preset: " .. name)
        end

        W.aaPreset = regLoc(sL.dropdown(T("AA preset"), AA_PRESET_NAMES, selectedPreset, function(v) selectedPreset = v end))
        regLoc(sL.button(T("Apply preset"), function() applyPreset(selectedPreset) end))

        local aaSecMode = "Normal"
        sR.dropdown(T("Section"), {"Normal", "Defensive"}, "Normal", function(v) aaSecMode = v; syncAAVis() end)
        W.pPM = regLoc(sR.dropdown(T("AA pitch mode"), AA_PITCH, curProf().pitchMode, function(v) curProf().pitchMode = v; syncAAVis() end))
        W.pPA = regLoc(sR.slider(T("Pitch A"), -89, 89, curProf().pitchA, "°", function(v) curProf().pitchA = v end))
        W.pPB = regLoc(sR.slider(T("Pitch B"), -89, 89, curProf().pitchB, "°", function(v) curProf().pitchB = v end))
        W.pPS = regLoc(sR.slider(T("Pitch step"), 1, 32, curProf().pitchStep, " t", function(v) curProf().pitchStep = v end))
        W.pYB = regLoc(sR.dropdown(T("Yaw base"), AA_YAW_BASE, curProf().yawBase, function(v) curProf().yawBase = v end))
        W.pYO = regLoc(sR.slider(T("Yaw offset"), -180, 180, curProf().yawOffset, "°", function(v) curProf().yawOffset = v end))
        W.pYM = regLoc(sR.dropdown(T("Yaw modifier"), AA_YAW_MOD, curProf().yawMode, function(v) curProf().yawMode = v; syncAAVis() end))
        W.pYSeq = regLoc(sR.textbox(T("Yaw sequence"), "-30, 30, 0", curProf().yawSeq, function(v) curProf().yawSeq = v end))
        W.pSineHz = regLoc(sR.slider(T("Sine frequency"), 1, 20, curProf().sineHz, " Hz", function(v) curProf().sineHz = v end))
        W.pYA = regLoc(sR.slider(T("Yaw amplitude"), 0, 180, curProf().yawAmp, "°", function(v) curProf().yawAmp = v end))
        W.pYS = regLoc(sR.slider(T("Yaw step"), 1, 32, curProf().yawStep, " t", function(v) curProf().yawStep = v end))
        W.pSpin = regLoc(sR.slider(T("Spin speed"), -30, 30, curProf().spinSpeed, "°", function(v) curProf().spinSpeed = v end))
        W.pFree = regLoc(sR.toggle(T("Freestanding (Server)"), curProf().freestanding, function(v) curProf().freestanding = v end))
        W.pRM = regLoc(sR.dropdown(T("Roll mode"), AA_ROLL_MOD, curProf().rollMode, function(v) curProf().rollMode = v; syncAAVis() end))
        W.pRA = regLoc(sR.slider(T("Roll amount"), -100, 100, curProf().rollAmount, "%", function(v) curProf().rollAmount = v end))
        W.pRS = regLoc(sR.slider(T("Roll step"), 1, 32, curProf().rollStep, " t", function(v) curProf().rollStep = v end))
        W.pFPM = regLoc(sR.dropdown(T("Fake Pitch mode"), AA_FAKEPITCH, curProf().fakePitchMode, function(v) curProf().fakePitchMode = v; syncAAVis() end))
        W.pFPA = regLoc(sR.slider(T("Fake Pitch A"), -70, 70, curProf().fakePitchA, "°", function(v) curProf().fakePitchA = v end))
        W.pFPB = regLoc(sR.slider(T("Fake Pitch B"), -70, 70, curProf().fakePitchB, "°", function(v) curProf().fakePitchB = v end))
        W.pFPO = regLoc(sR.slider(T("Fake Pitch offset"), -20, 20, curProf().fakePitchOff, "°", function(v) curProf().fakePitchOff = v end))
        W.pFPS = regLoc(sR.slider(T("Fake Pitch step"), 1, 32, curProf().fakePitchStep, " t", function(v) curProf().fakePitchStep = v end))
        W.pDM = regLoc(sR.dropdown(T("Desync mode"), AA_DESYNC_MOD, curProf().desyncMode, function(v) curProf().desyncMode = v; syncAAVis() end))
        W.pLeft = regLoc(sR.slider(T("Left limit"), 0, 86, curProf().left, "°", function(v) curProf().left = v end))
        W.pRight = regLoc(sR.slider(T("Right limit"), 0, 86, curProf().right, "°", function(v) curProf().right = v end))
        W.pReal = regLoc(sR.slider(T("Real angle"), -86, 86, curProf().real, "°", function(v) curProf().real = v end))
        W.pFake = regLoc(sR.slider(T("Fake angle"), -86, 86, curProf().fake, "°", function(v) curProf().fake = v end))
        W.pInv = regLoc(sR.dropdown(T("Inverter"), AA_INVERTER, curProf().inverter, function(v) curProf().inverter = v end))
        W.pInvS = regLoc(sR.slider(T("Inverter step"), 1, 32, curProf().desyncStep, " t", function(v) curProf().desyncStep = v end))
        W.pInvMs = regLoc(sR.slider(T("Inverter flip"), 30, 1000, curProf().invMs, " ms", function(v) curProf().invMs = v end))
        W.pInvRnd = regLoc(sR.slider(T("Flip randomness"), 0, 50, curProf().invRand, "%", function(v) curProf().invRand = v end))
        W.pLag = regLoc(sR.toggle(T("Fake Lag"), curProf().fakeLag, function(v) curProf().fakeLag = v; syncAAVis() end))
        W.pLagL = regLoc(sR.slider(T("Choke limit"), 0, 14, curProf().lagLimit, " t", function(v) curProf().lagLimit = v end))
        W.pLagV = regLoc(sR.slider(T("Choke variation"), 0, 100, curProf().lagVar, "%", function(v) curProf().lagVar = v end))

        W.dEn = regLoc(sR.toggle(T("Defensive enabled"), curDef().enabled, function(v) curDef().enabled = v end))
        W.dTrig = regLoc(sR.dropdown(T("Def trigger"), DEF_TRIGGERS, curDef().trigger, function(v) curDef().trigger = v end))
        W.dDur = regLoc(sR.slider(T("Def duration"), 1, 16, curDef().duration, " t", function(v) curDef().duration = v end))
        W.dCd = regLoc(sR.slider(T("Def cooldown"), 0, 256, curDef().cooldown, " t", function(v) curDef().cooldown = v end))
        W.dPM = regLoc(sR.dropdown(T("Def pitch mode"), {"Fixed", "Switch", "Random"}, curDef().pitchMode, function(v) curDef().pitchMode = v end))
        W.dYO = regLoc(sR.slider(T("Def yaw offset"), -180, 180, curDef().yawOffset, "°", function(v) curDef().yawOffset = v end))
        W.dYA = regLoc(sR.slider(T("Def yaw amp"), 0, 180, curDef().yawAmp, "°", function(v) curDef().yawAmp = v end))
        W.dSt = regLoc(sR.slider(T("Def step"), 1, 16, curDef().step, " t", function(v) curDef().step = v end))
        W.dRoll = regLoc(sR.slider(T("Def Roll"), -100, 100, curDef().rollAmount, "%", function(v) curDef().rollAmount = v end))
        W.dFP = regLoc(sR.toggle(T("Def Fake Pitch"), curDef().fakePitch, function(v) curDef().fakePitch = v end))
        W.dSh = regLoc(sR.toggle(T("Def DT shift"), curDef().shift, function(v) curDef().shift = v; syncAAVis() end))
        W.dShT = regLoc(sR.slider(T("Def shift ticks"), 1, 14, curDef().shiftTicks, " t", function(v) curDef().shiftTicks = v end))
        W.dFl = regLoc(sR.toggle(T("Def unchoke"), curDef().flush, function(v) curDef().flush = v end))
        W.dTp = regLoc(sR.toggle(T("Def teleport"), curDef().teleport, function(v) curDef().teleport = v end))

        syncAAVis = function()
            local p, d = curProf(), curDef()
            local own = (editState == "Global") or p.enabled
            local isN, isD = own and aaSecMode == "Normal", own and aaSecMode == "Defensive"
            local af = Settings.aa.airFreeze == true
            W.aaOwn.setVisible(editState ~= "Global")
            W.aaAfK.setVisible(af); W.aaAfC.setVisible(af); W.aaAfS.setVisible(af); W.aaAfT.setVisible(af)
            local abOn = Settings.aa.antiBrute == true
            W.aaAbMode.setVisible(abOn); W.aaAbReset.setVisible(abOn)
            local aiOn = Settings.aa.aiAA == true
            W.aaAiHold.setVisible(aiOn); W.aaAiReset.setVisible(aiOn)

            W.pPM.setVisible(isN); W.pPA.setVisible(isN); W.pPB.setVisible(isN and p.pitchMode ~= "Fixed"); W.pPS.setVisible(isN and p.pitchMode ~= "Fixed")
            W.pYB.setVisible(isN); W.pYO.setVisible(isN); W.pYM.setVisible(isN)
            W.pYA.setVisible(isN and p.yawMode ~= "Off" and p.yawMode ~= "Spin" and p.yawMode ~= "Sequence")
            W.pYS.setVisible(isN and p.yawMode ~= "Off" and p.yawMode ~= "Spin" and p.yawMode ~= "Sine")
            W.pSineHz.setVisible(isN and p.yawMode == "Sine")
            W.pSpin.setVisible(isN and p.yawMode == "Spin")
            W.pYSeq.setVisible(isN and p.yawMode == "Sequence")
            W.pFree.setVisible(isN)
            W.pRM.setVisible(isN); W.pRA.setVisible(isN and p.rollMode ~= "Off"); W.pRS.setVisible(isN and (p.rollMode == "Jitter" or p.rollMode == "Sway"))
            W.pFPM.setVisible(isN); W.pFPA.setVisible(isN and (p.fakePitchMode == "Custom" or p.fakePitchMode == "Jitter"))
            W.pFPB.setVisible(isN and p.fakePitchMode == "Jitter"); W.pFPO.setVisible(isN and p.fakePitchMode ~= "Off"); W.pFPS.setVisible(isN and p.fakePitchMode == "Jitter")
            W.pDM.setVisible(isN); W.pLeft.setVisible(isN and p.desyncMode == "Limits"); W.pRight.setVisible(isN and p.desyncMode == "Limits")
            W.pReal.setVisible(isN and p.desyncMode == "Explicit"); W.pFake.setVisible(isN and p.desyncMode == "Explicit")
            W.pInv.setVisible(isN); W.pInvS.setVisible(isN and p.inverter == "Alternate")
            W.pInvMs.setVisible(isN and p.inverter == "Timed"); W.pInvRnd.setVisible(isN and p.inverter == "Timed")
            W.pLag.setVisible(isN); W.pLagL.setVisible(isN and p.fakeLag); W.pLagV.setVisible(isN and p.fakeLag)

            W.dEn.setVisible(isD); W.dTrig.setVisible(isD); W.dDur.setVisible(isD); W.dCd.setVisible(isD)
            W.dPM.setVisible(isD); W.dYO.setVisible(isD); W.dYA.setVisible(isD); W.dSt.setVisible(isD)
            W.dRoll.setVisible(isD); W.dFP.setVisible(isD); W.dSh.setVisible(isD); W.dShT.setVisible(isD and d.shift)
            W.dFl.setVisible(isD); W.dTp.setVisible(isD)
        end
    end

    do
        local sL = regLoc(tVis.section(T("2D HUD & Overlays"), "Left", 1.0), "2D HUD & Overlays", "setTitle")
        local sR = regLoc(tVis.section(T("3D World & Chams"), "Right", 1.0), "3D World & Chams", "setTitle")

        W.vWm = regLoc(sL.toggle(T("Watermark"), Settings.visuals.watermark, function(v) Settings.visuals.watermark = v end))
        W.vKb = regLoc(sL.toggle(T("Keybind list"), Settings.visuals.keybinds, function(v) Settings.visuals.keybinds = v end))
        W.vInd = regLoc(sL.toggle(T("Crosshair indicators"), Settings.visuals.indicators, function(v) Settings.visuals.indicators = v end))
        W.vArr = regLoc(sL.toggle(T("AA Arrows"), Settings.visuals.arrows, function(v) Settings.visuals.arrows = v end))
        W.vPeek = regLoc(sL.toggle(T("Server Peek Warning"), Settings.visuals.peekBanner, function(v) Settings.visuals.peekBanner = v end))
        W.vHm = regLoc(sL.toggle(T("Hitmarker"), Settings.visuals.hitmarker, function(v) Settings.visuals.hitmarker = v end))
        W.vLog = regLoc(sL.toggle(T("Hit/Miss logs"), Settings.visuals.logs, function(v) Settings.visuals.logs = v end))
        W.vScope = regLoc(sL.toggle(T("Custom Gradient Scope"), Settings.visuals.customScope, function(v) Settings.visuals.customScope = v end))
        W.vAspect = regLoc(sL.slider(T("Aspect ratio"), 40, 100, Settings.visuals.aspect, "%", function(v) Settings.visuals.aspect = v end))
        W.vAspectPreset = regLoc(sL.dropdown(T("Aspect preset"), { "Off", "16:10", "4:3", "5:4", "1:1" }, "Off", function(v)
            local map = { Off = 100, ["16:10"] = 90, ["4:3"] = 75, ["5:4"] = 70, ["1:1"] = 56 }
            Settings.visuals.aspect = map[v] or 100
            W.vAspect.set(Settings.visuals.aspect, true)
        end))

        W.v3dT = regLoc(sR.toggle(T("Target 3D box"), Settings.visuals.r3dTarget, function(v) Settings.visuals.r3dTarget = v end))
        W.v3dSh = regLoc(sR.toggle(T("3D Server Head & Angles"), Settings.visuals.r3dServerHead, function(v) Settings.visuals.r3dServerHead = v end))
        W.v3dL = regLoc(sR.toggle(T("Shot 3D tracers"), Settings.visuals.r3dTracers, function(v) Settings.visuals.r3dTracers = v end))
        W.v3dM = regLoc(sR.toggle(T("Show miss 3D"), Settings.visuals.r3dMissTracers, function(v) Settings.visuals.r3dMissTracers = v end))
        W.v3dR = regLoc(sR.toggle(T("Impact 3D rings"), Settings.visuals.r3dRings, function(v) Settings.visuals.r3dRings = v end))
        W.v3dP = regLoc(sR.toggle(T("Enemy path predict"), Settings.visuals.r3dPred, function(v) Settings.visuals.r3dPred = v end))
        W.vPT = regLoc(sR.slider(T("Predict ticks"), 4, 32, Settings.visuals.predTicks, " t", function(v) Settings.visuals.predTicks = v end))
        W.vChEn = regLoc(sR.toggle(T("Enemy Chams"), Settings.visuals.chams, function(v) Settings.visuals.chams = v; syncVisVis() end))
        W.vChMat = regLoc(sR.dropdown(T("Chams material"), CHAM_MATS, Settings.visuals.chamsMat, function(v) Settings.visuals.chamsMat = v end))
        W.vChVis = regLoc(sR.dropdown(T("Visible color"), CHAM_COLOR_NAMES, Settings.visuals.chamsVis, function(v) Settings.visuals.chamsVis = v end))
        W.vChVisT = regLoc(sR.slider(T("Visible alpha"), 0, 95, Settings.visuals.chamsVisTrans, "%", function(v) Settings.visuals.chamsVisTrans = v end))
        W.vChOcc = regLoc(sR.dropdown(T("Chams occluded"), CHAM_MATS, Settings.visuals.chamsOccMat, function(v) Settings.visuals.chamsOccMat = v end))
        W.vChOccC = regLoc(sR.dropdown(T("Occluded color"), CHAM_COLOR_NAMES, Settings.visuals.chamsOccCol, function(v) Settings.visuals.chamsOccCol = v end))
        W.vChOccT = regLoc(sR.slider(T("Occluded alpha"), 0, 95, Settings.visuals.chamsOccTrans, "%", function(v) Settings.visuals.chamsOccTrans = v end))
        W.vChPal = regLoc(sR.dropdown(T("Shader palette"), CHAM_PALETTES, Settings.visuals.chamsPalette, function(v) Settings.visuals.chamsPalette = v end))
        W.vChHp = regLoc(sR.toggle(T("Health color chams"), Settings.visuals.chamsHealth, function(v) Settings.visuals.chamsHealth = v; syncVisVis() end))
        W.vChPl = regLoc(sR.toggle(T("Priority / Whitelist"), Settings.visuals.chamsPlist, function(v) Settings.visuals.chamsPlist = v end))
        W.vChHit = regLoc(sR.toggle(T("Hit/Miss reactive chams"), Settings.visuals.hitChams, function(v) Settings.visuals.hitChams = v end))

        W.vLChEn = regLoc(sR.toggle(T("Local Chams"), Settings.visuals.localChams, function(v) Settings.visuals.localChams = v; syncVisVis() end))
        W.vLChMat = regLoc(sR.dropdown(T("Local material"), CHAM_MATS, Settings.visuals.localChamsMat, function(v) Settings.visuals.localChamsMat = v end))
        W.vLChCol = regLoc(sR.dropdown(T("Local color"), CHAM_COLOR_NAMES, Settings.visuals.localChamsCol, function(v) Settings.visuals.localChamsCol = v end))
        W.vLChTr = regLoc(sR.slider(T("Local alpha"), 0, 95, Settings.visuals.localChamsTrans, "%", function(v) Settings.visuals.localChamsTrans = v end))
        W.vLChDef = regLoc(sR.toggle(T("Defensive reactive chams"), Settings.visuals.defChams, function(v) Settings.visuals.defChams = v end))

        W.vLpEn = regLoc(sR.toggle(T("Local Particles"), Settings.visuals.localParticles, function(v) Settings.visuals.localParticles = v; syncVisVis() end))
        W.vLpSt = regLoc(sR.dropdown(T("Particle style"), LOCAL_PART_STYLES, Settings.visuals.localPartStyle, function(v) Settings.visuals.localPartStyle = v end))
        W.vLpCol = regLoc(sR.dropdown(T("Particle color"), PARTICLE_COLORS, Settings.visuals.localPartColor, function(v) Settings.visuals.localPartColor = v end))
        W.vLpCnt = regLoc(sR.slider(T("Particle count"), 6, 32, Settings.visuals.localPartCount, "", function(v) Settings.visuals.localPartCount = v end))
        W.vLpRad = regLoc(sR.slider(T("Particle radius"), 2, 10, Settings.visuals.localPartRadius, " st", function(v) Settings.visuals.localPartRadius = v end))

        W.vHpEn = regLoc(sR.toggle(T("Hit Particles"), Settings.visuals.hitParticles, function(v) Settings.visuals.hitParticles = v; syncVisVis() end))
        W.vHpSt = regLoc(sR.dropdown(T("Hit particle style"), HIT_PART_STYLES, Settings.visuals.hitPartStyle, function(v) Settings.visuals.hitPartStyle = v end))
        W.vHpCol = regLoc(sR.dropdown(T("Hit particle color"), PARTICLE_COLORS, Settings.visuals.hitPartColor, function(v) Settings.visuals.hitPartColor = v end))
        W.vHpCnt = regLoc(sR.slider(T("Hit particle count"), 6, 28, Settings.visuals.hitPartCount, "", function(v) Settings.visuals.hitPartCount = v end))

        W.vWEn = regLoc(sR.toggle(T("Back Wings"), Settings.visuals.wings, function(v) Settings.visuals.wings = v; syncVisVis() end))
        W.vWSt = regLoc(sR.dropdown(T("Wing style"), WING_STYLES, Settings.visuals.wingStyle, function(v) Settings.visuals.wingStyle = v end))
        W.vWCol = regLoc(sR.dropdown(T("Wing color"), PARTICLE_COLORS, Settings.visuals.wingColor, function(v) Settings.visuals.wingColor = v end))
        W.vWSc = regLoc(sR.slider(T("Wing size"), 50, 180, Settings.visuals.wingScale, "%", function(v) Settings.visuals.wingScale = v end))
        W.vWSpd = regLoc(sR.slider(T("Flap speed"), 0, 250, Settings.visuals.wingSpeed, "%", function(v) Settings.visuals.wingSpeed = v end))
        W.vWOut = regLoc(sR.toggle(T("Wing outline"), Settings.visuals.wingOutline, function(v) Settings.visuals.wingOutline = v end))
        W.vChinaHat = regLoc(sR.toggle(T("China Hat"), Settings.visuals.chinaHat, function(v)
            Settings.visuals.chinaHat = v
            syncVisVis()
        end))
        W.vChinaHatColor = regLoc(sR.dropdown(T("China Hat color"), CHINA_HAT_COLORS, Settings.visuals.chinaHatColor, function(v)
            Settings.visuals.chinaHatColor = v
        end))

        W.vJetEn = regLoc(sR.toggle(T("Jetpack"), Settings.visuals.jetpack, function(v) Settings.visuals.jetpack = v; syncVisVis() end))
        W.vJetSc = regLoc(sR.slider(T("Jetpack size"), 50, 160, Settings.visuals.jetScale, "%", function(v) Settings.visuals.jetScale = v end))
        W.vJetFl = regLoc(sR.dropdown(T("Flame color"), JET_FLAMES, Settings.visuals.jetFlame, function(v) Settings.visuals.jetFlame = v end))

        W.vTrEn = regLoc(sR.toggle(T("Trail"), Settings.visuals.trail, function(v) Settings.visuals.trail = v; syncVisVis() end))
        W.vTrCol = regLoc(sR.dropdown(T("Trail color"), PARTICLE_COLORS, Settings.visuals.trailColor, function(v) Settings.visuals.trailColor = v end))
        W.vTrPos = regLoc(sR.dropdown(T("Trail position"), TRAIL_POS, Settings.visuals.trailPos, function(v) Settings.visuals.trailPos = v end))
        W.vTrLife = regLoc(sR.slider(T("Trail length"), 20, 250, Settings.visuals.trailLife, "", function(v) Settings.visuals.trailLife = v end))
        W.vTrW = regLoc(sR.slider(T("Trail width"), 1, 8, Settings.visuals.trailWidth, "px", function(v) Settings.visuals.trailWidth = v end))

        W.vKfEn = regLoc(sR.toggle(T("Kill effects"), Settings.visuals.killFx, function(v) Settings.visuals.killFx = v; syncVisVis() end))
        W.vKfSt = regLoc(sR.dropdown(T("Kill effect style"), KILL_FX_STYLES, Settings.visuals.killFxStyle, function(v) Settings.visuals.killFxStyle = v end))
        W.vKfCol = regLoc(sR.dropdown(T("Kill effect color"), PARTICLE_COLORS, Settings.visuals.killFxColor, function(v) Settings.visuals.killFxColor = v end))
        W.vKfFl = regLoc(sR.toggle(T("Kill screen flash"), Settings.visuals.killFxFlash, function(v) Settings.visuals.killFxFlash = v end))
        W.vKfSnd = regLoc(sR.toggle(T("Kill sound"), Settings.visuals.killFxSound, function(v) Settings.visuals.killFxSound = v end))

        local sVm = regLoc(tVis.section(T("Viewmodel Chams"), "Left"), "Viewmodel Chams", "setTitle")
        W.vVmEn = regLoc(sVm.toggle(T("Enable Viewmodel Chams"), Settings.visuals.viewmodelChams, function(v)
            Settings.visuals.viewmodelChams = v
            if not v then Visuals.clearViewmodelChams() end
            syncVisVis()
        end))
        W.vVmArms = regLoc(sVm.dropdown(T("Arms color"), VIEWMODEL_COLORS, Settings.visuals.viewmodelArmsColor, function(v)
            Settings.visuals.viewmodelArmsColor = v
        end))
        W.vVmWeapon = regLoc(sVm.dropdown(T("Weapon color"), VIEWMODEL_COLORS, Settings.visuals.viewmodelWeaponColor, function(v)
            Settings.visuals.viewmodelWeaponColor = v
        end))
        W.vVmMaterial = regLoc(sVm.dropdown(T("Viewmodel material"), VIEWMODEL_MATERIALS, Settings.visuals.viewmodelMaterial, function(v)
            Settings.visuals.viewmodelMaterial = v
        end))
        W.vVmName = regLoc(sVm.textbox(T("Viewmodel name"), "Viewmodel", Settings.visuals.viewmodelName, function(v)
            Settings.visuals.viewmodelName = v
        end))
    end

    syncVisVis = function()
        local v = Settings.visuals
        local ec = v.chams == true
        local lc = v.localChams == true
        local lp = v.localParticles == true
        local hp = v.hitParticles == true
        local wg = v.wings == true
        W.vChMat.setVisible(ec)
        W.vChVis.setVisible(ec and not v.chamsHealth)
        W.vChVisT.setVisible(ec)
        W.vChOcc.setVisible(ec)
        W.vChOccC.setVisible(ec)
        W.vChOccT.setVisible(ec)
        W.vChPal.setVisible(ec and #CHAM_PALETTES > 1)
        W.vChHp.setVisible(ec)
        W.vChPl.setVisible(ec)
        W.vLChMat.setVisible(lc)
        W.vLChCol.setVisible(lc)
        W.vLChTr.setVisible(lc)
        W.vLChDef.setVisible(lc)
        W.vVmArms.setVisible(v.viewmodelChams)
        W.vVmWeapon.setVisible(v.viewmodelChams)
        W.vVmMaterial.setVisible(v.viewmodelChams)
        W.vVmName.setVisible(v.viewmodelChams)
        W.vLpSt.setVisible(lp)
        W.vLpCol.setVisible(lp)
        W.vLpCnt.setVisible(lp)
        W.vLpRad.setVisible(lp)
        W.vHpSt.setVisible(hp)
        W.vHpCol.setVisible(hp)
        W.vHpCnt.setVisible(hp)
        W.vWSt.setVisible(wg)
        W.vWCol.setVisible(wg)
        W.vWSc.setVisible(wg)
        W.vWSpd.setVisible(wg)
        W.vWOut.setVisible(wg)
        W.vChinaHatColor.setVisible(v.chinaHat)
        local jp, tr = v.jetpack == true, v.trail == true
        W.vJetSc.setVisible(jp); W.vJetFl.setVisible(jp)
        W.vTrCol.setVisible(tr); W.vTrPos.setVisible(tr); W.vTrLife.setVisible(tr); W.vTrW.setVisible(tr)
        local kf = v.killFx == true
        W.vKfSt.setVisible(kf); W.vKfCol.setVisible(kf); W.vKfFl.setVisible(kf); W.vKfSnd.setVisible(kf)
    end

    do
        local sL = regLoc(tMsc.section(T("Audio & Chat"), "Left", 1.0), "Audio & Chat", "setTitle")
        local sR = regLoc(tMsc.section(T("Clantag & Theme"), "Right", 1.0), "Clantag & Theme", "setTitle")

        local function makeHitOpts()
            local opts = { "Custom" }
            local src = AudioChat.workingPresets or SOUND_PRESETS
            for i = 1, #src do opts[#opts + 1] = src[i] end
            return opts
        end
        local hsOpts = makeHitOpts()

        W.mHitEn = regLoc(sL.toggle(T("Override Hitsound"), Settings.misc.overrideHitSnd, function(v) Settings.misc.overrideHitSnd = v; AudioChat.applySounds() end))
        W.mHitPre = regLoc(sL.dropdown(T("Hitsound preset"), hsOpts, Settings.misc.hitPreset, function(v) Settings.misc.hitPreset = v; AudioChat.applySounds() end))
        W.mHitId = regLoc(sL.textbox(T("Custom Sound ID"), "5633695679", Settings.misc.hitCustomId, function(v) Settings.misc.hitCustomId = v; AudioChat.applySounds() end))
        W.mHitVol = regLoc(sL.slider(T("Hitsound volume"), 10, 300, Settings.misc.hitVol, "%", function(v) Settings.misc.hitVol = v; AudioChat.applySounds() end))
        W.mHitPit = regLoc(sL.slider(T("Hitsound pitch"), 50, 200, Settings.misc.hitPitch, "%", function(v) Settings.misc.hitPitch = v; AudioChat.applySounds() end))
        regLoc(sL.button(T("Test Hitsound"), function()
            AudioChat.testHitsound()
        end))
        W.mKillEn = regLoc(sL.toggle(T("Override Killsound"), Settings.misc.overrideKillSnd, function(v) Settings.misc.overrideKillSnd = v; AudioChat.applySounds() end))
        W.mKillPre = regLoc(sL.dropdown(T("Killsound preset"), AudioChat.workingPresets or SOUND_PRESETS, Settings.misc.killPreset, function(v) Settings.misc.killPreset = v; AudioChat.applySounds() end))
        AudioChat.onPresetsProbed = function()
            if not alive then return end
            W.mHitPre.setOptions(makeHitOpts(), Settings.misc.hitPreset)
            W.mKillPre.setOptions(AudioChat.workingPresets or SOUND_PRESETS, Settings.misc.killPreset)
        end
        W.mKillVol = regLoc(sL.slider(T("Killsound volume"), 10, 300, Settings.misc.killVol, "%", function(v) Settings.misc.killVol = v; AudioChat.applySounds() end))
        W.mSpat = regLoc(sL.toggle(T("3D Spatial Hit sound"), Settings.misc.spatialHitSnd, function(v) Settings.misc.spatialHitSnd = v end))
        W.mKsay = regLoc(sL.toggle(T("Kill Say"), Settings.misc.killSay, function(v) Settings.misc.killSay = v end))
        W.mCmds = regLoc(sL.toggle(T("Chat commands (!stats)"), Settings.misc.chatCmds, function(v) Settings.misc.chatCmds = v end))
        W.mNc = regLoc(sL.toggle(T("Noclip"), Settings.misc.noclip, function(v) Settings.misc.noclip = v end))
        W.mNcK = regLoc(sL.keybind(T("Noclip key"), Settings.misc.noclipKey, function(k) Settings.misc.noclipKey = k end))
        W.mNcM = regLoc(sL.dropdown(T("Noclip key mode"), {"Toggle", "Hold"}, Settings.misc.noclipMode, function(v) Settings.misc.noclipMode = v end))

        W.mCtEn = regLoc(sR.toggle(T("Enable Clantag"), Settings.misc.clantag, function(v) Settings.misc.clantag = v; AudioChat.applyClantag() end))
        W.mCtPre = regLoc(sR.dropdown(T("Clantag preset"), CLANTAG_PRESETS, Settings.misc.clantagPreset, function(v) Settings.misc.clantagPreset = v; AudioChat.applyClantag() end))
        W.mCtCus = regLoc(sR.textbox(T("Custom clantag"), "aura.lua", Settings.misc.clantagCustom, function(v) Settings.misc.clantagCustom = v; AudioChat.applyClantag() end))
        W.mCtAnim = regLoc(sR.dropdown(T("Clantag animation"), CLANTAG_ANIMS, Settings.misc.clantagAnim, function(v) Settings.misc.clantagAnim = v; AudioChat.applyClantag() end))
        W.mCtSpd = regLoc(sR.slider(T("Clantag speed"), 100, 1000, Settings.misc.clantagSpeed, " ms", function(v) Settings.misc.clantagSpeed = v; AudioChat.applyClantag() end))
        W.mPerfMode = regLoc(sR.toggle(T("Performance mode"), Settings.misc.perfMode, function(v) Settings.misc.perfMode = v end))
        W.mAutoPerf = regLoc(sR.toggle(T("Auto performance mode"), Settings.misc.autoPerf, function(v) Settings.misc.autoPerf = v end))
        W.mClear3d = regLoc(sR.toggle(T("Clear 3D every frame"), Settings.misc.clear3d, function(v) Settings.misc.clear3d = v end))
        W.mPerf = sR.label("")
        W.mPerf2 = sR.label("")
        W.mPerf3 = sR.label("")
        W.mPerf4 = sR.label("")
        W.mPerf5 = sR.label("")

        regLoc(sR.dropdown(T("Language"), {"Русский", "English"}, isRu() and "Русский" or "English", function(v)
            ConfigMgr.prefs.lang = (v == "Русский") and "ru" or "en"
            ConfigMgr.savePrefs()
            applyLangAndAccent()
        end))
        regLoc(sR.dropdown(T("Accent color"), ACCENT_NAMES, ConfigMgr.prefs.accent, function(v)
            ConfigMgr.prefs.accent = v
            ConfigMgr.savePrefs()
            applyLangAndAccent()
        end))
        regLoc(sR.keybind(T("Menu toggle key"), ConfigMgr.prefs.menuKey, function(k)
            ConfigMgr.prefs.menuKey = ui.setToggleKey(k)
            ConfigMgr.savePrefs()
        end, true))
    end

    do
        local sL = regLoc(tCfg.section(T("Cloud Configs"), "Left", 1.0), "Cloud Configs", "setTitle")

        W.cStatus = sL.label(displayMessage(ConfigMgr.status))
        W.cCloud = sL.label(displayMessage(ConfigMgr.cloudStatus))
        W.cAuto = sL.label("Autoload: " .. tostring(ConfigMgr.library.autoload or "none"))
        W.cPick = regLoc(sL.dropdown(T("Saved configs"), ConfigMgr.list(), selectedCfg, function(v)
            if not ConfigMgr.library.sets[v] then return end
            selectedCfg = v
            W.cName.set(v, true)
        end, true))
        W.cName = regLoc(sL.textbox(T("Config name"), "Default", selectedCfg or "Default"))

        local function applyLoaded(nextCfg)
            Settings = nextCfg
            Resolver.clear()
            AntiAim.release()
            RageCtrl.resetToggles()
            RageCtrl.stop()
            AudioChat.applySounds()
            AudioChat.applyClantag()
            syncAll()
            refreshCfgUI()
        end

        ConfigMgr.onCloudUpdated = function(autoApplied)
            if autoApplied then
                applyLoaded(Settings)
                notifyToast("Cloud autoload: " .. tostring(ConfigMgr.library.autoload))
            else
                refreshCfgUI()
            end
        end

        regLoc(sL.button(T("Save"), function()
            local ok, msg = ConfigMgr.save(W.cName.get())
            if ok then selectedCfg = trimStr(W.cName.get()) end
            refreshCfgUI(); notifyToast(msg)
        end))
        regLoc(sL.button(T("Load"), function()
            local ok, res = ConfigMgr.load(selectedCfg)
            if ok then applyLoaded(res); notifyToast(ConfigMgr.status) else notifyToast(res) end
        end))
        regLoc(sL.button(T("Toggle Autoload"), function()
            local _, msg = ConfigMgr.toggleAutoload(selectedCfg)
            refreshCfgUI(); notifyToast(msg)
        end))
        regLoc(sL.button(T("Delete"), function()
            local ok, msg = ConfigMgr.delete(selectedCfg)
            if ok then
                selectedCfg = ConfigMgr.list()[1]
                W.cName.set(selectedCfg or "", true)
            end
            refreshCfgUI(); notifyToast(msg)
        end))
        regLoc(sL.button(T("Sync from Cloud"), function()
            ConfigMgr.cloudLoad(false)
            refreshCfgUI()
            notifyToast("Syncing cloud configs...")
        end))
        W.cCode = regLoc(sL.textbox(T("Config code"), "AU1:...", ""))
        regLoc(sL.button(T("Export code"), function()
            local code = ConfigMgr.exportCode(selectedCfg, Settings)
            if code then
                W.cCode.set(code, true)
                notifyToast("Code exported")
            else
                notifyToast("Export failed")
            end
        end))
        regLoc(sL.button(T("Import code"), function()
            local ok, msg, nm = ConfigMgr.importAsNew(W.cCode.get())
            if ok then
                selectedCfg = nm
                W.cName.set(nm, true)
            end
            refreshCfgUI(); notifyToast(msg)
        end))
    end

    refreshCfgUI = function()
        local list = ConfigMgr.list()
        if not selectedCfg or not ConfigMgr.library.sets[selectedCfg] then selectedCfg = list[1] end
        W.cPick.setOptions(#list > 0 and list or {"(empty)"}, selectedCfg or "(empty)")
        W.cStatus.set(displayMessage(ConfigMgr.status))
        W.cCloud.set(displayMessage(ConfigMgr.cloudStatus))
        W.cAuto.set("Autoload: " .. tostring(ConfigMgr.library.autoload or "none"))
    end

    syncRageVis = function()
        local r = Settings.rage
        local on = r.enabled == true
        W.rgDmgK.setVisible(on); W.rgDmgM.setVisible(on); W.rgDmgV.setVisible(on)
        W.rgAir.setVisible(on); W.rgAirD.setVisible(on and r.airOverride); W.rgAirH.setVisible(on and r.airOverride)
        W.rgLethal.setVisible(on); W.rgLethalH.setVisible(on and r.lethalBaim)
        W.rgBaimK.setVisible(on); W.rgBaimM.setVisible(on)
        W.rgSafeK.setVisible(on); W.rgSafeM.setVisible(on)
        W.rgWb.setVisible(on); W.rgWbD.setVisible(on and r.wallbangGate)
        W.rgWbL.setVisible(on and r.wallbangGate); W.rgWbO.setVisible(on and r.wallbangGate); W.rgWbH.setVisible(on and r.wallbangGate)
        local pk = on and r.aiPeek == true
        W.pkEn.setVisible(on)
        W.pkKey.setVisible(pk); W.pkRange.setVisible(pk); W.pkPts.setVisible(pk); W.pkDmg.setVisible(pk)
        W.pkBody.setVisible(pk); W.pkDT.setVisible(pk); W.pkRet.setVisible(pk); W.pkShow.setVisible(pk)
    end

    syncAll = function()
        local r = Settings.resolver
        W.rEn.set(r.enabled, true); W.rMode.set(r.mode, true); W.rPitch.set(r.pitchMode, true)
        W.rBaimAfter.set(r.baimAfter, true); W.rCycleAfter.set(r.cycleAfter, true)
        W.rSafe.set(r.safePoints, true); W.rDefHold.set(r.defensiveHold, true); W.rDtHold.set(r.dtHold, true); W.rMem.set(r.memorySec, true)

        local rg = Settings.rage
        W.rgEn.set(rg.enabled, true); W.rgDmgK.set(rg.minDmgKey, true); W.rgDmgM.set(rg.minDmgMode, true); W.rgDmgV.set(rg.minDmgVal, true)
        W.rgAir.set(rg.airOverride, true); W.rgAirD.set(rg.airDmg, true); W.rgAirH.set(rg.airHc, true)
        W.rgLethal.set(rg.lethalBaim, true); W.rgLethalH.set(rg.lethalHp, true)
        W.rgBaimK.set(rg.forceBaimKey, true); W.rgBaimM.set(rg.forceBaimMode, true)
        W.rgSafeK.set(rg.forceSafeKey, true); W.rgSafeM.set(rg.forceSafeMode, true)
        W.rgWb.set(rg.wallbangGate, true); W.rgWbD.set(rg.minWallbangDmg, true)
        W.rgWbL.set(rg.wbLethal, true); W.rgWbO.set(rg.wbOnlyLethal, true); W.rgWbH.set(rg.wbHc, true)
        W.pkEn.set(rg.aiPeek, true); W.pkKey.set(rg.aiPeekKey, true); W.pkRange.set(rg.aiPeekRange, true)
        W.pkPts.set(rg.aiPeekPoints, true); W.pkDmg.set(rg.aiPeekMinDmg, true); W.pkBody.set(rg.aiPeekBody, true)
        W.pkDT.set(rg.aiPeekDT, true); W.pkRet.set(rg.aiPeekReturnMs, true); W.pkShow.set(rg.aiPeekShow, true)

        local a, p, d = Settings.aa, curProf(), curDef()
        W.aaEn.set(a.enabled, true); W.aaOwn.set(p.enabled, true)
        W.aaSlow.set(a.slowSpeed, true); W.aaHyst.set(a.hysteresis, true)
        W.aaFake.set(a.showFake, true); W.aaMan.set(a.respectManual, true)
        W.aaManL.set(a.manualLeftKey, true); W.aaManR.set(a.manualRightKey, true); W.aaManB.set(a.manualBackKey, true); W.aaDefK.set(a.defensiveKey, true)
        W.aaAf.set(a.airFreeze, true); W.aaAfK.set(a.airFreezeKey, true); W.aaAfC.set(a.airFreezeChoke, true)
        W.aaAfS.set(a.airFreezeShift, true); W.aaAfT.set(a.airFreezeTeleport, true)
        W.aaAb.set(a.antiBrute, true); W.aaAbMode.set(a.abMode, true); W.aaAbReset.set(a.abReset, true)
        W.aaAi.set(a.aiAA, true); W.aaAiHold.set(a.aiHold, true); W.aaAntiRes.set(a.antiRes, true); W.aaAntiResSides.set(a.antiResSides, true)

        W.pPM.set(p.pitchMode, true); W.pPA.set(p.pitchA, true); W.pPB.set(p.pitchB, true); W.pPS.set(p.pitchStep, true)
        W.pYB.set(p.yawBase, true); W.pYO.set(p.yawOffset, true); W.pYM.set(p.yawMode, true)
        W.pYA.set(p.yawAmp, true); W.pYS.set(p.yawStep, true); W.pSpin.set(p.spinSpeed, true); W.pYSeq.set(p.yawSeq, true)
        W.pFree.set(p.freestanding, true); W.pRM.set(p.rollMode, true); W.pRA.set(p.rollAmount, true); W.pRS.set(p.rollStep, true)
        W.pFPM.set(p.fakePitchMode, true); W.pFPA.set(p.fakePitchA, true); W.pFPB.set(p.fakePitchB, true)
        W.pFPO.set(p.fakePitchOff, true); W.pFPS.set(p.fakePitchStep, true)
        W.pDM.set(p.desyncMode, true); W.pLeft.set(p.left, true); W.pRight.set(p.right, true)
        W.pReal.set(p.real, true); W.pFake.set(p.fake, true); W.pInv.set(p.inverter, true); W.pInvS.set(p.desyncStep, true)
        W.pInvMs.set(p.invMs, true); W.pInvRnd.set(p.invRand, true); W.pSineHz.set(p.sineHz, true)
        W.pLag.set(p.fakeLag, true); W.pLagL.set(p.lagLimit, true); W.pLagV.set(p.lagVar, true)

        W.dEn.set(d.enabled, true); W.dTrig.set(d.trigger, true); W.dDur.set(d.duration, true); W.dCd.set(d.cooldown, true)
        W.dPM.set(d.pitchMode, true); W.dYO.set(d.yawOffset, true); W.dYA.set(d.yawAmp, true); W.dSt.set(d.step, true)
        W.dRoll.set(d.rollAmount, true); W.dFP.set(d.fakePitch, true); W.dSh.set(d.shift, true); W.dShT.set(d.shiftTicks, true)
        W.dFl.set(d.flush, true); W.dTp.set(d.teleport, true)

        local v = Settings.visuals
        W.vWm.set(v.watermark, true); W.vKb.set(v.keybinds, true); W.vInd.set(v.indicators, true); W.vArr.set(v.arrows, true)
        W.vPeek.set(v.peekBanner, true); W.vHm.set(v.hitmarker, true); W.vLog.set(v.logs, true)
        W.vScope.set(v.customScope, true)
        W.vAspect.set(v.aspect, true)
        W.v3dT.set(v.r3dTarget, true); W.v3dSh.set(v.r3dServerHead, true); W.v3dL.set(v.r3dTracers, true); W.v3dM.set(v.r3dMissTracers, true)
        W.v3dR.set(v.r3dRings, true); W.v3dP.set(v.r3dPred, true); W.vPT.set(v.predTicks, true)
        W.vChEn.set(v.chams, true); W.vChMat.set(v.chamsMat, true); W.vChVis.set(v.chamsVis, true); W.vChVisT.set(v.chamsVisTrans, true)
        W.vChOcc.set(v.chamsOccMat, true); W.vChOccC.set(v.chamsOccCol, true); W.vChOccT.set(v.chamsOccTrans, true)
        W.vChPal.set(v.chamsPalette, true); W.vChHp.set(v.chamsHealth, true); W.vChPl.set(v.chamsPlist, true); W.vChHit.set(v.hitChams, true)
        W.vLChEn.set(v.localChams, true); W.vLChMat.set(v.localChamsMat, true); W.vLChCol.set(v.localChamsCol, true)
        W.vLChTr.set(v.localChamsTrans, true); W.vLChDef.set(v.defChams, true)
        W.vVmEn.set(v.viewmodelChams, true); W.vVmArms.set(v.viewmodelArmsColor, true); W.vVmWeapon.set(v.viewmodelWeaponColor, true)
        W.vVmMaterial.set(v.viewmodelMaterial, true); W.vVmName.set(v.viewmodelName, true)
        W.vLpEn.set(v.localParticles, true); W.vLpSt.set(v.localPartStyle, true); W.vLpCol.set(v.localPartColor, true)
        W.vLpCnt.set(v.localPartCount, true); W.vLpRad.set(v.localPartRadius, true)
        W.vHpEn.set(v.hitParticles, true); W.vHpSt.set(v.hitPartStyle, true); W.vHpCol.set(v.hitPartColor, true); W.vHpCnt.set(v.hitPartCount, true)
        W.vWEn.set(v.wings, true); W.vWSt.set(v.wingStyle, true); W.vWCol.set(v.wingColor, true)
        W.vWSc.set(v.wingScale, true); W.vWSpd.set(v.wingSpeed, true); W.vWOut.set(v.wingOutline, true)
        W.vChinaHat.set(v.chinaHat, true); W.vChinaHatColor.set(v.chinaHatColor, true)
        W.vJetEn.set(v.jetpack, true); W.vJetSc.set(v.jetScale, true); W.vJetFl.set(v.jetFlame, true)
        W.vTrEn.set(v.trail, true); W.vTrCol.set(v.trailColor, true); W.vTrPos.set(v.trailPos, true)
        W.vTrLife.set(v.trailLife, true); W.vTrW.set(v.trailWidth, true)
        W.vKfEn.set(v.killFx, true); W.vKfSt.set(v.killFxStyle, true); W.vKfCol.set(v.killFxColor, true)
        W.vKfFl.set(v.killFxFlash, true); W.vKfSnd.set(v.killFxSound, true)

        local m = Settings.misc
        W.mHitEn.set(m.overrideHitSnd, true); W.mHitPre.set(m.hitPreset, true); W.mHitId.set(m.hitCustomId, true)
        W.mHitVol.set(m.hitVol, true); W.mHitPit.set(m.hitPitch, true)
        W.mKillEn.set(m.overrideKillSnd, true); W.mKillPre.set(m.killPreset, true); W.mKillVol.set(m.killVol, true)
        W.mSpat.set(m.spatialHitSnd, true); W.mKsay.set(m.killSay, true); W.mCmds.set(m.chatCmds, true)
        W.mNc.set(m.noclip, true); W.mNcK.set(m.noclipKey, true); W.mNcM.set(m.noclipMode, true)
        W.mCtEn.set(m.clantag, true); W.mCtPre.set(m.clantagPreset, true); W.mCtCus.set(m.clantagCustom, true)
        W.mCtAnim.set(m.clantagAnim, true); W.mCtSpd.set(m.clantagSpeed, true)
        W.mPerfMode.set(m.perfMode, true); W.mAutoPerf.set(m.autoPerf, true); W.mClear3d.set(m.clear3d, true)

        syncRageVis(); syncAAVis(); syncVisVis(); refreshCfgUI()
    end

    pcall(function()
        if type(menu) == "table" and type(menu.new_tab) == "function" then
            local mTab = menu.new_tab("Aura", "rbxassetid://10734975692")
            local mSec = mTab:new_section(BUILD_TAG, "Left")
            mSec:new_label("Menu Key: " .. tostring(ConfigMgr.prefs.menuKey))
            mSec:new_button("Open / Close Aura UI", function()
                ui.setOpen(not ui.open)
            end)
        end
    end)

    local function normShot(e, a2, a3)
        if type(e) == "table" then return e end
        return { target = e, hitbox = a2, damage = tonumber(a3), reason = type(a3) == "string" and a3 or nil }
    end

    local aspectConn, aspectBound = nil, false
    local function aspectStep()
        local a = Settings.visuals.aspect
        if not a or a >= 100 or not alive then return end
        local cam = workspace and workspace.CurrentCamera
        if not cam then return end
        local k = math.clamp(a / 100, 0.4, 1)
        cam.CFrame = cam.CFrame * CFrame.new(0, 0, 0, 1, 0, 0, 0, k, 0, 0, 0, 1)
    end
    do
        local rs = Services.RunService
        if rs then
            local okBind = pcall(function()
                rs:BindToRenderStep("AuraAspect", Enum.RenderPriority.Camera.Value + 1, aspectStep)
            end)
            if okBind then
                aspectBound = true
            else
                pcall(function() aspectConn = rs.RenderStepped:Connect(aspectStep) end)
            end
        end
    end

    local function shutdownAll()
        if not alive then return end
        alive = false
        syncCursorUnlock(false)
        pcall(AiPeek.stop)
        pcall(Noclip.stop)
        pcall(AntiAim.aiSave)
        AntiAim.release()
        RageCtrl.stop()
        Resolver.stop()
        Visuals.stop()
        AudioChat.stop()
        ui.destroy()
        if aspectBound and Services.RunService then
            pcall(function() Services.RunService:UnbindFromRenderStep("AuraAspect") end)
        end
        if aspectConn then pcall(function() aspectConn:Disconnect() end) end
    end

    events.on_tick(function()
        if not alive then return end
        beginFrame()
        local t0 = os.clock()
        safeRun("Resolver", Resolver.tick)
        local t1 = os.clock()
        safeRun("Rage", RageCtrl.tick)
        local t2 = os.clock()
        safeRun("AntiAim", AntiAim.tick)
        local t3 = os.clock()
        safeRun("AiPeek", AiPeek.tick)
        safeRun("Noclip", Noclip.tick)
        local t4 = os.clock()
        endFrame()
        Perf.res = Perf.res * 0.95 + (t1 - t0) * 50
        Perf.rage = Perf.rage * 0.95 + (t2 - t1) * 50
        Perf.aa = Perf.aa * 0.95 + (t3 - t2) * 50
        Perf.peek = Perf.peek * 0.95 + (t4 - t3) * 50
        Perf.tick = Perf.tick * 0.95 + (t4 - t0) * 50
        local tickMs = (t4 - t0) * 1000
        if tickMs > Perf.tickPeakCur then Perf.tickPeakCur = tickMs end
    end)

    client.set_event_callback("aim_fire", function(e)
        if not alive or type(e) ~= "table" then return end
        AntiAim.onShot()
        pcall(AiPeek.onShot)
        pcall(Visuals.onFire, e)
        pcall(Resolver.onFire, e)
    end)
    client.set_event_callback("aim_hit", function(e, hb, dmg)
        if not alive then return end
        local ev = normShot(e, hb, dmg)
        pcall(Resolver.onFeedback, ev, true)
        pcall(Visuals.onFeedback, ev, true)
        pcall(AudioChat.onHit, ev)
    end)
    client.set_event_callback("aim_miss", function(e, hb, rsn)
        if not alive then return end
        local ev = normShot(e, hb, rsn)
        pcall(Resolver.onFeedback, ev, false)
        pcall(Visuals.onFeedback, ev, false)
    end)
    local function isLocalRef(ref)
        if ref == nil then return false end
        if ref == localPlayer then return true end
        local myName = (type(client) == "table" and pcall1(client.get_local_player_name)) or (localPlayer and safeGet(localPlayer, "Name"))
        if type(ref) == "number" and type(entity) == "table" and type(entity.get_player_slot) == "function" then
            return ref == pcall1(entity.get_player_slot, localPlayer)
        end
        return myName ~= nil and tostring(safeGet(ref, "Name") or ref) == tostring(myName)
    end

    -- Enemy shot events, if this place sends them: the anti-resolver flips side on each enemy shot
    -- while our head is exposed. Unknown event names are ignored.
    local function onEnemyShot(e)
        if not alive or type(e) ~= "table" then return end
        local shooter = e.attacker or e.shooter or e.player or e.userid or e.entity
        if shooter == nil or isLocalRef(shooter) then return end
        pcall(AntiAim.onEnemyShot)
    end
    for _, evName in ipairs({ "weapon_fire", "bullet_impact" }) do
        pcall(client.set_event_callback, evName, onEnemyShot)
    end

    client.set_event_callback("player_death", function(e)
        if not alive or type(e) ~= "table" then return end
        pcall(AudioChat.onDeath, e)
        if isLocalRef(e.victim) then pcall(AntiAim.onLocalDeath) end
        if isLocalRef(e.attacker) and not isLocalRef(e.victim) and nowTime() - (Visuals.lastKillFxAt or -10) > 0.5 then
            local victim = resolvePlayer(e.victim) or e.victim
            pcall(Visuals.onKill, victim and getHeadOrEyePos(victim) or nil)
        end
    end)
    client.set_event_callback("player_spawn", function(e)
        if not alive or type(e) ~= "table" then return end
        if isLocalRef(e.player) or isLocalRef(e.slot) then pcall(AntiAim.onLocalSpawn) end
    end)
    client.set_event_callback("round_start", function()
        if alive then pcall(AntiAim.onRoundStart) end
    end)
    if type(chat) == "table" and type(chat.on_message) == "function" then
        pcall(chat.on_message, function(sender, text)
            if alive then pcall(AudioChat.onChat, sender, text) end
        end)
    end

    local nextHudInfoAt, nextPlayerListAt = 0, 0
    client.set_event_callback("paint", function()
        if not alive then return end
        beginFrame()
        local t0 = os.clock()
        Visuals.hudAt = nil
        safeRun("Visuals", Visuals.paint)
        if Visuals.hudAt then Perf.hud = Perf.hud * 0.95 + (os.clock() - Visuals.hudAt) * 50 end
        safeRun("AiPeek draw", AiPeek.draw)
        local paintMs = (os.clock() - t0) * 1000
        Perf.paint = Perf.paint * 0.95 + paintMs * 0.05
        if paintMs > Perf.paintPeakCur then Perf.paintPeakCur = paintMs end
        endFrame()
        local t = nowTime()
        if t >= Perf.peakResetAt then
            Perf.peakResetAt = t + 2
            Perf.tickPeak, Perf.paintPeak = Perf.tickPeakCur, Perf.paintPeakCur
            Perf.tickPeakCur, Perf.paintPeakCur = 0, 0
        end
        if t < nextHudInfoAt then return end
        nextHudInfoAt = t + 0.25
        if ui.open then
            syncCursorUnlock(true)
            if t >= nextPlayerListAt then
                nextPlayerListAt = t + 2
                pcall(refreshPlayerList, false)
            end
            W.rStatusLbl.set(Resolver.statusText)
            W.rTargetLbl.set(Resolver.targetText)
            W.rAiLbl.set(Settings.resolver.mode == "AI" and Resolver.ai.summary() or "")
            if Settings.aa.aiAA then
                local aiNow, aiBest1, aiBest2 = AntiAim.aiSummary()
                W.aaAiNow.set(aiNow); W.aaAiBest1.set(aiBest1); W.aaAiBest2.set(aiBest2)
            else
                W.aaAiNow.set(""); W.aaAiBest1.set(""); W.aaAiBest2.set("")
            end
            W.aaAntiResLbl.set((Settings.aa.enabled and AntiAim.antiResOn) and AntiAim.antiResStatus() or "")
            if Settings.rage.aiPeek then
                local peekText = AiPeek.describe()
                if not AiPeek.canMove then peekText = peekText .. " · " .. T("Movement not connected") end
                W.pkStatus.set(peekText)
            else
                W.pkStatus.set("")
            end
            W.mPerf.set(string.format("FPS %d%s · tick %.2f · paint %.2f ms",
                roundInt(Visuals.fps or 0), autoPerf and " (auto)" or "", Perf.tick, Perf.paint))
            W.mPerf2.set(string.format("Peak 2s: tick %.1f · paint %.1f ms", Perf.tickPeak, Perf.paintPeak))
            W.mPerf3.set(string.format("Res %.2f · Rage %.2f · AA %.2f · Peek %.2f", Perf.res, Perf.rage, Perf.aa, Perf.peek))
            W.mPerf4.set(string.format("3D %.2f (%d/%d) · FX %.2f · HUD %.2f",
                Perf.r3d, roundInt(Perf.draws3d), Perf.budget3d, Perf.fx, Perf.hud))
            W.mPerf5.set(string.format("Clear %.2f · Chams %.2f ms", Perf.clear, Perf.chams))
            local benchLines = Resolver.benchLines()
            for i = 1, #W.rBench do W.rBench[i].set(benchLines[i] or "") end
            W.cStatus.set(displayMessage(ConfigMgr.status))
            W.cCloud.set(displayMessage(ConfigMgr.cloudStatus))
            local status = string.format("%s | DT:%d%% | H:%d M:%d | tick %.2fms · frame %.2fms", BUILD_TAG,
                RageCtrl.state.dtPct, Resolver.stats.hits, Resolver.stats.misses, Perf.tick, Perf.paint)
            if Settings.visuals.viewmodelChams and not Visuals.viewmodelFound then
                status = status .. " | " .. T("Viewmodel not found")
            end
            ui.setStatus(status)
        end
    end)

    client.set_event_callback("shutdown", function()
        shutdownAll()
    end)

    AudioChat.applySounds()
    AudioChat.probePresets()
    AudioChat.applyClantag()
    syncAll()
    pcall(refreshPlayerList, true)
    applyLangAndAccent()
    ConfigMgr.cloudLoad(true)
    notifyToast("Loaded " .. BUILD_TAG)
end

