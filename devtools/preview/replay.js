// devtools/preview/replay.js · 用 Chromium 的 Canvas2D 回放 NanoVG 调用列表并截图
// 用法：node devtools/preview/replay.js in.json out.png [scale]
// 仅用于开发时看效果，近似 NanoVG（抗锯齿/盒状渐变/字体与真机略有差异）。
const fs = require('fs');
const { chromium } = require('playwright');

const [, , input, output, scaleArg, modeArg] = process.argv;
const pixel = modeArg === 'pixel';
const data = JSON.parse(fs.readFileSync(input, 'utf8'));
const scale = Number(scaleArg || 2);

const replayer = function (data) {
  const cv = document.createElement('canvas');
  const PIX = window.__pixel;
  const S = PIX ? 4 : window.__scale;   // 像素模式：4×4 超采样后取像素中心点 = 无抗锯齿光栅化
  cv.width = data.w * S; cv.height = data.h * S;
  cv.style.width = data.w + 'px'; cv.style.height = data.h + 'px';
  document.body.style.margin = '0';
  document.body.appendChild(cv);
  const g = cv.getContext('2d');
  g.scale(S, S);
  const col = (c) => `rgba(${c.c[0]},${c.c[1]},${c.c[2]},${(c.c[3] / 255).toFixed(4)})`;
  let fill = 'black', stroke = 'black', alpha = 1, hasHole = false;
  let fontSize = 16, fontFace = 'sans-serif', align = 1 | 64;
  const stack = [];
  const paint = (p) => {
    const a = p.args;
    if (p.paint === 'nvgLinearGradient') {
      const gr = g.createLinearGradient(a[0], a[1], a[2], a[3]);
      gr.addColorStop(0, col(a[4])); gr.addColorStop(1, col(a[5])); return gr;
    }
    if (p.paint === 'nvgRadialGradient') {
      const gr = g.createRadialGradient(a[0], a[1], a[2], a[0], a[1], a[3]);
      gr.addColorStop(0, col(a[4])); gr.addColorStop(1, col(a[5])); return gr;
    }
    // nvgBoxGradient(x,y,w,h,r,f,icol,ocol)：近似为径向
    const cx = a[0] + a[2] / 2, cy = a[1] + a[3] / 2;
    const r0 = Math.max(0, Math.min(a[2], a[3]) / 2 - a[5] / 2);
    const r1 = Math.max(a[2], a[3]) / 2 + a[5] / 2;
    const gr = g.createRadialGradient(cx, cy, r0, cx, cy, Math.max(r0 + 0.1, r1));
    gr.addColorStop(0, col(a[6])); gr.addColorStop(1, col(a[7])); return gr;
  };
  for (const [name, a] of data.calls) {
    switch (name) {
      case 'nvgBeginPath': g.beginPath(); hasHole = false; break;
      case 'nvgClosePath': g.closePath(); break;
      case 'nvgMoveTo': g.moveTo(a[0], a[1]); break;
      case 'nvgLineTo': g.lineTo(a[0], a[1]); break;
      case 'nvgBezierTo': g.bezierCurveTo(a[0], a[1], a[2], a[3], a[4], a[5]); break;
      case 'nvgQuadTo': g.quadraticCurveTo(a[0], a[1], a[2], a[3]); break;
      case 'nvgArc': g.arc(a[0], a[1], a[2], a[3], a[4], a[5] === 1); break;
      case 'nvgRect': g.rect(a[0], a[1], a[2], a[3]); break;
      case 'nvgRoundedRect': g.roundRect(a[0], a[1], a[2], a[3], Math.max(0, Math.min(a[4], Math.abs(a[2]) / 2, Math.abs(a[3]) / 2))); break;
      case 'nvgCircle': g.moveTo(a[0] + a[2], a[1]); g.arc(a[0], a[1], a[2], 0, Math.PI * 2); break;
      case 'nvgEllipse': g.moveTo(a[0] + a[2], a[1]); g.ellipse(a[0], a[1], a[2], a[3], 0, 0, Math.PI * 2); break;
      case 'nvgPathWinding': if (a[0] === 2) hasHole = true; break;
      case 'nvgFillColor': fill = col(a[0]); break;
      case 'nvgStrokeColor': stroke = col(a[0]); break;
      case 'nvgFillPaint': fill = paint(a[0]); break;
      case 'nvgStrokePaint': stroke = paint(a[0]); break;
      case 'nvgFill': g.globalAlpha = alpha; g.fillStyle = fill; g.fill(hasHole ? 'evenodd' : 'nonzero'); break;
      case 'nvgStroke': g.globalAlpha = alpha; g.strokeStyle = stroke; g.stroke(); break;
      case 'nvgStrokeWidth': g.lineWidth = a[0]; break;
      case 'nvgLineCap': g.lineCap = a[0] === 1 ? 'round' : a[0] === 2 ? 'square' : 'butt'; break;
      case 'nvgLineJoin': g.lineJoin = a[0] === 1 ? 'round' : a[0] === 3 ? 'bevel' : 'miter'; break;
      case 'nvgGlobalAlpha': alpha = a[0]; break;
      case 'nvgSave': g.save(); stack.push([fill, stroke, alpha, fontSize, fontFace, align]); break;
      case 'nvgRestore': g.restore(); [fill, stroke, alpha, fontSize, fontFace, align] = stack.pop() || [fill, stroke, 1, fontSize, fontFace, align]; break;
      case 'nvgResetTransform': g.setTransform(S, 0, 0, S, 0, 0); break;
      case 'nvgTranslate': g.translate(a[0], a[1]); break;
      case 'nvgRotate': g.rotate(a[0]); break;
      case 'nvgScale': g.scale(a[0], a[1]); break;
      case 'nvgSkewX': g.transform(1, 0, Math.tan(a[0]), 1, 0, 0); break;
      case 'nvgScissor': g.beginPath(); g.rect(a[0], a[1], a[2], a[3]); g.clip(); g.beginPath(); break;
      case 'nvgFontSize': fontSize = a[0]; break;
      case 'nvgFontFace': fontFace = a[0]; break;
      case 'nvgTextAlign': align = a[0]; break;
      case 'nvgText': {
        g.globalAlpha = alpha; g.fillStyle = fill;
        g.font = `${/bold/i.test(fontFace) ? 'bold ' : ''}${fontSize}px "Noto Sans CJK SC", sans-serif`;
        g.textAlign = align & 2 ? 'center' : align & 4 ? 'right' : 'left';
        g.textBaseline = align & 16 ? 'middle' : align & 8 ? 'top' : align & 32 ? 'bottom' : 'alphabetic';
        g.fillText(a[2], a[0], a[1]);
        break;
      }
      default: break;
    }
  }
};

(async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: data.w, height: data.h }, deviceScaleFactor: 1 });
  await page.setContent('<html><body></body></html>');
  await page.evaluate(([s, p]) => { window.__scale = s; window.__pixel = p; }, [scale, pixel]);
  await page.evaluate(replayer, data);
  if (pixel) {
    // 取每个 4×4 块的中心采样 → 低分辨率硬边像素图 → 最近邻放大 scale 倍
    await page.evaluate((k) => {
      const src = document.querySelector('canvas');
      const w = src.width / 4, h = src.height / 4;
      const sd = src.getContext('2d').getImageData(0, 0, src.width, src.height).data;
      const out = document.createElement('canvas');
      out.width = w * k; out.height = h * k;
      const og = out.getContext('2d');
      const od = og.createImageData(w * k, h * k);
      for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
        const si = ((y * 4 + 2) * src.width + (x * 4 + 2)) * 4;
        for (let dy = 0; dy < k; dy++) for (let dx = 0; dx < k; dx++) {
          const oi = ((y * k + dy) * w * k + (x * k + dx)) * 4;
          od.data[oi] = sd[si]; od.data[oi + 1] = sd[si + 1]; od.data[oi + 2] = sd[si + 2]; od.data[oi + 3] = 255;
        }
      }
      og.putImageData(od, 0, 0);
      src.remove(); document.body.appendChild(out);
    }, scale);
  }
  const el = await page.$('canvas');
  const buf = await page.evaluate(() => document.querySelector('canvas').toDataURL('image/png'));
  fs.writeFileSync(output, Buffer.from(buf.split(',')[1], 'base64'));
  await browser.close();
  console.log('wrote', output);
})();
