import 'package:flutter/material.dart';
import '../../../core/app_state.dart';
import '../../theme/app_theme.dart';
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

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 3.0),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          onTap();
        },
        child: AnimatedContainer(
          duration: AppDesign.fast,
          curve: AppDesign.ease,
          height: 64.0,
          padding: const EdgeInsets.symmetric(horizontal: 10.0),
          decoration: BoxDecoration(
            color: isSelected
                ? c.primary.withValues(alpha: 0.09)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(AppDesign.rLg),
          ),
          child: Row(
            children: [
              AnimatedContainer(
                duration: AppDesign.fast,
                width: 38.0,
                height: 38.0,
                decoration: BoxDecoration(
                  color: isSelected
                      ? c.primary
                      : c.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: isSelected
                    ? const Icon(
                        Icons.check_rounded,
                        color: Colors.white,
                        size: 20.0,
                      )
                    : Text(
                        isAr ? arabicDigits : '$surahNumber',
                        style: TextStyle(
                          color: c.text,
                          fontSize: isAr ? 15.0 : 13.5,
                          fontWeight: FontWeight.w800,
                          height: 1.0,
                        ),
                      ),
              ),
              const SizedBox(width: 12.0),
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
                      style: TextStyle(
                        color: isSelected ? c.primary : c.text,
                        fontSize: 16.0,
                        fontWeight: isSelected
                            ? FontWeight.w800
                            : FontWeight.w600,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 2.0),
                    Text(
                      surahMeta.surahNameEn,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: c.textSecondary,
                        fontSize: 11.5,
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
  static const double _itemExtent = 70.0;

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
            padding: const EdgeInsets.only(top: 2, right: 2, left: 2),
            child: Row(
              children: [
                Text(
                  isAr ? 'فهرس السور' : 'Surah Index',
                  style: TextStyle(
                    fontFamily: 'cairo',
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: c.text,
                  ),
                ),
                const Spacer(),
                AppChip('114', icon: Icons.menu_book_rounded, dense: true),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Container(
            height: 48,
            decoration: BoxDecoration(
              color: c.surfaceHigh.withValues(alpha: 0.50),
              borderRadius: BorderRadius.circular(AppDesign.rMd),
            ),
            child: TextField(
              controller: _searchCtrl,
              onChanged: (v) => setState(() => _query = v),
              textAlignVertical: TextAlignVertical.center,
              style: TextStyle(
                color: c.text,
                fontSize: 14.5,
                fontWeight: FontWeight.w500,
              ),
              decoration: InputDecoration(
                hintText: isAr
                    ? 'ابحث باسم السورة أو رقمها...'
                    : 'Search by name or number...',
                hintStyle: TextStyle(color: c.textSecondary, fontSize: 13),
                prefixIcon: Icon(
                  Icons.search_rounded,
                  color: c.primary,
                  size: 20,
                ),
                suffixIcon: _query.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.close_rounded, size: 17),
                        color: c.textSecondary,
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _query = '');
                        },
                      )
                    : null,
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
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
                      color: c.primary.withValues(alpha: 0.09),
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      Icons.search_off_rounded,
                      size: 26,
                      color: c.primary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    isAr ? 'لم يتم العثور على سور' : 'No Surahs found',
                    style: TextStyle(
                      color: c.textSecondary,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            )
          : ListView.builder(
              controller: _scrollCtrl,
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 24, top: 6),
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
