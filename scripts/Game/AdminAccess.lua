-- ============================================================================
-- Game/AdminAccess.lua · 管理员 TapTap UID 白名单鉴权（Fail-Closed）
-- 仅允许授权开发者账号与显式本地预览参数进入调试控制台；
-- 缺少身份、游客(0)、异常或外测白名单用户一律拒绝，禁止向旧全局回退。
-- ============================================================================

local AdminAccess = {}

-- 已由项目所有者明确指定的开发者账号 UID
local ADMIN_USER_IDS = {
    ["366429660"]  = true, -- 开发者账号
    ["51273782"]   = true, -- 开发者账号
    ["126058168"]  = true, -- 开发者账号
    ["675344608"]  = true, -- 开发者账号
    ["1790338816"] = true, -- 开发者账号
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
    if _G.__FAKE_UID then return tostring(_G.__FAKE_UID) end  -- DEBUG-ONLY
    -- clientCloud.userId 是文档推荐的同步属性，先读它
    local _, cloud = pcall(function() return rawget(_G, "clientCloud") end)
    if type(cloud) == "table" then
        local ok, value = pcall(function() return cloud.userId end)
        local uid = ok and validId(value) or nil
        if uid then return uid end
    end
    -- 引擎注入的全局函数（不能用 rawget，它取不到引擎注入的函数）
    local getter = rawget(_G, "GetUserId")
    if type(getter) ~= "function" then
        local ok, fn = pcall(function() return GetUserId end)
        getter = ok and fn or nil
    end
    if type(getter) == "function" then
        local ok, value = pcall(getter)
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
    if hasLocalPreviewFlag() then return true end
    local uid = AdminAccess.GetCurrentUserId()
    return uid ~= nil and ADMIN_USER_IDS[uid] == true
end

function AdminAccess.GetAdminIds()
    local out = {}
    for k in pairs(ADMIN_USER_IDS) do out[#out + 1] = k end
    table.sort(out)
    return out
end

return AdminAccess
