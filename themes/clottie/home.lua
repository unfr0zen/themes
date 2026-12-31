-- Clottie's home screen: a state label, the target as a big pixel number
-- with a teal shadow, the room's temperature and a mode icon on the right,
-- the weather and humidity below, markers on the rim for the room's and
-- the target temperature, and a flow from one to the other while it runs.
local P = require("palette")
local S = require("sprites")
local thermostat = require("common:thermostat")
local anim = require("common:anim")
local color = require("common:color")

local home = {}

local C = 240 -- the dial's centre in design units

local function sprite_size(rows, cell)
  local cols = 0
  for _, row in ipairs(rows) do
    if #row > cols then cols = #row end
  end
  return cols * cell, #rows * cell
end

-- Draws sprite `id` (frame `alt` or not) centred on x, y through the fixed
-- layer `slot`, drawn again only when the sprite or frame changes.
local function sprite(gfx, slot, id, alt, cell, x, y, alpha, tint, angle)
  local def = S[id]
  if not def then return end
  local w, h = sprite_size(def.rows, cell)
  local key = id .. (alt and ":alt" or "") .. ":" .. cell
  gfx:layer(slot, key, function(g)
    local swap = alt and type(def.alt) == "table" and def.alt or nil
    local mirror = alt and def.alt == "mirror"
    for r, row in ipairs(def.rows) do
      for i = 1, #row do
        local ch = row:sub(i, i)
        if ch ~= "." then
          if swap and swap[ch] then ch = swap[ch] end
          local col = mirror and (w / cell - i) or (i - 1)
          -- A hair of overlap so neighbouring blocks leave no seam.
          g:rect(col * cell, (r - 1) * cell, cell + 0.4, cell + 0.4, S.colors[ch])
        end
      end
    end
  end, w, h)
  gfx:save()
  if alpha then gfx:alpha(alpha) end
  if angle then
    -- Turned as one picture about its centre.
    gfx:translate(math.floor(x - w / 2) + w / 2, math.floor(y - h / 2) + h / 2)
    gfx:rotate(angle)
    gfx:translate(-w / 2, -h / 2)
  else
    gfx:translate(math.floor(x - w / 2), math.floor(y - h / 2))
  end
  gfx:paint_layer(slot, tint or "#ffffff")
  gfx:restore()
end

local function text(gfx, s, x, y, size, color, align, baseline)
  return gfx:text(s, x, y, {
    font = "pixel", size = size, color = color,
    align = align or "center", baseline = baseline or "middle",
  })
end

local function degree(gfx, size)
  return gfx:has_glyphs("°", { font = "pixel", size = size }) and "°" or ""
end

-- What the label says, and its colour.
local function label_of(t, fan)
  if t.safety then return tr("SAFETY"), P.safety end
  if t.hvac == "heating" and t.mode ~= "off" then return tr("HEATING"), P.heat end
  if t.hvac == "cooling" and t.mode ~= "off" then return tr("COOLING"), P.cool end
  if t.mode == "off" then
    if fan then return tr("FAN"), P.fan end   -- nothing else on: say the fan
    return "", P.off                          -- the big OFF says it
  end
  if t.eco then return tr("ECO"), P.eco end
  if t.mode == "heat" then return tr("HEAT"), P.heat end
  if t.mode == "cool" then return tr("COOL"), P.cool end
  if t.mode == "heat-cool" then return tr("HEAT-COOL"), P.text end
  return "", P.text
end

-- The mode icons: where each goes and whether it moves. Heat-cool shows
-- the flame on the left and the snowflake on the right, the one at work
-- moving; the other modes one icon on the right. The fan running alone
-- takes the right-hand place, turning.
local function mode_icons(t, running, fan)
  local M = P.mode
  if fan and not running then
    if t.mode == "heat-cool" and not t.eco then
      return {
        { id = "flame", x = 2 * C - M.x, slot = "mode_left", moving = false },
        { id = "fan", x = M.x, slot = "mode", moving = true },
      }
    end
    return { { id = "fan", x = M.x, slot = "mode", moving = true } }
  end
  if t.mode == "off" then return {} end
  if t.mode == "heat-cool" and not t.eco then
    return {
      { id = "flame", x = 2 * C - M.x, slot = "mode_left", moving = t.hvac == "heating" },
      { id = "snow", x = M.x, slot = "mode", moving = t.hvac == "cooling" },
    }
  end
  local id
  if t.hvac == "heating" then id = "flame"
  elseif t.hvac == "cooling" then id = "snow"
  elseif t.eco or t.leaf_on then id = "leaf"
  elseif t.mode == "heat" then id = "flame"
  elseif t.mode == "cool" then id = "snow"
  end
  if not id then return {} end
  return { { id = id, x = M.x, slot = "mode", moving = running } }
end

local WEATHER = {
  ["sunny"] = "sun", ["clear-night"] = "moon",
  ["partlycloudy"] = "partly", ["cloudy"] = "cloud",
  ["fog"] = "fog", ["windy"] = "cloud", ["windy-variant"] = "cloud",
  ["rainy"] = "rain", ["pouring"] = "rain", ["hail"] = "rain",
  ["lightning"] = "storm", ["lightning-rainy"] = "storm",
  ["snowy"] = "snowy", ["snowy-rainy"] = "snowy",
}

local function is_night(ui, w)
  local now = ui.clock and ui.clock.epoch
  if now and w and w.sunrise and w.sunset then
    return now < w.sunrise or now > w.sunset
  end
  local h = ui.clock and ui.clock.hour or 12
  return h < 7 or h >= 19
end

local function weather_icon(ui, w)
  local id = w and WEATHER[w.condition or ""]
  if id == "sun" and is_night(ui, w) then id = "moon" end
  if id == "partly" and is_night(ui, w) then id = "cloud" end
  return id
end

local function big_number(gfx, value, unit, x, y)
  local B = P.big
  local whole, half = thermostat.digits(value, unit)
  -- With a half (Celsius), shrink so "21.5" still clears the right column.
  local size = half and B.size * 0.8 or B.size
  local sh = half and B.shadow * 0.8 or B.shadow
  local hs = size / 4
  local w = gfx:measure(whole, { font = "pixel", size = size })
  local hw = half and gfx:measure("." .. half, { font = "pixel", size = hs }) + 2 or 0
  local left = x - (w + hw) / 2
  text(gfx, whole, left + sh, y + sh, size, P.shadow, "left")
  text(gfx, whole, left, y, size, P.text, "left")
  if half then
    text(gfx, "." .. half, left + w + 2, y + size / 2 - hs / 2, hs, P.text, "left")
  end
  -- A pixel degree sign at the top right, over the half if there is one,
  -- with its own teal shadow. Left out of the centring: it hangs above the
  -- mode icon, clear of it.
  local D = B.degree
  local dw, dh = sprite_size(S.degree.rows, D.cell)
  local dx, dy = left + w + D.gap + dw / 2, y - size / 2 + dh / 2
  sprite(gfx, "degree", "degree", false, D.cell, dx + D.shadow, dy + D.shadow, nil, P.shadow)
  sprite(gfx, "degree", "degree", false, D.cell, dx, dy)
end

-- Both ends of heat-cool, the halves of Celsius small like the big
-- number's. Between the two mode icons they shrink to fit.
local function range_numbers(gfx, t, lo, hi, x, room)
  local R = P.range
  local function width(v, size)
    local whole, half = thermostat.digits(v, t.unit)
    local w = gfx:measure(whole, { font = "pixel", size = size })
    if half then w = w + 2 + gfx:measure("." .. half, { font = "pixel", size = size / 2 }) end
    return w
  end
  local size = R.size
  local full = width(lo, size) + R.gap + width(hi, size)
  if room and full > room then size = math.floor(size * room / full) end
  local gap = R.gap * size / R.size
  local sh = math.max(3, math.floor(R.shadow * size / R.size + 0.5))
  local wl, wh = width(lo, size), width(hi, size)
  local x0 = x - (wl + gap + wh) / 2
  local function one(v, x, color, picked)
    local whole, half = thermostat.digits(v, t.unit)
    local a = (t.range == nil or picked) and 1 or 0.4
    gfx:save()
    gfx:alpha(a)
    text(gfx, whole, x + sh, R.y + sh, size, P.shadow, "left")
    text(gfx, whole, x, R.y, size, color, "left")
    if half then
      local w = gfx:measure(whole, { font = "pixel", size = size })
      text(gfx, "." .. half, x + w + 2, R.y + size / 4, size / 2, color, "left")
    end
    gfx:restore()
  end
  one(lo, x0, P.heat, t.range == "low")
  one(hi, x0 + wl + gap, P.cool, t.range == "high")
  if t.range_editing then
    local ux = t.range == "low" and x0 or x0 + wl + gap
    local w = t.range == "low" and wl or wh
    gfx:rect(ux, R.y + size / 2 + 12, w, 6, P.text)
  end
end

-- The rim: temperatures as angles, like the ticks round a dial. The middle
-- of the thermostat's range sits at 12 o'clock, warmer clockwise.
local function rim_angle(t, value)
  local M = P.rim
  -- The limits come as 9 and 32 °C, in Fahrenheit 48.2 and 89.6, but the
  -- lowest and highest targets it shows there are 50 and 90.
  local lo, hi = t.min, t.max
  if t.unit == "F" then lo, hi = 50, 90 end
  local mid = (lo + hi) / 2
  local a = (value - mid) / (hi - lo) * 2 * M.span
  return anim.clamp(a, -M.span, M.span)
end

local function rim_point(angle, r)
  local rad = math.rad(angle)
  return C + r * math.sin(rad), C - r * math.cos(rad)
end

-- A marker's place: on the rim, on the flow's pixel grid.
local function marker_point(angle)
  local G = P.comet.cell
  local x, y = rim_point(angle, P.rim.r)
  return math.floor(x / G + 0.5) * G, math.floor(y / G + 0.5) * G
end

-- In heat-cool, whether the high end is the one worked towards (or picked).
local function high_end(t)
  return t.hvac == "cooling" or t.range == "high"
end

-- The temperatures as drawn: a change from the app or HA glides there,
-- moving the markers and counting the numbers over. While the ring turns
-- they follow it at once, as its own steps already move them one by one.
-- Returns them and whether any is still on its way.
local glide = {
  target = anim.follower(P.glide, 0.02),
  low = anim.follower(P.glide, 0.02),
  high = anim.follower(P.glide, 0.02),
  room = anim.follower(P.glide, 0.02),
}

local function shown(t, now, turned)
  local v, moving = {}, false
  local turning = turned and now - turned >= 0 and now - turned < P.turn_hold
  local function one(k, value)
    if value == nil then return nil end
    if P.motion == "static" then return value end
    -- A new follower lands on its first value at once.
    if turning then glide[k] = anim.follower(P.glide, 0.02) end
    local x, m = glide[k](value, now)
    moving = moving or m
    return x
  end
  -- The ends as given: `nudge` follows `target`, not the picked end, and
  -- added to an end it rounded it a degree off as soon as one was picked.
  if t.mode == "heat-cool" and t.low and t.high then
    v.low, v.high = one("low", t.low), one("high", t.high)
    v.goal = high_end(t) and v.high or v.low
  elseif t.target then
    v.target = one("target", t.target + (t.nudge or 0))
    v.goal = v.target
  end
  v.room = one("room", t.current)
  return v, moving
end

-- The track the markers and the flow run on: a faint band of blocks over
-- the targets' whole span, wide enough to hold the markers, like the stock
-- dial's ring of ticks. Drawn once into a layer, painted every frame.
local function track(gfx)
  local R, G, span = P.rim.r, P.comet.cell, P.rim.span
  local half = P.rim.track / 2
  gfx:layer("track", table.concat({ R, G, span, half }, ":"), function(g)
    for by = 0, math.floor(2 * C / G) do
      for bx = 0, math.floor(2 * C / G) do
        local dx, dy = bx * G - C, by * G - C
        local d = math.sqrt(dx * dx + dy * dy)
        -- Every block whose centre is within the band, give or take most
        -- of a block, so its edge has no lone blocks sticking out.
        if math.abs(d - R) < half + G / 2 - 0.5 then
          -- Clockwise from 12 o'clock, like rim_angle.
          local a = math.deg(math.atan2(dx, -dy))
          if math.abs(a) <= span + half / R * 57.3 then
            g:rect(bx * G - G / 2, by * G - G / 2, G, G, "#ffffff")
          end
        end
      end
    end
  end)
  gfx:paint_layer("track", P.track)
end

-- The flow, in blocks like the sprites: a dot grows out of the room's
-- marker, stretches into a bar that fades in steps towards its tail, runs
-- along the rim and sinks into the target's marker, then starts again.
-- Drawn before the markers, so they cover its ends. Returns seconds until
-- its next frame (0: every frame).
local function comet(gfx, ui, col, a0, a1)
  local K = P.comet
  local period = K.grow + K.travel + K.pause
  local p = ui.now % period
  if p >= K.grow + K.travel then
    return period - p
  end
  local R, G = P.rim.r, K.cell
  -- Each block's brightness, the brightest part of the bar over it.
  local blocks, order = {}, {}
  local function stamp(x, y, r, k)
    local rc = r / G
    if rc < 0.5 then return end
    local cx, cy = math.floor(x / G + 0.5), math.floor(y / G + 0.5)
    local n = math.floor(rc)
    for dy = -n, n do
      for dx = -n, n do
        if dx * dx + dy * dy <= rc * rc + 0.01 then
          local key = (cx + dx) * 4096 + (cy + dy)
          local was = blocks[key]
          if not was then order[#order + 1] = key end
          if not was or k > was then blocks[key] = k end
        end
      end
    end
  end
  if p < K.grow then
    local x, y = marker_point(a0)
    stamp(x, y, K.r * anim.ease_out(p / K.grow), 1)
  else
    local head = anim.ease_in_out((p - K.grow) / K.travel) * (1 + K.tail)
    -- Samples half a block apart along the bar, so no block is skipped.
    local length = math.abs(math.rad(a1 - a0)) * R * K.tail
    local n = math.max(2, math.ceil(length / (G / 2)))
    for i = n, 0, -1 do
      local u = anim.clamp(head - K.tail * i / n, 0, 1)
      -- Each part shrinks as it reaches the target, so the bar is swallowed.
      local r = K.r * anim.clamp((1 - u) / K.sink, 0, 1)
      local x, y = rim_point(a0 + (a1 - a0) * u, R)
      stamp(x, y, r, 1 - (i / n) * 0.9)
    end
  end
  -- The fade in a few flat steps, like a sprite's shading.
  local steps = K.steps
  for _, key in ipairs(order) do
    local k = math.ceil(blocks[key] * steps) / steps
    local bx, by = math.floor(key / 4096), key % 4096
    gfx:rect(bx * G - G / 2, by * G - G / 2, G, G, color.mix(P.bg, col, k))
  end
  return 0
end

-- The two markers on the rim: the room's (dim) and the target's (bright).
-- In heat-cool both ends show, in the colours of their numbers, the one
-- not being worked towards dimmer.
local function markers(gfx, t, v, a_now, a_goal)
  if a_now then
    local x, y = marker_point(a_now)
    sprite(gfx, "mark_now", "mark_now", false, P.rim.cell_now, x, y)
  end
  if t.mode == "off" then return end
  local cell = P.rim.cell_target
  if t.mode == "heat-cool" and t.low and t.high then
    local high = high_end(t)
    local other = high and v.low or v.high
    local x, y = marker_point(rim_angle(t, other))
    sprite(gfx, "mark_other", "mark_target", false, cell, x, y, P.rim.other, high and P.heat or P.cool)
    x, y = marker_point(a_goal)
    sprite(gfx, "mark_target", "mark_target", false, cell, x, y, nil, high and P.cool or P.heat)
    return
  end
  if not a_goal then return end
  local x, y = marker_point(a_goal)
  sprite(gfx, "mark_target", "mark_target", false, cell, x, y)
end

-- In Eco with a limit to heat to and one to cool to, heat-cool shows both,
-- as its range; `eco` stays true.
local function eco_range(ui)
  local t, nest = ui.thermostat, ui.nest or {}
  local device, shared = nest.device or {}, nest.shared or {}
  local low = device.away_temperature_low_enabled and device.away_temperature_low
  local high = device.away_temperature_high_enabled and device.away_temperature_high
  if t.mode == "eco" and shared.target_temperature_type == "range" and low and high then
    t.mode, t.low, t.high = "heat-cool", thermostat.shown(low, t.unit), thermostat.shown(high, t.unit)
  end
end

function home.draw(gfx, ui)
  eco_range(ui)
  local t = ui.thermostat
  local unit = t.unit
  local now = ui.now
  local running = t.mode ~= "off" and (t.hvac == "heating" or t.hvac == "cooling")
  local fan = ui.fan_on and not running
  local comet_on = P.motion ~= "static" and t.current ~= nil
    and (running or (P.motion == "always" and t.mode ~= "off"))
  local comet_wake, spin_wake, flicker_wake

  gfx:clear(P.bg)

  track(gfx)
  local v, gliding = shown(t, now, ui.changed and ui.changed.turned)
  local a_now = v.room and rim_angle(t, v.room)
  local a_goal = v.goal and rim_angle(t, v.goal)
  if comet_on and a_goal and math.abs(a_goal - a_now) >= P.rim.min_gap then
    local _, col = label_of(t, fan)
    -- The system overshoots the target before it stops; from there the flow
    -- runs on from the target, so cooling never points warmer nor heating cooler.
    local from, to = a_now, a_goal
    if (t.hvac == "cooling" and to > from) or (t.hvac == "heating" and to < from) then
      from, to = to, from
    end
    comet_wake = comet(gfx, ui, col, from, to)
  else
    comet_wake = nil
  end
  markers(gfx, t, v, a_now, a_goal)

  -- Label.
  local label, label_color = label_of(t, fan)
  text(gfx, label, C, P.label.y, P.label.size, label_color)

  -- The target, or both ends in heat-cool, or OFF.
  if t.mode == "off" then
    text(gfx, tr("OFF"), C + 4, P.big.y + 4, 72, P.shadow)
    text(gfx, tr("OFF"), C, P.big.y, 72, P.off)
  elseif t.mode == "heat-cool" and t.low and t.high then
    local icons = mode_icons(t, running, fan)
    if #icons == 2 then
      -- Centred, between the icons' inner edges.
      local M = P.mode
      range_numbers(gfx, t, v.low, v.high, C, 2 * (M.x - M.cell * 6 - M.gap - C))
    else
      range_numbers(gfx, t, v.low, v.high, P.big.x)
    end
  else
    big_number(gfx, v.target, unit, P.big.x, P.big.y)
  end

  -- Minutes to target while running.
  if running and t.time_to_target and t.time_to_target > 0 then
    local m = math.floor(t.time_to_target + 0.5)
    local s = m >= 60 and string.format(tr("IN %dH %02dM"), math.floor(m / 60), m % 60)
      or string.format(tr("IN %d MIN"), m)
    text(gfx, s, C, P.eta.y, P.eta.size, P.dim)
  end

  -- Room temperature, just inside its rim marker, like the stock dial's.
  local now_box
  if t.current then
    local N = P.now
    local s = thermostat.text(t.current, unit)
    local hw = gfx:measure(s, { font = "pixel", size = N.size }) / 2
    local hh = N.size / 2
    local rad = math.rad(a_now)
    -- From the marker's inner edge to the text box's near edge, whichever
    -- way the box faces the rim.
    local reach = hw * math.abs(math.sin(rad)) + hh * math.abs(math.cos(rad))
    local x, y = rim_point(a_now, P.rim.r - N.inset - reach)
    x, y = math.floor(x + 0.5), math.floor(y + 0.5)
    text(gfx, s, x, y, N.size, P.text)
    now_box = { x - hw, y - hh, x + hw, y + hh }
  end

  -- Mode icons, each moved above or below the room's temperature when
  -- that comes round to it.
  for _, ic in ipairs(mode_icons(t, running, fan)) do
    local M = P.mode
    local x, y = ic.x, M.y
    local half = M.cell * 6
    if now_box and now_box[1] < x + half and now_box[3] > x - half
      and now_box[2] < y + half and now_box[4] > y - half then
      if (now_box[2] + now_box[4]) / 2 > y then
        y = now_box[2] - M.gap - half
      else
        y = now_box[4] + M.gap + half
      end
    end
    local moving = P.motion ~= "static" and ic.moving
    if S[ic.id].spin == "steady" and moving then
      -- Round and round in steps; it looks the same every quarter turn.
      local F = P.fan_spin
      local k = math.floor(now / F.step)
      sprite(gfx, ic.slot, ic.id, false, M.cell, x, y, nil, nil, (k % F.steps) * 90 / F.steps)
      local w = F.step - now % F.step
      if not spin_wake or w < spin_wake then spin_wake = w end
    elseif S[ic.id].spin and moving then
      -- A full turn that slows to a stop, a rest, then again.
      local K = P.spin
      local p = now % (K.turn + K.rest)
      if p < K.turn then
        local q = 1 - p / K.turn
        sprite(gfx, ic.slot, ic.id, false, M.cell, x, y, nil, nil, 360 * (1 - q * q))
        spin_wake = 0
      else
        sprite(gfx, ic.slot, ic.id, false, M.cell, x, y)
        spin_wake = K.turn + K.rest - p
      end
    else
      local def = S[ic.id]
      local tick = math.floor(now / P.flicker)
      local id, alt = ic.id, false
      if moving and def.frames then
        id = def.frames[tick % #def.frames + 1]
      elseif moving and def.alt then
        alt = tick % 2 == 1
      end
      sprite(gfx, ic.slot, id, alt, M.cell, x, y)
      if moving and (def.frames or def.alt) then flicker_wake = P.flicker - now % P.flicker end
    end
  end

  -- One row along the bottom: the weather and the outdoor temperature on
  -- the left, the room's humidity on the right, each an icon and a number
  -- of the same size; centred as a whole, or alone when one is missing.
  local w = ui.nest and ui.nest.weather
  local outdoor = t.outdoor
  if outdoor == nil and w and w.temp_c then outdoor = thermostat.shown(w.temp_c, unit) end
  local W = P.weather
  local style = { font = "pixel", size = W.size }
  local groups = {}
  local wid = weather_icon(ui, w)
  if outdoor ~= nil or wid then
    groups[#groups + 1] = {
      icon = wid, cell = W.cell, slot = "weather",
      text = outdoor ~= nil and string.format("%d", math.floor(outdoor + 0.5)) .. degree(gfx, W.size) or nil,
    }
  end
  if t.humidity then
    groups[#groups + 1] = {
      icon = "drop", cell = W.drop_cell, slot = "drop",
      text = string.format("%d%%", math.floor(t.humidity + 0.5)),
    }
  end
  local total = 0
  for i, g in ipairs(groups) do
    g.iw = g.icon and sprite_size(S[g.icon].rows, g.cell) or 0
    g.tw = g.text and gfx:measure(g.text, style) or 0
    g.w = g.iw + (g.icon and g.text and W.gap or 0) + g.tw
    total = total + g.w + (i > 1 and W.sep or 0)
  end
  local x = C - total / 2
  for _, g in ipairs(groups) do
    if g.icon then sprite(gfx, g.slot, g.icon, false, g.cell, x + g.iw / 2, W.y) end
    if g.text then text(gfx, g.text, x + g.w - g.tw, W.y + 2, W.size, P.text, "left") end
    x = x + g.w + W.sep
  end

  -- The soonest of what moves next, or every frame while something moves.
  local again
  for _, w in ipairs({ comet_wake or false, spin_wake or false, flicker_wake or false }) do
    if w and (not again or w < again) then again = w end
  end
  if again == 0 or gliding then return true end
  if again then gfx:wake(again) end
  return false
end

return home
