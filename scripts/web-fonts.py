#!/usr/bin/env python3
"""Czcionki zapasowe dla wersji przeglądarkowej Godota.

W przeglądarce gra nie ma dostępu do czcionek systemu, więc emoji i znaki typu ☰ ★ ↑ byłyby kwadracikami.
Skrypt wycina z Noto Color Emoji i DejaVu Sans tylko znaki użyte w grze (całe Noto to ~10 MB) i zapisuje:
  godot/ui/fonts/EmojiWeb.ttf, godot/ui/fonts/SymbolsWeb.ttf
Uruchom po dodaniu nowego emoji (test godot/tests/ui/test_web_fonts.gd powie, że czegoś brakuje):
  pip install fonttools && python3 scripts/web-fonts.py [NotoColorEmoji.ttf] [DejaVuSans.ttf]
"""
import glob
import os
import sys

from fontTools import subset
from fontTools.ttLib import TTFont

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'godot')
FONTS = os.path.join(ROOT, 'ui', 'fonts')
EMOJI = sys.argv[1] if len(sys.argv) > 1 else '/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf'
SYMBOLS = sys.argv[2] if len(sys.argv) > 2 else '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf'


def used_chars():
    out = set()
    for pattern in ('**/*.gd', 'data/**/*.json'):
        for path in glob.glob(os.path.join(ROOT, pattern), recursive=True):
            if os.sep + 'tests' + os.sep in path:
                continue
            with open(path, encoding='utf8') as f:
                out |= {ord(c) for c in f.read() if ord(c) > 126}
    return out


def cut(src, chars, dst):
    opts = subset.Options()
    opts.layout_features = ['*']
    opts.name_IDs = ['*']
    opts.notdef_outline = True
    font = subset.load_font(src, opts)
    s = subset.Subsetter(opts)
    s.populate(unicodes=chars)
    s.subset(font)
    subset.save_font(font, dst, opts)
    print(f'{os.path.basename(dst)}: {len(chars)} znaków, {os.path.getsize(dst) // 1024} KB')


nunito = set(TTFont(os.path.join(FONTS, 'Nunito-Regular.ttf')).getBestCmap())
emoji_all = set(TTFont(EMOJI).getBestCmap())
symbols_all = set(TTFont(SYMBOLS).getBestCmap())
need = used_chars() - nunito
emoji = need & emoji_all
symbols = (need - emoji) & symbols_all
# łącznik i selektor wyglądu emoji (np. ⚙️, 👨‍🌾) – muszą być w tej samej czcionce co znak
emoji |= {0x200D, 0xFE0F} & emoji_all
cut(EMOJI, emoji, os.path.join(FONTS, 'EmojiWeb.ttf'))
cut(SYMBOLS, symbols, os.path.join(FONTS, 'SymbolsWeb.ttf'))
missing = need - emoji - symbols - {0xFE0F}
print('Bez czcionki:', ' '.join(f'{chr(c)} U+{c:04X}' for c in sorted(missing)) or 'brak')
