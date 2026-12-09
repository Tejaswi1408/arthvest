import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'market/market_feed.dart';
import 'market/quote_store.dart';
import 'market/ui/market_screen.dart';
import 'portfolio/portfolio_controller.dart';
import 'portfolio/ui/holdings_screen.dart';
import 'portfolio/ui/orders_screen.dart';
import 'ui/navigation.dart';
import 'ui/theme.dart';
import 'watchlist/ui/watchlist_screen.dart';
import 'watchlist/watchlist_controller.dart';

/// Everything the widget tree needs, created once at startup.
class AppDependencies {
  AppDependencies({
    required this.quotes,
    required this.feed,
    required this.watchlists,
    required this.portfolio,
  });

  final QuoteStore quotes;
  final MarketFeed feed;
  final WatchlistController watchlists;
  final PortfolioController portfolio;
}

class ArthvestApp extends StatefulWidget {
  const ArthvestApp({super.key, required this.deps});

  final AppDependencies deps;

  @override
  State<ArthvestApp> createState() => _ArthvestAppState();
}

class _ArthvestAppState extends State<ArthvestApp> {
  late final AppLifecycleListener _lifecycle;
  final _tabs = HomeTabController();
  bool _resumeFeed = false;

  @override
  void initState() {
    super.initState();
    // Don't burn CPU generating ticks nobody sees. On return, the feed picks
    // up from the latest prices (no stale snapshot, no catch-up burst).
    _lifecycle = AppLifecycleListener(
      onHide: () {
        _resumeFeed = widget.deps.feed.isRunning;
        widget.deps.feed.stop();
      },
      onShow: () {
        if (_resumeFeed) widget.deps.feed.start();
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final deps = widget.deps;
    return MultiProvider(
      providers: [
        Provider<QuoteStore>.value(value: deps.quotes),
        ListenableProvider<MarketFeed>.value(value: deps.feed),
        ChangeNotifierProvider<WatchlistController>.value(
          value: deps.watchlists,
        ),
        ChangeNotifierProvider<PortfolioController>.value(
          value: deps.portfolio,
        ),
        ChangeNotifierProvider<HomeTabController>.value(value: _tabs),
      ],
      child: MaterialApp(
        title: 'Arthvest',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.dark(),
        builder: (context, child) => _ResponsiveFrame(child: child!),
        home: const HomeShell(),
      ),
    );
  }
}

/// On wide screens (web, desktop, tablets) keeps the app in a centered,
/// phone-width column instead of stretching rows edge to edge, which would
/// push prices far away from their symbols. Phones are unaffected.
class _ResponsiveFrame extends StatelessWidget {
  const _ResponsiveFrame({required this.child});

  static const double maxContentWidth = 560;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    if (width <= maxContentWidth) return child;

    final scheme = Theme.of(context).colorScheme;
    return ColoredBox(
      color: Color.alphaBlend(
        Colors.black.withValues(alpha: 0.35),
        scheme.surface,
      ),
      child: Center(
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border.symmetric(
              vertical: BorderSide(
                color: scheme.outlineVariant.withValues(alpha: 0.35),
              ),
            ),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: maxContentWidth),
            // Report the framed width so sheets and dialogs size to the
            // column rather than to the whole window.
            child: MediaQuery(
              data: MediaQuery.of(context).copyWith(
                size: Size(maxContentWidth, MediaQuery.sizeOf(context).height),
              ),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

class HomeShell extends StatelessWidget {
  const HomeShell({super.key});

  @override
  Widget build(BuildContext context) {
    final tabs = context.watch<HomeTabController>();
    // Only the visible tab is mounted, so hidden screens hold no price
    // subscriptions; returning to a tab rebuilds it from current quotes.
    return Scaffold(
      body: switch (tabs.value) {
        HomeTab.watchlist => const WatchlistScreen(),
        HomeTab.markets => const MarketScreen(),
        HomeTab.holdings => const HoldingsScreen(),
        HomeTab.orders => const OrdersScreen(),
      },
      bottomNavigationBar: NavigationBar(
        selectedIndex: tabs.value.index,
        onDestinationSelected: (i) => tabs.value = HomeTab.values[i],
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        height: 64,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.bookmarks_outlined),
            selectedIcon: Icon(Icons.bookmarks),
            label: 'Watchlist',
          ),
          NavigationDestination(icon: Icon(Icons.show_chart), label: 'Markets'),
          NavigationDestination(
            icon: Icon(Icons.account_balance_wallet_outlined),
            selectedIcon: Icon(Icons.account_balance_wallet),
            label: 'Holdings',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long),
            label: 'Orders',
          ),
        ],
      ),
    );
  }
}
