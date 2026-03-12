// backend/services/risk.service.js

// ถ้าไฟล์นี้อยู่ที่ backend/services/risk.service.js
// path ไปยัง db_pg ถูกแล้ว (services -> config)
const pool = require('../config/db_pg');

// repos ชั้น PG
const { getRuleByScore, upsertRiskLevel } = require('./pg/risk.repo');
const questionnaireRepo = require('./pg/questionnaire.repo');
const { normalizeLevelForSummary } = require('../utils/enum.normalize');

/**
 * อ่าน risk_summary ของ user (คาดว่ามี 1 แถวต่อ user)
 */
async function getLatestRiskSummaryByUserId(userId) {
  const sql = `
    SELECT user_id, level_2q, level_phq9, level_8q, level_gad7, level_st5, last_updated
    FROM public.risk_summary
    WHERE user_id = $1
    LIMIT 1;
  `;
  const { rows } = await pool.query(sql, [userId]);
  return rows[0] || null;
}

/**
 * คืนค่า needsAssessment = true ถ้าเกิน 14 วัน (หรือไม่เคยมีข้อมูล)
 */
function computeNeedsAssessment(row) {
  if (!row) return { needsAssessment: true, daysSince: null };
  const last = new Date(row.last_updated);
  const now = new Date();
  const diffDays = Math.floor((now - last) / (1000 * 60 * 60 * 24));
  return { needsAssessment: diffDays > 14, daysSince: diffDays };
}

/**
 * เรียกใช้หลัง "จบแบบสอบถาม" เพื่ออัปเดตระดับความเสี่ยงใน risk_summary
 * 1) ดึง assessment (user_id, questionnaire_id, total_score, finished_at)
 * 2) หา questionnaire code (เช่น 'PHQ9', '2Q', '8Q', 'GAD7', 'ST5')
 * 3) map คะแนน -> rule -> level_key
 * 4) upsert เฉพาะคอลัมน์ของ code นั้นใน risk_summary
 */
async function updateRiskFromAssessment(assessmentId) {
  // 1) get assessment
  const a = await questionnaireRepo.getAssessmentById(assessmentId);
  if (!a) throw new Error(`Assessment ${assessmentId} not found`);
  if (!a.finished_at) {
    return { skipped: true, reason: 'assessment_not_finished' };
  }

  const userId = Number(a.user_id);
  const questionnaireId = Number(a.questionnaire_id);
  const totalScore = Number(a.total_score ?? 0);

  // 2) get questionnaire code
  const qn = await questionnaireRepo.getQuestionnaireById(questionnaireId);
  if (!qn || !qn.code) {
    throw new Error(`Questionnaire ${questionnaireId} has no code`);
  }
  const code = qn.code.toUpperCase(); // ex. 'PHQ9', '2Q', '8Q', 'GAD7', 'ST5'

  // 3) find rule by score
  const rule = await getRuleByScore(questionnaireId, totalScore);
  const levelNameRaw = rule?.level_key ?? null;
  const levelName = normalizeLevelForSummary(code, levelNameRaw);

  // 4) upsert into risk_summary (one row per user)
  const saved = await upsertRiskLevel(userId, code, levelName);

  return {
    updated: true,
    userId,
    questionnaireId,
    questionnaireCode: code,
    totalScore,
    levelName,
    levelNameRaw,
    riskRow: saved,
  };
}

/**
 * (ทางเลือก) ใช้เมื่อต้อง re-calc เฉพาะคู่ (user, questionnaire) ที่รู้จักอยู่แล้ว
 */
async function recomputeRiskForUserAndQuestionnaire(userId, questionnaireId) {
  // หา assessment ล่าสุดของคู่ (user, questionnaire) นั้น
  const a = await questionnaireRepo.getLastFinishedAssessment(userId, questionnaireId);
  if (!a) return { skipped: true, reason: 'no_finished_assessment' };
  return updateRiskFromAssessment(a.id);
}

module.exports = {
  getLatestRiskSummaryByUserId,
  computeNeedsAssessment,
  updateRiskFromAssessment,
  recomputeRiskForUserAndQuestionnaire, // optional
};
