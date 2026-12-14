-- Every colour, size and timing of the Clottie dial.
return {
  -- "static": nothing moves.
  -- "active": the flow and the mode icon move only while heating or cooling.
  -- "always": the flow loops whenever the system isn't off; the icon moves while running.
  motion = "active",

  bg = "#000000",       -- pure black, like stock
  text = "#e8eaed",
  dim = "#6b7280",
  shadow = "#008a8a",   -- Clottie teal, the big number's pixel shadow
  cool = "#4efefe",     -- Clottie cyan
  heat = "#ff8a3d",
  eco = "#3ddc84",
  fan = "#c8ccd4",
  off = "#6b7280",
  track = "#23262f",    -- the faint ring the rim markers sit on
  safety = "#ff4d4d",

  label = { y = 112, size = 24 },
  big = { x = 218, y = 246, size = 128, shadow = 8,
    degree = { cell = 6, gap = 16, shadow = 4 } },  -- its degree sign: block size, gap, shadow offset
  range = { y = 246, size = 56, gap = 32, shadow = 5 },
  eta = { y = 322, size = 12 },
  now = { size = 24, inset = 16 },   -- the room's temperature, this far inside the rim
  mode = { x = 392, y = 268, cell = 5, gap = 8 },
  -- The bottom row: weather and outdoor temperature, then the room's
  -- humidity, an icon and a number each, gap between them, sep apart.
  weather = { y = 376, cell = 4, drop_cell = 4, size = 24, gap = 8, sep = 32 },

  -- The rim markers: the room's temperature and the target, as angles.
  rim = {
    r = 214,          -- their distance from the centre
    span = 135,       -- degrees either side of 12 o'clock for the lowest/highest target
    cell_now = 4, cell_target = 4,
    track = 20,       -- the faint band's width, the target marker's size
    min_gap = 3,      -- degrees: closer than this, no flow
    other = 0.55,     -- heat-cool: the end not being worked towards, this bright
  },

  -- The flow along the rim from the room's marker into the target's.
  comet = {
    cell = 4,                         -- its blocks, the markers' size
    r = 6,                            -- the dot's radius, and the bar's half-width
    steps = 5,                        -- the fade's flat steps
    tail = 0.45,                      -- the bar's length, as a share of the path
    samples = 24,                     -- dots that make up the bar
    sink = 0.15,                      -- the last share of the path where it shrinks away
    grow = 0.35, travel = 1.4, pause = 0.9,  -- seconds
  },

  glide = 0.12,         -- seconds: how fast the markers and numbers catch up with a new temperature
  turn_hold = 1,        -- seconds after the ring turns that they follow it at once, not gliding
  flicker = 0.14,       -- seconds per frame of the flame
  spin = { turn = 1.6, rest = 1.2 },  -- seconds: the snowflake's turn, then its rest
  fan_spin = { steps = 8, step = 0.1 },  -- the fan: positions per quarter turn, seconds each
}
