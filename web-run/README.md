# 海上求生 · 网页运行版（web-run）

本目录是 UrhoX 引擎的**构建产物快照**，可直接在浏览器里运行，**不需要安装 UrhoX 引擎**。

## 原理

UrhoX 项目构建后会产出一套 Web 资源：

- `index.html` 会从公网 CDN
  `https://tapcode-sce.spark.xd.com/src/web/src/index.min.js`
  加载引擎播放器（JS/WASM）。也就是说**引擎本体由浏览器从云端拉取**，
  本机无需任何引擎、无需编译，只要有浏览器和网络即可运行。
- `assets/` 是本项目打包后的游戏资源，`1.0.0/` 是资源清单（manifest），
  `latest.json` / `1.x.x.json` 是版本索引。

> ⚠️ 需要联网：首次打开会从上面的 CDN 下载引擎。资源总量很小（本目录约 100KB）。

## 运行方式（任选其一）

产物必须通过 **HTTP 服务**访问，直接双击 `index.html`（`file://`）会因浏览器安全策略加载失败。

### 方式 A：Python 内置服务器（无需额外安装）

```bash
cd web-run
python3 -m http.server 8080
# 浏览器打开 http://localhost:8080/
```

### 方式 B：Node

```bash
cd web-run
npx serve .
# 或： npx http-server -p 8080
```

### 方式 C：静态托管

把整个 `web-run/` 目录部署到任意静态网站服务（GitHub Pages、Netlify、Vercel、nginx…），
保证根路径能访问到 `index.html` 即可。

## 排障

- **白屏 / 控制台报 `SharedArrayBuffer is not defined` 或线程相关错误**：
  这是浏览器要求跨域隔离。换用带正确响应头的服务器，例如把方式 A 换成：
  ```bash
  # 需要较新版 Python；给所有响应加上 COOP/COEP 头
  python3 -c "
import http.server, functools, sys
class H(http.server.SimpleHTTPRequestHandler):
    def end_headers(self):
        self.send_header('Cross-Origin-Opener-Policy','same-origin')
        self.send_header('Cross-Origin-Embedder-Policy','require-corp')
        super().end_headers()
http.server.test(HandlerClass=H, port=8080)
"
  ```
  或用 `npx serve` 的 `serve.json` 配置同样的头。
- **CDN 被拦截**：确保能访问 `tapcode-sce.spark.xd.com`。

## 与源码的关系

- 游戏源码在仓库的 `scripts/main.lua`（Lua 5.4）。
- 本目录是它的**构建产物**，改了源码后需回到 TapTap 星火编辑器（SCE）里重新构建，
  再用新的 `dist/` 覆盖本目录，改动才会在网页版生效。
- `__preview-bridge.js` 是编辑器预览用的桥接脚本，独立运行时不影响游戏，可忽略。
