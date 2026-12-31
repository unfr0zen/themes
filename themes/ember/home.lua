-- The home screen: the target in large type inside a scale of ticks, lit
-- from the room's temperature to the target, whose place a white bar marks;
-- what the thermostat is doing under it, and the room's temperature in the
-- gap at the bottom.
--
-- The face says the same at a glance: night blue at rest, embers glowing in
-- from the rim while it heats, ice blue while it cools.
--
-- Cost: the glow in the face and the ticks are layers drawn once and painted
-- tinted; besides them a frame clears the screen, draws a bar or two and sets
-- a few words. Nothing moves at rest.
local anim = require("common:anim")
local color = require("common:color")
local geom = require("common:geom")
local thermostat = require("common:thermostat")
local palette = require("palette")

local faces, tones, scale, marker, motion = palette.faces, palette.tones, palette.scale, palette.marker, palette.motion

local WHITE = "#ffffff"
-- Degrees between ticks, and how far short of an end a tick still lights,
-- in ticks.
local STEP = (scale.to - scale.from) / scale.ticks
local SHORT = 0.18

-- The words for each state and the tone they take.
local STATUS = {
  heating = { "HEATING", tones.heat },
  cooling = { "COOLING", tones.cool },
  heat = { "HEAT", tones.heat },
  cool = { "COOL", tones.cool },
  ["heat-cool"] = { "HEAT · COOL", tones.both },
  eco = { "ECO", tones.eco },
}

local home = {}

---------------------------------------------------------------------------
-- The face
---------------------------------------------------------------------------

-- Paints the face in `rim`, its middle glowing in `core`.
local function paint_face(gfx, c, core, rim)
  gfx:clear(rim)
  gfx:layer("core", "core", function(g)
    for _, glow in ipairs(palette.core) do
      g:radial_glow(c, c, glow.radius, glow.steps)
    end
  end)
  gfx:paint_layer("core", core)
end

---------------------------------------------------------------------------
-- The scale
---------------------------------------------------------------------------

-- Paints the ticks between angles `from` and `to` in `tint`, `width` thick.
local function paint_ticks(gfx, c, width, from, to, tint)
  local name = "ticks " .. width
  gfx:layer(name, name, function(g)
    for i = 0, scale.ticks do
      local a = scale.from + i * STEP
      local x1, y1 = geom.polar(c, scale.inner, a)
      local x2, y2 = geom.polar(c, scale.outer, a)
      g:line(x1, y1, x2, y2, width, WHITE, true)
    end
  end)
  for _, clip in ipairs(geom.ring_clips(c, scale.inner - width, scale.outer + width, from, to, 30)) do
    gfx:paint_layer(name, tint, clip)
  end
end

-- Lights the ticks from angle `a` to angle `b`, in either order.
local function light_ticks(gfx, c, a, b, tint)
  local first = math.ceil((math.min(a, b) - scale.from) / STEP - SHORT)
  local last = math.floor((math.max(a, b) - scale.from) / STEP + SHORT)
  if last >= first then
    paint_ticks(gfx, c, scale.lit_width, scale.from + (first - 0.5) * STEP, scale.from + (last + 0.5) * STEP, tint)
  end
end

-- Lights the tick nearest angle `a`.
local function light_tick(gfx, c, a, tint)
  local at = scale.from + math.floor((a - scale.from) / STEP + 0.5) * STEP
  light_ticks(gfx, c, at, at, tint)
end

-- The bar across the scale at angle `a`.
local function draw_marker(gfx, c, a, tint)
  local x1, y1 = geom.polar(c, marker.inner, a)
  local x2, y2 = geom.polar(c, marker.outer, a)
  gfx:line(x1, y1, x2, y2, marker.width, tint, true)
end

---------------------------------------------------------------------------
-- The words
---------------------------------------------------------------------------

-- Sets one or two temperatures in a row centred on x = c, in style `set`
-- and each in its tint, whole degrees with a small raised half.
local function draw_degrees(gfx, c, unit, set, values, tints)
  local runs, width = {}, (#values - 1) * set.apart
  for i, value in ipairs(values) do
    local whole, half = thermostat.digits(value, unit)
    local big = { font = "jost", size = set.size, color = tints[i] }
    local small = { font = "jost", size = set.half, color = tints[i] }
    local run = { whole = whole, half = half, big = big, small = small, w = gfx:measure(whole, big) }
    run.width = run.w + (half and set.gap + gfx:measure(half, small) or 0)
    runs[i], width = run, width + run.width
  end
  local x = c - width / 2
  for i, run in ipairs(runs) do
    if i > 1 then
      local mid, y = x + set.apart / 2, set.y - set.size * 0.35
      gfx:line(mid - set.dash / 2, y, mid + set.dash / 2, y, 3, color.with_alpha(palette.ink, 0.5), true)
      x = x + set.apart
    end
    gfx:text(run.whole, x, set.y, run.big)
    if run.half then
      gfx:text(run.half, x + run.w + set.gap, set.y - set.raise, run.small)
    end
    x = x + run.width
  end
end

-- Sets `text` centred on x = c in the small style `set`.
local function draw_words(gfx, c, text, set, tint)
  -- The space after the last letter is not the text's own.
  gfx:text(text, c + set.spacing / 2, set.y, {
    font = "jost_medium",
    size = set.size,
    spacing = set.spacing,
    color = tint,
    align = "center",
  })
end

---------------------------------------------------------------------------
-- The screen
---------------------------------------------------------------------------

-- A value that eases to each new target over `seconds`, from the frame the
-- target changes in: `step(target, now)`, as anim.follower gives.
local function fader(seconds)
  local from, to, at = nil, nil, -math.huge
  return function(target, now)
    if to == nil then
      from, to = target, target
    end
    local p = anim.ease_in_out((now - at) / seconds)
    local value = anim.mix(from, to, p)
    if target ~= to then
      from, to, at = value, target, now
      return value, true
    end
    return value, p < 1
  end
end

local follow = {
  heat = fader(motion.face),
  chill = fader(motion.face),
  target = anim.follower(motion.marker, 0.05),
  low = anim.follower(motion.marker, 0.05),
  high = anim.follower(motion.marker, 0.05),
}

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

-- Draws the home screen; true while anything moves.
function home.draw(gfx, ui)
  eco_range(ui)
  local t, now, c = ui.thermostat, ui.now, ui.dial.size / 2
  local state = thermostat.state(t)
  if t.eco and state == "heat-cool" then
    state = "eco"
  end
  local moving = false
  local function glide(name, target)
    local value, still_moving = follow[name](target, now)
    moving = moving or still_moving
    return value
  end
  local function angle(value)
    return scale.from + thermostat.fraction(t, value) * (scale.to - scale.from)
  end

  local heat = glide("heat", state == "heating" and 1 or 0)
  local chill = glide("chill", state == "cooling" and 1 or 0)
  local function shade(part)
    return color.mix(color.mix(faces.night[part], faces.chill[part], chill), faces.ember[part], heat)
  end
  paint_face(gfx, c, shade("core"), shade("rim"))

  -- Coming home, the scale runs up from its start as the rest fades in.
  local intro = anim.ease_out((now - ui.changed.screen) / motion.intro)
  moving = moving or intro < 1
  local haze = color.mix(palette.haze.cold, palette.haze.warm, heat)
  local quiet = color.with_alpha(haze, palette.quiet)
  paint_ticks(
    gfx,
    c,
    scale.width,
    scale.from - STEP / 2,
    anim.mix(scale.from, scale.to + STEP / 2, intro),
    color.with_alpha(haze, scale.dim)
  )

  gfx:save()
  gfx:alpha(intro)
  if state == "off" then
    local off = palette.off
    gfx:text(tr("OFF"), c, off.y, { font = "jost", size = off.size, color = quiet, align = "center" })
  else
    local words, tone = unpack(STATUS[state])
    if t.range then
      words, tone = unpack(STATUS[t.range == "low" and "heat" or "cool"])
    end
    local room = angle(t.current)
    if t.mode == "heat-cool" then
      -- An end's marker and number, dimmed while the other end is picked.
      local function colors(side, bar)
        if t.range and t.range ~= side then
          return color.scale(bar, marker.other), color.with_alpha(palette.ink, marker.other)
        end
        return bar, palette.ink
      end
      local low, high = glide("low", angle(t.low)), glide("high", angle(t.high))
      local low_bar, low_ink = colors("low", tones.heat)
      local high_bar, high_ink = colors("high", tones.cool)
      light_ticks(gfx, c, low, high, color.with_alpha(tone, scale.between))
      light_tick(gfx, c, room, WHITE)
      draw_marker(gfx, c, low, low_bar)
      draw_marker(gfx, c, high, high_bar)
      draw_degrees(gfx, c, t.unit, palette.range, { t.low, t.high }, { low_ink, high_ink })
    else
      local target = glide("target", angle(t.target + t.nudge))
      light_ticks(gfx, c, room, target, tone)
      draw_marker(gfx, c, target, palette.ink)
      draw_degrees(gfx, c, t.unit, palette.target, { t.target }, { palette.ink })
    end
    draw_words(gfx, c, tr(words), palette.status, tone)
  end
  local foot = tr("INSIDE") .. " " .. thermostat.text(t.current, t.unit) .. "°"
  if t.range then
    foot = t.range_editing and tr("PRESS TO SET") or tr("PRESS TO CHANGE")
  end
  draw_words(gfx, c, foot, palette.room, quiet)
  gfx:restore()
  return moving
end

return home
