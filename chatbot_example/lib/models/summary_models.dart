// ---------- helpers ----------
int _asInt(dynamic v, {int? or}) {
  if (v == null) return or ?? 0;
  if (v is int) return v;
  if (v is num) return v.toInt();
  return int.tryParse(v.toString()) ?? (or ?? 0);
}

bool _asBool(dynamic v, {bool or = false}) {
  if (v is bool) return v;
  if (v is num) return v != 0;
  if (v is String) {
    final s = v.trim().toLowerCase();
    return s == 'true' || s == '1' || s == 'yes';
  }
  return or;
}

String _asString(dynamic v, {String or = ''}) => v?.toString() ?? or;

// ---------- ScoreItem ----------
class ScoreItem {
  final int? score;
  final String? level;
  final String? desc;
  const ScoreItem({this.score, this.level, this.desc});

  factory ScoreItem.fromJson(Map<String, dynamic>? j) {
    if (j == null) return const ScoreItem();
    return ScoreItem(
      // รับได้ทั้ง int/num/string
      score: j['score'] == null ? null : _asInt(j['score']),
      level: j['level']?.toString(),
      desc: j['desc']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
    'score': score,
    'level': level,
    'desc': desc,
  };
}

// ---------- Explanations ----------
class Explanations {
  final String? overview;
  final Map<String, String> byTest;
  const Explanations({this.overview, required this.byTest});

  factory Explanations.fromJson(Map<String, dynamic>? j) {
    if (j == null) return const Explanations(overview: null, byTest: {});
    final raw = (j['byTest'] ?? j['by_test']) as Map? ?? {};
    final map = <String, String>{};
    raw.forEach((k, v) {
      if (k != null) map[k.toString()] = v?.toString() ?? '';
    });
    return Explanations(overview: j['overview']?.toString(), byTest: map);
  }

  Map<String, dynamic> toJson() => {'overview': overview, 'byTest': byTest};
}

// ---------- HealthCenter ----------
class HealthCenter {
  final int id;
  final String name;
  final String? phone;
  final String? fbPage;
  final String? address;

  HealthCenter({
    required this.id,
    required this.name,
    this.phone,
    this.fbPage,
    this.address,
  });

  factory HealthCenter.fromJson(Map<String, dynamic> j) => HealthCenter(
    id: _asInt(j['id'] ?? j['center_id']),
    name: _asString(j['name']),
    phone: j['phone']?.toString(),
    fbPage: (j['fb_page'] ?? j['fbPage'])?.toString(),
    address: j['address']?.toString(),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    if (phone != null) 'phone': phone,
    if (fbPage != null) 'fb_page': fbPage,
    if (address != null) 'address': address,
  };
}

// ---------- ReferralAdvice ----------
class ReferralAdvice {
  final bool required_; // 'required' เป็น keyword
  final List<String> reasons;
  final List<HealthCenter> centers;
  final String? triggeredBy;

  const ReferralAdvice({
    required this.required_,
    required this.reasons,
    required this.centers,
    this.triggeredBy,
  });

  factory ReferralAdvice.fromJson(Map<String, dynamic>? j) {
    if (j == null) {
      return const ReferralAdvice(required_: false, reasons: [], centers: []);
    }
    final cs = (j['centers'] as List? ?? const [])
        .map((e) => HealthCenter.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();

    return ReferralAdvice(
      required_: _asBool(j['required_'] ?? j['required'], or: false),
      reasons: ((j['reasons'] as List?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      centers: cs,
      triggeredBy: (j['triggered_by'] ?? j['triggeredBy'])?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
    'required_': required_,
    'reasons': reasons,
    'centers': centers.map((e) => e.toJson()).toList(),
    'triggered_by': triggeredBy,
  };
}

// ---------- SummaryResponse ----------
class SummaryResponse {
  final int userId;
  final Map<String, ScoreItem> scores; // '2Q','PHQ9','8Q','GAD7','ST5'
  final ReferralAdvice referral;
  final bool canAccessChatbot;
  final Explanations? explanations;
  final int? lastAssessmentId;
  final int? lastQuestionnaireId;

  const SummaryResponse({
    required this.userId,
    required this.scores,
    required this.referral,
    required this.canAccessChatbot,
    this.lastAssessmentId,
    this.lastQuestionnaireId,
    this.explanations,
  });

  factory SummaryResponse.fromJson(Map<String, dynamic> j) {
    final rawScores = (j['scores'] as Map?) ?? const {};
    final mapScores = <String, ScoreItem>{
      for (final k in rawScores.keys)
        k.toString(): ScoreItem.fromJson(
          Map<String, dynamic>.from(rawScores[k] as Map),
        ),
    };

    return SummaryResponse(
      userId: _asInt(j['user_id'] ?? j['userId']),
      scores: mapScores,
      referral: ReferralAdvice.fromJson(j['referral'] as Map<String, dynamic>?),
      canAccessChatbot: _asBool(
        j['can_access_chatbot'] ?? j['canAccessChatbot'],
        or: true,
      ),
      explanations: Explanations.fromJson(
        j['explanations'] as Map<String, dynamic>?,
      ),
      lastAssessmentId:
          (j['last_assessment_id'] ?? j['lastAssessmentId']) == null
          ? null
          : _asInt(j['last_assessment_id'] ?? j['lastAssessmentId']),
      lastQuestionnaireId:
          (j['last_questionnaire_id'] ?? j['lastQuestionnaireId']) == null
          ? null
          : _asInt(j['last_questionnaire_id'] ?? j['lastQuestionnaireId']),
    );
  }

  Map<String, dynamic> toJson() => {
    'user_id': userId,
    'scores': scores.map((k, v) => MapEntry(k, v.toJson())),
    'referral': referral.toJson(),
    'can_access_chatbot': canAccessChatbot,
    if (explanations != null) 'explanations': explanations!.toJson(),
    'last_assessment_id': lastAssessmentId,
    'last_questionnaire_id': lastQuestionnaireId,
  };
}
