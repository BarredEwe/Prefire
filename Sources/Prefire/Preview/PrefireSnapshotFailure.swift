import Foundation

/// Formats the exact pair supplied by SnapshotTesting's image diff tool.
public enum PrefireSnapshotFailure {
    public static func comparison(reference: String, actual: String) -> String {
        let before = URL(fileURLWithPath: reference)
        let after = URL(fileURLWithPath: actual)
        let report = after.appendingPathExtension("html")
        do {
            let original = try Data(contentsOf: before)
            let result = try Data(contentsOf: after)
            let html = page(name: before.lastPathComponent, original: original, result: result)
            try html.write(to: report, atomically: true, encoding: .utf8)
            return """
            Compare     \(report.absoluteString)
            Reference   \(before.absoluteString)
            Actual      \(after.absoluteString)
            """
        } catch {
            return "Prefire could not create the comparison: \(error.localizedDescription)"
        }
    }

    private static func page(name: String, original: Data, result: Data) -> String {
        let title = name.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
        return #"""
        <!doctype html>
        <html lang="en"><meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <title>\#(title) · Prefire</title>
        <style>
        * {box-sizing:border-box}
        body {margin:0;background:#111318;color:#fafafa;font:15px system-ui}
        main {max-width:1120px;margin:auto;padding:clamp(16px,4vw,48px)}
        header,nav,footer {display:flex;align-items:center;justify-content:space-between;gap:12px;flex-wrap:wrap}
        strong {color:#ff9774;letter-spacing:.08em;font-size:13px}
        header>div {min-width:0}
        h1 {font-size:clamp(20px,3vw,32px);letter-spacing:-.03em;overflow-wrap:anywhere;margin:8px 0}
        nav {background:#08090c;padding:4px;border-radius:12px;gap:2px}
        button {font:inherit;font-weight:550;border:none;color:#b8bfcc;background:none;border-radius:9px;
          padding:10px 14px;cursor:pointer;transition:background .18s,color .18s}
        button:hover {color:white}
        [aria-pressed=true] {background:#363b46;color:white}
        section {margin:24px 0 16px;padding:24px 12px;border:1px solid #363943;border-radius:18px;
          background:radial-gradient(#393c44 1px, transparent 1px) 0 0/14px 14px,#1c1f26;display:grid;place-items:center}
        figure {position:relative;margin:0;max-width:100%;isolation:isolate;--cut:50%}
        figure div {position:absolute;inset:0}
        img {position:absolute;inset:0;max-width:100%;max-height:100%;user-select:none;pointer-events:none}
        #right {clip-path:inset(0 0 0 var(--cut))}
        #left {clip-path:inset(0 calc(100% - var(--cut)) 0 0)}
        i {position:absolute;top:0;bottom:0;left:var(--cut);width:2px;background:#ff976e;transform:translateX(-50%)}
        i:after {content:"‹  ›";position:absolute;top:50%;left:50%;transform:translate(-50%,-50%);width:36px;
          text-align:center;line-height:36px;border-radius:50%;background:#ff976e;color:#221911;font:bold 20px/36px system-ui}
        input {position:absolute;top:50%;transform:translateY(-50%);left:0;margin:0;width:100%;height:max(44px,100%);opacity:0;cursor:ew-resize}
        figure:focus-within,button:focus-visible {outline:3px solid #ff976e;outline-offset:4px}
        footer,p {color:#b8bfcc;font-size:14px}
        p {text-align:center}
        @media(prefers-reduced-motion:no-preference) {
          .moving div {transition:clip-path .32s ease}
          .moving i {transition:left .32s ease}
        }
        </style>
        <main>
        <header><div><strong>PREFIRE / SNAPSHOT</strong><h1>\#(title)</h1></div>
        <nav aria-label="Comparison mode">
        <button data-pos="100">Reference</button><button data-pos="50">Split</button><button data-pos="0">Actual</button>
        </nav></header>
        <section><figure>
        <div id="left"><img alt="Reference" src="data:image/png;base64,\#(original.base64EncodedString())"></div>
        <div id="right"><img alt="Actual" src="data:image/png;base64,\#(result.base64EncodedString())"></div>
        <i aria-hidden="true"></i>
        <input type="range" aria-label="Reference visibility" value="50">
        </figure></section>
        <footer><span></span><span></span></footer>
        <p>Drag across the image or use the arrow keys to compare.</p>
        </main>
        <script>
        const frame = document.querySelector('figure'), slider = document.querySelector('input');
        const buttons = document.querySelectorAll('button'), images = [...document.images];
        function show(position, animate) {
          slider.value = position;
          frame.classList.toggle('moving', animate);
          frame.style.setProperty('--cut', position + '%');
          frame.querySelector('i').hidden = position == 0 || position == 100;
          buttons.forEach(b => b.setAttribute('aria-pressed',
            b.dataset.pos == 50 ? position > 0 && position < 100 : b.dataset.pos == position));
        }
        buttons.forEach(b => b.onclick = () => show(b.dataset.pos, true));
        slider.oninput = () => show(slider.value, false);
        show(50, false);
        function layout() {
          const width = Math.max(...images.map(im => im.naturalWidth));
          const height = Math.max(...images.map(im => im.naturalHeight));
          const scale = Math.min(1, (frame.parentElement.clientWidth - 24) / width, innerHeight * .62 / height);
          frame.style.width = width * scale + 'px';
          frame.style.height = height * scale + 'px';
          images.forEach((im, index) => {
            im.style.width = im.naturalWidth * scale + 'px';
            document.querySelectorAll('footer span')[index].textContent =
              im.alt + ' · ' + im.naturalWidth + ' × ' + im.naturalHeight;
          });
        }
        window.onload = window.onresize = layout;
        </script></html>
        """#
    }
}
