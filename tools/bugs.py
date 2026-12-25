"""bugs.py - the files of Chapter 26: lines that end with --! bad or --! good belong to only one of the two versions."""
import re


def version(text, which):
    """The text with the lines of one version ("bad": with the mistake), without the marks."""
    out = []
    for line in text.split("\n"):
        m = re.search(r"\s*(?:--|//)! (bad|good)$", line)
        if not m:
            out.append(line)
        elif m[1] == which:
            out.append(line[:m.start()].rstrip())
    return "\n".join(out)
