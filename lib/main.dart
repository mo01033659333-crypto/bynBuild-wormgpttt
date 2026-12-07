import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

void main() => runApp(const SmartAIApp());

class SmartAIApp extends StatelessWidget {
  const SmartAIApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Worm GBT',
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFFD62828)),
        scaffoldBackgroundColor: const Color(0xFFF7F6FA),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFFF7F6FA),
          centerTitle: false,
        ),
      ),
      home: const ChatPage(),
    );
  }
}

class WormMarkPainter extends CustomPainter {
  const WormMarkPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFD62828)
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.105
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final center = Offset(size.width / 2, size.height / 2);
    final radiusX = size.width * 0.31;
    final radiusY = size.height * 0.19;
    for (var i = 0; i < 3; i++) {
      final angle = i * 1.0471975512;
      final path = Path();
      for (var step = 0; step <= 100; step++) {
        final t = step / 100 * 2 * 3.141592653589793;
        final x = radiusX * 1.0 * math.cos(t) * math.cos(angle) - radiusY * math.sin(t) * math.sin(angle);
        final y = radiusX * 1.0 * math.cos(t) * math.sin(angle) + radiusY * math.sin(t) * math.cos(angle);
        final point = center + Offset(x, y);
        if (step == 0) { path.moveTo(point.dx, point.dy); } else { path.lineTo(point.dx, point.dy); }
      }
      path.close();
      canvas.drawPath(path, paint);
    }
    canvas.drawCircle(center, size.width * 0.075, Paint()..color = const Color(0xFFD62828));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class ChatMessage {
  final String text;
  final bool isUser;
  ChatMessage(this.text, this.isUser);
}

class ChatPage extends StatefulWidget {
  const ChatPage({super.key});
  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  static const _storage = FlutterSecureStorage();
  static const _model = 'gpt-4o-mini';
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final List<ChatMessage> _messages = [];
  bool _loading = false;
  String? _apiKey;

  @override
  void initState() {
    super.initState();
    _loadKey();
  }

  Future<void> _loadKey() async {
    final key = await _storage.read(key: 'openai_api_key');
    if (mounted) setState(() => _apiKey = key);
  }

  Future<void> _configureKey() async {
    final controller = TextEditingController(text: _apiKey ?? '');
    final result = await showDialog<String>(
      context: context,
      builder: (context) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('إعداد مفتاح الذكاء الاصطناعي'),
          content: TextField(
            controller: controller,
            obscureText: true,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'مفتاح OpenAI API',
              hintText: 'الصق المفتاح هنا',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, controller.text.trim()),
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
    if (result == null) return;
    if (result.isEmpty) {
      await _storage.delete(key: 'openai_api_key');
      if (mounted) setState(() => _apiKey = null);
      return;
    }
    await _storage.write(key: 'openai_api_key', value: result);
    if (mounted) {
      setState(() => _apiKey = result);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم حفظ المفتاح على هذا الجهاز')),
      );
    }
  }

  Future<void> _send() async {
    final question = _input.text.trim();
    if (question.isEmpty || _loading) return;
    if (_apiKey == null || _apiKey!.isEmpty) {
      await _configureKey();
      if (_apiKey == null || _apiKey!.isEmpty) return;
    }

    setState(() {
      _messages.add(ChatMessage(question, true));
      _input.clear();
      _loading = true;
    });
    _scrollToBottom();

    try {
      final history = _messages.take(_messages.length - 1).toList();
      final input = <Map<String, String>>[
        {
          'role': 'system',
          'content': 'أنت مساعد ذكي ومفيد. أجب باللغة العربية ما لم يطلب المستخدم لغة أخرى. كن واضحاً ودقيقاً، واذكر عندما لا تعرف الإجابة.'
        },
        ...history.map((m) => {
          'role': m.isUser ? 'user' : 'assistant',
          'content': m.text,
        }),
        {'role': 'user', 'content': question},
      ];

      final response = await http.post(
        Uri.parse('https://api.openai.com/v1/chat/completions'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $_apiKey',
        },
        body: jsonEncode({
          'model': _model,
          'messages': input,
          'temperature': 0.7,
        }),
      ).timeout(const Duration(seconds: 60));

      if (response.statusCode == 200) {
        final data = jsonDecode(utf8.decode(response.bodyBytes));
        final answer = data['choices']?[0]?['message']?['content']?.toString().trim();
        if (answer == null || answer.isEmpty) {
          throw Exception('وصل رد غير مفهوم من الخدمة.');
        }
        if (mounted) setState(() => _messages.add(ChatMessage(answer, false)));
      } else {
        String message = 'تعذر الاتصال بالخدمة (${response.statusCode}).';
        try {
          final data = jsonDecode(response.body);
          message = data['error']?['message']?.toString() ?? message;
        } catch (_) {}
        throw Exception(message);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _messages.add(ChatMessage(
          'حصلت مشكلة: ${e.toString().replaceFirst('Exception: ', '')}\nتأكد من الإنترنت وصحة المفتاح وتفعيل رصيد API.',
          false,
        )));
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
        _scrollToBottom();
      }
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _clearChat() {
    if (_loading) return;
    setState(() => _messages.clear());
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Row(
            children: [
              CircleAvatar(
                radius: 19,
                backgroundColor: Color(0xFFFFE8E8),
                child: CustomPaint(size: Size(25, 25), painter: WormMarkPainter()),
              ),
              SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Worm GBT', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
                  Text('مساعدك الذكي', style: TextStyle(fontSize: 11, color: Colors.grey)),
                ],
              ),
            ],
          ),
          actions: [
            IconButton(
              tooltip: 'مفتاح API',
              onPressed: _configureKey,
              icon: const Icon(Icons.key_outlined),
            ),
            IconButton(
              tooltip: 'محادثة جديدة',
              onPressed: _clearChat,
              icon: const Icon(Icons.delete_outline),
            ),
          ],
        ),
        body: Column(
          children: [
            Expanded(
              child: _messages.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(28),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.auto_awesome, size: 58, color: Theme.of(context).colorScheme.primary),
                            const SizedBox(height: 16),
                            const Text('أهلاً بك! كيف أقدر أساعدك؟',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold)),
                            const SizedBox(height: 8),
                            const Text('اسأل عن أي موضوع، واكتب سؤالك في الأسفل.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Colors.black54)),
                          ],
                        ),
                      ),
                    )
                  : ListView.builder(
                      controller: _scroll,
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 18),
                      itemCount: _messages.length + (_loading ? 1 : 0),
                      itemBuilder: (context, index) {
                        if (index == _messages.length) {
                          return const Align(
                            alignment: Alignment.centerRight,
                            child: Padding(
                              padding: EdgeInsets.all(12),
                              child: Row(mainAxisSize: MainAxisSize.min, children: [
                                SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                                SizedBox(width: 9),
                                Text('جاري التفكير...', style: TextStyle(color: Colors.black54)),
                              ]),
                            ),
                          );
                        }
                        final msg = _messages[index];
                        return Align(
                          alignment: msg.isUser ? Alignment.centerLeft : Alignment.centerRight,
                          child: Container(
                            constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * .84),
                            margin: const EdgeInsets.symmetric(vertical: 6),
                            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
                            decoration: BoxDecoration(
                              color: msg.isUser ? const Color(0xFFD62828) : Colors.white,
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: SelectableText(
                              msg.text,
                              style: TextStyle(
                                height: 1.5,
                                color: msg.isUser ? Colors.white : const Color(0xFF25232A),
                                fontSize: 15,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
            SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 9, 12, 10),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(top: BorderSide(color: Color(0xFFEAE8EF))),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _input,
                        minLines: 1,
                        maxLines: 5,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _send(),
                        decoration: InputDecoration(
                          hintText: 'اكتب سؤالك هنا...',
                          filled: true,
                          fillColor: const Color(0xFFF4F2F7),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      height: 48,
                      width: 48,
                      child: FilledButton(
                        onPressed: _loading ? null : _send,
                        style: FilledButton.styleFrom(
                          padding: EdgeInsets.zero,
                          shape: const CircleBorder(),
                        ),
                        child: const Icon(Icons.send_rounded),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
