--!strict
-- The store lifts its own K17 object before the camera (gun list and MODIFY page). plugins\glock17_store.asi reports the
-- store's guns, where each one is moved to and what it wears. This makes the stock K17 invisible and puts the Glock 17's parts there.
-- (Asking the game for the gun's position does not work: it keeps answering the place 80 m below.)
local Parts = require("glock17_parts")
local N = vise.native.call
local STOCK = string.lower(vise.mm3_64("w_pi_klose_01"))
local BLUR = 0x6F9D18D6 -- the store's screen effect: blurs and darkens everything but its own gun
local KEEP = 15 -- seconds the hidden parts stay for the next look
local NEXT_GUN = 3 -- seconds after our gun in which another one must come to get the blur back; later = the store was left
local NEAR = 3 -- metres from the camera: the shown gun is about 1.1 off, the others wait 80 below

type Part = { name: string, model: string, h: string?, asked: number, at: { number }, seen: boolean, masked: number }
local parts: { Part } = {}
local clock, gone_at, next_look = 0, -100, 0
type Gun = { id: string, h: string, mine: boolean?, at: number, pos: { number }?, turn: number, near: boolean?, hidden: number }
type Mask = { profile: number, strength: number, turn: number }
local guns: { Gun } = {} -- the store's display guns, newest last; it can make the same one twice
local cleared = false -- we switched the blur off
local last = ""

local function ok(h: any): boolean
    return type(h) == "string" and vise.native.handle_valid(h) and N("ENTITY::DOES_ENTITY_EXIST", "h->b", h)
end
local worn = "" -- the items the parts were made for
local leaving: { Part } = {} -- replaced parts, kept in sight until the new ones are there
local worn_at = 0
local function clear_leaving()
    for _, p in leaving do
        if ok(p.h) then
            Parts.delete(p.h :: string)
        end
    end
    leaving = {}
end
local function drop()
    worn = ""
    clear_leaving()
    for _, p in parts do
        if ok(p.h) then
            Parts.delete(p.h :: string)
        end
    end
    parts = {}
end
local function show(p: Part, on: boolean)
    if p.seen ~= on then
        p.seen = on
        N("ENTITY::SET_ENTITY_VISIBLE", "h,b->", p.h, on)
    end
end
local function unhide()
    for _, g in guns do
        if g.mine and ok(g.h) then
            N("ENTITY::SET_ENTITY_ALPHA", "h,i32,b->", g.h, 255, false)
            N("ENTITY::SET_ENTITY_VISIBLE", "h,b->", g.h, true)
        end
    end
end
local function let_go()
    clear_leaving()
    for _, p in parts do
        if ok(p.h) then
            show(p, false)
            if p.masked ~= 0 then
                p.masked = 0
                N("GRAPHICS::_REMOVE_ENTITY_FROM_ENTITY_MASK", "h->", p.h)
            end
            N("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", p.h, true) -- hidden ones must not fall
        end
    end
    gone_at = clock
end
-- What glock17_store.asi hears: "gun ID", "at ID x y z", "all ID HEX .." (everything on it), "add ID HEX .." (put on later),
-- "mask ID profile strength": the game keeps what is in this mask sharp and darkens the rest. The store puts its gun in, so ours goes in too.
local turns = 0 -- counts moves: the gun moved last is the one shown
local on_it: { [string]: { string } } = {} -- item ids per gun, in the order they came
local noted: { [string]: boolean } = {}
local masks: { [string]: Mask } = {}
local mask_count = 0
local function note(id: string) -- once per outfit: which parts and wraps the store puts on a K17
    local list = on_it[id]
    if list == nil then
        return
    end
    local sorted = table.clone(list)
    table.sort(sorted)
    local now = table.concat(sorted, " ")
    if now ~= "" and not noted[now] then
        noted[now] = true
        vise.log("glock17: store K17 has " .. now)
    end
end
vise.events.on("glock17:store", function(said: any)
    local what, id, rest = string.match(tostring(said), "^(%a+) (%x+) ?(.*)$")
    if what == nil or #id ~= 32 then
        return
    end
    if what == "mask" then -- of any entity, it can come before the gun itself
        local profile, strength = string.match(rest, "^(%-?%d+) (%S+)$")
        if tonumber(profile) and tonumber(strength) then
            if masks[id] == nil then
                mask_count += 1
                if mask_count > 256 then -- other entities pile up; the masks of the store's guns are kept
                    local kept: { [string]: Mask } = {}
                    mask_count = 1
                    for _, g in guns do
                        if masks[g.id] then
                            kept[g.id] = masks[g.id]
                            mask_count += 1
                        end
                    end
                    masks = kept
                end
            end
            turns += 1
            masks[id] = { profile = tonumber(profile) :: number, strength = tonumber(strength) :: number, turn = turns }
        end
        return
    end
    local gun: Gun? = nil
    for _, g in guns do
        if g.id == id then
            gun = g
        end
    end
    if what == "gun" and gun == nil then
        local h = string.gsub(id, "%x%x", function(b) return string.char(tonumber(b, 16) :: number) end)
        table.insert(guns, { id = id, h = h, mine = nil, at = clock, pos = nil, turn = 0, near = nil, hidden = 0 })
    elseif what == "at" and gun then
        local x, y, z = string.match(rest, "^(%S+) (%S+) (%S+)$")
        if tonumber(x) and tonumber(y) and tonumber(z) then
            turns += 1
            gun.turn, gun.pos = turns, { tonumber(x) :: number, tonumber(y) :: number, tonumber(z) :: number }
        end
    elseif (what == "all" or what == "add") and gun then
        local list = if what == "add" then on_it[id] or {} else {}
        for item in string.gmatch(rest, "%x+") do
            if not table.find(list, item) then
                table.insert(list, item)
            end
        end
        on_it[id] = list
        if gun.mine then
            note(id)
        end
    end
end)

-- glock17.luau tells the red dot of its menu and the unique K17 in the hand: "optic/ID", either may be empty.
local hand_unique = ""
vise.events.on("glock17:hand", function(said: any)
    local optic, own = string.match(tostring(said), "^(%a*)/(%x*)$")
    if optic and own then
        if table.find(Parts.OPTICS, optic) then
            Parts.optic = optic
        end
        hand_unique = own
    end
end)
vise.events.emit("glock17:ask", "")
-- A K17 without its plain receiver is a unique one. If the store does not say which, it is the one from the hand.
local function wears(id: string): { string }
    local list = on_it[id] or {}
    if #list == 0 or hand_unique == "" or table.find(list, Parts.RECEIVER) then
        return list
    end
    for _, item in list do
        if Parts.unique(item) then
            return list
        end
    end
    local more = table.clone(list)
    table.insert(more, hand_unique)
    return more
end

-- Which display gun is before the camera now? Ours, or another one: then the store's blur has to come back, it does not do that itself.
local target: Gun? = nil
local function look()
    local x, y, z = N("CAMERA::GET_FINAL_RENDERED_CAM_COORD", "->v3")
    local best: Gun? = nil -- of those near the camera the one moved last
    for i = #guns, 1, -1 do
        local g = guns[i]
        if not ok(g.h) then
            if clock - g.at > 2 then
                on_it[g.id] = nil
                table.remove(guns, i)
            end
        else
            if g.mine == nil then
                g.mine = string.lower(tostring(N("ENTITY::GET_ENTITY_MODEL", "h->u64", g.h))) == STOCK and not N("ENTITY::IS_ENTITY_ATTACHED", "h->b", g.h) -- attached = in somebody's hand
                if g.mine then
                    vise.log("glock17: the store has the K17")
                    note(g.id)
                end
            end
            if g.mine and Parts.other(on_it[g.id]) then -- the K17 MCD: another gun with the same model, it keeps its look
                g.mine = false
                N("ENTITY::SET_ENTITY_ALPHA", "h,i32,b->", g.h, 255, false)
                N("ENTITY::SET_ENTITY_VISIBLE", "h,b->", g.h, true)
            end
            -- both, and again whenever the store undoes it
            if g.mine and (N("ENTITY::GET_ENTITY_ALPHA", "h->i32", g.h) ~= 0 or N("ENTITY::IS_ENTITY_VISIBLE", "h->b", g.h)) then
                g.hidden += 1
                N("ENTITY::SET_ENTITY_ALPHA", "h,i32,b->", g.h, 0, false)
                N("ENTITY::SET_ENTITY_VISIBLE", "h,b->", g.h, false)
                if g.hidden == 2 or g.hidden == 100 then
                    vise.log("glock17: store K17 hidden " .. g.hidden .. " times")
                end
            end
            local p = g.pos
            if p then
                local d = math.sqrt((p[1] - x) ^ 2 + (p[2] - y) ^ 2 + (p[3] - z) ^ 2)
                if g.mine and g.near ~= (d < NEAR) then
                    g.near = d < NEAR
                    vise.log(string.format("glock17: store K17 %s is %.2f m from the camera", string.sub(g.id, 17), d))
                end
                if d < NEAR and (best == nil or g.turn > best.turn) then
                    best = g
                end
            end
        end
    end
    local h = if best and best.mine then best else nil
    if h ~= target then
        if target ~= nil then
            let_go()
        end
        target, last, next_look = h, "", 0
        if h then
            local rx, ry, rz = N("ENTITY::GET_ENTITY_ROTATION", "h,i32->v3", h.h, 2)
            local m = masks[h.id]
            vise.log(string.format("glock17: the store shows the Glock 17, turned %.2f %.2f %.2f, ", rx, ry, rz) .. if m then `in the mask {m.profile} {m.strength}` else "not in the mask")
        end
    end
    if h == nil and best and cleared and clock - gone_at < NEXT_GUN then
        cleared = false
        N("GRAPHICS::_PLAY_ANIMPOSTFX_STACKHASH", "u32->", BLUR)
    end
end

-- The create call gives no handle: each part is made far below the gun and looked up there. False until the body is there.
-- Another item on the gun: only the parts it changes are made anew.
local function ready(x: number, y: number, z: number, items: { string }): boolean
    local key = "+" .. Parts.optic .. " " .. table.concat(items, " ")
    if key ~= worn then
        worn, worn_at = key, clock
        clear_leaving()
        local pick, old = Parts.pick(items), parts
        parts = {}
        for i, slot in Parts.SLOTS do
            local what: string? = pick[slot]
            if what and not N("STREAMING::IS_MODEL_VALID", "u64->b", vise.mm3_64(Parts.model(what))) then
                what = string.match(what, "^(%w-)_")
            end
            local kept: Part? = nil
            for _, p in old do
                if what and p.name == what then
                    kept = p
                end
            end
            if kept then
                table.insert(parts, kept)
            elseif what then
                table.insert(parts, { name = what, model = vise.mm3_64(Parts.model(what)), h = nil, asked = -100, at = { x, y, z - 12 - i }, seen = false, masked = 0 })
            end
        end
        for _, p in old do
            if not table.find(parts, p) and ok(p.h) then
                table.insert(leaving, p)
            end
        end
    end
    local all = true
    for _, p in parts do
        if ok(p.h) then
            continue
        end
        all = false
        p.h = nil
        if not N("STREAMING::HAS_MODEL_LOADED", "u64->b", p.model) then
            N("STREAMING::REQUEST_MODEL", "u64->", p.model)
        elseif clock - p.asked > 4 then
            p.asked = clock
            N("VISE::_CREATE_OBJECT", "u64,v3,b->i32", p.model, p.at[1], p.at[2], p.at[3], false)
        else
            for _, mission in { true, false } do
                local h = N("OBJECT::GET_CLOSEST_OBJECT_OF_TYPE", "v3,f32,u64,u64,b->h", p.at[1], p.at[2], p.at[3], 3, p.model, 0, mission)
                if ok(h) then
                    p.h, p.seen, p.masked = h, true, 0
                    N("ENTITY::SET_ENTITY_LOD_DIST", "h,i32->", h, 400) -- glock17.luau knows by this number that the part is not its own
                    N("ENTITY::SET_ENTITY_COLLISION", "h,b,b,b->", h, false, false, false)
                    N("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", h, true)
                    show(p, false)
                    break
                end
            end
        end
    end
    if #leaving > 0 and (all or clock - worn_at > 3) then
        clear_leaving()
    end
    return ok(parts[1].h) or #leaving > 0
end

local function tick()
    look()
    local gun = target
    if gun == nil or gun.pos == nil then
        if #parts > 0 and clock - gone_at > KEEP then
            drop()
        end
        cleared = cleared and clock - gone_at < NEXT_GUN
        return
    end
    local x, y, z = gun.pos[1], gun.pos[2], gun.pos[3]
    if not ready(x, y, z, wears(gun.id)) then
        return
    end
    local rx, ry, rz = N("ENTITY::GET_ENTITY_ROTATION", "h,i32->v3", gun.h, 2)
    local ox, oy, oz = N("ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", "h,v3->v3", gun.h, 0, 0, 0)
    local fx, fy, fz = N("ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", "h,v3->v3", gun.h, Parts.FIT[1], Parts.FIT[2], Parts.FIT[3])
    x, y, z = x + fx - ox, y + fy - oy, z + fz - oz
    local mask = masks[gun.id]
    local all = table.clone(parts)
    table.move(leaving, 1, #leaving, #all + 1, all)
    for _, p in all do
        if not ok(p.h) then
            continue
        end
        N("ENTITY::SET_ENTITY_ROTATION", "h,v3,i32,b->", p.h, rx, ry, rz, 2, false)
        N("ENTITY::_SET_ENTITY_COORDS_NO_OFFSET_DEFERRED", "h,v3,b,b,b,f32->", p.h, x, y, z, false, false, true, -1) -- the store's own call
        if not p.seen then
            N("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", p.h, false) -- the store's own guns are not frozen while shown
        end
        show(p, true)
        if mask and p.masked ~= mask.turn then -- again when the store does it again
            p.masked = mask.turn
            N("GRAPHICS::_ADD_ENTITY_TO_ENTITY_MASK_WITH_INTENSITY", "h,i32,f32->", p.h, mask.profile, mask.strength)
        end
    end
    if mask then -- the dark background can stay
        if cleared then
            cleared = false
            N("GRAPHICS::_PLAY_ANIMPOSTFX_STACKHASH", "u32->", BLUR)
        end
    elseif N("GRAPHICS::_IS_ANIMPOSTFX_STACKHASH_PLAYING", "u32->b", BLUR) then
        cleared = true
        N("GRAPHICS::_STOP_ANIMPOSTFX_STACKHASH", "u32->", BLUR)
    end
end

local failed = 0
vise.on_tick(function(dt: number)
    clock += math.clamp(dt, 0, 0.1)
    if failed >= 3 or not (#guns > 0 or target or cleared or #parts > 0) or not vise.native.available() then
        return
    end
    local fine, err = pcall(tick)
    if not fine then
        failed += 1
        vise.log("glock17: store preview error: " .. tostring(err))
        if failed >= 3 then
            pcall(unhide)
            pcall(let_go)
            pcall(drop)
        end
    end
end)
vise.on_unload(function()
    if vise.native.available() then
        pcall(unhide)
        pcall(let_go)
        pcall(drop)
    end
end)
