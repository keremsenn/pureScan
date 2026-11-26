import 'package:flutter/material.dart';
import 'package:pure_scan/core/theme/app_theme.dart';

class GuideScreen extends StatelessWidget {
  const GuideScreen({super.key});

  static const _steps = [
    (
      Icons.add_to_photos_outlined,
      'Belgeyi ekleyin',
      'Ana sayfadan belgeyi tarayın, telefondaki bir PDF\'i açın ya da galeriden fotoğraf seçin. En fazla 50 sayfa eklenebilir.',
    ),
    (
      Icons.view_agenda_outlined,
      'Sayfaları düzenleyin',
      'Sıralamak için sayfayı basılı tutup sürükleyin. Döndürme, kırpma ve netleştirme sayfanın menüsünde. Yeni belgeye eklemek istemediğiniz sayfanın işaretini kaldırın.',
    ),
    (
      Icons.highlight_alt,
      'Silinecek yerleri işaretleyin',
      'Gizlemek istediğiniz yerin üzerine parmağınızla kutu çizin. Kutuya dokunup taşıyabilir veya köşelerinden boyutlandırabilirsiniz. Küçük yazılar için Yakınlaştır moduna geçin.',
    ),
    (
      Icons.fact_check_outlined,
      'Son kontrolü yapın',
      'Kaç alanın silineceğini görün, dosyaya kişisel bilgi içermeyen bir ad verin ve onaylayın.',
    ),
    (
      Icons.ios_share,
      'Kaydedin veya paylaşın',
      'Yeni dosya oluşturulduktan sonra otomatik kontrol edilir. Kontrolden geçmeyen dosya hiçbir şekilde paylaşılamaz.',
    ),
  ];

  static const _questions = [
    (
      'Siyah kutunun altındaki yazı gerçekten siliniyor mu?',
      'Evet. Yazılar, resimler ve kutunun tamamen içinde kalan çizimler yeni dosyanın içinden çıkarılır. Siyah kutu yalnızca görünen kısımdır; kopyalayarak veya arayarak silinen bilgiye ulaşılamaz.',
    ),
    (
      'Orijinal belgem değişir mi?',
      'Hayır. Uygulama her zaman yeni bir dosya oluşturur, orijinal belgeye dokunmaz.',
    ),
    (
      'Belgem internete gönderiliyor mu?',
      'Hayır. Tüm işlemler telefonunuzda yapılır. Çalışma kopyaları işiniz bitince silinir.',
    ),
    (
      'Yeni dosya neden bazen görüntüye dönüşüyor?',
      'Açtığınız PDF\'teki sayfalar genelde PDF olarak kalır ve yazılar seçilebilir olur. Sayfa döndürülür, kırpılır, netleştirilir veya belgeye fotoğraf eklenirse ya da bir sayfa güvenle düzenlenemezse o sayfa görüntü olarak oluşturulur.',
    ),
    (
      'Yeni dosyaya neler taşınmaz?',
      'Yorumlar, form alanları, ekler, gizli katmanlar ve yazar gibi belge bilgileri yeni dosyaya taşınmaz. Yeni kopya, orijinalin dijital imzasını taşımaz.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Rehber')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpace.md,
          AppSpace.xs,
          AppSpace.md,
          AppSpace.xl,
        ),
        children: [
          Text('Adım adım', style: text.titleLarge),
          const SizedBox(height: AppSpace.md),
          for (final (i, step) in _steps.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpace.sm),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpace.md),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: AppTheme.accentSoft,
                          borderRadius: BorderRadius.circular(AppRadius.card),
                        ),
                        child: Icon(step.$1, color: AppTheme.accent),
                      ),
                      const SizedBox(width: AppSpace.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${i + 1}. ${step.$2}',
                              style: text.titleMedium,
                            ),
                            const SizedBox(height: AppSpace.xxs),
                            Text(
                              step.$3,
                              style: text.bodySmall?.copyWith(
                                color: AppTheme.inkSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          const SizedBox(height: AppSpace.lg),
          Text('Sık sorulanlar', style: text.titleLarge),
          const SizedBox(height: AppSpace.xs),
          for (final q in _questions)
            Theme(
              data: Theme.of(
                context,
              ).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(bottom: AppSpace.md),
                iconColor: AppTheme.accent,
                collapsedIconColor: AppTheme.inkMuted,
                expandedAlignment: Alignment.centerLeft,
                title: Text(q.$1, style: text.titleSmall),
                children: [
                  Text(
                    q.$2,
                    style: text.bodyMedium?.copyWith(
                      color: AppTheme.inkSecondary,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
