import 'dart:async';
import 'package:record/record.dart';

class SpeechService {
  final AudioRecorder _recorder = AudioRecorder();
  bool _isInitialized = false;
  bool _isListening = false;

  bool get isListening => _isListening;
  bool get isInitialized => _isInitialized;

  /// Initialize speech recognition. Returns true if available.
  Future<bool> initialize() async {
    _isInitialized = await _recorder.hasPermission();
    return _isInitialized;
  }

  /// Start recording audio into a file buffer.
  Future<void> startListening() async {
    if (!_isInitialized) {
      final available = await initialize();
      if (!available) return;
    }

    if (_isListening) return;
    _isListening = true;

    try {
      await _recorder.start(
        const RecordConfig(
          encoder: AudioEncoder.opus,
          bitRate: 128000,
          sampleRate: 44100,
          numChannels: 1,
        ),
        path: '', // On web, empty path triggers blob generation
      );
    } catch (e) {
      print('Record Start Error: $e');
      _isListening = false;
    }
  }

  /// Stop listening and return the recorded file path (or Blob URL).
  Future<String?> stopListening() async {
    _isListening = false;
    try {
      final path = await _recorder.stop();
      return path;
    } catch (e) {
      print('Record Stop Error: $e');
      return null;
    }
  }

  /// Cancel listening.
  Future<void> cancel() async {
    _isListening = false;
    await _recorder.stop();
  }
}
