// backend/services/pg/referral.repo.js
const pool = require('../../config/db_pg');

// ===== Status =====
// เพิ่ม in_progress และ normalize เป็น lower-case เสมอ
const ALLOWED_STATUS = new Set(['pending', 'in_progress', 'acknowledged', 'contacted', 'closed']);
function safeStatus(status) {
  const s = String(status || '').toLowerCase().trim();
  return ALLOWED_STATUS.has(s) ? s : 'pending';
}

// ===== helpers =====
function reasonsToJsonb(reasons) {
  if (Array.isArray(reasons)) return JSON.stringify(reasons.map(x => String(x)));
  if (reasons == null || reasons === '') return JSON.stringify([]);
  return JSON.stringify([String(reasons)]);
}

/**
 * สร้างเคสส่งต่อ
 * columns: user_id, assessment_id?, questionnaire_id?, health_center_id?, triggered_by?, reasons(jsonb)?, status, created_at
 */
async function createReferral({
  userId,
  healthCenterId = null,
  assessmentId = null,
  questionnaireId = null,
  triggeredBy = 'system',
  reasons = [],
  status = 'pending',
}) {
  const _status = safeStatus(status);
  const _reasons = reasonsToJsonb(reasons);

  console.log('[PG.createReferral] params =', {
    userId, assessmentId, questionnaireId, healthCenterId, triggeredBy, reasons, status: _status,
  });

  const sql = `
    INSERT INTO public.case_referrals
      (user_id, assessment_id, questionnaire_id, health_center_id, triggered_by, reasons, status, created_at, updated_at)
    VALUES
      ($1::int, $2::int, $3::int, $4::int, $5::text, $6::jsonb, $7::text, NOW(), NOW())
    RETURNING
      id, user_id, assessment_id, questionnaire_id, health_center_id, triggered_by, reasons, status, created_at, updated_at;
  `;

  const params = [
    userId,
    assessmentId ?? null,
    questionnaireId ?? null,
    healthCenterId ?? null,
    (triggeredBy || 'system'),
    _reasons,
    _status,
  ];

  try {
    const { rows } = await pool.query(sql, params);
    const row = rows[0];
    console.log('[PG.createReferral] created row.id =', row?.id);
    return row;
  } catch (err) {
    console.error('[PG.createReferral][ERR]', err?.message || err, { sql, params });
    throw err;
  }
}

/**
 * อัปเดตสถานะเคส (เวอร์ชันเก่าให้คงไว้ แต่เพิ่ม updated_at)
 */
async function updateStatus({ id, status }) {
  const _status = safeStatus(status);
  const sql = `
    UPDATE public.case_referrals
       SET status = $2::text,
           updated_at = NOW()
     WHERE id = $1::int
   RETURNING id, user_id, assessment_id, questionnaire_id, health_center_id, triggered_by, reasons, status, created_at, updated_at;
  `;
  try {
    console.log('[PG.updateStatus] id=', id, 'status=', _status);
    const { rows } = await pool.query(sql, [id, _status]);
    return rows[0] || null;
  } catch (err) {
    console.error('[PG.updateStatus][ERR]', err?.message || err, { id, status: _status });
    throw err;
  }
}

/**
 * เคสเปิดค้างของ user (รวม in_progress เข้าไปด้วย)
 */
async function findOpenByUser(userId) {
  const sql = `
    SELECT *
    FROM public.case_referrals
    WHERE user_id = $1
      AND status IN ('pending','in_progress','acknowledged')
    ORDER BY id DESC
    LIMIT 1;
  `;
  const { rows } = await pool.query(sql, [userId]);
  return rows[0] || null;
}

/**
 * merge ข้อมูลเข้าเคส (ไม่ทับของเดิมถ้ามีแล้ว)
 */
async function mergeIntoReferral({ id, assessmentId, questionnaireId, healthCenterId, triggeredBy }) {
  const sql = `
    UPDATE public.case_referrals
       SET
         assessment_id    = COALESCE(assessment_id, $2::int),
         questionnaire_id = COALESCE(questionnaire_id, $3::int),
         health_center_id = COALESCE(health_center_id, $4::int),
         triggered_by     = COALESCE(triggered_by, $5::text),
         updated_at       = NOW()
     WHERE id = $1::int
   RETURNING *;
  `;
  const params = [
    id,
    assessmentId ?? null,
    questionnaireId ?? null,
    healthCenterId ?? null,
    triggeredBy ?? null,
  ];
  const { rows } = await pool.query(sql, params);
  return rows[0] || null;
}

/**
 * กำหนดหน่วยงาน (หลังผู้ใช้เลือกในแชท)
 */
async function assignCenter({ id, healthCenterId }) {
  const sql = `
    UPDATE public.case_referrals
       SET health_center_id = $2::int,
           updated_at = NOW()
     WHERE id = $1::int
   RETURNING id, user_id, assessment_id, questionnaire_id, health_center_id, triggered_by, reasons, status, created_at, updated_at;
  `;

  try {
    console.log('[PG.assignCenter] params =', { id, healthCenterId });
    const { rows } = await pool.query(sql, [id, healthCenterId]);
    return rows[0] || null;
  } catch (err) {
    console.error('[PG.assignCenter][ERR]', err?.message || err, { id, healthCenterId });
    throw err;
  }
}

/**
 * รายการเคสของผู้ใช้ (JOIN ชื่อตาราง health_center ให้ "สอดคล้อง" ทั้งไฟล์)
 * หมายเหตุ: ถ้าชื่อตารางของคุณคือ public.health_centers ให้แก้ทั้งสองที่ให้ตรงกัน
 */
async function listByUser(userId, limit = 50, offset = 0) {
  const safeLimit = Math.min(Math.max(parseInt(limit, 10) || 50, 1), 200);
  const safeOffset = Math.max(parseInt(offset, 10) || 0, 0);

  const sql = `
    SELECT
      r.*,
      hc.name  AS health_center_name,
      hc.phone AS health_center_phone,
      hc.fb_page,
      hc.address
    FROM public.case_referrals r
    LEFT JOIN public.health_center hc ON hc.id = r.health_center_id
    WHERE r.user_id = $1::int
    AND r.health_center_id IS NOT NULL
    ORDER BY r.id DESC
    LIMIT $2::int OFFSET $3::int;
  `;

  try {
    console.log('[PG.listByUser] userId=', userId, 'limit=', safeLimit, 'offset=', safeOffset);
    const { rows } = await pool.query(sql, [userId, safeLimit, safeOffset]);
    return rows;
  } catch (err) {
    console.error('[PG.listByUser][ERR]', err?.message || err, { userId, safeLimit, safeOffset });
    throw err;
  }
}

/**
 * ดึงเคสตาม id
 */
async function getById(id) {
  const sql = `
    SELECT
      r.*,
      hc.name  AS health_center_name,
      hc.phone AS health_center_phone,
      hc.fb_page,
      hc.address
    FROM public.case_referrals r
    LEFT JOIN public.health_center hc ON hc.id = r.health_center_id
    WHERE r.id = $1::int
    LIMIT 1;
  `;

  try {
    console.log('[PG.getById] id=', id);
    const { rows } = await pool.query(sql, [id]);
    return rows[0] || null;
  } catch (err) {
    console.error('[PG.getById][ERR]', err?.message || err, { id });
    throw err;
  }
}

/** ดึงรายการทั้งหมดของ user (เรียงใหม่สุดก่อน) พร้อมชื่อศูนย์ */
async function listReferralsByUser(userId, { limit = 100, offset = 0 } = {}) {
  const sql = `
    SELECT cr.id, cr.user_id, cr.assessment_id, cr.questionnaire_id,
           cr.health_center_id, hc.name AS health_center_name,
           cr.triggered_by, cr.reasons, cr.status, cr.created_at, cr.updated_at
    FROM public.case_referrals cr
    LEFT JOIN public.health_center hc ON hc.id = cr.health_center_id
    WHERE cr.user_id = $1 AND cr.health_center_id IS NOT NULL
    ORDER BY cr.created_at DESC, cr.id DESC
    LIMIT $2 OFFSET $3;
  `;
  const { rows } = await pool.query(sql, [userId, limit, offset]);
  return rows;
}

/** ดึงสถานะล่าสุด “ต่อศูนย์” ของ user (สรุป) */
async function listLatestPerCenter(userId) {
  const sql = `
    SELECT DISTINCT ON (cr.health_center_id)
           cr.health_center_id, hc.name AS health_center_name,
           cr.id, cr.user_id, cr.assessment_id, cr.questionnaire_id,
           cr.triggered_by, cr.reasons, cr.status, cr.created_at, cr.updated_at
    FROM public.case_referrals cr
    LEFT JOIN public.health_center hc ON hc.id = cr.health_center_id
    WHERE cr.user_id = $1 AND cr.health_center_id IS NOT NULL
    ORDER BY cr.health_center_id, cr.created_at DESC, cr.id DESC;
  `;
  const { rows } = await pool.query(sql, [userId]);
  return rows;
}

/** อัปเดตสถานะ (ใช้ใน controller ใหม่) */
async function updateReferralStatus(referralId, status) {
  const _status = safeStatus(status);
  const sql = `
    UPDATE public.case_referrals
    SET status = $2, updated_at = NOW()
    WHERE id = $1
    RETURNING id, user_id, assessment_id, questionnaire_id,
              health_center_id, status, triggered_by, reasons, created_at, updated_at;
  `;
  const { rows } = await pool.query(sql, [referralId, _status]);
  return rows[0] || null;
}

// ===== NEW: รายชื่อศูนย์ทั้งหมด (id, name) =====
async function listAllCenters() {
  const sql = `
    SELECT id, name
    FROM public.health_center
    ORDER BY name ASC;
  `;
  const { rows } = await pool.query(sql);
  return rows;
}

// ===== NEW: เคสของศูนย์ (อ่านอย่างเดียว) =====
async function listReferralsByCenter(healthCenterId, { limit = 200, offset = 0 } = {}) {
  const sql = `
    SELECT r.id, r.user_id, 
           u.username AS user_name,               -- ⭐ ชื่อผู้ใช้ (ปรับให้ตรงกับคอลัมน์จริง เช่น u.full_name)
           r.assessment_id, r.questionnaire_id,
           r.health_center_id, hc.name AS health_center_name,
           r.triggered_by, r.reasons, r.status, r.created_at, r.updated_at
    FROM public.case_referrals r
    LEFT JOIN public.health_center hc ON hc.id = r.health_center_id
    LEFT JOIN public.users u         ON u.id = r.user_id      -- ⭐ JOIN ตาราง user
    WHERE r.health_center_id = $1
    ORDER BY r.created_at DESC, r.id DESC
    LIMIT $2 OFFSET $3;
  `;
  const { rows } = await pool.query(sql, [healthCenterId, limit, offset]);
  return rows;
}

module.exports = {
  createReferral,
  updateStatus,
  assignCenter,
  findOpenByUser,
  mergeIntoReferral,
  listByUser,
  getById,
  listReferralsByUser,
  listLatestPerCenter,
  updateReferralStatus,
  listAllCenters,
  listReferralsByCenter,
};
