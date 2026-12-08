import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../ui/navigation.dart';
import '../../ui/widgets/empty_state.dart';
import '../../ui/widgets/quote_tile.dart';
import '../watchlist.dart';
import '../watchlist_controller.dart';
import 'watchlist_dialogs.dart';

class WatchlistScreen extends StatefulWidget {
  const WatchlistScreen({super.key});

  @override
  State<WatchlistScreen> createState() => _WatchlistScreenState();
}

class _WatchlistScreenState extends State<WatchlistScreen> {
  late final WatchlistController _controller = context
      .read<WatchlistController>();
  Object? _shownError;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_reportSaveErrors);
  }

  @override
  void dispose() {
    _controller.removeListener(_reportSaveErrors);
    super.dispose();
  }

  void _reportSaveErrors() {
    final error = _controller.saveError;
    if (error != null && !identical(error, _shownError)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            "Couldn't save watchlists. Changes are kept until restart.",
          ),
        ),
      );
    }
    _shownError = error;
  }

  Future<void> _create() async {
    final name = await showWatchlistNameDialog(context);
    if (name != null) _controller.create(name);
  }

  Future<void> _rename(Watchlist list) async {
    final name = await showWatchlistNameDialog(
      context,
      initial: list.name,
      excludingId: list.id,
    );
    if (name != null) _controller.rename(list.id, name);
  }

  Future<void> _delete(Watchlist list) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete "${list.name}"?'),
        content: Text(
          list.isEmpty
              ? 'This watchlist is empty.'
              : 'It contains ${list.symbols.length} stock(s). Holdings are not affected.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) _controller.delete(list.id);
  }

  Future<void> _pickStocks(Watchlist list) async {
    final picked = await showStockPicker(
      context,
      watchlistName: list.name,
      selected: list.symbols,
    );
    if (picked != null) _controller.setSymbols(list.id, picked);
  }

  void _remove(Watchlist list, String symbol) {
    final index = list.symbols.indexOf(symbol);
    _controller.removeSymbol(list.id, symbol);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('$symbol removed from ${list.name}'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () => _controller.insertSymbol(list.id, symbol, index),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<WatchlistController>();
    final selected = controller.selected;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Watchlist'),
        actions: [
          if (selected != null)
            IconButton(
              tooltip: 'Add or remove stocks',
              icon: const Icon(Icons.playlist_add),
              onPressed: () => _pickStocks(selected),
            ),
          PopupMenuButton<String>(
            onSelected: (action) => switch (action) {
              'new' => _create(),
              'rename' => _rename(selected!),
              'delete' => _delete(selected!),
              _ => null,
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'new', child: Text('New watchlist')),
              if (selected != null) ...[
                const PopupMenuItem(value: 'rename', child: Text('Rename')),
                const PopupMenuItem(value: 'delete', child: Text('Delete')),
              ],
            ],
          ),
        ],
        bottom: controller.watchlists.isEmpty
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(48),
                child: _WatchlistTabs(
                  lists: controller.watchlists,
                  selectedId: selected?.id,
                  onSelect: controller.select,
                  onCreate: _create,
                ),
              ),
      ),
      body: switch (selected) {
        null => EmptyState(
          icon: Icons.bookmarks_outlined,
          title: 'No watchlists',
          message: 'Create a watchlist to track the stocks you care about.',
          actionLabel: 'Create watchlist',
          onAction: _create,
        ),
        Watchlist(isEmpty: true) => EmptyState(
          icon: Icons.playlist_add,
          title: '${selected.name} is empty',
          message: 'Add stocks to see their live prices here.',
          actionLabel: 'Add stocks',
          onAction: () => _pickStocks(selected),
        ),
        final list => _WatchlistBody(
          key: ValueKey(list.id),
          list: list,
          onRemove: (symbol) => _remove(list, symbol),
        ),
      },
    );
  }
}

class _WatchlistTabs extends StatelessWidget {
  const _WatchlistTabs({
    required this.lists,
    required this.selectedId,
    required this.onSelect,
    required this.onCreate,
  });

  final List<Watchlist> lists;
  final String? selectedId;
  final ValueChanged<String> onSelect;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        children: [
          for (final list in lists)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text('${list.name} · ${list.symbols.length}'),
                selected: list.id == selectedId,
                onSelected: (_) => onSelect(list.id),
              ),
            ),
          ActionChip(
            avatar: const Icon(Icons.add, size: 18),
            label: const Text('New'),
            onPressed: onCreate,
          ),
        ],
      ),
    );
  }
}

const double _handleWidth = 40;
const double _menuWidth = 40;

class _WatchlistBody extends StatelessWidget {
  const _WatchlistBody({super.key, required this.list, required this.onRemove});

  final Watchlist list;
  final ValueChanged<String> onRemove;

  @override
  Widget build(BuildContext context) {
    final controller = context.read<WatchlistController>();
    final theme = Theme.of(context);
    return Column(
      children: [
        const QuoteHeader(leading: _handleWidth, trailing: _menuWidth),
        const Divider(),
        Expanded(
          child: ReorderableListView.builder(
            buildDefaultDragHandles: false,
            itemCount: list.symbols.length,
            onReorderItem: (from, to) => controller.move(list.id, from, to),
            itemBuilder: (context, index) {
              final symbol = list.symbols[index];
              // Keyed by symbol so each row's price subscription moves with
              // the row when it is dragged.
              return Dismissible(
                key: ValueKey('${list.id}/$symbol'),
                direction: DismissDirection.endToStart,
                background: Container(
                  color: theme.colorScheme.errorContainer,
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: 24),
                  child: Icon(
                    Icons.delete_outline,
                    color: theme.colorScheme.onErrorContainer,
                  ),
                ),
                onDismissed: (_) => onRemove(symbol),
                child: Material(
                  color: theme.scaffoldBackgroundColor,
                  child: QuoteTile(
                    symbol: symbol,
                    onTap: () => openOrderTicket(context, symbol),
                    leading: ReorderableDragStartListener(
                      index: index,
                      child: const SizedBox(
                        width: _handleWidth,
                        height: QuoteColumns.height,
                        child: Icon(Icons.drag_indicator, size: 20),
                      ),
                    ),
                    trailing: SizedBox(
                      width: _menuWidth,
                      child: PopupMenuButton<String>(
                        tooltip: 'More',
                        padding: EdgeInsets.zero,
                        icon: const Icon(Icons.more_vert, size: 20),
                        onSelected: (_) => onRemove(symbol),
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: 'remove',
                            child: Text('Remove from watchlist'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(8),
          child: Text(
            'Drag ⋮⋮ to reorder · swipe left to remove · tap to trade',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}
