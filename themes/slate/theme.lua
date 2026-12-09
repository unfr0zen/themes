-- Slate: a plain, modern, architectural thermostat dial.
return {
  name = "Slate",
  api = 1,
  design = 480,
  fonts = {
    light = "fonts/Figtree-Light.ttf",
    medium = "fonts/Figtree-Medium.ttf",
  },
  draw = require("home").draw,
}
