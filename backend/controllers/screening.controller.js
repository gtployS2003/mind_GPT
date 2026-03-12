// backend/controllers/screening.controller.js

const repo = require('../services/pg/questionnaire.repo');
const riskService = require('../services/risk.service');

/**
 * GET /api/screening/qnr/:code
 * คืนข้อมูล meta ของแบบสอบถาม: { id, code, name_th, description }
 */
exports.getQuestionnaireByCode = async (req, res) => {
  try {
    const code = String(req.params.code || '').toUpperCase();
    if (!code) return res.status(400).json({ error: 'missing_code' });

    const qnr = await repo.getQuestionnaireByCode(code);
    if (!qnr) return res.status(404).json({ error: 'questionnaire_not_found' });

    return res.json(qnr);
  } catch (e) {
    return res.status(500).json({ error: e.message });
  }
};

/**
 * GET /api/screening/qnr/:code/questions
 * คืนรายการคำถามของชุดนั้น ๆ: { questionnaire_id, rows: [{id,q_no,text_th}, ...] }
 */
exports.getQuestionsByCode = async (req, res) => {
  try {
    const code = String(req.params.code || '').toUpperCase();
    if (!code) return res.status(400).json({ error: 'missing_code' });

    const qnr = await repo.getQuestionnaireByCode(code);
    if (!qnr) return res.status(404).json({ error: 'questionnaire_not_found' });

    const rows = await repo.getQuestionsByQuestionnaireId(qnr.id);
    return res.json({ questionnaire_id: qnr.id, rows });
  } catch (e) {
    return res.status(500).json({ error: e.message });
  }
};

/**
 * GET /api/screening/question/:id/options
 * คืนตัวเลือกของคำถาม: { question_id, rows: [{id,label_th,value_code,score,order_no}, ...] }
 */
exports.getOptionsByQuestionId = async (req, res) => {
  try {
    const qid = Number(req.params.id);
    if (!qid) return res.status(400).json({ error: 'invalid_question_id' });

    const rows = await repo.getOptionsByQuestionId(qid);
    return res.json({ question_id: qid, rows });
  } catch (e) {
    return res.status(500).json({ error: e.message });
  }
};

// POST /api/screening/assessments  body: { questionnaireId }
exports.createAssessment = async (req, res) => {
  try {
    const userId = req.user?.id;
    const { questionnaireId } = req.body || {};
    if (!userId) return res.status(401).json({ message: 'unauthorized' });
    if (!questionnaireId) return res.status(400).json({ message: 'missing_questionnaire_id' });

    console.log('[createAssessment]', { userId, questionnaireId });

    const row = await repo.startAssessmentById({
      userId,
      questionnaireId: Number(questionnaireId),
    });
    return res.status(201).json({ id: row.id });
  } catch (e) {
    console.error('createAssessment error', e);
    return res.status(500).json({ message: e.message || 'internal_error' });
  }
};

// POST /api/screening/assessments/:id/answers
// body: { questionId, optionId?, rawText?, score? }
exports.appendAnswer = async (req, res) => {
  try {
    const assessmentId = Number(req.params.id);
    const {
      questionId, optionId, rawText, score,
      provider, modelName, latencyMs, meta
    } = req.body || {};
    if (!assessmentId || !questionId) {
      return res.status(400).json({ message: 'missing_params' });
    }

    console.log('[appendAnswer]', {
  assessmentId, questionId, optionId, rawText,
  score, provider, modelName, latencyMs
});

    await repo.insertAnswer({
      assessmentId,
      questionId: Number(questionId),
      optionId: optionId == null ? null : Number(optionId),
      rawText: rawText || null,
      score: score == null ? null : Number(score),      // <- ใช้ชื่อ score
      provider: provider || null,
      modelName: modelName || null,
      latencyMs: latencyMs == null ? null : Number(latencyMs),
      meta: (meta && typeof meta === 'object') ? meta : null,                                // json จะถูก cast เป็น jsonb
    });

    return res.status(201).json({ ok: true });
  } catch (e) {
    console.error('appendAnswer error', e);
    return res.status(500).json({ message: e.message || 'internal_error' });
  }
};

/**
 * POST /api/screening/start
 * body: { questionnaireCode: 'PHQ9' | '2Q' | '8Q' | 'GAD7' | 'ST5' }
 * return: { assessmentId }
 */
exports.startAssessment = async (req, res) => {
  try {
    const userId = req.user?.id;
    const { questionnaireCode } = req.body || {};
    if (!userId) return res.status(401).json({ error: 'unauthorized' });
    if (!questionnaireCode) {
      return res.status(400).json({ error: 'missing_questionnaire_code' });
    }

    const row = await repo.startAssessment({ userId, questionnaireCode });
    return res.json({ assessmentId: row.id });
  } catch (e) {
    console.error('startAssessment error', e);
    return res.status(500).json({ error: 'internal_error' });
  }
};

/**
 * POST /api/screening/answer
 * body: { questionnaireCode, qNo, rawText?, optionId?, score? }
 * หมายเหตุ: จะหา/สร้าง assessment ที่ยังไม่ปิดของ user+แบบ แล้ว INSERT คำตอบ
 */
exports.saveAnswer = async (req, res) => {
  try {
    const userId = req.user?.id;
    const {
      questionnaireCode, qNo, rawText, optionId, score,
      provider, modelName, latencyMs, meta
    } = req.body || {};
    if (!userId) return res.status(401).json({ error: 'unauthorized' });
    if (!questionnaireCode || !qNo) {
      return res.status(400).json({ error: 'missing_params' });
    }

    // หา/สร้าง assessment ที่ active
    const assessment = await repo.ensureActiveAssessment({ userId, questionnaireCode });

    // map qNo -> question_id
    const q = await repo.getQuestionByNo({ questionnaireCode, qNo });
    if (!q) return res.status(400).json({ error: 'invalid_qNo' });

    // ถ้า client ไม่ส่ง optionId มา ให้พยายามแม็พจาก rawText กับ label_th
    let optId = optionId;
    if (!optId && rawText) {
      optId = await repo.findOptionIdByText({ questionId: q.id, rawText });
    }

    await repo.insertAnswer({
      assessmentId: assessment.id,
      questionId: q.id,
      optionId: optId || null,
      rawText: rawText || null,
      score: score == null ? null : Number(score),      // <- ใช้ชื่อ score
      provider: provider || null,
      modelName: modelName || null,
      latencyMs: latencyMs == null ? null : Number(latencyMs),
      meta: (meta && typeof meta === 'object') ? meta : null,
    });

    return res.json({ ok: true, assessmentId: assessment.id });
  } catch (e) {
    console.error('saveAnswer error', e);
    return res.status(500).json({ error: 'internal_error' });
  }
};

/**
 * POST /api/screening/finish
 * body: { assessmentId }
 * จะคำนวณ total_score และปิด finished_at
 */
exports.finishAssessment = async (req, res) => {
  try {
    const assessmentId = Number(req.params.id);
    if (!assessmentId) return res.status(400).json({ message: 'missing_assessment_id' });

    console.log('[finishAssessment]', { assessmentId });

    // 1) ปิดแบบสอบถาม + รวมคะแนน
    const a = await repo.finishAssessment({ assessmentId });

    // 2) อัปเดต risk_summary ตามคะแนนรวมที่เพิ่งคำนวณ
    const risk = await riskService.updateRiskFromAssessment(a.id);

    return res.json({ ok: true, assessment: a, risk });
  } catch (e) {
    console.error('finishAssessment error', e);
    return res.status(500).json({ message: e.message || 'internal_error' });
  }
};

// POST /api/screening/finish  body: { assessmentId }
exports.finishAssessmentLegacy = async (req, res) => {
  try {
    const { assessmentId } = req.body || {};
    if (!assessmentId) return res.status(400).json({ error: 'missing_assessment_id' });

    // 1) ปิดแบบสอบถาม + รวมคะแนน
    const a = await repo.finishAssessment({ assessmentId: Number(assessmentId) });

    // 2) อัปเดต risk_summary
    const risk = await riskService.updateRiskFromAssessment(a.id);

    return res.json({ ok: true, assessment: a, risk });
  } catch (e) {
    console.error('finishAssessmentLegacy error', e);
    return res.status(500).json({ error: e.message || 'internal_error' });
  }
};