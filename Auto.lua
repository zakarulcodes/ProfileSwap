-- Auto mode: which profile is picked for this character and resolution, and the
-- characters ProfileSwap knows about.
local _, ns = ...

-- A profile is automatic in one of three ways, each claimed by one profile only:
--   characters + resolution   p.autoChars, p.autoRes
--   characters                p.autoChars
--   resolution                DB.autoByRes[res]
-- Picked in that order.
function ns.AutoProfileID(res)
    local db, guid = ns.DB(), UnitGUID("player")
    local anyResolution
    for id, p in pairs(db.profiles) do
        if p.autoChars and p.characters[guid] then
            if not p.autoRes then
                anyResolution = id
            elseif p.resolution == res then
                return id
            end
        end
    end
    return anyResolution or db.autoByRes[res]
end

-- Returns useResolution, useCharacters (the two "Automatic" boxes of the editor).
function ns.AutoFlags(p)
    if not p then return false, false end
    if p.autoChars then return p.autoRes == true, true end
    return p.resolution ~= nil and ns.DB().autoByRes[p.resolution] == p.id, false
end

function ns.IsAutoProfile(p)
    local useRes, useChars = ns.AutoFlags(p)
    return useRes or useChars
end

-- p lost its last character. Only the character filter goes: an automatic
-- resolution stays, unless another profile already has it.
local function DropCharacterFilter(p)
    local db = ns.DB()
    local useRes = p.autoRes
    p.autoChars, p.autoRes = nil, nil
    local holder = useRes and ns.GetProfile(db.autoByRes[p.resolution])
    if useRes and not holder then
        db.autoByRes[p.resolution] = p.id
        ns.Print("'" .. p.name .. "' has no characters left: now automatic for any character at " .. p.resolution .. ".")
    elseif holder then
        ns.Print("'" .. p.name .. "' has no characters left and is no longer automatic ('" .. holder.name .. "' already is for " .. p.resolution .. ").")
    else
        ns.Print("'" .. p.name .. "' has no characters left and is no longer automatic.")
    end
end

-- Stores how p is picked automatically and takes that claim from other profiles.
-- p.resolution and p.characters must be set already.
function ns.SetAuto(p, useRes, useChars)
    local db = ns.DB()
    local res = p.resolution
    for r, id in pairs(db.autoByRes) do
        if id == p.id then db.autoByRes[r] = nil end
    end
    p.autoChars = useChars or nil
    p.autoRes = (useChars and useRes) or nil

    if not useChars then
        if not useRes then return end
        local old = ns.GetProfile(db.autoByRes[res])
        db.autoByRes[res] = p.id
        if old then ns.Print("'" .. old.name .. "' is no longer automatic for " .. res .. ".") end
        return
    end

    for _, other in pairs(db.profiles) do
        if other ~= p and other.autoChars and other.autoRes == p.autoRes and (not useRes or other.resolution == res) then
            local lost = {}
            for guid in pairs(p.characters) do
                if other.characters[guid] then
                    other.characters[guid] = nil
                    lost[guid] = true
                end
            end
            if next(lost) then
                ns.Print(ns.CharacterNames(lost) .. " moved from '" .. other.name .. "' to '" .. p.name .. "'.")
                if not next(other.characters) then DropCharacterFilter(other) end
            end
        end
    end
end

---------------------------------------------------------------------------
-- Characters: an addon cannot list the account's characters, so each one is
-- remembered when it logs in.
---------------------------------------------------------------------------

function ns.RememberCharacter()
    local _, class = UnitClass("player")
    -- Forever characters have a surname, which UnitName returns where other
    -- clients return the realm.
    local name, surname = UnitName("player")
    if surname and surname ~= "" then name = name .. " " .. surname end
    ns.DB().characters[UnitGUID("player")] = { name = name, realm = GetRealmName(), class = class }
end

-- Class-coloured name, with the realm only when a character on another realm
-- shares the name.
function ns.CharacterLabel(guid)
    local characters = ns.DB().characters
    local c = characters[guid]
    if not c then return "Unknown" end
    local name = c.name
    for _, other in pairs(characters) do
        if c.realm ~= "" and other.name == c.name and other.realm ~= c.realm then
            name = name .. "-" .. c.realm
            break
        end
    end
    local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[c.class]
    if color and color.colorStr then return "|c" .. color.colorStr .. name .. "|r" end
    return name
end

-- GUIDs of a { [guid] = true } set, or of all known characters, sorted by name.
function ns.SortedCharacters(set)
    local characters = ns.DB().characters
    local list = {}
    for guid in pairs(set or characters) do list[#list + 1] = guid end
    local function key(guid)
        local c = characters[guid]
        return c and (c.name .. "-" .. c.realm):lower() or guid
    end
    table.sort(list, function(a, b) return key(a) < key(b) end)
    return list
end

-- "A, B, C +2", or nil for an empty set. max limits the names shown.
function ns.CharacterNames(set, max)
    local names = {}
    for _, guid in ipairs(ns.SortedCharacters(set or {})) do names[#names + 1] = ns.CharacterLabel(guid) end
    if #names == 0 then return nil end
    if max and #names > max then
        return table.concat(names, ", ", 1, max) .. " +" .. (#names - max)
    end
    return table.concat(names, ", ")
end
