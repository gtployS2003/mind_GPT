// chatbot_example/lib/models/message_model.dart
enum ChatContentKind {
  text, // ข้อความธรรมดา (ของเดิม)
  quickReplies, // ปุ่มตอบเร็ว เช่น "ดูเลย" / "ไว้ทีหลัง"
  summary, // การ์ดสรุปผลประเมิน (แสดงคะแนน/อินไซต์/แอคชัน)
}

class Message {
  /// เนื้อความหลัก (สำหรับ kind=text หรือเป็นหัวข้อสำหรับการ์ด)
  final String text;

  /// ผู้ส่ง (user = true, bot/system = false)
  final bool isUser;

  /// เวลา
  final DateTime timestamp;

  /// ชนิดคอนเทนต์ในไลน์แชท
  final ChatContentKind kind;

  /// ข้อมูลเสริม:
  /// - quickReplies: { "replies": [ {"id":"SHOW_SUMMARY","label":"ดูเลย"}, ... ] }
  /// - summary     : {
  ///       "scores": {...},
  ///       "scoreNarratives": {...},
  ///       "insight": {...},
  ///       "decision": {...},
  ///       "referralId": 123
  ///   }
  final Map<String, dynamic>? payload;

  /// (ออปชัน) id สำหรับอ้างอิงข้อความ (แก้ไข/แทนที่)
  final String? id;

  /// (ออปชัน) metadata อื่น ๆ (เช่น “กำลังพิมพ์”, สถานะโหลด)
  final Map<String, dynamic>? meta;

  const Message({
    required this.text,
    required this.isUser,
    required this.timestamp,
    this.kind = ChatContentKind.text,
    this.payload,
    this.id,
    this.meta,
  });

  /// ---------- Factory helpers เพื่อใช้งานสะดวก ----------
  factory Message.text({
    required String text,
    required bool isUser,
    DateTime? timestamp,
    String? id,
    Map<String, dynamic>? meta,
  }) {
    return Message(
      text: text,
      isUser: isUser,
      timestamp: timestamp ?? DateTime.now(),
      kind: ChatContentKind.text,
      id: id,
      meta: meta,
    );
  }

  factory Message.quickReplies({
    required String text,
    required List<Map<String, String>>
    replies, // [{"id":"SHOW_SUMMARY","label":"ดูเลย"}, ...]
    bool isUser = false,
    DateTime? timestamp,
    String? id,
    Map<String, dynamic>? meta,
  }) {
    return Message(
      text: text,
      isUser: isUser,
      timestamp: timestamp ?? DateTime.now(),
      kind: ChatContentKind.quickReplies,
      payload: {'replies': replies},
      id: id,
      meta: meta,
    );
  }

  factory Message.summary({
    Map<String, dynamic>? payload,
    String text = '',
    bool isUser = false,
    DateTime? timestamp,
    String? id,
    Map<String, dynamic>? meta,
  }) {
    return Message(
      text: text,
      isUser: isUser,
      timestamp: timestamp ?? DateTime.now(),
      kind: ChatContentKind.summary,
      payload: payload,
      id: id,
      meta: meta,
    );
  }

  /// ---------- Utilities ----------
  Message copyWith({
    String? text,
    bool? isUser,
    DateTime? timestamp,
    ChatContentKind? kind,
    Map<String, dynamic>? payload,
    String? id,
    Map<String, dynamic>? meta,
  }) {
    return Message(
      text: text ?? this.text,
      isUser: isUser ?? this.isUser,
      timestamp: timestamp ?? this.timestamp,
      kind: kind ?? this.kind,
      payload: payload ?? this.payload,
      id: id ?? this.id,
      meta: meta ?? this.meta,
    );
  }

  /// (ออปชัน) สำหรับบันทึกแชทลง local/db
  Map<String, dynamic> toJson() => {
    'text': text,
    'isUser': isUser,
    'timestamp': timestamp.toIso8601String(),
    'kind': kind.name,
    'payload': payload,
    'id': id,
    'meta': meta,
  };

  factory Message.fromJson(Map<String, dynamic> json) {
    ChatContentKind _parseKind(String? k) {
      switch ((k ?? '').toLowerCase()) {
        case 'quickreplies':
          return ChatContentKind.quickReplies;
        case 'summary':
          return ChatContentKind.summary;
        default:
          return ChatContentKind.text;
      }
    }

    return Message(
      text: (json['text'] ?? '') as String,
      isUser: (json['isUser'] ?? false) as bool,
      timestamp: DateTime.tryParse(json['timestamp'] ?? '') ?? DateTime.now(),
      kind: _parseKind(json['kind'] as String?),
      payload: (json['payload'] as Map?)?.cast<String, dynamic>(),
      id: json['id'] as String?,
      meta: (json['meta'] as Map?)?.cast<String, dynamic>(),
    );
  }
}
