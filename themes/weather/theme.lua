-- Weather: the home screen as a window on the weather outside, from Home
-- Assistant's, animated: sky, sun and moon, clouds, rain, snow, fog,
-- lightning and drops on the glass. Set in Figtree.
local home = require("home")

return {
  name = "Weather",
  api = 1,
  design = 480,
  fonts = {
    light = "fonts/Figtree-Light.ttf",
    regular = "fonts/Figtree-Regular.ttf",
    medium = "fonts/Figtree-Medium.ttf",
  },
  draw = home.draw,
}
