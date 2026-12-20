import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:flutter_tts/flutter_tts.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:android_intent_plus/android_intent.dart';

const String apiKey = String.fromEnvironment('GEMINI_API_KEY');

const String notificationChannelId = 'jarvis_voice_service';
const int notificationId = 786;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeJarvisService();
  runApp(const JarvisApp());
}

Future<void> initializeJarvisService() async {
  const AndroidNotificationChannel channel = AndroidNotificationChannel(
    notificationChannelId,
    'JARVIS Voice Assistant',
    description: 'Notification while JARVIS service is active',
    importance: Importance.low,
  );

  final notifications = FlutterLocalNotificationsPlugin();

  await notifications.initialize(
    const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    ),
  );

  await notifications
      .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>()
      ?.createNotificationChannel(channel);

  final service = FlutterBackgroundService();

  await service.configure(
    androidConfiguration: AndroidConfiguration(
      onStart: jarvisBackgroundStart,
      autoStart: false,
      isForegroundMode: true,
      notificationChannelId: notificationChannelId,
      initialNotificationTitle: 'J.A.R.V.I.S.',
      initialNotificationContent: 'Voice assistant is active',
      foregroundServiceNotificationId: notificationId,
      foregroundServiceTypes: [AndroidForegroundType.microphone],
    ),
    iosConfiguration: IosConfiguration(
      autoStart: false,
      onForeground: jarvisBackgroundStart,
    ),
  );
}

@pragma('vm:entry-point')
void jarvisBackgroundStart(ServiceInstance service) async {
  DartPluginRegistrant.ensureInitialized();

  if (service is AndroidServiceInstance) {
    service.setAsForegroundService();
    service.setForegroundNotificationInfo(
      title: 'J.A.R.V.I.S. — ACTIVE',
      content: 'JARVIS voice assistant is running',
    );
  }

  service.on('stopService').listen((event) {
    service.stopSelf();
  });
}

class JarvisApp extends StatelessWidget {
  const JarvisApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'JARVIS AI',
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF030914),
      ),
      home: const JarvisHome(),
    );
  }
}

class JarvisHome extends StatefulWidget {
  const JarvisHome({super.key});

  @override
  State<JarvisHome> createState() => _JarvisHomeState();
}

class _JarvisHomeState extends State<JarvisHome>
    with SingleTickerProviderStateMixin {
  final stt.SpeechToText speech = stt.SpeechToText();
  final FlutterTts tts = FlutterTts();

  late final AnimationController animationController;

  bool listening = false;
  bool speaking = false;
  bool initialized = false;
  bool processing = false;

  String status = 'TAP THE ORB TO START';
  String userText = '';
  String jarvisText = '';

  final FlutterBackgroundService backgroundService =
      FlutterBackgroundService();

  @override
  void initState() {
    super.initState();

    animationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    )..repeat(reverse: true);

    setupTts();
    setupSpeech();
  }

  Future<void> setupTts() async {
    await tts.setLanguage('en-IN');
    await tts.setSpeechRate(0.50);
    await tts.setVolume(1.0);
    await tts.setPitch(1.0);
    await tts.awaitSpeakCompletion(true);

    tts.setStartHandler(() {
      if (mounted) {
        setState(() => speaking = true);
      }
    });

    tts.setCompletionHandler(() {
      if (mounted) {
        setState(() => speaking = false);
      }
    });

    tts.setErrorHandler((message) {
      if (mounted) {
        setState(() => speaking = false);
      }
    });
  }

  Future<void> setupSpeech() async {
    initialized = await speech.initialize(
      onStatus: (value) {
        if (value == 'done' || value == 'notListening') {
          if (listening && !speaking && !processing) {
            Future.delayed(const Duration(milliseconds: 700), () {
              if (mounted && listening && !speech.isListening) {
                startRecognition();
              }
            });
          }
        }
      },
      onError: (error) {
        if (mounted) {
          setState(() {
            status = 'MICROPHONE ERROR';
          });
        }
      },
    );

    if (mounted) setState(() {});
  }

  Future<bool> requestMicPermissions() async {
    final mic = await Permission.microphone.request();

    if (!mic.isGranted) {
      showMessage('Please allow microphone permission.');
      return false;
    }

    await Permission.notification.request();
    return true;
  }

  Future<void> startJarvis() async {
    if (!initialized) {
      await setupSpeech();
    }

    if (!initialized) {
      showMessage('Speech recognition is not available.');
      return;
    }

    final permissionGranted = await requestMicPermissions();

    if (!permissionGranted) return;

    try {
      await backgroundService.startService();
    } catch (_) {
      // The foreground listening screen can still be tested.
    }

    if (!mounted) return;

    setState(() {
      listening = true;
      status = 'JARVIS IS LISTENING';
      jarvisText = 'I am listening.';
    });

    await speak('Hello. JARVIS is ready.');
    startRecognition();
  }

  void startRecognition() {
    if (!listening || speaking || processing || speech.isListening) {
      return;
    }

    speech.listen(
      onResult: (result) {
        if (!mounted) return;

        final words = result.recognizedWords.trim();

        if (words.isEmpty) return;

        setState(() {
          userText = words;
          status = 'HEARING YOU';
        });

        if (result.finalResult) {
          handleVoice(words);
        }
      },
      listenFor: const Duration(minutes: 2),
      pauseFor: const Duration(seconds: 5),
      partialResults: true,
      cancelOnError: false,
      listenMode: stt.ListenMode.confirmation,
    );
  }

  Future<void> handleVoice(String words) async {
    if (!listening || processing) return;

    final command = words.toLowerCase().trim();

    if (command.contains('go offline') ||
        command.contains('stop listening') ||
        command.contains('jarvis sleep') ||
        command.contains('jarvis stop')) {
      await stopJarvis();
      return;
    }

    if (command == 'jarvis' || command == 'hey jarvis') {
      await speak('Yes, I am listening.');
      return;
    }

    setState(() {
      processing = true;
      status = 'THINKING';
    });

    await speech.stop();

    try {
      if (command.contains('what time') ||
          command.contains('time is it') ||
          command.contains('current time')) {
        final now = DateTime.now();
        await speak('The time is ${now.hour} ${now.minute}.');
      } else if (command.contains('today') &&
          (command.contains('date') || command.contains('day'))) {
        final now = DateTime.now();
        await speak(
          'Today is ${now.day} ${monthName(now.month)} ${now.year}.',
        );
      } else if (await openApp(command)) {
        await speak('Opening your app.');
      } else {
        await askGemini(words);
      }
    } catch (e) {
      await speak('Sorry, something went wrong.');
    }

    if (!mounted) return;

    setState(() {
      processing = false;
      status = listening ? 'JARVIS IS LISTENING' : 'TAP THE ORB TO START';
    });

    if (listening) {
      startRecognition();
    }
  }

  String monthName(int month) {
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];

    return months[month - 1];
  }

  Future<void> askGemini(String question) async {
    if (apiKey.isEmpty) {
      await speak('My AI key is missing. Please check the app setup.');
      return;
    }

    final model = GenerativeModel(
      model: 'gemini-2.0-flash',
      apiKey: apiKey,
      systemInstruction: Content.text(
        'You are JARVIS, a helpful personal AI voice assistant. '
        'Speak naturally and briefly. '
        'Understand Hindi, Hinglish and English. '
        'Reply in the same language the user uses. '
        'Keep spoken answers simple and clear.',
      ),
    );

    final response = await model.generateContent([
      Content.text(question),
    ]);

    final answer = response.text?.trim();

    if (answer != null && answer.isNotEmpty) {
      await speak(answer);
    } else {
      await speak('I could not find an answer.');
    }
  }

  Future<bool> openApp(String command) async {
    final apps = <String, String>{
      'whatsapp': 'com.whatsapp',
      'instagram': 'com.instagram.android',
      'youtube': 'com.google.android.youtube',
      'chrome': 'com.android.chrome',
      'gmail': 'com.google.android.gm',
      'camera': 'com.android.camera',
      'settings': 'com.android.settings',
      'facebook': 'com.facebook.katana',
      'tiktok': 'com.zhiliaoapp.musically',
      'telegram': 'org.telegram.messenger',
      'maps': 'com.google.android.apps.maps',
      'play store': 'com.android.vending',
    };

    for (final entry in apps.entries) {
      if (command.contains('open ${entry.key}') ||
          command.contains('launch ${entry.key}') ||
          command == entry.key) {
        final intent = AndroidIntent(
          action: 'android.intent.action.MAIN',
          category: 'android.intent.category.LAUNCHER',
          package: entry.value,
        );

        await intent.launch();
        return true;
      }
    }

    return false;
  }

  Future<void> speak(String message) async {
    if (!mounted) return;

    await speech.stop();

    setState(() {
      jarvisText = message;
      status = 'JARVIS SPEAKING';
    });

    await tts.speak(message);
  }

  Future<void> stopJarvis() async {
    listening = false;
    processing = false;

    await speech.stop();
    await tts.stop();

    backgroundService.invoke('stopService');

    if (!mounted) return;

    setState(() {
      speaking = false;
      status = 'JARVIS OFFLINE';
      jarvisText = 'Voice assistant is offline.';
    });
  }

  void showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  void dispose() {
    listening = false;
    animationController.dispose();
    speech.stop();
    tts.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 35),

            const Text(
              'J.A.R.V.I.S.',
              style: TextStyle(
                color: Color(0xFF53CFFF),
                fontSize: 30,
                fontWeight: FontWeight.bold,
                letterSpacing: 7,
              ),
            ),

            const SizedBox(height: 8),

            const Text(
              'PERSONAL AI ASSISTANT',
              style: TextStyle(
                color: Colors.white54,
                letterSpacing: 3,
                fontSize: 10,
              ),
            ),

            const Spacer(),

            GestureDetector(
              onTap: () {
                if (listening) {
                  stopJarvis();
                } else {
                  startJarvis();
                }
              },
              child: AnimatedBuilder(
                animation: animationController,
                builder: (context, child) {
                  final scale =
                      1.0 + (animationController.value * 0.08);

                  return Transform.scale(
                    scale: listening ? scale : 1.0,
                    child: Container(
                      width: 230,
                      height: 230,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: const RadialGradient(
                          colors: [
                            Color(0xFF65E5FF),
                            Color(0xFF087DCD),
                            Color(0xFF03152E),
                          ],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF00BFFF).withOpacity(
                              listening ? 0.65 : 0.25,
                            ),
                            blurRadius: listening ? 65 : 30,
                            spreadRadius: listening ? 15 : 5,
                          ),
                        ],
                        border: Border.all(
                          color: const Color(0xFF70DFFF),
                          width: 2,
                        ),
                      ),
                      child: const Center(
                        child: Icon(
                          Icons.graphic_eq,
                          color: Colors.white,
                          size: 85,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),

            const SizedBox(height: 40),

            Text(
              status,
              style: const TextStyle(
                color: Color(0xFF53CFFF),
                fontSize: 13,
                letterSpacing: 3,
                fontWeight: FontWeight.bold,
              ),
            ),

            const Spacer(),

            Container(
              width: double.infinity,
              margin: const EdgeInsets.symmetric(horizontal: 22),
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: const Color(0xFF0A1A2D),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: const Color(0xFF16466B),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'YOU',
                    style: TextStyle(
                      color: Color(0xFF53CFFF),
                      fontSize: 11,
                      letterSpacing: 2,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    userText.isEmpty ? 'Waiting for your voice...' : userText,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'JARVIS',
                    style: TextStyle(
                      color: Color(0xFF53CFFF),
                      fontSize: 11,
                      letterSpacing: 2,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    jarvisText.isEmpty
                        ? 'Hello. Tap the orb to activate me.'
                        : jarvisText,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 25),

            const Text(
              'SAY  "HEY JARVIS"',
              style: TextStyle(
                color: Colors.white38,
                fontSize: 11,
                letterSpacing: 3,
              ),
            ),

            const SizedBox(height: 25),
          ],
        ),
      ),
    );
  }
}
