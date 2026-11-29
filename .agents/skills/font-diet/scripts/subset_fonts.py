#!/usr/bin/env python3
# /// script
# requires-python = ">=3.9"
# dependencies = ["fonttools>=4.50", "brotli"]
# ///
"""Cut each font down to what the site uses and split it into a core file and an extended file.

Usage:
  subset_fonts.py CONFIG.json            write the fonts, manifest.json, and the @font-face CSS
  subset_fonts.py CONFIG.json --check    exit 1 if sources, config, or usage changed since the last run

Run by hand, commit the output. It is not part of the build. See the font-diet skill for the config format.
"""
import argparse
import hashlib
import io
import json
import os
import re
import sys

from fontTools import subset
from fontTools.pens.recordingPen import DecomposingRecordingPen
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

PS_NAME_IDS = {6, 20, 25}
FAMILY_NAME_IDS = {1, 3, 4, 6, 16, 18, 20, 21, 25}
KEEP_NAME_IDS = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 11, 12, 13, 14, 16, 17, 21, 22, 25]


def parse_unicodes(items):
    out = set()
    for item in items:
        for part in re.split(r"[,\s]+", item.strip()):
            if not part:
                continue
            part = part.upper().removeprefix("U+")
            if "-" in part:
                lo, hi = part.split("-")
                out.update(range(int(lo, 16), int(hi, 16) + 1))
            elif "?" in part:
                lo, hi = part.replace("?", "0"), part.replace("?", "F")
                out.update(range(int(lo, 16), int(hi, 16) + 1))
            else:
                out.add(int(part, 16))
    return out


def read_texts(paths, base):
    out = set()
    for p in paths:
        with open(os.path.join(base, p), encoding="utf-8") as fh:
            out.update(ord(c) for c in fh.read() if ord(c) >= 0x20)
    return out


def to_ranges(cps):
    cps = sorted(cps)
    ranges = []
    for c in cps:
        if ranges and c == ranges[-1][1] + 1:
            ranges[-1][1] = c
        else:
            ranges.append([c, c])
    return ", ".join("U+%X" % lo if lo == hi else "U+%X-%X" % (lo, hi) for lo, hi in ranges)


def sha256(path):
    with open(path, "rb") as fh:
        return hashlib.sha256(fh.read()).hexdigest()


def axis_limits(font, spec):
    if not spec:
        return {}
    axes = {a.axisTag: a for a in font["fvar"].axes}
    limits = {}
    for tag, value in spec.items():
        if tag not in axes:
            sys.exit(f"axis {tag} is not in the font (has {', '.join(axes)})")
        a = axes[tag]
        if isinstance(value, (int, float)):
            limits[tag] = min(max(value, a.minValue), a.maxValue)
        else:
            lo, hi = (min(max(v, a.minValue), a.maxValue) for v in value)
            if lo == a.minValue and hi == a.maxValue:
                continue
            default = min(max(a.defaultValue, lo), hi)
            limits[tag] = (lo, default, hi)
    return limits


def rename(font, mapping, rfns):
    unmapped = [n for n in rfns if n not in mapping]
    if unmapped:
        sys.exit(
            f"{', '.join(unmapped)} is an OFL Reserved Font Name. Add \"rename\": {{\"{unmapped[0]}\": \"<new name>\"}} "
            "to this font's config. The new name must not contain the reserved name."
        )
    for new in mapping.values():
        for old in rfns:
            if old.lower() in new.lower():
                sys.exit(f"rename target {new!r} still contains the Reserved Font Name {old!r}")
    for rec in font["name"].names:
        if rec.nameID not in FAMILY_NAME_IDS:
            continue
        text = rec.toUnicode()
        for old, new in mapping.items():
            text = text.replace(old, new.replace(" ", "") if rec.nameID in PS_NAME_IDS else new)
            if rec.nameID in PS_NAME_IDS:
                text = text.replace(old.replace(" ", ""), new.replace(" ", ""))
        rec.string = text
    left = [r.nameID for r in font["name"].names if r.nameID in FAMILY_NAME_IDS and any(o in r.toUnicode() for o in rfns)]
    if left:
        sys.exit(f"Reserved Font Name still present in name IDs {sorted(set(left))}")


def reserved_names(font):
    names = []
    for rec in font["name"].names:
        if rec.nameID in (0, 13):
            for m in re.finditer(r"Reserved Font Names?\s*([^.]*)", rec.toUnicode(), re.I):
                names += re.findall(r"[\"'‘’“”]([^\"'‘’“”]+)[\"'‘’“”]", m.group(1))
    return sorted(set(names))


def subset_bytes(base_font_bytes, unicodes, features, hinting):
    opts = subset.Options()
    opts.flavor = "woff2"
    opts.layout_features = sorted(features)
    opts.hinting = hinting
    opts.desubroutinize = True
    opts.name_IDs = KEEP_NAME_IDS
    opts.name_languages = ["*"]
    opts.notdef_outline = False
    opts.glyph_names = False
    opts.recalc_timestamp = False
    font = TTFont(io.BytesIO(base_font_bytes), recalcTimestamp=False)
    sub = subset.Subsetter(opts)
    sub.populate(unicodes=sorted(unicodes))
    sub.subset(font)
    buf = io.BytesIO()
    font.flavor = "woff2"
    font.save(buf, reorderTables=False)
    return buf.getvalue()


def locations(font, limits, extra):
    """Axis locations to compare outlines at: each axis's kept min, default, max, plus listed used values."""
    if "fvar" not in font:
        return [{}]
    locs = [{}]
    for a in font["fvar"].axes:
        lim = limits.get(a.axisTag, (a.minValue, a.defaultValue, a.maxValue))
        vals = {lim} if isinstance(lim, (int, float)) else set(lim)
        vals.update(v for v in extra.get(a.axisTag, []) if min(vals) <= v <= max(vals))
        locs = [{**l, a.axisTag: v} for l in locs for v in sorted(vals)]
    return locs[:64]


def outline(font, gname, loc):
    gs = font.getGlyphSet(location=loc) if loc else font.getGlyphSet()
    pen = DecomposingRecordingPen(gs)
    g = gs[gname]
    g.draw(pen)
    return g.width, pen.value


def deviation(a, b):
    """Largest difference in font units between two (advance, outline) pairs, or None if the outlines differ in structure."""
    wa, va = a
    wb, vb = b
    if len(va) != len(vb):
        return None
    worst = abs(wa - wb)
    for (opa, pa), (opb, pb) in zip(va, vb):
        if opa != opb or len(pa) != len(pb):
            return None
        for p, q in zip(pa, pb):
            worst = max(worst, abs(p[0] - q[0]), abs(p[1] - q[1]))
    return worst


def verify(src, out_bytes, cps, locs, tol):
    """Compare every kept codepoint's advance and outline against the source at each location.

    Returns (problems, worst deviation in font units). Instancing rounds deltas to whole units, so a
    deviation of a unit or two is expected and invisible; anything over tol is a problem.
    """
    out = TTFont(io.BytesIO(out_bytes))
    scmap, ocmap = src.getBestCmap(), out.getBestCmap()
    problems = []
    worst = 0.0
    for loc in locs:
        for cp in sorted(cps):
            if cp not in ocmap:
                problems.append(f"U+{cp:04X} missing from output")
                continue
            d = deviation(outline(src, scmap[cp], loc), outline(out, ocmap[cp], loc))
            if d is None or d > tol:
                problems.append(f"U+{cp:04X} {chr(cp)!r} differs at {loc or 'default'}" + ("" if d is None else f" by {d:.2f} units"))
            else:
                worst = max(worst, d)
        if len(problems) > 20:
            break
    for tag, attrs in (("head", ["unitsPerEm"]), ("hhea", ["ascent", "descent", "lineGap"]),
                       ("OS/2", ["sTypoAscender", "sTypoDescender", "sTypoLineGap", "usWinAscent", "usWinDescent", "fsSelection"])):
        for attr in attrs:
            if getattr(src[tag], attr) != getattr(out[tag], attr):
                problems.append(f"{tag}.{attr} {getattr(src[tag], attr)} -> {getattr(out[tag], attr)}")
    if "MVAR" in src and "MVAR" not in out and "fvar" in out:
        problems.append("MVAR dropped while the font is still variable")
    return problems, worst


def css_block(desc, src_url, urange):
    lines = ["@font-face {"]
    for k, v in desc.items():
        lines.append(f"  {k}: {v};")
    lines.append(f"  src: url(\"{src_url}\") format(\"woff2\");")
    lines.append(f"  unicode-range: {urange};")
    lines.append("}")
    return "\n".join(lines)


def config_digest(cfg, base):
    h = hashlib.sha256(json.dumps(cfg, sort_keys=True).encode())
    for f in cfg["fonts"]:
        h.update(sha256(os.path.join(base, f["src"])).encode())
        for part in ("core", "extended"):
            for p in f.get(part, {}).get("text_files", []):
                h.update(sha256(os.path.join(base, p)).encode())
    h.update(open(__file__, "rb").read())
    return h.hexdigest()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("config")
    ap.add_argument("--check", action="store_true")
    args = ap.parse_args()
    base = os.path.dirname(os.path.abspath(args.config))
    with open(args.config, encoding="utf-8") as fh:
        cfg = json.load(fh)
    out_dir = os.path.join(base, cfg["out_dir"])
    manifest_path = os.path.join(out_dir, "manifest.json")
    digest = config_digest(cfg, base)

    if args.check:
        try:
            old = json.load(open(manifest_path, encoding="utf-8"))
        except FileNotFoundError:
            print("no manifest: run subset_fonts.py")
            return 1
        if old.get("digest") != digest:
            print("out of date: a source font, the config, a usage file, or this script changed. Rerun subset_fonts.py.")
            return 1
        print("up to date")
        return 0

    os.makedirs(out_dir, exist_ok=True)
    manifest = {"digest": digest, "fonts": []}
    css = ["/* Generated by subset_fonts.py from " + os.path.basename(args.config) + ". Do not edit; rerun the script. */"]
    failed = False

    for f in cfg["fonts"]:
        src_path = os.path.join(base, f["src"])
        src = TTFont(src_path)
        src_cmap = set(src.getBestCmap())
        limits = axis_limits(src, f.get("axes"))
        work = TTFont(src_path, recalcTimestamp=False)
        if limits:
            work = instancer.instantiateVariableFont(work, limits, updateFontNames=False)
            work.recalcTimestamp = False
        rfns = reserved_names(src)
        if rfns or f.get("rename"):
            rename(work, f.get("rename") or {}, rfns)
        buf = io.BytesIO()
        work.flavor = None
        work.save(buf)
        base_bytes = buf.getvalue()

        features = set(f["features"])
        hinting = bool(f.get("hinting", False))
        core_req = parse_unicodes(f["core"].get("unicodes", [])) | read_texts(f["core"].get("text_files", []), base)
        ext_req = parse_unicodes(f["extended"].get("unicodes", [])) | read_texts(f["extended"].get("text_files", []), base)
        core_cps = core_req & src_cmap
        core_bytes = subset_bytes(base_bytes, core_cps, features, hinting)
        core_have = set(TTFont(io.BytesIO(core_bytes)).getBestCmap())
        ext_cps = (ext_req - core_have) & src_cmap
        ext_bytes = subset_bytes(base_bytes, ext_cps, features, hinting) if ext_cps else None
        ext_have = set(TTFont(io.BytesIO(ext_bytes)).getBestCmap()) - core_have if ext_bytes else set()

        locs = locations(src, limits, f.get("check_axis_values", {}))
        upm = src["head"].unitsPerEm
        tol = f.get("outline_tolerance_units", max(1.0, upm / 1000))
        problems, worst = verify(src, core_bytes, core_have, locs, tol)
        if ext_bytes:
            p2, w2 = verify(src, ext_bytes, ext_have, locs, tol)
            problems += p2
            worst = max(worst, w2)
        missing = sorted((core_req | ext_req) - src_cmap)

        fid = f["id"]
        url = cfg.get("url_prefix", "/fonts/")
        desc = dict(f.get("css", {}))
        if "wght" in limits and "font-weight" in desc:
            w = limits["wght"]
            desc["font-weight"] = f"{w:g}" if isinstance(w, (int, float)) else f"{w[0]:g} {w[2]:g}"
        entry = {"id": fid, "family": str(desc.get("font-family", "")).strip("\"'"),
                 "style": desc.get("font-style", "normal"), "source": f["src"], "source_bytes": os.path.getsize(src_path),
                 "source_sha256": sha256(src_path), "axes": {k: v for k, v in limits.items()},
                 "features": sorted(features), "hinting": hinting, "renamed": f.get("rename") or None,
                 "requested_but_not_in_source": ["U+%04X" % c for c in missing][:200],
                 "max_outline_deviation_units": round(worst, 3), "units_per_em": upm,
                 "problems": problems, "files": []}
        for part, data, have in (("core", core_bytes, core_have), ("ext", ext_bytes, ext_have)):
            if not data:
                continue
            name = f"{fid}-{part}.woff2"
            with open(os.path.join(out_dir, name), "wb") as fh:
                fh.write(data)
            urange = to_ranges(have)
            g = len(TTFont(io.BytesIO(data)).getGlyphOrder())
            entry["files"].append({"file": name, "part": part, "bytes": len(data), "glyphs": g,
                                   "codepoints": len(have), "unicode_range": urange})
            css.append(css_block(desc, url + name, urange))
        manifest["fonts"].append(entry)
        total = sum(x["bytes"] for x in entry["files"])
        print(f"{fid}: {entry['source_bytes']:,} B -> " + " + ".join(f"{x['part']} {x['bytes']:,} B ({x['codepoints']} cps)" for x in entry["files"]) + f" = {total:,} B")
        if worst:
            print(f"  outlines match the source within {worst:.2f} of {upm} units per em (rounding)")
        if missing:
            print(f"  {len(missing)} requested codepoints are not in the source font and keep using fallback fonts")
        for p in problems:
            print(f"  PROBLEM {p}")
        failed |= bool(problems)

    with open(manifest_path, "w", encoding="utf-8") as fh:
        json.dump(manifest, fh, indent=2, ensure_ascii=False)
        fh.write("\n")
    css_path = os.path.join(base, cfg.get("css_out", os.path.join(cfg["out_dir"], "fonts.css")))
    with open(css_path, "w", encoding="utf-8") as fh:
        fh.write("\n\n".join(css) + "\n")
    print(f"wrote {os.path.relpath(manifest_path)} and {os.path.relpath(css_path)}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
