
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:flutter_tts/flutter_tts.dart';

const String geminiApiKey =
    String.fromEnvironment('GEMINI_API_KEY');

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
        scaffoldBackgroundColor: const Color(0xFF050B16),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF00C8FF),
        ),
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

  GenerativeModel? model;
  ChatSession? chat;

  late AnimationController animationController;

  bool listening = false;
  bool thinking = false;
  bool speaking = false;
  bool speechReady = false;

  String status = 'TAP THE CORE TO START';
  String userText = '';
  String jarvisText = 'Hello. I am JARVIS. How can I help you?';

  @override
  void initState() {
    super.initState();

    animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat(reverse: true);

    if (geminiApiKey.isNotEmpty) {
      model = GenerativeModel(
        model: 'gemini-2.0-flash',
        apiKey: geminiApiKey,
        systemInstruction: Content.system(
          'You are JARVIS, a professional personal AI assistant. '
          'Speak naturally and clearly. Reply in the same language '
          'the user uses, especially Hindi or English. '
          'Keep spoken answers clear and useful. '
          'Never claim you searched the internet unless a search '
          'was actually performed. You can explain your abilities '
          'honestly when asked.'
        ),
      );
      chat = model!.startChat();
    }

    setupTts();
  }

  Future<void> setupTts() async {
    await tts.setLanguage('en-IN');
    await tts.setSpeechRate(0.48);
    await tts.setPitch(1.0);
    await tts.setVolume(1.0);

    tts.setStartHandler(() {
      if (!mounted) return;
      setState(() {
        speaking = true;
        status = 'JARVIS IS SPEAKING';
      });
    });

    tts.setCompletionHandler(() {
      if (!mounted) return;
      setState(() {
        speaking = false;
        status = listening
            ? 'LISTENING TO YOU'
            : 'TAP THE CORE TO START';
      });
      if (listening) {
        startListening();
      }
    });

    tts.setErrorHandler((message) {
      if (!mounted) return;
      setState(() {
        speaking = false;
        status = 'VOICE ERROR: $message';
      });
    });
  }

  Future<void> initializeSpeech() async {
    try {
      speechReady = await speech.initialize(
        onStatus: (value) {
          if (!mounted) return;

          if (value == 'notListening' &&
              listening &&
              !thinking &&
              !speaking) {
            Future.delayed(
              const Duration(milliseconds: 500),
              () {
                if (mounted &&
                    listening &&
                    !thinking &&
                    !speaking) {
                  startListening();
                }
              },
            );
          }
        },
        onError: (error) {
          if (!mounted) return;
          setState(() {
            status = 'MICROPHONE ERROR: ${error.errorMsg}';
          });
        },
      );

      if (!speechReady) {
        setState(() {
          status = 'SPEECH RECOGNITION NOT AVAILABLE';
        });
      }
    } catch (e) {
      setState(() {
        status = 'MICROPHONE ERROR: $e';
      });
    }
  }

  Future<void> toggleJarvis() async {
    if (listening || thinking || speaking) {
      await stopJarvis();
    } else {
      await startJarvis();
    }
  }

  Future<void> startJarvis() async {
    if (geminiApiKey.isEmpty || chat == null) {
      setState(() {
        status = 'GEMINI API KEY IS MISSING';
        jarvisText = 'Please add the Gemini API key in GitHub Secrets.';
      });
      return;
    }

    if (!speechReady) {
      await initializeSpeech();
    }

    if (!speechReady) return;

    setState(() {
      listening = true;
      status = 'LISTENING TO YOU';
      jarvisText = 'I am listening. Speak now.';
    });

    await startListening();
  }

  Future<void> startListening() async {
    if (!listening || thinking || speaking) return;

    try {
      await speech.listen(
        onResult: (result) {
          if (!mounted) return;

          final words = result.recognizedWords.trim();

          if (words.isNotEmpty) {
            setState(() {
              userText = words;
              status = result.finalResult
                  ? 'PROCESSING'
                  : 'LISTENING TO YOU';
            });
          }

          if (result.finalResult && words.isNotEmpty) {
            handleUserMessage(words);
          }
        },
        listenFor: const Duration(seconds: 30),
        pauseFor: const Duration(seconds: 3),
        partialResults: true,
        cancelOnError: false,
        listenMode: stt.ListenMode.dictation,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        status = 'LISTENING ERROR: $e';
      });
    }
  }

  Future<void> stopJarvis() async {
    listening = false;
    thinking = false;

    await speech.stop();
    await tts.stop();

    if (!mounted) return;

    setState(() {
      speaking = false;
      status = 'JARVIS IS OFFLINE';
    });
  }

  String localAnswer(String question) {
    final q = question.toLowerCase();

    if (q.contains('time') ||
        q.contains('समय') ||
        q.contains('टाइम')) {
      final now = DateTime.now();
      final hour = now.hour % 12 == 0 ? 12 : now.hour % 12;
      final minute = now.minute.toString().padLeft(2, '0');
      final period = now.hour >= 12 ? 'PM' : 'AM';
      return 'The time is $hour:$minute $period.';
    }

    if (q.contains('date') ||
        q.contains('दिनांक') ||
        q.contains('तारीख')) {
      final now = DateTime.now();
      return 'Today is ${now.day}/${now.month}/${now.year}.';
    }

    return '';
  }

  Future<void> handleUserMessage(String message) async {
    if (!mounted || thinking) return;

    await speech.stop();

    setState(() {
      thinking = true;
      status = 'JARVIS IS THINKING';
      userText = message;
    });

    try {
      String answer = localAnswer(message);

      if (answer.isEmpty) {
        if (chat == null) {
          throw Exception('Gemini is not configured.');
        }

        final response = await chat!.sendMessage(
          Content.text(message),
        );

        answer = response.text?.trim() ?? '';

        if (answer.isEmpty) {
          answer = 'Sorry, I could not generate a response.';
        }
      }

      if (!mounted) return;

      setState(() {
        thinking = false;
        jarvisText = answer;
        status = 'JARVIS IS REPLYING';
      });

      await tts.setLanguage(
        containsHindi(answer) ? 'hi-IN' : 'en-IN',
      );
      await tts.speak(answer);
    } catch (e) {
      if (!mounted) return;

      final errorMessage = 'Sorry, I could not connect to my AI brain. '
          'Please check your internet connection and API key.';

      setState(() {
        thinking = false;
        jarvisText = errorMessage;
        status = 'AI CONNECTION ERROR';
      });

      await tts.setLanguage('en-IN');
      await tts.speak(errorMessage);

      debugPrint('JARVIS AI ERROR: $e');
    }
  }

  bool containsHindi(String text) {
    return RegExp(r'[\u0900-\u097F]').hasMatch(text);
  }

  @override
  void dispose() {
    listening = false;
    animationController.dispose();
    speech.cancel();
    tts.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final active = listening || thinking || speaking;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 24),

            const Text(
              'J.A.R.V.I.S',
              style: TextStyle(
                color: Color(0xFF00C8FF),
                fontSize: 30,
                fontWeight: FontWeight.bold,
                letterSpacing: 6,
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

            AnimatedBuilder(
              animation: animationController,
              builder: (context, child) {
                final scale =
                    1.0 + animationController.value * 0.08;

                return Transform.scale(
                  scale: active ? scale : 1.0,
                  child: GestureDetector(
                    onTap: toggleJarvis,
                    child: Container(
                      width: 220,
                      height: 220,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: const RadialGradient(
                          colors: [
                            Color(0xFF164D83),
                            Color(0xFF07182E),
                            Color(0xFF020711),
                          ],
                        ),
                        border: Border.all(
                          color: const Color(0xFF00C8FF),
                          width: 2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF00C8FF)
                                .withOpacity(active ? 0.65 : 0.25),
                            blurRadius: active ? 55 : 25,
                            spreadRadius: active ? 10 : 3,
                          ),
                        ],
                      ),
                      child: const Center(
                        child: Icon(
                          Icons.graphic_eq,
                          size: 85,
                          color: Color(0xFF8DEBFF),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),

            const SizedBox(height: 30),

            Text(
              status,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFF00C8FF),
                fontSize: 13,
                fontWeight: FontWeight.bold,
                letterSpacing: 2,
              ),
            ),

            const Spacer(),

            _messagePanel('YOU', userText),
            const SizedBox(height: 12),
            _messagePanel('JARVIS', jarvisText),

            const SizedBox(height: 20),

            Text(
              active
                  ? 'TAP THE CORE TO STOP'
                  : 'TAP THE CORE TO ACTIVATE',
              style: const TextStyle(
                color: Colors.white38,
                fontSize: 11,
                letterSpacing: 1.5,
              ),
            ),

            const SizedBox(height: 25),
          ],
        ),
      ),
    );
  }

  Widget _messagePanel(String title, String message) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(horizontal: 22),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF0C1B2D),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: const Color(0xFF164D70),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: Color(0xFF00C8FF),
              fontSize: 11,
              fontWeight: FontWeight.bold,
              letterSpacing: 2,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            message.isEmpty ? '...' : message,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}
