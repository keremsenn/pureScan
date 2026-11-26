import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pure_scan/core/theme/app_theme.dart';
import 'package:pure_scan/shared/providers/settings_provider.dart';
import 'package:pure_scan/shared/widgets/redaction_mark.dart';

class _IntroPage {
  final IconData icon;
  final String title;
  final String body;
  final bool showSheet;

  const _IntroPage({
    required this.icon,
    required this.title,
    required this.body,
    this.showSheet = false,
  });
}

class WelcomeScreen extends ConsumerStatefulWidget {
  const WelcomeScreen({super.key});

  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends ConsumerState<WelcomeScreen> {
  final _controller = PageController();
  int _index = 0;

  static const _pages = [
    _IntroPage(
      icon: Icons.document_scanner_outlined,
      title: 'Belgeyi ekleyin',
      body:
          'Kağıdı tarayın, telefondaki bir PDF\'i açın ya da galeriden fotoğraf seçin. Tarama sırasında kenarlar otomatik bulunur.',
    ),
    _IntroPage(
      icon: Icons.highlight_alt,
      title: 'Gizli yerleri işaretleyin',
      body:
          'Kimlik numarası, adres veya imza gibi paylaşmak istemediğiniz yerlerin üzerine parmağınızla kutu çizin.',
      showSheet: true,
    ),
    _IntroPage(
      icon: Icons.verified_user_outlined,
      title: 'Kontrol edilmiş dosyayı paylaşın',
      body:
          'İşaretlediğiniz bilgiler yeni dosyanın içinden tamamen çıkarılır ve dosya otomatik kontrol edilir. Belgeniz telefonunuzdan hiç çıkmaz.',
    ),
  ];

  bool get _isLast => _index == _pages.length - 1;

  Future<void> _finish() async {
    await ref.read(settingsProvider.notifier).setOnboardingSeen(true);
    if (mounted) context.go('/');
  }

  void _next() {
    if (_isLast) {
      _finish();
      return;
    }
    _controller.nextPage(
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.all(AppSpace.xs),
                child: TextButton(
                  onPressed: _isLast ? null : _finish,
                  child: Text(_isLast ? '' : 'Atla'),
                ),
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: _pages.length,
                onPageChanged: (i) => setState(() => _index = i),
                itemBuilder: (context, i) {
                  final page = _pages[i];
                  return SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpace.lg,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: AppSpace.lg),
                        Center(
                          child: page.showSheet
                              ? const RedactedSheet(width: 150)
                              : Container(
                                  width: 120,
                                  height: 120,
                                  decoration: BoxDecoration(
                                    color: AppTheme.accentSoft,
                                    borderRadius: BorderRadius.circular(32),
                                  ),
                                  child: Icon(
                                    page.icon,
                                    size: 56,
                                    color: AppTheme.accent,
                                  ),
                                ),
                        ),
                        const SizedBox(height: AppSpace.xxl),
                        Text(
                          '${i + 1} / ${_pages.length}',
                          style: AppTheme.mono.copyWith(color: AppTheme.accent),
                        ),
                        const SizedBox(height: AppSpace.xs),
                        Text(page.title, style: text.displaySmall),
                        const SizedBox(height: AppSpace.md),
                        Text(
                          page.body,
                          style: text.bodyLarge?.copyWith(
                            color: AppTheme.inkSecondary,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(AppSpace.lg),
              child: Row(
                children: [
                  for (int i = 0; i < _pages.length; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.only(right: AppSpace.xs),
                      width: i == _index ? 24 : 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: i == _index ? AppTheme.accent : AppTheme.line,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  const Spacer(),
                  FilledButton(
                    onPressed: _next,
                    child: Text(_isLast ? 'Başla' : 'İleri'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
