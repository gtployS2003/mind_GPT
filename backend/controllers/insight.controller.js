// backend/controllers/insight.controller.js
const repo = require('../services/pg/insight.repo');
const pool = require('../config/db_pg');
const referralRepo = require('../services/pg/referral.repo');

exports.create = async (req, res) => {
  console.log('[INSIGHT/CREATE] HIT', {
  headers: req.headers.authorization,
  body: req.body,
  user: req.user
});
  try {
    // รองรับทั้ง snake_case และ camelCase และ fallback จาก auth
    const userId =
      Number(req.body.user_id ?? req.body.userId ?? req.user?.id ?? NaN);

    // แปลง/trim insight_text
    const insightText = String(
      req.body.insight_text ?? req.body.text ?? ''
    ).trim();

    // assessmentId: รับมาหรือหาล่าสุด
    let assessmentId = req.body.assessment_id ?? req.body.assessmentId;
    assessmentId = assessmentId !== undefined && assessmentId !== null
      ? Number(assessmentId)
      : NaN;

    // categories ต้องเป็น array ของ string
    const categoriesRaw = req.body.categories;
    const categories = Array.isArray(categoriesRaw)
      ? categoriesRaw.map((c) => String(c))
      : [];

    // referral_flag -> boolean
    const referralFlag = Boolean(
      req.body.referral_flag ?? req.body.referralFlag ?? false
    );

    if (!userId || Number.isNaN(userId)) {
      return res.status(400).json({ error: 'user_id required' });
    }
    if (!insightText) {
      return res.status(400).json({ error: 'insight_text required' });
    }

    // ถ้าไม่ได้ส่ง assessmentId มา ให้ลองหาอันล่าสุดของ user
    if (Number.isNaN(assessmentId) && typeof repo.getLatestAssessmentIdByUserId === 'function') {
      assessmentId = await repo.getLatestAssessmentIdByUserId(userId);
    }

    const row = await repo.create({
      userId,
      assessmentId: Number.isNaN(assessmentId) ? null : assessmentId,
      text: insightText,
      categories,
      referralFlag,
    });

    // ────────────────────────────────────────────────────────────
    // HOOK: ถ้า insight ถูกปักธง → สร้าง referral อัตโนมัติ
    // ────────────────────────────────────────────────────────────
    let referralCreated = null;
   if (referralFlag === true) {
      try {
        // หา questionnaire_id ถ้ามี assessment อ้างอิง
       let questionnaireId = null;
        if (!Number.isNaN(assessmentId) && assessmentId != null) {
          const q = `
            SELECT questionnaire_id
            FROM public.assessments
            WHERE id = $1 AND user_id = $2
            LIMIT 1;
          `;
          const { rows: qr } = await pool.query(q, [assessmentId, userId]);
          questionnaireId = qr[0]?.questionnaire_id ?? null;
        }
        
        referralCreated = await referralRepo.createReferral({
          userId,
        assessmentId: Number.isNaN(assessmentId) ? null : assessmentId,
          questionnaireId,
          triggeredBy: 'insight',
          reasons: [insightText],   // ⭐ บันทึกเป็น array<string>
          status: 'pending',
        });
      } catch (e) {
        console.error('[INSIGHT→REFERRAL] create failed:', e);
      }
    }

    return res.status(201).json({
      ...row,
      referral_created: referralCreated
        ? { id: referralCreated.id, status: referralCreated.status }
        : null,
    });
  } catch (e) {
    console.error('createInsight error:', e);
    return res.status(500).json({ error: 'internal_error' });
  }
};

exports.listByUser = async (req, res) => {
  try {
    // รองรับทั้ง params และ auth
    const userId = Number(req.params.userId ?? req.user?.id ?? NaN);
    if (!userId || Number.isNaN(userId)) {
      return res.status(400).json({ error: 'userId param required' });
    }
    const rows = await repo.listByUser(userId);
    return res.json(rows);
  } catch (e) {
    console.error('listInsights error:', e);
    return res.status(500).json({ error: 'internal_error' });
  }
};
