-- ============================================================================
-- Game/AdService.lua · 激励视频纯接口桩（无 SDK 依赖）+ 防连点 / 超时看门狗
-- 规范：minigame-ui-spec patterns.md §5.5
-- ============================================================================

local Config = require("Game/Config")
local State = require("Game/State")

local AdService = {
    inFlight = false,
    nextSeq = 0,
    activeReqId = 0,
    elapsed = 0,
    activeOpts = nil,
    LOAD_TIMEOUT = 9.0,
    -- 可选外部注入真机广告实现：function(placementId, cb(res)) -> bool
    provider = nil,
}

local function FinishActive(reqId, result)
    if reqId ~= AdService.activeReqId or not AdService.inFlight then return end
    local opts = AdService.activeOpts
    AdService.inFlight = false
    AdService.activeReqId = 0
    AdService.elapsed = 0
    AdService.activeOpts = nil
    if opts and opts.onRestore then opts.onRestore(result) end
    if result and result.success and opts and opts.onReward then
        opts.onReward(result)
    elseif opts and opts.onFail and (not result or not result.cancelled) then
        opts.onFail(result)
    end
end

function AdService.GetDailyUsed(placement)
    State.EnsureAdLimitsDay()
    local limits = State.data and State.data.adLimits
    return (limits and limits[placement]) or 0
end

function AdService.GetDailyMax(placement)
    local cfg = Config.Ads and Config.Ads[placement]
    return cfg and cfg.dailyLimit or 99
end

function AdService.CanWatch(placement)
    State.EnsureAdLimitsDay()
    return AdService.GetDailyUsed(placement) < AdService.GetDailyMax(placement)
end

function AdService.RecordWatch(placement)
    if not State.data then return end
    State.data.adLimits = State.data.adLimits or {}
    State.data.adLimits[placement] = (State.data.adLimits[placement] or 0) + 1
end

--- 统一激励入口：点击即锁并切换加载态，看门狗 9s 超时自动恢复
function AdService.ShowRewarded(opts)
    opts = opts or {}
    if AdService.inFlight then return false end
    local placement = opts.placement or "revive"
    if not AdService.CanWatch(placement) then
        if opts.onLimit then opts.onLimit() end
        return false
    end
    AdService.nextSeq = AdService.nextSeq + 1
    local reqId = AdService.nextSeq
    AdService.inFlight = true
    AdService.activeReqId = reqId
    AdService.elapsed = 0
    AdService.activeOpts = opts
    if opts.onLoading then opts.onLoading() end

    if type(AdService.provider) == "function" then
        local ok, dispatched = pcall(AdService.provider, placement, function(res)
            if res and res.success then AdService.RecordWatch(placement) end
            FinishActive(reqId, res)
        end)
        if not ok or dispatched == false then
            FinishActive(reqId, { success = false, reason = "provider_rejected" })
            return false
        end
        return true
    end

    -- TODO(SDK): 项目接入正式广告 SDK 后在此替换为异步回调
    AdService.RecordWatch(placement)
    FinishActive(reqId, { success = true, placement = placement })
    return true
end

function AdService.CancelActive(reason)
    if not AdService.inFlight then return end
    FinishActive(AdService.activeReqId, {
        success = false,
        cancelled = true,
        reason = reason or "user_cancel",
    })
end

function AdService.Update(dt)
    if not AdService.inFlight then return end
    local clamped = math.min(math.max(dt or 0, 0), 0.05)
    AdService.elapsed = AdService.elapsed + clamped
    if AdService.elapsed >= AdService.LOAD_TIMEOUT then
        FinishActive(AdService.activeReqId, {
            success = false,
            timeout = true,
            reason = "timeout",
        })
    end
end

return AdService
