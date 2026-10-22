import 'package:flutter/material.dart';
import 'word_workspace_chrome.dart';

class WordSearchSheet extends StatefulWidget {
  const WordSearchSheet({super.key, required this.onFind});
  final Future<({int count, int index})> Function(String, int) onFind;
  @override
  State<WordSearchSheet> createState() => _WordSearchSheetState();
}

class _WordSearchSheetState extends State<WordSearchSheet> {
  final _query = TextEditingController();
  int _count = 0, _index = -1;
  bool _busy = false;
  Future<void> _find(int index) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final result = await widget.onFind(_query.text, index);
      if (mounted) {
        setState(() {
          _count = result.count;
          _index = result.index;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = wordStrings(context);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _query,
              maxLength: 256,
              autofocus: false,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _find(0),
              decoration: InputDecoration(
                labelText: s.wordSearch,
                suffixIcon: IconButton(
                  tooltip: s.wordSearch,
                  onPressed: _busy ? null : () => _find(0),
                  icon: const Icon(Icons.search_rounded),
                ),
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: Text(
                    _index < 0 ? s.wordNoMatches : '${_index + 1} / $_count',
                  ),
                ),
                IconButton(
                  tooltip: s.wordPrevious,
                  onPressed: _busy || _count == 0
                      ? null
                      : () => _find(_index - 1),
                  icon: const Icon(Icons.arrow_upward_rounded),
                ),
                IconButton(
                  tooltip: s.wordNext,
                  onPressed: _busy || _count == 0
                      ? null
                      : () => _find(_index + 1),
                  icon: const Icon(Icons.arrow_downward_rounded),
                ),
                IconButton(
                  tooltip: s.wordClose,
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
