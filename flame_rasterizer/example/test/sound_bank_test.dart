// Checks the native sound bank against a fake of audioplayers' platform side.
import 'dart:io';

import 'package:flame_audio/flame_audio.dart';
import 'package:flame_rasterizer_example/commons/sound_bank.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// The players that the fake platform created and disposed, and how many
/// times it was asked to resume one.
final _created = <String>{};
final _disposed = <String>{};
var _resumes = 0;

/// Fakes audioplayers' platform channels, failing each call that [fails]
/// picks. A player is prepared as soon as it gets its source.
void _fakeAudio(bool Function(String method) fails) {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger
    ..setMockMethodCallHandler(
      const MethodChannel('xyz.luan/audioplayers.global'),
      (_) async => null,
    )
    ..setMockStreamHandler(
      const EventChannel('xyz.luan/audioplayers.global/events'),
      MockStreamHandler.inline(onListen: (_, _) {}),
    );
  final sinks = <String, MockStreamHandlerEventSink>{};
  messenger.setMockMethodCallHandler(
    const MethodChannel('xyz.luan/audioplayers'),
    (call) async {
      final id = (call.arguments as Map)['playerId'] as String;
      if (call.method == 'resume') {
        _resumes++;
      }
      if (fails(call.method)) {
        throw PlatformException(code: call.method);
      }
      switch (call.method) {
        case 'create':
          _created.add(id);
          messenger.setMockStreamHandler(
            EventChannel('xyz.luan/audioplayers/events/$id'),
            MockStreamHandler.inline(onListen: (_, sink) => sinks[id] = sink),
          );
        case 'setSourceUrl':
          sinks[id]!.success({'event': 'audio.onPrepared', 'value': true});
        case 'dispose':
          _disposed.add(id);
      }
      return null;
    },
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    _created.clear();
    _disposed.clear();
    _resumes = 0;
    // The sounds as files already cached, as audioplayers copies an asset
    // into a file before it plays it.
    final directory = Directory.systemTemp.createTempSync();
    addTearDown(() => directory.deleteSync(recursive: true));
    final file = File('${directory.path}/a.mp3')..writeAsBytesSync([0]);
    for (final path in ['a.mp3', 'b.mp3']) {
      FlameAudio.audioCache.loadedFiles[path] = file.uri;
    }
  });

  test(
    'a sound bank that fails to load releases the players it made',
    () async {
      _fakeAudio(
        (method) => method == 'setAudioContext' && _created.length == 3,
      );
      await expectLater(
        SoundBank.load({'a.mp3': 2, 'b.mp3': 1}),
        throwsA(isA<PlatformException>()),
      );
      expect(_created, hasLength(3));
      expect(_disposed, _created);
    },
  );

  test('a sound that fails to start is skipped, and its player plays the '
      'next time', () async {
    _fakeAudio((method) => method == 'resume');
    final bank = await SoundBank.load({'a.mp3': 1});
    bank.play('a.mp3');
    await pumpEventQueue();
    bank.play('a.mp3');
    await pumpEventQueue();
    expect(_resumes, 2);
    await bank.dispose();
  });
}
