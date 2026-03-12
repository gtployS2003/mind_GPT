import 'package:collection/collection.dart';

import '../services/api/chat_api.dart';
import 'package:chatbot_example/services/ai/ai_service.dart';
import 'package:chatbot_example/models/message_model.dart';
import 'package:flutter/material.dart';
import 'package:markdown_widget/markdown_widget.dart';
import '../theme/app_theme.dart';
import '../services/config/prompts.dart';
import 'package:chatbot_example/services/ai/prompt_router.dart';
import 'package:chatbot_example/services/api/risk_api.dart';
import 'package:chatbot_example/services/api/api_client.dart';
import 'package:chatbot_example/services/lookup_service.dart';
import 'package:chatbot_example/services/ai/screening_orchestrator.dart';
import 'package:chatbot_example/services/api/summary_api.dart';
import 'package:chatbot_example/services/api/referral_api.dart';
import 'package:chatbot_example/widgets/summary_card.dart';
import 'package:chatbot_example/services/ai/summary_orchestrator.dart';
import 'package:chatbot_example/services/api/health_center_api.dart'; // ถ้ามี
import 'package:chatbot_example/services/api/insight_api.dart';

enum AiModel { gpt, claude, gemini, deepseek }

class ModelConfig {
  final String name;
  final String asset; // path รูปโลโก้
  ModelConfig(this.name, this.asset);
}

final Map<AiModel, ModelConfig> kModels = {
  AiModel.gpt: ModelConfig('GPT', 'assets/images/openai.jpg'),
  AiModel.claude: ModelConfig('Claude', 'assets/images/claude.png'),
  AiModel.gemini: ModelConfig('Gemini', 'assets/images/gemini.png'),
  AiModel.deepseek: ModelConfig('DeepSeek', 'assets/images/deepseek.png'),
};

LlmTarget targetFrom(AiModel m) {
  switch (m) {
    case AiModel.gpt:
      return const LlmTarget(AiProvider.openai, 'gpt-4o-mini');
    case AiModel.claude:
      return const LlmTarget(AiProvider.anthropic, 'claude-sonnet-4-20250514');
    case AiModel.gemini:
      return const LlmTarget(AiProvider.gemini, 'gemini-2.0-flash');
    case AiModel.deepseek:
      return const LlmTarget(AiProvider.deepseek, 'deepseek-chat');
  }
}

class ChatScreen extends StatefulWidget {
  static const routeName = '/chat-screen';
  final String token;
  final String? conversationId; // ถ้ามีห้องอยู่แล้ว
  final int userId;
  const ChatScreen({
    super.key,
    required this.token,
    required this.userId, // ✅ เพิ่มตรงนี้
    this.conversationId,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> with TickerProviderStateMixin {
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final List<Message> _messages = [];
  final AiService _aiService = AiService();
  AiModel _selected = AiModel.gpt;
  bool _isLoading = false;
  late AnimationController _animationController;
  late ChatApi _chatApi;
  String? _conversationId;
  bool _firstSeeded = false;
  final RiskApi _riskApi = RiskApi();
  final LookupService _lookup = LookupService();
  late final ScreeningOrchestrator _orchestrator;
  bool _chatLocked = false;
  late final SummaryOrchestrator _summaryOrchestrator;
  final SummaryApi _summaryApi = SummaryApi(ApiClient.I); // raw endpoint ใหม่
  final ReferralApi _referralApi = ReferralApi(
    ApiClient.I,
  ); // ใช้สร้าง referral
  late final InsightApi _insightApi;

  String _briefTranscript({int limit = 10}) {
    final start = _messages.length > limit ? _messages.length - limit : 0;
    final tail = _messages.sublist(start);
    return tail
        .map((m) => '${m.isUser ? "user" : "assistant"}: ${m.text}')
        .join('\n');
  }

  Future<void> _onQuickReply(String id) async {
    // ลบ bubble quick replies ล่าสุดออก (option)
    if (_messages.isNotEmpty &&
        _messages.last.kind == ChatContentKind.quickReplies) {
      setState(() {
        _messages.removeLast();
      });
    }

    if (id == 'SHOW_SUMMARY') {
      // ใส่ข้อความผู้ใช้ “ดูเลย”
      setState(() {
        _messages.add(Message.text(text: 'ดูเลย', isUser: true));
      });
      await _showSummaryCard();
    } else {
      // LATER: ทำอะไรต่อก็ได้ เช่น ปิดต่อ
    }
  }

  Future<void> _showSummaryCard() async {
    setState(() {
      _isLoading = true;
      _messages.add(
        Message.text(text: 'กำลังสรุปผลให้รอสักครู่...', isUser: false),
      );
    });

    try {
      // สร้าง transcript ย่อ; หรือส่ง null ก็ได้
      final dialogText = _briefTranscript(limit: 30);

      final vm = await _summaryOrchestrator.buildForUser(
        userId: widget.userId,
        dialogText: dialogText,
        autoCreateReferral: true, // ให้สร้าง referral ไว้ก่อน
      );

      // ----- บันทึก Insight ลง PG -----
      try {
        final insight = Map<String, dynamic>.from(vm['insight'] ?? {});
        final decision = Map<String, dynamic>.from(vm['decision'] ?? {});
        final explain = Map<String, dynamic>.from(vm['explanations'] ?? {});
        final lastIds = Map<String, dynamic>.from(
          vm['lastAssessmentIds'] ?? {},
        );

        // 1) เลือกข้อความสรุป: insight.text -> insight.summary -> explanations.overview
        final String insightText =
            (insight['text'] ?? insight['summary'] ?? explain['overview'] ?? '')
                .toString()
                .trim();

        // 2) categories
        final List<String> categories = (insight['categories'] is List)
            ? (insight['categories'] as List).map((e) => e.toString()).toList()
            : const <String>[];

        // 3) referral flag
        final bool referralFlag = decision['shouldRefer'] == true;

        // 4) assessmentId: ใช้ vm['assessmentId'] ถ้ามี; ถ้าไม่มีลองหยิบตัวท้ายจาก lastAssessmentIds
        int? assessmentId;
        if (vm['assessmentId'] is int) {
          assessmentId = vm['assessmentId'] as int;
        } else {
          // เอาค่า int ตัวแรกที่หาได้ (TWOQ/PHQ9/GAD7/...)
          for (final v in lastIds.values) {
            if (v is int) {
              assessmentId = v;
              break;
            }
          }
        }

        if (insightText.isNotEmpty) {
          await _insightApi.createInsight(
            userId: widget.userId,
            assessmentId: assessmentId,
            insightText: insightText,
            categories: categories,
            referralFlag: referralFlag,
          );
        } else {
          debugPrint('save insight skipped: empty insightText');
        }
      } catch (e, st) {
        debugPrint('save insight error: $e\n$st');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('บันทึก Insight ไม่สำเร็จ: $e')),
          );
        }
      }

      // เอา “กำลังสรุป…” ออก แล้วใส่การ์ดสรุป
      setState(() {
        if (_messages.isNotEmpty &&
            !_messages.last.isUser &&
            _messages.last.text.contains('กำลังสรุปผล')) {
          _messages.removeLast();
        }
        _messages.add(
          Message.summary(
            payload: {
              'scores': vm['scores'],
              'scoreNarratives': vm['scoreNarratives'],
              'explanations': vm['explanations'],
              'insight': vm['insight'],
              'decision': vm['decision'],
              'referralId': vm['referralId'],
            },
          ),
        );

        // ล็อก/ปลดล็อกช่องพิมพ์ตามกฎ
        final decision = Map<String, dynamic>.from(vm['decision'] ?? {});
        final shouldRefer = decision['shouldRefer'] == true;
        final allowChatbot = decision['allowChatbot'] == true;
        _chatLocked = shouldRefer || !allowChatbot;
        _isLoading = false;
      });
      _scrollToBottom();
    } catch (e) {
      setState(() {
        if (_messages.isNotEmpty &&
            !_messages.last.isUser &&
            _messages.last.text.contains('กำลังสรุปผล')) {
          _messages.removeLast();
        }
        _messages.add(
          Message.text(
            text: 'ขออภัย สรุปผลไม่สำเร็จ ลองใหม่อีกครั้งได้เลย',
            isUser: false,
          ),
        );
        _isLoading = false;
      });
    }
  }

  Future<void> _emitAssistant(String text) async {
    final newText = text.trim();

    // กันส่งซ้ำ: ถ้าข้อความล่าสุดจากผู้ช่วยเหมือนเดิมเป๊ะ ให้ข้าม
    if (_messages.isNotEmpty &&
        !_messages.last.isUser &&
        _messages.last.text.trim() == newText) {
      return;
    }

    setState(() {
      _messages.add(
        Message(text: newText, isUser: false, timestamp: DateTime.now()),
      );
    });

    await _chatApi.appendMessage(
      conversationId: _conversationId!,
      role: "assistant",
      content: newText,
    );

    _scrollToBottom();
  }

  Future<void> _ensureConversation() async {
    if (_conversationId != null) return;
    final conv = await _chatApi.createConversation(
      title: "New Chat",
      model: _selected.name,
    );
    if (!mounted) return;
    setState(() => _conversationId = conv['_id']);
  }

  @override
  void initState() {
    // TODO: implement initState
    super.initState();
    ApiClient.I.setToken(widget.token);

    _insightApi = InsightApi(ApiClient.I);
    _animationController = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: 300),
    )..repeat();

    _aiService.setTarget(targetFrom(_selected));
    // (ถ้าต้องการ default prompt ประจำห้อง)
    _aiService.setSystemPrompt(Prompts.counselorTh);

    _orchestrator = ScreeningOrchestrator(
      ai: _aiService,
      lookup: _lookup,
      twoQEq1Policy: 'PHQ9',
    );
    _summaryOrchestrator = SummaryOrchestrator(
      _summaryApi,
      _aiService,
      referralApi: _referralApi, // ให้ orchestrator auto-create referral ได้
    );

    _chatApi = ChatApi(widget.token);
    ApiClient.I.setToken(widget.token);
    _conversationId = widget.conversationId;

    Future.microtask(() async {
      if (_conversationId == null || _conversationId!.isEmpty) {
        final conv = await _chatApi.createConversation(
          title: "New Chat",
          model: _selected.name,
        );
        if (!mounted) return;
        setState(() => _conversationId = conv['_id'] as String);
      }
      await _loadMessages();

      await _seedFirstMessageIfNeeded();
    });

    //_messages.add(
    //Message(
    //text: "สวัสดีวันนี้เป็นอย่างไรบ้าง",
    //isUser: false,
    //timestamp: DateTime.now(),
    //),
    //);
  }

  @override
  void dispose() {
    // TODO: implement dispose
    _animationController.dispose();
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _createConversationIfNeeded() async {
    if (_conversationId != null) return;
    final conv = await _chatApi.createConversation(
      title: "New Chat",
      model: _selected.name,
    );
    setState(() {
      _conversationId = conv['_id']; // id จาก backend
    });
    await _loadMessages();
  }

  Future<void> _loadMessages() async {
    if (_conversationId == null || _conversationId!.isEmpty) return;
    try {
      final items = await _chatApi.listMessages(_conversationId!);
      setState(() {
        _messages
          ..clear()
          ..addAll(
            items.map(
              (e) => Message(
                text: e['content'] as String,
                isUser: e['role'] == 'user',
                timestamp:
                    DateTime.tryParse(e['createdAt']?.toString() ?? '') ??
                    DateTime.now(),
              ),
            ),
          );
      });
      _scrollToBottom();
    } catch (e) {
      debugPrint('listMessages error: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('โหลดข้อความไม่สำเร็จ: $e')));
    }
  }

  Future<void> _seedFirstMessageIfNeeded() async {
    // ไม่ทำซ้ำ, ต้องมีห้องแล้ว, ถ้ามีข้อความอยู่แล้วก็ไม่ต้อง seed
    if (_firstSeeded || _conversationId == null || _conversationId!.isEmpty)
      return;
    if (_messages.isNotEmpty) {
      _firstSeeded = true;
      return;
    }

    try {
      // ถ้า backend รองรับ /api/risk/status โดยอาศัย JWT ก็เรียกแบบนี้ได้เลย
      final status = await _riskApi
          .fetchStatus(); // ใช้ JWT จาก ApiClient.I แล้ว
      // ถ้าจำเป็นต้องระบุ userId จริง ๆ:
      // final status = await _riskApi.fetchStatus(userId: currentUserId);
      // หมายเหตุ: ในเวอร์ชันใช้ /status (ไม่มีพารามิเตอร์) ให้แก้ RiskApi ให้ยิง /api/risk/status แล้วไม่ต้องส่ง userId ก็ได้

      final String firstMsg = status.needsAssessment
          ? 'ก่อนเริ่มคุยกัน อยากให้ลองทำแบบประเมินสั้น ๆ เพื่อเช็คสภาพใจในช่วงนี้นะ พร้อมไหมให้ฉันช่วยแนะนำแบบที่เหมาะกับคุณ? 😊'
          : 'สวัสดี! วันนี้เป็นยังไงบ้าง เล่าเรื่องที่เจอมาให้ฟังหน่อยได้ไหม 😊';

      // 1) เพิ่มลง UI ก่อน
      setState(() {
        _messages.add(
          Message(text: firstMsg, isUser: false, timestamp: DateTime.now()),
        );
      });

      // 2) บันทึกเป็นข้อความ assistant ใน backend เพื่อคงอยู่ในห้อง
      await _chatApi.appendMessage(
        conversationId: _conversationId!,
        role: "assistant",
        content: firstMsg,
      );

      _firstSeeded = true;
      _scrollToBottom();
    } catch (e) {
      // ถ้าล้มเหลว ให้ fallback ทักปกติ (และไม่ต้อง duplicate)
      final fallback =
          'สวัสดี! วันนี้เป็นยังไงบ้าง เล่าเรื่องที่เจอมาให้ฟังหน่อยได้ไหม 😊';
      setState(() {
        _messages.add(
          Message(text: fallback, isUser: false, timestamp: DateTime.now()),
        );
      });
      await _chatApi.appendMessage(
        conversationId: _conversationId!,
        role: "assistant",
        content: fallback,
      );
      _firstSeeded = true;
      _scrollToBottom();
    }
  }

  @override
  Future<void> _sendMessage(String text) async {
    final t = text.trim();
    if (t == 'ดูเลย' || t.toLowerCase() == 'show summary') {
      // แสดงข้อความ user ในไทม์ไลน์
      setState(() {
        _messages.add(Message.text(text: 'ดูเลย', isUser: true));
      });
      await _showSummaryCard();
      return;
    }

    if (text.trim().isEmpty) return;
    await _ensureConversation();

    if (!_firstSeeded) {
      await _seedFirstMessageIfNeeded();
    }

    setState(() {
      _messages.add(
        Message(text: text, isUser: true, timestamp: DateTime.now()),
      );
      _isLoading = true;
    });
    _textController.clear();
    _scrollToBottom();

    try {
      // 1) บันทึกข้อความ user ลง backend
      await _chatApi.appendMessage(
        conversationId: _conversationId!,
        role: "user",
        content: text,
      );

      debugPrint('[CHAT] user="$text"');
      debugPrint(
        '[ORCH] set=${_orchestrator.st.setCode} '
        'remaining=${_orchestrator.st.remaining.toList()} '
        'asked=${_orchestrator.st.asked.toList()}',
      );

      // 2) ถ้าอยู่ในโหมด screening อยู่แล้ว → ส่งไป orchestrator
      if (_orchestrator.st.setCode.isNotEmpty) {
        final res = await _orchestrator.handleUserAnswer(text, _messages);

        // ส่งทีละ 1 แล้วหยุดรอผู้ใช้ตอบ
        if (res.outs.isNotEmpty) {
          await _emitAssistant(res.outs.first);
          setState(() => _isLoading = false);
          return; // ❗ อย่าไปต่อ (ห้ามเรียกอย่างอื่นต่อ)
        }

        // ถ้าคำถามในชุดหมดแล้ว → เดินชุดถัดไป / จบจริง
        if (_orchestrator.st.remaining.isEmpty) {
          final moved = await _orchestrator.finishSetAndMaybeMove();
          if (moved.$1) {
            await _emitAssistant(
              'ทำแบบสอบถามเสร็จสิ้นแล้ว ต้องการดูสรุปผลเลยมั้ย',
            );

            if (!mounted) return;
            setState(() {
              _messages.add(
                Message.quickReplies(
                  text: '',
                  replies: const [
                    {'id': 'SHOW_SUMMARY', 'label': 'ดูเลย'},
                    {'id': 'LATER', 'label': 'ไว้ทีหลัง'},
                  ],
                ),
              );
              _isLoading = false;
            });
            return;
          } else if (moved.$2 != null) {
            // เพิ่งย้ายชุด → ถามข้อแรกของชุดใหม่
            final outs = await _orchestrator.askNextByLLM(
              lastUserAnswer: '',
              history: _messages,
            );
            if (outs.isNotEmpty) {
              await _emitAssistant(outs.first); // ส่ง 1 บับเบิล
              setState(() => _isLoading = false);
              return; // รอผู้ใช้ตอบ
            }
          }
        }

        setState(() => _isLoading = false);
        return;
      }

      // 3) ยังไม่เข้าหน้าคัดกรอง → ลอง Gate จากข้อความนี้ถ้ามีการเชิญทำแบบประเมินไว้ก่อนหน้า
      final seededAskedAssessment =
          _messages.firstWhereOrNull(
            (m) => !m.isUser && m.text.contains('ทำแบบประเมิน'),
          ) !=
          null;

      if (seededAskedAssessment) {
        final gate = await PromptRouter.screeningGate(
          ai: _aiService,
          userText: text,
        );
        if (gate['accept'] == true) {
          // เริ่ม 2Q
          await _orchestrator.startSet('2Q');
          final outs = await _orchestrator.askNextByLLM(
            lastUserAnswer: '',
            history: _messages,
          );
          if (outs.isNotEmpty) {
            await _emitAssistant(outs.first);
            setState(() => _isLoading = false);
            return;
          }

          setState(() => _isLoading = false);
          return;
        } else {
          await _emitAssistant(
            'ขออภัยค่ะ ไม่สามารถเข้าใช้งาน chatbot ได้ กรุณาทำแบบประเมินก่อนนะคะ',
          );
          setState(() => _isLoading = false);
          return;
        }
      }

      // 4) โหมดสนทนาปกติ (ยังไม่เริ่ม screening)
      final promptCase = await PromptRouter.routeSmart(
        _aiService,
        text,
        _messages,
      );
      final systemPrompt = Prompts.fromCase(promptCase);
      final response = await _aiService.sendMessage(text, system: systemPrompt);

      final saved = await _chatApi.appendMessage(
        conversationId: _conversationId!,
        role: "assistant",
        content: response,
      );
      setState(() {
        _messages.add(
          Message(
            text: saved['content'],
            isUser: false,
            timestamp: DateTime.now(),
          ),
        );
        _isLoading = false;
      });
      _scrollToBottom();
    } catch (e, st) {
      debugPrint('sendMessage error: $e\n$st');
      setState(() {
        _messages.add(
          Message(
            text:
                "ฉันขอโทษ แต่ดูเหมือนว่าจะมีบางอย่างผิดพลาดในการเชื่อมต่อกับบริการ AI โปรดลองอีกครั้งในภายหลัง",
            isUser: false,
            timestamp: DateTime.now(),
          ),
        );
        _isLoading = false;
      });
    }
    _scrollToBottom();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final cfg = kModels[_selected]!;
    Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: AppTheme.primary,
        shape: BoxShape.circle,
      ),
      child: Icon(Icons.send_outlined, color: Colors.white, size: 24),
    );
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            // ไอคอนซ้าย: เปลี่ยนตามโมเดล
            Container(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.asset(
                  cfg.asset,
                  width: 32,
                  height: 32,
                  fit: BoxFit.contain,
                ),
              ),
            ),
            const SizedBox(width: 12),

            // ชื่อ + สถานะ + dropdown
            Expanded(
              child: PopupMenuButton<AiModel>(
                onSelected: (m) {
                  setState(() => _selected = m);
                  _aiService.setTarget(targetFrom(m));
                },
                itemBuilder: (context) => [
                  for (final e in AiModel.values)
                    PopupMenuItem<AiModel>(
                      value: e,
                      child: Row(
                        children: [
                          SizedBox(
                            width: 20,
                            height: 20,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.asset(
                                kModels[e]!.asset,
                                fit: BoxFit.contain,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(kModels[e]!.name),
                        ],
                      ),
                    ),
                ],
                // ทำให้พื้นที่กดคือทั้งคอลัมน์ชื่อ + ลูกศร
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          kModels[_selected]!.name,
                          style: const TextStyle(
                            color: Color(0xFF1F2937),
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(width: 6),
                    const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: Colors.black,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              itemCount: _messages.length,
              itemBuilder: (context, index) {
                return _buildMessageBubble(_messages[index], cfg.asset);
              },
            ),
          ),
          if (_isLoading) _buildTypingIndicator(cfg.asset),

          Container(
            padding: EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: Color(0xFFE5E7EB))),
            ),
            child: SafeArea(
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: Color(0xFFF3F4F6),
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: TextField(
                        controller: _textController,
                        enabled: !_chatLocked,
                        maxLines: null,
                        decoration: InputDecoration(
                          hintText: 'พิมพ์ข้อความ...',
                          hintStyle: TextStyle(
                            color: Color(0xFF9CA3AF),
                            fontSize: 16,
                          ),
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 12,
                          ),
                          border: InputBorder.none,
                          // border: OutlineInputBorder(
                          //   borderRadius: BorderRadius.circular(24),
                          //   borderSide: BorderSide.none,
                          // ),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: 8),

                  const SizedBox(width: 8),

                  // ปุ่มส่ง
                  GestureDetector(
                    onTap: _chatLocked
                        ? null
                        : () => _sendMessage(_textController.text),
                    child: Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: _chatLocked ? Colors.grey : AppTheme.primary,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.send_outlined,
                        color: Colors.white,
                        size: 24,
                      ),
                    ),
                  ),

                  const SizedBox(width: 8),

                  // ปุ่มไมค์
                  GestureDetector(
                    onTap: () {
                      // TODO: เริ่มอัดเสียง หรือเปิด voice input ที่คุณใช้ (เช่น SpeechToText)
                      // ตัวอย่าง: _startVoiceInput();
                    },
                    child: Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: AppTheme.primary,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.mic,
                        color: Colors.white,
                        size: 24,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageBubble(Message message, String botLogoAsset) {
    if (message.kind == ChatContentKind.summary) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: SummaryCard(
          payload: message.payload ?? const {},
          onStartChat: _chatLocked ? null : () => _sendMessage('เริ่มคุย'),
          // ถ้าคุณมี HealthCenterApi/ReferralApi เป็น singleton:
          fetchCenters: () => HealthCenterApi(ApiClient.I).listAll(),
          assignCenter:
              ({required int referralId, required int healthCenterId}) =>
                  _referralApi.assignCenter(
                    referralId: referralId,
                    healthCenterId: healthCenterId,
                  ),
        ),
      );
    }

    // 5.2 ปุ่มตอบเร็ว
    if (message.kind == ChatContentKind.quickReplies) {
      final replies =
          (message.payload?['replies'] as List?)?.cast<Map>() ?? const [];
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: replies.map((r) {
            final id = (r['id'] ?? '').toString();
            final label = (r['label'] ?? '').toString();
            return ActionChip(
              label: Text(label),
              onPressed: () => _onQuickReply(id),
            );
          }).toList(),
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: message.isUser
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,

        crossAxisAlignment: CrossAxisAlignment.end,

        children: [
          if (!message.isUser) ...[
            Container(
              width: 28,
              height: 28,
              child: Padding(
                padding: const EdgeInsets.all(3),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.asset(botLogoAsset, fit: BoxFit.contain),
                ),
              ),
            ),
            SizedBox(width: 8),
          ],
          Flexible(
            child: Container(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.of(context).size.width * 0.75,
              ),
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: message.isUser ? AppTheme.primary : AppTheme.bg,
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(16),
                  topRight: Radius.circular(16),
                  bottomLeft: Radius.circular(message.isUser ? 16 : 0),
                  bottomRight: Radius.circular(message.isUser ? 0 : 16),
                ),
              ),
              child: MarkdownBlock(
                data: message.text,
                config: MarkdownConfig(
                  configs: [
                    PConfig(
                      textStyle: TextStyle(
                        color: message.isUser ? Colors.black : Colors.black,
                        fontSize: 16,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (message.isUser) ...[
            SizedBox(width: 8),
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: Color(0xFF6B7280),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(Icons.person, color: Colors.white, size: 16),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTypingIndicator(String botLogoAsset) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            child: Padding(
              padding: const EdgeInsets.all(3),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.asset(botLogoAsset, fit: BoxFit.contain),
              ),
            ),
          ),
          SizedBox(width: 8),
          Container(
            padding: EdgeInsets.symmetric(vertical: 12, horizontal: 16),
            decoration: BoxDecoration(
              color: Color(0xFFF3F4F6),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildTypingDot(0),
                SizedBox(width: 4),
                _buildTypingDot(1),
                SizedBox(width: 4),
                _buildTypingDot(2),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTypingDot(int index) {
    return AnimatedBuilder(
      animation: _animationController,
      builder: (context, child) {
        return Opacity(
          opacity: (_animationController.value + index * 0.2) % 1.0,
          child: child,
        );
      },
      child: Container(
        width: 6,
        height: 6,
        decoration: BoxDecoration(
          color: Color(0xFF9CA3AF),
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}

// ยังไม่ได้แก้รูของแต่ละโมเดล
