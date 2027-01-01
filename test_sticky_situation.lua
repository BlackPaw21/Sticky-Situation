-- Offline check for sticky_situation.luau: a small fake memory, no real game needed.  lua test_sticky_situation.lua
local BASE, BLOCKS_AT, NAMES_AT, LIST_AT, LOOK_AT = 0x7FFB2C970000, 0x1E000000000, 0x1E000100000, 0x1E000200000, 0x1E000300000
local LOOK = 0x6818372E
math.atan2 = math.atan2 or math.atan
local world, did    -- the people, cars and button of the fake game; what the script did to it
local mem, writes, stored, tick, unload, menu, kit_change, hud, white, set_timer, set_film, countdown, screen, bar, whole
local slow = 0    -- reads outside the program file, which take 6 ms each in the game

local function poke(at, s) for i = 1, #s do mem[at + i - 1] = s:byte(i) end end
local function peek(at, n)
    local t = {}
    for i = 1, n do t[i] = mem[at + i - 1] if not t[i] then return nil end t[i] = string.char(t[i]) end
    return table.concat(t)
end
local function f32(at) return (string.unpack("<f", peek(at, 4))) end

local named, many = {}, 0    -- the bombs the fake game knows by name
buffer = { create = function(n) return { s = string.rep("\0", n) } end, tostring = function(b) return b.s end,
    readu16 = function(b, at) return (string.unpack("<I2", b.s, at + 1)) end, readu32 = function(b, at) return (string.unpack("<I4", b.s, at + 1)) end,
    readf32 = function(b, at) return (string.unpack("<f", b.s, at + 1)) end, readstring = function(b, at, n) return b.s:sub(at + 1, at + n) end,
    readu8 = function(b, at) return b.s:byte(at + 1) end, writeu8 = function(b, at, v) b.s = b.s:sub(1, at) .. string.char(v) .. b.s:sub(at + 2) end,
    writef32 = function(b, at, v) b.s = b.s:sub(1, at) .. string.pack("<f", v) .. b.s:sub(at + 5) end,
    writeu32 = function(b, at, v) b.s = b.s:sub(1, at) .. string.pack("<I4", v) .. b.s:sub(at + 5) end, fromstring = function(s) return { s = s } end }
vise = { log = function(s) if s:find("no plane this time") then did.grounded = (did.grounded or 0) + 1 return end did.said = s if s:find("nuke at") then did.where = s end if s:find("nuke at") then did.nukes[#did.nukes + 1] = did.time end end, on_tick = function(f) tick = function(dt) world.dead, world.block = world.block, false f(dt) end end, on_unload = function(f) unload = f end,
    storage = { get = function(k) return stored[k] end, set = function(k, v) stored[k] = v return true end },
    memory = { read = function(at, n) assert(n >= 1 and n <= 4096) if at < BASE or at > BASE + 0x10000000 then slow = slow + 1 end local s = peek(at, n) return s and { s = s } end },
    native = { call = function(name, sig, ...)
        if name == "VISE::_GAME_IMAGE_BASE" then return string.format("0x%016X", BASE) end
        if name ~= "MISC::GET_LINE_PLANE_INTERSECTION" then
            did.calls[name] = (did.calls[name] or 0) + 1
            local f = world.natives[name]
            if f then return f(...) end
            return
        end
        assert(sig == "v3,v3,v3,v3,u64->b")
        local ox, oy, oz, dx, dy, dz, px, py, pz, nx, ny, nz, at = ...
        ox, oy, oz, px, py, pz = ox + 0.0, oy + 0.0, oz + 0.0, px + 0.0, py + 0.0, pz + 0.0    -- the game has no whole numbers, and its 0 can be minus 0
        dx, dy, dz = dx - ox, dy - oy, dz - oz    -- the game's own sums (+0x3EB96B0 and +0x50E7A40)
        local along = nx * dx + ny * dy + nz * dz
        if along == 0 then return false end
        assert(mem[at], "wrote outside the game's memory")
        poke(at, string.pack("<f", -((nx * ox + ny * oy + nz * oz) - (nx * px + ny * py + nz * pz)) / along))
        writes = writes + 1
        return true
    end },
    joaat = function(s) return s end, mm3_64 = function(s) return s end,
    ui = { available = function() return true end, on_hud = function(f) hud = f end, draw_rect = function(_, _, _, _, r, g, b, a) assert(r + g + b == 765) white = a end },
    audio = { listener = function() end, play_at = function(file, x, y, z, o) did.sounds[#did.sounds + 1] = { file = file, at = did.time, x = x, o = o } return #did.sounds end,
        move = function() end, stop = function(id) did.sounds[id].off = did.time end } }
local function take(n)    -- the fake game has given out n more handles; it takes them back after two seconds
    if not world.pool then return end
    if n > 0 then world.pool[#world.pool + 1] = { at = did.time, n = n } end
    local taken = 1000 for _, u in ipairs(world.pool) do if u.at > did.time - 2 then taken = taken + u.n end end
    world.taken = math.max(world.taken or 0, taken) poke(0x1F000000010, string.pack("<I4", taken))
end
local function listed(all, most) local out = { table.unpack(all, 1, math.min(#all, most)) } take(#out) return out end
package.loaded.world_helpers = { get_all_peds = function(n) return listed(world.people, n) end, get_all_vehicles = function(n) return listed(world.cars, n) end }
package.loaded.ui_kit = { tick = function() if world.air and countdown then screen, bar = {}, 0 countdown() end end, open_with = function() end,
    choice = function(_, names, i, fn) kit_change = function(k) fn(names[k], k) end return { options = names, index = i } end,
    slider = function(name, o, fn) assert(name == "Timer" and o.min == 1 and o.step == 1) set_timer = fn return o end,
    toggle = function(name, on, fn) assert(name == "Cutscene") set_film = fn return { value = on } end,
    menu = function(_, rows, o) menu = { rows = rows, on_open = o.on_open } return menu end,
    hud = function(f) countdown = f end, busy = function() return world.menu end, anchor = function(_, w) return 960 - w / 2, 48 end,
    image = function(file) screen[#screen + 1] = file end, text = function(t, _, _, o) screen[#screen + 1] = t .. (type(o.color) == "string" and o.color or "") end,
    draw = { rect = function(_, y, _, h) if y == 0 then bar = h end end, width = function() return 1920 end, height = function() return 1080 end, measure = function(t, size) return #t * size end, cap_size = function(cap) return cap end },
    look = { hud = { timer_h = 64, title_cap = 30, line_cap = 19 }, colors = { pink = " pink" } } }

-- The numbers the real game has for grenade, sticky bomb and molotov: place = value.
local GRENADE = { [4] = 200, [8] = 75, [0x20] = 4, [0x24] = 6, [0x28] = 25, [0x30] = 100, [0x38] = 60, [0x70] = 0.2, [0x78] = -1, [0x7C] = -1, [0x80] = 1300 }
local STICKY = { [4] = 200, [8] = 75, [0x20] = 2.5, [0x24] = 3, [0x28] = 19, [0x30] = 100, [0x38] = 60, [0x70] = 0.5, [0x78] = -1, [0x7C] = -1, [0x80] = 1500 }
local function load_tables()
    for i, row in ipairs({ GRENADE, STICKY, GRENADE }) do
        local at = BLOCKS_AT + (i - 1) * 192
        poke(at, string.rep("\0", 192)) poke(at, string.pack("<I4", i - 1)) poke(at + 0xAC, string.pack("<I4", i == 2 and LOOK or 7 * i))
        for k, v in pairs(row) do poke(at + k, string.pack("<f", v)) end
    end
    poke(NAMES_AT, string.pack("<I4I4I8I4I4I8", 5, 0, 0x10, LOOK, 0, LIST_AT))
    poke(LIST_AT, string.pack("<I8I2I2I4", LOOK_AT, 1, 1, 0)) poke(LOOK_AT, string.rep("\0", 192)) poke(LOOK_AT + 0x40, string.pack("<f", 1))
    poke(BASE + 0x99AB9A0, string.pack("<I8I2", BLOCKS_AT, 3)) poke(BASE + 0x99A36D8, string.pack("<I8I2", NAMES_AT, 2))
end
local SUN_AT, MOOD_AT, ENTRIES_AT = 0x1E000500000, 0x1E000600000, 0x1E000700000
local function light()    -- the game's list of light settings with one in it, the one that moves the sun
    poke(BASE + 0xAB46930, string.pack("<I8I2", SUN_AT, 1)) poke(SUN_AT, string.pack("<I8", MOOD_AT))
    poke(MOOD_AT, string.pack("<I4I4I8", 0, 4, ENTRIES_AT) .. string.rep("\0", 0x28) .. string.pack("<I4", 0x9B708706))
    poke(ENTRIES_AT, string.pack("<I4ffI4ffI4ffI4ff", 20, 0.5, 0, 21, 0.25, 0, 22, 0.75, 0, 18, 1, 0)) poke(BASE + 0x8617CE0, string.pack("<fff", 0, 1, 0))
end
-- The game's rules for its effects, as they lie in its memory: name, parts, slowest and fastest speed, and whether it is over by itself.
local BALL, PUFF, SMOKE = 0xAFDA2991, 0xF4699D1B, 0xA30B65E9
local BURST, NEAR, DUST, CLODS = 0x17535C68, 0x284B8E1B, 0x17B0D783, 0x998A74D3
local RULES = { { BALL, 2, 1, 1, true }, { BURST, 2, 1, 1, true }, { NEAR, 3, 1, 1, true }, { PUFF, 9, 0.95, 1.05 }, { SMOKE, 3, 0.95, 1.05 }, { 0xD3F69C42, 4, 1, 1, true }, { 0x087652AF, 5, 1, 1, true }, { 0x3CE282F8, 2, 1, 1, true } }
local LIB_AT, RULE_AT = 0x1E001000000, {}
for i, r in ipairs(RULES) do RULE_AT[r[1]] = LIB_AT + i * 0x10000 end
local function effects()
    poke(BASE + 0x7BBC050, string.pack("<I8I8", 0, LIB_AT) .. string.rep("\0", 112))
    poke(LIB_AT, string.rep("\0", 0x40)) poke(LIB_AT + 0x28, string.pack("<I8", LIB_AT + 0x100))
    poke(LIB_AT + 0x100, string.rep("\0", 0x40)) poke(LIB_AT + 0x120, string.pack("<I8I2", LIB_AT + 0x200, #RULES)) poke(LIB_AT + 0x130, string.pack("<I8", LIB_AT + 0x300))
    for i, r in ipairs(RULES) do
        local at = RULE_AT[r[1]] poke(LIB_AT + 0x200 + 4 * i - 4, string.pack("<I4", r[1])) poke(LIB_AT + 0x300 + 8 * i - 8, string.pack("<I8", at))
        poke(at, string.rep("\0", 0xB0)) poke(at + 0x38, string.pack("<I8I2", at + 0x100, r[2])) poke(at + 0x50, string.pack("<I4I4", r[5] and 0 or 0xFFFFFFFF, 7))
        poke(at + 0x80, string.pack("<ff", r[3], r[4])) poke(at + 0xA4, string.pack("<ff", r[5] and 575 or 4000, r[5] and 600 or 5000))
        for k = 1, r[2] do poke(at + 0x100 + 8 * k - 8, string.pack("<I8", at + 0x1000 * k)) poke(at + 0x1000 * k, string.rep("\0", 0x60) .. string.pack("<I8ffff", 0, 1, 1, 1, 1)) poke(at + 0x1000 * k + 0x58, string.pack("<I8", at + 0x1000 * k + 0x400)) end
    end
    local at = RULE_AT[BALL] + 0x2400    -- how much each particle of the ball follows: the second of its two curves, from 1 to 0
    poke(at + 0x188, string.pack("<I8I2", at + 0x200, 2)) poke(at + 0x200, string.pack("<I8I8", at + 0x300, at + 0x400))
    for i = 1, 2 do poke(at + 0x200 + 0x100 * i, string.rep("\0", 0x34)) poke(at + 0x210 + 0x100 * i, string.pack("<I8I2", at + 0x500 + 0x80 * i, 2)) poke(at + 0x230 + 0x100 * i, string.pack("<I4", i == 2 and 0xE7AF1A2C or 5))
        poke(at + 0x500 + 0x80 * i, string.pack("<ffffffffffffffff", 0, 10, 0, 0, 1, 1, 1, 1, 0.1, 0, 0, 0, 0, 0, 0, 0)) end
end
local function rules()    -- all of it
    local all = {} for _, r in ipairs(RULES) do local at = RULE_AT[r[1]] all[#all + 1] = peek(at, 0xB0) for k = 1, r[2] do all[#all + 1] = peek(at + 0x1000 * k, 0x78) end end
    return table.concat(all) .. peek(RULE_AT[BALL] + 0x2980, 64) .. peek(RULE_AT[BALL] + 0x2A00, 64)
end
local function pace(fx) local at = RULE_AT[fx] return at and mem[at] and f32(at + 0x80) or 1, at and mem[at] and peek(at + 0x50, 8) == "\xFF\xFF\xFF\xFF\7\0\0\0" end    -- how fast it runs, and whether it runs on
local function handles(taken) poke(BASE + 0x98F84A0, string.pack("<I8", 0x1F000000000)) poke(0x1F000000000, string.rep("\0", 0x14)) poke(0x1F00000000C, string.pack("<I4I4", 1850, taken)) end
local function new_world()
    did = { time = 0, sounds = {}, puffs = 0, fire = {}, hits = {}, blown = {}, exploded = {}, blocked = 0, flung = {}, calls = {}, nukes = {}, sea = 0, dials = {}, most = 0, shaken = {} }
    named = {} world = { things = {}, set = {}, people = {}, cars = {}, button = false, bomb = false, me = { x = 0 }, fx = {}, made = 0 }
    world.natives = {
        ["PLAYER::PLAYER_PED_ID"] = function() return world.me end,
        ["PED::GET_VEHICLE_PED_IS_USING"] = function() return world.mine or string.rep("\0", 16) end,
        ["PED::IS_PED_IN_VEHICLE"] = function(h, car) return h.inside == car end, ["ENTITY::GET_ENTITY_HEADING"] = function() return 0 end,
        ["VEHICLE::SET_VEHICLE_ENGINE_ON"] = function(h) h.off = true end,
        ["ENTITY::GET_ENTITY_COORDS"] = function(h) local b = named[h] or h return b.x, b.y or 0, named[h] and b.z or 0 end,
        ["ENTITY::DOES_ENTITY_EXIST"] = function(h) if type(h) == "string" then return named[h] ~= nil end return true end,
        ["ENTITY::GET_ENTITY_VELOCITY"] = function() return 0, 0, 0 end,
        ["ENTITY::GET_ENTITY_HEIGHT_ABOVE_GROUND"] = function() return 1 end,
        ["ENTITY::IS_ENTITY_DEAD"] = function(h) return h.dead or false end,
        ["ENTITY::IS_ENTITY_VISIBLE"] = function(h) return not h.hidden end,
        ["SHAPETEST::START_EXPENSIVE_SYNCHRONOUS_SHAPE_TEST_LOS_PROBE"] = function(_, _, _, _, _, _, _, h) return h end,
        ["SHAPETEST::GET_SHAPE_TEST_RESULT_INCLUDING_MATERIAL"] = function(h, hit) buffer.writef32(hit, 0, h.wall and 1 or 0) end,
        ["PED::APPLY_DAMAGE_TO_PED"] = function(h, damage, _, by)
            did.hits[h] = (did.hits[h] or 0) + 1
            h.damage, h.by, h.lives = damage, by, (h.lives or 1) - 1
            if h.lives == 0 then h.dead = did.time end
        end,
        ["ENTITY::DETACH_ENTITY"] = function(h) h.held = false end,
        ["VEHICLE::EXPLODE_VEHICLE"] = function(h) h.dead = not h.tough and did.time did.blown[#did.blown + 1] = h end,
        ["CAMERA::GET_FINAL_RENDERED_CAM_COORD"] = function() return world.me.x, (world.me.y or 0) - 4, world.up or 2 end,
        ["CAMERA::GET_FINAL_RENDERED_CAM_ROT"] = function() return 0, 0, world.yaw or 0 end,
        ["GRAPHICS::_TRIGGER_PARTICLE_FX_NON_LOOPED_AT_COORD"] = function(fx, x, y, z, _, _, _, size) did.puffs = did.puffs + 1 did.fire[#did.fire + 1] = { fx = fx, size = size, speed = pace(fx), x = x, y = y, z = z, at = did.time } end,
        ["MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD"] = function(_, y, z, out) buffer.writef32(out, 0, y < -30 and 0 or 3) return z > 0 end,    -- south of -30 is the sea
        ["GRAPHICS::_START_PTFX_LOOPED_AT_COORD"] = function(fx, x, y, z, _, _, _, size)
            world.made = world.made + 1 local speed, on = pace(fx) world.fx[world.made] = { fx = fx, x = x, y = y, z = z, size = size, speed = speed, on = on, alpha = 1 }
            local n = 0 for _ in pairs(world.fx) do n = n + 1 end did.most = math.max(did.most, n)
            return world.made
        end,
        ["GRAPHICS::SET_PARTICLE_FX_LOOPED_OFFSETS"] = function(i, x, y, z) local f = world.fx[i] f.x, f.y, f.z = x, y, z end,
        ["GRAPHICS::SET_PARTICLE_FX_LOOPED_ALPHA"] = function(i, a) assert(a >= 0 and a <= 1) world.fx[i].alpha = a end,
        ["GRAPHICS::SET_PARTICLE_FX_LOOPED_SCALE"] = function(i, size) world.fx[i].size = size end,
        ["CAMERA::SHAKE_GAMEPLAY_CAM"] = function(kind) did.shaken[#did.shaken + 1] = { kind = kind, at = did.time } end,
        ["CAMERA::SET_GAMEPLAY_CAM_SHAKE_AMPLITUDE"] = function() did.shaken[#did.shaken + 1] = { at = did.time } end,
        ["GRAPHICS::STOP_PARTICLE_FX_LOOPED"] = function(i) assert(world.fx[i]) world.fx[i] = nil end,
        ["GRAPHICS::GET_TIMECYCLE_MODIFIER_INDEX"] = function() return world.mood or -1 end,
        ["GRAPHICS::_SET_TIMECYCLE_MODIFIER_BY_HASH"] = function() world.mood = 0 end, ["GRAPHICS::CLEAR_TIMECYCLE_MODIFIER"] = function() world.mood = nil end,
        ["VISE::_SET_TIMECYCLE_VAR_OVERRIDE"] = function(k, v) assert(v == v and math.abs(v) < 1e6, k) did.dials[k] = v end,
        ["VISE::_CLEAR_TIMECYCLE_VAR_OVERRIDE"] = function(k) did.dials[k] = nil end,
        ["WATER::_SET_GLOBAL_WATER_HEIGHT_OFFSET"] = function(v) did.sea = v end, ["WATER::_OVERRIDE_OCEAN_BEAUFORT_SCALE"] = function(_, on) did.waves = on end,
        ["PAD::IS_CONTROL_PRESSED"] = function(_, control) if control ~= 0x73846677 then return end return world.button and not world.dead end,
        ["PAD::DISABLE_CONTROL_ACTION"] = function(_, control) if control ~= 0x73846677 then did.muted = did.time return end did.blocked, world.block = did.blocked + 1, true end,
        ["ITEMSETS::CREATE_ITEMSET"] = function() return 7 end, ["ITEMSETS::_CLEAR_ITEMSET"] = function() world.set = {} end,
        ["ITEMSETS::GET_ITEMSET_SIZE"] = function() return #world.set end,
        ["ENTITY::_GET_ENTITIES_NEAR_POINT"] = function(x, y, _, reach)
            for _, o in ipairs(world.things) do if #world.set < 16 and (o.x - x) ^ 2 + ((o.y or 0) - y) ^ 2 < reach * reach then world.set[#world.set + 1] = o end end
        end,
        ["ITEMSETS::GET_INDEXED_ITEM_IN_ITEMSET"] = function(i) return world.set[i + 1] end, ["MISC::_GET_ENTITY_FROM_ITEM"] = function(o) take(1) return o end,
        ["ENTITY::IS_ENTITY_ATTACHED"] = function(o) if type(o) == "string" then return named[o] ~= nil and not named[o].flies end return o.held or false end,
        ["ENTITY::FREEZE_ENTITY_POSITION"] = function(o, on) o.frozen = on end,
        ["ENTITY::SET_ENTITY_HEALTH"] = function(o, n) o.health, o.broken = n, did.time end,
        ["ENTITY::SET_ENTITY_VELOCITY"] = function(h, x, y, z) h.pushes, h.pushed = (h.pushes or 0) + 1, h.pushed or did.time did.flung[h] = { x, y, z } end,
        ["MISC::GET_PROJECTILE_OF_PROJECTILE_TYPE_WITHIN_DISTANCE"] = function(_, _, _, at, name)    -- the last one. Those before it are still there
            local b = world.bomb if not b then named = {} return false end
            many = many + 1 b.name = b.name or string.pack("<I8I8", 77, many) named[b.name] = b name.s = b.name
            buffer.writef32(at, 0, b.x) buffer.writef32(at, 4, b.y or 0) buffer.writef32(at, 8, b.z or 0)
            return true
        end,
        ["PATH::GET_APPROX_FLOOR_FOR_POINT"] = function(_, y) return y < -30 and -300 or -2 end,
        ["DLC::GET_IS_LOADING_SCREEN_ACTIVE"] = function() return world.loading or false end,
        ["NETWORK::_CAN_ACCESS_MULTIPLAYER"] = function() return world.online or false end, ["NETWORK::NETWORK_GET_ENTITY_IS_NETWORKED"] = function() return 0 end,
        ["WEAPON::EXPLODE_PROJECTILES"] = function(who) world.bomb, named = false, {} did.exploded[#did.exploded + 1] = did.time did.exploded[who] = true end,
    }
end
local function run(seconds) for _ = 1, math.floor(seconds * 20 + 0.5) do did.time = did.time + 0.05 tick(0.05) end end
-- A blast as the game keeps it: slot 0 of its list, `kind` 1 is the sticky bomb.
local BLAST_AT, blasts = 0x1E000400000, 0
local function blast(kind, owner, x, y)
    blasts = blasts + 1
    for k, b in pairs(named) do if kind == 1 and (b.x - (x or 0)) ^ 2 + ((b.y or 0) - (y or 0)) ^ 2 < 4 then named[k] = nil end end    -- that one is gone
    local at = BLAST_AT + blasts * 0x1000
    poke(BASE + 0x7645500, string.pack("<I8", at) .. string.rep("\0", 248))
    poke(at, string.rep("\0", 0x70)) poke(at, string.pack("<I4I4I8", kind, 0, owner or 0)) poke(at + 0x60, string.pack("<ff", x or 0, y or 0))
    if not whole then tick(0.001) end    -- it only starts the countdown, which is over at once here
end
-- The mod. A plane needs 18 seconds. What has nothing to do with it is checked without it, with the short times there were before
local function load_mod()
    local f = assert(io.open(arg[1] or "sticky_situation.luau")) local s = f:read("a") f:close()
    if not whole then for a, b in pairs({ ["LEAD = 18,"] = "LEAD = 0,", ["PAUSE = 11,"] = "PAUSE = -1,", ["local timer = 2 "] = "local timer = 4 ", ["TIMES = { 15,"] = "TIMES = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 15," }) do
        local n s, n = s:gsub(a, b) assert(n == 1, a)
    end end
    assert(load(s, "=sticky_situation.luau"))()
end
local function start(o)
    if not o.keep then mem = {} end
    writes, stored = 0, o.stored or {}
    new_world()
    poke(BASE + 0xC65040, "\x89\xCA\x0F\xB7\x05\x5F\x69\xD4\x08\x48\x8D\x14\x52\x48\xC1\xE2\x06\x48\x03\x15\x48\x69\xD4\x08")
    poke(BASE + 0x19BBFB1, o.other and string.rep("\x90", 23) or "\x0F\xB7\x15\x28\x77\xFE\x07\x48\x85\xD2\x0F\x84\x91\x00\x00\x00\x4C\x8B\x05\x10\x77\xFE\x07")
    poke(BASE + 0x3E957CA, "\x83\x3D\xDF\x20\xCE\x06\x00") poke(BASE + 0xAB778B0, string.rep("\0", 4))
    if not o.keep then poke(BASE + 0x99AB9A0, string.rep("\0", 10)) poke(BASE + 0x99A36D8, string.rep("\0", 10)) end
    if not o.empty and not o.keep then load_tables() end
    light() handles(500) if not o.plain then effects() end
    load_mod()
end
local function sticky(k) return f32(BLOCKS_AT + 192 + k) end
local function image() return peek(BLOCKS_AT, 576) .. peek(LOOK_AT, 192) end
local HARMLESS, SMALL, NORMAL, NUKE = 1, 2, 3, 6

-- Normal is the game's own bomb: nothing is written at all.
start({}) local fresh = image()
tick(1) menu.on_open() assert(writes == 0 and image() == fresh and menu.rows[1].index == NORMAL)

-- Harmless: 1 of 200 health, smaller, and what breaks doors and safes stays as it is.
kit_change(HARMLESS)
assert(sticky(4) == 1 and sticky(8) < 1 and sticky(0x24) == 1.5 and f32(LOOK_AT + 0x40) == 0.5 and sticky(0x80) == 1500 and sticky(0x30) == 100)
assert(sticky(4) > 0, "the game divides by the damage at the centre") assert(stored.level == "Harmless" and menu.footer:find("safes"))
kit_change(SMALL) assert(sticky(4) < 200 and sticky(4) > 1)

-- Nuke: the bomb itself hurts nobody, the script does the rest. Only the sticky bomb's own numbers change.
kit_change(NUKE)
assert(sticky(4) == 1 and sticky(8) < 1 and sticky(0x24) == 1.5 and f32(LOOK_AT + 0x40) == 0.5 and sticky(0x30) == 100)
assert(peek(BLOCKS_AT, 192) == fresh:sub(1, 192) and peek(BLOCKS_AT + 384, 192) == fresh:sub(385, 576), "another explosive changed")
local w = writes for _ = 1, 5 do tick(1) end assert(writes == w, "writes again although nothing changed")

-- The game loads its numbers again: the choice comes back with the next bomb that is thrown.
load_tables() world.bomb = { x = 500 } run(0.3) assert(sticky(0x24) == 1.5) world.bomb = false

-- Back to normal, by hand and when the script stops, to the last bit.
kit_change(NORMAL) assert(image() == fresh)
kit_change(NUKE) unload() assert(image() == fresh, "the script left its numbers behind")

-- The choice is remembered, and waits for a game that has not loaded yet.
start({ stored = { level = "Nuke" }, empty = true })
tick(1) menu.on_open() assert(writes == 0 and menu.footer:find("Waiting"))
load_tables() tick(1) assert(sticky(0x24) == 1.5) menu.on_open() assert(menu.footer:find("7 km"))
-- A second start on top of changed numbers must not multiply them.
start({ stored = { level = "Nuke" }, keep = true }) tick(1) assert(sticky(0x24) == 1.5 and sticky(4) == 1)

-- Another version of the game, or a block that is not the sticky bomb's: hands off.
start({ other = true }) fresh = image() kit_change(NUKE) tick(1) assert(writes == 0 and image() == fresh and menu.footer:find("another game version"))
start({}) poke(BLOCKS_AT + 192, string.pack("<I4", 9)) fresh = image() kit_change(NUKE) tick(1) assert(writes == 0 and image() == fresh)

-- Not story mode: everything as the game wants it, and nothing the player does changes that.
start({ stored = { level = "Nuke" } }) fresh = image() tick(1) assert(image() ~= fresh) world.bomb, world.button = { x = 0 }, true run(1) world.online = true run(1.1) assert(image() == fresh)
kit_change(NUKE) world.button = false run(1) world.button = true run(6) assert(image() == fresh and #did.nukes == 0 and menu.footer:find("story mode only"))

-- How far people hear and see it: metres of its own for every setting, and the game's own way again for Normal.
start({}) kit_change(HARMLESS) assert(sticky(0x78) == 30 and sticky(0x7C) == 20) kit_change(NUKE) assert(sticky(0x78) == 30)
kit_change(NORMAL) assert(sticky(0x78) == -1 and sticky(0x7C) == -1)

-- When the wave has gone d metres: the same sum as in the script, so a change there has to be meant.
local function arrival(d) local t = 0 while 450 * t + 1440 * (1 - math.exp(-t / 1.2)) < d do t = t + 0.001 end return t end
local function blaze(t) return (450 * t + 1440 * (1 - math.exp(-t / 1.2))) * (1 - math.exp(-(t / 4) ^ 2)) end    -- and the wave of fire, d metres in burns(d) seconds
local function burns(d) local t = 0 while blaze(t) < d do t = t + 0.001 end return t end
local function clean(why)    -- everything as the game wants it
    local now_ = mem[LIB_AT] and rules() effects() assert(not now_ or now_ == rules(), why .. ": the rules of the effects")
    assert(next(world.fx) == nil and next(did.dials) == nil and did.sea == 0 and not did.waves and not world.mood, why)
    assert(f32(ENTRIES_AT + 4) == 0.5 and f32(ENTRIES_AT + 16) == 0.25 and f32(ENTRIES_AT + 28) == 0.75, why .. ": the sun")
end
local function nuke(at, o, timer)    -- the player stands `at` metres from the bomb
    start({ stored = { level = "Nuke", timer = timer }, plain = o and o.plain }) world.me.x = at
    for k, v in pairs(o or {}) do world[k] = v end
    tick(1) did.time = 0
end

-- The nuke: the wave takes its time, kills for 3 kilometres, also behind walls, and throws people down for 7. The hidden reserve is left alone.
nuke(1000)
local near, behind, edge, far, hidden, dead, safe = { x = 1010 }, { x = 1020, wall = true }, { x = 2900, lives = 3 }, { x = 5000 }, { x = 1030, hidden = true }, { x = 1040, dead = 0 }, { x = 7500 }
world.people = { world.me, near, behind, edge, far, hidden, dead, safe }
blast(1, 5) run(arrival(1000) - 0.1) assert(not next(did.hits) and not near.pushes, "hit before the wave was there")
run(0.35) assert(near.pushes and world.me.pushes, "the wave is late") run(12)
assert(near.dead and behind.dead and near.by == world.me and math.abs(near.dead - arrival(1010) - 0.35) < 0.2)
assert(edge.dead and did.hits[edge] == 3 and math.abs(edge.pushed - arrival(2900)) < 0.25)
assert(far.pushes and not did.hits[hidden] and not did.hits[dead] and did.hits[world.me] == 1 and world.me.damage > 300)
assert(did.flung[far][1] > 3 and did.flung[far][3] > 1, "not thrown away from the bomb")
local blow = did.sounds[1] assert(#did.sounds == 1 and #menu.rows == 3)
assert(blow.file == "StickySituationAudio/nuke.wav" and math.abs(blow.at - arrival(1000)) < 0.11)
assert(#did.nukes == 1 and did.puffs > 5 and did.most > 30 and did.most <= 128, did.most)
-- The fire kills whoever the wave has left alive, for 7 kilometres, and nobody before it is there.
assert(math.abs(far.dead - burns(5000)) < 0.3 and math.abs(far.pushed - arrival(5000)) < 0.3 and not safe.dead and not safe.pushes, far.dead)
hidden.hidden = nil run(4) assert(hidden.dead and not hidden.pushes, "who shows up in the ruins later lives")
-- It is a wave: it starts at the bomb, all of it is where the wave is at that moment, and it goes on until nobody dies of it any more.
-- Then comes the dust, and nothing goes on burning.
local function flames(from, to) local all = {} for _, f in ipairs(did.fire) do if (f.fx == BURST or f.fx == NEAR) and f.at > (from or 0) and f.at <= (to or 1e9) then all[#all + 1] = f end end return all end
for _, at in ipairs({ 1000, 5000 }) do
    nuke(at) blast(1, 5) run(burns(at) - 0.2) assert(not did.calls["FIRE::STOP_FIRE_IN_RANGE"]) run(20)
    local all, here, last, first, past, on, smokes = flames(), 0, 0, math.huge, 0, 0, 0
    for _, f in ipairs(all) do
        local off, r = math.sqrt((f.x - at) ^ 2 + (f.y + 4) ^ 2), math.sqrt(f.x ^ 2 + f.y ^ 2)
        if off < 2390 then assert(r <= blaze(f.at) + 3 and r >= blaze(f.at - 0.052) - 3, "fire where the wave is not") end    -- what is further away is drawn nearer
        if (f.x - at) ^ 2 + f.y ^ 2 < 50 ^ 2 then here = here + 1 assert(f.fx == NEAR and math.abs(f.at - burns(at)) < 0.2, "the fire round the player") end
        assert(f.z >= 0 and (f.fx ~= BURST or math.abs(f.speed - 1.3) < 0.01 and off > 190)) last, first = math.max(last, f.at), math.min(first, f.at)
        if f.at > burns(at) + 0.5 then past, on = past + 1, on + (f.x > at and 1 or 0) end
    end
    assert(on > 0.7 * past, "it runs away from the bomb")
    assert(#all > 300 and here > 20 and first < 0.3 and math.abs(last - burns(7000)) < 0.3, last)
    if at == 1000 then assert(math.sqrt(all[1].x ^ 2 + all[1].y ^ 2) < 60, "it does not start at the bomb") end
    local dust = math.huge for _, f in ipairs(did.fire) do if f.fx == DUST or f.fx == CLODS then dust = math.min(dust, f.at) end end
    assert(at > 4500 or dust > burns(at) + 0.2 and dust < burns(at) + 0.6, "the dust hides the fire")
    assert(did.calls["FIRE::STOP_FIRE_IN_RANGE"] == 5 and did.calls["GRAPHICS::REMOVE_PARTICLE_FX_IN_RANGE"] == (at < 4500 and 1 or nil) and not did.calls["FIRE::START_ENTITY_FIRE"])
    for _, f in pairs(world.fx) do assert(f.fx == SMOKE or f.fx == PUFF or f.fx == BALL or f.fx == 0x02873FC5, "something goes on burning")
        if f.fx == SMOKE and f.size < 2 and (f.x - at) ^ 2 + f.y ^ 2 < 110 ^ 2 then smokes = smokes + 1 assert(f.y > -30, "the sea smokes") end
    end
    assert(smokes > 0 and smokes < 12, smokes)
end
-- The wall of dust runs a second behind it, and who comes when it is over lives.
nuke(3000) blast(1, 5) run(4) local wall = 0 for _, f in pairs(world.fx) do if f.fx == SMOKE and math.abs(f.x - blaze(3)) < 40 then wall = wall + 1 end end assert(wall == 11, wall)
nuke(5000) blast(1, 5) run(burns(5000) + 1) local late = { x = 5010 } world.people = { late } run(20) assert(not late.dead, "the fire is long over")
-- From outside one sees all of it and is not in it, and from high up there is more of it and it is larger.
nuke(8000) blast(1, 5) run(14) local low = flames() for _, f in ipairs(low) do assert(f.fx == BURST) end assert(#low > 300 and not did.calls["FIRE::STOP_FIRE_IN_RANGE"])
nuke(8000, { up = 400 }) blast(1, 5) run(14) local high = flames() assert(#high > 1.8 * #low and high[100].size > 1.7 * low[100].size)
-- The flash: inside the blast radius the whole screen is white, from outside it blinds only who looks towards the bomb.
local function flash(at, yaw, after) nuke(at, { yaw = yaw }) blast(1, 5) run(after or 0.3) white = 0 hud() return white, did.dials.postfx_exposure end
assert(flash(1000) == 255 and flash(6900) == 255 and flash(1000, 0, 1.6) == 0 and flash(7100) == 0) unload() white = 0 hud() assert(white == 0)
assert(select(2, flash(8000, math.pi / 2)) > 2 and select(2, flash(8000, 0)) == 0 and select(2, flash(8000, -math.pi / 2)) == 0)
nuke(1000) world.people = { near, behind, edge, far, hidden, dead, safe } blast(1, 5) run(12)
nuke(1000) world.people = { near, behind, edge, far, hidden, dead, safe } blast(1, 5) run(12)
-- While it goes on the slow kind of reading stays rare, and in the end everything is as before.
slow = 0 run(10) assert(slow < 40, slow) run(600) clean("after the nuke") local puffs = did.puffs run(5) assert(did.puffs == puffs)
-- The same when the script stops in the middle, at any time.
for _, t in ipairs({ 0.1, 2, 10, 30, 45, 100 }) do nuke(1000) blast(1, 5) run(t) assert(next(world.fx) and next(did.dials)) unload() clean("stopped after " .. t) end
-- The bombs the nuke sets off itself are no new ones; a bomb shot at later is one.
nuke(1000) blast(1, 5) run(0.8) blast(1, 5, 1000) run(1) assert(#did.nukes == 1) blast(1, 5, 1000) run(1) assert(#did.nukes == 2)

-- Set off from 11 kilometres away, although the game has long forgotten the bomb.
nuke(11000) world.bomb = { x = 0 } run(1) world.bomb = false run(20) menu.on_open() assert(menu.footer:find("11.0 km"))
local from = did.time did.blocked = 0 world.button = true run(0.05) assert(did.blocked == 1, "the game sees the button being let go") run(0.05) world.button = false
run(1) world.button = true run(0.1) world.button = false run(2.6) assert(#did.nukes == 0) run(0.4) assert(#did.nukes == 1 and #did.exploded == 1 and math.abs(did.nukes[1] - from - 4) < 0.16)
assert(#did.sounds == 6) for i = 1, 6 do assert(did.sounds[i].file:find("beep") and math.abs(did.sounds[i].at - from - (i + 1) // 2) < 0.16 and did.sounds[i].o.volume <= 0.3, "a loud beep") end
run(25) assert(#did.nukes == 1 and #did.sounds == 7 and did.sounds[7].file:find("nuke_far") and math.abs(did.sounds[7].at - did.nukes[1] - arrival(11000)) < 0.15 and not did.hits[world.me])
-- The timer: four seconds at first, then what was chosen, and on the screen with its sign as long as it counts, but not over the menu.
local function look() screen = {} countdown() return table.concat(screen, " ") end
local function beeps() local many = 0 for _, s in ipairs(did.sounds) do if s.x == 0 and s.file:find("beep") then many = many + 1 end end return many end
local function tap(timer) nuke(9000, { bomb = { x = 0 } }, timer) run(0.7) assert(look() == "" and beeps() == 0) world.button = true run(0.1) world.button = false end
tap() assert(menu.rows[2].value == 4 and menu.rows[2].format == "4 s" and look():find("^sticky_situation.png DETONATION [34]%.%d pink$"), look())
world.menu = true assert(look() == "") world.menu = false run(3.8) assert(#did.nukes == 0 and beeps() == 3) run(0.2) assert(#did.nukes == 1 and beeps() == 3 and look() == "")
tap(90) assert(menu.rows[2].format == "1:30 min" and look() == "sticky_situation.png DETONATION 1:30", look()) run(9.5) assert(beeps() == 0) run(0.5) assert(beeps() == 1)
run(69) assert(beeps() == 7 and look():find("0:11$"), look()) run(1.2) assert(beeps() == 8 and look():find(" 9%.%d pink$")) run(9.2) assert(#did.nukes == 0 and beeps() == 17) run(0.6) assert(#did.nukes == 1)
tap(5) set_timer(1) assert(stored.timer == 1 and menu.rows[2].format == "1 s") run(4.7) assert(#did.nukes == 0) run(0.3) assert(#did.nukes == 1, "a new time counts from the next countdown on")
tap(600) assert(menu.rows[2].format == "10 min" and look():find("10:00$")) tap("soon") assert(menu.rows[2].format == "4 s")
tap(20) kit_change(HARMLESS) kit_change(NUKE) run(25) assert(#did.nukes == 0 and look() == "", "another level stops it")
tap(20) run(5) world.bomb = false blast(1, 5) run(14.6) assert(#did.nukes == 0) run(0.4) assert(#did.nukes == 1 and look() == "") run(20) assert(#did.nukes == 1, "a bomb that was shot at went off again")
-- Without the player near there is no ground, and a bomb on a car falls far below it. The nuke goes off on the land all the same.
nuke(11000, { bomb = { x = 0, z = -190 } }) run(1) world.button = true run(0.1) world.button = false run(5) assert(did.said:find("nuke at 0 0 %-2,"), did.said)
-- The button counts only for the nuke, only while a bomb lies out, and not when it was held since before.
nuke(1000) world.button = true run(1) assert(did.blocked == 0) world.bomb = { x = 0 } run(3) assert(#did.sounds == 0, "a button held since before the throw started it")
start({ stored = { level = "Huge" } }) tick(1) world.bomb, world.button = { x = 0 }, true run(5) assert(did.blocked == 0 and #did.exploded == 0)
-- Bombs next to each other make one nuke, others each their own, but never more effects than the game has room for.
local function plant(at, ...)    -- the player stands at `at`; eight seconds after the first nuke
    nuke(at) for _, x in ipairs({ ... }) do world.bomb = { x = x } run(0.7) end world.button = true run(0.1) world.button = false run(12) return #did.nukes
end
-- Bombs planted before the nuke is chosen count as well, and a stopped countdown forgets none of them. One that blew up is gone.
start({ stored = { level = "Normal" } }) world.me.x = 9000 tick(1) for _, x in ipairs({ 0, 3000, -3000 }) do world.bomb = { x = x } run(0.5) end
kit_change(6) run(0.3) world.button = true run(1) world.button = false kit_change(3) run(6) assert(#did.nukes == 0) kit_change(6) run(0.3) world.button = true run(0.1) world.button = false run(12) assert(#did.nukes == 3, #did.nukes)
start({ stored = { level = "Big" } }) world.me.x = 9000 tick(1) for _, x in ipairs({ 0, 3000 }) do world.bomb = { x = x } run(0.5) end blast(1, 5, 0) run(0.5)
kit_change(6) run(0.3) world.button = true run(0.1) world.button = false run(12) assert(#did.nukes == 1, #did.nukes)
start({ stored = { level = "Normal" } }) world.me.x = 9000 tick(1) world.bomb = { x = 0 } run(0.5) world.bomb = false run(0.5) kit_change(6) run(0.3) world.button = true run(6) assert(#did.nukes == 0, "a bomb that is gone went off")
assert(plant(9000, 0, 100, 350) == 1) assert(plant(9000, 0, 3000) == 2) assert(plant(9000, 0, 1000, 2000, 3000, 4000, 5000, 6000) == 6) run(40) assert(did.most <= 112, did.most)
-- Three at once, one second apart: each has its whole cloud, its flash and its wave, as if it were alone, and the bombs themselves go with the last.
local function kinds() local many = {} for _, f in pairs(world.fx) do many[f.fx] = (many[f.fx] or 0) + 1 end return many end
plant(9000, 0) run(25) local young = kinds() run(245) local old = kinds()
local function three(at, ...)
    assert(plant(at, ...) == 3 and #did.exploded == 1 and did.exploded[1] == did.nukes[3]) local seen, last = 0, 0
    for i = 2, 3 do assert(math.abs(did.nukes[i] - did.nukes[i - 1] - 1) < 0.06) end
    run(25) for _, x in ipairs({ ... }) do
        local d, start = math.max(1, math.sqrt((x - at) ^ 2)), did.nukes[3 - seen]    -- the farthest goes first
        for _, s in ipairs(did.sounds) do if s.x == x and s.file:find("nuke") then assert(math.abs(s.at - start - arrival(d)) < 0.16, d) seen = seen + 1 end end
        assert(d > last, "give the nearest first") last = d
    end
    assert(seen == 3 and did.most <= 112, did.most)
end
three(9000, 1500, 0, -3000) for fx, n in pairs(young) do assert(kinds()[fx] == 3 * n, fx) end
run(243) for fx, n in pairs(old) do assert(kinds()[fx] == 3 * n, "a cloud went early") end run(600) clean("after three nukes")
three(1000, 0, 3000, -3000) world.me.x = 1300 run(10) assert(did.most <= 112, did.most)
-- Three flashes, each as white as one alone, and no wave is weakened by the trembling before another one.
nuke(1000) for _, x in ipairs({ 0, 3000, -3000 }) do world.bomb = { x = x } run(0.7) end world.button = true run(0.1) world.button = false
for i = 1, 3 do while #did.nukes < i do run(0.05) end run(0.4) hud() assert(white == 255) run(0.5) white = 0 hud() assert(white < 200, white) end
local calm = -9 for _, c in ipairs(did.shaken) do if c.kind == "LARGE_EXPLOSION_SHAKE" then calm = c.at + 0.6 else assert(c.at >= calm, "a blow was weakened") end end assert(calm > 0)
nuke(9000, { yaw = math.pi / 2 }) for _, x in ipairs({ 0, -3000, 1500 }) do world.bomb = { x = x } run(0.7) end world.button = true run(0.1) world.button = false
for i = 1, 3 do while #did.nukes < i do run(0.05) end assert(did.dials.postfx_exposure > 4.5, did.dials.postfx_exposure) end
local disc = 99 for _ = 1, 400 do run(0.05) local d = did.dials.sky_sun_disc_size or 0 if did.time > did.nukes[3] + 3.1 then assert(d < disc + 1, "the sun jumps") disc = d end end
-- Bombs that lie close together add up. Three make one nuke that is 1.55 times as large in every direction, and each of them hurts as much as it would alone.
local function looks() local high, wide = 0, 0 for _, f in pairs(world.fx) do
    local d = math.sqrt((f.x - world.me.x) ^ 2 + (f.y + 4) ^ 2) high, wide = math.max(high, (f.z - 2) / d), math.max(wide, f.size / d) end return { high, wide, did.dials.sky_sun_disc_size } end
local function heap(at, many, people, after)    -- the player stands at `at`, `many` bombs lie within 300 metres of 0; `after` seconds from the flash
    nuke(at) world.people = people or {} for i = 1, many do world.bomb = { x = 300 * (i - (many + 1) / 2) / many } run(0.5) end
    world.button = true run(0.1) world.button = false repeat run(0.05) until #did.nukes > 0 run(after or 0)
end
heap(20000, 1, nil, 12) local lone, few = looks(), kinds() heap(20000, 3, nil, 12) local stack, more = looks(), kinds() assert(#did.nukes == 1 and did.said:find("bombs: 3"), did.said)
for fx, n in pairs(few) do assert(more[fx] == n, "more effects than one alone") end
heap(20000, 1, nil, 0.5) lone[3] = looks()[3] heap(20000, 3, nil, 0.5) stack[3] = looks()[3] assert(lone[3] > 1)    -- the disc of the sun: only as long as the balls grow
for i = 1, 3 do assert(math.abs(stack[i] / lone[i] - 3 ^ 0.4) < 0.05, i .. ": " .. stack[i] / lone[i]) end
heap(20000, 10, nil, 12) local ten = looks() heap(20000, 12, nil, 12) for i = 1, 2 do assert(math.abs(looks()[i] / ten[i] - 1) < 0.01 and math.abs(ten[i] / lone[i] - 10 ^ 0.4) < 0.1, i) end
local function blow(at, many) heap(at, many, nil, 0) local from = did.time run(20) for _, s in ipairs(did.sounds) do if s.file:find("nuke") then return s.at - from, world.me.damage end end end
for _, at in ipairs({ 1500, 4000 }) do
    local alone, once = blow(at, 1) local comes, thrice = blow(at, 3)
    assert(math.abs(alone - arrival(at)) < 0.11 and math.abs(comes - 3 ^ 0.4 * arrival(at / 3 ^ 0.4)) < 0.11 and math.abs(thrice - 3 * once) < 4, comes)
end
for many, reaches in pairs({ false, false, true }) do    -- 7 kilometres become 10.9, and 3 become 4.7
    local inside, outside = { x = 10700 }, { x = 11100 } heap(9000, many, { inside, outside }, 25)
    assert((inside.dead ~= nil) == reaches and (inside.pushes ~= nil) == reaches and not outside.dead and not outside.pushes, many)
    heap(4500, many, nil, 20) inside, outside = { x = 4600 }, { x = 4750 } world.people = { inside, outside } run(4) assert((inside.dead ~= nil) == reaches and not outside.dead, many)
    heap(9000, many, nil, 1.55) white = 0 hud() assert((white > 100) == reaches, white) run(0.95) white = 0 hud() assert(white == 0)
end
heap(9000, 1) assert(did.said:find("bombs: 1")) nuke(9000) for _, x in ipairs({ 0, 50, 3000 }) do world.bomb = { x = x } run(0.7) end menu.on_open() assert(menu.footer:find("^Bomb"), menu.footer)
world.bomb = { x = 200 } run(0.7) menu.on_open() assert(menu.footer == "3 bombs, 8.8 km away. Kill for 11 km.", menu.footer)
blast(1, 5, 50) run(1) assert(did.said:find("bombs: 3") and #did.nukes == 1, "a bomb that is shot at takes its neighbours along") world.button = true run(0.1) world.button = false run(6) assert(did.said:find("at 3000 .* bombs: 1") and #did.nukes == 2 and #did.exploded == 1, did.said)
nuke(9000) for _, x in ipairs({ 0, 50 }) do world.bomb = { x = x } run(0.7) end blast(1, 5, 50) run(0.1) assert(#did.exploded == 1 and did.said:find("bombs: 2"), "the neighbours of a bomb that is shot at stay lying")
-- What makes one nuke are all that hang together, each less than 400 metres from the next, in whatever order they were thrown. It goes off at the
-- one in the middle, and the menu counts the same ones.
for _, o in ipairs({ { 0, -390, 390 }, { -390, 0, 390 }, { -390, 390, 0 }, { 390, -390, 0 } }) do
    nuke(9000) for _, x in ipairs(o) do world.bomb = { x = x } run(0.5) end menu.on_open() assert(menu.footer:find("^3 bombs, [89]%.%d km away. Kill for 11 km"), menu.footer)
    world.button = true run(0.1) world.button = false run(6) assert(#did.nukes == 1 and did.said:find("at 0 0 .* bombs: 3"), did.said)
end
assert(plant(9000, 0, 1050, 350, 700) == 1 and did.said:find("at [37][50]0 .* bombs: 4"), did.said) assert(plant(9000, -390, 0, 420) == 2)
nuke(9000) for _, x in ipairs({ -390, 3000, 0, 390 }) do world.bomb = { x = x } run(0.5) end blast(1, 5, 390) run(3) assert(#did.nukes == 1 and did.said:find("at 390 .* bombs: 3"), did.said)
-- Those that were counted lie there until the last bomb has gone. When one of them is hit it is no second nuke, but a new bomb at the same place is.
blast(1, 5, 0) run(3) assert(#did.nukes == 1, "counted twice") blast(1, 0, 2000) run(3) assert(#did.nukes == 2 and did.said:find("at 2000"), "another one is no nuke") did.nukes = { 0 } world.bomb = { x = -390 } run(0.5) blast(1, 5, -390) run(1) assert(#did.nukes == 2)
-- Somebody else's bomb between two of the player's counts as well.
nuke(9000) for _, x in ipairs({ -200, 200 }) do world.bomb = { x = x } run(0.5) end blast(1, 0, 0) run(1) assert(did.said:find("bombs: 3"), did.said)
-- A single tap while older clouds stand: the game has room for 128 effects at once.
for _, at in ipairs({ 9000, 4000, 1000 }) do for _, first in ipairs({ { 0, 3000, -3000 }, { 0, 3000 } }) do
    plant(at, table.unpack(first)) run(10) assert(did.most <= 116, did.most) world.bomb = { x = 1500 } run(0.7) world.button = true run(0.1) world.button = false run(60) assert(#did.nukes == #first + 1 and did.most <= 116, did.most)
end end
-- A second salvo takes the place of the first, and one more bomb that of the oldest cloud.
plant(9000, 1500, 0, -3000) for _, x in ipairs({ 1500, 0, -3000 }) do world.bomb = { x = x } run(0.7) end world.button = true run(0.1) world.button = false run(20) assert(#did.nukes == 6 and did.most <= 112, did.most)
world.me.x = 1000 run(12) blast(1, 5, 500) run(5) assert(#did.nukes == 7 and did.most <= 112, did.most) unload() clean("stopped after seven")

-- Cars: the nearest 45 fly, every sixth explodes. More would crash the game.
local function park(n) local cars = {} for i = 1, n do cars[i] = { x = 1000 + (i * 37 % n) * 0.4 } end return cars end
nuke(1000, { cars = park(300) }) blast(1, 5) run(4) local flown, last = 0, 0
for _, c in ipairs(world.cars) do if c.pushes then flown, last = flown + 1, math.max(last, c.x) end end
assert(flown == 45 and last < 1000 + 45 * 0.4 + 0.1 and #did.blown == 8, flown .. " " .. last .. " " .. #did.blown)
for _, c in ipairs(did.blown) do assert(math.abs(c.dead - burns(c.x)) < 0.35 and c.pushed < c.dead - 1, "it is the fire that makes them explode") end
-- So does the player's own, and only there. One that takes no notice does not explode later.
nuke(1000, { mine = { x = 1000 }, cars = { { x = 1020, tough = true } } }) blast(1, 5) run(burns(1000) - 0.1) assert(#did.blown == 0 and world.mine.pushes) run(9) assert(#did.blown == 2 and did.blown[1] ~= did.blown[2])
nuke(1600, { mine = { x = 1600 } }) blast(1, 5) run(9) assert(#did.blown == 0)
-- What rides on a trailer or hangs on a rack is let go first and pushed again once it is loose; anything else is pushed once.
nuke(1000, { cars = { { x = 1020, held = true, tough = true }, { x = 1025, tough = true } } }) blast(1, 5) run(8)
assert(world.cars[1].held == false and world.cars[1].pushes == 2 and world.cars[2].pushes == 1, "carried vehicles")
-- The wave sweeps up what stands round the player, but not what somebody holds, and not when the game runs out of handles.
local function things() world.things = { { x = 1008 }, { x = 1090, y = 60 }, { x = 1200 }, { x = 1009, held = true }, { x = 900, frozen = true } } return table.unpack(world.things) end
nuke(1000) local close, away, out, held, other = things() blast(1, 5) run(6)
assert(close.broken and close.health == 0 and did.flung[close][1] > 5 and away.broken and not out.broken and not held.broken and other.broken and other.frozen == false)
nuke(1000) handles(1500) close = things() blast(1, 5) run(6) assert(not close.broken, "would crash the game") handles(300) run(3) assert(close.broken)
-- Who walks on through the ruins finds things knocked down there too.
world.things = { { x = 1400 } } world.me.x = 1390 run(4) assert(world.things[1].broken and did.flung[world.things[1]][1] < 5)
-- VISE stops a script that does more than about 118000 steps in one tick.
nuke(1000, { cars = park(300) }) for i = 1, 300 do world.people[i] = { x = 1000 + i } end
local steps, worst = 0, 0 for _, x in ipairs({ 0, 3000, -3000 }) do world.bomb = { x = x } run(0.7) end world.button = true run(0.1) world.button = false run(3.8)
debug.sethook(function() steps = steps + 1 end, "cr")
for _ = 1, 240 do steps = 0 run(0.05) worst = math.max(worst, steps) end debug.sethook() assert(#did.nukes == 3 and worst < 80000, worst)

-- Huge: 24 metres, and a wall protects. Big and smaller leave the damage to the game. Normal does nothing at all.
local function crowd() world.people = { { x = 5 }, { x = 30, wall = true }, { x = 15, wall = true } } return table.unpack(world.people) end
start({ stored = { level = "Huge" } }) tick(1) close, away, behind = crowd() blast(1, 5) run(1)
assert(close.dead and not away.dead and not behind.dead and did.puffs == 3 and #did.nukes == 0 and did.sounds[1].file:find("boom"))
start({ stored = { level = "Big" } }) tick(1) close = crowd() blast(1, 5) run(1) assert(not did.hits[close] and #did.sounds == 1 and did.puffs == 2)
start({}) tick(1) close = crowd() blast(1, 5) run(1) assert(not did.hits[close] and #did.sounds == 0 and did.puffs == 0)
-- 25 bombs at once in a crowd: not too much for one tick, and everybody near them is dead at once all the same.
start({ stored = { level = "Huge" } }) tick(1) for i = 1, 300 do world.people[i] = { x = i % 20 } end
poke(BASE + 0x7645500, string.rep("\0", 256)) for i = 0, 24 do poke(BASE + 0x7645500 + 8 * i, string.pack("<I8", BLAST_AT + 0x800000 + i * 0x100))
poke(BLAST_AT + 0x800000 + i * 0x100, string.pack("<I4I4I8", 1, 0, 5) .. string.rep("\0", 0x60)) end
steps = 0 debug.sethook(function() steps = steps + 1 end, "cr") tick(0.05) debug.sethook() assert(steps < 80000, steps) run(8) for _, h in ipairs(world.people) do assert(h.dead) end

-- The look. The fireball is the game's own explosion in slow motion: each ball lights once, rises with the cloud, and is seen from far away. The
-- rules are turned down only for the moment in which a ball starts, so everybody else's explosions stay as they are.
local function all_of(fx) local list = {} for _, f in pairs(world.fx) do if f.fx == fx then list[#list + 1] = f end end return list end
local SKY, normal = 0xA9C33D4F, nil
for _, plain in ipairs({ false, true }) do
    nuke(9000, { plain = plain }) normal = not plain and rules() blast(1, 5) run(1)
    if plain then assert(#all_of(BALL) == 0 and #all_of(0x18A57A72) == 4) else
        assert(#all_of(BALL) == 14) for _, f in ipairs(all_of(BALL)) do assert(f.on and f.speed < 0.2, "a ball at full speed") end
        for _, f in ipairs(all_of(SMOKE)) do assert(math.abs(f.speed - 0.95) < 0.01 and f.on) end
        local at = RULE_AT[BALL] assert(f32(at + 0x80) == 1 and f32(at + 0x84) == 1 and peek(at + 0x50, 8) == "\0\0\0\0\7\0\0\0", "the explosions of others are slow, too")
        assert(f32(at + 0xA8) == 5000 and f32(at + 0x1070) < 0.01 and f32(at + 0x2070) == 4 and f32(at + 0x2068) == 1 and f32(at + 0x29B0 + 0x80) == 1)
        run(5) assert(f32(at + 0x2068) == 1000 and f32(at + 0x206C) == 1000, "the balls light again and again")
        local balls = all_of(BALL) table.sort(balls, function(a, b) return a.z < b.z end) local low = balls[#balls].z run(20) assert(balls[#balls].z > 2 * low, "the fire stays on the ground")
        run(5) local cap = 0 for _, f in ipairs(all_of(PUFF)) do assert(f.speed < 0.2) if f.z > 200 then cap = cap + 1 assert(f.alpha < 0.5, "the smoke covers the fire") else assert(f.alpha == 1) end end assert(cap == 9 and #all_of(PUFF) == 13) run(12) for _, f in ipairs(all_of(PUFF)) do assert(f.alpha == 1) end
        run(6) assert(#all_of(BALL) == 0) run(240) for _, f in ipairs(all_of(PUFF)) do assert(f.alpha < 0.3, "the cloud goes at once") end
    end
    run(600) clean("after a look") assert(plain or rules() == normal)
    -- the glow round the low sun would be a white tent over the fire
    nuke(9000, { plain = plain }) blast(1, 5) run(8) assert(did.dials[SKY] < 0.1 * 97460) run(21) assert(did.dials[SKY] > 97460) run(9) assert(not did.dials[SKY])
    -- one cloud never takes more than its part of the room, not even for a moment, and six smaller ones have room together
    nuke(9000, { plain = plain }) blast(1, 5) local worst_ = 0 for _ = 1, 320 do run(1) local n = 0 for _, f in pairs(world.fx) do n = n + 1 end if did.time > 6 then worst_ = math.max(worst_, n) end end assert(worst_ > 28 and worst_ <= 35, worst_)
    nuke(9000, { plain = plain }) for i = 1, 6 do world.bomb = { x = 1000 * i - 3000 } run(0.7) end world.button = true run(0.1) world.button = false run(80) assert(#did.nukes == 6 and did.most <= 112, did.most)
end
-- An effect that is not what the script knows is left alone, and one the game loads again somewhere else is found again.
nuke(9000) poke(RULE_AT[BALL] + 0x40, string.pack("<I2", 3)) normal = rules() run(30) unload() load_mod() tick(1) blast(1, 5) run(3) assert(#all_of(BALL) == 0 and #all_of(SMOKE) > 5 and rules() == normal)
nuke(9000) poke(BASE + 0x7BBC050, string.rep("\0", 16)) normal = rules() run(2) blast(1, 5) run(2) assert(#all_of(BALL) == 0 and rules() == normal, "wrote where the library was") run(620)
slow = 0 run(15) assert(slow < 5, slow) assert(did.said:find("simple look")) poke(BASE + 0x7BBC050, string.pack("<I8I8", LIB_AT, 0)) run(5) blast(1, 5) run(2) assert(#all_of(BALL) == 14 and not did.said:find("simple look"))
-- a second nuke while the first cloud stands: its balls light, too
run(8) blast(1, 5, 3000) run(0.1) assert(f32(RULE_AT[BALL] + 0x2068) == 1, "the second fire stays dark") run(6) assert(f32(RULE_AT[BALL] + 0x2068) == 1000) unload() clean("moved")
-- it can go or move in the middle of a nuke: then nothing is written where it was, and the next nuke finds it again
nuke(9000) blast(1, 5) run(0.05) poke(BASE + 0x7BBC050, string.rep("\0", 16)) normal = rules() run(20) assert(rules() == normal, "wrote where the library was")
effects() poke(BASE + 0x7BBC050, string.pack("<I8I8", LIB_AT, 0)) blast(1, 5, 3000) run(2) local good = 0 for _, f in ipairs(all_of(BALL)) do good = good + (f.on and f.speed < 0.2 and 1 or 0) end assert(good == 14, good) unload() clean("moved in the middle")
nuke(9000) poke(LIB_AT + 0x200, string.pack("<I4", 99)) poke(BASE + 0x7BBC050, string.pack("<I8I8", LIB_AT, 0)) run(1.1) slow = 0 run(100) assert(slow < 200, slow)
-- What this script changes and does not get to put back, because it was stopped in the middle, it knows again. Numbers of another mod it leaves alone.
nuke(9000) normal = rules() blast(1, 5) run(10) assert(rules() ~= normal) unload = nil load_mod() tick(1) world.fx, did.dials = {}, {} run(3) blast(1, 5, 500) run(320) assert(rules() == normal, "the cloud is gone, but the effects of the game are not back") unload()
nuke(9000) poke(RULE_AT[BALL] + 0x2070, string.pack("<f", 0.7)) unload() load_mod() tick(1) normal = rules() blast(1, 5) run(5) assert(#all_of(BALL) == 0 and rules() == normal)
-- Big and Huge burn, slower the larger they are, and Normal is the game's own.
for name, want in pairs({ Big = { 1.6, 0.8, 2, 0.6 }, Huge = { 2, 0.7, 5, 0.45, 6, 0.3 }, Normal = {} }) do
    start({ stored = { level = name } }) world.me.x = 100 run(1) normal = rules() blast(1, 5) run(0.2) assert(#did.fire == #want / 2 and rules() == normal, name)
    for i, f in ipairs(did.fire) do assert(f.size == want[2 * i - 1] and math.abs(f.speed - want[2 * i]) < 0.01, name) end
end

-- What a second pair of eyes found (2026-12-30).
local function go(seconds, dt) for _ = 1, math.floor(seconds / dt + 0.5) do did.time = did.time + dt tick(dt) end end
-- A slow PC in a busy place: the cars still fly when the wave comes, not seconds later.
nuke(2000, { cars = park(519) }) for _, c in ipairs(world.cars) do c.x = c.x + 1000 end for i = 1, 133 do world.people[i] = { x = 2000 + i } end
blast(1, 5) go(arrival(2000) + 2.5, 0.1) flown = 0 for _, c in ipairs(world.cars) do if c.pushes then flown = flown + 1 end end assert(flown == 45, flown)
-- A crowded place: each list takes handles, the game has 1850 and crashes when one more is wanted. It takes them back after two seconds.
nuke(1000, { cars = park(400), pool = {} }) for i = 1, 250 do world.people[i] = { x = 1000 + i % 90 } end for i = 1, 900 do world.things[i] = { x = 900 + i % 200, y = i // 5 - 90 } end
blast(1, 5) for _ = 1, 400 do take(0) run(0.05) end assert(world.taken > 1300 and world.taken <= 1850, world.taken)
-- While the arm still swings from the throw (measured: until 0.45 s after the bomb was there), and while the player aims, the game takes the
-- button before the script has its turn and sets the bombs off itself, one after the other. They only pop. The countdown runs, and each is
-- a nuke when the time is up, not before. The button may go down a moment before the bomb is there.
for _, dt in ipairs({ 1 / 60, 1 / 25 }) do for _, swings in ipairs({ 0, 0.45, 99 }) do for late = -3, 40, swings == 0.45 and 1 or 4 do
    nuke(1000) go(0.5, dt) local there, from, now_, gone = 0.6, 0.6 + late / 60, 0.5, false
    while now_ < 7 do
        now_ = now_ + dt world.button = now_ >= from and now_ < from + 0.15
        if now_ >= there and not world.bomb and not gone then world.bomb, there = { x = 1000 }, now_ end
        if world.bomb and world.button and not world.block and now_ > there + dt and now_ < there + swings then blast(1, 5, 1000) world.bomb, gone = false, true end
        go(dt, dt) gone = gone or #did.exploded > 0
        if now_ > math.max(from, there) + 2 * dt and now_ < from + 3.8 then assert(#did.nukes == 0 and look() ~= "", late) end
    end
    assert(#did.nukes == 1, late)
end end end
-- The same with three bombs and the shortest time, with the menu open, and with a bomb the script never saw. A second tap changes nothing, also not the time.
for _, timer in ipairs({ 1, 4 }) do nuke(9000, nil, timer) for _, x in ipairs({ 0, 3000, -3000 }) do world.bomb = { x = x } run(0.7) end
    world.button = true for i = 1, 30 do if i % 9 == 1 and i < 27 and #did.nukes == 0 then blast(1, 5, ({ 0, 3000, -3000 })[i // 9 + 1]) end world.button = i < 3 or i > 15 and i < 18 run(0.05) end
    if timer == 4 then run(2.3) assert(#did.nukes == 0) end run(0.4) assert(#did.nukes > 0, "the second tap began the countdown again") run(12) assert(#did.nukes == 3, #did.nukes)
end
nuke(1000, { bomb = { x = 0 }, menu = true }) run(1) world.button = true blast(1, 5) run(0.1) world.button = false run(3.5) assert(#did.nukes == 0) run(0.5) assert(#did.nukes == 1)
nuke(1000) run(1) world.button = true blast(1, 5, 1000) run(0.1) world.button = false run(3.5) assert(#did.nukes == 0) run(0.5) assert(#did.nukes == 1)
-- But not one that closes the menu.
nuke(1000, { bomb = { x = 0 }, menu = true }) run(1) did.blocked = 0 world.button = true run(1) world.menu = false run(5) assert(#did.nukes == 0 and did.blocked == 0)
-- Three bombs, two of them on cars that drive apart, also after the tap: each goes off where it is by then.
nuke(9000) local one, two = { x = 0 }, { x = 40 } for _, b in ipairs({ one, two, { x = -20 } }) do world.bomb = b run(0.7) end
local where, log_ = {}, vise.log vise.log = function(s) where[#where + 1] = s:match("nuke at (%-?%d+) ") log_(s) end
for i = 1, 460 do one.x, two.x = 10 * i, -10 * i world.button = i == 300 or i == 301 run(0.05) end vise.log = log_
table.sort(where) assert(#did.nukes == 3 and table.concat(where, " "):find("^%-20 %-3[789]%d0 4[12]%d0$"), table.concat(where, " "))
-- Bombs on one heap beep like one.
nuke(9000) for _ = 1, 3 do world.bomb = { x = 0 } run(0.7) end world.button = true run(0.1) world.button = false run(3.7) assert(beeps() == 3, beeps())
-- The bombs of both characters go off, not only those of the one who taps.
nuke(9000) world.bomb = { x = 0 } run(0.5) local first = world.me world.me = { x = 9000 } world.bomb = { x = 3000 } run(0.7) world.button = true run(0.1) world.button = false run(12)
assert(#did.nukes == 2 and did.exploded[first] and did.exploded[world.me])
-- The game goes on listing a bomb for a moment after it went off. That is no new one.
local same = { x = 0 } nuke(9000, { bomb = same }) run(0.7) world.button = true run(0.1) world.button = false repeat run(0.05) until did.exploded[world.me]
world.bomb = same run(0.6) world.bomb = false run(0.3) world.button = true run(0.1) world.button = false run(6) assert(#did.nukes == 1, "planted again")
-- A bomb that bursts while the others are still due goes off once, and a blast from before the script was there is no nuke.
nuke(9000) for _, x in ipairs({ 0, 3000, -3000 }) do world.bomb = { x = x } run(0.7) end world.button = true run(0.1) world.button = false
for _ = 1, 120 do run(0.05) if #did.nukes > 0 and #did.nukes < 3 then blast(1, 5, 3000) end end run(3) assert(#did.nukes == 3, #did.nukes)
start({ stored = { level = "Nuke" } }) blast(1, 5) run(3) assert(#did.nukes == 0, "an old blast")
-- The player drives into the ruins and gets out: the car and who came along are spared, other cars that turn up lie on their roofs, but not hundreds at once.
nuke(1000) blast(1, 5) run(20) world.mine = { x = 1000 } local friend, stranger = { x = 1000, inside = world.mine }, { x = 1002 } world.cars, world.people = park(300), { friend, stranger } world.cars[301] = world.mine
run(4) assert(stranger.dead and not friend.dead) local mine = world.mine world.mine = nil run(3.5) assert(not mine.off and not friend.dead, "the player's own car")
flown = 0 for _, c in ipairs(world.cars) do if c.frozen == false then flown = flown + 1 end end assert(flown > 20 and flown <= 135, flown)
-- The game's own light setting, from a mission for example, is still there after the nuke, also when it came in the middle of it.
nuke(9000) world.mood = 7 blast(1, 5) run(5) assert(world.mood == 7 and next(world.fx)) go(620, 0.25) assert(world.mood == 7) world.mood = nil clean("with a light setting of the game")
nuke(9000) blast(1, 5) run(5) assert(world.mood == 0) world.mood = 7 go(620, 0.25) assert(world.mood == 7) world.mood = nil clean("the game's light setting came later")
-- A graphics mod has changed the setting that moves the sun: it is not searched for every second.
nuke(1000) poke(ENTRIES_AT, string.pack("<I4", 99)) poke(BASE + 0xAB46930, string.pack("<I8I2", SUN_AT, 2)) run(1.1) slow = 0 run(15) assert(slow < 5, slow)

-- Who loads a save finds everything as it was before the nuke: no dark sky, no countdown, and no bomb that still waits.
nuke(9000, { bomb = { x = 0 } }) run(0.7) world.bomb = { x = 3000 } blast(1, 5) run(6) assert(#did.nukes == 1) world.bomb = { x = 6000 } run(0.7) world.button = true run(0.1) world.button = false run(1) assert(look() ~= "")
world.bomb, world.loading = false, true run(3) world.loading = false clean("a save was loaded") assert(look() == "") run(5) world.button = true run(0.1) world.button = false run(6) assert(#did.nukes == 1, "a bomb from before the save was loaded")
world.bomb = { x = 0 } run(0.7) world.button = true run(0.1) world.button = false run(5) assert(#did.nukes == 2)

-- A planted bomb shows the level by its color and by how strong its lamp is, also when the level changes later. Normal is the game's own look.
start({ stored = { level = "Nuke" } }) world.me.x = 9000 local G, looks, calls = "GRAPHICS::_SET_", {}, 0
local function set(name, fn) world.natives[G .. name .. "_FOR_ENTITY"] = function(h, ...) assert(named[h], "painted something else") looks[named[h]] = looks[named[h]] or {} calls = calls + 1 fn(looks[named[h]], ...) end end
set("HIGHLIGHT", function(o, on, r, g, b) o.flash = on and { r, g, b } end) set("LIGHTS_COLOR", function(o, r, g, b) o.color = { r, g, b } end)
set("LIGHTS_INTENSITY", function(o, n) o.strength = n end) set("LIGHTS_RANGE", function(o, n) o.range = n end)
local b1, b2, b3 = { x = 0 }, { x = 3000 }, { x = -3000 }
local function shows(b, r, g, bl) local o = looks[b] return o.color[1] == r and o.color[2] == g and o.color[3] == bl and o.flash and math.abs(o.flash[1] - r / 85) + math.abs(o.flash[2] - g / 85) + math.abs(o.flash[3] - bl / 85) < 0.01 end
local function own(b) local o = looks[b] return o.flash and o.flash[1] == 1 and o.flash[2] == 1 and o.flash[3] == 1 and o.strength == 0.2 and o.range == 0.5 and table.concat(o.color, " ") == "255 0 0" end
world.bomb = b1 run(0.5) assert(shows(b1, 255, 0, 0)) world.bomb = b2 run(0.5) assert(shows(b2, 255, 0, 0)) local once = calls run(5) assert(calls - once >= 40 and calls - once <= 60, "only the flash, five times a second")
looks[b1].flash = { 1, 1, 1 } run(0.3) assert(shows(b1, 255, 0, 0), "the game's own flash came back when the bomb stuck")
local strength, range, colors = 0, 0, {}
for i = 1, 6 do kit_change(i) run(0.3) local o = looks[b1]
    if i == NORMAL then assert(own(b1) and own(b2)) else
        local c = table.concat(o.color, " ") assert(shows(b1, table.unpack(o.color)) and shows(b2, table.unpack(o.color)) and not colors[c]) colors[c] = true
        assert(o.strength > strength and o.range > range and looks[b2].strength == o.strength, "a higher level shines more") strength, range = o.strength, o.range
    end
end
kit_change(NORMAL) run(0.3) once = calls world.bomb = b3 b3.flies = true run(1) kit_change(NORMAL) run(1) assert(calls == once and not looks[b3], "Normal leaves the game alone")
kit_change(5) run(1) assert(not looks[b3], "painted in flight") b3.flies = false run(0.3) assert(shows(b3, 255, 75, 0))
unload() assert(own(b1) and own(b2) and own(b3), "the script left its colors behind")

-- Six stars with the flash, and then the criminal profile falls to Irredeemable, one step after the other. The fake game counts and shows it as the
-- real one does: a face in the corner, only after a deed that led to another level, for six seconds, and what changes meanwhile is missed.
local FACE = { [7] = "Professional", [5] = "Hardened", [4] = "Violent", [2] = "Psycho" }
local law, soul
local function level_of(v) return v > -11 and 7 or v > -41 and 5 or v > -71 and 4 or 2 end
local function deed(worth)
    if soul.cracks >= 3 then return end    -- then it takes none
    soul.value, soul.deeds = math.max(-100, math.min(10, soul.value + worth)), soul.deeds + 1
    if level_of(soul.value) ~= soul.face and did.time >= soul.busy and not soul.due then soul.due = did.time + 0.6 end
end
local function famous(value, cracks, o, at)    -- a nuke `at` metres away
    nuke(at or 9000, o)
    law, soul = { max = 6, stars = 0, cap = 17010 }, { value = value, cracks = cracks, face = level_of(value), busy = 0, deeds = 0, path = {}, who = 7 }
    local own, n = soul, world.natives
    n["CAMERA::IS_SCREEN_FADED_IN"], n["CAMERA::IS_GAMEPLAY_CAM_RENDERING"] = function() return not world.dark end, function() return not world.scene end
    n["PLAYER::GET_MAX_WANTED_LEVEL"] = function() return law.max end
    n["PLAYER::_IS_WANTED_LEVEL_DISABLED"] = function(h) assert(h == world.me) return law.off or false end
    n["PLAYER::GET_WANTED_LEVEL_THRESHOLD"] = function(l) return ({ 1, 400, 1000, 5000, 9500, 17011 })[l] end
    n["PLAYER::_SET_MAX_WANTED_SCORE"] = function(score) law.cap = score end
    n["PLAYER::SET_PLAYER_WANTED_LEVEL"] = function(h, l) assert(h == world.me) law.stars, law.max, law.at = l == 6 and law.cap < 17011 and 5 or l, math.max(law.max, l), law.at or did.time end
    n["PLAYER::_GET_CURRENT_PLAYER_ID"] = function() return soul.who end
    n["PLAYER::_GET_STORY_CHARACTER_TEMPERAMENT_VALUE"] = function(who) assert(who == 7)
        if own.held then own.value, own.cracks = own.held, 0 end    -- by another mod
        if level_of(own.value) ~= 2 and own.cracks < 3 then own.cracks = 0 end    -- a script of the game mends the mask of everybody but psychos
        if own.due and did.time >= own.due then
            own.face, own.busy, own.due = level_of(own.value), did.time + 5.4, nil
            own.path[#own.path + 1] = own.cracks == 3 and "Irredeemable" or FACE[own.face] .. (own.cracks > 0 and own.cracks or "")
            own.first = own.first or did.time
        end
        return own.value
    end
    n["PLAYER::_GET_STORY_CHARACTER_TEMPERAMENT_CONDITION"] = function(who) assert(who == 7) return own.cracks end
    n["PLAYER::_SET_STORY_CHARACTER_TEMPERAMENT_VALUE"] = function(who, v) assert(who == 7) own.value = v end
    n["PLAYER::_SET_STORY_CHARACTER_TEMPERAMENT_CONDITION"] = function(who, c) assert(who == 7 and c >= 0 and c <= 3) own.cracks = c end
    n["PLAYER::_ADD_STORY_CHARACTER_TEMPERAMENT_EVENT"] = function(who, what, x, y, z) assert(who == 7 and what == 0xB3D93F4F and z) deed(-2) end
    if not (o and o.bomb) then blast(1, 5) run(0.05) end
end
local function die(seconds) for _ = 1, seconds * 20 do for _ = 1, 6 do deed(-2) end run(0.05) end end    -- six people a tick
local ALL = "Hardened Violent Psycho Psycho1 Psycho2 Irredeemable"
local function path() return table.concat(soul.path, " ") end
famous(4, 0) assert(law.stars == 6 and law.at <= 0.06, "the stars come with the flash") die(5) assert(path() == "" and soul.value == 4, "the dead were faster")
run(1.8) assert(path() == "Hardened", path()) run(45) assert(path() == ALL and soul.cracks == 3, path()) assert(soul.first > 6 and law.stars == 6)
famous(4, 0) for _ = 1, 100 do for _ = 1, 4 do deed(-2) end run(0.5) end assert(path() == ALL, path())    -- the police die between the steps
famous(4, 0) run(8) deed(-2) run(0.05) assert(soul.value == -25, soul.value)
for value, want in pairs({ [-30] = "Violent Psycho Psycho1 Psycho2 Irredeemable", [-60] = "Psycho Psycho1 Psycho2 Irredeemable", [-90] = "Psycho1 Psycho2 Irredeemable" }) do famous(value, 0) die(5) run(45) assert(path() == want and soul.cracks == 3, path()) end
famous(-90, 1) run(45) assert(path() == "Psycho2 Irredeemable", path()) famous(-90, 3) run(45) assert(path() == "" and soul.value == -90 and soul.cracks == 3)
-- Who keeps the police away, or a mission without them, gets no star, and the switch stays as it is.
for _, off in ipairs({ "max", "off" }) do
    famous(4, 0, { bomb = { x = 0 } }) run(0.7) if off == "max" then law.max = 0 else law.off = true end
    world.button = true run(0.1) world.button = false run(8) assert(#did.nukes == 1 and law.stars == 0 and law.max == (off == "max" and 0 or 6), "stars although they are off")
end
-- A later nuke only puts the next step off, and the steps come once. The dead see nothing: it waits until the player is back.
famous(4, 0) run(1) blast(1, 5) world.bomb = false die(4) run(50) assert(path() == ALL and soul.first > 7.3, path())
for _, away in ipairs({ "dead", "dark", "scene" }) do
    famous(4, 0) run(3) local who = away == "dead" and world.me or world who[away] = 0 run(20) assert(path() == "" and soul.value == 4, away) who[away] = nil run(48) assert(path() == ALL, path())
end
-- A save that is loaded meanwhile is left alone, at any moment. A script that stops takes its lock off the profile. So does the other character.
for _, at in ipairs({ 2, 5.9, 7, 13, 27, 27.4, 34.2, 47.2 }) do
    famous(4, 0) run(at) world.loading = true soul.value, soul.cracks = -30, 0 run(0.05) world.loading = false run(60) assert(soul.value == -30 and soul.cracks == 0, "touched a loaded save at " .. at)
end
famous(-20, 0) run(3) assert(soul.cracks == 3) unload() assert(soul.cracks == 0 and soul.value == -20, "left the lock on")
famous(4, 0) run(3) soul.who = 8 run(30) assert(path() == "" and soul.value == 4 and soul.cracks == 0)
-- A mod that holds the profile wins: no fight without an end.
for _, held in ipairs({ 4, -90 }) do famous(held, 0) run(5) soul.held = held run(20) local n = soul.deeds run(60) assert(soul.deeds == n and n <= 4, n) end

-- The plane, with the real times. The fake game makes what it is asked for after 0.3 seconds, and it knows cameras.
local function sure(ok, why) if not ok then did.wrong = did.wrong or why end end    -- the mod goes on when a call fails, so an error would not be seen
local function sky(at, o)    -- the player stands `at` metres from a bomb at 0; o.lacks: this model is not there, o.none: the game does not even begin with it, o.no: so many times the game has no camera, o.roof, o.sea: how high there is something above the bomb
    o = o or {} o.bomb = o.bomb or { x = 0 }
    whole = true nuke(at, o, o.timer) whole = false
    local n, asked = world.natives, {}
    world.air, world.cams, world.shown, world.forced, world.pads, world.no = {}, {}, false, false, {}, o.no or 0
    world.own, world.speed, world.fast, world.hung, world.open, world.under, world.last, world.near = o.own or 1, o.own or 1, (o.own or 1) > 1 and not o.idles, {}, {}, {}, {}, {}
    if world.fast then poke(BASE + 0xAB778B0, string.pack("<f", 1)) end
    world.quick = function() return peek(BASE + 0xAB778B0, 4) ~= "\0\0\0\0" end    -- not 0: the game runs at the highest of its speeds, and all others are 1
    n["MISC::_GET_SCRIPT_TIME_SCALE"] = function() return world.speed end n["MISC::SET_TIME_SCALE"] = function(v) world.speed = v end
    n["VEHICLE::_IS_VEHICLE_GRAPHICS_READY"] = function() return did.time > did.first + (o.paint or 0) end
    n["ENTITY::ATTACH_ENTITY_TO_ENTITY"] = function(h, on) if h:find("sticky_nuke") then world.hung[h], did.hangs = true, (did.hangs or 0) + 1 elseif h:find("sticky_chute") then world.under[h] = on end end
    n["ENTITY::SET_ENTITY_VISIBLE"] = function(h, on) if type(h) == "string" then world.open[h] = on or nil end end
    local function ask(what) if o.none == what then return end asked[#asked + 1] = { h = what .. #asked, what = what, at = did.time + (o.slow and did.first and what == "plane" and o.slow or 0) } did.first = did.first or did.time return #asked end
    function world.born() for _, a in ipairs(asked) do if did.time >= a.at + 0.3 and not a.born and a.what ~= o.lacks then a.born, world.air[a.h] = true, {} end end end
    n["VISE::_CREATE_VEHICLE_TRACKED"] = function() return ask("plane") end n["VISE::_CREATE_OBJECT_TRACKED"] = ask
    n["VISE::_CREATE_RESULT"] = function(id) world.born() local a = asked[id] if not a or a.free then return 0 end if did.time < a.at + 0.3 then return 1 end if a.what == o.lacks then return 3 end return 2, a.h end
    n["VISE::_CREATE_RELEASE"] = function(id) if asked[id] then asked[id].free = true end end    -- what it has made, or is making, stays
    local function gone(b) sure(world.air[b.s], "deleted twice") world.air[b.s] = nil end n["VEHICLE::DELETE_VEHICLE"], n["OBJECT::DELETE_OBJECT"] = gone, gone
    n["ENTITY::SET_ENTITY_COORDS_NO_OFFSET"] = function(h, x, y, z) world.air[h] = { x = x, y = y, z = z, at = did.time } if h:find("sticky_nuke") then did.last, world.last[h] = world.air[h], world.air[h] sure(not world.hung[h], "a nuke on its plane is moved") end end
    n["ENTITY::DETACH_ENTITY"] = function(h) if type(h) == "table" then h.held = false else sure(world.hung[h], "dropped twice") world.hung[h], did.loose = nil, did.time end end
    n["ENTITY::FREEZE_ENTITY_POSITION"] = function(h, on) if type(h) == "table" then h.frozen = on end end
    local there = n["ENTITY::DOES_ENTITY_EXIST"] n["ENTITY::DOES_ENTITY_EXIST"] = function(h) if world.air[h] then return true end return there(h) end
    local throw = n["ENTITY::SET_ENTITY_VELOCITY"] n["ENTITY::SET_ENTITY_VELOCITY"] = function(h, ...) if type(h) == "string" then return sure(false, "a plane is pushed away") end return throw(h, ...) end
    n["ENTITY::GET_ENTITY_SPEED"] = function() return world.me.speed or 0 end n["ENTITY::GET_ENTITY_HEALTH"] = function() return world.me.health or 200 end
    n["PED::IS_PED_IN_ANY_VEHICLE"] = function() return o.car or false end
    n["PAD::GET_CONTROL_NORMAL"] = function(_, c) return world.pads[c] or 0 end
    n["CAMERA::CREATE_CAMERA"] = function() if world.no > 0 then world.no = world.no - 1 return -1 end world.cams[#world.cams + 1] = true did.cuts = (did.cuts or 0) + 1 return #world.cams end
    n["CAMERA::DESTROY_CAM"] = function(c) sure(world.cams[c], "no such camera") world.cams[c] = false end
    n["CAMERA::SET_CAM_COORD"] = function(c, x, y, z) sure(world.cams[c] and x == x and y == y and z == z, "no such camera") world.eye = { x = x, y = y, z = z } end
    n["CAMERA::RENDER_SCRIPT_CAMS"] = function(on) world.shown = on if on then did.film = did.film or did.time else did.off = did.time end end
    n["CAMERA::_FORCE_CINEMATIC_CAM_RENDERING"] = function(on) world.forced = on end
    n["CAMERA::IS_CINEMATIC_IDLE_CAM_RENDERING"] = function() return world.idle or false end n["CAMERA::_TRIGGER_CINEMATIC_CAM_EXIT"] = function() sure(world.idle, "the call that ends the game's own camera begins it") world.idle = not world.idle end
    n["CAMERA::IS_CINEMATIC_CAM_RENDERING"] = function() return world.forced end
    n["CAMERA::IS_GAMEPLAY_CAM_RENDERING"] = function() return not world.shown and not world.forced and not world.idle and not world.scene end
    n["STREAMING::LOAD_SCENE_START_SPHERE"] = function(x) sure(not world.land, "the game loads only one place at a time") world.land, did.loads = x, (did.loads or 0) + 1 end n["STREAMING::LOAD_SCENE_STOP"] = function() world.land = nil end
    n["CAMERA::IS_SCREEN_FADED_IN"] = function() return true end n["ANIMSCENE::_IS_CUTSCENE_PLAYING"] = function() return world.story or false end
    n["GRAPHICS::_SET_HIGHLIGHT_FOR_ENTITY"] = function(_, _, _, green) did.flashed, did.plain = did.time, green == 1 end    -- the game's own flash is white
    local where = n["ENTITY::GET_ENTITY_COORDS"] n["ENTITY::GET_ENTITY_COORDS"] = function(h, ...) if type(h) == "string" and h:find("plane") then return 1050, 0, 300 end return where(h, ...) end    -- over the player
    n["SHAPETEST::START_EXPENSIVE_SYNCHRONOUS_SHAPE_TEST_LOS_PROBE"] = function(_, _, from, _, _, to) did.low = math.min(did.low or 0, to) return { hit = o.roof and from > o.roof and to < o.roof } end
    n["SHAPETEST::GET_SHAPE_TEST_RESULT_INCLUDING_MATERIAL"] = function(ray, hit, at) buffer.writef32(hit, 0, ray.hit and 1 or 0) buffer.writef32(at, 8, ray.hit and o.roof or 0) end
    n["WATER::GET_WATER_HEIGHT"] = function(_, _, _, b) if o.sea then buffer.writef32(b, 0, o.sea) return true end return false end
    local go = tick tick = function(dt)
        if o.trainer then world.speed = world.own end    -- another mod that sets the speed every tick, before this one has its turn
        go(dt) sure(bar == 1080 or world.loading or world.shown == (bar > 0), "the film and the black round it are not in step")
        sure(world.own == 0.01 or (world.speed == 0.01) == (world.shown or world.forced) and (world.speed == 0.01 or world.speed == world.own) and world.quick() == (world.fast and world.speed ~= 0.01), "the world does not stand still in the film, or not go on after it")
        for chute, on in pairs(world.under) do sure(not (world.hung[on] and world.open[chute]), "a parachute is open under a plane") end
        for h, p in pairs(world.air) do if h:find("plane") and world.shown then for o, q in pairs(world.air) do if o:find("plane") and o < h and p.at == q.at then world.near[#world.near + 1] = math.sqrt((p.x - q.x) ^ 2 + (p.y - q.y) ^ 2) end end end end
    end
    run(0.7)
end
local function push() world.button = true run(0.1) world.button = false return did.time - 0.1 end    -- the button; when it was
local function tidy(why)    -- nothing of the plane and the film is left
    world.born() assert(not did.wrong, did.wrong) assert(next(world.air) == nil, why .. ": something still flies") assert(not world.shown and not world.forced, why .. ": the camera is not back")
    for _, c in pairs(world.cams) do assert(not c, why .. ": a camera is left") end
    assert(world.speed == world.own and world.quick() == world.fast, why .. ": the world stands still")
    for _, s in ipairs(did.sounds) do assert(s.off or s.file:find("beep") or s.file:find("nuke") or s.file:find("boom"), why .. ": still to be heard: " .. s.file) end
end
local function watch(from, to, f) while did.time < to - 1e-6 do run(0.05) f(did.time - from) end end
-- One bomb, one tap: 20 seconds. The plane comes 18 before the flash, its nuke falls for 9 and is at the bomb then, and nothing is left over.
sky(1000) assert(menu.rows[2].format == "20 s") local t0 = push()
run(1) assert(not did.first and look():find("0:19$"), look()) run(18.8) assert(#did.nukes == 0 and did.last) local fell = did.last
assert(fell.x ^ 2 + fell.y ^ 2 < 25 and fell.z > 0 and fell.z < 25, "the nuke misses the bomb") run(0.4)
assert(#did.nukes == 1 and math.abs(did.nukes[1] - t0 - 20) < 0.16 and math.abs(did.nukes[1] - did.first - 18) < 0.16 and math.abs(did.nukes[1] - did.loose - 9) < 0.16)
assert(#did.exploded == 1) run(0.2) tidy("after the flash")
-- The film: from 16 seconds before the flash to one before, six views, and the bomb cannot be thrown. Then the player sees the flash with their own eyes.
assert(did.nukes[1] - did.film > 15.5 and did.nukes[1] - did.film < 16.6 and math.abs(did.nukes[1] - did.off - 0.9) < 0.11 and did.cuts == 6, did.cuts)
sky(1000) push() run(6) assert(world.shown and world.forced and did.muted == did.time and look():find("Move to end the film")) assert(bar > 100 and bar < 160, bar)
run(9) assert(world.shown) unload() tidy("the script stops")
sky(1000) push() local black, all = 0, 0 while not did.off do run(0.05) if world.forced and not world.shown then look() all, black = all + 1, black + (bar == 1080 and 1 or 0) end end
assert(all >= 4 and all <= 12 and black == all, "the game's own film camera is seen") bar = 0 look() assert(bar == 1080) run(0.2) bar = 0 look() assert(bar == 0)
-- The game loads the land round the target, and during the last view that round the player again.
sky(1000) push() run(15) assert(world.land == 0) run(2.5) assert(world.shown and world.land == 1000, world.land) run(3) assert(not world.land and did.loads == 2, "each place is asked for once, or it never gets ready") tidy("the land")
-- Whoever does something gets their own view back for good, and the nuke comes all the same: a step, a turn in the air, the weapon wheel, the menu, death.
for why, act in pairs({ step = function() world.pads.INPUT_MOVE_UD = -1 end, turn = function() world.pads.INPUT_VEH_FLY_YAW_RIGHT = 1 end, wheel = function() world.pads.INPUT_OPEN_WHEEL_MENU = 1 end, menu = function() world.menu = true end, death = function() world.me.dead = true end }) do
    sky(1000) push() run(7) assert(world.shown, why) act() run(0.05) assert(not world.shown and not world.forced, why .. " does not end the film") local cuts = did.cuts
    world.pads, world.menu, world.me.dead = {}, false, false run(12) assert(#did.nukes == 0 and did.cuts == cuts, why .. ": the film comes back") run(1.2) assert(#did.nukes == 1, why) tidy(why)
end
-- During the film the world stands still, and then it goes on at the speed it had, whoever set it. A bullet that was on its way does not end the film.
for _, o in ipairs({ {}, { own = 0.5 }, { own = 0.5, trainer = true }, { own = 2 }, { own = 2, trainer = true }, { own = 2, idles = true }, { car = true } }) do sky(1000, o) push() run(8) assert(world.shown and world.speed == 0.01) world.me.health = 150 run(1) assert(world.shown, "a hit ends the film") run(12) tidy("a film in a world that stands still") world.own, world.speed = 0.7, 0.7 run(1) tidy("another speed after the film") end
for _, own in ipairs({ 0.5, 2 }) do sky(1000, { own = own }) push() run(8) unload() tidy("the script stops while the world stands still") end
-- A trainer's menu slows the world down, too. When it is closed in the middle of the film, the world goes on afterwards as the trainer wants it then.
for _, from in ipairs({ 0.01, 0.5, 2 }) do
    local o = { own = from, trainer = true } sky(1000, o) push() run(8) assert(world.shown and world.speed == 0.01) world.own = 1
    if world.fast then world.fast = false poke(BASE + 0xAB778B0, string.rep("\0", 4)) end
    run(0.3) o.trainer = false run(12) tidy("a menu that closes in the film, from " .. from)
end
-- The next nuke is called while the waves of the one before are on their way. All of that waits like the rest of the world, and goes on after the film.
sky(4500) world.people = { { x = 4510 }, { x = 2900 } } world.cars = { { x = 2990 } } push() run(20.2) assert(#did.nukes == 1) world.bomb = { x = 0, y = 3000 } run(0.3) push() run(1) while not world.shown do run(0.05) end
local function waves() for _, s in ipairs(did.sounds) do if s.file:find("nuke") then return s.at end end end
local from, balls = did.time, #flames() run(0.1) balls = #flames() while world.shown do assert(not waves() and #flames() == balls and not world.people[1].dead, "in the film") run(0.05) end from = did.time - from
assert(from > 8) run(8) assert(#did.nukes == 2 and math.abs(waves() - did.nukes[1] - from - arrival(4500)) < 0.3 and math.abs(world.people[1].dead - did.nukes[1] - from - burns(4510)) < 0.4 and #flames() > balls + 20, "after the film")
-- Close to the one before, its dust stands still as well. In the film it is thin, or nobody would see the next bomb come down.
sky(1000) world.me.lives = 99 push() run(20.2) assert(#did.nukes == 1) world.bomb = { x = 0, y = 3000 } run(0.3) push() for _ = 1, 400 do if world.shown then break end run(0.05) end assert(world.shown, "the next film")
run(0.2) assert(did.dials[0x55CD3591] <= 0.01 and did.dials[0x55CD3591] > 0, did.dials[0x55CD3591]) while world.shown do run(0.05) end run(0.1) assert(did.dials[0x55CD3591] > 0.02, "the dust is back after the film")
-- A mistake in the script stops it for good. The film and the still world must not stay then.
local kit = package.loaded.ui_kit local kit_tick = kit.tick
for _, seconds in ipairs({ 3.4, 8, 14 }) do sky(1000) push() run(seconds) assert(world.speed == 0.01, seconds) kit.tick = function() error("oops") end local fine, why = pcall(run, 0.05) kit.tick = kit_tick assert(not fine and why:find("oops"), why) tidy("a mistake") end
-- The first plane can be white until its paint is there. The film waits for that, but not for ever.
sky(1000, { paint = 1.8 }) push() run(3.7) assert(not world.shown and not world.forced) run(0.6) assert(world.shown) run(16) tidy("wet paint") sky(1000, { paint = 99 }) push() run(4.4) assert(not world.shown and not world.forced) run(1) assert(world.shown) run(15) tidy("no paint")
-- Several nukes make a quick film of the same length: all planes together, not inside each other, and each nuke is seen close to its own target.
-- Before a drop is shown again the nuke hangs on its plane again. When the film is over, at any time, every one falls to its own target, 9 seconds and one after the other.
local function drop(n, o) sky(1500, o) world.cars = {} for i = 2, n do world.bomb = { x = 0, y = 700 * (i - 1) } run(0.5) end return push() end
for n, cuts in pairs({ [2] = 8, [3] = 10, [4] = 12, [5] = 12, [6] = 12 }) do
    t0 = drop(n) local close = {}
    while not did.off do run(0.05)
        if world.shown then for h, p in pairs(world.last) do local i = math.floor(p.y / 700 + 0.5) if (world.eye.x - p.x) ^ 2 + (world.eye.y - p.y) ^ 2 < 1600 and p.x ^ 2 + (p.y - 700 * i) ^ 2 < 1600 then close[i] = true end end end
    end
    local seen = 0 for i in pairs(close) do seen = seen + 1 assert(i >= 0 and i < n, i) end assert(seen == n, n .. " nukes, seen at their targets: " .. seen)
    assert(did.cuts == cuts and t0 + 20 - did.film > 15.5 and math.abs(t0 + 20 - did.off - 0.9) < 0.11, did.cuts) local least, most = 1e9, 0 for _, d in ipairs(world.near) do least, most = math.min(least, d), math.max(most, d) end assert(least > 66 and most < 600 and #world.near > 250, least .. " " .. most)
    local clunks = 0 for _, s in ipairs(did.sounds) do if s.file:find("release") then clunks = clunks + 1 end end assert(clunks == math.min(n, 8 - n) + 1, "every drop that is shown is heard once: " .. clunks)
    run(n + 0.4) assert(#did.nukes == n) for i, at in ipairs(did.nukes) do assert(math.abs(at - t0 - 19 - i) < 0.16, at) end
    local at = {} for _, p in pairs(world.last) do at[#at + 1] = math.floor(p.y / 700 + 0.5) assert(p.x ^ 2 + (p.y - 700 * at[#at]) ^ 2 < 25 and p.z > 0 and p.z < 25, "a nuke misses its bomb") end table.sort(at) for i = 1, n do assert(at[i] == i - 1, n) end tidy(n .. " nukes")
end
for stop = 4, 18, 2 do
    t0 = drop(3) run(stop) assert(world.shown, stop) world.pads.INPUT_MOVE_UD = 1 run(0.05) world.pads = {} assert(not world.shown) local cut = did.cuts
    local hung = 0 for _ in pairs(world.hung) do hung = hung + 1 end local due = 0 for i = 0, 2 do if did.time < t0 + 11 + i - 0.03 then due = due + 1 end end assert(math.abs(hung - due) <= 1 and (stop > 10 and hung <= 3 or hung == 3), stop .. ": " .. hung .. " " .. due)
    while #did.nukes == 0 do run(0.05) end local low, high = 1e9, 0 for h, p in pairs(world.last) do if world.air[h] then low, high = math.min(low, p.z), math.max(high, p.z) end end assert(high > low + 30, "they come down one after the other")
    while did.time < t0 + 22.6 do run(0.05) end assert(#did.nukes == 3 and did.cuts == cut) for _, p in pairs(world.last) do assert(p.x ^ 2 + (p.y - 700 * math.floor(p.y / 700 + 0.5)) ^ 2 < 25 and p.z < 25, "a nuke misses its bomb") end tidy("three nukes, stopped after " .. stop)
end
-- With the shortest time all planes are in it as well, and one that comes late does not hold it up.
drop(3, { timer = 1 }) while not did.off do run(0.05) end assert(did.cuts == 10, did.cuts) run(5) tidy("15 seconds, three nukes")
drop(2, { slow = 1 }) while not did.off do run(0.05) end assert(did.cuts == 8, did.cuts) run(5) tidy("a plane that comes a little late")
drop(2, { slow = 4 }) run(5.2) assert(world.shown) while not did.off do run(0.05) end assert(did.cuts == 6, did.cuts) run(5) assert(#did.nukes == 2) tidy("a plane that comes late")
sky(1000) world.me.speed = 3 push() run(8) assert(not world.shown and look():find("Stop to watch the plane"), look()) world.me.speed = 0 run(1) assert(world.shown) run(12) tidy("a late film")
-- The switch: without the film nothing asks for it, the world goes on and the nuke comes on time. The choice is kept, and can be changed under way.
sky(1000) assert(menu.rows[3].value == true) set_film(false) assert(stored.cutscene == false) t0 = push()
for _ = 1, 190 do run(0.1) assert(not world.shown and not world.forced and world.speed == world.own and not look():find("plane")) end assert(did.first and not did.film)
run(1.2) assert(#did.nukes == 1 and math.abs(did.nukes[1] - t0 - 20) < 0.16) tidy("the film is off")
start({ stored = { level = "Nuke", cutscene = false } }) assert(menu.rows[3].value == false) start({ stored = { level = "Nuke", cutscene = true } }) assert(menu.rows[3].value == true)
sky(1000) set_film(false) push() run(8) assert(not world.shown) set_film(true) assert(stored.cutscene == true) run(1) assert(world.shown) run(12) tidy("switched on under way")
-- In a car the game's film camera stays off, and the black covers the small map. A camera of the game for those who do nothing is ended with the film.
sky(1000, { car = true }) push() run(8) look() assert(world.shown and not world.forced and bar > 210) run(13) tidy("in a car")
sky(1000, { idle = true }) push() run(8) assert(world.shown and world.idle) run(13) assert(not world.idle) tidy("after a rest")
sky(1000) push() run(8) assert(world.shown and not world.idle) run(13) assert(not world.idle, "the call that ends that camera has started it")
sky(1000, { idle = true }) push() run(8) world.idle = false run(13) assert(not world.idle, "the call that ends that camera has started it again")
sky(1000) push() run(8) world.idle = true run(13) assert(not world.idle, "the player rests during the film, and the game shows them from all sides at the flash")
-- A scene of the story ends the film, and none begins during one.
sky(1000) push() run(8) assert(world.shown) world.story = true run(0.05) assert(not world.shown and not world.forced) run(13) tidy("a scene") sky(1000) world.story = true push() run(12) assert(not did.film) run(9) assert(#did.nukes == 1)
-- The game has no camera at first, and then none for a cut: the film begins a moment later, the cut comes a moment later. The music starts once.
sky(1000, { no = 3 }) push() run(7) assert(world.shown) world.no = 30 run(5) assert(world.shown and world.no == 0) run(9) tidy("few cameras")
local songs = 0 for _, s in ipairs(did.sounds) do if s.file:find("dread") then songs = songs + 1 end end assert(songs == 1 and did.cuts == 6, songs)
sky(1000, { no = 1e9 }) push() run(5) assert(not did.film and world.forced) world.pads.INPUT_JUMP = 1 run(0.1) assert(not world.forced, "left in the dark") run(16) assert(#did.nukes == 1) tidy("no camera at all")
sky(1000, { no = 1e9 }) push() run(8) assert(not world.forced, "black for longer than a moment") bar = 0 look() assert(bar == 0) run(13) assert(not did.film and #did.nukes == 1) tidy("no camera at all")
-- A model is missing, or the game makes nothing at all: no plane, but the nuke is on time.
for i, lacks in ipairs({ "plane", "sticky_nuke", "sticky_bomber", "sticky_chute", "plane", "sticky_nuke", "sticky_bomber", "sticky_chute" }) do sky(1000, { [i > 4 and "none" or "lacks"] = lacks }) push() run(19.8) assert(did.grounded == 1 and #did.nukes == 0 and not did.film, lacks) run(0.4) assert(#did.nukes == 1) tidy(lacks) end
-- Another level calls the plane off, as long as the nuke hangs on it, and the bomb lies there as before. A nuke that falls cannot be called back.
sky(1000) push() run(8) kit_change(HARMLESS) run(0.05) tidy("called off") run(15) assert(#did.nukes == 0 and #did.exploded == 0 and look() == "") kit_change(NUKE) run(0.3) push() run(20.1) assert(#did.nukes == 1)
sky(1000) push() run(12) assert(did.loose) kit_change(HARMLESS) run(8.2) assert(#did.nukes == 1 and #did.exploded == 1) tidy("too late")
sky(1000) push() run(2.1) kit_change(HARMLESS) run(1) tidy("called off while the game still makes the plane")
-- Bombs next to each other get one plane, others each their own. A bomb that is planted when the planes are there waits for the next tap.
sky(1000) world.bomb = { x = 100 } run(0.5) world.bomb = { x = -3000 } run(0.5) push() run(4) local many = 0 for h in pairs(world.air) do if h:find("plane") then many = many + 1 end end assert(many == 2, many)
world.bomb = { x = 6000 } run(18) assert(#did.nukes == 2 and math.abs(did.nukes[2] - did.nukes[1] - 1) < 0.06 and look() == "") tidy("two planes") push() run(20.1) assert(#did.nukes == 3 and did.said:find("at 6000 .* bombs: 1"), did.said)
-- One that is planted near the target in that time makes the nuke stronger, as before, and has gone off with it. Not with another level chosen: then it is no nuke.
sky(1000) push() run(10) world.bomb = { x = 300 } run(10.1) assert(#did.nukes == 1 and did.said:find("at 0 .* bombs: 2"), did.said) push() run(21) assert(#did.nukes == 1, "a bomb that has gone off is still there")
sky(1000) push() run(12) kit_change(HARMLESS) world.bomb = { x = 300 } run(8.1) assert(#did.nukes == 1 and did.said:find("bombs: 1"), did.said)
-- A bomb still in the air when the planes are called flashes red all the same as soon as it sticks, and the roof above it is found.
sky(1000, { timer = 15, roof = 60, bomb = { x = 0, flies = true } }) push() run(1) assert(did.first and not did.flashed) world.bomb.flies = false run(6) assert(did.time - did.flashed < 0.3 and not did.plain) run(7.95) assert(did.last.z > 60 and did.last.z < 80, did.last.z)
-- The script stops: the bomb that marked the target looks like the game's own again.
sky(1000) push() run(8) unload() assert(did.plain, "a red bomb stays behind") tidy("stopped with a plane in the air")
-- A bomb that is shot at calls the plane at once, for its own heap. The others wait.
sky(9000) world.bomb = { x = 50 } run(0.5) world.bomb = { x = 3000 } run(0.5) local hit_at = did.time blast(1, 5, 50) run(17.8) assert(#did.nukes == 0) run(0.4) assert(#did.nukes == 1 and did.said:find("bombs: 2"), did.said)
run(20) assert(#did.nukes == 1) push() run(20.1) assert(#did.nukes == 2 and did.said:find("at 3000 .* bombs: 1"), did.said)
-- The nuke comes down on the one that was shot at, not on the one in the middle. Another heap that is shot at in the meantime is next.
sky(9000) for _, x in ipairs({ 100, 200, 3000 }) do world.bomb = { x = x } run(0.5) end blast(1, 5, 200) run(5) blast(1, 5, 3000) run(13.2) assert(#did.nukes == 1 and did.where:find("at 200 .* bombs: 3"), did.where)
run(28.5) assert(#did.nukes == 1 and did.cuts == 12, "one film each, and time to look at the first nuke") run(0.8) assert(#did.nukes == 2 and did.where:find("at 3000 .* bombs: 1"), did.where) tidy("one heap after the other") run(50) assert(#did.nukes == 2)
-- Called off it does not begin again by itself, also when the bomb beside it is taken for the one that was shot at.
sky(9000) world.bomb = { x = 10 } run(0.5) blast(1, 5, 10) run(5) assert(did.first) kit_change(HARMLESS) run(1) kit_change(NUKE) run(25) assert(#did.nukes == 0 and look() == "") tidy("a shot, then another level")
-- The nuke counts for whom the player is when it goes off, and for nobody when it was nobody's.
sky(1000) push() run(8) local later = { x = 1000 } world.me = later world.people = { later } run(20) assert(later.by == later, "it counts for somebody who is not there any more")
sky(1000) blast(1, 5) run(8) later = { x = 1000 } world.me = later world.people = { later } run(20) assert(later.by == later, "a shot counts for somebody who is not there any more")
sky(1000) local nobody = { x = 1010 } world.people = { nobody } blast(1) run(26) assert(#did.nukes == 1 and nobody.by == nobody, "it counts for the player")
-- One clock for all, also when the player is not there for a moment.
sky(1000) t0 = push() run(9) local is_there = world.natives["PLAYER::PLAYER_PED_ID"] world.natives["PLAYER::PLAYER_PED_ID"] = function() end run(1) world.natives["PLAYER::PLAYER_PED_ID"] = is_there run(6)
local shows = tonumber(look():match("[%d%.]+")) assert(math.abs(shows - (t0 + 20 - did.time)) < 0.16, look()) run(4.2) assert(#did.nukes == 1 and math.abs(did.nukes[1] - t0 - 20) < 0.16)
-- A bomb that is shot at while its plane is on the way changes nothing, and it is not there any more for the next tap.
sky(1000) push() run(8) blast(1, 5) run(12.1) assert(#did.nukes == 1 and did.where:find("bombs: 1"), did.where) push() run(21) assert(#did.nukes == 1, "a bomb that has gone off is still there")
-- The nuke comes down on the roof above the bomb, or on the water.
for high, o in pairs({ [60] = { roof = 60 }, [12] = { sea = 12 }, [40] = { roof = 40, sea = 5 } }) do sky(1000, o) push() run(19.95) assert(did.last.z > high and did.last.z < high + 20, did.last.z) run(0.4) tidy("on a roof") end
sky(1000, { sea = -30 }) push() run(19.95) assert(did.last.z > 0 and did.last.z < 20 and did.low == 0, "a bomb on a bridge is looked for under water")
-- The wave of the first nukes leaves the last plane alone, and the nuke follows a bomb on a car that drives.
sky(1000) for _, b in ipairs({ { x = 2000 }, { x = 1000, y = 1000 }, { x = 1000, y = -1000 } }) do world.bomb = b run(0.5) end push() run(4) for h in pairs(world.air) do if h:find("plane") then world.cars[#world.cars + 1] = h end end assert(#world.cars == 4) run(19.5) assert(#did.nukes == 4) tidy("four planes")
local ride = { x = 0 } sky(1000, { bomb = ride }) push() local step, x = 0, 0 for i = 1, 396 do ride.x = i run(0.05) if i > 336 then step, x = math.max(step, math.abs(did.last.x - x - 1)), did.last.x elseif did.last then x = did.last.x end end assert(math.abs(did.last.x - 396) < 8 and step < 0.15, did.last.x .. " " .. step) run(0.4) assert(did.said:find("nuke at 39%d"), did.said)
-- Stopped at any time, or a save is loaded: everything is gone and the player's own camera is back.
for _, t in ipairs({ 0.1, 2.1, 3, 3.75, 6, 10, 11.5, 17, 19.5 }) do
    sky(1000) push() run(t) unload() tidy("stopped after " .. t)
    sky(1000) push() run(t) world.loading = true run(1.1) world.loading = false tidy("a save was loaded after " .. t) run(22) assert(#did.nukes == 0 or t > 18.8, "a nuke from before the save was loaded") tidy("long after a save was loaded")
end
-- The times: 15 seconds is the shortest, and one from before 0.9.0 that is shorter becomes 20.
sky(1000, { timer = 4 }) assert(menu.rows[2].format == "20 s" and menu.rows[2].max == 11) set_timer(1) assert(stored.timer == 15) t0 = push() run(15.2) assert(#did.nukes == 1 and math.abs(did.nukes[1] - t0 - 15) < 0.16 and did.film) tidy("15 seconds")

-- A grenade is none of our business, nor is anything in another version of the game.
nuke(1000) blast(0) run(2) assert(#did.nukes == 0)
start({ other = true, stored = { level = "Nuke" } }) tick(1) blast(1) world.bomb = { x = 0 } run(1) world.button = true run(0.1) world.button = false run(6) assert(#did.nukes == 0 and did.blocked == 0)

print("sticky_situation: all checks passed, at most " .. worst .. " calls and returns a tick")
