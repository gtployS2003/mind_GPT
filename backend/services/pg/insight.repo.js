// backend/services/pg/insight.repo.js
const pool = require('../../config/db_pg');

function normalizeCategories(input) {
  if (Array.isArray(input)) return input.map(String);
  if (typeof input === 'string' && input.trim()) {
    // เผื่อส่งมาเป็น "a,b,c"
    return input.split(',').map(s => s.trim()).filter(Boolean);
  }
  return []; // ค่าเริ่มต้นเป็นอาร์เรย์ว่าง
}

module.exports = {
  // ใช้ใน controller เป็น fallback หากไม่ได้ส่ง assessmentId มา
  async getLatestAssessmentIdByUserId(userId) {
    const sql = `
      SELECT id
      FROM public.assessments
      WHERE user_id = $1
      ORDER BY finished_at DESC
      LIMIT 1;
    `;
    const { rows } = await pool.query(sql, [userId]);
    return rows[0]?.id || null;
  },

  async create({ userId, assessmentId, text, categories, referralFlag }) {
    const cats = normalizeCategories(categories);

    const q = `
      INSERT INTO public.conversation_insights
        (user_id, assessment_id, insight_text, categories, referral_flag, created_at)
      VALUES ($1, $2, $3, $4::text[], $5, NOW())
      RETURNING *;
    `;

    const params = [
      Number(userId),
      assessmentId ? Number(assessmentId) : null,
      String(text || '').trim(),
      cats,
      !!referralFlag
    ];

try {
  const { rows } = await pool.query(q, params);
  return rows[0];
} catch (err) {
  console.error('[INSIGHT/REPO] insert error:', err);
  throw err;
}

  },

  async listByUser(userId) {
    const q = `
      SELECT *
      FROM public.conversation_insights
      WHERE user_id = $1
      ORDER BY created_at DESC NULLS LAST, id DESC;
    `;
    const { rows } = await pool.query(q, [Number(userId)]);
    return rows;
  }
};
