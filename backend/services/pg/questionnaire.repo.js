// backend/services/pg/questionnaire.repo.js
const pool = require('../../config/db_pg');

// ---------- READ (เดิม) ----------
async function getQuestionnaireByCode(code) {
  const { rows } = await pool.query(`
    SELECT id, code, name_th, description
    FROM public.questionnaires
    WHERE code = $1
    LIMIT 1
  `, [code]);
  return rows[0] || null;
}

async function getQuestionsByQuestionnaireId(qnrId) {
  const { rows } = await pool.query(`
    SELECT q.id, q.q_no, q.text_th
    FROM public.questions q
    WHERE q.questionnaire_id = $1
    ORDER BY q.q_no ASC
  `, [qnrId]);
  return rows;
}

async function getOptionsByQuestionId(qId) {
  const { rows } = await pool.query(`
    SELECT id, label_th, value_code, score, order_no
    FROM public.question_options
    WHERE question_id = $1
    ORDER BY order_no ASC
  `, [qId]);
  return rows;
}

// ---------- HELPERS ----------
async function getQuestionnaireIdByCode(code) {
  const { rows } = await pool.query(
    `SELECT id FROM public.questionnaires WHERE code=$1 LIMIT 1`,
    [code]
  );
  return rows[0]?.id || null;
}

// ---------- WRITE / WORKFLOW ----------
async function startAssessment({ userId, questionnaireCode }) {
  const qid = await getQuestionnaireIdByCode(questionnaireCode);
  if (!qid) throw new Error('questionnaire_not_found');
  const { rows } = await pool.query(
    `INSERT INTO public.assessments (user_id, questionnaire_id, started_at, total_score)
     VALUES ($1,$2,NOW(),0)
     RETURNING *`,
    [userId, qid]
  );
  return rows[0];
}

async function ensureActiveAssessment({ userId, questionnaireCode }) {
  const qid = await getQuestionnaireIdByCode(questionnaireCode);
  if (!qid) throw new Error('questionnaire_not_found');

  const r0 = await pool.query(
    `SELECT * FROM public.assessments
     WHERE user_id=$1 AND questionnaire_id=$2 AND finished_at IS NULL
     ORDER BY id DESC LIMIT 1`,
    [userId, qid]
  );
  if (r0.rowCount) return r0.rows[0];

  // ยังไม่มี active → สร้างใหม่
  const r1 = await pool.query(
    `INSERT INTO public.assessments (user_id, questionnaire_id, started_at, total_score)
     VALUES ($1,$2,NOW(),0)
     RETURNING *`,
    [userId, qid]
  );
  return r1.rows[0];
}

async function getQuestionByNo({ questionnaireCode, qNo }) {
  const qid = await getQuestionnaireIdByCode(questionnaireCode);
  if (!qid) throw new Error('questionnaire_not_found');

  const { rows } = await pool.query(
    `SELECT id FROM public.questions
     WHERE questionnaire_id=$1 AND q_no=$2
     LIMIT 1`,
    [qid, qNo]
  );
  return rows[0] || null;
}

// จับคู่ raw_text กับ label_th แบบง่าย (เทียบตรงตัว + normalize)
async function findOptionIdByText({ questionId, rawText }) {
  const t = (rawText || '').trim();
  if (!t) return null;

  const { rows } = await pool.query(
    `SELECT id, label_th FROM public.question_options WHERE question_id=$1`,
    [questionId]
  );

  const eq = rows.find(r => (r.label_th || '').trim() === t);
  if (eq) return eq.id;

  const norm = s => (s || '').toLowerCase().replace(/\s+/g, '');
  const nt = norm(t);
  const fuzzy = rows.find(r => norm(r.label_th) === nt);
  return fuzzy?.id || null;
}

// ปิดแบบ: คำนวณ total_score จากคะแนนของ option
async function finishAssessment({ assessmentId }) {
  const { rows } = await pool.query(
    `UPDATE public.assessments a SET
        finished_at = NOW(),
        total_score = COALESCE((
          SELECT SUM(COALESCE(qo.score,0))
          FROM public.assessment_answers aa
          LEFT JOIN public.question_options qo ON qo.id = aa.option_id
          WHERE aa.assessment_id = a.id
        ), 0)
     WHERE a.id=$1
     RETURNING *`,
    [assessmentId]
  );
  return rows[0];
}

async function startAssessmentById({ userId, questionnaireId }) {
  const { rows } = await pool.query(
    `INSERT INTO public.assessments (user_id, questionnaire_id, started_at, total_score)
     VALUES ($1,$2,NOW(),0)
     RETURNING *`,
    [userId, questionnaireId]
  );
  return rows[0];
}

async function getAssessmentById(assessmentId) {
  const { rows } = await pool.query(`
    SELECT id, user_id, questionnaire_id, started_at, finished_at, total_score
    FROM public.assessments
    WHERE id = $1
    LIMIT 1
  `, [assessmentId]);
  return rows[0] || null;
}

async function getQuestionnaireById(questionnaireId) {
  const { rows } = await pool.query(`
    SELECT id, code, name_th, description
    FROM public.questionnaires
    WHERE id = $1
    LIMIT 1
  `, [questionnaireId]);
  return rows[0] || null;
}

// (ทางเลือก) เอา assessment ที่ "จบแล้ว" ล่าสุดของผู้ใช้ในแบบสอบถามนั้น
async function getLastFinishedAssessment(userId, questionnaireId) {
  const { rows } = await pool.query(`
    SELECT id, user_id, questionnaire_id, started_at, finished_at, total_score
    FROM public.assessments
    WHERE user_id = $1
      AND questionnaire_id = $2
      AND finished_at IS NOT NULL
    ORDER BY finished_at DESC NULLS LAST, started_at DESC
    LIMIT 1
  `, [userId, questionnaireId]);
  return rows[0] || null;
}

async function getLevelLabelTh(questionnaireId, levelKey) {
  const sql = `
    SELECT level_label_th
    FROM public.questionnaire_level_rules
    WHERE questionnaire_id = $1
      AND level_key = $2
    ORDER BY priority ASC
    LIMIT 1;
  `;
  const { rows } = await pool.query(sql, [questionnaireId, levelKey]);
  return rows[0]?.level_label_th || null;
}


// บันทึกคำตอบ (กันซ้ำข้อเดิม)
async function insertAnswer({
  assessmentId,
  questionId,
  optionId,
  rawText,
  score,          // <- ใช้ชื่อ score (int|null)
  provider,       // <- 'openai' | 'anthropic' | ...
  modelName,      // <- ชื่อรุ่น
  latencyMs,      // <- int
  meta,           // <- object จะ cast เป็น jsonb
}) {
  await pool.query('BEGIN');
  try {
    await pool.query(
      `DELETE FROM public.assessment_answers
       WHERE assessment_id=$1 AND question_id=$2`,
      [assessmentId, questionId]
    );
    await pool.query(
      `INSERT INTO public.assessment_answers
       (assessment_id, question_id, option_id, raw_text,
        score, answered_at, provider, model_name, latency_ms, meta)
       VALUES ($1,$2,$3,$4,$5,NOW(),$6,$7,$8,$9)`,
      [
        assessmentId,
        questionId,
        optionId ?? null,
        rawText ?? null,
        (score == null ? null : Number(score)),
        provider ?? null,
        modelName ?? null,
        (latencyMs == null ? null : Number(latencyMs)),
        meta ? JSON.stringify(meta) : null,   // pg: jsonb
      ]
    );
    await pool.query('COMMIT');
  } catch (e) {
    await pool.query('ROLLBACK');
    throw e;
  }
}

module.exports = {
  // read (เดิม)
  getQuestionnaireByCode,
  getQuestionsByQuestionnaireId,
  getOptionsByQuestionId,

  // read (ใหม่)
  getAssessmentById,
  getQuestionnaireById,
  getLastFinishedAssessment, // optional
  getLevelLabelTh,

  // helpers + workflow (เดิม)
  getQuestionnaireIdByCode,
  startAssessment,
  ensureActiveAssessment,
  getQuestionByNo,
  findOptionIdByText,

  // write (เดิม)
  startAssessmentById,
  insertAnswer,
  finishAssessment,
};
