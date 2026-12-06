import 'package:flutter/material.dart';
import '../../../core/app_state.dart';
import '../../../core/platform_utils.dart';
import '../../theme/app_theme.dart';
import '../common/app_controls.dart' show AppHaptics;
import 'dialog_base.dart';

// ══════════════════════════════════════════════════════════════════════════════
// 1. SURAH LIST TILE (120 FPS Zero-Allocation Item)
// ══════════════════════════════════════════════════════════════════════════════

/// Metadata for displaying a Surah row in UI pickers.
class SurahUiEntry {
  final int number;
  final String surahName;
  final String surahNameEn;

  const SurahUiEntry({
    required this.number,
    required this.surahName,
    required this.surahNameEn,
  });
}

/// Ultra-lightweight, 120 FPS single interactive row tile for a Surah.
class SurahListTile extends StatelessWidget {
  final int surahNumber;
  final SurahUiEntry surahMeta;
  final bool isSelected;
  final VoidCallback onTap;
  final bool isArabic;
  final ThemeColors colors;
  final String arabicDigits;

  const SurahListTile({
    super.key,
    required this.surahNumber,
    required this.surahMeta,
    required this.isSelected,
    required this.onTap,
    required this.isArabic,
    required this.colors,
    required this.arabicDigits,
  });

  @override
  Widget build(BuildContext context) {
    final c = colors;
    final isAr = isArabic;
    final Duration morph = AppMotion.resolve(context, AppMotion.fast);

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.sm,
        vertical: AppSpace.xxs,
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppDesign.rLg),
        onTap: () {
          AppHaptics.select();
          onTap();
        },
        child: AnimatedContainer(
          duration: morph,
          curve: AppDesign.ease,
          height: 64.0,
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
          decoration: BoxDecoration(
            color: isSelected
                ? c.primary.withValues(alpha: AppStateLayer.selected)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(AppDesign.rLg),
          ),
          child: Row(
            children: [
              AnimatedContainer(
                duration: morph,
                width: 38.0,
                height: 38.0,
                decoration: BoxDecoration(
                  color: isSelected
                      ? c.primary
                      : c.primary.withValues(alpha: AppStateLayer.container),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                alignment: Alignment.center,
                child: AnimatedSwitcher(
                  duration: morph,
                  switchInCurve: AppMotion.emphasized,
                  switchOutCurve: AppMotion.exit,
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: ScaleTransition(
                      scale: Tween<double>(begin: 0.8, end: 1.0).animate(
                        CurvedAnimation(
                          parent: animation,
                          curve: AppMotion.spring,
                        ),
                      ),
                      child: child,
                    ),
                  ),
                  child: isSelected
                      ? const Icon(
                          Icons.check_rounded,
                          key: ValueKey('surah_selected'),
                          color: Colors.white,
                          size: AppSize.icon,
                        )
                      : Text(
                          isAr ? arabicDigits : '$surahNumber',
                          key: const ValueKey('surah_number'),
                          style: (isAr ? AppType.button : AppType.dockTitle)
                              .copyWith(
                                color: c.text,
                                fontWeight: FontWeight.w800,
                                height: 1.0,
                              ),
                        ),
                ),
              ),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      surahMeta.surahName,
                      textDirection: TextDirection.rtl,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.subtitle.copyWith(
                        color: isSelected ? c.primary : c.text,
                        fontWeight: isSelected
                            ? FontWeight.w800
                            : FontWeight.w600,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: AppSpace.xxs),
                    Text(
                      surahMeta.surahNameEn,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.micro.copyWith(
                        color: c.textSecondary,
                        fontWeight: FontWeight.w500,
                        height: 1.15,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════════
// 2. SURAH PICKER MODAL BOTTOM SHEET
// ══════════════════════════════════════════════════════════════════════════════

/// Ultra-responsive Surah Navigator Sheet with instant search and voice trigger.
class SurahPickerSheet extends StatefulWidget {
  final int current;
  final void Function(int surah, {int? ayah}) onPick;
  final bool isRecording;
  final VoidCallback onToggleRecord;

  const SurahPickerSheet({
    super.key,
    required this.current,
    required this.onPick,
    required this.isRecording,
    required this.onToggleRecord,
  });

  @override
  State<SurahPickerSheet> createState() => _SurahPickerSheetState();
}

class _SurahPickerSheetState extends State<SurahPickerSheet> {
  /// Row height (64) + 2 × [AppSpace.xxs]. Must stay in sync with
  /// [SurahListTile], or rows land off-centre.
  static const double _itemExtent = 72.0;

  static final List<SurahUiEntry> _allSurahs = List.generate(
    114,
    (i) => SurahUiEntry(
      number: i + 1,
      surahName: QuranMetadata.getSurahNameArabic(i + 1),
      surahNameEn: QuranMetadata.getSurahNameEnglish(i + 1),
    ),
    growable: false,
  );

  static final List<int> _allIndices = List<int>.generate(
    114,
    (i) => i,
    growable: false,
  );

  static final List<String> _arabicDigits = List<String>.generate(
    114,
    (i) => QuranTypography.toArabicDigits(i + 1),
    growable: false,
  );

  static List<String>? _cachedNormalizedAr;
  static List<String>? _cachedLowerEn;

  String _query = '';
  final TextEditingController _searchCtrl = TextEditingController();
  late final ScrollController _scrollCtrl;
  late final List<SurahUiEntry> _surahs;

  @override
  void initState() {
    super.initState();
    _surahs = _allSurahs;
    final int targetIdx = (widget.current - 1).clamp(0, 113);
    final double initialOffset = (targetIdx > 0
        ? (targetIdx - 1) * _itemExtent
        : 0.0);
    _scrollCtrl = ScrollController(initialScrollOffset: initialOffset);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _ensureSearchCache() {
    if (_cachedNormalizedAr == null ||
        _cachedNormalizedAr!.length != _surahs.length) {
      final norm = List<String>.filled(_surahs.length, '');
      final lower = List<String>.filled(_surahs.length, '');
      for (int i = 0; i < _surahs.length; i++) {
        norm[i] = _normalizeArabicFast(_surahs[i].surahName);
        lower[i] = _surahs[i].surahNameEn.toLowerCase();
      }
      _cachedNormalizedAr = norm;
      _cachedLowerEn = lower;
    }
  }

  static String _normalizeArabicFast(String text) {
    final sb = StringBuffer();
    for (int i = 0; i < text.length; i++) {
      final code = text.codeUnitAt(i);
      if ((code >= 0x064B && code <= 0x065F) || code == 0x0670) {
        continue;
      }
      switch (code) {
        case 0x0622:
        case 0x0623:
        case 0x0625:
        case 0x0671:
          sb.write('ا');
          break;
        case 0x0629:
          sb.write('ه');
          break;
        case 0x0649:
          sb.write('ي');
          break;
        default:
          sb.writeCharCode(code);
      }
    }
    return sb.toString();
  }

  @override
  Widget build(BuildContext context) {
    final trimmedQuery = _query.trim();
    final List<int> items;
    if (trimmedQuery.isEmpty) {
      items = _allIndices;
    } else {
      _ensureSearchCache();
      final normQuery = _normalizeArabicFast(trimmedQuery);
      final lowerQuery = trimmedQuery.toLowerCase();
      final filtered = <int>[];
      for (int i = 0; i < _surahs.length; i++) {
        final sNum = i + 1;
        if (_cachedNormalizedAr![i].contains(normQuery) ||
            _cachedLowerEn![i].contains(lowerQuery) ||
            '$sNum'.contains(trimmedQuery) ||
            _arabicDigits[i].contains(trimmedQuery)) {
          filtered.add(i);
        }
      }
      items = filtered;
    }

    return AppFloatingModal(
      maxHeightFactor: 0.78,
      isFixed: true,
      headerBuilder: (context, c, isAr) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(
              top: AppSpace.xxs,
              right: AppSpace.xxs,
              left: AppSpace.xxs,
            ),
            child: Row(
              children: [
                Text(
                  isAr ? 'فهرس السور' : 'Surah Index',
                  style: AppType.titleSmall.copyWith(color: c.text),
                ),
                const Spacer(),
                AppChip('114', icon: Icons.menu_book_rounded, dense: true),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.sm),
          Container(
            height: 48,
            decoration: BoxDecoration(
              color: c.surfaceHigh.withValues(alpha: 0.50),
              borderRadius: BorderRadius.circular(AppDesign.rMd),
            ),
            child: TextField(
              controller: _searchCtrl,
              // Desktop and web users expect to type immediately after opening
              // an index; phones get the field focused without forcing a
              // keyboard over the list.
              autofocus:
                  PlatformCapabilities.isDesktop || PlatformCapabilities.isWeb,
              onChanged: (v) => setState(() => _query = v),
              textAlignVertical: TextAlignVertical.center,
              style: AppType.body.copyWith(color: c.text),
              decoration: InputDecoration(
                hintText: isAr
                    ? 'Ø§Ø¨Ø­Ø« Ø¨Ø§Ø³Ù Ø§ÙØ³ÙØ±Ø© Ø£Ù Ø±ÙÙÙØ§…'
                    : 'Search by name or number…',
                hintStyle: AppType.bodySmall.copyWith(color: c.textSecondary),
                prefixIcon: Icon(
                  Icons.search_rounded,
                  color: c.primary,
                  size: AppSize.icon,
                ),
                suffixIcon: _query.isNotEmpty
                    ? IconButton(
                        icon: const Icon(
                          Icons.close_rounded,
                          size: AppSize.iconRow,
                        ),
                        color: c.textSecondary,
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _query = '');
                        },
                      )
                    : null,
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.md,
                  vertical: 12,
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpace.xs),
        ],
      ),
      builder: (context, c, isAr) => items.isEmpty
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 62,
                    height: 62,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: c.primary.withValues(
                        alpha: AppStateLayer.container,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      Icons.search_off_rounded,
                      size: AppSize.iconLg,
                      color: c.primary,
                    ),
                  ),
                  const SizedBox(height: AppSpace.sm),
                  Text(
                    isAr ? 'لم يتم العثور على سور' : 'No Surahs found',
                    style: AppType.dockTitle.copyWith(
                      color: c.textSecondary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            )
          : ListView.builder(
              controller: _scrollCtrl,
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.only(
                bottom: AppSpace.xl,
                top: AppSpace.xxs,
              ),
              itemCount: items.length,
              itemExtent: _itemExtent,
              addRepaintBoundaries: true,
              itemBuilder: (context, i) {
                final int idx = items[i];
                final int sNum = idx + 1;
                final bool isSel = widget.current == sNum;
                final SurahUiEntry surahMeta = _surahs[idx];

                return SurahListTile(
                  surahNumber: sNum,
                  surahMeta: surahMeta,
                  isSelected: isSel,
                  isArabic: isAr,
                  colors: c,
                  arabicDigits: _arabicDigits[idx],
                  onTap: () => widget.onPick(sNum),
                );
              },
            ),
    );
  }
}
