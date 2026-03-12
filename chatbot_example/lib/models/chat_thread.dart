import 'package:flutter/foundation.dart';

@immutable
class ChatThread {
  final String id;
  final String title;
  final String lastMessage;
  final DateTime updatedAt;
  final int unreadCount;

  const ChatThread({
    required this.id,
    required this.title,
    required this.lastMessage,
    required this.updatedAt,
    this.unreadCount = 0,
  });

  ChatThread copyWith({
    String? id,
    String? title,
    String? lastMessage,
    DateTime? updatedAt,
    int? unreadCount,
  }) {
    return ChatThread(
      id: id ?? this.id,
      title: title ?? this.title,
      lastMessage: lastMessage ?? this.lastMessage,
      updatedAt: updatedAt ?? this.updatedAt,
      unreadCount: unreadCount ?? this.unreadCount,
    );
  }

  factory ChatThread.fromJson(Map<String, dynamic> j) {
    // ✅ รองรับทั้ง _id และ id เผื่อไว้
    final rawId = (j['_id'] ?? j['id'])?.toString();
    return ChatThread(
      id: rawId ?? '', // ต้องไม่เป็นค่าว่างเวลาไปเปิดห้อง
      title: (j['title'] ?? '') as String,
      lastMessage: (j['lastMessage'] ?? '') as String,
      updatedAt:
          DateTime.tryParse(j['updatedAt']?.toString() ?? '') ?? DateTime.now(),
      unreadCount: 0,
    );
  }
}
