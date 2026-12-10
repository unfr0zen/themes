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

local home = {}

local follow_target = anim.follower(0.08, 0.08)
local follow_low = anim.follower(0.08, 0.08)
local follow_high = anim.follower(0.08, 0.08)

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

local function draw_weather_icon(gfx, cx, cy, cond, col)
  local c = cond and string.lower(cond) or ""
  if c == "sunny" then
    gfx:circle(cx, cy, 5.5, C.heat)
    gfx:ring(cx, cy, 9.0, 1.5, color.with_alpha(C.heat, 0.55))
  elseif c == "clear-night" then
    gfx:circle(cx, cy, 6.8, col)
    gfx:circle(cx + 3.4, cy - 2.4, 5.7, C.surface)
  elseif c == "exceptional" then
    gfx:polygon({ cx, cy - 8.2, cx + 8.6, cy + 7.2, cx - 8.6, cy + 7.2 }, C.locked)
    gfx:line(cx, cy - 3.6, cx, cy + 1.8, 1.9, C.surface)
    gfx:circle(cx, cy + 4.6, 1.2, C.surface)
  elseif c == "fog" then
    -- Soft cloud over 3 staggered, fading mist bars.
    gfx:circle(cx - 3.6, cy - 2.0, 3.8, col)
    gfx:circle(cx + 1.2, cy - 4.0, 4.8, col)
    gfx:circle(cx + 5.8, cy - 1.6, 3.3, col)
    gfx:rect(cx - 4.2, cy - 1.8, 10.6, 3.6, col, 1.6)
    gfx:line(cx - 7.0, cy + 4.4, cx + 6.0, cy + 4.4, 1.6, color.with_alpha(col, 0.85))
    gfx:line(cx - 5.2, cy + 7.6, cx + 7.6, cy + 7.6, 1.6, color.with_alpha(col, 0.65))
    gfx:line(cx - 6.4, cy + 10.8, cx + 4.6, cy + 10.8, 1.5, color.with_alpha(col, 0.45))
  elseif c == "windy" then
    draw_wind_stream(gfx, cx - 7.5, cx + 3.8, cy - 3.5, 2.3, true, col)
    draw_wind_stream(gfx, cx - 8.5, cx + 6.2, cy + 1.2, 2.4, true, color.with_alpha(col, 0.90))
    draw_wind_stream(gfx, cx - 5.5, cx + 2.8, cy + 5.6, 2.1, false, color.with_alpha(col, 0.70))
  elseif c == "windy-variant" then
    -- Compact cloud + 2 curled wind streams sweeping below.
    gfx:circle(cx - 3.8, cy - 2.8, 3.5, col)
    gfx:circle(cx + 0.6, cy - 4.6, 4.4, col)
    gfx:circle(cx + 4.8, cy - 2.4, 3.0, col)
    gfx:rect(cx - 4.2, cy - 2.6, 9.4, 3.2, col, 1.4)
    draw_wind_stream(gfx, cx - 7.0, cx + 5.5, cy + 3.6, 2.1, true, color.with_alpha(col, 0.90))
    draw_wind_stream(gfx, cx - 4.5, cx + 3.2, cy + 7.6, 1.9, false, color.with_alpha(col, 0.68))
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
      -- Bold zigzag lightning bolt (two convex triangles for fast GPU rendering).
      gfx:polygon({ cx + 1.8, cy + 3.6, cx - 2.8, cy + 9.4, cx + 1.4, cy + 9.4 }, C.locked)
      gfx:polygon({ cx - 0.8, cy + 8.4, cx + 3.6, cy + 8.4, cx - 1.8, cy + 14.4 }, C.locked)
      if string.find(c, "rain") then
        gfx:line(cx - 4.8, cy + 6.8, cx - 6.2, cy + 11.2, 1.6, C.cool_accent)
        gfx:line(cx + 5.4, cy + 6.8, cx + 4.0, cy + 11.2, 1.6, C.cool_accent)
      end
    elseif string.find(c, "snow") and string.find(c, "rain") then
      gfx:line(cx - 3.2, cy + 6.8, cx - 4.8, cy + 11.4, 1.6, C.cool_accent)
      draw_snowflake(gfx, cx + 3.2, cy + 9.2, 3.4, C.cool)
    elseif c == "pouring" then
      gfx:lines({
        cx - 5.2, cy + 6.4, cx - 7.0, cy + 11.8,
        cx - 1.4, cy + 6.4, cx - 3.2, cy + 12.2,
        cx + 2.4, cy + 6.4, cx + 0.6, cy + 11.8,
        cx + 6.2, cy + 6.4, cx + 4.4, cy + 12.2,
      }, 1.6, C.cool_accent)
    elseif string.find(c, "rain") then
      gfx:lines({
        cx - 2.6, cy + 6.8, cx - 4.0, cy + 11.2,
        cx + 2.6, cy + 6.8, cx + 1.2, cy + 11.2,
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
  local opts = { font = "medium", size = 18.5, spacing = 2.0 }
  local tw = gfx:measure(text, opts)
  local dot_w = 15.5
  local leaf_w = leaf_on and 22 or 0
  local lock_w = locked and 20 or 0
  local total = dot_w + tw + leaf_w + lock_w
  local x0 = c - total / 2

  gfx:circle(x0 + 4.4, L.status_y - 5.8, 4.4, accent)
  gfx:text(text, x0 + dot_w, L.status_y, {
    font = "medium",
    size = 18.5,
    spacing = 2.0,
    color = accent,
    align = "left",
  })
  local icon_x = x0 + dot_w + tw
  if leaf_on then
    draw_leaf(gfx, icon_x + 13, L.status_y - 5.8, C.eco)
    icon_x = icon_x + leaf_w
  end
  if locked then
    draw_lock(gfx, icon_x + 12, L.status_y - 6.0, C.text_muted)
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
  local sz = big and 32 or 22
  local y = big and 338 or L.indoor_y
  local s = big and 1.45 or 1.0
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
  local gap = 28 * s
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

local function draw_weather_row(gfx, c, ui, t)
  local weather = ui.nest and ui.nest.weather
  if not weather or weather.temp_c == nil then
    return
  end
  local out_val = thermostat.shown(weather.temp_c, t.unit)
  local out_txt = thermostat.text(out_val, t.unit) .. "°"
  local opts_main = { font = "medium", size = 21.5 }
  local opts_sm = { font = "medium", size = 18.5 }

  local daily = weather.forecast and weather.forecast.daily and weather.forecast.daily[1]
  local lo_c = daily and daily.temp_low_c
  local hi_c = daily and daily.temp_high_c

  if lo_c ~= nil and hi_c ~= nil and hi_c > lo_c then
    local lo_val = thermostat.shown(lo_c, t.unit)
    local hi_val = thermostat.shown(hi_c, t.unit)
    local lo_txt = thermostat.text(lo_val, t.unit) .. "°"
    local hi_txt = thermostat.text(hi_val, t.unit) .. "°"
    local w_out = gfx:measure(out_txt, opts_main)
    local w_lo = gfx:measure(lo_txt, opts_sm)
    local w_hi = gfx:measure(hi_txt, opts_sm)
    local bar_w = 82
    local total = 24 + w_out + 18 + w_lo + 11 + bar_w + 11 + w_hi
    local x = c - total / 2

    draw_weather_icon(gfx, x + 8.5, L.weather_y - 7.0, weather.condition, C.text_muted)
    x = x + 24
    gfx:text(out_txt, x, L.weather_y, { font = "medium", size = 21.5, color = C.text, align = "left" })
    x = x + w_out + 18
    gfx:text(lo_txt, x, L.weather_y - 0.5, { font = "medium", size = 18.5, color = C.text_dim, align = "left" })
    x = x + w_lo + 11

    local by = L.weather_y - 7.2
    gfx:rect(x, by - 2.75, bar_w, 5.5, C.bar_bg, 2.75)
    local frac = anim.clamp((out_val - lo_val) / (hi_val - lo_val), 0, 1)
    local fill_w = math.max(9, bar_w * frac)
    gfx:rect(x, by - 2.75, fill_w, 5.5, color.mix(C.cool_accent, C.heat_accent, frac), 2.75)
    gfx:circle(x + bar_w * frac, by, 4.8, C.white)

    x = x + bar_w + 11
    gfx:text(hi_txt, x, L.weather_y - 0.5, { font = "medium", size = 18.5, color = C.text_dim, align = "left" })
  else
    local w_out = gfx:measure(out_txt, opts_main)
    local x = c - (24 + w_out) / 2
    draw_weather_icon(gfx, x + 8.5, L.weather_y - 7.0, weather.condition, C.text_muted)
    gfx:text(out_txt, x + 24, L.weather_y, { font = "medium", size = 21.5, color = C.text_muted, align = "left" })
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

  -- 1. Matte slate-gray surface + cached hairline border & faintly mode-tinted track.
  gfx:clear(C.bg)
  local track_col = (t.mode == "off" or (t.mode == "heat-cool" and not thermostat.running(t)))
    and C.track
    or color.mix(C.track, accent, 0.18)
  gfx:layer("slate_surface", track_col, function(g)
    g:circle(c, c, 232, C.surface)
    g:ring(c, c, 231.5, 1.4, C.rim)
    g:arc(c, c, R.r, R.from, R.to, R.track_w, track_col)
  end, size, size)
  gfx:paint_layer("slate_surface")

  -- 2. Active HVAC arc + prominent indoor radial tick + target dot with turn pulse.
  local cur_a = temp_to_angle(t, t.current)
  local turned_dt = ui.now - (ui.changed.turned or -10)
  local turning = turned_dt >= 0 and turned_dt < 0.45
  if turning then
    animating = true
  end

  local running = thermostat.running(t)
  if running then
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
    else
      draw_hero_temp(gfx, c, t.target, t.unit, C.text)
    end
  end

  local weather = ui.nest and ui.nest.weather
  local has_weather = weather ~= nil and weather.temp_c ~= nil
  draw_indoor_row(gfx, c, t, not has_weather)
  if has_weather then
    draw_weather_row(gfx, c, ui, t)
  end
  gfx:text(clock_label(ui.clock), c, has_weather and L.clock_y or 424, {
    font = "medium",
    size = has_weather and 33 or 44,
    color = C.text_dim,
    align = "center",
  })

  if not animating then
    gfx:wake(thermostat.next_minute(ui.clock))
  end
  return animating
end

return home
