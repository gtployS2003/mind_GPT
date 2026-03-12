class EmergencyContact {
  final int id;
  final String name;
  final String phone;
  final String source; // 'default' | 'user'

  EmergencyContact({
    required this.id,
    required this.name,
    required this.phone,
    required this.source,
  });

  factory EmergencyContact.fromJson(Map<String, dynamic> j) => EmergencyContact(
    id: j['id'] as int,
    name: j['name'] as String,
    phone: j['phone'] as String,
    source: j['source'] as String? ?? 'user',
  );
}
