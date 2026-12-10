"""Build WebView reading assets from the same verified sources as the iOS app."""
import argparse
import json
import shutil
import struct
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SHARED = ROOT / 'shared/yordamchi_content'
IOS = ROOT / 'ios/Qori'


def write_json(path, value):
    path.write_text(json.dumps(value, ensure_ascii=False, separators=(',', ':')), encoding='utf-8')


def read_rows(path):
    records = {}
    notice = []
    for line in path.read_text(encoding='utf-8').splitlines():
        if line.startswith('#'):
            notice.append(line)
        elif line.strip():
            surah, verse, text = line.split('|', 2)
            key = (int(surah), int(verse))
            if key in records or not text:
                raise ValueError(f'Invalid verse {key} in {path}')
            records[key] = text
    return records, '\n'.join(notice)


def woff(sfnt):
    """Wrap existing OpenType tables in WOFF 1, preserving COLR and both CPAL palettes."""
    signature, count = struct.unpack_from('>4sH', sfnt)
    tables = list(struct.iter_unpack('>4sIII', sfnt[12:12 + 16 * count]))
    payload = bytearray()
    directory = bytearray()
    start = 44 + 20 * count
    for tag, checksum, offset, length in sorted(tables):
        data = sfnt[offset:offset + length]
        if len(data) != length:
            raise ValueError('Truncated OpenType table')
        compressed = zlib.compress(data, 6)
        block = compressed if len(compressed) < length else data
        directory.extend(struct.pack('>4sIIII', tag, start + len(payload), len(block), length, checksum))
        payload.extend(block)
        payload.extend(bytes(-len(payload) % 4))
    original_size = 12 + 16 * count + sum((length + 3) & ~3 for _, _, _, length in tables)
    header = struct.pack('>4s4sIHHIHHIIIII', b'wOFF', signature, start + len(payload), count, 0,
                         original_size, 1, 0, 0, 0, 0, 0, 0)
    return header + directory + payload


def build(assets):
    reading = assets / 'content/reading'
    fonts = assets / 'content/tajwid'
    reading.mkdir(parents=True, exist_ok=True)
    fonts.mkdir(parents=True, exist_ok=True)
    quran = SHARED / 'quran'
    sources = [quran / name for name in ('quran-uthmani.txt', 'quran-simple.txt', 'uz-sodik.txt')]
    sources.append(IOS / 'Resources/Tajwid/verses.txt')
    columns, licenses = zip(*(read_rows(source) for source in sources))
    names = (quran / 'surah-names.txt').read_text(encoding='utf-8').splitlines()
    if len(names) != 114 or len(columns[0]) != 6236 or any(c.keys() != columns[0].keys() for c in columns):
        raise ValueError('Quran corpus mismatch')
    index = []
    pages = [[] for _ in range(604)]
    for number, name in enumerate(names, start=1):
        verses = []
        for key in sorted(k for k in columns[0] if k[0] == number):
            uthmani, simple, translation, tajwid = (c[key] for c in columns)
            page, glyphs = tajwid.split('|', 1)
            page = int(page)
            if key[1] != len(verses) + 1 or not 1 <= page <= 604:
                raise ValueError(f'Invalid verse {key}')
            verses.append([page, glyphs, uthmani, simple, translation])
            if number not in pages[page - 1]:
                pages[page - 1].append(number)
        if not verses:
            raise ValueError(f'Missing surah {number}')
        index.append({'id': number, 'name': name, 'count': len(verses)})
        write_json(reading / f's{number}.json', {'verses': verses, 'notices': [s for s in licenses if s]})
    if not all(pages):
        raise ValueError('Missing mushaf page')
    write_json(reading / 'index.json', {'surahs': index, 'pages': pages})
    for png in ('bismillah.png', 'bismillah-dark.png'):
        shutil.copyfile(IOS / 'Assets.xcassets/Bismillah.imageset' / png, fonts / png)
    for page in range(1, 605):
        packed = IOS / f'Resources/Tajwid/p{page}.ttf.zlib'
        (fonts / f'p{page}.woff').write_bytes(woff(zlib.decompress(packed.read_bytes(), -15)))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('assets', type=Path, help='destination Android assets directory')
    build(parser.parse_args().assets)
