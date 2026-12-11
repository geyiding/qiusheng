(function () {
  if (window.__taptapPreviewBridgeInstalled) return;
  window.__taptapPreviewBridgeInstalled = true;

  var MAX_LOGS = 2000;
  var TRUNC = 2000;
  var STACK_TRUNC = 4096;
  var buffer = [];
  var recording = false;
  var startedAt = 0;
  var bridge = document.currentScript;
  var buildId = (bridge && bridge.dataset && bridge.dataset.buildId) || "";
  var parentOrigin = getReferrerOrigin();
  var pendingCapsuleMenuVisible = null;
  var capsuleSyncTimer = null;
  var capsuleSyncAttempts = 0;

  function getReferrerOrigin() {
    try {
      return document.referrer ? new URL(document.referrer).origin : "";
    } catch (_) {
      return "";
    }
  }

  function isUsableOrigin(origin) {
    return typeof origin === "string" && origin !== "" && origin !== "null";
  }

  function isTrustedParentMessage(event) {
    if (event.source !== parent) return false;
    if (parentOrigin && event.origin !== parentOrigin) return false;
    if (!parentOrigin && isUsableOrigin(event.origin)) parentOrigin = event.origin;
    return true;
  }

  function formatValue(value) {
    if (typeof value === "string") return value;
    if (typeof value === "undefined") return "undefined";
    if (value === null) return "null";
    if (value instanceof Error) return value.stack || value.message;
    if (typeof value === "number" || typeof value === "boolean" || typeof value === "bigint") {
      return String(value);
    }
    try {
      return JSON.stringify(value);
    } catch (_) {
      return String(value);
    }
  }

  function inferSource(stack) {
    return /tapcode-sce\.spark\.xd\.com|spark\.xd\.com/.test(String(stack || "")) ? "sdk" : "game";
  }

  function emit(level, args, stack) {
    // Without a parent origin there is no consumer; skip buffering too.
    if (!recording || !parentOrigin) return;
    var text = Array.prototype.map.call(args, formatValue).join(" ").slice(0, TRUNC);
    var entry = {
      t: Date.now() - startedAt,
      level: level,
      source: inferSource(stack),
      text: text
    };
    if (stack) entry.stack = String(stack).slice(0, STACK_TRUNC);
    buffer.push(entry);
    if (buffer.length > MAX_LOGS) buffer.shift();
    parent.postMessage({ type: "preview-log", entry: entry }, parentOrigin);
  }

  ["log", "info", "warn", "error", "debug"].forEach(function (level) {
    var original = console[level];
    if (typeof original !== "function") return;
    console[level] = function () {
      var stack = level === "warn" || level === "error" ? new Error().stack : "";
      original.apply(console, arguments);
      emit(level, arguments, stack);
    };
  });

  window.addEventListener("error", function (event) {
    var message = String(event.message || "Error");
    var location = event.filename ? " @ " + event.filename + ":" + event.lineno + ":" + event.colno : "";
    var stack = event.error && event.error.stack ? event.error.stack : "";
    emit("error", [message + location], stack);
  });

  window.addEventListener("unhandledrejection", function (event) {
    var reason = event.reason || {};
    var message = reason && reason.message ? reason.message : reason;
    var stack = reason && reason.stack ? reason.stack : "";
    emit("error", ["UnhandledRejection: " + formatValue(message)], stack);
  });

  var readySent = false;
  function sendReady() {
    if (readySent || !parentOrigin || parent === window) return;
    readySent = true;
    parent.postMessage({ type: "preview-ready", data: { build_id: buildId } }, parentOrigin);
  }

  function syncCapsuleMenuVisibility() {
    if (typeof pendingCapsuleMenuVisible !== "boolean") return;
    // The loader's origin allowlist can lag local *.lanip.dev hosts; this bridge already pins the exact parent.
    var setter = window.UrhoX && window.UrhoX.setNativeExitMenuVisible;
    if (typeof setter === "function") {
      setter(pendingCapsuleMenuVisible);
      pendingCapsuleMenuVisible = null;
      capsuleSyncAttempts = 0;
      capsuleSyncTimer = null;
      return;
    }
    if (capsuleSyncTimer || capsuleSyncAttempts >= 100) return;
    capsuleSyncAttempts++;
    capsuleSyncTimer = setTimeout(function () {
      capsuleSyncTimer = null;
      syncCapsuleMenuVisibility();
    }, 50);
  }

  function requestCapsuleMenuVisibility(visible) {
    pendingCapsuleMenuVisible = visible;
    capsuleSyncAttempts = 0;
    syncCapsuleMenuVisibility();
  }

  // The loader gates screenshot-request on its own origin allowlist, which does not
  // include every host that can embed a preview (local *.lanip.dev hosts, custom domains).
  // Capture here instead whenever the loader would reject the request, so the publish
  // flow keeps working outside the production origins.
  function loaderAcceptsScreenshot(origin) {
    var loaderBridge = window.UrhoXBridge;
    return !!(
      loaderBridge &&
      typeof loaderBridge.isValidOrigin === "function" &&
      loaderBridge.isValidOrigin(origin)
    );
  }

  function captureCanvas() {
    try {
      var canvas = document.getElementById("canvas");
      if (!canvas) return { success: false, error: "Canvas element not found" };
      if (!canvas.width || !canvas.height) return { success: false, error: "Canvas has no valid size" };
      var dataUrl = canvas.toDataURL("image/png");
      if (!dataUrl || dataUrl === "data:,") {
        return { success: false, error: "Failed to export canvas: empty result" };
      }
      return { success: true, data: dataUrl };
    } catch (error) {
      return { success: false, error: (error && error.message) || "Unknown error during capture" };
    }
  }

  function replyScreenshot(origin) {
    var replyOrigin = isUsableOrigin(parentOrigin) ? parentOrigin : origin;
    if (!isUsableOrigin(replyOrigin) || parent === window) return;
    function send() {
      var result = captureCanvas();
      try {
        parent.postMessage(
          {
            type: "screenshot-response",
            success: result.success,
            data: result.data,
            error: result.error
          },
          replyOrigin
        );
      } catch (_) {
        // Invalid target origin (opaque "null") — nothing else we can do here.
      }
    }
    // Capture after the next frame so the canvas holds the frame the user is looking at.
    // Hidden/throttled frames may never run rAF, so race it against a short timer and reply once.
    var sent = false;
    function sendOnce() {
      if (sent) return;
      sent = true;
      send();
    }
    var hasFrameCallback = typeof requestAnimationFrame === "function";
    if (hasFrameCallback) requestAnimationFrame(sendOnce);
    setTimeout(sendOnce, hasFrameCallback ? 120 : 0);
  }

  window.addEventListener("message", function (event) {
    if (!isTrustedParentMessage(event)) return;
    // parentOrigin may have just been learned from this message (referrer unavailable)
    sendReady();
    var data = event.data || {};
    if (data.type === "recording-request-start") {
      buffer.length = 0;
      startedAt = Date.now();
      recording = true;
    } else if (data.type === "recording-request-stop" || data.type === "recording-request-cancel") {
      recording = false;
    } else if (data.type === "capsule-menu-set-visible") {
      requestCapsuleMenuVisibility(!!(data.data && data.data.visible));
    } else if (data.type === "screenshot-request") {
      if (!loaderAcceptsScreenshot(event.origin)) replyScreenshot(event.origin);
    }
  });

  // Proxy clipboard.writeText to the parent frame (PreviewPanel), which has
  // higher clipboard permission in restricted WebView environments like Codex.
  (function patchClipboard() {
    var clipboard = navigator.clipboard;
    if (!clipboard) {
      clipboard = {};
      try {
        Object.defineProperty(navigator, "clipboard", {
          configurable: true,
          enumerable: true,
          value: clipboard
        });
      } catch (_) {
        return;
      }
    }

    var nativeWrite = typeof clipboard.writeText === "function" ? clipboard.writeText.bind(clipboard) : null;
    var reqCounter = 0;

    function proxyToParent(text) {
      if (!parentOrigin || parent === window) {
        return Promise.reject(new Error("clipboard write failed"));
      }
      var reqId = String(++reqCounter);
      return new Promise(function (resolve, reject) {
        var timer;
        function handler(event) {
          if (!isTrustedParentMessage(event)) return;
          var d = event.data || {};
          if (d.type !== "clipboard-write-response" || d.reqId !== reqId) return;
          clearTimeout(timer);
          window.removeEventListener("message", handler);
          if (d.success) resolve();
          else reject(new Error(d.error || "clipboard write failed"));
        }
        window.addEventListener("message", handler);
        timer = setTimeout(function () {
          window.removeEventListener("message", handler);
          reject(new Error("clipboard bridge timeout"));
        }, 3000);
        parent.postMessage({ type: "clipboard-write-request", text: String(text), reqId: reqId }, parentOrigin);
      });
    }

    var patchedWriteText = function (text) {
      if (!nativeWrite) return proxyToParent(text);
      return nativeWrite(text).catch(function () { return proxyToParent(text); });
    };

    try {
      clipboard.writeText = patchedWriteText;
    } catch (_) {}
    if (clipboard.writeText !== patchedWriteText) {
      try {
        Object.defineProperty(clipboard, "writeText", {
          configurable: true,
          value: patchedWriteText
        });
      } catch (_) {}
    }
  })();

  sendReady();
})();
