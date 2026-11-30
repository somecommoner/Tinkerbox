-- Tinkerbox section, Game settings: whether newly learned spells are put
-- on your action bars by themselves.

local _, ns = ...

ns.CVarSection({
    module = "game",
    key = "gameActionBars",
    title = "Action bars",
    desc = "Stop the game filling your action bars with spells you've just learned.",
    settings = {
        { cvar = "AutoPushSpellToActionBar", label = "Put new spells on action bars", toggle = true,
          desc = "Untick to keep new spells off your bars (the same as /console AutoPushSpellToActionBar 0)." },
    },
})
