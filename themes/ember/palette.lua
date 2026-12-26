-- Ember's colours, and the home screen's layout and motion, in design units
-- of a 480-unit dial. Angles are degrees clockwise from 12 o'clock.
return {
  -- The face at rest, heating and cooling: its colour at the rim and in the
  -- middle, and the glows that spread the middle's colour over it.
  faces = {
    night = { core = "#0b131f", rim = "#03060b" },
    ember = { core = "#330f03", rim = "#c44206" },
    chill = { core = "#081e32", rim = "#1d6aa3" },
  },
  core = { { radius = 240, steps = 200 }, { radius = 190, steps = 180 } },

  ink = "#f3f7fb",
  -- The unlit ticks, and at opacity `quiet` the small words, on the night
  -- face and on embers.
  haze = { cold = "#b2d6ff", warm = "#ffbe8c" },
  quiet = 0.75,
  -- The status and the lit ticks, by what the thermostat is set to.
  tones = { heat = "#ffcc9a", cool = "#93d9ff", both = "#d5e4f5", eco = "#8ee0b4" },

  -- The scale: `ticks` steps from the lowest target at `from` to the highest
  -- at `to`, each tick from radius `inner` to `outer`, at opacity `dim`, or
  -- `between` heat-cool's two ends.
  scale = {
    from = -135,
    to = 135,
    ticks = 72,
    inner = 184,
    outer = 211,
    width = 3.1,
    lit_width = 4.3,
    dim = 0.26,
    between = 0.55,
  },
  -- The bar at the target; in heat-cool, how bright an end stays while the
  -- other is picked.
  marker = { inner = 174, outer = 214, width = 7.2, other = 0.4 },

  -- The target, its half `gap` after the whole degrees and `raise` above
  -- their baseline `y`; heat-cool's two stand `apart`, with a dash between.
  target = { size = 158, half = 72, y = 288, gap = 5, raise = 62, apart = 0 },
  range = { size = 90, half = 42, y = 265, gap = 3, raise = 34, apart = 40, dash = 14 },
  off = { size = 104, y = 270 },
  status = { size = 25, spacing = 4.3, y = 338 },
  room = { size = 19, spacing = 2.4, y = 408 },

  -- Seconds the face takes to change and the dial to come up, and the time
  -- constant the marker follows the ring with.
  motion = { face = 1.2, intro = 0.7, marker = 0.07 },
}
