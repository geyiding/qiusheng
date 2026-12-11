-- ============================================================================
-- Game/Prefs.lua · 独立偏好文件（音乐/音效/悠闲模式/已读公告），与主存档分离
-- 标题页与任意存档下都能随时静音并立即生效（规范 §8.3 独立偏好文件）。
-- ============================================================================

local cjson = require("cjson")

local Prefs = {}

local FILE_NAME = "prefs.json"

Prefs.data = {
    music = true,
    sfx = true,
    casualMode = false,
    seenUpdateNoteId = "",
}

function Prefs.Load()
    local ok, err = pcall(function()
        if not fileSystem:FileExists(FILE_NAME) then return end
        local f = File(FILE_NAME, FILE_READ)
        if not f:IsOpen() then return end
        local raw = f:ReadString()
        f:Close()
        local okDecode, t = pcall(cjson.decode, raw)
        if okDecode and type(t) == "table" then
            if type(t.music) == "boolean" then Prefs.data.music = t.music end
            if type(t.sfx) == "boolean" then Prefs.data.sfx = t.sfx end
            if type(t.casualMode) == "boolean" then Prefs.data.casualMode = t.casualMode end
            if type(t.seenUpdateNoteId) == "string" then Prefs.data.seenUpdateNoteId = t.seenUpdateNoteId end
        end
    end)
    if not ok then print("[Prefs] load failed:", err) end
    print("[Prefs] music=" .. tostring(Prefs.data.music) .. " sfx=" .. tostring(Prefs.data.sfx))
end

function Prefs.Save()
    local ok, err = pcall(function()
        local f = File(FILE_NAME, FILE_WRITE)
        if f:IsOpen() then
            f:WriteString(cjson.encode(Prefs.data))
            f:Close()
        end
    end)
    if not ok then print("[Prefs] save failed:", err) end
end

function Prefs.Set(key, value)
    if Prefs.data[key] == value then return end
    Prefs.data[key] = value
    Prefs.Save()
end

return Prefs
