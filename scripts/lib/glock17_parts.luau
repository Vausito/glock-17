--!strict
-- The props of the Glock 17 and what the gun's items change on it. Shared by glock17.luau (hand) and glock17_preview.luau (store).
local M = {}
-- Places on the gun. The first four always hold something, the others only when the gun has the item.
M.SLOTS = { "body", "slide", "trigger", "mag", "barrel", "muzzle", "light", "sight", "cover", "well" }
M.ON_SLIDE = { slide = true, sight = true, cover = true } :: { [string]: boolean }
-- The K17's items (ids read in the store's MODIFY page on 30/12/2026) and our part for each.
local PART: { [string]: { string } } = {
    A789560F = { "muzzle", "supp1" }, ["4CDD20B8"] = { "muzzle", "supp2" },
    ["185FCFDA"] = { "muzzle", "comp1" }, DE1ADB51 = { "muzzle", "comp2" }, E8E1F0DF = { "muzzle", "comp3" }, FA359386 = { "muzzle", "comp4" },
    ["8D899919"] = { "light", "light" }, ["7FDAFDBC"] = { "light", "olight" },
    ["55E4EE0B"] = { "barrel", "barrel2" }, DAB26DD0 = { "sight", "sight2" }, ["1E2CD4CE"] = { "cover", "plate" },
    DA1DA920 = { "well", "well" }, ["8A9E6FF7"] = { "trigger", "trigger_red" },
    C341B5D9 = { "mag", "mag21" }, ["14A423CE"] = { "mag", "mag24" }, ["8E1FB9A2"] = { "mag", "mag33" },
}
-- The store's OPTICS page, in its order: Stiff Tip, Flexor, Brighthour and Convert Micro.
local OPTIC: { [string]: string } = { ["4D521C5E"] = "rmr", ["51E8FD87"] = "viper", ["3FB2591A"] = "holo", ["00F483A4"] = "kraken" }
-- Whole-gun looks: the 13 patterns, then the 6 unique K17s.
local WRAP: { [string]: string } = {
    ["2D08A2B5"] = "wild", E77EE430 = "narcos", AFE7220A = "ratface", FC63052B = "sunset", ["45EF99DB"] = "manatees", ["4D070E24"] = "zaza",
    ["21168E37"] = "summer", D310A2DA = "dusk", ["8A32E454"] = "desert", ["03D9110C"] = "multitarn", ["1578B627"] = "duck", FEB456F6 = "jungle", ["60B03D92"] = "og",
    ["818F19BC"] = "caminos", ["520E3438"] = "dwnply", ["4E1CCD51"] = "ej", ["64C5A615"] = "nite", ["97E22C2F"] = "ptt", C8DB537A = "san",
}
-- Shades of the two big zones. ONE (category 641BF9A2) comes only with the ready-made two-tone looks: the frame.
-- TWO (D188648B) is the slide's, but with POLYMER as its finish it stands alone and is the frame's. Worked out from the store's record.
local ONE: { [string]: string } = { ["51459CB0"] = "engine", CEE3900D = "bronze", D171D05C = "gull", ["700223C8"] = "tungsten", E331D53C = "coyote", ["87BBB301"] = "military" }
local TWO: { [string]: string } = {
    ["592967D3"] = "dune", ["3E042C7E"] = "bronze", FB2DC9AE = "gull", E5D8CED5 = "tungsten", ["64543891"] = "dirt", F56D4397 = "military", ["2738DBD3"] = "stealth",
    ["3DCAF696"] = "battleship", ["938C431A"] = "military2", ["0578E2CA"] = "engine2", ["1376C388"] = "dirt2", ["0C869DF3"] = "coyote2",
}
-- What the unique K17s wear on top of their paint, as in the game. In the hand the game reports a unique as the plain parts it is made of
-- (log of 30/12/2026), so its own painted part wins over the plain one of the same kind; another kind of part bought in the store stays.
local WORN: { [string]: { [string]: string } } = {
    caminos = { mag = "mag_caminos" },
    dwnply = { mag = "mag21_dwnply", trigger = "trigger_dwnply", well = "well_gold" },
    ej = { mag = "mag_ej", trigger = "trigger_ej" },
    nite = { mag = "mag_nite", cover = "rmr_nite", muzzle = "comp3" },
    ptt = { mag = "mag33_ptt", trigger = "trigger_ptt", well = "well_yellow" },
    san = { mag = "mag33_san", trigger = "trigger_san", cover = "rmr_san" },
}
-- Red dots of the menu; "" = what the store put on the gun, "none" = never one.
M.OPTICS = { "", "rmr", "viper", "holo", "kraken", "none" }
M.optic = ""
local POLYMER = "9925CE6D"
M.ITEMS = { POLYMER }
for _, t in { PART :: any, OPTIC, WRAP, ONE, TWO } do
    for id in t do
        table.insert(M.ITEMS, id)
    end
end
-- Every model there is, to clean up after a crash.
M.MODELS = { "body", "slide", "mag" }
do
    local seen: { [string]: boolean } = {}
    local function add(name: string)
        if not seen[name] then
            seen[name] = true
            table.insert(M.MODELS, name)
        end
    end
    add("trigger")
    for _, p in PART do
        add(p[2])
    end
    for _, t in { ONE, TWO, WRAP } do
        for _, s in t do
            add("body_" .. s)
            add("slide_" .. s)
            if t == WRAP and WORN[s] == nil then
                add("mag_" .. s)
            end
        end
    end
    for _, w in WORN do
        for _, name in w do
            add(name)
        end
    end
    for _, name in M.OPTICS do
        if name ~= "" and name ~= "none" then
            add(name)
        end
    end
end
-- Is this one of the six unique K17s? They sit in the gun's receiver place instead of the plain receiver.
M.RECEIVER = "8926A49B"
function M.unique(id: string): boolean
    local w = WRAP[id]
    return w ~= nil and WORN[w] ~= nil
end
-- The K17 MCD wears the same model but is another gun (automatic); only it has this item.
function M.other(items: { string }?): boolean
    return items ~= nil and table.find(items, "73E9E610") ~= nil
end
-- Items on the gun -> model for each place. Two items for one place: the later one counts.
function M.pick(items: { string }): { [string]: string }
    local out: { [string]: string } = { body = "body", slide = "slide", trigger = "trigger", mag = "mag" }
    local wrap: string?, one: string?, two: string?, polymer = nil, nil, nil, false
    local optic: string? = nil
    local bought: { [string]: boolean } = {}
    for _, id in items do
        local p = PART[id]
        if p then
            out[p[1]] = p[2]
            bought[p[1]] = true
        end
        wrap, one, two = WRAP[id] or wrap, ONE[id] or one, TWO[id] or two
        optic = OPTIC[id] or optic
        polymer = polymer or id == POLYMER
    end
    if optic then
        out.cover = optic
    end
    if wrap then
        out.body, out.slide = "body_" .. wrap, "slide_" .. wrap
        local own = WORN[wrap]
        if own then
            out.cover = optic :: any
        end
        for slot, name in own or { mag = "mag_" .. wrap } do
            local now = out[slot]
            if (slot == "cover" and optic ~= "viper" and optic ~= "kraken") or (slot ~= "cover" and not bought[slot]) or slot == "trigger" or string.sub(name, 1, #now) == now then
                out[slot] = name
            end
        end
    end
    if M.optic ~= "" then
        out.cover = if M.optic == "none" then nil :: any else M.optic
    end
    if wrap then
        return out
    end
    if polymer and one == nil then
        one, two = two, nil
    end
    if one then
        out.body = "body_" .. one
    end
    if two then
        out.slide = "slide_" .. two
    end
    return out
end
-- Where the model's origin goes in the K17's space (x muzzle, y left, z up).
-- Measured on 30/12/2026 by laying our body over the K17's own frame (w_pi_klose_01_frame_01, same axes and origin): grip and
-- trigger guard fall on each other at -31 mm / +11 mm. Still adjustable in the VISE menu (Move gun ... 5 mm).
M.FIT = { -0.031, 0, 0.011 }
function M.model(name: string): string
    return "gl_" .. name
end
-- DELETE_OBJECT does nothing, without an error, on an object that no script owns, so it is claimed first.
function M.delete(h: string)
    vise.native.call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", h, true, true)
    vise.native.call("OBJECT::DELETE_OBJECT", "buf->", buffer.fromstring(h))
end
return M
