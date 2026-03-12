// backend/controllers/summary.controller.js
const summaryService = require('../services/summary.service');
const { makeDbExplanations } = require('../services/explanation-db.service'); // ✅ NEW

/** helper: แปลงค่าเป็น boolean จาก query string */
function asBool(v, def = false) {
  if (v === undefined) return def;
  const s = String(v).toLowerCase();
  return s === '1' || s === 'true' || s === 'yes';
}

/** helper: ดึง userId จาก params หรือใช้ token ถ้า params เป็น 'me' หรือว่าง */
function resolveUserId(req) {
  const raw = (req.params.userId || '').trim();
  if (!raw || raw.toLowerCase() === 'me') return Number(req.user?.id || req.user?.uid);
  const id = Number.parseInt(raw, 10);
  return Number.isFinite(id) && id > 0 ? id : NaN;
}



/**
 * LEGACY: คงของเดิมไว้ (BE คำนวณกฎ + reasons + centers ให้เสร็จ)
 * GET /api/summary/:userId?includeExplain=true|false
 */
exports.getUserSummary = async (req, res) => {
  try {
    const userId = resolveUserId(req);
    if (!Number.isInteger(userId) || userId <= 0) {
      return res.status(400).json({ error: 'userId is required' });
    }

    const includeExplain = asBool(req.query.includeExplain, true); // ✅ NEW
    const base = await summaryService.buildSummary(userId);

    // ✅ แนบคำอธิบายจาก DB (ไม่ใช้ LLM)
    const explanations = includeExplain ? await makeDbExplanations(userId) : undefined;

    return res.json({
      ...base,
      ...(includeExplain ? { explanations } : {}), // { overview, byTest: {...} }
    });
  } catch (err) {
    console.error('getUserSummary error:', err);
    return res.status(500).json({
      error: 'internal_error',
      message: err.message,
      code: err.code,
      detail: err.detail,
      where: err.where,
      stack: err.stack,
    });
  }
};

/**
 * NEW: โหมด “ข้อมูลดิบ” ให้ FE ใช้เอง
 * GET /api/summary/:userId/raw?upsertRisk=true|false&includeExplain=true|false
 *   - upsertRisk (default=true): อัปเดต risk_summary ด้วย enum ที่ normalize แล้ว
 */
exports.getUserSummaryRaw = async (req, res) => {
  try {
    const userId = resolveUserId(req);
    if (!Number.isInteger(userId) || userId <= 0) {
      return res.status(400).json({ error: 'userId is required' });
    }

    const upsertRisk = asBool(req.query.upsertRisk, true);
    const includeExplain = asBool(req.query.includeExplain, true);

    const base = await summaryService.buildSummaryRaw(userId, { upsertRisk });
    const explanations = includeExplain ? await makeDbExplanations(userId) : undefined; // ✅

    return res.json({
      ...base, // { scores, answersBySet, lastAssessmentIds, levels }
      ...(includeExplain ? { explanations } : {}),
    });
  } catch (err) {
    console.error('getUserSummaryRaw error:', err);
    return res.status(500).json({
      error: 'internal_error',
      message: err.message,
      code: err.code,
      detail: err.detail,
      where: err.where,
      stack: err.stack,
    });
  }
};

/**
 * OPTIONAL: single endpoint รองรับโหมดผ่าน query (?mode=raw)
 * GET /api/summary/:userId?mode=raw&upsertRisk=false&includeExplain=true
 */
exports.getUserSummarySmart = async (req, res) => {
  const mode = String(req.query.mode || '').toLowerCase();
  if (mode === 'raw') return exports.getUserSummaryRaw(req, res);
  return exports.getUserSummary(req, res);
};


