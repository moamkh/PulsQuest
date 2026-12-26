import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

import '../models/quest_event.dart';

class StoreSnapshot {
  const StoreSnapshot(this.events, this.preferences);
  final List<QuestEvent> events;
  final Map<String, dynamic> preferences;
}

class LocalStore {
  LocalStore._(this._directory, this._secureStorage, this._memory);

  final Directory? _directory;
  final FlutterSecureStorage _secureStorage;
  final bool _memory;
  final _cipher = AesGcm.with256bits();
  SecretKey? _key;
  final Map<String, List<int>> _memoryPhotos = {};
  List<QuestEvent> _memoryEvents = [];
  Map<String, dynamic> _memoryPreferences = {};
  int _photoSequence = 0;

  static const _keyName = 'pulse_quest_local_json_key_v1';
  static const _storage = FlutterSecureStorage();

  static Future<LocalStore> create() async {
    final root = await getApplicationDocumentsDirectory();
    final directory = Directory('${root.path}/pulse_quest');
    await Directory('${directory.path}/photos').create(recursive: true);
    return LocalStore._(directory, _storage, false);
  }

  factory LocalStore.memory() =>
      LocalStore._(null, const FlutterSecureStorage(), true);

  Future<SecretKey> _secretKey() async {
    if (_key != null) return _key!;
    if (_memory) {
      _key = await _cipher.newSecretKey();
      return _key!;
    }
    var encoded = await _secureStorage.read(key: _keyName);
    if (encoded == null) {
      final generated = await _cipher.newSecretKey();
      await _secureStorage.write(
        key: _keyName,
        value: base64Encode(await generated.extractBytes()),
      );
      _key = generated;
    } else {
      _key = SecretKey(base64Decode(encoded));
    }
    return _key!;
  }

  Future<List<int>> _encrypt(List<int> plain) async {
    final box = await _cipher.encrypt(plain, secretKey: await _secretKey());
    return [...box.nonce, ...box.cipherText, ...box.mac.bytes];
  }

  Future<List<int>> _decrypt(List<int> encrypted) async {
    if (encrypted.length < 28) {
      throw const FormatException('Encrypted data is incomplete.');
    }
    final box = SecretBox(
      encrypted.sublist(12, encrypted.length - 16),
      nonce: encrypted.sublist(0, 12),
      mac: Mac(encrypted.sublist(encrypted.length - 16)),
    );
    return _cipher.decrypt(box, secretKey: await _secretKey());
  }

  File get _dataFile => File('${_directory!.path}/events.enc');
  File get _backupFile => File('${_directory!.path}/events.backup.enc');
  File get _temporaryFile => File('${_directory!.path}/events.tmp.enc');

  Future<StoreSnapshot> load() async {
    if (_memory) {
      return StoreSnapshot(List.of(_memoryEvents), Map.of(_memoryPreferences));
    }
    for (final file in [_dataFile, _backupFile]) {
      if (!await file.exists()) continue;
      try {
        final plain = await _decrypt(await file.readAsBytes());
        final json = jsonDecode(utf8.decode(plain)) as Map<String, dynamic>;
        return StoreSnapshot(
          (json['events'] as List? ?? const [])
              .map((item) => QuestEvent.fromJson(item as Map<String, dynamic>))
              .toList(),
          Map<String, dynamic>.from(json['preferences'] as Map? ?? {}),
        );
      } catch (_) {
        if (file.path == _backupFile.path) rethrow;
      }
    }
    return const StoreSnapshot([], {});
  }

  Future<void> save(
    List<QuestEvent> events,
    Map<String, dynamic> preferences,
  ) async {
    if (_memory) {
      _memoryEvents = List.of(events);
      _memoryPreferences = Map.of(preferences);
      return;
    }
    final payload = jsonEncode({
      'version': 1,
      'events': events.map((event) => event.toJson()).toList(),
      'preferences': preferences,
    });
    final encrypted = await _encrypt(utf8.encode(payload));
    await _temporaryFile.writeAsBytes(encrypted, flush: true);
    final hadPrimary = await _dataFile.exists();
    if (hadPrimary) {
      await _dataFile.copy(_backupFile.path);
      await _dataFile.delete();
    }
    try {
      await _temporaryFile.rename(_dataFile.path);
    } catch (_) {
      if (hadPrimary && await _backupFile.exists()) {
        await _backupFile.copy(_dataFile.path);
      }
      rethrow;
    }
  }

  Future<String> savePhoto(Uint8List bytes, {String prefix = 'photo'}) async {
    final safePrefix = prefix.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '');
    final name =
        '$safePrefix-${DateTime.now().microsecondsSinceEpoch}-'
        '${_photoSequence++}-${Random.secure().nextInt(1 << 32)}.bin';
    if (_memory) {
      _memoryPhotos[name] = bytes;
      return name;
    }
    final file = File('${_directory!.path}/photos/$name');
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsBytes(await _encrypt(bytes), flush: true);
    await temporary.rename(file.path);
    return name;
  }

  Future<Uint8List> readPhoto(String name) async {
    _validatePhotoName(name);
    if (_memory) {
      final bytes = _memoryPhotos[name];
      if (bytes == null) throw StateError('Photo not found.');
      return Uint8List.fromList(bytes);
    }
    final bytes = await _decrypt(
      await File('${_directory!.path}/photos/$name').readAsBytes(),
    );
    return Uint8List.fromList(bytes);
  }

  Future<void> deletePhoto(String name) async {
    _validatePhotoName(name);
    if (_memory) {
      _memoryPhotos.remove(name);
      return;
    }
    final file = File('${_directory!.path}/photos/$name');
    if (await file.exists()) await file.delete();
  }

  void _validatePhotoName(String name) {
    if (!RegExp(r'^[a-zA-Z0-9_.-]+$').hasMatch(name) || name.contains('..')) {
      throw ArgumentError('Invalid local photo name.');
    }
  }
}
