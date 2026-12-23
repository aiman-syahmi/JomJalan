import 'package:flutter_tts/flutter_tts.dart';

class VoiceService {
  final FlutterTts _tts = FlutterTts();
  bool _initialized = false;
  bool _isMuted = false;

  bool get isMuted => _isMuted;

  Future<void> init() async {
    if (_initialized) return;
    await _tts.setLanguage('en-MY');
    await _tts.setSpeechRate(0.5);
    await _tts.setVolume(1.0);
    await _tts.awaitSpeakCompletion(true);
    _initialized = true;
  }

  Future<bool> toggleMute() async {
    _isMuted = !_isMuted;
    if (_isMuted) {
      await _tts.stop();
    }
    return _isMuted;
  }

  String simplifyInstruction(String raw) {
    final lower = raw.toLowerCase();

    if (lower.contains('u-turn')) return 'Make a U-turn';
    if (lower.contains('roundabout')) return 'Enter the roundabout';
    if (lower.contains('sharp left')) return 'Sharp left';
    if (lower.contains('sharp right')) return 'Sharp right';
    if (lower.contains('slight left')) return 'Bear left';
    if (lower.contains('slight right')) return 'Bear right';
    if (lower.contains('turn left')) return 'Turn left';
    if (lower.contains('turn right')) return 'Turn right';
    if (lower.contains('keep left')) return 'Keep left';
    if (lower.contains('keep right')) return 'Keep right';
    if (lower.contains('take the ramp') || lower.contains('exit')) {
      return 'Take the exit';
    }
    if (lower.contains('merge')) return 'Merge ahead';
    if (lower.contains('arrive') || lower.contains('destination')) {
      return 'You have arrived';
    }
    if (lower.contains('drive') || lower.contains('continue') || lower.contains('head')) {
      return 'Go straight';
    }

    return raw
        .replaceAll(RegExp(r'\s*\(.*'), '')
        .replaceAll(RegExp(r'\s+(on|onto|toward|towards)\s+.*', caseSensitive: false), '')
        .trim();
  }

  Future<void> speak(String text) async {
    if (_isMuted) return;
    final shortText = simplifyInstruction(text);
    if (shortText.isEmpty) return;
    await init();
    await _tts.stop();
    await _tts.speak(shortText);
  }

  Future<void> alertHazard(String hazard) async {
    if (_isMuted) return;
    await init();
    await _tts.stop();
    await _tts.speak('Alert ahead: $hazard');
  }

  Future<void> stop() => _tts.stop();
}