"""Check Japanese glyph coverage or regenerate both UI fonts using a Noto Sans JP variable font."""
import argparse
from pathlib import Path
from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont

ROOT = Path(__file__).resolve().parents[1]
WEIGHTS = {"Medium": 580, "Heavy": 900}


def strip_comments(source: str) -> str:
    """Drop GDScript # comments while preserving '#' inside string literals."""
    out = []
    for line in source.splitlines():
        quote = None
        escaped = False
        for i, ch in enumerate(line):
            if escaped:
                escaped = False
                continue
            if quote:
                if ch == "\\":
                    escaped = True
                elif ch == quote:
                    quote = None
            elif ch in ('"', "'"):
                quote = ch
            elif ch == "#":
                line = line[:i]
                break
        out.append(line)
    return "\n".join(out)


def characters():
    text = "".join(strip_comments(p.read_text(encoding="utf-8-sig")) for p in ROOT.glob("*.gd"))
    return {ord(c) for c in text if ord(c) >= 32} | set(range(32, 127))


def generate(source, dest, name, weight, chars):
    font = TTFont(source, recalcTimestamp=False)
    sub = subset.Subsetter()
    sub.populate(unicodes=chars)
    sub.subset(font)
    instantiateVariableFont(font, {"wght": weight}, inplace=True)
    for record in font["name"].names:
        if record.nameID in (1, 3, 4, 6, 16):
            record.string = ("KeirinUI" + name).encode(record.getEncoding())
    font.save(dest)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, help="Regenerate using this variable TTF before checking")
    source = parser.parse_args().source
    chars = characters()
    for name, weight in WEIGHTS.items():
        dest = ROOT / "fonts" / (name + ".ttf")
        if source:
            generate(source, dest, name, weight, chars)
        missing = chars - set(TTFont(dest).getBestCmap())
        if missing:
            raise SystemExit(f"{name} missing " + " ".join(f"U+{c:04X}" for c in sorted(missing)))
        print(f"PASS {name} {len(chars)} codepoints")
