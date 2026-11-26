# PureScan tasarım kararları

## Özet

| | |
|---|---|
| **Ürün** | Paylaşmadan önce belgedeki kişisel bilgiyi telefonda kalıcı olarak silen araç |
| **Kullanıcı** | Kira sözleşmesi, resmî evrak veya fatura gibi bir belgeyi birine göndermek üzere olan kişi |
| **Ana iş** | Belgeyi aç, silinecek yerleri işaretle, kontrol edilmiş temiz dosyayı paylaş |
| **Karakter** | Titiz, sakin, güven veren |
| **Palet** | Lacivert: gece mavisi zemin, kehribar vurgu |
| **İmza detayı** | Siyah karartma çubuğu (`RedactionMark`, `RedactedSheet`) |

İmza detayı uygulama başlığındaki logoda, ana ekrandaki "Belge tara" kartında ve boş sayfa ekranında kullanılır. İşaretlenen alanlar da tuvalde aynı siyahla gösterilir.

## Renk

Koyu tema. Zemin ve kartlar nötr lacivert tonlarındadır; kehribar yalnızca ana eylemi ve seçimi gösterir.

| Ad | Değer | Görevi |
|---|---|---|
| `paper` | `#0B1220` | Ekran zemini |
| `surface` | `#131C2E` | Kartlar, alt çubuklar |
| `sunken` | `#080D18` | Sayfa önizlemesinin arkası |
| `line` | `#24304A` | İnce çizgiler |
| `ink` | `#EEF2F8` | Ana yazı |
| `inkSecondary` | `#B4BDCC` | İkincil yazı |
| `inkMuted` | `#8A95A8` | Açıklama, sayaç |
| `accent` | `#FFB020` | Kehribar; ana buton, seçim |
| `onAccent` | `#1A1200` | Kehribar üzerindeki yazı |
| `success` | `#3DD68C` | Yalnızca "kontrol geçti" |
| `warning` | `#F7C948` | Kalite uyarısı, görüntü modu |
| `danger` | `#FF7B7B` | Geri alınamaz işlem, hata |
| `redaction` | `#121212` | Karartma çubuğu |

Kontrast testi (`test/ui/contrast_test.dart`) tüm metin ve kontrol renklerinin WCAG AA seviyesini geçtiğini doğrular.

## Yazı

- **IBM Plex Sans** (uygulamaya gömülü, OFL lisanslı), teknik bilgiler için **IBM Plex Mono**.
- Ağırlıklar: 400 ve 500. Hiyerarşi kalınlıkla değil, boyut ve renkle kurulur.
- Boyutlar: 32 / 24 / 20 / 16 / 14 / 12.
- Başlıklar cümle düzeninde yazılır; büyük harfli etiket, ünlem ve emoji kullanılmaz.

## Ölçüler

- Boşluklar 4'lük ızgarada: `AppSpace` (4, 8, 12, 16, 24, 32, 48).
- Köşe yuvarlaklığı: kontrol 8, kart 12, büyük kart ve pencere 16 (`AppRadius`).
- Dokunma alanları en az 48 px.

## Bilinçli istisnalar

- **Kırpma ve kamera ekranları** zeminden daha koyu bir düzenleme yüzeyi kullanır; fotoğrafın kenarları daha net görünür.
- **Açık tema yok.** Uygulama tek temalı tasarlandı. Eklenirse renk tablosu bu dosyaya yazılmalı.

## Doğrulama

Ekranlar `test/ui/` altındaki düzenekle iki telefon boyutunda ve üç yazı büyüklüğünde çizilir:

```bash
flutter test test/ui/layout_smoke_test.dart test/ui/contrast_test.dart
flutter test test/ui/visual_test.dart --update-goldens --dart-define=VISUAL=true
```

İkinci komut ekran görüntülerini `test/ui/screenshots/` klasörüne yazar; bu klasör Git'e girmez.
