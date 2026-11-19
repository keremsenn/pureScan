"""Vektör silme testleri için sahte bilgiler içeren deneme PDF'leri üretir.

Kullanım: python tool/make_redaction_fixtures.py <roboto-regular.ttf yolu>
Çıktı: test/fixtures/redaction/*.pdf ve sırların koordinatlarını içeren fixtures.json
"""
import json
import os
import sys

import pymupdf

OUT = os.path.join('test', 'fixtures', 'redaction')
os.makedirs(OUT, exist_ok=True)
font_path = sys.argv[1]


def red_image_png(w=120, h=80):
    pix = pymupdf.Pixmap(pymupdf.csRGB, pymupdf.IRect(0, 0, w, h), False)
    pix.set_rect(pix.irect, (200, 30, 30))
    pix.set_rect(pymupdf.IRect(0, 0, w // 2, h), (30, 30, 200))
    return pix.tobytes('png')


TR = str.maketrans('ışğüöçİŞĞÜÖÇ', 'isguocISGUOC')


def build(name, embedded):
    t = (lambda x: x) if embedded else (lambda x: x.translate(TR))
    doc = pymupdf.open()
    doc.set_metadata({'author': 'Gizli Yazar YAZAR-SIRRI-1199', 'title': 'Ekstre BASLIK-SIRRI-2288',
                      'subject': 'KONU-SIRRI-3377', 'keywords': 'ANAHTAR-SIRRI-4466'})
    kw = {'fontname': 'roboto', 'fontfile': font_path} if embedded else {'fontname': 'helv'}
    page = doc.new_page(width=595, height=842)
    page.insert_text((72, 100), t('Müşteri: Test Kişi'), fontsize=14, **kw)
    page.insert_text((72, 130), t('Hesap No: DENEME-GIZLI-8472 kalan'), fontsize=14, **kw)
    page.insert_text((72, 160), t('Bu satır tamamen kalacak.'), fontsize=14, **kw)
    page.insert_text((72, 190), t('IBAN TR00 0000 SIRRI-5566 0000'), fontsize=12, **kw)
    page.insert_text((72, 400), t('GORUNMEZ-OCR-SIRRI-6655'), fontsize=12, render_mode=3, **kw)
    page.draw_rect(pymupdf.Rect(60, 240, 540, 300), color=(0, 0, 0), width=1)
    page.draw_line((300, 240), (300, 300), color=(0, 0, 0), width=1)
    page.insert_text((72, 275), t('Tablo hücresi'), fontsize=11, **kw)
    page.insert_image(pymupdf.Rect(72, 450, 252, 570), stream=red_image_png())
    page.insert_image(pymupdf.Rect(320, 450, 500, 570), stream=red_image_png())
    page.insert_text((72, 620), t('Resmin altı: kalacak metin'), fontsize=12, **kw)

    p2 = doc.new_page(width=595, height=842)
    p2.insert_text((72, 100), t('İkinci sayfa: dokunulmayacak metin'), fontsize=14, **kw)
    p2.insert_text((72, 130), t('Tekrar eden sır: DENEME-GIZLI-8472'), fontsize=12, **kw)

    path = os.path.join(OUT, name)
    doc.save(path, garbage=4, deflate=True)
    doc.close()

    d = pymupdf.open(path)
    pg = d[0]
    W, H = pg.rect.width, pg.rect.height

    def norm(r):
        return [r.x0 / W, r.y0 / H, r.x1 / W, r.y1 / H]

    secret = pg.search_for('DENEME-GIZLI-8472')[0]
    iban = pg.search_for('SIRRI-5566')[0]
    hidden = pymupdf.Rect(70, 385, 260, 405)
    left_img_right_half = pymupdf.Rect(162, 450, 252, 570)
    return {
        'file': name,
        'pageCount': d.page_count,
        'redactions_page0': {
            'secret': norm(secret),
            'iban_partial': norm(iban),
            'hidden_text': norm(hidden),
            'image_right_half': norm(left_img_right_half),
        },
        'secrets_removed': ['DENEME-GIZLI-8472', 'SIRRI-5566', 'GORUNMEZ-OCR-SIRRI-6655'],
        'metadata_secrets': ['YAZAR-SIRRI-1199', 'BASLIK-SIRRI-2288', 'KONU-SIRRI-3377', 'ANAHTAR-SIRRI-4466'],
        'texts_kept_page0': [t(x) for x in ['Hesap No:', 'kalan', 'Bu satır tamamen kalacak.', 'IBAN TR00 0000', 'Tablo hücresi', 'Resmin altı: kalacak metin']],
        'texts_kept_page1': [t(x) for x in ['İkinci sayfa: dokunulmayacak metin', 'DENEME-GIZLI-8472']],
        'untouched_image_rect': norm(pymupdf.Rect(320, 450, 500, 570)),
    }


def build_two_subsets(name):
    from reportlab.pdfgen import canvas
    from reportlab.pdfbase import pdfmetrics
    from reportlab.pdfbase.ttfonts import TTFont
    pdfmetrics.registerFont(TTFont('RobA', font_path))
    pdfmetrics.registerFont(TTFont('RobB', font_path))
    path = os.path.join(OUT, name)
    c = canvas.Canvas(path, pagesize=(595, 842))
    c.setAuthor('Gizli Yazar YAZAR-SIRRI-1199')
    filler = (''.join(chr(x) for x in range(0x410, 0x450)) + ''.join(chr(x) for x in range(0x391, 0x3CA) if x != 0x3A2)
              + ''.join(chr(x) for x in range(0x100, 0x180)) + ''.join(chr(x) for x in range(0xC0, 0x100)))
    c.setFont('RobA', 4)
    for k in range(0, len(filler), 110):
        c.drawString(40, 800 - (k // 110) * 6, filler[k:k + 110])
    y = 742
    for i in range(14):
        c.setFont('RobB', 11)
        c.drawString(72, y, 'zyx wvu %02d' % i)
        c.setFont('RobA', 11)
        c.drawString(150, y, 'Satır %02d: düz metin' % i)
        c.setFont('RobB', 11)
        c.drawString(300, y, 'karışık SIRRI-%04d devam' % (7000 + i))
        y -= 22
    c.setFont('RobA', 12)
    c.drawString(72, y - 20, 'Hesap No: DENEME-GIZLI-8472 kalan')
    c.showPage()
    c.setFont('RobB', 12)
    c.drawString(72, 742, 'İkinci sayfa: dokunulmayacak metin')
    c.showPage()
    c.save()
    d = pymupdf.open(path)
    pg = d[0]
    W, H = pg.rect.width, pg.rect.height
    secret = pg.search_for('SIRRI-7003')[0]
    secret2 = pg.search_for('DENEME-GIZLI-8472')[0]
    norm = lambda r: [r.x0 / W, r.y0 / H, r.x1 / W, r.y1 / H]
    return {
        'file': name,
        'pageCount': d.page_count,
        'redactions_page0': {'mid_line': norm(secret), 'secret': norm(secret2)},
        'secrets_removed': ['SIRRI-7003', 'DENEME-GIZLI-8472'],
        'metadata_secrets': ['YAZAR-SIRRI-1199'],
        'texts_kept_page0': ['Satır 03: düz metin', 'karışık', 'devam', 'SIRRI-7002', 'SIRRI-7004', 'Hesap No:', 'kalan', 'zyx wvu 03'],
        'texts_kept_page1': ['İkinci sayfa: dokunulmayacak metin'],
    }


def build_images(name):
    import io
    from PIL import Image as PILImage, ImageDraw
    photo = PILImage.new('RGB', (200, 120), (240, 240, 240))
    dr = ImageDraw.Draw(photo)
    dr.rectangle([0, 0, 99, 119], fill=(30, 60, 200))
    dr.rectangle([100, 0, 199, 119], fill=(210, 40, 40))
    buf = io.BytesIO()
    photo.save(buf, 'JPEG', quality=95)
    logo = PILImage.new('RGBA', (100, 100), (0, 0, 0, 0))
    ld = ImageDraw.Draw(logo)
    ld.ellipse([5, 5, 95, 95], fill=(20, 160, 80, 255))
    ld.rectangle([55, 30, 90, 70], fill=(250, 200, 0, 255))
    lbuf = io.BytesIO()
    logo.save(lbuf, 'PNG')

    doc = pymupdf.open()
    doc.set_metadata({'author': 'Gizli Yazar YAZAR-SIRRI-1199'})
    kw = {'fontname': 'roboto', 'fontfile': font_path}
    p1 = doc.new_page(width=595, height=842)
    p1.insert_text((72, 100), 'Belge No: DENEME-GIZLI-8472 kalan', fontsize=12, **kw)
    p1.insert_image(pymupdf.Rect(72, 150, 272, 270), stream=buf.getvalue())
    p1.insert_text((72, 290), 'Fotoğraf altı yazısı kalacak', fontsize=11, **kw)
    logo_xref = p1.insert_image(pymupdf.Rect(400, 150, 500, 250), stream=lbuf.getvalue())
    p2 = doc.new_page(width=595, height=842)
    p2.insert_image(pymupdf.Rect(400, 150, 500, 250), xref=logo_xref)
    p2.insert_text((72, 100), 'İkinci sayfa: logo dokunulmadan kalmalı', fontsize=12, **kw)
    path = os.path.join(OUT, name)
    doc.save(path, garbage=4, deflate=True)
    doc.close()

    d = pymupdf.open(path)
    pg = d[0]
    W, H = pg.rect.width, pg.rect.height
    norm = lambda r: [r.x0 / W, r.y0 / H, r.x1 / W, r.y1 / H]
    return {
        'file': name,
        'pageCount': d.page_count,
        'redactions_page0': {
            'secret': norm(pg.search_for('DENEME-GIZLI-8472')[0]),
            'photo_right_half': norm(pymupdf.Rect(172, 150, 272, 270)),
            'logo_right_half': norm(pymupdf.Rect(450, 150, 500, 250)),
        },
        'secrets_removed': ['DENEME-GIZLI-8472'],
        'metadata_secrets': ['YAZAR-SIRRI-1199'],
        'texts_kept_page0': ['Belge No:', 'kalan', 'Fotoğraf altı yazısı kalacak'],
        'texts_kept_page1': ['İkinci sayfa: logo dokunulmadan kalmalı'],
    }


def build_forms(name):
    import io
    from PIL import Image as PILImage
    kw = {'fontname': 'roboto', 'fontfile': font_path}
    inner = pymupdf.open()
    ip = inner.new_page(width=300, height=30)
    ip.insert_text((5, 20), 'İç blok: IC-BLOK-SIRRI-3344 ve kalan', fontsize=10, **kw)

    header = pymupdf.open()
    hp = header.new_page(width=480, height=90)
    hp.insert_text((10, 20), 'Firma Adı A.Ş.  Vergi No: ANTET-SIRRI-9911', fontsize=11, **kw)
    logo = PILImage.new('RGB', (40, 40), (20, 120, 200))
    lb = io.BytesIO()
    logo.save(lb, 'PNG')
    hp.insert_image(pymupdf.Rect(430, 5, 470, 45), stream=lb.getvalue())
    hp.show_pdf_page(pymupdf.Rect(10, 45, 310, 75), inner, 0)

    doc = pymupdf.open()
    doc.set_metadata({'author': 'Gizli Yazar YAZAR-SIRRI-1199'})
    for i in range(2):
        pg = doc.new_page(width=595, height=842)
        pg.insert_text((72, 200), 'Sayfa %d gövde metni kalacak' % (i + 1), fontsize=12, **kw)
        pg.show_pdf_page(pymupdf.Rect(60, 40, 540, 130), header, 0)
    path = os.path.join(OUT, name)
    doc.save(path, garbage=4, deflate=True)
    doc.close()

    d = pymupdf.open(path)
    pg = d[0]
    W, H = pg.rect.width, pg.rect.height
    norm = lambda r: [r.x0 / W, r.y0 / H, r.x1 / W, r.y1 / H]
    return {
        'file': name,
        'pageCount': d.page_count,
        'redactions_page0': {
            'header_secret': norm(pg.search_for('ANTET-SIRRI-9911')[0]),
            'inner_secret': norm(pg.search_for('IC-BLOK-SIRRI-3344')[0]),
        },
        'secrets_removed': ['ANTET-SIRRI-9911', 'IC-BLOK-SIRRI-3344'],
        'metadata_secrets': ['YAZAR-SIRRI-1199'],
        'texts_kept_page0': ['Firma Adı A.Ş.', 'Vergi No:', 've kalan', 'Sayfa 1 gövde metni kalacak'],
        'texts_kept_page1': ['ANTET-SIRRI-9911', 'IC-BLOK-SIRRI-3344', 'Sayfa 2 gövde metni kalacak'],
    }


meta = [build('standart_font.pdf', embedded=False), build('gomulu_font.pdf', embedded=True),
        build_two_subsets('iki_altkume_font.pdf'), build_images('resim_logo.pdf'), build_forms('antet_blok.pdf')]
json.dump(meta, open(os.path.join(OUT, 'fixtures.json'), 'w', encoding='utf-8'), ensure_ascii=False, indent=2)
print('ok', [m['file'] for m in meta])
