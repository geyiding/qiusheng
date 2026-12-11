-- ============================================================================
-- Game/AdminAccess.lua · 管理员 TapTap UID 白名单鉴权（Fail-Closed）
-- 仅允许授权开发者账号与显式本地预览参数进入调试控制台；
-- 缺少身份、游客(0)、异常或外测白名单用户一律拒绝，禁止向旧全局回退。
-- ============================================================================

local AdminAccess = {}

-- 已由项目所有者明确指定的开发者账号 UID
local ADMIN_USER_IDS = {
    ["366429660"] = true, -- 开发者账号
    ["51273782"]  = true, -- 开发者账号
    ["126058168"] = true, -- 开发者账号
    ["675344608"] = true, -- 开发者账号
}

local function validId(value)
    if type(value) ~= "string" and type(value) ~= "number" then return nil end
    if type(value) == "number" then
        if value ~= value or value <= 0 or math.floor(value) ~= value then
            return nil
        end
        return string.format("%d", value)
    end
    if not value:match("^[1-9]%d*$") then return nil end
    return value
end

local function hasLocalPreviewFlag()
    local ok, args = pcall(function()
        return type(GetArguments) == "function" and GetArguments() or nil
    end)
    if not ok or type(args) ~= "table" then return false end
    for _, arg in ipairs(args) do
        if arg == "-admin-preview=true" then return true end
    end
    return false
end

function AdminAccess.GetCurrentUserId()
    local _, getter = pcall(function() return rawget(_G, "GetUserId") end)
    if type(getter) == "function" then
        local ok, value = pcall(getter)
        -- 权威新接口存在时（含未登录返回 0），严禁回退读取旧全局字段
        return ok and validId(value) or nil
    end
    local _, cloud = pcall(function() return rawget(_G, "clientCloud") end)
    if cloud ~= nil then
        local ok, value = pcall(function() return cloud.userId end)
        return ok and validId(value) or nil
    end
    local _, comm = pcall(function() return rawget(_G, "common") end)
    if type(comm) == "table" and type(comm.get_user_id) == "function" then
        local ok, value = pcall(comm.get_user_id)
        return ok and validId(value) or nil
    end
    return nil
end

function AdminAccess.IsAdmin()
    local localFlag = hasLocalPreviewFlag()
    local uid = AdminAccess.GetCurrentUserId()
    -- DEBUG-ONLY 诊断
    if not _G.__ADMIN_DIAG_DONE then
        _G.__ADMIN_DIAG_DONE = true
        local hasFn = type(rawget(_G, "GetUserId")) == "function"
        local directUid = "nil"
        if hasFn then
            local ok, v = pcall(_G.GetUserId)
            directUid = ok and tostring(v) or ("ERR:" .. tostring(v))
        end
        local cloudUid = "nil"
        local _, cc = pcall(function() return rawget(_G, "clientCloud") end)
        if cc ~= nil then
            local ok, v = pcall(function() return cc.userId end)
            cloudUid = ok and tostring(v) or ("ERR:" .. tostring(v))
        end
        print(string.format("[ADMIN-DIAG] GetUserId存在=%s 直取=%s | clientCloud.userId=%s | 解析结果=%s | 本地参数=%s",
            tostring(hasFn), directUid, cloudUid, tostring(uid), tostring(localFlag)))
        print("[ADMIN-DIAG] 白名单=" .. table.concat(AdminAccess.GetAdminIds(), ","))
        print("[ADMIN-DIAG] IsAdmin=" .. tostring(uid ~= nil and ADMIN_USER_IDS[uid] == true))
    end
    if localFlag then return true end
    return uid ~= nil and ADMIN_USER_IDS[uid] == true
end

function AdminAccess.GetAdminIds()
    local out = {}
    for k in pairs(ADMIN_USER_IDS) do out[#out + 1] = k end
    table.sort(out)
    return out
end

return AdminAccess
