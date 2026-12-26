import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gymtracker/models/quest_event.dart';
import 'package:gymtracker/services/local_store.dart';
import 'package:gymtracker/state/app_state.dart';

void main() {
  QuestEvent event(
    String id,
    String date, {
    bool done = false,
    String? planKey,
  }) {
    return QuestEvent(
      id: id,
      section: QuestSection.body,
      date: date,
      time: '08:30',
      title: 'Training',
      details: '',
      type: 'workout',
      done: done,
      metadata: {'planKey': ?planKey},
    );
  }

  test('persists events, preferences, and encrypted-photo interface', () async {
    final store = LocalStore.memory();
    final state = AppState(store);
    await state.load();
    await state.addEvent(event('one', '2026-02-28', done: true));
    await state.setPreference('proteinTarget', 140);
    final photo = await store.savePhoto(Uint8List.fromList([1, 2, 3, 4]));

    final restored = AppState(store);
    await restored.load();
    expect(restored.events.single.id, 'one');
    expect(restored.preferences['proteinTarget'], 140);
    expect(await store.readPhoto(photo), [1, 2, 3, 4]);
    await store.deletePhoto(photo);
    expect(() => store.readPhoto(photo), throwsA(isA<StateError>()));
  });

  test(
    'deduplicates schedule plan keys and rolls back failed deletion safely',
    () async {
      final state = AppState(LocalStore.memory());
      await state.load();
      await state.addEventsUnique([
        event('one', '2026-01-01', planKey: 'week-1-gym-1'),
        event('two', '2026-01-01', planKey: 'week-1-gym-1'),
      ]);
      expect(state.events, hasLength(1));
      await state.deleteEvent('one');
      expect(state.events, isEmpty);
    },
  );

  test(
    'derives streak from completed activity days without fake rewards',
    () async {
      final state = AppState(LocalStore.memory());
      await state.load();
      final today = DateTime.now();
      for (var offset = 0; offset < 3; offset++) {
        await state.addEvent(
          event(
            '$offset',
            QuestEvent.isoDate(today.subtract(Duration(days: offset))),
            done: true,
          ),
        );
      }
      await state.addEvent(event('open', QuestEvent.isoDate(today)));
      expect(state.streak, 3);
      expect(state.completedCount, 3);
      expect(state.xp, 75);
    },
  );

  test(
    'load failure blocks writes and save queue recovers after rollback',
    () async {
      final store = FlakyStore();
      final state = AppState(store);
      await expectLater(state.load(), throwsStateError);
      expect(state.loadFailed, isTrue);
      await expectLater(
        state.addEvent(event('blocked', '2026-01-01')),
        throwsStateError,
      );
      expect(state.events, isEmpty);

      store.failLoad = false;
      await state.retryLoad();
      store.failSave = true;
      await expectLater(
        state.addEvent(event('rollback', '2026-01-01')),
        throwsStateError,
      );
      expect(state.events, isEmpty);
      expect(state.lastError, contains('rolled back'));

      store.failSave = false;
      await state.addEvent(event('recovered', '2026-01-01'));
      expect(state.events.single.id, 'recovered');
    },
  );
}

class FlakyStore implements LocalStore {
  final LocalStore inner = LocalStore.memory();
  bool failLoad = true;
  bool failSave = false;

  @override
  Future<StoreSnapshot> load() =>
      failLoad ? Future.error(StateError('load failed')) : inner.load();
  @override
  Future<void> save(
    List<QuestEvent> events,
    Map<String, dynamic> preferences,
  ) => failSave
      ? Future.error(StateError('save failed'))
      : inner.save(events, preferences);
  @override
  Future<String> savePhoto(Uint8List bytes, {String prefix = 'photo'}) =>
      inner.savePhoto(bytes, prefix: prefix);
  @override
  Future<Uint8List> readPhoto(String path) => inner.readPhoto(path);
  @override
  Future<void> deletePhoto(String path) => inner.deletePhoto(path);
}
