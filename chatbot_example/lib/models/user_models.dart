class User {
  final int id;
  final String username;
  final int? age;
  final int? genderId;
  final String? avatarUrl;

  const User({
    required this.id,
    required this.username,
    this.age,
    this.genderId,
    this.avatarUrl,
  });

  // --- helpers ---
  static int _toInt(dynamic v, {String field = 'id'}) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) {
      final n = int.tryParse(v);
      if (n != null) return n;
    }
    throw FormatException('Invalid $field: $v');
  }

  static int? _toIntOrNull(dynamic v) {
    if (v == null) return null;
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v);
    return null;
  }

  factory User.fromJson(Map<String, dynamic> json) => User(
    id: _toInt(json['id'], field: 'id'),
    username: (json['username'] ?? '').toString(),
    age: _toIntOrNull(json['age']),
    genderId: _toIntOrNull(json['gender_id'] ?? json['genderId']),
    avatarUrl: (json['avatar_url'] ?? json['avatarUrl']) as String?,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'username': username,
    'age': age,
    'gender_id': genderId,
    'avatar_url': avatarUrl,
  };

  User copyWith({
    int? id,
    String? username,
    int? age,
    int? genderId,
    String? avatarUrl,
  }) => User(
    id: id ?? this.id,
    username: username ?? this.username,
    age: age ?? this.age,
    genderId: genderId ?? this.genderId,
    avatarUrl: avatarUrl ?? this.avatarUrl,
  );
}
