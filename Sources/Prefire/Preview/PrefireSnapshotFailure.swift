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
            #if canImport(XCTest) && !os(watchOS)
            if let png = preview(original: original, result: result) {
                XCTContext.runActivity(named: "Compare \(before.lastPathComponent)") { activity in
                    let attachment = XCTAttachment(data: png, uniformTypeIdentifier: "public.png")
                    attachment.name = "Compare \(before.lastPathComponent)"
                    activity.add(attachment)
                }
            }
            #endif
            print("Reference   \(before.absoluteString)\nActual      \(after.absoluteString)")
            let html = page(name: before.lastPathComponent, original: original, result: result)
            try html.write(to: report, atomically: true, encoding: .utf8)
            return "Compare     \(report.absoluteString)"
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

#if canImport(XCTest) && !os(watchOS)
import CoreText
import ImageIO
import XCTest

extension PrefireSnapshotFailure {
    /// Use one scale so a change of device size remains visible. Keep the full-size
    /// originals in SnapshotTesting's existing attachments.
    static func preview(original: Data, result: Data) -> Data? {
        func decode(_ data: Data) -> CGImage? {
            guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
            return CGImageSourceCreateImageAtIndex(source, 0, nil)
        }
        guard let left = decode(original), let right = decode(result) else { return nil }
        let width = CGFloat(max(left.width, right.width))
        let height = CGFloat(max(left.height, right.height))
        let scale = min(1, 1080 / width, 1920 / height)
        let column = max(440, ceil(width * scale))
        let size = CGSize(width: 2 * column + 72, height: ceil(height * scale) + 108)
        guard let canvas = CGContext(
            data: nil, width: Int(size.width), height: Int(size.height),
            bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return nil }
        canvas.setFillColor(red: 0.075, green: 0.085, blue: 0.11, alpha: 1)
        canvas.fill(CGRect(origin: .zero, size: size))
        canvas.interpolationQuality = .high

        func label(_ text: String, x: CGFloat, font: String, points: CGFloat, color: CGColor) {
            let string = NSAttributedString(string: text, attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateWithName(font as CFString, points, nil),
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): color
            ])
            canvas.textPosition = CGPoint(x: x, y: size.height - 54)
            CTLineDraw(CTLineCreateWithAttributedString(string), canvas)
        }
        for (index, image) in [left, right].enumerated() {
            let x = 24 + CGFloat(index) * (column + 24)
            let accent = CGColor(red: 1, green: 0.61, blue: 0.46, alpha: 1)
            label(index == 0 ? "Reference" : "Actual", x: x, font: "HelveticaNeue-Bold",
                  points: 30, color: index == 0 ? CGColor(gray: 1, alpha: 1) : accent)
            label("\(image.width) × \(image.height) px", x: x + column - 182, font: "Menlo",
                  points: 19, color: CGColor(gray: 0.8, alpha: 1))
            let w = CGFloat(image.width) * scale
            let h = CGFloat(image.height) * scale
            canvas.draw(image, in: CGRect(x: x + (column - width * scale) / 2, y: size.height - 84 - h, width: w, height: h))
        }
        let data = NSMutableData()
        guard let image = canvas.makeImage(),
              let destination = CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return data as Data
    }
}
#endif
