-- Drives the type-to-open gate against a mock `hl` API, so the arm/disarm decisions can be
-- asserted without a compositor.
--
--   lua typeopen-gate-test.lua
--
-- The config is loaded exactly as Hyprland loads it: everything it touches is auto-stubbed,
-- except the handful of calls the gate actually reasons about (get_active_workspace,
-- get_active_special_workspace, get_layers), the 62 letter binds, and the 150 ms timer —
-- those are captured so the test can set up a world and then tick the state machine.
--
-- By default this gates on the config IN THIS REPO (files/config/hypr/hyprland.lua, the copy
-- scripts/install.sh deploys and scripts/collect.sh refreshes), not on whatever happens to be
-- installed — otherwise a green run says nothing about what anyone else would get. Point it at
-- the live config to check the installed state has not drifted:
--
--   HOME_HYPR=~/.config/hypr/hyprland.lua lua typeopen-gate-test.lua

-- Resolved from the script's own path, so the test runs from any working directory.
local SELF = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]+$") or "."
local CONFIG = os.getenv("HOME_HYPR") or (SELF .. "/../../files/config/hypr/hyprland.lua")

-- ---------------------------------------------------------------- mock world
local world = {
    workspace_windows = 0,
    special_windows   = 0,
    layers            = {},   -- { { namespace=, interactivity=, mapped= }, ... }
}

local captured = { binds = {}, timers = {}, events = {} }

-- Anything the config calls that the gate does not care about becomes a callable table that
-- keeps returning callable tables, so `hl.dsp.window.close()` and friends just work.
local function stub()
    local t = {}
    return setmetatable(t, {
        __index = function() return stub() end,
        __call  = function() return stub() end,
    })
end

local hl_real = {
    get_active_workspace = function()
        return { windows = world.workspace_windows }
    end,
    get_active_special_workspace = function()
        if world.special_windows <= 0 then return nil end
        return { windows = world.special_windows }
    end,
    get_layers = function(query)
        local out = {}
        for _, l in ipairs(world.layers) do
            if not (query and query.namespace) or l.namespace == query.namespace then
                out[#out + 1] = l
            end
        end
        return out
    end,
    bind = function(key, fn, opts)
        local b = { key = key, fn = fn, opts = opts, enabled = true }
        function b:set_enabled(state) self.enabled = state end
        -- only the type-to-open binds are unmodified single chars with non_consuming
        if opts and opts.non_consuming and not opts.description then
            captured.binds[#captured.binds + 1] = b
        end
        return b
    end,
    timer = function(fn, opts)
        captured.timers[#captured.timers + 1] = { fn = fn, opts = opts }
        return stub()
    end,
    on = function(ev, fn)
        captured.events[ev] = captured.events[ev] or {}
        table.insert(captured.events[ev], fn)
        return stub()
    end,
    dispatch = function() end,
}

_G.hl = setmetatable(hl_real, {
    __index = function() return stub() end,
})

-- The gate reads its claim file from $XDG_RUNTIME_DIR; point that at a scratch dir.
local RUNTIME = os.getenv("TEST_RUNTIME_DIR") or "/tmp"
local CLAIM   = RUNTIME .. "/omarchy-launcher.kb-claim"
local real_getenv = os.getenv
os.getenv = function(name)                     -- luacheck: ignore
    if name == "XDG_RUNTIME_DIR" then return RUNTIME end
    return real_getenv(name)
end

local function write_claim(text)
    if text == nil then os.remove(CLAIM); return end
    local f = assert(io.open(CLAIM, "w"))
    f:write(text)
    f:close()
end

-- ------------------------------------------------------------------ load it
write_claim(nil)
local chunk = assert(loadfile(CONFIG))
chunk()

assert(#captured.binds == 62, ("expected 62 type-to-open binds, captured %d"):format(#captured.binds))
assert(#captured.timers >= 1, "no timer captured")
local tick = captured.timers[#captured.timers].fn

-- -------------------------------------------------------------------- tests
local failures = 0

-- Hyprland raises an event for every window/layer/workspace change; the gate uses those to
-- decide when re-probing is worth it. Changing `world` without firing one would be a world
-- the compositor can't produce, so the harness fires one too.
local function fire(ev)
    for _, fn in ipairs(captured.events[ev] or {}) do fn() end
end

local function check(name, want)
    fire("window.open")
    -- two ticks: the first settles the dirty flag, the second proves the state is stable
    tick(); tick()
    local got = captured.binds[1].enabled
    for _, b in ipairs(captured.binds) do
        if b.enabled ~= got then
            print(("  FAIL %-58s binds disagree with each other"):format(name)); failures = failures + 1; return
        end
    end
    if got ~= want then
        print(("  FAIL %-58s armed=%s want=%s"):format(name, tostring(got), tostring(want)))
        failures = failures + 1
    else
        print(("  ok   %-58s armed=%s"):format(name, tostring(got)))
    end
end

local FLYOUT = { namespace = "openclaw-sidebar", interactivity = 2, mapped = true }
local LAUNCHER = { namespace = "omarchy-launcher", interactivity = 1, mapped = true }
local BAR = { namespace = "caelestia-bar", interactivity = 0, mapped = true }

print("type-to-open gate:")

world.workspace_windows = 0; world.layers = { BAR }; write_claim(nil)
check("bare desktop, no panels", true)

world.workspace_windows = 1
check("a window is open", false)

world.workspace_windows = 0; world.special_windows = 1
check("scratchpad pulled up over a bare workspace", false)

world.special_windows = 0; world.layers = { BAR, LAUNCHER }
check("the launcher itself is up (exclusive layer)", false)

-- the regression this change is about
world.layers = { BAR, FLYOUT }; write_claim(nil)
check("flyout open but NOT typed into (no claim)", true)

write_claim("openclaw-sidebar\n")
check("flyout open and holding the keyboard", false)

write_claim("openclaw-sidebar")            -- no trailing newline
check("claim without a trailing newline", false)

write_claim("  openclaw-sidebar  \n")      -- stray whitespace
check("claim padded with whitespace", false)

write_claim("")
check("claim blanked on focus-out", true)

write_claim("openclaw-sidebar\n"); world.layers = { BAR }
check("stale claim, claimant's layer gone", true)

write_claim("openclaw-sidebar\n"); world.layers = { BAR, { namespace = "openclaw-sidebar", interactivity = 2, mapped = false } }
check("stale claim, claimant's layer unmapped", true)

write_claim("some-other-panel\n"); world.layers = { BAR, FLYOUT }
check("claim from a panel that is not on screen", true)

-- the per-keystroke belt: a claim landing between ticks must not reach the launcher
write_claim(nil); world.layers = { BAR, FLYOUT }
tick(); tick()
assert(captured.binds[1].enabled, "setup: binds should be armed here")
local dispatched = 0
hl_real.dispatch = function() dispatched = dispatched + 1 end

captured.binds[1].fn()
if dispatched == 1 then print(("  ok   %-58s launcher opened"):format("armed keypress, no claim"))
else print(("  FAIL %-58s dispatched=%d want=1"):format("armed keypress, no claim", dispatched)); failures = failures + 1 end

write_claim("openclaw-sidebar\n")          -- claim lands; no tick yet
dispatched = 0
captured.binds[1].fn()
if dispatched == 0 and captured.binds[1].enabled == false then
    print(("  ok   %-58s swallowed + disarmed"):format("keypress in the same tick as a claim"))
else
    print(("  FAIL %-58s dispatched=%d enabled=%s"):format("keypress in the same tick as a claim",
        dispatched, tostring(captured.binds[1].enabled)))
    failures = failures + 1
end

write_claim(nil)
os.remove(CLAIM)
print(failures == 0 and "\nall passed" or ("\n%d FAILED"):format(failures))
os.exit(failures == 0 and 0 or 1)
