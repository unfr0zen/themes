-- Obsidian: pure OLED black minimal dial with compact weather range bar.
return {
  name = "Obsidian",
  api = 1,
  design = 480,
  fonts = {
    light = "fonts/Figtree-Light.ttf",
    medium = "fonts/Figtree-Medium.ttf",
  },
  draw = require("home").draw,
}
