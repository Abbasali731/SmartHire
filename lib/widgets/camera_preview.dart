import 'dart:async';
import 'dart:js_interop';
import 'dart:ui_web' as ui_web;
import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

class CameraPreview extends StatefulWidget {
  const CameraPreview({super.key});

  @override
  State<CameraPreview> createState() => _CameraPreviewState();
}

class _CameraPreviewState extends State<CameraPreview> {
  static const String _viewType = 'webcam-view';
  static bool _isRegistered = false;
  bool _hasPermission = false;
  bool _isLoading = true;
  String? _error;
  web.HTMLVideoElement? _videoElement;
  web.MediaStream? _mediaStream;

  @override
  void initState() {
    super.initState();
    _initCamera();
  }

  Future<void> _initCamera() async {
    try {
      // Request camera access
      final stream = await web.window.navigator.mediaDevices
          .getUserMedia(
            web.MediaStreamConstraints(
              video: true.toJS,
              audio: false.toJS,
            ),
          )
          .toDart;

      _mediaStream = stream;

      // Create video element
      final videoElement = web.document.createElement('video') as web.HTMLVideoElement;
      videoElement.srcObject = stream;
      videoElement.autoplay = true;
      videoElement.setAttribute('playsinline', 'true');
      videoElement.style.width = '100%';
      videoElement.style.height = '100%';
      videoElement.style.objectFit = 'cover';
      videoElement.style.borderRadius = '20px';
      videoElement.style.transform = 'scaleX(-1)'; // Mirror effect
      videoElement.muted = true;

      _videoElement = videoElement;

      // Register the platform view factory (only once)
      if (!_isRegistered) {
        ui_web.platformViewRegistry.registerViewFactory(
          _viewType,
          (int viewId) => videoElement,
        );
        _isRegistered = true;
      }

      if (mounted) {
        setState(() {
          _hasPermission = true;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _error = 'Camera access denied or not available';
        });
      }
    }
  }

  @override
  void dispose() {
    // Stop all tracks when widget is disposed
    if (_mediaStream != null) {
      final tracks = _mediaStream!.getTracks().toDart;
      for (final track in tracks) {
        track.stop();
      }
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Container(
        decoration: BoxDecoration(
          color: const Color(0xFF2C3E50),
          borderRadius: BorderRadius.circular(20),
        ),
        child: const Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(color: Colors.white54),
              SizedBox(height: 16),
              Text(
                'Starting camera...',
                style: TextStyle(color: Colors.white54, fontSize: 14),
              ),
            ],
          ),
        ),
      );
    }

    if (_error != null || !_hasPermission) {
      return Container(
        decoration: BoxDecoration(
          color: const Color(0xFF2C3E50),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.videocam_off, size: 48, color: Colors.white.withValues(alpha: 0.4)),
              const SizedBox(height: 12),
              Text(
                _error ?? 'Camera not available',
                style: TextStyle(color: Colors.white.withValues(alpha: 0.5), fontSize: 14),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: () {
                  setState(() {
                    _isLoading = true;
                    _error = null;
                  });
                  _initCamera();
                },
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('Retry'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white24,
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: const HtmlElementView(viewType: _viewType),
    );
  }
}
