// backend/services/pg/risk.repo.js
const pool = require('../../config/db_pg');

// ใช้ rule ตามคะแนนจาก questionnaire_level_rules
async function getRuleByScore(questionnaireId, totalScore) {
  const q = `
    SELECT id, questionnaire_id, score_min, score_max, level_key, level_label_th, priority
    FROM questionnaire_level_rules
    WHERE questionnaire_id = $1
      AND $2 BETWEEN COALESCE(score_min, -2147483648) AND COALESCE(score_max, 2147483647)
    ORDER BY (score_max - score_min) ASC NULLS LAST
    LIMIT 1
  `;
  const { rows } = await pool.query(q, [questionnaireId, totalScore]);
  return rows[0] || null;
}

/**
 * อัปเดตระดับความเสี่ยงลง risk_summary แบบ 1 แถวต่อ user:
 * - ถ้ายังไม่มีแถวของ user_id → insert
 * - ถ้ามีแล้ว → update เฉพาะคอลัมน์ของแบบสอบถามนั้น + last_updated
 *
 * @param {number} userId
 * @param {string} questionnaireCode - หนึ่งใน '2Q' | 'PHQ9' | '8Q' | 'GAD7' | 'ST5'
 * @param {string|null} levelName    - เช่น 'normal' | 'mild' | 'severe' ... (ตาม rules)
 */
async function upsertRiskLevel(userId, questionnaireCode, levelName) {
  const colMap = {
    '2Q':  'level_2q',
    'PHQ9':'level_phq9',
    '8Q':  'level_8q',
    'GAD7':'level_gad7',
    'ST5': 'level_st5',
  };
  const col = colMap[questionnaireCode];
  if (!col) throw new Error(`Unsupported questionnaire code: ${questionnaireCode}`);

  const q = `
    INSERT INTO risk_summary (user_id, ${col}, last_updated)
    VALUES ($1, $2, NOW())
    ON CONFLICT (user_id)
    DO UPDATE SET ${col} = EXCLUDED.${col},
                  last_updated = NOW()
    RETURNING *;
  `;
  const { rows } = await pool.query(q, [userId, levelName]);
  return rows[0] || null;
}

module.exports = {
  getRuleByScore,
  upsertRiskLevel,
};
