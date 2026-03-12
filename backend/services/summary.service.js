// backend/services/summary.service.js
const repo = require('./pg/summary.repo');
const { makeDbExplanations } = require('./explanation-db.service');

// ใช้รหัส questionnaire ให้ตรงกับ DB ของคุณ
const QN = { TWOQ: 1, PHQ9: 2, EIGHTQ: 3, GAD7: 4, ST5: 6 };

/** map level_key จาก rules -> ค่าที่ DB ยอมรับตาม ENUM ของแต่ละแบบสอบถาม */
function normalizeLevelKey(qCode, key) {
  if (!key) return null;
  const k = String(key).toLowerCase();
  switch (String(qCode).toUpperCase()) {
    // PHQ-9 (id=2): none_minimal | mild | moderate | moderately_severe | severe
    case 'PHQ9': {
      if (['none', 'minimal', 'none_minimal', 'none_or_minimal', 'normal'].includes(k)) return 'none_minimal';;
      return k; // mild | moderate | severe
    }

    // 8Q (id=3): none | mild | moderate | severe
    case 'Q8': {
      if (['none_minimal', 'none_or_minimal', 'minimal', 'normal'].includes(k)) return 'none';
      return k; // mild | moderate | severe
    }

    // GAD-7 (id=4): ตารางคุณมีทั้ง none_or_slight และ none_minimal
    case 'GAD7': {
      return k; // mild | moderate | severe
    }

    // ST-5 (id=6): normal | mild | moderate | very_high | severe
    case 'ST5': {
     if (['none', 'none_minimal', 'none_or_minimal', 'minimal', 'normal', 'low'].includes(k)) return 'normal';
      return k; // mild | moderate | very_high | severe (ถ้าตรงอยู่แล้ว)
    }

    // 2Q (id=1): normal | at_risk
    case 'TWOQ': {
      if (['none', 'minimal', 'none_minimal', 'none_or_minimal', 'normal'].includes(k)) return 'normal';
      return k; // at_risk
    }

    default:
      return k;
  }
}

/** ---- helpers ที่ใช้ซ้ำ (ไม่แตะ repo เดิม) ---- */
async function scoreOne(userId, questionnaireId) {
  // assessment ล่าสุดที่ "ปิดแล้ว"
  const assessmentId = await repo.getLatestAssessmentIdByUser(userId, questionnaireId);
  if (!assessmentId) return null;

  // ใช้คะแนนจาก assessments.total_score โดยตรง
  const sum = await repo.getAssessmentTotal(assessmentId);
  if (!sum) return null;
  const rule = await repo.getLevelByScore(questionnaireId, Number(sum.total_score));

  return {
    assessmentId,
    questionnaireId,
    total: Number(sum.total_score),
    level_key:   rule?.level_key ?? null,       // เก็บค่าตาม rules
    level_label: rule?.level_label_th ?? null,  // ข้อความภาษาไทย
  };
}

async function getItemScoresMap(userId) {
  const map = {};
  const idPHQ9  = await repo.getLatestAssessmentIdByUser(userId, QN.PHQ9);
  const idGAD7  = await repo.getLatestAssessmentIdByUser(userId, QN.GAD7);

  map.phq9 = idPHQ9 ? await repo.getItemScores(idPHQ9, QN.PHQ9, [2,6,9]) : [];
  map.gad7 = idGAD7 ? await repo.getItemScores(idGAD7, QN.GAD7, [1,2])   : [];
  return map;
}

/** ---- logic ตัดสินใจ (ของเดิม) — คงไว้เพื่อ backward compatibility ---- */
function decideReferral(scores, itemScores) {
  const reasons = [];

  // 2Q
  if ((scores.twoq?.total ?? 0) >= 1) reasons.push('2Q>=1');

  // PHQ-9: ข้อ 2/6/9 = 3
  const phqItems = itemScores.phq9 || [];
  if (phqItems.some(r => [2,6,9].includes(r.q_no) && Number(r.score) === 3)) {
    reasons.push('PHQ9.item(2|6|9)=3');
  }
  // PHQ-9 >= 7 && 8Q >= 17
  if ((scores.phq9?.total ?? 0) >= 7 && (scores.eightq?.total ?? 0) >= 17) {
    reasons.push('PHQ9>=7 && 8Q>=17');
  }

  // GAD-7: > 9 หรือข้อ 1/2 = 3
  const gadItems = itemScores.gad7 || [];
  if ((scores.gad7?.total ?? 0) > 9) reasons.push('GAD7>9');
  if (gadItems.some(r => [1,2].includes(r.q_no) && Number(r.score) === 3)) {
    reasons.push('GAD7.item(1|2)=3');
  }

  // ST-5 > 7
  if ((scores.st5?.total ?? 0) > 7) reasons.push('ST5>7');

  return { needReferral: reasons.length > 0, reasons };
}

/** ===========================================================
 *  A) รูปแบบใหม่ (แนะนำใช้): ส่ง "ข้อมูลดิบ" ให้ FE ไป prompt/ตัดสินใจ/เรนเดอร์เอง
 *     - upsertRisk: true จะยังอัปเดต risk_summary ด้วย enum ที่ normalize แล้ว (ออปชัน)
 * ===========================================================*/
async function buildSummaryRaw(userId, opts = {}) {

  const {
    upsertRisk = true,
    includeExplain = true,   // << สำคัญ
  } = opts || {};
  
  // 1) หาคะแนนล่าสุดแต่ละชุด
  const s2q    = await scoreOne(userId, QN.TWOQ);
  const sphq9  = await scoreOne(userId, QN.PHQ9);
  const s8q    = await scoreOne(userId, QN.EIGHTQ);
  const sgad7  = await scoreOne(userId, QN.GAD7);
  const sst5   = await scoreOne(userId, QN.ST5);

  // 2) รายข้อที่จำเป็นต่อกฎ (FE จะใช้เองก็ได้)
  const itemScores = await getItemScoresMap(userId);

  // 3) รูปแบบ "ดิบ" ที่ FE ต้องการ
  const scores = {
    TWOQ:   s2q   ? { total: s2q.total }   : null,
    PHQ9:   sphq9 ? { total: sphq9.total } : null,
    EIGHTQ: s8q   ? { total: s8q.total }   : null,
    GAD7:   sgad7 ? { total: sgad7.total } : null,
    ST5:    sst5  ? { total: sst5.total }  : null,
  };

  const answersBySet = {
    PHQ9: itemScores.phq9?.reduce((m,r)=> (m[r.q_no]=Number(r.score), m), {}) ?? null,
    GAD7: itemScores.gad7?.reduce((m,r)=> (m[r.q_no]=Number(r.score), m), {}) ?? null,
    // TWOQ/EIGHTQ/ST5 ถ้าต้องใช้รายข้อ ให้เพิ่ม query แบบเดียวกัน
  };

  const lastAssessmentIds = {
    TWOQ:   s2q?.assessmentId   ?? null,
    PHQ9:   sphq9?.assessmentId ?? null,
    EIGHTQ: s8q?.assessmentId   ?? null,
    GAD7:   sgad7?.assessmentId ?? null,
    ST5:    sst5?.assessmentId  ?? null,
  };

  const levels = {
    TWOQ:   s2q   ? { level_key: s2q.level_key,   level_label_th: s2q.level_label }   : null,
    PHQ9:   sphq9 ? { level_key: sphq9.level_key, level_label_th: sphq9.level_label } : null,
    EIGHTQ: s8q   ? { level_key: s8q.level_key,   level_label_th: s8q.level_label }   : null,
    GAD7:   sgad7 ? { level_key: sgad7.level_key, level_label_th: sgad7.level_label } : null,
    ST5:    sst5  ? { level_key: sst5.level_key,  level_label_th: sst5.level_label }  : null,
  };

  const result = { scores, answersBySet, lastAssessmentIds, levels };

  if (includeExplain) {
    result.explanations = await makeDbExplanations(userId);  // ✅ แนบ
  }

  // 4) (ออปชัน) ยังอยากอัปเดต risk_summary ที่ฝั่ง BE ให้ FE ไปอ่านโชว์ได้
  if (upsertRisk && typeof repo.upsertRiskSummary === 'function') {
    const normalizedLevels = {
      twoq:   normalizeLevelKey('TWOQ', s2q?.level_key),
      phq9:   normalizeLevelKey('PHQ9', sphq9?.level_key),
      eightq: normalizeLevelKey('8Q',   s8q?.level_key),
      gad7:   normalizeLevelKey('GAD7', sgad7?.level_key),
      st5:    normalizeLevelKey('ST5',  sst5?.level_key),
    };
    try {
      await repo.upsertRiskSummary(userId, normalizedLevels);
    } catch (e) {
      console.error('[summary.service] upsertRiskSummary failed:', { msg: e.message, code: e.code, detail: e.detail });
    }
    return result;
  }

  // ✅ ส่งดิบให้ฝั่งหน้าบ้านไป prompt และตัดสินใจเอง
  return { scores, answersBySet, lastAssessmentIds, levels };
}

/** ===========================================================
 *  B) รูปแบบเดิม (คงไว้): BE คำนวณกฎและคืน reasons/centers ให้ด้วย
 *     - ใช้ได้กับ UI เก่า ที่ยังไม่ได้ย้าย prompt ไป FE
 * ===========================================================*/
async function buildSummary(userId) {
  const s2q    = await scoreOne(userId, QN.TWOQ);
  const sphq9  = await scoreOne(userId, QN.PHQ9);
  const s8q    = await scoreOne(userId, QN.EIGHTQ);
  const sgad7  = await scoreOne(userId, QN.GAD7);
  const sst5   = await scoreOne(userId, QN.ST5);

  const scores = { twoq: s2q, phq9: sphq9, eightq: s8q, gad7: sgad7, st5: sst5 };

  const itemScores = await getItemScoresMap(userId);
  const { needReferral, reasons } = decideReferral(scores, itemScores);
  const canAccess = !needReferral;

  // แปลงค่าให้ตรง ENUM ของ DB ก่อนอัปเดต
  const normalizedLevels = {
    twoq:   normalizeLevelKey('TWOQ', s2q?.level_key),
    phq9:   normalizeLevelKey('PHQ9', sphq9?.level_key),
    eightq: normalizeLevelKey('8Q',   s8q?.level_key),
    gad7:   normalizeLevelKey('GAD7', sgad7?.level_key),
    st5:    normalizeLevelKey('ST5',  sst5?.level_key),
  };

  try {
    await repo.upsertRiskSummary(userId, normalizedLevels);
  } catch (e) {
    console.error('[summary.service] upsertRiskSummary failed:', { msg: e.message, code: e.code, detail: e.detail });
  }

  const centers = await repo.listHealthCenters();

  return {
    user_id: userId,
    scores: {
      '2Q':   s2q   ? { score: s2q.total,   level: normalizedLevels.twoq,   desc: s2q.level_label } : null,
      'PHQ9': sphq9 ? { score: sphq9.total, level: normalizedLevels.phq9,   desc: sphq9.level_label } : null,
      '8Q':   s8q   ? { score: s8q.total,   level: normalizedLevels.eightq, desc: s8q.level_label } : null,
      'GAD7': sgad7 ? { score: sgad7.total, level: normalizedLevels.gad7,   desc: sgad7.level_label } : null,
      'ST5':  sst5  ? { score: sst5.total,  level: normalizedLevels.st5,    desc: sst5.level_label } : null
    },
    referral: { required: needReferral, reasons, centers },
    can_access_chatbot: canAccess
  };
}

module.exports = { buildSummaryRaw, buildSummary };
