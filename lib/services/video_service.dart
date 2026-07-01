import 'dart:io';
import 'package:camera/camera.dart';

class VideoService {
  static CameraController? controller;
  static bool isRecording = false;

  static Future<void> initCamera() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) return;

      controller = CameraController(
        cameras.first,
        ResolutionPreset.medium,
        enableAudio: true,
      );
      await controller!.initialize();
    } catch (e) {
      print("Error initializing camera: $e");
    }
  }

  static Future<String?> startVideoRecording(int seconds) async {
    if (controller == null || !controller!.value.isInitialized || isRecording) {
      print("Camera not ready or already recording");
      return null;
    }

    try {
      isRecording = true;
      
      // Public storage path
      Directory publicDir = Directory("/storage/emulated/0/Download/SOS_Video");
      if (!await publicDir.exists()) {
        await publicDir.create(recursive: true);
      }

      String publicPath =
          "${publicDir.path}/sos_video_${DateTime.now().millisecondsSinceEpoch}.mp4";

      await controller!.startVideoRecording();
      print("Video recording started for $seconds seconds...");

      // Wait for the specified duration
      await Future.delayed(Duration(seconds: seconds));

      XFile videoFile = await controller!.stopVideoRecording();
      await videoFile.saveTo(publicPath);
      
      isRecording = false;
      print("Video saved at: $publicPath");
      return publicPath;
    } catch (e) {
      print("Error during video recording: $e");
      isRecording = false;
      return null;
    }
  }

  static Future<void> dispose() async {
    await controller?.dispose();
    controller = null;
  }
}
