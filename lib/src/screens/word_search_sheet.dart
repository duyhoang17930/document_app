import 'dart:async';
import 'package:flutter/material.dart';
import 'package:document_app/design_system/design_system.dart';
import '../l10n/app_localizations.dart';
import '../l10n/word_localizations.dart';
import 'word_asset_icon.dart';
import 'word_workspace_chrome.dart';

/// Inline search keeps the document visible and its surface mounted.
class WordSearchSheet extends StatefulWidget implements PreferredSizeWidget {
  const WordSearchSheet({
    super.key,
    required this.onFind,
    required this.onClose,
  });
  final Future<({int count, int index})> Function(String, int) onFind;
  final VoidCallback onClose;
  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);
  @override
  State<WordSearchSheet> createState() => _WordSearchSheetState();
}

class _WordSearchSheetState extends State<WordSearchSheet> {
  final _query = TextEditingController();
  Timer? _debounce;
  int _count = 0, _index = -1, _request = 0;
  bool _busy = false;

  void _changed(String query) {
    _debounce?.cancel();
    final request = ++_request;
    setState(() {
      _count = 0;
      _index = -1;
      _busy = query.isNotEmpty;
    });
    _debounce = Timer(
      const Duration(milliseconds: 150),
      () => _find(0, request: request),
    );
  }

  Future<void> _find(int index, {int? request}) async {
    _debounce?.cancel();
    final ticket = request ?? ++_request;
    final query = _query.text;
    setState(() => _busy = true);
    try {
      final result = await widget.onFind(query, index);
      if (!mounted || ticket != _request || query != _query.text) return;
      setState(() {
        _count = result.count;
        _index = result.index;
      });
    } catch (_) {
      if (mounted && ticket == _request) {
        setState(() {
          _count = 0;
          _index = -1;
        });
        AppAnnouncementBar.show(
          context,
          message: AppLocalizations.of(context).actionFailed,
          kind: AppAnnouncementKind.error,
        );
      }
    } finally {
      if (mounted && ticket == _request) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _request++;
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = wordStrings(context);
    const border = OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(10)),
      borderSide: BorderSide.none,
    );
    return Material(
      color: WordUi.blueColor(context),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: kToolbarHeight,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              children: [
                TextButton(
                  key: const ValueKey('word-search-done'),
                  onPressed: widget.onClose,
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.white,
                    minimumSize: const Size(84, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    textStyle: const TextStyle(
                      fontFamily: 'SFProText',
                      fontSize: 14,
                    ),
                  ),
                  child: Text(WordLocalizations.of(context).wordSearchDone),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: SizedBox(
                    height: 34,
                    child: TextField(
                      key: const ValueKey('word-search-input'),
                      controller: _query,
                      autofocus: true,
                      maxLength: 256,
                      textInputAction: TextInputAction.search,
                      style: const TextStyle(
                        fontFamily: 'SFProText',
                        fontSize: 14,
                        color: Colors.black,
                      ),
                      onChanged: _changed,
                      onSubmitted: (_) => _find(_index < 0 ? 0 : _index + 1),
                      decoration: InputDecoration(
                        hintText: s.wordSearch,
                        hintStyle: const TextStyle(
                          fontSize: 13,
                          color: Color(0xFF858585),
                        ),
                        filled: true,
                        fillColor: const Color(0xFFF8F8F8),
                        counterText: '',
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                        ),
                        border: border,
                        enabledBorder: border,
                        focusedBorder: border,
                        suffixIconConstraints: const BoxConstraints.tightFor(
                          width: 32,
                          height: 32,
                        ),
                        suffixIcon: _query.text.isEmpty
                            ? null
                            : IconButton(
                                key: const ValueKey('word-search-clear'),
                                tooltip: WordLocalizations.of(
                                  context,
                                ).wordSearchClear,
                                padding: EdgeInsets.zero,
                                onPressed: () {
                                  _query.clear();
                                  _changed('');
                                },
                                icon: const WordAssetIcon(
                                  'word_editor/view/search-clear',
                                  size: 16,
                                  preserveColors: true,
                                ),
                              ),
                      ),
                    ),
                  ),
                ),
                Semantics(
                  key: const ValueKey('word-search-results'),
                  liveRegion: true,
                  label: _query.text.isEmpty
                      ? ''
                      : _index < 0
                      ? s.wordNoMatches
                      : '${_index + 1} / $_count',
                  child: const SizedBox.shrink(),
                ),
                _navigationButton(
                  key: const ValueKey('word-search-previous'),
                  tooltip: s.wordPrevious,
                  upwards: true,
                  onPressed: _busy || _count == 0
                      ? null
                      : () => _find(_index - 1),
                ),
                _navigationButton(
                  key: const ValueKey('word-search-next'),
                  tooltip: s.wordNext,
                  upwards: false,
                  onPressed: _busy || _count == 0
                      ? null
                      : () => _find(_index + 1),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _navigationButton({
    required Key key,
    required String tooltip,
    required bool upwards,
    required VoidCallback? onPressed,
  }) => SizedBox(
    width: 28,
    height: 44,
    child: IconButton(
      key: key,
      tooltip: tooltip,
      constraints: const BoxConstraints.tightFor(width: 28, height: 44),
      padding: EdgeInsets.zero,
      style: IconButton.styleFrom(
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      onPressed: onPressed,
      icon: RotatedBox(
        quarterTurns: upwards ? 2 : 0,
        child: WordAssetIcon(
          'word_editor/toolbar/topbar-dropdown-chevron',
          size: 24,
          color: onPressed == null ? Colors.white54 : Colors.white,
        ),
      ),
    ),
  );
}
