-- ============================================================================
-- Game/Save.lua · M4 双端自动/手动存档、领先比对与换设备防覆盖流程
-- 规范：minigame-ui-spec save-architecture.md
-- ============================================================================

local cjson = require("cjson")
local State = require("Game/State")

local Save = {}

local LOCAL_FILE = "save.json"
local TMP_FILE   = "save.tmp"
local BAK_FILE   = "save.bak"

local CLOUD_HAS  = "qiusheng_has_save"
local CLOUD_META = "qiusheng_save_meta"
local CLOUD_DATA = "qiusheng_save_data"

local LOCAL_INTERVAL = 30
local CLOUD_INTERVAL = 120
local CLOUD_TIMEOUT  = 10.0

Save.status = {
    localSavedAt = 0,
    cloudSavedAt = 0,
    localFailed = false,
    cloudFailed = false,
    saving = false,
    cloudChecked = false,
    hasSave = false,
}

local localTimer_ = 0
local cloudTimer_ = 0
local reqSeq_ = 0
local pendingReq_ = nil
local reqTimeout_ = 0

local function NowTime()
    local ok, t = pcall(function()
        if common and common.get_server_time then
            local st = common.get_server_time()
            if st and st > 0 then return st end
        end
        return os.time()
    end)
    return (ok and t and t > 0) and t or os.time()
end

local function WriteRaw(path, str)
    local f = File(path, FILE_WRITE)
    if not f or not f:IsOpen() then return false end
    f:WriteString(str)
    if f.Flush then f:Flush() end
    f:Close()
    return true
end

local function ReadRaw(path)
    if not fileSystem or not fileSystem:FileExists(path) then return nil end
    local f = File(path, FILE_READ)
    if not f or not f:IsOpen() then return nil end
    local raw = f:ReadString()
    f:Close()
    if not raw or raw == "" then return nil end
    local ok, decoded = pcall(cjson.decode, raw)
    if ok and type(decoded) == "table" then return decoded end
    return nil
end

local function RemoveFile(path)
    pcall(function()
        if fileSystem and fileSystem.Delete and fileSystem:FileExists(path) then
            fileSystem:Delete(path)
        elseif fileSystem and fileSystem:FileExists(path) then
            WriteRaw(path, "")
        end
    end)
end

-- 版本迁移（随 SAVE_VERSION 递增补充）
local Migrate = {
    [1] = function(d)
        d.saveVersion = 2
        return d
    end,
}

local function ApplyMigrations(tbl)
    local v = tonumber(tbl.saveVersion) or 1
    while v < State.SAVE_VERSION do
        local fn = Migrate[v]
        if fn then tbl = fn(tbl) end
        v = v + 1
    end
    tbl.saveVersion = State.SAVE_VERSION
    return tbl
end

local function IsNewer(a, b)
    if not a then return false end
    if not b then return true end
    local ta, tb = tonumber(a.savedAt) or 0, tonumber(b.savedAt) or 0
    if ta ~= tb then return ta > tb end
    local sa, sb = tonumber(a.saveSeq) or 0, tonumber(b.saveSeq) or 0
    if sa ~= sb then return sa > sb end
    local pa = (tonumber(a.level) or 1) * 10000 + (tonumber(a.xp) or 0)
    local pb = (tonumber(b.level) or 1) * 10000 + (tonumber(b.xp) or 0)
    return pa > pb
end

function Save.FormatTime(ts)
    if not ts or ts <= 0 then return "未保存" end
    local ok, s = pcall(os.date, "%m-%d %H:%M:%S", math.floor(ts))
    return (ok and s) or tostring(ts)
end

function Save.PeekLocal()
    local d = ReadRaw(LOCAL_FILE) or ReadRaw(BAK_FILE)
    if d and d.saveVersion then
        d = ApplyMigrations(d)
    end
    return d
end

function Save.SaveLocal(opts)
    opts = opts or {}
    local data = State.Serialize()
    if not opts.keepTimestamp then
        data.savedAt = math.max(NowTime(), tonumber(data.savedAt) or 0)
        data.saveSeq = (tonumber(data.saveSeq) or 0) + 1
    end
    data.saveVersion = State.SAVE_VERSION
    local okEnc, encoded = pcall(cjson.encode, data)
    if not okEnc or not encoded then
        Save.status.localFailed = true
        return false
    end
    -- 原子写：.tmp -> 回读校验 -> .bak -> 正式文件
    if not WriteRaw(TMP_FILE, encoded) then
        Save.status.localFailed = true
        return false
    end
    local verify = ReadRaw(TMP_FILE)
    if not verify then
        Save.status.localFailed = true
        return false
    end
    local prev = ReadRaw(LOCAL_FILE)
    if prev then
        local okPrev, prevStr = pcall(cjson.encode, prev)
        if okPrev and prevStr then WriteRaw(BAK_FILE, prevStr) end
    end
    if not WriteRaw(LOCAL_FILE, encoded) then
        Save.status.localFailed = true
        return false
    end
    Save.status.localFailed = false
    Save.status.localSavedAt = data.savedAt
    Save.status.hasSave = true
    localTimer_ = 0
    return true
end

function Save.IsCloudAvailable()
    local ok, avail = pcall(function()
        return clientCloud ~= nil and (clientCloud.userId == nil or clientCloud.userId ~= 0)
    end)
    return ok and avail == true
end

local function CloudGet(keys, cb)
    local ok, err = pcall(function()
        if clientCloud.BatchGet then
            clientCloud:BatchGet(keys, cb)
        else
            clientCloud:Get(keys[1], cb)
        end
    end)
    if not ok and cb and cb.error then cb.error("dispatch", err) end
end

local function CloudSet(meta, payload, cb)
    local ok, err = pcall(function()
        if clientCloud.BatchSet then
            clientCloud:BatchSet({
                [CLOUD_HAS] = 1,
                [CLOUD_META] = meta,
                [CLOUD_DATA] = payload,
            }, cb)
        else
            clientCloud:Set(CLOUD_DATA, payload, cb)
        end
    end)
    if not ok and cb and cb.error then cb.error("dispatch", err) end
end

function Save.SaveCloud(cb)
    if not Save.IsCloudAvailable() then
        Save.status.cloudFailed = true
        if cb then cb(false) end
        return false
    end
    local data = State.Serialize()
    local meta = {
        savedAt = data.savedAt or NowTime(),
        saveSeq = data.saveSeq or 1,
        level = data.level or 1,
        xp = data.xp or 0,
        version = State.SAVE_VERSION,
    }
    CloudSet(meta, data, {
        ok = function()
            Save.status.cloudFailed = false
            Save.status.cloudSavedAt = meta.savedAt
            cloudTimer_ = 0
            State.Emit("saveStatus")
            if cb then cb(true) end
        end,
        error = function()
            Save.status.cloudFailed = true
            State.Emit("saveStatus")
            if cb then cb(false) end
        end,
        timeout = function()
            Save.status.cloudFailed = true
            State.Emit("saveStatus")
            if cb then cb(false) end
        end,
    })
    return true
end

function Save.ManualSave(cb)
    Save.status.saving = true
    State.Emit("saveStatus")
    local okLocal = Save.SaveLocal()
    if not Save.IsCloudAvailable() then
        Save.status.saving = false
        Save.status.cloudFailed = true
        State.Emit("saveStatus")
        if cb then cb(okLocal, false) end
        return
    end
    Save.SaveCloud(function(okCloud)
        Save.status.saving = false
        State.Emit("saveStatus")
        if cb then cb(okLocal, okCloud) end
    end)
end

function Save.StartupSync(onReady)
    local localData = Save.PeekLocal()
    if localData then
        State.Deserialize(localData)
        Save.status.localSavedAt = localData.savedAt or 0
        Save.status.hasSave = true
    end
    if not Save.IsCloudAvailable() then
        Save.status.cloudChecked = true
        if onReady then onReady(true) end
        return
    end

    reqSeq_ = reqSeq_ + 1
    local mySeq = reqSeq_
    pendingReq_ = {
        seq = mySeq,
        onTimeout = function()
            Save.status.cloudFailed = true
            if not localData then State.Emit("cloudFail") end
            if onReady then onReady(localData ~= nil) end
        end,
    }
    reqTimeout_ = CLOUD_TIMEOUT

    CloudGet({ CLOUD_HAS, CLOUD_META, CLOUD_DATA }, {
        ok = function(vals)
            if not pendingReq_ or pendingReq_.seq ~= mySeq then return end
            pendingReq_ = nil
            Save.status.cloudChecked = true
            local cloudData = vals and (vals[CLOUD_DATA] or vals[CLOUD_META])
            if type(cloudData) == "table" and cloudData.raft then
                cloudData = ApplyMigrations(cloudData)
                Save.status.cloudSavedAt = cloudData.savedAt or 0
                if not localData or IsNewer(cloudData, localData) then
                    State.Deserialize(cloudData)
                    Save.SaveLocal({ keepTimestamp = true })
                end
                Save.status.hasSave = true
            end
            State.Emit("saveStatus")
            if onReady then onReady(true) end
        end,
        error = function()
            if not pendingReq_ or pendingReq_.seq ~= mySeq then return end
            pendingReq_ = nil
            Save.status.cloudFailed = true
            if not localData then State.Emit("cloudFail") end
            State.Emit("saveStatus")
            if onReady then onReady(localData ~= nil) end
        end,
        timeout = function()
            if not pendingReq_ or pendingReq_.seq ~= mySeq then return end
            pendingReq_ = nil
            Save.status.cloudFailed = true
            if not localData then State.Emit("cloudFail") end
            State.Emit("saveStatus")
            if onReady then onReady(localData ~= nil) end
        end,
    })
end

function Save.ResetAll()
    reqSeq_ = reqSeq_ + 1
    pendingReq_ = nil
    reqTimeout_ = 0
    localTimer_ = 0
    cloudTimer_ = 0
    RemoveFile(LOCAL_FILE)
    RemoveFile(TMP_FILE)
    RemoveFile(BAK_FILE)
    State.Reset()
    Save.status.localSavedAt = 0
    Save.status.cloudSavedAt = 0
    Save.status.hasSave = false
    if Save.IsCloudAvailable() then
        local noop = { ok = function() end, error = function() end, timeout = function() end }
        pcall(function()
            if clientCloud.BatchSet then
                clientCloud:BatchSet({ [CLOUD_HAS] = 0, [CLOUD_META] = {}, [CLOUD_DATA] = {} }, noop)
            elseif clientCloud.Set then
                clientCloud:Set(CLOUD_DATA, {}, noop)
            end
        end)
    end
    State.Emit("saveStatus")
end

function Save.Update(dt, active)
    dt = math.min(math.max(dt or 0, 0), 0.05)
    if pendingReq_ then
        reqTimeout_ = reqTimeout_ - dt
        if reqTimeout_ <= 0 then
            local req = pendingReq_
            pendingReq_ = nil
            if req.onTimeout then req.onTimeout() end
        end
    end
    if not active then return end
    localTimer_ = localTimer_ + dt
    cloudTimer_ = cloudTimer_ + dt
    if localTimer_ >= LOCAL_INTERVAL then
        localTimer_ = 0
        Save.SaveLocal()
    end
    if cloudTimer_ >= CLOUD_INTERVAL and Save.status.cloudChecked then
        cloudTimer_ = 0
        Save.SaveCloud()
    end
end

return Save
