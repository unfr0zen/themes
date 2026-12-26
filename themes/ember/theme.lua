-- Ember: a night-blue dial whose rim glows like embers while it heats and ice
-- blue while it cools, set in Jost.
local home = require("home")

return {
  name = "Ember",
  api = 1,
  design = 480,
  fonts = {
    jost = "fonts/Jost-Regular.ttf",
    jost_medium = "fonts/Jost-Medium.ttf",
  },
  draw = home.draw,
}
