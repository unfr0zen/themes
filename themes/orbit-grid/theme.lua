local function text(g, value, y, size, color)
    g:text(value, 240, y, {
        font = "regular", size = size, color = color,
        align = "center", baseline = "middle",
    })
end

local function degrees(value, unit)
    return string.format(unit == "C" and "%.1f°" or "%.0f°", value)
end

local thermostat = require("common:thermostat")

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
local function draw(g, ui)
    eco_range(ui)
    local t = ui.thermostat
    local bright = t.hvac == "heating" and "#ffad78"
        or t.hvac == "cooling" and "#85dfff"
        or "#a8e8c8"
    local dim = "#405652"
    g:clear("#101e1c")
    g:ring(240, 240, 215, 1, dim)
    g:ring(240, 240, 194, 1, dim)
    for i = 0, 47 do
        local angle = i * math.pi / 24 - math.pi / 2
        local radius = i % 4 == 0 and 203 or 205
        g:circle(240 + radius * math.cos(angle), 240 + radius * math.sin(angle),
            i % 4 == 0 and 3 or 1.5, i % 4 == 0 and bright or dim)
    end
    local fraction = math.max(0, math.min(1, (t.current - t.min) / (t.max - t.min)))
    g:arc(240, 240, 180, 230, 490, 3, dim)
    g:arc(240, 240, 180, 230, 230 + 260 * fraction, 3, bright)
    text(g, tr("ROOM") .. "  " .. degrees(t.current, t.unit), 150, 25, "#b1c7be")
    if t.mode == "off" then
        text(g, tr("OFF"), 233, 74, bright)
    elseif t.mode == "heat-cool" then
        text(g, degrees(t.low, t.unit) .. " – " .. degrees(t.high, t.unit), 235, 48, bright)
    else
        text(g, degrees(t.target, t.unit), 234, 96, bright)
    end
    local mode = t.eco and "ECO" or t.mode == "heat-cool" and "AUTO" or t.mode:upper()
    local label = t.hvac ~= "idle" and t.hvac:upper() or mode
    text(g, tr(label) .. "  /  " .. t.unit, 310, 23, bright)
    return false
end

return {
    name = "Orbit Grid",
    api = 1,
    design = 480,
    fonts = { regular = "fonts/Inter-Regular.ttf" },
    draw = draw,
}
