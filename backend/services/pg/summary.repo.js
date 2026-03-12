const pool = require('../../config/db_pg');

module.exports = {
  // ดึง assessment ล่าสุดของผู้ใช้ + แบบสอบถามนั้น ๆ ที่ "ปิดแล้ว"
  async getLatestAssessmentIdByUser(userId, questionnaireId) {
    const q = `
      SELECT id
      FROM public.assessments
      WHERE user_id = $1
        AND questionnaire_id = $2
        AND finished_at IS NOT NULL
      ORDER BY finished_at DESC NULLS LAST, started_at DESC
      LIMIT 1`;
    const { rows } = await pool.query(q, [userId, questionnaireId]);
    return rows[0]?.id || null;
  },

  // อ่านคะแนนจากตาราง assessments โดยตรง (หลัง finish แล้วมี total_score)
  async getAssessmentTotal(assessmentId) {
    const q = `
      SELECT id AS assessment_id, user_id, questionnaire_id, COALESCE(total_score,0) AS total_score
      FROM public.assessments
      WHERE id = $1
      LIMIT 1`;
    const { rows } = await pool.query(q, [assessmentId]);
    return rows[0] || null;
  },
  
  // ถ้าตารางของคุณมี level_code, severity ด้วยก็ SELECT เพิ่มได้
  async getLevelByScore(questionnaireId, totalScore) {
  const q = `
    SELECT level_key, level_label_th, score_min, score_max
    FROM public.questionnaire_level_rules
    WHERE questionnaire_id = $1
      AND $2 BETWEEN score_min AND score_max
    ORDER BY score_max - score_min ASC NULLS LAST
    LIMIT 1`;
  const { rows } = await pool.query(q, [questionnaireId, totalScore]);
  return rows[0] || null;
},

  // ดึงคะแนนรายข้อสำหรับตรรกะ referral
  async getItemScores(assessmentId, questionnaireId, qNos) {
    const q = `
      SELECT q.q_no, COALESCE(qo.score,0) AS score
      FROM public.assessment_answers aa
      JOIN public.assessments a ON a.id = aa.assessment_id
      JOIN public.questions q   ON q.id = aa.question_id
      LEFT JOIN public.question_options qo ON qo.id = aa.option_id
      WHERE a.id = $1
        AND q.questionnaire_id = $2
        AND q.q_no = ANY($3::int[])
      ORDER BY q.q_no`;
    const { rows } = await pool.query(q, [assessmentId, questionnaireId, qNos]);
    return rows;
  },

  // upsert ลงตาราง risk_summary (แบบ 1 แถวต่อ user)
async upsertRiskSummary(userId, levels) {
  const l2q  = levels?.twoq   ?? null;
  const lphq = levels?.phq9   ?? null;
  const l8q  = levels?.eightq ?? null;
  const lgad = levels?.gad7   ?? null;
  const lst5 = levels?.st5    ?? null;

  // 1) UPDATE แถวเดิม (ถ้ามี)
  const sqlUpdate = `
    UPDATE public.risk_summary
    SET
      level_2q   = $1,
      level_phq9 = $2,
      level_8q   = $3,
      level_gad7 = $4,
      level_st5  = $5,
      last_updated = NOW()
    WHERE user_id = $6
    RETURNING *;
  `;
  const up = await pool.query(sqlUpdate, [l2q, lphq, l8q, lgad, lst5, userId]);
  if (up.rowCount > 0) return up.rows[0];

  // 2) ไม่มีแถว → INSERT ใหม่ (เรียงคอลัมน์ให้ตรงกับ VALUES)
  const sqlInsert = `
    INSERT INTO public.risk_summary
      (user_id, level_2q, level_phq9, level_8q, level_gad7, level_st5, last_updated)
    VALUES
      ($1,      $2,       $3,         $4,       $5,         $6,         NOW())
    RETURNING *;
  `;
  const ins = await pool.query(sqlInsert, [userId, l2q, lphq, l8q, lgad, lst5]);
  return ins.rows[0] || null;
},

  async listHealthCenters() {
    const { rows } = await pool.query(`
      SELECT id, name, phone, fb_page, address
      FROM public.health_center
      ORDER BY id ASC`);
    return rows;
  }
};

