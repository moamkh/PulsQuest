import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../models/quest_event.dart';
import '../services/local_store.dart';

class AppState extends ChangeNotifier {
  AppState(this._store);

  final LocalStore _store;
  final List<QuestEvent> _events = [];
  final Map<String, dynamic> _preferences = {};
  int _sequence = 0;
  Future<void> _writes = Future.value();

  List<QuestEvent> get events => List.unmodifiable(_events);
  Map<String, dynamic> get preferences => Map.unmodifiable(_preferences);
  bool loaded = false;
  bool _loadFailed = false;
  String? lastError;

  bool get loadFailed => _loadFailed;

  Future<void> load() async {
    try {
      final snapshot = await _store.load();
      _events
        ..clear()
        ..addAll(snapshot.events);
      _preferences
        ..clear()
        ..addAll(snapshot.preferences);
      loaded = true;
      _loadFailed = false;
      lastError = null;
      notifyListeners();
    } catch (_) {
      loaded = true;
      _loadFailed = true;
      lastError =
          'Local data could not be opened. Writes are blocked until retry succeeds; your files were left untouched.';
      notifyListeners();
      rethrow;
    }
  }

  Future<void> retryLoad() => load();

  List<QuestEvent> eventsForDay(DateTime day, [QuestSection? section]) {
    final date = QuestEvent.isoDate(day);
    return _events
        .where(
          (event) =>
              event.date == date &&
              (section == null || event.section == section),
        )
        .toList()
      ..sort((a, b) => a.time.compareTo(b.time));
  }

  String newId(String prefix) =>
      '$prefix-${DateTime.now().microsecondsSinceEpoch}-${_sequence++}';

  Future<void> addEvent(QuestEvent event) => _commit(() {
    _events.removeWhere((item) => item.id == event.id);
    _events.add(event);
  });

  Future<void> addEventsUnique(Iterable<QuestEvent> events) => _commit(() {
    for (final event in events) {
      final key = event.metadata['planKey'];
      final duplicate = _events.any(
        (item) =>
            item.id == event.id ||
            (key != null &&
                item.section == event.section &&
                item.metadata['planKey'] == key),
      );
      if (!duplicate) _events.add(event);
    }
  });

  Future<void> updateEvent(QuestEvent event) => _commit(() {
    final index = _events.indexWhere((item) => item.id == event.id);
    if (index < 0) throw StateError('Entry no longer exists.');
    _events[index] = event;
  });

  Future<void> toggleEvent(String id) => _commit(() {
    final index = _events.indexWhere((item) => item.id == id);
    if (index < 0) return;
    _events[index] = _events[index].copyWith(done: !_events[index].done);
  });

  Future<void> deleteEvent(String id) async {
    final event = _events.where((item) => item.id == id).firstOrNull;
    await _commit(() => _events.removeWhere((item) => item.id == id));
    if (event != null) {
      for (final path in event.imagePaths) {
        await _store.deletePhoto(path);
      }
    }
  }

  Future<String> importPhoto(
    String sourcePath, {
    String prefix = 'photo',
  }) async {
    final bytes = await File(sourcePath).readAsBytes();
    return _store.savePhoto(bytes, prefix: prefix);
  }

  Future<Uint8List> readPhoto(String path) => _store.readPhoto(path);

  Future<void> deletePhoto(String path) => _store.deletePhoto(path);

  Future<void> setPreference(String key, dynamic value) => _commit(() {
    if (value == null) {
      _preferences.remove(key);
    } else {
      _preferences[key] = value;
    }
  });

  Future<void> _commit(void Function() change) {
    if (!loaded || _loadFailed) {
      return Future.error(
        StateError(
          'Writes are blocked until local data is loaded successfully.',
        ),
      );
    }
    final operation = _writes.then((_) async {
      if (!loaded || _loadFailed) {
        throw StateError(
          'Writes are blocked until local data is loaded successfully.',
        );
      }
      final oldEvents = List<QuestEvent>.of(_events);
      final oldPreferences = Map<String, dynamic>.of(_preferences);
      try {
        change();
        await _store.save(_events, _preferences);
        lastError = null;
        notifyListeners();
      } catch (error) {
        _events
          ..clear()
          ..addAll(oldEvents);
        _preferences
          ..clear()
          ..addAll(oldPreferences);
        lastError = 'Save failed; the change was rolled back. $error';
        notifyListeners();
        rethrow;
      }
    });
    _writes = operation.catchError((_) {});
    return operation;
  }

  int get completedCount => _events.where((event) => event.done).length;
  int get xp => completedCount * 25;
  int get level => 1 + xp ~/ 250;
  int get levelProgress => xp % 250;

  int get streak {
    final days = _events
        .where((event) => event.done)
        .map((event) => event.date)
        .toSet();
    if (days.isEmpty) return 0;
    var cursor = DateTime.now();
    if (!days.contains(QuestEvent.isoDate(cursor))) {
      cursor = addCivilDays(cursor, -1);
    }
    var count = 0;
    while (days.contains(QuestEvent.isoDate(cursor))) {
      count++;
      cursor = addCivilDays(cursor, -1);
    }
    return count;
  }
}
