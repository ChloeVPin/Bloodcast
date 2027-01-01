"""Looks for what an older macOS has not. It fails for a sign that came after macOS 15.0, and when the macOS that it runs on has no such page
in System Settings, or has not one of the functions that are looked up by name."""
import ctypes, glob, plistlib, re, sys

PRIVATE = "/System/Library/PrivateFrameworks/"
FUNCTIONS = {PRIVATE + "login.framework/Versions/Current/login": "SACLockScreenImmediate", PRIVATE + "TCC.framework/TCC": "TCCAccessPreflight",
             "/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices": "_AXUIElementGetWindow",
             "/usr/lib/libSystem.B.dylib": "responsibility_spawnattrs_setdisclaim"}


def read(path):
    with open(path, "rb") as f: return plistlib.load(f)


def signs():
    known = read("/System/Library/CoreServices/CoreGlyphs.bundle/Contents/Resources/name_availability.plist")
    since = {name: known["year_to_release"][year]["macOS"] for name, year in known["symbols"].items()}
    for file in sorted(glob.glob("native/mac/*")):
        for name in re.findall(r'@"([a-z0-9.]+)"', open(file, encoding="utf-8").read()):
            if [int(part) for part in since.get(name, "0").split(".")] > [15, 0]: yield f"{file}: the sign {name} came with macOS {since[name]}"


def pages():
    for name, page, icon in re.findall(r'\("([^"]+)", "(com\.apple[^"]+)", "([^"]+)"\)', open("src/search/sources_mac.blood", encoding="utf-8").read()):
        try: there = read(f"/System/Library/ExtensionKit/Extensions/{icon}.appex/Contents/Info.plist")["CFBundleIdentifier"]
        except OSError: there = "nothing"
        # Before macOS 27 System Settings has this one in itself, and icon_path takes its icon.
        if there == "nothing" and name == "General": continue
        if there != page: yield f"the page {name} is not {page} in {icon}, there is {there}"


def functions():
    for library, name in FUNCTIONS.items():
        try: getattr(ctypes.CDLL(library), name)
        except (OSError, AttributeError): yield f"{name} is not in {library}"


bad = [*signs(), *pages(), *functions()]
for line in bad: print("FAIL", line)
if not bad: print("ok   every sign is there on macOS 15.0, and this macOS has every page and function")
sys.exit(bool(bad))
