-- Sticky Situation 0.9.1: how hard sticky bombs hit, from "opens the safe, hurts nobody" to a hydrogen bomb.
-- https://github.com/BlackPaw21/Sticky-Situation, MIT License, copyright (c) 2026 BlackPaw21
--
-- For VISE (scripts folder), GTA VI build 1.0.2.1. Press T (controller: LB + D-pad up); the keys are a few lines down.
-- Story mode only: it switches itself off in a game that has multiplayer (see is_story). It never connects to anything.
--
-- The game keeps one block of numbers per kind of explosion, and one record for how its blast looks. Both of the sticky bomb's
-- are used by nothing else, so grenades and rockets stay as they are. Sticky bombs that other people throw change too.
-- What breaks doors, safes and glass is a number of its own in that block. It is never lowered.
-- With the nuke chosen a sticky bomb only marks the target: a plane comes and drops the nuke on it, and a film shows it (see "The plane").
-- The nuke is made by the script: the sun becomes the light of the fireball, the game's own explosions in slow motion become the fireball
-- and its smoke the mushroom cloud, and a shock wave and a wave of fire run outwards and hit what they reach. It goes off
-- wherever the bomb lies, from any distance. Bombs less than 400 metres apart add up to one larger nuke. Others go off one second after
-- the other, up to three of them at full size.
-- The flash brings six stars, unless the wanted level is switched off (max level 0, or a mission). Afterwards the Criminal Profile falls step by
-- step to Irredeemable, each step with the game's own notice (see `blame`). The game saves that: it is not undone by itself.
--
-- Reading the game's memory outside its program file takes 6 ms each time, a sixth of a frame. So nothing here does it every tick.
-- Kept to syntax plain Lua 5.4 also accepts, so test_sticky_situation.lua can run it without the game.

local KEY_MENU, PAD_MENU = "T", { "LB", "DPAD_UP" }

local UI = require("ui_kit")
local World = require("world_helpers")
local call = vise.native.call

-- damage, size, push and shake: how many times the game's own numbers. 20 is the most the game itself allows for the size.
-- hear and see: how far away people notice the blast, in metres; the game's own way is -1, which means 150 and 80.
-- boom: the script's own sound on top of the game's, as loud as at the bomb up to `near`, gone at `far`.
-- reach: how far the script itself hurts people, unless a wall protects them.
-- fire: effects of the game that are added, because the bomb itself only throws sparks: that of a large blast, a petrol station and the smoke
-- afterwards; each with its size and speed, for the larger a fire is the slower it looks.
-- color: red, green and blue of a planted bomb. lamp: how strong its lamp is and how many metres it reaches, more on every level.
-- On Nuke the bomb itself is as weak as on Harmless: everything the nuke does comes from this script.
local NORMAL = 3
local LEVELS = {
    { name = "Harmless", damage = 0.005, size = 0.5, push = 0.25, shake = 0.25, hear = 30, see = 20,
        color = { 0, 90, 255 }, lamp = { 15, 2 }, about = "For safes and doors. Hurts nobody." },
    { name = "Small", damage = 0.4, size = 0.7, push = 0.6, shake = 0.6, hear = 90, see = 60,
        color = { 0, 255, 25 }, lamp = { 50, 3.5 }, about = "Less than half of the usual damage." },
    { name = "Normal", damage = 1, size = 1, push = 1, shake = 1, hear = -1, see = -1, about = "The game's own sticky bomb." },
    { name = "Big", damage = 3, size = 3, push = 2, shake = 1.2, hear = 300, see = 160, color = { 255, 190, 0 }, lamp = { 200, 6 },
        boom = { file = "boom", near = 25, far = 500, volume = 0.8 }, about = "Reaches 9 metres.",
        fire = { { 0xD3F69C42, 1.6, 0.8 }, { 0x3CE282F8, 2, 0.6 } } },
    { name = "Huge", damage = 8, size = 8, push = 5, shake = 1.6, hear = 700, see = 400, reach = 24, color = { 255, 75, 0 }, lamp = { 600, 10 },
        boom = { file = "boom", near = 60, far = 1400, volume = 1.2 }, about = "Reaches 24 metres. Walls protect.",
        fire = { { 0x087652AF, 2, 0.7 }, { 0xD3F69C42, 5, 0.45 }, { 0x3CE282F8, 6, 0.3 } } },
    { name = "Nuke", damage = 0.005, size = 0.5, push = 0.25, shake = 0.25, hear = 30, see = 20, nuke = true,
        color = { 255, 0, 0 }, lamp = { 1500, 16 }, about = "Kills for 7 km. Get far away first." },
}

-- Place in the block, the game's own number, what scales it, and the smallest factor allowed.
local FIELDS = {
    { 0x04, 200, "damage" }, { 0x08, 75, "damage" },    -- at the centre and at the edge
    { 0x20, 2.5, "size" }, { 0x24, 3, "size" },         -- radius
    { 0x28, 19, "size" },                               -- how fast it spreads
    { 0x30, 100, "damage", 1 },                         -- the most that one thing with many parts can take
    { 0x38, 60, "push" }, { 0x70, 0.5, "shake" },
}
local HEAR, SEE = 0x78, 0x7C
local STICKY, BLOCK_SIZE = 1, 192            -- the sticky bomb is explosion number 1
local LOOK, LOOK_SIZE = 0x6818372E, 0x40     -- the name of its look, and where a look keeps its size (1)

-- Pieces of the game's code that use the two tables and the number in `still`. If they differ, this is another version and nothing is touched.
local CODE = {
    { 0xC65040, "\x89\xCA\x0F\xB7\x05\x5F\x69\xD4\x08\x48\x8D\x14\x52\x48\xC1\xE2\x06\x48\x03\x15\x48\x69\xD4\x08" },
    { 0x19BBFB1, "\x0F\xB7\x15\x28\x77\xFE\x07\x48\x85\xD2\x0F\x84\x91\x00\x00\x00\x4C\x8B\x05\x10\x77\xFE\x07" },
    { 0x3E957CA, "\x83\x3D\xDF\x20\xCE\x06\x00" },
}
local BLOCKS, LOOKS = 0x99AB9A0, 0x99A36D8    -- each: address of the list, then how many
local BLASTS = 0x7645500                       -- addresses of the 32 blasts going on now, 0 for none: kind at 0, owner at 8, place at 0x60
local HANDLES = 0x98F84A0                      -- address of the game's list of handles: how many there are at 0x0C, how many are taken at 0x10
local MOODS = 0xAB46930                        -- address of the list of the game's light settings, then how many

local BOMB, DETONATE = 0x25EAE03C, 0x73846677  -- the weapon, and the button that sets it off
local TIMES = { 15, 20, 25, 30, 45, 60, 90, 120, 180, 300, 600 }    -- seconds from the button to the nuke; the plane needs the first 15

local level = NORMAL
for i, l in ipairs(LEVELS) do if l.name == vise.storage.get("level") then level = i end end
local timer = 2                                 -- the setting "Timer": which one of TIMES
for i, s in ipairs(TIMES) do if s == vise.storage.get("timer") then timer = i end end
local base, changed, wait = nil, level ~= NORMAL, 0    -- base: the game in memory, 0 when it is another version
local block, written                                    -- where the bomb's block is; which lists and level the numbers were last put for
local now, menu = 0, nil
local locked = false    -- not story mode: off until the game starts again

local function try(name, sig, ...)
    local ok, a, b, c = pcall(call, name, sig, ...)
    if ok then return a, b, c end
end
local function mix(a, b, u) return a + (b - a) * math.max(0, math.min(1, u)) end

-- The game's numbers ------------------------------------------------------------------------------
local function read(at, size) return at > 0 and vise.memory.read(at, size) or nil end
local function address(b, at) return buffer.readu32(b, at) + buffer.readu32(b, at + 4) * 4294967296 end

local function find_game()
    local ok, at = pcall(call, "VISE::_GAME_IMAGE_BASE", "->u64")
    base = ok and tonumber(at) or 0
    for _, c in ipairs(CODE) do
        local code = read(base + c[1], #c[2])
        if base > 0 and not (code and buffer.tostring(code) == c[2]) then base = 0 end
    end
    if base == 0 then vise.log("Sticky Situation: another version of the game, nothing is changed") end
end

-- Where the sticky bomb's block is, or nil while the game has not loaded it.
local function find_block()
    local list = read(base + BLOCKS, 10)
    if not list or buffer.readu16(list, 8) <= STICKY then return nil end
    local at = address(list, 0) + STICKY * BLOCK_SIZE
    local b = read(at, BLOCK_SIZE)
    if b and buffer.readu32(b, 0) == STICKY and buffer.readu32(b, 0xAC) == LOOK then return at end
end

-- Where the size of its look is, or nil.
local function find_look()
    local list = read(base + LOOKS, 10)
    local n = list and buffer.readu16(list, 8) or 0
    local names = n > 0 and n <= 256 and read(address(list, 0), n * 16)
    if not names then return nil end
    for i = 0, n - 1 do
        if buffer.readu32(names, i * 16) == LOOK then
            local looks = read(address(names, i * 16 + 8), 10)
            return looks and buffer.readu16(looks, 8) == 1 and address(looks, 0) + LOOK_SIZE or nil
        end
    end
end

-- Puts one number in the game's memory. No function for scripts does that, so it goes through one that writes its result where
-- it is told: how far along a line from 0 to 1 a wall stands. The wall is put at `value`.
local function put(at, value)
    pcall(call, "MISC::GET_LINE_PLANE_INTERSECTION", "v3,v3,v3,v3,u64->b", 0, 0, 0, 0, 0, 1, 0, 0, value, 0, 0, -1, at)    -- with a wall that faces the other way a 0 arrives as minus 0
end

-- What the block has to hold for the chosen level, and whether it does.
local function numbers()
    local l = LEVELS[level]
    local want = { [HEAR] = l.hear, [SEE] = l.see }
    for _, f in ipairs(FIELDS) do want[f[1]] = f[2] * math.max(l[f[3]], f[4] or 0) end
    return want
end
local function fits(want)
    local b = read(block, BLOCK_SIZE)
    for at, v in pairs(want) do
        if not b or math.abs(buffer.readf32(b, at) - v) > math.abs(v) * 1e-5 then return false end
    end
    return true
end

-- Makes the game's numbers fit the chosen level. True when all of them do. The slow part is done only when the game has moved
-- its lists or the level is another one; `again` does it anyway.
local function apply(again)
    if base == nil then find_game() end
    if base == 0 or locked then return false end
    if level == NORMAL and not changed then return true end
    local a, b = read(base + BLOCKS, 10), read(base + LOOKS, 10)
    local key = a and b and buffer.tostring(a) .. buffer.tostring(b) .. level
    if key and key == written and not again then return true end
    written, block = nil, find_block()
    local look = block and find_look()
    if not look then return false end
    local want = numbers()
    for at, v in pairs(want) do put(block + at, v) end
    put(look, LEVELS[level].size)
    if not fits(want) then return false end
    written, changed = key, level ~= NORMAL
    return true
end

-- Sound -------------------------------------------------------------------------------------------
local sounds, listen_until = {}, 0    -- sounds: still on their way

local function camera() return try("CAMERA::GET_FINAL_RENDERED_CAM_COORD", "->v3") end
local function away(x, y, z)    -- metres from the camera
    local cx, cy, cz = camera()
    return cz and math.sqrt((cx - x) ^ 2 + (cy - y) ^ 2 + (cz - z) ^ 2) or 0
end
local function sound(file, x, y, z, o, delay) sounds[#sounds + 1] = { file, x, y, z, o, now + (delay or 0) } end
local function play_sounds()
    if #sounds == 0 and now > listen_until then return end
    local x, y, z = camera()
    local _, _, yaw = try("CAMERA::GET_FINAL_RENDERED_CAM_ROT", "i32->v3", 2)
    if not z or not yaw then return end
    pcall(vise.audio.listener, x, y, z, yaw)
    for i = #sounds, 1, -1 do
        local s = sounds[i]
        if now >= s[6] then
            table.remove(sounds, i)
            pcall(vise.audio.play_at, "StickySituationAudio/" .. s[1] .. ".wav", s[2], s[3], s[4], s[5])
            listen_until = now + 40
        end
    end
end

-- People and cars that are hit --------------------------------------------------------------------
-- victims: h, car, where to (ox, oy: one metre long), when (at), push in metres per second, damage, by.
local NOBODY = string.rep("\0", 16)
local DEATH_FALL = 0xDE96CE13    -- the way of falling that lets a body fly
local victims = {}

local function is_dead(h) return try("ENTITY::IS_ENTITY_DEAD", "h->b", h) ~= false end
local function throw(e, v, up) try("ENTITY::SET_ENTITY_VELOCITY", "h,v3->", e.h, e.ox * v, e.oy * v, up or 0.45 * v) end
local function fall(h)
    local b = buffer.create(0x90)
    buffer.writeu32(b, 0, DEATH_FALL)
    buffer.writeu32(b, 4, 3000)
    buffer.writeu32(b, 8, 6000)
    try("PED::_REQUEST_RAGDOLL_FOR_PED", "h,buf->b", h, b)
end
-- Both are called every tick and answer true when they are done. t: seconds since the hit.
local function hurt(e, t)
    if e.push > 0 and t < 1.5 then
        local x, y = try("ENTITY::GET_ENTITY_VELOCITY", "h,i32->v3", e.h, 0)
        if not x then return true end
        if x * x + y * y < 64 then    -- does not fly yet: off the feet first, then away, and dead only after that, or they stay where they are
            if t >= (e.fall or 0) then e.fall = t + 0.15 fall(e.h) end
            if t > 0.1 then throw(e, e.push) end
        end
    end
    if e.damage > 0 and t >= (e.push > 0 and 0.3 or 0) and t >= (e.again or 0) and (e.tries or 0) < 8 then
        if not is_dead(e.h) then    -- the game loses part of the hits, so again until it worked
            e.again, e.tries = t + 0.25, (e.tries or 0) + 1
            try("PED::APPLY_DAMAGE_TO_PED", "h,i32,i32,h,b,i32->", e.h, e.damage, -1, e.by == NOBODY and e.h or e.by, true, -1)    -- it needs an attacker
        elseif e.push == 0 then
            return true
        end
    end
    if t < 3 then return false end
    if e.push > 20 and is_dead(e.h) then throw(e, -0.3 * e.push, 2) end    -- the air rushes back to the bomb
    return true
end
-- The wave throws the cars, and they lose their windows and, where it kills, their lights. The fire that comes behind it makes some of them
-- explode (see slow.ignite): thirty burning ones would cost a quarter of the frame rate.
local function topple(e)    -- where the wave has been long ago the cars lie on their roofs and sides already, each in its own place
    local x, y, z = try("ENTITY::GET_ENTITY_COORDS", "h,b->v3", e.h, true)
    local yaw, roll = try("ENTITY::GET_ENTITY_HEADING", "h->f32", e.h), ({ 1, 1, 0.5, -0.5, 0 })[math.random(5)] * math.pi
    if not z or not yaw or roll == 0 or try("ENTITY::IS_ENTITY_ATTACHED", "h->b", e.h) ~= false then return end
    try("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", e.h, false)
    try("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", e.h, x, y, z + 0.7, false, false, false, -1)
    try("ENTITY::SET_ENTITY_ROTATION", "h,v3,i32,b->", e.h, 0, roll, yaw + 0.4 * math.random() - 0.2, 2, true)
    try("PHYSICS::ACTIVATE_PHYSICS", "h->", e.h)
    try("ENTITY::SET_ENTITY_VELOCITY", "h,v3->", e.h, e.ox, e.oy, -2)    -- without a push they sleep on, in the air
end
local function wreck(e, t)
    if t < (e.again or 0) then return false end
    e.again, e.tries = t + 0.8, (e.tries or 0) + 1
    if try("ENTITY::DOES_ENTITY_EXIST", "h->b", e.h) == false then return true end
    if e.fire then    -- once only: a few parked ones ignore it, and would explode long after the fire
        if not is_dead(e.h) then try("VEHICLE::EXPLODE_VEHICLE", "h,b,b,h->", e.h, true, false, e.by) end
        return true
    end
    if e.tries == 1 then
        for w = 0, 7 do try("VEHICLE::SMASH_VEHICLE_WINDOW", "h,i32->", e.h, w) end
        if e.damage == 0 then
            try("VEHICLE::START_VEHICLE_ALARM", "h->", e.h)
        else
            try("VEHICLE::SET_VEHICLE_ENGINE_ON", "h,b,b,b->", e.h, false, true, true)
            try("VEHICLE::_SET_VEHICLE_LIGHTS_FORCED_OFF", "h,b->", e.h, true)
        end
        if e.late and e.damage > 0 then topple(e) end
    end
    local held = false
    if e.push > 0 then
        try("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", e.h, false)
        try("PHYSICS::ACTIVATE_PHYSICS", "h->", e.h)    -- parked ones sleep and would not fly
        held = try("ENTITY::IS_ENTITY_ATTACHED", "h->b", e.h) == true    -- on a trailer, a carrier or a rack
        if held then try("ENTITY::DETACH_ENTITY", "h,b,b->", e.h, true, true) end
        if e.tries == 1 or e.held then    -- one that was held takes a push only now that it is loose
            local x, y = try("ENTITY::GET_ENTITY_VELOCITY", "h,i32->v3", e.h, 0)
            if e.air or not y then x, y = 0, 0 end
            if e.down then try("VEHICLE::SET_VEHICLE_ENGINE_HEALTH", "h,f32->", e.h, -200) end
            try("ENTITY::SET_ENTITY_VELOCITY", "h,v3->", e.h, x + e.ox * e.push, y + e.oy * e.push, 0.45 * e.push)
            try("ENTITY::SET_ENTITY_ANGULAR_VELOCITY", "h,v3->", e.h, e.push * 0.12 * math.random(-1, 1), e.push * 0.15, e.push * 0.06)
        end
        e.held = held
    end
    return not held or e.tries > 5
end
local function hit()
    local people, cars = 6, 3    -- new ones a tick
    for i = #victims, 1, -1 do
        local e = victims[i]
        if now >= e.at and (e.on or (e.car and cars or people) > 0) then
            if not e.on then
                e.on, e.at = true, now
                if e.car then cars = cars - 1 else people = people - 1 end
            end
            if (e.car and wreck or hurt)(e, now - e.at) then
                victims[i] = victims[#victims]
                victims[#victims] = nil
            end
        end
    end
end

-- Is there a building or the ground between a place and a person? ENTITY::HAS_ENTITY_CLEAR_LOS_TO_COORD would be the short way,
-- but it can crash the game.
local function wall(h, px, py, pz, x, y, z)    -- and how high up it is
    local test = try("SHAPETEST::START_EXPENSIVE_SYNCHRONOUS_SHAPE_TEST_LOS_PROBE", "v3,v3,i32,h,i32->i32", x, y, z, px, py, pz + 0.3, 1, h, 0)
    if not test then return false end
    local hits, at, rest = buffer.create(16), buffer.create(16), buffer.create(16)
    try("SHAPETEST::GET_SHAPE_TEST_RESULT_INCLUDING_MATERIAL", "i32,buf,buf,buf,buf,buf->i32", test, hits, at, rest, buffer.create(16), buffer.create(16)) -- vise-validate: ignore
    return buffer.readu32(hits, 0) ~= 0, buffer.readf32(at, 8)
end

-- The nuke: what it looks like ----------------------------------------------------------------------
-- About a twelfth of the Tsar Bomba: a cloud 5 kilometres high and 6 wide. Everything below is in real metres and seconds.
-- An effect of the game gets 50 times its size at most, about a kilometre, and the haze hides what is more than 4 kilometres away.
-- So the cloud is drawn nearer to the camera and smaller by the same factor: it looks the same size, and both limits are gone.
local EFFECTS = 0x4F45B437
local SMOKE, FLAME, EMBERS = 0xA30B65E9, 0x18A57A72, 0x02873FC5    -- these run on until they are stopped
local BURST = 0x17535C68          -- a ball of fire like BALL (see below), over in a second
local FLARE = 0x49F42BA9          -- and this one, a signal flare: the glare of its light
local DUST, CLODS = 0x17B0D783, 0x998A74D3                        -- and these are over by themselves
local BALL, PUFF = 0xAFDA2991, 0xF4699D1B    -- how the game draws an explosion far away in the air: a ball of fire; and four round clouds at once, over a chimney (see slow)
local BIGGEST, DRAWN = 50, 2400
local TAU = 2 * math.pi
local KILL, HURT = 3000, 7000    -- metres: where the wave kills, and where it throws people off their feet; the fire kills as far as that
local STAYS = 600                -- seconds from the flash until the last smoke is gone
local CLOUD = 300                -- and until the cloud is gone

local function front(t) return 450 * t + 1440 * (1 - math.exp(-t / 1.2)) end    -- metres the shock wave has gone
local function blaze(t) return t > 0 and front(t) * (1 - math.exp(-(t / 4) ^ 2)) or 0 end      -- and the wave of fire. It is slower at first, or nobody would see it in the white, and has caught up after 5 kilometres
local function arrival(d, wave)                                                 -- and when it is d metres away
    local lo, hi = 0, 3 + d / 450
    for _ = 1, 16 do
        local t = (lo + hi) / 2
        if (wave or front)(t) < d then lo = t else hi = t end
    end
    return hi
end
local function force(d) return math.min(1, 800 / math.max(d, 1)) end            -- how hard it hits there, 1 up to 800 metres
local function rise(t) return 4600 * (1 - (1 - math.min(1, t / 55)) ^ 2.2) end  -- how high the cap is
local function wide(t) return t < 3 and mix(300, 1000, t / 3) or mix(1000, 1300, (t - 3) / 9) end    -- from the middle of the fireball to its edge

-- Bombs that lie close together make one nuke, and it grows with each of them. The light and the heat of three times the energy reach
-- 3 ^ 0.4 times as far, and so on up to ten bombs. All sizes, times and distances here are those of a single bomb. n.k says how many
-- times larger a nuke is, and n.d is the way from it to the player divided by n.k, so every rule about distances holds for all of them.
local function grown(many) return math.min(many, 10) ^ 0.4 end

-- The ball of fire of a normal explosion looks just like that of a hydrogen bomb, only it is over in a second. The game keeps a rule for
-- every effect, with its speed in it. The script turns that down for the moment in which it starts one of its own, so everybody else's
-- explosions stay as they are. It also takes the sparks away, makes the ball larger, and lets it run on, because only then it can be moved.
local slow = { rules = {}, NEAR = 0x284B8E1B }    -- slow.rules: the rules by effect, slow.ball: that of the ball, nil when they are not found, slow.NEAR: a fire like BURST that can also be seen close to walls and the ground
do
local LIBRARIES = 0x7BBC050        -- addresses of the libraries of effects that are loaded, 16 at most
local FOLLOW = 0xE7AF1A2C          -- the curve that says how much a particle follows when its effect is moved
local PARTS = { [BALL] = { 0.001, 4 }, [BURST] = { 0.001, 4 }, [slow.NEAR] = { 1, 0.001, 0.001 }, [PUFF] = { 4, 4, 4, 4, 0.001, 0.001, 0.001, 0.001, 0.001 }, [SMOKE] = {} }    -- how many times larger each part of an effect is drawn: no sparks, no plume
for _, l in ipairs(LEVELS) do for _, f in ipairs(l.fire or {}) do PARTS[f[1]] = {} end end
local again, pause = 0, 2          -- when to look for them once more, and how long to wait after that: it takes a moment, so ever longer
local function bytes(at, a, b, c, d)
    local v = buffer.create(4)
    for i, x in ipairs({ a, b, c, d }) do buffer.writeu8(v, i - 1, x) end
    put(at, buffer.readf32(v, 0))
end
local function rule(id, at)
    local r, want = read(at, 0xB0), PARTS[id]
    local once = r and buffer.readu32(r, 0x4C) < 256 and buffer.readu32(r, 0x50) == 0    -- the others run on by themselves
    if not r or math.abs(buffer.readf32(r, 0x80) - 1) > 0.1 or #want > 0 and buffer.readu16(r, 0x40) ~= #want or id == BALL and not once then return end
    local o = { at = at, slowest = buffer.readf32(r, 0x80), fastest = buffer.readf32(r, 0x84), next = once and buffer.readu8(r, 0x54), near = buffer.readf32(r, 0xA4), far = buffer.readf32(r, 0xA8) }
    local list = read(address(r, 0x38), 8 * math.max(1, #want))
    if not list then return end
    for i, larger in ipairs(want) do
        o[i] = address(list, 8 * i - 8)
        local e = read(o[i] + 0x68, 12)
        local clock, zoom = e and buffer.readf32(e, 0), e and buffer.readf32(e, 8)
        if clock ~= 1 and clock ~= 1000 or zoom ~= 1 and math.abs(zoom - larger) > 1e-3 then return end    -- not the game's numbers, and not those of this script either
        if #want < 4 and zoom ~= 1 then o.near, o.far = 575, 600 end    -- a script that was stopped has left its own
    end
    return o
end
local function there(o)    -- the game can throw a library out, and something else lies there then
    local lib = o and read(base + LIBRARIES + o.slot, 8)
    return lib and address(lib, 0) == o.lib
end
function slow.find(at_once)
    if there(slow.ball) then return end
    slow.ball, slow.rules, slow.on, slow.lit = nil, {}, nil, nil
    local libs = (at_once or now >= again) and read(base + LIBRARIES, 128)
    if not libs then return end
    again, pause = now + pause, pause * 2
    for slot = 0, 120, 8 do
        local lib = address(libs, slot)
        local head = lib > 0 and read(lib, 0x40)
        local list = head and read(address(head, 0x28), 0x40)
        local n = list and buffer.readu16(list, 0x28) or 0
        local ids = n > 0 and n <= 1024 and read(address(list, 0x20), 4 * n)
        for i = 0, ids and n - 1 or -1 do
            local id = buffer.readu32(ids, 4 * i)
            local o = PARTS[id] and rule(id, address(read(address(list, 0x30) + 8 * i, 8), 0))
            if o then slow.rules[id], o.slot, o.lib = o, slot, lib end
        end
    end
    local ball = slow.rules[BALL]
    if not ball or not slow.rules[PUFF] or not slow.rules[SMOKE] then return end
    -- a ball follows only when it is new: the curve goes from 1 to 0
    local many = read(address(read(ball[2] + 0x58, 8), 0) + 0x188, 10)
    for i = 0, many and math.min(buffer.readu16(many, 8), 32) - 1 or -1 do
        local curve = read(address(read(address(many, 0) + 8 * i, 8), 0), 0x34)
        if curve and buffer.readu32(curve, 0x30) == FOLLOW and buffer.readu16(curve, 0x18) == 2 then
            ball.follow, slow.ball = address(curve, 0x10) + 0x30, ball
        end
    end
end
function slow.wind(fx, speed, once)    -- nil: as the game has it
    local o, on = slow.rules[fx], speed and 255 or 0
    if not there(o) then return end
    put(o.at + 0x80, speed or o.slowest)
    put(o.at + 0x84, speed or o.fastest)
    if once or not o.next then return end
    bytes(o.at + 0x4D, 0, 0, 0, on)    -- how often it repeats: -1 for ever, 0 never
    bytes(o.at + 0x51, on, on, on, o.next)
end
function slow.light(on)    -- a ball that runs on lights again and again. Only the first time is wanted: those lit later are over in a moment
    if slow.lit == on or not there(slow.ball) then return end
    slow.lit = on
    for i = 0x68, 0x6C, 4 do put(slow.ball[2] + i, on and 1 or 1000) end
end
function slow.see(on)    -- these numbers count all the time, so they stay for as long as the cloud is there
    if slow.on == on or not there(slow.ball) then return end
    slow.on = on
    for id, o in pairs(slow.rules) do
        if PARTS[id][1] and there(o) then    -- how many metres away it is drawn
            put(o.at + 0xA4, on and 4000 or o.near)
            put(o.at + 0xA8, on and 5000 or o.far)
        end
        for i, larger in ipairs(there(o) and PARTS[id] or {}) do
            put(o[i] + 0x70, on and larger or 1)
            put(o[i] + 0x74, on and larger or 1)
        end
    end
    for i = 0, 12, 4 do put(slow.ball.follow + i, on and 1 or 0) end
end
end

local function number(v) return function() return v end end
local function grow(a, b, from, long) return function(t) return mix(a, b, (t - from) / long) end end

-- A ring of effects around the bomb, or around a place of its own (x, y, z): `count` of them from second `from` to `till`, out: how
-- far from the middle, up: how high, tilt: 0 blows upwards, 1.57 outwards, lean: how much to the side of that, spin: how fast the ring
-- turns, tint: its colour, rough: how uneven it is, in metres of height, slow: how fast its effects run, 1 is normal, fade: seconds in
-- which it comes to be seen, from second `seen` on or from the start; it fades out again in the last quarter. far: how far away it is, nil for the middle.
-- place: where each one is instead, nil when the ring is done. turn: how far the ring is turned at first. close: how many metres from the
-- camera it is drawn, at the size it is given; the others are drawn as far away as looks right.
-- The game has room for 128 effects at a time. So one nuke never has more than MOST of its own, and three fit in at full size.
-- o.share: how much of it there is when more than three go off together, o.wall: whether its wave is the first to reach the player.
local MOST = 35
local function build(n, how)
    local rings = n.rings
    local function ring(o)
        o.count = math.max(1, math.floor(o.count * how.share))
        o.turn = (o.turn or 0) + n.x % TAU    -- no two clouds show the same side
        rings[#rings + 1] = o
    end
    local function hot(t) local u = math.min(1, t / 45) return 1, 0.5 + 0.5 * u, 0.32 + 0.68 * u end    -- orange, later white
    local function dust() return 0.55, 0.46, 0.3 end
    local ground = number(20)
    local tox, toy = n.cx - n.x, n.cy - n.y
    local far = math.max(1, math.sqrt(tox * tox + toy * toy))
    tox, toy = tox / far, toy / far
    -- the flash. The game has one sun and it can stand over one bomb only (see shine), so every bomb has a glare of its own as well.
    -- Near a bomb it stays behind the houses.
    ring({ fx = FLARE, count = 1, from = 0, till = 4, tilt = 0, close = mix(700, 150, (far / n.k - 4000) / 3000), size = grow(BIGGEST, 1, 1.5, 2.5), place = function(_, t)
        return n.x, n.y, n.z + n.k * math.max(0, rise(t) - 250), math.atan2(-tox, -toy)
    end })
    -- the fire: slow balls. Those of the cap are slower still and are there from the start, but not to be seen until they boil: so the
    -- cap only ever cools, from white to dark red, and turns to smoke
    local function cap(t) return 1600 * (1 - (1 - math.min(1, t / 50)) ^ 2) end    -- how wide
    local function fire(count, from, till, speed, turn, size, out, up, seen)
        ring({ fx = BALL, slow = speed, count = count, turn = turn, from = from, till = till, tilt = 0, size = size, out = out, up = up, seen = seen, fade = seen and 4 or 0.01 })
    end
    -- the smoke stays where it came out, and would be drawn out into streaks if its source rose. So the cap smokes when it is nearly as high
    -- as it gets, and hidden by the fire at first
    local function smoke(o)
        o.fx, o.slow, o.till, o.tilt, o.fade = PUFF, o.slow or 0.12, o.till or CLOUD, 0, o.fade or 4
        ring(o)
    end
    if slow.ball then
        local spread = grow(1250, 1900, 40, 240)    -- the wind draws it out for minutes
        local function middle(t) return math.max(rise(t), 0.3 * wide(t)) end
        fire(1, 0.1, 13, 0.11, 0, function(t) return 0.11 * wide(t) end, number(0), middle)
        fire(5, 0.15, 13, 0.1, 0, function(t) return 0.08 * wide(t) end, function(t) return 0.5 * wide(t) end, middle)
        fire(1, 0.3, 40, 0.026, 0, grow(90, 140, 5, 20), number(0), function(t) return rise(t) + 300 end, 6)
        fire(7, 0.4, 40, 0.024, 0.6, grow(75, 115, 5, 20), cap, rise, 7)
        fire(1, 3, 36, 0.035, 0, number(45), number(0), function(t) return 0.5 * rise(t) end, 9)
        smoke({ count = 6, from = 28, fade = 12, rough = 150, size = number(120), out = spread, up = number(4500), tint = hot })
        smoke({ count = 3, turn = 1, from = 28, fade = 12, rough = 150, size = number(130), out = function(t) return 0.4 * spread(t) end, up = number(5000), tint = hot })
    else
        ring({ fx = FLAME, count = 4, from = 0.1, till = 40, tilt = 0.9, spin = 0.3, size = function(t) return mix(90, 150, t / 10) * mix(1, 0.4, (t - 24) / 14) end, out = grow(50, 600, 0, 22), up = function(t) return rise(t) - 250 end })
        ring({ fx = SMOKE, count = 6, from = 4, till = CLOUD, tilt = 1.4, lean = 1.25, size = grow(45, 85, 0, 20), out = cap, up = rise, tint = hot })
        ring({ fx = SMOKE, count = 3, from = 4, till = CLOUD, tilt = 0.4, lean = 0.9, size = grow(45, 75, 0, 20), out = function(t) return 0.5 * cap(t) end, up = function(t) return rise(t) + 100 end, tint = hot })
    end
    for i = 0, 6, 1 / how.share do    -- the stem, thin: it grows under the cap
        ring({ fx = SMOKE, count = 1, from = 1 + 1.5 * i, till = CLOUD, tilt = 0, fade = 2, size = number(i == 0 and 38 or 32 - i), out = number(0), up = function(t) return rise(t) * i / 7.5 end, tint = hot })
    end
    ring({ fx = SMOKE, count = 5, from = 0.5, till = 26, tilt = 1.5, rough = 60, fade = 1, size = number(22), out = grow(200, 2200, 0, 30), up = ground, tint = dust })
    if slow.ball then ring({ fx = PUFF, slow = 0.12, count = 4, from = 13, till = 240, tilt = 0, rough = 60, fade = 12, size = number(66), out = grow(700, 1500, 13, 60), up = number(150), tint = dust }) end
    -- rings of damp air around the stem and under the cap: they do not turn, they drift outwards and leave a thin, ragged disc behind
    ring({ fx = SMOKE, count = 6, from = 7, till = 19, tilt = 1.57, rough = 90, size = number(22), out = grow(350, 1700, 7, 16), up = number(1000) })
    ring({ fx = SMOKE, count = 5, turn = 0.4, from = 19, till = 34, tilt = 1.57, rough = 130, size = number(24), out = grow(400, 2200, 18, 22), up = number(2000) })
    -- a wall of dust that comes towards the camera, a second behind the fire, or it would hide it
    if how.wall and far > 400 * n.k and far < 5000 * n.k then
        local function comes(t) return n.k * blaze(t / n.k - 1) end
        ring({ fx = SMOKE, count = 11, from = 0.15, till = 60, tilt = 1.2, tint = dust, far = function(t) return math.max(150, far - comes(t)) end, size = function(t) return mix(42, 14, comes(t) / far) end, place = function(i, t)
            local gone = comes(t)
            if gone > far + 100 then return nil end
            local side = math.tan((i - 6) * 0.14 / how.share) * math.max(far - gone, 150)
            return n.x + tox * gone - toy * side, n.y + toy * gone + tox * side, mix(n.z, n.cz, gone / far), math.atan2(tox, toy)
        end })
    end
    -- what smokes for minutes afterwards
    for i = 1, math.floor(8 * how.share) do
        local a, r = i * 2.4, n.k * (90 + 150 * i)
        local x, y = n.x + r * math.sin(a), n.y + r * math.cos(a)
        ring({ fx = SMOKE, x = x, y = y, z = n.z, count = 1, from = 42 + i, till = STAYS - 20, tilt = 0.15, spin = 0, size = number(n.k * (10 + i % 4 * 3)), out = number(0), up = number(0), tint = function() return 0.16, 0.14, 0.13 end })
    end
end

local function stop_ring(o)
    for i = 1, o.count do
        if o[i] then try("GRAPHICS::STOP_PARTICLE_FX_LOOPED", "i32->", o[i]) end
        o[i] = nil
    end
end
local crowded = 0    -- until then the clouds need every place that gets free
local function draw_ring(n, o)
    local t = n.t
    if t < o.from then return false end
    if t >= o.till then stop_ring(o) return true end
    local mx, my, mz = o.x or n.x, o.y or n.y, o.z or n.z
    local here = o.x or o.far    -- it stands where it is, and not nearer to the camera
    local big = here and 1 or n.k    -- a larger one is drawn nearer, because the effects themselves cannot grow
    local k = math.min(here and 1 or 0.48, (o.close or DRAWN) / math.max(1, o.far and o.far(t) or math.sqrt((mx - n.cx) ^ 2 + (my - n.cy) ^ 2))) / big
    local size = math.min(BIGGEST, (o.close and 1 or k * big) * o.size(t))
    local new = math.abs(size - (o.was or 0)) > 0.01 * size    -- the game is told only what has changed
    if new then o.was = size end
    for i = 1, o.count do
        local x, y, z, a
        if o.place then
            x, y, z, a = o.place(i, t)
            if not x then stop_ring(o) return true end
        else
            a = i * TAU / o.count + (o.turn or 0) + (o.spin or 0) * t
            local out, up = o.out(t), o.up(t)
            if o.rough then a, out, up = a + math.sin(i * 5.1) * 1.6 / o.count, out * (1 + 0.25 * math.sin(i * 2.7)), up + o.rough * math.sin(i * 3.9) end
            x, y, z = mx + big * out * math.sin(a), my + big * out * math.cos(a), mz + big * up
        end
        x, y, z = n.cx + k * (x - n.cx), n.cy + k * (y - n.cy), n.cz + k * (z - n.cz)
        if o[i] then
            try("GRAPHICS::SET_PARTICLE_FX_LOOPED_OFFSETS", "i32,v3,v3->", o[i], x, y, z, o.tilt, 0, math.pi - a - (o.lean or 0))
            if new then try("GRAPHICS::SET_PARTICLE_FX_LOOPED_SCALE", "i32,f32->", o[i], size) end
        elseif t >= (o.again or 0) then
            try("GRAPHICS::USE_PARTICLE_FX_ASSET", "u32->", EFFECTS)
            if o.slow then slow.wind(o.fx, o.slow) end
            local fx = try("GRAPHICS::_START_PTFX_LOOPED_AT_COORD", "u32,v3,v3,f32,b,b,b,b,i32->i32", o.fx, x, y, z, o.tilt, 0, math.pi - a - (o.lean or 0), size, false, false, false, false, 0)
            if o.slow then slow.wind(o.fx) end
            if fx and fx ~= 0 then
                o[i] = fx
            else    -- the game has no room for more just now: burning cars and people take some, too
                o.again = t + 1
                if not o.near then crowded = now + 3 end
            end
        end
        if o[i] and o.fade and (t < (o.seen or o.from) + o.fade + 1 or t > 0.75 * o.till) then
            try("GRAPHICS::SET_PARTICLE_FX_LOOPED_ALPHA", "i32,f32->", o[i], mix(0, 1, (t - (o.seen or o.from)) / o.fade) * mix(1, 0, (t / o.till - 0.75) / 0.22))
        end
        if o[i] and o.tint and (t < 48 or not o.white) then try("GRAPHICS::SET_PARTICLE_FX_LOOPED_COLOUR", "i32,f32,f32,f32->", o[i], o.tint(t)) end
    end
    o.white = t >= 48    -- the colours change no more
    return false
end

-- The light of the fireball is the sun itself. One of the game's light settings puts the sun where its numbers say, and its strength blends between
-- that place and the real one. So sky, sea, shadows and clouds do by themselves what they do at sunset, by night too.
local SUN, SUN_IDS = 0x9B708706, { 20, 21, 22, 18 }    -- its name, and what its four entries are: x, y, z and "use them"
local sun, sun_was, sun_on = nil, nil, false           -- where the entries are, what stood there, and whether it is at work
local sun_index, search_at = -1, 0                     -- its place in the game's list, and when to look for it again
local sun_list = nil                                   -- which list of the game that was found in
local SUNLIGHT, home, high = 0x8617CE0, 0, 0           -- where the game keeps the direction to the sun; the compass angle of the real one and its height in degrees
local dials = {}                                       -- the numbers of the picture that are turned away from the game's own
local FOG, FOG_HIGH, LAMPS = 0x55CD3591, 0x14E798E0, 0x803D8CF3    -- how thick the fog is, up to how many metres, and how bright all lamps are
local SKY, SKYLIGHT = 0xA9C33D4F, 97460    -- how much the low sun makes the sky glow, and the game's own number
local BROWN = { [0xDEF8378D] = { 0.058, 0.35 }, [0x41A27814] = { 0.7, 0.1 }, [0x5742D42B] = { 0.6, 0.1 } }    -- the colour of the air: the game's own and that of dust

local blind = 0    -- how white the screen is, 0 to 1
local FIREBALL = { "sky_sun_disc_size", "light_dir_sun_mult", "light_dir_col_g", "light_dir_col_b" }

local function dial(name, v)    -- v nil: back to the game's own
    local id = type(name) == "number" and name or vise.joaat(name)
    if v then try("VISE::_SET_TIMECYCLE_VAR_OVERRIDE", "u32,f32->b", id, v) elseif dials[id] then try("VISE::_CLEAR_TIMECYCLE_VAR_OVERRIDE", "u32->b", id) end
    dials[id] = v and true
end
local function mood_now() return try("GRAPHICS::GET_TIMECYCLE_MODIFIER_INDEX", "->i32") or 0 end    -- the light setting at work, -1 for none
-- Takes 20 to 60 ms, so it is done when the nuke is chosen, not when it goes off, and not again and again when a mod has changed the setting.
local function find_sun()
    local list = read(base + MOODS, 10)
    if sun and list and buffer.tostring(list) == sun_list then return end
    sun = nil
    if now < search_at or mood_now() >= 0 then return end    -- the game is using one itself just now
    search_at = now + 20
    try("GRAPHICS::_SET_TIMECYCLE_MODIFIER_BY_HASH", "u32->", SUN)
    local i = try("GRAPHICS::GET_TIMECYCLE_MODIFIER_INDEX", "->i32")
    try("GRAPHICS::CLEAR_TIMECYCLE_MODIFIER", "->")
    if not i or i < 0 or not list or i >= buffer.readu16(list, 8) then return end
    local at = read(address(list, 0) + i * 8, 8)
    local mood = at and read(address(at, 0), 0x3C)
    if not mood or buffer.readu32(mood, 0x38) ~= SUN or buffer.readu16(mood, 4) ~= 4 then return end
    local entries = read(address(mood, 8), 48)
    if not entries then return end
    local was = {}
    for k, id in ipairs(SUN_IDS) do
        if buffer.readu32(entries, k * 12 - 12) ~= id then return end
        was[k] = buffer.readf32(entries, k * 12 - 8)
    end
    sun, sun_was, sun_list, sun_index = address(mood, 8), was, buffer.tostring(list), i
end
local function aim_sun(x, y, z)
    local list = read(base + MOODS, 10)
    if not list or buffer.tostring(list) ~= sun_list then sun = nil return end    -- the game has made a new list: the old place is not ours any more
    put(sun + 4, x)
    put(sun + 16, y)
    put(sun + 28, z)
end
local function sun_free()    -- the sun is the game's again
    if not sun_on then return end
    sun_on = false
    if mood_now() == sun_index then try("GRAPHICS::CLEAR_TIMECYCLE_MODIFIER", "->") end    -- or else the game has put one of its own there
    aim_sun(sun_was[1], sun_was[2], sun_was[3])
end
local function sun_back()    -- everything as the game wants it
    for id in pairs(dials) do try("VISE::_CLEAR_TIMECYCLE_VAR_OVERRIDE", "u32->b", id) end
    dials, blind = {}, 0
    sun_free()
end
local function smooth(u) u = math.max(0, math.min(1, u)) return u * u * (3 - 2 * u) end
-- Seconds: until 13 it burns, then it sinks. When it is dark it goes round below the horizon and the real sun rises.
local GLOW, DUSK, DAWN, DAY = 13, 26, 34, 74
-- Whoever is in the blast radius sees nothing but white at first, wherever they look. VISE draws only in this callback, and takes it only
-- while the script loads.
if vise.ui and vise.ui.available() then
    vise.ui.on_hud(function() if blind > 0 then vise.ui.draw_rect(0, 0, 9999, 9999, 255, 255, 255, math.floor(255 * blind), 0) end end)
end
local function shine(all, x, y, film)
    local n = all[#all]
    local t, gloom, fog, brown, blow, burning = n.t, 0, 0, 0, 0, 0
    for _, m in ipairs(all) do    -- near a bomb the dust and the cloud keep the day dark and brown for minutes
        local dusty, left, s = math.max(0, math.min(1, (5000 - m.d) / 3500)), math.min(1, (STAYS - m.t) / 120), m.struck and m.t - m.struck or 0
        local b = m.swept and m.t - m.swept or 0    -- since the fire has passed
        local deep = math.min(1, dusty * 1.6) * left
        gloom = math.max(gloom, deep * smooth((m.t - DUSK) / 8))
        if m.t < t + GLOW then burning = burning + 1 end    -- as many as go off together
        if m.struck and s < 4 then blow = math.max(blow, 0.4 * force(m.d) ^ 0.5 * math.exp(-s / 0.6)) end
        brown = math.max(brown, deep * math.min(1, b / 2))
        -- the dust that comes behind the fire: nothing is to be seen for a while, then a haze stays over the ruins
        fog = math.max(fog, dusty * (0.08 * math.min(1, b / 0.4) * math.exp(-b / 5) + 0.007 * math.min(1, b / 9) * left))
    end
    if film then fog = math.min(fog, 0.01) end    -- it stands still there, and would hide the bomb that comes down
    local red = t < DAWN and (t - 0.8) / 3 or 1 - (t - DAWN) / 16    -- the sky turns red-brown after the first white second
    dial("postfx_correct_col_g", math.min(mix(1, 0.6, red), mix(1, 0.82, gloom)))
    dial("postfx_correct_col_b", math.min(mix(1, 0.22, red), mix(1, 0.26, gloom)))
    dial(LAMPS, 0)    -- the flash has burnt out the power lines
    dial(FOG, fog)
    dial(FOG_HIGH, 300)
    for id, v in pairs(BROWN) do dial(id, brown > 0 and mix(v[1], v[2], brown) or nil) end
    -- a fireball so bright leaves the sky dark, but for a halo; when it has burnt down the last light is red
    dial(SKY, t < 36 and SKYLIGHT * (t < 20 and mix(1, 0.03, math.max(0, (t - 0.8) / 2) ^ 0.5) or t < 30 and mix(0.03, 3, (t - 20) / 10) or mix(3, 1, (t - 30) / 6)) or nil)
    dial("chrom_aberration_coeff", blow > 0 and blow or nil)
    dial("postfx_intensity_bloom", t < 8 and mix(0.15, 0.7, math.exp(-t / 2)) or nil)
    local a, white, pitch, yaw = math.atan2(n.x - x, n.y - y), 0, nil, nil
    blind = 0
    for _, m in ipairs(all) do    -- every flash is as white as the first
        local s = m.t / m.k    -- the larger, the longer
        local flash = 6 * math.exp(-s / 0.4)
        if m.d < HURT then
            blind = math.max(blind, 1 - smooth((s - 0.7) / 0.8))
        elseif s < 3 then    -- from outside it blinds only who looks towards the bomb
            if not yaw then pitch, _, yaw = try("CAMERA::GET_FINAL_RENDERED_CAM_ROT", "i32->v3", 2) end
            flash = yaw and flash * smooth((math.cos(pitch) * math.cos(math.atan2(m.x - x, m.y - y) + yaw) - 0.5) / 0.4) or 0
        end
        white = math.max(white, flash)
    end
    dial("postfx_exposure", t < DAY and white - 1.5 * math.sin(math.pi * math.max(0, math.min(1, (t - DAWN) / 24))) or nil)    -- white, and no glare at sunrise
    local held = math.max(1 - smooth((t - DAWN) / (DAY - DAWN)), gloom)    -- how far the sun is ours; the rest is where the game has it
    if not sun or held <= 0 or mood_now() ~= (sun_on and sun_index or -1) then    -- a mission can have a light setting of its own: then the sun is not ours
        for _, name in ipairs(FIREBALL) do dial(name) end
        return sun_free()
    end
    local d = math.max(1, math.sqrt((n.x - x) ^ 2 + (n.y - y) ^ 2))
    local up = mix(1, -6, (t - GLOW) / 15)    -- low, or the sky would be blue
    a = a + ((home - a + math.pi) % TAU - math.pi) * smooth((t - DUSK) / (DAWN - DUSK))
    if t > DAWN then up = mix(-7, math.min(-2, high), (t - DAWN) / 10) end
    up = math.rad(up)
    aim_sun(math.sin(a) * math.cos(up), math.cos(a) * math.cos(up), math.sin(up))
    if not sun_on then
        sun_on = true
        try("GRAPHICS::_SET_TIMECYCLE_MODIFIER_BY_HASH", "u32->", SUN)
    end
    try("GRAPHICS::SET_TIMECYCLE_MODIFIER_STRENGTH", "f32->", held)
    local own = 1 - (t - DUSK) / 8    -- 1: the light of the fireball, 0: that of the sun
    if own <= 0 then for _, name in ipairs(FIREBALL) do dial(name) end return end
    local r = n.k * (slow.ball and wide(t) * mix(1, 0, (t - 1) / 3) or t < GLOW and wide(t) or mix(1300, 0, (t - GLOW) / 9))
    if burning > 1 then r = r * mix(1, 0.45, (t - 1) / 2) end    -- then it hides behind its fireball, so that all of them look alike
    dial("sky_sun_disc_size", mix(1.5, math.min(60, math.deg(math.atan(r / d)) / 0.69), own))
    dial("light_dir_sun_mult", mix(1, 30 * math.exp(-t / n.k / 0.7) + mix(0.15, 2.3, math.exp(-(t / 14) ^ 2)), own))
    dial("light_dir_col_g", mix(1, mix(1, 0.45, t / 18), own))
    dial("light_dir_col_b", mix(1, mix(1, 0.25, t / 14), own))
end

-- The nuke: what it does ----------------------------------------------------------------------------
-- nukes: the sun stands over the last one.
local APART = 400                 -- bombs nearer to each other than this many metres make one nuke
local EMPTY = { "PED::SET_PED_DENSITY_MULTIPLIER_THIS_FRAME", "PED::SET_SCENARIO_PED_DENSITY_MULTIPLIER_THIS_FRAME", "VEHICLE::SET_VEHICLE_DENSITY_MULTIPLIER_THIS_FRAME", "VEHICLE::SET_RANDOM_VEHICLE_DENSITY_MULTIPLIER_THIS_FRAME" }
local bombs, spent = {}, {}       -- where the bombs lie that have been planted, and where those that have been counted in a nuke already
local names, owners = {}, {}      -- of every bomb there has been, so that none goes off twice; and who planted those that lie there now
local nukes, spots = {}, {}       -- spots: places round the player where the wave has still to break things
local found = nil                 -- the set that takes what is near such a place
local left, left_at = 0, -9       -- handles the game has left for scripts, and when that was read
local due = {}                    -- nukes that go off in a moment
local raid                        -- the plane that brings them, see below
local quiet = 1                   -- until then new blasts are those the nuke makes itself, or older than this script

-- Are n handles left? There are 1850, and the game crashes when a script wants one more. It takes them back within seconds.
local function room(n)
    if now > left_at + (left < n and 0.3 or 2) then
        local at = read(base + HANDLES, 8)
        local pool = at and read(address(at, 0), 0x14)
        left, left_at = pool and buffer.readu32(pool, 0x0C) - buffer.readu32(pool, 0x10) or 0, now
    end
    return left >= n
end

-- People and cars. Only what is near the player is in the game at all, so the list is made when the wave comes near.
-- The game crashes when a few hundred cars get real physics at once. So only the nearest to the player fly and burst.
local NEAR, CARS = 130, 45        -- metres from the player, and how many cars at most
function slow.ignite(n, car, d)    -- it explodes when the fire is there
    victims[#victims + 1] = { h = car, car = true, fire = true, by = n.by, at = n.began + n.k * arrival(d, blaze) }
end
local function gather(n, late)
    for i, all in ipairs({ World.get_all_vehicles, World.get_all_peds }) do
        local list = all(math.max(0, math.min(1024, left - 200)))    -- each one can take a handle, and a busy place has 700 of them
        left, left_at = left - #list, -9    -- how many it really was is read before the next one
        for _, h in ipairs(list) do
            if not n.known[h] and not raid.own[h] then n.queue[#n.queue + 1] = { h = h, car = i == 1, late = late } end
        end
    end
end
local function judge(n, me, mine, px, py)    -- what happens to them; mine: the player's car
    if mine and n.struck then n.known[mine] = true end    -- what the player has driven since then is no wreck when they get out
    for _ = 1, math.min(60, #n.queue) do
        local e = table.remove(n.queue)
        local x, y, z = try("ENTITY::GET_ENTITY_COORDS", "h,b->v3", e.h, true)
        -- the game keeps invisible people in reserve: who shows up in the ruins later is looked at again
        if z and e.h ~= me and e.h ~= mine and (e.car or try("ENTITY::IS_ENTITY_VISIBLE", "h->b", e.h) == true) then
            local ox, oy = x - n.x, y - n.y
            local d = math.max(1, math.sqrt(ox * ox + oy * oy))
            e.ox, e.oy = ox / d, oy / d
            d = d / n.k
            e.by, e.at = n.by, n.began + n.k * arrival(d)
            e.push = d < HURT and not e.late and n.k * (e.car and 60 or 45) * force(d) or 0
            e.damage = d < KILL and 1000 or 0
            if e.car then
                e.away, e.far = (x - px) ^ 2 + (y - py) ^ 2, d
                n.park[#n.park + 1] = e
            else
                n.known[e.h] = true
                local along = e.late and mine and try("PED::IS_PED_IN_VEHICLE", "h,h,b->b", e.h, mine, false) == true    -- came with the player
                if d < HURT and not along and not is_dead(e.h) then
                    victims[#victims + 1] = e
                    local inside = try("PED::IS_PED_IN_ANY_VEHICLE", "h,b,b,b->b", e.h, false, false, false) == true
                    if inside then e.push = 0 end
                    local burns = n.began + n.k * arrival(d, blaze)    -- where the shock wave does not kill, the fire does
                    if d >= KILL and now < burns then victims[#victims + 1] = { h = e.h, ox = e.ox, oy = e.oy, by = n.by, at = burns, push = 0, damage = 1000 } end
                end
            end
        end
    end
    if #n.queue > 0 then return end
    table.sort(n.park, function(a, b) return a.away < b.away end)
    local free = CARS - n.cars
    for i = #n.park, 1, -1 do    -- the nearest goes last into the list of victims, because the end of that list is hit first
        local e = n.park[i]
        if e.away < NEAR ^ 2 and i <= (e.late and CARS or free) then
            for _, m in ipairs(e.late and nukes or { n }) do m.known[e.h] = true end    -- one that lies in the ruins is not turned over again
            n.cars = n.cars + 1
            victims[#victims + 1] = e
            if not e.late and e.damage > 0 and i % (6 * (#nukes + #due)) == 1 then slow.ignite(n, e.h, e.far) end
        end
    end
    n.park = {}
end

-- Lamps, fences, bins and signs round the player. One blast of the game breaks 32 things at most, and there are hundreds.
-- So the ground is searched one small circle after the other, what the camera sees first. Never ask VISE for all objects: they would
-- take all the handles.
local CIRCLE, ROUND, SPARE = 9, 120, 450
local function spread(n, x, y, z)
    local cx, cy = camera()
    if not cy then return end
    spots, n.mx, n.my = {}, x, y
    local lx, ly = x - cx, y - cy    -- where the camera looks: it stands behind the player
    local l = math.max(0.1, math.sqrt(lx * lx + ly * ly))
    local steps = math.floor(ROUND / CIRCLE)
    for i = -steps, steps do
        for k = -steps, steps do
            local dx, dy = i * CIRCLE, k * CIRCLE
            local r = math.sqrt(dx * dx + dy * dy)
            if r <= ROUND then spots[#spots + 1] = { x = x + dx, y = y + dy, z = z, n = n, last = r - 0.6 * (dx * lx + dy * ly) / l } end
        end
    end
    table.sort(spots, function(a, b) return a.last > b.last end)
end
local function smash(o, n)    -- by the wave, or, long after it, only knocked over
    if try("ENTITY::IS_ENTITY_ATTACHED", "h->b", o) ~= false or try("ENTITY::IS_ENTITY_VISIBLE", "h->b", o) ~= true then return end
    local x, y, z = try("ENTITY::GET_ENTITY_COORDS", "h,b->v3", o, true)
    if not z then return end
    local ox, oy = x - n.x, y - n.y
    local d = math.max(1, math.sqrt(ox * ox + oy * oy))
    local v = (n.t > n.struck + 8 and 3 or math.max(9, 45 * n.k * force(d / n.k))) * (0.6 + 0.7 * math.random())
    try("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", o, false)
    try("PHYSICS::ACTIVATE_PHYSICS", "h->", o)
    try("ENTITY::SET_ENTITY_HEALTH", "h,i32,h->", o, 0, n.by)
    try("ENTITY::SET_ENTITY_VELOCITY", "h,v3->", o, ox / d * v, oy / d * v, v * (0.2 + 0.4 * math.random()))
    try("ENTITY::SET_ENTITY_ANGULAR_VELOCITY", "h,v3->", o, 9 * math.random() - 4, 9 * math.random() - 4, 4 * math.random() - 2)
end
local function sweep()
    if #spots == 0 then return end
    found = found or try("ITEMSETS::CREATE_ITEMSET", "b->u64", true)
    for _ = 1, 12 do
        local s = spots[#spots]
        if not s or not room(SPARE) then return end
        spots[#spots] = nil
        try("ITEMSETS::_CLEAR_ITEMSET", "u64->", found)
        try("ENTITY::_GET_ENTITIES_NEAR_POINT", "v3,f32,u64,i32->i32", s.x, s.y, s.z, CIRCLE * 0.75, found, 3)
        local many = try("ITEMSETS::GET_ITEMSET_SIZE", "u64->i32", found) or 0    -- 16 at most
        left = left - many
        for i = 0, many - 1 do
            local item = try("ITEMSETS::GET_INDEXED_ITEM_IN_ITEMSET", "i32,u64->u64", i, found)
            local o = item and try("MISC::_GET_ENTITY_FROM_ITEM", "u64->h", item)
            if o and o ~= NOBODY then smash(o, s.n) end
        end
    end
end

-- The wave reaches the player.
local function puff(effect, x, y, z, size, tilt, a)
    try("GRAPHICS::USE_PARTICLE_FX_ASSET", "u32->", EFFECTS)
    try("GRAPHICS::_TRIGGER_PARTICLE_FX_NON_LOOPED_AT_COORD", "u32,v3,v3,f32,b,b,b,b,i32->", effect, x, y, z, tilt, 0, math.pi - a, size, false, false, false, false, 0) -- vise-validate: ignore
end
local function gust(n, x, y, z, along, side, effect, size)    -- dust `along` metres behind the player and `side` metres beside them
    puff(effect, x + along * n.ox - side * n.oy, y + along * n.oy + side * n.ox, z - 1, size, 0.7, math.atan2(n.ox, n.oy))
end
local function shake(kind, how_much) try("CAMERA::SHAKE_GAMEPLAY_CAM", "u32,f32->", vise.joaat(kind), how_much) end
local function strike(n, me, x, y, z, mine)
    local f = force(n.d)
    local d = n.d * n.k
    local ox, oy = (x - n.x) / d, (y - n.y) / d
    n.struck = n.t
    sound(n.d < 2500 and "nuke" or "nuke_far", n.x, n.y, n.z, { near = 1500 * n.k, far = 20000, volume = 1.6 })
    shake("LARGE_EXPLOSION_SHAKE", 0.4 + 2.6 * f)
    try("GRAPHICS::DISABLE_LODLIGHTS", "b->", true)
    try("PAD::SET_CONTROL_SHAKE", "i32,i32,i32->", 0, 2000, math.floor(80 + 175 * f))
    local high = try("ENTITY::GET_ENTITY_HEIGHT_ABOVE_GROUND", "h->f32", me) or 0
    local ground = z - high
    n.high = high
    local safe = not mine and (try("INTERIOR::GET_INTERIOR_FROM_ENTITY", "h->i32", me) or 0) ~= 0 or wall(me, x, y, z, x - 40 * ox, y - 40 * oy, z + 8)
    if mine then
        local air = high > 8    -- in a helicopter or a plane
        victims[#victims + 1] = { h = mine, car = true, air = air, down = air and n.d < KILL, ox = ox, oy = oy, at = now, push = n.d < HURT and 60 * n.k * (air and f ^ 0.5 or f) or 0, damage = n.d < 1500 and 1 or 0, by = n.by }
        if n.d < 1500 then slow.ignite(n, mine, n.d) end
    elseif n.d < HURT and not safe then
        victims[#victims + 1] = { h = me, ox = ox, oy = oy, at = now, push = 45 * n.k * f, damage = 0, by = n.by }
    end
    -- each of its bombs hurts the player as much as it would alone
    if n.d < 5000 then try("PED::APPLY_DAMAGE_TO_PED", "h,i32,i32,h,b,i32->", me, math.floor(600 * n.many * force(d) ^ 1.6 * (safe and 0.35 or 1)), -1, n.by == NOBODY and me or n.by, true, -1) end
    if n.d < 4500 then
        if high < ROUND then spread(n, x, y, ground) end
        n.ox, n.oy = ox, oy
    end
end

-- The wave of fire. It starts at the bomb and runs outwards as far as anybody dies of it, and nothing burns behind it: it is made of balls of
-- fire that are over in a second, and they are started where it is at that moment (see blaze). Behind it come the dust and the ruins:
-- some places near the player smoke for minutes, each on a grid of its own. Where the player goes later things are knocked down too.
local CELL, SIGHT = 26, 100    -- metres between two such places, and how far round the player
local ROOM = 112               -- the game has room for 128 effects that run on, and needs some itself
local AROUND = {}              -- the squares of the grid round the player
for i = -4, 4 do for k = -4, 4 do AROUND[#AROUND + 1] = { i, k, i * i + k * k } end end
table.sort(AROUND, function(a, b) return a[3] < b[3] end)
function slow.chance(i, k) return math.sin(i * 4096 + k) * 1e4 % 1 end    -- it only looks like chance: always the same for the same square
local function douse(n)
    for k = #n.rings, 1, -1 do
        if n.rings[k].near then stop_ring(n.rings[k]) table.remove(n.rings, k) end
    end
    n.smokes, n.embers = {}, nil
end
local function left_over()    -- room for more effects
    local free = ROOM
    for _, n in ipairs(nukes) do
        free = free - MOST * n.share
        for _, o in ipairs(n.rings) do if o.near then free = free - o.count end end
    end
    return now < crowded and 0 or free
end
local function burn(n, o)
    o.near, o.count, o.size, o.out, o.up = true, o.count or 1, number(o.size), number(o.out or 0), number(o.up or 0)
    n.rings[#n.rings + 1] = o
    return o
end
local function floor(x, y, z)    -- the ground, or a roof up to 40 metres above z; far away the height of the land; the sea is 0
    local out = buffer.create(16)
    local on = try("MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD", "v3,buf,buf->b", x, y, z + 40, out, buffer.create(16)) == true
    return math.max(0, on and buffer.readf32(out, 0) or try("PATH::GET_APPROX_FLOOR_FOR_POINT", "f32,f32->f32", x, y) or z)
end
function slow.flames(n, x, y, z, dt)
    local CLOSE, NEXT, REACH = 200, 12, 45    -- metres: so near the camera it is the other effect; round the player it stands on a grid of its own, as far as REACH
    local gone, was, far = n.k * blaze(n.t / n.k), n.fire or 0, n.d * n.k    -- metres it has gone, and a moment ago
    n.fire = gone
    if not n.swept and n.struck and gone > far + 270 then    -- it has passed the player
        n.swept = n.t
        for i = 1, n.ox and n.high < 40 and 9 or 0 do gust(n, x, y, z, (i - 1) % 3 * 45 - 45, ((i - 1) // 3 - 1) * 42, i % 2 == 0 and CLODS or DUST, 5) end
    end
    if n.swept and n.d < HURT and n.t < n.swept + 5 and n.t >= (n.out or 0) then    -- what the blow has set on fire goes out, too
        n.out = n.t + 1
        try("FIRE::STOP_FIRE_IN_RANGE", "v3,f32->", x, y, z, 500)
    end
    if gone <= was or was > n.k * HURT then return end
    if n.ox and not n.room and gone > far - CLOSE then    -- the game shows about 500 effects at a time, and what the blow has broken takes them all
        n.room = true
        for _, m in ipairs(nukes) do douse(m) end
        try("GRAPHICS::REMOVE_PARTICLE_FX_IN_RANGE", "v3,f32->", x, y, z, 130)
    end
    local known = slow.rules[BURST]    -- then it is drawn 4 times larger, and can be seen from further away
    slow.wind(BURST, 1.3, true)
    for _, c in ipairs(gone > far - REACH - 20 and was < far + REACH + 20 and AROUND or {}) do    -- round the player
        local i, k = math.floor(x / NEXT) + c[1], math.floor(y / NEXT) + c[2]
        local a = slow.chance(i, k)
        local b = a * 7 % 1
        local fx, fy = (i + b) * NEXT, (k + a * 31 % 1) * NEXT
        local d = math.sqrt((fx - n.x) ^ 2 + (fy - n.y) ^ 2)
        if d > was and d <= gone and c[3] * NEXT ^ 2 < REACH ^ 2 then puff(slow.NEAR, fx, fy, floor(fx, fy, z) + 0.2, 3.5 + 3 * b, 0, 0) end
    end
    -- the rest of the ring, as much of it as the camera would see. What is far away is drawn nearer and smaller, like the cloud
    local tx, ty = n.x - n.cx, n.y - n.cy
    local D, to = math.sqrt(tx * tx + ty * ty), math.atan2(tx, ty)
    local above = 1 + math.max(0, math.min(1, (n.cz - n.z - 30) / 270))    -- 1: one looks at it from the side, 2: from high up, where it needs more and larger ones to look closed
    n.more = (n.more or 0) + 40 * dt * n.share * above * mix(3, 1, (math.abs(far - gone) - 100) / 300)
    while n.more >= 1 do
        n.more, n.dice = n.more - 1, ((n.dice or 0) + 0.618034) % 1    -- never twice at the same place, and no gaps
        local w, s = 2 * n.dice - 1, nil    -- w: to the side of the bomb, s: how far away
        if gone < D then
            w = w * math.asin(gone / D) * 0.98
            s = D * math.cos(w) - math.sqrt(math.max(0, gone * gone - (D * math.sin(w)) ^ 2))
        else    -- it has passed the camera and runs away from it
            w = math.pi + 1.9 * w
            s = D * math.cos(w) + math.sqrt(math.max(0, gone * gone - (D * math.sin(w)) ^ 2))
        end
        if s > REACH then
            local fx, fy = n.cx + s * math.sin(to + w), n.cy + s * math.cos(to + w)
            local fz = floor(fx, fy, s < 250 and z or -1000)
            local wide = above * math.max(math.min(0.3 * s, 140), 0.09 * s) * (0.7 + 0.6 * (n.dice * 7 % 1)) * math.min(1, (1.05 - gone / n.k / HURT) / 0.2)    -- in the end it burns out
            local dx, dy, dz = fx - n.cx, fy - n.cy, fz + 0.3 * wide - n.cz
            local away_ = math.sqrt(dx * dx + dy * dy + dz * dz)
            if away_ < CLOSE then
                puff(slow.NEAR, fx, fy, fz + 0.2, wide / 2.2, 0, 0)
            else
                local k = math.min(1, (known and DRAWN or 500) / away_)
                puff(BURST, n.cx + k * dx, n.cy + k * dy, n.cz + k * dz, k * wide / (known and 26 or 6.5), 0, 0)
            end
        end
    end
    slow.wind(BURST, nil, true)
end
local function ruins(x, y, z)
    local n
    for _, m in ipairs(nukes) do    -- the nearest of those whose fire has passed
        if m.swept and (not n or m.d < n.d) then n = m end
    end
    if not n or n.t < (n.look_round or 0) then return end
    n.look_round = n.t + 1
    for _, m in ipairs(nukes) do if m ~= n and next(m.smokes) then douse(m) end end
    local high = try("ENTITY::GET_ENTITY_HEIGHT_ABOVE_GROUND", "h->f32", try("PLAYER::PLAYER_PED_ID", "->h")) or 0
    if n.d > HURT or n.t > STAYS - 30 or high > SIGHT then
        if next(n.smokes) or n.embers then douse(n) end
        return
    end
    for key, o in pairs(n.smokes) do
        if (o.x - x) ^ 2 + (o.y - y) ^ 2 > (SIGHT + 25) ^ 2 then
            o.till = 0
            stop_ring(o)
            n.smokes[key] = nil
        end
    end
    local free = left_over()
    if n.t > n.swept + 2 and n.t < 60 and n.d < KILL and (n.embers or free > 3) then
        if not n.embers then n.embers, free = burn(n, { fx = EMBERS, from = n.t, till = 60, size = 10, count = 4, out = 16, up = 7, tilt = 0 }), free - 4 end
        n.embers.x, n.embers.y, n.embers.z = x, y, z
    end
    for _, c in ipairs(AROUND) do
        local i, k = math.floor(x / CELL) + c[1], math.floor(y / CELL) + c[2]
        local key, a = i * 4096 + k, slow.chance(i, k)
        if a < 0.1 and free > 0 and not n.smokes[key] then    -- small and few, or they hide the cloud
            local b = a * 7 % 1
            local fx, fy = (i + b) * CELL, (k + a * 31 % 1) * CELL
            local fz = (fx - x) ^ 2 + (fy - y) ^ 2 < SIGHT ^ 2 and floor(fx, fy, z)
            if fz and fz > 0.4 then    -- not on the sea
                n.smokes[key], free = burn(n, { fx = SMOKE, x = fx, y = fy, z = fz, from = n.t, till = STAYS - 30, size = 0.75 + b, tilt = 0.2, tint = function() return 0.14, 0.12, 0.11 end }), free - 1
            end
        end
    end
    if n.struck and n.d < KILL and n.t > n.struck + 8 and (not n.mx or (n.mx - x) ^ 2 + (n.my - y) ^ 2 > (0.6 * ROUND) ^ 2) then spread(n, x, y, z - high) end
end

-- The ground trembles first, then come the blow, the storm and the sea. There is only one camera to shake and one sea, so what each nuke
-- wants of them goes into `sum`, and run_nukes takes the strongest.
local steady, rages, sea = false, false, 0    -- does the camera tremble, is the sea wild, and how high does it stand
local function storm(n, x, y, z, sum)
    local f = force(n.d)
    if not n.struck then
        if n.t > 0.5 + n.d * n.k / 3000 then sum.strong = math.max(sum.strong, 0.15 + 0.6 * f) end
        return
    end
    local t = n.t - n.struck
    if t < 0.7 then
        sum.blow = true
    else
        sum.strong = math.max(sum.strong, (0.5 + 2 * f) * (1 - t / 9))
    end
    sum.rages = sum.rages or t > 0.7 and t < 65
    if n.ox and n.swept and n.high < 40 and t < 8 and n.t >= (n.gust or 0) then    -- gusts, fewer and fewer
        n.gust = n.t + 0.12 + 0.07 * t
        gust(n, x, y, z, -45 + 60 * math.random(), 90 * math.random() - 45, DUST, 3 + 2 * math.random())
    end
    if t > 3 and t < 50 then    -- the sea draws back, comes over the shore and leaves again
        local up = 4 * n.k * math.sqrt(f)
        up = t < 7 and mix(0, -0.4 * up, (t - 3) / 3) or t < 20 and mix(-0.4 * up, up, (t - 7) / 6) or mix(up, 0, (t - 20) / 29)
        if math.abs(up) > math.abs(sum.sea) then sum.sea = up end
    end
end
local function weather(sum)
    if sum.blow then
        steady = false    -- the blow shakes the camera by itself (see strike), and nothing may weaken that
    elseif sum.strong > 0 then
        if steady then try("CAMERA::SET_GAMEPLAY_CAM_SHAKE_AMPLITUDE", "f32->", sum.strong) else shake("SKY_DIVING_SHAKE", sum.strong) end
        steady = true
    elseif steady then
        steady = false
        try("CAMERA::STOP_GAMEPLAY_CAM_SHAKING", "b->", true)
    end
    if sum.rages ~= rages then try("WATER::_OVERRIDE_OCEAN_BEAUFORT_SCALE", "i32,b->", sum.rages and 12 or 0, sum.rages) end
    if sum.sea ~= sea then try("WATER::_SET_GLOBAL_WATER_HEIGHT_OFFSET", "f32->", sum.sea) end
    rages, sea = sum.rages, sum.sea
end
local function all_back()    -- what no nuke needs any more
    sun_back()
    slow.light(true)
    slow.see(false)
    steady, rages, sea = false, false, 0
    try("CAMERA::STOP_GAMEPLAY_CAM_SHAKING", "b->", true)
    try("WATER::_SET_GLOBAL_WATER_HEIGHT_OFFSET", "f32->", 0)
    try("WATER::_OVERRIDE_OCEAN_BEAUFORT_SCALE", "i32,b->", 0, false)
    try("GRAPHICS::DISABLE_LODLIGHTS", "b->", false)
end
local function finish(i)
    for _, o in ipairs(nukes[i].rings) do stop_ring(o) end
    table.remove(nukes, i)
    if #nukes == 0 then all_back() end
end

-- What it does to the player's name: six stars with the flash, and then the criminal profile falls, step by step, to Irredeemable.
local blame = {
    HOLDS = 6.5,           -- seconds for each step: so long the game shows the face with its mask, and it misses what changes meanwhile
    DEED = 0xB3D93F4F,     -- one of the game's own small crimes, worth -2. The game shows a change only after a deed
}
function blame.stars()
    local me = try("PLAYER::PLAYER_PED_ID", "->h")
    -- A trainer that keeps the police away sets the highest level to 0, and a mission can switch the stars off. Giving stars would undo that.
    if (try("PLAYER::GET_MAX_WANTED_LEVEL", "->i32") or 0) == 0 or try("PLAYER::_IS_WANTED_LEVEL_DISABLED", "h->b", me) ~= false then return end
    local sixth = try("PLAYER::GET_WANTED_LEVEL_THRESHOLD", "i32->i32", 6)
    if sixth then try("PLAYER::_SET_MAX_WANTED_SCORE", "i32->", sixth) end    -- the game stops one point below the sixth star
    try("PLAYER::SET_PLAYER_WANTED_LEVEL", "h,i32->", me, 6)
end
function blame.write(value) try("PLAYER::_SET_STORY_CHARACTER_TEMPERAMENT_VALUE", "u32,f32->", blame.who, value) end
function blame.cracks(n) try("PLAYER::_SET_STORY_CHARACTER_TEMPERAMENT_CONDITION", "u32,i32->", blame.who, n) end    -- in the mask. 3 are Irredeemable
function blame.read()
    return try("PLAYER::_GET_STORY_CHARACTER_TEMPERAMENT_VALUE", "u32->f32", blame.who), try("PLAYER::_GET_STORY_CHARACTER_TEMPERAMENT_CONDITION", "u32->i32", blame.who)
end
function blame.start(n)
    if not blame.at then
        blame.who = try("PLAYER::_GET_CURRENT_PLAYER_ID", "->u32")
        local value, cracks = blame.read()
        if not value or not cracks or cracks >= 3 then return end
        blame.value, blame.had, blame.last = value, cracks, nil
    end
    if not blame.crack then blame.at = now + 1.5 + (n.d < HURT and n.k * arrival(n.d, blaze) or 4.5) end    -- when all are dead
end
function blame.stop() blame.at, blame.had, blame.crack = nil, nil, nil end
function blame.step(value, cracks)
    blame.cracks(cracks)
    blame.write(value + 2)
    blame.value = value
    local x, y, z = try("ENTITY::GET_ENTITY_COORDS", "h,b->v3", try("PLAYER::PLAYER_PED_ID", "->h"), true)
    if z then try("PLAYER::_ADD_STORY_CHARACTER_TEMPERAMENT_EVENT", "u32,u32,v3->", blame.who, blame.DEED, x, y, z) end
end
function blame.run()
    if not blame.at then return end
    if try("DLC::GET_IS_LOADING_SCREEN_ACTIVE", "->b") ~= false then return blame.stop() end    -- another save: there nobody did it
    -- The dead would take the profile to the bottom within two seconds, too fast to see. So it is held where it is between the steps, and until
    -- the first of them it counts as Irredeemable, because then the game takes no deed at all.
    local value, cracks = blame.read()
    blame.write(blame.value)
    local me = try("PLAYER::PLAYER_PED_ID", "->h")
    local sees = me and not is_dead(me) and try("CAMERA::IS_SCREEN_FADED_IN", "->b") and try("CAMERA::IS_GAMEPLAY_CAM_RENDERING", "->b")
    if now >= blame.at and not sees then blame.at = now + 2 end    -- dead, on the way back, or in a scene of the story
    if now < blame.at then return blame.had and blame.cracks(3) end
    if blame.had then
        cracks, blame.had = blame.had, nil
        blame.cracks(cracks)
    end
    if try("PLAYER::_GET_CURRENT_PLAYER_ID", "->u32") ~= blame.who then return blame.stop() end    -- the other one of the two did not do it
    if blame.crack then
        blame.step(-100, math.min(blame.crack, 2))
        if blame.crack == 3 then blame.cracks(3) end
        blame.at, blame.crack = now + blame.HOLDS, nil
        return
    end
    local held = blame.value
    local to = held > -11 and -25 or held > -41 and -55 or held > -71 and -85 or (cracks or 3) + 1    -- Hardened, Violent, Psycho, then the cracks
    if to > 3 or to == blame.last or not value or value > held + 10 then return blame.stop() end    -- done, or another mod holds the profile
    blame.last, blame.at = to, now + blame.HOLDS
    if to < 0 then return blame.step(to, cracks) end
    -- The game shows only a new level, not a new crack. So it goes one level up for a moment, too short to be shown.
    blame.crack, blame.at = to, now + 0.3
    blame.step(-42, math.min(to, 2))
end

local AT_ONCE = 3    -- so many nukes have room in the game at full size
local function start_nuke(x, y, z, by, how)
    local cx, cy, cz = camera()
    if not cz then return end
    if not sun_on then
        find_sun()
        local real = read(base + SUNLIGHT, 12)
        home, high = math.atan2(buffer.readf32(real, 0), buffer.readf32(real, 4)), math.deg(math.asin(math.max(-1, math.min(1, buffer.readf32(real, 8)))))
    end
    quiet = math.max(quiet, now + 1)
    blame.stars()
    for _, m in ipairs(nukes) do douse(m) end    -- the new cloud needs the room
    local many = how.many or 1
    if #due == 0 and #bombs == 0 then    -- the bombs themselves, unseen in the white
        for h in pairs(owners) do try("WEAPON::EXPLODE_PROJECTILES", "h,u32->", h, BOMB) end
        owners, spent = {}, {}
    end
    local n = { x = x, y = y, z = z, by = by, many = many, k = grown(many), t = 0, began = now, cx = cx, cy = cy, cz = cz, d = away(x, y, z) / grown(many), rings = {}, known = {}, queue = {}, park = {}, smokes = {}, cars = 0, look = 0, share = how.share }
    blame.start(n)
    pcall(slow.find, true)    -- nobody sees the picture stand still in the white
    build(n, how)
    local full = how.share
    for _, m in ipairs(nukes) do full = full + m.share end
    while #nukes > 0 and full > AT_ONCE + 0.01 do    -- the oldest cloud makes room
        full = full - nukes[1].share
        finish(1)
    end
    nukes[#nukes + 1] = n
    try("MISC::_SET_WEATHER_OVERRIDE_OVERTIME_PERSIST", "u32,f32,f32->", vise.joaat("highpressure"), 0.1, 400)    -- the heat eats the clouds
    vise.log(string.format("Sticky Situation: nuke at %.0f %.0f %.0f, %.0f metres away, bombs: %d%s", x, y, z, n.d * n.k, many, slow.ball and "" or ", simple look: the effects of this game are not those the script knows"))
end

local function run_nukes(dt)
    if #nukes == 0 then return end
    local cx, cy, cz = camera()
    local me = try("PLAYER::PLAYER_PED_ID", "->h")
    local x, y, z
    if me then x, y, z = try("ENTITY::GET_ENTITY_COORDS", "h,b->v3", me, true) end
    if not cz or not z then return end
    local mine = try("PED::GET_VEHICLE_PED_IS_USING", "h->h", me)
    if mine == NOBODY then mine = nil end
    local sum = { strong = 0, sea = 0, blow = false, rages = false }
    local young = nukes[#nukes].t
    slow.see(young < CLOUD)
    slow.light(young < 4 or young > CLOUD)
    for _, e in ipairs(raid.on and victims or {}) do e.at = e.at + dt end    -- in the film the world stands still, and so does an earlier nuke
    for i = #nukes, 1, -1 do
        local n = nukes[i]
        if raid.on then n.began = n.began + dt else n.t = n.t + dt end
        n.d = math.max(1, math.sqrt((n.x - x) ^ 2 + (n.y - y) ^ 2 + (n.z - z) ^ 2)) / n.k
        -- the cloud is drawn from here; it follows the camera slowly, or the smoke would smear
        local dx, dy, dz = cx - n.cx, cy - n.cy, cz - n.cz
        local far = math.sqrt(dx * dx + dy * dy + dz * dz)
        local u = far > 1500 and 1 or math.min(1, 15 * dt / math.max(far, 0.1))
        n.cx, n.cy, n.cz = n.cx + dx * u, n.cy + dy * u, n.cz + dz * u
        local k = 1
        while n.rings[k] do    -- the cloud first, then the smoke near the player
            if draw_ring(n, n.rings[k]) then table.remove(n.rings, k) else k = k + 1 end
        end
        slow.flames(n, x, y, z, dt)
        storm(n, x, y, z, sum)
        if i == #nukes then
            shine(nukes, cx, cy, raid.on)
            ruins(x, y, z)
        end
        local comes = n.d - front(n.t / n.k)    -- metres the wave has still to go
        if not n.struck and comes <= 0 then
            strike(n, me, x, y, z, mine)
            sum.blow = true
        end
        local late = n.struck and n.t > n.struck + 4
        if #n.queue == 0 and n.t >= n.look and (comes < 700 or n.d < HURT + 500) and (not late or n.d < KILL + 500) and room(SPARE) then
            n.look = n.t + (late and 3 or 0.8)    -- who comes into the ruins later finds only wrecks
            gather(n, late)
        end
        judge(n, me, mine, x, y)
        if n.d < HURT then    -- nobody new comes there
            for _, name in ipairs(EMPTY) do try(name, "f32->", 0) end
        end
        if n.t > STAYS then finish(i) end
    end
    if #nukes > 0 then weather(sum) end
end

-- Bombs --------------------------------------------------------------------------------------------
-- The game sets sticky bombs off from any distance, with any weapon in hand, when the button is let go after a short press. With the
-- nuke chosen it never learns that the button was pressed: the script does, counts down, and sets the bombs off itself.
-- It remembers where they lie, so a nuke stays planted even when the game forgets the bomb. Every level does, so the nuke can also be
-- chosen when the bombs lie there already.
local count, look_at, was_down, tapped = nil, 0, false, -9    -- tapped: when the button went down
local TAP = 0.3                                               -- seconds: a longer press sets nothing off in the game

local function newest(me)    -- the bomb thrown last: its name, which no other has, and where it is
    local at, name = buffer.create(16), buffer.create(16)
    if try("MISC::GET_PROJECTILE_OF_PROJECTILE_TYPE_WITHIN_DISTANCE", "h,u32,f32,buf,buf,b,b->b", me, BOMB, 30000, at, name, false, true) ~= true then return end
    return buffer.readstring(name, 0, 16), buffer.readf32(at, 0), buffer.readf32(at, 4), buffer.readf32(at, 8)
end
local function find(b)    -- is it still there, and where? It can stick to a car that drives
    if try("ENTITY::DOES_ENTITY_EXIST", "h->b", b.h) ~= true then return false end
    local x, y, z = try("ENTITY::GET_ENTITY_COORDS", "h,b->v3", b.h, true)
    if z then b.x, b.y, b.z = x, y, z end
    return true
end
-- A bomb that sticks shows the level: all of it flashes in the color, and its lamp blinks in it. Not before it sticks: only then does the game
-- let the lamp blink, and a lamp set in flight stays on. The flash is done again and again, for the game puts its own back when a bomb sticks.
-- A bomb that was painted gets the game's own look back on Normal: a weak white flash and a weak red lamp.
local function paint(b)
    local l = LEVELS[level]
    if not l.color and (b.lit or l) == l or try("ENTITY::IS_ENTITY_ATTACHED", "h->b", b.h) ~= true then return end
    local flash, color, lamp = l.color or { 85, 85, 85 }, l.color or { 255, 0, 0 }, l.lamp or { 0.2, 0.5 }
    try("GRAPHICS::_SET_HIGHLIGHT_FOR_ENTITY", "h,b,v3->", b.h, true, flash[1] / 85, flash[2] / 85, flash[3] / 85)
    if b.lit == l then return end
    b.lit = l
    try("GRAPHICS::_SET_LIGHTS_COLOR_FOR_ENTITY", "h,i32,i32,i32->", b.h, color[1], color[2], color[3])
    try("GRAPHICS::_SET_LIGHTS_INTENSITY_FOR_ENTITY", "h,f32->", b.h, lamp[1])
    try("GRAPHICS::_SET_LIGHTS_RANGE_FOR_ENTITY", "h,f32->", b.h, lamp[2])
end
local function cover(b)    -- the highest thing above it, a roof, a bridge or the water: there the nuke comes down. Far from the player none of it can be found
    local there, z = wall(b.h, b.x, b.y, b.z, b.x, b.y, b.z + 400)
    local sea = buffer.create(8)
    if try("WATER::GET_WATER_HEIGHT", "v3,buf->b", b.x, b.y, b.z, sea) == true then there, z = true, math.max(there and z or b.z, buffer.readf32(sea, 0)) end
    b.top = { b.x, b.y, there and z or b.z }
    for i = 0, 7 do    -- and the sides from which the sky above it is seen
        local a = i * TAU / 8
        if not wall(b.h, b.x + 6 * math.sin(a), b.y + 6 * math.cos(a), b.top[3] + 0.9, b.x, b.y, b.top[3] + 60) then b.top[#b.top + 1] = a end
    end
end
local function follow(me)
    local h, x, y, z = newest(me)
    if h and not names[h] then
        names[h], owners[me] = true, true
        bombs[#bombs + 1] = { h = h, x = x, y = y, z = z }
        if level ~= NORMAL and block and written and not fits(numbers()) then apply(true) end    -- the game may have put its own numbers back
    end
    if now < look_at then return end    -- on Nuke a new bomb is looked for in every tick, but where they all are only five times a second
    look_at = now + 0.2
    local function tend(b)    -- no when it is gone
        if not find(b) then return false end
        paint(b)
        if not b.top and try("ENTITY::IS_ENTITY_ATTACHED", "h->b", b.h) == true then cover(b) end
        return true
    end
    for i = #bombs, 1, -1 do if not tend(bombs[i]) and not LEVELS[level].nuke then table.remove(bombs, i) end end    -- gone off
    for _, b in ipairs(count and count.marks or {}) do tend(b) end    -- those whose plane is on its way
end
local function places(apart, from)    -- of every heap of bombs, each nearer to the next one than that, the one in the middle, and how many they are
    local list = {}
    from = from or bombs
    for i, b in ipairs(from) do
        b.heap = { b }
        for k = 1, i - 1 do
            local o, mine = from[k], b.heap
            if o.heap ~= mine and (b.x - o.x) ^ 2 + (b.y - o.y) ^ 2 < apart ^ 2 then
                for _, m in ipairs(mine) do m.heap, o.heap[#o.heap + 1] = o.heap, m end
            end
        end
    end
    for _, b in ipairs(from) do
        if b.heap[1] == b then
            local x, y, n, best, near = 0, 0, #b.heap, nil, math.huge
            for _, m in ipairs(b.heap) do x, y = x + m.x / n, y + m.y / n end
            for _, m in ipairs(b.heap) do
                local d = (m.x - x) ^ 2 + (m.y - y) ^ 2
                if d < near - 1 then best, near = m, d end
            end
            best.many, list[#list + 1] = n, best
        end
    end
    return list
end
-- The plane -----------------------------------------------------------------------------------------
-- It is there to be looked at: the nuke goes off when its time has come, with the plane or without it. The plane is the game's own Böttcher 020
-- in another colour. What hangs on it, the nuke and the parachute are models of this mod (mods/stream/addon, made by make_models.py).
-- Where everything is depends on nothing but the seconds until the flash, so the film can begin late and end at any time.
raid = (function()    -- a function of its own: a script has room for 200 names, and it is full
local raid = { LEAD = 18, DROP = 9, PAUSE = 11, list = {}, own = {}, black = 0 }    -- LEAD: seconds before the flash at which the plane is called; PAUSE: so long after a nuke none is called for a bomb that was shot at
local JET = "0x719E595BD68E4625"                -- the Böttcher 020 -- vise-validate: model-hash
local LIVERY, COAT, OLIVE = 0x08F77CFA, 0x805D8F10, 0x2A143911    -- the game gives it one of ten liveries, some with a red tail: this one is plain, and its coat becomes olive
local MODELS = { parts = "sticky_bomber", nuke = "sticky_nuke", chute = "sticky_chute" }
local RACK, BELOW, TAIL = 9.5, -9.22, -3.84     -- where the nuke hangs, metres in front of the middle of the plane and above it, and where its tail is
local REST, GEAR = 1200, 1                      -- so high above the player the plane is made, and there it stands for a second: only then do its wheels go up
local SPEED, HIGH, CLEAR = 130, 200, 60         -- metres a second, and how high it flies: above the target, and above every house and hill on its way
local DROP, OPEN = raid.DROP, 0.9               -- seconds before the flash at which the nuke leaves the plane, and after that until its parachute opens
local ON, DOWN = 0.8, 1.5                       -- how fast the parachute brakes it: in how many seconds two thirds of the change are done, onwards and downwards
local NOSE = 4                                  -- metres from its middle to its nose, which touches the target at the flash
local REACH = SPEED * (OPEN + ON * (1 - math.exp((OPEN - DROP) / ON)))    -- so far the nuke still flies on after the drop
local STORY = raid.LEAD - 1.5                   -- the film begins so many seconds before the flash

local function fallen(e, u)    -- u seconds after the drop: metres onwards and down, and how steep it falls
    if u < OPEN then return SPEED * u, 4.905 * u * u, math.atan2(9.81 * u, SPEED) end
    local s, v = u - OPEN, 9.81 * OPEN
    local a, b = math.exp(-s / ON), math.exp(-s / DOWN)
    return SPEED * (OPEN + ON * (1 - a)), 4.905 * OPEN ^ 2 + e.sinks * s - (e.sinks - v) * DOWN * (1 - b), math.atan2(e.sinks - (e.sinks - v) * b, SPEED * a)
end
local function plane_at(e, s)    -- s: seconds until the flash, so it is negative. After the drop the plane turns away and climbs
    local u = s + DROP
    local turn = math.max(0, u - 1)
    local on, right, up = SPEED * u - REACH - RACK, 1.7 * e.side * turn * turn, turn * turn
    return e.x + e.dx * on + e.dy * right, e.y + e.dy * on - e.dx * right, e.z + NOSE + e.high - BELOW + up,
        e.yaw - e.side * math.atan(3.4 * turn / SPEED), e.side * math.rad(20 * smooth(turn / 2.5) + 0.7 * math.sin(s)), math.rad(2.5) * smooth(turn / 2)
end
local function from(e, s, right, on, up)    -- a place seen from the plane
    local x, y, z, yaw = plane_at(e, s)
    local dx, dy = -math.sin(yaw), math.cos(yaw)
    return x + dy * right + dx * on, y - dx * right + dy * on, z + up
end
local function nuke_at(e, s)    -- and how steep it falls: its nose follows its way, and it swings on the parachute
    local u = s + DROP
    if u < 0 then
        local x, y, z = from(e, s, 0, RACK, BELOW)
        return x, y, z, 0
    end
    local on, down, steep = fallen(e, u)
    local swing = u > OPEN and math.rad(9) * math.exp(-(u - OPEN) / 2.2) * math.sin(3.7 * (u - OPEN)) or 0
    return e.x + e.dx * (on - REACH), e.y + e.dy * (on - REACH), e.z + NOSE + e.high - down, -steep * math.min(1, u / OPEN) + swing
end
local function put_at(h, x, y, z, pitch, roll, yaw)
    try("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", h, x, y, z, false, false, false, 0)
    try("ENTITY::SET_ENTITY_ROTATION", "h,v3,i32,b->", h, pitch, roll, yaw, 2, true)
end
local function hang(h, on, right, front, up) try("ENTITY::ATTACH_ENTITY_TO_ENTITY", "h,h,i32,v3,v3,b,b,b,b,i32->", h, on, 0, right, front, up, 0, 0, 0, false, false, false, false, 2) end

local function aim(e, dt)    -- where the nuke comes down: on the bomb that marks the target, or on the roof above it. The bomb can stick to a car that drives
    local b = e.b
    find(b)
    local z = math.max(b.z, try("PATH::GET_APPROX_FLOOR_FOR_POINT", "f32,f32->f32", b.x, b.y) or b.z)
    e.sx, e.sy = -0.8 * e.dx, -0.8 * e.dy    -- the camera beside it: in free air 6 metres away, on the side where the plane comes from, or right on it
    if b.top and (b.x - b.top[1]) ^ 2 + (b.y - b.top[2]) ^ 2 < 9 then
        local best = -2
        z = math.max(z, b.top[3])
        for i = 4, #b.top do
            local dx, dy = math.sin(b.top[i]), math.cos(b.top[i])
            if -dx * e.dx - dy * e.dy > best then best, e.sx, e.sy = -dx * e.dx - dy * e.dy, 6 * dx, 6 * dy end
        end
    end
    local u = dt and 1 - math.exp(-4 * dt) or 1
    e.x, e.y, e.z = mix(e.x or 0, b.x, u), mix(e.y or 0, b.y, u), mix(e.z or 0, z, u)
end
local function height(e, dx, dy)    -- how high above the target it has to fly on this course
    local top = 0
    for s = -1400, 1100, 100 do top = math.max(top, try("PATH::GET_APPROX_HEIGHT_FOR_POINT", "f32,f32->f32", e.x + dx * s, e.y + dy * s) or 0) end
    return math.max(HIGH, top + CLEAR - e.z)
end
local late = {}    -- what the game is still making for a plane that is not wanted any more
local function delete(key, h) try(key == "plane" and "VEHICLE::DELETE_VEHICLE" or "OBJECT::DELETE_OBJECT", "buf->", buffer.fromstring(h)) end
local function tidy()
    for id, key in pairs(late) do
        local state, h = try("VISE::_CREATE_RESULT", "u32->i32,h", id)
        if state ~= 1 then
            if state == 2 and h then delete(key, h) end
            try("VISE::_CREATE_RELEASE", "u32->b", id)
            late[id] = nil
        end
    end
end
local function clear(e)
    for key, id in pairs(e.wait or {}) do late[id] = key end
    for _, key in ipairs({ "chute", "nuke", "parts", "plane" }) do
        if e[key] then delete(key, e[key]) end
        if key == "plane" and e.plane then raid.own[e.plane] = nil end
        e[key] = nil
    end
    for id in pairs(e.voices) do pcall(vise.audio.stop, id) end
    e.gone = true
end
local function voice(e, file, who, p, s, o)    -- a sound that goes along with the plane or the nuke
    local x, y, z = who(p, s)
    local ok, id = pcall(vise.audio.play_at, "StickySituationAudio/" .. file .. ".wav", x, y, z, o)
    if ok and id then e.voices[id] = who end
end

function raid.call(list)    -- a plane for each of these bombs. b.at says when its nuke goes off
    local me = try("PLAYER::PLAYER_PED_ID", "->h")
    local x, y, z = try("ENTITY::GET_ENTITY_COORDS", "h,b->v3", me, true)
    if not z then return end
    local last = { b = list[#list], dx = 0, dy = 0 }    -- the nearest one. It comes towards the player, a little from the side, unless that is over high houses or hills
    aim(last)
    local to, dx, dy, low = math.atan2(x - last.x, y - last.y), 0, 1, math.huge
    for _, turn in ipairs({ 35, -35, 75, -75, 115, -115, 0, 180 }) do
        local a = to + math.rad(turn)
        local high = height(last, math.sin(a), math.cos(a))
        if high < low - 30 then low, dx, dy, last.side = high, math.sin(a), math.cos(a), turn > 0 and 1 or -1 end
    end
    local sun = read(base + SUNLIGHT, 12)
    for i, b in ipairs(list) do    -- all on the same course, so they fly side by side
        local x = x + 90 * (i - 1)    -- and are not made inside each other, or the wheels stay down
        local e = { b = b, dx = dx, dy = dy, yaw = math.atan2(-dx, dy), side = last.side, voices = {}, wait = {} }
        aim(e)
        e.high = height(e, dx, dy)
        local s, v = DROP - OPEN, 9.81 * OPEN    -- the parachute is as large as it must be, so that the nuke is down in time from any height
        local full = DOWN * (1 - math.exp(-s / DOWN))
        e.sinks = (e.high - 4.905 * OPEN ^ 2 - v * full) / (s - full)
        e.light = sun and buffer.readf32(sun, 0) * dy - buffer.readf32(sun, 4) * dx < 0 and -1 or 1    -- the side the sun shines on, for the camera
        e.lamp = 4000 + 4e7 * math.max(0, sun and buffer.readf32(sun, 8) or 0)    -- how bright the red light at the target must be to show, at night and in the sun
        e.wait.plane = try("VISE::_CREATE_VEHICLE_TRACKED", "u64,v3,f32->u32", JET, x, y, z + REST, e.yaw) or 0
        for key, model in pairs(MODELS) do e.wait[key] = try("VISE::_CREATE_OBJECT_TRACKED", "u64,v3,b->u32", vise.mm3_64(model), x, y, z + REST, false) or 0 end
        raid.list[#raid.list + 1] = e
    end
end
local function arrive(e, s)    -- what the game has made by now. False when something is missing for good
    for key, id in pairs(e.wait) do
        local state, h = try("VISE::_CREATE_RESULT", "u32->i32,h", id)
        if state == 2 and h then
            e.wait[key], e[key] = nil, h
            try("VISE::_CREATE_RELEASE", "u32->b", id)
            try("ENTITY::SET_ENTITY_COLLISION", "h,b,b,b->", h, false, false, false)
            try("ENTITY::SET_ENTITY_LOD_DIST", "h,i32->", h, 9000)
            try("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", h, true)
            if key == "plane" then    -- the paint in this very moment, or the game shows it in white for a second
                raid.own[h] = true
                try("VEHICLE::_APPLY_VEHICLE_PRESET_BY_HASH", "h,u32->", h, LIVERY)
                try("VEHICLE::_REMOVE_MOD_ITEM_FROM_VEHICLE", "h,u32->", h, try("VEHICLE::_GET_CURRENT_MOD_ITEM_IN_SLOT_ON_VEHICLE", "h,u32->u32", h, COAT) or 0)
                try("VEHICLE::_ADD_MOD_ITEM_TO_VEHICLE", "h,u32,b->", h, OLIVE, false)
                try("VEHICLE::SET_VEHICLE_ENGINE_ON", "h,b,b,b->", h, true, true, false)
                try("VEHICLE::CONTROL_LANDING_GEAR", "h,i32->", h, 1)
                e.up = now + GEAR
            end
        elseif state ~= 1 or s > -DROP then
            return false
        end
    end
    if next(e.wait) then return true end
    e.wait = nil
    hang(e.parts, e.plane, 0, 0, 0)
    hang(e.nuke, e.plane, 0, RACK, BELOW)
    hang(e.chute, e.nuke, 0, TAIL, 0)
    try("ENTITY::SET_ENTITY_VISIBLE", "h,b,b->", e.chute, false, false)
    return true
end
-- In a film of several nukes all the planes fly with the one that is shown, whose turn it is: the k-th of the others stands in for itself,
-- with the target of that one, but beside and behind it. Every nuke still comes down at its own target when the film is over.
local function flank(e, shown, k)
    local row = (k + 1) // 2
    local right, back = (k % 2 == 1 and -75 or 75) * shown.light * row, 60 * row
    return setmetatable({ x = shown.x + shown.dy * right - shown.dx * back, y = shown.y - shown.dx * right - shown.dy * back, z = shown.z + 6 * row,
        high = shown.high, sinks = shown.sinks }, { __index = e })
end
local function fly(e, s, dt, p)    -- p: as whom, itself or what flank says
    if e.wait and not arrive(e, s) then
        vise.log("Sticky Situation: no plane this time, the game did not load it. Is the folder mods/stream/addon of this mod there?")
        return clear(e)
    end
    if e.wait or now < e.up then return end
    aim(e, dt)
    p = p or e
    if not e.flies then
        e.flies = true
        try("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", e.plane, false)
        voice(e, "plane", plane_at, p, s, { near = 70, far = 2600, volume = 0.8 })
    end
    local x, y, z, yaw, roll, pitch = plane_at(p, s)
    put_at(e.plane, x, y, z, pitch, roll, yaw)
    local u = s + DROP
    local a, b, c = from(p, s, 0, RACK, -7.9)    -- the lamp in the bomb bay: red, and green for the drop
    try("GRAPHICS::DRAW_LIGHT_WITH_RANGE", "v3,i32,i32,i32,f32,f32->", a, b, c, u < -0.35 and 255 or 40, u < -0.35 and 25 or 255, u < -0.35 and 10 or 60, 9, 60)
    local k = (u - OPEN) / 0.45    -- how far the parachute is open
    if k <= 0 and e.k then    -- a film of several nukes shows the drop more than once
        e.k = nil
        try("ENTITY::SET_ENTITY_VISIBLE", "h,b,b->", e.chute, false, false)
    end
    if u < 0.3 and u < (e.loose or 0) then    -- the drop is shown once more, so the nuke hangs on its plane again
        e.loose, e.cloth = nil, nil
        hang(e.nuke, e.plane, 0, RACK, BELOW)
    end
    if u >= 0 then
        if not e.loose then
            try("ENTITY::DETACH_ENTITY", "h,b,b->", e.nuke, false, false)
            try("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", e.nuke, true)
            if p == e then voice(e, "release", nuke_at, p, s, { near = 40, far = 900, volume = 2.2 }) end
        end
        e.loose = u    -- so long it has been falling
        local nx, ny, nz, steep = nuke_at(p, s)
        put_at(e.nuke, nx, ny, nz, steep, 0, e.yaw)
        if u > OPEN then    -- a lamp under the cloth: at night the parachute glows
            local back, up = 9 * math.cos(steep), -9 * math.sin(steep)
            try("GRAPHICS::DRAW_LIGHT_WITH_RANGE", "v3,i32,i32,i32,f32,f32->", nx - e.dx * back, ny - e.dy * back, nz + up, 255, 214, 150, 18, 1500)
        end
        if u > OPEN and s % 1 < 0.25 then try("GRAPHICS::DRAW_LIGHT_WITH_RANGE", "v3,i32,i32,i32,f32,f32->", nx - e.dx * 2.5, ny - e.dy * 2.5, nz - 1, 255, 25, 10, 12, 60) end    -- it blinks, so it can be seen at night
        if u > OPEN - 0.35 and not e.cloth then
            e.cloth = true
            if p == e then voice(e, "chute", nuke_at, p, s, { near = 30, far = 900, volume = 2 }) end
        end
        if k > 0 and (e.k or 0) < 8 then    -- it fills, a little too far at first
            if not e.k then try("ENTITY::SET_ENTITY_VISIBLE", "h,b,b->", e.chute, true, false) end
            e.k = k
            try("OBJECT::_SET_OBJECT_SCALE", "h,f32->", e.chute, k < 1 and mix(0.12, 1.12, smooth(k)) or 1 + 0.12 * math.exp(1.4 * (1 - k)) * math.cos(4 * (k - 1)))
        end
    end
    for id, who in pairs(e.voices) do
        local vx, vy, vz = who(p, s)
        pcall(vise.audio.move, id, vx, vy, vz)
    end
    listen_until = math.max(listen_until, now + 1)
end

-- The film -------------------------------------------------------------------------------------------
-- Seven views, each from its second on, the last one is the player's own. Each says where the camera is, where it looks, how wide it sees (degrees)
-- and how much it trembles. s: seconds until the flash, u: how far this view has got, 0 to 1, k: 0, or in a film of several nukes how often it was there before.
local SHOTS = {
    { -STORY, function(e, s, u, k)    -- it comes towards us and roars past
        local past = k > 0 and -14.2 or -13.7
        local x, y, z = from(e, past, 26 * e.light, 0, -15)
        local a, b, c = from(e, s, 0, 0, -3)
        return x, y, z, a, b, c, mix(20, 68, ((s + STORY) / (past + STORY - 0.1)) ^ 3), 0.1 + 1.2 * math.exp(-((s - past - 0.05) / 0.4) ^ 2)
    end },
    { -13, function(e, s, u)    -- in front of its wing, and it overtakes us
        local x, y, z = from(e, s, e.light * mix(46, 40, u), mix(58, 34, u), mix(-9, 1, u))
        local a, b, c = from(e, s, 0, mix(12, 2, u), -2)
        return x, y, z, a, b, c, 46, 0.16
    end },
    { -10.4, function(e, s, u, k)    -- under the open bomb bay, in front of the nuke
        local x, y, z = from(e, s, (k % 2 == 0 and 6 or -6) * e.light, RACK + mix(12, 10, u), -14)
        local a, b, c = from(e, s, 0, RACK, BELOW)
        local nx, ny, nz = nuke_at(e, s)
        local v = smooth((s + DROP) / 0.6)
        return x, y, z, mix(a, nx, v), mix(b, ny, v), mix(c, nz, v), 50, 0.3
    end },
    { OPEN - DROP, function(e, s, u)    -- the parachute opens, the camera swings around it, and the plane leaves
        local nx, ny, nz = nuke_at(e, s)
        local a, r = math.rad(mix(80, 165, smooth(u))), mix(25, 31, u)
        local right, on = r * math.sin(a) * e.light, r * math.cos(a)
        return nx + e.dy * right + e.dx * on, ny - e.dx * right + e.dy * on, nz + mix(-3, 13, smooth(u)), nx, ny, nz + mix(5.5, 8, smooth(u)), 66, 0.25
    end },
    { -5.2, function(e, s, u, k)    -- behind the nuke, and down it goes to the bomb that blinks
        local nx, ny, nz = nuke_at(e, s)
        local a = 2 * k    -- each time from another side
        local dx, dy = e.dx * math.cos(a) - e.dy * math.sin(a), e.dx * math.sin(a) + e.dy * math.cos(a)
        return nx - dx * 5, ny - dy * 5, nz + 9, nx + dx * 1.1, ny + dy * 1.1, nz - 11, 72, 0.35
    end },
    { -3, function(e, s)    -- from the bomb, and down it comes
        local nx, ny, nz = nuke_at(e, s)
        return e.x + e.sx, e.y + e.sy, math.max(e.z, 0.5) + 1.2, nx, ny, nz + mix(8, 2, (s + 3) / 2.1), mix(28, 36, (s + 3) / 2.1), 0.12
    end },
    { -0.9 },
}
local function all(e, s, u)    -- in front of all of them: the nukes drop, the parachutes open, and the planes thunder over us
    local nx, ny, nz = nuke_at(e, s)
    local far, side = mix(110, 58, smooth(u)), 18 * e.light
    return nx + e.dx * far + e.dy * side, ny + e.dy * far - e.dx * side, nz + mix(-22, -9, u), nx - e.dx * 20, ny - e.dy * 20, nz + mix(2, 9, u), 68, 0.3
end
-- The views one after the other: from when on, what, of whom, at what moment of its flight, and k. Several nukes make a quick film: all planes together,
-- one drop after the other, all parachutes, how each one falls to its target, and the end is that of the first.
local function film_of(list)
    local lead, n, film = list[1], #list, {}
    if n == 1 then
        for i, v in ipairs(SHOTS) do film[i] = { v[1], v[2], lead, v[1], 0 } end
        return film
    end
    local function add(at, view, e, from, k) film[#film + 1] = { at, view, e, from or at, k or 0 } end
    local drops = math.min(n, 8 - n)
    local each, at = 6.5 / (drops + n), -11.9
    add(-STORY, SHOTS[1][2], lead, nil, 1)
    add(-13.3, SHOTS[2][2], lead)
    for i = 1, drops do
        add(at, SHOTS[3][2], list[i], -DROP - 0.4 * each, i - 1)
        at = at + each
    end
    add(at, all, lead, -DROP)
    at = at + 2.4
    for i = n, 1, -1 do
        add(at, SHOTS[i % 2 == 0 and 4 or 5][2], list[i], nil, i - 1)
        at = at + each
    end
    add(SHOTS[6][1], SHOTS[6][2], lead)
    add(-0.9)
    return film
end
local MOVES = { "INPUT_MOVE_LR", "INPUT_MOVE_UD", "INPUT_VEH_ACCELERATE", "INPUT_VEH_BRAKE", "INPUT_JUMP", "INPUT_ENTER", "INPUT_AIM",
    "INPUT_VEH_FLY_YAW_LEFT", "INPUT_VEH_FLY_YAW_RIGHT", "INPUT_COVER", "INPUT_OPEN_WHEEL_MENU", "INPUT_PHONE" }
local cam, shot, film, music, speed = nil, nil, nil, nil, nil
local function look(s, x, y, z, a, b, c, fov, shake)
    local pitch, yaw = math.atan2(c - z, math.sqrt((a - x) ^ 2 + (b - y) ^ 2)), math.atan2(x - a, b - y)
    local k = math.rad(shake)
    pitch = pitch + k * (math.sin(17 * s) + 0.6 * math.sin(41 * s + 1) + 0.8 * math.sin(3.1 * s))
    yaw = yaw + k * (math.sin(19 * s + 2) + 0.6 * math.sin(37 * s) + 0.8 * math.sin(2.3 * s + 1))
    try("CAMERA::SET_CAM_COORD", "i32,v3,b->", cam, x, y, z, true)
    try("CAMERA::SET_CAM_ROT", "i32,v3,i32,b->", cam, pitch, k * math.sin(2.7 * s), yaw, 2, true)
    try("CAMERA::SET_CAM_FOV", "i32,f32->", cam, fov)
    if music then pcall(vise.audio.move, music, x, y, z) end
end
-- During the film the world and its clock stand still: nobody shoots at the player or runs them over. The mod goes on, as it has its own clock.
-- 0.01 is as good as still: the game moves on by 1/3000 of a second per picture at least, that is a seventh of a second in the whole film. With 0 or with its pause it can stop for good.
-- Every tick, because another mod may do the same with the speed of its own: a trainer slows the world down while its menu is open, and that can close in the middle of the film
local function still(on)
    local fast = (base or 0) + 0xAB778B0    -- the game has seven speeds and runs at the lowest, or at the highest while this number is not 0: so a trainer makes it faster
    if on then
        local was = try("MISC::_GET_SCRIPT_TIME_SCALE", "->f32") or 1
        if not speed or math.abs(was - 0.01) > 0.001 then speed = was end    -- not ours: what another mod wants now
        local b = read(fast, 4)
        if b and buffer.readu32(b, 0) ~= 0 then
            raid.fast = true
            put(fast, 0)
        end
        try("MISC::SET_TIME_SCALE", "f32->", 0.01)
    elseif speed then
        try("MISC::SET_TIME_SCALE", "f32->", speed)
        if raid.fast and speed > 1 then put(fast, 1) end
        speed, raid.fast = nil, nil
    end
end
local function plain()    -- the world goes on, and the game's own film camera is off
    still(false)
    if raid.dark or cam then try("CAMERA::_FORCE_CINEMATIC_CAM_RENDERING", "b,b->", false, false) end
    raid.dark = nil
end
local function ends(e, me)    -- back to the player; with e they look towards the target
    plain()
    if not cam then return end
    if not raid.wide then raid.black = now + 0.1 end    -- the game's film camera goes a moment later than ours
    try("CAMERA::RENDER_SCRIPT_CAMS", "b,b,i32,b,b,i32->", false, false, 0, true, false, 0)
    try("CAMERA::DESTROY_CAM", "i32,b->", cam, false)
    raid.rest = now + 0.3
    try("STREAMING::LOAD_SCENE_STOP", "->")
    if music then pcall(vise.audio.stop, music) end
    cam, shot, music, raid.on = nil, nil, nil, false
    if not e then return end
    local x, y = try("ENTITY::GET_ENTITY_COORDS", "h,b->v3", me, true)
    local head = try("ENTITY::GET_ENTITY_HEADING", "h->f32", me)
    if head and y then try("CAMERA::_CUT_GAMEPLAY_CAM_TO_RELATIVE_HEADING_AND_PITCH", "f32,f32->", (math.atan2(x - e.x, e.y - y) - head + math.pi) % TAU - math.pi, 0.05) end
end
local function touches()    -- does the player want to do something?
    for _, name in ipairs(MOVES) do
        if math.abs(try("PAD::GET_CONTROL_NORMAL", "i32,u32->f32", 0, vise.joaat(name)) or 0) > 0.4 then return true end
    end
    return false
end
local function show_film(first, r)    -- r: seconds until the first flash. Returns whom the film shows and at what moment of its flight
    local me = try("PLAYER::PLAYER_PED_ID", "->h")
    if not me then return end
    local last = SHOTS[#SHOTS][1]
    local alive = not is_dead(me) and try("CAMERA::IS_SCREEN_FADED_IN", "->b") == true and try("ANIMSCENE::_IS_CUTSCENE_PLAYING", "->b") ~= true and not UI.busy()
    if r >= last then
        raid.wanted = false
        return ends(first, me)
    end
    if cam then
        if not alive or touches() then
            raid.film_over = true
            return ends()
        end
        -- no bomb is thrown blindly, and the game does not write THROW and DROP into the picture
        for _, name in ipairs({ "INPUT_ATTACK", "INPUT_THROW_CANCEL" }) do try("PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, vise.joaat(name), true) end
    else
        raid.wanted = not raid.skip and not raid.film_over and alive and r >= -raid.LEAD and r < last - 1.5
        local theirs = try("CAMERA::IS_CINEMATIC_IDLE_CAM_RENDERING", "->b") or try("CAMERA::IS_CINEMATIC_CAM_RENDERING", "->b")    -- the game's own film camera, for those who stand around or sit in a car
        -- not while the player does something, and not into a scene of the story
        if not raid.wanted or touches() or (try("ENTITY::GET_ENTITY_SPEED", "h->f32", me) or 9) > 1 or not (theirs or try("CAMERA::IS_GAMEPLAY_CAM_RENDERING", "->b")) then return plain() end
        if not first.flies or r < -STORY then return end
        for _, e in ipairs(raid.list) do    -- the others may be there in a moment, or the paint: the first plane after the start of the game can be white until then
            if now < first.up + 1.5 and (not e.flies or try("VEHICLE::_IS_VEHICLE_GRAPHICS_READY", "h->b", e.plane) == false) then return end
        end
        -- On foot that camera runs under ours: then the game leaves out the small map, the weapon and its texts. But it must run first, which nobody should see, so the film begins with a moment of black.
        -- In a car the game often shows them all the same. There the black above and below the picture is wide enough to cover them
        raid.wide = try("PED::IS_PED_IN_ANY_VEHICLE", "h,b->b", me, false) == true
        if not raid.wide then
            raid.dark = (raid.dark or 0) + 1
            if raid.dark > 60 then    -- the game has no camera for us: rather no film than a black picture
                raid.film_over = true
                return plain()
            end
            still(true)
            try("CAMERA::_FORCE_CINEMATIC_CAM_RENDERING", "b,b->", true, false)
            if raid.dark < 5 or raid.dark < 12 and not theirs then return end
        end
        film = {}
        for _, e in ipairs(raid.list) do if e.flies then film[#film + 1] = e end end
        film = film_of(film)
    end
    if not raid.wide then try("CAMERA::_FORCE_CINEMATIC_CAM_RENDERING", "b,b->", true, false) end
    local i = 1
    while r >= film[i + 1][1] do i = i + 1 end
    local new = i ~= shot and try("CAMERA::CREATE_CAMERA", "u32,b->i32", vise.joaat("DEFAULT_SCRIPTED_CAMERA"), true) or -1    -- at times the game says no (-1), then the cut comes a moment later
    local old = cam
    if new >= 0 then    -- a cut: a camera of its own for every view, or the picture is smeared
        cam, shot, raid.on, raid.dark = new, i, true, nil
        try("CAMERA::SET_CAM_FAR_CLIP", "i32,f32->", cam, 30000)
    end
    if not cam then return end
    still(true)
    local at, view, e, from, k = table.unpack(film[shot])
    local s = from + r - at
    look(s, view(e, s, (r - at) / (film[shot + 1][1] - at), k))
    if new >= 0 then
        try("CAMERA::RENDER_SCRIPT_CAMS", "b,b,i32,b,b,i32->", true, false, 0, true, false, 0)
        if old then
            try("CAMERA::DESTROY_CAM", "i32,b->", old, false)
        elseif r < 1 - STORY then
            local ok, id = pcall(vise.audio.play_at, "StickySituationAudio/dread.wav", 0, 0, 0, { near = 1e6, far = 2e6, volume = 0.45 })
            music = ok and id or nil
        end
    end
    -- The game loads only one land in full: that round the target, and in the end that round the player again, or they see water instead of ground for a second.
    -- That begins a moment before the last view, which shows only sky, so that nobody sees things vanish
    local home = r > film[#film - 1][1] - 0.3
    if first.home ~= home then
        first.home = home
        local x, y, z = first.x, first.y, first.z + 30
        if home then x, y, z = try("ENTITY::GET_ENTITY_COORDS", "h,b->v3", me, true) end
        try("STREAMING::LOAD_SCENE_STOP", "->")
        try("STREAMING::LOAD_SCENE_START_SPHERE", "v3,f32,i32->i32", x, y, z, 400, 0)
    end
    local lit = 1 - 2 * (r % 1)    -- the bomb blinks with its beep, and so bright that one sees where the nuke comes down. The game does not show its lamp from afar
    if s > -DROP and lit > 0 then try("GRAPHICS::DRAW_LIGHT_WITH_RANGE", "v3,i32,i32,i32,f32,f32->", e.x, e.y, e.z + 6, 255, 0, 0, 40, lit * e.lamp) end
    return e, s
end

function raid.run(dt)
    local first
    tidy()
    if raid.rest then    -- whoever has not touched anything for long is shown from all sides by the game. Not after the film, but the call that ends that would begin it otherwise
        local round = try("CAMERA::IS_CINEMATIC_IDLE_CAM_RENDERING", "->b") == true
        if round then try("CAMERA::_TRIGGER_CINEMATIC_CAM_EXIT", "->") end
        if round or now > raid.rest then raid.rest = nil end
    end
    for i = #raid.list, 1, -1 do
        local e = raid.list[i]
        if now - e.b.at > 0.1 then clear(e) end    -- in the flash nobody sees it go
        if e.gone then table.remove(raid.list, i) elseif not first or e.b.at < first.b.at then first = e end
    end
    local shown, s, k
    if first then shown, s = show_film(first, now - first.b.at) else ends() raid.wanted, raid.film_over = false, false end
    k = 0
    for _, e in ipairs(raid.list) do
        if e == shown then
            fly(e, s, dt)
        elseif shown and e.flies then    -- a moment later each, so that not everything happens at once
            k = k + 1
            fly(e, s - 0.2 * k, dt, flank(e, shown, k))
        else
            fly(e, now - e.b.at, dt)
        end
    end
end
function raid.off()    -- everything away
    ends()
    for _, e in ipairs(raid.list) do clear(e) end
    tidy()
    raid.list, raid.wanted, raid.film_over = {}, false, false
end
return raid
end)()

function raid.send()    -- the planes take off
    local GAP = 1    -- seconds from one nuke to the next when several bombs go off
    local list, only = places(APART), count.only
    count.marks, bombs = bombs, {}
    if only then    -- one was shot at: the nuke comes down on that one, and only its own heap goes off
        for _, b in ipairs(count.marks) do if b.heap ~= only.heap then bombs[#bombs + 1] = b end end
        count.marks, list = only.heap, { only }
    end
    for _, b in ipairs(list) do b.d = away(b.x, b.y, b.z) end
    table.sort(list, function(a, b) return a.d > b.d end)    -- the nearest last: the sun stays over it
    while #list > 2 * AT_ONCE do table.remove(list, 1) end
    for i, b in ipairs(list) do b.at = now + count.left + (i - 1) * GAP end
    count.list = list
    raid.call(list)
end
function raid.call_off()    -- the plane flies home, and the bombs are only bombs again
    for _, b in ipairs(count and count.marks or {}) do bombs[#bombs + 1] = b end
    count = nil
    raid.off()
end
local function fire(me)    -- the time is up
    local list, all = count.list, count.marks
    if LEVELS[level].nuke then    -- a bomb that was planted while the planes were on their way counts as well
        for _, b in ipairs(bombs) do all[#all + 1] = b end
        bombs = {}
    end
    places(APART, all)
    for _, b in ipairs(list) do b.many = 0 end
    for _, b in ipairs(all) do
        local to, near = nil, math.huge
        for _, o in ipairs(list) do
            local d = (b.x - o.x) ^ 2 + (b.y - o.y) ^ 2
            if o.heap == b.heap and d < near then to, near = o, d end
        end
        if to then to.many, spent[#spent + 1] = to.many + 1, b else bombs[#bombs + 1] = b end    -- one that lies far from all of them has no plane: it waits for the next tap
    end
    local first, soon = nil, math.huge
    for _, b in ipairs(list) do
        b.d, b.by = away(b.x, b.y, b.z), count.by == NOBODY and NOBODY or me
        local k = grown(b.many)
        local comes = b.at + k * arrival(b.d / k)
        b.share = math.min(1, AT_ONCE / #list)
        if comes < soon then first, soon = b, comes end
        due[#due + 1] = b
    end
    first.wall = true
end
local function set_off()    -- those whose time has come
    while due[1] and now >= due[1].at do
        local b = table.remove(due, 1)
        find(b)
        -- far from the player there is no ground: a bomb on a car falls 200 metres below it, so the nuke takes the height of the land
        local floor = try("PATH::GET_APPROX_FLOOR_FOR_POINT", "f32,f32->f32", b.x, b.y) or b.z
        start_nuke(b.x, b.y, math.max(b.z, floor), b.by, b)
    end
end
local function start(by, only)    -- only: a bomb that was shot at. It calls the plane at once, and for its own heap only
    count = { left = only and raid.LEAD or TIMES[timer], by = by, only = only }
    vise.log("Sticky Situation: countdown of " .. count.left .. " seconds")
end
local function watch_bombs(dt)
    if not base or base == 0 then return end
    local me = try("PLAYER::PLAYER_PED_ID", "->h")
    if not me then return end
    -- A blocked button always reads as "not pressed", so it stays free until the press is seen, and is blocked from then on.
    -- The press may begin a moment before the bomb is there, so it counts for as long as the game would take it.
    local nuke, down = LEVELS[level].nuke, try("PAD::IS_CONTROL_PRESSED", "i32,u32->b", 0, DETONATE) == true
    if down and not was_down then tapped = now end
    was_down = down
    if #due == 0 and now >= look_at - (nuke and 0.2 or 0) then follow(me) end
    if nuke and down and now < tapped + TAP and #bombs > 0 and not count and not UI.busy() then start() end
    local free = nuke and not count and #due == 0 and (#nukes == 0 or nukes[#nukes].t > raid.PAUSE)
    for _, b in ipairs(free and bombs or {}) do
        if b.hit then    -- shot at, burnt or thrown by somebody else. One plane after the other
            start(b.hit, b)
            b.hit = nil
            break
        end
    end
    if not count then return end
    if nuke then try("PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, DETONATE, true) end
    local before = math.ceil(count.left)
    count.left = count.list and count.list[1].at - now or count.left - dt    -- one clock with the planes
    local full = math.ceil(count.left)    -- seconds, for the beeps: one every ten, and one each for the last ten
    if not count.list and count.left <= raid.LEAD then raid.send() end
    if count.left <= 0 then
        fire(me)
        count = nil
    elseif full < before and (full <= 10 or full % 10 == 0) then
        for _, b in ipairs(places(20, count.marks)) do sound("beep", b.x, b.y, b.z, { near = 30, far = 250, volume = 0.3 }) end
        local x, y, z = camera()
        if z then sound("beep", x, y, z, { near = 30, far = 250, volume = 0.1 }) end    -- the remote control in the player's hand
    end
end

-- On the screen while it counts: the sign for radiation and the time that is left.
local function clock(s) return string.format("%d:%02d", s // 60, s % 60) end
function raid.frame(draw, look, cap, line)    -- a picture as wide as in the cinema. The black below it has room for the time
    local w, h = draw.width(), draw.height()
    local bar = math.max((raid.wide and 0.197 or 0.1) * h, (h - w / 2.39) / 2)    -- in a car it covers the small map
    draw.rect(0, 0, w, bar, { 0, 0, 0, 1 })
    draw.rect(0, h - bar, w, bar, { 0, 0, 0, 1 })
    local big, small = draw.cap_size(cap, "condensed"), draw.cap_size(line, "condensed")
    UI.text(string.format("%.1f", math.max(0, count.left)), w / 2, h - (bar + cap) / 2, { size = big, face = "condensed", capline = true, align = "center", color = count.left <= 10 and look.colors.pink or nil })
    UI.text("Move to end the film", bar / 2, h - (bar + line) / 2, { size = small, face = "condensed", capline = true, color = { 190, 190, 198, 1 } })
end
UI.hud(function()
    if not count or UI.busy() then return end
    local draw, look = UI.draw, UI.look
    local h, cap, line = look.hud.timer_h, look.hud.title_cap, look.hud.line_cap
    if raid.dark or now < raid.black then return draw.rect(0, 0, draw.width(), draw.height(), { 0, 0, 0, 1 }) end
    if raid.on then return raid.frame(draw, look, cap, line) end
    local big, small, pad, sign = draw.cap_size(cap, "condensed"), draw.cap_size(line, "condensed"), 20, h - 16
    local w = 2 * pad + sign + 48 + draw.measure("DETONATION", small, "condensed", 0.8) + draw.measure("00:00", big, "condensed")
    local x, y = UI.anchor("top", w, h)
    local last = count.left <= 10
    draw.rect(x, y, w, h, { 32, 32, 44, 0.85 })
    UI.image("sticky_situation.png", x + pad, y + 8, sign, sign)
    UI.text("DETONATION", x + pad + sign + 16, y + (h - line) / 2, { size = small, face = "condensed", capline = true, tracking = 0.8 })
    UI.text(last and string.format("%.1f", math.ceil(count.left * 10) / 10) or clock(math.ceil(count.left)), x + w - pad, y + (h - cap) / 2,
        { size = big, face = "condensed", capline = true, align = "right", color = last and look.colors.pink or nil })
    if raid.wanted then
        draw.rect(x, y + h + 4, w, line + 28, { 32, 32, 44, 0.85 })
        UI.text("Stop to watch the plane", x + w / 2, y + h + 18, { size = small, face = "condensed", capline = true, align = "center" })
    end
end)

-- Blasts of the game --------------------------------------------------------------------------------
local seen = {}     -- those of the tick before
local blown = {}    -- those whose people are still to be looked for

-- Known limit: every bomb that has an owner counts as the player's.
local function on_blast(x, y, z, by)
    local l = LEVELS[level]
    if l.nuke then
        local function known(list)
            for i, b in ipairs(list) do if (b.x - x) ^ 2 + (b.y - y) ^ 2 < 400 then return i end end
        end
        if count and count.marks and known(count.marks) then return end    -- the plane is on its way already
        local i = known(bombs)
        if not i then
            if known(spent) then return table.remove(spent, known(spent)) end
            i = #bombs + 1
            bombs[i] = { h = NOBODY, x = x, y = y, z = z }
            cover(bombs[i])
        end
        -- While the arm still swings from the throw, or the player aims, the game is faster than this script and sets the bombs off itself
        -- as soon as the button goes down. That is only a small pop, and the nuke comes when the time is up.
        if not count and now < tapped + 1 then return start() end
        bombs[i].hit = by
        return
    end
    for _, f in ipairs(l.fire or {}) do
        slow.wind(f[1], f[3], true)
        puff(f[1], x, y, z, f[2], 0, 0)
        slow.wind(f[1], nil, true)
    end
    if l.boom then sound(l.boom.file, x, y, z, l.boom, away(x, y, z) / 340) end    -- at the speed of sound
    if l.reach then blown[#blown + 1] = { x = x, y = y, z = z, by = by, l = l } end
end
local function reach()    -- the people a blast hits, for two blasts a tick: 25 bombs in a crowd would be too much for one
    for _ = 1, math.min(2, #blown) do
        local o = table.remove(blown, 1)
        local x, y, z, l = o.x, o.y, o.z, o.l
        for _, h in ipairs(World.get_all_peds(512)) do
            local a, b, c = try("ENTITY::GET_ENTITY_COORDS", "h,b->v3", h, true)
            local d = c and math.sqrt((a - x) ^ 2 + (b - y) ^ 2 + (c - z) ^ 2) or 1e9
            if d <= l.reach and not is_dead(h) and try("ENTITY::IS_ENTITY_VISIBLE", "h->b", h) == true and (d < 3 or not wall(h, a, b, c, x, y, z + 0.5)) then
                local u = d / l.reach
                victims[#victims + 1] = { h = h, ox = (a - x) / math.max(d, 1), oy = (b - y) / math.max(d, 1), at = now, push = 22 * (1 - 0.7 * u), damage = math.floor(200 * l.damage * (1 - 0.6 * u)), by = o.by }
            end
        end
    end
end
local function watch_blasts()
    local list = level ~= NORMAL and base and base > 0 and read(base + BLASTS, 256)
    if not list then return end
    local still = {}
    for i = 0, 31 do
        local at = address(list, i * 8)
        if at > 0 then
            still[at] = true
            local b = not seen[at] and now > quiet and #due == 0 and read(at, 0x70)
            if b and buffer.readu32(b, 0) == STICKY then
                on_blast(buffer.readf32(b, 0x60), buffer.readf32(b, 0x64), buffer.readf32(b, 0x68), address(b, 8) > 0 and try("PLAYER::PLAYER_PED_ID", "->h") or NOBODY)
            end
        end
    end
    seen = still
end

-- Menu ----------------------------------------------------------------------------------------------
local function show()
    local ok, b = apply(), bombs[#bombs]
    menu.footer = locked and "Off: for story mode only." or ok and LEVELS[level].about or base == 0 and "Off: made for another game version." or "Waiting for the game to load."
    if not ok or not b or not LEVELS[level].nuke then return end
    places(APART)
    local many = #b.heap    -- those that go off together with the last one
    local km = away(b.x, b.y, b.z) / 1000
    menu.footer = many > 1 and string.format("%d bombs, %.1f km away. Kill for %.0f km.", many, km, grown(many) * HURT / 1000) or string.format("Bomb %.1f km away. Tap to detonate.", km)
end
menu = (function()    -- a function of its own: a script has room for 200 names, and it is full
raid.skip = vise.storage.get("cutscene") == false
local names = {}
for i, l in ipairs(LEVELS) do names[i] = l.name end
local function span(s) return s < 60 and s .. " s" or s % 60 == 0 and s // 60 .. " min" or clock(s) .. " min" end
return UI.menu("Sticky Situation", { UI.choice("Sticky Bombs", names, level, function(_, i)
    level, changed = i, true
    if count and not (count.list and count.left < raid.DROP) then raid.call_off() end    -- a nuke that falls cannot be called back
    vise.storage.set("level", LEVELS[i].name)
    show()
    vise.log("Sticky Situation: " .. LEVELS[i].name .. ", " .. menu.footer)
end), UI.slider("Timer", { min = 1, max = #TIMES, step = 1, value = timer, format = span(TIMES[timer]) }, function(i)
    timer = i
    menu.rows[2].format = span(TIMES[i])    -- the slider moves over the places in TIMES and shows this text
    vise.storage.set("timer", TIMES[i])
end), UI.toggle("Cutscene", not raid.skip, function(on)    -- off: the plane comes all the same, and the player keeps their own view
    raid.skip = not on
    vise.storage.set("cutscene", on)
end) }, { blur = false, on_open = function() show() end })
end)()
UI.open_with(menu, { key = KEY_MENU, pad = PAD_MENU })

local function forget()    -- no nuke goes on, none is on its way, and no bomb lies out
    due, bombs, spent, owners, count = {}, {}, {}, {}, nil
    raid.off()
    blame.stop()
    while #nukes > 0 do finish(1) end
end
-- A script that reloads or stops leaves the game as it was.
local function stop()
    level = NORMAL
    raid.call_off()
    for _, b in ipairs(bombs) do paint(b) end
    if blame.had then blame.cracks(blame.had) end
    forget()
    apply()
    if found then try("ITEMSETS::DESTROY_ITEMSET", "u64->", found) end
end
vise.on_unload(stop)

-- Story mode only. Game build 1.0.2.1 has no multiplayer: there these two always answer no. In a build that has it they can say yes,
-- and then the script stays off until the game starts again. No answer counts as yes.
local function is_story(me)
    local ok, online = pcall(call, "NETWORK::_CAN_ACCESS_MULTIPLAYER", "->b")    -- vise-validate: ignore
    if not ok or online ~= false then return false end
    local ok_p, shared = pcall(call, "NETWORK::NETWORK_GET_ENTITY_IS_NETWORKED", "h->i32", me)    -- vise-validate: ignore
    return ok_p and shared == 0
end

local function step(dt)
    now = now + dt
    raid.run(dt)    -- before the screen is drawn: the film and the black round it must come and go in the same picture
    UI.tick(dt)
    if locked then return end
    watch_bombs(dt)
    watch_blasts()
    reach()
    set_off()
    run_nukes(dt)
    blame.run()
    sweep()
    hit()
    play_sounds()
    wait = wait - dt
    if wait > 0 then return end
    wait = 1
    local me = try("PLAYER::PLAYER_PED_ID", "->h")
    if me and not is_story(me) then
        stop()
        locked = true
        vise.log("Sticky Situation: not story mode, so it is off")
        return
    end
    if try("DLC::GET_IS_LOADING_SCREEN_ACTIVE", "->b") == true then forget() end    -- the player loads a save: there nobody planted a bomb
    -- once a second: the game can load the numbers late, or again
    if apply() and (LEVELS[level].nuke or LEVELS[level].fire) then
        try("STREAMING::REQUEST_NAMED_PTFX_ASSET", "u32->", EFFECTS)
        if #nukes == 0 then pcall(slow.find) end    -- the game may be loading that very moment
        if #nukes == 0 and LEVELS[level].nuke then find_sun() end
    end
end
vise.on_tick(function(dt)
    local ok, why = pcall(step, dt)
    if ok then return end
    raid.off()    -- VISE stops a script that makes a mistake. A film must not stop with it, or the world would stand still for good
    error(why, 0)
end)

vise.log("Sticky Situation 0.9.1: loaded, " .. LEVELS[level].name)
