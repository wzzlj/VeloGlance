// [INPUT]: 依赖 Toybox.Lang 基础数值与数组类型
// [OUTPUT]: 导出 246x322 基准网格比例参考常量、速度条/功率条基元与 Day/Night 64色 MIP 调色板及对比度函数
// [POS]: connectiq/source 的视觉令牌与调色板单一真源，被 RenderMetrics、VectorIcons、PowerDeckRenderer、SparklineRenderer、UpperRightRenderer、TelemetryBands 与 VeloGlanceView 引用
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

import Toybox.Lang;

// VeloGlance v2.8.1 — Edge Series (246x322 reference grid scaled across 540/840/1040/550/850/1050/1060) & 64-Color MIP Palette
module LayoutMetrics {
    const CANVAS_W = 246;
    const CANVAS_H = 322;
    const CENTER_X = 123;

    // Optical outer frame: 12 px primary side margins, 9 px footer bounds, 10 px bottom margin
    const MARGIN_X = 12;
    const MARGIN_RIGHT = 234;
    const BAR_MARGIN_X = 9;
    const MARGIN_Y = 10;

    // Top 2px slanted Live Speed accent bar flush below obsidian top bar
    const SPEED_BAR_H = 2;
    const SPEED_BAR_MAX_KMH = 50.0;

    // Zwift-style 6-zone stacked time bar (13px left & 13px right exact symmetry on 246px; Z6+Z7 merged in bar)
    const POWER_ZONE_COUNT = 7;
    const P2_BAR_ZONES = 6;
    const P2_BAR_X = 13;
    const P2_BAR_W = 220;
    const P2_BAR_H = 6;
    const P2_BAR_ACTIVE_H = 10;
    const P2_BAR_R = 3;

    // Day palette — 100% pure 64-color MIP channels ({0x00, 0x55, 0xAA, 0xFF})
    const DAY_BG = 0xFFFFFF;
    const DAY_BAR_BG = 0x000000;     // True black top bar blends seamlessly into Edge 540 black glass bezel
    const DAY_BAR_FG = 0xFFFFFF;
    const DAY_BAR_SUB = 0xAAAAAA;
    const DAY_BAR_SLASH = 0x555555;
    const DAY_FG = 0x000000;
    const DAY_MUTED = 0x555555;      // Native 64-color MIP charcoal for italic labels & icons
    const DAY_DIVIDER = 0xAAAAAA;    // Native 64-color MIP light gray for 1px divider, '|' & center '/'
    const DAY_TRACK = 0xAAAAAA;      // Native 64-color MIP light gray for inactive 6px capsules

    // Live Speed accent bar color (Day — exact native 64-color MIP bright green 0x00FF00)
    const DAY_SPD_BAR_BASE = 0x00FF00;

    // Electronic shifting badge & semantic gear colors (pure 64-color MIP channels)
    const DAY_GEAR_ACTIVE = 0x0055AA;
    const NIGHT_GEAR_ACTIVE = 0x55AAFF;
    const DAY_GEAR_BIG = 0xFF5500;
    const NIGHT_GEAR_BIG = 0xFFAA00;
    const DAY_GEAR_MID = 0xAA5500;
    const NIGHT_GEAR_MID = 0xFFFF55;
    const DAY_GEAR_SMALL = 0x00AA00;
    const NIGHT_GEAR_SMALL = 0x55FF55;
    const DAY_GEAR_CROSS = 0xFF0000;
    const NIGHT_GEAR_CROSS = 0xFF5555;

    // Relative wind semantic arrow colors (Headwind Red, Tailwind Green, Crosswind Blue — pure 64-color channels)
    const DAY_WIND_HEAD = 0xFF0000;
    const DAY_WIND_TAIL = 0x00AA00;
    const DAY_WIND_CROSS = 0x0055AA;
    const NIGHT_WIND_HEAD = 0xFF5555;
    const NIGHT_WIND_TAIL = 0x55FF55;
    const NIGHT_WIND_CROSS = 0x55AAFF;

    // ClimbPro-inspired semantic grade wedge colors (Day — exact 64-color MIP channels)
    const DAY_GRADE_FLAT  = 0x555555; // |g| < 1%
    const DAY_GRADE_DOWN  = 0x0055AA; // Downhill <= -1%
    const DAY_GRADE_MILD  = 0x00AA55; // Uphill 1..3%
    const DAY_GRADE_MOD   = 0x00AA00; // Uphill 3..6% (vivid 64-color MIP emerald green)
    const DAY_GRADE_STEEP = 0xFF5500; // Uphill 6..9%
    const DAY_GRADE_HARD  = 0xAA0000; // Uphill 9..12%
    const DAY_GRADE_EXTR  = 0x5500AA; // Uphill >= 12%

    // Night palette — exact 64-color MIP channels ({0x00, 0x55, 0xAA, 0xFF})
    const NIGHT_BG = 0x000000;
    const NIGHT_BAR_BG = 0x000000;
    const NIGHT_BAR_DIVIDER = 0x555555;
    const NIGHT_BAR_FG = 0xFFFFFF;
    const NIGHT_BAR_SUB = 0xAAAAAA;
    const NIGHT_BAR_SLASH = 0x555555;
    const NIGHT_FG = 0xFFFFFF;
    const NIGHT_MUTED = 0xAAAAAA;
    const NIGHT_DIVIDER = 0x555555;
    const NIGHT_TRACK = 0x555555;

    // Live Speed accent bar color (Night — exact native 64-color MIP bright green 0x55FF55)
    const NIGHT_SPD_BAR_BASE = 0x55FF55;

    // ClimbPro-inspired semantic grade wedge colors (Night — exact 64-color MIP luminance)
    const NIGHT_GRADE_FLAT  = 0xAAAAAA;
    const NIGHT_GRADE_DOWN  = 0x55AAFF;
    const NIGHT_GRADE_MILD  = 0x55AA55;
    const NIGHT_GRADE_MOD   = 0x55FF55;
    const NIGHT_GRADE_STEEP = 0xFFAA00;
    const NIGHT_GRADE_HARD  = 0xFF0000;
    const NIGHT_GRADE_EXTR  = 0xAA55FF;

    // Alert badge & icon ink (vivid pure-red 0xFF0000 distinct from Z6 dark-red 0xAA0000)
    const HEART_TEXT = 0xFFFFFF;
    const NIGHT_HEART_TEXT = 0x000000;
    const W4_BG = 0xFF0000;
    const W4_FG = 0xFFFFFF;
    const HR_Z5_BG = 0xFF0000;
    const HR_Z5_FG = 0xFFFFFF;

    // 5-zone HR Heart & E3 sparkline colors (Day — exact 64-color MIP saturated fills)
    const HR_ZONE_COLORS = [
        0x555555, // Z1 Warm-up    (Slate)
        0x0055AA, // Z2 Endurance  (MIP Blue)
        0x00AA00, // Z3 Aerobic    (MIP Emerald Green)
        0xFF5500, // Z4 Threshold  (Flame Orange)
        0xFF0000  // Z5 Maximum    (MIP Pure Red)
    ];

    // 5-zone HR Heart & E3 sparkline colors (Night — exact 64-color MIP high-contrast fills on black)
    const NIGHT_HR_ZONE_COLORS = [
        0xAAAAAA, // Z1 Warm-up    (MIP Light Gray)
        0x55AAFF, // Z2 Endurance  (MIP Sky Blue)
        0x55FF55, // Z3 Aerobic    (MIP Bright Green)
        0xFFAA00, // Z4 Threshold  (MIP Bright Amber)
        0xFF5555  // Z5 Maximum    (MIP Bright Crimson)
    ];

    // Power Hero & Zwift 6-zone bar Day colors (Z1..Z7 — 100% pure 64-color MIP palette, Coggan fallback 55/75/90/105/120/150%)
    const DAY_ZONE_COLORS = [
        0x555555, // Z1 Recovery    <= 55%
        0x0055AA, // Z2 Endurance   55-75%
        0x00AA00, // Z3 Tempo       75-90% (vivid 64-color MIP emerald green)
        0xAA5500, // Z4 Threshold   90-105%
        0xFF5500, // Z5 VO2 Max     105-120% (exact native 64-color flame orange)
        0xAA0000, // Z6 Anaerobic   120-150%
        0x5500AA  // Z7 Neuromusc.  > 150%
    ];

    // Power Hero & Zwift 6-zone bar Night colors (Z1..Z7 — exact 64-color MIP high-luminance tones on black)
    const NIGHT_ZONE_COLORS = [
        0xAAAAAA, // Z1 Recovery    <= 55%  (black badge ink)
        0x55AAFF, // Z2 Endurance   55-75%  (black badge ink)
        0x55FF55, // Z3 Tempo       75-90%  (black badge ink)
        0xFFFF55, // Z4 Threshold   90-105% (black badge ink)
        0xFFAA00, // Z5 VO2 Max     105-120% (black badge ink)
        0xFF0000, // Z6 Anaerobic   120-150% (white badge ink)
        0xAA00FF  // Z7 Neuromusc.  > 150%  (white badge ink)
    ];

    // Returns high-contrast ink color for Z1..Z7 power zone pills (zoneIdx is 1-based: 1..7).
    // Night Z1..Z5 use bright MIP fills requiring black ink; Night Z6..Z7 and all Day pills use white ink.
    function getZoneBadgeTextColor(zoneIdx as Number, isNight as Boolean) as Number {
        if (isNight && zoneIdx >= 1 && zoneIdx <= 5) {
            return 0x000000;
        }
        return 0xFFFFFF;
    }

    // Returns ECG ink color inside the 5-zone heart icon (black on bright Night hearts, white on dark Day hearts).
    function getHeartTextColor(isNight as Boolean) as Number {
        return isNight ? NIGHT_HEART_TEXT : HEART_TEXT;
    }
}
