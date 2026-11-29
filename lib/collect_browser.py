"""Export a Chromium-family profile's bookmarks and extension list.

Usage: collect_browser.py PROFILE_DIR OUT_DIR LABEL
Writes OUT_DIR/bookmarks-LABEL.html (the Netscape format every browser can
import) and OUT_DIR/extensions-LABEL.txt. Reads the profile; never changes it.
Prints one summary line per file written.
"""
import html
import json
import sys
from pathlib import Path

profile, out, label = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3]
out.mkdir(parents=True, exist_ok=True)


def stamp(value):
    """Chromium stores microseconds since 1601; the export wants Unix seconds."""
    try:
        return max(0, int(value) // 1_000_000 - 11_644_473_600)
    except (TypeError, ValueError):
        return 0


def render(node, depth, lines, counter):
    pad = '    ' * depth
    for child in node.get('children', []):
        name = html.escape(child.get('name', ''))
        if child.get('type') == 'folder':
            lines.append(f'{pad}<DT><H3 ADD_DATE="{stamp(child.get("date_added"))}">{name}</H3>')
            lines.append(f'{pad}<DL><p>')
            render(child, depth + 1, lines, counter)
            lines.append(f'{pad}</DL><p>')
        elif child.get('type') == 'url':
            counter[0] += 1
            url = html.escape(child.get('url', ''), quote=True)
            lines.append(f'{pad}<DT><A HREF="{url}" ADD_DATE="{stamp(child.get("date_added"))}">{name}</A>')


bookmarks = profile / 'Bookmarks'
if bookmarks.is_file():
    roots = json.loads(bookmarks.read_text(encoding='utf-8')).get('roots', {})
    lines = ['<!DOCTYPE NETSCAPE-Bookmark-file-1>',
             '<META HTTP-EQUIV="Content-Type" CONTENT="text/html; charset=UTF-8">',
             '<TITLE>Bookmarks</TITLE>', '<H1>Bookmarks</H1>', '<DL><p>']
    counter = [0]
    for key, title in (('bookmark_bar', 'Bookmarks bar'), ('other', 'Other bookmarks'), ('synced', 'Mobile bookmarks')):
        root = roots.get(key)
        if not isinstance(root, dict) or not root.get('children'):
            continue
        toolbar = ' PERSONAL_TOOLBAR_FOLDER="true"' if key == 'bookmark_bar' else ''
        lines.append(f'    <DT><H3{toolbar}>{title}</H3>')
        lines.append('    <DL><p>')
        render(root, 2, lines, counter)
        lines.append('    </DL><p>')
    lines.append('</DL><p>')
    target = out / f'bookmarks-{label}.html'
    target.write_text('\n'.join(lines) + '\n', encoding='utf-8')
    print(f'{target.name}: {counter[0]} bookmark(s)')


def extension_name(directory):
    """The newest installed version's display name, resolving localised names."""
    versions = sorted((path for path in directory.iterdir() if (path / 'manifest.json').is_file()),
                      key=lambda path: path.stat().st_mtime)
    if not versions:
        return None
    version = versions[-1]
    try:
        manifest = json.loads((version / 'manifest.json').read_text(encoding='utf-8-sig'))
    except (OSError, ValueError):
        return None
    name = str(manifest.get('name', ''))
    if name.startswith('__MSG_') and name.endswith('__'):
        key = name[6:-2].lower()
        for locale in (manifest.get('default_locale', 'en'), 'en', 'en_US'):
            messages = version / '_locales' / str(locale) / 'messages.json'
            if messages.is_file():
                try:
                    table = {k.lower(): v for k, v in json.loads(messages.read_text(encoding='utf-8-sig')).items()}
                except (OSError, ValueError):
                    continue
                if key in table:
                    return str(table[key].get('message', name))
    return name or None


extensions = profile / 'Extensions'
rows = []
if extensions.is_dir():
    for directory in sorted(extensions.iterdir()):
        if not directory.is_dir() or directory.name == 'Temp':
            continue
        name = extension_name(directory)
        if name:
            rows.append(f'{name}\thttps://chromewebstore.google.com/detail/{directory.name}')
target = out / f'extensions-{label}.txt'
target.write_text('# Installed extensions: name, then the page to reinstall it from.\n'
                  + ''.join(row + '\n' for row in sorted(rows, key=str.lower)), encoding='utf-8')
print(f'{target.name}: {len(rows)} extension(s)')
