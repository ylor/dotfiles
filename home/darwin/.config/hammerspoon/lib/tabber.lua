local hs = hs ---@diagnostic disable-line: undefined-global

local index, last
local list = {}

-- An empty list makes the next press start over from the current window order.
local timer = hs.timer.delayed.new(1, function() list = {} end)

-- Real windows on this space and on the mouse's screen, most recently focused
-- first. Drops non-standard ones such as MenuBarAgent's invisible menu bar
-- dialogs. Checks the live screen; window.filter caches it and can be stale
-- after moves.
local function windows()
    local screen = hs.mouse.getCurrentScreen():id()
    local all = hs.window.filter.defaultCurrentSpace:getWindows(hs.window.filter.sortByFocusedLast)
    return hs.fnutils.filter(all, function(w)
        return w:isStandard() and w:screen():id() == screen
    end)
end

local function switcher(reverse)
    local focused = hs.window.focusedWindow()
    local current = focused and focused:id()
    if current ~= last or #list == 0 then
        list = windows()
        -- When focus is on another screen, start just before list[1] so the
        -- first press lands on it instead of skipping it.
        index = (reverse or (list[1] and list[1]:id() == current)) and 1 or 0
    end
    if #list <= 1 then return end
    index = reverse and ((index - 2) % #list) + 1 or (index % #list) + 1
    last = list[index]:id()
    list[index]:focus():centerMouse()
end

-- Flip between the two most recently focused windows on the mouse's screen.
local function toggle()
    local all = windows()
    if #all <= 1 then return end
    local focused = hs.window.focusedWindow()
    local target = (focused and all[1]:id() == focused:id()) and all[2] or all[1]
    target:focus():centerMouse()
end

hs.window.filter.default:subscribe(
    hs.window.filter.windowFocused,
    function() timer:start() end
)

local TAB = hs.keycodes.map.tab
_G.TabberEventTapper = hs.eventtap.new({ hs.eventtap.event.types.keyDown },
    function(event)
        if event:getKeyCode() ~= TAB then return end
        local mods = event:getFlags()
        if mods.cmd then
            switcher(mods.shift)
        elseif mods.alt then
            toggle()
        else
            return
        end
        return true
    end):start()
