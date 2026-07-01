import 'dart:io';
import 'package:flutter_sound/flutter_sound.dart';
import 'package:path_provider/path_provider.dart';

class AudioService {
  static FlutterSoundRecorder recorder = FlutterSoundRecorder();
  static bool isRecording = false;

  // 🎤 RECORD WITH USER TIME
  static Future<String?> startAudioRecording(int seconds) async {
    if (isRecording) {
      print("Recorder already running");
      return null;
    }

    isRecording = true;

    await recorder.openRecorder();

    // 📁 INTERNAL STORAGE
    final internalDir = await getApplicationDocumentsDirectory();
    String internalPath =
        "${internalDir.path}/sos_audio_${DateTime.now().millisecondsSinceEpoch}.aac";

    // 📁 PUBLIC STORAGE
    Directory publicDir = Directory("/storage/emulated/0/Download/SOS_Audio");

    if (!await publicDir.exists()) {
      await publicDir.create(recursive: true);
    }

    String publicPath =
        "${publicDir.path}/sos_audio_${DateTime.now().millisecondsSinceEpoch}.aac";

    // 🎤 START RECORDING
    await recorder.startRecorder(toFile: internalPath, codec: Codec.aacADTS);

    print("Recording for $seconds seconds...");

    // ⏱ USER SELECTED TIME
    await Future.delayed(Duration(seconds: seconds));

    // ⏹ STOP
    await recorder.stopRecorder();
    await recorder.closeRecorder();

    // 📄 COPY TO PUBLIC
    File internalFile = File(internalPath);
    await internalFile.copy(publicPath);

    isRecording = false;

    print("Saved at: $publicPath");

    return publicPath;
  }
}
