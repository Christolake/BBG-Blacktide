"""Offline, process-local Blacktide typography and desktop palette."""
import ctypes as C
import ctypes.util
from pathlib import Path
import sys
import tkinter.font as tkfont

BG, PANEL, GOLD, TEXT, MUTED = "#0b0a0e", "#15131c", "#e3d8c4", "#ddd6cc", "#978f9a"
FIELD, BORDER, BUTTON, HOVER = "#0e0c13", "#3a3444", "#1c1925", "#262230"
RED, RED_TEXT, PLAQUE = "#b3141a", "#d8423f", "#1f1b28"
FONT_FILES = ("Cinzel-Bold.ttf", "EBGaramond-Regular.ttf")


def font_paths():
    base = (Path(sys._MEIPASS) / "fonts" if getattr(sys, "frozen", False)
            else Path(__file__).resolve().parents[1] / "Media" / "fonts")
    return [base / filename for filename in FONT_FILES]


def register_fonts():
    """Load only bundled fonts for this process, without installing system fonts."""
    paths = font_paths()
    if not all(p.is_file() for p in paths):
        return False
    try:
        if sys.platform == "win32":
            add = C.WinDLL("gdi32").AddFontResourceExW
            add.argtypes = [C.c_wchar_p, C.c_uint, C.c_void_p]
            add.restype = C.c_int
            return all([add(str(p), 0x10, None) > 0 for p in paths])  # FR_PRIVATE
        if sys.platform == "darwin":
            cf = C.CDLL("/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation")
            ct = C.CDLL("/System/Library/Frameworks/CoreText.framework/CoreText")
            url = cf.CFURLCreateFromFileSystemRepresentation
            url.argtypes = [C.c_void_p, C.c_char_p, C.c_long, C.c_bool]
            url.restype = C.c_void_p
            cf.CFRelease.argtypes = [C.c_void_p]
            reg = ct.CTFontManagerRegisterFontsForURL
            reg.argtypes = [C.c_void_p, C.c_uint32, C.c_void_p]
            reg.restype = C.c_bool
            results = []
            for p in paths:
                raw = str(p).encode("utf-8")
                handle = url(None, raw, len(raw), False)
                if not handle:
                    return False
                try:
                    results.append(reg(handle, 1, None))  # process scope
                finally:
                    cf.CFRelease(handle)
            return all(results)
        lib = C.CDLL(ctypes.util.find_library("fontconfig") or "libfontconfig.so.1")
        add = lib.FcConfigAppFontAddFile
        add.argtypes = [C.c_void_p, C.c_char_p]
        add.restype = C.c_int
        return all([bool(add(None, str(p).encode())) for p in paths])
    except (OSError, AttributeError):
        return False


# Tk enumerates font families at startup; register before any Tk root is made.
FONTS_REGISTERED = register_fonts()


def apply_fonts(root):
    families = {name.casefold(): name for name in tkfont.families(root)}
    heading = families.get("cinzel", "Georgia")
    body = families.get("eb garamond", "Georgia")
    named = set(tkfont.names(root))
    for name in ("TkDefaultFont", "TkTextFont", "TkMenuFont", "TkCaptionFont",
                 "TkSmallCaptionFont", "TkHeadingFont", "TkTooltipFont"):
        if name in named:
            f = tkfont.nametofont(name, root=root)
            f.configure(family=body, size=13)
    return (heading, 21, "bold"), (heading, 15, "bold"), (body, 13)
