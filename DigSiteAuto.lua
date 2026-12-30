-- DigSite Auto (WindUI) - Pet Multiverse, all-in-one
-- Mining / Fishing / Rank quests / Chests / Spin wheel / 12 minigames / Huges / Misc
-- INSERT = show/hide menu. Re-running the script unloads the previous copy first.

---------------------------------------------------------------------------
-- config you may need to touch after a game update
---------------------------------------------------------------------------
local CFG = {
    FISH_POINT   = Vector3.new(-1520, 7.4099, 450),        -- castable water
    FREE_CHESTS = { FreeEnchants = Vector3.new(-626, 11, 728) },
    CHEST_HUB    = Vector3.new(-73.3157, 4.115, 458.6413), -- ChestRewards folder, used when it is streamed out
    SPAWN        = Vector3.new(-134, 5, -111),
    BREAK_HUB    = Vector3.new(-110, 8, 210),              -- spawn area breakables
    FALLBACK_EGG = "Carnival Egg",                         -- used if the best egg can't be worked out
    PORTAL_MINE  = { "Areas", "Area13", "MineSitePortal", at = Vector3.new(-1596, 18, -148) },
    PORTAL_CART  = { "Areas", "Area9", "MinecartMinigame", at = Vector3.new(-1397, 10, 662) },
    PORTAL_CARN  = { "Areas", "Area14", "Props", "CarnivalMinigame", "Portal", at = Vector3.new(-1752, 16, -138) },
    PORTAL_TOMB  = { "Areas", "Area5", "TombEscapePortal", "Arch", "Portal", at = Vector3.new(-291, 9, 662) },
    PORTAL_EXPRESS = { "Areas", "ChristmasEvent", "FrozenPeaks", "ExpressRunPortal", "Arch", "Portal", at = Vector3.new(5801, 9, 779) },
    PORTAL_CORN  = { "Areas", "Area12", "CornMazePortal", "Arch", "Portal", at = Vector3.new(-1288, 18, -99) },
    QUEST_RETRY  = 60,                                     -- seconds before a failed quest is tried again
    -- pinned commit, so an upstream push can't change what runs here
    WINDUI = "https://raw.githubusercontent.com/Footagesus/WindUI/d2c9bac5f96f997418d680d19cb759892542e492/dist/main.lua",
    FOLDER = "DigSiteAuto",
    -- the public copy, used to load again after a rejoin
    SOURCE = "https://raw.githubusercontent.com/PsxScripter1873/YZXhub/digsite-auto/DigSiteAuto.lua",
}

pcall(function() -- settings folder, missing on the first run
    if not isfolder(CFG.FOLDER) then
        makefolder(CFG.FOLDER)
    end
end)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local plr = Players.LocalPlayer
local env = getgenv()

---------------------------------------------------------------------------
-- unload previous copies (this build and the older split scripts)
---------------------------------------------------------------------------
if type(env.DigSiteAutoUnload) == "function" then
    pcall(env.DigSiteAutoUnload)
end
for _, key in ipairs({ "DigSiteAutoState", "DigSiteAutoRankState" }) do
    if type(env[key]) == "table" then
        env[key].running = false
    end
end
env.TombEscapeBotStop = true
if type(env.DigSiteAutoOrion) == "table" then
    pcall(function() env.DigSiteAutoOrion:Destroy() end)
end

---------------------------------------------------------------------------
-- shared state / helpers
---------------------------------------------------------------------------
local S = {
    magnet = true, magnetReach = 12, noHit = true, -- minigame helpers
    lavaFly = true, lavaSpeed = 16,
    pace = 10, -- how human the minigame bots play, 1..10
    running = true,
    autoMine = false,
    breakChest = true,
    digFallback = true,
    autoBuy = false,
    autoUpgrade = false,
    questMode = false,
    ores = {},
    digChests = {}, focus = "Rarest first", gotOre = {}, plan = "-",
    upgrades = {},
    dug = {},
    dugLoaded = false,
    snap = nil,
    inSite = false,
    status = "idle",
    lastAction = "-",
    blocksBroken = 0,
    oresFound = 0,
    chestsOpened = 0,
    lastInfo = 0,
    retryAt = 0,
    portalPing = false,
}
local F = {
    autoFish = false,
    useHotspot = true,
    autoUpgrade = false,
    upgrades = {},
    status = "idle",
    lastAction = "-",
    catches = 0,
    fails = 0,
    castId = nil,
    biteCastId = nil,
    hotSpotPos = nil,
    hotSkipUntil = 0,
    hover = false,
}
local R = {
    machines = true, craft = false, reserve = 0, where = "-",
    autoQuests = false,
    autoClaim = false,
    hatch = false,
    status = "idle",
    lastAction = "-",
    rank = 0,
    stars = 0,
    claimed = 0,
    totalRewards = 0,
    totalStars = 0,
    quests = {},
    skip = {},
    claims = 0,
    questsDone = 0,
    lastRefresh = -math.huge,
    state = nil,
    data = nil,
}
local C = { -- chests + wheel
    freeChests = false,
    openKeys = false,
    keyPick = {}, freePick = {},
    autoSpin = false,
    fastSpin = true,
    wheel = nil, -- nil = any
    lastPrize = "-",
    ticketsLeft = "?",
    defs = {},
    cooldowns = {},
    flags = {},
    clockOffset = 0,
    haveSnapshot = false,
    skip = {},
    nextFree = 0,
    nextKeys = 0,
    nextSpin = 0,
    opened = 0,
    spins = 0,
    keysText = "-",
    lastAction = "-",
}
local M = { -- corn maze
    on = false,
    collectGems = false, -- a fast escape has better Huge odds
    status = "idle",
    runs = 0,
    run = nil,
    retryAt = 0,
}
local T = { -- tomb escape
    on = false,
    stopOnHuge = false,
    collectRubies = true,
    collectChests = true,
    status = "idle",
    hugeText = "-",
    lastReward = "none",
    distance = 0,
    rubies = 0,
    chests = 0,
    hits = 0,
    runs = 0,
    paid = 0,
    huge = 0,
}
local E = table.clone(T) -- express run, same shape as tomb escape
local K = { -- minecart
    on = false,
    minutes = 60,
    status = "idle",
    runs = 0,
    crashes = 0,
    bags = 0,
    best = 0,
}
local A = { -- carnival (knockdown alley)
    on = false,
    status = "idle",
    games = 0,
    wins = 0,
    best = 0,
}
local Games = {} -- filled in further down, so the quest handlers can call the minigames
env.DigSiteAutoState = S
env.DigSiteAutoDebug = { S = S, F = F, R = R, C = C, M = M, T = T, K = K, A = A, E = E }

local conns = {}
local function connect(signal, fn)
    local c = signal:Connect(fn)
    table.insert(conns, c)
    return c
end

local function notice(msg)
    warn("[DigSiteAuto] " .. msg)
end

---------------------------------------------------------------------------
-- webhooks: every kind can have its own discord url, empty = the main one
---------------------------------------------------------------------------
local Hooks = {
    url = "", ping = "", every = 60, sent = 0, failed = 0, lastError = "-",
    list = {
        { key = "rounds", title = "Minigame Rounds", desc = "After every round: what you got, totals, Huges, odds and income per hour" },
        { key = "huge", title = "Huge Drops", desc = "Picture, value and where it came from. Pings you if you entered your user ID" },
        { key = "report", title = "Income Report", desc = "Coins, diamonds, Huges and what each minigame did" },
        { key = "wheel", title = "Wheel Summary", desc = "All prizes of a spin session" },
        { key = "hatch", title = "Hatch Summary", desc = "Which pets you hatched and how many" },
        { key = "bags", title = "Bag Opener Loot", desc = "Everything that came out of your bags" },
        { key = "trades", title = "Trades", desc = "Trade requests and finished trades with both sides and their value" },
        { key = "values", title = "Value Changes", desc = "A Huge moves on the value list. Yours are marked" },
        { key = "feed", title = "Huge Feed", desc = "Huges that other players hatch, from the game's own broadcast" },
        { key = "rank", title = "Rank Ups and Claims", desc = "New rank, daily reward, free gifts and so on" },
        { key = "guess", title = "Guess the Number", desc = "Result of every giveaway round the script played. Pings you on a win" },
        { key = "problems", title = "Problems", desc = "Kicked, no payouts, or a minigame that hangs. Pings you" },
        { key = "status", title = "Script Status", desc = "Started, stopped, back after a rejoin" },
    },
}
local Alerts = { count = 0, recent = {} }
do
    local kinds = {}
    for _, k in ipairs(Hooks.list) do
        k.on, k.url = false, ""
        kinds[k.key] = k
    end
    Hooks.kinds = kinds

    function Hooks.valid(url)
        return type(url) == "string" and (string.match(url, "^https://discord%.com/api/webhooks/%d+/[%w_%-]+")
            or string.match(url, "^https://%a+%.discord%.com/api/webhooks/%d+/[%w_%-]+")
            or string.match(url, "^https://discordapp%.com/api/webhooks/%d+/[%w_%-]+")) ~= nil
    end
    local function target(key)
        local k = kinds[key]
        if not k then
            return nil
        end
        return Hooks.valid(k.url) and k.url or Hooks.valid(Hooks.url) and Hooks.url or nil
    end

    -- one message at a time, so discord's rate limit is never hit for long
    local queue, working = {}, false
    local function work()
        if working then
            return
        end
        working = true
        task.spawn(function()
            local http = request or http_request or (syn and syn.request)
            while #queue > 0 do
                local m = table.remove(queue, 1)
                local ok, res = false, "this executor has no http request"
                if http then
                    ok, res = pcall(http, {
                        Url = m.url, Method = "POST", Headers = { ["Content-Type"] = "application/json" },
                        Body = game:GetService("HttpService"):JSONEncode(m.body),
                    })
                end
                local code = ok and type(res) == "table" and tonumber(res.StatusCode) or 0
                if code >= 200 and code < 300 then
                    Hooks.sent = Hooks.sent + 1
                elseif code == 429 and (m.tries or 0) < 4 then
                    m.tries = (m.tries or 0) + 1
                    table.insert(queue, 1, m)
                    task.wait(tonumber(string.match(tostring(res.Body), '"retry_after"%s*:%s*([%d%.]+)')) or 5)
                else
                    Hooks.failed = Hooks.failed + 1
                    Hooks.lastError = code == 0 and string.sub(tostring(res), 1, 80) or "discord said " .. code
                end
                task.wait(1.1)
            end
            working = false
        end)
    end

    -- picture of an asset id as a normal link, discord can't show rbxassetid
    local pictures = {}
    local function picture(id)
        id = id and string.match(tostring(id), "%d+")
        if not id then
            return nil
        end
        if pictures[id] == nil then
            local ok, body = pcall(function()
                return game:HttpGet("https://thumbnails.roblox.com/v1/assets?assetIds=" .. id .. "&size=420x420&format=Png")
            end)
            pictures[id] = ok and string.match(tostring(body), '"imageUrl"%s*:%s*"(https://[^"]+)"') or false
        end
        return pictures[id] or nil
    end

    -- msg: title, text, fields = { { name, value, inline } }, color, image (asset id), ping
    function Hooks.send(key, msg, force)
        local k, url = kinds[key], target(key)
        if not url or not (k.on or force) then
            return false
        end
        task.spawn(function()
            local embed = {
                title = string.sub(msg.title or "DigSite Auto", 1, 250),
                description = msg.text and string.sub(msg.text, 1, 3500) or nil,
                color = msg.color or 5814783,
                timestamp = os.date("!%Y-%m-%dT%H:%M:%SZ"),
                footer = { text = "DigSite Auto | " .. plr.Name },
                fields = {},
            }
            for i, f in ipairs(msg.fields or {}) do
                if i <= 24 and f[2] and f[2] ~= "" then
                    table.insert(embed.fields, { name = string.sub(f[1], 1, 250), value = string.sub(tostring(f[2]), 1, 1000), inline = f[3] == true })
                end
            end
            if #embed.fields == 0 then
                embed.fields = nil
            end
            local link = msg.image and picture(msg.image)
            if link then
                embed.thumbnail = { url = link }
            end
            local id = msg.ping and string.match(Hooks.ping, "%d%d%d%d%d%d%d%d%d%d%d%d%d%d%d+")
            table.insert(queue, { url = url, body = {
                username = "DigSite Auto", embeds = { embed }, content = id and "<@" .. id .. ">" or nil,
                allowed_mentions = id and { users = { id } } or { parse = {} },
            } })
            while #queue > 40 do
                table.remove(queue, 1)
            end
            work()
        end)
        return true
    end
end
local NICE = { Currency1 = "Coins", Currency2 = "Diamonds", Currency3 = "Tokens", ChristmasCurrency = "Candycanes", FishingCurrency = "Fishing Tokens" }
function Hooks.short(n)
    n = tonumber(n) or 0
    for _, u in ipairs({ { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" }, { 1e4, "K" } }) do
        if math.abs(n) >= u[1] then
            return (string.gsub(string.format("%.2f", n / (u[2] == "K" and 1e3 or u[1])), "%.?0+$", "")) .. u[2]
        end
    end
    return tostring(math.floor(n + 0.5))
end
-- { name = amount } as lines, biggest first, currencies on top
function Hooks.lines(items, most)
    local rows = {}
    for name, n in pairs(items) do
        local top = name == "Coins" and 3e15 or name == "Diamonds" and 2e15 or name == "Candycanes" and 1e15 or string.find(name, "Huge ", 1, true) and 4e15 or 0
        table.insert(rows, { name, n, top + n })
    end
    table.sort(rows, function(a, b) return a[3] > b[3] end)
    local out = {}
    for i, r in ipairs(rows) do
        if i > (most or 20) then
            table.insert(out, "... and " .. (#rows - i + 1) .. " more")
            break
        end
        table.insert(out, r[3] >= 1e15 and r[3] < 4e15 and "**" .. Hooks.short(r[2]) .. "** " .. r[1] or "**" .. Hooks.short(r[2]) .. "x** " .. r[1])
    end
    return #out > 0 and table.concat(out, "\n") or "nothing", #rows
end

-- per minigame totals of this session
Hooks.stats = {}
function Hooks.stat(game_)
    local s = Hooks.stats[game_]
    if not s then
        s = { rounds = 0, paid = 0, huges = 0, items = {}, seconds = 0, last = "-" }
        Hooks.stats[game_] = s
    end
    return s
end
-- rewards: the server's reward list, or { [name] = amount }
function Hooks.flat(rewards)
    local out, huge = {}, nil
    for key, r in pairs(type(rewards) == "table" and rewards or {}) do
        local name, amount = key, r
        if type(r) == "table" then
            name = tostring(r.Name or r.DisplayName or r.Type or "?")
            if r.Variant and r.Variant ~= "Normal" and r.Variant ~= "None" and not string.find(name, tostring(r.Variant), 1, true) then
                name = tostring(r.Variant) .. " " .. name
            end
            amount = tonumber(r.Amount) or 1
            if r.IsHuge == true or r.Huge == true then
                huge = name
            end
        end
        name = NICE[name] or tostring(name)
        if type(amount) == "number" then
            out[name] = (out[name] or 0) + amount
            if string.find(name, "^Huge ") or string.find(name, " Huge ", 1, true) then
                huge = name
            end
        end
    end
    return out, huge
end
function Hooks.round(game_, rewards, info)
    info = info or {}
    local s = Hooks.stat(game_)
    local got, huge = Hooks.flat(rewards)
    local now = os.clock()
    s.first = s.first or now - (info.seconds or 0)
    s.rounds = s.rounds + (info.rounds or 1)
    s.paid = s.paid + (info.paid == false and 0 or info.rounds or 1)
    s.seconds = s.seconds + (info.seconds or 0)
    s.huges = s.huges + (huge and 1 or 0)
    for name, n in pairs(got) do
        s.items[name] = (s.items[name] or 0) + n
    end
    s.badRow = info.paid == false and (s.badRow or 0) + 1 or 0
    s.at = now
    local hours = math.max(now - s.first, 30) / 3600
    local gotText, gotKinds = Hooks.lines(got, 15)
    Hooks.send("rounds", {
        title = game_ .. " | round " .. s.rounds,
        text = info.detail,
        color = info.paid == false and 15548997 or huge and 16766720 or 5763719,
        image = Hooks.icon and Hooks.icon(game_),
        fields = {
            { "This round", info.paid == false and "No payout (" .. tostring(info.why or "?") .. ")" or gotText, true },
            { "Total", (Hooks.lines(s.items, 22)), true },
            { "Huges", tostring(s.huges) .. " from this minigame\n" .. (Alerts.count + (huge and 1 or 0)) .. " this session" },
            { "Rounds", s.paid .. " of " .. s.rounds .. " paid", true },
            { "Round time", info.seconds and string.format("%d:%02d", info.seconds // 60, info.seconds % 60) or "-", true },
            { "Per hour", Hooks.short((s.items.Coins or 0) / hours) .. " Coins\n" .. Hooks.short((s.items.Diamonds or 0) / hours) .. " Diamonds"
                .. (s.items.Candycanes and "\n" .. Hooks.short(s.items.Candycanes / hours) .. " Candycanes" or ""), true },
        },
    })
    if s.badRow == 2 then
        Hooks.send("problems", { title = game_ .. " stopped paying", color = 15548997, ping = true,
            text = "Two rounds in a row without rewards (" .. tostring(info.why or "?") .. "). Lower the pace, or turn off flying and the magnet." })
    end
    return huge
end

-- a Huge from anywhere
function Alerts.huge(text, name)
    Alerts.count = Alerts.count + 1
    name = name or string.match(text, "%a* ?Huge [%w ']+$") or string.match(text, "Huge [%u][%w']+[%w ']*") or text
    table.insert(Alerts.recent, os.date("%H:%M ") .. text)
    notice(text)
    if Alerts.popup then
        pcall(Alerts.popup, text)
    end
    local about = Hooks.about and Hooks.about(name) or {}
    Hooks.send("huge", {
        title = "HUGE! " .. name, text = text, color = 16766720, ping = true, image = about.image,
        fields = { { "Info", about.text }, { "Huges this session", tostring(Alerts.count), true } },
    })
end

local function invoke(remote, ...)
    if not remote then
        return false, "remote missing"
    end
    local args = table.pack(...)
    return pcall(function()
        return remote:InvokeServer(table.unpack(args, 1, args.n))
    end)
end

local function statusOf(ok, res)
    if ok and type(res) == "table" then
        return tostring(res.Status or "no status")
    end
    return tostring(res)
end

local function findPath(root, path)
    local node = root
    for _, seg in ipairs(path) do
        node = node and node:FindFirstChild(seg)
    end
    return node
end

local function getRoot()
    local ch = plr.Character
    return ch and (ch:FindFirstChild("HumanoidRootPart") or ch.PrimaryPart)
end

local function getHumanoid()
    local ch = plr.Character
    return ch and ch:FindFirstChildOfClass("Humanoid")
end

-- one place that moves the character. hold() keeps it hovering until release().
local Move = { target = nil }

function Move.to(pos)
    local ch, root = plr.Character, getRoot()
    if not ch or not root then
        return false
    end
    if (root.Position - pos).Magnitude > 200 then
        pcall(function() plr:RequestStreamAroundAsync(pos, 3) end)
    end
    pcall(function()
        ch:PivotTo(CFrame.new(pos))
        root.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
    end)
    return true
end

function Move.hold(pos)
    if Move.target and (Move.target - pos).Magnitude < 0.5 then
        return
    end
    Move.to(pos)
    Move.target = pos
end

function Move.release()
    Move.target = nil
end

connect(RunService.Heartbeat, function()
    local pos = Move.target
    local root = pos and getRoot()
    if root then
        pcall(function()
            if (root.Position - pos).Magnitude > 1 then
                plr.Character:PivotTo(CFrame.new(pos))
            end
            root.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
        end)
    end
end)

-- the map is streamed: go to where the part is (path.at) and wait for it to load
local function loadPart(path)
    local part = findPath(Workspace, path)
    if part then
        return part
    end
    local pos = path.at
    if not pos then
        local node = Workspace
        for _, seg in ipairs(path) do
            node = node:FindFirstChild(seg)
            if not node then
                break
            end
            pos = node:IsA("PVInstance") and node:GetPivot().Position or pos
        end
    end
    if pos then
        Move.to(pos + Vector3.new(0, 6, 18))
        local deadline = os.clock() + 8
        while not part and os.clock() < deadline do
            task.wait(0.2)
            part = findPath(Workspace, path)
        end
    end
    return part
end

local function touchPart(part)
    local root = getRoot()
    if root and type(firetouchinterest) == "function" then
        pcall(firetouchinterest, root, part, 0)
        task.wait(0.06)
        pcall(firetouchinterest, root, part, 1)
    end
end

local function jump(hum)
    hum.Jump = true
    pcall(function() hum:ChangeState(Enum.HumanoidStateType.Jumping) end)
end

local function walkInto(part, seconds, done)
    local started, lastPos, stuckAt, forced = os.clock(), nil, os.clock(), false
    while not done() and os.clock() - started < seconds do
        local root, hum = getRoot(), getHumanoid()
        if root and hum then
            hum:MoveTo(part.Position)
            if not lastPos or (root.Position - lastPos).Magnitude > 0.8 then
                lastPos, stuckAt = root.Position, os.clock()
            elseif os.clock() - stuckAt > 0.7 then
                jump(hum)
                stuckAt = os.clock()
            end
        end
        if not forced and os.clock() - started > seconds * 0.6 then
            forced = true
            Move.to(part.Position)
            touchPart(part)
        end
        task.wait(0.1)
    end
    return done()
end

local function clickButton(btn)
    if not btn then
        return false
    end
    if type(firesignal) == "function" and pcall(firesignal, btn.Activated) then
        return true
    end
    return (pcall(function()
        for _, c in ipairs(getconnections(btn.Activated)) do
            if type(c.Function) == "function" then
                task.spawn(c.Function)
            end
        end
    end))
end

local function upvaluesOf(fn)
    local get = (debug and debug.getupvalues) or getupvalues
    local ok, ups = pcall(get, fn)
    return ok and type(ups) == "table" and ups or {}
end

local function nameOf(fn)
    local ok, name = pcall(debug.info, fn, "n")
    return ok and name or ""
end

---------------------------------------------------------------------------
-- game modules / remotes. a missing one only disables its own feature.
---------------------------------------------------------------------------
local Server = ReplicatedStorage:WaitForChild("Server", 15)
if not Server then
    notice("ReplicatedStorage.Server not found - wrong game?")
    return
end
local ServerModules = Server:WaitForChild("Modules", 10)
local ServerFunctions = Server:WaitForChild("Functions", 10)
local ServerEvents = Server:WaitForChild("Events", 10)

local function serverModule(name)
    local inst = ServerModules and ServerModules:WaitForChild(name, 5)
    if not inst then
        notice("module missing: " .. name)
        return nil
    end
    local ok, res = pcall(require, inst)
    if ok then
        return res
    end
    notice("module " .. name .. " failed: " .. tostring(res))
    return nil
end

local function serverRemote(folder, name)
    local inst = folder and folder:WaitForChild(name, 5)
    if not inst then
        notice("remote missing: " .. name)
    end
    return inst
end

local cfg = serverModule("DigSiteConfig")
local fishCfg = serverModule("FishingConfig")
local rankSettings = serverModule("RankSettings")
local wheelCfg = serverModule("SpinWheelConfig")
local eggModule = serverModule("EggModule")
local zonesModule = serverModule("Zones")
local shopConfig = serverModule("ShopConfig")
local cornLayout = serverModule("CornMazeLayout")
local tombCfg = serverModule("TombEscapeConfig")

local digRemote = serverRemote(ServerFunctions, "RequestDigSite")
local fishRemote = serverRemote(ServerFunctions, "RequestFishing")
local fireData = serverRemote(ServerFunctions, "FireData")
local initRemote = serverRemote(ServerFunctions, "RequestInitialData")
local chestRemote = serverRemote(ServerFunctions, "RequestChestReward")
local spinRemote = serverRemote(ServerFunctions, "RequestSpinWheel")
local digUpdate = serverRemote(ServerEvents, "DigSiteUpdate")
local fishUpdate = serverRemote(ServerEvents, "FishingUpdate")
local cartUpdate = serverRemote(ServerEvents, "MinecartUpdate")
local autoFarmReq = serverRemote(ServerEvents, "RequestAutoFarm")
local fishUpgradeReq = serverRemote(ServerEvents, "RequestFishingUpgrade")
local breakableEvent = serverRemote(ServerEvents, "BreakableEvent")
local updateDataEvent = serverRemote(ServerEvents, "UpdateData")
local confirmHatch = serverRemote(ServerEvents, "ConfirmHatchReveal")
local cornUpdate = serverRemote(ServerEvents, "CornMazeUpdate")

local clientModules
do
    local ps = plr:WaitForChild("PlayerScripts", 10)
    clientModules = ps and ps:WaitForChild("Modules", 10)
end

local function currency(name)
    local counters = clientModules and findPath(clientModules, { "Interface", "Counters" })
    local v = counters and counters:GetAttribute(name)
    return type(v) == "number" and v or 0
end

---------------------------------------------------------------------------
-- dig site
---------------------------------------------------------------------------
local Mine = {}
do
    local DSS
    if cfg and clientModules then
        local inst = findPath(clientModules, { "Minigames", "DigSiteBlocks" })
        local ok, res = pcall(function() return require(inst) end)
        DSS = ok and res or nil
        if not DSS then
            notice("DigSiteBlocks missing - mining disabled")
        end
    end
    Mine.available = cfg ~= nil and DSS ~= nil and digRemote ~= nil

    -- live block table (index -> {BlockId=number, Row=number, ...}) maintained by DigSiteBlocks
    local function findBlocksTable()
        local first = DSS.GetBlockId and upvaluesOf(DSS.GetBlockId)[1]
        if type(first) == "table" then
            return first
        end
        for _, f in pairs(DSS) do
            if type(f) == "function" then
                for _, v in pairs(upvaluesOf(f)) do
                    if type(v) == "table" then
                        local k = next(v)
                        if type(k) == "number" and type(v[k]) == "table" and v[k].BlockId ~= nil then
                            return v
                        end
                    end
                end
            end
        end
        return {}
    end

    local blocksRef = {}
    if Mine.available then
        blocksRef = findBlocksTable()
        for _, ore in ipairs(cfg.OreOrder) do
            S.ores[ore] = true
        end
        for _, key in ipairs(cfg.UpgradeOrder) do
            S.upgrades[key] = true
        end
    end

    local NEIGH = {
        { 1, 0, 0 }, { -1, 0, 0 },
        { 0, 1, 0 }, { 0, -1, 0 },
        { 0, 0, 1 }, { 0, 0, -1 },
    }

    local function siteOf(name)
        return (string.gsub(name, "^Chest ", ""))
    end
    local function cellPos(idx)
        return cfg.GetCellPosition(cfg.FromIndex(idx))
    end

    local function isMinable(idx)
        local x, y, z = cfg.FromIndex(idx)
        if y == 1 then
            return true
        end
        for _, d in ipairs(NEIGH) do
            local nx, ny, nz = x + d[1], y + d[2], z + d[3]
            if cfg.IsInGrid(nx, ny, nz) and S.dug[cfg.ToIndex(nx, ny, nz)] then
                return true
            end
        end
        return false
    end

    local function applySnapshot(snap)
        if type(snap) ~= "table" then
            return
        end
        if type(S.snap) ~= "table" then
            S.snap = {}
        end
        for k, v in pairs(snap) do
            S.snap[k] = v
        end
    end

    local function loadDug(data)
        S.dug = {}
        if type(data) == "table" and type(data.Dug) == "table" then
            for _, j in pairs(data.Dug) do
                if type(j) == "number" then
                    S.dug[j] = true
                end
            end
        end
        pcall(function()
            DSS.Clear()
            DSS.AddList(data)
        end)
        blocksRef = findBlocksTable()
        S.dugLoaded = true
        Mine.resetPlan()
    end

    local function refreshInfo()
        S.lastInfo = os.clock()
        local ok, info = invoke(digRemote, "Info")
        if ok and type(info) == "table" then
            if info.InSite ~= nil then
                S.inSite = info.InSite == true
            end
            applySnapshot(info.Snapshot)
        end
    end

    function Mine.oreTotals()
        return S.snap and type(S.snap.Ores) == "table" and S.snap.Ores or {}
    end

    local function swingTime()
        local lvl = (S.snap and S.snap.Upgrades and S.snap.Upgrades.SwingSpeed) or 0
        local ok, t = pcall(cfg.GetSwingTime, lvl)
        return ok and type(t) == "number" and t or 0.3
    end

    function Mine.nextPickaxe()
        if not S.snap then
            return nil
        end
        local pos = table.find(cfg.PickaxeOrder, S.snap.Pickaxe) or 1
        return cfg.PickaxeOrder[pos + 1]
    end

    function Mine.pickaxeMissing(key)
        local cost = (cfg.Pickaxes[key] and cfg.Pickaxes[key].Cost) or {}
        local ores = Mine.oreTotals()
        local missing = {}
        for ore, need in pairs(cost) do
            local have = ores[ore] or 0
            if have < need then
                missing[ore] = need - have
            end
        end
        return next(missing) == nil, missing, cost
    end

    local function upgradeCost(key, lvl)
        local ok, ore, amount = pcall(cfg.GetUpgradeCost, key, lvl)
        if not ok then
            return nil, nil
        end
        if type(ore) == "table" then
            return ore.Ore or ore[1], ore.Cost or ore.Amount or ore[2]
        end
        return ore, amount
    end

    -- calls fn(key, lvl) for every selected upgrade that isn't maxed; stops when fn returns true
    local function eachOpenUpgrade(fn)
        if not S.snap or type(S.snap.Upgrades) ~= "table" then
            return false
        end
        for _, key in ipairs(cfg.UpgradeOrder) do
            local def = S.upgrades[key] and cfg.Upgrades[key]
            local lvl = S.snap.Upgrades[key] or 0
            if def and lvl < def.MaxLevel and fn(key, lvl) then
                return true
            end
        end
        return false
    end

    function Mine.hasWork()
        if not Mine.available then
            return false
        end
        if S.autoMine then
            return true
        end
        if not (S.autoBuy or S.autoUpgrade) then
            return false
        end
        if not S.snap then
            return true -- need one Info call before we can tell
        end
        return (S.autoBuy and Mine.nextPickaxe() ~= nil)
            or (S.autoUpgrade and eachOpenUpgrade(function() return true end))
    end

    local function wantedOres()
        local want = {}
        if S.questMode then
            for _, ore in ipairs(cfg.OreOrder) do
                want[ore] = true
            end
            return want
        end
        if S.autoMine then
            for ore, on in pairs(S.ores) do
                if on then
                    want[ore] = true
                end
            end
        end
        local nxt = S.autoBuy and Mine.nextPickaxe()
        if nxt then
            local _, missing = Mine.pickaxeMissing(nxt)
            for ore in pairs(missing) do
                want[ore] = true
            end
        end
        if S.autoUpgrade then
            local ores = Mine.oreTotals()
            eachOpenUpgrade(function(key, lvl)
                local ore, cost = upgradeCost(key, lvl)
                if type(ore) == "string" and type(cost) == "number" and (ores[ore] or 0) < cost then
                    want[ore] = true
                end
            end)
        end
        return want
    end

    local clientLeave -- the game's own leave function, it also resets its UI state
    local function leaveSite()
        if not clientLeave and type(getgc) == "function" then
            pcall(function()
                for _, f in ipairs(getgc()) do
                    if type(f) == "function" and debug.info(f, "n") == "leaveSite"
                        and string.find(debug.info(f, "s"), "DigSiteClient", 1, true) then
                        clientLeave = f
                        break
                    end
                end
            end)
        end
        if clientLeave then
            pcall(clientLeave) -- does nothing when the client isn't inside
        end
        invoke(digRemote, "Leave")
    end

    -- inside the site although we didn't book it (the pad script was faster, or you walked in)
    function Mine.ensureOut()
        local root = getRoot()
        if Mine.available and not S.inSite and root and (root.Position - cellPos(1)).Magnitude < 400 then
            leaveSite()
            task.wait(1)
        end
    end

    local function mutePad()
        local muted = {}
        pcall(function()
            for _, c in ipairs(getconnections(digUpdate.OnClientEvent)) do
                c:Disable()
                table.insert(muted, c)
            end
        end)
        return function()
            for _, c in ipairs(muted) do
                pcall(function() c:Enable() end)
            end
        end
    end

    local function enterOnce()
        local portal = loadPart(CFG.PORTAL_MINE)
        if portal then
            local ok, pv = pcall(function() return portal:GetPivot().Position end)
            if ok then
                Move.to(pv + Vector3.new(0, 4, 0))
                task.wait(0.35)
            end
        end
        local ok, res = invoke(digRemote, "Enter")
        local st = statusOf(ok, res)
        if st == "Entered" then
            loadDug(res.Blocks)
            applySnapshot(res.Snapshot)
            refreshInfo()
            S.inSite = true
            S.status = "entered site"
        else
            S.status = "enter failed: " .. st
        end
        return st
    end

    function Mine.enter()
        if not Mine.available or not plr.Character then
            return false
        end
        Mine.ensureOut()
        local unmute = mutePad()
        local st
        for _ = 1, 8 do
            local ok, res = pcall(enterOnce)
            st = ok and res or "error"
            if st == "Entered" or not S.running then
                break
            elseif st == "AlreadyIn" then
                leaveSite()
            end
            task.wait(st == "Cooldown" and 1.2 or 0.6)
        end
        task.wait(0.2)
        unmute()
        S.portalPing = false
        return st == "Entered"
    end

    function Mine.leave()
        if S.inSite then
            invoke(digRemote, "Leave")
        end
        S.inSite = false
        S.dugLoaded = false
        S.status = "idle"
        Move.release()
    end

    local function moveNear(idx, close)
        local root = getRoot()
        if not root then
            return
        end
        local pos = cellPos(idx)
        if not close and Move.target and (pos - Move.target).Magnitude <= cfg.Reach - 3 and (root.Position - Move.target).Magnitude < 4 then
            return
        end
        local x, y, z = cfg.FromIndex(idx)
        local at, bestDist
        for _, d in ipairs(NEIGH) do
            local nx, ny, nz = x + d[1], y + d[2], z + d[3]
            if cfg.IsInGrid(nx, ny, nz) and S.dug[cfg.ToIndex(nx, ny, nz)] then
                local np = cellPos(cfg.ToIndex(nx, ny, nz))
                local nd = (np - root.Position).Magnitude
                if not bestDist or nd < bestDist then
                    at, bestDist = np, nd
                end
            end
        end
        if not at then
            at = pos + Vector3.new(0, y == 1 and 7 or 4, 0)
        end
        Move.hold(at)
        pcall(function() DSS.UpdateView(at) end)
    end

    -- which cells a broken block uncovers: 3x3 and two rows up and down, more if the server ever shows more
    local known = {}
    Mine.reveal = {}
    local function learn(dx, dy, dz)
        local key = dx * 100 + dy * 10 + dz
        if not known[key] and math.abs(dx) <= 4 and math.abs(dy) <= 4 and math.abs(dz) <= 4 then
            known[key] = true
            table.insert(Mine.reveal, { dx, dy, dz })
        end
    end
    for dx = -1, 1 do
        for dy = -2, 2 do
            for dz = -1, 1 do
                learn(dx, dy, dz)
            end
        end
    end
    local function handleBroken(idx, res)
        S.dug[idx] = true
        local e = blocksRef[idx]
        local blockId = res.BlockId or (e and e.BlockId)
        pcall(function() DSS.PlayBreak(idx, blockId) end)
        if blocksRef[idx] ~= nil then
            pcall(function() DSS.Remove(idx) end)
        end
        if type(res.Revealed) == "table" then
            local x, y, z = cfg.FromIndex(idx)
            for _, n in pairs(type(res.Revealed.Indexes) == "table" and res.Revealed.Indexes or {}) do
                if type(n) == "number" then
                    local nx, ny, nz = cfg.FromIndex(n)
                    learn(nx - x, ny - y, nz - z)
                end
            end
            pcall(function() DSS.AddList(res.Revealed) end)
        end
        if type(res.Shockwave) == "table" then
            for _, h in ipairs(res.Shockwave) do
                if type(h) == "table" and type(h.Index) == "number" then
                    pcall(function()
                        DSS.SetDamage(h.Index, h.Health, h.MaxHealth)
                        DSS.PlayHit(h.Index)
                    end)
                end
            end
        end
        if type(res.OpenedChests) == "table" then
            for _, oc in ipairs(res.OpenedChests) do
                if type(oc) == "table" and type(oc.Index) == "number" then
                    S.dug[oc.Index] = true
                    pcall(function() DSS.PlayBreak(oc.Index, oc.BlockId) end)
                    S.chestsOpened = S.chestsOpened + 1
                end
            end
        end
        if type(res.Ore) == "string" and type(res.OreTotal) == "number" and S.snap and type(S.snap.Ores) == "table" then
            S.snap.Ores[res.Ore] = res.OreTotal
        end
        if res.Chest or res.TorchChest then
            S.chestsOpened = S.chestsOpened + 1
            local hit = cfg.Blocks[blockId]
            local label = hit and hit.Chest and siteOf(hit.Template) .. " Chest" or "Torch Chest"
            S.gotOre[label] = (S.gotOre[label] or 0) + 1
        end
        if res.Ore then
            local amount = tonumber(res.OreAmount) or 1
            S.oresFound = S.oresFound + amount
            S.gotOre[res.Ore] = (S.gotOre[res.Ore] or 0) + amount
            S.lastAction = string.format("broke %s%s", tostring(res.Ore), amount > 1 and (" x" .. amount) or "")
        elseif res.Chest or res.TorchChest then
            S.lastAction = res.Chest and "opened chest" or "torch chest"
        else
            local b = cfg.Blocks[blockId]
            S.lastAction = "broke " .. tostring(b and b.Template or "block")
        end
        S.blocksBroken = S.blocksBroken + 1
    end

    local lastSwing = 0
    local function mineUntilBroken(idx, keep)
        moveNear(idx)
        local far = 0
        for _ = 1, 600 do
            if blocksRef[idx] == nil then
                S.dug[idx] = true
                return
            end
            if not getRoot() or not S.inSite or not keep() then
                task.wait(0.1)
                return
            end
            local wait = lastSwing + swingTime() - os.clock()
            if wait > 0 then
                task.wait(wait)
            end
            lastSwing = os.clock()
            local ok, res = invoke(digRemote, "Mine", idx)
            local st = statusOf(ok, res)
            if st == "Hit" then
                pcall(function() DSS.SetDamage(idx, res.Health, res.MaxHealth) end)
                pcall(function() DSS.PlayHit(idx) end)
                S.status = string.format("mining %.1f/%.0f", tonumber(res.Health) or 0, tonumber(res.MaxHealth) or 0)
            elseif st == "Broken" then
                handleBroken(idx, res)
                return
            elseif st == "Gone" then
                S.dug[idx] = true
                pcall(function() DSS.Remove(idx) end)
                blocksRef[idx] = nil
                return
            elseif st == "TooFar" then
                far = far + 1
                moveNear(idx, true)
                task.wait(0.1)
                if far > 15 then
                    break
                end
            elseif st == "Busy" or st == "Cooldown" then
                S.cooldowns = (S.cooldowns or 0) + 1
                task.wait(0.05)
            else
                S.status = "mine: " .. st
                task.wait(0.2)
            end
        end
        -- never broke: treat as gone so targeting moves on, the next site reset restores it
        S.lastAction = "gave up on block " .. tostring(idx)
        blocksRef[idx] = nil
    end

    -- planner -------------------------------------------------------------
    -- an ore only exists in some layers and hidden blocks are never sent, so: find the best layer for
    -- the wanted ore, dig one shaft down to it, then tunnel where a block uncovers the most new ones
    Mine.chestList, Mine.chestLayer = {}, {}
    if Mine.available then
        for i, layer in ipairs(cfg.Layers) do
            if layer.ChestTemplate then
                local label = siteOf(layer.ChestTemplate) .. " Chest"
                table.insert(Mine.chestList, label)
                Mine.chestLayer[label] = i
                S.digChests[label] = true
            end
        end
    end

    local function damage()
        local def = cfg.Pickaxes[S.snap and S.snap.Pickaxe or ""] or { Damage = 1 }
        local lvl = S.snap and S.snap.Upgrades and S.snap.Upgrades.Power or 0
        local d = def.Damage * (1 + cfg.GetUpgradeBonus("Power", lvl) / 100)
        if S.snap and (tonumber(S.snap.PolishSeconds) or 0) > 0 then
            d = d * 1.25
        end
        return d
    end
    local function swingsFor(health)
        return math.ceil(health / damage() - 0.001)
    end

    local function resetIn()
        local site = findPath(Workspace, { "Areas", "DigSite" })
        local at = site and tonumber(site:GetAttribute("NextResetAt"))
        return at and math.max(at - Workspace:GetServerTimeNow(), 0) or 900
    end

    -- what the bot is after right now: { text, ores = {}, chestLayer }
    local function goal()
        if S.questMode then
            local all = {}
            for _, ore in ipairs(cfg.OreOrder) do
                all[ore] = true
            end
            return { text = "any ore", ores = all }
        end
        local nxt = S.autoBuy and Mine.nextPickaxe()
        if nxt then -- a better pickaxe pays for itself, so its ores come first
            local _, missing = Mine.pickaxeMissing(nxt)
            for _, ore in ipairs(cfg.OreOrder) do
                if missing[ore] then
                    return { text = ore .. " for the " .. nxt, ores = { [ore] = true } }
                end
            end
        end
        if S.autoMine then
            local best, bestScore
            local function offer(g, rarity, count)
                local score = S.focus == "Balanced" and -count * 1000 + rarity or rarity
                if not bestScore or score > bestScore then
                    best, bestScore = g, score
                end
            end
            for i, ore in ipairs(cfg.OreOrder) do
                if S.ores[ore] then
                    offer({ text = ore, ores = { [ore] = true } }, 100 + i, S.gotOre[ore] or 0)
                end
            end
            if S.breakChest then
                for i, label in ipairs(Mine.chestList) do
                    if S.digChests[label] then
                        offer({ text = label, ores = {}, chestLayer = Mine.chestLayer[label] }, i, (S.gotOre[label] or 0) * 4)
                    end
                end
            end
            return best
        end
        local need = wantedOres()
        for _, ore in ipairs(cfg.OreOrder) do
            if need[ore] then
                return { text = ore .. " for upgrades", ores = { [ore] = true } }
            end
        end
        return nil
    end

    -- swings to get from the open blocks down to the top row of a layer (0 = already there)
    local function shaftCost(y, top)
        local swings = 0
        for l = 1, #cfg.Layers do
            local a, b = math.max(y, (l - 1) * cfg.RowsPerLayer + 1), math.min(top - 1, l * cfg.RowsPerLayer)
            if b >= a then
                swings = swings + (b - a + 1) * swingsFor(cfg.Layers[l].Health)
            end
        end
        return swings
    end

    local function layerFor(g, open, exhausted)
        if g.chestLayer then
            return g.chestLayer
        end
        local left = resetIn() / swingTime()
        local best, bestValue
        for l, layer in ipairs(cfg.Layers) do
            local part, all = 0, 0
            for ore, w in pairs(layer.OreWeights) do
                all = all + w
                part = part + (g.ores[ore] and w or 0)
            end
            if part > 0 and not exhausted[l] then
                local found = 7 * layer.OreChance * part / all -- a tunnel block uncovers about 7 new ones
                local rate = found / (swingsFor(layer.Health) + found * swingsFor(layer.Health * 1.5))
                local top, way = (l - 1) * cfg.RowsPerLayer + 1, math.huge
                for _, o in ipairs(open) do
                    way = math.min(way, o.y >= top and 0 or shaftCost(o.y, top))
                end
                local value = rate * math.max(left - way, left * 0.02)
                if not bestValue or value > bestValue then
                    best, bestValue = l, value
                end
            end
        end
        return best
    end

    local exhausted = {}
    function Mine.resetPlan()
        exhausted = {}
    end

    local function chestWanted(b)
        if not S.breakChest then
            return false
        end
        return S.digChests[siteOf(b.Template) .. " Chest"] == true
    end

    -- returns the next block. wanted blocks in sight always come before digging
    local function pickTarget()
        local root = getRoot()
        if not root then
            return nil
        end
        local here = root.Position
        local want = wantedOres()
        local open, seen, seenScore = {}, nil, nil
        for idx, e in pairs(blocksRef) do
            local b = cfg.Blocks[e.BlockId]
            if b and isMinable(idx) then
                local x, y, z = cfg.FromIndex(idx)
                local o = { idx = idx, x = x, y = y, z = z, swings = swingsFor(cfg.GetBlockHealth(e.BlockId)), dist = (cellPos(idx) - here).Magnitude }
                table.insert(open, o)
                if b.Chest and chestWanted(b) or b.Ore and want[b.Ore] then
                    local score = o.swings + o.dist * 0.05
                    if not seenScore or score < seenScore then
                        seen, seenScore = o, score
                    end
                end
            end
        end
        if seen then
            S.plan = "mining a visible " .. tostring(cfg.Blocks[blocksRef[seen.idx].BlockId].Template)
            return seen.idx
        end
        if #open == 0 or not (S.digFallback or S.questMode or not S.autoMine) then
            return nil
        end
        local g = goal()
        if not g then
            return nil
        end
        for _ = 1, #cfg.Layers + 1 do
            local l = layerFor(g, open, exhausted)
            if not l then
                break
            end
            local top, bottom = (l - 1) * cfg.RowsPerLayer + 1, l * cfg.RowsPerLayer
            local best, bestScore, inside
            for _, o in ipairs(open) do
                if o.y >= top and o.y <= bottom then
                    inside = true
                    local gain = 0
                    for _, d in ipairs(Mine.reveal) do
                        local nx, ny, nz = o.x + d[1], o.y + d[2], o.z + d[3]
                        if cfg.IsInGrid(nx, ny, nz) and ny >= top and ny <= bottom then
                            local n = cfg.ToIndex(nx, ny, nz)
                            if not S.dug[n] and blocksRef[n] == nil then
                                gain = gain + 1
                            end
                        end
                    end
                    if gain > 0 then
                        local score = gain / o.swings - o.dist * 0.0005
                        if not bestScore or score > bestScore then
                            best, bestScore = o, score
                        end
                    end
                end
            end
            if best then
                S.plan = string.format("%s: tunnelling in the %s Layer (row %d)", g.text, cfg.Layers[l].Name, best.y)
                return best.idx
            end
            if not inside then
                for _, o in ipairs(open) do
                    if o.y < top then
                        -- same row cost everywhere, so stay in the shaft you are in
                        local score = o.swings - swingsFor(cfg.Layers[cfg.GetLayerIndex(o.y)].Health) + shaftCost(o.y, top) + o.dist * 0.01
                        if not bestScore or score < bestScore then
                            best, bestScore = o, score
                        end
                    end
                end
                if best then
                    S.plan = string.format("%s: shaft to the %s Layer, row %d/%d, about %s left", g.text, cfg.Layers[l].Name, best.y, top,
                        Mine.clock(shaftCost(best.y, top) * swingTime()))
                    return best.idx
                end
            end
            exhausted[l] = true -- every block of this layer has been seen
            if g.chestLayer then
                S.plan = "no more " .. g.text .. " in this site, waiting for the reset"
                return nil
            end
        end
        S.plan = "site is empty for " .. g.text .. ", waiting for the reset"
        return nil
    end
    function Mine.clock(sec)
        sec = math.max(0, math.floor(sec))
        return string.format("%d:%02d", sec // 60, sec % 60)
    end
    Mine.pickTarget, Mine.resetIn = pickTarget, resetIn

    local function tryBuyPickaxe()
        local nxt = Mine.nextPickaxe()
        if not nxt or not Mine.pickaxeMissing(nxt) then
            return
        end
        local ok, res = invoke(digRemote, "BuyPickaxe", nxt)
        if ok and type(res) == "table" then
            applySnapshot(res.Snapshot)
        end
        if statusOf(ok, res) == "Bought" then
            S.lastAction = "bought " .. nxt
            if S.snap.Pickaxe ~= nxt then
                invoke(digRemote, "EquipPickaxe", nxt)
            end
            refreshInfo()
        end
    end

    local function tryUpgrade()
        local ores = Mine.oreTotals()
        eachOpenUpgrade(function(key, lvl)
            local ore, cost = upgradeCost(key, lvl)
            if type(ore) ~= "string" or type(cost) ~= "number" or (ores[ore] or 0) < cost then
                return false
            end
            local ok, res = invoke(digRemote, "BuyUpgrade", key)
            if ok and type(res) == "table" then
                applySnapshot(res.Snapshot)
            end
            if statusOf(ok, res) ~= "Upgraded" then
                return false
            end
            S.lastAction = string.format("upgraded %s -> %s", key, tostring(res.Level or lvl + 1))
            return true
        end)
    end

    -- one unit of work: enter the site, or break one block
    function Mine.step(keep)
        if not S.snap or os.clock() - S.lastInfo > 3 then
            refreshInfo()
        end
        if S.inSite and not S.dugLoaded then
            S.status = "resyncing site"
            invoke(digRemote, "Leave")
            S.inSite = false
            task.wait(0.2)
        end
        if not S.inSite or S.portalPing then
            S.portalPing = false
            S.status = "entering dig site"
            if not Mine.enter() then
                S.retryAt = os.clock() + 5
                task.wait(0.5)
            end
            return
        end
        if S.autoBuy then
            tryBuyPickaxe()
        end
        if S.autoUpgrade then
            tryUpgrade()
        end
        local target = pickTarget()
        if target then
            mineUntilBroken(target, keep)
        else
            S.status = "nothing left to dig, fresh site in " .. Mine.clock(resetIn())
            task.wait(1)
        end
    end

    if Mine.available and digUpdate then
        connect(digUpdate.OnClientEvent, function(ev, data)
            if ev == "Reset" and S.inSite then
                loadDug(data)
                S.status = "site reset"
            elseif ev == "Ores" and type(data) == "table" and S.snap and type(S.snap.Ores) == "table" then
                for k, v in pairs(data) do
                    if type(v) == "number" then
                        S.snap.Ores[k] = v
                    end
                end
            elseif ev == "Portal" then
                S.portalPing = true
            end
        end)
    end
end

---------------------------------------------------------------------------
-- fishing
---------------------------------------------------------------------------
local Fish = { available = fishCfg ~= nil and fishRemote ~= nil and fishUpdate ~= nil }
do
    if Fish.available then
        for key in pairs(fishCfg.Upgrades or {}) do
            F.upgrades[key] = true
        end
        connect(fishUpdate.OnClientEvent, function(ev, a)
            if ev == "HotSpot" then
                -- sent once with a position, and without one when the spot is gone
                F.hotSpotPos = typeof(a) == "Vector3" and a or nil
                F.hotSkipUntil = 0
            elseif ev == "Bite" then
                F.biteCastId = a
            elseif ev == "Escaped" then
                F.lastAction = "fish escaped"
            elseif ev == "Frenzy" then
                F.lastAction = "frenzy active"
            end
        end)
    end

    -- times (seconds after the hook) at which the needle crosses the middle of each zone
    local function buildReelClicks(res)
        local ok, clicks = pcall(function()
            local sim = fishCfg.NewReel(res)
            local out, prev = {}, 0
            local zone = res.ZoneSize or 0.3
            local window = (res.PerfectSize or zone * 0.4) * 0.4
            for _ = 1, 100 do
                if sim.Progress >= (res.Needed or 3) then
                    return out
                end
                local center = sim.ZoneStart + zone / 2
                local t, found = prev + fishCfg.ReelClickCooldown, nil
                local limit = t + 4
                while t < limit do
                    if math.abs(fishCfg.GetNeedlePosition(sim, t) - center) <= window then
                        found = t
                        break
                    end
                    t = t + 0.001
                end
                if not found then
                    return nil
                end
                table.insert(out, found)
                fishCfg.ApplyReelClick(sim, found)
                prev = found
            end
            return nil
        end)
        return ok and clicks or nil
    end

    local function dropCast(reason)
        if F.castId ~= nil then
            invoke(fishRemote, "Cancel", F.castId)
            F.castId = nil
        end
        if reason then
            F.lastAction = reason
        end
    end
    Fish.drop = dropCast

    function Fish.leave()
        dropCast()
        F.hover = false
        F.status = "idle"
    end

    -- one full cast -> bite -> hook -> reel
    function Fish.step(keep)
        local root = getRoot()
        if not root then
            task.wait(0.5)
            return
        end
        local hot = F.useHotspot and os.clock() >= F.hotSkipUntil and F.hotSpotPos or nil
        local castPos = hot or CFG.FISH_POINT
        local away = Vector3.new(root.Position.X - castPos.X, 0, root.Position.Z - castPos.Z)
        local nearest, farthest = (fishCfg.CastMinDistance or 12) + 2, (fishCfg.CastMaxDistance or 55) - 5
        if F.hover or away.Magnitude < nearest or away.Magnitude > farthest then
            if not Move.target or away.Magnitude < nearest or away.Magnitude > farthest then
                local dir = away.Magnitude > 1 and away.Unit or Vector3.new(1, 0, 0)
                Move.hold(castPos + dir * 22 + Vector3.new(0, 6, 0))
                task.wait(0.4)
            end
        end

        F.status = hot and "casting at hotspot" or "casting"
        F.biteCastId = nil
        local ok, res = invoke(fishRemote, "Cast", nil, castPos)
        local st = statusOf(ok, res)
        if st ~= "Cast" then
            F.lastAction = st == "Hoverboard" and "get off the hoverboard to fish" or ("cast: " .. st)
            if st == "NotWater" and hot then
                F.hotSkipUntil = os.clock() + 20
            elseif st ~= "TooFast" and st ~= "Hoverboard" then
                F.hover = true
            end
            task.wait(st == "Hoverboard" and 2 or 0.5)
            return
        end
        F.castId = res.CastId
        F.lastAction = res.HotSpot and "cast (hotspot)" or "cast"

        F.status = "waiting for bite"
        local deadline = os.clock() + 15
        while F.biteCastId ~= F.castId do
            if not keep() then
                return dropCast()
            end
            if os.clock() > deadline then
                return dropCast("bite timeout")
            end
            task.wait(0.04)
        end

        F.status = "hooking"
        local hookOk, hook = invoke(fishRemote, "Hook", F.castId)
        local hookAt = os.clock()
        st = statusOf(hookOk, hook)
        if st == "Caught" then
            F.catches = F.catches + 1
            F.lastAction = "caught!"
            F.castId = nil
            task.wait(0.2)
            return
        elseif st ~= "Hooked" then
            F.fails = F.fails + 1
            dropCast("hook: " .. st)
            task.wait(0.1)
            return
        end

        local clicks = buildReelClicks(hook)
        if not clicks or #clicks == 0 then
            F.fails = F.fails + 1
            dropCast("reel sim failed")
            task.wait(0.3)
            return
        end
        F.status = string.format("reeling (%d clicks)", #clicks)
        task.wait(math.max(0, clicks[#clicks] + 0.09 - (os.clock() - hookAt)))
        local reelOk, reel = invoke(fishRemote, "Reel", F.castId, clicks)
        F.castId = nil
        st = statusOf(reelOk, reel)
        if st == "Caught" then
            F.catches = F.catches + 1
            F.lastAction = "caught " .. tostring(reel.Tier or hook.Tier or "fish")
        else
            F.fails = F.fails + 1
            F.lastAction = "reel: " .. st
        end
        task.wait(0.15)
    end

    function Fish.tryUpgrade()
        if not Fish.available or not fishUpgradeReq then
            return
        end
        local money = currency("FishingCurrency")
        for key, def in pairs(fishCfg.Upgrades or {}) do
            local lvl = plr:GetAttribute("FishingUpgrade_" .. key) or 0
            if F.upgrades[key] and lvl < (def.MaxLevel or 999) then
                local ok, cost = pcall(fishCfg.GetUpgradeCost, key, lvl)
                if ok and type(cost) == "number" and money >= cost then
                    fishUpgradeReq:FireServer(key)
                    F.lastAction = "buying upgrade " .. tostring(key)
                    return
                end
            end
        end
    end
end

---------------------------------------------------------------------------
-- chests (free + key) and spin wheel
---------------------------------------------------------------------------
local Chest = { available = chestRemote ~= nil }
do
    local function serverNow()
        return os.time() + C.clockOffset
    end

    local function absorb(id, res)
        if type(res) ~= "table" then
            return
        end
        if type(res.ServerNow) == "number" then
            C.clockOffset = res.ServerNow - os.time()
        end
        if id and type(res.NextClaimAt) == "number" then
            C.cooldowns[id] = res.NextClaimAt
        end
    end

    function Chest.refresh()
        local ok, res = invoke(chestRemote, "Snapshot")
        if not ok or type(res) ~= "table" then
            return false
        end
        absorb(nil, res)
        if type(res.Chests) == "table" then
            C.defs = res.Chests
        end
        if type(res.Cooldowns) == "table" then
            for id, at in pairs(res.Cooldowns) do
                C.cooldowns[id] = at
            end
        end
        C.flags = { VIP = res.IsVIP == true, Volcano = res.HasVolcano == true, Group = true }
        if type(res.GroupId) == "number" and res.GroupId > 0 then
            local okG, inGroup = pcall(function() return plr:IsInGroupAsync(res.GroupId) end)
            C.flags.Group = okG and inGroup == true
        end
        C.haveSnapshot = true
        return true
    end

    local function chestFolder()
        local folder = Workspace:FindFirstChild("ChestRewards")
        if not folder or #folder:GetChildren() == 0 then
            Move.to(CFG.CHEST_HUB + Vector3.new(0, 4, 3))
            task.wait(1)
            folder = Workspace:FindFirstChild("ChestRewards")
        end
        return folder
    end

    local function locate(id, def)
        local folder = chestFolder()
        if not folder then
            return nil
        end
        if def.Requirement == "Key" then
            local model = folder:FindFirstChild(def.ModelName or id)
            local ok, pos = pcall(function()
                return model.PrimaryPart and model.PrimaryPart.Position or model:GetPivot().Position
            end)
            return ok and pos + Vector3.new(0, 4, 3) or nil
        end
        for _, d in ipairs(folder:GetDescendants()) do
            if d:IsA("BasePart") and (d.Name == def.PartName or d:GetAttribute("ChestRewardId") == id) then
                return d.Position + Vector3.new(0, 5, 0)
            end
        end
        local far = CFG.FREE_CHESTS[id]
        local part = far and def.PartName and loadPart({ "ChestRewards", def.PartName, at = far })
        return part and part.Position + Vector3.new(0, 5, 0) or nil
    end

    local function readyFree()
        for id, def in pairs(C.defs) do
            if type(def) == "table" and C.freePick[id] ~= false and C.flags[def.Requirement]
                and (C.cooldowns[id] or 0) <= serverNow()
                and (C.skip[id] or 0) <= os.clock() then
                return id, def
            end
        end
        return nil
    end

    function Chest.wantFree()
        return Chest.available and C.freeChests
            and ((not C.haveSnapshot and os.clock() >= C.nextFree) or readyFree() ~= nil)
    end

    function Chest.stepFree()
        if not C.haveSnapshot and not Chest.refresh() then
            C.nextFree = os.clock() + 15
            return
        end
        local id, def = readyFree()
        if not id then
            return
        end
        C.skip[id] = os.clock() + 60 -- only matters when the claim below doesn't set a cooldown
        local pos = locate(id, def)
        if not pos then
            C.lastAction = id .. ": chest not found"
            return
        end
        Move.hold(pos)
        task.wait(0.3)
        local st
        for try = 1, 3 do
            local ok, res = invoke(chestRemote, "Claim", id)
            absorb(id, type(res) == "table" and res or nil)
            st = statusOf(ok, res)
            if st == "MoveCloser" then
                Move.hold(pos - Vector3.new(0, 3, 0))
            elseif st ~= "Busy" and st ~= "RateLimited" and st ~= "ProfileLoading" then
                break
            end
            task.wait(0.5 * try)
        end
        if st == "Success" then
            C.opened = C.opened + 1
        end
        if st == "Cooldown" then
            C.skip[id] = os.clock() + 600
        end
        C.lastAction = id .. ": " .. st
    end

    function Chest.freeIds()
        local ids = {}
        for id, def in pairs(C.defs) do
            if type(def) == "table" and def.Requirement ~= "Key" then
                table.insert(ids, id)
            end
        end
        table.sort(ids)
        return ids
    end
    function Chest.keyChestIds()
        local ids = {}
        for id, def in pairs(C.defs) do
            if type(def) == "table" and def.Requirement == "Key" then
                table.insert(ids, id)
            end
        end
        table.sort(ids)
        return ids
    end

    local function keyCount(id)
        local ok, res = invoke(chestRemote, "KeyCount", id)
        if ok and type(res) == "table" and res.Locked ~= true then
            return tonumber(res.Amount) or 0
        end
        return 0
    end

    -- opens up to `limit` chests in one request. returns "Success", "NoKeys" or the server status
    function Chest.openKey(pick, limit)
        if not C.haveSnapshot then
            Chest.refresh()
        end
        local parts, result = {}, "NoKeys"
        for _, id in ipairs(Chest.keyChestIds()) do
            local have = keyCount(id)
            table.insert(parts, id .. " " .. have)
            if result == "NoKeys" and have > 0 and (pick == "Auto" or pick == id or type(pick) == "table" and pick[id] ~= false) and (C.skip[id] or 0) <= os.clock() then
                local pos = locate(id, C.defs[id])
                if not pos then
                    result = "chest not found"
                else
                    Move.hold(pos)
                    task.wait(0.25)
                    local most = math.max(10, tonumber(plr:GetAttribute("MasteryKeyOpenMax")) or 0)
                    local ok, res = invoke(chestRemote, "Claim", id, math.min(have, most, limit or most))
                    result = statusOf(ok, res)
                    if result == "Success" then
                        C.opened = C.opened + (tonumber(res.KeysUsed) or 1)
                    end
                end
                if result ~= "Success" and result ~= "Busy" and result ~= "RateLimited" then
                    C.skip[id] = os.clock() + 60
                end
                C.lastAction = id .. ": " .. result
            end
        end
        C.keysText = #parts > 0 and table.concat(parts, " | ") or "-"
        return result
    end

    function Chest.stepKeys()
        local st = Chest.openKey(C.keyPick)
        if st == "NoKeys" then
            C.nextKeys = os.clock() + 30
        end
        task.wait(0.6)
    end

    -- wheel -------------------------------------------------------------
    local function wheels()
        return wheelCfg and type(wheelCfg.Wheels) == "table" and wheelCfg.Wheels or {}
    end
    function Chest.wheelName(id, def)
        return tostring(def.DisplayName or def.Title or def.TicketName or id)
    end
    -- wheels that stand in the world right now: { label, id }
    function Chest.wheelList()
        local out = {}
        for id, def in pairs(wheels()) do
            local there = findPath(Workspace, { "Machines", def.ModelName }) ~= nil
            local christmas = string.find(string.lower(tostring(id) .. tostring(def.ModelName)), "christmas") ~= nil
            local name = christmas and "Christmas Wheel" or tostring(id) == "Normal" and "Normal Wheel" or tostring(id) .. " Wheel"
            table.insert(out, { name .. (there and "" or " (not in this server)"), id, there })
        end
        table.sort(out, function(a, b) return a[1] < b[1] end)
        return out
    end

    local function prizeText(res)
        local r = type(res) == "table" and res.Reward
        if type(r) ~= "table" then
            return "?", false
        end
        local name = tostring(r.Name or r.DisplayName or r.Type or "?")
        return name .. (r.Amount and " x" .. tostring(r.Amount) or ""), string.sub(name, 1, 5) == "Huge "
    end

    -- one round on a wheel that has a ticket. fast = keep spinning until the tickets are gone.
    -- returns "Success", "NoTickets" or the server status
    local gap = 0.05 -- finds the shortest pause the server takes by itself
    function Chest.spin(only, fast)
        local result = "NoTickets"
        for id, def in pairs(wheels()) do
            local machine = (only == nil or only == id) and findPath(Workspace, { "Machines", def.ModelName })
            local ok, res = false, nil
            if machine then
                ok, res = invoke(spinRemote, "Enter", id) -- also hands out the daily free ticket
            end
            local tickets = ok and type(res) == "table" and tonumber(res.Tickets) or 0
            if tickets >= 1 then
                local pad = loadPart({ "Machines", def.ModelName, def.PadPartName })
                if pad then
                    -- next to the pad: standing on it opens the wheel camera
                    Move.hold(pad.Position + Vector3.new(pad.Size.X / 2 + 2.5, 4, 0))
                    task.wait(0.3)
                end
                local started, refused, moved = os.clock(), 0, false
                repeat
                    local count = math.clamp(tonumber(plr:GetAttribute("MasterySpinMulti")) or 1, 1, tickets)
                    ok, res = invoke(spinRemote, "Spin", id, count)
                    result = statusOf(ok, res)
                    if result == "Success" then
                        refused = 0
                        C.spins = C.spins + count
                        C.ticketsLeft = tonumber(res.Tickets) or tickets - count
                        tickets = C.ticketsLeft
                        local text, huge = prizeText(res)
                        C.lastPrize = text
                        C.prizes, C.sessionSpins, C.spinAt = C.prizes or {}, (C.sessionSpins or 0) + count, os.clock()
                        for name, n in pairs((Hooks.flat({ res.Reward }))) do
                            C.prizes[name] = (C.prizes[name] or 0) + n
                        end
                        if huge then
                            Alerts.huge("Huge from the wheel: " .. text, text)
                        end
                        gap = math.max(gap * 0.93, 0.02)
                    elseif result == "MoveCloser" and pad and not moved then
                        moved = true
                        Move.hold(pad.Position + Vector3.new(0, 4, 0))
                        task.wait(0.3)
                    elseif result == "Busy" or result == "RateLimited" then
                        refused = refused + 1
                        gap = math.min(gap * 1.3 + 0.04, 1.2)
                    else
                        break
                    end
                    C.lastAction = "wheel " .. tostring(id) .. ": " .. result
                    task.wait(fast and gap or result ~= "Success" and 0.4 or 0)
                until not fast and (result == "Success" or refused > 3 or moved and result ~= "MoveCloser") or tickets < 1 or refused > 25
                    or not (S.running and (C.autoSpin or not fast)) or os.clock() - started > 60
                C.lastAction = "wheel " .. tostring(id) .. ": " .. result
                return result
            end
        end
        return result
    end

    function Chest.stepSpin()
        local st = Chest.spin(C.wheel, C.fastSpin)
        if st == "Success" or st == "Busy" or st == "RateLimited" then
            task.wait(C.fastSpin and 0.1 or 1)
        else
            C.nextSpin = os.clock() + 60
        end
    end
end

---------------------------------------------------------------------------
-- rank automation
---------------------------------------------------------------------------
local Rank = { available = fireData ~= nil and initRemote ~= nil }
do
    local function applyRankState(s)
        if type(s) ~= "table" then
            return
        end
        R.state = s
        R.quests = type(s.Quests) == "table" and s.Quests or {}
        R.rank = tonumber(s.Rank) or R.rank
        R.stars = tonumber(s.RankStars) or R.stars
        R.claimed = tonumber(s.ClaimedIndex) or R.claimed
        local rk = rankSettings and rankSettings[R.rank]
        if rk then
            R.totalRewards = #(rk.Rewards or {})
            R.totalStars = 0
            for _, v in ipairs(rk.StarsRequirements or {}) do
                R.totalStars = R.totalStars + (tonumber(v) or 0)
            end
        end
    end

    -- progress arrives through UpdateData; the full profile is only pulled when it's stale
    local function refresh(maxAge)
        if os.clock() - R.lastRefresh < maxAge then
            return
        end
        R.lastRefresh = os.clock()
        local ok, res = invoke(initRemote)
        if ok and type(res) == "table" then
            R.data = res
            applyRankState(res.RankRewards)
        end
    end
    Rank.refresh = refresh

    if updateDataEvent then
        connect(updateDataEvent.OnClientEvent, function(key, val)
            if key == "RankRewards" then
                applyRankState(val)
            elseif key == "ChestRewards" and type(val) == "table" then
                for id, at in pairs(val) do
                    if type(at) == "number" then
                        C.cooldowns[id] = at
                    end
                end
            end
        end)
    end

    -- claiming the last reward of a rank is what ranks you up
    function Rank.claimNext()
        local rk = rankSettings and rankSettings[R.rank]
        if not rk then
            return false
        end
        local nextIdx = R.claimed + 1
        if nextIdx > #(rk.Rewards or {}) then
            return false
        end
        local need = 0
        for i = 1, nextIdx do
            need = need + (tonumber(rk.StarsRequirements[i]) or 0)
        end
        if R.stars < need then
            return false
        end
        local oldRank, oldClaimed = R.rank, R.claimed
        invoke(fireData, "ClaimRankReward", nextIdx)
        task.wait(0.3)
        refresh(0)
        if R.rank ~= oldRank then
            R.claims = R.claims + 1
            R.lastAction = "ranked up to " .. R.rank
            return true
        elseif R.claimed ~= oldClaimed then
            R.claims = R.claims + 1
            R.lastAction = "claimed reward " .. nextIdx
            return true
        end
        return false
    end

    local function questState(typeName)
        for _, q in ipairs(R.quests) do
            if (q.Type or q.Id) == typeName then
                return tonumber(q.Progress) or 0, tonumber(q.Target) or 0
            end
        end
        return nil
    end

    local refused = {}
    local function findOwned(tabName, pred)
        local inv = R.data and R.data.Inventory
        local tab = type(inv) == "table" and inv[tabName]
        local bestName, bestAmt
        for name, info in pairs(type(tab) == "table" and tab or {}) do
            local amt = type(info) == "table" and info.Locked ~= true and tonumber(info.Amount) or 0
            if amt > 0 and (refused[name] or 0) <= os.clock() and (not pred or pred(string.lower(tostring(name)))) and (not bestAmt or amt > bestAmt) then
                bestName, bestAmt = name, amt
            end
        end
        return bestName
    end

    local function has(...)
        local words = { ... }
        return function(n)
            for _, w in ipairs(words) do
                if string.find(n, w, 1, true) then
                    return true
                end
            end
            return false
        end
    end

    local function questKeep()
        return S.running and R.autoQuests
    end

    -- runs step(cur, tgt) until the quest is done. step returns false (+ reason) to give up.
    -- stall = seconds without any progress before giving up (big quests may run for ages)
    local function runQuest(typeName, stall, step)
        local lastCur, movedAt = nil, os.clock()
        while questKeep() do
            refresh(5)
            local cur, tgt = questState(typeName)
            if cur == nil or cur >= tgt then
                R.questsDone = R.questsDone + 1
                R.lastAction = "quest done: " .. typeName
                return true
            end
            if cur ~= lastCur then
                lastCur, movedAt = cur, os.clock()
            elseif os.clock() - movedAt > stall then
                R.lastAction = "stalled: " .. typeName
                return false
            end
            R.status = string.format("%s %d/%d", typeName, cur, tgt)
            local go, why = step(cur, tgt)
            if go == false then
                R.lastAction = typeName .. ": " .. tostring(why or "failed")
                return false
            end
            task.wait(0.05)
        end
        return true
    end

    -- use items ---------------------------------------------------------
    local ROMAN = { "i", "ii", "iii", "iv", "v" }
    local findBreakable
    local function useQuest(typeName)
        local tab, pred = "Items", nil
        local tier = string.match(typeName, "^UsePotionT(%d)$")
        if typeName == "UseFruits" then
            tab = "Fruits"
        elseif typeName == "UsePotions" then
            tab = "Potions"
        elseif tier then
            tab = "Potions"
            local suffix = " " .. tostring(ROMAN[tonumber(tier)])
            pred = function(n)
                return string.sub(n, -#suffix) == suffix or (tier == "5" and string.sub(n, -3) == " vi") -- "Tier 5+"
            end
        elseif typeName == "UseTNT" then
            pred = has("tnt")
        else
            pred = has("tnt", "clover", "magnet", "gum") -- cheap boosts only, never boxes, bags or keys
        end
        if tab == "Items" then -- TNT is only accepted inside a farming area
            local spot = Rank.areas()[1]
            local hub = spot and spot.center + Vector3.new(0, 3, 0) or CFG.BREAK_HUB
            Move.hold(hub)
            task.wait(1.5)
            local near = findBreakable(nil, hub, 400)
            if near then
                Move.hold(near.pos + Vector3.new(0, 5, 4))
                task.wait(0.8)
            end
        end
        local lastItem, lastCur, dry = nil, nil, 0
        return runQuest(typeName, 40, function(cur)
            -- a fruit or potion that is already maxed out is taken without counting: move on to another one
            if lastItem and cur == lastCur then
                dry = dry + 1
                if dry >= 2 then
                    refused[lastItem] = os.clock() + 600
                    dry = 0
                end
            else
                dry = 0
            end
            lastCur = cur
            refresh(3)
            local item = findOwned(tab, pred)
            lastItem = item
            if not item and tier and Rank.craftPotion(tonumber(tier), 1) then
                refresh(0)
                item = findOwned(tab, pred)
            end
            if not item then
                return false, "no item left"
            end
            local okUse, res = invoke(fireData, "UseItem", item)
            if not okUse or type(res) == "table" and res.Success == false then
                local cool = type(res) == "table" and tonumber(string.match(tostring(res.Message), "Wait ([%d%.]+)s"))
                refused[item] = os.clock() + (cool and cool + 0.3 or 60)
                if cool and cool < 40 and not findOwned(tab, pred) then -- everything is on cooldown: wait it out
                    task.wait(cool + 0.3)
                end
                R.lastUse = item .. ": " .. tostring(type(res) == "table" and res.Message or res)
            else
                R.lastUse = item .. ": used"
            end
            local deadline = os.clock() + 1.2 -- wait until it has counted
            while questState(typeName) == cur and os.clock() < deadline do
                task.wait(0.05)
            end
        end)
    end

    -- breakables --------------------------------------------------------
    -- the game parents them straight to workspace, named after their id ("<id>" or "<id>_Stage")
    function findBreakable(kind, center, radius)
        local root = getRoot()
        if not root then
            return nil
        end
        local best, bestDist
        for _, d in ipairs(Workspace:GetChildren()) do
            local id = d:GetAttribute("BreakableId")
            if type(id) == "string" and (d:IsA("Model") or d:IsA("BasePart")) then
                local match = kind == nil or d:GetAttribute("BreakableCategory") == kind
                if match then
                    local pos = d:GetPivot().Position
                    local dist = (pos - root.Position).Magnitude
                    local inArea = not center or (pos - center).Magnitude <= radius
                    if inArea and (not bestDist or dist < bestDist) then
                        best, bestDist = { id = id, pos = pos }, dist
                    end
                end
            end
        end
        return best
    end

    local function breakableAlive(id)
        return Workspace:FindFirstChild(id) ~= nil or Workspace:FindFirstChild(id .. "_Stage") ~= nil
    end

    -- ToggleAttack is a toggle keyed by breakable id: send it once, then wait for the break
    local attacked = {}
    local function breakOne(target)
        Move.hold(target.pos + Vector3.new(0, 4, 3.5))
        task.wait(0.15)
        if os.clock() - (attacked[target.id] or -math.huge) > 30 then
            attacked[target.id] = os.clock() -- a second toggle inside this window would call the pets off
            breakableEvent:FireServer("ToggleAttack", target.id)
        end
        local deadline = os.clock() + 12
        while questKeep() and breakableAlive(target.id) and os.clock() < deadline do
            task.wait(0.1)
        end
        if breakableAlive(target.id) then
            return false
        end
        attacked[target.id] = nil
        return true
    end

    -- the game's own Auto Farm (HUD button) clears the zone you stand in, much faster than single targets
    local farming = false
    local function setAutoFarm(on)
        if not autoFarmReq then
            return false
        end
        if on ~= (plr:GetAttribute("AutoFarmArea") ~= nil) then
            autoFarmReq:FireServer(on)
            local deadline = os.clock() + 3
            while on ~= (plr:GetAttribute("AutoFarmArea") ~= nil) and os.clock() < deadline do
                task.wait(0.1)
            end
        end
        farming = on
        return on == (plr:GetAttribute("AutoFarmArea") ~= nil)
    end
    function Rank.cleanup()
        if farming then
            setAutoFarm(false)
        end
    end

    -- eggs --------------------------------------------------------------
    -- some eggs stand in their area and again at spawn: always the one next to you
    local function findEggPart(name)
        local root = getRoot()
        local best, bestDist
        for _, m in ipairs(root and Workspace:FindFirstChild("Eggs") and Workspace.Eggs:GetChildren() or {}) do
            if m.Name == name then
                local egg = m:FindFirstChild("Egg") or m
                local part = egg:IsA("BasePart") and egg or egg:FindFirstChildWhichIsA("BasePart", true)
                    or m:FindFirstChildWhichIsA("BasePart", true)
                local dist = part and (part.Position - root.Position).Magnitude
                if part and (not bestDist or dist < bestDist) then
                    best, bestDist = part, dist
                end
            end
        end
        return best, bestDist
    end
    function Rank.eggReady(name)
        local _, dist = findEggPart(name)
        return dist ~= nil and dist < 80
    end

    local function hatchAmount(name)
        local most = 1
        local pass = shopConfig and shopConfig.Gamepasses and shopConfig.Gamepasses.OctupleHatch
        if pass then
            most = math.min((pass.BaseHatchAmount or 1) + math.floor(tonumber(plr:GetAttribute("HatchBonus")) or 0),
                pass.MaxHatchAmount or 1)
        end
        local egg = eggModule and eggModule.GetEgg(name)
        if egg and type(egg.Cost) == "number" and egg.Cost > 0 and not eggModule.IsFreeEggsEventActive(name) then
            most = math.min(most, math.floor(currency(egg.Currency) / egg.Cost))
        end
        return most
    end

    local function hatchZone(name)
        if plr:GetAttribute("AutoFarmArea") ~= nil and not setAutoFarm(false) then
            return false, "the game's Auto Farm won't turn off"
        end
        local amount = hatchAmount(name)
        if amount < 1 then
            return false, "can't afford " .. name
        end
        local part = findEggPart(name)
        if not part then
            return false, name .. " not found"
        end
        Move.hold(part.Position + Vector3.new(0, 4, 3))
        task.wait(0.25)
        local guid = HttpService:GenerateGUID(false)
        local ok, res = invoke(fireData, "BuyEggData", { name, amount, guid })
        if not ok or type(res) ~= "table" then
            return false, "hatch refused"
        end
        if confirmHatch and res.Pending ~= true then
            for i = 1, tonumber(res[2]) or 0 do
                confirmHatch:FireServer({ PresentationId = guid, Index = i })
            end
        end
        return true
    end

    Rank.hatchEgg = hatchZone

    -- areas -------------------------------------------------------------
    -- every area this account owns, best first. the game counts the normal and the Christmas world, so both
    -- are candidates and the first one that moves the quest is remembered
    local function areaCenter(folder)
        local areas = Workspace:FindFirstChild("Areas")
        local node = areas and (areas:FindFirstChild(folder) or findPath(areas, { "ChristmasEvent", folder }))
        local sum, n = Vector3.zero, 0
        for _, d in ipairs(node and node:GetChildren() or {}) do
            if d.Name == "Upgrade" or d.Name == "UpgradeDecor" then
                sum, n = sum + d:GetPivot().Position, n + 1
            end
        end
        return n > 0 and sum / n or nil
    end
    local areaCache, areaAt = nil, -math.huge
    function Rank.areas()
        if areaCache and os.clock() - areaAt < 20 then
            return areaCache
        end
        local unlocked, out = R.data and R.data.Zones, {}
        for key, zone in pairs(type(unlocked) == "table" and type(zonesModule) == "table" and zonesModule or {}) do
            if type(zone) == "table" and unlocked[key] == true and type(zone.Folder) == "string" then
                local center = areaCenter(zone.Folder)
                if center then
                    local price = type(zone.Price) == "table" and tonumber(zone.Price[2]) or 0
                    table.insert(out, {
                        key = key, name = string.match(tostring(zone.Display), "^[~%s]*(.-)[~%s]*$"), center = center, egg = zone.EggName,
                        event = zone.Event ~= nil, rank = tonumber(zone.Order) or price / 1e9,
                        folder = zone.Folder,
                    })
                end
            end
        end
        table.sort(out, function(a, b)
            if a.event ~= b.event then
                return not a.event
            end
            return a.rank > b.rank
        end)
        areaCache, areaAt = #out > 0 and out or nil, os.clock()
        return out
    end
    local worldPick = { area = nil, egg = nil } -- "normal" or "event", once we know what the quest counts
    -- best area of each world, the proven one first
    local function bestAreas(what)
        local normal, event
        for _, a in ipairs(Rank.areas()) do
            if a.event then
                event = event or a
            else
                normal = normal or a
            end
        end
        local out = {}
        if worldPick[what] == "event" then
            table.insert(out, event)
            table.insert(out, normal)
        else
            table.insert(out, normal)
            table.insert(out, event)
        end
        return out
    end
    function Rank.bestText()
        local a = bestAreas("area")[1]
        local e = bestAreas("egg")[1]
        return "Best area: " .. (a and a.name or "?") .. " | Best egg: " .. (e and tostring(e.egg) or "?")
    end

    local function goArea(area, y)
        Move.hold(area.center + Vector3.new(0, y or 3, 0))
        local deadline = os.clock() + 6
        while questKeep() and os.clock() < deadline and not findBreakable(nil, area.center, 140) do
            task.wait(0.2)
        end
    end

    -- sends the pets at everything around, wanted kinds first
    local sentAt = {}
    local function attackAround(kind, center, range)
        local near, active = {}, 0
        for _, d in ipairs(Workspace:GetChildren()) do
            local id = d:GetAttribute("BreakableId")
            if type(id) == "string" and (d:IsA("Model") or d:IsA("BasePart")) then
                local dist = (d:GetPivot().Position - center).Magnitude
                if dist <= range then
                    if os.clock() - (sentAt[id] or -1e9) < 20 then
                        active = active + 1
                    else
                        table.insert(near, { id, dist + (kind and d:GetAttribute("BreakableCategory") ~= kind and 1000 or 0) })
                    end
                end
            end
        end
        table.sort(near, function(a, b) return a[2] < b[2] end)
        local most = math.clamp(tonumber(plr:GetAttribute("MaxEquip")) or 8, 4, 16)
        for i = 1, math.min(#near, most - active) do
            sentAt[near[i][1]] = os.clock()
            breakableEvent:FireServer("ToggleAttack", near[i][1])
        end
        return #near + active
    end

    -- quests that all move while you farm one spot
    local FARM = {
        BreakBreakablesBestArea = true, BreakBreakables = true, BreakDiamonds = true, EarnDiamonds = true,
        CollectPotion = true, CollectEnchant = true, CollectLootbags = true,
    }
    local function openQuest(typeName)
        local cur, tgt = questState(typeName)
        return cur ~= nil and cur < tgt
    end

    local function nearestPickup(center)
        local root = getRoot()
        local best, bestDist
        for _, folderName in ipairs({ "Lootbags", "Orbs" }) do
            local folder = root and Workspace:FindFirstChild(folderName)
            for _, d in ipairs(folder and folder:GetChildren() or {}) do
                if d:IsA("BasePart") or d:IsA("Model") then
                    local pos = d:GetPivot().Position
                    local dist = (pos - root.Position).Magnitude + (folderName == "Orbs" and 60 or 0)
                    if (pos - center).Magnitude < 160 and (not bestDist or dist < bestDist) then
                        best, bestDist = pos, dist
                    end
                end
            end
        end
        return best
    end

    -- one farm for all of them: best area, the game's own Auto Farm, loot picked up on the way
    local function farmQuest(typeName)
        local spots = bestAreas("area")
        if #spots == 0 then
            return runQuest(typeName, 1, function() return false, "no area found" end)
        end
        if typeName ~= "BreakBreakablesBestArea" and not openQuest("BreakBreakablesBestArea") then
            for _, a in ipairs(Rank.areas()) do -- plain farming may step down when the best area is too hard for the pets
                if not table.find(spots, a) and not a.event then
                    table.insert(spots, a)
                end
            end
        end
        local spot, auto, autoAt = 0, typeName ~= "BreakDiamonds", 0
        local lastCur, movedAt, lastSum = nil, 0, nil
        local function farmSum() -- progress of everything that moves here, so one slow quest doesn't chase us away
            local sum = 0
            for _, q in ipairs(R.quests) do
                if FARM[q.Type or q.Id] then
                    sum = sum + (tonumber(q.Progress) or 0)
                end
            end
            return sum
        end
        local function nextSpot()
            setAutoFarm(false)
            spot = spot + 1
            local area = spots[spot]
            if not area then
                return nil
            end
            R.where = area.name
            goArea(area)
            if auto then
                setAutoFarm(true)
            end
            autoAt, movedAt = os.clock(), os.clock()
            return area
        end
        local area = nextSpot()
        local ok, res = pcall(runQuest, typeName, 120, function(cur)
            if cur ~= lastCur then
                if lastCur and typeName == "BreakBreakablesBestArea" and area then
                    worldPick.area = area.event and "event" or "normal"
                end
                lastCur, movedAt = cur, os.clock()
            end
            local sum = farmSum()
            if sum ~= lastSum and typeName ~= "BreakBreakablesBestArea" then
                movedAt = os.clock()
            end
            lastSum = sum
            if os.clock() - movedAt > (typeName == "BreakBreakablesBestArea" and 14 or 25) then
                area = nextSpot()
                if not area then
                    return false, "nothing counts here"
                end
            end
            if plr:GetAttribute("AutoFarmArea") == nil then
                if auto and os.clock() - autoAt > 3 then -- the game refuses it for a moment after switching it off
                    autoAt = os.clock()
                    setAutoFarm(true)
                end
                attackAround(typeName == "BreakDiamonds" and "Gems" or nil, area.center, 90)
            end
            if string.sub(typeName, 1, 7) == "Collect" or openQuest("CollectLootbags") or openQuest("CollectPotion") or openQuest("CollectEnchant") then
                local pos = nearestPickup(area.center)
                if pos then
                    Move.hold(pos + Vector3.new(0, 3, 0))
                    task.wait(0.2)
                    return
                end
                Move.hold(area.center + Vector3.new(0, 3, 0))
            end
            task.wait(0.35)
        end)
        setAutoFarm(false)
        if not ok then
            error(res, 0)
        end
        return res
    end

    -- big chests only stand in some areas: take what is up, then go on to the next one
    local function bigChestQuest(typeName)
        local spots = {}
        local areas = Workspace:FindFirstChild("Areas")
        for _, a in ipairs(Rank.areas()) do
            local node = areas and (areas:FindFirstChild(a.folder) or findPath(areas, { "ChristmasEvent", a.folder }))
            if node and node:FindFirstChild("ChestArea") then
                table.insert(spots, a)
            end
        end
        table.sort(spots, function(a, b) -- weak chests are quickest
            if a.event ~= b.event then
                return b.event
            end
            return a.rank < b.rank
        end)
        local i, empty = 0, 0
        return runQuest(typeName, 240, function()
            local target = i > 0 and findBreakable("Chests", spots[i].center, 160)
            if target then
                empty = 0
                Move.hold(target.pos + Vector3.new(0, 4, 6))
                if os.clock() - (sentAt[target.id] or -1e9) > 60 then -- it is a switch: twice calls the pets off
                    sentAt[target.id] = os.clock()
                    breakableEvent:FireServer("ToggleAttack", target.id)
                end
                local deadline = os.clock() + 50
                while questKeep() and breakableAlive(target.id) and os.clock() < deadline do
                    task.wait(0.15)
                end
                R.lastUse = string.format("big chest in %s: %s", spots[i].name, breakableAlive(target.id) and "too hard" or "broken")
                if not breakableAlive(target.id) then
                    task.wait(0.5)
                    return
                end
            end
            if #spots == 0 or empty > #spots * 3 then
                return false, "no big chest up"
            end
            i, empty = i % #spots + 1, empty + 1
            R.where = spots[i].name
            goArea(spots[i])
            task.wait(1.2)
        end)
    end

    -- eggs ----------------------------------------------------------------
    local function bestEggSpot(area)
        local best, bestDist
        for _, m in ipairs(Workspace:FindFirstChild("Eggs") and Workspace.Eggs:GetChildren() or {}) do
            if m.Name == area.egg then
                local dist = (m:GetPivot().Position - area.center).Magnitude
                if not bestDist or dist < bestDist then
                    best, bestDist = m:GetPivot().Position, dist
                end
            end
        end
        return best or area.center
    end
    local function hatchQuest(typeName)
        local spots, spot, area, fails, at = bestAreas("egg"), 0, nil, 0, nil
        local lastCur, movedAt, hatches = nil, os.clock(), 0
        local function nextSpot()
            spot = spot + 1
            area = spots[spot]
            if area then
                setAutoFarm(false)
                R.where = area.name
                at = bestEggSpot(area)
                Move.hold(at + Vector3.new(0, 4, 5))
                local deadline = os.clock() + 6
                while questKeep() and not Rank.eggReady(area.egg) and os.clock() < deadline do
                    task.wait(0.2)
                end
                movedAt, hatches = os.clock(), 0
            end
            return area
        end
        if not nextSpot() then
            return runQuest(typeName, 1, function() return false, "no egg found" end)
        end
        return runQuest(typeName, typeName == "HatchBestEgg" and 60 or 240, function(cur)
            if cur ~= lastCur then
                if lastCur and typeName == "HatchBestEgg" then
                    worldPick.egg = area.event and "event" or "normal"
                end
                lastCur, movedAt = cur, os.clock()
            elseif typeName == "HatchBestEgg" and hatches >= 5 and os.clock() - movedAt > 8 then
                if not nextSpot() then
                    return false, "the game counts another egg"
                end
            end
            local egg = eggModule and eggModule.GetEgg(area.egg)
            if egg and R.reserve > 0 and currency(egg.Currency) < R.reserve then
                return false, "below your coin reserve"
            end
            -- pets keep farming next to the egg, so break quests move at the same time
            attackAround(openQuest("BreakDiamonds") and "Gems" or nil, at, 80)
            local ok, why = hatchZone(area.egg)
            fails = ok and 0 or fails + 1
            hatches = hatches + (ok and 1 or 0)
            if fails >= 5 then
                return false, why
            end
            task.wait(ok and 0.6 or 0.9) -- the server refuses anything faster
        end)
    end

    -- machines ------------------------------------------------------------
    -- only plain pets out of the normal area eggs: never Huge, exclusive, event or Christmas ones
    local CHEAP = { Basic = 1, Rare = 2, Epic = 3, Legendary = 4 }
    local petCatalog = serverModule("PetCatalog")
    local machineCfg = serverModule("MachineConfig")
    local areaPets
    local function fromAreaEgg(name)
        if not areaPets then
            areaPets = {}
            local names = { ["Starter Egg"] = true }
            for _, zone in pairs(type(zonesModule) == "table" and zonesModule or {}) do
                if type(zone) == "table" and zone.Event == nil and type(zone.EggName) == "string" then
                    names[zone.EggName] = true
                end
            end
            for egg in pairs(names) do
                local def = eggModule and eggModule.GetEgg(egg)
                for pet in pairs(def and type(def.Pets) == "table" and def.Pets or {}) do
                    areaPets[pet] = true
                end
            end
        end
        return areaPets[(string.gsub(string.gsub(name, "^Inverted ", ""), "^Chroma ", ""))] == true
    end
    local function spare(variant)
        local out = {}
        for _, p in pairs(R.data and R.data.PetStacks or {}) do
            local name = type(p) == "table" and p.Name
            if name and (tonumber(p.Count) or 0) > 0 and p.Locked ~= true and petCatalog then
                local isInv, isChr = string.sub(name, 1, 9) == "Inverted ", string.sub(name, 1, 7) == "Chroma "
                local mine = isInv and "Inverted" or isChr and "Chroma" or "Normal"
                local okS, info = pcall(petCatalog.GetSettings, name)
                local okH, huge = pcall(petCatalog.IsHugeOrAbove, name)
                local tier = okS and type(info) == "table" and CHEAP[info.Rarity]
                if mine == variant and tier and okH and not huge and fromAreaEgg(name) then
                    table.insert(out, { name = name, by = p.RedeemedBy, count = p.Count, tier = tier })
                end
            end
        end
        table.sort(out, function(a, b) return a.count - a.tier * 1e4 > b.count - b.tier * 1e4 end)
        return out
    end
    Rank.spare = spare
    function Rank.machineSpot(kind)
        local folder = Workspace:FindFirstChild("Machines")
        for _, m in ipairs(folder and folder:GetChildren() or {}) do
            local name = string.lower(m.Name)
            if string.find(name, string.lower(kind), 1, true) or kind == "Chroma" and string.find(name, "^rb") then
                return m:GetPivot().Position + Vector3.new(0, 4, 6)
            end
        end
        return kind == "Chroma" and Vector3.new(-941, 18, 706) or nil
    end
    local function craft(kind, want)
        local def = machineCfg and machineCfg[kind]
        if not def then
            return false, "machine not found"
        end
        for _, s in ipairs(spare(def.InputVariant)) do
            local n = math.min(want, s.count // def.PetsRequired)
            if n > 0 then
                local at = Rank.machineSpot(kind)
                if at and (not Move.target or (Move.target - at).Magnitude > 1) then
                    Move.hold(at)
                    task.wait(1)
                end
                if currency("Currency2") < n * def.PricePerOutput then
                    return false, "not enough Diamonds"
                end
                local ok, res, extra = pcall(function()
                    return fireData:InvokeServer(def.RemoteKey, { uids = {}, stacks = { { Name = s.name, RedeemedBy = s.by, Amount = n * def.PetsRequired } } })
                end)
                local info = type(extra) == "table" and extra or type(res) == "table" and res or {}
                R.lastUse = string.format("%s: %dx %s -> %s", kind, n * def.PetsRequired, s.name, ok and (res == true or info.Success == true) and "ok" or tostring(info.Message or res))
                if ok and (res == true or info.Success == true) then
                    return true
                end
                return false, R.lastUse
            end
        end
        return false, "no spare pets"
    end
    local function machineQuest(typeName)
        local kind = typeName == "MakeChroma" and "Chroma" or "Inverted"
        local fails = 0
        return runQuest(typeName, 60, function(cur, tgt)
            R.lastRefresh = -math.huge
            refresh(0)
            local ok, why = craft(kind, tgt - cur)
            if not ok and kind == "Chroma" and why == "no spare pets" then -- make the Inverted ones first
                ok, why = craft("Inverted", (tgt - cur) * 4)
            end
            fails = ok and 0 or fails + 1
            if fails >= 2 then
                return false, why
            end
            task.wait(1)
        end)
    end

    -- a missing potion tier can be made from the tier below
    local upgradeCfg = serverModule("ItemUpgradeConfig")
    local function craftPotion(tier, want)
        if not (R.craft and upgradeCfg and tier and tier > 1) then
            return false
        end
        local inv = R.data and R.data.Inventory and R.data.Inventory.Potions or {}
        local best
        for name, e in pairs(inv) do
            local up = upgradeCfg.GetUpgrade(name)
            local have = type(e) == "table" and e.Locked ~= true and tonumber(e.Amount) or 0
            if up and up.Tier == tier - 1 and have >= up.Required and (not best or have > best.have) then
                best = { name = name, have = have, up = up }
            end
        end
        if not best then
            return false
        end
        local n = math.min(want, best.have // best.up.Required)
        if currency("Currency2") < n * best.up.Diamonds then
            return false
        end
        local ok, res = invoke(fireData, upgradeCfg.RemoteKey, { Upgrades = { { Name = best.name, Count = n } } })
        R.lastRefresh = -math.huge
        return ok and type(res) == "table" and res.Success == true
    end
    Rank.craftPotion = craftPotion

    local function mineQuest(typeName)
        if not Mine.available then
            return false
        end
        S.questMode = true
        local ok, res = pcall(runQuest, typeName, 180, function()
            Mine.step(questKeep)
            if S.retryAt > os.clock() then
                return false, S.status
            end
        end)
        S.questMode = false
        S.retryAt = 0
        Mine.leave()
        if not ok then
            error(res, 0)
        end
        return res
    end

    local function fishQuest(typeName)
        if not Fish.available then
            return false
        end
        local fails = 0
        local ok, res = pcall(runQuest, typeName, 180, function()
            local before = F.catches
            Fish.step(questKeep)
            fails = F.catches > before and 0 or fails + 1
            if fails >= 8 then
                return false, F.lastAction
            end
        end)
        Fish.leave()
        if not ok then
            error(res, 0)
        end
        return res
    end

    local function keyQuest(typeName)
        local fails = 0
        return runQuest(typeName, 90, function(cur, tgt)
            local st = Chest.openKey("Auto", tgt - cur)
            if st == "NoKeys" then
                return false, "no keys"
            end
            fails = st == "Success" and 0 or fails + 1
            if fails >= 4 then
                return false, st
            end
            task.wait(0.6)
        end)
    end

    local function spinQuest(typeName)
        local fails = 0
        return runQuest(typeName, 90, function()
            local st = Chest.spin()
            if st == "NoTickets" then
                return false, "no tickets"
            end
            fails = st == "Success" and 0 or fails + 1
            if fails >= 4 then
                return false, st
            end
            task.wait(1)
        end)
    end

    -- minigame quests: game(keep) plays one round and returns false (+ reason) when it can't
    local function gameQuest(name)
        return function(typeName)
            local fails = 0
            local done = runQuest(typeName, 420, function(cur)
                local ok, why = Games[name](function()
                    local now, tgt = questState(typeName)
                    return questKeep() and now ~= nil and now < tgt
                end)
                refresh(0)
                local now = questState(typeName)
                fails = (now == nil or now > cur) and 0 or fails + 1
                if ok == false or fails >= 4 then
                    return false, why or "no progress"
                end
                task.wait(1)
            end)
            if Games[name .. "Leave"] then
                Games[name .. "Leave"]()
            end
            return done
        end
    end

    local handlers = {
        EscapeCornMaze = gameQuest("corn"),
        CollectMinecartBags = gameQuest("cart"),
        WinKnockdownAlley = gameQuest("carnival"),
        OpenKeyChests = keyQuest,
        SpinWheel = spinQuest,
        CatchFish = fishQuest,
        CatchEpicFish = fishQuest,
        MineOres = mineQuest,
        MakeInverted = machineQuest,
        MakeChroma = machineQuest,
        BreakBigChests = bigChestQuest,
    }
    for _, n in ipairs({ "UseFruits", "UseItems", "UseTNT", "UsePotions", "UsePotionT1", "UsePotionT2",
        "UsePotionT3", "UsePotionT4", "UsePotionT5" }) do
        handlers[n] = useQuest
    end
    for n in pairs(FARM) do
        handlers[n] = farmQuest
    end
    for _, n in ipairs({ "HatchBestEgg", "HatchLegendaryPlus", "HatchInvertedChroma" }) do
        handlers[n] = hatchQuest
    end

    -- seconds per unit, a first guess that is replaced by what this account really needs
    R.speed = {
        BreakBreakablesBestArea = 0.5, BreakBreakables = 0.4, BreakDiamonds = 2, EarnDiamonds = 0.02, CollectPotion = 8, CollectEnchant = 12,
        CollectLootbags = 8, HatchBestEgg = 0.1, HatchLegendaryPlus = 3, HatchInvertedChroma = 10, BreakBigChests = 20, MakeInverted = 0.5,
        MakeChroma = 1, UseTNT = 1, SpinWheel = 1.5, OpenKeyChests = 2, CatchFish = 12, CatchEpicFish = 45, MineOres = 4, EscapeCornMaze = 30,
        WinKnockdownAlley = 60, CollectMinecartBags = 12,
    }
    local function allowed(t)
        return handlers[t] ~= nil and (R.hatch or handlers[t] ~= hatchQuest) and (R.machines or handlers[t] ~= machineQuest)
    end
    Rank.can = allowed
    function Rank.eta(q)
        local left = (tonumber(q.Target) or 0) - (tonumber(q.Progress) or 0)
        return math.max(left, 0) * (R.speed[q.Type or q.Id] or 0.5)
    end
    local function unfinished(q)
        return (tonumber(q.Progress) or 0) < (tonumber(q.Target) or 0)
    end
    -- most stars per second first. farm quests run side by side, so their stars count together
    local function pickQuest()
        local best, bestScore
        for _, q in ipairs(R.quests) do
            local t = q.Type or q.Id
            if allowed(t) and (R.skip[t] or 0) <= os.clock() and unfinished(q) then
                local stars = tonumber(q.StarValue) or 1
                for _, o in ipairs(FARM[t] and R.quests or {}) do
                    if o ~= q and FARM[o.Type or o.Id] and unfinished(o) then
                        stars = stars + (tonumber(o.StarValue) or 1) * 0.7
                    end
                end
                local score = stars / (Rank.eta(q) + 5)
                if not bestScore or score > bestScore then
                    best, bestScore = t, score
                end
            end
        end
        return best
    end

    Rank.hatchZone = hatchZone
    function Rank.want()
        return Rank.available and R.autoQuests and (R.state == nil or pickQuest() ~= nil)
    end

    function Rank.step()
        if R.state == nil then
            refresh(1)
            task.wait(0.5)
            return
        end
        local t = pickQuest()
        if not t then
            return
        end
        local before, target = questState(t)
        local began = os.clock()
        local ok, res = pcall(handlers[t], t)
        if ok and res and target and target > before and os.clock() - began > 1 then
            R.speed[t] = (os.clock() - began) / (target - before)
        end
        pcall(Rank.cleanup)
        Move.release()
        if not ok then
            R.lastAction = t .. " error: " .. string.sub(tostring(res), 1, 80)
        end
        if not ok or res == false then
            R.skip[t] = os.clock() + CFG.QUEST_RETRY -- let the other quests have a go
        end
        R.status = "idle"
    end
end

---------------------------------------------------------------------------
-- corn maze: the layout is generated from the seed the server sends, so solve it and walk it
---------------------------------------------------------------------------
local Corn = { available = cornLayout ~= nil and cornUpdate ~= nil }
do
    local L = cornLayout

    if Corn.available then
        connect(cornUpdate.OnClientEvent, function(ev, data)
            if type(data) ~= "table" then
                return
            end
            if ev == "Enter" and (M.on or M.quest) and type(data.Seed) == "number" then
                M.run = { id = data.RunId, seed = data.Seed }
            elseif ev == "Ended" and M.run and M.run.id == data.RunId then
                M.run.ended = true
            elseif ev == "Notice" and type(data.Text) == "string" then
                M.status = data.Text
            end
        end)
    end

    local function cooldown()
        local at = plr:GetAttribute("CornMazeReadyAt")
        return type(at) == "number" and at - Workspace:GetServerTimeNow() or 0
    end

    function Corn.want()
        return Corn.available and M.on and (M.run ~= nil or (cooldown() <= 0 and os.clock() >= M.retryAt))
    end

    local function cellOf(pos)
        local half = L.MAZE_CELLS * L.CELL_SIZE / 2
        local rel = pos - L.MAZE_CENTER
        return math.floor((rel.X + half) / L.CELL_SIZE) + 1, math.floor((half - rel.Z) / L.CELL_SIZE) + 1
    end

    -- BFS over open cells: path as a list of world positions, start cell excluded
    local function pathTo(layout, c0, r0, c1, r1)
        local function key(c, r) return c * 1000 + r end
        local from = { [key(c0, r0)] = false }
        local queue, head = { { c0, r0 } }, 1
        while queue[head] do
            local c, r = queue[head][1], queue[head][2]
            head = head + 1
            if c == c1 and r == r1 then
                local path = {}
                local node = { c, r }
                while from[key(node[1], node[2])] do
                    table.insert(path, 1, L.GetCellPosition(node[1], node[2]))
                    node = from[key(node[1], node[2])]
                end
                return path
            end
            for _, d in pairs(L.DIRECTIONS) do
                local nc, nr = c + d.Col, r + d.Row
                if L.IsInside(nc, nr) and from[key(nc, nr)] == nil and not L.HasWall(layout, c, r, d) then
                    from[key(nc, nr)] = { c, r }
                    table.insert(queue, { nc, nr })
                end
            end
        end
        return nil
    end
    Corn.pathTo = pathTo

    local function on()
        return S.running and (M.on or M.quest)
    end

    local function active(run)
        return on() and M.run == run and not run.ended
    end

    local function walkTo(run, pos, reach)
        local deadline = os.clock() + 8
        local lastPos, lastMoved = nil, os.clock()
        while active(run) and os.clock() < deadline do
            local root, hum = getRoot(), getHumanoid()
            if not root or not hum then
                return false
            end
            local flat = Vector3.new(root.Position.X - pos.X, 0, root.Position.Z - pos.Z).Magnitude
            if flat <= reach then
                return true
            end
            if not lastPos or (root.Position - lastPos).Magnitude > 1 then
                lastPos, lastMoved = root.Position, os.clock()
            elseif os.clock() - lastMoved > 0.2 then
                jump(hum) -- hay bale hurdle
                lastMoved = os.clock()
            end
            hum:MoveTo(Vector3.new(pos.X, root.Position.Y, pos.Z))
            task.wait(0.05)
        end
        return false
    end

    local function enter()
        local portal = loadPart(CFG.PORTAL_CORN)
        if not portal then
            M.status = "portal not loaded (area locked?)"
            return false
        end
        M.status = "entering"
        for _ = 1, 5 do
            Move.to(portal.Position + Vector3.new(0, 2, 16))
            task.wait(0.8)
            if walkInto(portal, 6, function() return M.run ~= nil or not on() end) and M.run then
                return true
            end
            if not on() then
                return false
            end
        end
        M.status = "portal didn't react"
        return false
    end

    -- the game's own client builds the maze and drops the character in it
    local function waitForStart(run, layout)
        local start = L.GetCellPosition(layout.EntranceCol, 1)
        local deadline = os.clock() + 30
        while active(run) and os.clock() < deadline do
            local root = getRoot()
            if root and Workspace:FindFirstChild("CornMazeLocal")
                and (root.Position - start).Magnitude < L.CELL_SIZE * 3 then
                task.wait(0.6)
                return true
            end
            task.wait(0.1)
        end
        return false
    end

    local function solve(run)
        local layout = L.Generate(run.seed)
        if not waitForStart(run, layout) then
            return "maze never loaded"
        end
        local c, r = layout.EntranceCol, 1
        if not walkTo(run, L.GetCellPosition(c, r), 3) then
            return "couldn't reach the entrance"
        end
        local gems = {}
        if M.collectGems then
            for _, g in pairs(layout.Gems) do
                table.insert(gems, g.Position)
            end
        end
        local total = #gems
        while active(run) do
            -- nearest remaining diamond by walking distance, then the exit
            local best, bestPath
            for i, pos in ipairs(gems) do
                local gc, gr = cellOf(pos)
                local path = pathTo(layout, c, r, gc, gr)
                if path and (not bestPath or #path < #bestPath) then
                    best, bestPath = i, path
                end
            end
            local goal = best and gems[best]
            if not best then
                bestPath = pathTo(layout, c, r, layout.ExitCol, L.MAZE_CELLS)
                if not bestPath then
                    return "no path to the exit"
                end
            end
            M.status = string.format("diamonds %d/%d%s", total - #gems, total, best and "" or " - heading out")
            for _, pos in ipairs(bestPath) do
                if not walkTo(run, pos, 2.5) then
                    -- knocked off the route: replan from wherever we are, a few times at most
                    run.replans = (run.replans or 0) + 1
                    local root = getRoot()
                    if not active(run) or not root or run.replans > 10 then
                        return "got stuck"
                    end
                    c, r = cellOf(root.Position)
                    if not L.IsInside(c, r) then
                        return "left the maze"
                    end
                    best, goal, bestPath = nil, nil, nil
                    break
                end
            end
            if goal then
                walkTo(run, goal, 2.5)
                c, r = cellOf(goal)
                table.remove(gems, best)
            elseif bestPath then
                local exit = L.GetCellPosition(layout.ExitCol, L.MAZE_CELLS)
                walkTo(run, exit - Vector3.new(0, 0, L.CELL_SIZE / 2 + 6), 2)
                return "finished"
            end
        end
        return "stopped"
    end
    Corn.solve = solve

    local function leaveMaze()
        local gui = plr:FindFirstChild("PlayerGui")
        clickButton(gui and findPath(gui, { "Main", "Other", "CornMaze", "Buttons", "Okay", "Button" }))
    end

    function Corn.step()
        if not M.run and not enter() then
            M.retryAt = os.clock() + 60
            return
        end
        local run = M.run
        if not run then
            return
        end
        local result = solve(run)
        M.status = result
        if result == "finished" then
            M.runs = M.runs + 1
        elseif Workspace:FindFirstChild("CornMazeLocal") then
            leaveMaze()
        end
        -- client shows the result for 3s, then puts the character back
        local deadline = os.clock() + 12
        while S.running and Workspace:FindFirstChild("CornMazeLocal") and os.clock() < deadline do
            task.wait(0.2)
        end
        M.run = nil
        M.retryAt = os.clock() + 15
    end

    function Games.corn(keep)
        if not Corn.available then
            return false, "not available"
        elseif cooldown() > 0 then
            return false, string.format("corn maze ready in %ds", math.ceil(cooldown()))
        end
        M.quest = true
        local ok, err = pcall(Corn.step)
        M.quest = false
        if not ok then
            return false, err
        end
        return true
    end

    function Corn.leave()
        if M.run then
            leaveMaze()
            M.run = nil
        end
    end
end

---------------------------------------------------------------------------
-- minecart: the track is deterministic, so the jumps are planned ahead on a copy of it
-- and pressed on the exact tick through the game's own jump action
---------------------------------------------------------------------------
local Cart = { available = false }
do
    local fns = {} -- enterMinigame / onJumpAction / leave / Track module, read off the client's event handler
    local function resolve()
        if fns.enter then
            return true
        end
        if not cartUpdate or type(getconnections) ~= "function" then
            return false
        end
        for _, c in ipairs(getconnections(cartUpdate.OnClientEvent)) do
            local fn = c.Function
            for _, u in pairs(type(fn) == "function" and upvaluesOf(fn) or {}) do
                if type(u) == "function" then
                    if nameOf(u) == "enterMinigame" then
                        fns.enter = u
                    elseif nameOf(u) == "" then
                        fns.leave = u
                    end
                end
            end
        end
        for _, u in pairs(fns.enter and upvaluesOf(fns.enter) or {}) do
            if type(u) == "function" and nameOf(u) == "onJumpAction" then
                fns.jump = u
            elseif type(u) == "function" and nameOf(u) == "beginRun" then
                for _, m in pairs(upvaluesOf(u)) do
                    if type(m) == "table" and type(m.step) == "function" and type(m.newTrack) == "function" then
                        fns.track = m
                    end
                end
            end
        end
        if not (fns.enter and fns.leave and fns.jump and fns.track) then
            fns = {}
            return false
        end
        return true
    end
    Cart.available = resolve()
    function Cart.ride()
        local r = fns.enter and upvaluesOf(fns.enter)[1]
        return type(r) == "table" and r.Run and r or nil
    end

    -- planner -----------------------------------------------------------
    local HOLDS = { 2, 8, 16, 30 }
    local BUCKET, KEEP, HORIZON = 6, 4, 420

    local function copyTrack(track)
        local pieces = {}
        for i, p in pairs(track.Pieces) do
            local c = table.clone(p)
            c.Bag = p.Bag and table.clone(p.Bag)
            pieces[i] = c
        end
        return {
            FirstIndex = track.FirstIndex, LastIndex = track.LastIndex, BuildHeight = track.BuildHeight,
            NextBagId = track.NextBagId, Random = track.Random:Clone(), Pieces = pieces,
        }
    end

    -- node: state after a manoeuvre + how it was reached. hold = nil rolls, a number jumps and holds that long
    local function advance(track, node, hold, budget)
        local L = fns.track
        local s, res = table.clone(node.s), {}
        local score, lastBag, start = node.score, node.lastBag, s.Tick
        for i = 0, 240 do
            local held = hold ~= nil and i < hold
            L.step(track, s, held, res)
            budget.steps = budget.steps + 1
            if res.Bag then
                res.Bag.Collected = false -- the copy is shared between branches, ids only ever go up
                if res.Bag.Id > lastBag then
                    lastBag = res.Bag.Id
                    score = score + 1 + res.Bag.Tier * 0.25
                end
            end
            if s.Crash then
                return nil
            end
            if hold and i > hold and s.Grounded or not hold and i >= 5 then
                break
            end
        end
        return { s = s, score = score, lastBag = lastBag, parent = node, start = start, hold = hold }
    end

    -- best line from `root` over the next HORIZON studs
    local function search(track, root, budget)
        local L = fns.track
        local first = math.floor(root.s.X / BUCKET)
        local last = first + math.ceil(HORIZON / BUCKET)
        L.extend(track, L.getPieceIndex(root.s.X + HORIZON) + 12, false)
        local buckets = { [first] = { root } }
        local far = root
        for b = first, last do
            for _, node in ipairs(buckets[b] or {}) do
                if node.s.X > far.s.X or (b == last and node.score > far.score) then
                    far = node
                end
                local children = { advance(track, node, nil, budget) }
                if node.s.Grounded or node.s.Tick - node.s.LeftGroundTick <= 4 then
                    for _, h in ipairs(HOLDS) do
                        table.insert(children, (advance(track, node, h, budget)))
                    end
                end
                for _, child in pairs(children) do
                    local cb = math.floor(child.s.X / BUCKET)
                    if cb > last then
                        if far.s.X <= last * BUCKET or child.score > far.score then
                            far = child
                        end
                    else
                        cb = math.max(cb, b + 1)
                        local list = buckets[cb] or {}
                        buckets[cb] = list
                        -- keep the best few, but not several copies of the same position
                        local slot = #list + 1
                        for i, other in ipairs(list) do
                            if other.s.Grounded == child.s.Grounded and math.abs(other.s.Y - child.s.Y) < 0.5
                                and math.abs(other.s.VelocityY - child.s.VelocityY) < 4 then
                                slot = child.score > other.score and i or nil
                                break
                            end
                        end
                        if slot then
                            list[slot] = child
                            table.sort(list, function(x, y) return x.score > y.score end)
                            list[KEEP + 1] = nil
                        end
                    end
                end
                if budget.steps > 2500 then
                    budget.steps = 0
                    task.wait()
                end
            end
        end
        return far
    end
    Cart.search, Cart.copyTrack, Cart.fns = search, copyTrack, fns

    -- drive -------------------------------------------------------------
    local live = nil -- { state, held = { [tick] = true }, pressed }
    local original = nil

    local function hook()
        if original then
            return
        end
        original = fns.track.step
        local begin, stop = Enum.UserInputState.Begin, Enum.UserInputState.End
        fns.track.step = function(track, state, held, res)
            local out = original(track, state, held, res)
            if live and state == live.state then
                local want = live.held[state.Tick] == true -- state.Tick is the tick that runs next
                if want ~= live.pressed then
                    live.pressed = want
                    fns.jump("MinecartJump", want and begin or stop)
                end
            end
            return out
        end
    end

    local function unhook()
        live = nil
        if original then
            fns.track.step = original
            original = nil
        end
    end

    local function planRun(run, keep)
        local mine = { state = run.State, held = {}, pressed = false }
        local track = copyTrack(run.Track)
        local budget = { steps = 0 }
        -- the first stretch is always flat: start planning a little ahead so the plan is ready in time
        local node = { s = table.clone(run.State), score = 0, lastBag = 0 }
        for _ = 1, 5 do
            node = advance(track, node, nil, budget) or node
        end
        live = mine
        while keep() and not run.State.Crash do
            if node.s.X - run.State.X > 700 then
                task.wait(0.2)
            else
                local goal = search(track, node, budget)
                local commit = node.s.X + (goal.s.X - node.s.X) * 0.5
                while goal.parent and goal ~= node and (goal.s.X > commit and goal.parent ~= node) do
                    goal = goal.parent
                end
                if goal == node then
                    return false -- no way forward, let it crash and start over
                end
                local step = goal
                while step ~= node do
                    if step.hold then
                        for t = step.start, step.start + step.hold - 1 do
                            mine.held[t] = true
                        end
                    end
                    step = step.parent
                end
                if goal.s.Tick <= run.State.Tick then
                    mine.late = (mine.late or 0) + 1
                end
                goal.parent = nil
                node = goal
                fns.track.trim(track, fns.track.getPieceIndex(node.s.X) - 4, false)
            end
        end
        return true
    end

    local function enter(keep)
        local part = loadPart(CFG.PORTAL_CART)
        if not part then
            K.status = "mine entrance not loaded (area locked?)"
            return false
        end
        K.status = "entering"
        for _ = 1, 4 do
            Move.to(part.Position + Vector3.new(0, 3, 18))
            task.wait(1.2)
            walkInto(part, 9, function() return Cart.ride() ~= nil or not keep() end)
            if Cart.ride() then
                return true
            end
            if not keep() then
                return false
            end
        end
        K.status = "entrance didn't react"
        return false
    end

    function Cart.exit()
        if Cart.ride() then
            pcall(fns.leave, true)
            local deadline = os.clock() + 6
            while Cart.ride() and os.clock() < deadline do
                task.wait(0.1)
            end
        end
        unhook()
    end

    -- rides until keep() says stop, the time is up or it crashed three times
    function Games.cart(keep)
        if not Cart.available then
            return false, "not available"
        end
        if not Cart.ride() and not enter(keep) then
            return false, K.status
        end
        hook()
        local started, crashes = os.clock(), 0
        local function go()
            return keep() and Cart.ride() ~= nil and os.clock() - started < K.minutes * 60
        end
        while go() and crashes < 3 do
            local ride = Cart.ride()
            local run = ride.Run
            if ride.State == "Riding" and not run.State.Crash then
                local planning, planErr = true, nil
                task.spawn(function()
                    local ok, err = pcall(planRun, run, go)
                    planErr = not ok and err or nil
                    planning = false
                end)
                while go() and Cart.ride() == ride and ride.Run == run and ride.State == "Riding" do
                    local meters = math.floor(run.State.X / 16.3)
                    K.best = math.max(K.best, meters)
                    K.status = string.format("riding, piece %d%s", meters, planning and "" or " (no plan)")
                    task.wait(0.2)
                end
                live = nil
                if planErr then
                    notice("minecart planner: " .. tostring(planErr))
                end
                K.runs = K.runs + 1
                if run.State.Crash then
                    crashes = crashes + 1
                    K.crashes = K.crashes + 1
                    K.lastCrash = string.format("%s at piece %d", tostring(run.State.Crash), math.floor(run.State.X / 16.3))
                end
            else
                task.wait(0.1) -- the client starts the next run by itself after a crash
            end
        end
        K.status = "leaving"
        Cart.exit()
        K.status = "idle"
        return true
    end

    if cartUpdate then
        connect(cartUpdate.OnClientEvent, function(ev, data)
            if ev == "Loot" and type(data) == "table" and type(data.Rewards) == "table" then
                K.bags = K.bags + #data.Rewards
            end
        end)
    end

    local retryAt = 0
    function Cart.want()
        return Cart.available and K.on and os.clock() >= retryAt
    end
    function Cart.step(keep)
        if Games.cart(keep) == false then
            retryAt = os.clock() + 60
        end
    end
    Cart.leave = Cart.exit
end

---------------------------------------------------------------------------
-- carnival: real throws through the game's own throwBall, only the aiming is ours
---------------------------------------------------------------------------
local Carnival = { available = type(getgc) == "function" }
do
    local throwBall, getThrow
    local function resolve()
        if throwBall then
            return true
        end
        for _, f in ipairs(getgc()) do
            if type(f) == "function" then
                local ok, src, name = pcall(debug.info, f, "sn")
                if ok and type(src) == "string" and string.find(src, "CarnivalClient", 1, true) then
                    if name == "throwBall" then
                        throwBall = f
                    elseif name == "getThrow" then
                        getThrow = f
                    end
                end
            end
        end
        return throwBall ~= nil and getThrow ~= nil
    end

    function Carnival.state()
        local s = throwBall and upvaluesOf(throwBall)[1]
        return type(s) == "table" and s.RoundState and s or nil
    end

    local function button(...)
        local gui = plr:FindFirstChild("PlayerGui")
        return gui and findPath(gui, { "Main", "Other", "Carnival", "Results", "Main", "Buttons", ... })
    end

    local function enter(keep)
        if not resolve() then
            A.status = "carnival client not found"
            return false
        end
        local portal = loadPart(CFG.PORTAL_CARN)
        if not portal then
            A.status = "portal not loaded (area locked?)"
            return false
        end
        A.status = "entering"
        for _ = 1, 4 do
            Move.to(portal.Position + Vector3.new(0, 2, 18)) -- has to see us leave before it re-arms
            task.wait(1.6)
            walkInto(portal, 7, function() return Carnival.state() ~= nil or not keep() end)
            if Carnival.state() then
                return true
            end
            if not keep() then
                return false
            end
        end
        A.status = "portal didn't react"
        return false
    end

    -- lowest row first and the middle of it: that takes the whole stack along
    local function pickTarget(s)
        local best, bestScore
        local round = s.Round
        local sum, n = Vector3.new(0, 0, 0), 0
        for _, t in ipairs(round.Targets) do
            if not t.IsDown and t.Part.Parent then
                sum, n = sum + t.Part.Position, n + 1
            end
        end
        for _, t in ipairs(round.Targets) do
            if not t.IsDown and t.Part.Parent then
                local pos = t.Part.Position
                local mid = sum / n
                local side = Vector3.new(pos.X - mid.X, 0, pos.Z - mid.Z).Magnitude
                local score = pos.Y * 2 + side
                if t.Kind == "Coconut" then
                    score = pos.Y
                end
                if not bestScore or score < bestScore then
                    best, bestScore = t, score
                end
            end
        end
        if best then
            return best.Part, best.Anchor ~= nil
        end
        for _, b in ipairs(round.Balloons) do
            if not b.Popped and b.Part.Parent then
                return b.Part, false
            end
        end
        return nil
    end
    Carnival.pickTarget = pickTarget

    local function throwAt(s, keep)
        local part, moving = pickTarget(s)
        if not part then
            task.wait(0.1)
            return
        end
        s.AimSource = "Bot" -- anything but Mouse/Gamepad: the client then leaves AimScreen alone
        s.Aiming = true
        s.AimStartedAt = os.clock()
        local focus = s.Round.Config.FocusTime + 0.08
        local deadline = os.clock() + 6
        while keep() and Carnival.state() == s and s.RoundState == "Playing" and part.Parent and os.clock() < deadline do
            local at = Workspace.CurrentCamera:WorldToViewportPoint(part.Position)
            s.AimScreen = Vector2.new(at.X, at.Y)
            local ready = os.clock() - s.AimStartedAt >= focus
            if ready and moving then
                -- the shelf swings on a 4.5s sine: throw so it is at a turning point during the flight
                local ok, _, flight = pcall(getThrow, part.Position)
                local t = os.clock() - s.RoundReleasedAt + (ok and flight or 0.4) / 2
                ready = math.abs(math.sin(t * 2 * math.pi / 4.5)) > 0.985
            end
            if ready then
                pcall(throwBall)
                break
            end
            RunService.RenderStepped:Wait()
        end
        s.Aiming = false
        task.wait(1.6) -- let everything fall before picking the next one
    end

    function Carnival.exit()
        if Carnival.state() then
            local results = button("Leave", "Button")
            local gui = plr:FindFirstChild("PlayerGui")
            local s = Carnival.state()
            clickButton(s.RoundState == "Results" and results or findPath(gui, { "Main", "Other", "Carnival", "Close" }))
            local deadline = os.clock() + 5
            while Carnival.state() and os.clock() < deadline do
                task.wait(0.1)
            end
        end
    end

    -- one full game (3 rounds)
    function Games.carnival(keep)
        if not Carnival.available then
            return false, "not available"
        end
        local s = Carnival.state()
        if s and s.RoundState == "Results" then
            clickButton(button("PlayAgain", "Button"))
            task.wait(0.5)
        elseif not s and not enter(keep) then
            return false, A.status
        end
        local deadline = os.clock() + 180
        while keep() and os.clock() < deadline do
            s = Carnival.state()
            if not s then
                return false, "game closed"
            end
            A.status = string.format("round %d, score %d, %d balls", s.RoundIndex, s.Score, s.BallsLeft)
            if s.RoundState == "Results" then
                local wait = os.clock() + 8
                while not s.FinalResult and os.clock() < wait do
                    task.wait(0.1)
                end
                local result = s.FinalResult
                A.games = A.games + 1
                A.best = math.max(A.best, s.Score)
                A.last = string.format("%d points, %s stars, %s", s.Score, tostring(result and result.Stars), tostring(result and result.Status))
                if result and (tonumber(result.Stars) or 0) > 0 then
                    A.wins = A.wins + 1
                end
                return true
            elseif s.RoundState == "Playing" and s.BallsLeft > 0 then
                throwAt(s, keep)
            else
                task.wait(0.1)
            end
        end
        return true
    end

    local retryAt = 0
    function Carnival.want()
        return Carnival.available and A.on and os.clock() >= retryAt
    end
    function Carnival.step(keep)
        if Games.carnival(keep) == false then
            retryAt = os.clock() + 60
        end
    end
    function Carnival.locked()
        local s = Carnival.state()
        return s ~= nil and s.RoundState ~= "Results"
    end
    function Carnival.leave()
        Carnival.exit()
        A.status = "idle"
    end
end
Games.cartLeave = Cart.exit
Games.carnivalLeave = Carnival.leave
env.DigSiteAutoDebug.Rank, env.DigSiteAutoDebug.Chest, env.DigSiteAutoDebug.Games = Rank, Chest, Games

---------------------------------------------------------------------------
-- tomb escape: plays through the minigame's own OnAction input path. farms rubies/chests
-- until the huge odds are capped, then lets the mummy win so the run pays out.
---------------------------------------------------------------------------
---------------------------------------------------------------------------
-- skill: how human the arcade bots play. S.pace 1..10, set from the menu
---------------------------------------------------------------------------
local Skill = {}
do
    local rng = Random.new()
    function Skill.rand(a, b)
        return a + (b - a) * rng:NextNumber()
    end
    function Skill.level()
        return math.clamp((S.pace or 10) / 10, 0.1, 1)
    end
    function Skill.lerp(slow, fast)
        return slow + (fast - slow) * Skill.level()
    end
    -- true now and then: skip a decision, the way a player would. rarer at a high pace
    function Skill.slip(chance)
        return rng:NextNumber() < chance * (1.1 - Skill.level())
    end
    function Skill.pause()
        return Skill.rand(Skill.lerp(6, 0.5), Skill.lerp(14, 1.5))
    end
end

---------------------------------------------------------------------------
-- runner planner (tomb escape / express run): plays the next two seconds ahead on a copy
-- of the runner and keeps the line that is safe and picks up the most
---------------------------------------------------------------------------
local RunnerBrain = {}
do
    local STEP, SUB = 0.1, 4
    local DT = STEP / SUB
    local BEAM = 14
    local ACTIONS = { "None", "Left", "Right", "Up", "Down" }

    local function jump(r)
        local t = 28 / r.Speed
        r.Grounded, r.VSpeed, r.Gravity, r.RollUntil = false, 30 / t, 60 / t ^ 2, 0
    end

    local function act(r, name)
        if name == "Left" then
            r.Lane = math.max(r.Lane - 1, -1)
        elseif name == "Right" then
            r.Lane = math.min(r.Lane + 1, 1)
        elseif name == "Up" then
            if r.Grounded then
                jump(r)
            else
                r.JumpAt = r.Clock
            end
        elseif name == "Down" then
            r.RollUntil = r.Clock + 0.62
            if not r.Grounded then
                r.VSpeed = -60
            end
        end
    end
    RunnerBrain.act = act

    -- course ahead, sorted by distance. blocks/lows/beams, gaps, pickups
    local function look(s, from, to, o)
        local list, gaps, loot = {}, {}, {}
        for _, sec in ipairs(s.Sections or s.Cars or {}) do
            if sec.GapTo > from - 10 and (sec.Start or 0) < to + 20 then
                for _, ob in ipairs(sec.Obstacles or {}) do
                    if ob.Distance > from - 3 and ob.Distance < to then
                        table.insert(list, { d = ob.Distance, kind = ob.Kind == "Gifts" and "Block" or ob.Kind, x = ob.Lane })
                    end
                end
                if sec.GapTo > sec.GapFrom and sec.GapTo > from then
                    table.insert(gaps, sec)
                end
                if o.collectRubies ~= false then
                    for _, r in ipairs(sec.Rubies or sec.Candies or sec.Canes or {}) do
                        if not r.IsCollected and r.Distance > from - 2 and r.Distance < to then
                            table.insert(loot, { d = r.Distance, x = r.Lane, h = r.Height, w = 1, rd = 2.2, rx = 0.55, rh = 3.7 })
                        end
                    end
                end
                local box = sec.Chest or sec.Gift
                if box and o.collectChests ~= false and not box.IsCollected and box.Distance > from - 2 and box.Distance < to then
                    table.insert(loot, { d = box.Distance, x = box.Lane, h = box.Height, w = 14, rd = 3, rx = 0.7, rh = 4.6 })
                end
            end
        end
        table.sort(list, function(a, b) return a.d < b.d end)
        table.sort(loot, function(a, b) return a.d < b.d end)
        return list, gaps, loot
    end

    -- one planning step. adds to r.score, big minus = we get hit
    local function advance(r, width, topSpeed, list, gaps, loot, start)
        for _ = 1, SUB do
            local before = r.D
            r.Clock = r.Clock + DT
            r.Speed = r.Speed + (topSpeed(r.D) - r.Speed) * (1 - math.exp(-2.2 * DT))
            r.D = r.D + r.Speed * DT
            r.X = r.X + (r.Lane * width - r.X) * (1 - math.exp(-13 * DT))
            if not r.Grounded then
                r.VSpeed = r.VSpeed - r.Gravity * DT
                r.H = r.H + r.VSpeed * DT
                if r.H <= 0 then
                    r.H, r.VSpeed, r.Grounded = 0, 0, true
                    if r.Clock < r.RollUntil then
                        r.RollUntil = r.Clock + 0.62
                    end
                    if r.Clock - r.JumpAt < 0.13 then
                        r.JumpAt = -1
                        jump(r)
                    end
                end
            end
            while loot[r.li] and loot[r.li].d < before - 3.2 do
                r.li = r.li + 1
            end
            local i = r.li
            while loot[i] and loot[i].d < r.D + 3 do
                local l = loot[i]
                if not (r.got and r.got[i]) and math.abs(l.d - r.D) < l.rd and math.abs(r.X - l.x * width) < width * l.rx
                    and math.abs(r.H + 2.5 - l.h) < l.rh then
                    r.got = r.got and table.clone(r.got) or {}
                    r.got[i] = true
                    r.score = r.score + l.w
                end
                i = i + 1
            end
            if r.Clock >= r.SafeUntil then
                while list[r.oi] and list[r.oi].d < before - 3.2 do
                    r.oi = r.oi + 1
                end
                local k = r.oi
                while list[k] and list[k].d < r.D + 3 do
                    local ob = list[k]
                    local near = ob.d - 1.5 <= r.D and ob.d + 1.5 >= before -- the game's own window, the rest is margin
                    if ob.kind == "Block" then
                        local off = math.abs(r.X - ob.x * width)
                        if off < width * 0.62 and r.H < 4.4 and near then
                            r.score = r.score - 1000
                        elseif off < width * 0.72 and r.H < 4.9 then
                            r.score = r.score - 25
                        end
                    elseif ob.kind == "Low" then
                        if r.H < 2.2 and near then
                            r.score = r.score - 1000
                        elseif r.H < 2.7 then
                            r.score = r.score - 40
                        end
                    elseif r.RollUntil <= r.Clock and near then
                        r.score = r.score - 1000
                    elseif r.RollUntil <= r.Clock + 0.05 then
                        r.score = r.score - 40
                    end
                    k = k + 1
                end
                if r.Grounded then
                    for _, g in ipairs(gaps) do
                        if r.D > g.GapFrom + 1.6 and r.D < g.GapTo - 1.6 then
                            r.score = r.score - 1000
                        elseif r.D > g.GapFrom + 0.4 and r.D < g.GapTo - 0.4 then
                            r.score = r.score - 6
                        end
                    end
                end
            end
        end
    end

    -- best first action from state s. returns action name, score
    function RunnerBrain.plan(s, width, topSpeed, o, delay)
        local horizon = 2
        local list, gaps, loot = look(s, s.Distance, s.Distance + s.Speed * (horizon + 0.4) + 12, o)
        local root = {
            Clock = s.Clock, D = s.Distance, Speed = s.Speed, X = s.X, Lane = s.Lane, H = s.Height,
            VSpeed = s.VerticalSpeed, Gravity = s.Gravity, Grounded = s.IsGrounded, RollUntil = s.RollUntil,
            JumpAt = s.JumpPressedAt, SafeUntil = S.noHit and 0 or s.SafeUntil, score = 0, li = 1, oi = 1,
        }
        local beam = { root }
        for step = 1, math.floor(horizon / STEP) do
            local seen, nextBeam = {}, {}
            for _, r in ipairs(beam) do
                for _, name in ipairs(ACTIONS) do
                    local ok = true
                    if name == "Left" then
                        ok = r.Lane > -1
                    elseif name == "Right" then
                        ok = r.Lane < 1
                    elseif name == "Up" then
                        ok = r.Grounded
                    elseif name == "Down" then
                        ok = r.RollUntil < r.Clock + 0.45
                    end
                    if ok then
                        local c = table.clone(r)
                        c.first = step == 1 and name or r.first
                        if name ~= "None" then
                            act(c, name)
                            c.score = c.score - (name == "Up" and 0.35 or 0.3) - (step == 1 and 0.05 or 0)
                        end
                        advance(c, width, topSpeed, list, gaps, loot)
                        if c.score > -900 or step <= 3 then
                            local key = (c.Lane + 1) + 3 * math.floor(c.H / 1.5) + 40 * math.clamp(math.floor((c.RollUntil - c.Clock) * 5 + 1), 0, 5)
                                + 400 * math.floor((c.X / width + 1) * 2 + 0.5) + (c.VSpeed > 0 and 5000 or 0)
                            local old = seen[key]
                            if not old then
                                seen[key] = c
                                table.insert(nextBeam, c)
                            elseif c.score > old.score then
                                seen[key] = c
                                nextBeam[table.find(nextBeam, old)] = c
                            end
                        end
                    end
                end
            end
            if #nextBeam == 0 then
                break
            end
            table.sort(nextBeam, function(a, b) return a.score > b.score end)
            for i = #nextBeam, BEAM + 1, -1 do
                nextBeam[i] = nil
            end
            beam = nextBeam
        end
        return beam[1].first or "None", beam[1].score
    end
end
local function newRunner(T, tombCfg, GAME)
    local Tomb = { available = tombCfg ~= nil and type(getgc) == "function" }
    local rngObj = Random.new()
    local LANE_WIDTH = (tombCfg and tombCfg.LaneWidth) or 4.4
        local MAX_RUN_SECONDS = 900

    local function randRange(a, b)
        return a + (b - a) * rngObj:NextNumber()
    end

    -- minigame registration table (Name = "TombEscape", Step, OnAction, ...)
    local game_, lastScan = nil, -math.huge
    local function findGame()
        if game_ or os.clock() - lastScan < 5 then
            return game_
        end
        lastScan = os.clock()
        for _, v in ipairs(getgc(true)) do
            if type(v) == "table" and rawget(v, "Name") == GAME.name
                and type(rawget(v, "Step")) == "function" and type(rawget(v, "OnAction")) == "function" then
                game_ = v
                break
            end
        end
        return game_
    end

    local function getState()
        local mg = findGame()
        local s = mg and type(mg.RefreshResults) == "function" and upvaluesOf(mg.RefreshResults)[1]
        if type(s) == "table" and type(s.Phase) == "string" and type(s.Distance) == "number" then
            return s
        end
        return nil
    end

    local function isOpen()
        return plr:GetAttribute(GAME.attr) and true or false
    end

    local function wanted()
        return S.running and T.on
    end

    local function tombGui()
        local pg = plr:FindFirstChild("PlayerGui")
        return pg and (findPath(pg, { "Main", "Other", GAME.name }) or pg:FindFirstChild(GAME.name, true))
    end

    local function resultsButton(name)
        local g = tombGui()
        return g and findPath(g, { "Results", "Main", "Buttons", name, "Button" })
    end

    local function leaveGame()
        clickButton(resultsButton("Leave"))
        task.wait(0.8)
        if isOpen() then
            local g = tombGui()
            local close = g and g:FindFirstChild("Close")
            if close and not close:IsA("GuiButton") then
                close = close:FindFirstChildWhichIsA("GuiButton", true)
            end
            clickButton(close)
            task.wait(0.8)
        end
        if isOpen() and game_ and type(game_.Leave) == "function" then
            pcall(game_.Leave)
            pcall(function() plr:SetAttribute(GAME.attr, nil) end)
            local g, root = tombGui(), getRoot()
            if g then
                g.Visible = false
            end
            if root then
                root.Anchored = false
            end
        end
    end

    local function findPortal()
        local mg = findGame()
        local node = mg and type(mg.PortalPath) == "table" and findPath(Workspace, mg.PortalPath)
        if node and node:IsA("BasePart") then
            return node
        end
        local folder = Workspace:FindFirstChild(GAME.portalName, true)
        local part = folder and folder:FindFirstChild("Portal", true)
        return part and part:IsA("BasePart") and part or nil
    end

    local function enterViaPortal(timeout)
        local portal = findPortal() or loadPart(GAME.portal)
        if not portal then
            T.status = "portal not loaded (area locked?)"
            return false
        end
        local deadline = os.clock() + timeout
        while wanted() and os.clock() < deadline do
            if isOpen() and getState() then
                return true
            end
            -- step out of range first so the portal re-arms, then touch it
            Move.to(portal.Position + Vector3.new(0, 2, 18))
            task.wait(1.3)
            walkInto(portal, 7, function() return not wanted() or (isOpen() and getState() ~= nil) end)
            if isOpen() and getState() then
                return true
            end
        end
        return false
    end

    local function playAgain()
        local old = getState()
        local oldId = old and old.ServerRound and old.ServerRound.GameId
        if clickButton(resultsButton("PlayAgain")) then
            local deadline = os.clock() + 14
            while wanted() and isOpen() and os.clock() < deadline do
                local s = getState()
                if s and s.Phase ~= "Finished" then
                    local id = s.ServerRound and s.ServerRound.GameId
                    if (oldId and id and id ~= oldId) or (s.Phase == "Countdown" and s.Distance < 20) then
                        return true
                    end
                end
                task.wait(0.15)
            end
        end
        if wanted() then
            if isOpen() then
                leaveGame()
                task.wait(1)
            end
            return enterViaPortal(20)
        end
        return false
    end

    local brain = { nextThinkAt = 0, nextStepAt = 0, wantLane = 0 }
    local function farmTick(s, now)
        if now < brain.nextThinkAt then
            return
        end
        brain.nextThinkAt = now + Skill.lerp(0.13, 0.04)
        if Skill.slip(0.15) then
            return
        end
        local difficulty = s.ServerRound and s.ServerRound.Difficulty
        local action = RunnerBrain.plan(s, LANE_WIDTH, function(d) return tombCfg.getSpeed(d, difficulty) end, T)
        if action ~= "None" then
            findGame().OnAction(s, action)
        end
    end

    -- Reward inspection helpers.
    local function describeRewards(rewards)
        if type(rewards) ~= "table" then
            return "no-rewards-table", false
        end
        local parts = {}
        local sawHuge = false
        local total = 0
        for i, rw in ipairs(rewards) do
            total = total + 1
            if total <= 6 then
                if type(rw) == "table" then
                    local t = tostring(rw.Type or "")
                    local n = tostring(rw.Name or "")
                    local amt = rw.Amount and (" x" .. tostring(rw.Amount)) or ""
                    table.insert(parts, (t ~= "" and (t .. ":") or "") .. n .. amt)
                else
                    table.insert(parts, tostring(rw))
                end
            end
            if type(rw) == "table" and (rw.IsHuge == true or rw.Huge == true
                or (rw.Type == "Pet" and string.find(string.lower(tostring(rw.Name)), "huge", 1, true))) then
                sawHuge = true
            end
        end
        if #parts == 0 then
            return "empty(" .. tostring(#rewards) .. ")", sawHuge
        end
        return table.concat(parts, ", "), sawHuge
    end

    local function formatHugeText(rubies, odds)
        if type(odds) ~= "table" or not odds.OneIn then
            return "-"
        end
        local ok, chance = pcall(tombCfg.getHugeChance, rubies, odds)
        if not ok or type(chance) ~= "number" or chance <= 0 then
            return "collect more!"
        end
        local oneIn = math.max(math.round(1 / chance), 1)
        return "1 in " .. tostring(oneIn)
    end

    local function isMaxOdds(s)
        local sr = s.ServerRound
        if not sr or type(sr.HugeOdds) ~= "table" then
            return false
        end
        local odds = sr.HugeOdds
        if not ((odds.Rubies or odds.Canes) and odds.OneIn and odds.BestOneIn and odds.Multiplier) then
            return false
        end
        local ok, chance = pcall(tombCfg.getHugeChance, s.RubiesCollected or s.CandyCollected, odds)
        if not ok or type(chance) ~= "number" then
            return false
        end
        local cap = math.min((1 / odds.BestOneIn) * odds.Multiplier, 1)
        return chance >= cap - 1e-9
    end

    local run = { round = nil, handled = true, startedAt = 0, finishedAt = 0, nextAt = 0 }
    local retryAt = 0

    function Tomb.want()
        return Tomb.available and T.on and os.clock() >= retryAt
    end

    -- mid-run, or finished but not paid out yet: nothing else may take over
    function Tomb.locked()
        local s = isOpen() and getState()
        return s and (s.Phase ~= "Finished" or run.round ~= s.ServerRound or not run.handled) or false
    end

    function Tomb.leave()
        if isOpen() then
            leaveGame()
        end
        T.status = "idle"
    end

    local function onFinished(s, now)
        if run.round ~= s.ServerRound then
            run.round = s.ServerRound
            run.finishedAt = now
            run.handled = false
        end
        if not run.handled then
            T.status = "waiting for payout"
            local result = s.ServerRound and s.ServerRound.Result
            if result == nil and now - run.finishedAt < 7.5 then
                return
            end
            run.handled = true
            T.runs = T.runs + 1
            local paid = type(result) == "table" and result.Status == "Finished"
            Hooks.round(GAME.title, paid and result.Rewards or {}, {
                paid = paid, why = tostring(type(result) == "table" and result.Status or "no answer"), seconds = s.Clock,
                detail = string.format("Distance %.0f | Hits %d | Huge odds %s", T.distance, T.hits, T.hugeText),
            })
            if paid then
                T.paid = T.paid + 1
                local text, sawHuge = describeRewards(result.Rewards)
                T.lastReward = text
                if sawHuge then
                    T.huge = T.huge + 1
                    Alerts.huge("Huge from " .. GAME.title .. ": " .. tostring(select(2, Hooks.flat(result.Rewards))), (select(2, Hooks.flat(result.Rewards))))
                    if T.stopOnHuge then
                        T.on = false
                        return
                    end
                end
            else
                T.lastReward = "status=" .. tostring(type(result) == "table" and result.Status or "no result")
            end
            run.nextAt = now + 0.8 + Skill.pause() + (paid and 0 or 8)
            return
        end
        if now >= run.nextAt then
            T.status = "restarting"
            if playAgain() then
                run.startedAt = os.clock()
            else
                retryAt = os.clock() + 15
            end
        end
    end

    function Tomb.step()
        local s = isOpen() and getState()
        if not s then
            T.status = "entering"
            if enterViaPortal(25) then
                run.startedAt = os.clock()
            else
                retryAt = os.clock() + 30
            end
            return
        end
        local now = os.clock()
        T.rubies = s.RubiesCollected or s.CandyCollected or 0
        T.chests = s.ChestsCollected or s.GiftsCollected or 0
        T.distance = s.Distance
        local hits = s.Hits or 0
        if hits > T.hits and s.Phase ~= "Countdown" then -- remember what went wrong
            local near = "gap"
            for _, sec in ipairs(s.Sections or s.Cars or {}) do
                for _, ob in ipairs(sec.Obstacles) do
                    if math.abs(ob.Distance - s.Distance) < 5 then
                        near = ob.Kind .. " lane " .. ob.Lane
                    end
                end
            end
            T.lastHit = string.format("%s at %.0f, lane %d x %.1f h %.1f roll %.2f, frame gap %.0f ms", near, s.Distance, s.Lane, s.X,
                s.Height, s.RollUntil - s.Clock, (now - (run.lastStep or now)) * 1000)
        end
        run.lastStep = now
        T.hits = hits
        if S.noHit and s.Clock then -- still dodges, but a bad frame doesn't end the run
            s.SafeUntil = s.Clock + 0.5
        end
        if s.ServerRound and s.ServerRound.HugeOdds then
            T.hugeText = formatHugeText(T.rubies, s.ServerRound.HugeOdds)
        end
        if s.Phase == "Countdown" then
            T.status = "countdown"
            run.startedAt = now
        elseif s.Phase == "Playing" then
            local capped = isMaxOdds(s)
            if capped or now - run.startedAt > MAX_RUN_SECONDS then
                T.status = capped and "max odds - cashing out" or "time cap - cashing out"
                local mg = findGame()
                if type(mg.EndRun) == "function" then -- what the menu's X button does: ends the run and pays out
                    pcall(mg.EndRun, s)
                    task.wait(0.3)
                end
            else
                local danger = s.Clock < (s.MummyCloseUntil or s.CatCloseUntil or 0)
                T.status = danger and "farming (" .. GAME.chaser .. " close)" or "farming"
                farmTick(s, now, danger)
            end
        elseif s.Phase == "Finished" then
            onFinished(s, now)
        end
        RunService.Heartbeat:Wait()
    end
    return Tomb
end
local Tomb = newRunner(T, tombCfg, {
    name = "TombEscape", title = "Tomb Escape", attr = "TombEscapeOpen", portalName = "TombEscapePortal",
    portal = CFG.PORTAL_TOMB, chaser = "mummy",
})
local Express = newRunner(E, serverModule("ExpressRunConfig"), {
    name = "ExpressRun", title = "Express Run", attr = "ExpressRunOpen", portalName = "ExpressRunPortal",
    portal = CFG.PORTAL_EXPRESS, chaser = "Grinch Cat",
})

---------------------------------------------------------------------------
-- brains: state in, steering out (x, z of the game's own MoveVector).
-- they look ahead with the minigame's own simulation module on a copied run.
---------------------------------------------------------------------------
local Brains = {}
do
    local function shadow(t)
        return setmetatable({}, { __index = t })
    end

    -- Penguin Slide ------------------------------------------------------
    function Brains.penguin(sim)
        local function steerTo(run, x)
            return math.clamp((x - run.X - run.LatVel * 0.12) / 3.5, -1, 1)
        end
        return function(st, now, G)
            local run = st.Run
            local track = run.Track
            if now >= (G.nextThink or 0) and not Skill.slip(0.12) then
                G.nextThink = now + Skill.lerp(0.26, 0.1)
                local half = math.max(sim.getFrame(track, run.S).Width / 2 - 4, 4)
                local spots, seen = { G.tx or run.X }, {}
                for x = -half, half, half / 3 do
                    table.insert(spots, x)
                end
                for i = run.NextDiamond, #track.Diamonds do
                    local d = track.Diamonds[i]
                    if d.S > run.S + 110 or #spots > 14 then
                        break
                    end
                    local key = math.floor(d.X / 2 + 0.5)
                    if d.S > run.S + 6 and not run.Taken[i] and not seen[key] then
                        seen[key] = true
                        table.insert(spots, d.X)
                    end
                end
                local best, bestScore, bestHop
                local function try(x, hop, x2)
                    local s = table.clone(run)
                    s.Taken, s.Bonked, s.PadsUsed = shadow(run.Taken), shadow(run.Bonked), shadow(run.PadsUsed)
                    for i = 1, 30 do
                        sim.update(s, 0.05, { Steer = steerTo(s, i > 11 and x2 or x), JumpPressed = hop and i == 1 })
                        if s.Finished then
                            break
                        end
                    end
                    local score = (s.Diamonds - run.Diamonds) - (s.Bonks - run.Bonks) * 25
                        + (s.S - run.S) * 0.01 - math.abs(x - (G.tx or x)) * 0.02
                    if not bestScore or score > bestScore then
                        best, bestScore, bestHop = x, score, hop
                    end
                end
                for _, x in ipairs(spots) do
                    try(x, false)
                end
                local first = best
                for _, x in ipairs(spots) do
                    if math.abs(x - first) > 3 then
                        try(first, false, x)
                        try(x, false, first)
                    end
                end
                if not run.Air then
                    try(best, true)
                    if bestHop then
                        G.act("Jump")
                    end
                end
                G.tx = best
                G.off = Skill.rand(-1, 1) * Skill.lerp(2.4, 0.4)
            end
            return steerTo(run, (G.tx or 0) + (G.off or 0)), 0
        end
    end

    -- Penguin Slide ------------------------------------------------------
    -- the slide never changes, so the best line down (397 of 504 diamonds) was searched beforehand.
    -- if the track is ever rebuilt, the look-ahead brain takes over
    do
        local LINE = "8,0.0 14,-4.6 21,-4.8 29,-6.3 36,-5.1 45,-6.3 54,-2.8 63,1.8 74,1.2 86,-4.4 98,-4.8 110,-1.7 124,4.3 137,4.8 151,1.7 165,2.6 180,8.2 194,6.3 209,-0.4 224,-5.5 240,-9.5 255,-8.8 271,-3.2 286,4.0 302,7.0 318,2.9 334,-1.8 350,-5.8 366,-9.6 382,-6.5 398,-8.8 414,-6.4 436,-8.8 459,-8.7 481,-10.1 502,-6.6 523,0.3 542,1.8 558,2.4 574,4.7 591,5.1 607,3.2 624,4.4 642,7.7 662,4.6 682,6.9 701,6.8 720,8.1 739,4.7 757,0.0 776,0.7 794,-0.6 811,-4.0 829,-7.7 847,-11.5 864,-8.5 881,-1.6 898,-1.0 915,2.8 932,5.2 949,1.0 966,3.1 983,0.7 1000,-6.1 1016,-11.3 1034,-17.6 1056,-15.8 1081,-11.5 1106,-5.3 1131,2.1 1157,9.7 1183,10.4 1208,5.0 1233,2.1 1258,0.2 1282,-0.1 1300,3.3 1318,4.9 1336,4.9 1353,4.9 1371,2.1 1388,2.2 1406,5.0 1427,10.5 1448,8.6 1468,1.9 1488,-3.2 1508,-9.5 1527,-7.8 1546,-1.1 1565,6.3 1584,11.6 1602,8.8 1620,2.0 1639,-5.5 1657,-8.5 1675,-9.0 1693,-4.5 1710,-4.3 1728,-0.6 1746,6.4 1763,7.0 1781,1.7 1798,-5.5 1816,-6.2 1833,-0.9 1850,6.4 1868,7.0 1885,1.7 1903,-5.5 1920,-8.5 1937,-4.4 1954,2.6 1972,3.2 1989,7.0 2006,4.9 2024,0.4 2041,1.1 2058,-2.5 2076,-2.5 2094,0.6 2111,-0.3 2129,-3.6 2147,-5.0 2165,-7.5 2183,-8.3 2200,-7.9 2218,-6.4 2234,-3.6 2250,-0.2 2266,2.0 2282,5.9 2298,3.6 2315,-2.6 2331,-9.5 2347,-11.4 2363,-8.1 2379,-7.5 2395,-5.9 2411,-1.1 2427,3.9 2443,4.2 2459,0.1 2475,-6.7 2491,-5.0 2508,-0.6 2525,3.2 2550,0.2 2574,0.2 2597,3.4 2621,7.0 2641,5.0 2656,4.8 2671,4.8 2686,1.3 2701,-3.0 2716,-4.4 2731,-4.2 2746,-4.2 2761,-1.4 2776,-1.5 2791,-0.2 2806,-0.9 2821,0.0 2836,-0.8 2851,0.1 2869,3.4 2888,7.1 2907,8.6 2926,6.6 2945,9.9 2963,7.7 2982,10.1 3000,12.3 3018,16.9"
        local JUMPS = { 522.5, 1208.5, 2164.7, 2298.5, 2378.7, 2597.5, 2620.7 }
        local lookAhead = Brains.penguin
        local points
        local function lineAt(s)
            if not points then
                points = {}
                for a, b in string.gmatch(LINE, "(%-?[%d.]+),(%-?[%d.]+)") do
                    table.insert(points, { tonumber(a), tonumber(b) })
                end
            end
            local lo, hi = 1, #points
            while hi - lo > 1 do
                local mid = (lo + hi) // 2
                if points[mid][1] <= s then
                    lo = mid
                else
                    hi = mid
                end
            end
            local a, b = points[lo], points[hi]
            return a[2] + (b[2] - a[2]) * math.clamp((s - a[1]) / math.max(b[1] - a[1], 0.01), 0, 1)
        end
        function Brains.penguin(sim)
            local backup = lookAhead(sim)
            return function(st, now, G)
                local run = st.Run
                local track = run.Track
                if track.DiamondTotal ~= 504 or #track.Diamonds ~= 477 or math.abs(track.FinishS - 3012) > 1 or #track.Obstacles ~= 17 then
                    return backup(st, now, G)
                end
                local speed = sim.getForwardSpeed(run)
                if now >= (G.nextWobble or 0) then
                    G.nextWobble = now + Skill.rand(0.4, 1)
                    G.off = Skill.rand(-1, 1) * Skill.lerp(3.2, 0.3)
                end
                G.jump = G.jump or 1
                while JUMPS[G.jump] and run.S > JUMPS[G.jump] + 25 do
                    G.jump = G.jump + 1
                end
                if JUMPS[G.jump] and not run.Air and run.S >= JUMPS[G.jump] - speed * 0.02 then
                    G.jump = G.jump + 1
                    G.act("Jump")
                end
                local reach = run.Air and 0.24 or 0.13
                local want = (lineAt(run.S + speed * reach) - run.X) / reach + G.off * 2
                return math.clamp((want + (want - run.LatVel) * (run.Air and 1 or 0.4)) / sim.STEER_SPEED, -1, 1), 0
            end
        end
    end

    -- Vine Rush ----------------------------------------------------------
    -- bananas raise the Huge luck, so every hold is planned for the bananas on the way to the next one
    function Brains.vine(sim)
        local BANANA, SECOND = 4, 1.5
        local function flyMove(run, style)
            local aim = sim.getNextTarget(run)
            local dx = aim and math.clamp((aim.X - run.Position.X) / 8, -1, 1) or 0
            return Vector3.new(style == 2 and 0 or dx * 0.6, 0, style == 3 and -0.9 or style == 2 and 0.1 or 0.85)
        end
        local function pump(run)
            return Vector3.new(0, 0, run.Velocity.Z >= 0 and 1 or -1)
        end
        local function copy(run)
            local s = table.clone(run)
            s.Collected, s.BrokenUntil = shadow(run.Collected), table.clone(run.BrokenUntil)
            return s
        end
        local DT = 1 / 24 -- the sim splits every step in four, that is fine enough to plan with
        -- fly on from s until something holds us again. nil = we fell
        local function fly(from, style, wait, press)
            local s = copy(from)
            local vine, flown, letGo = s.Vine, 0, s.Mode ~= "Swinging"
            while flown < 3.2 do
                flown = flown + DT
                local move = { Holding = letGo and flown >= wait, Move = flyMove(s, style), Pressed = press and flown <= DT }
                letGo = true
                for _, e in ipairs(sim.update(s, DT, move)) do
                    if e.Type == "Fell" then
                        return nil
                    elseif (e.Type == "Caught" and s.Vine ~= vine) or e.Type == "Landed"
                        or e.Type == "Checkpoint" or e.Type == "Finished" then
                        return s, flown
                    end
                end
            end
            return nil
        end
        local WAYS = { { 1, 0 }, { 2, 0 }, { 3, 0 }, { 1, 0.45 } }
        local function longest(run)
            return run.Vine and run.Vine.Kind == "Snap" and 1.35 - (run.Clock - run.GrabbedAt) or 3
        end
        -- swings on from `run` and tries to let go at the given moments (nil = all). fills `out` with { t, style, wait, score, state }
        local function try(run, out, moments, ways, slice)
            local s, t, n = copy(run), 0, 0
            local last = moments and moments[#moments] or longest(run)
            -- three stars need 24 seconds: hurry when we are behind
            local late = run.Time > run.Position.Z / 1130 * 21.5 + 0.6 and 7 or SECOND
            local k = 1
            while t <= last + 1e-3 and s.Mode == "Swinging" and s.Vine == run.Vine do
                if moments and moments[k] and t + DT / 2 >= moments[k] or not moments and n % 2 == 0 then
                    k = k + 1
                    for _, w in ipairs(ways) do
                        local e, flown = fly(s, w[1], w[2])
                        if e then
                            table.insert(out, {
                                t = t, style = w[1], wait = w[2], state = e,
                                score = (e.Bananas - run.Bananas) * BANANA - (t + flown) * late + (e.Position.Z - run.Position.Z) * 0.05,
                            })
                        end
                        if slice and os.clock() > out.stop then
                            coroutine.yield()
                        end
                    end
                end
                n = n + 1
                t = t + DT
                sim.update(s, DT, { Holding = true, Move = pump(s) })
            end
            table.sort(out, function(a, b) return a.score > b.score end)
            out.done = true
        end
        -- best moments to let go, searched beforehand for all 14 vines (53 of 65 bananas in 19.4 s).
        -- the live catch is never quite the same, so the moments around them are tried on the real state
        local BEST = { 0.42, 0.33, 0.33, 0.33, 0.58, 0.42, 0.33, 0.25, 0.33, 0.42, 0.42, 0.25, 0.33, 0.42 }
        local function plan(run, held)
            local vines = run.Layout and run.Layout.Vines
            local hint = vines and #vines == #BEST and BEST[table.find(vines, run.Vine) or 0]
            if hint then
                local moments, out = {}, { stop = math.huge }
                for k = -3, 4 do
                    local t = hint - held + k * DT
                    if t >= 0 then
                        table.insert(moments, t)
                    end
                end
                if #moments > 0 then
                    try(run, out, moments, WAYS)
                    if out[1] then
                        return out[1]
                    end
                end
            end
            local out = { stop = math.huge } -- unknown course or no good way: look at the whole swing
            try(run, out, nil, WAYS)
            return out[1]
        end

        return function(st, _, G)
            local run = st.Run
            local now = run.Clock -- the game slows down on lag, so its own clock counts
            if run.Mode == "Ready" then
                -- a short breather on every platform, it also keeps the section times believable
                G.vine, G.letGoAt, G.style, G.wait = nil, nil, 1, 0
                st.Holding = false
                G.readyAt = G.readyAt or os.clock() + Skill.rand(0.2, 0.4) + Skill.lerp(0.9, 0.1)
                if os.clock() >= G.readyAt then
                    G.readyAt = nil
                    st.PressedQueued, st.Holding = true, true
                end
                return 0, 0
            elseif run.Mode == "Swinging" then
                if G.vine ~= run.Vine then
                    G.vine, G.letGoAt, G.thinkAt = run.Vine, nil, now
                    G.caughtAt = now
                end
                if not G.letGoAt and now >= G.thinkAt then
                    G.thinkAt = now + 0.4
                    local pick = plan(run, now - G.caughtAt)
                    if pick then
                        G.letGoAt = now + pick.t + Skill.rand(0, 1) * Skill.lerp(0.07, 0.004)
                        G.style, G.wait = pick.style, pick.wait
                    end
                end
                if G.letGoAt and now >= G.letGoAt - 0.012 then
                    G.letGoAt, G.thinkAt = nil, now + 0.4
                    G.flownAt = now
                    st.Holding = false
                end
                local m = pump(run)
                return m.X, m.Z
            end
            G.vine = nil
            st.Holding = run.Mode == "Flying" and now - (G.flownAt or 0) >= (G.wait or 0)
            local m = flyMove(run, G.style or 1)
            return m.X, m.Z
        end
    end

    -- Cop Chase ----------------------------------------------------------
    function Brains.cop(sim)
        local function wrap(a)
            return (a + math.pi) % (2 * math.pi) - math.pi
        end
        local function clone(run, keep)
            local s = table.clone(run)
            s.Car, s.Random = table.clone(run.Car), run.Random:Clone()
            s.HideTaken, s.PendingSpawns = table.clone(run.HideTaken), table.clone(run.PendingSpawns)
            s.CaughtPets, s.Escapees = table.clone(run.CaughtPets), {}
            for _, e in ipairs(run.Escapees) do
                if (e.Position - run.Car.Position).Magnitude < 60 or e.Id == keep then
                    table.insert(s.Escapees, table.clone(e))
                end
            end
            return s
        end
        local function find(run, id)
            for _, e in ipairs(run.Escapees) do
                if e.Id == id then
                    return e
                end
            end
            return nil
        end
        local function drive(run, id, bias)
            local car, e = run.Car, find(run, id)
            if not e then
                return 1, 0
            end
            local gap = e.Position - car.Position
            local lead = math.clamp(gap.Magnitude / 75, 0, 0.9)
            local aim = gap + e.Velocity * lead
            local err = wrap(math.atan2(aim.X, aim.Y) + (bias or 0) - car.Heading)
            local steer = math.clamp(-err * 2.4, -1, 1)
            local throttle = 1
            if math.abs(err) > 1.3 and gap.Magnitude < 32 then
                throttle = car.Speed > 26 and -0.5 or 0.5
            elseif math.abs(err) > 2 then
                throttle = car.Speed > 34 and -0.4 or 0.7
            end
            return throttle, steer
        end
        local function netReady(run)
            local car = run.Car
            if car.NetCooldown > 0 then
                return false
            end
            local fwd = sim.getForward(car.Heading)
            for _, e in ipairs(run.Escapees) do
                local gap = e.Position - car.Position
                local dist = gap.Magnitude - e.Info.Radius
                if dist <= sim.NET_CLOSE_RANGE
                    or (dist <= sim.NET_RANGE - 1 and gap.Magnitude > 0.01
                        and fwd:Dot(gap.Unit) >= math.cos(sim.NET_HALF_ANGLE * 0.92)) then
                    return true
                end
            end
            return false
        end
        return function(st, now, G)
            local run = st.Run
            local car = run.Car
            if now >= (G.nextThink or 0) and not Skill.slip(0.15) then
                G.nextThink = now + Skill.lerp(0.45, 0.2)
                local list = {}
                for _, e in ipairs(run.Escapees) do
                    local gap = e.Position - car.Position
                    local turn = math.abs(wrap(math.atan2(gap.X, gap.Y) - car.Heading))
                    local cost = gap.Magnitude / 45 + turn * 0.55 + (e.Id == G.id and -0.4 or 0)
                    table.insert(list, { id = e.Id, rate = (e.Info.Points + 1.2) * (e.Kind == "MostWanted" and 3 or 1) / (cost + 0.8) })
                end
                table.sort(list, function(a, b) return a.rate > b.rate end)
                local best, bestScore, bestBias = nil, -math.huge, 0
                for i = 1, math.min(#list, 2) do
                    for _, bias in ipairs({ 0, -0.6, 0.6, -1.2, 1.2 }) do
                        local s = clone(run, list[i].id)
                        for step = 1, 14 do
                            local t, r = drive(s, list[i].id, step < 7 and bias or 0)
                            sim.update(s, 0.1, { Throttle = t, Steer = r, NetPressed = netReady(s) })
                        end
                        local e = find(s, list[i].id)
                        local score = (s.Points - run.Points) * 12 - (s.Crashes - run.Crashes) * 4
                            - (e and (e.Position - s.Car.Position).Magnitude * 0.12 or 0)
                            + math.abs(s.Car.Speed) * 0.03 + list[i].rate * 1.5
                            - (s.Car.Position - car.Position).Magnitude * -0.02
                        if score > bestScore then
                            best, bestScore, bestBias = list[i].id, score, bias
                        end
                    end
                end
                G.id, G.bias, G.biasUntil = best, bestBias, now + 0.5
            end
            -- wedged against a wall: back out
            if math.abs(car.Speed) > 5 then
                G.movedAt = now
            elseif now - (G.movedAt or now) > 0.7 then
                G.backUntil = now + 0.8
                G.movedAt = now
            end
            if now < (G.backUntil or 0) then
                return 0.7, 1
            end
            if netReady(run) then
                G.netAt = G.netAt or now + Skill.rand(0.02, 0.06) + Skill.lerp(0.22, 0.02)
                if now >= G.netAt then
                    G.netAt = nil
                    st.NetQueued = true
                end
            else
                G.netAt = nil
            end
            local throttle, steer = drive(run, G.id, now < (G.biasUntil or 0) and G.bias or 0)
            return steer, -throttle
        end
    end

    -- Lava Climb ---------------------------------------------------------
    -- plans several platforms ahead on a small copy of the tower: which one next, and when to jump.
    -- embers are worth a detour as long as the lava is far enough away
    do
        local RING = 169.64600329384882
        local DT = 1 / 60 -- follows the real frame time
        local AIR = { false }
        local DELAYS = { 0, 0.06, 0.12, 0.18, 0.25, 0.32, 0.4, 0.48, 0.57, 0.67, 0.78, 0.9 }

        local function off(a, b)
            local d = (b - a) % RING
            return d > RING / 2 and d - RING or d
        end
        local function steer(s, p)
            return math.clamp((off(s.S, p.at) - s.v * 0.09) / 1.6, -1, 1)
        end

        -- runs until the next landing. false = burned
        local function fly(s, all, goal, delay, maxTime)
            local list, loot = {}, {} -- only what this hop can touch
            for _, p in ipairs(all) do
                if p.h > s.h - 22 and p.h < s.h + (s.vs > 60 and 34 or 13) then
                    table.insert(list, p)
                    if p.ember and not s.got[p.id] then
                        table.insert(loot, p)
                    end
                end
            end
            local t, pressed, jumped = 0, false, delay == nil
            while t < maxTime do
                t = t + DT
                s.t = s.t + DT
                -- platforms
                local g = s.g
                for _, p in ipairs(list) do
                    if p.move then
                        p.at = p.base + math.sin(s.t * 1.5 + p.phase) * 5
                        if g == p then
                            s.S = s.S + (p.at - (p.base + math.sin((s.t - DT) * 1.5 + p.phase) * 5))
                        end
                    end
                end
                for id, crumble in pairs(s.crumble) do
                    if crumble > 0 and crumble <= s.t then
                        s.crumble = table.clone(s.crumble)
                        s.crumble[id] = -(s.t + 3) -- broken until
                        break
                    end
                end
                -- player
                if s.t >= s.knocked then
                    s.v = s.v + (steer(s, goal) * 24 - s.v) * (1 - math.exp(-(g and 16 or 9) * DT))
                end
                s.S = s.S + s.v * DT
                if g then
                    local cr = s.crumble[g.id]
                    if cr and cr < 0 and s.t < -cr or math.abs(off(g.at, s.S)) > g.w / 2 + 0.8 then
                        s.g, s.vs, s.left = nil, 0, s.t
                        if delay and not pressed then -- the driver jumps at the edge at the latest
                            s.edge = true -- longer delays end up the same
                            pressed, jumped, s.vs = true, true, 53.47896782848375
                        end
                    end
                end
                if not pressed and delay and t >= delay then
                    pressed = true
                    if s.g then
                        s.g, s.left, s.vs, jumped = nil, -1, 53.47896782848375, true
                    end
                end
                local landed = nil
                if not s.g then
                    local before = s.h
                    s.vs = math.max(s.vs - (s.vs > 0 and 130 or 155) * DT, -85)
                    s.h = s.h + s.vs * DT
                    if s.vs <= 0 then
                        for _, p in ipairs(list) do
                            if p.h - 0.01 <= before and s.h <= p.h and (not landed or p.h > landed.h) then
                                local cr = s.crumble[p.id]
                                if not (cr and cr < 0 and s.t < -cr) and s.t >= p.broken
                                    and math.abs(off(p.at, s.S)) <= p.w / 2 - 0.1 then
                                    landed = p
                                end
                            end
                        end
                    end
                    if landed then
                        s.h = landed.h
                        if landed.vent then -- thrown up several rows: the next hop is picked in the air
                            s.vs, s.vented = 83.78544026261365, true
                            return true
                        else
                            s.g, s.vs = landed, 0
                            if landed.crumble and not s.crumble[landed.id] then
                                s.crumble = table.clone(s.crumble)
                                s.crumble[landed.id] = s.t + 0.75
                            end
                        end
                    end
                end
                -- embers
                for _, p in ipairs(loot) do
                    if not s.got[p.id] and s.h - p.h > -2 and s.h - p.h < 6 and math.abs(off(p.at, s.S)) <= 2.6 then
                        s.got = table.clone(s.got)
                        s.got[p.id] = true
                        s.embers = s.embers + 1
                    end
                end
                -- the one fireball on its way
                local shot = s.shot
                if shot and s.t >= shot.at then
                    s.shot = nil
                    s.crumble = table.clone(s.crumble)
                    s.crumble[shot.p.id] = -(s.t + 2.5)
                    local dh = s.h - shot.p.h
                    if math.abs(off(shot.p.at, s.S)) <= shot.p.w / 2 + 2 and dh > -1.5 and dh < 6.5 and s.t >= s.safe then
                        s.hit = true
                        return true
                    end
                end
                s.top = math.max(s.top, s.h)
                s.lava = s.lava + s.lavaSpeed * (s.h - s.lava > 46 and 2.6 or 1) * DT
                if s.h <= s.lava + 0.8 then
                    return false
                end
                if landed and (jumped or landed ~= g) then
                    return true
                end
                if delay == -1 and t >= 0.3 then -- just wait here a moment
                    return s.g ~= nil
                end
            end
            return s.g ~= nil
        end

        local function snapshot(c)
            local list, map = {}, {}
            for _, p in pairs(c.Platforms) do
                if p.Height > c.Height - 18 and p.Height < c.Height + 62 then
                    local q = {
                        id = p.Id, h = p.Height, w = p.Width, at = p.S, base = p.BaseS, move = p.Kind == "Moving", phase = p.MovePhase,
                        vent = p.Kind == "Vent", crumble = p.Kind == "Crumble", ember = p.HasEmber, main = p.IsMain, broken = p.BrokenUntil, row = p.Row,
                    }
                    map[p] = q
                    table.insert(list, q)
                end
            end
            local s = {
                t = c.Time, S = c.S, h = c.Height, v = c.Speed, vs = c.VerticalSpeed, g = c.Ground and map[c.Ground], left = c.LeftGroundAt,
                knocked = c.KnockedUntil, safe = c.SafeUntil, lava = c.Lava, top = c.MaxHeight, embers = 0, got = {}, crumble = {}, score = 0, cost = 0,
            }
            local k = math.clamp(c.MaxHeight / 850, 0, 1)
            s.lavaSpeed = 2 + 3.6 * k + math.max(c.MaxHeight - 850, 0) * 0.004
            for p, q in pairs(map) do
                if p.CrumbleAt then
                    s.crumble[q.id] = p.CrumbleAt
                end
            end
            if c.Shot and map[c.Shot.Platform] then
                s.shot = { at = c.Shot.HitAt, p = map[c.Shot.Platform] }
            end
            table.sort(list, function(a, b) return a.h < b.h end)
            return s, list
        end

        local function think(c, limit)
            local root, list = snapshot(c)
            local gap = root.h - root.lava
            local emberValue = math.clamp((gap - 28) * 0.7, 0.6, 12)
            local pace = 8.2
            local beam, best = { root }, nil
            for depth = 1, 5 do
                local pool = {}
                for _, node in ipairs(beam) do
                    local size = #pool
                    for pass = 1, 2 do
                        for _, p in ipairs(list) do
                            local dh = p.h - node.h
                            local reach = math.abs(off(node.S, p.at)) - p.w / 2
                            local useful = dh > 0.5 or p.ember and not node.got[p.id] or node.g and not node.g.main and p.main
                            local options = nil
                            if (pass == 1) ~= useful then
                                options = nil
                            elseif node.g then
                                if p ~= node.g and dh > -14 and dh < 10.7 and reach < 34 then
                                    options = DELAYS
                                end
                            elseif dh > -40 and dh < math.max(node.vs, 0) ^ 2 / 260 + 0.5 and reach < 40 then
                                options = AIR
                            end
                            for _, d in ipairs(options or AIR) do
                                if not options then
                                    break
                                end
                                local s = table.clone(node)
                                s.vented, s.edge = false, false
                                for _, q in ipairs(list) do -- moving platforms: back to this branch's time
                                    if q.move then
                                        q.at = q.base + math.sin(s.t * 1.5 + q.phase) * 5
                                    end
                                end
                                local alive = fly(s, list, p, d or nil, (d or 0) + (node.vs > 60 and 2.4 or 1.4))
                                local g = s.g
                                local shaky = 0
                                if DT > 1 / 50 and alive and g and depth == 1 and node.g then -- must still work when a frame comes late
                                    local late = table.clone(node)
                                    late.v = late.v * 0.93
                                    for _, q in ipairs(list) do
                                        if q.move then
                                            q.at = q.base + math.sin(late.t * 1.5 + q.phase) * 5
                                        end
                                    end
                                    if not fly(late, list, p, d + 0.05, d + 1.5) or late.g ~= p then
                                        shaky = 15
                                    end
                                end
                                if alive and (g and (g == p or not node.g) or s.hit or s.vented) then
                                    s.first = node.first or { goal = p.id, delay = d or nil }
                                    s.cost = node.cost + shaky + (s.hit and 90 or 0) + (g and not g.main and 0 or 0)
                                    if g then
                                        s.cost = s.cost + math.max(math.abs(off(g.at, s.S)) - g.w / 2 + 1.6, 0) * 7
                                    end
                                    s.score = (s.vented and s.h + 24 or s.h) - root.h - (s.t + (s.vented and 1.2 or 0) - root.t) * pace
                                        + s.embers * emberValue - s.cost - (g and g.crumble and 1 or 0) - (g and not g.main and 9 or 0)
                                        + math.min(s.h - s.lava - 14, 0) * 2.5
                                    s.done = s.hit
                                    table.insert(pool, s)
                                end
                                if s.edge then
                                    break
                                end
                            end
                        end
                        if #pool > size then
                            break
                        end
                    end
                end
                if #pool == 0 then
                    break
                end
                table.sort(pool, function(a, b) return a.score > b.score end)
                beam = {}
                local perPlace = {}
                for _, s in ipairs(pool) do
                    local key = (s.g and s.g.id or 0) * 8 + s.embers
                    perPlace[key] = (perPlace[key] or 0) + 1
                    if perPlace[key] <= 2 then
                        if not s.done then
                            table.insert(beam, s)
                        end
                        if #beam >= limit then
                            break
                        end
                    end
                end
                local top = pool[1]
                -- deeper plans are worth more: they proved that there is a way on
                if not best or top.score + depth * 6 > best.value then
                    best = { value = top.score + depth * 6, first = top.first, score = top.score }
                end
                if #beam == 0 then
                    break
                end
            end
            return best
        end

        -- still on course for the platform we jumped at?
        local function onCourse(c, goal)
            local s, list = snapshot(c)
            for _, p in ipairs(list) do
                if p.id == goal.Id then
                    return fly(s, list, p, nil, 2.4) and not s.hit and (s.vented or s.g == p)
                end
            end
            return false
        end

        function Brains.lava(sim)
            return function(st, _, G)
                local c = st.Course
                local now = c.Time -- the game slows down on lag, so its own clock counts
                G.frame = math.clamp((G.frame or 0.02) * 0.8 + (now - (G.lastTime or now)) * 0.2, 0.01, 0.05)
                G.lastTime = now
                DT = math.clamp(G.frame, 1 / 60, 0.045)
                local grounded = c.Ground ~= nil
                local shot = c.Shot
                if grounded ~= G.grounded or c.Ground ~= G.ground or shot ~= G.shot then
                    if G.jumpAt and G.grounded and not grounded then
                        G.jumpAt = now -- ran off the edge a moment early, the game still allows the jump
                    elseif grounded ~= G.grounded or c.Ground ~= G.ground then
                        G.jumpAt = nil
                    end
                    G.grounded, G.ground, G.shot = grounded, c.Ground, shot
                    G.nextThink = math.min(G.nextThink or 0, now)
                    G.fresh = true
                end
                if c.Time < c.KnockedUntil then
                    return 0, 0
                end
                if G.jumpAt and now >= G.jumpAt - G.frame * 0.5 then
                    G.jumpAt = nil
                    G.act("Jump")
                    G.nextThink = now + 0.1
                elseif now >= (G.nextThink or 0) and (G.fresh or not G.jumpAt) then
                    G.fresh = false
                    G.nextThink = now + (grounded and 0.12 or 0.16)
                    local plan = (grounded or not G.goal or not onCourse(c, G.goal)) and think(c, 7) or nil
                    if plan then
                        G.goal = nil
                        for _, p in pairs(c.Platforms) do
                            if p.Id == plan.first.goal then
                                G.goal = p
                            end
                        end
                        G.jumpAt = plan.first.delay and now + plan.first.delay + Skill.rand(0, 1) * Skill.lerp(0.06, 0) or nil
                    end
                end
                local goal = G.goal
                if not goal then
                    return c.Ground and math.clamp((sim.GetOffset(c.S, c.Ground.S) - c.Speed * 0.09) / 1.6, -1, 1) or 0, 0
                end
                local x = math.clamp((sim.GetOffset(c.S, goal.S) - c.Speed * 0.09) / 1.6, -1, 1)
                if grounded and not G.jumpAt and c.Ground ~= goal then -- no way found yet: stay on
                    local o = sim.GetOffset(c.Ground.S, c.S)
                    if math.abs(o) > c.Ground.Width / 2 - 1.5 and o * x > 0 then
                        return math.clamp(-c.Speed * 0.1, -1, 1), 0
                    end
                end
                return x, 0
            end
        end
    end

    -- Lava Climb, flying: glides up the real tower a bit below the climb speed the server allows (20 studs/s),
    -- takes every ember on the way and dives into the lava once the best Huge odds are reached
    do
        local walk = Brains.lava
        function Brains.lava(sim)
            local onFoot = walk(sim)
            return function(st, now, G)
                if not S.lavaFly then
                    return onFoot(st, now, G)
                end
                local c = st.Course
                local dt = math.clamp(c.Time - (G.t or c.Time), 0, 0.1)
                G.t = c.Time
                if not G.h then
                    G.h, G.s, G.side = c.Height, c.S, 0
                    G.start = c.Time + Skill.rand(0.3, 0.9)
                end
                if c.Time < G.start then
                    return 0, 0
                end
                c.Ground, c.SafeUntil = nil, c.Time + 5
                if G.dive or S.lavaDone(st) then
                    G.dive = true
                    G.fall = math.min((G.fall or 0) + 120 * dt, 80)
                    G.h = G.h - G.fall * dt
                    c.Height, c.VerticalSpeed = G.h, 1
                    return 0, 0
                end
                -- lowest ember that is still ahead
                local target
                G.skip = G.skip or {}
                for _, p in pairs(c.Platforms) do
                    if p.HasEmber and p.Height > G.h - 5.5 then
                        if G.skip[p] == nil then -- even good players miss a few
                            G.skip[p] = Skill.rand(0, 1) < 0.04
                        end
                        if not G.skip[p] and (not target or p.Height < target.Height) then
                            target = p
                        end
                    end
                end
                if now >= (G.wobbleAt or 0) then -- no perfectly straight line, no constant speed
                    G.wobbleAt = now + Skill.rand(0.6, 1.6)
                    G.speed = S.lavaSpeed * Skill.rand(0.86, 1)
                end
                local rise = (G.speed or 14) * dt
                -- never ahead of what the server accepts, whatever the frame rate does
                local limit = (c.Time - 1) * S.lavaSpeed + 12
                local want = 0
                if target then
                    limit = math.min(limit, target.Height + 5)
                    want = math.clamp(sim.GetOffset(G.s, target.S) * 7, -62, 62)
                end
                G.side = G.side + (want - G.side) * (1 - math.exp(-12 * dt))
                G.s = G.s + G.side * dt
                G.h = math.max(G.h, math.min(G.h + rise, limit))
                c.S, c.Speed = G.s, 0
                c.Height = G.h
                c.VerticalSpeed = 12 -- keeps the game from landing us on the platforms we pass
                c.Lava = math.min(c.Lava, G.h - 24)
                return math.clamp(G.side / 40, -1, 1), 0
            end
        end
    end

    -- Santa's Delivery ---------------------------------------------------
    do
        local function fall(drop)
            return (math.sqrt(49 + 280 * drop) - 7) / 140
        end
        function Brains.santa(st, now, G)
            if now >= (G.nextThink or 0) and not Skill.slip(0.12) then
                G.nextThink = now + Skill.lerp(0.28, 0.12)
                local stops = {}
                for i = st.NextRing, math.min(st.NextRing + 4, #st.Rings) do
                    local r = st.Rings[i]
                    if r.Distance - st.Distance < 300 then
                        table.insert(stops, { d = r.Distance, x = r.X, y = r.Y, ring = r })
                    end
                end
                for _, c in ipairs(st.Chimneys) do
                    local d = c.Distance - st.Distance
                    if d > 8 and d < 300 and c.Kind ~= "Naughty" and c.Sent < c.Needed then
                        table.insert(stops, { d = c.Distance, x = c.X, chimney = c })
                    end
                end
                table.sort(stops, function(a, b) return a.d < b.d end)

                local houses, clouds, canes = {}, {}, {}
                for _, h in ipairs(st.Houses) do
                    if math.abs(h.Distance - st.Distance - 120) < 150 then
                        table.insert(houses, h)
                    end
                end
                for _, c in ipairs(st.Clouds) do
                    local d = st.Origin.Z - c.Position.Z
                    if d > st.Distance - 5 and d < st.Distance + 260 then
                        table.insert(clouds, { x = c.Position.X - st.Origin.X, y = c.Position.Y - st.Origin.Y, d = d })
                    end
                end
                for _, c in ipairs(st.Canes) do
                    if c.Distance > st.Distance - 5 and c.Distance < st.Distance + 260 then
                        table.insert(canes, c)
                    end
                end

                -- fly the stops in `plan` one after another and count what that brings in
                local function rate(plan)
                    local x, y, vx, vy, d = st.X, st.Y, st.SpeedX, st.SpeedY, st.Distance
                    local presents, score, at = st.Presents, 0, 1
                    local free = now < 0
                    local ringAt, done = st.NextRing, {}
                    for _ = 1, 48 do
                        local stop = plan[at]
                        while stop and stop.d - (stop.chimney and 26 or 0) < d do
                            at = at + 1
                            stop = plan[at]
                        end
                        local tx, ty = 0, 40
                        if stop then
                            tx, ty = stop.x, stop.y or math.clamp(stop.chimney.TopY + 15, 20, 60)
                        end
                        vx = vx + (math.clamp((tx - x - vx * 0.1) / 4, -1, 1) * 52 - vx) * 0.33
                        vy = vy + (math.clamp((ty - y - vy * 0.1) / 4, -1, 1) * 52 - vy) * 0.33
                        x, y = math.clamp(x + vx * 0.05, -34, 34), math.clamp(y + vy * 0.05, 14, 64)
                        local d2 = d + st.Speed * 0.05
                        local ring = st.Rings[ringAt]
                        if ring and ring.Distance <= d2 then
                            ringAt = ringAt + 1
                            if (ring.X - x) ^ 2 + (ring.Y - y) ^ 2 <= (ring.Radius + 0.2) ^ 2 then
                                score = score + (presents <= 6 and 9 or 4)
                                presents = math.min(presents + 2, 10)
                            end
                        end
                        for _, s in ipairs(stops) do
                            local c = s.chimney
                            if c and not done[c] and presents > 0 and y - 2 - c.TopY > 0.5 then
                                local land = d2 + st.Speed * fall(y - 2 - c.TopY)
                                if math.abs(land - c.Distance) <= c.HalfDepth + 4
                                    and math.abs(c.X - x) <= c.HalfWidth + 2.4 then
                                    done[c] = true
                                    presents = presents - 1
                                    score = score + 10
                                end
                            end
                        end
                        for _, h in ipairs(houses) do
                            if math.abs(x - h.X) < h.HalfWidth + 1 and math.abs(d2 - h.Distance) < h.HalfDepth + 2
                                and y - 2.5 < h.Height then
                                return score - 25
                            end
                        end
                        for _, c in ipairs(canes) do
                            if (x - c.X) ^ 2 + (d2 - c.Distance) ^ 2 < 90 then
                                return score - 25
                            end
                        end
                        for _, c in ipairs(clouds) do
                            if (x - c.x) ^ 2 + (y - c.y) ^ 2 + (d2 - c.d) ^ 2 < 140 then
                                return score - 25
                            end
                        end
                        d = d2
                    end
                    return free and score or score
                end

                local best, bestScore = {}, rate({})
                for i = 1, math.min(#stops, 5) do
                    for j = i + 1, math.min(#stops, i + 4) + 1 do
                        local plan = { stops[i], stops[j], stops[j + 1] }
                        local score = rate(plan)
                        if score > bestScore then
                            best, bestScore = plan, score
                        end
                    end
                end
                for _, side in ipairs({ -22, 22 }) do -- plain dodge
                    for _, h in ipairs({ 24, 54 }) do
                        local plan = { { d = st.Distance + 90, x = side, y = h } }
                        local score = rate(plan) - 1
                        if score > bestScore then
                            best, bestScore = plan, score
                        end
                    end
                end
                G.plan = best
                G.ox, G.oy = Skill.rand(-1, 1) * Skill.lerp(2.5, 0.4), Skill.rand(-1, 1) * Skill.lerp(2.5, 0.4)
            end

            local aim = st.Aim
            local canThrow = st.Presents > 0 or st.Clock < st.FeverUntil
            if aim and aim.IsReady and canThrow and aim.Chimney.Kind ~= "Naughty"
                and aim.Chimney.Sent < aim.Chimney.Needed and st.Clock >= st.NextDropAt then
                if G.aimed ~= aim.Chimney or aim.Chimney.Needed > 1 then
                    G.dropAt = G.dropAt or now + Skill.rand(0, 0.03) + Skill.lerp(0.08, 0)
                    if now >= G.dropAt then
                        G.dropAt = nil
                        G.aimed = aim.Chimney
                        G.act("Drop")
                    end
                end
            else
                G.dropAt = nil
            end

            local stop
            for _, s in ipairs(G.plan or {}) do
                if s.d - (s.chimney and 26 or 0) >= st.Distance then
                    stop = s
                    break
                end
            end
            local tx, ty = 0, 40
            if st.IsFinale and st.Finale then
                tx, ty = st.Finale.X or 0, math.clamp((st.Finale.TopY or 30) + 14, 20, 60)
            elseif stop then
                tx, ty = stop.x, stop.y or math.clamp(stop.chimney.TopY + 15, 20, 60)
            end
            tx, ty = tx + (G.ox or 0), ty + (G.oy or 0)
            return math.clamp((tx - st.X - st.SpeedX * 0.1) / 4, -1, 1),
                -math.clamp((ty - st.Y - st.SpeedY * 0.1) / 4, -1, 1)
        end
    end

    -- Snowball Roll ------------------------------------------------------
    function Brains.snowball(st, now, G)
        local x, z, r = st.BallX, st.BallZ, st.BallRadius
        local speed = 30 + (r - 2.4) * 1.05
        local function growth(p)
            local f = p.Tier == 1 and math.clamp(4 / r, 0.25, 1) or p.Tier == 2 and math.clamp(7.5 / r, 0.35, 1) or 1
            return p.Growth * f
        end
        local goal = G.goal
        if not goal or goal.Picked or now >= (G.nextThink or 0) then
            G.nextThink = now + Skill.lerp(0.45, 0.18)
            local near = {}
            for _, p in ipairs(st.Pickups) do
                if not p.Picked and p.RequiredRadius <= r then
                    local dx, dz = p.LocalX - x, p.LocalZ - z
                    local dist = math.sqrt(dx * dx + dz * dz)
                    local turn = 1 - (dx * st.VelX + dz * st.VelZ) / math.max(dist * math.sqrt(st.VelX ^ 2 + st.VelZ ^ 2), 1)
                    local cost = math.max(dist - r - p.Radius * 0.85, 0) / speed + 0.12 + turn * 0.12
                    if cost < math.max(st.TimeLeft, 0.5) then
                        table.insert(near, { p = p, cost = cost, rate = growth(p) / cost })
                    end
                end
            end
            table.sort(near, function(a, b) return a.rate > b.rate end)
            local best, bestRate
            for i = 1, math.min(#near, 28) do
                local n = near[i]
                local sum = growth(n.p)
                for j = 1, math.min(#near, 70) do -- what else is lying around there
                    local o = near[j]
                    if o ~= n then
                        local d = math.sqrt((o.p.LocalX - n.p.LocalX) ^ 2 + (o.p.LocalZ - n.p.LocalZ) ^ 2)
                        if d < r + 22 then
                            sum = sum + growth(o.p) * (1 - d / (r + 22)) * 0.8
                        end
                    end
                end
                local rate = sum / (n.cost + 0.55) * (n.p == goal and 1.15 or 1)
                if not bestRate or rate > bestRate then
                    best, bestRate = n.p, rate
                end
            end
            goal = best or goal
            G.goal = goal
            G.wobble = Skill.rand(-1, 1) * Skill.lerp(0.3, 0.05)
        end
        if not goal then
            return -x / 60, -z / 60
        end
        local dx, dz = goal.LocalX - x, goal.LocalZ - z
        local dist = math.max(math.sqrt(dx * dx + dz * dz), 0.1)
        dx, dz = dx / dist, dz / dist
        -- slide around things that are still too big
        local blocked = false
        for _, p in ipairs(st.Pickups) do
            if not p.Picked and p.RequiredRadius > r then
                local ox, oz = p.LocalX - x, p.LocalZ - z
                local along = ox * dx + oz * dz
                local gap = r + p.Radius * 0.85 + 2.2
                if along > -gap * 0.3 and along < math.min(gap + 16, dist + gap) then
                    local side = ox * dz - oz * dx
                    if math.abs(side) < gap then
                        blocked = true
                        local push = (1 - math.abs(side) / gap) * 1.7 * (side >= 0 and 1 or -1)
                        dx, dz = dx - dz * push, dz + dx * push
                        local len = math.max(math.sqrt(dx * dx + dz * dz), 0.01)
                        dx, dz = dx / len, dz / len
                    end
                end
            end
        end
        if not blocked and dist > 18 and st.BoostCooldown <= 0 and st.TimeLeft > 1 then
            G.boostAt = G.boostAt or now + Skill.rand(0.05, 0.2) + Skill.lerp(0.9, 0.05)
            if now >= G.boostAt then
                G.boostAt = nil
                st.BoostQueued = true
            end
        end
        local w = G.wobble or 0
        return dx - dz * w, dz + dx * w
    end
end

---------------------------------------------------------------------------
-- arcade driver: walks into the portal, steers through the game's own input path
-- (MoveVector / action handlers), waits for the payout and plays again
---------------------------------------------------------------------------
local Arcade = {} -- name -> bot
do
    local ZERO = Vector3.new(0, 0, 0)

    local function subModule(folder, name)
        local inst = ServerModules and ServerModules:FindFirstChild(folder)
        inst = inst and inst:FindFirstChild(name)
        if not inst then
            return nil
        end
        local ok, res = pcall(require, inst)
        return ok and res or nil
    end

    local function rewardText(rewards)
        local parts, huge = {}, false
        for _, r in pairs(type(rewards) == "table" and rewards or {}) do
            if type(r) == "table" then
                local name = tostring(r.Name or r.DisplayName or r.Type or "?")
                table.insert(parts, name .. (r.Amount and " x" .. tostring(r.Amount) or ""))
                huge = huge or r.IsHuge == true or string.sub(name, 1, 5) == "Huge "
            end
        end
        return #parts > 0 and table.concat(parts, ", ") or "nothing", huge
    end

    -- run state of a stand-alone client: an upvalue of one of its named input handlers
    local function clientState(script, handler)
        local fn, lastScan = nil, -math.huge
        return function()
            if not fn then
                if os.clock() - lastScan < 4 or type(getgc) ~= "function" then
                    return nil
                end
                lastScan = os.clock()
                for _, f in ipairs(getgc()) do
                    if type(f) == "function" and nameOf(f) == handler then
                        local ok, src = pcall(debug.info, f, "s")
                        if ok and string.find(src, script, 1, true) then
                            fn = f
                            break
                        end
                    end
                end
            end
            for _, v in pairs(fn and upvaluesOf(fn) or {}) do
                if type(v) == "table" and rawget(v, "Root") and rawget(v, "Humanoid") then
                    return v
                end
            end
            return nil
        end
    end

    -- run state of a kit minigame: an upvalue of its RefreshResults
    local function kitState(name)
        local mg, lastScan = nil, -math.huge
        return function()
            if not mg then
                if os.clock() - lastScan < 5 or type(getgc) ~= "function" then
                    return nil
                end
                lastScan = os.clock()
                for _, v in ipairs(getgc(true)) do
                    if type(v) == "table" and rawget(v, "Name") == name
                        and type(rawget(v, "Step")) == "function" and type(rawget(v, "RefreshResults")) == "function" then
                        mg = v
                        break
                    end
                end
            end
            for _, v in pairs(mg and upvaluesOf(mg.RefreshResults) or {}) do
                if type(v) == "table" and type(rawget(v, "Phase")) == "string"
                    and (rawget(v, "Minigame") == nil or v.Minigame == mg) then
                    return v, mg
                end
            end
            return nil, mg
        end
    end

    -- item magnet: a wider reach for pickups we pass anyway
    local Assist = {}
    function Assist.vine(st)
        local run = st.Run
        for i, b in pairs(run.Layout.Bananas) do
            if not run.Collected[i] and (b.Position - run.Position).Magnitude <= S.magnetReach then
                run.Collected[i] = true
                run.Bananas = run.Bananas + b.Value
            end
        end
    end
    function Assist.penguin(st)
        local run = st.Run
        local list = run.Track.Diamonds
        for i = run.NextDiamond, #list do
            local d = list[i]
            if d.S > run.S + 4 then
                break
            end
            if not run.Taken[i] and math.abs(d.X - run.X) <= S.magnetReach and math.abs(d.Y - run.Y) <= S.magnetReach then
                run.Taken[i] = true
                run.Diamonds = run.Diamonds + d.Value
                run.DiamondCount = run.DiamondCount + 1
            end
        end
    end

    -- spec: name, attr, ui, portal, state, playing, brain, info [, cashOut, press, frozen]
    local function newBot(spec)
        local B = {
            on = false, status = "idle", info = "-", last = "-",
            runs = 0, paid = 0, huge = 0, name = spec.name, spec = spec,
        }
        Arcade[spec.name] = B
        local retryAt, vec, G = 0, ZERO, {}
        local run = { live = false, handled = true, nextAt = 0, doneAt = 0, startedAt = 0 }
        local held, original

        local function open()
            return plr:GetAttribute(spec.attr) and true or false
        end
        local function wanted()
            return S.running and B.on
        end

        -- the client reads state.Controls:GetMoveVector() every frame: hand it ours
        local function takeControls(st)
            if held == st then
                return
            end
            held, original = st, st.Controls
            local real = original
            st.Controls = setmetatable({
                GetMoveVector = function()
                    return vec
                end,
            }, {
                __index = function(_, key)
                    local v = real and real[key]
                    if type(v) == "function" then
                        return function(_, ...)
                            return v(real, ...)
                        end
                    end
                    return v ~= nil and v or real == nil and function() end or nil
                end,
            })
        end
        local function giveControls()
            if held then
                pcall(function() held.Controls = original end)
                held, original = nil, nil
            end
            vec = ZERO
        end
        B.release = giveControls

        local function frame()
            local other = findPath(plr:FindFirstChild("PlayerGui"), { "Main", "Other" })
            return other and other:FindFirstChild(spec.ui)
        end
        local function resultsButton(name)
            local f = frame()
            return f and findPath(f, { "Results", "Main", "Buttons", name, "Button" })
        end

        local function leaveGame()
            giveControls()
            for _ = 1, 4 do
                if not open() then
                    return
                end
                local f = frame()
                local results = f and f:FindFirstChild("Results")
                if results and results.Visible then
                    clickButton(resultsButton("Leave"))
                else
                    local close = f and f:FindFirstChild("Close")
                    if close and not close:IsA("GuiButton") then
                        close = close:FindFirstChildWhichIsA("GuiButton", true)
                    end
                    clickButton(close)
                end
                local deadline = os.clock() + 2.5
                while open() and os.clock() < deadline do
                    task.wait(0.1)
                end
            end
        end

        local function enter()
            local portal = loadPart(spec.portal)
            if not portal then
                B.status = "portal not loaded - is the area unlocked?"
                return false
            end
            for _ = 1, 2 do
                if not wanted() then
                    return false
                end
                -- step out of range first so the portal re-arms, then walk in
                Move.to(portal.Position + Vector3.new(0, 2, 18))
                task.wait(1.4)
                walkInto(portal, 7, function() return not wanted() or open() end)
                local deadline = os.clock() + 8
                while wanted() and open() and os.clock() < deadline do
                    if spec.state() then
                        return true
                    end
                    task.wait(0.2)
                end
            end
            B.status = "the game didn't let us in (area locked or daily limit?)"
            return false
        end

        local function playAgain()
            if clickButton(resultsButton("PlayAgain")) then
                local deadline = os.clock() + 14
                while wanted() and open() and os.clock() < deadline do
                    local st = spec.state()
                    if st and spec.phase(st) ~= "done" then
                        return true
                    end
                    task.wait(0.15)
                end
            end
            leaveGame()
            return false
        end

        local function onDone(st, now)
            vec = ZERO
            if run.live then
                run.live, run.handled, run.doneAt = false, false, now
                B.runs = B.runs + 1
            end
            if not run.handled then
                B.status = "waiting for payout"
                local result = spec.result(st)
                if result == nil and now - run.doneAt < 9 then
                    return
                end
                run.handled = true
                local paid = type(result) == "table" and result.Status == "Finished"
                local why = tostring(type(result) == "table" and result.Status or "no answer")
                Hooks.round(spec.name, paid and result.Rewards or {}, {
                    paid = paid, why = why, detail = B.info, seconds = run.doneAt - run.startedAt,
                })
                if paid then
                    local text, huge = rewardText(result.Rewards)
                    B.paid = B.paid + 1
                    B.last = text
                    if huge then
                        B.huge = B.huge + 1
                        local _, name = Hooks.flat(result.Rewards)
                        Alerts.huge("Huge from " .. spec.name .. ": " .. tostring(name), name)
                    end
                else
                    B.last = "no payout: " .. why
                end
                run.nextAt = now + 0.8 + Skill.pause()
                return
            end
            B.status = "short break"
            if now >= run.nextAt then
                B.status = "restarting"
                if not playAgain() then
                    retryAt = os.clock() + 4
                end
            end
        end

        function B.want()
            return B.on and os.clock() >= retryAt
        end
        function B.locked()
            return open() and (run.live or not run.handled)
        end
        function B.leave()
            leaveGame()
            run.live, run.handled = false, true
            B.status = "idle"
        end

        function B.step()
            local st, mg = nil, nil
            if open() then
                st, mg = spec.state()
            end
            if not st then
                giveControls()
                run.live = false
                B.status = "entering"
                if not enter() then
                    retryAt = os.clock() + 30
                end
                return
            end
            local now, phase = os.clock(), spec.phase(st)
            if phase == "play" then
                if not run.live then
                    run.live, run.handled, run.startedAt = true, true, now
                    G = {
                        act = function(name)
                            if spec.press then
                                spec.press(st)
                            else
                                mg.OnAction(st, name)
                            end
                        end,
                    }
                end
                takeControls(st)
                B.status = "playing"
                B.info = spec.info(st)
                if spec.cashOut and mg and mg.EndRun and spec.cashOut(st, now - run.startedAt) then
                    B.status = "cashing out"
                    pcall(mg.EndRun, st)
                    task.wait(0.3)
                    return
                end
                if spec.assist and S.magnet then
                    spec.assist(st)
                end
                local x, z = spec.brain(st, now, G)
                x, z = x ~= x and 0 or x, z ~= z and 0 or z
                if spec.worldMove then -- the client turns the stick by the camera, undo that
                    local cam = Workspace.CurrentCamera.CFrame
                    local look, right = cam.LookVector, cam.RightVector
                    look = Vector3.new(look.X, 0, look.Z).Unit
                    right = Vector3.new(right.X, 0, right.Z).Unit
                    x, z = x * right.X + z * right.Z, -(x * look.X + z * look.Z)
                end
                local v = Vector3.new(x, 0, z)
                vec = v.Magnitude > 1 and spec.round and v.Unit or v
            elseif phase == "done" then
                onDone(st, now)
                task.wait(0.05)
            else
                vec = ZERO
                B.status = "countdown"
            end
            RunService.Heartbeat:Wait()
        end
        return B
    end

    local function byPhase(live)
        return function(st)
            return st.Phase == live and "play" or st.Phase == "Finished" and "done" or "wait"
        end
    end
    local function ownResult(st)
        if not st.ShowingResults and st.FinalResult == nil then
            return nil
        end
        return st.FinalResult
    end
    local function kitResult(st)
        return st.ServerRound and st.ServerRound.Result
    end
    local function oddsText(chance)
        return type(chance) == "number" and chance > 0 and "1 in " .. math.max(math.round(1 / chance), 1) or "-"
    end
    local function portal(x, y, z, ...)
        local path = { "Areas", ... }
        table.insert(path, "Arch")
        table.insert(path, "Portal")
        path.at = Vector3.new(x, y, z)
        return path
    end

    local slide, vine, chase = subModule("PenguinSlide", "SlideSim"), subModule("VineRush", "VineSim"), subModule("PrisonChase", "ChaseSim")
    local lavaSim, lavaCfg = serverModule("LavaClimbCourse"), serverModule("LavaClimbConfig")

    if slide then
        newBot({
            name = "Penguin Slide", attr = "PenguinSlideOpen", ui = "PenguinSlide",
            portal = portal(-174, 9, 664, "Area4", "PenguinSlidePortal"),
            state = clientState("PenguinSlideClient", "onJumpAction"),
            assist = Assist.penguin,
            phase = byPhase("Riding"), result = ownResult, brain = Brains.penguin(slide),
            press = function(st) st.JumpQueued = true end,
            info = function(st)
                return string.format("Diamonds %d/%d | %d%% of the slide", st.Run.Diamonds, st.Run.Track.DiamondTotal,
                    st.Run.S / st.Run.Track.FinishS * 100)
            end,
        })
    end
    if vine then
        newBot({
            name = "Vine Rush", attr = "VineRushOpen", ui = "VineRush", worldMove = true, round = true,
            portal = portal(-2279, 18, -151, "Area16", "VinePortal"),
            state = clientState("VineRushClient", "onGrabAction"),
            phase = function(st)
                if st.Run.Mode == "Finished" then
                    return "done"
                end
                return not st.Locked and not st.Splash and "play" or "wait"
            end,
            assist = Assist.vine,
            result = ownResult, brain = Brains.vine(vine),
            info = function(st)
                return string.format("%.1fs | Bananas %d | Falls %d", st.Run.Time, st.Run.Bananas, st.Run.Falls)
            end,
        })
    end
    if chase then
        newBot({
            name = "Cop Chase", attr = "PrisonChaseOpen", ui = "PrisonChase",
            portal = portal(-2209, 18, 133, "Area17", "CopChasePortal"),
            state = clientState("CopChaseClient", "onNetAction"),
            phase = byPhase("Driving"), result = ownResult, brain = Brains.cop(chase),
            info = function(st)
                return string.format("Points %d | Caught %d | %ds left", st.Run.Points, st.Run.Caught, chase.getTimeLeft(st.Run))
            end,
        })
    end
    if lavaSim and lavaCfg then
        local function best(st) -- Huge odds at their cap?
            local odds = st.ServerRound.HugeOdds
            local ok, chance = pcall(lavaCfg.getHugeChance, st.Course.Embers, odds)
            return ok and st.Course.MaxHeight >= 505 and chance >= math.min(odds.Multiplier / odds.BestOneIn, 1) - 1e-9
        end
        S.lavaDone = best
        newBot({
            name = "Lava Climb", attr = "LavaClimbOpen", ui = "LavaClimb",
            portal = portal(-560, 18, 651, "Area6", "LavaClimbPortal"),
            state = kitState("LavaClimb"),
            phase = byPhase("Playing"), result = kitResult, brain = Brains.lava(lavaSim),
            info = function(st)
                local ok, chance = pcall(lavaCfg.getHugeChance, st.Course.Embers, st.ServerRound.HugeOdds)
                return string.format("Height %d | Embers %d | Huge %s", st.Course.MaxHeight, st.Course.Embers, oddsText(ok and chance))
            end,
            -- three stars and the best Huge odds reached: more climbing pays nothing extra
            cashOut = function(st, seconds)
                return seconds > 900 or not S.lavaFly and best(st)
            end,
        })
    end
    newBot({
        name = "Santa's Delivery", attr = "SantasDeliveryOpen", ui = "SantasDelivery",
        portal = portal(5621, 8, 786, "ChristmasEvent", "ElfVillage", "SantasDeliveryPortal"),
        state = kitState("SantasDelivery"),
        phase = byPhase("Playing"), result = kitResult, brain = Brains.santa,
        info = function(st)
            return string.format("Delivered %d/%d | Presents %d | Score %d", st.Delivered, st.TotalChimneys, st.Presents, st.Score)
        end,
    })
    newBot({
        name = "Snowball Roll", attr = "SnowballRollOpen", ui = "SnowballRoll", round = true,
        portal = portal(6050, 9, -2, "ChristmasEvent", "SnowVillage", "SnowballRollPortal"),
        state = clientState("SnowballRollClient", "onBoostAction"),
        phase = byPhase("Playing"), result = ownResult, brain = Brains.snowball,
        info = function(st)
            return string.format("Size %.1fm | Items %d | %ds left", st.BallRadius, st.ItemsRolled, st.TimeLeft)
        end,
    })
end

---------------------------------------------------------------------------
-- huges: name, icon id, where it comes from (thepetmultiverse.com, 2026-12-29).
-- values and exist counts are fetched live when the script starts
---------------------------------------------------------------------------
local Huges = {}
do
    local LIST = {
    { "Evolved Huge Bee", "77990425095606", "Made in the Evolve Machine" },
    { "Evolved Huge Candycorn Cat", "91352759247276", "Made in the Evolve Machine" },
    { "Evolved Huge Dog", "86878468044718", "Made in the Evolve Machine" },
    { "Evolved Huge Dragon", "75689993785405", "Made in the Evolve Machine" },
    { "Evolved Huge Ladybug", "98112794567356", "Made in the Evolve Machine" },
    { "Evolved Huge Monkey", "103141867568373", "Made in the Evolve Machine" },
    { "Evolved Huge Owl", "82965912347905", "Made in the Evolve Machine" },
    { "Evolved Huge Upside Cat", "128159440220911", "Made in the Evolve Machine" },
    { "Huge Archaeologist Cat", "131802522395667", "Mine Site - up to 1 in 500 per Buried Chest" },
    { "Huge Archaeologist Squirrel", "102061804497357", "Was found in Mine Site chests" },
    { "Huge Aurora Owl", "95327672637808", "Aurora Egg - 1 in 100" },
    { "Huge Balloon Hydra", "100182622439769", "Balloon Egg - 1 in 100K" },
    { "Huge Banana", "134022409514174", "From Admin Abuse" },
    { "Huge Bat", "110883804104771", "Minecart - up to 1 in 1K per Rainbow bag" },
    { "Huge Bee", "108208963882942", "From Admin Abuse" },
    { "Huge Blooming Phoenix", "106825524888134", "Earned at Total Mastery Level 999" },
    { "Huge Bob Tower", "75406576937725", "Bob Egg - 1 in 100K" },
    { "Huge Bunny", "108426656878316", "Starter Egg - 1 in 2M" },
    { "Huge Candycane Axolotl", "70827385962776", "Was on the Christmas Wheel in Christmas Part 2" },
    { "Huge Candycorn Cat", "120682620833386", "Candycorn Egg - 1 in 44.4K" },
    { "Huge Candycorn Dog", "90276904975499", "Found in the Season Pass" },
    { "Huge Candycorn Hydra", "99041613479058", "Obtained from the Spooky Wheel" },
    { "Huge Carnival Master", "115887386808335", "Carnival - up to 1 in 500 per game" },
    { "Huge Cat", "105806798294236", "Event or reward" },
    { "Huge Chest Cat", "106721253229915", "Obtained from the Group Rewards Chest" },
    { "Huge Chill Axolotl", "125224052418428", "Beachball Egg - 1 in 2M" },
    { "Huge Chill Dog", "138414813776243", "Pineapple Egg - 1 in 25" },
    { "Huge Christmas Tree Cat", "87390949916090", "Supersized Egg - 1 in 25" },
    { "Huge Clan Bat", "136110873887818", "Clan Egg - 1 in 100" },
    { "Huge Clan Cat", "117900593571693", "Clan Egg - 1 in 25" },
    { "Huge Clown Axolotl", "72367049328810", "Found in the Spooky Endless Pack" },
    { "Huge Clown Fairy", "85548507284296", "Found in the Pet Daycare" },
    { "Huge Dog", "120893034482107", "Hatched from the Starter Egg" },
    { "Huge Dragon", "104872500299927", "Was obtained from the Spinny Wheel" },
    { "Huge Dynamite Bunny", "75510199717722", "Hatched from breakables with the Loot Hunter enchant" },
    { "Huge Elf", "127704984928950", "Sneaky Elf - 1 in 50 per elf found" },
    { "Huge Fairy", "124162346487906", "Mystical Egg - 1 in 2M" },
    { "Huge Farmer Fox", "102887290045664", "Corn Maze - 1 in 200 per escape, more when fast" },
    { "Huge Festive Bunny", "72525183618587", "Gift Rain" },
    { "Huge Festive Owl", "82717446257102", "Snowball Roll - up to 1 in 250 per round" },
    { "Huge Festive Seal", "82648440717833", "Was in the Frozen Egg" },
    { "Huge Frost Spirit", "78245246590768", "Was in the Frozen Egg" },
    { "Huge Frozen Hamster", "77803399675089", "Found in Snowman Builder rebirth presents" },
    { "Huge Ghost Butterfly", "104504527653198", "Ghost Egg - 1 in 74.1K" },
    { "Huge Ghost Wizard", "108938603607408", "Pumpkin Chest - 1 in 5K per chest" },
    { "Huge Ghostface Dragon", "81178820064760", "Horror Egg - 1 in 100" },
    { "Huge Gingerbread Dog", "120335077653222", "Christmas Wheel - grand prize" },
    { "Huge Gingerbread Kitsune", "128398315233115", "Found in the Season Pass" },
    { "Huge Gingerbread Otter", "121664504937867", "Christmas Pack - reward" },
    { "Huge Gingerbread Phoenix", "100503913619647", "Was in the Gingerbread Egg" },
    { "Huge Grinch Cat", "73299579693731", "Aurora Egg - 1 in 25" },
    { "Huge Gummy Bear", "130552683292802", "Pet Crush - up to 1 in 250 per game" },
    { "Huge Hamster", "105036748210080", "Was obtained from Free Gifts" },
    { "Huge Happy Peppermint", "105026684123332", "Was on the Christmas Wheel in Christmas Part 1" },
    { "Huge Hedgehog", "112262991224182", "Was hatched from breakables with the Loot Hunter enchant" },
    { "Huge Hot Dog", "76002477362612", "Carnival Egg - 1 in 2M" },
    { "Huge Jelly Cat", "82329966548496", "Jelly Egg - 1 in 25" },
    { "Huge Jelly Penguin", "106498434061970", "Jelly Egg - 1 in 100" },
    { "Huge Keyboard Cat", "132050194700294", "Vortex Egg - 1 in 25" },
    { "Huge Kitsune", "134180061250831", "Sakura Egg - 1 in 2M" },
    { "Huge Kraken", "106410187269438", "Fishing - 1 in 40K per catch, more with luck" },
    { "Huge Ladybug", "95347987768370", "Ladybug Egg - 1 in 100" },
    { "Huge Lit Fairy", "71491478322818", "Christmas Chest - 1 in 20K per chest" },
    { "Huge Lollipop Dog", "71777601104502", "Vortex Egg - 1 in 3" },
    { "Huge Lucky Cat", "102070859090954", "Lucky Friday - 1 in 5M per hatch" },
    { "Huge Magma Beast", "79816408727126", "Vortex Egg - 1 in 100" },
    { "Huge Magma Dragon", "91924974681920", "Lava Climb - up to 1 in 50 per climb, more with Embers" },
    { "Huge Marzipan Dog", "76345476063388", "Was in the Christmas Tree Egg" },
    { "Huge Monkey", "90758600131121", "Event or reward" },
    { "Huge New Year Bee", "121531586381694", "Found in the New Year Endless Pack" },
    { "Huge New Year Cat", "130167980560171", "New Year Egg - 1 in 1M" },
    { "Huge New Year Phoenix", "81790040550887", "New Year Egg - 1 in 5M" },
    { "Huge New Year Scorpion", "112386068345193", "Earned by finishing a New Year's Resolution" },
    { "Huge North Pole Dragon", "81529759359377", "Won in the Biggest Snowman Clan War" },
    { "Huge Nutcracker Cat", "115486315081592", "Was in the Christmas Tree Egg" },
    { "Huge Nyan Cat", "82790263224086", "Meme Egg - 1 in 25" },
    { "Huge Otter", "78551453402723", "Found in the New Year Endless Pack" },
    { "Huge Owl", "97134430137764", "Was obtained from the Key Chest" },
    { "Huge Panda", "81435973240527", "Found in Free Gifts" },
    { "Huge Parrot", "132973730933210", "From Admin Abuse" },
    { "Huge Penguin", "131928935615350", "Penguin Slide - up to 1 in 250 per slide" },
    { "Huge Peppermint Dragon", "76318209223565", "Was in the Christmas Chest in Christmas Parts 1 and 2" },
    { "Huge Polar Bear", "108288415688326", "Express Run - per run" },
    { "Huge Popcat", "85064577961745", "Meme Egg - 1 in 100" },
    { "Huge Poseidon", "79103035582556", "Found in the Fishy Endless Pack" },
    { "Huge Potted Hamster", "135244693942913", "Farm Egg - 1 in 2M" },
    { "Huge Present Mimic", "100523535624419", "Supersized Egg - 1 in 100" },
    { "Huge Pumpkin Ghost", "99095053511976", "Ghost Crate - 1 in 200" },
    { "Huge Quest Cat", "100831296323314", "Was in the Index Shop" },
    { "Huge Quest Dog", "107980876006599", "Event or reward" },
    { "Huge Reaper Bat", "126302421813378", "Horror Egg - 1 in 25" },
    { "Huge Robber Cat", "100034981214930", "Prison Egg - 1 in 1M" },
    { "Huge Robber Hydra", "90333289349716", "Cop Chase - 1 in 300 per chase" },
    { "Huge Royal Butterfly", "92449997226968", "Royal Egg - 1 in 400" },
    { "Huge Rudolf", "128923133152480", "Santa's Delivery - per delivery" },
    { "Huge Sandcastle Dragon", "115317306801449", "Desert Egg - 1 in 2M" },
    { "Huge Santa Paws", "129051320940951", "Sleigh Egg - 1 in 200" },
    { "Huge Scorpion", "88106432288319", "Vortex Egg - 1 in 2" },
    { "Huge Shadow Warden", "105997242466930", "Won in the Prison Clan War" },
    { "Huge Shark", "107091545321934", "Vortex Egg - 1 in 7" },
    { "Huge Skeleton Bunny", "72500752053901", "Found in the Mine Site Endless Pack" },
    { "Huge Sleigh Dog", "108205084289484", "Was in the Evergreen Endless Pack" },
    { "Huge Snowman", "115945155803339", "Was in the Festive Endless Pack" },
    { "Huge Sphinx", "94437189860812", "Tomb Escape - up to 1 in 50 per run, more with Rubies" },
    { "Huge Star Bunny", "93146922270536", "Star Egg - 1 in 500" },
    { "Huge Tiger", "124578622429546", "Tiki Egg - 1 in 2M" },
    { "Huge Tiki Overlord", "130647398682922", "Vine Rush - 1 in 3K per run, more with bananas" },
    { "Huge Upside Cat", "80769036358716", "Upside Egg - 1 in 200K" },
    { "Huge Vampire Cat", "82638584869879", "Reaper Egg - 1 in 148K" },
    { "Huge Watermelon Kitsune", "82671425212401", "Pineapple Egg - 1 in 100" },
    { "Huge Wizard Bear", "103663388090276", "Key Chest - 1 in 40K per chest" },
    { "Huge Wonka Cat", "93299895222399", "Found in the Candy Endless Pack" },
    { "Supersized Evergreen Kitsune", "135615013627080", "Supersized Egg - 1 in 1K" },
    }
    local SITE = "https://thepetmultiverse.com/api/"
    local byName, values, exists = {}, {}, {}
    for _, row in ipairs(LIST) do
        byName[row[1]] = row
    end

    local function short(n)
        for _, u in ipairs({ { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } }) do
            if n >= u[1] then
                return (string.gsub(string.format("%.1f", n / u[1]), "%.0$", "")) .. u[2]
            end
        end
        return tostring(math.floor(n))
    end

    local function fetch(name)
        local ok, res = pcall(function()
            return HttpService:JSONDecode(game:HttpGet(SITE .. name))
        end)
        return ok and type(res) == "table" and res or nil
    end

    function Huges.load()
        local v, s = fetch("values"), fetch("stats")
        for name, entry in pairs(v and v.pets or {}) do
            values[name] = type(entry) == "table" and entry.Normal or nil
        end
        exists = s and s.exists or {}
        return v ~= nil
    end

    function Huges.describe(name)
        local row = byName[name]
        if not row then
            return { text = "-" }
        end
        local lines = { "Odds: " .. row[3] }
        local v, count = values[name], exists[name]
        local extra = {}
        if v and (tonumber(v.value) or 0) > 0 then
            table.insert(extra, "Value: " .. short(v.value))
            if v.demand then
                table.insert(extra, "Demand: " .. tostring(v.demand))
            end
        end
        if count then
            table.insert(extra, "Exist: " .. tostring(count))
        end
        if #extra > 0 then
            table.insert(lines, table.concat(extra, " | "))
        end
        return { text = table.concat(lines, "\n"), image = "rbxassetid://" .. row[2] }
    end

    function Huges.sorted()
        local out = table.clone(LIST)
        table.sort(out, function(a, b)
            local va = values[a[1]] and tonumber(values[a[1]].value) or 0
            local vb = values[b[1]] and tonumber(values[b[1]].value) or 0
            if va ~= vb then
                return va > vb
            end
            return a[1] < b[1]
        end)
        return out
    end
end


---------------------------------------------------------------------------
-- scheduler: exactly one job drives the character at a time.
-- short jobs run as soon as they have something to do, endless ones take turns.
---------------------------------------------------------------------------
local Hatch -- filled in by the exploits block
---------------------------------------------------------------------------
-- pet crush: the board comes from a seed the server sends, so every falling pet is known in advance.
-- plan the whole level on a copy of the board, then make the swaps in the game's own window
---------------------------------------------------------------------------
do
    local function cloneBoard(b)
        local grid = {}
        for r = 1, b.Rows do
            local from, row = b.Grid[r], {}
            for c = 1, b.Columns do
                local p = from[c]
                if p then
                    row[c] = { Id = p.Id, Kind = p.Kind, Special = p.Special }
                end
            end
            grid[r] = row
        end
        return setmetatable({
            Rows = b.Rows, Columns = b.Columns, KindCount = b.KindCount, NextId = b.NextId, Random = b.Random:Clone(), Grid = grid,
        }, getmetatable(b))
    end

    -- score of a move and what it cleared
    local function apply(steps, left)
        local score = 0
        for _, s in ipairs(steps) do
            if s.Type == "Clear" then
                score = score + s.Score
                for _, p in ipairs(s.Cleared) do
                    if left[p.Kind] and left[p.Kind] > 0 then
                        left[p.Kind] = left[p.Kind] - 1
                    end
                end
            end
        end
        return score
    end
    local function finished(left)
        for _, n in pairs(left) do
            if n > 0 then
                return false
            end
        end
        return true
    end
    local WORTH = { LineH = 260, LineV = 260, Bomb = 380, Rainbow = 800 }
    local function rate(node, starAt)
        local value = math.min(node.score, starAt * 1.15)
        for _, n in pairs(node.left) do
            value = value - n * 170
        end
        for r = 1, node.board.Rows do
            for c = 1, node.board.Columns do
                local p = node.board.Grid[r][c]
                if p and p.Special then
                    value = value + (WORTH[p.Special] or 0)
                end
            end
        end
        return value
    end

    -- left = { [kind] = count }. returns moves, final score, stars
    function Brains.crushPlan(board, left, score, moves, stars, bonusMax, width, breathe, least)
        local beam = { { board = board, left = left, score = score, path = nil } }
        local best
        for turn = 1, moves do
            local nextBeam = {}
            for _, node in ipairs(beam) do
                local b = node.board
                for r = 1, b.Rows do
                    for c = 1, b.Columns do
                        for d = 1, 2 do
                            local r2, c2 = d == 1 and r or r + 1, d == 1 and c + 1 or c
                            if r2 <= b.Rows and c2 <= b.Columns and b:IsMoveValid(r, c, r2, c2) then
                                local copy, leftNow = cloneBoard(b), table.clone(node.left)
                                local res = copy:TrySwap(r, c, r2, c2)
                                if res.Valid then
                                    local new = {
                                        board = copy, left = leftNow, score = node.score + apply(res.Steps, leftNow),
                                        path = { r, c, r2, c2, prev = node.path },
                                    }
                                    if finished(leftNow) and turn < (least or 1) then
                                        new = nil -- winning in two swaps looks like a bot
                                    elseif finished(leftNow) then
                                        -- the level ends here, moves that are left turn into the Pet Party bonus
                                        local bonus = math.min(moves - turn, bonusMax)
                                        if bonus > 0 then
                                            new.score = new.score + apply(copy:BonusShot(bonus), {})
                                        end
                                        if not best or new.score > best.score then
                                            best = new
                                        end
                                    else
                                        new.value = rate(new, stars[3])
                                        table.insert(nextBeam, new)
                                    end
                                end
                                breathe()
                            end
                        end
                    end
                end
            end
            if best and best.score >= stars[3] * 1.05 or #nextBeam == 0 then
                break
            end
            table.sort(nextBeam, function(x, y) return x.value > y.value end)
            beam = table.move(nextBeam, 1, math.min(#nextBeam, width), 1, {})
        end
        if not best then
            return nil
        end
        local out, step = {}, best.path
        while step do
            table.insert(out, 1, { step[1], step[2], step[3], step[4] })
            step = step.prev
        end
        return out, best.score, best.score >= stars[3] and 3 or best.score >= stars[2] and 2 or best.score >= stars[1] and 1 or 0
    end
end
do
    local crushCfg = serverModule("PetCrushConfig")
    local B = {
        on = false, status = "idle", info = "-", last = "-", runs = 0, paid = 0, huge = 0, name = "Pet Crush",
        spec = { name = "Pet Crush", portal = { "Areas", "Area15", "PetCrush", "MainPart", at = Vector3.new(-2022, 16, -40) } },
    }
    Arcade["Pet Crush"] = B
    local retryAt, handled, startedAt, plan, planned = 0, nil, 0, nil, nil

    -- the client's own swap function, its upvalues hold the running level and the window
    local swap, lastScan = nil, -math.huge
    local function client()
        if not swap and os.clock() - lastScan > 4 and type(getgc) == "function" then
            lastScan = os.clock()
            for _, f in ipairs(getgc()) do
                if type(f) == "function" and nameOf(f) == "trySwap" then
                    local ok, src = pcall(debug.info, f, "s")
                    if ok and string.find(src, "PetCrushClient", 1, true) then
                        swap = f
                        break
                    end
                end
            end
        end
        local level, ui
        for _, v in pairs(swap and upvaluesOf(swap) or {}) do
            if type(v) == "table" then
                if rawget(v, "GameId") and rawget(v, "Moves") and rawget(v, "Board") then
                    level = v
                elseif rawget(v, "ResultsCard") and rawget(v, "Gui") then
                    ui = v
                end
            end
        end
        return level, ui
    end
    local function wanted()
        return S.running and B.on
    end
    local function press(holder)
        return holder and clickButton(holder:IsA("GuiButton") and holder or holder:FindFirstChildWhichIsA("GuiButton", true))
    end
    local function isOpen(ui)
        return ui ~= nil and ui.Gui.Enabled == true
    end

    function B.want()
        return B.on and os.clock() >= retryAt
    end
    function B.locked()
        local level, ui = client()
        return isOpen(ui) and level ~= nil and level ~= handled
    end
    function B.release() end
    function B.leave()
        local _, ui = client()
        if isOpen(ui) then
            press(ui.Window:FindFirstChild("Close"))
            task.wait(0.4)
        end
        Move.release()
        plan, planned, B.status = nil, nil, "idle"
    end

    local function enter()
        B.status = "walking to Pet Crush"
        local pad = loadPart(B.spec.portal)
        if not pad then
            B.status = "Pet Crush not loaded - is the Candy area unlocked?"
            return false
        end
        for _ = 1, 3 do
            if not wanted() then
                return false
            end
            Move.to(pad.Position + Vector3.new(0, 4, 20)) -- the pad only works again after you were away from it
            task.wait(0.9)
            Move.to(pad.Position + Vector3.new(0, 3.5, 0))
            local deadline = os.clock() + 4
            while wanted() and os.clock() < deadline do
                local level, ui = client()
                if isOpen(ui) then
                    if level and level ~= handled then
                        return true
                    end
                    deadline = math.max(deadline, os.clock() + 1)
                    B.openFor = (B.openFor or 0) + 1
                    if B.openFor > 60 then
                        break
                    end
                end
                task.wait(0.2)
            end
            B.openFor = 0
        end
        B.status = "the window didn't open"
        return false
    end

    local function makePlan(level)
        B.status = "planning"
        local left = {}
        for _, g in ipairs(level.Goals) do
            left[g.Kind] = math.max(g.Left, 0)
        end
        local slice = os.clock()
        local function breathe()
            if os.clock() - slice > 0.006 then -- no lag while it thinks
                task.wait()
                slice = os.clock()
            end
        end
        local least = math.floor(level.Level.Moves * Skill.rand(Skill.lerp(0.4, 0.25), Skill.lerp(0.55, 0.4))) - #level.Moves
        local moves, score, stars
        repeat -- too long can be impossible: then a shorter one
            moves, score, stars = Brains.crushPlan(level.Board, table.clone(left), level.Score, level.MovesLeft, level.Level.Stars,
                crushCfg.BonusMaxShots, 8, breathe, least)
            least = least // 2
        until moves and stars == 3 or least < 1
        if not moves then
            moves, score, stars = Brains.crushPlan(level.Board, left, level.Score, level.MovesLeft, level.Level.Stars,
                crushCfg.BonusMaxShots, 16, breathe)
        end
        plan, planned = moves, #level.Moves
        B.planText = moves and string.format("%d swaps for %d stars, about %s points", #moves, stars, Hooks.short(score)) or "no way to win this board"
    end

    local function payout(level)
        B.status = "waiting for payout"
        local deadline = os.clock() + 14
        while level.Won and not level.FinalResult and os.clock() < deadline do
            task.wait(0.1)
        end
        handled, plan, planned = level, nil, nil
        B.runs = B.runs + 1
        local res = level.FinalResult
        local paid = type(res) == "table" and res.Status == "Finished" and res.Won == true
        local why = type(res) == "table" and tostring(res.Status) or level.Won and "no answer" or "out of moves"
        local text = string.format("Level %s | %s stars | Score %s", tostring(level.LevelNumber), tostring(paid and res.Stars or 0),
            tostring(paid and res.Score or level.Score))
        B.result = res
        Hooks.round("Pet Crush", paid and res.Rewards or {}, { paid = paid, why = why, detail = text, seconds = os.clock() - startedAt })
        if paid then
            B.paid = B.paid + 1
            local got, huge = Hooks.flat(res.Rewards)
            B.last = text .. " | " .. string.gsub(string.gsub((Hooks.lines(got, 6)), "%*", ""), "\n", ", ")
            if huge then
                B.huge = B.huge + 1
                Alerts.huge("Huge from Pet Crush: " .. huge, huge)
            end
        else
            B.last = "no payout: " .. why
        end
    end

    function B.step()
        local level, ui = client()
        if not isOpen(ui) then
            plan = nil
            if not enter() then
                retryAt = os.clock() + 10
            end
            return
        end
        if not level then
            B.status = "loading"
            B.waitFrom = B.waitFrom or os.clock()
            if os.clock() - B.waitFrom > 10 then
                B.waitFrom = nil
                B.leave()
                retryAt = os.clock() + 20
            end
            task.wait(0.2)
            return
        end
        B.waitFrom = nil
        if level == handled then
            B.status = "next level"
            task.wait(Skill.pause())
            if wanted() then
                press(ui.PrimaryButton)
                local deadline = os.clock() + 8
                while wanted() and client() == handled and os.clock() < deadline do
                    task.wait(0.1)
                end
                if client() == handled then
                    B.leave()
                end
            end
            return
        end
        if level.Ended then
            payout(level)
            return
        end
        if level.Busy then
            task.wait(0.05)
            return
        end
        if #level.Moves == 0 and planned ~= 0 then
            startedAt, plan = os.clock(), nil
        end
        if not plan or planned ~= #level.Moves then -- also when you made a swap yourself
            makePlan(level)
            if not plan then
                local m = level.Board:FindMove()
                plan = m and { { m.Row1, m.Column1, m.Row2, m.Column2 } } or nil
            end
        end
        local m = plan and table.remove(plan, 1)
        if not m then
            plan = nil
            task.wait(0.3)
            return
        end
        B.status = "playing"
        B.info = string.format("Level %s | Swap %d | Score %d | %s", tostring(level.LevelNumber), #level.Moves + 1, level.Score, tostring(B.planText))
        task.wait(Skill.rand(Skill.lerp(1.2, 0.35), Skill.lerp(2.8, 0.9)))
        if not wanted() or level.Busy or level.Ended or planned ~= #level.Moves then
            return
        end
        planned = planned + 1
        swap(level, m[1], m[2], m[3], m[4])
        if #level.Moves < planned then -- refused: think again
            plan = nil
        end
        if plan and #plan == 0 and not level.Ended then
            local deadline = os.clock() + 12 -- the last swap: the bonus plays out by itself
            while level.Busy and not level.Ended and os.clock() < deadline do
                task.wait(0.1)
            end
        end
    end
end
local Sched = { slice = 180, name = "idle", stopped = false }
do
    local function always() return true end
    local quick = {
        { name = "Free chests", want = Chest.wantFree, step = Chest.stepFree },
        {
            name = "Key chests",
            want = function() return Chest.available and C.openKeys and os.clock() >= C.nextKeys end,
            step = Chest.stepKeys,
        },
        {
            name = "Spin wheel",
            want = function() return spinRemote ~= nil and C.autoSpin and os.clock() >= C.nextSpin end,
            step = Chest.stepSpin,
        },
        { name = "Corn Maze", want = Corn.want, step = Corn.step, leave = Corn.leave },
    }
    local endless = {
        { name = "Rank quests", want = Rank.want, step = Rank.step },
        { name = "Auto Hatch", want = function() return Hatch ~= nil and Hatch.want() end, step = function() Hatch.step() end, leave = function() Hatch.leave() end },
        { name = "Minecart", want = Cart.want, step = Cart.step, leave = Cart.leave },
        { name = "Carnival", want = Carnival.want, step = Carnival.step, leave = Carnival.leave, locked = Carnival.locked },
        { name = "Tomb Escape", want = Tomb.want, step = Tomb.step, leave = Tomb.leave, locked = Tomb.locked },
        { name = "Express Run", want = Express.want, step = Express.step, leave = Express.leave, locked = Express.locked },
        {
            name = "Mining",
            want = function() return Mine.hasWork() and os.clock() >= S.retryAt end,
            step = Mine.step,
            leave = Mine.leave,
        },
        {
            name = "Fishing",
            want = function() return Fish.available and F.autoFish end,
            step = Fish.step,
            leave = Fish.leave,
        },
    }

    for name, bot in pairs(Arcade) do
        table.insert(endless, { name = name, want = bot.want, step = bot.step, leave = bot.leave, locked = bot.locked })
    end

    local cur, curSince, turn = nil, 0, 0

    local function choose()
        if cur and cur.locked and cur.want() and cur.locked() then
            return cur
        end
        for _, job in ipairs(quick) do
            if job.want() then
                return job
            end
        end
        local others = false
        for _, job in ipairs(endless) do
            others = others or (job ~= cur and job.want())
        end
        if cur and table.find(endless, cur) and cur.want() and (not others or os.clock() - curSince < Sched.slice) then
            return cur
        end
        for i = 1, #endless do
            local n = (turn + i - 1) % #endless + 1
            if endless[n].want() then
                turn = n
                return endless[n]
            end
        end
        return nil
    end

    local function leaveCurrent()
        if cur and cur.leave then
            local ok, err = pcall(cur.leave)
            if not ok then
                notice(cur.name .. " leave: " .. tostring(err))
            end
        end
        Move.release()
    end

    function Sched.loop()
        while S.running do
            local ok, job = pcall(choose)
            job = ok and job or nil
            if job ~= cur then
                leaveCurrent()
                cur, curSince = job, os.clock()
                pcall(Mine.ensureOut)
                Sched.name = job and job.name or "idle"
            end
            if job then
                local keep = job.want or always
                local okStep, err = pcall(job.step, function() return S.running and keep() end)
                if not okStep then
                    notice(job.name .. ": " .. tostring(err))
                    task.wait(1)
                end
            end
            task.wait(job and 0.03 or 0.15)
        end
        leaveCurrent()
        cur = nil
        Sched.stopped = true
    end
end

---------------------------------------------------------------------------
-- misc: hatching, pickups, free claims, movement, quality of life
---------------------------------------------------------------------------
local X = { -- switches of the Misc tab
    noAnim = false, showHuge = true, fastHatch = false, orbs = false, bags = false,
    gifts = false, daily = false, playEgg = false, pass = false, advent = false,
    speedOn = false, speed = 40, jumpOn = false, jump = 90, infJump = false, noclip = false, fly = false, flySpeed = 80,
    antiAfk = true, rejoin = false, popups = false, lowGfx = false, no3d = false,
    claimed = 0, lastClaim = "-", skipped = 0,
}
env.DigSiteAutoDebug.X = X
local Misc = {}
do
    local undo = {} -- everything that has to be put back on unload

    -- hatching -----------------------------------------------------------
    local function clientModule(...)
        local inst = clientModules and findPath(clientModules, { ... })
        if not inst then
            return nil
        end
        local ok, res = pcall(require, inst)
        return ok and res or nil
    end
    local eggs = clientModule("Eggs", "EggHandler")
    local statCfg = serverModule("StatUpgradesConfig")
    local catalog = serverModule("PetCatalog")
    Misc.canHatch = type(eggs) == "table" and type(eggs.HatchEgg) == "function"

    if Misc.canHatch then
        local original, lastHatch = eggs.HatchEgg, nil
        local function isHuge(name)
            local ok, res = pcall(catalog.IsHugeOrAbove, name)
            return ok and res
        end
        -- info = { egg, amount, kind, early, presentationId, indices, automatic }
        eggs.HatchEgg = function(who, info, names, ...)
            if who == plr and S.running and type(names) == "table" and Misc.onHatch then
                pcall(Misc.onHatch, names)
            end
            if not X.noAnim or not S.running then
                return original(who, info, names, ...)
            end
            if who ~= plr then
                return nil
            end
            local keep, keepIndex = {}, {}
            for i, name in ipairs(names) do
                local index = info[6] and info[6][i] or i
                if X.showHuge and catalog and isHuge(name) then
                    table.insert(keep, name)
                    table.insert(keepIndex, index)
                elseif confirmHatch and type(info[5]) == "string" then
                    -- the reveal message the animation would have sent
                    confirmHatch:FireServer({ PresentationId = info[5], Index = index })
                end
            end
            X.skipped = X.skipped + #names - #keep
            if info[5] ~= lastHatch then -- the server refuses hatches closer together than about 0.6s
                lastHatch = info[5]
                task.wait(0.45)
            end
            if #keep > 0 then
                local copy = table.clone(info)
                copy[2], copy[6] = #keep, keepIndex
                return original(who, copy, keep, ...)
            end
            return nil
        end
        table.insert(undo, function() eggs.HatchEgg = original end)
    end

    if statCfg and type(statCfg.GetHatchTimeScale) == "function" then
        local original = statCfg.GetHatchTimeScale
        statCfg.GetHatchTimeScale = function(...)
            local scale = original(...)
            return X.fastHatch and S.running and math.min(scale, 0.12) or scale
        end
        table.insert(undo, function() statCfg.GetHatchTimeScale = original end)
    end

    -- orbs: the client only pulls orbs in from a part of the range the server accepts. use all of it
    local realMagnet, ourMagnet
    local function setOrbs(on)
        if on and not ourMagnet then
            realMagnet = plr:GetAttribute("MagnetBoost") or 0
            local both = realMagnet + (plr:GetAttribute("MagnetEnchantBoost") or 0)
            local range = 45 + math.clamp(both, 0, 100) * 12
            local want = math.max((range - 5) / 15 - 1, (range - 5 - 25) / 12)
            ourMagnet = math.max(want - (plr:GetAttribute("MagnetEnchantBoost") or 0), realMagnet)
            plr:SetAttribute("MagnetBoost", ourMagnet)
        elseif not on and ourMagnet then
            if plr:GetAttribute("MagnetBoost") == ourMagnet then
                plr:SetAttribute("MagnetBoost", realMagnet)
            end
            ourMagnet = nil
        end
    end
    table.insert(undo, function() setOrbs(false) end)

    -- nothing else running: hop to pickups lying around
    local function sweep()
        local root = getRoot()
        if not root then
            return
        end
        local best, bestDist
        for _, name in ipairs({ X.orbs and "Orbs" or "", X.bags and "Lootbags" or "" }) do
            local folder = name ~= "" and Workspace:FindFirstChild(name)
            for _, d in ipairs(folder and folder:GetChildren() or {}) do
                local ok, pos = pcall(function()
                    return d:IsA("BasePart") and d.Position or d:GetPivot().Position
                end)
                local dist = ok and (pos - root.Position).Magnitude
                if dist and dist < 500 and (name == "Lootbags" and dist > 4 or dist > 30) and (not bestDist or dist < bestDist) then
                    best, bestDist = pos, dist
                end
            end
        end
        if best then
            Move.to(best + Vector3.new(0, 3, 0))
        end
    end

    -- free claims ---------------------------------------------------------
    local function claimed(what)
        X.claimed = X.claimed + 1
        X.lastClaim = what
    end
    local function remote(name)
        return ServerFunctions and ServerFunctions:FindFirstChild(name)
    end
    local claims = {
        gifts = { every = 60, run = function()
            local ok, data = invoke(initRemote)
            local cfgGifts = serverModule("FreeGiftsConfig")
            local d = ok and type(data) == "table" and data.Data
            local event = ServerEvents and ServerEvents:FindFirstChild("ClaimFreeGift")
            if not (d and cfgGifts and event) then
                return
            end
            for i, gift in ipairs(cfgGifts.Gifts) do
                if not (d.FreeGiftsClaimed or {})[tostring(i)] and gift.Time <= (d.FreeGiftsPlaytime or 0) then
                    event:FireServer(i)
                    claimed("Free Gift " .. i)
                    task.wait(1)
                end
            end
        end },
        daily = { every = 300, run = function()
            local r = remote("RequestDailyReward")
            local ok, res = invoke(r, "Get")
            local snap = ok and type(res) == "table" and res.Snapshot
            if snap and not snap.Pending and (snap.NextClaimAt or 0) <= (snap.ServerTime or 0) then
                task.wait(1)
                ok, res = invoke(r, "Claim", snap.Claims)
                if ok and type(res) == "table" and res.Success then
                    claimed("Daily Reward day " .. tostring(snap.Day))
                end
            end
        end },
        playEgg = { every = 60, run = function()
            local r = remote("RequestPlaytimeEgg")
            local ok, res = invoke(r, "Snapshot")
            if ok and type(res) == "table" and type(res.State) == "table" and res.State.Ready then
                task.wait(1)
                ok, res = invoke(r, "Claim")
                if ok and type(res) == "table" and res.Status == "Success" then
                    claimed("Playtime Egg")
                end
            end
        end },
        pass = { every = 180, run = function()
            local r = remote("RequestSeasonPass")
            local ok, st = invoke(r, "GetState")
            if not (ok and type(st) == "table" and st.Active) then
                return
            end
            local n = 0
            for _ in pairs(type(st.ClaimedFree) == "table" and st.ClaimedFree or {}) do
                n = n + 1
            end
            for tier = n + 1, n + 5 do
                task.wait(1)
                local ok2, res = invoke(r, "Claim", tier)
                if not (ok2 and type(res) == "table" and res.Success) then
                    break
                end
                claimed("Season Pass tier " .. tier)
            end
        end },
        advent = { every = 600, run = function()
            local r = remote("RequestAdventCalendar")
            local ok, res = invoke(r, "Get")
            local snap = ok and type(res) == "table" and res.Snapshot
            for _, door in pairs(snap and snap.Doors or {}) do
                if door.Unlocked and not door.Claimed and not door.Missed then
                    task.wait(1)
                    local ok2, res2 = invoke(r, "Claim", door.Day)
                    if ok2 and type(res2) == "table" and res2.Success then
                        claimed("Advent door " .. tostring(door.Day))
                    end
                end
            end
        end },
    }
    Misc.claims = claims

    -- movement ------------------------------------------------------------
    local base = plr:GetAttribute("BaseWalkSpeed") or 22
    local solid = {}
    local function busy()
        return Sched ~= nil and Sched.name ~= "idle"
    end
    connect(RunService.Stepped, function()
        local char = plr.Character
        if X.noclip and char and not busy() then
            for _, p in ipairs(char:GetDescendants()) do
                if p:IsA("BasePart") and p.CanCollide then
                    solid[p] = true
                    p.CanCollide = false
                end
            end
        elseif next(solid) then
            for p in pairs(solid) do
                pcall(function() p.CanCollide = true end)
            end
            table.clear(solid)
        end
    end)
    local wasFast, wasHigh, wasFlying, flyPos = false, false, false, nil
    connect(RunService.Heartbeat, function(dt)
        local hum, root = getHumanoid(), getRoot()
        if not (hum and root) or busy() then
            return
        end
        if X.speedOn then
            wasFast = true
            hum.WalkSpeed = X.speed
        elseif wasFast then
            wasFast = false
            hum.WalkSpeed = base
        end
        if X.jumpOn then
            wasHigh = true
            hum.UseJumpPower = true
            hum.JumpPower = X.jump
        elseif wasHigh then
            wasHigh = false
            hum.JumpPower = 50
        end
        if X.fly then
            wasFlying = true
            local cam, dir = Workspace.CurrentCamera.CFrame, Vector3.new(0, 0, 0)
            local function key(code, v)
                if UserInputService:IsKeyDown(code) and not UserInputService:GetFocusedTextBox() then
                    dir = dir + v
                end
            end
            key(Enum.KeyCode.W, cam.LookVector)
            key(Enum.KeyCode.S, cam.LookVector * -1)
            key(Enum.KeyCode.D, cam.RightVector)
            key(Enum.KeyCode.A, cam.RightVector * -1)
            key(Enum.KeyCode.Space, Vector3.new(0, 1, 0))
            key(Enum.KeyCode.LeftControl, Vector3.new(0, -1, 0))
            if not flyPos or (flyPos - root.Position).Magnitude > 40 then -- just started, or got teleported
                flyPos = root.Position + Vector3.new(0, 2, 0)
            end
            if dir.Magnitude > 0 then
                flyPos = flyPos + dir.Unit * X.flySpeed * math.min(dt or 0.016, 0.1)
            end
            local flat = Vector3.new(cam.LookVector.X, 0, cam.LookVector.Z)
            plr.Character:PivotTo(CFrame.new(flyPos, flyPos + (flat.Magnitude > 0.01 and flat or Vector3.new(0, 0, 1))))
            root.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
            root.AssemblyAngularVelocity = Vector3.new(0, 0, 0)
        elseif wasFlying then
            wasFlying, flyPos = false, nil
        end
    end)
    connect(UserInputService.JumpRequest, function()
        local hum = X.infJump and getHumanoid()
        if hum then
            pcall(function() hum:ChangeState(Enum.HumanoidStateType.Jumping) end)
        end
    end)
    table.insert(undo, function()
        local hum = getHumanoid()
        if hum then
            if wasFast then hum.WalkSpeed = base end
            if wasHigh then hum.JumpPower = 50 end
        end
        for p in pairs(solid) do
            pcall(function() p.CanCollide = true end)
        end
    end)

    -- quality of life -------------------------------------------------------
    -- the game's own Auto Reconnect rejoins after 17 minutes without input, which throws the script out.
    -- its loop checks this attribute, the saved setting stays as it is
    local reconnectWas
    local function setStay(on)
        if on and plr:GetAttribute("AutoReconnect") == true then
            reconnectWas = true
            plr:SetAttribute("AutoReconnect", false)
        elseif not on and reconnectWas then
            reconnectWas = nil
            plr:SetAttribute("AutoReconnect", true)
        end
    end
    table.insert(undo, function() setStay(false) end)
    connect(plr.Idled, function()
        if X.antiAfk then
            pcall(function()
                local vu = game:GetService("VirtualUser")
                vu:CaptureController()
                vu:ClickButton2(Vector2.new(0, 0))
            end)
        end
    end)
    pcall(function()
        connect(game:GetService("GuiService").ErrorMessageChanged, function()
            if X.rejoin and not Misc.rejoining then
                Misc.rejoining = true
                task.wait(6)
                pcall(function() game:GetService("TeleportService"):Teleport(game.PlaceId, plr) end)
                task.wait(20)
                Misc.rejoining = false
            end
        end)
    end)

    local popupsBefore
    local function setPopups(off)
        if off and popupsBefore == nil then
            popupsBefore = plr:GetAttribute("PopUps")
            plr:SetAttribute("PopUps", false)
        elseif not off and popupsBefore ~= nil then
            plr:SetAttribute("PopUps", popupsBefore)
            popupsBefore = nil
        end
    end
    table.insert(undo, function() setPopups(false) end)

    local gfx
    local function setLowGfx(on)
        local lighting = game:GetService("Lighting")
        if on and not gfx then
            gfx = { shadows = lighting.GlobalShadows, off = {} }
            lighting.GlobalShadows = false
            for _, d in ipairs(Workspace:GetDescendants()) do
                if (d:IsA("ParticleEmitter") or d:IsA("Trail") or d:IsA("Smoke") or d:IsA("Fire")) and d.Enabled then
                    d.Enabled = false
                    table.insert(gfx.off, d)
                end
            end
        elseif not on and gfx then
            lighting.GlobalShadows = gfx.shadows
            for _, d in ipairs(gfx.off) do
                pcall(function() d.Enabled = true end)
            end
            gfx = nil
        end
    end
    table.insert(undo, function() setLowGfx(false) end)
    local black = false
    local function setNo3d(on)
        if on ~= black then
            black = on
            pcall(function() RunService:Set3dRenderingEnabled(not on) end)
        end
    end
    table.insert(undo, function() setNo3d(false) end)

    function Misc.start()
        task.spawn(function()
            local swept = false
            while S.running do
                pcall(setStay, X.antiAfk)
                pcall(setOrbs, X.orbs)
                pcall(setPopups, X.popups)
                pcall(setLowGfx, X.lowGfx)
                pcall(setNo3d, X.no3d)
                if (X.orbs or X.bags) and not busy() then
                    swept = true
                    pcall(sweep)
                elseif swept and not busy() then
                    swept = false
                    Move.release()
                end
                task.wait(0.6)
            end
        end)
        task.spawn(function()
            while S.running do
                for key, c in pairs(claims) do
                    if X[key] and os.clock() >= (c.at or 0) then
                        c.at = os.clock() + c.every
                        local ok, err = pcall(c.run)
                        if not ok then
                            X.lastClaim = key .. ": " .. tostring(err)
                        end
                    end
                end
                task.wait(1)
            end
        end)
    end

    function Misc.stop()
        for _, fn in ipairs(undo) do
            pcall(fn)
        end
    end

    local teleportEvent = ServerEvents and ServerEvents:FindFirstChild("RequestTeleport")
    function Misc.area(key)
        if teleportEvent then
            teleportEvent:FireServer("Teleport", key)
        end
    end
    function Misc.go(pos)
        task.spawn(function()
            Move.to(pos)
            task.wait(0.4)
            Move.release()
        end)
    end
end
---------------------------------------------------------------------------
-- exploits tab: rotation, auto hatch, esp, camera, servers
---------------------------------------------------------------------------
---------------------------------------------------------------------------
-- trade checker, auto lock, break aura, bag opener, timer bar, webhook sources
---------------------------------------------------------------------------
local Z = {
    trade = true, unready = false, lose = 10, lockHuge = false, lockEx = false, locked = 0, lockText = "-",
    aura = false, auraRange = 60, auraMax = 14, auraHits = 0, bags = false, keepBags = 0, bagText = "-", bagsOpened = 0, timers = false,
}
env.DigSiteAutoDebug.Z, env.DigSiteAutoDebug.Hooks = Z, Hooks
env.DigSiteAutoDebug.Rank, env.DigSiteAutoDebug.Mine = Rank, Mine
local Tools = { giveText = "-", getText = "-", verdict = "no trade open" }
env.DigSiteAutoDebug.Tools = Tools
do
    local undo = {}
    local rap, catalog, index = serverModule("RapConfig"), serverModule("PetCatalog"), serverModule("ItemIndex")
    local holder = type(gethui) == "function" and gethui() or game:GetService("CoreGui")
    local short = Hooks.short

    function Tools.value(kind, name)
        if not (rap and rap.GetValue) then
            return nil
        end
        local ok, v = pcall(function()
            if kind == "Pet" or kind == "PetStack" then
                return rap.GetValue("Pets", rap.GetPetKey(name), "Value List")
            end
            return rap.GetValue("Items", name, "Value List")
        end)
        return ok and tonumber(v) or nil
    end
    local function isHuge(name)
        local ok, yes = pcall(function() return catalog.IsHugeOrAbove(name) end)
        return ok and yes == true
    end
    local function isExclusive(name)
        local ok, s = pcall(function() return catalog.GetSettings(name) end)
        return ok and type(s) == "table" and s.Rarity == "Exclusive"
    end

    -- small window at the top of the screen, can be dragged
    local function panel(name, size, y)
        local gui = Instance.new("ScreenGui")
        gui.Name, gui.ResetOnSpawn, gui.DisplayOrder, gui.IgnoreGuiInset = name, false, 90, true
        local box = Instance.new("TextLabel")
        box.Name, box.Size, box.Position, box.AnchorPoint = "Box", size, UDim2.new(0.5, 0, 0, y), Vector2.new(0.5, 0)
        box.BackgroundColor3, box.BackgroundTransparency, box.BorderSizePixel = Color3.fromRGB(18, 18, 22), 0.12, 0
        box.TextColor3, box.Font, box.TextSize, box.RichText = Color3.fromRGB(240, 240, 240), Enum.Font.GothamMedium, 14, true
        box.TextWrapped, box.Active, box.Draggable = true, true, true
        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(0, 10)
        corner.Parent = box
        local line = Instance.new("UIStroke")
        line.Name, line.Thickness, line.Color, line.ApplyStrokeMode = "Line", 2, Color3.fromRGB(70, 70, 80), Enum.ApplyStrokeMode.Border
        line.Parent = box
        box.Parent = gui
        gui.Parent = holder
        table.insert(undo, function() gui:Destroy() end)
        return gui, box
    end
    local function escape(text)
        return (string.gsub(string.gsub(string.gsub(tostring(text), "&", "&amp;"), "<", "&lt;"), ">", "&gt;"))
    end

    -- trade checker -------------------------------------------------------
    local tradeEvent = ServerEvents and ServerEvents:FindFirstChild("TradeEvent")
    local trade, tradeGui, tradeBox = nil, nil, nil
    local function side(offer)
        local out = { total = tonumber(offer and offer.Diamonds) or 0, unknown = 0, items = {}, names = {} }
        out.diamonds = out.total
        for _, a in ipairs(offer and offer.Assets or {}) do
            local n = tonumber(a.Amount) or 1
            local v = Tools.value(a.Type, a.Name)
            if v then
                out.total = out.total + v * n
            else
                out.unknown = out.unknown + n
            end
            out.names[a.Name] = (out.names[a.Name] or 0) + n
            table.insert(out.items, n .. "x " .. tostring(a.Name) .. (v and " (" .. short(v * n) .. ")" or " (no value)"))
        end
        return out
    end
    local function drawTrade()
        if not trade or not Z.trade then
            if tradeGui then
                tradeGui.Enabled = false
            end
            return
        end
        if not tradeGui then
            tradeGui, tradeBox = panel("DigSiteTrade", UDim2.fromOffset(430, 92), 8)
        end
        local mine, theirs = trade.mine or side(nil), trade.theirs or side(nil)
        local diff = theirs.total - mine.total
        local percent = mine.total > 0 and diff / mine.total * 100 or 0
        local bad = mine.total > 0 and percent <= -Z.lose
        local unknown = mine.unknown + theirs.unknown
        local color = bad and "rgb(255,90,90)" or diff > 0 and "rgb(110,230,130)" or "rgb(240,220,120)"
        local word = mine.total == 0 and theirs.total == 0 and "nothing offered yet" or bad and "YOU LOSE " .. short(-diff) or diff >= 0 and "you win " .. short(diff)
            or "you lose " .. short(-diff)
        if mine.total > 0 then
            word = word .. string.format(" (%+.0f%%)", percent)
        end
        Tools.giveText, Tools.getText, Tools.verdict = short(mine.total), short(theirs.total), word
        local warn = trade.warn and os.clock() < trade.warnUntil and "\n<b><font color=\"rgb(255,90,90)\">" .. escape(trade.warn) .. "</font></b>"
            or unknown > 0 and "\n<font color=\"rgb(170,170,180)\">" .. unknown .. " item(s) have no listed value</font>" or ""
        tradeBox.Text = string.format("You give <b>%s</b>   |   You get <b>%s</b>\n<b><font color=\"%s\">%s</font></b>%s",
            short(mine.total), short(theirs.total), color, word, warn)
        tradeBox.Line.Color = bad and Color3.fromRGB(255, 70, 70) or trade.warn and os.clock() < trade.warnUntil and Color3.fromRGB(255, 160, 60)
            or Color3.fromRGB(70, 200, 110)
        tradeGui.Enabled = true
        return bad
    end
    local function onTrade(what, data)
        if what == "TradeStart" and type(data) == "table" then
            trade = { other = tostring(data.Username), warnUntil = 0 }
        elseif what == "TradeUpdate" and type(data) == "table" and type(data.Offers) == "table" then
            trade = trade or { warnUntil = 0 }
            if not trade.other then
                for name in pairs(data.Offers) do
                    if name ~= plr.Name then
                        trade.other = name
                    end
                end
            end
            local before = trade.theirs
            trade.mine, trade.theirs = side(data.Offers[plr.Name]), side(data.Offers[trade.other or ""])
            if before then -- something they already offered is gone: the classic last second swap
                for name, n in pairs(before.names) do
                    local left = trade.theirs.names[name] or 0
                    if left < n then
                        trade.warn, trade.warnUntil = "CHANGED: they took out " .. (n - left) .. "x " .. name, os.clock() + 12
                    end
                end
                if trade.theirs.diamonds < before.diamonds then
                    trade.warn, trade.warnUntil = "CHANGED: diamonds down to " .. short(trade.theirs.diamonds), os.clock() + 12
                end
            end
            local bad = drawTrade()
            local ready = type(data.Ready) == "table" and data.Ready[plr.Name] == true
            if ready and Z.trade and Z.unready and (bad or trade.warn and os.clock() < trade.warnUntil) and tradeEvent then
                tradeEvent:FireServer("SetReady", false)
                trade.warn, trade.warnUntil = (trade.warn or "Bad trade") .. " - took your ready back", os.clock() + 12
            end
        elseif what == "TradeSuccess" and trade then
            local mine, theirs = trade.mine or side(nil), trade.theirs or side(nil)
            local diff = theirs.total - mine.total
            local function list(s)
                local rows = table.clone(s.items)
                if s.diamonds > 0 then
                    table.insert(rows, 1, short(s.diamonds) .. " Diamonds")
                end
                return #rows > 0 and table.concat(rows, "\n") or "nothing"
            end
            Hooks.send("trades", {
                title = "Trade with " .. tostring(trade.other), color = diff >= 0 and 5763719 or 15548997,
                text = (diff >= 0 and "Won " or "Lost ") .. short(math.abs(diff)) .. " in value",
                fields = { { "You gave (" .. short(mine.total) .. ")", list(mine), true }, { "You got (" .. short(theirs.total) .. ")", list(theirs), true } },
            })
            trade = nil
        elseif what == "TradeCancelled" or what == "TradeFailed" then
            trade = nil
        elseif what == "RequestReceived" and type(data) == "table" then
            Hooks.send("trades", { title = "Trade request", text = tostring(data.DisplayName) .. " (@" .. tostring(data.Username) .. ") wants to trade" })
        end
        drawTrade()
        if not trade then
            Tools.verdict = "no trade open"
        end
    end
    Tools.onTrade = onTrade
    if tradeEvent then
        connect(tradeEvent.OnClientEvent, onTrade)
    end

    -- auto lock -----------------------------------------------------------
    local tried = {}
    local function lockPets()
        if not (Z.lockHuge or Z.lockEx) or trade then
            return
        end
        R.lastRefresh = -math.huge -- LockPet is a switch, so only act on fresh data
        Rank.refresh(0)
        for _, p in pairs(R.data and R.data.Pets or {}) do
            if type(p) == "table" and p.uid and p.locked == false and os.clock() - (tried[p.uid] or -1e9) > 120
                and (Z.lockHuge and isHuge(p.name) or Z.lockEx and isExclusive(p.name)) then
                tried[p.uid] = os.clock()
                local ok = invoke(fireData, "LockPet", { UID = p.uid })
                if ok then
                    Z.locked = Z.locked + 1
                    Z.lockText = "locked " .. tostring(p.name)
                end
                task.wait(0.35)
            end
        end
    end

    -- break aura ----------------------------------------------------------
    local attacked = {}
    local function aura()
        local root = getRoot()
        if not (Z.aura and root and breakableEvent) or plr:GetAttribute("AutoFarmArea") ~= nil then
            return
        end
        local near, active = {}, 0
        for _, d in ipairs(Workspace:GetChildren()) do
            local id = d:GetAttribute("BreakableId")
            if type(id) == "string" and (d:IsA("Model") or d:IsA("BasePart")) then
                local dist = (d:GetPivot().Position - root.Position).Magnitude
                if dist <= Z.auraRange then
                    if os.clock() - (attacked[id] or -1e9) < 25 then
                        active = active + 1
                    else
                        table.insert(near, { id, dist })
                    end
                end
            end
        end
        table.sort(near, function(a, b) return a[2] < b[2] end)
        for i = 1, math.min(#near, Z.auraMax - active) do
            attacked[near[i][1]] = os.clock()
            Z.auraHits = Z.auraHits + 1
            breakableEvent:FireServer("ToggleAttack", near[i][1])
        end
    end

    -- bag opener ----------------------------------------------------------
    local function bagNames()
        local out = {}
        for name, item in pairs(index and index.Items or {}) do
            if type(item) == "table" and item.GiftBag == true then
                table.insert(out, name)
            end
        end
        return out
    end
    Z.loot = {}
    local pendingLoot, pendingBags = {}, 0
    local function flushBags()
        if pendingBags > 0 then
            local text = Hooks.lines(pendingLoot, 30)
            Hooks.send("bags", { title = "Opened " .. pendingBags .. " bags", text = text, fields = { { "Session", Z.bagsOpened .. " bags", true } } })
            pendingLoot, pendingBags = {}, 0
        end
    end
    -- most = only this many in total (for tests)
    function Tools.openBags(most)
        R.lastRefresh = -math.huge
        Rank.refresh(0)
        local items = R.data and R.data.Inventory and R.data.Inventory.Items or {}
        local opened = 0
        for _, name in ipairs(bagNames()) do
            local entry = items[name]
            local have = type(entry) == "table" and entry.Locked ~= true and (tonumber(entry.Amount) or 0) - Z.keepBags or 0
            while have > 0 and S.running and (most or Z.bags) do
                local n = math.min(have, 10, most and most - opened or 10)
                if n < 1 then
                    break
                end
                local ok, res
                if n == 1 then
                    ok, res = invoke(fireData, "UseItem", name)
                else
                    ok, res = invoke(fireData, "UseItems", { Name = name, Amount = n })
                end
                if not ok or type(res) ~= "table" or not res.GiftBagRewards then
                    Z.bagText = name .. ": " .. tostring(type(res) == "table" and res.Message or res)
                    break
                end
                local got, huge = Hooks.flat(res.GiftBagRewards)
                for k, v in pairs(got) do
                    Z.loot[k] = (Z.loot[k] or 0) + v
                    pendingLoot[k] = (pendingLoot[k] or 0) + v
                end
                if huge then
                    Alerts.huge("From a " .. name .. ": " .. huge, huge)
                end
                opened, have = opened + n, have - n
                Z.bagsOpened, pendingBags = Z.bagsOpened + n, pendingBags + n
                Z.bagText = "opened " .. n .. "x " .. name
                task.wait(0.8)
            end
        end
        flushBags()
        return opened
    end

    -- timer bar -----------------------------------------------------------
    local timerGui, timerBox
    local function clock(sec)
        sec = math.max(0, math.floor(sec))
        if sec == 0 then
            return "<font color=\"rgb(110,230,130)\"><b>READY</b></font>"
        end
        return sec >= 3600 and string.format("%d:%02d:%02d", sec // 3600, sec % 3600 // 60, sec % 60) or string.format("%d:%02d", sec // 60, sec % 60)
    end
    local giftCfg, eggCfg
    function Tools.timers()
        local out = {}
        local d = R.data and R.data.Data
        if type(d) ~= "table" then
            return out
        end
        local now, age = Workspace:GetServerTimeNow(), os.clock() - R.lastRefresh
        local function add(name, sec)
            table.insert(out, { name, sec })
        end
        if tonumber(d.ChristmasWheelFreeAt) and Workspace:FindFirstChild("Machines") and Workspace.Machines:FindFirstChild("ChristmasWheel") then
            add("Christmas Wheel", d.ChristmasWheelFreeAt - now)
        end
        if tonumber(d.SpinWheelFreeAt) then
            add("Spinny Wheel", d.SpinWheelFreeAt - now)
        end
        if type(d.DailyRewards) == "table" and tonumber(d.DailyRewards.NextClaimAt) then
            add("Daily", d.DailyRewards.NextClaimAt - now)
        end
        eggCfg = eggCfg or serverModule("PlaytimeEggConfig") or {}
        if tonumber(d.PlaytimeEggSeconds) and eggCfg.RequiredSeconds then
            add("Playtime Egg", eggCfg.RequiredSeconds - d.PlaytimeEggSeconds - age)
        end
        giftCfg = giftCfg or serverModule("FreeGiftsConfig") or {}
        if type(d.FreeGiftsClaimed) == "table" and tonumber(d.FreeGiftsPlaytime) then
            for i, gift in ipairs(giftCfg.Gifts or {}) do
                if not d.FreeGiftsClaimed[tostring(i)] then
                    add("Free Gift " .. i, gift.Time - d.FreeGiftsPlaytime - age)
                    break
                end
            end
        end
        for id, at in pairs(C.cooldowns) do
            if (tonumber(at) or 0) > 0 then -- 0 = never claimed, often a chest you can't open
                local label = string.gsub(string.gsub(tostring(id), "^Free", ""), "%s*Chest$", "")
                add(label .. " Chest", at - now)
            end
        end
        local maze = tonumber(plr:GetAttribute("CornMazeReadyAt"))
        if maze then
            add("Corn Maze", maze - now)
        end
        table.sort(out, function(a, b) return a[2] == b[2] and a[1] < b[1] or a[2] < b[2] end)
        return out
    end
    local function drawTimers()
        if not Z.timers then
            if timerGui then
                timerGui.Enabled = false
            end
            return
        end
        if not timerGui then
            timerGui, timerBox = panel("DigSiteTimers", UDim2.fromOffset(620, 46), 108)
            timerBox.TextSize = 13
        end
        local parts = {}
        for _, t in ipairs(Tools.timers()) do
            table.insert(parts, escape(t[1]) .. " " .. clock(t[2]))
        end
        timerBox.Size = UDim2.fromOffset(620, #parts > 5 and 46 or 28)
        timerBox.Text = #parts > 0 and table.concat(parts, "  |  ") or "loading timers..."
        timerGui.Enabled = true
    end

    -- webhook sources -----------------------------------------------------
    -- games without a reward list: compare the inventory before and after
    local NODIFF = { FishingCurrency = true }
    local function snapshot()
        local ok, res = invoke(initRemote)
        if not ok or type(res) ~= "table" then
            return nil
        end
        R.data, R.lastRefresh = res, os.clock()
        local out = {}
        for _, key in ipairs({ "Currency1", "Currency2", "ChristmasCurrency" }) do
            out[key] = tonumber(res.Data and res.Data[key]) or currency(key)
        end
        for _, group in pairs(res.Inventory or {}) do
            for name, e in pairs(type(group) == "table" and group or {}) do
                if type(e) == "table" and tonumber(e.Amount) then
                    out[name] = (out[name] or 0) + e.Amount
                end
            end
        end
        for _, p in pairs(res.Pets or {}) do
            if type(p) == "table" and p.name then
                out[p.name] = (out[p.name] or 0) + 1
            end
        end
        for _, p in pairs(res.PetStacks or {}) do
            if type(p) == "table" and p.Name then
                out[p.Name] = (out[p.Name] or 0) + (tonumber(p.Count) or 1)
            end
        end
        return out
    end
    local BYCOUNT = {
        ["Corn Maze"] = { n = function() return M.runs end, info = function() return "Escapes: " .. M.runs end },
        ["Carnival"] = { n = function() return A.games end, info = function() return tostring(A.last) end },
        ["Minecart"] = { minutes = 10, info = function() return string.format("Runs %d | Crashes %d | Best piece %d | Bags %d", K.runs, K.crashes, K.best, K.bags) end },
        ["Mining"] = { minutes = 10, info = function()
            return string.format("Blocks %d | Ores %d | Buried Chests %d", S.blocksBroken, S.oresFound, S.chestsOpened)
        end },
    }
    local watching = {}
    local function watchGames()
        local name = BYCOUNT[Sched.name] and Sched.name or nil
        if name ~= watching.name then
            if watching.name and BYCOUNT[watching.name].minutes and watching.before and os.clock() - watching.at > 60 then
                watching.finish = true
            else
                watching = { name = name, at = os.clock(), before = name and snapshot(), n = name and BYCOUNT[name].n and BYCOUNT[name].n() }
            end
        end
        local g = watching.name and BYCOUNT[watching.name]
        if not g or not watching.before then
            return
        end
        local count = g.n and g.n()
        if watching.finish or g.minutes and os.clock() - watching.at > g.minutes * 60 or count and count > watching.n then
            task.wait(1.5) -- let the rewards arrive
            local after = snapshot()
            if after then
                local got = {}
                for k, v in pairs(after) do
                    if v > (watching.before[k] or 0) and not NODIFF[k] then
                        got[k] = v - (watching.before[k] or 0)
                    end
                end
                local huge = Hooks.round(watching.name == "Mining" and "Mine Site" or watching.name, got, { seconds = os.clock() - watching.at, detail = g.info() })
                if huge then
                    Alerts.huge("Huge from " .. watching.name .. ": " .. huge, huge)
                end
            end
            watching = { name = not watching.finish and watching.name or nil, at = os.clock(), before = after, n = g.n and g.n() }
        end
    end

    -- hatch and wheel sessions
    local hatched, hatchCount, hatchSince, hatchAt = {}, 0, 0, 0
    function Tools.onHatch(names)
        if hatchCount == 0 then
            hatchSince = os.clock()
        end
        for _, name in ipairs(names) do
            hatched[name] = (hatched[name] or 0) + 1
            hatchCount = hatchCount + 1
            if isHuge(name) then
                Alerts.huge("Hatched " .. tostring(name), tostring(name))
            end
        end
        hatchAt = os.clock()
    end
    local function flushSessions()
        if hatchCount > 0 and (os.clock() - hatchAt > 45 or os.clock() - hatchSince > Hooks.every * 60) then
            Hooks.send("hatch", {
                title = "Hatched " .. hatchCount .. " pets", text = (Hooks.lines(hatched, 30)),
                fields = { { "Time", string.format("%d min", math.ceil((hatchAt - hatchSince) / 60)), true },
                    { "Per minute", tostring(math.floor(hatchCount / math.max(hatchAt - hatchSince, 6) * 60)), true } },
            })
            hatched, hatchCount = {}, 0
        end
        if (C.sessionSpins or 0) > 0 and os.clock() - (C.spinAt or 0) > 20 then
            Hooks.send("wheel", { title = C.sessionSpins .. " wheel spins", text = (Hooks.lines(C.prizes, 30)),
                fields = { { "Tickets left", tostring(C.ticketsLeft), true } } })
            C.prizes, C.sessionSpins = {}, 0
        end
    end

    -- value list: the game keeps it in ReplicatedStorage and refreshes it by itself
    local seen
    local function watchValues()
        local folder = game:GetService("ReplicatedStorage"):FindFirstChild("ValueListValues")
        folder = folder and folder:FindFirstChild("Pets")
        if not folder then
            return
        end
        local owned = {}
        for _, p in pairs(R.data and R.data.Pets or {}) do
            if type(p) == "table" and p.name then
                owned[p.name] = true
            end
        end
        local nowV, changes = {}, {}
        for _, v in ipairs(folder:GetChildren()) do
            nowV[v.Name] = v.Value
            local old = seen and seen[v.Name]
            if old and old ~= v.Value and old > 0 and string.find(v.Name, "Huge ", 1, true) then
                table.insert(changes, { math.abs(v.Value - old), string.format("%s %s**%s**: %s -> %s (%+.0f%%)", v.Value > old and "UP" or "DOWN",
                    owned[v.Name] and "[YOURS] " or "", v.Name, short(old), short(v.Value), (v.Value / old - 1) * 100) })
            end
        end
        seen = next(nowV) and nowV or seen
        if #changes > 0 then
            table.sort(changes, function(a, b) return a[1] > b[1] end)
            local rows = {}
            for i = 1, math.min(#changes, 25) do
                rows[i] = changes[i][2]
            end
            Hooks.send("values", { title = #changes .. " value change" .. (#changes > 1 and "s" or ""), text = table.concat(rows, "\n"), color = 3447003 })
        end
    end
    Tools.watchValues = watchValues

    local fed = {}
    local function feed(...)
        local who, pet
        for _, v in ipairs({ ... }) do
            if typeof(v) == "Instance" and v:IsA("Player") then
                who = v.Name
            elseif type(v) == "string" then
                if string.find(v, "^Huge ") or string.find(v, " Huge ", 1, true) then
                    pet = pet or v
                else
                    who = who or v
                end
            end
        end
        if pet and who ~= plr.Name and os.clock() - (fed[tostring(who) .. pet] or -1e9) > 30 then
            fed[tostring(who) .. pet] = os.clock()
            Hooks.send("feed", { title = pet, text = "hatched by " .. tostring(who), color = 10181046, image = Hooks.about and Hooks.about(pet).image })
        end
    end
    for _, name in ipairs({ "HatchBroadcast", "GlobalHatchBroadcast" }) do
        local ev = ServerEvents and ServerEvents:FindFirstChild(name)
        if ev then
            connect(ev.OnClientEvent, feed)
        end
    end
    connect(plr:GetAttributeChangedSignal("Rank"), function()
        Hooks.send("rank", { title = "Rank " .. tostring(plr:GetAttribute("Rank")), text = "You ranked up", color = 16766720 })
    end)
    pcall(function()
        connect(game:GetService("GuiService").ErrorMessageChanged, function(text)
            if type(text) == "string" and text ~= "" then
                Hooks.send("problems", { title = "Disconnected", text = text, color = 15548997, ping = true })
            end
        end)
    end)

    -- report --------------------------------------------------------------
    local base
    local function money()
        return { at = os.clock(), Coins = currency("Currency1"), Diamonds = currency("Currency2"), Candycanes = currency("ChristmasCurrency"),
            rap = tonumber(plr:GetAttribute("TotalRap")) or 0, huges = Alerts.count }
    end
    function Tools.report(force)
        local now = money()
        base = base or now
        local hours = math.max(now.at - base.at, 60) / 3600
        local gain = {}
        for _, k in ipairs({ "Coins", "Diamonds", "Candycanes" }) do
            table.insert(gain, string.format("**%s**: %s (%s per hour), now %s", k, short(now[k] - base[k]), short((now[k] - base[k]) / hours), short(now[k])))
        end
        local games = {}
        for name, s in pairs(Hooks.stats) do
            table.insert(games, string.format("**%s**: %d rounds, %s Coins, %s Diamonds, %d Huges", name, s.rounds,
                short(s.items.Coins or 0), short(s.items.Diamonds or 0), s.huges))
        end
        table.sort(games)
        local sent = Hooks.send("report", {
            title = string.format("Report for the last %s", hours < 1 and math.ceil(hours * 60) .. " min" or string.format("%.1f hours", hours)),
            text = table.concat(gain, "\n"),
            fields = {
                { "Minigames this session", #games > 0 and table.concat(games, "\n") or "none played" },
                { "Huges", (now.huges - base.huges) .. " new, " .. now.huges .. " this session", true },
                { "Inventory value", short(now.rap) .. (now.rap ~= base.rap and string.format(" (%s%s)", now.rap > base.rap and "+" or "", short(now.rap - base.rap)) or ""), true },
                { "Running", Sched.name, true },
                { "Last Huges", #Alerts.recent > 0 and table.concat(Alerts.recent, "\n", math.max(#Alerts.recent - 4, 1)) or "" },
            },
        }, force)
        base = now
        return sent
    end

    -- a minigame that is switched on but never finishes a round
    local idleSince, warned = os.clock(), nil
    local lastRounds = 0
    local function watchdog()
        local rounds = 0
        for _, s in pairs(Hooks.stats) do
            rounds = rounds + s.rounds
        end
        local name = Sched.name
        local isGame = Arcade[name] or name == "Tomb Escape" or name == "Express Run" or name == "Corn Maze" or name == "Carnival"
        if rounds ~= lastRounds or not isGame then
            lastRounds, idleSince, warned = rounds, os.clock(), nil
        elseif os.clock() - idleSince > 960 and not warned then
            warned = true
            Hooks.send("problems", { title = name .. " hangs", text = "No finished round for 16 minutes", color = 15548997, ping = true })
        end
    end

    function Hooks.about(name)
        local info = Huges.describe(string.match(name, "Huge .+$") or name)
        local v = Tools.value("Pet", name)
        return { text = (info.text ~= "-" and info.text or "") .. (v and "\nValue list: " .. short(v) or ""), image = info.image }
    end

    function Tools.start()
        task.spawn(function()
            local lastLock, lastBags, lastValues, lastReport, claims = 0, 0, 0, os.clock(), X.claimed
            base = money()
            while S.running do
                local t = os.clock()
                pcall(drawTimers)
                if trade then
                    pcall(drawTrade)
                end
                if (Z.timers or Hooks.kinds.values.on) and t - R.lastRefresh > 60 then
                    pcall(Rank.refresh, 30)
                    if Z.timers and not C.haveSnapshot then
                        pcall(Chest.refresh)
                    end
                end
                if t - lastLock > 30 then
                    lastLock = t
                    pcall(lockPets)
                end
                if Z.bags and t - lastBags > 60 and not trade then
                    lastBags = t
                    pcall(Tools.openBags)
                end
                if t - lastValues > 60 then
                    lastValues = t
                    pcall(watchValues)
                end
                if t - lastReport > Hooks.every * 60 then
                    lastReport = t
                    pcall(Tools.report)
                end
                if X.claimed ~= claims then
                    claims = X.claimed
                    Hooks.send("rank", { title = "Claimed", text = X.lastClaim })
                end
                pcall(flushSessions)
                pcall(watchdog)
                task.wait(1)
            end
        end)
        task.spawn(function()
            while S.running do
                if Hooks.kinds.rounds.on or Hooks.kinds.report.on or Hooks.kinds.huge.on then
                    pcall(watchGames)
                end
                task.wait(1)
            end
        end)
        task.spawn(function()
            while S.running do
                local ok, err = pcall(aura)
                Z.auraError = not ok and tostring(err) or nil
                task.wait(0.3)
            end
        end)
    end
    function Tools.stop()
        Hooks.send("status", { title = "Script stopped", text = "Rounds played: " .. lastRounds })
        for _, fn in ipairs(undo) do
            pcall(fn)
        end
    end
end


---------------------------------------------------------------------------
-- guess the number giveaways: one guess per round, sent by itself
---------------------------------------------------------------------------
Z.guess, Z.guessMode, Z.guessFixed = false, "Smart", 7
Z.guessRounds, Z.guessWins, Z.guessText = 0, 0, "no round yet"
do
    local HttpService = game:GetService("HttpService")
    local FILE = "DigSiteAuto/guess_history.json"
    local event = ServerEvents and ServerEvents:FindFirstChild("GuessGiveawayEvent")
    local submit = ServerEvents and ServerEvents:FindFirstChild("SubmitGiveawayGuess")
    local rng = Random.new()
    local history = {} -- { max, number }, only what the server told us after a guess
    pcall(function()
        if isfile(FILE) then
            local saved = HttpService:JSONDecode(readfile(FILE))
            history = type(saved) == "table" and saved or {}
        end
    end)
    local function remember(max, number)
        table.insert(history, { max, number })
        while #history > 500 do
            table.remove(history, 1)
        end
        pcall(function() writefile(FILE, HttpService:JSONEncode(history)) end)
    end
    function Tools.guessKnown()
        return #history
    end

    -- a fair roll has no best number, so a number is only preferred when it came up far too often to be luck
    function Tools.guessPick(max)
        if Z.guessMode == "My number" then
            return math.clamp(math.floor(Z.guessFixed), 1, max), "your number"
        end
        if Z.guessMode == "Smart" then
            local seen, total = {}, 0
            for _, h in ipairs(history) do
                if h[1] == max and tonumber(h[2]) then
                    seen[h[2]] = (seen[h[2]] or 0) + 1
                    total = total + 1
                end
            end
            local best, count = nil, 0
            for number, n in pairs(seen) do
                if n > count then
                    best, count = number, n
                end
            end
            local expected = total / max
            if best and count >= 4 and (count - expected) / math.sqrt(expected * (1 - 1 / max)) > 3.5 then
                return best, "came up " .. count .. " of " .. total .. " times"
            end
        end
        return rng:NextInteger(1, max), "random"
    end

    local done = {}
    local function play(round)
        if not Z.guess or done[round.Id] then
            return
        end
        done[round.Id] = true
        local left = round.EndsAt - Workspace:GetServerTimeNow()
        if left < 0.5 then
            return
        end
        local number, why = Tools.guessPick(round.MaxNumber)
        Z.guessText = string.format("guessing %d for %s", number, round.Name)
        task.wait(math.min(rng:NextNumber(2.5, 7), left * 0.5))
        if not (Z.guess and S.running) then
            return
        end
        local ok, res
        for _ = 1, 2 do -- a second try only when the first got no answer at all
            ok, res = pcall(function() return submit:InvokeServer(round.Id, number) end)
            if ok and type(res) == "table" and res.Status then
                break
            end
            task.wait(1)
            if Workspace:GetServerTimeNow() > round.EndsAt then
                break
            end
        end
        local status = ok and type(res) == "table" and tostring(res.Status) or "no answer"
        local real = type(res) == "table" and tonumber(res.Number) or status == "Correct" and number or nil
        if real then
            remember(round.MaxNumber, real)
        end
        Z.guessRounds = Z.guessRounds + 1
        local won = status == "Correct"
        if won then
            Z.guessWins = Z.guessWins + 1
        end
        local text = won and string.format("CORRECT! %d won %s", number, round.Name)
            or status == "Wrong" and string.format("guessed %d, it was %s", number, tostring(real or "?"))
            or status == "Done" and "you already guessed in this round"
            or string.format("guess %d not counted: %s", number, status)
        Z.guessText = text
        notice("Guess the number: " .. text)
        pcall(function() -- our guess is used up, so close the game's window
            plr.PlayerGui.Main.GuessGiveaway.Visible = false
        end)
        if won and string.find(round.Name, "Huge ", 1, true) then
            Alerts.huge("Won in a giveaway: " .. round.Name, round.Name)
        end
        Hooks.send("guess", {
            title = won and "You guessed it! " .. round.Name or "Guess the number: " .. round.Name, text = text, ping = won,
            color = won and 16766720 or 9807270,
            fields = {
                { "Range", "1 to " .. round.MaxNumber, true }, { "Pick", number .. " (" .. why .. ")", true },
                { "Won", Z.guessWins .. " of " .. Z.guessRounds, true },
            },
        })
    end
    Tools.guessPlay = play
    if event and submit then
        connect(event.OnClientEvent, function(what, round)
            if what == "Start" and type(round) == "table" and type(round.Id) == "string" and type(round.Name) == "string"
                and type(round.MaxNumber) == "number" and round.MaxNumber >= 2 and type(round.EndsAt) == "number" then
                task.spawn(play, round)
            end
        end)
    else
        Z.guessText = "this game version has no guess giveaway"
    end
end

Misc.onHatch = Tools.onHatch
local Rotation = { on = false, picks = {}, order = {}, runs = 1, status = "off", list = {} }
local H = { on = false, egg = nil, reserve = 0, status = "idle", hatched = 0 } -- auto hatch
Hatch = H
local V = { esp = false, bright = false, fovOn = false, fov = 90, zoom = false, clickTp = false, fps = 0, areas = false, offline = false, present = false }
env.DigSiteAutoDebug.Rotation, env.DigSiteAutoDebug.H, env.DigSiteAutoDebug.V, env.DigSiteAutoDebug.Alerts = Rotation, H, V, Alerts
local Exploits = {}
do
    local undo, remember = {}, nil

    -- rotation: plays the picked minigames one after the other
    local COUNT = { ["Carnival"] = function() return A.games end, ["Corn Maze"] = function() return M.runs end }
    local MINUTES = { ["Minecart"] = function() return K.minutes end, ["Mine Site"] = function() return 5 end }
    local function playOne(name)
        local d = Rotation.list[name]
        if not (d and d.tbl) then
            return
        end
        local count = COUNT[name] or function() return d.tbl.runs or 0 end
        local base, started, moved = count(), os.clock(), os.clock()
        local limit = MINUTES[name] and MINUTES[name]() * 60
        d.tbl[d.key] = true
        local last = base
        while Rotation.on and S.running do
            local n = count()
            if n ~= last then
                last, moved = n, os.clock()
            end
            local busy = d.tbl.status == "playing" or d.tbl.status == "waiting for payout" or d.tbl.status == "farming"
            Rotation.status = string.format("%s, run %d/%d", name, math.min(n - base + 1, Rotation.runs), Rotation.runs)
            if limit then
                Rotation.status = string.format("%s, %d min left", name, math.ceil((limit - os.clock() + started) / 60))
                if os.clock() - started > limit then
                    break
                end
            elseif n - base >= Rotation.runs and not busy then
                break
            elseif not busy and os.clock() - moved > 90 then -- locked area, daily limit, ...
                Rotation.status = name .. " doesn't start, skipped"
                break
            elseif busy then
                moved = os.clock()
            end
            task.wait(0.3)
        end
        d.tbl[d.key] = false
        task.wait(1.5)
    end
    function Rotation.loop()
        local i = 0
        while S.running do
            if Rotation.on then
                local todo = {}
                for _, name in ipairs(Rotation.order) do
                    if Rotation.picks[name] then
                        table.insert(todo, name)
                    end
                end
                if #todo == 0 then
                    Rotation.status = "pick at least one minigame"
                    task.wait(1)
                else
                    i = i % #todo + 1
                    playOne(todo[i])
                end
            else
                i = 0
                Rotation.status = "off"
            end
            task.wait(0.5)
        end
    end

    -- auto hatch
    function H.want()
        return H.on and H.egg ~= nil and Rank.hatchEgg ~= nil and os.clock() >= (H.retryAt or 0)
    end
    local function inMinigame()
        for key, v in pairs(plr:GetAttributes()) do
            if v == true and string.match(key, "Open$") and (string.match(key, "Run") or string.match(key, "Escape")
                or string.match(key, "Climb") or string.match(key, "Slide") or string.match(key, "Rush") or string.match(key, "Chase")
                or string.match(key, "Roll") or string.match(key, "Delivery")) then
                return true
            end
        end
        return false
    end
    function H.step()
        if inMinigame() then
            H.status = "leave the minigame first"
            H.retryAt = os.clock() + 3
            return
        end
        local egg = eggModule and eggModule.GetEgg(H.egg)
        if egg and H.reserve > 0 and currency(egg.Currency) < H.reserve then
            H.status = "paused: below your reserve"
            H.retryAt = os.clock() + 15
            return
        end
        local ok, why = Rank.hatchEgg(H.egg)
        if not ok and string.find(tostring(why), "not found", 1, true) then -- far eggs aren't loaded yet: go there first
            for _, m in ipairs(Workspace:FindFirstChild("Eggs") and Workspace.Eggs:GetChildren() or {}) do
                if m.Name == H.egg and H.on then
                    H.status = "going to " .. H.egg
                    local pos = m:GetPivot().Position
                    pcall(function() plr:RequestStreamAroundAsync(pos, 5) end)
                    Move.hold(pos + Vector3.new(0, 5, 6))
                    task.wait(1.2)
                    ok, why = Rank.hatchEgg(H.egg)
                    if ok then
                        break
                    end
                end
            end
        end
        if ok then
            H.hatched = H.hatched + 1
            H.status = "hatching " .. H.egg
            task.wait(0.65) -- the server refuses anything faster
        else
            H.status = tostring(why)
            H.lastError = H.status
            H.retryAt = os.clock() + (string.find(H.status, "afford", 1, true) and 20 or 2)
        end
    end
    function H.leave()
        H.status = H.on and H.status or "idle"
        Move.release()
    end

    -- player esp
    local tags = {}
    local function clearTags()
        for p, gui in pairs(tags) do
            pcall(function() gui:Destroy() end)
            tags[p] = nil
        end
    end
    table.insert(undo, clearTags)
    local holder = type(gethui) == "function" and gethui() or game:GetService("CoreGui")
    local function esp()
        if not V.esp then
            clearTags()
            return
        end
        local root = getRoot()
        for p, gui in pairs(tags) do
            if not p.Parent then
                gui:Destroy()
                tags[p] = nil
            end
        end
        for _, p in ipairs(Players:GetPlayers()) do
            local char = p ~= plr and p.Character
            local head = char and (char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart") or char.PrimaryPart)
            if head then
                local gui = tags[p]
                if not gui then
                    gui = Instance.new("BillboardGui")
                    gui.AlwaysOnTop, gui.Size, gui.StudsOffset = true, UDim2.fromOffset(180, 32), Vector3.new(0, 3, 0)
                    local label = Instance.new("TextLabel")
                    label.Name, label.Size, label.BackgroundTransparency = "T", UDim2.fromScale(1, 1), 1
                    label.TextColor3, label.TextStrokeTransparency = Color3.fromRGB(120, 220, 255), 0.3
                    label.Font, label.TextSize = Enum.Font.GothamBold, 13
                    label.Parent = gui
                    gui.Parent = holder
                    tags[p] = gui
                end
                gui.Adornee = head
                gui.T.Text = string.format("%s\n%d studs", p.DisplayName, root and (head.Position - root.Position).Magnitude or 0)
            end
        end
    end

    -- camera and light
    local before
    local function view()
        local cam, lighting = Workspace.CurrentCamera, game:GetService("Lighting")
        before = before or { fov = cam.FieldOfView, zoom = plr.CameraMaxZoomDistance, bright = lighting.Brightness, clock = lighting.ClockTime,
            fog = lighting.FogEnd, ambient = lighting.OutdoorAmbient }
        if V.fovOn then
            cam.FieldOfView, V.fovSet = V.fov, true
        elseif V.fovSet then
            cam.FieldOfView, V.fovSet = before.fov, false
        end
        if V.zoom then
            plr.CameraMaxZoomDistance, V.zoomSet = 1000, true
        elseif V.zoomSet then
            plr.CameraMaxZoomDistance, V.zoomSet = before.zoom, false
        end
        if V.bright then
            lighting.Brightness, lighting.ClockTime, lighting.FogEnd, lighting.OutdoorAmbient = 2, 14, 1e6, Color3.new(1, 1, 1)
            V.brightSet = true
        elseif V.brightSet then
            lighting.Brightness, lighting.ClockTime, lighting.FogEnd, lighting.OutdoorAmbient = before.bright, before.clock, before.fog, before.ambient
            V.brightSet = false
        end
    end
    table.insert(undo, function()
        V.fovOn, V.zoom, V.bright = false, false, false
        view()
    end)

    connect(UserInputService.InputBegan, function(input, typing)
        if V.clickTp and not typing and input.UserInputType == Enum.UserInputType.MouseButton1
            and UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) and Sched.name == "idle" then
            local hit = plr:GetMouse().Hit
            if hit then
                Misc.go(hit.Position + Vector3.new(0, 4, 0))
            end
        end
    end)

    -- players
    function Exploits.playerNames()
        local out = {}
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= plr then
                table.insert(out, p.Name)
            end
        end
        table.sort(out)
        table.insert(out, 1, "Pick one")
        return out
    end
    function Exploits.goTo(name)
        local p = Players:FindFirstChild(name)
        local r = p and p.Character and p.Character:FindFirstChild("HumanoidRootPart")
        if r then
            Misc.go(r.Position + Vector3.new(0, 3, 4))
        end
    end
    function Exploits.watch(name)
        local p = name and Players:FindFirstChild(name)
        local hum = p and p.Character and p.Character:FindFirstChildWhichIsA("Humanoid") or getHumanoid()
        if hum then
            Workspace.CurrentCamera.CameraSubject = hum
        end
    end
    table.insert(undo, function() Exploits.watch(nil) end)

    -- servers
    local teleport = game:GetService("TeleportService")
    function Exploits.rejoin()
        pcall(function() teleport:TeleportToPlaceInstance(game.PlaceId, game.JobId, plr) end)
    end
    function Exploits.hop(smallest)
        local ok, body = pcall(function()
            return game:HttpGet("https://games.roblox.com/v1/games/" .. game.PlaceId .. "/servers/Public?sortOrder=Asc&excludeFullGames=true&limit=100")
        end)
        local good, data = pcall(function() return HttpService:JSONDecode(body) end)
        local list = {}
        for _, s in ipairs(ok and good and type(data.data) == "table" and data.data or {}) do
            if s.id ~= game.JobId and (s.playing or 0) < (s.maxPlayers or 0) then
                table.insert(list, s)
            end
        end
        if #list == 0 then
            return false
        end
        table.sort(list, function(a, b) return (a.playing or 0) < (b.playing or 0) end)
        local pick = smallest and list[1] or list[math.random(1, #list)]
        pcall(function() teleport:TeleportToPlaceInstance(game.PlaceId, pick.id, plr) end)
        return true
    end

    -- more free claims, same loop as the ones in Misc
    Misc.claims.offline = { every = 600, run = function()
        local r = ServerFunctions and ServerFunctions:FindFirstChild("RequestOfflineEarnings")
        local ok, res = invoke(r, "Get")
        local pending = ok and type(res) == "table" and (res.Report or res.Pending or res.Snapshot or res)
        if type(pending) == "table" and pending.Id then
            ok, res = invoke(r, "Claim", pending.Id)
            if ok and type(res) == "table" and res.Success then
                X.claimed, X.lastClaim = X.claimed + 1, "Offline Earnings"
            end
        end
    end }
    Misc.claims.present = { every = 900, run = function()
        local ok, res = invoke(ServerFunctions and ServerFunctions:FindFirstChild("RequestAdventCalendar"), "ClaimPresent")
        if ok and type(res) == "table" and res.Success then
            X.claimed, X.lastClaim = X.claimed + 1, "Advent present"
        end
    end }

    -- next area as soon as the coins are there
    local lastBuy = 0
    local function buyArea()
        if not V.areas or os.clock() - lastBuy < 10 then
            return
        end
        lastBuy = os.clock()
        Rank.refresh(30)
        local owned = R.data and R.data.Zones
        local event = ServerEvents and ServerEvents:FindFirstChild("RequestTeleport")
        if type(owned) ~= "table" or not event then
            return
        end
        local key, best
        for name, a in pairs(serverModule("TeleportConfig") or {}) do
            local zone = a.ZoneDependency
            if not a.World and not a.RequiredGamepass and zone ~= "" and owned[zone] ~= true and owned[name] ~= true
                and (not best or a.Price < best) then
                key, best = name, a.Price
            end
        end
        if key and currency("Currency1") >= best then
            event:FireServer("Purchase", key)
            R.lastRefresh = -math.huge
            V.lastArea = key
        end
    end

    -- income
    local first
    local function short(n)
        for _, u in ipairs({ { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } }) do
            if math.abs(n) >= u[1] then
                return string.format("%.2f%s", n / u[1], u[2])
            end
        end
        return string.format("%d", n)
    end
    function Exploits.income()
        first = first or { at = os.clock(), coins = currency("Currency1"), gems = currency("Currency2"), canes = currency("ChristmasCurrency") }
        local hours = math.max(os.clock() - first.at, 60) / 3600
        local function line(name, key, was)
            local gain = currency(key) - was
            return string.format("%s: %s (%s per hour)", name, short(gain), short(gain / hours))
        end
        return line("Coins", "Currency1", first.coins), line("Diamonds", "Currency2", first.gems),
            line("Candycanes", "ChristmasCurrency", first.canes), "Huges found: " .. Alerts.count
    end

    -- after a rejoin: load again and go on where we stopped
    local RESUME = "DigSiteAuto/resume.json"
    local queued, lastSave = false, 0
    local queue = queue_on_teleport or queueonteleport or (syn and syn.queue_on_teleport)
    function remember()
        if not X.rejoin or os.clock() - lastSave < 5 then
            return
        end
        lastSave = os.clock()
        if not queued and queue then
            queued = true
            queue('if not game:IsLoaded() then game.Loaded:Wait() end task.wait(12) if isfile and isfile("DigSiteAuto/digsite_auto.lua") then loadstring(readfile("DigSiteAuto/digsite_auto.lua"))() else loadstring(game:HttpGet("' .. CFG.SOURCE .. '"))() end')
        end
        local picks = {}
        for name, on in pairs(Rotation.picks) do
            if on then
                table.insert(picks, name)
            end
        end
        local name = env.DigSiteAutoDebug.current()
        local d = name and Rotation.list[name]
        writefile(RESUME, HttpService:JSONEncode({
            at = os.time(), rotation = Rotation.on, picks = picks, runs = Rotation.runs, mini = d and d.tbl and d.tbl[d.key] and name or nil,
        }))
    end
    function Exploits.resume() -- only right after a rejoin
        local ok, was = pcall(function() return isfile(RESUME) and HttpService:JSONDecode(readfile(RESUME)) end)
        if not ok or type(was) ~= "table" or os.time() - (was.at or 0) > 240 then
            return
        end
        pcall(delfile, RESUME)
        X.rejoin = true
        if was.rotation then
            Rotation.picks, Rotation.runs = {}, was.runs or 1
            for _, name in ipairs(was.picks or {}) do
                Rotation.picks[name] = true
            end
            Rotation.clear()
            Rotation.on = true
        elseif was.mini and Rotation.list[was.mini] then
            Rotation.play(was.mini)
        end
    end

    function Exploits.start()
        Tools.start()
        task.delay(3, function()
            Exploits.resume()
            Hooks.send("status", { title = "Script started", text = "Minigame: " .. Sched.name .. "\nRotation: " .. (Rotation.on and "on" or "off") })
        end)
        task.spawn(Rotation.loop)
        task.spawn(function()
            while S.running do
                X.offline, X.present = V.offline, V.present
                local ok, err = pcall(esp)
                V.espError = not ok and tostring(err) or nil
                pcall(remember)
                pcall(view)
                pcall(buyArea)
                task.wait(0.4)
            end
        end)
    end
    function Exploits.stop()
        Tools.stop()
        pcall(function() -- switched off by hand: nothing to resume
            if isfile("DigSiteAuto/resume.json") then
                delfile("DigSiteAuto/resume.json")
            end
        end)
        for _, fn in ipairs(undo) do
            pcall(fn)
        end
    end
end

---------------------------------------------------------------------------
-- WindUI menu
---------------------------------------------------------------------------
local WindUI
do
    local ok, res = pcall(function()
        return loadstring(game:HttpGet(CFG.WINDUI))()
    end)
    if ok and type(res) == "table" and res.CreateWindow then
        WindUI = res
    else
        S.running = false
        for _, c in ipairs(conns) do
            c:Disconnect()
        end
        notice("WindUI failed to load: " .. tostring(res))
        return
    end
end

local Window = WindUI:CreateWindow({
    Title = "DigSite Auto",
    Author = "Pet Multiverse",
    Icon = "pickaxe",
    Folder = CFG.FOLDER,
    Size = UDim2.fromOffset(640, 460),
    SideBarWidth = 170,
    Theme = "Dark",
    ToggleKey = Enum.KeyCode.Insert,
    OpenButton = { Enabled = false },
})

-- small button while the menu is minimized: click opens it again, drag moves it
do
    local gui = Instance.new("ScreenGui")
    gui.Name, gui.ResetOnSpawn, gui.IgnoreGuiInset, gui.DisplayOrder, gui.Enabled = "DigSiteReopen", false, true, 95, false
    local button = Instance.new("TextButton")
    button.Name, button.AutoButtonColor, button.Text = "Open", true, "DigSite Auto"
    button.Size, button.Position, button.AnchorPoint = UDim2.fromOffset(132, 38), UDim2.new(0.5, 0, 0, 56), Vector2.new(0.5, 0)
    button.BackgroundColor3, button.TextColor3 = Color3.fromRGB(18, 18, 22), Color3.fromRGB(240, 240, 240)
    button.Font, button.TextSize, button.BorderSizePixel = Enum.Font.GothamBold, 14, 0
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 12)
    corner.Parent = button
    local line = Instance.new("UIStroke")
    line.Thickness, line.Color, line.ApplyStrokeMode = 2, Color3.fromRGB(90, 140, 255), Enum.ApplyStrokeMode.Border
    line.Parent = button
    button.Parent = gui
    gui.Parent = type(gethui) == "function" and gethui() or game:GetService("CoreGui")

    local function press(input)
        return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
    end
    local from, base, moved
    connect(button.InputBegan, function(input)
        if press(input) then
            from, base, moved = input.Position, button.Position, false
        end
    end)
    connect(UserInputService.InputChanged, function(input)
        if from and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local d = input.Position - from
            if moved or d.Magnitude > 6 then
                moved = true
                button.Position = UDim2.new(base.X.Scale, base.X.Offset + d.X, base.Y.Scale, base.Y.Offset + d.Y)
            end
        end
    end)
    connect(UserInputService.InputEnded, function(input)
        if press(input) then
            from = nil
        end
    end)
    connect(button.Activated, function()
        if not moved then
            Window:Open()
        end
    end)
    Window:OnClose(function() gui.Enabled = S.running end)
    Window:OnOpen(function() gui.Enabled = false end)
    env.DigSiteReopen = gui
end

-- every saved control registers here: flag -> { get, set, action }
local Saved = {}

local function addTab(title, icon)
    return Window:Tab({ Title = title, Icon = icon })
end

-- action = true: starts doing something, so it is never switched on at launch
local function addToggle(tab, title, flag, tbl, key, action, desc)
    local toggle = tab:Toggle({
        Title = title,
        Desc = desc,
        Value = tbl[key] == true,
        Callback = function(v)
            tbl[key] = v == true
        end,
    })
    Saved[flag] = {
        action = action,
        get = function() return tbl[key] end,
        set = function(v)
            tbl[key] = v == true
            toggle:Set(v == true)
        end,
    }
    return toggle
end

-- multi-select, everything on by default. onChange gets { [option] = bool }
local function addMultiDropdown(tab, title, flag, options, onChange)
    local selected = {}
    for _, opt in ipairs(options) do
        selected[opt] = true
    end
    local dd = tab:Dropdown({
        Title = title,
        Values = options,
        Value = table.clone(options),
        Multi = true,
        AllowNone = true,
        Callback = function(list)
            for _, opt in ipairs(options) do
                selected[opt] = table.find(list, opt) ~= nil
            end
            onChange(selected)
        end,
    })
    Saved[flag] = {
        get = function() return selected end,
        set = function(map)
            if type(map) ~= "table" then
                return
            end
            local list = {}
            for _, opt in ipairs(options) do
                if map[opt] ~= false then -- options added by a game update stay on
                    table.insert(list, opt)
                end
            end
            dd:Select(list)
        end,
    }
end

-- options + label -> key map for upgrade tables
local function upgradeOptions(keys, defs)
    local options, toKey = {}, {}
    for _, key in ipairs(keys) do
        local label = tostring(defs[key] and (defs[key].Title or defs[key].CardName) or key)
        if toKey[label] then
            label = label .. " (" .. key .. ")"
        end
        table.insert(options, label)
        toKey[label] = key
    end
    return options, toKey
end

local function mapSelection(selected, toKey)
    local out = {}
    for label, on in pairs(selected) do
        out[toKey[label]] = on
    end
    return out
end

-- live text: fn returns the lines, the updater only touches the UI when they change
local infos = {}
local function addInfo(tab, title, fn)
    table.insert(infos, { el = tab:Paragraph({ Title = title, Desc = "-" }), fn = fn, last = "-" })
end

local function fmtTime(sec)
    sec = math.max(0, math.floor(sec))
    return string.format("%d:%02d:%02d", sec // 3600, sec % 3600 // 60, sec % 60)
end
local startedAt = os.clock()

local statusTab = addTab("Status", "activity")
do
    local tab = statusTab
    addInfo(tab, "Now", function()
        return "Running: " .. Sched.name, "Uptime: " .. fmtTime(os.clock() - startedAt)
    end)
    addInfo(tab, "Features", function()
        return "Mining: " .. S.status .. " | " .. S.lastAction,
            "Fishing: " .. F.status .. " | " .. F.lastAction,
            "Rank: " .. R.status .. " | " .. R.lastAction,
            "Chests: " .. C.lastAction,
            "Minigame: " .. Sched.name
    end)
    local slider = tab:Slider({
        Title = "Turn length (minutes)",
        Desc = "How long each endless job runs when several are on",
        Step = 1,
        Value = { Min = 1, Max = 30, Default = 3 },
        Callback = function(v)
            Sched.slice = (tonumber(v) or 3) * 60
        end,
    })
    Saved.sched_slice = {
        get = function() return Sched.slice / 60 end,
        set = function(v) slider:Set(tonumber(v) or 3) end,
    }
end

do -- mining
    local tab = addTab("Mining", "pickaxe")
    if not Mine.available then
        tab:Paragraph({ Title = "Disabled", Desc = "Dig site modules not found" })
    else
        tab:Section({ Title = "Auto Mining" })
        addToggle(tab, "Auto Mine", "dig_automine", S, "autoMine", true)
        addMultiDropdown(tab, "Target Ores", "dig_ores", table.clone(cfg.OreOrder), function(sel)
            S.ores = sel
        end)
        addToggle(tab, "Buried Chests", "dig_chests", S, "breakChest")
        addMultiDropdown(tab, "Which Buried Chests", "dig_chestpick", table.clone(Mine.chestList), function(sel)
            S.digChests = sel
        end)
        local focus = tab:Dropdown({
            Title = "Go for", Desc = "Rarest first stays in the deepest layer you picked. Balanced switches between everything you picked",
            Values = { "Rarest first", "Balanced" }, Value = S.focus,
            Callback = function(v) S.focus = type(v) == "table" and (v.Title or v[1]) or v end,
        })
        Saved.dig_focus = { get = function() return S.focus end, set = function(v)
            if v == "Rarest first" or v == "Balanced" then
                focus:Select(v)
            end
        end }
        addToggle(tab, "Dig to find them", "dig_fallback", S, "digFallback", false,
            "Digs a shaft to the right layer and tunnels there. Off = only takes what is already visible")
        addInfo(tab, "Plan", function()
            local got = {}
            for _, name in ipairs(cfg.OreOrder) do
                table.insert(got, name .. " " .. (S.gotOre[name] or 0))
            end
            for _, name in ipairs(Mine.chestList) do
                if S.gotOre[name] then
                    table.insert(got, name .. " " .. S.gotOre[name])
                end
            end
            return S.plan, "This session: " .. table.concat(got, " | "), "Fresh site in " .. Mine.clock(Mine.resetIn())
        end)
        tab:Section({ Title = "Progression" })
        addToggle(tab, "Auto Buy Next Pickaxe", "dig_autobuy", S, "autoBuy", true, "Collects its ores first, a stronger pickaxe makes deep ores many times faster")
        addToggle(tab, "Auto Upgrade", "dig_autoupgrade", S, "autoUpgrade", true)
        local options, toKey = upgradeOptions(cfg.UpgradeOrder, cfg.Upgrades)
        addMultiDropdown(tab, "Upgrades to Buy", "dig_upgrades", options, function(sel)
            S.upgrades = mapSelection(sel, toKey)
        end)
        addInfo(tab, "Status", function()
            local totals, parts = Mine.oreTotals(), {}
            for _, ore in ipairs(cfg.OreOrder) do
                table.insert(parts, ore .. " " .. tostring(totals[ore] or 0))
            end
            local pick, nextLine = "Pickaxe: -", "Next: -"
            if S.snap then
                pick = "Pickaxe: " .. tostring(S.snap.Pickaxe or "-")
                local nxt = Mine.nextPickaxe()
                nextLine = "Next: MAX"
                if nxt then
                    local _, _, cost = Mine.pickaxeMissing(nxt)
                    local need = {}
                    for _, ore in ipairs(cfg.OreOrder) do
                        if cost[ore] then
                            table.insert(need, string.format("%s %s/%s", ore, tostring(totals[ore] or 0), tostring(cost[ore])))
                        end
                    end
                    nextLine = string.format("Next: %s (%s)", nxt, table.concat(need, ", "))
                end
            end
            return S.status .. (S.inSite and " (in site)" or " (outside)"),
                string.format("Broken: %d | Ores: %d | Chests: %d", S.blocksBroken, S.oresFound, S.chestsOpened),
                pick, nextLine, table.concat(parts, " | ")
        end)
    end
end

do -- fishing
    local tab = addTab("Fishing", "fish")
    if not Fish.available then
        tab:Paragraph({ Title = "Disabled", Desc = "Fishing modules not found" })
    else
        tab:Section({ Title = "Auto Fishing" })
        addToggle(tab, "Auto Fish", "fish_autofish", F, "autoFish", true)
        addToggle(tab, "Fish at Hot Spots", "fish_hotspot", F, "useHotspot")
        tab:Section({ Title = "Upgrades" })
        addToggle(tab, "Auto Upgrade Fishing", "fish_autoupgrade", F, "autoUpgrade", true)
        local keys = {}
        for key in pairs(fishCfg.Upgrades or {}) do
            table.insert(keys, key)
        end
        table.sort(keys)
        local options, toKey = upgradeOptions(keys, fishCfg.Upgrades or {})
        addMultiDropdown(tab, "Fishing Upgrades", "fish_upgrades", options, function(sel)
            F.upgrades = mapSelection(sel, toKey)
        end)
        addInfo(tab, "Status", function()
            local parts = {}
            for _, key in ipairs(keys) do
                table.insert(parts, string.format("%s %s/%s", key,
                    tostring(plr:GetAttribute("FishingUpgrade_" .. key) or 0), tostring(fishCfg.Upgrades[key].MaxLevel or "?")))
            end
            return F.status .. " | " .. F.lastAction,
                string.format("Catches: %d | Fails: %d", F.catches, F.fails),
                string.format("Clownfish: %s | Hot spot: %s", tostring(currency("FishingCurrency")), F.hotSpotPos and "up" or "none"),
                table.concat(parts, " | ")
        end)
    end
end

do -- rank
    local tab = addTab("Rank", "trophy")
    tab:Section({ Title = "Rank Automation" })
    addToggle(tab, "Auto Quests", "rank_autoquests", R, "autoQuests", true)
    addToggle(tab, "Do hatch quests too", "rank_hatch", R, "hatch", false, "Hatches your best egg. Prison Eggs are 4.5M Coins each, so 360 of them is over 1B")
    local reserve = tab:Slider({
        Title = "Keep at least (million Coins)", Desc = "Hatch quests stop below this", Step = 10, Value = { Min = 0, Max = 5000, Default = 0 },
        Callback = function(v) R.reserve = (tonumber(v) or 0) * 1e6 end,
    })
    Saved.rank_reserve = { get = function() return R.reserve / 1e6 end, set = function(v) reserve:Set(tonumber(v) or 0) end }
    addToggle(tab, "Do Inverted and Chroma quests", "rank_machines", R, "machines", false,
        "Uses the plain egg pets you have the most of, 500 Diamonds each. Never Huge, exclusive or event pets")
    addToggle(tab, "Craft missing potions", "rank_craft", R, "craft", false, "Makes the potion tier a quest wants out of lower ones. Costs Diamonds")
    addToggle(tab, "Auto Claim + Rank Up", "rank_autoclaim", R, "autoClaim", true)
    addInfo(tab, "Status", function()
        local rk = rankSettings and rankSettings[R.rank]
        return R.status .. " | " .. R.lastAction, Rank.bestText(),
            string.format("Rank %d %s | Claimed %d/%d", R.rank, tostring(rk and rk.RankName or "?"), R.claimed, R.totalRewards),
            string.format("Stars %d/%d | Claims %d | Quests done %d", R.stars, R.totalStars, R.claims, R.questsDone)
    end)
    addInfo(tab, "Quests", function()
        local lines = {}
        for _, q in ipairs(R.quests) do
            local t = tostring(q.Type or q.Id)
            local eta = math.ceil(Rank.eta(q))
            table.insert(lines, string.format("%s %s/%s | %s stars | %s", t, tostring(q.Progress or 0), tostring(q.Target or 0), tostring(q.StarValue or "?"),
                not Rank.can(t) and "off" or (R.skip[t] or 0) > os.clock() and "retry soon" or eta <= 0 and "done"
                    or eta < 90 and "about " .. eta .. "s" or "about " .. math.ceil(eta / 60) .. " min"))
        end
        return #lines > 0 and table.concat(lines, "\n") or "-"
    end)
end

do -- chests + wheel
    local tab = addTab("Chests", "gift")
    tab:Section({ Title = "Chests" })
    addToggle(tab, "Claim Free Chests", "chest_free", C, "freeChests", true, "Group, VIP and Enchants, whenever they are ready")
    addToggle(tab, "Open Key Chests", "chest_keys", C, "openKeys", true)
    pcall(Chest.refresh)
    local function chestPicker(title, flag, ids, key)
        if #ids == 0 then
            return
        end
        local labels, toKey = {}, {}
        for _, id in ipairs(ids) do
            local label = string.gsub(string.gsub(id, "(%l)(%u)", "%1 %2"), "^Free ", "")
            label = string.find(label, "Chest") and label or label .. " Chest"
            table.insert(labels, label)
            toKey[label] = id
        end
        addMultiDropdown(tab, title, flag, labels, function(sel)
            C[key] = mapSelection(sel, toKey)
            C.nextKeys = 0
        end)
    end
    chestPicker("Which Free Chests", "chest_freepick", Chest.freeIds(), "freePick")
    chestPicker("Which Key Chests", "chest_keypick", Chest.keyChestIds(), "keyPick")
    tab:Section({ Title = "Spin Wheel" })
    local wheelIds, wheelNames = {}, { "Any" }
    for _, w in ipairs(Chest.wheelList()) do
        wheelIds[w[1]] = w[2]
        table.insert(wheelNames, w[1])
    end
    local wheelPick = tab:Dropdown({
        Title = "Wheel", Values = wheelNames, Value = "Any",
        Callback = function(v)
            v = type(v) == "table" and (v.Title or v[1]) or v
            C.wheel = wheelIds[v]
            C.nextSpin = 0
        end,
    })
    Saved.wheel_pick = {
        get = function()
            for name, id in pairs(wheelIds) do
                if id == C.wheel then
                    return name
                end
            end
            return "Any"
        end,
        set = function(v)
            if v == "Any" or wheelIds[v] then
                wheelPick:Select(v)
            end
        end,
    }
    addToggle(tab, "Auto Spin", "wheel_auto", C, "autoSpin", true, "Uses your tickets and grabs the daily free one")
    addToggle(tab, "Fast Spin", "wheel_fast", C, "fastSpin", false, "No wheel animation, as fast as the server takes it")
    addInfo(tab, "Status", function()
        return "Keys: " .. C.keysText, string.format("Opened: %d | Spins: %d | Tickets left: %s", C.opened, C.spins, tostring(C.ticketsLeft)),
            "Last prize: " .. C.lastPrize, "Last: " .. C.lastAction
    end)
end

do -- minigames: pick one per world, its controls appear below
    local tab = addTab("Minigames", "gamepad-2")
    local NONE = "None"
    local X = E
    local LIST_

    local NAMES = { Currency1 = "Coins", Currency2 = "Diamonds", ChristmasCurrency = "Candycanes" }
    local function pretty(text)
        text = string.gsub(text, "%w+", NAMES)
        return #text > 90 and string.sub(text, 1, 90) .. "..." or text
    end

    -- keeps an option in the config without a permanent control
    local function keep(flag, tbl, key)
        Saved[flag] = { get = function() return tbl[key] end, set = function(v) tbl[key] = v end }
    end
    keep("corn_gems", M, "collectGems")
    keep("tomb_rubies", T, "collectRubies")
    keep("tomb_chests", T, "collectChests")
    keep("tomb_stophuge", T, "stopOnHuge")
    keep("express_canes", X, "collectRubies")
    keep("express_gifts", X, "collectChests")
    keep("cart_minutes", K, "minutes")
    keep("lava_fly", S, "lavaFly")
    keep("lava_speed", S, "lavaSpeed")
    keep("mini_magnet", S, "magnet")
    keep("mini_reach", S, "magnetReach")
    keep("mini_nohit", S, "noHit")

    local function toggleOption(title, tbl, key)
        return function(add)
            add(tab:Toggle({ Title = title, Value = tbl[key] == true, Callback = function(v) tbl[key] = v == true end }))
        end
    end
    local function sliderOption(title, desc, tbl, key, min, max)
        return function(add)
            add(tab:Slider({
                Title = title, Desc = desc, Step = 1, Value = { Min = min, Max = max, Default = tbl[key] },
                Callback = function(v) tbl[key] = tonumber(v) or tbl[key] end,
            }))
        end
    end
    local MAGNET = {
        toggleOption("Item Magnet", S, "magnet"),
        sliderOption("Magnet reach", "The game's own reach is 5.5. 12 is a good middle", S, "magnetReach", 6, 18),
    }
    Hooks.icon = function(name) -- the minigame's own Huge as picture
        return LIST_[name] and Huges.describe(LIST_[name].huge).image
    end
    local function runnerInfo(t, what, extra)
        return function()
            return t.status .. " | Huge odds: " .. t.hugeText,
                string.format("Dist %.0f | Hits %d | %s %d | %s %d", t.distance, t.hits, what, t.rubies, extra, t.chests),
                string.format("Runs %d | Paid %d | Huge %d", t.runs, t.paid, t.huge), "Last: " .. pretty(t.lastReward)
        end
    end
    local function bot(name)
        local b = Arcade[name]
        return b and {
            bot = b, tbl = b, key = "on", at = b.spec.portal.at,
            info = function()
                return b.status .. (b.status == "playing" and " | " .. b.info or ""),
                    string.format("Runs %d | Paid %d | Huge %d", b.runs, b.paid, b.huge), "Last: " .. pretty(b.last)
            end,
        } or {}
    end

    -- pace = true: uses the human pace slider
    LIST_ = {
        ["Penguin Slide"] = { huge = "Huge Penguin", pace = true, options = MAGNET, def = bot("Penguin Slide") },
        ["Tomb Escape"] = {
            huge = "Huge Sphinx", pace = true,
            def = Tomb.available and { tbl = T, key = "on", at = CFG.PORTAL_TOMB.at, info = runnerInfo(T, "Rubies", "Chests") } or {},
            options = {
                toggleOption("Collect Rubies", T, "collectRubies"), toggleOption("Collect Chests", T, "collectChests"),
                toggleOption("Stop when a Huge drops", T, "stopOnHuge"), toggleOption("Hit Protection", S, "noHit"),
            },
        },
        ["Lava Climb"] = {
            huge = "Huge Magma Dragon", pace = true, def = bot("Lava Climb"),
            options = {
                toggleOption("Fly up (all Embers, dives into the lava at 1 in 50)", S, "lavaFly"),
                sliderOption("Fly speed", "The server allows 20. 16 gets there in about 4.5 minutes", S, "lavaSpeed", 8, 19),
            },
        },
        ["Minecart"] = {
            huge = "Huge Bat",
            def = Cart.available and {
                tbl = K, key = "on", at = CFG.PORTAL_CART.at,
                info = function()
                    return K.status, string.format("Runs %d | Crashes %d | Best piece %d | Loot %d", K.runs, K.crashes, K.best, K.bags),
                        "Last crash: " .. tostring(K.lastCrash or "-")
                end,
            } or {},
            options = {
                function(add)
                    add(tab:Slider({
                        Title = "Ride length (minutes)",
                        Desc = "Loot is paid out on the way. Only Rainbow bags have the Huge, they start after about 4 minutes, so long rides win",
                        Step = 1,
                        Value = { Min = 1, Max = 180, Default = K.minutes },
                        Callback = function(v) K.minutes = tonumber(v) or 60 end,
                    }))
                end,
            },
        },
        ["Corn Maze"] = {
            huge = "Huge Farmer Fox",
            def = Corn.available and {
                tbl = M, key = "on", at = CFG.PORTAL_CORN.at,
                info = function() return M.status, "Escapes: " .. M.runs end,
            } or {},
            options = { toggleOption("Collect all Diamonds first (slower, worse Huge odds)", M, "collectGems") },
        },
        ["Mine Site"] = {
            huge = "Huge Archaeologist Cat",
            def = Mine.available and {
                tbl = S, key = "autoMine", at = CFG.PORTAL_MINE.at, flag = "dig_automine",
                info = function()
                    return S.status .. " | " .. S.lastAction,
                        string.format("Blocks %d | Ores %d | Buried Chests %d", S.blocksBroken, S.oresFound, S.chestsOpened),
                        "Ores, pickaxes and upgrades: Mining tab"
                end,
            } or {},
        },
        ["Carnival"] = {
            huge = "Huge Carnival Master",
            def = {
                tbl = A, key = "on", at = CFG.PORTAL_CARN.at,
                info = function()
                    return A.status, string.format("Games %d | Wins %d | Best %d", A.games, A.wins, A.best), "Last: " .. tostring(A.last or "-")
                end,
            },
        },
        ["Vine Rush"] = { huge = "Huge Tiki Overlord", pace = true, options = MAGNET, def = bot("Vine Rush") },
        ["Pet Crush"] = { huge = "Huge Gummy Bear", pace = true, def = bot("Pet Crush"), note = "Plans every level before the first swap, aims for 3 stars" },
        ["Cop Chase"] = { huge = "Huge Robber Hydra", pace = true, def = bot("Cop Chase"), note = "The game allows 75 chases a day" },
        ["Snowball Roll"] = { huge = "Huge Festive Owl", pace = true, def = bot("Snowball Roll") },
        ["Express Run"] = {
            huge = "Huge Polar Bear", pace = true,
            def = Express.available and {
                tbl = X, key = "on", at = CFG.PORTAL_EXPRESS.at, info = runnerInfo(X, "Candycanes", "Gifts"),
            } or {},
            options = {
                toggleOption("Collect Candycanes", X, "collectRubies"), toggleOption("Collect Gifts", X, "collectChests"),
                toggleOption("Stop when a Huge drops", X, "stopOnHuge"), toggleOption("Hit Protection", S, "noHit"),
            },
        },
        ["Santa's Delivery"] = { huge = "Huge Rudolf", pace = true, def = bot("Santa's Delivery") },
    }
    local LIST = LIST_
    local NORMAL = {
        NONE, "Penguin Slide", "Tomb Escape", "Lava Climb", "Minecart", "Corn Maze", "Mine Site", "Carnival", "Pet Crush", "Vine Rush", "Cop Chase",
    }
    local XMAS = { NONE, "Snowball Roll", "Express Run", "Santa's Delivery" }

    local miniToggle
    local dynamic, current, dropdowns, quiet = {}, nil, {}, false

    local function stopAll()
        for _, item in pairs(LIST) do
            local d = item.def
            if d.tbl and d.tbl[d.key] then
                d.tbl[d.key] = false
                if d.flag and Saved[d.flag] then
                    Saved[d.flag].set(false)
                end
            end
        end
    end
    local function clear()
        for _, el in ipairs(dynamic) do
            for i = #infos, 1, -1 do
                if infos[i].el == el then
                    table.remove(infos, i)
                end
            end
            pcall(function() el:Destroy() end)
        end
        dynamic = {}
    end
    local function add(el)
        table.insert(dynamic, el)
        return el
    end

    local function show(name)
        if name == current then
            return
        end
        current = name
        if name ~= nil then
            Rotation.on = false
        end
        stopAll()
        clear()
        local item = LIST[name]
        if not item then
            return
        end
        local d = item.def
        local info = Huges.describe(item.huge)
        add(tab:Paragraph({ Title = item.huge, Desc = info.text, Image = info.image, ImageSize = 64 }))
        if not d.tbl then
            add(tab:Paragraph({ Title = "Not available", Desc = "This minigame's client wasn't found in the game" }))
            return
        end
        miniToggle = add(tab:Toggle({
            Title = "Auto " .. name,
            Desc = item.note,
            Value = false,
            Callback = function(v)
                d.tbl[d.key] = v == true
                if d.flag and Saved[d.flag] and quiet == false then
                    quiet = true
                    Saved[d.flag].set(v == true)
                    quiet = false
                end
            end,
        }))
        for _, option in ipairs(item.options or {}) do
            option(add)
        end
        add(tab:Button({
            Title = "Teleport to " .. name,
            Icon = "map-pin",
            Callback = function()
                task.spawn(function()
                    Move.to(d.at + Vector3.new(0, 3, 20))
                    task.wait(0.4)
                    Move.release()
                end)
            end,
        }))
        addInfo(tab, name .. " Status", d.info)
        add(infos[#infos].el)
    end

    local slider = tab:Slider({
        Title = "Human pace",
        Desc = "10 = best rewards. Lower = slower reactions, mistakes and longer breaks",
        Step = 1,
        Value = { Min = 1, Max = 10, Default = S.pace },
        Callback = function(v)
            S.pace = tonumber(v) or 10
        end,
    })
    Saved.arcade_pace = {
        get = function() return S.pace end,
        set = function(v) slider:Set(tonumber(v) or 10) end,
    }

    local function world(title, icon, options, other)
        dropdowns[title] = tab:Dropdown({
            Title = title,
            Values = options,
            Value = NONE,
            Callback = function(v)
                v = type(v) == "table" and (v.Title or v[1]) or v
                if quiet == title or v == nil then
                    return
                end
                if v == NONE then
                    if current and table.find(options, current) then
                        show(nil)
                    end
                    return
                end
                if dropdowns[other] then -- only one minigame at a time
                    quiet = other
                    pcall(function() dropdowns[other]:Select(NONE) end)
                    quiet = false
                end
                show(v)
            end,
        })
    end
    world("Normal World", "globe", NORMAL, "Christmas World")
    world("Christmas World", "snowflake", XMAS, "Normal World")
    Rotation.list = {}
    for name, item in pairs(LIST) do
        Rotation.list[name] = item.def
    end
    Rotation.clear = function() -- the dropdowns and the rotation never fight over the character
        for _, d in pairs(dropdowns) do
            pcall(function() d:Select(NONE) end)
        end
        show(nil)
        stopAll()
    end
    Rotation.play = function(name) -- used after a rejoin
        for title, options in pairs({ ["Normal World"] = NORMAL, ["Christmas World"] = XMAS }) do
            if table.find(options, name) then
                dropdowns[title]:Select(name)
                show(name)
                miniToggle:Set(true)
            end
        end
    end
    env.DigSiteAutoDebug.drops = dropdowns
    env.DigSiteAutoDebug.current = function() return current, #dynamic end
    env.DigSiteAutoDebug.pick = function(name)
        show(name)
    end
end

do -- admin events
    local tab = addTab("Events", "party-popper")
    tab:Section({ Title = "Guess the Number" })
    addToggle(tab, "Auto Guess", "ev_guess", Z, "guess", false, "Sends your one guess in every round after a few seconds")
    local mode = tab:Dropdown({
        Title = "Pick", Desc = "Smart remembers the winning numbers and only prefers one if the rolls are uneven. Until then it's random",
        Values = { "Smart", "Random", "My number" }, Value = Z.guessMode,
        Callback = function(v) Z.guessMode = type(v) == "table" and (v.Title or v[1]) or v end,
    })
    Saved.ev_guessmode = { get = function() return Z.guessMode end, set = function(v)
        if v == "Smart" or v == "Random" or v == "My number" then
            mode:Select(v)
        end
    end }
    local own = tab:Input({
        Title = "My number", Placeholder = "7", Value = tostring(Z.guessFixed),
        Callback = function(text) Z.guessFixed = tonumber(text) or Z.guessFixed end,
    })
    Saved.ev_guessown = { get = function() return Z.guessFixed end, set = function(v)
        Z.guessFixed = tonumber(v) or Z.guessFixed
        pcall(function() own:Set(tostring(Z.guessFixed)) end)
    end }
    addInfo(tab, "Status", function()
        return Z.guessText, string.format("Rounds %d | Won %d | Winning numbers saved %d", Z.guessRounds, Z.guessWins, Tools.guessKnown())
    end)
end

do -- trading
    local tab = addTab("Trading", "handshake")
    tab:Section({ Title = "Trade Checker" })
    addToggle(tab, "Trade Checker", "tr_check", Z, "trade", false, "Shows the value of both sides during a trade and warns when they take something out")
    addToggle(tab, "Take ready back", "tr_unready", Z, "unready", false, "Un-readies you if they change the offer or you'd lose too much")
    local lose = tab:Slider({
        Title = "Warn from this loss (%)", Step = 1, Value = { Min = 1, Max = 50, Default = Z.lose },
        Callback = function(v) Z.lose = tonumber(v) or 10 end,
    })
    Saved.tr_lose = { get = function() return Z.lose end, set = function(v) lose:Set(tonumber(v) or 10) end }
    addInfo(tab, "Current Trade", function() return "You give: " .. Tools.giveText .. " | You get: " .. Tools.getText, Tools.verdict end)

    tab:Section({ Title = "Auto Lock" })
    addToggle(tab, "Lock Huges", "lock_huge", Z, "lockHuge", false, "Checks every 30 seconds. Unlock a pet in the game before you trade it, and turn this off first")
    addToggle(tab, "Lock Exclusives", "lock_ex", Z, "lockEx", false, "Single exclusive pets, not stacked ones")
    addInfo(tab, "Lock Status", function() return "Locked: " .. Z.locked, "Last: " .. Z.lockText end)
end

do -- webhooks
    local tab = addTab("Webhooks", "bell")
    local function input(title, placeholder, flag, tbl, key)
        local el = tab:Input({
            Title = title, Placeholder = placeholder, Value = tbl[key],
            Callback = function(text) tbl[key] = string.match(tostring(text or ""), "^%s*(.-)%s*$") or "" end,
        })
        Saved[flag] = {
            get = function() return tbl[key] end,
            set = function(v)
                tbl[key] = tostring(v or "")
                pcall(function() el:Set(tbl[key]) end)
            end,
        }
    end
    tab:Section({ Title = "Setup" })
    tab:Paragraph({ Title = "How to", Desc = "Discord: channel settings, Integrations, Webhooks, New Webhook, Copy URL. Save it in the Config tab, so you only paste it once" })
    input("Main Webhook", "https://discord.com/api/webhooks/...", "wh_main", Hooks, "url")
    input("Your Discord user ID", "for pings, leave empty for none", "wh_ping", Hooks, "ping")
    local every = tab:Slider({
        Title = "Report every (minutes)", Step = 5, Value = { Min = 10, Max = 240, Default = Hooks.every },
        Callback = function(v) Hooks.every = tonumber(v) or 60 end,
    })
    Saved.wh_every = { get = function() return Hooks.every end, set = function(v) every:Set(tonumber(v) or 60) end }
    tab:Button({
        Title = "Send a test",
        Callback = function()
            local n = 0
            for _, k in ipairs(Hooks.list) do
                if k.on and Hooks.send(k.key, { title = "Test: " .. k.title, text = k.desc }) then
                    n = n + 1
                end
            end
            WindUI:Notify({ Title = "Webhooks", Content = n > 0 and "Sending " .. n .. " test message(s)" or "Turn on a webhook below and enter a valid link first", Duration = 5, Icon = "bell" })
        end,
    })
    tab:Button({ Title = "Send a report now", Callback = function() Tools.report(true) end })
    addInfo(tab, "Status", function()
        return "Link: " .. (Hooks.url == "" and "not set" or Hooks.valid(Hooks.url) and "ok" or "that's not a Discord webhook link"),
            string.format("Sent %d | Failed %d | %s", Hooks.sent, Hooks.failed, Hooks.lastError)
    end)
    for _, k in ipairs(Hooks.list) do
        tab:Section({ Title = k.title })
        addToggle(tab, k.title, "wh_" .. k.key, k, "on", false, k.desc)
        input("Own link", "empty = main webhook", "wh_url_" .. k.key, k, "url")
    end
    Alerts.popup = function(text)
        WindUI:Notify({ Title = "HUGE!", Content = text, Duration = 12, Icon = "crown" })
    end
end

do -- exploits
    local tab = addTab("Exploits", "zap")

    tab:Section({ Title = "Huge Rotation" })
    tab:Paragraph({ Title = "Plays several minigames in turn", Desc = "Best Huge odds: Express Run 1 in 25, Tomb Escape and Lava Climb 1 in 50" })
    for _, name in ipairs({ "Express Run", "Tomb Escape", "Lava Climb", "Vine Rush", "Penguin Slide", "Cop Chase", "Snowball Roll",
        "Santa's Delivery", "Pet Crush", "Carnival", "Corn Maze", "Mine Site", "Minecart" }) do
        if Rotation.list[name] and Rotation.list[name].tbl then
            table.insert(Rotation.order, name)
        end
    end
    local start = {}
    for _, name in ipairs({ "Express Run", "Tomb Escape", "Lava Climb" }) do
        if table.find(Rotation.order, name) then
            Rotation.picks[name] = true
            table.insert(start, name)
        end
    end
    tab:Dropdown({
        Title = "Minigames", Values = Rotation.order, Value = start, Multi = true, AllowNone = true,
        Callback = function(list)
            local picks = {}
            for _, v in ipairs(type(list) == "table" and list or {}) do
                picks[type(v) == "table" and v.Title or v] = true
            end
            Rotation.picks = picks
        end,
    })
    tab:Slider({
        Title = "Runs before switching", Step = 1, Value = { Min = 1, Max = 10, Default = Rotation.runs },
        Callback = function(v) Rotation.runs = tonumber(v) or 1 end,
    })
    local rot = tab:Toggle({
        Title = "Start Rotation", Value = false,
        Callback = function(v)
            if v and not Rotation.on then
                Rotation.clear()
            end
            Rotation.on = v == true
        end,
    })
    task.spawn(function() -- picking a minigame by hand stops the rotation, a rejoin can start it
        while S.running do
            task.wait(0.5)
            if rot.Value ~= Rotation.on then
                pcall(function() rot:Set(Rotation.on) end)
            end
        end
    end)
    addInfo(tab, "Rotation Status", function() return Rotation.status end)

    tab:Section({ Title = "Auto Hatch" })
    local eggs = {}
    for _, m in ipairs(Workspace:FindFirstChild("Eggs") and Workspace.Eggs:GetChildren() or {}) do
        if not table.find(eggs, m.Name) then
            table.insert(eggs, m.Name)
        end
    end
    table.sort(eggs)
    table.insert(eggs, 1, "None")
    tab:Dropdown({
        Title = "Egg", Values = eggs, Value = "None",
        Callback = function(v)
            v = type(v) == "table" and (v.Title or v[1]) or v
            H.egg = v ~= "None" and v or nil
            H.retryAt = 0
        end,
    })
    addToggle(tab, "Auto Hatch", "ex_hatch", H, "on", true, "As many per hatch as you own. Turn on Remove Hatch Animation in Misc for full speed")
    tab:Input({
        Title = "Always keep", Placeholder = "e.g. 1000000",
        Callback = function(text) H.reserve = tonumber((string.gsub(tostring(text or ""), "[^%d]", ""))) or 0 end,
    })
    addInfo(tab, "Hatch Status", function() return H.status, "Hatches: " .. H.hatched end)

    tab:Section({ Title = "Income" })
    addInfo(tab, "This session", Exploits.income)
    addToggle(tab, "Auto Buy Areas", "ex_areas", V, "areas", true, "Buys the next area once you can afford it")
    addToggle(tab, "Claim Offline Earnings", "ex_offline", V, "offline", true)
    addToggle(tab, "Claim Advent Present", "ex_present", V, "present", true)

    tab:Section({ Title = "Break Aura" })
    addToggle(tab, "Break Aura", "ex_aura", Z, "aura", true, "Sends your pets at everything around you. Stand in a farming area")
    tab:Slider({ Title = "Range", Step = 5, Value = { Min = 20, Max = 150, Default = Z.auraRange }, Callback = function(v) Z.auraRange = tonumber(v) or 60 end })
    tab:Slider({ Title = "Targets at once", Step = 1, Value = { Min = 1, Max = 30, Default = Z.auraMax }, Callback = function(v) Z.auraMax = tonumber(v) or 14 end })
    addInfo(tab, "Aura Status", function() return "Attacks: " .. Z.auraHits end)

    tab:Section({ Title = "Bag Opener" })
    addToggle(tab, "Auto Open Bags", "ex_bags", Z, "bags", true, "Gift Bags, Large Gift Bags and Christmas Presents. Never storage boxes, keys or eggs")
    tab:Slider({ Title = "Keep of each", Step = 1, Value = { Min = 0, Max = 200, Default = 0 }, Callback = function(v) Z.keepBags = tonumber(v) or 0 end })
    addInfo(tab, "Bag Status", function() return "Opened: " .. Z.bagsOpened .. " | " .. Z.bagText, "Loot: " .. string.gsub((Hooks.lines(Z.loot, 6)), "[%*]+", ""):gsub("\n", ", ") end)

    tab:Section({ Title = "Timer Bar" })
    addToggle(tab, "Timer Bar", "ex_timers", Z, "timers", false, "Free spins, daily, chests, gifts and more, counting down on screen. You can drag it")

    tab:Section({ Title = "Players" })
    addToggle(tab, "Player ESP", "ex_esp", V, "esp", false, "Names and distance through walls. The game only loads players near you")
    local target = nil
    local who = tab:Dropdown({
        Title = "Player", Values = Exploits.playerNames(), Value = "Pick one", AllowNone = true,
        Callback = function(v)
            v = type(v) == "table" and (v.Title or v[1]) or v
            target = v ~= "Pick one" and v or nil
        end,
    })
    tab:Button({ Title = "Refresh list", Callback = function() who:Refresh(Exploits.playerNames()) end })
    tab:Button({ Title = "Teleport to player", Callback = function() if target then Exploits.goTo(target) end end })
    tab:Button({ Title = "Spectate player", Callback = function() if target then Exploits.watch(target) end end })
    tab:Button({ Title = "Stop spectating", Callback = function() Exploits.watch(nil) end })

    tab:Section({ Title = "Camera and World" })
    addToggle(tab, "Ctrl + Click Teleport", "ex_click", V, "clickTp", true)
    addToggle(tab, "Fullbright", "ex_bright", V, "bright", false)
    addToggle(tab, "Unlimited Zoom", "ex_zoom", V, "zoom", false)
    addToggle(tab, "Custom FOV", "ex_fov", V, "fovOn", false)
    tab:Slider({
        Title = "FOV", Step = 1, Value = { Min = 50, Max = 120, Default = V.fov },
        Callback = function(v) V.fov = tonumber(v) or 90 end,
    })
    if type(setfpscap) == "function" then
        tab:Slider({
            Title = "FPS Cap", Desc = "Low saves power when farming in the background. Lava on foot likes it high", Step = 5,
            Value = { Min = 15, Max = 240, Default = 60 },
            Callback = function(v) pcall(setfpscap, tonumber(v) or 60) end,
        })
    end

    tab:Section({ Title = "Servers" })
    tab:Button({ Title = "Rejoin this server", Callback = Exploits.rejoin })
    tab:Button({ Title = "Hop to another server", Callback = function() task.spawn(Exploits.hop, false) end })
    tab:Button({ Title = "Hop to the emptiest server", Callback = function() task.spawn(Exploits.hop, true) end })
end

do -- every Huge with picture, odds and value
    local tab = addTab("Huges", "crown")
    local cards = {}
    local note = tab:Paragraph({ Title = "All Huges", Desc = "Loading values..." })
    tab:Input({
        Title = "Search",
        Placeholder = "name or source, e.g. Lava Climb",
        Callback = function(text)
            text = string.lower(tostring(text or ""))
            for _, card in ipairs(cards) do
                local frame = card.el.ElementFrame
                if frame then
                    frame.Visible = text == "" or string.find(card.key, text, 1, true) ~= nil
                end
            end
        end,
    })
    task.spawn(function()
        local ok = Huges.load()
        local n = 0
        for _, row in ipairs(Huges.sorted()) do
            if not S.running then
                return
            end
            local info = Huges.describe(row[1])
            table.insert(cards, {
                key = string.lower(row[1] .. " " .. row[3]),
                el = tab:Paragraph({ Title = row[1], Desc = info.text, Image = info.image, ImageSize = 56 }),
            })
            n = n + 1
            if n % 4 == 0 then
                task.wait() -- no hitch while the pictures come in
            end
        end
        note:SetDesc(#cards .. " Huges, most valuable first. Odds from thepetmultiverse.com"
            .. (ok and ", values are live" or " (live values couldn't be loaded)"))
    end)
end

do -- misc
    local tab = addTab("Misc", "sparkles")
    tab:Section({ Title = "Hatching" })
    if Misc.canHatch then
        addToggle(tab, "Remove Hatch Animation", "misc_noanim", X, "noAnim", false, "Eggs open instantly")
        addToggle(tab, "Still show Huges", "misc_showhuge", X, "showHuge", false, "Keeps the animation for Huge and Supersized pets")
        addToggle(tab, "Fast Hatch", "misc_fasthatch", X, "fastHatch", false, "Shorter animation. Removing it is still a lot faster")
    else
        tab:Paragraph({ Title = "Disabled", Desc = "Egg handler not found" })
    end

    tab:Section({ Title = "Pickups" })
    addToggle(tab, "Auto Collect Orbs", "misc_orbs", X, "orbs", true, "Full pickup range, and hops to far orbs when nothing else runs")
    addToggle(tab, "Auto Collect Lootbags", "misc_bags", X, "bags", true, "Hops to bags when nothing else runs")

    tab:Section({ Title = "Auto Claim" })
    addToggle(tab, "Free Gifts", "misc_gifts", X, "gifts", true)
    addToggle(tab, "Daily Reward", "misc_daily", X, "daily", true)
    addToggle(tab, "Playtime Egg", "misc_playegg", X, "playEgg", true)
    addToggle(tab, "Season Pass (free track)", "misc_pass", X, "pass", true)
    addToggle(tab, "Advent Calendar", "misc_advent", X, "advent", true)
    addInfo(tab, "Claims", function() return "Claimed: " .. X.claimed, "Last: " .. X.lastClaim end)

    local function slider(title, flag, key, min, max)
        local s = tab:Slider({
            Title = title, Step = 1, Value = { Min = min, Max = max, Default = X[key] },
            Callback = function(v) X[key] = tonumber(v) or X[key] end,
        })
        Saved[flag] = { get = function() return X[key] end, set = function(v) s:Set(tonumber(v) or X[key]) end }
    end
    tab:Section({ Title = "Movement" })
    tab:Paragraph({ Title = "Paused while a farm runs", Desc = "Don't use speed or fly in the Snowy Yard: Snowman Builder counts strikes for it" })
    addToggle(tab, "Walk Speed", "misc_speed", X, "speedOn", true)
    slider("Speed", "misc_speedv", "speed", 16, 150)
    addToggle(tab, "Jump Power", "misc_jump", X, "jumpOn", true)
    slider("Power", "misc_jumpv", "jump", 50, 250)
    addToggle(tab, "Infinite Jump", "misc_infjump", X, "infJump", true)
    addToggle(tab, "Noclip", "misc_noclip", X, "noclip", true)
    addToggle(tab, "Fly", "misc_fly", X, "fly", true, "WASD, Space up, Ctrl down")
    slider("Fly Speed", "misc_flyv", "flySpeed", 20, 250)

    tab:Section({ Title = "Quality of Life" })
    addToggle(tab, "Anti-AFK", "misc_afk", X, "antiAfk", false, "Also stops the game from rejoining you after 17 idle minutes")
    addToggle(tab, "Auto Rejoin on kick", "misc_rejoin", X, "rejoin", false, "Starts the script again and goes on with your minigame or rotation")
    addToggle(tab, "Hide reward popups", "misc_popups", X, "popups", false)
    addToggle(tab, "Low graphics", "misc_lowgfx", X, "lowGfx", false, "No shadows, particles or trails")
    addToggle(tab, "Stop 3D rendering", "misc_no3d", X, "no3d", true, "Only the menus are drawn. For farming overnight")

    tab:Section({ Title = "Teleports" })
    local function teleporter(title, names, go)
        tab:Dropdown({
            Title = title, Values = names, Value = "Pick one", AllowNone = true,
            Callback = function(v)
                v = type(v) == "table" and (v.Title or v[1]) or v
                if v and v ~= "Pick one" then
                    go(v)
                end
            end,
        })
    end
    local areas, keyOf = { "Pick one" }, {}
    do
        local list = {}
        for key, a in pairs(serverModule("TeleportConfig") or {}) do
            local label = (a.World == "Christmas" and "[Xmas] " or "") .. (a.DisplayName or key)
            keyOf[label] = key
            table.insert(list, { label, (a.World and 1e9 or 0) + a.Price + (a.RequiredGamepass and 1e8 or 0) })
        end
        table.sort(list, function(a, b) return a[2] == b[2] and a[1] < b[1] or a[2] < b[2] end)
        for _, e in ipairs(list) do
            table.insert(areas, e[1])
        end
    end
    teleporter("Area", areas, function(v) Misc.area(keyOf[v]) end)

    local spots = {
        ["Free Chests"] = CFG.CHEST_HUB, ["Enchant Chest"] = CFG.FREE_CHESTS.FreeEnchants, ["Fishing Pond"] = CFG.FISH_POINT,
        ["Spawn Eggs"] = CFG.SPAWN, ["Spawn Breakables"] = CFG.BREAK_HUB,
        ["Minecart"] = CFG.PORTAL_CART.at, ["Carnival"] = CFG.PORTAL_CARN.at, ["Tomb Escape"] = CFG.PORTAL_TOMB.at,
        ["Corn Maze"] = CFG.PORTAL_CORN.at, ["Mine Site"] = CFG.PORTAL_MINE.at, ["Express Run"] = CFG.PORTAL_EXPRESS.at,
    }
    for name, b in pairs(Arcade) do
        spots[name] = b.spec.portal.at
    end
    local names = {}
    for name in pairs(spots) do
        table.insert(names, name)
    end
    table.sort(names)
    table.insert(names, 1, "Pick one")
    teleporter("Place / Minigame", names, function(v) Misc.go(spots[v] + Vector3.new(0, 4, 16)) end)

    local eggSpots, eggNames = {}, { "Pick one" }
    for _, m in ipairs(Workspace:FindFirstChild("Eggs") and Workspace.Eggs:GetChildren() or {}) do
        local ok, pos = pcall(function() return m:GetPivot().Position end)
        -- the copy farthest from spawn is the one in its own area
        if ok and (not eggSpots[m.Name] or (pos - CFG.SPAWN).Magnitude > (eggSpots[m.Name] - CFG.SPAWN).Magnitude) then
            eggSpots[m.Name] = pos
        end
    end
    for name in pairs(eggSpots) do
        table.insert(eggNames, name)
    end
    table.sort(eggNames, function(a, b) return a == "Pick one" or b ~= "Pick one" and a < b end)
    teleporter("Egg", eggNames, function(v) Misc.go(eggSpots[v] + Vector3.new(0, 4, 8)) end)
end


---------------------------------------------------------------------------
-- config + unload
---------------------------------------------------------------------------
local CONFIG_FILE = CFG.FOLDER .. "/config.json"

local function saveConfig()
    local data = {}
    for flag, item in pairs(Saved) do
        data[flag] = item.get()
    end
    return pcall(function()
        if not isfolder(CFG.FOLDER) then
            makefolder(CFG.FOLDER)
        end
        writefile(CONFIG_FILE, HttpService:JSONEncode(data))
    end)
end

local function loadConfig(withActions)
    local ok, data = pcall(function()
        return isfile(CONFIG_FILE) and HttpService:JSONDecode(readfile(CONFIG_FILE)) or nil
    end)
    if not ok or type(data) ~= "table" then
        return false
    end
    for flag, item in pairs(Saved) do
        if data[flag] ~= nil and (withActions or not item.action) then
            pcall(item.set, data[flag])
        end
    end
    return true
end

local function unload()
    if not S.running then
        return
    end
    S.running = false
    pcall(function() env.DigSiteReopen:Destroy() end)
    local deadline = os.clock() + 6 -- let the current job leave its minigame / cancel its cast
    while not Sched.stopped and os.clock() < deadline do
        task.wait(0.05)
    end
    Misc.stop()
    Rotation.on = false
    Exploits.stop()
    for _, bot in pairs(Arcade) do
        bot.release()
    end
    Move.release()
    for _, c in ipairs(conns) do
        pcall(function() c:Disconnect() end)
    end
    if not Window.Destroyed then
        pcall(function() Window:Destroy() end)
    end
    env.DigSiteAutoUnload = nil
    env.DigSiteAutoState = nil
end
env.DigSiteAutoUnload = unload

Window:OnDestroy(unload) -- the X button unloads everything too

do
    local tab = addTab("Config", "settings")
    local function note(text)
        WindUI:Notify({ Title = "Config", Content = text, Icon = "settings", Duration = 4 })
    end
    tab:Section({ Title = "Config" })
    tab:Button({ Title = "Save", Icon = "save", Callback = function()
        note(saveConfig() and "Saved to " .. CONFIG_FILE or "Your executor refused to write the file")
    end })
    tab:Button({ Title = "Load", Desc = "Also switches the saved features on", Icon = "folder-open", Callback = function()
        note(loadConfig(true) and "Loaded" or "No saved config")
    end })
    tab:Section({ Title = "Script" })
    tab:Button({ Title = "Unload", Icon = "power", Callback = function() task.spawn(unload) end })
    tab:Paragraph({ Title = "INSERT", Desc = "Shows / hides this menu" })
end
statusTab:Select()
env.DigSiteAutoDebug.Arcade, env.DigSiteAutoDebug.Misc, env.DigSiteAutoDebug.Sched, env.DigSiteAutoDebug.Huges = Arcade, Misc, Sched, Huges
env.DigSiteAutoDebug.save, env.DigSiteAutoDebug.load, env.DigSiteAutoDebug.Saved, env.DigSiteAutoDebug.Window = saveConfig, loadConfig, Saved, Window
loadConfig(false) -- options only, nothing starts by itself

---------------------------------------------------------------------------
-- loops
---------------------------------------------------------------------------
task.spawn(Sched.loop)
Misc.start()
Exploits.start()

task.spawn(function() -- remote-only work, never moves the character
    while S.running do
        task.wait(1)
        if F.autoUpgrade then
            pcall(Fish.tryUpgrade)
        end
        if R.autoQuests and Rank.available then
            pcall(Rank.refresh, 15) -- in case a new quest was handed out without an update event
        end
        if R.autoClaim and Rank.available then
            local ok, claimed = pcall(function()
                Rank.refresh(R.state and 20 or 3)
                return Rank.claimNext()
            end)
            if not (ok and claimed) then
                task.wait(1.5)
            end
        end
    end
end)

task.spawn(function()
    while S.running do
        for _, info in ipairs(infos) do
            pcall(function()
                local text = table.concat({ info.fn() }, "\n")
                if text ~= info.last then
                    info.last = text
                    info.el:SetDesc(text)
                end
            end)
        end
        task.wait(0.35)
    end
end)

print("[DigSiteAuto] loaded - INSERT toggles the menu")
