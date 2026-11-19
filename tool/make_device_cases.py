"""Telefonda çalışan PDFBox testi için deneme belgelerini Dart dosyasına gömer.

Kullanım: python tool/make_device_cases.py [ek_belge.pdf sayfa kelime ...]
Çıktı: integration_test/proof_cases.g.dart (Git'e girmez)
"""
import base64
import json
import os
import sys

FIX = os.path.join('test', 'fixtures', 'redaction')
fixtures = {f['file']: f for f in json.load(open(os.path.join(FIX, 'fixtures.json'), encoding='utf-8'))}

cases = []
files = {}
for name in ['iki_altkume_font.pdf', 'gomulu_font.pdf', 'standart_font.pdf', 'resim_logo.pdf', 'antet_blok.pdf']:
    f = fixtures[name]
    rects = list(f['redactions_page0'].values())
    cases.append({'file': name, 'order': [0, 1], 'rects': {'0': rects}, 'secrets': {'0': f['secrets_removed']}})
    files[name] = open(os.path.join(FIX, name), 'rb').read()

extra = sys.argv[1:]
if extra:
    import pymupdf
    path, page_no, word = extra[0], int(extra[1]), extra[2]
    doc = pymupdf.open(path)
    page = doc[page_no]
    w, h = page.rect.width, page.rect.height
    r = page.search_for(word)[0]
    name = 'ek_' + os.path.basename(path)
    cases.append({
        'file': name,
        'order': list(range(doc.page_count)),
        'rects': {str(page_no): [[r.x0 / w, r.y0 / h, r.x1 / w, r.y1 / h]]},
        'secrets': {str(page_no): [word]},
    })
    files[name] = open(path, 'rb').read()

lines = ['const Map<String, String> caseFiles = {']
for name, data in files.items():
    lines.append(f"  '{name}': '{base64.b64encode(data).decode()}',")
lines.append('};')
lines.append("const String casesJson = r'''" + json.dumps(cases, ensure_ascii=False) + "''';")
out = os.path.join('integration_test', 'proof_cases.g.dart')
open(out, 'w', encoding='utf-8', newline='\n').write('\n'.join(lines) + '\n')
print('ok', out, len(cases), 'vaka')
