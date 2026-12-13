-- Clottie: a pixel-art dial in the Clottie colours, set in Press Start 2P.
local home = require("home")

return {
  name = "Clottie",
  api = 1,
  design = 480,
  fonts = {
    pixel = "fonts/PressStart2P-Regular.ttf",
  },
  draw = home.draw,
}
