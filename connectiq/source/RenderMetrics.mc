// [INPUT]: 依赖 Toybox.Graphics、Toybox.Lang、Toybox.System、Toybox.WatchUi、Rez.Fonts 与 LayoutMetrics 基准网格常量
// [OUTPUT]: 导出 RenderMetrics 类，管理 9 套 7.5° 斜体 BMFont、4 档 Edge 分辨率自适应锚点（246x322 逐像素恒等）、公/英制单位缓存与斜体悬伸补偿
// [POS]: connectiq/source 的字体、单位与响应式几何缓存层，由 VeloGlanceView 持有并传入 VectorIcons、PowerDeckRenderer、SparklineRenderer、BottomBarRenderer 与 TelemetryBands
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

class RenderMetrics {
    // Static lookup table — zero per-frame String formatting for zone pills
    static const POWER_ZONE_LABELS = ["--", "Z1", "Z2", "Z3", "Z4", "Z5", "Z6", "Z7"];

    // 9 custom 7.5-deg motorsport Bold-Italic Barlow BMFonts (100% identical across WW & APAC)
    public var fPower as Graphics.FontType = Graphics.FONT_NUMBER_THAI_HOT;
    public var fPower4 as Graphics.FontType = Graphics.FONT_NUMBER_HOT;
    public var fSpeed as Graphics.FontType = Graphics.FONT_NUMBER_HOT;
    public var fBio as Graphics.FontType = Graphics.FONT_NUMBER_MEDIUM;
    public var fGrade as Graphics.FontType = Graphics.FONT_NUMBER_MILD;
    public var fZoneBadge as Graphics.FontType = Graphics.FONT_MEDIUM;
    public var fSubVal as Graphics.FontType = Graphics.FONT_SMALL;
    public var fLbl as Graphics.FontType = Graphics.FONT_XTINY;
    public var fMicro8 as Graphics.FontType = Graphics.FONT_XTINY;

    // Cached canvas size, responsive geometry anchors & device settings (12/24h & Metric/Statute)
    public var metricsCached as Boolean = false;
    public var unitsMeasured as Boolean = false;
    public var isCompact as Boolean = false;
    public var compactHasBar as Boolean = true;
    private var _hasSettingsPoll as Boolean = false;
    private var _lastSettingsPollMs as Number = 0;
    private const SETTINGS_POLL_MS = 15000;
    public var canvasW as Number = LayoutMetrics.CANVAS_W;
    public var canvasH as Number = LayoutMetrics.CANVAS_H;
    public var centerX as Number = LayoutMetrics.CENTER_X;
    public var marginX as Number = LayoutMetrics.MARGIN_X;
    public var marginRight as Number = LayoutMetrics.MARGIN_RIGHT;
    public var barMarginX as Number = LayoutMetrics.BAR_MARGIN_X;
    public var marginY as Number = LayoutMetrics.MARGIN_Y;
    public var speedBarH as Number = LayoutMetrics.SPEED_BAR_H;
    public var p2BarX as Number = LayoutMetrics.P2_BAR_X;
    public var p2BarW as Number = LayoutMetrics.P2_BAR_W;
    public var p2BarH as Number = LayoutMetrics.P2_BAR_H;
    public var p2BarActiveH as Number = LayoutMetrics.P2_BAR_ACTIVE_H;
    public var p2BarR as Number = LayoutMetrics.P2_BAR_R;
    public var is24Hour as Boolean = true;
    public var isStatuteDist as Boolean = false;
    public var isStatuteElev as Boolean = false;
    public var isStatuteTemp as Boolean = false;
    public var distUnitStr as String = "km";
    public var elevUnitStr as String = "m";
    public var vamUnitStr as String = "m/h";
    public var tempUnitStr as String = "°C";
    public var spdCompactUnitStr as String = "km/h";

    public var topBarH as Number = 23;
    public var speedBarY as Number = 23;
    public var speedY as Number = 33;
    public var spdSubY as Number = 85;
    public var p2Y as Number = 113;
    public var powerY as Number = 127;
    public var powerSubY as Number = 203;
    public var dividerY as Number = 230;
    public var hrY as Number = 248;
    public var bottomY as Number = 297;

    // Cached font heights & baselines matching actual BMFont common headers
    public var hPower as Number = 70;
    public var hPower4 as Number = 52;
    public var hSpeed as Number = 46;
    public var hBio as Number = 33;
    public var hGrade as Number = 27;
    public var hZoneBadge as Number = 20;
    public var bZoneBadge as Number = 19; // barlow_zone.fnt: lineHeight=20, base=19
    public var hSubVal as Number = 20;
    public var bSubVal as Number = 15;    // barlow_sub_17.fnt: lineHeight=20, base=15
    public var hLbl as Number = 16;
    public var bLbl as Number = 12;       // barlow_lbl_13.fnt: lineHeight=16, base=12
    public var hMicro8 as Number = 10;
    public var bMicro8 as Number = 9;     // barlow_micro_8.fnt: lineHeight=10, base=9

    // Cached static label & punctuation pixel widths (zero per-frame measurement churn)
    public var wPower3Anchor as Number = 156;
    public var wZoneBadgeMax as Number = 30;
    public var wLpMicro as Number = 17;
    public var wAvgMicro as Number = 27;
    public var wNpMicro as Number = 19;
    public var wApMicro as Number = 18;
    public var w30sMicro as Number = 23;
    public var wWPrimeMicro as Number = 17;
    public var wGearMicro as Number = 9;
    public var wIfMicro as Number = 13;
    public var wTssMicro as Number = 24;
    public var wMaxMicro as Number = 29;
    public var wKcalMicro as Number = 26;
    public var wWkgMicro as Number = 31;
    public var wSlashMicro as Number = 7;
    public var wGtMicro as Number = 7;
    public var wSlashSub as Number = 8;
    public var wSlashBio as Number = 15;
    public var wPctLbl as Number = 10;
    public var wWattLbl as Number = 12;
    public var wDistUnit as Number = 19;
    public var wElevUnit as Number = 12;
    public var wVamUnit as Number = 26;
    public var wTempUnit as Number = 15;
    public var wSpdCompactUnit as Number = 27;

    // Cached power window unit string ("3s W" / "10s W" / "30s W") & measured width
    private var _cachedWinLabel as String = "";
    private var _winUnitReady as Boolean = false;
    public var winUnitStr as String = "3s W";
    public var wWinUnit as Number = 36;

    function initialize() {
        initFonts();
        refreshDeviceSettings(true);
    }

    // Optical spacing cushion for zero-clip 7.5-deg italic BMFonts (xoffset + width <= xadvance)
    // Exact 246x322 identity: fontH<=39 -> 1, 40..74 -> 2; larger L/XL fonts scale cleanly (3..4)
    static function italicOverhang(fontH as Number) as Number {
        if (fontH >= 100) { return 4; }
        if (fontH >= 75)  { return 3; }
        return (fontH >= 40) ? 2 : 1;
    }

    // Exact integer scaling from 246x322 reference grid (identity when canvasW==246 / canvasH==322)
    function sx(refPx as Number) as Number {
        if (canvasW == LayoutMetrics.CANVAS_W) {
            return refPx;
        }
        var v = ((refPx * canvasW) + 123) / LayoutMetrics.CANVAS_W;
        return (refPx > 0 && v < 1) ? 1 : v;
    }

    function sy(refPx as Number) as Number {
        if (canvasH == LayoutMetrics.CANVAS_H) {
            return refPx;
        }
        var v = ((refPx * canvasH) + 161) / LayoutMetrics.CANVAS_H;
        return (refPx > 0 && v < 1) ? 1 : v;
    }

    private function initFonts() as Void {
        fPower     = WatchUi.loadResource(Rez.Fonts.FontPower68) as WatchUi.FontResource;
        fPower4    = WatchUi.loadResource(Rez.Fonts.FontPower50) as WatchUi.FontResource;
        fSpeed     = WatchUi.loadResource(Rez.Fonts.FontSpeed44) as WatchUi.FontResource;
        fBio       = WatchUi.loadResource(Rez.Fonts.FontBio36) as WatchUi.FontResource;
        fGrade     = WatchUi.loadResource(Rez.Fonts.FontGrade24) as WatchUi.FontResource;
        fZoneBadge = WatchUi.loadResource(Rez.Fonts.FontZoneBadge) as WatchUi.FontResource;
        fSubVal    = WatchUi.loadResource(Rez.Fonts.FontSub17) as WatchUi.FontResource;
        fLbl       = WatchUi.loadResource(Rez.Fonts.FontLbl13) as WatchUi.FontResource;
        fMicro8    = WatchUi.loadResource(Rez.Fonts.FontMicro8) as WatchUi.FontResource;
    }

    function refreshDeviceSettings(force as Boolean) as Void {
        var nowMs = System.getTimer();
        if (!force && _hasSettingsPoll) {
            var dt = nowMs - _lastSettingsPollMs;
            if (dt >= 0 && dt < SETTINGS_POLL_MS) {
                return;
            }
        }
        _hasSettingsPoll = true;
        _lastSettingsPollMs = nowMs;
        var ds = System.getDeviceSettings();
        is24Hour = ds.is24Hour;
        var newStatDist = (ds.distanceUnits == System.UNIT_STATUTE);
        var newStatElev = (ds.elevationUnits == System.UNIT_STATUTE);
        var newStatTemp = (ds has :temperatureUnits) ? (ds.temperatureUnits == System.UNIT_STATUTE) : false;
        if (!unitsMeasured || newStatDist != isStatuteDist || newStatElev != isStatuteElev || newStatTemp != isStatuteTemp) {
            isStatuteDist = newStatDist;
            isStatuteElev = newStatElev;
            isStatuteTemp = newStatTemp;
            distUnitStr = isStatuteDist ? "mi" : "km";
            elevUnitStr = isStatuteElev ? "ft" : "m";
            vamUnitStr = isStatuteElev ? "ft/h" : "m/h";
            tempUnitStr = isStatuteTemp ? "°F" : "°C";
            spdCompactUnitStr = isStatuteDist ? "mph" : "km/h";
            unitsMeasured = false;
        }
    }

    function syncUnitWidths(dc as Graphics.Dc) as Void {
        if (!unitsMeasured) {
            wDistUnit = dc.getTextWidthInPixels(distUnitStr, fLbl);
            wElevUnit = dc.getTextWidthInPixels(elevUnitStr, fLbl);
            wVamUnit = dc.getTextWidthInPixels(vamUnitStr, fLbl);
            wTempUnit = dc.getTextWidthInPixels(tempUnitStr, fLbl);
            wSpdCompactUnit = dc.getTextWidthInPixels(spdCompactUnitStr, fLbl);
            unitsMeasured = true;
        }
    }

    function cacheMetrics(dc as Graphics.Dc) as Void {
        canvasW = dc.getWidth();
        canvasH = dc.getHeight();
        refreshDeviceSettings(true);
        _winUnitReady = false;

        hPower     = dc.getFontHeight(fPower);
        hPower4    = dc.getFontHeight(fPower4);
        hSpeed     = dc.getFontHeight(fSpeed);
        hBio       = dc.getFontHeight(fBio);
        hGrade     = dc.getFontHeight(fGrade);
        hZoneBadge = dc.getFontHeight(fZoneBadge);
        hSubVal    = dc.getFontHeight(fSubVal);
        hLbl       = dc.getFontHeight(fLbl);
        hMicro8    = dc.getFontHeight(fMicro8);

        var dZone = Graphics.getFontDescent(fZoneBadge);
        if (dZone < 0) { dZone = 0; }
        bZoneBadge = hZoneBadge - dZone;
        var dSub = Graphics.getFontDescent(fSubVal);
        if (dSub < 0) { dSub = 0; }
        bSubVal = hSubVal - dSub;
        var dLbl = Graphics.getFontDescent(fLbl);
        if (dLbl < 0) { dLbl = 0; }
        bLbl = hLbl - dLbl;
        var dMicro = Graphics.getFontDescent(fMicro8);
        if (dMicro < 0) { dMicro = 0; }
        bMicro8 = hMicro8 - dMicro;

        wPower3Anchor = dc.getTextWidthInPixels("888", fPower);
        wZoneBadgeMax = dc.getTextWidthInPixels("Z4", fZoneBadge);
        wLpMicro      = dc.getTextWidthInPixels("LP", fLbl);
        wAvgMicro     = dc.getTextWidthInPixels("AVG", fLbl);
        wNpMicro      = dc.getTextWidthInPixels("NP", fLbl);
        wApMicro      = dc.getTextWidthInPixels("AP", fLbl);
        w30sMicro     = dc.getTextWidthInPixels("30s", fLbl);
        wWPrimeMicro  = dc.getTextWidthInPixels("W'", fLbl);
        wGearMicro    = dc.getTextWidthInPixels("G", fLbl);
        wIfMicro      = dc.getTextWidthInPixels("IF", fLbl);
        wTssMicro     = dc.getTextWidthInPixels("TSS", fLbl);
        wMaxMicro     = dc.getTextWidthInPixels("MAX", fLbl);
        wKcalMicro    = dc.getTextWidthInPixels("kcal", fLbl);
        wWkgMicro     = dc.getTextWidthInPixels("W/kg", fLbl);
        wSlashMicro   = dc.getTextWidthInPixels("/", fLbl);
        wGtMicro      = dc.getTextWidthInPixels(">", fLbl);
        wSlashSub     = dc.getTextWidthInPixels("/", fSubVal);
        wSlashBio     = dc.getTextWidthInPixels("/", fBio);
        wPctLbl       = dc.getTextWidthInPixels("%", fLbl);
        wWattLbl      = dc.getTextWidthInPixels("W", fLbl);
        syncUnitWidths(dc);
        applyCanvasLayout(canvasW, canvasH);
        metricsCached = true;
    }

    // Computes all horizontal & vertical band anchors from (w, h) & measured font heights.
    // Guarantees exact pixel identity with v2.4.0 on 246x322 (Edge 540/840) and even vertical
    // breathing across taller screens (1040 282x470, 550/850 420x600, 1050/1060 480x800).
    function applyCanvasLayout(w as Number, h as Number) as Void {
        canvasW = w;
        canvasH = h;
        centerX = w / 2;
        marginX = sx(LayoutMetrics.MARGIN_X);
        marginRight = canvasW - marginX;
        barMarginX = sx(LayoutMetrics.BAR_MARGIN_X);
        marginY = sy(LayoutMetrics.MARGIN_Y);
        speedBarH = sx(LayoutMetrics.SPEED_BAR_H);

        p2BarX = sx(LayoutMetrics.P2_BAR_X);
        p2BarW = canvasW - (p2BarX * 2);
        p2BarH = sx(LayoutMetrics.P2_BAR_H);
        p2BarActiveH = p2BarH + (sx(2) * 2);
        p2BarR = p2BarH / 2;

        topBarH = hZoneBadge + sx(3);
        speedBarY = topBarH;
        bottomY = canvasH - marginY - bSubVal;

        var bodyTop = speedBarY + speedBarH;
        var bottomInkTop = bottomY + 1;
        var hrInkH = hBio - 2;
        var baseG1 = sx(8);
        var baseG2 = sx(6);
        var baseG3 = sx(13);
        var baseG4 = sx(8);
        var baseG5 = sx(6);
        var baseG6 = sx(12);
        var minCorridorH = hrInkH + sx(35);
        var baseTotalH = baseG1 + hSpeed + baseG2 + bSubVal + baseG3 + p2BarH + baseG4 + hPower + baseG5 + bSubVal + baseG6 + 1 + minCorridorH;
        var availH = bottomInkTop - bodyTop;
        var extraH = availH - baseTotalH;
        if (extraH < 0) { extraH = 0; }

        // On 246x322 extraH==0 -> exact [8, 6, 13, 8, 6, 12] gaps; taller screens distribute extra breathing cleanly
        var g1 = baseG1 + ((extraH * 12) / 100);
        var g2 = baseG2 + ((extraH * 4) / 100);
        var g3 = baseG3 + ((extraH * 24) / 100);
        var g4 = baseG4 + ((extraH * 8) / 100);
        var g5 = baseG5 + ((extraH * 4) / 100);
        var g6 = baseG6 + ((extraH * 22) / 100);

        speedY = bodyTop + g1;
        spdSubY = speedY + hSpeed + g2;
        p2Y = spdSubY + bSubVal + g3;
        powerY = p2Y + p2BarH + g4;
        powerSubY = powerY + hPower + g5;
        dividerY = powerSubY + bSubVal + g6;

        var corridorTop = dividerY + 1;
        var hrInkTop = corridorTop + ((bottomInkTop - corridorTop - hrInkH) / 2);
        hrY = hrInkTop - 1;

        // Derive minFullH strictly from actual non-overlapping band + Z5 pill + sparkline bounds so
        // ClimbPro drawers / turn banners cleanly fall back to compact mode instead of colliding 17..34px.
        var minSafeCorridor = hrInkH + sx(28);
        var minFullH = bodyTop + baseG1 + hSpeed + baseG2 + bSubVal + baseG3 + p2BarH + baseG4 + hPower + baseG5 + bSubVal + baseG6 + 1 + minSafeCorridor + bSubVal + marginY;
        var minFullW = (hPower * 26) / 10;
        isCompact = (canvasH < minFullH || canvasW < minFullW);
        compactHasBar = (canvasH >= (sx(9) + p2BarActiveH + hLbl + sx(8)));
    }

    // Lazily updates cached "<winLabel> W" string and pixel width only when window setting changes
    function syncWindowUnit(dc as Graphics.Dc, winLabel as String) as Void {
        if (!_winUnitReady || !_cachedWinLabel.equals(winLabel)) {
            _cachedWinLabel = winLabel;
            winUnitStr = winLabel + " W";
            wWinUnit = dc.getTextWidthInPixels(winUnitStr, fLbl);
            _winUnitReady = true;
        }
    }
}
