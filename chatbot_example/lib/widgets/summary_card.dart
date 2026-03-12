// chatbot_example/lib/widgets/summary_card.dart
import 'package:flutter/material.dart';

class SummaryCard extends StatefulWidget {
  final Map<String, dynamic> payload;

  final Future<void> Function()? onStartChat;

  /// ฟังก์ชันดึงรายชื่อศูนย์ (ถ้าไม่ส่งมา จะพยายามเรียก HealthCenterApi.instance)
  final Future<List<Map<String, dynamic>>> Function()? fetchCenters;

  /// ฟังก์ชันกำหนดศูนย์ให้ referralId (ถ้าไม่ส่งมา จะพยายามเรียก ReferralApi.instance)
  final Future<void> Function({
    required int referralId,
    required int healthCenterId,
  })?
  assignCenter;

  const SummaryCard({
    super.key,
    required this.payload,
    this.onStartChat,
    this.fetchCenters,
    this.assignCenter,
  });

  @override
  State<SummaryCard> createState() => _SummaryCardState();
}

class _SummaryCardState extends State<SummaryCard> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final scores = Map<String, dynamic>.from(widget.payload['scores'] ?? {});
    final narratives = Map<String, dynamic>.from(
      widget.payload['scoreNarratives'] ?? {},
    );
    final insight = Map<String, dynamic>.from(widget.payload['insight'] ?? {});
    final decision = Map<String, dynamic>.from(
      widget.payload['decision'] ?? {},
    );

    final explanations = Map<String, dynamic>.from(
      widget.payload['explanations'] ?? {},
    );
    final referralId = widget.payload['referralId'] as int?;
    final exByTestRaw = Map<String, dynamic>.from(explanations['byTest'] ?? {});
    final Map<String, String> exByTest = exByTestRaw.map(
      (k, v) => MapEntry(k.toString(), v?.toString() ?? ''),
    );
    final String? overview = explanations['overview'] as String?;

    final allow = decision['allowChatbot'] == true;
    final shouldRefer = decision['shouldRefer'] == true;
    final reasons = (decision['reasons'] as List?)?.cast<String>() ?? const [];

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.assignment_turned_in, size: 22),
                const SizedBox(width: 8),
                Text(
                  'สรุปผลการประเมิน',
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // 1) คะแนน & ความหมาย (ถ้ามี narratives ก็ใช้ ไม่งั้น fallback จาก scores)
            _buildScoresSection(narratives, scores, exByTest),

            const Divider(height: 28),

            // 2) Insight สำคัญ
            _buildInsights(insight, overview),

            const Divider(height: 28),

            // 3) คำแนะนำ/การกระทำต่อไป
            _buildNextActions(
              allow: allow,
              shouldRefer: shouldRefer,
              reasons: reasons,
              referralId: referralId,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildScoresSection(
    Map<String, dynamic> narratives,
    Map<String, dynamic> scores,
    Map<String, String> exByTest,
  ) {
    final order = ['TWOQ', 'PHQ9', 'EIGHTQ', 'GAD7', 'ST5'];
    final chips = <Widget>[];

    for (final key in order) {
      final n = narratives[key] != null
          ? Map<String, dynamic>.from(narratives[key])
          : null;

      final title =
          n?['title'] ?? _prettyTitle(key); // title narrative > pretty fallback
      final scoreFromNarr = _asInt(n?['score']);
      final scoreFromRaw = _asInt(scores[key]?['total']);
      final score = scoreFromNarr ?? scoreFromRaw;
      final exKey = _explainKeyFor(key);
      final meaning = (n?['meaning'] as String?) ?? exByTest[exKey];
      final suggestion = n?['suggestion'] as String?;

      chips.add(
        _scoreTile(
          title: title,
          score: score,
          meaning: meaning,
          suggestion: suggestion,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: chips,
    );
  }

  Widget _scoreTile({
    required String title,
    int? score,
    String? meaning,
    String? suggestion,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: Colors.grey.shade50,
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 15.5,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  color: Colors.grey.shade200,
                ),
                child: Text(
                  score == null ? '-' : 'คะแนน $score',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          if (meaning != null && meaning.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(meaning),
          ],
          if (suggestion != null && suggestion.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'คำแนะนำ: $suggestion',
              style: const TextStyle(fontStyle: FontStyle.italic),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildInsights(Map<String, dynamic> insight, String? overview) {
    final highlights = (insight['highlights'] as List?)?.cast<String>() ?? [];
    final summaryText = (insight['summaryText'] as String?) ?? '';

    final hasInsight =
        highlights.isNotEmpty ||
        summaryText.trim().isNotEmpty ||
        (overview != null && overview.trim().isNotEmpty);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Insight สำคัญ',
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        if (highlights.isNotEmpty)
          ...highlights.map(
            (h) => Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('• '),
                Expanded(child: Text(h)),
              ],
            ),
          ),
        if (summaryText.trim().isNotEmpty) ...[
          if (highlights.isNotEmpty) const SizedBox(height: 8),
          Text(summaryText),
        ],
      ],
    );
  }

  Widget _buildNextActions({
    required bool allow,
    required bool shouldRefer,
    required List<String> reasons,
    required int? referralId,
  }) {
    final primaryColor = const Color(0xFFFB7677); // ตามธีมที่คุณใช้

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (shouldRefer) ...[
          Row(
            children: [
              Icon(Icons.report_gmailerrorred, color: Colors.red.shade600),
              const SizedBox(width: 8),
              Text(
                'แนะนำให้ส่งต่อหน่วยงาน',
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  color: Colors.red.shade700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (reasons.isNotEmpty)
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: reasons
                  .map(
                    (r) => Chip(
                      label: Text(r),
                      backgroundColor: Colors.red.shade50,
                      side: BorderSide(color: Colors.red.shade200),
                    ),
                  )
                  .toList(),
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              ElevatedButton.icon(
                onPressed: _busy ? null : () => _handlePickCenter(referralId),
                icon: const Icon(Icons.local_hospital),
                label: const Text('เลือกหน่วยงาน'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: primaryColor,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              OutlinedButton.icon(
                onPressed: null, // บล็อกการเริ่มคุยตามเงื่อนไขโจทย์
                icon: const Icon(Icons.chat_bubble_outline),
                label: const Text('เริ่มคุยกับแชทบอท'),
              ),
            ],
          ),
        ],
        if (!shouldRefer) ...[
          Row(
            children: [
              const Icon(Icons.check_circle, color: Colors.green),
              const SizedBox(width: 8),
              const Text(
                'สามารถใช้งานแชทบอทได้',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ElevatedButton.icon(
            onPressed: allow ? widget.onStartChat : null,
            icon: const Icon(Icons.mic_none),
            label: const Text('เริ่มคุยกับแชทบอท/โหมดเสียง'),
            style: ElevatedButton.styleFrom(
              backgroundColor: primaryColor,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _handlePickCenter(int? referralId) async {
    if (referralId == null) {
      _showSnack('ไม่มีหมายเลขเคส กรุณาลองใหม่');
      return;
    }
    setState(() => _busy = true);

    try {
      // ---- โหลดรายชื่อศูนย์ ----
      List<Map<String, dynamic>> centers = [];
      if (widget.fetchCenters != null) {
        centers = await widget.fetchCenters!.call();
        // DEBUG: ตรวจโครงและชนิด id ของรายการแรก
        if (centers.isNotEmpty) {
          final c0 = centers.first;
          debugPrint('[PICK] centers[0]=$c0');
          debugPrint('[PICK] centers[0].id type=${c0['id']?.runtimeType}');
        } else {
          debugPrint('[PICK] centers: (empty)');
        }
      } else {
        // ถ้ามี HealthCenterApi.instance ให้ใช้:
        // centers = await HealthCenterApi.instance.listAll();
        throw StateError(
          'ไม่พบ fetchCenters() และไม่ได้เชื่อม HealthCenterApi.instance',
        );
      }

      final selected = await showModalBottomSheet<Map<String, dynamic>>(
        context: context,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
        isScrollControlled: true,
        builder: (ctx) {
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(top: 6, bottom: 12),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                  const Text(
                    'เลือกหน่วยงาน',
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 16.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      itemCount: centers.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (ctx, i) {
                        final c = centers[i];
                        return ListTile(
                          leading: const Icon(Icons.local_hospital_outlined),
                          title: Text(c['name'] ?? 'ไม่ทราบชื่อ'),
                          subtitle: Text(
                            [
                              if ((c['phone'] ?? '').toString().isNotEmpty)
                                'โทร: ${c['phone']}',
                              if ((c['fb_page'] ?? '').toString().isNotEmpty)
                                'FB: ${c['fb_page']}',
                              if ((c['address'] ?? '').toString().isNotEmpty)
                                'ที่อยู่: ${c['address']}',
                            ].join(' • '),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onTap: () => Navigator.of(ctx).pop(c),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );

      if (selected == null) return;
      debugPrint('[PICK] selected=$selected');
      debugPrint(
        '[PICK] selected.id=${selected['id']} '
        '(${selected['id']?.runtimeType})',
      );

      // บังคับให้เป็น int อย่างชัดเจนก่อนส่งต่อ
      final int? hcId = _asInt(selected['id']);
      if (hcId == null) {
        _showSnack('ID หน่วยงานไม่ถูกต้อง');
        return;
      }

      // ---- Assign ศูนย์ให้เคส ----
      // DEBUG: ก่อนยิง assign
      debugPrint(
        '[ASSIGN] referralId=$referralId (${referralId.runtimeType}), '
        'healthCenterId=$hcId (${hcId.runtimeType})',
      );

      // ---- Assign ศูนย์ให้เคส ----
      if (widget.assignCenter != null) {
        await widget.assignCenter!(
          referralId: referralId,
          healthCenterId: selected['id'] as int,
        );
      } else {
        // ถ้ามี ReferralApi.instance ให้ใช้:
        // await ReferralApi.instance.assignCenter(
        //   referralId: referralId,
        //   healthCenterId: selected['id'] as int,
        // );
        throw StateError(
          'ไม่พบ assignCenter() และไม่ได้เชื่อม ReferralApi.instance',
        );
      }

      if (!mounted) return;
      _showSnack('บันทึกการส่งต่อเรียบร้อย');
    } catch (e) {
      if (!mounted) return;
      _showSnack('ไม่สามารถกำหนดหน่วยงานได้: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  int? _asInt(dynamic v) {
    if (v == null) return null;
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v);
    return null;
  }

  String _explainKeyFor(String code) {
    switch (code.toUpperCase()) {
      case 'TWOQ':
        return '2Q';
      case 'PHQ9':
        return 'PHQ-9';
      case 'EIGHTQ':
        return '8Q';
      case 'GAD7':
        return 'GAD-7';
      case 'ST5':
        return 'ST-5';
      default:
        return code;
    }
  }

  String _prettyTitle(String code) {
    switch (code.toUpperCase()) {
      case 'TWOQ':
        return '2Q';
      case 'PHQ9':
        return 'PHQ-9';
      case 'EIGHTQ':
        return '8Q';
      case 'GAD7':
        return 'GAD-7';
      case 'ST5':
        return 'ST-5';
      default:
        return code;
    }
  }
}
