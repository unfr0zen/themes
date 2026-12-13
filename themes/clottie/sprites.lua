-- The dial's pixel sprites: `rows` of characters, one per line of blocks,
-- each letter a colour from `colors`, a dot left empty. `alt` is the second
-- frame shown while the system runs (a colour swap or a mirror), `frames`
-- the sprites it steps through instead, and `spin` turns it round.
return {
  colors = {
    c = "#4efefe",
    t = "#008a8a",
    w = "#f4f6f8",
    o = "#ff8a3d",
    r = "#e8452c",
    y = "#ffd23f",
    g = "#3ddc84",
    d = "#1f8a52",
    s = "#9aa3b2",
    k = "#5c6474",
    l = "#c8ccd4",
    b = "#5aa9ff",
  },

  snow = {
    spin = true,
    rows = {
      ".....w.....",
      "...w.w.w...",
      "....www....",
      ".w...w...w.",
      "..w..w..w..",
      "wwwwwwwwwww",
      "..w..w..w..",
      ".w...w...w.",
      "....www....",
      "...w.w.w...",
      ".....w.....",
    },
  },

  -- The flame at rest; while heating it steps through `frames`, smaller
  -- and back, its base fixed.
  flame = {
    frames = { "flame", "flame2", "flame3", "flame4", "flame3", "flame2" },
    rows = {
      "....r.....",
      "....rr....",
      "...rrr..r.",
      "...rorr.r.",
      "..rroorrr.",
      "..rooyorr.",
      ".rrooyyorr",
      ".rooyyyoor",
      ".rooywyyor",
      ".rroywwyor",
      "..rroyyrr.",
      "...rrrrr..",
    },
  },

  flame2 = {
    rows = {
      "..........",
      "..........",
      ".....r....",
      "....rr..r.",
      "...rrorrr.",
      "..rrooorr.",
      "..rooyyor.",
      ".rrooyyorr",
      ".rooywyyor",
      ".rroywwyor",
      "..rroyyrr.",
      "...rrrrr..",
    },
  },

  flame3 = {
    rows = {
      "..........",
      "..........",
      "..........",
      "..........",
      "....r..r..",
      "...rrrrr..",
      "..rrooyrr.",
      "..rooyyor.",
      ".rroywyyor",
      ".rroywwyor",
      "..rroyyrr.",
      "...rrrrr..",
    },
  },

  flame4 = {
    rows = {
      "..........",
      "..........",
      "..........",
      "..........",
      "..........",
      "....r.....",
      "...rrr....",
      "..rroorr..",
      "..rooyyor.",
      ".rroywwyor",
      "..rroyyrr.",
      "...rrrrr..",
    },
  },

  -- The fan, shown while the blower runs alone; it turns in steps.
  fan = {
    spin = "steady",
    rows = {
      "...lll.....",
      "..llll.....",
      "...lll...l.",
      ".....l..lll",
      ".....l..lll",
      "lllllklllll",
      "lll..l.....",
      "lll..l.....",
      ".l...lll...",
      ".....llll..",
      ".....lll...",
    },
  },

  leaf = {
    rows = {
      "......ddddd",
      "....ddggggd",
      "...dggggggd",
      "..dgggggdgd",
      "..dggggdggd",
      ".dggggdggd.",
      ".dgggdgggd.",
      ".dggdgggd..",
      "..ddgggd...",
      ".d.dddd....",
      "d..........",
    },
  },

  sun = {
    rows = {
      ".....y.....",
      ".y...y...y.",
      "..y.....y..",
      "....yyy....",
      "...yyyyy...",
      "yy.yyyyy.yy",
      "...yyyyy...",
      "....yyy....",
      "..y.....y..",
      ".y...y...y.",
      ".....y.....",
    },
  },

  moon = {
    rows = {
      "...wwww....",
      "..www......",
      ".www.......",
      ".ww........",
      "www........",
      "www........",
      "www.....w..",
      ".www...ww..",
      ".wwwwwwww..",
      "..wwwwww...",
      "....ww.....",
    },
  },

  partly = {
    rows = {
      "...y.......",
      ".y.y.y.....",
      "..yyy......",
      "yyyyyy.....",
      "..yysssss..",
      ".y.ssssssss",
      "..sssssssss",
      ".sssssssssss",
      ".ssssssssss.",
    },
  },

  cloud = {
    rows = {
      "....ssss....",
      "...ssssss...",
      ".ssssssssss.",
      "ssssssssssss",
      "ssssssssssss",
      ".ssssssssss.",
    },
  },

  rain = {
    rows = {
      "....kkkk....",
      "...kkkkkk...",
      ".kkkkkkkkkk.",
      "kkkkkkkkkkkk",
      ".kkkkkkkkkk.",
      "............",
      "..b...b...b.",
      ".b...b...b..",
      "............",
      "...b...b....",
      "..b...b.....",
    },
  },

  storm = {
    rows = {
      "....kkkk....",
      "...kkkkkk...",
      ".kkkkkkkkkk.",
      "kkkkkkkkkkkk",
      ".kkkkkkkkkk.",
      ".....yy.....",
      "....yy......",
      "...yyyy.....",
      ".....yy.....",
      "....yy......",
      "...y........",
    },
  },

  snowy = {
    rows = {
      "....ssss....",
      "...ssssss...",
      ".ssssssssss.",
      "ssssssssssss",
      ".ssssssssss.",
      "............",
      "..w...w...w.",
      "............",
      "....w...w...",
      "............",
      "..w...w...w.",
    },
  },

  fog = {
    rows = {
      "ssssssssss..",
      "............",
      "..ssssssssss",
      "............",
      "ssssssssss..",
      "............",
      "..ssssssss..",
    },
  },

  drop = {
    rows = {
      "..b..",
      "..b..",
      ".bbb.",
      "bbbbb",
      "bbwbb",
      ".bbb.",
    },
  },

  degree = {
    rows = {
      ".ww.",
      "w..w",
      "w..w",
      ".ww.",
    },
  },

  mark_target = {
    rows = {
      "..w..",
      "..w..",
      "wwwww",
      "..w..",
      "..w..",
    },
  },

  mark_now = {
    rows = {
      ".l.",
      "lll",
      ".l.",
    },
  },
}
