class Gender {
  final int id;
  final String label;

  const Gender({required this.id, required this.label});

  static int _toInt(dynamic v, {String field = 'id'}) {
    if (v == null) throw FormatException('Missing $field');
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String)
      return int.tryParse(v) ?? (throw FormatException('Invalid $field: $v'));
    throw FormatException('Invalid $field type: ${v.runtimeType}');
  }

  factory Gender.fromJson(Map<String, dynamic> json) => Gender(
    id: _toInt(json['id']),
    label: (json['gender'] ?? json['label'] ?? '').toString(),
  );
}
