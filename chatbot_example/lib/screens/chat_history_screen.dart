import 'package:flutter/material.dart';
import '../models/chat_thread.dart';
import '../widgets/chat_thread_tile.dart';
import '../services/api/chat_api.dart';
import 'chat_screen.dart';

class ChatHistoryScreen extends StatefulWidget {
  static const routeName = '/chat-history';
  final String token;
  final int userId;
  const ChatHistoryScreen({
    super.key,
    required this.token,
    required this.userId, // ✅ เพิ่ม
  });

  @override
  State<ChatHistoryScreen> createState() => _ChatHistoryScreenState();
}

class _ChatHistoryScreenState extends State<ChatHistoryScreen> {
  late ChatApi _api;
  bool _loading = true;
  List<ChatThread> _threads = [];

  @override
  void initState() {
    super.initState();
    _api = ChatApi(widget.token);
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final raw = await _api.listConversations(limit: 100);
      final items = raw
          .map((e) => ChatThread.fromJson(e as Map<String, dynamic>))
          .toList();
      if (!mounted) return;
      setState(() => _threads = items);
    } catch (e, st) {
      debugPrint('listConversations error: $e\n$st');
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('โหลดรายการสนทนาไม่สำเร็จ: $e')));
    } finally {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _createAndOpen() async {
    try {
      if (widget.token.isEmpty) {
        throw Exception('token ว่าง (ต้อง login และส่ง token เข้ามา)');
      }
      final conv = await _api.createConversation(
        title: 'บทสนทนาใหม่',
        model: 'gpt',
      );
      final id = conv['_id'];
      if (id == null || (id is String && id.isEmpty)) {
        throw Exception('backend ไม่ได้ส่ง _id ห้องกลับมา');
      }

      if (!mounted) return;
      await Navigator.of(context).pushNamed(
        ChatScreen.routeName,
        arguments: {
          'token': widget.token,
          'conversationId': id,
          'userId': widget.userId,
        },
      );
      if (!mounted) return;
      await _load(); // reload เมื่อกลับมาหน้านี้
    } catch (e, st) {
      debugPrint('createAndOpen error: $e\n$st');
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('สร้างห้องไม่สำเร็จ: $e')));
    }
  }

  Future<void> _open(ChatThread t) async {
    try {
      debugPrint('Open conv id=${t.id}');
      await Navigator.of(context).pushNamed(
        ChatScreen.routeName,
        arguments: {
          'token': widget.token,
          'userId': widget.userId, // ✅ ส่งต่อ userId
          'conversationId': t.id,
        },
      );
      if (!mounted) return;
      await _load();
    } catch (e) {
      debugPrint('open room error: $e');
    }
  }

  void _delete(ChatThread t) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("ยืนยันการลบ"),
        content: Text('คุณต้องการลบห้อง "${t.title}" จริงหรือไม่?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text("ยกเลิก"),
          ),
          TextButton(
            onPressed: () async {
              Navigator.of(ctx).pop();
              // TODO: เรียก DELETE /api/conversations/:id ถ้าทำ endpoint แล้ว
              setState(
                () => _threads = _threads.where((x) => x.id != t.id).toList(),
              );
            },
            child: const Text("ลบ", style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const bg = Color(0xFFF2F2F2);
    const accentPink = Color(0xFFFB7677);

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: bg,
        centerTitle: false,
        titleSpacing: 20,
        title: const Text(
          'ประวัติการสนทนา',
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w900,
            color: Colors.black,
          ),
        ),
        foregroundColor: Colors.black,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: _threads.isEmpty
                  ? ListView(
                      children: const [
                        SizedBox(height: 160),
                        Center(
                          child: Text('ยังไม่มีบทสนทนา เริ่มแชทใหม่ได้เลย'),
                        ),
                      ],
                    )
                  : ListView.separated(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                      itemCount: _threads.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 12),
                      itemBuilder: (context, i) {
                        final t = _threads[i];
                        return Dismissible(
                          key: ValueKey(t.id),
                          direction: DismissDirection.endToStart,
                          background: Container(
                            alignment: Alignment.centerRight,
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            decoration: BoxDecoration(
                              color: Colors.redAccent.withOpacity(0.85),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: const Icon(
                              Icons.delete,
                              color: Colors.white,
                              size: 28,
                            ),
                          ),
                          confirmDismiss: (_) async {
                            _delete(t);
                            return false;
                          },
                          child: ChatThreadTile(
                            thread: t,
                            onTap: () => _open(t),
                          ),
                        );
                      },
                    ),
            ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: accentPink,
        onPressed: _createAndOpen,
        icon: const Icon(Icons.add, color: Colors.white),
        label: const Text('แชทใหม่', style: TextStyle(color: Colors.white)),
      ),
    );
  }
}
