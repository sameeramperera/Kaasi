#!/usr/bin/env python3
"""Cuts Noto Color Emoji down to the emoji in lib/data/emoji_catalog.dart.

Usage: python3 tool/make_emoji_font.py NotoColorEmoji-Regular.ttf
Font: https://github.com/google/fonts/tree/main/ofl/notocoloremoji
"""
import os
import re
import sys

from fontTools import subset

root = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
catalog = open(os.path.join(root, 'lib/data/emoji_catalog.dart'), encoding='utf-8').read()
emoji = re.findall(r"CatalogEmoji\('([^']+)'", catalog)
text = ''.join(emoji) + '️‍'

options = subset.Options()
options.layout_features = ['*']  # keeps emoji sequences
options.name_IDs = ['*']
options.notdef_outline = True
options.drop_tables = ['SVG']  # Flutter draws COLR
font = subset.load_font(sys.argv[1], options)
s = subset.Subsetter(options)
s.populate(text=text)
s.subset(font)
for rec in font['name'].names:
    if rec.nameID in (1, 4, 16):
        rec.string = 'Kaasi Emoji'
    elif rec.nameID == 6:
        rec.string = 'KaasiEmoji'
out = os.path.join(root, 'assets/fonts/KaasiEmoji.ttf')
subset.save_font(font, out, options)
print(len(emoji), 'emoji,', os.path.getsize(out) // 1024, 'KB')
