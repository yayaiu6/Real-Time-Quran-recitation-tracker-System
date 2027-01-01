import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/app_state.dart';
import '../../core/pwa_install.dart';
import '../theme/tokens.dart';

const _site = 'https://quran-tarteel.pages.dev/';

String readerInstallLabel(InstallPlatform platform, bool arabic) =>
    platform == InstallPlatform.desktop
    ? (arabic ? 'إضافة التطبيق إلى جهازك' : 'Install Quran Tarteel')
    : (arabic ? 'إضافة التطبيق إلى الشاشة الرئيسية' : 'Add app to Home Screen');

Future<void> showReaderInstallDialog(
  BuildContext context, {
  required bool manual,
}) => showDialog<void>(
  context: context,
  barrierLabel: AppState.instance.isArabic ? 'إغلاق' : 'Close',
  builder: (_) => ReaderInstallDialog(
    platform: installPlatform,
    initiallyShowingGuide: manual && !canPromptInstall,
    canPrompt: () => canPromptInstall,
    prompt: promptNativeInstall,
    observeCapabilities: listenForInstallChanges,
    helpAvailable: () => installHelpAvailable,
    onNotNow: manual ? null : recordInstallDismissal,
  ),
);

class ReaderInstallDialog extends StatefulWidget {
  const ReaderInstallDialog({
    super.key,
    required this.platform,
    required this.initiallyShowingGuide,
    required this.canPrompt,
    required this.prompt,
    this.observeCapabilities,
    this.helpAvailable,
    this.onNotNow,
  });

  final InstallPlatform platform;
  final bool initiallyShowingGuide;
  final bool Function() canPrompt;
  final Future<String> Function() prompt;
  final VoidCallback Function(VoidCallback)? observeCapabilities;
  final bool Function()? helpAvailable;
  final VoidCallback? onNotNow;

  @override
  State<ReaderInstallDialog> createState() => _ReaderInstallDialogState();
}

class _ReaderInstallDialogState extends State<ReaderInstallDialog> {
  late bool _guide = widget.initiallyShowingGuide;
  bool _prompting = false;
  bool _copyFallback = false;
  bool _copied = false;
  VoidCallback? _stopObserving;
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _stopObserving = widget.observeCapabilities?.call(_onCapabilitiesChanged);
  }

  @override
  void dispose() {
    _stopObserving?.call();
    _scrollController.dispose();
    super.dispose();
  }

  void _onCapabilitiesChanged() {
    // The JS prompt consumes its event synchronously in the button handler.
    // Defer route changes until Flutter is outside any current frame or push.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      if (widget.helpAvailable?.call() == false) {
        Navigator.pop(context);
      } else {
        setState(() {});
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  String _label(String ar, String en) => AppState.instance.isArabic ? ar : en;

  Future<void> _add() async {
    if (!widget.canPrompt()) {
      if (_scrollController.hasClients) _scrollController.jumpTo(0);
      setState(() => _guide = true);
      return;
    }
    setState(() => _prompting = true);
    final result = await widget.prompt();
    if (!mounted) return;
    if (result == 'unavailable') {
      if (_scrollController.hasClients) _scrollController.jumpTo(0);
      setState(() {
        _prompting = false;
        _guide = true;
      });
    } else if (ModalRoute.of(context)?.isCurrent == true) {
      Navigator.pop(context);
    }
  }

  Future<void> _copy() async {
    try {
      await Clipboard.setData(const ClipboardData(text: _site));
      if (!mounted) return;
      setState(() => _copied = true);
    } catch (_) {
      if (mounted) setState(() => _copyFallback = true);
    }
  }

  Widget _row(IconData icon, String title, String description) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpace.sm),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(AppSpace.xs),
          decoration: BoxDecoration(
            color: AppBrand.selection,
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          child: Icon(icon, color: AppBrand.accent, size: 20),
        ),
        const SizedBox(width: AppSpace.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: AppType.subtitle.copyWith(color: AppBrand.ink),
              ),
              Text(
                description,
                style: AppType.body.copyWith(color: AppBrand.muted),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  List<Widget> _benefits() => [
    _row(
      Icons.home_outlined,
      _label('وصول سريع', 'Quick access'),
      widget.platform == InstallPlatform.desktop
          ? _label(
              'افتح التطبيق مباشرة من جهازك.',
              'Open the app directly from your device.',
            )
          : _label(
              'افتح التطبيق مباشرة من شاشتك الرئيسية.',
              'Open the app directly from your Home Screen.',
            ),
    ),
    _row(
      Icons.cloud_off_outlined,
      _label('استخدمه دون إنترنت', 'Use it offline'),
      _label(
        'اقرأ وتابع تلاوتك دون اتصال بعد التجهيز الأولي، باستخدام المحتوى المتاح على جهازك.',
        'Read and follow your recitation offline after setup, using content available on your device.',
      ),
    ),
    _row(
      Icons.graphic_eq,
      _label('التعرّف على التلاوة محليًا', 'On-device recitation recognition'),
      _label(
        'تتم معالجة صوت تلاوتك على جهازك.',
        'Your recitation audio is processed locally on your device.',
      ),
    ),
  ];

  List<Widget> _instructions() {
    final platform = widget.platform;
    final apple = platform.isApple;
    final offerLink =
        apple ||
        platform == InstallPlatform.embedded ||
        platform == InstallPlatform.unknown;
    return [
      if (platform == InstallPlatform.appleEmbedded)
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpace.sm),
          child: Text(
            _label(
              'إذا ظهرت «إضافة إلى الشاشة الرئيسية» في المتصفح الحالي، اتبع هذه الخطوات. وإلا فافتح الرابط في Safari أو انسخه أدناه.',
              'If this browser offers Add to Home Screen, follow these steps. Otherwise, open the link in Safari or copy it below.',
            ),
            style: AppType.body.copyWith(color: AppBrand.muted),
          ),
        ),
      if (apple) ...[
        _row(
          Icons.ios_share,
          _label('١. اضغط على مشاركة', '1. Tap Share'),
          switch (platform) {
            InstallPlatform.ipad => _label(
              'ابحث عن زر المشاركة في شريط أدوات Safari.',
              'Look for Share in the Safari toolbar.',
            ),
            InstallPlatform.appleBrowser => _label(
              'ابحث عن مشاركة بجوار شريط العنوان أو في قائمة المتصفح.',
              'Look beside the address bar or in your browser menu.',
            ),
            _ => _label(
              'إذا لم يظهر زر المشاركة، ابحث عنه في قائمة الصفحة.',
              'If Share is hidden, look in the browser’s Page Menu.',
            ),
          },
        ),
        _row(
          Icons.add_box_outlined,
          _label(
            '٢. اختر «إضافة إلى الشاشة الرئيسية»',
            '2. Choose Add to Home Screen',
          ),
          platform == InstallPlatform.appleBrowser
              ? _label(
                  'مرّر لأسفل للعثور على الخيار في قائمة المشاركة.',
                  'Scroll down through the Share actions.',
                )
              : _label(
                  'مرّر لأسفل، أو اضغط «عرض المزيد» أو «تعديل الإجراءات» عند الحاجة.',
                  'Scroll down, or use View More or Edit Actions if needed.',
                ),
        ),
        _row(
          Icons.check_circle_outline,
          _label('٣. اضغط «إضافة»', '3. Tap Add'),
          _label(
            'اترك «فتح كتطبيق ويب» مفعّلًا إذا ظهر.',
            'Keep Open as Web App on if shown.',
          ),
        ),
      ] else
        _row(
          Icons.install_desktop,
          _label(
            'ابحث عن خيار الإضافة في المتصفح',
            'Look for an install option in your browser',
          ),
          _label(
            'افتح قائمة المتصفح وابحث عن «تثبيت التطبيق» أو «إضافة إلى الشاشة الرئيسية» إذا كان الخيار متاحًا.',
            'In the browser menu or address bar, look for Install app or Add to Home Screen, if offered.',
          ),
        ),
      _row(
        Icons.home_outlined,
        apple
            ? _label('٤. افتح ترتيل القرآن', '4. Open Quran Tarteel')
            : _label('افتح التطبيق بعد إضافته', 'Open the app after adding it'),
        _label(
          'افتح الأيقونة الجديدة وأنت متصل بالإنترنت. أكمل التجهيز داخل التطبيق قبل استخدامه دون اتصال.',
          'Open the new icon while online. Complete setup in the app before using it offline.',
        ),
      ),
      if (offerLink) ...[
        Text(
          apple
              ? _label(
                  'لا يظهر خيار الإضافة؟ افتح الرابط في Safari من قائمة المتصفح أو انسخه وافتحه هناك.',
                  'No Add to Home Screen option? Use your browser’s Open in Safari action if available, or copy the link and open it in Safari.',
                )
              : _label(
                  'لا يظهر خيار التثبيت؟ افتح الرابط في متصفح آخر، أو انسخه وافتحه هناك.',
                  'No install option? Open this page in another browser, or copy the link and open it there.',
                ),
          style: AppType.body.copyWith(color: AppBrand.muted),
        ),
        TextButton.icon(
          onPressed: _copy,
          style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
          icon: const Icon(Icons.copy, size: 18),
          label: Text(_label('نسخ الرابط', 'Copy link')),
        ),
        if (_copied)
          Semantics(
            liveRegion: true,
            child: Text(_label('تم نسخ الرابط', 'Link copied')),
          ),
        if (_copyFallback)
          const Directionality(
            textDirection: TextDirection.ltr,
            child: SelectableText(_site),
          ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: AppState.instance.languageNotifier,
    builder: (context, language, _) {
      final arabic = language == AppLanguage.ar;
      final guideCanPrompt = _guide && widget.canPrompt();
      final closePrimary = _guide && !guideCanPrompt;
      final title = _guide
          ? readerInstallLabel(widget.platform, arabic)
          : _label(
              'أضف ترتيل القرآن إلى جهازك',
              'Add Quran Tarteel to your device',
            );
      return Directionality(
        textDirection: arabic ? TextDirection.rtl : TextDirection.ltr,
        child: Dialog(
          insetPadding: EdgeInsets.fromLTRB(
            AppSpace.md + installSafeInset('left'),
            AppSpace.md + installSafeInset('top'),
            AppSpace.md + installSafeInset('right'),
            AppSpace.md + installSafeInset('bottom'),
          ),
          backgroundColor: AppBrand.surface,
          constraints: const BoxConstraints(maxWidth: 440),
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Flexible(
                  child: SingleChildScrollView(
                    controller: _scrollController,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(AppRadius.lg),
                            child: Image.asset(
                              'assets/icon/app_icon.png',
                              width: 52,
                              height: 52,
                              excludeFromSemantics: true,
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpace.sm),
                        Semantics(
                          header: true,
                          namesRoute: true,
                          liveRegion: _guide,
                          child: Text(
                            title,
                            textAlign: TextAlign.center,
                            style: AppType.title,
                          ),
                        ),
                        if (!_guide)
                          Text(
                            _label(
                              'موصى به لتجربة أفضل',
                              'Recommended for a better experience',
                            ),
                            textAlign: TextAlign.center,
                            style: AppType.body.copyWith(color: AppBrand.muted),
                          ),
                        const SizedBox(height: AppSpace.md),
                        ...(_guide ? _instructions() : _benefits()),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpace.xxs),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppBrand.accent,
                    minimumSize: const Size(0, 48),
                    visualDensity: VisualDensity.standard,
                  ),
                  onPressed: _prompting
                      ? null
                      : closePrimary
                      ? () => Navigator.pop(context)
                      : _add,
                  child: Text(
                    closePrimary
                        ? _label('إغلاق', 'Close')
                        : widget.platform.isApple ||
                              widget.platform == InstallPlatform.embedded
                        ? _label('طريقة إضافة التطبيق', 'How to add the app')
                        : _label('إضافة التطبيق', 'Add app'),
                  ),
                ),
                if (!closePrimary)
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 48),
                      visualDensity: VisualDensity.standard,
                    ),
                    onPressed: _prompting
                        ? null
                        : () {
                            if (!_guide) widget.onNotNow?.call();
                            Navigator.pop(context);
                          },
                    child: Text(
                      _guide
                          ? _label('إغلاق', 'Close')
                          : _label('ليس الآن', 'Not now'),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
