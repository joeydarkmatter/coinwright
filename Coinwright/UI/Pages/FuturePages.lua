--[[
  Coinwright - Chapters yet to be written
  Placeholder pages for the stages still to come. Each one is replaced
  by its own file when that stage is built.
]]

local _, ns = ...
local T = ns.Theme
local C = T.colors

local function Placeholder(def)
    def.Build = function(self, content, width)
        local heading = T.Text(content, 20, "title", C.gold)
        heading:SetPoint("TOPLEFT", 4, -4)
        heading:SetText(def.heading)

        local flavor = T.Text(content, 13, "body", C.inkSoft)
        flavor:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -8)
        flavor:SetWidth(width - 10)
        flavor:SetText(def.flavor)

        local lines = {}
        for _, item in ipairs(def.planned) do lines[#lines + 1] = "•  " .. item end
        local list = T.Text(content, 12, "body", C.ink)
        list:SetPoint("TOPLEFT", flavor, "BOTTOMLEFT", 4, -14)
        list:SetWidth(width - 20)
        list:SetSpacing(4)
        list:SetText(table.concat(lines, "\n"))
        content:SetHeight(300)
    end
    ns.Journal.RegisterPage(def)
end

Placeholder({
    id = "market",
    title = "Market",
    order = 20,
    tooltip = "Coming in chapter II.",
    heading = "Chapter II: The Market",
    flavor = "These pages are yet unwritten. Soon the scribe will read the Auction House for you.",
    planned = {
        "Scan the Auction House for the latest prices.",
        "Craft or sell raw? Coinwright works out which earns more.",
        "Prices shown on item tooltips.",
        "A Coinwright tab inside your profession window.",
    },
})

Placeholder({
    id = "goals",
    title = "Goals",
    order = 30,
    tooltip = "Coming in chapter III.",
    heading = "Chapter III: Goals & Treasury",
    flavor = "Every hero saves for something. Set a target and watch the coin pile grow.",
    planned = {
        "Gold goals for big milestones: your first mount, epic mount, respecs.",
        "Progress across all your characters together.",
        "Which alt and profession gets you there fastest.",
    },
})

Placeholder({
    id = "travels",
    title = "Travels",
    order = 40,
    tooltip = "Coming in chapter IV.",
    heading = "Chapter IV: Travels",
    flavor = "A guiding arrow, like a compass enchanted by a gnome.",
    planned = {
        "Find the right trainers for your class, professions and faction.",
        "A travel arrow that points the way, step by step.",
        "Level-appropriate farming spots for your gathering professions.",
    },
})
