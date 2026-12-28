"""يحوّل بيانات صفحة «القرآن بصريًا» إلى موارد التطبيق. يُعاد تشغيله كلما كبرت البيانات.

    python -X utf8 tools/convert.py --page <مجلد فيه index.html و data/> --tanzil <ملف نص Tanzil>

المصدر للقراءة فقط. لا يُكتب شيء قبل أن تجتاز كل السور الفحص.
"""
import argparse, json, pathlib, re, sys

sys.path.insert(0, str(pathlib.Path(__file__).parent))
from check import OUT, ROOT, TANZIL, check, read_tanzil

ap = argparse.ArgumentParser()
ap.add_argument('--page', required=True, type=pathlib.Path)
ap.add_argument('--tanzil', required=True, type=pathlib.Path)
A = ap.parse_args()

raw_text = A.tanzil.read_bytes()
verses, notice = read_tanzil(raw_text.decode('utf8'))
html = (A.page / 'index.html').read_text(encoding='utf8')
idx = json.JSONDecoder().raw_decode(html, html.index('const IDX=') + len('const IDX='))[0]
assert len(idx) == 114


def convert(n):
    t = (A.page / f'data/{n:03}.js').read_text(encoding='utf8').strip()
    m = re.fullmatch(r'QD\((\d+),(\{.*\})\);?', t, re.S)
    assert m and int(m[1]) == n, f'صيغة غير متوقعة في السورة {n}'
    d = json.loads(m[2])
    count = len(d['ayat'])
    known = {'ayat', 'pr', 'refs', 'np', 'tf', 'secs', 'theme', 'src'}
    assert set(d) <= known, f'مفاتيح جديدة في السورة {n}: {set(d) - known}'
    ayat = [d['ayat'][str(v)] for v in range(1, count + 1)]
    first = verses[n, 1]
    joined = ' '.join(ayat[0])
    assert first.endswith(joined), n
    o = dict(notice=notice, n=n, name=idx[n - 1][0], basmala=first[:-len(joined)].strip(' ') or None, ayat=ayat)
    if 'pr' in d:
        assert all(1 <= int(v) <= count for v in d['pr']), n
        o['pronouns'] = [d['pr'].get(str(v), []) for v in range(1, count + 1)]
    o['noPronouns'] = bool(d.get('np'))
    o['refs'] = d.get('refs', {})
    if 'tf' in d:
        o['tafsir'] = [dict(a=p['a'], b=p['b'], x=[dict(t=t, s=s, v=v) for t, s, v in p['x']]) for p in d['tf']]
    if 'secs' in d:
        o['theme'], o['sections'] = d['theme'], d['secs']
    o['sources'] = d.get('src', [])
    return o


S = [convert(n) for n in range(1, 115)]
index = dict(surahs=[dict(n=s['n'], name=s['name'], count=len(s['ayat']), tafsir='tafsir' in s, pronouns='pronouns' in s,
                          noPronouns=s['noPronouns'], sections='sections' in s) for s in S])
report = check(index, S, raw_text.decode('utf8'))

dump = lambda o: json.dumps(o, ensure_ascii=False, separators=(',', ':')) + '\n'
files = {OUT / 'index.json': dump(index).encode('utf8'), TANZIL: raw_text}
files.update({OUT / f'{s["n"]:03}.json': dump(s).encode('utf8') for s in S})
OUT.mkdir(parents=True, exist_ok=True)
changed = 0
for f, b in files.items():
    if not f.exists() or f.read_bytes() != b:
        f.write_bytes(b); changed += 1
print(report); print(f'ملفات تغيّرت: {changed}')
