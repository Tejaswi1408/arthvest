import 'package:arthvest/storage/key_value_store.dart';
import 'package:arthvest/watchlist/watchlist_controller.dart';
import 'package:arthvest/watchlist/watchlist_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late InMemoryKeyValueStore storage;

  Future<WatchlistController> launch() async {
    final controller = WatchlistController(WatchlistRepository(storage));
    await controller.load();
    await pumpEventQueue();
    return controller;
  }

  setUp(() => storage = InMemoryKeyValueStore());

  test('first launch seeds a default watchlist', () async {
    final c = await launch();
    expect(c.watchlists, hasLength(1));
    expect(c.selected!.symbols, WatchlistController.defaultSymbols);
  });

  test('watchlists, order and removals survive a restart', () async {
    final c = await launch();
    final id = c.create('Banks');
    c.setSymbols(id, {'SBIN', 'HDFCBANK', 'AXISBANK', 'ICICIBANK'});
    c.move(id, 0, 3); // catalog order HDFCBANK, ICICIBANK, SBIN, AXISBANK
    c.removeSymbol(id, 'SBIN');
    c.rename(id, 'PSU & Private Banks');
    await pumpEventQueue();

    final restarted = await launch();
    expect(restarted.watchlists, hasLength(2));
    expect(restarted.selected!.id, id);
    expect(restarted.selected!.name, 'PSU & Private Banks');
    expect(restarted.selected!.symbols, ['ICICIBANK', 'AXISBANK', 'HDFCBANK']);
  });

  test(
    'deleting the selected list selects a neighbour; deleting all persists',
    () async {
      final c = await launch();
      final first = c.watchlists.first.id;
      final second = c.create('Two');
      c.delete(second);
      expect(c.selected!.id, first);
      c.delete(first);
      expect(c.selected, isNull);
      await pumpEventQueue();

      final restarted = await launch();
      expect(
        restarted.watchlists,
        isEmpty,
        reason: 'must not re-seed defaults',
      );
    },
  );

  test('name validation', () async {
    final c = await launch();
    expect(c.validateName('  '), isNotNull);
    expect(
      c.validateName('favourites'),
      isNotNull,
      reason: 'case-insensitive clash',
    );
    expect(c.validateName('x' * 25), isNotNull);
    expect(c.validateName('Tech'), isNull);
    expect(() => c.create(''), throwsArgumentError);
  });

  test('setSymbols keeps existing order and appends new picks', () async {
    final c = await launch();
    final id = c.selected!.id;
    c.move(id, 3, 0); // HDFCBANK, RELIANCE, TCS, INFY
    c.setSymbols(id, {'HDFCBANK', 'TCS', 'ITC', 'LT'});
    expect(c.selected!.symbols, ['HDFCBANK', 'TCS', 'ITC', 'LT']);
  });

  test('a failed save is surfaced and state stays in memory', () async {
    final c = await launch();
    storage.failWrites = true;
    c.create('Offline');
    await pumpEventQueue();
    expect(c.saveError, isNotNull);
    expect(c.watchlists, hasLength(2));

    storage.failWrites = false;
    c.create('Online');
    await pumpEventQueue();
    expect(c.saveError, isNull);
    expect((await launch()).watchlists, hasLength(3));
  });

  test('corrupt storage falls back to defaults instead of crashing', () async {
    storage.values['watchlists.v1'] = '{not json';
    final c = await launch();
    expect(c.watchlists, hasLength(1));
  });

  test('unknown symbols in storage are dropped', () async {
    storage.values['watchlists.v1'] = '{"selectedId":"a","watchlists":[{"id":"a","name":"A","symbols":["TCS","NOPE","TCS"]}]}';
    final c = await launch();
    expect(c.selected!.symbols, ['TCS']);
  });
}
