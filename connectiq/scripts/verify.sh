#!/usr/bin/env bash
# [INPUT]: Reads connectiq/manifest.xml, monkey.jungle, resources*/**/*.xml, source/*.mc, tools/*.swift, and CLAUDE.md files; invokes Connect IQ SDK (monkeyc, monkeydo) and OpenJDK 21 in full mode.
# [OUTPUT]: Exits 0 only when all 4-tier static/font/icon gates, 7-device strict compile (-l 3 -w, zero warnings), Connect IQ Store .iq package integrity, 4-tier VM unit tests (name-checked), and 4-tier live simulator smoke pass.
# [POS]: Consolidated local and CI quality gate entrypoint (shackles_constitution hard gate) for VeloGlance Edge Series.
# [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONNECTIQ_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
REPO_ROOT="$(cd "$CONNECTIQ_DIR/.." && pwd)"

STATIC_ONLY=0
SKIP_SMOKE=0
MIN_TESTS="${MIN_TESTS:-$(wc -l < "$SCRIPT_DIR/test-inventory.txt" | tr -d ' ')}"
TIER_DEVICES="${TIER_DEVICES:-edge540 edge1040 edge550 edge1050}"

discover_ciq_sdk() {
    local base
    for base in "$HOME/Library/Application Support/Garmin/ConnectIQ/Sdks" "$HOME/.Garmin/ConnectIQ/Sdks"; do
        if [[ -d "$base" ]]; then
            local latest
            latest="$(find "$base" -maxdepth 1 -mindepth 1 -type d -name 'connectiq-sdk-*' 2>/dev/null | sort | tail -n 1 || true)"
            if [[ -n "$latest" ]]; then
                echo "$latest"
                return 0
            fi
        fi
    done
    return 1
}

discover_java_home() {
    if [[ -x "/usr/libexec/java_home" ]]; then
        /usr/libexec/java_home -v 21 2>/dev/null && return 0
    fi
    if [[ -d "/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home" ]]; then
        echo "/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home"
        return 0
    fi
    if command -v java >/dev/null 2>&1; then
        local jbin
        jbin="$(command -v java)"
        echo "$(cd "$(dirname "$jbin")/.." && pwd)"
        return 0
    fi
    return 1
}

CIQ_SDK="${CIQ_SDK:-$(discover_ciq_sdk || true)}"
JAVA_HOME="${JAVA_HOME:-$(discover_java_home || true)}"
SIGNING_KEY="${SIGNING_KEY:-}"

usage() {
    cat <<'EOF'
Usage: verify.sh [--static-only] [--package] [--no-smoke] [-h|--help]

Options:
  --static-only   Run zero-SDK static, 4-tier BMFont/icon, pixel-budget, anti-pattern, and GEB gates only.
  --package       Accepted for backwards compatibility (full mode always exports the 7-device Store .iq package).
  --no-smoke      Skip live simulator smoke after VM unit tests (still compiles all 7 devices & exports .iq).
  -h, --help      Show this help message.

Environment overrides:
  CIQ_SDK         Connect IQ SDK directory
  JAVA_HOME       OpenJDK 21 home directory
  SIGNING_KEY     Path to Garmin developer signing key (.der); never read or printed by this script
  TIER_DEVICES    Space-separated representative devices for VM tests & smoke (default: edge540 edge1040 edge550 edge1050)
  MIN_TESTS       Minimum passing simulator unit tests required per tier (default: test-inventory.txt line count)
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --static-only)
            STATIC_ONLY=1
            shift
            ;;
        --package)
            shift
            ;;
        --no-smoke)
            SKIP_SMOKE=1
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "[FAIL] Unknown argument: $1" >&2
            usage >&2
            exit 2
            ;;
    esac
done

echo "=== [Gate 1] Static, 4-Tier Resource, Pixel-Budget, Anti-Pattern & GEB Checks ==="
python3 - "$REPO_ROOT" "$CONNECTIQ_DIR" <<'PYEOF'
import os
import re
import struct
import subprocess
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

repo_root = Path(sys.argv[1]).resolve()
connectiq_dir = Path(sys.argv[2]).resolve()

errors = []

def fail(msg: str) -> None:
    errors.append(msg)

# 1. XML well-formedness on manifest.xml and all resources*/**/*.xml
manifest_path = connectiq_dir / "manifest.xml"
xml_files = [manifest_path]
for res_dir in sorted(connectiq_dir.glob("resources*")):
    if res_dir.is_dir():
        xml_files.extend(sorted(res_dir.rglob("*.xml")))

parsed_xml = {}
for xf in xml_files:
    if not xf.exists():
        fail(f"Missing required XML file: {xf.relative_to(repo_root)}")
        continue
    try:
        parsed_xml[xf] = ET.parse(xf)
    except ET.ParseError as exc:
        fail(f"Invalid XML in {xf.relative_to(repo_root)}: {exc}")

# Verify manifest version & exact modern Edge product matrix (no legacy 30-series)
manifest_version = ""
manifest_products = []
EXPECTED_PRODUCTS = {"edge540", "edge840", "edge1040", "edge550", "edge850", "edge1050", "edge1060"}
FORBIDDEN_LEGACY = {"edge530", "edge830", "edge1030", "edge1030plus", "edge1030bontrager", "edge130", "edge130plus", "edge520plus", "edge820"}

if manifest_path in parsed_xml:
    root = parsed_xml[manifest_path].getroot()
    app_el = None
    for el in root.iter():
        if el.tag.endswith("application"):
            app_el = el
        elif el.tag.endswith("product"):
            pid = el.attrib.get("id", "").strip()
            if pid:
                manifest_products.append(pid)
    if app_el is None or not app_el.attrib.get("version", "").strip():
        fail("connectiq/manifest.xml: missing non-empty iq:application version attribute")
    else:
        manifest_version = app_el.attrib.get("version", "").strip()
    prod_set = set(manifest_products)
    missing_prods = sorted(EXPECTED_PRODUCTS - prod_set)
    extra_prods = sorted(prod_set - EXPECTED_PRODUCTS)
    legacy_prods = sorted(prod_set & FORBIDDEN_LEGACY)
    if missing_prods:
        fail(f"connectiq/manifest.xml: missing required Edge product(s): {', '.join(missing_prods)}")
    if extra_prods:
        fail(f"connectiq/manifest.xml: unexpected product(s) outside 7-device matrix: {', '.join(extra_prods)}")
    if legacy_prods:
        fail(f"connectiq/manifest.xml: legacy unsupported 30-series/older product(s) present: {', '.join(legacy_prods)}")

# 2. Collect strings, properties, drawables, fonts & check bilingual parity
def collect_string_ids(res_base: Path) -> set[str]:
    ids = set()
    for xf, tree in parsed_xml.items():
        try:
            xf.relative_to(res_base)
        except ValueError:
            continue
        for el in tree.getroot().iter("string"):
            sid = el.attrib.get("id")
            if sid:
                ids.add(sid)
    return ids

eng_dir = connectiq_dir / "resources"
zhs_dir = connectiq_dir / "resources-zhs"
zht_dir = connectiq_dir / "resources-zht"
eng_strings = collect_string_ids(eng_dir)
zhs_strings = collect_string_ids(zhs_dir)
zht_strings = collect_string_ids(zht_dir)

if not eng_strings:
    fail("No <string id=...> entries found under connectiq/resources/")
for lang_label, lang_strings in [("resources-zhs", zhs_strings), ("resources-zht", zht_strings)]:
    if not lang_strings:
        fail(f"No <string id=...> entries found under connectiq/{lang_label}/")
    if eng_strings != lang_strings:
        only_eng = sorted(eng_strings - lang_strings)
        only_lang = sorted(lang_strings - eng_strings)
        if only_eng:
            fail(f"String IDs missing in {lang_label}: {', '.join(only_eng)}")
        if only_lang:
            fail(f"Extra string IDs only in {lang_label}: {', '.join(only_lang)}")

# Enforce read-only Garmin native FTP & Power Zones contract in settings.xml (no manual FTP override)
settings_xml = eng_dir / "settings" / "settings.xml"
if settings_xml in parsed_xml:
    sroot = parsed_xml[settings_xml].getroot()
    readonly_keys = set()
    for s_el in sroot.iter("setting"):
        pkey = s_el.attrib.get("propertyKey", "")
        cfg = s_el.find("settingConfig")
        if pkey == "@Properties.fallbackFtp":
            fail("settings.xml: manual fallbackFtp setting must be removed (auto-follow Garmin native FTP)")
        if cfg is not None and cfg.attrib.get("readonly") == "true":
            readonly_keys.add(pkey)
        if pkey == "@Properties.wPrimeJoules" and cfg is not None:
            wmin = int(cfg.attrib.get("min", "0"))
            if wmin < 1000:
                fail(f"settings.xml: wPrimeJoules min={wmin} < 1000 (must match TelemetrySession floor)")
    for req_ro in ("@Properties.detectedFtp", "@Properties.detectedPowerZones", "@Properties.detectedWeight"):
        if req_ro not in readonly_keys:
            fail(f"settings.xml: {req_ro} must be present with readonly=\"true\"")
    # Exact 22-item top-level settings.xml <-> SettingsMenu.mc 1:1 parity hard gate + 22-item favoriteMetricsGroup check
    xml_settings = []
    list_entries = {}
    numeric_bounds = {}
    settings_el = sroot.find("settings")
    top_settings = [el for el in settings_el if el.tag == "setting"] if settings_el is not None else []
    for s_el in top_settings:
        pkey = s_el.attrib.get("propertyKey", "").replace("@Properties.", "")
        title_id = s_el.attrib.get("title", "").replace("@Strings.", "")
        xml_settings.append((pkey, title_id))
        cfg = s_el.find("settingConfig")
        if cfg is not None and cfg.attrib.get("type") == "list":
            list_entries[pkey] = [e.attrib.get("value", "") for e in cfg.findall("listEntry")]
        elif cfg is not None and cfg.attrib.get("type") == "numeric":
            numeric_bounds[pkey] = (int(cfg.attrib.get("min", "0")), int(cfg.attrib.get("max", "0")))
        elif pkey == "quickMetricsOnly" and (cfg is None or cfg.attrib.get("type") != "boolean"):
            fail("settings.xml: quickMetricsOnly must use settingConfig type=\"boolean\"")
    if list_entries.get("topTimeMode") != ["0", "1"]:
        fail(f"settings.xml: topTimeMode must expose ['0', '1'], got {list_entries.get('topTimeMode')}")
    if list_entries.get("powerWindow") != ["3", "1", "10", "30"]:
        fail(f"settings.xml: powerWindow must expose ['3', '1', '10', '30'], got {list_entries.get('powerWindow')}")
    if list_entries.get("speedSubLeft") != ["0", "1", "2"]:
        fail(f"settings.xml: speedSubLeft must expose ['0', '1', '2'], got {list_entries.get('speedSubLeft')}")
    if list_entries.get("rightLayout") != ["1", "2", "3"]:
        fail(f"settings.xml: rightLayout must expose ['1', '2', '3'] (no Off), got {list_entries.get('rightLayout')}")
    for ck in ("powerSubCount", "bottomSlotCount"):
        if list_entries.get(ck) != ["0", "1", "2", "3"]:
            fail(f"settings.xml: {ck} must expose ['0', '1', '2', '3'], got {list_entries.get(ck)}")
    if list_entries.get("sparklineMode") != ["0", "1"]:
        fail(f"settings.xml: sparklineMode must expose ['0', '1'], got {list_entries.get('sparklineMode')}")
    EXPECTED_22 = ["0", "10", "1", "3", "4", "11", "12", "2", "5", "7", "23", "8", "9", "22", "19", "13", "14", "15", "16", "18", "21", "6"]
    for sk in ("rightSlot1", "rightSlot2", "rightSlot3", "powerSubLeft", "powerSubMid", "powerSubRight", "bottomSlotLeft", "bottomSlotMid", "bottomSlotRight"):
        if list_entries.get(sk) != EXPECTED_22:
            fail(f"settings.xml: {sk} must expose exact unified 22 entries (4 locked categories, no Descent/Blank), got {list_entries.get(sk)}")
    fav_group = settings_el.find("group[@id='favoriteMetricsGroup']") if settings_el is not None else None
    if fav_group is None:
        fail("settings.xml: missing <group id=\"favoriteMetricsGroup\"> for phone metric filter checkboxes")
    else:
        fav_keys = []
        for s_el in fav_group.findall("setting"):
            pkey = s_el.attrib.get("propertyKey", "").replace("@Properties.", "")
            cfg = s_el.find("settingConfig")
            if cfg is None or cfg.attrib.get("type") != "boolean":
                fail(f"settings.xml: favoriteMetricsGroup item {pkey} must be boolean")
            fav_keys.append(pkey)
        expected_qm = [f"qm{mid}" for mid in EXPECTED_22]
        if fav_keys != expected_qm:
            fail(f"settings.xml: favoriteMetricsGroup must expose exact 22 qm* booleans in order, got {fav_keys}")
    qm_prop = parsed_xml[settings_xml].getroot().find("./properties/property[@id='quickMetricsOnly']")
    if qm_prop is None or (qm_prop.text or "").strip().lower() != "false":
        fail("settings.xml: quickMetricsOnly property must default to false")
    menu_mc = connectiq_dir / "source" / "SettingsMenu.mc"
    if menu_mc.is_file():
        mtxt = menu_mc.read_text(encoding="utf-8")
        mtxt_code = re.sub(r"//.*", "", mtxt)
        for forbidden_api in ("switchToView", "pushView"):
            if re.search(rf"\b{forbidden_api}\s*\(", mtxt_code):
                fail(f"SettingsMenu.mc: forbidden WatchUi.{forbidden_api}() detected (single-level Menu2 invariant)")
        menu_items = re.findall(
            r"push(?:Item|Metric|Toggle)\s*\(\s*Rez\.Strings\.([A-Za-z0-9_]+)\s*,.*?:([A-Za-z0-9_]+)\s*\)",
            mtxt,
        )
        menu_pairs = [(sym, tid) for tid, sym in menu_items]
        if menu_pairs != xml_settings:
            fail(f"SettingsMenu.mc <-> settings.xml 22-item 1:1 parity mismatch: menu={menu_pairs} != xml={xml_settings}")
        # Verify on-device nextCp/nextWp arithmetic steppers cover full XML numeric bounds (no wraparound data loss)
        for fn_name, prop_key, cap_lo, cap_hi in [("nextCp", "criticalPower", 0, 600), ("nextWp", "wPrimeJoules", 1000, 50000)]:
            if prop_key not in numeric_bounds:
                fail(f"settings.xml: missing numeric bounds for {prop_key}")
            else:
                lo, hi = numeric_bounds[prop_key]
                if f"function {fn_name}(" not in mtxt or f"return {lo};" not in mtxt or f"cur < {hi}" not in mtxt or lo != cap_lo or hi != cap_hi:
                    fail(f"SettingsMenu.mc: {fn_name} bounds must cover settings.xml {prop_key} [{lo}..{hi}]")

prop_ids = set()
drawable_ids = set()
font_ids = set()
for xf, tree in parsed_xml.items():
    try:
        xf.relative_to(eng_dir)
    except ValueError:
        continue
    for el in tree.getroot().iter():
        if el.tag == "property" and el.attrib.get("id"):
            prop_ids.add(el.attrib["id"])
        elif el.tag == "bitmap" and el.attrib.get("id"):
            drawable_ids.add(el.attrib["id"])
        elif el.tag == "font" and el.attrib.get("id"):
            font_ids.add(el.attrib["id"])

# Verify @Strings / @Properties / @Drawables references across XML files
ref_re = re.compile(r"@(Strings|Properties|Drawables)\.([A-Za-z0-9_]+)")
for xf in xml_files:
    if not xf.exists():
        continue
    txt = xf.read_text(encoding="utf-8")
    for kind, ref_id in ref_re.findall(txt):
        if kind == "Strings" and ref_id not in eng_strings:
            fail(f"{xf.relative_to(repo_root)}: unresolved @Strings.{ref_id}")
        elif kind == "Properties" and ref_id not in prop_ids:
            fail(f"{xf.relative_to(repo_root)}: unresolved @Properties.{ref_id}")
        elif kind == "Drawables" and ref_id not in drawable_ids:
            fail(f"{xf.relative_to(repo_root)}: unresolved @Drawables.{ref_id}")

# 3. Validate ALL 4 BMFont tiers + exact 5 launcher icon dimensions + 5-band pixel budgets per tier
def sx_for(canvas_w: int, ref_px: int) -> int:
    if canvas_w == 246:
        return ref_px
    v = ((ref_px * canvas_w) + 123) // 246
    return 1 if (ref_px > 0 and v < 1) else v

REQUIRED_GLYPHS = {
    "barlow_68.fnt": "0123456789-",
    "barlow_50.fnt": "0123456789-",
    "barlow_44.fnt": "0123456789.-",
    "barlow_36.fnt": "0123456789-/",
    "barlow_24.fnt": "0123456789.+:-/%",
    "barlow_zone.fnt": "Z0123456789-:.+/%°",
    "barlow_sub_17.fnt": "0123456789.:/%+-°'> ABCDEFGHIJKLMNOPQRSTUVWXYZabcfghiklmpst",
    "barlow_wo.fnt": "0123456789:-+/W>ACDENOPRTU",
    "barlow_lbl_13.fnt": "0123456789.:/%+-°'> ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz",
    "barlow_micro_8.fnt": "0123456789AMP",
}

FONT_TIERS = [
    ("resources",         246, "Tier S (540/840)"),
    ("resources-edge-m",  282, "Tier M (1040)"),
    ("resources-edge-l",  420, "Tier L (550/850)"),
    ("resources-edge-xl", 480, "Tier XL (1050/1060)"),
]

page_file_re = re.compile(r'file="([^"]+)"')
common_re = re.compile(r"^common\s+(.*)$", re.M)
char_kv_re = re.compile(r"(\w+)=(-?\d+)")
total_bmfonts = 0

for tier_dir_name, canvas_w, tier_label in FONT_TIERS:
    fonts_xml = connectiq_dir / tier_dir_name / "fonts" / "fonts.xml"
    if fonts_xml not in parsed_xml:
        fail(f"Missing {fonts_xml.relative_to(repo_root)} for {tier_label}")
        continue
    fonts_dir = fonts_xml.parent
    font_advances: dict[str, dict[int, int]] = {}
    tier_font_ids = set()

    for el in parsed_xml[fonts_xml].getroot().iter("font"):
        fid = el.attrib.get("id", "<unnamed>")
        fname = el.attrib.get("filename", "")
        tier_font_ids.add(fid)
        if not fname:
            fail(f"{fonts_xml.relative_to(repo_root)}: font '{fid}' missing filename attribute")
            continue
        fnt_path = fonts_dir / fname
        if not fnt_path.is_file() or fnt_path.stat().st_size == 0:
            fail(f"{fonts_xml.relative_to(repo_root)}: missing or empty font file {fnt_path.relative_to(repo_root)}")
            continue
        total_bmfonts += 1
        fnt_text = fnt_path.read_text(encoding="utf-8", errors="replace")
        cm = common_re.search(fnt_text)
        common_kv = {k: int(v) for k, v in char_kv_re.findall(cm.group(1))} if cm else {}
        line_h = common_kv.get("lineHeight", 0)
        base_h = common_kv.get("base", 0)
        scale_w = common_kv.get("scaleW", 0)
        scale_h = common_kv.get("scaleH", 0)

        pages = page_file_re.findall(fnt_text)
        png_w, png_h = scale_w, scale_h
        if not pages:
            fail(f"{fnt_path.relative_to(repo_root)}: missing page file= entry")
        else:
            for png_name in pages:
                png_path = fonts_dir / png_name
                if not png_path.is_file() or png_path.stat().st_size == 0:
                    fail(f"{fonts_xml.relative_to(repo_root)}: missing or empty sheet {png_path.relative_to(repo_root)}")
                else:
                    hdr = png_path.read_bytes()[:24]
                    if len(hdr) >= 24 and hdr[:8] == b"\x89PNG\r\n\x1a\n":
                        png_w, png_h = struct.unpack(">II", hdr[16:24])
                        if scale_w > 0 and scale_h > 0 and (png_w, png_h) != (scale_w, scale_h):
                            fail(f"{fnt_path.relative_to(repo_root)}: PNG {png_w}x{png_h} != common scale {scale_w}x{scale_h}")

        adv_map: dict[int, int] = {}
        char_count = 0
        for ln in fnt_text.splitlines():
            if not ln.startswith("char "):
                continue
            kv = {k: int(v) for k, v in char_kv_re.findall(ln)}
            if not {"id", "x", "y", "width", "height", "xoffset", "yoffset", "xadvance"}.issubset(kv):
                continue
            char_count += 1
            cid, cx, cy, w, h = kv["id"], kv["x"], kv["y"], kv["width"], kv["height"]
            xoff, yoff, xadv = kv["xoffset"], kv["yoffset"], kv["xadvance"]
            adv_map[cid] = xadv
            ch_repr = chr(cid) if 32 <= cid < 127 else f"#{cid}"
            if xoff < 0 or (xoff + w) > xadv:
                fail(f"{fnt_path.relative_to(repo_root)}: glyph '{ch_repr}' violates CIQ zero-clip ({xoff}+{w} > {xadv})")
            if png_w > 0 and png_h > 0 and (cx + w > png_w or cy + h > png_h):
                fail(f"{fnt_path.relative_to(repo_root)}: glyph '{ch_repr}' exceeds PNG bounds {png_w}x{png_h}")
            if line_h > 0 and (yoff + h) > line_h:
                fail(f"{fnt_path.relative_to(repo_root)}: glyph '{ch_repr}' exceeds lineHeight ({yoff}+{h} > {line_h})")
            if 48 <= cid <= 57 and base_h > 0 and h > base_h:
                fail(f"{fnt_path.relative_to(repo_root)}: digit '{ch_repr}' height {h} > base {base_h}")
        if char_count == 0:
            fail(f"{fnt_path.relative_to(repo_root)}: no 'char' entries parsed")
        font_advances[fname] = adv_map

    if tier_font_ids != font_ids:
        fail(f"{tier_label}: font ID mismatch vs base resources/fonts/fonts.xml")

    def text_px(fnt_name: str, s: str) -> int:
        adv = font_advances.get(fnt_name, {})
        missing = [ch for ch in s if ord(ch) not in adv]
        if missing:
            fail(f"{tier_dir_name}/{fnt_name}: missing required glyph(s) {''.join(sorted(set(missing)))}")
            return 0
        return sum(adv[ord(ch)] for ch in s)

    for f_name, req in REQUIRED_GLYPHS.items():
        if f_name not in font_advances:
            fail(f"[{tier_label}] Missing required BMFont file '{f_name}' in {tier_dir_name}/fonts/")
        else:
            text_px(f_name, req)

    # Strict Tabular Figures invariant: all 8 numeric telemetry fonts share exact equal xadvance across '0'..'9'
    TABULAR_FONTS = (
        "barlow_68.fnt", "barlow_50.fnt", "barlow_44.fnt", "barlow_36.fnt",
        "barlow_24.fnt", "barlow_zone.fnt", "barlow_sub_17.fnt", "barlow_wo.fnt",
    )
    for tf_name in TABULAR_FONTS:
        adv_map = font_advances.get(tf_name, {})
        digit_advs = {adv_map[ord(d)] for d in "0123456789" if ord(d) in adv_map}
        if len(digit_advs) != 1:
            fail(f"[{tier_label}] {tf_name} violates tabular numerals invariant: digit xadvance set={sorted(digit_advs)}")

    # 7-Band Extreme X-Axis Pixel-Budget & Zero-Shrink Invariants scaled identically to RenderMetrics.sx(refPx)
    bar_margin_x = sx_for(canvas_w, 9)
    margin_x = sx_for(canvas_w, 12)
    margin_r = canvas_w - margin_x
    pipe_w = 2 if canvas_w >= 380 else 1

    # (1) Bottom bar Metric & Statute: standard rides stay in fSubVal; extreme 5-digit ft fits in Tier-2 fLbl
    if {"barlow_sub_17.fnt", "barlow_lbl_13.fnt"}.issubset(font_advances):
        max_bar_w = canvas_w - (bar_margin_x * 2) - sx_for(canvas_w, 2)
        fixed_bot_t1 = (
            sx_for(canvas_w, 11) + sx_for(canvas_w, 8) + sx_for(canvas_w, 12) + (pipe_w * 2)
            + (sx_for(canvas_w, 2) * 3) + (sx_for(canvas_w, 4) * 4)
        )
        for label, d_u, e_u, d_n, a_n, alt_n in [
            ("Metric century", "km", "m", "144", "2444", "2444"),
            ("Statute climb", "mi", "ft", "44.4", "4444", "4444"),
        ]:
            fw_sub = (
                fixed_bot_t1 + text_px("barlow_lbl_13.fnt", d_u) + (text_px("barlow_lbl_13.fnt", e_u) * 2)
                + text_px("barlow_sub_17.fnt", d_n + a_n + alt_n)
            )
            if fw_sub > max_bar_w:
                fail(f"[{tier_label}] Bottom-bar {label} prematurely shrinks fSubVal: {fw_sub}px > {max_bar_w}px")

        fixed_bot_t2 = (
            sx_for(canvas_w, 11) + sx_for(canvas_w, 8) + sx_for(canvas_w, 12) + (pipe_w * 2)
            + (sx_for(canvas_w, 2) * 3) + (sx_for(canvas_w, 3) * 4)
        )
        for label, sample in [
            ("Metric", "999km9999m4500m"),
            ("Statute", "999mi32800ft14500ft"),
            ("Statute dual-VAM", "222mi2222ft/h2222ft/h"),
        ]:
            fw = text_px("barlow_lbl_13.fnt", sample) + fixed_bot_t2
            if fw > max_bar_w:
                fail(f"[{tier_label}] Bottom-bar {label} extreme width {fw}px > {max_bar_w}px")

    # (2) Top bar: 24h (all <10h rides) stays in fSubVal; 12h+PM & 12h+ extreme fits Tier-2 (full-size clock NEVER shrinks)
    if {"barlow_zone.fnt", "barlow_sub_17.fnt", "barlow_lbl_13.fnt", "barlow_micro_8.fnt"}.issubset(font_advances):
        usable_top = (margin_r - sx_for(canvas_w, 2)) - margin_x
        top_24h = (
            text_px("barlow_zone.fnt", "22:44") + sx_for(canvas_w, 6)
            + text_px("barlow_micro_8.fnt", "4") + sx_for(canvas_w, 1)
            + text_px("barlow_sub_17.fnt", "44:44") + (sx_for(canvas_w, 2) * 2)
            + text_px("barlow_sub_17.fnt", "/") + text_px("barlow_sub_17.fnt", "4:44:44")
        )
        if top_24h > usable_top:
            fail(f"[{tier_label}] Top-bar 24h <10h prematurely shrinks fSubVal: {top_24h}px > {usable_top}px")

        top_w = (
            text_px("barlow_zone.fnt", "12:59") + sx_for(canvas_w, 2) + text_px("barlow_micro_8.fnt", "PM")
            + sx_for(canvas_w, 6) + text_px("barlow_micro_8.fnt", "12") + sx_for(canvas_w, 1)
            + text_px("barlow_lbl_13.fnt", "59:59") + (sx_for(canvas_w, 1) * 2)
            + text_px("barlow_lbl_13.fnt", "/") + text_px("barlow_lbl_13.fnt", "12:59:59")
        )
        if top_w > usable_top:
            fail(f"[{tier_label}] Top-bar 12h+12h+ budget {top_w}px > {usable_top}px")

    # (3) Band 4 HR & Cadence: ALL 3-digit values (100..240 bpm/rpm) stay full-size barlow_36 with zero Z5 pill clip & zero '/' collision
    if "barlow_36.fnt" in font_advances:
        slash_x = sx_for(canvas_w, 125)
        slash_w = text_px("barlow_36.fnt", "/")
        slash_left = slash_x - ((slash_w + 1) // 2)
        slash_right = slash_x + (slash_w // 2)
        hr_text_x = sx_for(canvas_w, 37)
        pill_x = margin_x - sx_for(canvas_w, 2)
        pill_rpad = sx_for(canvas_w, 5)
        pill_gap = sx_for(canvas_w, 2)
        max_pill_w = slash_left - pill_x - pill_gap
        max_bio_w = slash_left - hr_text_x - pill_rpad - pill_gap
        for val in range(100, 241):
            w_val = text_px("barlow_36.fnt", str(val))
            if w_val > max_bio_w:
                fail(f"[{tier_label}] Band 4 HR/Cad '{val}' ({w_val}px) > dynamic maxBioW ({max_bio_w}px) -> unexpected shrink!")
                break
            pill_w = (hr_text_x - pill_x) + w_val + pill_rpad
            if pill_w > max_pill_w:
                fail(f"[{tier_label}] Band 4 Z5 pill '{val}' ({pill_w}px) > maxPillW ({max_pill_w}px) -> pill clips right edge!")
                break
        # Verify worst-case 3-digit Cadence crank icon stays cleanly clear of center '/'
        cad_w = text_px("barlow_36.fnt", "144")
        cad_over = 2 if canvas_w >= 400 else 1
        cad_x = sx_for(canvas_w, 165)
        crank_cx = sx_for(canvas_w, 148)
        if cad_x + cad_w + cad_over > margin_r:
            cad_x = margin_r - cad_w - cad_over
            crank_cx = max(cad_x - sx_for(canvas_w, 17), sx_for(canvas_w, 143))
        crank_left = crank_cx - sx_for(canvas_w, 6) - (sx_for(canvas_w, 2) // 2)
        if crank_left <= slash_right + 1:
            fail(f"[{tier_label}] Band 4 3-digit Cadence crank left ({crank_left}px) collides with '/' right ({slash_right}px)")

    # (4) Power Hero 3-digit ("888" in barlow_68) & 4-digit sprint ("2488" in barlow_50) never fall back to fSpeed;
    # 1s/3s/10s/30s window unit labels all stay <= Z-badge width so rightColW never shifts across windows
    if {"barlow_68.fnt", "barlow_50.fnt", "barlow_zone.fnt", "barlow_lbl_13.fnt"}.issubset(font_advances):
        badge_w = max(text_px("barlow_zone.fnt", "Z4") + sx_for(canvas_w, 15), sx_for(canvas_w, 46))
        for win_u in ("1s W", "3s W", "10s W", "30s W"):
            if text_px("barlow_lbl_13.fnt", win_u) > badge_w:
                fail(f"[{tier_label}] Power Hero window label '{win_u}' exceeds badgeW ({badge_w}px) -> anchor drift!")
        right_col = max(badge_w, text_px("barlow_lbl_13.fnt", "30s W"))
        hero_limit = sx_for(canvas_w, 224)
        over3 = 4 if canvas_w >= 400 else 3 if canvas_w >= 280 else 2
        hero3_w = text_px("barlow_68.fnt", "444") + over3 + sx_for(canvas_w, 5) + right_col
        if hero3_w > hero_limit:
            fail(f"[{tier_label}] Power Hero 3-digit budget {hero3_w}px > {hero_limit}px")
        over4 = 3 if canvas_w >= 400 else 2
        hero4_w = text_px("barlow_50.fnt", "2444") + over4 + sx_for(canvas_w, 5) + right_col
        if hero4_w > hero_limit:
            fail(f"[{tier_label}] Power Hero 4-digit budget {hero4_w}px > {hero_limit}px")

    # (5) Power Sub-Row: ALL 7 right-slot worst cases stay in full-size fSubVal with zero shrink
    if {"barlow_sub_17.fnt", "barlow_lbl_13.fnt"}.issubset(font_advances):
        psub_prefix = (
            text_px("barlow_lbl_13.fnt", "NP") + sx_for(canvas_w, 2) + text_px("barlow_sub_17.fnt", "444")
            + (sx_for(canvas_w, 5) * 2) + pipe_w
            + text_px("barlow_lbl_13.fnt", "30s") + sx_for(canvas_w, 2) + text_px("barlow_sub_17.fnt", "444")
            + (sx_for(canvas_w, 5) * 2) + pipe_w
        )
        psub_limit = sx_for(canvas_w, 222)
        slot3_cases = [
            ("AP",        text_px("barlow_lbl_13.fnt", "AP") + sx_for(canvas_w, 2) + text_px("barlow_sub_17.fnt", "444")),
            ("W' W4",     (sx_for(canvas_w, 4) * 2) + text_px("barlow_lbl_13.fnt", "W'") + sx_for(canvas_w, 2) + text_px("barlow_sub_17.fnt", "20%")),
            ("L/R",       text_px("barlow_sub_17.fnt", "50%-50%")),
            ("Gear",      text_px("barlow_lbl_13.fnt", "G") + sx_for(canvas_w, 2) + text_px("barlow_sub_17.fnt", "2-12")),
            ("IF",        text_px("barlow_lbl_13.fnt", "IF") + sx_for(canvas_w, 2) + text_px("barlow_sub_17.fnt", "1.05")),
            ("TSS",       text_px("barlow_lbl_13.fnt", "TSS") + sx_for(canvas_w, 2) + text_px("barlow_sub_17.fnt", "999")),
            ("MAX 4d",    text_px("barlow_lbl_13.fnt", "MAX") + sx_for(canvas_w, 2) + text_px("barlow_sub_17.fnt", "1444")),
            ("kcal 4d",   text_px("barlow_sub_17.fnt", "3500") + sx_for(canvas_w, 1) + text_px("barlow_lbl_13.fnt", "kcal")),
            ("W/kg 12.5", text_px("barlow_sub_17.fnt", "12.5") + sx_for(canvas_w, 1) + text_px("barlow_lbl_13.fnt", "W/kg")),
            ("W/kg 99.9", text_px("barlow_sub_17.fnt", "99.9") + sx_for(canvas_w, 1) + text_px("barlow_lbl_13.fnt", "W/kg")),
        ]
        for s3_name, s3_w in slot3_cases:
            if (psub_prefix + s3_w) > psub_limit:
                fail(f"[{tier_label}] Power Sub-Row {s3_name} budget {psub_prefix + s3_w}px > {psub_limit}px")
        # Also verify worst-case 3-widest custom combo (50%-50% | MAX 1444 | 3500 kcal) fits cleanly in Tier-2 fLbl
        p3_t2 = (
            text_px("barlow_lbl_13.fnt", "50%-50%")
            + (sx_for(canvas_w, 4) * 2) + pipe_w
            + text_px("barlow_lbl_13.fnt", "MAX") + sx_for(canvas_w, 2) + text_px("barlow_lbl_13.fnt", "1444")
            + (sx_for(canvas_w, 4) * 2) + pipe_w
            + text_px("barlow_lbl_13.fnt", "3500") + sx_for(canvas_w, 1) + text_px("barlow_lbl_13.fnt", "kcal")
        )
        if p3_t2 > psub_limit:
            fail(f"[{tier_label}] Power Sub-Row 3-widest Tier-2 budget {p3_t2}px > {psub_limit}px")

    # Map (canvas_w, ref_h) -> canvas_h for vertical dual-slot ink clearance gate
    TIER_CANVAS_H = {246: 322, 282: 470, 420: 600, 480: 800}
    font_meta: dict[str, tuple[int, int, dict[int, tuple[int, int]]]] = {}
    for fn_meta in ("barlow_68.fnt", "barlow_44.fnt", "barlow_36.fnt", "barlow_zone.fnt", "barlow_sub_17.fnt", "barlow_lbl_13.fnt"):
        fp = connectiq_dir / tier_dir_name / "fonts" / fn_meta
        if fp.is_file():
            ftxt = fp.read_text(encoding="utf-8", errors="replace")
            fcm = common_re.search(ftxt)
            fckv = {k: int(v) for k, v in char_kv_re.findall(fcm.group(1))} if fcm else {}
            yb_map: dict[int, tuple[int, int]] = {}
            for fln in ftxt.splitlines():
                if fln.startswith("char "):
                    fkv = {k: int(v) for k, v in char_kv_re.findall(fln)}
                    if {"id", "yoffset", "height"}.issubset(fkv):
                        yb_map[fkv["id"]] = (fkv["yoffset"], fkv["yoffset"] + fkv["height"])
            font_meta[fn_meta] = (fckv.get("lineHeight", 0), fckv.get("base", 0), yb_map)

    # (6) Speed sub-row (LP/MAX/Workout) locked <= dynamic speedSubMaxW, gray vertical divider, & Upper-Right 1/2/3-slot budgets
    if {"barlow_44.fnt", "barlow_24.fnt", "barlow_zone.fnt", "barlow_sub_17.fnt", "barlow_wo.fnt", "barlow_lbl_13.fnt"}.issubset(font_advances):
        spd_over = 3 if canvas_w >= 400 else 2
        spd_unit_w = max(text_px("barlow_lbl_13.fnt", "km"), text_px("barlow_lbl_13.fnt", "/h"))
        spd_right = margin_x + text_px("barlow_44.fnt", "88.8") + spd_over + sx_for(canvas_w, 3) + spd_unit_w
        spd_limit = spd_right - margin_x
        div_x = spd_right + sx_for(canvas_w, 4)
        slot_l = div_x + pipe_w + sx_for(canvas_w, 4)
        slot_w = margin_r - slot_l
        # LP/AVG stays unshrunk fSubVal; MAX/AVG fits Tier-2 fLbl inside speedSubMaxW
        lp_avg_w = (
            text_px("barlow_lbl_13.fnt", "LP") + sx_for(canvas_w, 2) + text_px("barlow_sub_17.fnt", "44.4")
            + (sx_for(canvas_w, 2) * 2) + text_px("barlow_lbl_13.fnt", "/")
            + text_px("barlow_lbl_13.fnt", "AVG") + sx_for(canvas_w, 2) + text_px("barlow_sub_17.fnt", "44.4")
        )
        if lp_avg_w > spd_limit:
            fail(f"[{tier_label}] Speed LP/AVG sub-row {lp_avg_w}px > speedSubMaxW ({spd_limit}px)")
        max_avg_t2 = (
            text_px("barlow_lbl_13.fnt", "MAX") + sx_for(canvas_w, 2) + text_px("barlow_lbl_13.fnt", "44.4")
            + (sx_for(canvas_w, 2) * 2) + text_px("barlow_lbl_13.fnt", "/")
            + text_px("barlow_lbl_13.fnt", "AVG") + sx_for(canvas_w, 2) + text_px("barlow_lbl_13.fnt", "44.4")
        )
        if max_avg_t2 > spd_limit:
            fail(f"[{tier_label}] Speed MAX/AVG T2 {max_avg_t2}px > speedSubMaxW ({spd_limit}px)")
        # Workout retains 03:42 & W via 0.80x condensed FontWorkout; extreme 1:15:00/1000-1200W fits T2 fLbl <= speedSubMaxW
        wo_main_w = (
            text_px("barlow_wo.fnt", "03:42") + (sx_for(canvas_w, 1) * 2) + text_px("barlow_wo.fnt", "/")
            + text_px("barlow_wo.fnt", "265-285") + text_px("barlow_wo.fnt", "W")
        )
        if wo_main_w > spd_limit:
            fail(f"[{tier_label}] Workout '03:42/265-285W' FontWorkout {wo_main_w}px > speedSubMaxW ({spd_limit}px)")
        wo_ext_w = (
            text_px("barlow_lbl_13.fnt", "1:15:00") + text_px("barlow_lbl_13.fnt", "/")
            + text_px("barlow_lbl_13.fnt", "1000-1200") + text_px("barlow_lbl_13.fnt", "W")
        )
        if wo_ext_w > spd_limit:
            fail(f"[{tier_label}] Workout extreme '1:15:00/1000-1200W' T2 {wo_ext_w}px > speedSubMaxW ({spd_limit}px)")
        # 1-slot Grade '+9.9%' in fGrade 24px & Route/Climb full Title Case labels fit inside slot_w
        grd_24_w = text_px("barlow_24.fnt", "+9.9") + 1 + sx_for(canvas_w, 2) + text_px("barlow_lbl_13.fnt", "%")
        if grd_24_w > slot_w:
            fail(f"[{tier_label}] Upper-Right 1-slot '+9.9%' fGrade ({grd_24_w}px) > slotW ({slot_w}px)")
        for r_name in ("Distance", "To Dest", "Ascent", "Altitude", "Lap Gain", "VAM"):
            rw = sx_for(canvas_w, 10) + sx_for(canvas_w, 2) + text_px("barlow_lbl_13.fnt", r_name)
            if rw > slot_w:
                fail(f"[{tier_label}] Upper-Right 1-slot route label '{r_name}' ({rw}px) > slotW ({slot_w}px)")
        # 2-slot enlarged '+9.9%' & '[G] 2-12' in fZoneBadge + '19° ↗ 2' / '↗ -10°C / 120km/h'
        grd_zone_w = text_px("barlow_zone.fnt", "+9.9") + 1 + sx_for(canvas_w, 2) + text_px("barlow_lbl_13.fnt", "%")
        if grd_zone_w > slot_w:
            fail(f"[{tier_label}] Upper-Right 2-slot '+9.9%' fZoneBadge ({grd_zone_w}px) > slotW ({slot_w}px)")
        g_pill_w = text_px("barlow_lbl_13.fnt", "G") + (sx_for(canvas_w, 2) * 2)
        g1_2_12 = g_pill_w + sx_for(canvas_w, 3) + text_px("barlow_zone.fnt", "2-12")
        if g1_2_12 > slot_w:
            fail(f"[{tier_label}] Upper-Right 2-slot '[G] 2-12' fZoneBadge ({g1_2_12}px) > slotW ({slot_w}px)")
        w1_common = text_px("barlow_sub_17.fnt", "19°") + sx_for(canvas_w, 3) + (sx_for(canvas_w, 5) * 2) + sx_for(canvas_w, 2) + text_px("barlow_sub_17.fnt", "2")
        if w1_common > slot_w:
            fail(f"[{tier_label}] Upper-Right Wind1 '19° ↗ 2' ({w1_common}px) > slotW ({slot_w}px)")
        w2_bot = text_px("barlow_lbl_13.fnt", "120") + text_px("barlow_lbl_13.fnt", "km/h")
        if w2_bot > slot_w:
            fail(f"[{tier_label}] Upper-Right Wind2 bot '120km/h' ({w2_bot}px) > slotW ({slot_w}px)")
        # Vertical real-ink clearance across 2-slot enlarged cards
        canvas_h = TIER_CANVAS_H.get(canvas_w, 322)
        if {"barlow_68.fnt", "barlow_44.fnt", "barlow_36.fnt", "barlow_zone.fnt", "barlow_sub_17.fnt", "barlow_lbl_13.fnt"}.issubset(font_meta):
            h_pwr = font_meta["barlow_68.fnt"][0]
            h_spd = font_meta["barlow_44.fnt"][0]
            h_bio = font_meta["barlow_36.fnt"][0]
            h_zone, b_zone, yb_zone = font_meta["barlow_zone.fnt"]
            _, b_sub, _ = font_meta["barlow_sub_17.fnt"]
            _, b_lbl, yb_lbl = font_meta["barlow_lbl_13.fnt"]
            margin_y = 10 if canvas_h == 322 else max(1, ((10 * canvas_h) + 161) // 322)
            body_top = h_zone + sx_for(canvas_w, 3) + sx_for(canvas_w, 2)
            bot_ink_top = canvas_h - margin_y - b_sub + 1
            bg = [sx_for(canvas_w, v) for v in (8, 6, 13, 8, 6, 12)]
            base_tot = bg[0] + h_spd + bg[1] + b_sub + bg[2] + sx_for(canvas_w, 6) + bg[3] + h_pwr + bg[4] + b_sub + bg[5] + 1 + (h_bio - 2) + sx_for(canvas_w, 35)
            extra_h = max(0, (bot_ink_top - body_top) - base_tot)
            speed_y = body_top + bg[0] + (extra_h * 12) // 100
            spd_sub_y = speed_y + h_spd + bg[1] + (extra_h * 4) // 100
            area_bot = spd_sub_y + b_sub + sx_for(canvas_w, 4)
            slot_gap = sx_for(canvas_w, 6)
            slot_h = (area_bot - speed_y - slot_gap) // 2
            top2 = area_bot - slot_h
            wkg_desc_bot = max((yb_lbl[ord(c)][1] for c in "W/kg" if ord(c) in yb_lbl), default=b_lbl)
            ftp_ink_top = min((yb_zone[ord(c)][0] for c in "09.5" if ord(c) in yb_zone), default=0)
            h2 = b_zone + sx_for(canvas_w, 1) + b_lbl
            top1_ink_bot = speed_y + ((slot_h - h2) // 2) + b_zone + sx_for(canvas_w, 1) + wkg_desc_bot
            top2_ink_top = top2 + ((slot_h - h2) // 2) + ftp_ink_top
            if top2_ink_top - top1_ink_bot < sx_for(canvas_w, 4):
                fail(f"[{tier_label}] Upper-Right worst-case 2-slot real ink gap ({top2_ink_top - top1_ink_bot}px) < {sx_for(canvas_w, 4)}px")

# 3b. Validate exact launcher icon PNG dimensions across all 5 Edge device icon sizes
EXPECTED_ICONS = [
    ("resources/drawables/launcher_icon.png",         35, 35),
    ("resources-edge-m/drawables/launcher_icon.png",  40, 40),
    ("resources-edge-l/drawables/launcher_icon.png",  56, 56),
    ("resources-icon-62/drawables/launcher_icon.png", 62, 62),
    ("resources-icon-68/drawables/launcher_icon.png", 68, 68),
]
for rel_icon, exp_w, exp_h in EXPECTED_ICONS:
    ip = connectiq_dir / rel_icon
    if not ip.is_file():
        fail(f"Missing required launcher icon: connectiq/{rel_icon}")
        continue
    hdr = ip.read_bytes()[:24]
    if len(hdr) < 24 or hdr[:8] != b"\x89PNG\r\n\x1a\n":
        fail(f"Invalid PNG header in connectiq/{rel_icon}")
        continue
    iw, ih = struct.unpack(">II", hdr[16:24])
    if (iw, ih) != (exp_w, exp_h):
        fail(f"connectiq/{rel_icon}: dimensions {iw}x{ih} != required {exp_w}x{exp_h}")

# 4. Forbidden patterns, no tracked sideload .prg, & key-leak guard
try:
    tracked = subprocess.check_output(
        ["git", "-C", str(repo_root), "ls-files"],
        text=True,
        stderr=subprocess.DEVNULL,
    ).splitlines()
    for rel in tracked:
        if rel.endswith((".der", ".key", ".pem")):
            fail(f"Forbidden signing key tracked in git: {rel}")
        if rel.endswith(".prg"):
            fail(f"Sideload .prg binary should not be tracked in git (pure Store workflow): {rel}")
except Exception:
    pass

for p in repo_root.rglob("*"):
    if ".git" in p.parts:
        continue
    if p.is_file() and p.suffix.lower() in {".der", ".key", ".pem"}:
        fail(f"Forbidden key file inside repository tree: {p.relative_to(repo_root)}")

# 4b. Source & tool file checks (.mc <= 800 lines, Rez.Fonts refs, anti-patterns, GEB L3 headers)
PROTOCOL_MARKER = "[PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md"
source_dir = connectiq_dir / "source"
mc_files = sorted(source_dir.glob("*.mc")) if source_dir.is_dir() else []
swift_files = sorted((connectiq_dir / "tools").glob("*.swift")) if (connectiq_dir / "tools").is_dir() else []

if not mc_files:
    fail("No .mc files found under connectiq/source/")

rez_font_re = re.compile(r"Rez\.Fonts\.([A-Za-z0-9_]+)")
cadence_div2_re = re.compile(r"\b(?:currentCadence|_cadence|cadenceVal)\b[^;\n]*/\s*2(?:\.0)?\b")
println_re = re.compile(r"\bSystem\.print(?:ln)?\s*\(")
abs_users_re = re.compile(r"/" + r"Users/[A-Za-z0-9_.-]+")
hex_color_re = re.compile(r"\b0x([0-9A-Fa-f]{6})\b")
VALID_MIP64 = {0x00, 0x55, 0xAA, 0xFF}

for mc in mc_files:
    rel = mc.relative_to(repo_root)
    text = mc.read_text(encoding="utf-8")
    lines = text.splitlines()
    is_test = mc.name.endswith("Test.mc")

    if len(lines) > 800:
        fail(f"{rel}: {len(lines)} lines exceeds 800-line ceiling")

    head = "\n".join(lines[:25])
    if PROTOCOL_MARKER not in head:
        fail(f"{rel}: missing GEB L3 protocol marker '{PROTOCOL_MARKER}'")
    for tag in ("[INPUT]:", "[OUTPUT]:", "[POS]:"):
        if tag not in head:
            fail(f"{rel}: missing GEB L3 header tag '{tag}'")

    if not is_test:
        # Shackles hard gate across ALL production .mc files: count params + hoisted locals + self in one stack frame
        fn_re = re.compile(r"^\s*(?:(?:private|public|static)\s+)*function\s+([A-Za-z0-9_]+)\s*\(")
        var_re = re.compile(r"\bvar\s+[A-Za-z0-9_]+")
        str_re = re.compile(r'"(?:\\.|[^"\\])*"')
        cur_fn = None
        cur_slots = 0
        in_sig = False
        sig_buf = ""
        brace_depth = 0
        fn_depth = 0
        for raw_ln in lines:
            code = str_re.sub('""', raw_ln.split("//", 1)[0])
            if cur_fn is None:
                mfn = fn_re.match(code)
                if mfn:
                    cur_fn = mfn.group(1)
                    cur_slots = 1
                    in_sig = True
                    sig_buf = code[mfn.end():]
                    fn_depth = brace_depth
                    if ")" in sig_buf:
                        p_str = sig_buf.split(")", 1)[0].strip()
                        cur_slots += (p_str.count(",") + 1) if p_str else 0
                        in_sig = False
            else:
                if in_sig:
                    sig_buf += " " + code
                    if ")" in sig_buf:
                        p_str = sig_buf.split(")", 1)[0].strip()
                        cur_slots += (p_str.count(",") + 1) if p_str else 0
                        in_sig = False
                cur_slots += len(var_re.findall(code))
            brace_depth += code.count("{") - code.count("}")
            if cur_fn is not None and brace_depth <= fn_depth and "}" in code:
                if cur_slots > 45:
                    fail(f"{rel}: function {cur_fn}() uses {cur_slots} stack frame slots (params+vars+self >45 ceiling)")
                cur_fn = None

    for idx, ln in enumerate(lines, 1):
        stripped = ln.split("//", 1)[0]
        if cadence_div2_re.search(stripped):
            fail(f"{rel}:{idx}: forbidden cadence/2 division detected")
        if not is_test and println_re.search(stripped):
            fail(f"{rel}:{idx}: stray System.print/println in production source")
        if abs_users_re.search(stripped):
            fail(f"{rel}:{idx}: hardcoded personal absolute path in source")
        for fid in rez_font_re.findall(stripped):
            if fid not in font_ids:
                fail(f"{rel}:{idx}: unresolved Rez.Fonts.{fid}")
        if mc.name == "LayoutMetrics.mc":
            for hx in hex_color_re.findall(stripped):
                val = int(hx, 16)
                chs = {(val >> 16) & 0xFF, (val >> 8) & 0xFF, val & 0xFF}
                if not (chs <= VALID_MIP64):
                    fail(f"{rel}:{idx}: color 0x{hx} is off the 64-color MIP grid ({{00,55,AA,FF}})")

for sw in swift_files:
    rel = sw.relative_to(repo_root)
    text = sw.read_text(encoding="utf-8")
    lines = text.splitlines()
    head = "\n".join(lines[:25])
    if PROTOCOL_MARKER not in head:
        fail(f"{rel}: missing GEB L3 protocol marker '{PROTOCOL_MARKER}'")
    for tag in ("[INPUT]:", "[OUTPUT]:", "[POS]:"):
        if tag not in head:
            fail(f"{rel}: missing GEB L3 header tag '{tag}'")
    for idx, ln in enumerate(lines, 1):
        code_part = ln.split("//", 1)[0]
        if abs_users_re.search(code_part):
            fail(f"{rel}:{idx}: hardcoded personal absolute path in tool script")

script_and_ci = sorted((connectiq_dir / "scripts").glob("*.sh")) + sorted((repo_root / ".github" / "workflows").glob("*.yml"))
for sf in script_and_ci:
    rel = sf.relative_to(repo_root)
    for idx, ln in enumerate(sf.read_text(encoding="utf-8").splitlines(), 1):
        if abs_users_re.search(ln):
            fail(f"{rel}:{idx}: hardcoded personal absolute path in script/workflow")

# 5. GEB L1 & L2 CLAUDE.md parity, version sync & parent link checks
CODE_EXTS = {".mc", ".swift", ".sh", ".xml", ".jungle"}
member_entry_re = re.compile(r"^\s*(?:[-*]\s*)?`?([A-Za-z0-9_./-]+(?:/|\.[A-Za-z0-9_]+))`?\s*[:：]")
parent_re = re.compile(r"^\s*parent\s*:\s*`?([^\s`]+)`?", re.MULTILINE)

for claude_md in sorted(repo_root.rglob("CLAUDE.md")):
    if ".git" in claude_md.parts:
        continue
    rel = claude_md.relative_to(repo_root)
    text = claude_md.read_text(encoding="utf-8")
    if claude_md.parent == repo_root:
        if manifest_version and f"v{manifest_version}" not in text:
            fail(f"{rel}: L1 root map does not reflect manifest.xml version v{manifest_version}")
        continue
    if PROTOCOL_MARKER not in text:
        fail(f"{rel}: missing GEB L2 protocol marker '{PROTOCOL_MARKER}'")

    m_parent = parent_re.search(text)
    if not m_parent:
        fail(f"{rel}: missing 'parent:' link in L2 CLAUDE.md")
    else:
        parent_target = (claude_md.parent / m_parent.group(1)).resolve()
        if not parent_target.is_file():
            fail(f"{rel}: broken parent link '{m_parent.group(1)}'")

    META_KEYS = {"module", "level", "parent", "members", "protocol"}
    listed_members = set()
    for ln in text.splitlines():
        m = member_entry_re.match(ln)
        if not m:
            continue
        entry = m.group(1).strip()
        if entry.rstrip("/") in META_KEYS:
            continue
        listed_members.add(entry)

    for entry in sorted(listed_members):
        target = claude_md.parent / entry.rstrip("/")
        if not target.exists():
            fail(f"{rel}: ghost L2 member '{entry}' does not exist on disk")

    listed_bare = {e.rstrip("/") for e in listed_members}
    for child in sorted(claude_md.parent.iterdir()):
        if child.name in {"CLAUDE.md", ".DS_Store"} or child.name.startswith("."):
            continue
        if child.is_file() and child.suffix in CODE_EXTS:
            if child.name not in listed_bare:
                fail(f"{rel}: unlisted module file '{child.name}' missing from L2 CLAUDE.md")

if errors:
    print(f"[FAIL] Static gate failed with {len(errors)} issue(s):", file=sys.stderr)
    for err in errors:
        print(f"  - {err}", file=sys.stderr)
    sys.exit(1)

print(
    f"[PASS] Static gate clean "
    f"({len(manifest_products)} Edge devices, {len(xml_files)} XMLs, {len(eng_strings)} eng/zhs/zht strings, "
    f"{total_bmfonts} BMFonts across 4 tiers, 5 icons, {len(mc_files)} .mc, {len(swift_files)} .swift)."
)
PYEOF

if [[ "$STATIC_ONLY" -eq 1 ]]; then
    echo "=== Static-only verification PASSED ==="
    exit 0
fi

# === Full Mode: 7-Device Strict Compile (-l 3 -w), Store .iq Export & 4-Tier VM Tests ===
export JAVA_HOME
export PATH="$JAVA_HOME/bin:$PATH"

MONKEYC="$CIQ_SDK/bin/monkeyc"
MONKEYDO="$CIQ_SDK/bin/monkeydo"
CONNECTIQ_SIM="$CIQ_SDK/bin/connectiq"

if [[ ! -x "$JAVA_HOME/bin/java" ]]; then
    echo "[FAIL] Java not found at JAVA_HOME=$JAVA_HOME" >&2
    exit 1
fi
if [[ ! -x "$MONKEYC" || ! -x "$MONKEYDO" ]]; then
    echo "[FAIL] Connect IQ SDK tools not found under CIQ_SDK=$CIQ_SDK" >&2
    exit 1
fi
if [[ -z "$SIGNING_KEY" || ! -f "$SIGNING_KEY" ]]; then
    echo "[FAIL] Signing key not provided or missing. Pass SIGNING_KEY=/path/to/developer_key.der." >&2
    exit 1
fi

mkdir -p "$CONNECTIQ_DIR/bin"
TMP_BUILD_DIR="$(mktemp -d "${TMPDIR:-/tmp}/veloglance-verify.XXXXXX")"
trap 'rm -rf "$TMP_BUILD_DIR"' EXIT

APP_VERSION="$(python3 - "$CONNECTIQ_DIR/manifest.xml" <<'PYEOF'
import sys, xml.etree.ElementTree as ET
root = ET.parse(sys.argv[1]).getroot()
for el in root.iter():
    if el.tag.endswith("application"):
        print(el.attrib.get("version", "").strip())
        break
PYEOF
)"
ALL_DEVICES="$(python3 - "$CONNECTIQ_DIR/manifest.xml" <<'PYEOF'
import sys, xml.etree.ElementTree as ET
root = ET.parse(sys.argv[1]).getroot()
print(" ".join(el.attrib["id"].strip() for el in root.iter() if el.tag.endswith("product") and el.attrib.get("id")))
PYEOF
)"

run_monkeyc_strict() {
    local label="$1"
    shift
    echo "--- Compiling: $label ---"
    local out
    local rc=0
    out="$("$MONKEYC" "$@" 2>&1)" || rc=$?
    if [[ -n "$out" ]]; then
        echo "$out"
    fi
    if [[ "$rc" -ne 0 ]]; then
        echo "[FAIL] $label failed with exit code $rc" >&2
        exit "$rc"
    fi
    if echo "$out" | grep -qiE '(^|[[:space:]])WARNING:'; then
        echo "[FAIL] $label produced compiler warnings (zero-warning gate violated)" >&2
        exit 1
    fi
    echo "[PASS] $label (0 errors, 0 warnings)"
}

MAX_STATIC_MEM_BYTES="${MAX_STATIC_MEM_BYTES:-82000}"
echo "=== [Gate 2] Strict Type-Check (-l 3 -w -O 2z) & Static RAM Budget Across All 7 Edge Models ==="
for dev in $ALL_DEVICES; do
    rel_prg="$TMP_BUILD_DIR/VeloGlance-${dev}.prg"
    run_monkeyc_strict "${dev} Release check (-r -O 2z -l 3 -w)" \
        -r -O 2z -d "$dev" -l 3 -w \
        -f "$CONNECTIQ_DIR/monkey.jungle" \
        -o "$rel_prg" \
        -y "$SIGNING_KEY"
    python3 - "$rel_prg" "$dev" "$MAX_STATIC_MEM_BYTES" <<'PYEOF'
import os, struct, sys
path, dev, limit = sys.argv[1], sys.argv[2], int(sys.argv[3])
data = open(path, "rb").read()
pos, sec = 0, {}
while pos + 8 <= len(data):
    m, s = struct.unpack(">II", data[pos:pos+8])
    if m == 0: break
    sec[m] = s
    pos += 8 + s
code, dat, cls, ext = sec.get(0xc0debabe, 0), sec.get(0xda7ababe, 0), sec.get(0xc1a557b1, 0), sec.get(0xc0de10ad, 0)
tot = code + dat + cls
print(f"    {dev:8s} PRG={len(data):6d}B | CODE={code:6d}B EXT={ext:5d}B DATA={dat:5d}B CLS={cls:4d}B | RESIDENT={tot:6d}/{limit}B")
if tot > limit:
    print(f"[FAIL] {dev}: static resident CODE+DATA+CLS={tot}B exceeds budget {limit}B (124.4KB Edge DataField limit)", file=sys.stderr)
    sys.exit(1)
PYEOF
done

IQ_PATH="$CONNECTIQ_DIR/bin/VeloGlance-v${APP_VERSION}.iq"
run_monkeyc_strict "Connect IQ Store Package v${APP_VERSION} (-e -r -O 2z -l 3 -w)" \
    -e -r -O 2z -l 3 -w \
    -f "$CONNECTIQ_DIR/monkey.jungle" \
    -o "$IQ_PATH" \
    -y "$SIGNING_KEY"

echo "=== [Gate 3] Store .iq Multi-Device Integrity Check ==="
python3 - "$IQ_PATH" "$CONNECTIQ_DIR/manifest.xml" <<'PYEOF'
import os, subprocess, sys, zipfile, xml.etree.ElementTree as ET
iq_path, manifest_path = sys.argv[1], sys.argv[2]
root = ET.parse(manifest_path).getroot()
expected_count = sum(1 for el in root.iter() if el.tag.endswith("product") and el.attrib.get("id"))
hdr = open(iq_path, "rb").read(6)
iq_manifest_xml = None
if hdr.startswith(b"PK"):
    with zipfile.ZipFile(iq_path, "r") as zf:
        names = zf.namelist()
        if "manifest.xml" in names:
            iq_manifest_xml = zf.read("manifest.xml").decode("utf-8", "replace")
elif hdr.startswith(b"7z\xbc\xaf'\x1c"):
    names = subprocess.check_output(["tar", "-tf", iq_path], text=True).splitlines()
    if "manifest.xml" in names:
        iq_manifest_xml = subprocess.check_output(["tar", "-xOf", iq_path, "manifest.xml"], text=True)
else:
    print(f"[FAIL] {iq_path}: unrecognized Connect IQ archive format", file=sys.stderr)
    sys.exit(1)
prg_entries = [n for n in names if n.endswith(".prg")]
has_sig = any(n.startswith("manifest.sig") for n in names)
if len(prg_entries) < expected_count or not has_sig:
    print(f"[FAIL] {iq_path}: {len(prg_entries)} .prg build(s) (expected >= {expected_count}), has_sig={has_sig}", file=sys.stderr)
    sys.exit(1)
if iq_manifest_xml:
    iq_root = ET.fromstring(iq_manifest_xml)
    iq_prods = [el for el in iq_root.iter() if el.tag.endswith("product") and el.attrib.get("partNumber")]
    missing_files = []
    for el in iq_prods:
        for attr in ("filename", "settings"):
            fn = el.attrib.get(attr, "")
            if fn and fn not in names:
                missing_files.append(fn)
        if not el.attrib.get("sig", "").strip():
            missing_files.append(f"unsigned:{el.attrib.get('partNumber')}")
    if len(iq_prods) < expected_count or missing_files:
        print(f"[FAIL] {iq_path}: manifest products={len(iq_prods)} (expected >= {expected_count}) missing/unsigned={missing_files}", file=sys.stderr)
        sys.exit(1)
size = os.path.getsize(iq_path)
print(f"[PASS] {iq_path}: signed Store .iq ({len(prg_entries)} part-number builds across {expected_count} Edge products, {size} bytes)")
PYEOF

echo "=== [Gate 4] 4-Tier Simulator VM Unit Tests (MIN_TESTS=${MIN_TESTS}) ==="
if ! pgrep -fi "ConnectIQ.app/Contents/MacOS/simulator|bin/simulator" >/dev/null 2>&1; then
    if [[ -x "$CONNECTIQ_SIM" ]]; then
        echo "Starting Garmin Connect IQ Simulator..."
        "$CONNECTIQ_SIM" >/dev/null 2>&1 &
        for _ in $(seq 1 15); do
            if pgrep -fi "ConnectIQ.app/Contents/MacOS/simulator|bin/simulator" >/dev/null 2>&1; then
                sleep 2
                break
            fi
            sleep 1
        done
    fi
fi

for dev in $TIER_DEVICES; do
    test_prg="$TMP_BUILD_DIR/VeloGlance-${dev}-test.prg"
    run_monkeyc_strict "${dev} Unit-Test PRG (-t -l 3 -w)" \
        -t -d "$dev" -l 3 -w \
        -f "$CONNECTIQ_DIR/monkey.jungle" \
        -o "$test_prg" \
        -y "$SIGNING_KEY"

    TEST_OUT=""
    TEST_RC=0
    TEST_OUT="$("$MONKEYDO" "$test_prg" "$dev" -t 2>&1)" || TEST_RC=$?
    INVENTORY="$SCRIPT_DIR/test-inventory.txt" TEST_OUT="$TEST_OUT" python3 - "$TEST_RC" "$MIN_TESTS" "$dev" <<'PYEOF'
import os, re, sys
rc, min_tests, dev = int(sys.argv[1]), int(sys.argv[2]), sys.argv[3]
out = os.environ.get("TEST_OUT", "")
matches = re.findall(r"(PASSED|FAILED)\s*\(\s*passed=(\d+),\s*failed=(\d+),\s*errors=(\d+)\s*\)", out, re.IGNORECASE)
if not matches:
    print(out, file=sys.stderr)
    print(f"[FAIL] [{dev}] Could not parse Connect IQ unit-test summary line (rc={rc})", file=sys.stderr)
    sys.exit(1)
status_raw, p_s, f_s, e_s = matches[-1]
status = status_raw.upper()
passed, failed, errors = int(p_s), int(f_s), int(e_s)
# Note: Garmin CIQ SDK 9.3.x `monkeydo -t` returns exit code 1 on macOS even on 100% PASSED runs;
# enforce final parsed PASSED summary + 0 failed + 0 errors + zero unhandled runtime Error/Exception strings.
has_runtime_err = any(tok in out for tok in ("Stack Overflow", "Out Of Memory", "Failed invoking", "Unhandled Exception", "Array Out Of Bounds", "Invalid Value", "Symbol Not Found"))
from pathlib import Path
expected = Path(os.environ["INVENTORY"]).read_text().splitlines()
seen = re.findall(r"Executing test ([\w.]+)\.\.\.", out)
if sorted(expected) != sorted(seen) or len(set(seen)) != passed or rc not in (0, 1):
    print("Test inventory mismatch", set(expected)^set(seen), rc, file=sys.stderr)
    has_runtime_err = True
if status != "PASSED" or failed != 0 or errors != 0 or passed < min_tests or has_runtime_err:
    print(out, file=sys.stderr)
    print(f"[FAIL] [{dev}] VM unit tests failed (rc={rc}, status={status}, passed={passed}, failed={failed}, errors={errors}, min={min_tests})", file=sys.stderr)
    sys.exit(1)
print(f"[PASS] [{dev}] VM unit tests: passed={passed}, failed={failed}, errors={errors} (min={min_tests})")
PYEOF
done

if [[ "$SKIP_SMOKE" -eq 0 ]]; then
    echo "=== [Gate 5] Live 4-Tier Simulator Runtime Smoke (0 Crashes / 0 OOM) ==="
    for dev in $TIER_DEVICES; do
        rel_prg="$TMP_BUILD_DIR/VeloGlance-${dev}.prg"
        python3 - "$MONKEYDO" "$rel_prg" "$dev" <<'PYEOF'
import subprocess, sys
monkeydo, prg, device = sys.argv[1], sys.argv[2], sys.argv[3]
try:
    p = subprocess.run([monkeydo, prg, device], capture_output=True, text=True, timeout=4)
    out = (p.stdout or "") + "\n" + (p.stderr or "")
    print(out.strip(), file=sys.stderr)
    print(f"[FAIL] [{device}] Release PRG exited unexpectedly during 4s simulator smoke (rc={p.returncode})", file=sys.stderr)
    sys.exit(1)
except subprocess.TimeoutExpired as exc:
    out = ""
    if exc.stdout:
        out += exc.stdout.decode("utf-8", "replace") if isinstance(exc.stdout, bytes) else exc.stdout
    if exc.stderr:
        out += "\n" + (exc.stderr.decode("utf-8", "replace") if isinstance(exc.stderr, bytes) else exc.stderr)
    if any(tok in out for tok in ("Error:", "Exception", "Stack Overflow", "Out Of Memory", "Failed invoking", "Array Out Of Bounds", "Invalid Value", "Symbol Not Found", "Unable to connect")) or "app crash" in out.lower():
        print(out.strip(), file=sys.stderr)
        print(f"[FAIL] [{device}] Runtime error/connection failure/OOM detected during 4s simulator smoke", file=sys.stderr)
        sys.exit(1)
    print(f"[PASS] [{device}] Ran cleanly for 4s in Simulator (0 crashes, 0 exceptions, 0 OOM)")
PYEOF
    done
fi

echo "=== ALL QUALITY GATES PASSED (Store .iq ready: $IQ_PATH) ==="
