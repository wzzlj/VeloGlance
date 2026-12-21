// [INPUT]: 依赖 tools/fonts/Barlow-Bold.ttf 与 macOS CoreGraphics/CoreText/ImageIO 框架
// [OUTPUT]: 生成 4 档分辨率（Edge 540/840、1040、550/850、1050/1060）各 10 套 7.5° 零裁切等宽数字斜体 Barlow Bold BMFont（含 0.80x 缩窄 FontWorkout）与 4 档高清启动图标
// [POS]: connectiq/tools 的多分辨率字体与图标离线构建脚本，供资源更新时执行
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

import Foundation
import CoreGraphics
import CoreText
import ImageIO
import UniformTypeIdentifiers

// Generates 4 resolution tiers of 7.5-deg zero-clip motorsport Bold-Italic Barlow BMFonts
// (S: 246x322, M: 282x470, L: 420x600, XL: 480x800) plus exact-size launcher icons (40/56/62/68 px).
// Enforces Garmin CIQ invariant: xoffset >= 0 && (xoffset + width) <= xadvance on 100% of glyphs.
struct FontSpec {
    let id: String
    let name: String
    let targetCapPx: Int
    let chars: String
    let extraTracking: Int
    let slantDeg: Double
    let slashWidth: Double
    let tabularDigits: Bool
    let scaleX: Double

    init(
        id: String,
        name: String,
        targetCapPx: Int,
        chars: String,
        extraTracking: Int,
        slantDeg: Double,
        slashWidth: Double,
        tabularDigits: Bool,
        scaleX: Double = 1.0
    ) {
        self.id = id
        self.name = name
        self.targetCapPx = targetCapPx
        self.chars = chars
        self.extraTracking = extraTracking
        self.slantDeg = slantDeg
        self.slashWidth = slashWidth
        self.tabularDigits = tabularDigits
        self.scaleX = scaleX
    }
}

struct TierSpec {
    let dirName: String
    let writeTierXml: Bool
    let specs: [FontSpec]
}

struct RenderedGlyph {
    let char: Character
    let codePoint: UInt32
    let inkX: Int
    let inkY: Int
    let inkW: Int
    let inkH: Int
    let pixels: [UInt8]
    let rawAdvance: Int
    let drawOriginX: Int
}

func loadFont(url: URL, size: CGFloat, slantDeg: Double, scaleX: Double = 1.0) -> CTFont {
    guard let descs = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor],
          let desc = descs.first else {
        fatalError("Failed to load font descriptor from \(url.path)")
    }
    if abs(slantDeg) > 0.01 || abs(scaleX - 1.0) > 0.001 {
        let tanSlant = CGFloat(tan(slantDeg * Double.pi / 180.0))
        var matrix = CGAffineTransform(a: CGFloat(scaleX), b: 0.0, c: tanSlant, d: 1.0, tx: 0.0, ty: 0.0)
        return CTFontCreateWithFontDescriptor(desc, size, &matrix)
    }
    return CTFontCreateWithFontDescriptor(desc, size, nil)
}

func rasterizeHairlineSlash(targetCapPx: Int, slashWidth: Double, canvasW: Int, canvasH: Int, baselineY: Int) -> RenderedGlyph {
    let originX = 28
    let colorSpace = CGColorSpaceCreateDeviceGray()
    var buffer = [UInt8](repeating: 0, count: canvasW * canvasH)
    let slashH = max(9.0, Double(targetCapPx) - ((targetCapPx >= 30) ? 2.0 : 1.0))
    let leanX = max(3.5, slashH * 0.30)

    buffer.withUnsafeMutableBytes { ptr in
        guard let ctx = CGContext(
            data: ptr.baseAddress,
            width: canvasW,
            height: canvasH,
            bitsPerComponent: 8,
            bytesPerRow: canvasW,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { fatalError("Failed to create CGContext") }
        ctx.setFillColor(gray: 0.0, alpha: 1.0)
        ctx.fill(CGRect(x: 0, y: 0, width: canvasW, height: canvasH))
        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)
        ctx.setStrokeColor(gray: 1.0, alpha: 1.0)
        ctx.setLineWidth(CGFloat(slashWidth))
        ctx.setLineCap(.round)
        let cgBaseY = Double(canvasH - baselineY)
        ctx.move(to: CGPoint(x: Double(originX) + 2.0, y: cgBaseY + 1.0))
        ctx.addLine(to: CGPoint(x: Double(originX) + 2.0 + leanX, y: cgBaseY + slashH))
        ctx.strokePath()
    }

    // Gentle MIP AA threshold preserves silky 1.0-1.4px diagonal hairlines without breaks
    for i in 0..<buffer.count {
        let v = buffer[i]
        if v < 28 {
            buffer[i] = 0
        } else if v > 210 {
            buffer[i] = 255
        } else {
            let norm = Double(v - 28) / Double(210 - 28)
            buffer[i] = UInt8(min(255, max(0, Int(round(norm * 255.0)))))
        }
    }

    var minX = canvasW, maxX = -1, minY = canvasH, maxY = -1
    for y in 0..<canvasH {
        let rowOff = y * canvasW
        for x in 0..<canvasW {
            if buffer[rowOff + x] > 0 {
                if x < minX { minX = x }
                if x > maxX { maxX = x }
                if y < minY { minY = y }
                if y > maxY { maxY = y }
            }
        }
    }

    let inkW = maxX - minX + 1
    let inkH = maxY - minY + 1
    var cropped = [UInt8](repeating: 0, count: inkW * inkH)
    for y in 0..<inkH {
        let srcRow = (minY + y) * canvasW + minX
        let dstRow = y * inkW
        for x in 0..<inkW {
            cropped[dstRow + x] = buffer[srcRow + x]
        }
    }

    return RenderedGlyph(
        char: "/",
        codePoint: 47,
        inkX: minX,
        inkY: minY,
        inkW: inkW,
        inkH: inkH,
        pixels: cropped,
        rawAdvance: inkW + 2,
        drawOriginX: originX
    )
}

func rasterizeChar(_ ch: Character, font: CTFont, canvasW: Int, canvasH: Int, baselineY: Int) -> RenderedGlyph {
    let s = String(ch)
    let attrs: [NSAttributedString.Key: Any] = [
        NSAttributedString.Key(kCTFontAttributeName as String): font,
        NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 1.0, alpha: 1.0)
    ]
    let attrStr = NSAttributedString(string: s, attributes: attrs)
    let line = CTLineCreateWithAttributedString(attrStr)
    let rawAdv = Int(round(CTLineGetTypographicBounds(line, nil, nil, nil)))
    let originX = 28

    let colorSpace = CGColorSpaceCreateDeviceGray()
    var buffer = [UInt8](repeating: 0, count: canvasW * canvasH)
    buffer.withUnsafeMutableBytes { ptr in
        guard let ctx = CGContext(
            data: ptr.baseAddress,
            width: canvasW,
            height: canvasH,
            bitsPerComponent: 8,
            bytesPerRow: canvasW,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { fatalError("Failed to create CGContext") }
        ctx.setFillColor(gray: 0.0, alpha: 1.0)
        ctx.fill(CGRect(x: 0, y: 0, width: canvasW, height: canvasH))
        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)
        ctx.setAllowsFontSmoothing(false)
        ctx.setShouldSmoothFonts(false)
        ctx.textMatrix = .identity
        ctx.textPosition = CGPoint(x: CGFloat(originX), y: CGFloat(canvasH - baselineY))
        CTLineDraw(line, ctx)
    }

    // Crisp MIP-friendly S-curve: eliminates gray sunlight halos while keeping slanted bowls silky
    for i in 0..<buffer.count {
        let v = buffer[i]
        if v < 60 {
            buffer[i] = 0
        } else if v > 188 {
            buffer[i] = 255
        } else {
            let norm = Double(v - 60) / Double(188 - 60)
            buffer[i] = UInt8(min(255, max(0, Int(round(norm * 255.0)))))
        }
    }

    var minX = canvasW, maxX = -1, minY = canvasH, maxY = -1
    for y in 0..<canvasH {
        let rowOff = y * canvasW
        for x in 0..<canvasW {
            if buffer[rowOff + x] > 0 {
                if x < minX { minX = x }
                if x > maxX { maxX = x }
                if y < minY { minY = y }
                if y > maxY { maxY = y }
            }
        }
    }

    let codePoint = ch.unicodeScalars.first!.value
    if maxX < minX || maxY < minY {
        return RenderedGlyph(char: ch, codePoint: codePoint, inkX: originX, inkY: baselineY, inkW: 0, inkH: 0, pixels: [], rawAdvance: max(rawAdv, 3), drawOriginX: originX)
    }

    let inkW = maxX - minX + 1
    let inkH = maxY - minY + 1
    var cropped = [UInt8](repeating: 0, count: inkW * inkH)
    for y in 0..<inkH {
        let srcRow = (minY + y) * canvasW + minX
        let dstRow = y * inkW
        for x in 0..<inkW {
            cropped[dstRow + x] = buffer[srcRow + x]
        }
    }

    return RenderedGlyph(
        char: ch,
        codePoint: codePoint,
        inkX: minX,
        inkY: minY,
        inkW: inkW,
        inkH: inkH,
        pixels: cropped,
        rawAdvance: rawAdv,
        drawOriginX: originX
    )
}

func findPointSizeForCapHeight(url: URL, targetCapPx: Int, slantDeg: Double) -> CGFloat {
    var bestSize = CGFloat(targetCapPx) * 1.40
    var bestDiff = Int.max
    let canvasW = max(160, targetCapPx * 4)
    let canvasH = max(160, targetCapPx * 4)
    let baseY = Int(Double(canvasH) * 0.72)

    let low = max(8, Int(Double(targetCapPx) * 1.10))
    let high = Int(Double(targetCapPx) * 1.70)
    for step in low...high {
        let sz = CGFloat(step)
        let f = loadFont(url: url, size: sz, slantDeg: slantDeg)
        let g = rasterizeChar("8", font: f, canvasW: canvasW, canvasH: canvasH, baselineY: baseY)
        let diff = abs(g.inkH - targetCapPx)
        if diff < bestDiff {
            bestDiff = diff
            bestSize = sz
        }
        if diff == 0 { break }
    }
    return bestSize
}

func saveGrayscalePNG(pixels: [UInt8], width: Int, height: Int, to url: URL) {
    let colorSpace = CGColorSpaceCreateDeviceGray()
    let data = Data(pixels)
    guard let provider = CGDataProvider(data: data as CFData),
          let cgImg = CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 8,
            bytesPerRow: width,
            space: colorSpace,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
          ) else {
        fatalError("Failed to create CGImage")
    }
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        fatalError("Failed to create PNG destination \(url.path)")
    }
    CGImageDestinationAddImage(dest, cgImg, nil)
    if !CGImageDestinationFinalize(dest) {
        fatalError("Failed to finalize PNG \(url.path)")
    }
}

func generateFont(ttfURL: URL, outDir: URL, spec: FontSpec) {
    let ptSize = findPointSizeForCapHeight(url: ttfURL, targetCapPx: spec.targetCapPx, slantDeg: spec.slantDeg)
    let font = loadFont(url: ttfURL, size: ptSize, slantDeg: spec.slantDeg, scaleX: spec.scaleX)
    let canvasW = max(180, spec.targetCapPx * 4)
    let canvasH = max(180, spec.targetCapPx * 4)
    let baselineY = Int(Double(canvasH) * 0.72)

    var glyphs: [RenderedGlyph] = []
    for ch in spec.chars {
        if ch == "/" && spec.slashWidth > 0.0 {
            glyphs.append(rasterizeHairlineSlash(targetCapPx: spec.targetCapPx, slashWidth: spec.slashWidth, canvasW: canvasW, canvasH: canvasH, baselineY: baselineY))
        } else {
            glyphs.append(rasterizeChar(ch, font: font, canvasW: canvasW, canvasH: canvasH, baselineY: baselineY))
        }
    }

    let inked = glyphs.filter { $0.inkW > 0 && $0.inkH > 0 }
    let metricInked = inked.filter { $0.codePoint != 176 }
    let globalMinY = (metricInked.isEmpty ? inked : metricInked).map { $0.inkY }.min() ?? 0
    let globalMaxY = (metricInked.isEmpty ? inked : metricInked).map { $0.inkY + $0.inkH }.max() ?? spec.targetCapPx
    let topPad = 1
    let bottomPad = 1
    let lineH = (globalMaxY - globalMinY) + topPad + bottomPad
    let maxDigitH = inked.filter { $0.codePoint >= 48 && $0.codePoint <= 57 }.map { $0.inkH }.max() ?? 0
    let maxDigitInkW = inked.filter { $0.codePoint >= 48 && $0.codePoint <= 57 }.map { $0.inkW }.max() ?? 0
    let tabGap = max(1, spec.extraTracking)
    let tabDigitAdv = maxDigitInkW + tabGap
    let base = min(lineH, max((baselineY - globalMinY) + topPad, maxDigitH))

    let pad = 2
    let atlasW = glyphs.reduce(pad) { $0 + max($1.inkW, 1) + pad }
    let maxGlyphH = inked.map { $0.inkH }.max() ?? lineH
    let atlasH = maxGlyphH + pad * 2

    var atlas = [UInt8](repeating: 0, count: atlasW * atlasH)
    var fntLines: [String] = []
    fntLines.append("info face=\"BarlowBoldItalic\" size=\(spec.targetCapPx) bold=1 italic=1 charset=\"\" unicode=1 stretchH=100 smooth=1 aa=1 padding=0,0,0,0 spacing=2,2 outline=0")
    fntLines.append("common lineHeight=\(lineH) base=\(base) scaleW=\(atlasW) scaleH=\(atlasH) pages=1 packed=0 alphaChnl=0 redChnl=4 greenChnl=4 blueChnl=4")
    fntLines.append("page id=0 file=\"\(spec.name).png\"")
    fntLines.append("chars count=\(glyphs.count)")

    var cursorX = pad
    for g in glyphs {
        if g.inkW == 0 || g.inkH == 0 {
            let spaceAdv = max(3, spec.targetCapPx / 4)
            fntLines.append("char id=\(g.codePoint) x=\(cursorX) y=\(pad) width=0 height=0 xoffset=0 yoffset=0 xadvance=\(spaceAdv) page=0 chnl=15")
            cursorX += 1 + pad
            continue
        }

        let gx = cursorX
        let gy = pad
        for row in 0..<g.inkH {
            let dstOff = (gy + row) * atlasW + gx
            let srcOff = row * g.inkW
            for col in 0..<g.inkW {
                atlas[dstOff + col] = g.pixels[srcOff + col]
            }
        }

        // Garmin CIQ zero-clip invariant: xoffset >= 0 && (xoffset + width) <= xadvance on every glyph
        let xoff: Int
        let xadv: Int
        if spec.tabularDigits && g.codePoint >= 48 && g.codePoint <= 57 {
            // Strict tabular figures (0..9 share identical xadvance, optically centered in cell -> zero horizontal jitter)
            xadv = tabDigitAdv
            xoff = max(0, (tabDigitAdv - g.inkW) / 2)
        } else if g.char == "/" {
            xoff = 1
            xadv = g.inkW + 2
        } else if g.char == "1" {
            let side = max(1, spec.targetCapPx / 24)
            xoff = side
            xadv = g.inkW + side * 2
        } else if g.char == "." || g.char == ":" || g.char == "'" {
            xoff = 1
            xadv = g.inkW + 2
        } else if g.char == "-" || g.char == "+" {
            let side = max(1, spec.targetCapPx / 22)
            xoff = side
            xadv = g.inkW + side * 2
        } else {
            xoff = (spec.targetCapPx >= 40) ? 1 : 0
            xadv = xoff + g.inkW + spec.extraTracking
        }
        precondition(xoff >= 0 && (xoff + g.inkW) <= xadv, "CIQ clip violation on \(spec.name) char \(g.char)")

        let yoff = max(0, (g.inkY - globalMinY) + topPad)
        fntLines.append("char id=\(g.codePoint) x=\(gx) y=\(gy) width=\(g.inkW) height=\(g.inkH) xoffset=\(xoff) yoffset=\(yoff) xadvance=\(xadv) page=0 chnl=15")
        cursorX += g.inkW + pad
    }

    let pngURL = outDir.appendingPathComponent("\(spec.name).png")
    let fntURL = outDir.appendingPathComponent("\(spec.name).fnt")
    saveGrayscalePNG(pixels: atlas, width: atlasW, height: atlasH, to: pngURL)
    try! (fntLines.joined(separator: "\n") + "\n").write(to: fntURL, atomically: true, encoding: .utf8)

    let adv8 = glyphs.first(where: { $0.char == "8" })?.inkW ?? 0
    print("Generated \(spec.name): pt=\(Int(ptSize)) capTarget=\(spec.targetCapPx) lineH=\(lineH) base=\(base) w8=\(adv8) atlas=\(atlasW)x\(atlasH)")
}

func generateLauncherIcon(sizePx: Int, drawablesDir: URL) {
    try! FileManager.default.createDirectory(at: drawablesDir, withIntermediateDirectories: true)
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bytesPerRow = sizePx * 4
    var rgba = [UInt8](repeating: 0, count: bytesPerRow * sizePx)
    rgba.withUnsafeMutableBytes { ptr in
        guard let ctx = CGContext(
            data: ptr.baseAddress,
            width: sizePx,
            height: sizePx,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { fatalError("Failed to create RGB CGContext") }

        let s = CGFloat(sizePx)
        // Warm off-white substrate with 1px subtle border
        ctx.setFillColor(red: 246.0/255.0, green: 246.0/255.0, blue: 240.0/255.0, alpha: 1.0)
        ctx.fill(CGRect(x: 0, y: 0, width: s, height: s))
        ctx.setStrokeColor(red: 208.0/255.0, green: 208.0/255.0, blue: 202.0/255.0, alpha: 1.0)
        ctx.setLineWidth(max(1.0, round(s / 35.0)))
        ctx.stroke(CGRect(x: 0.5, y: 0.5, width: s - 1.0, height: s - 1.0))

        // Top amber accent bar (scaled proportionally from 35x35 reference: x=14..21, top y=5..10)
        let barW = round(s * 8.0 / 35.0)
        let barH = round(s * 5.0 / 35.0)
        let barX = round((s - barW) / 2.0)
        let barY = s - round(s * 10.0 / 35.0)
        ctx.setFillColor(red: 189.0/255.0, green: 140.0/255.0, blue: 19.0/255.0, alpha: 1.0)
        ctx.fill(CGRect(x: barX, y: barY, width: barW, height: barH))

        // Twin crisp obsidian left-pointing speed chevrons (scaled from 35x35 reference y=14..29)
        ctx.setFillColor(red: 17.0/255.0, green: 17.0/255.0, blue: 17.0/255.0, alpha: 1.0)
        let midY = s - (s * 21.5 / 35.0)
        let halfH = s * 7.5 / 35.0
        let chevThick = s * 3.8 / 35.0
        let chevDx = s * 4.5 / 35.0
        let leftTips: [CGFloat] = [s * 10.0 / 35.0, s * 19.5 / 35.0]
        for tipX in leftTips {
            let p = CGMutablePath()
            p.move(to: CGPoint(x: tipX, y: midY))
            p.addLine(to: CGPoint(x: tipX + chevDx, y: midY + halfH))
            p.addLine(to: CGPoint(x: tipX + chevDx + chevThick, y: midY + halfH))
            p.addLine(to: CGPoint(x: tipX + chevThick, y: midY))
            p.addLine(to: CGPoint(x: tipX + chevDx + chevThick, y: midY - halfH))
            p.addLine(to: CGPoint(x: tipX + chevDx, y: midY - halfH))
            p.closeSubpath()
            ctx.addPath(p)
            ctx.fillPath()
        }
    }

    // Repack RGBA -> 24-bit RGB (no alpha) for Garmin Connect IQ compatibility
    var rgb = [UInt8](repeating: 0, count: sizePx * sizePx * 3)
    for i in 0..<(sizePx * sizePx) {
        rgb[i * 3]     = rgba[i * 4]
        rgb[i * 3 + 1] = rgba[i * 4 + 1]
        rgb[i * 3 + 2] = rgba[i * 4 + 2]
    }
    let data = Data(rgb)
    guard let provider = CGDataProvider(data: data as CFData),
          let cgImg = CGImage(
            width: sizePx,
            height: sizePx,
            bitsPerComponent: 8,
            bitsPerPixel: 24,
            bytesPerRow: sizePx * 3,
            space: colorSpace,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
          ) else {
        fatalError("Failed to create launcher icon CGImage")
    }
    let pngURL = drawablesDir.appendingPathComponent("launcher_icon.png")
    guard let dest = CGImageDestinationCreateWithURL(pngURL as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        fatalError("Failed to create launcher icon destination \(pngURL.path)")
    }
    CGImageDestinationAddImage(dest, cgImg, nil)
    if !CGImageDestinationFinalize(dest) {
        fatalError("Failed to finalize launcher icon \(pngURL.path)")
    }
    let xml = "<drawables>\n    <bitmap id=\"LauncherIcon\" filename=\"launcher_icon.png\"/>\n</drawables>\n"
    try! xml.write(to: drawablesDir.appendingPathComponent("drawables.xml"), atomically: true, encoding: .utf8)
    print("Generated launcher icon \(sizePx)x\(sizePx) -> \(pngURL.path)")
}

func writeFontsXml(specs: [FontSpec], outDir: URL) {
    var lines = ["<fonts>"]
    for spec in specs {
        lines.append("    <font id=\"\(spec.id)\" filename=\"\(spec.name).fnt\" antialias=\"true\"/>")
    }
    lines.append("</fonts>")
    try! (lines.joined(separator: "\n") + "\n").write(
        to: outDir.appendingPathComponent("fonts.xml"),
        atomically: true,
        encoding: .utf8
    )
}

let scriptURL = URL(fileURLWithPath: #filePath).standardizedFileURL
let defaultRoot = scriptURL.deletingLastPathComponent().deletingLastPathComponent()
let root: URL = (CommandLine.arguments.count > 1)
    ? URL(fileURLWithPath: CommandLine.arguments[1]).standardizedFileURL
    : defaultRoot
let ttfURL = root.appendingPathComponent("tools/fonts/Barlow-Bold.ttf")

func makeTierSpecs(
    caps: [Int],
    bioSlash: Double,
    subSlash: Double,
    largeTrack: Int,
    bioTrack: Int,
    midTrack: Int,
    lblTrack: Int
) -> [FontSpec] {
    return [
        FontSpec(id: "FontPower68",   name: "barlow_68",     targetCapPx: caps[0], chars: "0123456789-",                        extraTracking: largeTrack, slantDeg: 7.5, slashWidth: 0.0,      tabularDigits: true),
        FontSpec(id: "FontPower50",   name: "barlow_50",     targetCapPx: caps[1], chars: "0123456789-",                        extraTracking: largeTrack, slantDeg: 7.5, slashWidth: 0.0,      tabularDigits: true),
        FontSpec(id: "FontSpeed44",   name: "barlow_44",     targetCapPx: caps[2], chars: "0123456789.-",                       extraTracking: largeTrack, slantDeg: 7.5, slashWidth: 0.0,      tabularDigits: true),
        FontSpec(id: "FontBio36",     name: "barlow_36",     targetCapPx: caps[3], chars: "0123456789-/",                       extraTracking: bioTrack,   slantDeg: 7.5, slashWidth: bioSlash, tabularDigits: true),
        FontSpec(id: "FontGrade24",   name: "barlow_24",     targetCapPx: caps[4], chars: "0123456789.:+-/%",                   extraTracking: midTrack,   slantDeg: 7.5, slashWidth: 0.0,      tabularDigits: true),
        FontSpec(id: "FontZoneBadge", name: "barlow_zone",   targetCapPx: caps[5], chars: "Z0123456789-:.+/%°",                 extraTracking: midTrack,   slantDeg: 7.5, slashWidth: 0.0,      tabularDigits: true),
        FontSpec(id: "FontSub17",     name: "barlow_sub_17", targetCapPx: caps[6], chars: "0123456789.:/%+-°'> ABCDEFGHIJKLMNOPQRSTUVWXYZabcfghiklmpst", extraTracking: midTrack,   slantDeg: 7.5, slashWidth: subSlash, tabularDigits: true),
        FontSpec(id: "FontWorkout",   name: "barlow_wo",     targetCapPx: caps[6], chars: "0123456789:-+/W>ACDENOPRTU",          extraTracking: 0,          slantDeg: 7.5, slashWidth: subSlash, tabularDigits: true, scaleX: 0.80),
        FontSpec(id: "FontLbl13",     name: "barlow_lbl_13", targetCapPx: caps[7], chars: "0123456789.:/%+-°'> ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz", extraTracking: lblTrack,   slantDeg: 7.5, slashWidth: subSlash, tabularDigits: false),
        FontSpec(id: "FontMicro8",    name: "barlow_micro_8", targetCapPx: caps[8], chars: "0123456789AMP",                     extraTracking: 0,          slantDeg: 7.5, slashWidth: 0.0,      tabularDigits: false),
    ]
}

let tiers: [TierSpec] = [
    // Tier S (246x322: edge540, edge840) — strict tabular numerals across all primary & telemetry fonts
    TierSpec(dirName: "resources", writeTierXml: false, specs: makeTierSpecs(
        caps: [68, 50, 44, 31, 24, 18, 14, 11, 8],
        bioSlash: 1.4, subSlash: 1.0, largeTrack: 1, bioTrack: 1, midTrack: 1, lblTrack: 0
    )),
    // Tier M (282x470: edge1040, ~1.14x width scale)
    TierSpec(dirName: "resources-edge-m", writeTierXml: true, specs: makeTierSpecs(
        caps: [78, 57, 50, 37, 27, 20, 16, 12, 9],
        bioSlash: 1.6, subSlash: 1.2, largeTrack: 1, bioTrack: 1, midTrack: 1, lblTrack: 0
    )),
    // Tier L (420x600: edge550, edge850, ~1.69x width scale)
    TierSpec(dirName: "resources-edge-l", writeTierXml: true, specs: makeTierSpecs(
        caps: [115, 84, 74, 54, 40, 30, 23, 18, 13],
        bioSlash: 2.4, subSlash: 1.7, largeTrack: 2, bioTrack: 1, midTrack: 1, lblTrack: 0
    )),
    // Tier XL (480x800: edge1050, edge1060, ~1.93x width scale)
    TierSpec(dirName: "resources-edge-xl", writeTierXml: true, specs: makeTierSpecs(
        caps: [131, 96, 85, 62, 46, 35, 27, 21, 15],
        bioSlash: 2.7, subSlash: 2.0, largeTrack: 2, bioTrack: 1, midTrack: 1, lblTrack: 0
    )),
]

for tier in tiers {
    let outDir = root.appendingPathComponent(tier.dirName).appendingPathComponent("fonts")
    try! FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
    print("=== Baking tier: \(tier.dirName) ===")
    for spec in tier.specs {
        generateFont(ttfURL: ttfURL, outDir: outDir, spec: spec)
    }
    if tier.writeTierXml {
        writeFontsXml(specs: tier.specs, outDir: outDir)
    }
}

// High-res exact launcher icons per Edge device compiler.json (35x35 in resources/drawables stays untouched)
generateLauncherIcon(sizePx: 40, drawablesDir: root.appendingPathComponent("resources-edge-m/drawables"))
generateLauncherIcon(sizePx: 56, drawablesDir: root.appendingPathComponent("resources-edge-l/drawables"))
generateLauncherIcon(sizePx: 68, drawablesDir: root.appendingPathComponent("resources-icon-68/drawables"))
generateLauncherIcon(sizePx: 62, drawablesDir: root.appendingPathComponent("resources-icon-62/drawables"))
