import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'classic_game.dart';
import 'lobby_session.dart';

enum _Cue { tick, explosion }

/// How often the holder's phone ticks, buzzes and pulses with [remaining]
/// time on the fuse.
Duration tickInterval(Duration remaining) => Duration(
        milliseconds: switch (remaining.inMilliseconds) {
      > 10000 => 1000,
      > 4000 => 525,
      _ => 240,
    });

class BombFeedback {
  BombFeedback(this._session) {
    _session.addListener(update);
  }

  final LobbySession _session;
  ClassicState? _previous;
  Timer? _tickTimer;
  bool _foreground = true;
  bool _awake = false;
  bool _soundAllowed = false;
  bool _explosionPending = false;
  bool _tickQueued = false;
  int _soundRevision = 0;
  Future<void> _audio = Future.value();
  AudioPlayer? _player;
  _Cue? _loadedCue;

  bool get _mobile => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  void setForeground(bool foreground) {
    _foreground = foreground;
    update();
  }

  void update() {
    final game = _session.game;
    final previous = _previous;
    _previous = game;
    final awake = _foreground && _session.gameOpen;
    _setAwake(awake);

    final soundAllowed = awake && _session.soundEnabled;
    final holding = awake && _session.localBombTime != null;
    if ((_soundAllowed && !soundAllowed) || (_tickTimer != null && !holding)) {
      _stopAudio();
    }
    _soundAllowed = soundAllowed;

    final player = _session.localPlayer;
    if (!_session.gameOpen) {
      _explosionPending = false;
    } else if (player != null &&
        game != null &&
        previous != null &&
        game.eliminated.contains(player) &&
        !game.forfeited.contains(player) &&
        !previous.eliminated.contains(player)) {
      _explosionPending = true;
    }
    if (awake && _explosionPending) {
      _explosionPending = false;
      if (soundAllowed) _play(_Cue.explosion, 1);
      if (_session.vibrationEnabled) _effect(HapticFeedback.heavyImpact);
    }

    if (!holding || (!soundAllowed && !_session.vibrationEnabled)) {
      _tickTimer?.cancel();
      _tickTimer = null;
    } else if (_tickTimer == null) {
      _tick();
    }
  }

  void _tick() {
    _tickTimer = null;
    final remaining = _session.localBombTime;
    if (remaining == null) return;
    final (volume, haptic) = switch (remaining.inMilliseconds) {
      > 10000 => (0.35, HapticFeedback.lightImpact),
      > 4000 => (0.60, HapticFeedback.mediumImpact),
      _ => (0.90, HapticFeedback.mediumImpact),
    };
    if (_soundAllowed) _play(_Cue.tick, volume);
    if (_session.vibrationEnabled) _effect(haptic);
    _tickTimer = Timer(tickInterval(remaining), _tick);
  }

  void _setAwake(bool awake) {
    if (_awake == awake) return;
    _awake = awake;
    if (_mobile) _effect(() => WakelockPlus.toggle(enable: awake));
  }

  void _play(_Cue cue, double volume) {
    if (!_mobile || (cue == _Cue.tick && _tickQueued)) return;
    if (cue == _Cue.tick) _tickQueued = true;
    final revision = _soundRevision;
    _audio = _audio.then((_) => _runEffect(() async {
          try {
            if (revision != _soundRevision) return;
            final player = _player ??= AudioPlayer();
            if (_loadedCue != cue) {
              await player.setReleaseMode(ReleaseMode.stop);
              await player.setSource(AssetSource('audio/${cue.name}.wav'));
              _loadedCue = cue;
            }
            await player.setVolume(volume);
            if (revision == _soundRevision) await player.resume();
          } finally {
            if (cue == _Cue.tick) _tickQueued = false;
          }
        }));
  }

  void _stopAudio() {
    _soundRevision++;
    _audio = _audio.then((_) => _runEffect(() async {
          await _player?.stop();
        }));
  }

  void _effect(Future<void> Function() effect) => unawaited(_runEffect(effect));

  Future<void> _runEffect(Future<void> Function() effect) async {
    try {
      await effect();
    } on Exception catch (error) {
      debugPrint('Bomb feedback: $error');
    }
  }

  void dispose() {
    _session.removeListener(update);
    _tickTimer?.cancel();
    _setAwake(false);
    _stopAudio();
    unawaited(_audio.then((_) => _runEffect(() async {
          await _player?.dispose();
        })));
  }
}
