
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:flutter_tts/flutter_tts.dart';
import 'package:intl/intl.dart';
import 'package:android_intent_plus/android_intent.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const JarvisApp());
}

class JarvisApp extends StatelessWidget {
  const JarvisApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'JARVIS AI',
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF020914),
        colorScheme: const ColorScheme.dark(
          primary: Colors.cyanAccent,
        ),
      ),
      home: const JarvisScreen(),
    );
  }
}

class JarvisScreen extends StatefulWidget {
  const JarvisScreen({super.key});

  @override
  State<JarvisScreen> createState() => _JarvisScreenState();
}

class _JarvisScreenState extends State<JarvisScreen> {
  final String apiKey =
      const String.fromEnvironment('GEMINI_API_KEY');

  late GenerativeModel model;

  final stt.SpeechToText speech = stt.SpeechToText();
  final FlutterTts tts = FlutterTts();

  bool speechAvailable = false;
  bool isListening = false;
  bool isSpeaking = false;
  bool isProcessing = false;
  bool conversationMode = false;
  bool wakeMode = true;

  String statusText = 'STARTING JARVIS...';
  String recognizedText = '';
  String replyText = '';
  String errorText = '';
  String speechLocale = 'en-IN';

  Timer? restartTimer;
  Timer? commandResultTimer;

  @override
  void initState() {
    super.initState();

    model = GenerativeModel(
      model: 'gemini-3.5-flash-lite',
      apiKey: apiKey,
    );

    _initializeTts();
    _initializeSpeech();
  }

  Future<void> _initializeTts() async {
    try {
      await tts.setLanguage('en-IN');
       await tts.setSpeechRate(0.50);
        await tts.setVolume(1.0);
         await tts.setPitch(1.0);
          await tts.awaitSpeakCompletion(true);
      tts.setStartHandler(() {
        if (!mounted) return;

        setState(() {
          isSpeaking = true;
          statusText = 'JARVIS SPEAKING';
        });
      });

      tts.setCompletionHandler(() {
        if (!mounted) return;

        setState(() {
          isSpeaking = false;
        });

        _scheduleListening();
      });

      tts.setErrorHandler((message) {
        if (!mounted) return;

        setState(() {
          isSpeaking = false;
          errorText = 'Voice output error: $message';
          statusText = 'VOICE ERROR';
        });

        _scheduleListening();
      });
    } catch (e) {
      _showError('TTS error: $e');
    }
  }

  Future<void> _initializeSpeech() async {
    try {
      speechAvailable = await speech.initialize(
        onStatus: (status) {
          if (!mounted) return;

          setState(() {
            isListening = status == 'listening';
          });

          if (status == 'done' || status == 'notListening') {
            _scheduleListening();
          }
        },
        onError: (error) {
          if (!mounted) return;

          setState(() {
            isListening = false;
            errorText = error.errorMsg;
          });

          if (commandResultTimer?.isActive != true) {
            _scheduleListening();
          }
        },
      );

      if (!mounted) return;

      if (speechAvailable) {
        setState(() {
          statusText = 'WAKE WORD READY';
          errorText = '';
        });

        _startWakeWordDetection();
      } else {
        _showError(
          'Speech recognition unavailable. Check microphone permission.',
        );
      }
    } catch (e) {
      _showError('Microphone initialization failed: $e');
    }
  }

  void _scheduleListening() {
    restartTimer?.cancel();

    restartTimer = Timer(
      const Duration(milliseconds: 900),
      () {
        if (!mounted ||
            !speechAvailable ||
            isSpeaking ||
            isProcessing ||
            isListening ||
            commandResultTimer?.isActive == true) {
          return;
        }

        if (conversationMode) {
          _startCommandListening();
        } else if (wakeMode) {
          _startWakeWordDetection();
        }
      },
    );
  }

  Future<void> _startWakeWordDetection() async {
    if (!mounted ||
        !speechAvailable ||
        isListening ||
        isSpeaking ||
        isProcessing ||
        conversationMode ||
        !wakeMode) {
      return;
    }

    try {
      await speech.listen(
        localeId: 'en-IN',
        listenFor: const Duration(seconds: 30),
        pauseFor: const Duration(seconds: 3),
        partialResults: true,
        cancelOnError: false,
        onResult: (result) {
          if (!mounted) return;

          final words = result.recognizedWords.toLowerCase();

          setState(() {
            recognizedText = result.recognizedWords;
          });

          if (words.contains('hey jarvis') ||
              words.contains('jarvis')) {
            restartTimer?.cancel();
            speech.stop();
            _activateJarvis();
          }
        },
      );

      if (mounted) {
        setState(() {
          statusText = 'ALWAYS LISTENING';
          errorText = '';
        });
      }
    } catch (e) {
      _showError('Wake word error: $e');
      _scheduleListening();
    }
  }

  Future<void> _activateJarvis() async {
    if (!mounted || conversationMode) return;

    conversationMode = true;
    commandResultTimer?.cancel();

    await speech.stop();

    setState(() {
      statusText = 'JARVIS ACTIVATED';
      errorText = '';
    });

    await speak('Hello. I am listening. How can I help you?');
  }

  Future<void> _startCommandListening() async {
    if (!mounted ||
        !speechAvailable ||
        isListening ||
        isSpeaking ||
        isProcessing ||
        !conversationMode) {
      return;
    }

    try {
      await speech.listen(
        localeId: speechLocale,
        listenFor: const Duration(seconds: 35),
        pauseFor: const Duration(seconds: 4),
        partialResults: true,
        cancelOnError: false,
        onResult: (result) {
          if (!mounted) return;

          final words = result.recognizedWords.trim();

          if (words.isEmpty) return;

          setState(() {
            recognizedText = words;
          });

          commandResultTimer?.cancel();

          if (result.finalResult) {
            restartTimer?.cancel();
            commandResultTimer = null;
            speech.stop();
            processQuery(words);
          } else {
            commandResultTimer = Timer(
              const Duration(milliseconds: 1600),
              () async {
                if (!mounted ||
                    !conversationMode ||
                    isProcessing) {
                  return;
                }

                commandResultTimer = null;
                restartTimer?.cancel();

                await speech.stop();

                if (mounted && conversationMode) {
                  processQuery(words);
                }
              },
            );
          }
        },
      );

      if (mounted) {
        setState(() {
          statusText = 'LISTENING TO YOU';
        });
      }
    } catch (e) {
      _showError('Listening error: $e');
      _scheduleListening();
    }
  }

  Future<void> startListening() async {
    restartTimer?.cancel();
    commandResultTimer?.cancel();

    if (!speechAvailable) {
      await _initializeSpeech();
      return;
    }

    conversationMode = true;
    wakeMode = true;

    await speech.stop();

    if (mounted) {
      setState(() {
        errorText = '';
        statusText = 'LISTENING TO YOU';
      });
    }

    await _startCommandListening();
  }

  bool _looksLikeHindi(String text) {
    return RegExp(r'[\u0900-\u097F]').hasMatch(text) ||
        text.contains('aaj') ||
        text.contains('kya') ||
        text.contains('hai') ||
        text.contains('batao') ||
        text.contains('kitne') ||
        text.contains('samay') ||
        text.contains('tarikh');
  }

  Future<void> processQuery(String query) async {
    if (!mounted || isProcessing) return;

    commandResultTimer?.cancel();
    restartTimer?.cancel();

    setState(() {
      isProcessing = true;
      recognizedText = query;
      statusText = 'THINKING...';
      errorText = '';
    });

    final lower = query.toLowerCase().trim();
    final hindi = _looksLikeHindi(lower);

    try {
      if (_isDateQuery(lower)) {
        final date = DateFormat(
          'EEEE, d MMMM yyyy',
          'en',
        ).format(DateTime.now());

        await speak(
          hindi ? 'Aaj ki tareekh $date hai.' : 'Today is $date.',
          forceHindi: hindi,
        );
      } else if (_isTimeQuery(lower)) {
        final time = DateFormat(
          'hh:mm a',
        ).format(DateTime.now());

        await speak(
          hindi
              ? 'Abhi samay $time hai.'
              : 'The current time is $time.',
          forceHindi: hindi,
        );
      } else if (lower.contains('stop listening') ||
          lower.contains('goodbye jarvis') ||
          lower.contains('jarvis stop')) {
        conversationMode = false;
        await speak('Okay. I will stop listening.');
      } else if (lower.startsWith('open ')) {
        final appName = query.substring(5).trim();
        await openApp(appName);
      } else if (lower.contains('switch to hindi')) {
        speechLocale = 'hi-IN';
        await speak('Hindi voice recognition selected.');
      } else if (lower.contains('switch to english')) {
        speechLocale = 'en-IN';
        await speak('English voice recognition selected.');
      } else {
        await askGemini(query);
      }
    } catch (e) {
      _showError('Command error: $e');
      await speak('Sorry, something went wrong.');
    } finally {
      if (mounted) {
        setState(() {
          isProcessing = false;
        });

        _scheduleListening();
      }
    }
  }

  bool _isDateQuery(String text) {
    final words = [
      'date',
      'today',
      'what day',
      'aaj ki date',
      'aaj date',
      'aaj ka din',
      'aaj kya tarikh',
      'aaj ki tarikh',
      'tarikh kya',
      'आज की तारीख',
      'आज तारीख',
      'आज कौन सा दिन',
      'आज कौनसी तारीख',
      'आज क्या तारीख',
    ];

    return words.any((word) => text.contains(word));
  }

  bool _isTimeQuery(String text) {
    final words = [
      'what time',
      'current time',
      'time now',
      'tell me the time',
      'samay kya',
      'kitne baje',
      'abhi time',
      'अभी कितना बजा',
      'कितने बजे',
      'समय क्या',
      'अभी टाइम',
    ];

    return words.any((word) => text.contains(word));
  }

  Future<void> askGemini(String query) async {
    if (apiKey.isEmpty) {
      _showError('Gemini API key is missing.');
      await speak('My AI key is missing. Please check the setup.');
      return;
    }

    try {
      final hindi = _looksLikeHindi(query.toLowerCase());

      final prompt = '''
You are JARVIS, a personal voice assistant.
Understand both Hindi and English.
Reply in the same language the user uses.
If the user speaks Hindi in English letters, reply in Hindi.
Keep spoken answers short and natural.
Do not claim to perform actions you cannot perform.

User: $query
''';

      final response = await model.generateContent([
        Content.text(prompt),
      ]);

      final answer = response.text?.trim();

      if (answer == null || answer.isEmpty) {
        _showError('Gemini returned an empty answer.');
        await speak('I could not find an answer. Please try again.');
        return;
      }

      if (mounted) {
        setState(() {
          replyText = answer;
          statusText = 'JARVIS REPLIED';
        });
      }

      await speak(answer, forceHindi: hindi);
    } catch (e) {
      final error = e.toString();

      if (error.contains('503') ||
          error.contains('UNAVAILABLE')) {
        _showError('Gemini server is busy. Please try again shortly.');
        await speak('My AI server is busy. Please try again in a moment.');
      } else {
        _showError('Gemini error: $error');
        await speak('I cannot connect to my AI brain right now.');
      }
    }
  }

  Future<void> speak(
    String text, {
    bool forceHindi = false,
  }) async {
    if (!mounted) return;

    try {
      await speech.stop();

      final hindi = forceHindi ||
          RegExp(r'[\u0900-\u097F]').hasMatch(text);

      await tts.setLanguage(hindi ? 'hi-IN' : 'en-IN');

      setState(() {
        isListening = false;
        isSpeaking = true;
        replyText = text;
        statusText = 'JARVIS SPEAKING';
      });

      await tts.stop();
      await tts.speak(text);
    } catch (e) {
      _showError('Speaking error: $e');
      _scheduleListening();
    }
  }

  Future<void> openApp(String appName) async {
    final name = appName.toLowerCase().trim();

    final Map<String, String> packages = {
      'whatsapp': 'com.whatsapp',
      'instagram': 'com.instagram.android',
      'youtube': 'com.google.android.youtube',
      'chrome': 'com.android.chrome',
      'gmail': 'com.google.android.gm',
      'camera': 'com.android.camera2',
      'settings': 'com.android.settings',
      'facebook': 'com.facebook.katana',
      'tiktok': 'com.zhiliaoapp.musically',
      'telegram': 'org.telegram.messenger',
      'maps': 'com.google.android.apps.maps',
      'play store': 'com.android.vending',
    };

    final packageName = packages[name];

    if (packageName == null) {
      await speak('I do not know the app $appName.');
      return;
    }

    try {
      final intent = AndroidIntent(
        action: 'android.intent.action.MAIN',
        category: 'android.intent.category.LAUNCHER',
        package: packageName,
      );

      await intent.launch();
      await speak('Opening $appName.');
    } catch (e) {
      _showError('Could not open $appName: $e');
      await speak('I could not open $appName.');
    }
  }

  void _showError(String message) {
    if (!mounted) return;

    setState(() {
      errorText = message;
      statusText = 'ERROR';
    });
  }

  void _stopConversation() {
    conversationMode = false;
    wakeMode = false;

    restartTimer?.cancel();
    commandResultTimer?.cancel();

    speech.stop();
    tts.stop();

    if (mounted) {
      setState(() {
        isListening = false;
        isSpeaking = false;
        isProcessing = false;
        statusText = 'STOPPED';
      });
    }
  }

  @override
  void dispose() {
    restartTimer?.cancel();
    commandResultTimer?.cancel();
    speech.stop();
    tts.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          const Positioned.fill(
            child: CustomPaint(
              painter: CircuitPatternPainter(),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                const SizedBox(height: 25),
                const Text(
                  'J.A.R.V.I.S.',
                  style: TextStyle(
                    color: Colors.cyanAccent,
                    fontSize: 32,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 7,
                  ),
                ),
                const SizedBox(height: 5),
                const Text(
                  'PERSONAL AI ASSISTANT',
                  style: TextStyle(
                    color: Colors.white54,
                    fontSize: 11,
                    letterSpacing: 3,
                  ),
                ),
                const Spacer(),
                CustomPaint(
                  size: const Size(260, 260),
                  painter: ReactorPainter(
                    active: isListening || isSpeaking || isProcessing,
                  ),
                  child: SizedBox(
                    width: 260,
                    height: 260,
                    child: Center(
                      child: GestureDetector(
                        onTap: startListening,
                        child: Container(
                          width: 120,
                          height: 120,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: const Color(0xFF06334B),
                            border: Border.all(
                              color: Colors.cyanAccent,
                              width: 3,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.cyanAccent.withOpacity(0.4),
                                blurRadius: 30,
                                spreadRadius: 5,
                              ),
                            ],
                          ),
                          child: Icon(
                            isListening
                                ? Icons.mic
                                : isSpeaking
                                    ? Icons.volume_up
                                    : Icons.power_settings_new,
                            color: Colors.cyanAccent,
                            size: 48,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 25),
                Text(
                  statusText,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.cyanAccent,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 2,
                  ),
                ),
                const SizedBox(height: 14),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 22),
                  child: Text(
                    recognizedText.isEmpty
                        ? 'Say Hey Jarvis'
                        : 'YOU: $recognizedText',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 14,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 22),
                  child: Text(
                    replyText.isEmpty
                        ? 'JARVIS is ready'
                        : 'JARVIS: $replyText',
                    textAlign: TextAlign.center,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.cyanAccent,
                      fontSize: 14,
                    ),
                  ),
                ),
                if (errorText.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 22),
                    child: Text(
                      errorText,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.redAccent,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
                const Spacer(),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: startListening,
                          icon: const Icon(Icons.mic),
                          label: const Text('TALK'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.cyanAccent,
                            side: const BorderSide(
                              color: Colors.cyanAccent,
                            ),
                            padding: const EdgeInsets.symmetric(
                              vertical: 14,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _stopConversation,
                          icon: const Icon(Icons.stop),
                          label: const Text('STOP'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.redAccent,
                            side: const BorderSide(
                              color: Colors.redAccent,
                            ),
                            padding: const EdgeInsets.symmetric(
                              vertical: 14,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 25),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class CircuitPatternPainter extends CustomPainter {
  const CircuitPatternPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.cyanAccent.withOpacity(0.08)
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;

    for (double x = 0; x < size.width; x += 35) {
      for (double y = 0; y < size.height; y += 45) {
        canvas.drawCircle(Offset(x, y), 2, paint);

        final path = Path()
          ..moveTo(x, y)
          ..lineTo(x + 15, y)
          ..lineTo(x + 15, y + 15);

        canvas.drawPath(path, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class ReactorPainter extends CustomPainter {
  final bool active;

  ReactorPainter({required this.active});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 12;

    final color = active ? Colors.cyanAccent : Colors.blueAccent;

    final glow = Paint()
      ..color = color.withOpacity(0.12)
      ..maskFilter = const MaskFilter.blur(
        BlurStyle.normal,
        18,
      );

    canvas.drawCircle(center, radius, glow);

    final circlePaint = Paint()
      ..color = color.withOpacity(0.25)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    canvas.drawCircle(center, radius, circlePaint);
    canvas.drawCircle(center, radius - 12, circlePaint);

    final segmentPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;

    for (int i = 0; i < 12; i++) {
      final start = i * 30.0;

      canvas.drawArc(
        Rect.fromCircle(
          center: center,
          radius: radius - 23,
        ),
        start * 3.1415926535 / 180,
        15 * 3.1415926535 / 180,
        false,
        segmentPaint,
      );
    }

    final innerPaint = Paint()
      ..color = color.withOpacity(0.4)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;

    canvas.drawCircle(center, radius - 38, innerPaint);
  }

  @override
  bool shouldRepaint(covariant ReactorPainter oldDelegate) {
    return oldDelegate.active != active;
  }
}
