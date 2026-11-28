#!/usr/bin/env python3
# /// script
# requires-python = ">=3.9"
# dependencies = ["fonttools>=4.50", "brotli"]
# ///
"""Measure font files: bytes, glyphs, coverage, axes, OpenType features, hinting, license.

Usage: inspect_fonts.py [--json out.json] [--text chars.txt] FONT...

--text reports which characters of chars.txt each font does not map.
"""
import argparse
import json
import os
import re
import sys

from fontTools.ttLib import TTFont

HINT_TABLES = ("fpgm", "prep", "cvt ", "hdmx", "VDMX", "LTSH", "gasp", "TSI0", "TSI1", "TSI2", "TSI3", "TSI5")
BLOCKS = [
    ("ASCII", 0x20, 0x7E),
    ("Latin-1", 0xA0, 0xFF),
    ("Latin Ext-A", 0x100, 0x17F),
    ("Latin Ext-B", 0x180, 0x24F),
    ("IPA/Spacing", 0x250, 0x2FF),
    ("Combining", 0x300, 0x36F),
    ("Greek", 0x370, 0x3FF),
    ("Cyrillic", 0x400, 0x52F),
    ("Latin Ext Additional", 0x1E00, 0x1EFF),
    ("General Punctuation", 0x2000, 0x206F),
    ("Currency", 0x20A0, 0x20CF),
    ("Letterlike/Number forms", 0x2100, 0x218F),
    ("Arrows/Math", 0x2190, 0x22FF),
    ("CJK", 0x2E80, 0x9FFF),
    ("Private Use", 0xE000, 0xF8FF),
]


def instruction_bytes(font):
    if "glyf" not in font:
        return 0
    total = 0
    glyf = font["glyf"]
    for name in font.getGlyphOrder():
        g = glyf[name]
        if g.isComposite() or getattr(g, "numberOfContours", 0) > 0:
            prog = getattr(g, "program", None)
            if prog is not None:
                total += len(prog.getBytecode())
    return total


def cff_hinted(font):
    for tag in ("CFF ", "CFF2"):
        if tag in font:
            cff = font[tag].cff
            top = cff.topDictIndex[0]
            cs = top.CharStrings
            for name in list(cs.keys())[:200]:
                c = cs[name]
                c.decompile()
                if any(op in ("hstem", "vstem", "hstemhm", "vstemhm", "hintmask", "cntrmask") for op in c.program if isinstance(op, str)):
                    return True
    return False


def features(font):
    out = {}
    for tag in ("GSUB", "GPOS"):
        if tag in font and font[tag].table.FeatureList:
            out[tag] = sorted({r.FeatureTag for r in font[tag].table.FeatureList.FeatureRecord})
    return out


def rfn(font):
    names = []
    for rec in font["name"].names:
        if rec.nameID in (0, 13):
            text = rec.toUnicode()
            for m in re.finditer(r"Reserved Font Names?\s*([^.]*)", text, re.I):
                names += re.findall(r"[\"'‘’“”]([^\"'‘’“”]+)[\"'‘’“”]", m.group(1))
    return sorted(set(names))


def name(font, nid):
    rec = font["name"].getName(nid, 3, 1) or font["name"].getName(nid, 1, 0)
    return rec.toUnicode() if rec else None


def inspect(path, text):
    font = TTFont(path, lazy=False)
    cmap = font.getBestCmap() or {}
    cps = set(cmap)
    info = {
        "file": path,
        "bytes": os.path.getsize(path),
        "flavor": font.flavor or ("otf" if "CFF " in font or "CFF2" in font else "ttf"),
        "family": name(font, 16) or name(font, 1),
        "subfamily": name(font, 17) or name(font, 2),
        "postscript": name(font, 6),
        "glyphs": len(font.getGlyphOrder()),
        "codepoints": len(cps),
        "blocks": {b: n for b, lo, hi in BLOCKS if (n := sum(1 for c in cps if lo <= c <= hi))},
        "other_codepoints": sum(1 for c in cps if not any(lo <= c <= hi for _, lo, hi in BLOCKS)),
        "axes": [
            {"tag": a.axisTag, "min": a.minValue, "default": a.defaultValue, "max": a.maxValue}
            for a in font["fvar"].axes
        ] if "fvar" in font else [],
        "named_instances": len(font["fvar"].instances) if "fvar" in font else 0,
        "features": features(font),
        "hinting": {
            "tables": [t.strip() for t in HINT_TABLES if t in font],
            "glyf_instruction_bytes": instruction_bytes(font),
            "cff_hints": cff_hinted(font),
        },
        "tables": sorted(t.strip() for t in font.keys() if t != "GlyphOrder"),
        "reserved_font_names": rfn(font),
        "metrics": {
            "unitsPerEm": font["head"].unitsPerEm,
            "hhea": [font["hhea"].ascent, font["hhea"].descent, font["hhea"].lineGap],
            "typo": [font["OS/2"].sTypoAscender, font["OS/2"].sTypoDescender, font["OS/2"].sTypoLineGap],
            "win": [font["OS/2"].usWinAscent, font["OS/2"].usWinDescent],
            "useTypoMetrics": bool(font["OS/2"].fsSelection & (1 << 7)),
        },
    }
    if text is not None:
        missing = sorted({ord(c) for c in text if ord(c) >= 0x20} - cps)
        info["missing_from_text"] = ["U+%04X %s" % (c, chr(c)) for c in missing]
    return info


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("fonts", nargs="+")
    ap.add_argument("--json")
    ap.add_argument("--text")
    args = ap.parse_args()
    text = open(args.text, encoding="utf-8").read() if args.text else None
    rows = [inspect(p, text) for p in args.fonts]
    if args.json:
        with open(args.json, "w", encoding="utf-8") as fh:
            json.dump(rows, fh, indent=2, ensure_ascii=False)
    for r in rows:
        axes = " ".join(f"{a['tag']} {a['min']:g}-{a['max']:g} (default {a['default']:g})" for a in r["axes"]) or "static"
        hint = r["hinting"]
        hinted = hint["glyf_instruction_bytes"] or hint["cff_hints"] or set(hint["tables"]) & {"fpgm", "prep", "cvt"}
        print(f"{r['file']}\n  {r['bytes']:,} B {r['flavor']}  {r['family']} {r['subfamily']}  {r['glyphs']} glyphs  {r['codepoints']} codepoints")
        print(f"  blocks: {', '.join(f'{k} {v}' for k, v in r['blocks'].items())}" + (f", other {r['other_codepoints']}" if r['other_codepoints'] else ""))
        print(f"  axes: {axes}")
        print(f"  GSUB: {' '.join(r['features'].get('GSUB', []))}")
        print(f"  GPOS: {' '.join(r['features'].get('GPOS', []))}")
        print(f"  hinting: {'yes' if hinted else 'no'} (tables {', '.join(hint['tables']) or 'none'}; glyf instructions {hint['glyf_instruction_bytes']:,} B; CFF hints {hint['cff_hints']})")
        if r["reserved_font_names"]:
            print(f"  OFL Reserved Font Name: {', '.join(r['reserved_font_names'])} (once subset, the family and PostScript names must not contain it; the copyright notice keeps it)")
        if "missing_from_text" in r:
            print(f"  not in font: {' '.join(r['missing_from_text']) or 'none'}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
