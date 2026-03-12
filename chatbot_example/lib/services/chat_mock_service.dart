import 'dart:math';
import '../models/chat_thread.dart';

class ChatMockService {
  ChatMockService._();
  static final ChatMockService I = ChatMockService._();

  final _rng = Random();
  final List<ChatThread> _threads = [];

  List<ChatThread> getThreads() => List.unmodifiable(
    _threads..sort((a, b) => b.updatedAt.compareTo(a.updatedAt)),
  );

  void seedMockData() {
    if (_threads.isNotEmpty) return;
    final now = DateTime.now();
    for (var i = 0; i < 5; i++) {
      _threads.add(
        ChatThread(
          id: 't$i',
          title: 'บทสนทนา ${i + 1}',
          lastMessage: 'ข้อความล่าสุดตัวอย่าง #${i + 1}',
          updatedAt: now.subtract(Duration(minutes: i * 7)),
          unreadCount: i == 0 ? 2 : 0,
        ),
      );
    }
  }

  ChatThread createNewThread({String topic = 'บทสนทนาใหม่'}) {
    final id = 't${_rng.nextInt(1 << 32)}';
    final t = ChatThread(
      id: id,
      title: topic,
      lastMessage: 'เริ่มต้นแชท…',
      updatedAt: DateTime.now(),
      unreadCount: 0,
    );
    _threads.add(t);
    return t;
  }

  void updateThreadWhenReturn(String id, {String? lastMessage}) {
    final idx = _threads.indexWhere((e) => e.id == id);
    if (idx == -1) return;
    _threads[idx] = _threads[idx].copyWith(
      lastMessage: lastMessage ?? _threads[idx].lastMessage,
      updatedAt: DateTime.now(),
      unreadCount: 0,
    );
  }

  void deleteThread(String id) {
    _threads.removeWhere((e) => e.id == id);
  }
}
