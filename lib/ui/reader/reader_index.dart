import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qvp_flutter/qvp_flutter.dart';

import '../../core/app_state.dart' show QuranMetadata, QuranTypography;
import '../theme/tokens.dart';
import 'reader_shell.dart';

enum _IndexTab { surahs, parts, bookmarks }

/// Retains the selected tab and sort order when the reader reopens the index.
class ReaderIndexSelection {
  _IndexTab _tab = _IndexTab.surahs;
  bool _descending = false;
}

typedef ReaderIndexTarget = ({int page, (int, int)? ayah});

Future<ReaderIndexTarget?> showReaderIndex(
  BuildContext context, {
  required bool isArabic,
  required QvpAtlas? atlas,
  required int currentPage,
  required int currentSurah,
  required Set<int> bookmarks,
  required ReaderIndexSelection selection,
  Future<String> Function(QvpAtlasRubuAlHizb)? loadPreview,
  Future<QvpAtlas?> Function()? loadAtlas,
}) {
  final reduceMotion = MediaQuery.disableAnimationsOf(context);
  var pendingAtlas = atlas == null ? loadAtlas?.call() : null;
  return showGeneralDialog<ReaderIndexTarget>(
    context: context,
    barrierDismissible: true,
    barrierLabel: isArabic ? 'إغلاق الفهرس' : 'Dismiss index',
    barrierColor: const Color(0x59020817),
    transitionDuration: reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 220),
    transitionBuilder: (context, animation, _, child) => AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        final progress = Curves.easeOut.transform(animation.value);
        return Opacity(
          opacity: progress,
          child: Transform.translate(
            offset: Offset(0, 40 * (1 - progress)),
            child: child,
          ),
        );
      },
    ),
    pageBuilder: (context, _, _) => LayoutBuilder(
      builder: (context, viewport) => SafeArea(
        bottom: false,
        child: Align(
          alignment: Alignment.bottomCenter,
          child: SizedBox(
            width: ReaderShell.readerWidth(
              viewport.maxWidth,
              viewport.maxHeight,
            ),
            height: math.min(780, viewport.maxHeight * .88),
            child: CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.escape): () =>
                    Navigator.pop(context),
              },
              child: StatefulBuilder(
                builder: (context, setState) => FutureBuilder<QvpAtlas?>(
                  future: pendingAtlas,
                  builder: (context, snapshot) => _ReaderIndex(
                    key: ValueKey(snapshot.data),
                    isArabic: isArabic,
                    atlas: atlas ?? snapshot.data,
                    loadingAtlas:
                        snapshot.connectionState == ConnectionState.waiting,
                    retryAtlas: loadAtlas == null
                        ? null
                        : () => setState(() => pendingAtlas = loadAtlas()),
                    currentPage: currentPage,
                    currentSurah:
                        snapshot.data?.pageRange(currentPage)?.first.$1 ??
                        currentSurah,
                    bookmarks: bookmarks,
                    selection: selection,
                    loadPreview: loadPreview,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

const _surface = Color(0xfffbfbfb);
const _ink = AppBrand.ink;
const _muted = AppBrand.muted;
const _accent = AppBrand.accent;
const _mint = AppBrand.selection;
const _control = AppBrand.control;

class _ReaderIndex extends StatefulWidget {
  const _ReaderIndex({
    super.key,
    required this.isArabic,
    required this.atlas,
    required this.loadingAtlas,
    required this.retryAtlas,
    required this.currentPage,
    required this.currentSurah,
    required this.bookmarks,
    required this.selection,
    required this.loadPreview,
  });

  final bool isArabic;
  final QvpAtlas? atlas;
  final bool loadingAtlas;
  final VoidCallback? retryAtlas;
  final int currentPage;
  final int currentSurah;
  final Set<int> bookmarks;
  final ReaderIndexSelection selection;
  final Future<String> Function(QvpAtlasRubuAlHizb)? loadPreview;

  @override
  State<_ReaderIndex> createState() => _ReaderIndexState();
}

class _ReaderIndexState extends State<_ReaderIndex> {
  final _scroll = ScrollController(keepScrollOffset: false);
  final _tabFocus = List.generate(_IndexTab.values.length, (_) => FocusNode());
  final _expanded = <int>{};
  final _previews = <int, Future<String>>{};
  late final _atlas = widget.atlas;
  late final _place = _atlas?.pageRange(widget.currentPage)?.first;
  late final _currentPart = _place == null
      ? null
      : _atlas?.juzOf(_place.$1, _place.$2);
  late final _surahs = (_atlas?.surahs() ?? const <QvpAtlasSurah>[]).toList()
    ..sort((a, b) => a.number.compareTo(b.number));
  late final _parts = {
    for (var part = 1; part <= 30; part++)
      if (_atlas?.juz(part) case final start?) part: start,
  };
  late final _bookmarks = widget.bookmarks.toList()..sort();
  double _drag = 0;

  _IndexTab get _tab => widget.selection._tab;
  bool get _descending => widget.selection._descending;
  Duration get _feedbackDuration => MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : const Duration(milliseconds: 150);

  String _label(String arabic, String english) =>
      widget.isArabic ? arabic : english;
  String _number(int n) =>
      widget.isArabic ? QuranTypography.toArabicDigits(n) : '$n';
  String _page(int page) => '${_label('صفحة', 'Page')} ${_number(page)}';
  String _name(int surah) {
    final metadata = _atlas?.surah(surah);
    return widget.isArabic
        ? metadata?.arabic ?? QuranMetadata.getSurahNameArabic(surah)
        : QuranMetadata.getSurahNameEnglish(surah);
  }

  List<T> _ordered<T>(List<T> rows) =>
      _descending ? rows.reversed.toList(growable: false) : rows;

  @override
  void initState() {
    super.initState();
    if (_currentPart case final part?) _expanded.add(part);
    WidgetsBinding.instance.addPostFrameCallback((_) => _revealCurrent());
  }

  @override
  void dispose() {
    _scroll.dispose();
    for (final node in _tabFocus) {
      node.dispose();
    }
    super.dispose();
  }

  double get _textExtra =>
      math.max(0, MediaQuery.textScalerOf(context).scale(40) - 40);
  double get _rowHeight => 72 + _textExtra;
  double get _quarterHeight => 64 + _textExtra;

  void _revealCurrent() {
    if (!mounted || !_scroll.hasClients) return;
    final index = switch (_tab) {
      _IndexTab.surahs => _ordered(
        _surahs,
      ).indexWhere((surah) => surah.number == widget.currentSurah),
      _IndexTab.parts => _ordered(
        _parts.keys.toList(),
      ).indexOf(_currentPart ?? 0),
      _IndexTab.bookmarks => _ordered(_bookmarks).indexOf(widget.currentPage),
    };
    final position = _scroll.position;
    final offset = index < 0
        ? 0.0
        : index * _rowHeight - (position.viewportDimension - _rowHeight) / 2;
    _scroll.jumpTo(offset.clamp(0.0, position.maxScrollExtent));
  }

  void _selectTab(_IndexTab tab) {
    if (_tab == tab) return;
    setState(() => widget.selection._tab = tab);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  KeyEventResult _tabKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final forward = widget.isArabic ? -1 : 1;
    final next = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowRight => (_tab.index + forward) % 3,
      LogicalKeyboardKey.arrowLeft => (_tab.index - forward) % 3,
      LogicalKeyboardKey.home => 0,
      LogicalKeyboardKey.end => 2,
      _ => null,
    };
    if (next == null) return KeyEventResult.ignored;
    _selectTab(_IndexTab.values[next]);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _tab.index == next) _tabFocus[next].requestFocus();
    });
    return KeyEventResult.handled;
  }

  void _open(int page, [(int, int)? ayah]) =>
      Navigator.pop(context, (page: page, ayah: ayah));

  Icon _arrow(Color color) => Icon(
    Icons.chevron_right,
    textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
    size: 16,
    color: color,
  );

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
    child: Material(
      color: _surface,
      elevation: 24,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      clipBehavior: Clip.antiAlias,
      child: DefaultTextStyle.merge(
        style: const TextStyle(color: _ink),
        child: LayoutBuilder(
          builder: (context, bounds) => Padding(
            padding: EdgeInsets.fromLTRB(
              bounds.maxWidth < 380 ? 12 : 16,
              0,
              bounds.maxWidth < 380 ? 12 : 16,
              math.max(12, MediaQuery.viewPaddingOf(context).bottom),
            ),
            child: Column(
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: bounds.maxHeight * .76,
                  ),
                  child: SingleChildScrollView(
                    primary: false,
                    physics: const ClampingScrollPhysics(),
                    child: _controls(),
                  ),
                ),
                Expanded(child: _list()),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _controls() => Column(
    children: [
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragStart: (_) => _drag = 0,
        onVerticalDragUpdate: (event) => _drag += event.delta.dy,
        onVerticalDragEnd: (event) {
          if (_drag > 48 || (event.primaryVelocity ?? 0) > 500) {
            Navigator.pop(context);
          }
        },
        child: SizedBox(
          width: double.infinity,
          height: 22,
          child: Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xffd4dee2),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
        ),
      ),
      Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                _label('الفهرس', 'Index'),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          IconButton(
            autofocus: true,
            tooltip: _label('إغلاق الفهرس', 'Close index'),
            constraints: const BoxConstraints.tightFor(width: 44, height: 44),
            color: _muted,
            iconSize: 20,
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.close),
          ),
        ],
      ),
      _recent(),
      const SizedBox(height: 8),
      _tabs(),
      const SizedBox(height: 8),
      Align(
        alignment: AlignmentDirectional.centerEnd,
        child: TextButton.icon(
          onPressed: () {
            setState(() => widget.selection._descending = !_descending);
            if (_scroll.hasClients) _scroll.jumpTo(0);
          },
          style: TextButton.styleFrom(
            foregroundColor: _muted,
            minimumSize: const Size(44, 44),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          icon: const Icon(Icons.swap_vert, size: 16),
          label: Text(
            _descending
                ? _label('تنازلي', 'Descending')
                : _label('تصاعدي', 'Ascending'),
            style: const TextStyle(fontSize: 12),
          ),
        ),
      ),
      const SizedBox(height: 12),
    ],
  );

  Widget _recent() {
    final radius = BorderRadius.circular(16);
    final place = _place;
    return Ink(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [_mint, _surface, Color(0xffe8f4f1)],
        ),
        border: Border.all(color: const Color(0xffdcefe5)),
        borderRadius: radius,
      ),
      child: InkWell(
        borderRadius: radius,
        onTap: () => _open(widget.currentPage, place),
        child: Container(
          constraints: const BoxConstraints(minHeight: 62),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              _badge(
                const Icon(Icons.menu_book_outlined, size: 20, color: _accent),
                Colors.white,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _label('متابعة القراءة', 'Continue reading'),
                      style: const TextStyle(color: _muted, fontSize: 10),
                    ),
                    Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (place != null)
                          Text(
                            _name(place.$1),
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        Text(
                          _page(widget.currentPage),
                          style: const TextStyle(color: _muted, fontSize: 11),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (place != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${_number(place.$1)}:${_number(place.$2)}',
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(
                      fontSize: 11,
                      color: _accent,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              const SizedBox(width: 8),
              _arrow(_accent),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tabs() => Focus(
    canRequestFocus: false,
    onKeyEvent: _tabKey,
    child: Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: _control,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          _tabButton(_IndexTab.surahs, _label('السور', 'Chapters')),
          const SizedBox(width: 4),
          _tabButton(_IndexTab.parts, _label('الأجزاء', 'Parts')),
          const SizedBox(width: 4),
          _tabButton(_IndexTab.bookmarks, _label('العلامات', 'Bookmarks')),
        ],
      ),
    ),
  );

  Widget _tabButton(_IndexTab tab, String label) {
    final selected = _tab == tab;
    final radius = BorderRadius.circular(12);
    return Expanded(
      child: Semantics(
        selected: selected,
        child: AnimatedContainer(
          duration: _feedbackDuration,
          curve: const Cubic(.4, 0, .2, 1),
          decoration: BoxDecoration(
            borderRadius: radius,
            color: selected ? Colors.white : _control,
            boxShadow: selected
                ? const [
                    BoxShadow(
                      color: Color(0x24022518),
                      blurRadius: 3,
                      offset: Offset(0, 1),
                    ),
                  ]
                : const [],
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              focusNode: _tabFocus[tab.index],
              canRequestFocus: selected,
              borderRadius: radius,
              onTap: () => _selectTab(tab),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Center(
                  child: AnimatedDefaultTextStyle(
                    duration: _feedbackDuration,
                    style: TextStyle(
                      fontFamily: AppType.family,
                      color: selected ? _accent : _muted,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                    child: Text(
                      label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _list() {
    if (_atlas == null && _tab != _IndexTab.bookmarks) {
      final loading = widget.loadingAtlas;
      final label = loading
          ? _label('جارٍ تحميل الفهرس…', 'Loading the index…')
          : _label(
              'بيانات السور والأجزاء غير متاحة',
              'Chapter and part data is unavailable',
            );
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (loading) const CircularProgressIndicator(),
            Semantics(
              container: true,
              liveRegion: true,
              label: label,
              excludeSemantics: true,
              child: Text(label),
            ),
            if (!loading && widget.retryAtlas != null)
              TextButton(
                onPressed: widget.retryAtlas,
                child: Text(_label('إعادة المحاولة', 'Retry')),
              ),
          ],
        ),
      );
    }
    final Widget list;
    switch (_tab) {
      case _IndexTab.surahs:
        final rows = _ordered(_surahs);
        list = _scrollList(rows.length, (index) => _surah(rows[index]));
      case _IndexTab.parts:
        final rows = [
          for (final part in _ordered(_parts.keys.toList())) ...[
            (part, null as QvpAtlasRubuAlHizb?),
            if (_expanded.contains(part))
              for (var quarter = 1; quarter <= 8; quarter++)
                if (_atlas?.rubuAlHizb((part - 1) * 8 + quarter)
                    case final start?)
                  (part, start),
          ],
        ];
        list = _scrollList(
          rows.length,
          (index) {
            final (part, quarter) = rows[index];
            return quarter == null ? _part(part) : _quarter(quarter);
          },
          extent: (index) =>
              rows[index].$2 == null ? _rowHeight : _quarterHeight,
        );
      case _IndexTab.bookmarks:
        final rows = _ordered(_bookmarks);
        list = _scrollList(
          rows.isEmpty ? 1 : rows.length,
          (index) => rows.isEmpty ? _emptyBookmarks() : _bookmark(rows[index]),
          variableHeight: rows.isEmpty,
        );
    }
    return ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
      child: ScrollbarTheme(
        data: ScrollbarThemeData(
          thumbColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.hovered)
                ? _accent
                : const Color(0xffa3c7b7),
          ),
          thickness: const WidgetStatePropertyAll(4),
          radius: const Radius.circular(4),
        ),
        child: Scrollbar(
          controller: _scroll,
          thumbVisibility: true,
          scrollbarOrientation: widget.isArabic
              ? ScrollbarOrientation.left
              : ScrollbarOrientation.right,
          child: list,
        ),
      ),
    );
  }

  Widget _scrollList(
    int count,
    Widget Function(int) row, {
    double Function(int)? extent,
    bool variableHeight = false,
  }) => ListView.builder(
    controller: _scroll,
    padding: const EdgeInsetsDirectional.only(end: 8),
    itemCount: count,
    itemExtent: extent == null && !variableHeight ? _rowHeight : null,
    itemExtentBuilder: extent == null ? null : (index, _) => extent(index),
    itemBuilder: (context, index) => row(index),
  );

  Widget _row({
    required VoidCallback onTap,
    required Widget content,
    Widget? leading,
    Widget? trailing,
    bool selected = false,
    bool expanded = false,
    bool isPart = false,
  }) {
    final radius = BorderRadius.circular(12);
    return Semantics(
      selected: selected ? true : null,
      expanded: isPart ? expanded : null,
      child: Ink(
        decoration: BoxDecoration(
          color: selected ? _mint : (expanded ? _control : null),
          borderRadius: radius,
          border: const Border(bottom: BorderSide(color: Color(0xffe9efec))),
        ),
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                if (leading != null) ...[leading, const SizedBox(width: 12)],
                Expanded(child: content),
                if (trailing != null) ...[const SizedBox(width: 8), trailing],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _text(String title, String subtitle, {bool selected = false}) =>
      Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: selected ? _accent : _ink,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, color: _muted),
          ),
        ],
      );

  Widget _surah(QvpAtlasSurah surah) {
    final selected = surah.number == widget.currentSurah;
    final place = switch (surah.place) {
      'makkah' => _label('مكية', 'Meccan'),
      'madinah' => _label('مدنية', 'Medinan'),
      _ => null,
    };
    final count = surah.ayahCount;
    final verses =
        '${_number(count)} ${_label(count >= 3 && count <= 10 ? 'آيات' : 'آية', 'Verses')}';
    return _row(
      selected: selected,
      onTap: () => _open(surah.page),
      leading: SizedBox(
        width: 24,
        child: Text(
          _number(surah.number),
          textAlign: TextAlign.center,
          style: const TextStyle(color: _muted, fontSize: 12),
        ),
      ),
      content: _text(
        _name(surah.number),
        place == null ? verses : '$place · $verses',
        selected: selected,
      ),
      trailing: Text(
        '${_label('ص', 'p.')} ${_number(surah.page)}',
        style: const TextStyle(color: _muted, fontSize: 11),
      ),
    );
  }

  String _reference(QvpAtlasRubuAlHizb start) =>
      '${_name(start.surah)} ${_number(start.ayah)}';

  Widget _part(int part) {
    final expanded = _expanded.contains(part);
    return _row(
      isPart: true,
      expanded: expanded,
      onTap: () => setState(() {
        if (!_expanded.remove(part)) _expanded.add(part);
      }),
      content: _text(
        '${_label('الجزء', 'Juz')} ${_number(part)}',
        _reference(_parts[part]!),
      ),
      trailing: AnimatedRotation(
        turns: expanded ? .5 : 0,
        duration: _feedbackDuration,
        child: const Icon(Icons.keyboard_arrow_down, size: 17, color: _muted),
      ),
    );
  }

  Widget _quarter(QvpAtlasRubuAlHizb start) {
    final boundary = (start.rubuAlHizb - 1) % 4 == 0;
    final preview = widget.loadPreview;
    return _row(
      onTap: () => _open(start.page, (start.surah, start.ayah)),
      leading: SizedBox(
        width: 28,
        height: 28,
        child: Center(
          child: boundary
              ? _badge(
                  Text(
                    _number((start.rubuAlHizb - 1) ~/ 4 + 1),
                    style: const TextStyle(fontSize: 11, color: _accent),
                  ),
                  _mint,
                  size: 28,
                )
              : const ExcludeSemantics(
                  child: Icon(Icons.circle, size: 5, color: _accent),
                ),
        ),
      ),
      content: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _reference(start),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
          ),
          if (preview != null)
            FutureBuilder<String>(
              future: _previews.putIfAbsent(
                start.rubuAlHizb,
                () => preview(start),
              ),
              builder: (context, snapshot) => Text(
                snapshot.connectionState != ConnectionState.done
                    ? _label('جارٍ تحميل المعاينة…', 'Loading preview…')
                    : (snapshot.data?.isNotEmpty ?? false)
                    ? snapshot.data!
                    : _label('المعاينة غير متاحة', 'Preview unavailable'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textDirection: TextDirection.rtl,
                style: const TextStyle(fontSize: 18, color: _muted),
              ),
            ),
        ],
      ),
    );
  }

  Widget _badge(Widget icon, Color color, {double size = 36}) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(12),
    ),
    child: icon,
  );

  Widget _bookmark(int page) {
    final place = _atlas?.pageRange(page)?.first;
    final part = place == null ? null : _atlas?.juzOf(place.$1, place.$2);
    final subtitle = [
      if (place != null) '${_label('سورة', 'Surah')} ${_name(place.$1)}',
      if (part != null) '${_label('الجزء', 'Juz')} ${_number(part)}',
    ].join(' · ');
    final selected = page == widget.currentPage;
    return _row(
      onTap: () => _open(page),
      selected: selected,
      leading: _badge(
        const Icon(Icons.bookmark_border, size: 20, color: _accent),
        _mint,
      ),
      content: _text(_page(page), subtitle, selected: selected),
      trailing: _arrow(_muted),
    );
  }

  Widget _emptyBookmarks() => Container(
    margin: const EdgeInsets.symmetric(vertical: 16),
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
    decoration: BoxDecoration(
      color: _control,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Column(
      children: [
        _badge(
          const Icon(Icons.bookmark_border, color: _accent),
          Colors.white,
          size: 48,
        ),
        const SizedBox(height: 16),
        Text(
          _label(
            'لا توجد علامات بعد. اضغط على أيقونة العلامة في الأعلى لحفظ الصفحة التي تقرؤها.',
            'You have no bookmarks. Tap the bookmark icon at the top to keep the page you are reading.',
          ),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 14, height: 2, color: _muted),
        ),
      ],
    ),
  );
}
