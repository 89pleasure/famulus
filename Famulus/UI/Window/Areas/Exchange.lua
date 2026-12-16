-- The guild notice board and its settings.
local _, ns = ...
local O = ns.UI.Options

function O.layouts.exchange()
    return { {
        label = function() return ns.L.ui_tab_overview end,
        id = "exchange", category = "exchange", settings = {},
        blocks = function() return {} end,
    } }, O.CategoryTab("exchange")
end
