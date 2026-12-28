"""يفحص موارد التطبيق المحفوظة مقابل ملف Tanzil الأصلي:  python -X utf8 tools/check.py"""
import json, pathlib, re

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / 'Resources/Quran'
TANZIL = ROOT / 'Tanzil/quran-uthmani.txt'


def read_tanzil(text):
    verses, notice = {}, []
    for line in text.splitlines():
        c = line.split('|')
        if len(c) == 3 and not line.startswith('#'):
            verses[int(c[0]), int(c[1])] = c[2]
        elif line.startswith('#'):
            notice.append(line)
    assert len(verses) == 6236, len(verses)
    notice = '\n'.join(notice)
    assert 'Tanzil Project' in notice and 'CHANGING IT IS NOT ALLOWED' in notice
    return verses, notice


def check(index, surahs, tanzil):
    verses, notice = read_tanzil(tanzil)
    assert [s['n'] for s in surahs] == list(range(1, 115)) and len(index['surahs']) == 114
    same = marks = explained = 0
    for i, s in zip(index['surahs'], surahs):
        n, ay = s['n'], s['ayat']
        assert s['notice'] == notice, n
        assert (i['n'], i['name'], i['count']) == (n, s['name'], len(ay)), n
        assert (i['tafsir'], i['pronouns'], i['sections']) == ('tafsir' in s, 'pronouns' in s, 'sections' in s), n
        for v, w in enumerate(ay, 1):
            t = ' '.join(w)
            if v == 1 and s['basmala']: t = s['basmala'] + ' ' + t
            assert t == verses[n, v], f'اختلف نص {n}:{v}'
            same += 1
        src = lambda l: all(0 <= x < len(s['sources']) for x in l)
        assert all(re.match(r'https://', x['u']) for x in s['sources']), n
        for r in s['refs'].values():
            assert all(1 <= v <= len(ay) and 0 <= a <= b < len(ay[v - 1]) for v, a, b in r['m']), n
        if 'pronouns' in s:
            assert len(s['pronouns']) == len(ay), n
            for v, l in enumerate(s['pronouns']):
                for p in l:
                    assert 0 <= p['s'] < p['e'] <= len(ay[v][p['w']]), (n, v + 1, p)
                    assert p['r'] and all(r in s['refs'] for r in p['r']), (n, v + 1, p)
                    assert p['src'] or p['ops'], (n, v + 1, p)
                    assert src(p['src']) and all(src(o['src']) and o['src'] for o in p['ops']), (n, v + 1, p)
                    marks += 1
        if 'tafsir' in s:
            for p in s['tafsir']:
                assert p['x'] and all(x['t'] and src([x['s']]) for x in p['x']), n
            for v in range(1, len(ay) + 1):
                assert any(p['a'] <= v <= p['b'] for p in s['tafsir']), f'بلا شرح {n}:{v}'
                explained += 1
        if 'sections' in s:
            assert s['theme'] and src(s['theme']['src']), n
            cov = [v for x in s['sections'] for u in x['subs'] for v in range(u['a'], u['b'] + 1)]
            assert cov == list(range(1, len(ay) + 1)), n
    assert same == len(verses)
    f = lambda k: sum(1 for i in index['surahs'] if i[k])
    return (f'النص: {same} آية مطابقة حرفيًا لملف Tanzil. الشرح: {explained} آية في {f("tafsir")} سورة. '
            f'الضمائر: {marks} في {f("pronouns")} سور. الخرائط: {f("sections")}.')


if __name__ == '__main__':
    load = lambda f: json.loads(f.read_text(encoding='utf8'))
    print(check(load(OUT / 'index.json'), [load(OUT / f'{n:03}.json') for n in range(1, 115)], TANZIL.read_bytes().decode('utf8')))
