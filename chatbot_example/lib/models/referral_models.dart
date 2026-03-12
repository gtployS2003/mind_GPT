class CaseReferral {
  final int id;
  final int userId;
  final int? assessmentId;
  final int? questionnaireId;
  final int? healthCenterId;
  final String? healthCenterName;
  final String triggeredBy;
  final List<String> reasons;
  final String status;
  final DateTime createdAt;
  final DateTime? updatedAt;

  CaseReferral({
    required this.id,
    required this.userId,
    this.assessmentId,
    this.questionnaireId,
    this.healthCenterId,
    this.healthCenterName,
    required this.triggeredBy,
    required this.reasons,
    required this.status,
    required this.createdAt,
    this.updatedAt,
  });

  // ---- helpers ----
  static int _toInt(Object? v, {int? or}) {
    if (v == null) return or ?? 0;
    if (v is int) return v;
    if (v is double) return v.toInt();
    final s = v.toString();
    final n = int.tryParse(s);
    if (n != null) return n;
    return or ?? 0;
  }

  static int? _toIntOrNull(Object? v) {
    if (v == null) return null;
    if (v is int) return v;
    if (v is double) return v.toInt();
    return int.tryParse(v.toString());
  }

  static DateTime _toDate(Object? v) {
    if (v is DateTime) return v;
    return DateTime.parse(v.toString());
  }

  factory CaseReferral.fromJson(Map<String, dynamic> j) {
    final reasonsRaw = j['reasons'];
    final reasons = reasonsRaw is List
        ? reasonsRaw.map((e) => '$e').toList()
        : (reasonsRaw == null ? <String>[] : <String>['$reasonsRaw']);

    return CaseReferral(
      id: _toInt(j['id']),
      userId: _toInt(j['user_id']),
      assessmentId: _toIntOrNull(j['assessment_id']),
      questionnaireId: _toIntOrNull(j['questionnaire_id']),
      healthCenterId: _toIntOrNull(j['health_center_id']),
      healthCenterName: j['health_center_name']?.toString(),
      triggeredBy: (j['triggered_by'] ?? 'system').toString(),
      reasons: reasons,
      status: (j['status'] ?? 'pending').toString(),
      createdAt: _toDate(j['created_at']),
      updatedAt: j['updated_at'] != null ? _toDate(j['updated_at']) : null,
    );
  }
}
