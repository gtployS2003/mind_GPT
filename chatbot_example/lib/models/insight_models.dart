class InsightItem {
  final int id;
  final int userId;
  final int? assessmentId;
  final String text;
  final List<String> categories;
  final bool referralFlag;
  final DateTime createdAt;

  InsightItem({
    required this.id,
    required this.userId,
    this.assessmentId,
    required this.text,
    this.categories = const [],
    this.referralFlag = false,
    required this.createdAt,
  });

  factory InsightItem.fromJson(Map<String, dynamic> j) => InsightItem(
    id: j['id'],
    userId: j['user_id'],
    assessmentId: j['assessment_id'],
    text: j['insight_text'],
    categories:
        (j['categories'] as List?)?.map((e) => e.toString()).toList() ??
        const [],
    referralFlag: j['referral_flag'] == true,
    createdAt: DateTime.parse(j['created_at']),
  );
}
