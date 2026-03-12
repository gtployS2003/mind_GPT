// backend/controllers/referral.controller.js
const repo = require('../services/pg/referral.repo');
const pool = require('../config/db_pg'); // ยังใช้ใน createFromInsight

/** helper: แปลง/ตรวจข้อมูลเบื้องต้น */
function toIntOrNull(v) {
  if (v === undefined || v === null || v === '') return null;
  const n = Number(v);
  return Number.isNaN(n) ? null : n;
}
function normalizeStatus(s) {
  return String(s || '').toLowerCase().trim();
}
function ensureReasonArray(reasons) {
  if (Array.isArray(reasons)) return reasons.map(x => String(x));
  if (reasons == null || reasons === '') return [];
  return [String(reasons)];
}

/** สร้างเคสส่งต่อ
 * - ไม่บังคับ healthCenterId (ผู้ใช้เลือกในแชทภายหลัง)
 * - reasons รองรับ object/array/string (repo จะเก็บเป็น jsonb)
 */
exports.create = async (req, res) => {
  try {
    const userId = Number(req.user?.id ?? req.user?.uid);
    if (!userId) return res.status(401).json({ message: 'unauthorized' });

    // รองรับทั้ง snake/camel case
    const {
      health_center_id, healthCenterId,
      assessment_id,   assessmentId,
      questionnaire_id, questionnaireId,
      triggered_by,    triggeredBy,
      reasons: reasonsRaw,
      status: statusRaw,
    } = req.body || {};

    // parse ชนิดข้อมูล
    const healthCenterIdNum  = toIntOrNull(health_center_id ?? healthCenterId);
    const assessmentIdNum    = toIntOrNull(assessment_id ?? assessmentId);
    const questionnaireIdNum = toIntOrNull(questionnaire_id ?? questionnaireId);
    const reasons            = ensureReasonArray(reasonsRaw);
    const trig               = (triggered_by ?? triggeredBy) || 'rules';
    const stat               = normalizeStatus(statusRaw || 'pending');

    console.log('[REFERRAL.CREATE] parsed =', {
      userId, assessmentIdNum, questionnaireIdNum, healthCenterIdNum, trig, stat, reasonsLen: reasons.length,
    });

    // ถ้ามีเคสเปิดค้าง → merge เข้าเคสเดิม แทนการสร้างซ้ำ
    const open = await repo.findOpenByUser(userId);
    if (open) {
      const merged = await repo.mergeIntoReferral({
        id: open.id,
        assessmentId:    assessmentIdNum,
        questionnaireId: questionnaireIdNum,
        healthCenterId:  healthCenterIdNum,
        triggeredBy:     trig,
        // หมายเหตุ: merge ไม่รวม reasons (เพื่อความเรียบง่าย/ป้องกันซ้ำ);
        // ถ้าต้องการรวม ให้ไปเพิ่มฟังก์ชันใน repo
      });
      return res.status(200).json(merged);
    }

    // สร้างใหม่
    const row = await repo.createReferral({
      userId,
      healthCenterId:  healthCenterIdNum,
      assessmentId:    assessmentIdNum,
      questionnaireId: questionnaireIdNum,
      triggeredBy:     trig,
      reasons,
      status:          stat, // repo.safeStatus() จะกรองให้เหลือ 5 ค่า: pending/in_progress/acknowledged/contacted/closed
    });

    return res.status(201).json(row);
  } catch (e) {
    console.error('create referral error', e);
    return res.status(500).json({ message: 'internal_error' });
  }
};

/** สร้างจาก insight ที่ถูก flag */
exports.createFromInsight = async (req, res) => {
  try {
    const userId = Number(req.user?.id ?? req.user?.uid);
    if (!userId) return res.status(401).json({ message: 'unauthorized' });

    const { insightId } = req.body || {};
    const idNum = toIntOrNull(insightId);
    if (!idNum) return res.status(400).json({ message: 'invalid_insight_id' });

    const q = `
      SELECT ci.*, a.questionnaire_id
      FROM public.conversation_insights ci
      LEFT JOIN public.assessments a ON a.id = ci.assessment_id
      WHERE ci.id = $1 AND ci.user_id = $2 AND ci.referral_flag IS TRUE
      ORDER BY ci.created_at DESC
      LIMIT 1;
    `;
    const { rows } = await pool.query(q, [idNum, userId]);
    const row = rows[0];
    if (!row) return res.status(404).json({ message: 'insight_not_found_or_not_flagged' });

    const created = await repo.createReferral({
      userId,
      assessmentId:    row.assessment_id ?? null,
      questionnaireId: row.questionnaire_id ?? null,
      triggeredBy:     'insight',
      reasons:         [row.insight_text || 'Insight flagged referral'],
      status:          'pending',
    });

    return res.status(201).json(created);
  } catch (e) {
    console.error('createFromInsight error', e);
    return res.status(500).json({ message: 'internal_error' });
  }
};

/** ผู้ใช้เลือก/กำหนดหน่วยงานให้เคสที่มีอยู่แล้ว */
exports.assignCenter = async (req, res) => {
  try {
    const userId = Number(req.user?.id ?? req.user?.uid);
    if (!userId) return res.status(401).json({ message: 'unauthorized' });

    const id  = toIntOrNull(req.params.id);
    const hcId = toIntOrNull(req.body?.health_center_id ?? req.body?.healthCenterId);
    if (!id)  return res.status(400).json({ message: 'invalid_referral_id' });
    if (!hcId) return res.status(400).json({ message: 'invalid_health_center_id' });

    // (ออปชัน) ตรวจความเป็นเจ้าของเคส
    // const now = await repo.getById(id);
    // if (!now || Number(now.user_id) !== userId) return res.status(403).json({ message: 'forbidden' });

    const row = await repo.assignCenter({ id, healthCenterId: hcId });
    if (!row) return res.sendStatus(404);
    return res.json(row);
  } catch (e) {
    console.error('assignCenter error:', e);
    return res.status(500).json({ message: 'internal_error' });
  }
};

/** รายการเคสของ “ฉัน” จาก token (ปลอดภัยสุดสำหรับ mobile) */
exports.listMine = async (req, res) => {
  try {
    const userId = Number(req.user?.id ?? req.user?.uid);
    if (!userId) return res.status(401).json({ message: 'unauthorized' });

    const limit  = Math.min(parseInt(req.query.limit || '50', 10), 200);
    const offset = Math.max(parseInt(req.query.offset || '0', 10), 0);

    const rows = await repo.listByUser(userId, limit, offset);
    return res.json({ items: rows, limit, offset });
  } catch (e) {
    console.error('listMine error:', e);
    return res.status(500).json({ error: 'internal_error' });
  }
};

/** (ออปชัน) รายการเคสตาม userId ใน path (ระวังสิทธิ์) */
exports.listByUser = async (req, res) => {
  try {
    const paramId = toIntOrNull(req.params.userId);
    if (!paramId) return res.status(400).json({ message: 'invalid_user' });

    // อย่างน้อยบังคับว่าอ่านของตัวเองเท่านั้น ถ้าไม่มีระบบ role
    const me = Number(req.user?.id ?? req.user?.uid);
    if (me !== paramId) return res.status(403).json({ message: 'forbidden' });

    const limit  = Math.min(parseInt(req.query.limit || '50', 10), 200);
    const offset = Math.max(parseInt(req.query.offset || '0', 10), 0);

    const rows = await repo.listByUser(paramId, limit, offset);
    return res.json({ items: rows, limit, offset });
  } catch (e) {
    console.error('listByUser error:', e);
    return res.status(500).json({ error: 'internal_error' });
  }
};

/** อัปเดตสถานะเคส (รองรับ in_progress) */
exports.updateStatus = async (req, res) => {
  try {
    const id = toIntOrNull(req.params.id);
    const status = normalizeStatus(req.body?.status);
    if (!id || !status) return res.status(400).json({ message: 'invalid_params' });

    // (ออปชัน) ตรวจสิทธิ์/ความเป็นเจ้าของ
    const row = await repo.updateStatus({ id, status }); // ใน repo จะ safeStatus ให้
    if (!row) return res.sendStatus(404);
    return res.json(row);
  } catch (e) {
    console.error('updateStatus error:', e);
    return res.status(500).json({ message: 'internal_error' });
  }
};

/** ดึงเคสตาม id */
exports.getOne = async (req, res) => {
  try {
    const id = toIntOrNull(req.params.id);
    if (!id) return res.status(400).json({ message: 'invalid_id' });

    const row = await repo.getById(id);
    if (!row) return res.sendStatus(404);

    // กันอ่านของคนอื่น (อย่างน้อย)
    const me = Number(req.user?.id ?? req.user?.uid);
    if (Number(row.user_id) !== me) return res.status(403).json({ message: 'forbidden' });

    return res.json(row);
  } catch (e) {
    console.error('getOne error:', e);
    return res.status(500).json({ message: 'internal_error' });
  }
};

/** ====== เพิ่ม 2 handler สำหรับ Notification summary ====== */

/** 1) รายการทั้งหมดของ userId ที่ส่งมา (หรือ query ?userId=)
 *    เหมาะสำหรับ admin หรือ internal call
 *    ถ้าเรียกจากมือถือ แนะนำใช้ listMine แทน
 */
exports.listAllByUserIdParam = async (req, res, next) => {
  try {
    const userId = toIntOrNull(req.query.userId ?? req.params.userId);
    if (!userId) return res.status(400).json({ error: 'userId is required' });

    const limit  = Math.min(parseInt(req.query.limit || '100', 10), 200);
    const offset = Math.max(parseInt(req.query.offset || '0', 10), 0);

    const rows = await repo.listReferralsByUser(userId, { limit, offset });
    return res.json(rows);
  } catch (err) {
    next(err);
  }
};

/** 2) สรุป “สถานะล่าสุดต่อศูนย์” สำหรับ userId */
exports.latestPerCenter = async (req, res, next) => {
  try {
    const userId = toIntOrNull(req.query.userId ?? req.params.userId);
    if (!userId) return res.status(400).json({ error: 'userId is required' });

    const rows = await repo.listLatestPerCenter(userId);
    return res.json(rows);
  } catch (err) {
    next(err);
  }
};


