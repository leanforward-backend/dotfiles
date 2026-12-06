-- See https://wiki.hypr.land/Configuring/Basics/Monitors/
-- List current monitors and supported resolutions with: hyprctl monitors all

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
  -- Desk layout, left to right: laptop | 27" 4K (DP) | 27" 4K or Samsung ultrawide (HDMI).
  -- Positions are explicit, in logical pixels (mode width / scale), so each
  -- screen starts where the previous one ends.

  local state = os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")

  -- Each 27" has its own orientation, toggled from the Display panel
  -- (toby.monitor/rotate.sh), which saves 0 (landscape) or 1/3 (portrait) to
  -- rotate-<port> and reloads Hyprland so this layout is recomputed. <port> is
  -- the port type, HDMI or DP, not the connector: the USB-C ports hang off both
  -- GPUs, so the same screen shows up as DP-1 or DP-2 depending on the port and
  -- the GPU mode. Keep rotate_key() in step with rotate.sh.
  local function rotate_key(connector, dp_count)
    if connector:find("^HDMI") then return "HDMI" end
    if dp_count > 1 then return connector end -- both 27"s on USB-C: fall back to the connector
    return "DP"
  end

  local function saved_rotation(key, default)
    local file = io.open(state .. "/omarchy/rotate-" .. key, "r")
    if not file then return default end
    local value = tonumber(file:read("*l") or "")
    file:close()
    if value == 0 or value == 1 or value == 3 then return value end
    return default
  end

  -- Laptop panel: 2560x1600 at 1.6 = 1600 wide. Matched by panel ID because the
  -- connector name flips between eDP-1 and eDP-2 with the hybrid GPU mode.
  -- The Zephyrus G16's panel is the Samsung OLED; a rule for a panel that
  -- isn't present does nothing.
  local laptop_scale = 1.6
  local laptop_w = math.floor(2560 / laptop_scale + 0.5)
  for _, panel in ipairs({ "desc:Samsung Display Corp. ATNA60DL01-0", "desc:BOE 0x0AD5" }) do
    hl.monitor({ output = panel, mode = "preferred", position = "0x0", scale = laptop_scale })
  end

  -- The two 27" 4K screens are the same model with the same blank serial, so
  -- their descriptions are identical: the connector is the only thing that
  -- tells them apart. Find the connectors whose EDID names the model (only
  -- connected outputs have an EDID). DP sorts before HDMI, so the USB-C screen
  -- sits left and the HDMI screen right. Swapping the cables swaps their
  -- saved orientations.
  local function connectors_27()
    local list = {}
    local p = io.popen("grep -lsa 27C4KPDW /sys/class/drm/card*-*/edid")
    if not p then return list end
    for path in p:lines() do
      local name = path:match("/card%d+%-(.-)/edid$")
      if name then table.insert(list, name) end
    end
    p:close()
    table.sort(list, function(a, b)
      local ah, bh = a:find("^HDMI") ~= nil, b:find("^HDMI") ~= nil
      if ah ~= bh then return bh end
      return a < b
    end)
    return list
  end

  -- 27" 4K at 1.5: 1440 wide in portrait, 2560 in landscape.
  local x = laptop_w
  local hdmi_is_27 = false
  local list_27 = connectors_27()
  local dp_count = 0
  for _, connector in ipairs(list_27) do
    if not connector:find("^HDMI") then dp_count = dp_count + 1 end
  end
  for _, connector in ipairs(list_27) do
    if connector == "HDMI-A-1" then hdmi_is_27 = true end
    local rotation = saved_rotation(rotate_key(connector, dp_count), 0)
    hl.monitor({ output = connector, mode = "preferred", position = x .. "x0", scale = 1.5, transform = rotation })
    x = x + ((rotation % 2 == 1) and math.floor(2160 / 1.5 + 0.5) or math.floor(3840 / 1.5 + 0.5))
  end

  -- Samsung ultrawide, right of the 27". Pinned to its 75 Hz mode: "preferred"
  -- picks the EDID's 60 Hz default. Skipped when a 27" is on the HDMI port.
  if not hdmi_is_27 then
    hl.monitor({ output = "HDMI-A-1", mode = "3440x1440@75", position = x .. "x0", scale = panel_scale("HDMI-A-1", 1) })
  end

  -- The desktop's 1080p side touch screen, when plugged into the laptop: portrait,
  -- same orientation as on the desktop. Listed after the HDMI-A-1 rule so it
  -- overrides that rule's ultrawide mode when this screen is on that port.
  hl.monitor({ output = "desc:XXX AAA", mode = "1920x1080@60", position = x .. "x0", scale = 1, transform = 3 })
  -- Its touch panel (USB), as on the desktop: pinned to that screen, with the screen's rotation.
  -- Without this rule, touches go to whichever screen has focus, unrotated. The rule does nothing
  -- while the panel is unplugged. The laptop has one HDMI port, so the screen is always HDMI-A-1.
  hl.device({ name = "ilitek-multi-touch-v5103", output = "HDMI-A-1", transform = 3 })

  -- The layout above is worked out once, from the screens connected when the
  -- config loads. Plugging, unplugging or re-enumerating a screen (a USB-C
  -- screen moving between DP-1 and DP-2) would leave the old positions in
  -- place, with a gap the cursor can't cross. Reload after any monitor change
  -- so it's recomputed. The events of one replug arrive in a burst; only the
  -- last one's timer reloads. A reload adds no monitors, so it can't loop.
  local layout_generation = 0
  local function relayout_soon()
    layout_generation = layout_generation + 1
    local mine = layout_generation
    hl.timer(function()
      if mine ~= layout_generation then return end
      hl.exec_cmd("omarchy-hyprland-reload-guard paused || hyprctl reload")
    end, { type = "oneshot", timeout = 1500 })
  end
  hl.on("monitor.added", relayout_soon)
  hl.on("monitor.removed", relayout_soon)
end

-- Unity Editor has no internal UI scaling on Linux, so its size follows this
-- monitor's scale. Drop below 1 to shrink everything on this screen:
-- 0.8 gives a 4300x1800 logical grid (both integers, so no fractional blur).
-- hl.monitor({ output = "HDMI-A-1", mode = "preferred", position = "auto-right", scale = 0.8 })

-- Configure a specific monitor.
-- hl.monitor({ output = "DP-2", mode = "2560x1440@144", position = "0x0", scale = 1 })

-- Portrait/rotated secondary monitor (transform: 1 = 90°, 3 = 270°).
-- hl.monitor({ output = "DP-2", mode = "preferred", position = "auto", scale = 1, transform = 1 })
