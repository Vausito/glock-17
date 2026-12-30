--!strict
-- Glock 17 0.1.0 for GTA VI 1.0.2.1 (VISE). Model: see CREDITS.md (license and author).
-- The game's K17 ("Klose K17", weaponspec_pistol_polymer_default) becomes the Glock 17: name, icon and look.
-- It stays the game's own gun, so saves, the store and attachments keep working. The stock model is hidden and four props are pinned
-- to it: body, slide (moves back on every shot, stays back when the gun is empty, copies the stock slide), trigger and mag (gone from the
-- grip while the reload has it out: the hand then holds the game's own magazines). The stock gun's own parts are left alone: taking its magazine off the gun object broke the gun (1 round
-- per reload). No stats change: the K17 is already a 9 mm service pistol.
-- Gun space: metres, +x muzzle, +y left, +z up, origin = pistol grip.
-- Sounds: none; the game's own K17 sounds stay as they are.

local MenuBridge = require("menu_bridge")
local Parts = require("glock17_parts")
local N = vise.native.call

local GUN = vise.joaat("weaponspec_pistol_polymer_default") -- the Klose K17, also the text label of its name
local LABEL = "Glock 17"
local ACQUIRE_REASON = 0xE5191663
local SLIDE_BACK, SLIDE_S = 0.045, 0.085 -- travel of the slide back on a shot (metres, a Glock 17's full recoil travel) and time (seconds)
local TRIGGER_BACK = 0.006

type V = { number }
type Part = { name: string, what: string?, model: string, h: string?, asked: number, at: V, on: string?, off: V, shown: boolean?, pinat: number }
local PARTS: { Part } = {}
for _, n in Parts.SLOTS do
    table.insert(PARTS, { name = n, what = nil, model = "", h = nil, asked = -100, at = { 0, 0, 0 }, on = nil, off = { 0, 0, 0 }, shown = nil, pinat = 0 })
end

local clock = 0
local function say(m: string)
    vise.log("glock17: " .. m)
end
local function get(key: string, default: number): number
    local v = tonumber(vise.storage.get(key))
    return if v ~= nil and v == v then v else default
end
-- fine tuning, changed in the VISE Menu
local tune: { [string]: number } = {}
for k, d in { x = 0, y = 0, z = 0, turn = 0 } do
    tune[k] = get(k, d)
end
do
    local o = vise.storage.get("optic")
    if type(o) == "string" and table.find(Parts.OPTICS, o) then
        Parts.optic = o
    end
end
local turn_known = get("turn_known", 0) == 1
local function keep(k: string, v: number)
    tune[k] = v
    vise.storage.set(k, tostring(v))
end

local function ok(h: any): boolean
    return type(h) == "string" and vise.native.handle_valid(h) and N("ENTITY::DOES_ENTITY_EXIST", "h->b", h)
end
local function where(h: string, x: number, y: number, z: number): V
    local a, b, c = N("ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", "h,v3->v3", h, x, y, z)
    return { a, b, c }
end
-- gun space <-> the stock weapon's own axes: a turn about z, `tune.turn` quarters
local function to_weapon(v: V): V
    local a = tune.turn * math.pi / 2
    local c, s = math.cos(a), math.sin(a)
    return { v[1] * c - v[2] * s, v[1] * s + v[2] * c, v[3] }
end
local function to_gun(v: V): V
    local a = tune.turn * math.pi / 2
    local c, s = math.cos(a), math.sin(a)
    return { v[1] * c + v[2] * s, v[2] * c - v[1] * s, v[3] }
end

-- ---------------------------------------------------------------- the weapon

local reg: any = nil
local next_try = 3
local want_give, want_equip = false, false
local ammo_tries, ammo_asked = 0, 0
local remove_until, next_remove = 0, 0

local function register()
    if reg ~= nil or clock < next_try then
        return
    end
    next_try = clock + 1.5
    if N("VISE::_TEXT_SET", "u64,buf->i32", GUN, buffer.fromstring(LABEL .. "\0")) == 1 then
        reg = { weapon_hash = GUN, item_hash = GUN }
        say(string.format("the K17 0x%08X is the %s now", GUN, LABEL))
    end
end

local function in_hand(ped: string): number
    local b = buffer.create(16)
    return if N("WEAPON::GET_CURRENT_PED_WEAPON", "h,buf,i32,b->b", ped, b, 0, false) then buffer.readu32(b, 0) else 0
end
local function clip_now(ped: string): number?
    local guid, n = buffer.create(16), buffer.create(4)
    if N("WEAPON::_GET_CURRENT_PED_WEAPON_GUID", "h,buf->b", ped, guid)
        and N("WEAPON::GET_AMMO_IN_CLIP_BY_INVENTORY_UID", "h,buf,buf->b", ped, n, guid) then
        return buffer.readi32(n, 0)
    end
    return nil
end
local function fill_ammo(ped: string): boolean
    local guid, limit = buffer.create(16), buffer.create(4)
    if in_hand(ped) ~= reg.weapon_hash or not N("WEAPON::_GET_CURRENT_PED_WEAPON_GUID", "h,buf->b", ped, guid) then
        return false
    end
    local ammo = N("WEAPON::_GET_CURRENT_AMMO_TYPE_FROM_GUID", "h,buf->u32", ped, guid)
    if ammo == 0 then
        ammo = N("WEAPON::_GET_DEFAULT_AMMO_TYPE_FOR_WEAPON", "u32->u32", reg.weapon_hash)
    end
    if ammo == 0 or not N("WEAPON::GET_MAX_AMMO_BY_TYPE", "h,buf,u32->b", ped, limit, ammo) then
        return false
    end
    local most = buffer.readi32(limit, 0)
    if most <= 0 then
        return false
    end
    if N("WEAPON::GET_PED_AMMO_BY_TYPE", "h,u32->i32", ped, ammo) < most then
        if ammo_asked ~= ammo then
            N("WEAPON::SET_PED_AMMO_BY_TYPE", "h,u32,i32,u32->", ped, ammo, most, ACQUIRE_REASON)
            ammo_asked = ammo
        end
        return false
    end
    local clip = N("WEAPON::GET_MAX_AMMO_IN_CLIP", "h,u32->i32", ped, reg.weapon_hash)
    return clip > 0 and N("WEAPON::SET_AMMO_IN_CLIP", "h,buf,i32->b", ped, guid, math.min(clip, most))
end
-- Takes every Glock 17 out of the inventory: the gun is drawn first and checked to be ours.
local function remove(ped: string)
    if reg == nil or clock >= remove_until or clock < next_remove then
        return
    end
    next_remove = clock + 0.7
    if not N("WEAPON::HAS_PED_GOT_WEAPON", "h,u32,i32,b->b", ped, reg.weapon_hash, 0, false) then
        remove_until = 0
        say("removed, none left")
        return
    end
    local guid = buffer.create(16)
    if in_hand(ped) ~= reg.weapon_hash then
        N("WEAPON::SET_CURRENT_PED_WEAPON", "h,u32,b,i32,b,b,i32->", ped, reg.weapon_hash, true, 0, false, false, 0)
    elseif N("WEAPON::_GET_CURRENT_PED_WEAPON_GUID", "h,buf->b", ped, guid) then
        say("remove: " .. tostring(N("WEAPON::_REMOVE_WEAPON_FROM_PED_BY_GUID", "h,buf,u32->i32", ped, guid, vise.joaat("REMOVE_REASON_DEFAULT"))))
    end
end
local function requests(ped: string)
    if reg == nil then
        return
    end
    if want_give then
        want_give, want_equip, ammo_tries, ammo_asked = false, true, 300, 0
        if not N("WEAPON::HAS_PED_GOT_WEAPON", "h,u32,i32,b->b", ped, reg.weapon_hash, 0, false) then
            say("handed over: " .. tostring(N("VISE::_GIVE_ITEM_TO_PED", "h,u32,i32,i32->i32", ped, reg.item_hash, 1, 2)))
        end
    end
    if want_equip and N("WEAPON::HAS_PED_GOT_WEAPON", "h,u32,i32,b->b", ped, reg.weapon_hash, 0, false) then
        want_equip = false
        N("WEAPON::SET_CURRENT_PED_WEAPON", "h,u32,b,i32,b,b,i32->", ped, reg.weapon_hash, true, 0, false, false, 0)
    end
    if ammo_tries > 0 and not want_equip then
        ammo_tries = if fill_ammo(ped) then 0 else ammo_tries - 1
    end
end

-- ---------------------------------------------------------------- the parts

local told: { [string]: boolean } = {}
local function once(key: string, m: string)
    if not told[key] then
        told[key] = true
        say(m)
    end
end

local function drop_part(p: Part)
    if p.h ~= nil and ok(p.h) then
        Parts.delete(p.h)
    end
    p.h, p.on, p.shown = nil, nil, nil
end

-- Once after loading: parts an earlier run left on the gun.
local swept = false
local function sweep(ped: string)
    swept = true
    local at = where(ped, 0, 0, 0)
    for _, name in Parts.MODELS do
        local model = vise.mm3_64(Parts.model(name))
        for _ = 1, 4 do
            local h = N("OBJECT::GET_CLOSEST_OBJECT_OF_TYPE", "v3,f32,u64,u64,b->h", at[1], at[2], at[3], 3, model, 0, false)
            if not ok(h) or N("ENTITY::GET_ENTITY_LOD_DIST", "h->i32", h) == 400 then
                break
            end
            say("left over: " .. name)
            Parts.delete(h)
        end
    end
end
-- The gun object never names a unique K17, only the plain parts it is made of. The inventory does: the unique lies under the gun, in the
-- place of the plain receiver. Record of a child (read in the game's code, 0x3EA7FC0): +0x10 item, +0x28 worn, +0x38 its own children.
local tree_told = ""
local function unique_of(ped: string): string?
    local inv, guid = N("INVENTORY::_INVENTORY_GET_INVENTORY_ID_FROM_PED", "h->i32", ped), buffer.create(16)
    if inv == -1 or not N("WEAPON::_GET_CURRENT_PED_WEAPON_GUID", "h,buf->b", ped, guid) then
        return nil
    end
    local found: string?, loose: string?, plain = nil, nil, false
    local seen: { string } = {}
    for i = 0, 39 do
        local c = buffer.create(128)
        if not N("INVENTORY::_INVENTORY_GET_INVENTORY_ITEM_CHILD", "i32,buf,i32,buf->b", inv, guid, i, c) then
            break
        end
        local id, on = string.format("%08X", buffer.readu32(c, 0x10)), buffer.readu8(c, 0x28) ~= 0
        table.insert(seen, id .. if on then "" else "-")
        plain = plain or (on and id == Parts.RECEIVER)
        if Parts.unique(id) then
            if on then
                found = id
            else
                loose = id
            end
        end
    end
    local now = table.concat(seen, " ")
    if now ~= tree_told then
        tree_told = now
        say("under the gun in the inventory (- = not worn): " .. now)
    end
    return found or if plain then nil else loose
end
-- The store page runs in another script: it is told the red dot of the menu and the unique in the hand.
local hand_unique: string? = nil
local function tell_store()
    vise.events.emit("glock17:hand", Parts.optic .. "/" .. (hand_unique or ""))
end
vise.events.on("glock17:ask", tell_store)
-- What the gun wears, asked twice a second: the store's MODIFY page puts items on the gun and takes them off.
local worn = { on = nil :: string?, look = 0, key = "?" }
local function wear(ped: string, weapon: string)
    if worn.on == weapon and clock < worn.look then
        return
    end
    worn.on, worn.look = weapon, clock + 0.5
    local items: { string } = {}
    for _, id in Parts.ITEMS do
        if N("WEAPON::_IS_WEAPON_MOD_ON_WEAPON_OBJECT", "h,u32->b", weapon, tonumber(id, 16)) then
            table.insert(items, id)
        end
    end
    local own = unique_of(ped)
    if own and not table.find(items, own) then
        table.insert(items, own)
    end
    if own ~= hand_unique then
        hand_unique = own
        tell_store()
    end
    table.sort(items)
    local key = table.concat(items, " ")
    if key == worn.key then
        return
    end
    worn.key = key
    say("the gun in hand has " .. if key == "" then "nothing special" else key)
    local pick = Parts.pick(items)
    for _, p in PARTS do
        local what: string? = pick[p.name]
        if what and not N("STREAMING::IS_MODEL_VALID", "u64->b", vise.mm3_64(Parts.model(what))) then
            once(what, "model " .. Parts.model(what) .. " is not known: mods\\stream\\addon is read at game start, restart the game")
            what = string.match(what, "^(%w-)_")
        end
        if what ~= p.what then
            drop_part(p)
            p.what, p.model, p.asked = what, if what then vise.mm3_64(Parts.model(what)) else "", -100
        end
    end
end
-- Makes the props that are missing. The create call gives no handle, so the object is looked for where it was asked for.
local function ready(ped: string): boolean
    if not swept then
        sweep(ped)
        return false
    end
    local all = true
    for i, p in PARTS do
        if p.what == nil then
            continue
        end
        if p.h ~= nil and not ok(p.h) then
            p.h, p.on, p.shown = nil, nil, nil
        end
        if p.h == nil then
            if not N("STREAMING::IS_MODEL_VALID", "u64->b", p.model) then
                once(p.what, "model " .. Parts.model(p.what) .. " is not known: mods\\stream\\addon is read at game start, restart the game")
                if p.name == "body" then
                    return false
                end
                continue
            end
            all = all and i > 4 -- the gun does not wait for its accessories
            if not N("STREAMING::HAS_MODEL_LOADED", "u64->b", p.model) then
                N("STREAMING::REQUEST_MODEL", "u64->", p.model)
            elseif clock - p.asked > 6 then
                p.at, p.asked = where(ped, 0, 0, 2.2 + i % 10 * 0.3), clock
                N("VISE::_CREATE_OBJECT", "u64,v3,b->i32", p.model, p.at[1], p.at[2], p.at[3], false)
            else
                for _, mission in { true, false } do
                    local h = N("OBJECT::GET_CLOSEST_OBJECT_OF_TYPE", "v3,f32,u64,u64,b->h", p.at[1], p.at[2], p.at[3], 3, p.model, 0, mission)
                    -- 400 = made by glock17_preview for the store counter, which hides and deletes its parts again
                    if ok(h) and N("ENTITY::GET_ENTITY_LOD_DIST", "h->i32", h) ~= 400 then
                        p.h, p.on, p.shown = h, nil, nil
                        N("ENTITY::SET_ENTITY_COLLISION", "h,b,b,b->", h, false, false, false)
                        break
                    end
                end
            end
        end
    end
    return all
end
local function pin(p: Part, weapon: string, x: number, y: number, z: number)
    local d = math.abs(p.off[1] - x) + math.abs(p.off[2] - y) + math.abs(p.off[3] - z)
    -- the game can unhook a part on a weapon change: ask the game, and hook it again if it let go
    if p.on == weapon and d < 0.0004 and (clock - p.pinat < 0.3 or N("ENTITY::IS_ENTITY_ATTACHED", "h->b", p.h)) then
        return
    end
    local o = to_weapon({ x + Parts.FIT[1] + tune.x, y + Parts.FIT[2] + tune.y, z + Parts.FIT[3] + tune.z })
    N("ENTITY::ATTACH_ENTITY_TO_ENTITY", "h,h,i32,v3,v3,b,b,b,b,i32->", p.h, weapon, -1, o[1], o[2], o[3], 0, 0, tune.turn * math.pi / 2, false, false, false, false, 2)
    p.on, p.off, p.pinat = weapon, { x, y, z }, clock
end
local function repin()
    for _, p in PARTS do
        p.on = nil
    end
end
local function show(p: Part, on: boolean)
    if p.shown ~= on or on then -- while shown, ask again every tick: the game hides the parts with their gun object
        p.shown = on
        N("ENTITY::SET_ENTITY_VISIBLE", "h,b->", p.h, on)
    end
end

-- ---------------------------------------------------------------- movement

local gun: string? = nil -- the stock weapon object that wears the parts
local clip: number? = nil
local shot_at = -10
local locked = false -- empty gun: the slide stays back
local was_reloading = false
local rl = { on = false, t = 0, empty = false } -- reload in progress, time since it began, begun with an empty gun
-- The K17's reload, seconds since IS_PED_RELOADING began (videos of 30/12/2026, 20-30 pictures a second). With rounds left the hand
-- pulls the old magazine at 0.70 and pushes the fresh one in at 1.10, both drawn by the game: ours only hides in between.
-- Empty gun: the fresh one goes in at the same time, the old one falls earlier (0.40 is a guess, not seen yet).
local MAG_OUT_S, MAG_OUT_EMPTY_S, MAG_IN_S = 0.70, 0.40, 1.10

-- Which way does the stock gun point in its own axes? Known at the first shot: the barrel then looks where the ped does.
local function learn_turn(ped: string, weapon: string)
    turn_known = true
    local o, a = where(ped, 0, 0, 0), where(ped, 0, 1, 0)
    local g = where(weapon, 0, 0, 0)
    local best, quarter = -2, 0
    for q, d in { { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } } do
        local w = where(weapon, d[1], d[2], 0)
        local dot = (w[1] - g[1]) * (a[1] - o[1]) + (w[2] - g[2]) * (a[2] - o[2])
        if dot > best then
            best, quarter = dot, q - 1
        end
    end
    local up = where(weapon, 0, 0, 1)[3] - g[3]
    say(string.format("barrel is weapon axis %d (fit %.2f), up fit %.2f", quarter, best, up))
    if best < 0.7 or up < 0.7 then
        return -- crouched, leaning or an odd model: keep what is set
    end
    vise.storage.set("turn_known", "1")
    keep("turn", quarter)
    repin()
end

-- The stock gun is invisible but still animated: its slide hangs on the bone Wpn_Anim_Bolt, next to Wpn_LOC_Bolt that stays put.
-- Our slide copies that movement, so it follows every animation the game has for it (first draw, press check, reload).
local BOLT, BOLT_HOME = vise.joaat("Wpn_Anim_Bolt"), vise.joaat("Wpn_LOC_Bolt")
local bolt = { on = nil :: string?, move = -1, home = -1, look = 0, rest = -1, far = 0, told = 0 }
local function bolt_back(weapon: string): number -- metres
    if bolt.on ~= weapon then
        bolt.on, bolt.look, bolt.rest, bolt.far = weapon, 0, -1, 0
    end
    if clock >= bolt.look then -- the gun's parts may arrive after the gun
        bolt.look = clock + 1
        local a = N("ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME", "h,u32->i32", weapon, BOLT)
        local b = N("ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME", "h,u32->i32", weapon, BOLT_HOME)
        if a ~= bolt.move or b ~= bolt.home then
            bolt.move, bolt.home, bolt.rest = a, b, -1
            say(string.format("slide bones of the stock gun: %d and %d", a, b))
        end
    end
    if bolt.move < 0 or bolt.home < 0 or bolt.move == bolt.home then
        once("no bolt", "the stock gun's slide bones are not there: the slide only moves on shots and when empty")
        return 0
    end
    local ax, ay, az = N("ENTITY::GET_WORLD_POSITION_OF_ENTITY_BONE", "h,i32->v3", weapon, bolt.move)
    local bx, by, bz = N("ENTITY::GET_WORLD_POSITION_OF_ENTITY_BONE", "h,i32->v3", weapon, bolt.home)
    local d = to_weapon({ 1, 0, 0 })
    local g, m = where(weapon, 0, 0, 0), where(weapon, d[1], d[2], d[3])
    local along = (ax - bx) * (m[1] - g[1]) + (ay - by) * (m[2] - g[2]) + (az - bz) * (m[3] - g[3])
    if along ~= along or math.abs(along) > 0.2 then
        return 0 -- not a slide
    end
    bolt.rest = if bolt.rest == -1 then along else math.max(bolt.rest, along) -- closed = as far forward as it was ever seen
    local back = bolt.rest - along
    if back < 0.002 then
        if bolt.far > 0.005 and bolt.told < 12 then
            bolt.told += 1
            say(string.format("the stock slide went back %.0f mm", bolt.far * 1000))
        end
        bolt.far = 0
        return 0
    end
    bolt.far = math.max(bolt.far, back)
    return math.min(back, SLIDE_BACK)
end

local held = false -- the Glock was in the hand on the last tick
local check_at = 0
local function bare(weapon: string?) -- the stock model comes back
    if weapon ~= nil and ok(weapon) then
        N("ENTITY::SET_ENTITY_ALPHA", "h,i32,b->", weapon, 255, false)
        N("ENTITY::SET_ENTITY_VISIBLE", "h,b->", weapon, true)
    end
end
local function undress()
    bare(gun)
    gun, clip = nil, nil
    held = false
    rl.on, locked, was_reloading = false, false, false
    for _, p in PARTS do
        drop_part(p)
        p.asked = -100
    end
end

local function dress(ped: string, dt: number)
    if reg == nil then
        return
    end
    if in_hand(ped) ~= reg.weapon_hash then
        if held then -- swapped away or dropped: the stock gun comes back visible, never stuck transparent
            held = false
            say("away: gun back to stock look")
            bare(gun)
            for _, p in PARTS do
                if p.h ~= nil and ok(p.h) then
                    show(p, false)
                end
            end
        end
        return
    end
    local w = N("WEAPON::GET_CURRENT_PED_WEAPON_ENTITY_INDEX", "h,i32->h", ped, 0)
    if ok(w) and w ~= gun then
        bare(gun)
        gun, clip = w, nil
        repin() -- the parts may still hang on the old gun object
        say("worn by model " .. tostring(N("ENTITY::GET_ENTITY_MODEL", "h->u64", w)))
    end
    local weapon = gun
    if weapon == nil then
        return
    elseif not ok(weapon) then
        undress()
        return
    end
    held = true
    wear(ped, weapon)
    if not ready(ped) then
        return
    end
    local reloading = N("PED::IS_PED_RELOADING", "h->b", ped) == true
    if reloading then
        if not rl.on then
            rl.on, rl.t, rl.empty = true, 0, clip == 0
        end
        rl.t += dt
    elseif rl.on then
        rl.on = false
    end
    local n = clip_now(ped)
    local firing = N("PED::IS_PED_SHOOTING", "h->b", ped)
    if (n ~= nil and clip ~= nil and n < clip) or (n == nil and firing and clock - shot_at > 0.07) then
        shot_at = clock
        if firing and not turn_known then
            learn_turn(ped, weapon)
        end
    end
    clip = n or clip
    if was_reloading and not reloading then
        locked = false -- reload done: the slide goes forward
    end
    if clip == 0 and not reloading then
        locked = true -- empty (no round in the gun, with or without reserve): the slide stays back
    end
    was_reloading = reloading
    local since = clock - shot_at
    local back = if since < SLIDE_S then 1 - math.abs(since / SLIDE_S * 2 - 1) else 0
    if since == 0 then
        back = 1 -- open on the very tick of the shot
    end
    if locked then
        back = 1
    end
    local mag_away = rl.on and rl.t >= (if rl.empty then MAG_OUT_EMPTY_S else MAG_OUT_S) and rl.t < MAG_IN_S
    local stock_back = bolt_back(weapon)
    local body = N("ENTITY::IS_ENTITY_VISIBLE", "h->b", ped)
    for _, p in PARTS do
        if p.h == nil then
            continue
        end
        if Parts.ON_SLIDE[p.name] then
            pin(p, weapon, -math.max(back * SLIDE_BACK, stock_back), 0, 0)
        elseif p.name == "trigger" then
            pin(p, weapon, if since < 0.12 then -TRIGGER_BACK else 0, 0, 0)
        else
            pin(p, weapon, 0, 0, 0)
        end
        show(p, body and not (mag_away and p.name == "mag"))
    end
    -- transparent, not SET_ENTITY_VISIBLE false: the attached parts would vanish with it
    if N("ENTITY::GET_ENTITY_ALPHA", "h->i32", weapon) ~= 0 then
        N("ENTITY::SET_ENTITY_ALPHA", "h,i32,b->", weapon, 0, false)
    end
    -- the game can hide the gun object when it is put away: show it again (alpha 0 keeps it unseen) so the parts stay drawn
    if not N("ENTITY::IS_ENTITY_VISIBLE", "h->b", weapon) then
        N("ENTITY::SET_ENTITY_VISIBLE", "h,b->", weapon, true)
    end
    -- once a second, check the gun and its parts against the game: it can unhook or hide them on a weapon change
    if clock >= check_at then
        check_at = clock + 1
        local bad: { string } = {}
        for _, p in PARTS do
            if p.h ~= nil and ok(p.h) then
                if p.on == weapon and not N("ENTITY::IS_ENTITY_ATTACHED", "h->b", p.h) then
                    p.on = nil -- pinned on the next tick
                    table.insert(bad, p.name .. " unhooked")
                end
                if p.shown == true and not N("ENTITY::IS_ENTITY_VISIBLE", "h->b", p.h) then
                    p.shown = nil -- shown on the next tick
                    table.insert(bad, p.name .. " hidden")
                end
            end
        end
        if N("ENTITY::GET_ENTITY_ALPHA", "h->i32", weapon) ~= 0 then
            N("ENTITY::SET_ENTITY_ALPHA", "h,i32,b->", weapon, 0, false)
            table.insert(bad, "gun not transparent")
        end
        if not N("ENTITY::IS_ENTITY_VISIBLE", "h->b", weapon) then
            N("ENTITY::SET_ENTITY_VISIBLE", "h,b->", weapon, true)
            table.insert(bad, "gun hidden")
        end
        if #bad > 0 then
            say("put right: " .. table.concat(bad, ", "))
        end
    end
end

-- ---------------------------------------------------------------- menu and loop

local bridge = MenuBridge.new()
local page = bridge:add_menu("glock17", LABEL, "Give the gun, fine tuning")
page:add_action("give", "Give me the " .. LABEL, "Adds it to your weapons with full ammo.", function()
    want_give = true
end)
page:add_action("remove", "Remove the " .. LABEL, "Takes it out of your weapons. Save the game afterwards.", function()
    want_give, want_equip, remove_until = false, false, clock + 15
end)
page:add_action("ammo", "Fill ammo", "Works while you hold it.", function()
    ammo_tries, ammo_asked = 300, 0
end)
for _, o in { { "", "from the store" }, { "rmr", "Trijicon RMR" }, { "viper", "Vortex Viper" }, { "holo", "Holosun 509T" }, { "kraken", "Swampfox Kraken" }, { "none", "none" } } do
    page:add_action("optic_" .. o[1], "Red dot: " .. o[2], "Kept. The four optics of the store do the same.", function()
        Parts.optic = o[1]
        vise.storage.set("optic", o[1])
        worn.key, worn.look = "?", 0
        tell_store()
    end)
end
for _, m in { { "x", 0.005, "forward" }, { "x", -0.005, "back" }, { "z", 0.005, "up" }, { "z", -0.005, "down" }, { "y", 0.005, "left" }, { "y", -0.005, "right" } } do
    local axis, step, word = m[1] :: string, m[2] :: number, m[3] :: string
    page:add_action("move_" .. word, "Move gun " .. word .. " 5 mm", "Fits the model to the hand. Kept.", function()
        keep(axis, math.clamp(tune[axis] + step, -0.3, 0.3))
        repin()
    end)
end
page:add_action("turn", "Turn gun 90 degrees", "Only if it points the wrong way.", function()
    turn_known = true
    vise.storage.set("turn_known", "1")
    keep("turn", (tune.turn + 1) % 4)
    repin()
end)
page:add_action("reset", "Reset fine tuning", "Place and turn back to the start.", function()
    for _, k in { "x", "y", "z", "turn" } do
        keep(k, 0)
    end
    turn_known = false
    vise.storage.set("turn_known", "0")
    repin()
end)
bridge:sync(true)

local owner: string? = nil
local failed = 0
vise.on_tick(function(dt: number)
    bridge:poll()
    if bridge:is_dirty() then
        bridge:sync(false)
    end
    if not vise.native.available() then
        return
    end
    local ped = N("PLAYER::PLAYER_PED_ID", "->h")
    if not ok(ped) or N("CAMERA::IS_SCREEN_FADED_OUT", "->b") then
        return
    end
    dt = math.clamp(dt, 0, 0.1)
    clock += dt
    if failed >= 3 then
        return
    end
    local fine, err = pcall(function()
        if owner ~= ped then -- other character: start anew
            if owner ~= nil then
                undress()
            end
            owner = ped
            say("player model " .. tostring(N("ENTITY::GET_ENTITY_MODEL", "h->u64", ped)))
        end
        register()
        requests(ped)
        remove(ped)
        dress(ped, dt)
    end)
    if not fine then
        failed += 1
        say("error " .. failed .. " of 3: " .. tostring(err))
        pcall(undress)
    end
end)

vise.on_unload(function(reason: string)
    if reason ~= "shutdown" then
        pcall(undress)
    end
    vise.menu.sync('{"menus":[]}')
end)
tell_store()
say("0.1.0 loaded")
