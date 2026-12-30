#!/usr/bin/env python3
"""Check nothing personal is in the tree, or in the pictures the tree publishes.

    python3 tools/check-no-personal-data.py           # text + PDF text, ~2s
    python3 tools/check-no-personal-data.py --deep    # + OCR of every picture, minutes
    python3 tools/check-no-personal-data.py FILE...   # just these files (add --deep
                                                      # to OCR them too)

Exits non-zero, naming file, line and rule, if anything matches.

Why this exists
---------------
Twice in a month a piece of Jan's real life was published from this
repository, and both times as *pixels*:

  * 24 Nov 2026 (`a29b440`): `docs/assets/shot-hub.png`, the launcher shot
    against Jan's own `$HOME`, real filenames legible, on the live Pages site.
    tools/make-shot-docs.py's shadow home is the fix for that one.
  * 19 Dec 2026 (JAN-846): a residential address, the subject property of an
    active legal matter, hardcoded as a map-dialog placeholder in two apps --
    and therefore baked into WEBcreator's guide, because build-webmanual.py
    drives the real dialog and photographs it.

Neither was findable with `git grep`, and nothing in the guard roster looked at
content at all. check-webmanual-fresh.py and check-site-fresh.py ask "is the
committed artefact what the generator makes?", and a leak that is in the source
*and* the artefact is perfectly fresh, so both stayed green. On JAN-846 the
freshness check only went red because the fix made the guide stale: it saw the
edit, not the address. JAN-857 is this file.

The two modes
-------------
**Default** reads every tracked text file (base64 `data:` payloads blanked
out, so the 93 screenshots embedded in a guide are not read as text) and the
text layer of every tracked PDF (`pdftotext`). That catches the leak at its
source, before a generator can photograph it, in about two seconds -- which is
why it is the mode `tools/check-all.py` runs, and why it runs in CI too.

**`--deep`** also OCRs (`tesseract`) every picture a reader can see: every
image under `docs/`, every `data:image` embedded in an `apps/*/manual.html` or
`quickstart.html`, and every page of every tracked PDF rendered by `pdftoppm`.
That is the half `git grep` cannot do, and it is minutes rather than seconds,
so it is for before a release and for a cron, not for every push.

Point 4 of the card: the rules cannot contain what they guard
-------------------------------------------------------------
This repository is public, and so are its Actions logs. A rule that spelt out
Jan's address would publish it; so would a hash of it, because there are only
~1.7 million UK postcodes and a hash of one is reversed in seconds. So:

  1. **The committed rules are shapes**, and the committed knowledge is the
     *other* direction -- an allowlist of the handful of values that are known
     to be fake or to be somebody's public business address. Any UK postcode,
     phone number, street address or e-mail address that is not on it is red.
     That is stricter than a denylist and it needs nothing secret: the address
     that JAN-846 found carries a postcode, and so does every real address
     worth leaking.
  2. **An optional untracked list of exact strings** -- one per line, `#` for
     comments -- catches what has no shape (a street name typed without its
     postcode, a name, a case reference). It lives outside the checkout, at
     `$PERSONAL_DATA_LITERALS` or else `~/.config/personal-data-guard/literals`
     in the *passwd* home (an agent run's `$HOME` is a sandbox). Matching
     ignores case, punctuation and spacing. Absent is fine and is said once;
     CI never has it, and rule 1 is what CI relies on.
  3. **The report never prints what matched.** It prints file, line, rule and
     the match's *shape* (letters as X, digits as 9), and for a literal only its line number in
     your list. A guard that echoed the address into a public CI log would be
     the third incident.

The `$HOME` rule (`/home/<user>/`) is applied only to what is published --
`docs/`, the guides and the PDFs, and everything OCR reads. `tools/` is full of
`/home/jan/src/...` defaults that are paths on Jan's own machine and harmless
in source; a `/home/jan/` *in a guide or a screenshot* is the 24 November
incident.

Both public repos
-----------------
desktop-manager carries a verbatim copy of this file, run by its
`.github/workflows/personal-data.yml` because it has no check-all.py. One file,
so both repos answer with the same rules: change it here and copy it there.
That is also why ALLOW and SAFE_EMAILS hold entries only desktop-manager needs.

Adding to the allowlist
-----------------------
Only for a value that is fictional or belongs to a business, with the reason
beside it. If you are adding something because the guard is in your way and you
are not sure which it is, it is not either.
"""

from __future__ import annotations

import argparse
import base64
import os
import pwd
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

# --- the rules -------------------------------------------------------------

# UK postcode, outward + space + inward. The space is required in text: without
# it every base64 blob and hash in the tree matches somewhere (measured: 19
# spaceless hits, all noise; 4 spaced hits, all on ALLOW below). The inward
# letters exclude C I K M O V, which Royal Mail never issues there.
POSTCODE = re.compile(r"\b[A-Z]{1,2}[0-9][A-Z0-9]? [0-9][ABD-HJLNP-UW-Z]{2}\b")

# The same, for what tesseract reads out of a picture. Measured on the JAN-846
# capture itself: the postcode's last letter, a J in grey placeholder text,
# came back as `]` at 1x and 2x and as `)` at 3x, so the strict rule above read
# the one picture this guard exists for and said nothing. The inward letters
# therefore also accept the glyphs OCR substitutes for a letter.
OCR_POSTCODE = re.compile(r"\b[A-Z]{1,2}[0-9][A-Z0-9]? ?[0-9][A-Z\]\)\[|}{]{2}")

# A house number, one or two capitalised words, a street type -- or the kind of
# building a flat number goes with, which is what JAN-846's address had.
STREET = re.compile(
    r"\b[0-9]{1,4}[A-Za-z]?,? (?:[A-Z][a-z]+ ){1,2}"
    r"(?:Street|Road|Avenue|Lane|Close|Drive|Crescent|Gardens|Terrace|Grove|"
    r"Mews|Square|Place|Way|Walk|Row|Rise|Hill|Court|Parade|"
    r"Apartments|Flats|Cottages|Mansions)\b")

# UK mobile and geographic numbers, with or without +44 and spaces.
PHONE = re.compile(
    r"(?:\+44 ?\(?0?\)? ?|\b0)(?:7[0-9]{3} ?[0-9]{3} ?[0-9]{3}|[1-3][0-9]{2,3} ?[0-9]{3} ?[0-9]{3,4})\b")

EMAIL = re.compile(r"\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}\b")

# A path into somebody's home. Published surfaces only -- see the docstring.
HOME_PATH = re.compile(r"/home/[a-z_][a-z0-9_-]*/")

# Values that match a shape and are known not to be anybody's. Compared after
# upper-casing and collapsing whitespace.
ALLOW = {
    "postcode": {
        "NW1 6XE": "221B Baker Street -- fictional; the JAN-846 replacement placeholder",
        "NG11 7GW": "Serif (Europe) Ltd's published business address, in the "
                    "WebPlus user guides under apps/webcreator/docs/reference/",
    },
    "street": {
        "221B BAKER STREET": "fictional; the JAN-846 replacement placeholder",
        "4, QUAY STREET": "Harbour & Co. Joinery, PAGEcreator's made-up sample business",
        "4 QUAY STREET": "the same sample business",
        "3 QUAY COTTAGES": "a made-up address in PAGEcreator's sample templates",
        "51 FRANKLIN STREET": "the Free Software Foundation's old postal address, "
                              "in the GPL text of vendored themes (desktop-manager)",
    },
    "phone": {
        "01234 567890": "the conventional dummy number in PAGEcreator's sample templates",
        "0123456789": "not a number at all: the digit set, in MOVIEeditor's _POINTS_OK",
    },
}
# Ofcom's ranges reserved for drama, which can never be anybody's number.
DRAMA_PHONE = re.compile(r"^(?:\+44 ?7700 ?900|07700 ?900|\+44 ?1632 ?960|01632 ?960|"
                         r"\+44 ?20 ?7946 ?0|020 ?7946 ?0)")
# What OCR makes of the dummy 01234 567890 in the WebPlus and PAGEcreator
# sample templates' small print. Measured on main with --deep: 567390, 557300,
# 267390 and, with the leading 1 lost, 0234-567800. Pictures only; in text the
# dummy has to be spelt exactly as ALLOW has it.
OCR_DUMMY_PHONE = re.compile(r"^01?234 ?[0-9]{6}$")
# And of 221B Baker Street: the B comes back as an 8.
OCR_ALLOW_STREET = {"2218 BAKER STREET"}

# E-mail domains that cannot be a mailbox (RFC 2606 / 6761), and the one
# GitHub mints so a commit need not carry a real address.
SAFE_DOMAINS = re.compile(
    r"(?:^|\.)(?:example(?:\.com|\.org|\.net)?|invalid|test|localhost|"
    r"users\.noreply\.github\.com)$", re.IGNORECASE)
SAFE_EMAILS = {
    "git@github.com",  # the ssh remote's user, not a mailbox
    # Upstream authors' own credits, published by them in the third-party KDE
    # themes and scripts desktop-manager vendors under files/. Theirs to publish
    # and not ours to strip from their work.
    "cyberang3l@gmail.com", "eliverlara@gmail.com", "esjeon@hyunmu.am",
    "gicalucejo@gmail.com", "himprakashd@gmail.com", "nopaste94@gmail.com",
    "vinceliuice@hotmail.com", "zayronxio@gmail.com", "zayronxio.gm@gmail.com",
}

# Files where an e-mail address is a credit its owner chose to publish. Keyed by
# path rather than by address, so the address is not written here and is not
# thereby allowed anywhere else: Jan signs the two SDDM themes he made in
# desktop-manager as "Sadistic Scribbler" with his own address as the author
# contact, which is a choice he made, not a leak.
EMAIL_CREDIT_FILES = {
    f"files/system/usr/share/sddm/themes/{theme}/{name}"
    for theme in ("Hello-Kitty", "White-Tiger") for name in ("AUTHORS", "metadata.desktop")
}

PUBLISHED_NAMES = {"manual.html", "quickstart.html", "manual.pdf", "quickstart.pdf"}
IMAGE_SUFFIXES = {".png", ".jpg", ".jpeg", ".webp", ".gif"}
UPSCALE_TO = 1200
DATA_URI = re.compile(r"data:([a-z]+/[a-z0-9.+-]+);base64,([A-Za-z0-9+/=]+)")


def is_published(rel: str) -> bool:
    return rel.startswith("docs/") or Path(rel).name in PUBLISHED_NAMES


def shape(s: str) -> str:
    """What a match looks like, without saying what it is."""
    return re.sub(r"[a-z]", "x", re.sub(r"[A-Z]", "X", re.sub(r"[0-9]", "9", s)))


def norm(s: str) -> str:
    return " ".join(s.upper().split())


def squash(s: str) -> str:
    """For the literals: case, punctuation and spacing all ignored."""
    return re.sub(r"[^a-z0-9]", "", s.lower())


# --- the literals ----------------------------------------------------------

def literals_path() -> Path:
    env = os.environ.get("PERSONAL_DATA_LITERALS")
    if env:
        return Path(env)
    return Path(pwd.getpwuid(os.getuid()).pw_dir) / ".config" / "personal-data-guard" / "literals"


def load_literals() -> tuple[Path, list[tuple[int, str]]]:
    path = literals_path()
    out = []
    if path.is_file():
        for n, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
            line = line.strip()
            if line and not line.startswith("#") and len(squash(line)) >= 4:
                out.append((n, squash(line)))
    return path, out


# --- matching --------------------------------------------------------------

def scan_text(text: str, published: bool, literals, ocr: bool = False,
              emails: bool = True) -> list[tuple[int, str]]:
    """(line number, description) for every hit in `text`."""
    hits = []
    postcode = OCR_POSTCODE if ocr else POSTCODE
    for ln, line in enumerate(text.splitlines(), 1):
        for m in postcode.finditer(line):
            if norm(m.group()) not in ALLOW["postcode"]:
                hits.append((ln, f"UK postcode, shaped {shape(m.group())}"))
        for m in STREET.finditer(line):
            if norm(m.group()) not in ALLOW["street"] and not (
                    ocr and norm(m.group()) in OCR_ALLOW_STREET):
                hits.append((ln, f"street address, shaped {shape(m.group())}"))
        for m in PHONE.finditer(line):
            v = norm(m.group())
            if v not in ALLOW["phone"] and not DRAMA_PHONE.match(v) and not (
                    ocr and OCR_DUMMY_PHONE.match(v)):
                hits.append((ln, f"UK phone number, shaped {shape(m.group())}"))
        for m in EMAIL.finditer(line) if emails else ():
            addr = m.group()
            if addr.lower() not in SAFE_EMAILS and not SAFE_DOMAINS.search(addr.split("@", 1)[1]):
                hits.append((ln, f"e-mail address at a real domain, shaped {shape(addr)}"))
        if published:
            for m in HOME_PATH.finditer(line):
                hits.append((ln, f"path into a home directory, shaped {shape(m.group())}"))
        if literals:
            sq = squash(line)
            for n, lit in literals:
                if lit in sq:
                    hits.append((ln, f"line {n} of your local literals list"))
    return hits


def blank_data_uris(text: str) -> str:
    return DATA_URI.sub(lambda m: f"data:{m.group(1)};base64,", text)


def literal_hits_whole(text: str, literals) -> list[tuple[int, str]]:
    """Literals across line breaks too -- OCR splits an address over lines."""
    sq = squash(text)
    return [(0, f"line {n} of your local literals list") for n, lit in literals if lit in sq]


# --- reading ---------------------------------------------------------------

def tracked_files() -> list[str]:
    out = subprocess.run(["git", "-C", str(ROOT), "ls-files", "-z"],
                         capture_output=True, check=True).stdout
    return [p for p in out.decode().split("\0") if p]


def pdf_text(path: Path) -> str:
    return subprocess.run(["pdftotext", "-layout", str(path), "-"],
                          capture_output=True, text=True, check=True).stdout


def ocr(image: Path, tmp: Path) -> str:
    """What tesseract reads, from a greyscale copy at least UPSCALE_TO wide.

    A dialog capture in a guide is ~800px wide with grey placeholder text in a
    small UI font, and tesseract reads that badly at 1x: on the JAN-846 capture
    it dropped half the postcode. Doubling it is what read it back."""
    from PIL import Image
    with Image.open(image) as im:
        im = im.convert("L")
        if im.width < UPSCALE_TO:
            k = -(-UPSCALE_TO // im.width)
            im = im.resize((im.width * k, im.height * k), Image.LANCZOS)
        big = tmp / "ocr.png"
        im.save(big)
    try:
        # One thread: tesseract's OpenMP default takes every core, and this is
        # Jan's own desktop -- see check-all.py on running one thing at a time.
        return subprocess.run(["tesseract", str(big), "-", "--psm", "3"],
                              capture_output=True, text=True,
                              env={**os.environ, "OMP_THREAD_LIMIT": "1"}).stdout
    finally:
        big.unlink()


def need(tool: str) -> None:
    if not shutil.which(tool):
        sys.exit(f"check-no-personal-data: `{tool}` is not installed, so this run "
                 f"cannot read what it was asked to read. Not a pass.")


def pictures(rel: str, path: Path, tmp: Path):
    """(label, image path) for every picture a reader of `rel` can see."""
    suffix = path.suffix.lower()
    if suffix in IMAGE_SUFFIXES:
        yield rel, path
    elif suffix == ".pdf":
        stem = tmp / re.sub(r"\W", "_", rel)
        subprocess.run(["pdftoppm", "-r", "200", "-png", str(path), str(stem)],
                       check=True, capture_output=True)
        for page in sorted(tmp.glob(stem.name + "-*.png")):
            yield f"{rel} page {int(page.stem.rsplit('-', 1)[1])}", page
    elif suffix in {".html", ".htm"}:
        text = path.read_text(encoding="utf-8", errors="replace")
        for i, m in enumerate(DATA_URI.finditer(text), 1):
            if not m.group(1).startswith("image/") or m.group(1) == "image/svg+xml":
                continue
            ext = "." + m.group(1).split("/")[1].replace("jpeg", "jpg")
            img = tmp / (re.sub(r"\W", "_", rel) + f"-{i}{ext}")
            img.write_bytes(base64.b64decode(m.group(2)))
            line = text.count("\n", 0, m.start()) + 1
            yield f"{rel}:{line} embedded picture {i}", img


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("files", nargs="*", type=Path,
                    help="scan these instead of every tracked file; each counts as published")
    ap.add_argument("--deep", action="store_true",
                    help="also OCR every picture under docs/, in the guides and in the PDFs")
    args = ap.parse_args()

    lit_path, literals = load_literals()
    if args.files:
        targets = [(str(p), p.resolve(), True) for p in args.files]
    else:
        targets = [(rel, ROOT / rel, is_published(rel)) for rel in tracked_files()]

    faults: list[str] = []
    pdfs = [t for t in targets if t[1].suffix.lower() == ".pdf"]
    if pdfs:
        need("pdftotext")

    for rel, path, published in targets:
        if not path.is_file():
            continue
        if path.suffix.lower() == ".pdf":
            text = pdf_text(path)
            for ln, what in scan_text(text, published, literals):
                faults.append(f"{rel} (text, line {ln}): {what}")
            continue
        data = path.read_bytes()
        if b"\0" in data[:8192]:
            continue
        text = blank_data_uris(data.decode("utf-8", errors="replace"))
        for ln, what in scan_text(text, published, literals,
                                  emails=rel not in EMAIL_CREDIT_FILES):
            faults.append(f"{rel}:{ln}: {what}")

    seen_pictures = 0
    if args.deep:
        need("tesseract")
        need("pdftoppm")
        with tempfile.TemporaryDirectory(prefix="personal-data-") as td:
            tmp = Path(td)
            for rel, path, published in targets:
                if not (published and path.is_file()):
                    continue
                for label, img in pictures(rel, path, tmp):
                    seen_pictures += 1
                    text = ocr(img, tmp)
                    hits = scan_text(text, True, literals, ocr=True) + literal_hits_whole(text, literals)
                    for _, what in dict.fromkeys(hits):
                        faults.append(f"{label} (OCR): {what}")
                    if img.parent == tmp:
                        img.unlink()

    lits = (f"{len(literals)} local literal(s) from {lit_path}" if literals
            else f"no local literals list ({lit_path}) -- shapes only")
    scope = f"{len(targets)} file(s)" + (f", {seen_pictures} picture(s) OCR'd" if args.deep else "")
    if faults:
        for f in dict.fromkeys(faults):
            print(f"  {f}")
        print(f"no-personal-data: {len(set(faults))} problem(s) in {scope}; {lits}.")
        print("  Nothing above says what matched, on purpose: open the file and look.")
        return 1
    print(f"no-personal-data: ok, {scope}; {lits}.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
