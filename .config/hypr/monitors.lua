-- Scale, resolution and arrangement are set from the monitor panel in the top
-- bar, as are refresh rate and rotation, and saved for each monitor in
-- ~/.local/state/omarchy/monitors/settings. This file is for what the panel
-- doesn't cover, and it loads after Omarchy's defaults. A choice made in the
-- panel still wins for that monitor, unless the panel's choices are switched
-- off below.
--
-- See https://wiki.hypr.land/Configuring/Basics/Monitors/
-- List current monitors and supported resolutions with: hyprctl monitors all

-- Ignore the monitor panel's saved choices, so this file alone sets every
-- monitor, such as to keep the same setup in your dotfiles across machines.
-- The panel's changes then last only until Hyprland reloads. With the panel
-- off, match a monitor by its description rather than the port it's in:
-- hl.monitor({ output = "desc:Dell Inc. DELL U2723QE", mode = "preferred", position = "auto", scale = 1.5 })
-- omarchy_monitor_panel_settings = false

-- Scale every monitor without a choice of its own (Omarchy picks "auto").
-- hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1.6 })

-- GTK and XWayland scale, a whole number (Omarchy sets 2 until a scale is
-- chosen in the panel, then follows the lowest monitor scale).
-- hl.env("GDK_SCALE", "1")

-- Keep a monitor off, such as the phantom output an Apple 6K XDR can show.
-- hl.monitor({ output = "DP-3", disabled = true })

-- Run a mode the panel doesn't offer: a resolution below 1080p or of another
-- shape, a fast rate at a resolution other than the current one, or a scale
-- outside its presets.
-- hl.monitor({ output = "DP-2", mode = "2560x1440@144", position = "auto", scale = 1.5 })

-- 10-bit color.
-- hl.monitor({ output = "DP-2", mode = "preferred", position = "auto", scale = 1, bitdepth = 10 })

-- Variable refresh rate (0 = off, 1 = always, 2 = fullscreen only, 3 = fullscreen games/video).
-- hl.config({ misc = { vrr = 2 } })

-- Kept from your earlier monitors.lua, which is saved as monitors.lua.bak.1796597430.
local omarchy_gdk_scale = 1

hl.env("GDK_SCALE", tostring(omarchy_gdk_scale))

-- Scale last picked for an output in the display panel (or with
-- omarchy-hyprland-monitor-scaling), read back from that tool's change log so
-- the choice survives reloads; `default` applies until one is picked.
-- Keep the rules below calling this rather than using a plain number: Omarchy's
-- clamshell watcher re-applies a plain laptop scale every 2s while docked, which
-- snaps panel changes on eDP-1 straight back.
local function panel_scale(output, default)
  local state = os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")
  local log = io.open(state .. "/omarchy/monitor-scaling.log", "r")
  if not log then return default end

  local scale = default
  for line in log:lines() do
    local value, name = line:match("\tnew=([%d.]+)\tmonitor=([^\t]+)")
    local parsed = tonumber(value)
    if name == output and parsed and parsed >= 0.25 and parsed <= 4 then scale = parsed end
  end
  log:close()
  return scale
end

local function hostname()
  local f = io.open("/etc/hostname", "r")
  if not f then return "" end
  local name = f:read("*l") or ""
  f:close()
  return name
end

-- DMI chassis type: 3 = desktop tower, 10 = notebook. The Zephyrus G16 laptop
-- is also named "s", so the hostname alone can't tell it from the desktop.
local function is_laptop()
  local f = io.open("/sys/class/dmi/id/chassis_type", "r")
  if not f then return false end
  local chassis = tonumber(f:read("*l") or "")
  f:close()
  return chassis == 8 or chassis == 9 or chassis == 10 or chassis == 14 or chassis == 31 or chassis == 32
end

if hostname() == "s" and not is_laptop() then
  -- Desktop "s" (RTX 5080; the i7-14700KF has no iGPU, so motherboard video ports are dead).
  -- Matched by description so the rules follow the screens whichever GPU port they're on.
  local lg = "desc:LG Electronics LG HDR 4K 201NTHM8E737"
  local side = "desc:XXX AAA" -- 1080p touch screen on the left, rotated to portrait (1080x1920)
  -- transform: 1 = 90°, 3 = 270°. 1 was upside down on this desk.
  hl.monitor({ output = side, mode = "1920x1080@60", position = "0x0", scale = 1, transform = 3 })
  hl.monitor({ output = lg, mode = "3840x2160@60", position = "1080x0", scale = panel_scale("DP-2", 1) })
  hl.workspace_rule({ workspace = "1", monitor = lg, default = true })
  -- The side screen's touch panel (USB). Pin it to that screen. Touch does NOT inherit the
  -- monitor's rotation: without transform = 3 every tap lands one corner clockwise off.
  hl.device({ name = "ilitek-multi-touch-v5103", output = "HDMI-A-1", transform = 3 })
else
  -- Laptop. Arrangement and rotation are set by dragging and right-clicking
  -- in the Display panel's layout map (toby.monitor, built on Omarchy's), which
  -- saves them per physical monitor in ~/.local/state/omarchy/monitors/settings
  -- and reapplies them whenever a monitor arrives. The rules below are only the
  -- defaults for a monitor that has nothing saved yet.

  -- Laptop panel: 2560x1600 at 1.6. Matched by panel ID because the connector
  -- name flips between eDP-1 and eDP-2 with the hybrid GPU mode. The Zephyrus
  -- G16's panel is the Samsung OLED; a rule for a panel that isn't present
  -- does nothing.
  for _, panel in ipairs({ "desc:Samsung Display Corp. ATNA60DL01-0", "desc:BOE 0x0AD5" }) do
    hl.monitor({ output = panel, mode = "preferred", position = "0x0", scale = 1.6 })
  end

  -- The two 27" 4K screens (same model, same blank serial, so one rule covers
  -- both; the panel tells them apart).
  hl.monitor({ output = "desc:Guangxi Century Innovation Display Electronics Co. Ltd 27C4KPDW", mode = "preferred", position = "auto-right", scale = 1.5 })

  -- The desktop's 1080p side touch screen, when plugged into the laptop:
  -- portrait, same orientation as on the desktop.
  hl.monitor({ output = "desc:XXX AAA", mode = "1920x1080@60", position = "auto-right", scale = 1, transform = 3 })
  -- Its touch panel (USB), as on the desktop: pinned to that screen, with the screen's rotation.
  -- Without this rule, touches go to whichever screen has focus, unrotated. The rule does nothing
  -- while the panel is unplugged. The laptop has one HDMI port, so the screen is always HDMI-A-1.
  hl.device({ name = "ilitek-multi-touch-v5103", output = "HDMI-A-1", transform = 3 })
end

-- Unity Editor has no internal UI scaling on Linux, so its size follows this
-- monitor's scale. Drop below 1 to shrink everything on this screen:
-- 0.8 gives a 4300x1800 logical grid (both integers, so no fractional blur).
-- hl.monitor({ output = "HDMI-A-1", mode = "preferred", position = "auto-right", scale = 0.8 })

