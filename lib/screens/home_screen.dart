import 'package:flutter/material.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_phone_direct_caller/flutter_phone_direct_caller.dart';
import 'package:flutter/services.dart';
import 'dart:async';
import 'dart:math';
import 'contact_screen.dart';
import '../models/contact_model.dart';
import '../models/sos_history_model.dart';
import 'history_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import '../services/audio_service.dart';
import '../services/video_service.dart';
import 'package:android_intent_plus/android_intent.dart';
import 'package:flutter_sound/flutter_sound.dart';
import 'package:flutter_background_messenger/flutter_background_messenger.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:camera/camera.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  StreamSubscription? _sensorSub;
  double lastX = 0, lastY = 0, lastZ = 0;

  int recordingSeconds = 5; 
  bool isAudioRecording = false;
  String audioStatusText = "";

  int videoRecordingSeconds = 10;
  bool isVideoRecording = false;
  String videoStatusText = "";

  bool isCountingDown = false;
  int countdown = 5;
  Timer? countdownTimer;

  late stt.SpeechToText speech;
  bool isListening = false;

  String helpCommand = "help";
  String smsCommand = "sms";
  String callCommand = "call";
  String lastHeardWord = "";

  bool showSettings = false;
  bool isTapCountdownEnabled = true;
  bool isShakeCountdownEnabled = false;
  bool isShakeSmsMode = true;

  List<SOSHistory> sosHistoryList = [];
  List<EmergencyContact> emergencyContacts = [
    EmergencyContact(number: "8754932144"),
  ];

  Future<void> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      isShakeSmsMode = prefs.getBool("isShakeSmsMode") ?? true;
      isTapCountdownEnabled = prefs.getBool("isTapCountdownEnabled") ?? true;
      isShakeCountdownEnabled = prefs.getBool("isShakeCountdownEnabled") ?? false;
      recordingSeconds = prefs.getInt("recordingSeconds") ?? 5;
      videoRecordingSeconds = prefs.getInt("videoRecordingSeconds") ?? 10;
    });
  }

  Future<void> startRecordingWithUI() async {
    setState(() {
      isAudioRecording = true;
      audioStatusText = "🎤 Audio recording started...";
    });
    await AudioService.startAudioRecording(recordingSeconds);
    setState(() {
      audioStatusText = "✅ Audio recording completed";
    });
    await Future.delayed(const Duration(seconds: 2));
    setState(() {
      isAudioRecording = false;
      audioStatusText = "";
    });
  }

  Future<void> startVideoRecordingWithUI() async {
    setState(() {
      isVideoRecording = true;
      videoStatusText = "📹 Video recording...";
    });
    
    await VideoService.startVideoRecording(videoRecordingSeconds);
    
    setState(() {
      videoStatusText = "✅ Video saved";
    });
    
    await Future.delayed(const Duration(seconds: 2));
    setState(() {
      isVideoRecording = false;
      videoStatusText = "";
    });
  }

  Future<void> saveSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool("isShakeSmsMode", isShakeSmsMode);
    await prefs.setBool("isTapCountdownEnabled", isTapCountdownEnabled);
    await prefs.setBool("isShakeCountdownEnabled", isShakeCountdownEnabled);
    await prefs.setInt("recordingSeconds", recordingSeconds);
    await prefs.setInt("videoRecordingSeconds", videoRecordingSeconds);
  }

  Future<void> saveContacts() async {
    final prefs = await SharedPreferences.getInstance();
    List<String> contactList = emergencyContacts.map((c) => "${c.number}|${c.isPrimary}").toList();
    await prefs.setStringList("contacts", contactList);
  }

  Future<void> saveHistory() async {
    final prefs = await SharedPreferences.getInstance();
    List<String> historyList = sosHistoryList.map((h) => "${h.action}|${h.location}|${h.time.toIso8601String()}").toList();
    await prefs.setStringList("sos_history", historyList);
  }

  Future<void> loadHistory() async {
    final prefs = await SharedPreferences.getInstance();
    List<String>? savedHistory = prefs.getStringList("sos_history");
    if (savedHistory != null) {
      sosHistoryList = savedHistory.map((h) {
        List<String> parts = h.split("|");
        return SOSHistory(action: parts[0], location: parts[1], time: DateTime.parse(parts[2]));
      }).toList();
    }
  }

  Future<void> loadContacts() async {
    final prefs = await SharedPreferences.getInstance();
    List<String>? savedContacts = prefs.getStringList("contacts");
    if (savedContacts != null) {
      emergencyContacts = savedContacts.map((c) {
        List<String> parts = c.split("|");
        return EmergencyContact(number: parts[0], isPrimary: parts.length > 1 ? parts[1] == "true" : false);
      }).toList();
    }
  }

  static const sideButtonChannel = MethodChannel('com.example.sos/side_button');

  @override
  void initState() {
    super.initState();
    speech = stt.SpeechToText();
    loadSettings();
    loadContacts();
    loadHistory();
    _controller = AnimationController(vsync: this, duration: const Duration(seconds: 1))..repeat(reverse: true);
    
    // Listen for Side Button Trigger from Android
    sideButtonChannel.setMethodCallHandler((call) async {
      if (call.method == "triggerSOS") {
        if (isShakeSmsMode) {
          sendSmsToAll();
        } else {
          callAllContacts();
        }
        startVideoRecordingWithUI();
        startRecordingWithUI();
      }
    });

    VideoService.initCamera().then((_) {
      if (mounted) setState(() {});
    });

    _sensorSub = accelerometerEvents.listen((event) {
      double delta = sqrt(pow(event.x - lastX, 2) + pow(event.y - lastY, 2) + pow(event.z - lastZ, 2));
      if (delta > 15) {
        if (isShakeCountdownEnabled) {
          startCountdown(fromShake: true);
        } else {
          // 🚀 PRIORITY: Send alerts first
          if (isShakeSmsMode) {
            sendSmsToAll();
          } else {
            callAllContacts();
          }
          // 🎥 Background: Start recordings
          startVideoRecordingWithUI();
          startRecordingWithUI();
        }
      }
      lastX = event.x; lastY = event.y; lastZ = event.z;
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _sensorSub?.cancel();
    VideoService.dispose();
    super.dispose();
  }

  void startCountdown({bool fromShake = true}) {
    if (isCountingDown || isSOSInProgress) return;
    setState(() {
      isCountingDown = true;
      countdown = 5;
    });
    countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      setState(() {
        countdown--;
      });
      if (countdown == 0) {
        timer.cancel();
        setState(() {
          isCountingDown = false;
        });
        
        // Decide action based on mode and source
        bool shouldSms = fromShake ? isShakeSmsMode : !isShakeSmsMode;
        
        if (shouldSms) {
          sendSmsToAll();
        } else {
          callAllContacts();
        }
        // Background recordings
        startVideoRecordingWithUI();
        startRecordingWithUI();
      }
    });
  }

  bool isSOSInProgress = false;

  Future<void> sendSmsToAll() async {
    if (isSOSInProgress) return;
    isSOSInProgress = true;

    // Show feedback to user
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text("🚨 SOS Triggered! Sending Alerts..."),
        backgroundColor: Colors.red,
        duration: Duration(seconds: 3),
      ),
    );

    if (emergencyContacts.isEmpty) {
      print("No emergency contacts saved.");
      isSOSInProgress = false;
      return;
    }
    
    // Request permissions
    LocationPermission locPermission = await Geolocator.checkPermission();
    if (locPermission == LocationPermission.denied) {
      locPermission = await Geolocator.requestPermission();
    }
    
    if (!await Permission.sms.isGranted) {
      await Permission.sms.request();
    }

    final messenger = FlutterBackgroundMessenger();
    
    String mapLink = "Location not available";
    try {
      Position pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.best,
        timeLimit: const Duration(seconds: 12),
      );
      mapLink = "https://www.google.com/maps?q=${pos.latitude},${pos.longitude}";
    } catch (e) {
      print("Could not get current location: $e");
      try {
        Position? lastPos = await Geolocator.getLastKnownPosition();
        if (lastPos != null) {
          mapLink = "Last known location: https://www.google.com/maps?q=${lastPos.latitude},${lastPos.longitude}";
        }
      } catch (_) {}
    }

    String msg = "🚨 EMERGENCY! I need help.\n$mapLink";

    for (var contact in emergencyContacts) {
      try {
        // Sanitize number: remove spaces, dashes, etc.
        String cleanNumber = contact.number.replaceAll(RegExp(r'[^0-9+]'), '');
        
        // Auto-add +91 if it's a 10-digit Indian number
        if (cleanNumber.length == 10 && !cleanNumber.startsWith('+')) {
          cleanNumber = "+91$cleanNumber";
        }

        if (cleanNumber.isEmpty) continue;

        print("Sending SMS to: $cleanNumber");
        // Simplified message without emojis to avoid carrier filtering
        String simpleMsg = "EMERGENCY! I need help. My location: $mapLink";
        
        final success = await messenger.sendSMS(phoneNumber: cleanNumber, message: simpleMsg);
        print("SMS to $cleanNumber success: $success");
      } catch (e) {
        print("Error sending to ${contact.number}: $e");
      }
    }

    sosHistoryList.add(SOSHistory(action: "SMS", location: mapLink, time: DateTime.now()));
    saveHistory();

    // Re-enable SOS triggers after 10 seconds
    Future.delayed(const Duration(seconds: 10), () {
      isSOSInProgress = false;
    });
  }

  Future<void> callAllContacts() async {
    if (isSOSInProgress) return;
    isSOSInProgress = true;

    if (emergencyContacts.isEmpty) {
      isSOSInProgress = false;
      return;
    }
    
    EmergencyContact primary = emergencyContacts.firstWhere((c) => c.isPrimary, orElse: () => emergencyContacts.first);
    String cleanNumber = primary.number.replaceAll(RegExp(r'[^0-9+]'), '');
    
    print("Calling primary contact: $cleanNumber");
    await FlutterPhoneDirectCaller.callNumber(cleanNumber);

    sosHistoryList.add(SOSHistory(action: "CALL", location: cleanNumber, time: DateTime.now()));
    saveHistory();

    Future.delayed(const Duration(seconds: 10), () {
      isSOSInProgress = false;
    });
  }

  void startVoiceListening() async {
    if (await speech.initialize()) {
      setState(() {
        isListening = true;
        lastHeardWord = "Listening...";
      });
      speech.listen(
        listenFor: const Duration(seconds: 5),
        onResult: (result) {
          setState(() {
            lastHeardWord = result.recognizedWords;
          });
          String words = result.recognizedWords.toLowerCase();
          if (words.contains(helpCommand) || words.contains(smsCommand)) {
            // 🚀 PRIORITY: Fire all actions in parallel
            sendSmsToAll();
            startVideoRecordingWithUI();
            startRecordingWithUI();
          } else if (words.contains(callCommand)) {
            // 🚀 PRIORITY: Fire all actions in parallel
            callAllContacts();
            startVideoRecordingWithUI();
            startRecordingWithUI();
          }
        },
      );
      Future.delayed(const Duration(seconds: 5), () {
        speech.stop();
        setState(() {
          isListening = false;
          lastHeardWord = "";
        });
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text("Emergency SOS Alert System"),
        backgroundColor: Colors.red,
        actions: [
          IconButton(
            icon: const Icon(Icons.contact_phone),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ContactScreen(contacts: emergencyContacts, saveContacts: saveContacts))),
          ),
        ],
      ),
      body: Stack(
        children: [
          // 📹 Hidden Camera Preview for background recording
          if (isVideoRecording && VideoService.controller != null && VideoService.controller!.value.isInitialized)
            Positioned(
              top: 0, left: 0,
              child: SizedBox(
                width: 10, height: 10,
                child: Opacity(opacity: 0.1, child: CameraPreview(VideoService.controller!)),
              ),
            ),

          Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Image.asset(
                  'assets/logo.png',
                  width: 150,
                  height: 150,
                ),
                const SizedBox(height: 30),
                ScaleTransition(
                  scale: Tween(begin: 0.9, end: 1.1).animate(_controller),
                  child: GestureDetector(
                    onTap: () {
                      if (isTapCountdownEnabled) {
                        startCountdown(fromShake: false);
                      } else {
                        // Tap action is opposite of Shake action
                        if (isShakeSmsMode) {
                          callAllContacts(); // Mode A: Tap is Call
                        } else {
                          sendSmsToAll();    // Mode B: Tap is SMS
                        }
                        startVideoRecordingWithUI();
                        startRecordingWithUI();
                      }
                    },
                    child: Container(
                      width: 220,
                      height: 90,
                      decoration: BoxDecoration(
                        color: Colors.red,
                        borderRadius: BorderRadius.circular(15),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.red.withOpacity(0.5),
                            blurRadius: 15,
                            spreadRadius: 5,
                          ),
                        ],
                      ),
                      child: const Center(
                        child: Text(
                          "EMERGENCY",
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 28,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          
          if (audioStatusText.isNotEmpty || videoStatusText.isNotEmpty)
            Positioned(
              bottom: 20, left: 20,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(12)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isAudioRecording || isVideoRecording)
                      const Padding(
                        padding: EdgeInsets.only(right: 10),
                        child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)),
                      ),
                    Text(audioStatusText.isNotEmpty ? audioStatusText : videoStatusText, style: const TextStyle(color: Colors.white, fontSize: 14)),
                  ],
                ),
              ),
            ),

          if (isListening && lastHeardWord.isNotEmpty)
            Positioned(
              bottom: 170,
              right: 85,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.7),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.green, width: 1),
                ),
                child: Text(
                  lastHeardWord,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),

          Positioned(
            bottom: 160, right: 20,
            child: FloatingActionButton(backgroundColor: Colors.green, onPressed: startVoiceListening, child: Icon(isListening ? Icons.mic : Icons.mic_none)),
          ),
          
          if (isCountingDown)
            Container(
              color: Colors.black54,
              child: Center(
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text("Sending SOS in $countdown", style: const TextStyle(fontSize: 22)),
                        const SizedBox(height: 20),
                        ElevatedButton(onPressed: () { countdownTimer?.cancel(); setState(() => isCountingDown = false); }, child: const Text("Cancel")),
                      ],
                    ),
                  ),
                ),
              ),
            ),

          Positioned(
            bottom: 80, right: 20,
            child: FloatingActionButton(backgroundColor: Colors.blue, onPressed: () => setState(() => showSettings = true), child: const Icon(Icons.settings)),
          ),

          if (showSettings)
            Container(
              color: Colors.black54,
              child: Center(
                child: Card(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text("Safety Settings", style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 20),
                          _buildSectionTitle("Recording Settings"),
                          _buildSettingCard(ListTile(
                            title: const Text("Audio Duration"),
                            trailing: DropdownButton<int>(
                              value: recordingSeconds,
                              items: [5, 10, 30, 60].map((v) => DropdownMenuItem(value: v, child: Text(v == 60 ? "1 min" : "$v sec"))).toList(),
                              onChanged: (v) { setState(() => recordingSeconds = v!); saveSettings(); },
                            ),
                          )),
                          _buildSettingCard(ListTile(
                            title: const Text("Video Duration"),
                            trailing: DropdownButton<int>(
                              value: videoRecordingSeconds,
                              items: [5, 10, 60, 120, 300, 600].map((v) {
                                String label = v < 60 ? "$v sec" : "${v ~/ 60} min";
                                return DropdownMenuItem(value: v, child: Text(label));
                              }).toList(),
                              onChanged: (v) {
                                setState(() => videoRecordingSeconds = v!);
                                saveSettings();
                              },
                            ),
                          )),
                          const SizedBox(height: 20),
                          _buildSectionTitle("Timer Settings"),
                          _buildSettingCard(CheckboxListTile(title: const Text("Tap Countdown"), value: isTapCountdownEnabled, onChanged: (v) { setState(() => isTapCountdownEnabled = v!); saveSettings(); })),
                          _buildSettingCard(CheckboxListTile(title: const Text("Shake Countdown"), value: isShakeCountdownEnabled, onChanged: (v) { setState(() => isShakeCountdownEnabled = v!); saveSettings(); })),
                          const SizedBox(height: 20),
                          _buildSectionTitle("Voice Commands"),
                          _buildSettingCard(Padding(
                            padding: const EdgeInsets.all(10),
                            child: Column(
                              children: [
                                TextField(decoration: const InputDecoration(labelText: "Help"), controller: TextEditingController(text: helpCommand), onChanged: (v) => helpCommand = v.toLowerCase()),
                                TextField(decoration: const InputDecoration(labelText: "SMS"), controller: TextEditingController(text: smsCommand), onChanged: (v) => smsCommand = v.toLowerCase()),
                                TextField(decoration: const InputDecoration(labelText: "Call"), controller: TextEditingController(text: callCommand), onChanged: (v) => callCommand = v.toLowerCase()),
                              ],
                            ),
                          )),
                          const SizedBox(height: 20),
                          _buildSectionTitle("Trigger Mode"),
                          _buildSettingCard(RadioListTile<bool>(title: const Text("Mode A (Shake:SMS, Tap:Call)"), value: true, groupValue: isShakeSmsMode, onChanged: (v) { setState(() => isShakeSmsMode = v!); saveSettings(); })),
                          _buildSettingCard(RadioListTile<bool>(title: const Text("Mode B (Shake:Call, Tap:SMS)"), value: false, groupValue: isShakeSmsMode, onChanged: (v) { setState(() => isShakeSmsMode = v!); saveSettings(); })),
                          const SizedBox(height: 20),
                          _buildSectionTitle("App Data"),
                          _buildSettingCard(ListTile(leading: const Icon(Icons.history, color: Colors.red), title: const Text("SOS History"), onTap: () { setState(() => showSettings = false); Navigator.push(context, MaterialPageRoute(builder: (_) => HistoryScreen(historyList: sosHistoryList, saveHistory: saveHistory))); })),
                          const SizedBox(height: 20),
                          ElevatedButton(onPressed: () => setState(() => showSettings = false), child: const Text("Close")),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Align(alignment: Alignment.centerLeft, child: Padding(padding: const EdgeInsets.only(bottom: 8.0), child: Text(title, style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.redAccent))));
  }

  Widget _buildSettingCard(Widget child) {
    return Card(elevation: 2, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)), child: child);
  }
}
