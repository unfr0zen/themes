-- Slate: matte slate-gray minimal dial with ring-turn pulse, prominent indoor marker,
-- Nest Gen 4 HVAC accents, and a compact daily weather range bar.

local anim = require("common:anim")
local color = require("common:color")
local geom = require("common:geom")
local thermostat = require("common:thermostat")
local P = require("palette")

local C = P.colors
local R = P.ring
local L = P.layout
local W = P.hvac_wash
local PR = P.precip

local home = {}

local follow_target = anim.follower(0.08, 0.08)
local follow_low = anim.follower(0.08, 0.08)
local follow_high = anim.follower(0.08, 0.08)

local run_p = 0
local last_hvac_col = nil
local last_now = nil
local prev_hvac = nil
local quad = { 0, 0, 0, 0, 0, 0, 0, 0 }

-- Deterministic pseudo-random in [0, 1) for particle fields.
local function hash(i, k)
  local x = math.sin(i * 12.9898 + k * 78.233) * 43758.5453
  return x - math.floor(x)
end

local function ensure_precip_sprites(gfx)
  -- Tapered rain streak sprite (12 x 64).
  gfx:layer("slate_rain", PR.rain_color .. ":v2", function(g)
    local steps = 8
    for i = 1, steps do
      local y0 = (i - 1) / steps * 64
      local y1 = i / steps * 64
      local a = (i / steps) ^ 1.3
      g:line(6, y0, 6, y1, 3.6, color.with_alpha(PR.rain_color, a), true)
    end
  end, 12, 64)

  -- Crisp 6-pointed crystalline snowflake sprite with V-branches (40 x 40).
  gfx:layer("slate_flake", PR.snow_color .. ":" .. PR.snow_core .. ":v2", function(g)
    local cx, cy = 20, 20
    local arm_r = 16.0
    local branch_base = 9.2
    local branch_len = 5.4
    local branch_ang = 0.78 -- ~45 deg off each arm

    -- Very subtle icy halo behind the crystal.
    g:circle(cx, cy, 16.5, color.with_alpha(PR.snow_color, 0.08))
    g:circle(cx, cy, 10.5, color.with_alpha(PR.snow_color, 0.12))

    local arms = {}
    local branches = {}
    for k = 0, 5 do
      local a = k * (math.pi / 3)
      local ca, sa = math.cos(a), math.sin(a)
      arms[#arms + 1] = cx
      arms[#arms + 1] = cy
      arms[#arms + 1] = cx + ca * arm_r
      arms[#arms + 1] = cy + sa * arm_r

      local bx = cx + ca * branch_base
      local by = cy + sa * branch_base
      for _, side in ipairs({ -1, 1 }) do
        local ba = a + side * branch_ang
        branches[#branches + 1] = bx
        branches[#branches + 1] = by
        branches[#branches + 1] = bx + math.cos(ba) * branch_len
        branches[#branches + 1] = by + math.sin(ba) * branch_len
      end
    end

    g:lines(branches, 1.8, color.with_alpha(PR.snow_color, 0.92))
    g:lines(arms, 2.2, color.with_alpha(PR.snow_core, 0.96))
    g:circle(cx, cy, 2.6, color.with_alpha(PR.snow_core, 0.98))
  end, 40, 40)
  -- Crisp icy hailstone pellet sprite (20 x 20).
  gfx:layer("slate_hail", PR.snow_color .. ":" .. PR.snow_core .. ":v1", function(g)
    local cx, cy = 10, 10
    g:circle(cx, cy, 8.2, color.with_alpha(PR.rain_color, 0.22))
    g:circle(cx, cy, 5.6, color.with_alpha(PR.snow_color, 0.92))
    g:circle(cx - 0.8, cy - 0.8, 3.6, color.with_alpha(PR.snow_core, 0.96))
    g:circle(cx - 1.8, cy - 1.8, 1.5, color.with_alpha(C.white, 1.0))
  end, 20, 20)
end

local function precip_profile(condition)
  local c = condition and string.lower(condition) or ""
  if c == "rainy" then
    return 0.65, 0, 0, false
  elseif c == "pouring" then
    return 1.45, 0, 0, false
  elseif c == "lightning" then
    return 0, 0, 0, true
  elseif c == "lightning-rainy" then
    return 1.25, 0, 0, true
  elseif c == "snowy" then
    return 0, 0.9, 0, false
  elseif c == "snowy-rainy" then
    return 0.45, 0.55, 0, false
  elseif c == "hail" then
    return 0.30, 0, 1.0, false
  end
  return 0, 0, 0, false
end

local function draw_rain(gfx, size, now, intensity, layer_band)
  if intensity <= 0 then
    return
  end
  local is_near = layer_band == "near"
  local boost = math.max(0, intensity - 1.0)
  local count = math.floor((is_near and 16 or 52) * intensity + 0.5)
  local base_speed = (is_near and 520 or 330) * (1 + 0.18 * boost)
  local base_len = (is_near and 34 or 22) * (1 + 0.15 * boost)
  local base_w = is_near and 3.9 or 2.6
  local slant = 0.22 + 0.10 * math.min(intensity, 1.35)
  local alpha = math.min(0.62, (is_near and 0.36 or 0.46) + 0.12 * boost)
  local seed_off = is_near and 300 or 0

  gfx:save()
  gfx:alpha(alpha)
  for i = 1, count do
    local s = i + seed_off
    local speed = base_speed * (0.78 + 0.48 * hash(s, 1))
    local len = base_len * (0.75 + 0.55 * hash(s, 2))
    local span = size + len + 40
    local y = ((hash(s, 3) * span + now * speed) % span) - len - 20
    local x0 = (hash(s, 4) * (size + 140) - 70 + y * slant) % (size + 140) - 70
    local dx = len * slant
    local hw = base_w * 0.5

    quad[1], quad[2] = x0 - dx - hw, y - len
    quad[3], quad[4] = x0 - dx + hw, y - len
    quad[5], quad[6] = x0 + hw, y
    quad[7], quad[8] = x0 - hw, y
    gfx:warp_layer("slate_rain", quad)
  end
  gfx:restore()
end

local function draw_snow(gfx, size, now, intensity, layer_band)
  if intensity <= 0 then
    return
  end
  local is_near = layer_band == "near"
  local count = math.floor((is_near and 16 or 42) * intensity + 0.5)
  local base_speed = is_near and 54 or 30
  local base_r = is_near and 11.0 or 6.4
  local alpha = is_near and 0.68 or 0.72
  local seed_off = is_near and 700 or 500

  gfx:save()
  gfx:alpha(alpha)
  for i = 1, count do
    local s = i + seed_off
    local speed = base_speed * (0.68 + 0.65 * hash(s, 1))
    local r = base_r * (0.70 + 0.60 * hash(s, 2))
    local span = size + 40
    local y = ((hash(s, 3) * span + now * speed) % span) - 20
    local sway_amp = (is_near and 24 or 14) * (0.6 + 0.8 * hash(s, 5))
    local sway_freq = 0.55 + 0.75 * hash(s, 6)
    local phase = hash(s, 7) * 6.283
    local x = (hash(s, 4) * (size + 40) - 20) + math.sin(now * sway_freq + phase) * sway_amp
    local spin = (hash(s, 8) - 0.5) * 1.2
    local rot = phase + now * spin
    local ca = math.cos(rot) * r
    local sa = math.sin(rot) * r

    quad[1], quad[2] = x - ca + sa, y - sa - ca
    quad[3], quad[4] = x + ca + sa, y + sa - ca
    quad[5], quad[6] = x + ca - sa, y + sa + ca
    quad[7], quad[8] = x - ca - sa, y - sa + ca
    gfx:warp_layer("slate_flake", quad)
  end
  gfx:restore()
end

local function draw_hail(gfx, size, now, intensity, layer_band)
  if intensity <= 0 then
    return
  end
  local is_near = layer_band == "near"
  local count = math.floor((is_near and 14 or 36) * intensity + 0.5)
  local base_speed = is_near and 440 or 290
  local base_r = is_near and 5.6 or 3.5
  local slant = 0.14
  local alpha = is_near and 0.80 or 0.72
  local seed_off = is_near and 1100 or 900

  gfx:save()
  gfx:alpha(alpha)
  for i = 1, count do
    local s = i + seed_off
    local speed = base_speed * (0.80 + 0.45 * hash(s, 1))
    local r = base_r * (0.72 + 0.56 * hash(s, 2))
    local span = size + 40
    local y = ((hash(s, 3) * span + now * speed) % span) - 20
    local x = (hash(s, 4) * (size + 100) - 50 + y * slant) % (size + 100) - 50

    quad[1], quad[2] = x - r, y - r
    quad[3], quad[4] = x + r, y - r
    quad[5], quad[6] = x + r, y + r
    quad[7], quad[8] = x - r, y + r
    gfx:warp_layer("slate_hail", quad)
  end
  gfx:restore()
end

local function draw_lightning(gfx, size, now, has_lightning)
  if not has_lightning then
    return
  end
  local cycle = 7.4
  local slot = math.floor(now / cycle)
  local t_in = now - slot * cycle
  local trigger = 1.2 + hash(slot, 9) * 3.8
  local dt = t_in - trigger
  if dt >= 0 and dt < 0.34 then
    local a = 0
    if dt < 0.08 then
      a = 0.22 * (1 - dt / 0.08)
    elseif dt > 0.13 and dt < 0.32 then
      a = 0.16 * (1 - (dt - 0.13) / 0.19)
    end
    if a > 0.01 then
      gfx:rect(0, 0, size, size, color.with_alpha(PR.flash_color, a))
    end
  end
end

local function draw_hvac_wash(gfx, size, c, wash_col, strength, now)
  if strength <= 0.005 or not wash_col then
    return
  end
  gfx:layer("slate_hvac_glow", tostring(size), function(g)
    g:radial_glow(c, c, c, 96)
  end, size, size)

  local breathe = 0.5 + 0.5 * math.sin(now * 1.15)
  local fill_a = W.fill_alpha * strength
  local glow_a = (W.glow_base + W.glow_pulse * breathe) * strength
  gfx:circle(c, c, c, color.with_alpha(wash_col, fill_a))
  gfx:paint_layer("slate_hvac_glow", color.with_alpha(wash_col, glow_a))
end

local function temp_to_angle(t, value)
  return R.from + thermostat.fraction(t, value) * (R.to - R.from)
end

local function is_locked(ui)
  local dev = ui.nest and ui.nest.device
  return dev and dev.temperature_lock == true
end

local function resolve_status(ui, t)
  if t.range then
    local is_lo = t.range == "low"
    local verb = t.range_editing and tr("SET") or tr("SELECT")
    local side = is_lo and tr("HEAT") or tr("COOL")
    return is_lo and C.heat_accent or C.cool_accent, verb .. " " .. side
  end
  if t.safety then
    local lbl = t.hvac == "heating" and tr("SAFETY HEAT")
      or (t.hvac == "cooling" and tr("SAFETY COOL") or tr("SAFETY TEMP"))
    local col = t.hvac == "cooling" and C.cool_accent or C.locked
    return col, lbl
  end
  if t.mode == "off" then
    return C.off, tr("OFF")
  end
  if t.hvac == "heating" then
    local lbl = t.emergency and tr("EMERGENCY HEAT")
      or (t.aux and tr("AUX HEAT"))
      or (t.alt and t.alt > 0 and tr("ALT HEAT"))
      or (t.preconditioning and tr("PREHEATING"))
      or tr("HEATING")
    if t.stage and t.stage >= 2 then
      lbl = lbl .. string.format(" · %s %d", tr("STAGE"), math.floor(t.stage))
    end
    if t.time_to_target and t.time_to_target > 0 then
      lbl = lbl .. string.format(" · %dm", math.floor(t.time_to_target + 0.5))
    end
    return C.heat_accent, lbl
  end
  if t.hvac == "cooling" then
    local lbl = t.preconditioning and tr("PRECOOLING") or tr("COOLING")
    if t.stage and t.stage >= 2 then
      lbl = lbl .. string.format(" · %s %d", tr("STAGE"), math.floor(t.stage))
    end
    if t.time_to_target and t.time_to_target > 0 then
      lbl = lbl .. string.format(" · %dm", math.floor(t.time_to_target + 0.5))
    end
    return C.cool_accent, lbl
  end
  if t.eco or t.mode == "eco" then
    return C.eco, tr("ECO")
  end
  if t.mode == "heat-cool" then
    return C.idle, tr("HEAT · COOL")
  end
  if t.mode == "cool" then
    return C.cool_accent, tr("COOL")
  end
  return C.heat_accent, tr("HEAT")
end

local function clock_label(clock)
  local txt = thermostat.time_text(clock)
  if clock.twelve_hour then
    return txt .. (clock.hour < 12 and " AM" or " PM")
  end
  return txt
end

local function draw_leaf(gfx, cx, cy, col)
  gfx:polygon({
    cx - 5.5, cy + 4.2,
    cx - 6.0, cy - 1.8,
    cx - 1.2, cy - 6.6,
    cx + 6.0, cy - 7.1,
    cx + 5.5, cy + 0.7,
    cx + 0.7, cy + 5.5,
  }, col)
  gfx:line(cx - 5.0, cy + 4.6, cx + 2.6, cy - 3.1, 1.4, C.surface)
end

local function draw_droplet(gfx, cx, cy, col, s)
  s = s or 1.0
  gfx:circle(cx, cy + 2.2 * s, 4.0 * s, col)
  gfx:polygon({ cx, cy - 5.8 * s, cx + 3.8 * s, cy + 1.2 * s, cx - 3.8 * s, cy + 1.2 * s }, col)
end

local function draw_snowflake(gfx, cx, cy, r, col)
  local dx = r * 0.866
  local dy = r * 0.5
  gfx:lines({
    cx, cy - r, cx, cy + r,
    cx - dx, cy - dy, cx + dx, cy + dy,
    cx - dx, cy + dy, cx + dx, cy - dy,
  }, 1.25, col)
end

local function draw_hailstone(gfx, cx, cy, r, col)
  gfx:polygon({ cx, cy - r, cx + r * 0.85, cy, cx, cy + r, cx - r * 0.85, cy }, col)
end

local function draw_wind_stream(gfx, x0, x1, y, curl_r, up, col)
  gfx:line(x0, y, x1, y, 1.7, col)
  if up then
    gfx:arc(x1, y - curl_r, curl_r, 0, 180, 1.6, col)
  else
    gfx:arc(x1, y + curl_r, curl_r, 0, 180, 1.6, col)
  end
end

local function has_weather_icon(cond)
  local c = cond and string.lower(cond) or ""
  return c ~= "" and c ~= "none"
end

local function draw_bolt(gfx, cx, cy, s, col)
  -- Bold zigzag lightning bolt (two convex triangles for fast GPU rendering).
  gfx:polygon({ cx + 1.8 * s, cy, cx - 2.6 * s, cy + 5.6 * s, cx + 1.4 * s, cy + 5.6 * s }, col)
  gfx:polygon({ cx - 0.8 * s, cy + 4.6 * s, cx + 3.4 * s, cy + 4.6 * s, cx - 1.8 * s, cy + 10.6 * s }, col)
end

local function draw_weather_icon(gfx, cx, cy, cond, col)
  local c = cond and string.lower(cond) or ""
  if c == "" or c == "none" then
    return
  elseif c == "sunny" then
    gfx:circle(cx, cy, 5.5, C.heat)
    gfx:ring(cx, cy, 9.0, 1.5, color.with_alpha(C.heat, 0.55))
  elseif c == "clear-night" then
    -- Sculpted solid crescent moon with tapered horns (zero background cutout).
    local mx, my = cx + 1.0, cy + 0.2
    local steps = 16
    for i = 0, steps do
      local f = i / steps
      local ang = 122 + f * 212
      local rad = 0.45 + (math.sin(f * math.pi) ^ 0.82) * 3.15
      local px, py = geom.polar(0, 6.4 - rad * 0.55, ang)
      gfx:circle(mx + px, my + py, rad, col)
    end
  elseif c == "exceptional" then
    gfx:polygon({ cx, cy - 8.2, cx + 8.6, cy + 7.2, cx - 8.6, cy + 7.2 }, C.locked)
    gfx:line(cx, cy - 3.6, cx, cy + 1.8, 1.9, C.surface)
    gfx:circle(cx, cy + 4.6, 1.2, C.surface)
  elseif c == "fog" then
    -- 4 clean, staggered rounded mist bars.
    gfx:rect(cx - 8.2, cy - 6.8, 13.4, 2.5, color.with_alpha(col, 0.95), 1.25)
    gfx:rect(cx - 5.2, cy - 2.4, 14.4, 2.5, color.with_alpha(col, 0.85), 1.25)
    gfx:rect(cx - 8.6, cy + 2.0, 15.2, 2.5, color.with_alpha(col, 0.70), 1.25)
    gfx:rect(cx - 4.0, cy + 6.4, 11.4, 2.5, color.with_alpha(col, 0.52), 1.25)
  elseif c == "windy" then
    draw_wind_stream(gfx, cx - 7.5, cx + 3.8, cy - 3.5, 2.3, true, col)
    draw_wind_stream(gfx, cx - 8.5, cx + 6.2, cy + 1.2, 2.4, true, color.with_alpha(col, 0.90))
    draw_wind_stream(gfx, cx - 5.5, cx + 2.8, cy + 5.6, 2.1, false, color.with_alpha(col, 0.70))
  elseif c == "windy-variant" then
    -- Clean cloud upper-left with two wind gusts sweeping clear below and to the right.
    gfx:circle(cx - 5.2, cy - 1.4, 3.6, col)
    gfx:circle(cx - 1.2, cy - 3.6, 4.6, col)
    gfx:circle(cx + 3.0, cy - 1.2, 3.2, col)
    gfx:rect(cx - 5.4, cy - 1.2, 8.8, 3.4, col, 1.5)
    draw_wind_stream(gfx, cx - 7.5, cx + 6.8, cy + 5.0, 1.9, true, color.with_alpha(col, 0.90))
    draw_wind_stream(gfx, cx - 4.8, cx + 3.8, cy + 8.2, 1.6, false, color.with_alpha(col, 0.68))
  else
    if c == "partlycloudy" then
      gfx:circle(cx + 5.2, cy - 4.4, 3.6, C.heat)
    end
    local cloud_y = (string.find(c, "rain") or c == "pouring" or string.find(c, "lightning") or string.find(c, "snow") or c == "hail") and -1.6 or 0.0
    gfx:circle(cx - 4.2, cy + 1.5 + cloud_y, 4.8, col)
    gfx:circle(cx + 1.3, cy - 1.3 + cloud_y, 6.0, col)
    gfx:circle(cx + 6.8, cy + 2.0 + cloud_y, 4.2, col)
    gfx:rect(cx - 4.8, cy + 1.8 + cloud_y, 12.1, 4.6, col, 2.1)
    if string.find(c, "lightning") then
      if string.find(c, "rain") then
        draw_bolt(gfx, cx + 0.4, cy + 3.8, 0.96, C.locked)
        gfx:line(cx - 4.8, cy + 6.8, cx - 6.2, cy + 11.2, 1.6, C.cool_accent)
        gfx:line(cx + 5.4, cy + 6.8, cx + 4.0, cy + 11.2, 1.6, C.cool_accent)
      else
        draw_bolt(gfx, cx - 2.6, cy + 3.8, 0.94, C.locked)
        draw_bolt(gfx, cx + 3.6, cy + 4.4, 0.80, C.locked)
      end
    elseif string.find(c, "snow") and string.find(c, "rain") then
      gfx:lines({
        cx - 4.8, cy + 6.8, cx - 6.2, cy + 11.2,
        cx + 6.4, cy + 6.8, cx + 5.0, cy + 11.2,
      }, 1.6, C.cool_accent)
      draw_snowflake(gfx, cx + 0.8, cy + 9.2, 3.2, C.cool)
    elseif c == "pouring" then
      gfx:lines({
        cx - 6.0, cy + 6.4, cx - 7.8, cy + 11.8,
        cx - 2.8, cy + 6.4, cx - 4.6, cy + 12.2,
        cx + 0.4, cy + 6.4, cx - 1.4, cy + 11.8,
        cx + 3.6, cy + 6.4, cx + 1.8, cy + 12.2,
        cx + 6.8, cy + 6.4, cx + 5.0, cy + 11.8,
      }, 1.5, C.cool_accent)
    elseif string.find(c, "rain") then
      gfx:lines({
        cx - 4.2, cy + 6.8, cx - 5.6, cy + 11.2,
        cx + 0.4, cy + 6.8, cx - 1.0, cy + 11.2,
        cx + 5.0, cy + 6.8, cx + 3.6, cy + 11.2,
      }, 1.6, C.cool_accent)
    elseif string.find(c, "snow") then
      draw_snowflake(gfx, cx - 3.2, cy + 9.2, 3.4, C.cool)
      draw_snowflake(gfx, cx + 3.6, cy + 9.2, 3.4, C.cool)
    elseif c == "hail" then
      draw_hailstone(gfx, cx - 4.4, cy + 8.4, 2.2, C.white)
      draw_hailstone(gfx, cx + 0.4, cy + 10.8, 2.2, C.cool)
      draw_hailstone(gfx, cx + 4.8, cy + 8.4, 2.2, C.white)
    end
  end
end

local function draw_lock(gfx, cx, cy, col)
  -- Crisp minimalist padlock icon (shackle arc + rounded body).
  gfx:arc(cx, cy - 2.2, 3.3, 270, 450, 1.6, col)
  gfx:rect(cx - 5.2, cy - 1.4, 10.4, 8.0, col, 2.0)
  gfx:circle(cx, cy + 2.4, 1.3, C.surface)
end

local function draw_status_eyebrow(gfx, c, accent, label, leaf_on, locked, fan_on, sunblock, running)
  local text = label
  if sunblock then
    text = text .. " · " .. tr("SUNBLOCK")
  end
  if fan_on and not running then
    text = text .. " · " .. tr("FAN")
  end
  local opts = { font = "medium", size = 26.0, spacing = 1.4 }
  local tw = gfx:measure(text, opts)
  local dot_w = 21.0
  local leaf_w = leaf_on and 28 or 0
  local lock_w = locked and 26 or 0
  local total = dot_w + tw + leaf_w + lock_w
  local x0 = c - total / 2

  gfx:circle(x0 + 6.0, L.status_y - 8.4, 6.0, accent)
  gfx:text(text, x0 + dot_w, L.status_y, {
    font = "medium",
    size = 26.0,
    spacing = 1.4,
    color = accent,
    align = "left",
  })
  local icon_x = x0 + dot_w + tw
  if leaf_on then
    gfx:save()
    gfx:translate(icon_x + 17, L.status_y - 8.4)
    gfx:scale(1.42, 1.42)
    draw_leaf(gfx, 0, 0, C.eco)
    gfx:restore()
    icon_x = icon_x + leaf_w
  end
  if locked then
    gfx:save()
    gfx:translate(icon_x + 16, L.status_y - 8.6)
    gfx:scale(1.42, 1.42)
    draw_lock(gfx, 0, 0, C.text_muted)
    gfx:restore()
  end
end

local function draw_hero_temp(gfx, c, value, unit, col)
  local whole, half = thermostat.digits(value, unit)
  local main_opts = { font = "light", size = 184, color = col, align = "left" }
  local w_main = gfx:measure(whole, main_opts)

  if half then
    local frac_txt = "." .. half
    local frac_opts = { font = "light", size = 66, color = C.text_muted, align = "left" }
    local w_frac = gfx:measure(frac_txt, frac_opts)
    local start_x = c - (w_main + w_frac + 5) / 2
    gfx:text(whole, start_x, L.hero_y, main_opts)
    gfx:text(frac_txt, start_x + w_main + 2, L.hero_y - 4, frac_opts)
    gfx:ring(start_x + w_main + w_frac + 13, L.hero_y - 117, 9.0, 2.8, C.text_muted)
  else
    local start_x = c - w_main / 2
    gfx:text(whole, start_x, L.hero_y, main_opts)
    gfx:ring(start_x + w_main + 15, L.hero_y - 115, 10.2, 3.0, C.text_muted)
  end
end

local function draw_heat_cool_hero(gfx, c, t)
  local lo_txt = thermostat.text(t.low, t.unit) .. "°"
  local hi_txt = thermostat.text(t.high, t.unit) .. "°"
  local lo_active = t.range == "low"
  local hi_active = t.range == "high"
  local lo_col = hi_active and C.text_dim or C.text
  local hi_col = lo_active and C.text_dim or C.text

  gfx:text(lo_txt, c - 96, L.hero_hc_y, { font = "light", size = 96, color = lo_col, align = "center" })
  gfx:text("–", c, L.hero_hc_y - 10, { font = "light", size = 50, color = C.text_dim, align = "center" })
  gfx:text(hi_txt, c + 96, L.hero_hc_y, { font = "light", size = 96, color = hi_col, align = "center" })

  gfx:rect(c - 128, L.hero_hc_y + 18, 60, 4.2, color.with_alpha(C.heat_accent, hi_active and 0.35 or 1.0), 2.1)
  gfx:rect(c + 64, L.hero_hc_y + 18, 60, 4.2, color.with_alpha(C.cool_accent, lo_active and 0.35 or 1.0), 2.1)
end

local function draw_indoor_row(gfx, c, t, big)
  local sz = big and 34 or 31.5
  local y = big and 322 or L.indoor_y
  local s = big and 1.52 or 1.42
  local cur_txt = t.current ~= nil and (thermostat.text(t.current, t.unit) .. "°") or "—"
  local left_txt = tr("Indoor") .. " " .. cur_txt
  local opts = { font = "medium", size = sz }
  if not t.humidity then
    gfx:text(left_txt, c, y, { font = "medium", size = sz, color = C.text_muted, align = "center" })
    return
  end
  local hum_txt = string.format("%d%%", math.floor(t.humidity + 0.5))
  local w_left = gfx:measure(left_txt, opts)
  local w_hum = gfx:measure(hum_txt, opts)
  local gap = 24 * s
  local drop_w = 15.5 * s
  local total = w_left + gap + drop_w + w_hum
  local x0 = c - total / 2

  gfx:text(left_txt, x0, y, { font = "medium", size = sz, color = C.text_muted, align = "left" })
  gfx:circle(x0 + w_left + gap / 2, y - 6.0 * s, 2.2 * s, C.text_dim)
  draw_droplet(gfx, x0 + w_left + gap + 5.0 * s, y - 7.2 * s, C.humidity, s)
  gfx:text(hum_txt, x0 + w_left + gap + 16.0 * s, y, {
    font = "medium",
    size = sz,
    color = C.text_muted,
    align = "left",
  })
end

local function resolve_weather_range(weather)
  local fc = weather.forecast
  local daily = fc and fc.daily
  local today = daily and daily[1]
  local lo_c = today and today.temp_low_c
  local hi_c = today and today.temp_high_c
  if lo_c ~= nil and hi_c ~= nil and hi_c > lo_c then
    return lo_c, hi_c
  end

  local hourly = fc and fc.hourly
  if type(hourly) == "table" and #hourly > 0 then
    local h_lo = weather.temp_c
    local h_hi = weather.temp_c
    local limit = math.min(#hourly, 24)
    for i = 1, limit do
      local tc = hourly[i] and hourly[i].temp_c
      if type(tc) == "number" then
        if h_lo == nil or tc < h_lo then
          h_lo = tc
        end
        if h_hi == nil or tc > h_hi then
          h_hi = tc
        end
      end
    end
    if h_lo ~= nil and h_hi ~= nil and h_hi > h_lo then
      return h_lo, h_hi
    end
  end

  local tomorrow = daily and daily[2]
  local t_lo = tomorrow and tomorrow.temp_low_c
  local t_hi = tomorrow and tomorrow.temp_high_c
  if t_lo ~= nil and t_hi ~= nil and t_hi > t_lo then
    return t_lo, t_hi
  end

  return nil, nil
end

local function draw_weather_row(gfx, c, ui, t)
  local weather = ui.nest and ui.nest.weather
  if not weather or weather.temp_c == nil then
    return
  end
  local out_val = thermostat.shown(weather.temp_c, t.unit)
  local out_txt = thermostat.text(out_val, t.unit) .. "°"
  local opts_main = { font = "medium", size = 31.0 }
  local opts_sm = { font = "medium", size = 26.0 }

  local lo_c, hi_c = resolve_weather_range(weather)
  local show_icon = has_weather_icon(weather.condition)
  local icon_w = show_icon and 34 or 0

  if lo_c ~= nil and hi_c ~= nil and hi_c > lo_c then
    local lo_val = thermostat.shown(lo_c, t.unit)
    local hi_val = thermostat.shown(hi_c, t.unit)
    local lo_txt = thermostat.text(lo_val, t.unit) .. "°"
    local hi_txt = thermostat.text(hi_val, t.unit) .. "°"
    local w_out = gfx:measure(out_txt, opts_main)
    local w_lo = gfx:measure(lo_txt, opts_sm)
    local w_hi = gfx:measure(hi_txt, opts_sm)
    local bar_w = 68
    local total = icon_w + w_out + 12 + w_lo + 8 + bar_w + 8 + w_hi
    local x = c - total / 2

    if show_icon then
      gfx:save()
      gfx:translate(x + 12.0, L.weather_y - 10.0)
      gfx:scale(1.42, 1.42)
      draw_weather_icon(gfx, 0, 0, weather.condition, C.text_muted)
      gfx:restore()
      x = x + icon_w
    end
    gfx:text(out_txt, x, L.weather_y, { font = "medium", size = 31.0, color = C.text, align = "left" })
    x = x + w_out + 12
    gfx:text(lo_txt, x, L.weather_y - 0.5, { font = "medium", size = 26.0, color = C.text_dim, align = "left" })
    x = x + w_lo + 8

    local by = L.weather_y - 10.0
    gfx:rect(x, by - 3.7, bar_w, 7.4, C.bar_bg, 3.7)
    local frac = anim.clamp((out_val - lo_val) / (hi_val - lo_val), 0, 1)
    local fill_w = math.max(11, bar_w * frac)
    gfx:rect(x, by - 3.7, fill_w, 7.4, color.mix(C.cool_accent, C.heat_accent, frac), 3.7)
    gfx:circle(x + bar_w * frac, by, 6.6, C.white)

    x = x + bar_w + 8
    gfx:text(hi_txt, x, L.weather_y - 0.5, { font = "medium", size = 26.0, color = C.text_dim, align = "left" })
  else
    local w_out = gfx:measure(out_txt, opts_main)
    local x = c - (icon_w + w_out) / 2
    if show_icon then
      gfx:save()
      gfx:translate(x + 12.0, L.weather_y - 10.0)
      gfx:scale(1.42, 1.42)
      draw_weather_icon(gfx, 0, 0, weather.condition, C.text_muted)
      gfx:restore()
    end
    gfx:text(out_txt, x + icon_w, L.weather_y, { font = "medium", size = 31.0, color = C.text_muted, align = "left" })
  end
end

local function draw_active_arc_pulse(gfx, c, cur_a, tgt_a, accent, head_col, now)
  local span = tgt_a - cur_a
  if math.abs(span) < 0.8 then
    return
  end
  local cycle = 2.6
  local frac = (now % cycle) / cycle
  if frac > 0.68 then
    return
  end
  local p = anim.ease_in_out(frac / 0.68)
  local strength = math.sin((frac / 0.68) * math.pi)
  local head_a = cur_a + span * p
  local tail_a = cur_a + span * math.max(0, p - 0.36)
  local a0, a1 = math.min(tail_a, head_a), math.max(tail_a, head_a)
  if a1 - a0 > 0.4 then
    local start_c = tail_a <= head_a and color.with_alpha(accent, 0.0) or color.with_alpha(head_col, 0.92 * strength)
    local stop_c = tail_a <= head_a and color.with_alpha(head_col, 0.92 * strength) or color.with_alpha(accent, 0.0)
    gfx:gradient_arc(c, c, R.r, a0, a1, R.active_w + 2.6, start_c, stop_c)
  end
  local px, py = geom.polar(c, R.r, head_a)
  gfx:circle(px, py, 8.5, color.with_alpha(accent, 0.36 * strength))
  gfx:circle(px, py, 3.4, color.with_alpha(head_col, 0.94 * strength))
end

local function draw_directional_arc(gfx, c, cur_a, tgt_a, accent)
  local a0, a1 = math.min(cur_a, tgt_a), math.max(cur_a, tgt_a)
  if a1 - a0 <= 0.5 then
    return
  end
  local start_c = cur_a <= tgt_a and color.with_alpha(accent, 0.25) or accent
  local stop_c = cur_a <= tgt_a and accent or color.with_alpha(accent, 0.25)
  gfx:gradient_arc(c, c, R.r, a0, a1, R.active_w, start_c, stop_c)
end

function home.draw(gfx, ui)
  local size = ui.dial.size
  local c = size / 2
  local t = ui.thermostat
  local accent, status_text = resolve_status(ui, t)
  local animating = false

  local running = thermostat.running(t)
  local dt = last_now and math.max(0, math.min(0.2, ui.now - last_now)) or 0
  last_now = ui.now
  local desired_run = running and 1 or 0
  if prev_hvac == nil then
    run_p = desired_run
  elseif dt > 0 then
    local rate = running and 2.4 or 1.8
    local next_run = run_p + (desired_run - run_p) * (1 - math.exp(-rate * dt))
    run_p = math.abs(next_run - desired_run) < 0.006 and desired_run or next_run
  else
    run_p = desired_run
  end
  prev_hvac = running and t.hvac or "idle"
  if t.hvac == "heating" then
    last_hvac_col = W.heat
  elseif t.hvac == "cooling" then
    last_hvac_col = W.cool
  end
  if running or (run_p > 0.005 and run_p < 0.995) then
    animating = true
  end

  local weather = ui.nest and ui.nest.weather
  local rain_amt, snow_amt, hail_amt, has_lightning = precip_profile(weather and weather.condition)
  local has_precip = rain_amt > 0 or snow_amt > 0 or hail_amt > 0 or has_lightning
  if has_precip then
    animating = true
  end

  -- 1. Matte slate-gray surface + subtle whole-screen HVAC color wash + far precipitation.
  gfx:clear(C.bg)
  local track_col = (t.mode == "off" or (t.mode == "heat-cool" and not running))
    and C.track
    or color.mix(C.track, accent, 0.18)
  gfx:layer("slate_surface", track_col, function(g)
    g:circle(c, c, 232, C.surface)
    g:ring(c, c, 231.5, 1.4, C.rim)
    g:arc(c, c, R.r, R.from, R.to, R.track_w, track_col)
  end, size, size)
  gfx:paint_layer("slate_surface")

  draw_hvac_wash(gfx, size, c, last_hvac_col, run_p, ui.now)

  if has_precip then
    ensure_precip_sprites(gfx)
    draw_rain(gfx, size, ui.now, rain_amt, "far")
    draw_snow(gfx, size, ui.now, snow_amt, "far")
    draw_hail(gfx, size, ui.now, hail_amt, "far")
    draw_lightning(gfx, size, ui.now, has_lightning)
  end

  -- 2. Active HVAC arc + prominent indoor radial tick + target dot with turn pulse.
  local cur_a = temp_to_angle(t, t.current)
  local turned_dt = ui.now - (ui.changed.turned or -10)
  local turning = turned_dt >= 0 and turned_dt < 0.45
  if turning then
    animating = true
  end

  local dev = ui.nest and ui.nest.device
  local eco_lo = (t.eco or t.mode == "eco")
    and dev
    and dev.away_temperature_low_enabled
    and type(dev.away_temperature_low) == "number"
    and thermostat.shown(dev.away_temperature_low, t.unit)
    or nil
  local eco_hi = (t.eco or t.mode == "eco")
    and dev
    and dev.away_temperature_high_enabled
    and type(dev.away_temperature_high) == "number"
    and thermostat.shown(dev.away_temperature_high, t.unit)
    or nil

  if t.mode == "heat-cool" then
    local lo_a, m1 = follow_low(temp_to_angle(t, t.low + (t.range == "low" and t.nudge or 0)), ui.now)
    local hi_a, m2 = follow_high(temp_to_angle(t, t.high + (t.range == "high" and t.nudge or 0)), ui.now)
    animating = animating or m1 or m2
    if hi_a - lo_a > 0.5 then
      gfx:gradient_arc(c, c, R.r, lo_a, hi_a, R.active_w, C.heat_accent, C.cool_accent)
    end
    local lx, ly = geom.polar(c, R.r, lo_a)
    local hx, hy = geom.polar(c, R.r, hi_a)
    gfx:circle(lx, ly, 6.2, C.heat_accent)
    gfx:circle(hx, hy, 6.2, C.cool_accent)
    if running then
      local anim_tgt = t.hvac == "heating" and lo_a or hi_a
      draw_active_arc_pulse(gfx, c, cur_a, anim_tgt, accent, C.white, ui.now)
    end
  elseif eco_lo and eco_hi and eco_hi > eco_lo then
    local lo_a = temp_to_angle(t, eco_lo)
    local hi_a = temp_to_angle(t, eco_hi)
    gfx:gradient_arc(c, c, R.r, lo_a, hi_a, R.active_w, color.mix(C.heat_accent, C.eco, 0.4), color.mix(C.cool_accent, C.eco, 0.4))
    local lx, ly = geom.polar(c, R.r, lo_a)
    local hx, hy = geom.polar(c, R.r, hi_a)
    gfx:circle(lx, ly, 5.6, C.eco)
    gfx:circle(hx, hy, 5.6, C.eco)
    if running then
      local anim_tgt = t.hvac == "heating" and lo_a or hi_a
      draw_active_arc_pulse(gfx, c, cur_a, anim_tgt, accent, C.white, ui.now)
    end
  elseif t.mode ~= "off" then
    local tgt_a, m = follow_target(temp_to_angle(t, t.target + t.nudge), ui.now)
    animating = animating or m
    draw_directional_arc(gfx, c, cur_a, tgt_a, accent)
    if running then
      draw_active_arc_pulse(gfx, c, cur_a, tgt_a, accent, C.white, ui.now)
    end
    local tx, ty = geom.polar(c, R.r, tgt_a)
    local halo_r = turning and (14 + (1 - anim.ease_out(turned_dt / 0.45)) * 5) or 12
    gfx:circle(tx, ty, halo_r, color.with_alpha(accent, turning and 0.30 or 0.16))
    gfx:circle(tx, ty, 6.2, C.white)
  end

  -- Prominent current indoor radial tick.
  local cx1, cy1 = geom.polar(c, R.cur_inner, cur_a)
  local cx2, cy2 = geom.polar(c, R.cur_outer, cur_a)
  gfx:line(cx1, cy1, cx2, cy2, 3.0, C.cur_marker)
  local cdx, cdy = geom.polar(c, R.r, cur_a)
  gfx:circle(cdx, cdy, 3.6, C.cur_marker)

  -- 3. Eyebrow, hero temperature, indoor/humidity, outdoor weather bar, clock.
  local locked = is_locked(ui)
  if t.mode == "off" and not t.safety then
    if locked then
      draw_lock(gfx, c, L.status_y - 6.0, C.text_muted)
    end
    gfx:text(tr("Off"), c, L.hero_y - 36, { font = "light", size = 148, color = C.text_muted, align = "center" })
  else
    draw_status_eyebrow(gfx, c, accent, status_text, t.leaf_on, locked, ui.fan_on, t.sunblock, running)
    if t.mode == "off" then
      gfx:text(tr("Off"), c, L.hero_y - 10, { font = "light", size = 112, color = C.text_muted, align = "center" })
    elseif t.mode == "heat-cool" then
      draw_heat_cool_hero(gfx, c, t)
    elseif eco_lo and eco_hi and ui.nest.shared and ui.nest.shared.target_temperature_type == "range" then
      draw_heat_cool_hero(gfx, c, { low = eco_lo, high = eco_hi, unit = t.unit })
    else
      draw_hero_temp(gfx, c, t.target, t.unit, C.text)
    end
  end

  local has_weather = weather ~= nil and weather.temp_c ~= nil
  draw_indoor_row(gfx, c, t, not has_weather)
  if has_weather then
    draw_weather_row(gfx, c, ui, t)
  end
  gfx:text(clock_label(ui.clock), c, has_weather and L.clock_y or 424, {
    font = "medium",
    size = has_weather and 47.0 or 50,
    color = C.text_dim,
    align = "center",
  })

  if rain_amt > 0 or snow_amt > 0 or hail_amt > 0 then
    draw_rain(gfx, size, ui.now, rain_amt, "near")
    draw_snow(gfx, size, ui.now, snow_amt, "near")
    draw_hail(gfx, size, ui.now, hail_amt, "near")
  end

  if not animating then
    gfx:wake(thermostat.next_minute(ui.clock))
  end
  return animating
end

return home
