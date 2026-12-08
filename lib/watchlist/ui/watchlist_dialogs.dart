import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/stocks.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/live_quote.dart';
import '../watchlist_controller.dart';

/// Asks for a watchlist name, validating live. Returns the trimmed name or
/// null if cancelled.
Future<String?> showWatchlistNameDialog(
  BuildContext context, {
  String? initial,
  String? excludingId,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _NameDialog(initial: initial, excludingId: excludingId),
  );
}

class _NameDialog extends StatefulWidget {
  const _NameDialog({this.initial, this.excludingId});

  final String? initial;
  final String? excludingId;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _text = TextEditingController(text: widget.initial);
  bool _touched = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.read<WatchlistController>();
    final error = controller.validateName(
      _text.text,
      excludingId: widget.excludingId,
    );
    void submit() {
      if (error == null) Navigator.of(context).pop(_text.text.trim());
    }

    return AlertDialog(
      title: Text(
        widget.initial == null ? 'New watchlist' : 'Rename watchlist',
      ),
      content: TextField(
        controller: _text,
        autofocus: true,
        maxLength: WatchlistController.maxNameLength,
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(
          hintText: 'e.g. Banking',
          errorText: _touched ? error : null,
        ),
        onChanged: (_) => setState(() => _touched = true),
        onSubmitted: (_) => submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: error == null ? submit : null,
          child: Text(widget.initial == null ? 'Create' : 'Save'),
        ),
      ],
    );
  }
}

/// Multi-select picker over the 10 catalog stocks. Returns the chosen set,
/// or null when dismissed.
Future<Set<String>?> showStockPicker(
  BuildContext context, {
  required String watchlistName,
  required Iterable<String> selected,
}) {
  return showModalBottomSheet<Set<String>>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) =>
        _StockPicker(title: watchlistName, initial: selected.toSet()),
  );
}

class _StockPicker extends StatefulWidget {
  const _StockPicker({required this.title, required this.initial});

  final String title;
  final Set<String> initial;

  @override
  State<_StockPicker> createState() => _StockPickerState();
}

class _StockPickerState extends State<_StockPicker> {
  late final Set<String> _selected = {...widget.initial};

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final changed =
        _selected.length != widget.initial.length ||
        !_selected.containsAll(widget.initial);
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.8,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Stocks in ${widget.title}',
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  Text(
                    '${_selected.length}/${StockCatalog.all.length}',
                    style: numeric(theme.textTheme.bodySmall),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: changed
                        ? () => Navigator.of(context).pop(_selected)
                        : null,
                    child: const Text('Done'),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final stock in StockCatalog.all)
                    CheckboxListTile(
                      key: ValueKey(stock.symbol),
                      value: _selected.contains(stock.symbol),
                      onChanged: (on) => setState(() {
                        on == true
                            ? _selected.add(stock.symbol)
                            : _selected.remove(stock.symbol);
                      }),
                      title: Text(
                        stock.symbol,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(stock.name),
                      secondary: LiveQuote(
                        symbol: stock.symbol,
                        builder: (context, q) => Text(
                          q.ltp.format(),
                          style: numeric(
                            theme.textTheme.bodyMedium,
                            color: AppColors.forSign(q.change.paise.sign),
                          ),
                        ),
                      ),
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
