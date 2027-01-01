-- PZ Memory Tool: server memory check (client).
-- Runs when the connection to a server is made, before character creation or world loading.
-- If the player's memory setting is too low for the server, it stops there with a clear
-- message instead of letting the game crash while loading the world.
--
-- With ZombieBuddy, this mod's Java part reads the real memory setting and can change it
-- (only when the player presses the button). Without ZombieBuddy, Lua can't see the setting,
-- so the player gets a warning, and the server decides whether they may still join.

if isServer() then return end

PZMT = PZMT or {}
PZMT.VERSION = "0.1.0-test"
PZMT.ZB_WORKSHOP_URL = "https://steamcommunity.com/sharedfiles/filedetails/?id=3619862853"
PZMT.TOOL_URL = "https://github.com/ComfyPlacebo/PZMemoryTool/releases/latest"

------------------------------------------------------------------------ logging
-- console.txt gets every line (with [PZMemoryTool]); Zomboid/Lua/PZMemoryTool-log.txt keeps this session's lines.
local logStarted = false
function PZMT.log(msg)
    msg = tostring(msg)
    print("[PZMemoryTool] " .. msg)
    local ok = pcall(function()
        local w = getFileWriter("PZMemoryTool-log.txt", true, logStarted) -- first line of a session starts a new file
        if w then
            w:write(os.date("%Y-%m-%d %H:%M:%S") .. "  " .. msg .. "\n")
            w:close()
        end
    end)
    if ok then logStarted = true end
end

------------------------------------------------------------------------ facts
local function hasJava()
    return type(pzmtJavaVersion) == "function" and type(pzmtHeapMb) == "function"
end

local function sandbox()
    local s = SandboxVars and SandboxVars.PZMemoryTool
    local got = s ~= nil
    s = s or {}
    return {
        received = got,
        requiredGB = tonumber(s.RequiredMemoryGB) or 8,
        withoutZB = tonumber(s.WithoutZombieBuddy) or 1,   -- 1 = warn, 2 = warn and block
        joinAnyway = s.AllowJoinAnyway ~= false,
    }
end

local function gbText(mb)
    local gb = mb / 1024
    if math.abs(gb - math.floor(gb + 0.5)) < 0.05 then return tostring(math.floor(gb + 0.5)) end
    return string.format("%.1f", gb)
end

local function openLink(url)
    PZMT.log("opening link " .. url)
    if isSteamOverlayEnabled and isSteamOverlayEnabled() and activateSteamOverlayToWebPage then
        activateSteamOverlayToWebPage(url)
    elseif openUrl then
        openUrl(url)
    end
end

------------------------------------------------------------------------ favourites
-- The server the player picked in the server browser (nil if they came another way).
local function browserServer()
    local mp = MultiplayerUI and MultiplayerUI.instance
    if mp and mp.selectedInternetServer and not mp.selectedInternetServerFeatured then
        return mp.selectedInternetServer
    end
    return nil
end

local function addFavorite()
    local srv = browserServer()
    if not srv or not addServerToAccountList then return false end
    local ok, err = pcall(addServerToAccountList, srv)
    PZMT.log("add to favourites: " .. (ok and "done" or ("failed: " .. tostring(err))))
    return ok
end

------------------------------------------------------------------------ dialog
PZMTDialog = ISPanelJoypad:derive("PZMTDialog")

local FONT_HGT_SMALL = getTextManager():getFontHeight(UIFont.Small)
local FONT_HGT_MEDIUM = getTextManager():getFontHeight(UIFont.Medium)
local PAD = 16
local BTN_H = math.max(25, FONT_HGT_SMALL + 10)

-- buttons = { { text = "...", onClick = function(dialog) end, isExit = true/nil, keepOpen = true/nil }, ... }
function PZMTDialog:new(title, body, buttons)
    local w = math.min(620, getCore():getScreenWidth() - 40)
    local o = ISPanelJoypad.new(self, 0, 0, w, 200)
    o.title = title
    o.body = body
    o.buttonsDef = buttons
    o.backgroundColor = { r = 0, g = 0, b = 0, a = 0.92 }
    o.borderColor = { r = 1, g = 1, b = 1, a = 0.6 }
    o.moveWithMouse = true
    return o
end

function PZMTDialog:createChildren()
    ISPanelJoypad.createChildren(self)
    local y = PAD + FONT_HGT_MEDIUM + 10

    self.rich = ISRichTextPanel:new(PAD, y, self.width - PAD * 2, 50)
    self.rich:initialise()
    self.rich.background = false
    self.rich.autosetheight = true
    self.rich.clip = true
    self.rich:setText(self.body)
    self:addChild(self.rich)
    self.rich:paginate()
    y = self.rich:getBottom() + 10

    self.buttons = {}
    for i, def in ipairs(self.buttonsDef) do
        local b = ISButton:new(PAD, y, self.width - PAD * 2, BTN_H, def.text, self, PZMTDialog.onButton)
        b.internal = i
        b:initialise()
        b:instantiate()
        b.borderColor = { r = 1, g = 1, b = 1, a = 0.4 }
        self:addChild(b)
        self:insertNewLineOfButtons(b)
        self.buttons[i] = b
        if def.isExit then self:setISButtonForB(b) end
        y = y + BTN_H + 6
    end
    self:setHeight(y + PAD - 6)
    self:setX((getCore():getScreenWidth() - self.width) / 2)
    self:setY((getCore():getScreenHeight() - self.height) / 2)
end

function PZMTDialog:prerender()
    ISPanelJoypad.prerender(self)
    self:drawText(self.title, PAD, PAD, 1, 0.85, 0.3, 1, UIFont.Medium)
end

function PZMTDialog:onButton(button)
    local def = self.buttonsDef[button.internal]
    if not def then return end
    PZMT.log("button: " .. tostring(def.logName or def.text))
    if not def.keepOpen then self:close() end
    if def.onClick then def.onClick(self, button) end
end

function PZMTDialog:close()
    self:setVisible(false)
    self:removeFromUIManager()
    PZMT.dialog = nil
end

function PZMT.show(title, body, buttons)
    if PZMT.dialog then PZMT.dialog:close() end
    local d = PZMTDialog:new(title, body, buttons)
    d:initialise()
    d:instantiate()
    d:addToUIManager()
    d:setAlwaysOnTop(true)
    d:bringToTop()
    PZMT.dialog = d
    local jd = JoypadState and JoypadState.getMainMenuJoypad and JoypadState.getMainMenuJoypad()
    if jd then
        d:setVisible(true, jd)
        jd.focus = d
        d.joypadIndexY = 1
        d.joypadIndex = 1
        d.joypadButtons = d.joypadButtonsY[1]
        if d.buttons[1] then d.buttons[1]:setJoypadFocused(true, jd) end
    end
    return d
end

------------------------------------------------------------------------ actions
local original = nil   -- the game's ConnectToServer.OnConnected

local function exitToMenu()
    PZMT.log("exit: leaving the server before the world loads")
    local cts = ConnectToServer.instance
    if cts then
        cts:onBackButton()      -- the game's own Back/Abort: disconnects and returns to the server list
    else
        backToSinglePlayer()
    end
end

local function continueJoin(cts)
    PZMT.log("joining")
    original(cts)
end

local function commonButtons(list, ctx, allowJoin)
    if browserServer() then
        table.insert(list, { text = getText("UI_PZMT_Btn_Favorite"), logName = "favourite", keepOpen = true,
            onClick = function(d, b)
                if addFavorite() then
                    b:setTitle(getText("UI_PZMT_Favorited"))
                    b:setEnable(false)
                end
            end })
    end
    if allowJoin then
        table.insert(list, { text = getText("UI_PZMT_Btn_JoinAnyway"), logName = "join anyway",
            onClick = function() continueJoin(ctx.cts) end })
    end
    return list
end

local function showDone(gb)
    PZMT.show(getText("UI_PZMT_Done_Title", gb), getText("UI_PZMT_Done_Body"),
        commonButtons({ { text = getText("UI_PZMT_Btn_Exit"), isExit = true, logName = "exit", onClick = exitToMenu } }, {}, false))
end

local function setMemory(ctx, gb)
    local r = pzmtSetXmxGb(gb)
    PZMT.log("set memory to " .. gb .. " GB: " .. tostring(r))
    if r == "ok" then
        showDone(gb)
    else
        PZMT.show(getText("UI_PZMT_Fail_Title"), getText("UI_PZMT_Fail_Body", getText("UI_PZMT_Fail_" .. tostring(r))),
            commonButtons({
                { text = getText("UI_PZMT_Btn_Tool"), keepOpen = true, logName = "tool link", onClick = function() openLink(PZMT.TOOL_URL) end },
                { text = getText("UI_PZMT_Btn_Exit"), isExit = true, logName = "exit", onClick = exitToMenu },
            }, ctx, ctx.sb.joinAnyway))
    end
end

------------------------------------------------------------------------ the check
local function check(cts)
    local sb = sandbox()
    local ctx = { cts = cts, sb = sb }
    PZMT.log("connected. mod " .. PZMT.VERSION .. ", sandbox received=" .. tostring(sb.received)
        .. " required=" .. sb.requiredGB .. " GB withoutZB=" .. sb.withoutZB .. " joinAnyway=" .. tostring(sb.joinAnyway))

    if sb.requiredGB <= 0 then PZMT.log("check is off on this server"); return true end
    local needMB = sb.requiredGB * 1024

    if not hasJava() then
        PZMT.log("no ZombieBuddy Java part: can't read the memory setting")
        local block = sb.withoutZB == 2
        local buttons = {
            { text = getText("UI_PZMT_Btn_ZB"), keepOpen = true, logName = "ZombieBuddy link", onClick = function() openLink(PZMT.ZB_WORKSHOP_URL) end },
            { text = getText("UI_PZMT_Btn_Tool"), keepOpen = true, logName = "tool link", onClick = function() openLink(PZMT.TOOL_URL) end },
        }
        if not block then
            table.insert(buttons, { text = getText("UI_PZMT_Btn_Join"), logName = "join", onClick = function() continueJoin(cts) end })
        end
        table.insert(buttons, { text = getText("UI_PZMT_Btn_Exit"), isExit = true, logName = "exit", onClick = exitToMenu })
        commonButtons(buttons, ctx, false)
        PZMT.show(getText("UI_PZMT_NoZB_Title"),
            getText(block and "UI_PZMT_NoZB_Body" or "UI_PZMT_NoZB_WarnBody", sb.requiredGB), buttons)
        return false
    end

    local heap = pzmtHeapMb()
    local installed = pzmtRamMb()
    local maxSafe = pzmtMaxSafeGb()
    local over = pzmtOverride()
    local fileMB = pzmtJsonXmxMb()
    PZMT.log(string.format("memory now %d MB (%s), launch file %d MB, override '%s', installed %d MB, max safe %d GB, os %s, file %s",
        heap, tostring(pzmtHeapSource()), fileMB, tostring(over), installed, maxSafe, tostring(pzmtOsName()), tostring(pzmtJsonPath())))

    -- 256 MB of leeway for an estimated value
    if heap + 256 >= needMB then PZMT.log("enough memory"); return true end

    local exitBtn = { text = getText("UI_PZMT_Btn_Exit"), isExit = true, logName = "exit", onClick = exitToMenu }

    if over == "steam" then
        PZMT.show(getText("UI_PZMT_Steam_Title"), getText("UI_PZMT_Steam_Body", gbText(heap)),
            commonButtons({ exitBtn }, ctx, sb.joinAnyway))
        return false
    end
    if over == "java_options" then
        PZMT.show(getText("UI_PZMT_JavaOpts_Title"), getText("UI_PZMT_JavaOpts_Body", gbText(heap)),
            commonButtons({ exitBtn }, ctx, sb.joinAnyway))
        return false
    end

    if maxSafe > 0 and sb.requiredGB <= maxSafe then
        local gb = sb.requiredGB
        local buttons = {
            { text = getText("UI_PZMT_Btn_SetAndExit", gb), logName = "set memory", keepOpen = true,
                onClick = function(d) d:close(); setMemory(ctx, gb) end },
            { text = getText("UI_PZMT_Btn_ExitNoChange"), isExit = true, logName = "exit without changing", onClick = exitToMenu },
        }
        PZMT.show(getText("UI_PZMT_TooLow_Title"), getText("UI_PZMT_TooLow_Body", gbText(heap), sb.requiredGB),
            commonButtons(buttons, ctx, sb.joinAnyway))
        return false
    end

    -- The PC can't safely give the game what the server asks for
    local buttons = {}
    if maxSafe > 0 and heap + 256 < maxSafe * 1024 then
        table.insert(buttons, { text = getText("UI_PZMT_Btn_SetAndExit", maxSafe), logName = "set to PC maximum", keepOpen = true,
            onClick = function(d) d:close(); setMemory(ctx, maxSafe) end })
    end
    table.insert(buttons, exitBtn)
    PZMT.show(getText("UI_PZMT_PcLimit_Title"),
        getText("UI_PZMT_PcLimit_Body", sb.requiredGB, gbText(installed), maxSafe, gbText(heap)),
        commonButtons(buttons, ctx, sb.joinAnyway))
    return false
end

------------------------------------------------------------------------ hook
local function install()
    if not ConnectToServer or not ConnectToServer.OnConnected then
        PZMT.log("ConnectToServer not found: memory check not installed")
        return
    end
    if ConnectToServer.PZMT_hooked then return end
    original = ConnectToServer.OnConnected
    ConnectToServer.PZMT_hooked = true
    ConnectToServer.OnConnected = function(self)
        local ok, pass = pcall(check, self)
        if not ok then
            PZMT.log("check failed with an error, letting the player join: " .. tostring(pass))
            pass = true
        end
        if pass then original(self) end
    end
    PZMT.log("memory check ready (mod " .. PZMT.VERSION .. ", ZombieBuddy Java part " .. (hasJava() and "loaded" or "not loaded") .. ")")
end

install()
