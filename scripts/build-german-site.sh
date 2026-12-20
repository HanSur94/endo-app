#!/usr/bin/env bash
# Builds the static German homepage docs/de/index.html from the English page and the dictionary,
# so there is one page to maintain and search engines get a real German page (not a script swap).
#
#   docs/index.html      the page; every translatable element carries a data-i18n* attribute
#   docs/_i18n/de.json   English text -> German text (Jekyll does not publish _folders)
#
# How to change the site: edit docs/index.html, add or change the German in docs/_i18n/de.json,
# run this script, commit all three files. A text without German, or a German entry nothing uses,
# stops the build, so the two pages cannot drift apart unnoticed.
#
# Markers in docs/index.html:
#   data-i18n="KEY"        element text            data-i18n-html="KEY"  element HTML (KEY = plain text)
#   data-i18n-alt="KEY"    the alt attribute       data-i18n-aria="KEY"  the aria-label attribute
#   data-href-de="URL"     German link target      <!-- en-only:start/end -->  left out of the German page
# <title>, the description and the Open Graph texts are looked up by their English wording.
#
# Usage: scripts/build-german-site.sh          rewrite docs/de/index.html
#        scripts/build-german-site.sh --check  exit 1 if docs/de/index.html is not what the sources give
set -euo pipefail
cd "$(dirname "$0")/.."
python3 - "$@" <<'PY'
import html, json, pathlib, re, sys

SRC, DICT, OUT = pathlib.Path('docs/index.html'), pathlib.Path('docs/_i18n/de.json'), pathlib.Path('docs/de/index.html')
BASE = 'https://hansur94.github.io/endo-app/'
page = SRC.read_text()
de = json.loads(DICT.read_text())
used, problems = set(), []


def tr(key):
    key = html.unescape(key)
    if key not in de:
        problems.append('no German for: ' + key)
        return key
    used.add(key)
    return de[key]


def once(old, new, count=1):
    global page
    if page.count(old) != count:
        sys.exit('build-german-site: expected %d x %r in %s, found %d' % (count, old, SRC, page.count(old)))
    page = page.replace(old, new)


# 1. English-only blocks (the redirect to de/).
page, n = re.subn(r'<!-- en-only:start -->.*?<!-- en-only:end -->\n?', '', page, flags=re.S)
if n != 1:
    sys.exit('build-german-site: expected exactly one en-only block')

# 2. Head: language, canonical, Open Graph, structured data.
once('<html lang="en">', '<html lang="de">')
once('<link rel="canonical" href="%s">' % BASE, '<link rel="canonical" href="%sde/">' % BASE)
once('<meta property="og:url" content="%s">' % BASE, '<meta property="og:url" content="%sde/">' % BASE)
once('<meta property="og:locale" content="en_US">', '<meta property="og:locale" content="de_DE">')
once('<meta property="og:locale:alternate" content="de_DE">', '<meta property="og:locale:alternate" content="en_US">')
once('"inLanguage": "en",', '"inLanguage": "de",')
once('"url": "%s",' % BASE, '"url": "%sde/",' % BASE)
head_end = page.index('</head>')
head, body = page[:head_end], page[head_end:]
for m in set(re.findall(r'<title>(.*?)</title>', head)
             + re.findall(r'<meta (?:name="description"|property="og:(?:title|description)") content="([^"]*)">', head)):
    german = tr(m)
    if '"' in german:
        sys.exit('build-german-site: a head text must not contain a double quote: ' + german)
    head = head.replace(m, html.escape(german, quote=False))
page = head + body

# 3. Language switch.
once('<a data-lang="en" href="./" hreflang="en" lang="en" aria-label="English" aria-current="true">EN</a>',
     '<a data-lang="en" href="../" hreflang="en" lang="en" aria-label="English">EN</a>')
once('<a data-lang="de" href="de/" hreflang="de" lang="de" aria-label="Deutsch">DE</a>',
     '<a data-lang="de" href="./" hreflang="de" lang="de" aria-label="Deutsch" aria-current="true">DE</a>')

# 4. Texts.
def element(kind):
    def sub(m):
        german = tr(m.group(3))
        inner = german if kind == 'html' else html.escape(german, quote=False)
        return m.group(1) + inner + m.group(5)
    return sub

attr = {'text': 'data-i18n', 'html': 'data-i18n-html'}
for kind in ('text', 'html'):
    page = re.sub(r'(<(\w+)\b[^>]*?\s%s="([^"]*)"[^>]*>)(.*?)(</\2>)' % attr[kind], element(kind), page, flags=re.S)


def attribute(marker, name):
    def sub(m):
        tag = m.group(0)
        german = html.escape(tr(re.search(r'\s%s="([^"]*)"' % marker, tag).group(1)), quote=True)
        tag, n = re.subn(r'(\s%s=")[^"]*(")' % name, lambda a: a.group(1) + german + a.group(2), tag, count=1)
        if n != 1:
            problems.append('%s without %s: %s' % (marker, name, tag[:80]))
        return tag
    return sub

page = re.sub(r'<\w+\b[^>]*\sdata-i18n-alt="[^"]*"[^>]*>', attribute('data-i18n-alt', 'alt'), page)
page = re.sub(r'<\w+\b[^>]*\sdata-i18n-aria="[^"]*"[^>]*>', attribute('data-i18n-aria', 'aria-label'), page)

# 5. Links with a German target, then drop the markers.
page = re.sub(r'<a\b[^>]*\sdata-href-de="[^"]*"[^>]*>',
              lambda m: re.sub(r'(\shref=")[^"]*(")', lambda a: a.group(1) + re.search(r'data-href-de="([^"]*)"', m.group(0)).group(1) + a.group(2), m.group(0), count=1),
              page)
page = re.sub(r'\s+data-(?:i18n(?:-html|-alt|-aria)?|href-en|href-de)="[^"]*"', '', page)

# 6. The German page lives one folder down.
page = re.sub(r'((?:src|href|poster)=")((?:assets|screenshots)/)', r'\1../\2', page)

page = page.replace('<!doctype html>\n', '<!doctype html>\n<!-- GENERATED by scripts/build-german-site.sh from docs/index.html and docs/_i18n/de.json. Do not edit: change those and rerun. -->\n', 1)

problems += ['German entry nothing uses: ' + k for k in de if k not in used]
if 'data-i18n' in page:
    problems.append('a data-i18n marker survived; the element probably nests a tag of its own kind')
if problems:
    sys.exit('build-german-site:\n  ' + '\n  '.join(problems))

if '--check' in sys.argv:
    if not OUT.exists() or OUT.read_text() != page:
        sys.exit('docs/de/index.html is out of date — run scripts/build-german-site.sh')
    print('docs/de/index.html in sync')
else:
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(page)
    print('wrote', OUT)
PY
