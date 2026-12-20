
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:flutter_tts/flutter_tts.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:android_intent_plus/android_intent.dart';
import 'package:intl/intl.dart';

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
  final FlutterTts flutterTts = FlutterTts();

  bool speechAvailable = false;
  bool isListening = false;
  bool isSpeaking = false;
  bool isProcessing = false;
  bool conversationMode = false;

  String statusText = 'Starting JARVIS...';
  String recognizedText = '';
  String replyText = '';
  String errorText = '';

  Timer? wakeTimer;

  @override
  void initState() {
    super.initState();

    model = GenerativeModel(
      model: 'gemini-3.8-flash',
      apiKey: apiKey,
    );

    _setupTts();
    _initializeSpeech();
  }

  Future<void> _setupTts() async {
    try {
      await flutterTts.setLanguage('en-US');
      await flutterTts.setSpeechRate(0.48);
      await flutterTts.setPitch(0.95);

      flutterTts.setStartHandler(() {
        if (!mounted) return;
        setState(() {
          isSpeaking = true;
          statusText = 'JARVIS SPEAKING';
        });
      });

      flutterTts.setCompletionHandler(() {
        if (!mounted) return;

        setState(() {
          isSpeaking = false;
        });

        if (conversationMode) {
          Future.delayed(
            const Duration(milliseconds: 500),
            _continueConversation,
          );
        } else {
          _startWakeWordDetection();
        }
      });

      flutterTts.setErrorHandler((message) {
        if (!mounted) return;
        setState(() {
          isSpeaking = false;
          errorText = 'Voice error: $message';
          statusText = 'VOICE ERROR';
        });
      });
    } catch (e) {
      _showError('TTS setup failed: $e');
    }
  }

  Future<void> _initializeSpeech() async {
    try {
      speechAvailable = await speech.initialize(
        onStatus: (status) {
          if (!mounted) return;

          setState(() {
            statusText = 'Speech: $status';
            isListening = status == 'listening';
          });
        },
        onError: (error) {
          if (!mounted) return;

          setState(() {
            errorText = error.errorMsg;
            isListening = false;
            statusText = 'MICROPHONE ERROR';
          });
        },
      );

      if (!mounted) return;

      if (speechAvailable) {
        setState(() {
          statusText = 'SAY HEY JARVIS';
          errorText = '';
        });
        _startWakeWordDetection();
      } else {
        _showError(
          'Speech recognition is not available. Check microphone permission.',
        );
      }
    } catch (e) {
      _showError('Speech initialization failed: $e');
    }
  }

  Future<void> _startWakeWordDetection() async {
    if (!mounted ||
        !speechAvailable ||
        isSpeaking ||
        isProcessing ||
        conversationMode ||
        isListening) {
      return;
    }

    try {
      await speech.listen(
        listenFor: const Duration(seconds: 30),
        pauseFor: const Duration(seconds: 3),
        partialResults: true,
        onResult: (result) {
          final words = result.recognizedWords.toLowerCase();

          if (!mounted) return;

          setState(() {
            recognizedText = result.recognizedWords;
          });

          if (words.contains('hey jarvis') ||
              words.contains('jarvis')) {
            speech.stop();
            _startConversationMode();
          }
        },
      );

      if (mounted) {
        setState(() {
          statusText = 'ALWAYS LISTENING';
        });
      }
    } catch (e) {
      _showError('Wake word error: $e');
    }
  }

  Future<void> _startConversationMode() async {
    if (!mounted) return;

    conversationMode = true;
    await speech.stop();

    setState(() {
      isListening = false;
      statusText = 'JARVIS ACTIVATED';
      errorText = '';
    });

    await speak('Hello. I am listening. How can I help you?');
  }

  Future<void> _continueConversation() async {
    if (!mounted ||
        !conversationMode ||
        isSpeaking ||
        isProcessing) {
      return;
    }

    try {
      await speech.stop();

      await speech.listen(
        listenFor: const Duration(seconds: 30),
        pauseFor: const Duration(seconds: 3),
        partialResults: true,
        onResult: (result) {
          if (!mounted) return;

          setState(() {
            recognizedText = result.recognizedWords;
          });

          if (result.finalResult &&
              result.recognizedWords.trim().isNotEmpty) {
            speech.stop();
            processQuery(result.recognizedWords.trim());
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
    }
  }

  Future<void> startListening() async {
    if (!speechAvailable) {
      await _initializeSpeech();
      return;
    }

    conversationMode = true;
    await speech.stop();

    try {
      await speech.listen(
        listenFor: const Duration(seconds: 30),
        pauseFor: const Duration(seconds: 3),
        partialResults: true,
        onResult: (result) {
          if (!mounted) return;

          setState(() {
            recognizedText = result.recognizedWords;
          });

          if (result.finalResult &&
              result.recognizedWords.trim().isNotEmpty) {
            speech.stop();
            processQuery(result.recognizedWords.trim());
          }
        },
      );

      if (mounted) {
        setState(() {
          statusText = 'LISTENING TO YOU';
          errorText = '';
        });
      }
    } catch (e) {
      _showError('Could not start microphone: $e');
    }
  }

  Future<void> processQuery(String query) async {
    if (!mounted || isProcessing) return;

    setState(() {
      isProcessing = true;
      recognizedText = query;
      statusText = 'THINKING...';
      errorText = '';
    });

    try {
      final lower = query.toLowerCase().trim();

      if (lower.contains('what time') ||
          lower == 'time' ||
          lower.contains('current time')) {
        final time = DateFormat('hh:mm a').format(DateTime.now());
        await speak('The current time is $time.');
      } else if (lower.contains('what date') ||
          lower.contains('today date') ||
          lower.contains('today\'s date')) {
        final date = DateFormat('EEEE, d MMMM yyyy')
            .format(DateTime.now());
        await speak('Today is $date.');
      } else if (lower.startsWith('open ')) {
        final appName = query.substring(5).trim();
        await openApp(appName);
      } else if (lower.contains('stop listening')) {
        conversationMode = false;
        await speak('Okay. I will stop listening.');
      } else if (lower.contains('stop conversation')) {
        conversationMode = false;
        await speak('Conversation mode stopped.');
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
          if (!isSpeaking && !isListening) {
            statusText = conversationMode
                ? 'READY TO LISTEN'
                : 'SAY HEY JARVIS';
          }
        });
      }
    }
  }

  Future<void> askGemini(String query) async {
    if (apiKey.isEmpty) {
      await speak(
        'Gemini API key is missing. Please check GitHub Actions secret.',
      );
      if (mounted) {
        setState(() {
          errorText = 'GEMINI_API_KEY is missing.';
          statusText = 'API KEY ERROR';
        });
      }
      return;
    }

    try {
      final response = await model.generateContent([
        Content.text(
          'You are JARVIS, a helpful personal AI assistant. '
          'Answer naturally and clearly. '
          'The user may speak Hindi or English. '
          'Reply in the same language as the user. '
          'Keep spoken answers short unless more detail is requested. '
          'User says: $query',
        ),
      ]);

      final answer = response.text?.trim();

      if (answer == null || answer.isEmpty) {
        await speak('I could not get an answer. Please try again.');
        return;
      }

      if (mounted) {
        setState(() {
          replyText = answer;
          statusText = 'JARVIS REPLIED';
        });
      }

      await speak(answer);
    } catch (e) {
      _showError('Gemini error: $e');
      await speak(
        'Sorry, I could not connect to my AI brain. Please check your internet connection.',
      );
    }
  }

  Future<void> speak(String text) async {
    if (!mounted) return;

    try {
      await speech.stop();

      setState(() {
        isListening = false;
        isSpeaking = true;
        replyText = text;
        statusText = 'JARVIS SPEAKING';
      });

      await flutterTts.stop();
      await flutterTts.speak(text);
    } catch (e) {
      _showError('Speaking error: $e');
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

    String? packageName = packages[name];

    if (packageName == null) {
      await speak('I do not know the app $appName yet.');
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
      final storeUrl = Uri.parse(
        'https://play.google.com/store/apps/details?id=$packageName',
      );

      await speak('I could not open $appName. I will try its Play Store page.');

      try {
        await launchUrl(
          storeUrl,
          mode: LaunchMode.externalApplication,
        );
      } catch (_) {
        _showError('Could not open $appName: $e');
      }
    }
  }

  Future<void> _handleTimerCommand(int seconds) async {
    if (seconds <= 0) {
      await speak('Please tell me a valid timer duration.');
      return;
    }

    wakeTimer?.cancel();

    await speak('Timer started.');

    wakeTimer = Timer(Duration(seconds: seconds), () async {
      if (!mounted) return;
      await speak('Your timer is finished.');
    });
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
    wakeTimer?.cancel();
    speech.stop();

    if (mounted) {
      setState(() {
        isListening = false;
        isSpeaking = false;
        statusText = 'SAY HEY JARVIS';
      });
    }
  }

  @override
  void dispose() {
    wakeTimer?.cancel();
    speech.stop();
    flutterTts.stop();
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
                const SizedBox(height: 22),

                const Text(
                  'J.A.R.V.I.S.',
                  style: TextStyle(
                    color: Colors.cyanAccent,
                    fontSize: 30,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 7,
                  ),
                ),

                const SizedBox(height: 6),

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
                  size: const Size(250, 250),
                  painter: ReactorPainter(
                    active: isListening || isSpeaking || isProcessing,
                  ),
                  child: SizedBox(
                    width: 250,
                    height: 250,
                    child: Center(
                      child: GestureDetector(
                        onTap: () {
                          if (isListening || isSpeaking) {
                            _stopConversation();
                          } else {
                            startListening();
                          }
                        },
                        child: Container(
                          width: 115,
                          height: 115,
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
                                blurRadius: 28,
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

                const SizedBox(height: 28),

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

                const SizedBox(height: 12),

                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Text(
                    recognizedText.isEmpty
                        ? 'Your voice will appear here'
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
                  padding: const EdgeInsets.symmetric(horizontal: 24),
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
                    padding: const EdgeInsets.symmetric(horizontal: 24),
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

                const SizedBox(height: 28),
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

    final color = active
        ? Colors.cyanAccent
        : Colors.blueAccent;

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


  
