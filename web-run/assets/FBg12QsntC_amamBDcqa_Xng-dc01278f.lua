-- ============================================================================
-- 海上求生 · 空项目入口
-- 竖屏 (portrait) 配置见 .project/project.json -> taptap_publish.screen_orientation
-- ============================================================================

local UI = require("urhox-libs/UI")

local uiRoot_ = nil

function Start()
    graphics.windowTitle = "海上求生"

    UI.Init({
        theme = "default-dark",
        scale = UI.Scale.DEFAULT,
    })

    uiRoot_ = UI.Panel {
        width = "100%",
        height = "100%",
        justifyContent = "center",
        alignItems = "center",
        children = {
            UI.Label { text = "海上求生", fontSize = 28 },
        },
    }
    UI.SetRoot(uiRoot_)

    print("[海上求生] 空项目启动完成，屏幕方向: portrait")
end

function Stop()
    UI.Shutdown()
end
