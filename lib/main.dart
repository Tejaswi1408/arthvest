import 'package:flutter/material.dart';

import 'app.dart';
import 'market/market_feed.dart';
import 'market/quote_store.dart';
import 'portfolio/portfolio_controller.dart';
import 'storage/key_value_store.dart';
import 'watchlist/watchlist_controller.dart';
import 'watchlist/watchlist_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final storage = SharedPreferencesStore();
  final quotes = QuoteStore.fromCatalog();
  final feed = MockMarketFeed(store: quotes);
  final watchlists = WatchlistController(WatchlistRepository(storage));
  final portfolio = PortfolioController(PortfolioRepository(storage), quotes);

  // Both loaders recover from missing/corrupt data on their own.
  await Future.wait([watchlists.load(), portfolio.load()]);
  feed.start();

  runApp(
    ArthvestApp(
      deps: AppDependencies(
        quotes: quotes,
        feed: feed,
        watchlists: watchlists,
        portfolio: portfolio,
      ),
    ),
  );
}
