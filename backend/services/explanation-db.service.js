// backend/services/explanation-db.service.js
const questionnaireRepo = require('./pg/questionnaire.repo');
const pool = require('../config/db_pg');

// ===== helper: อ่าน risk_summary =====
async function getRiskSummaryByUserId(userId) {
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
 * map enum level (ที่บันทึกไว้ใน risk_summary) -> level_key ในตาราง questionnaire_level_rules
 * ปรับตามคีย์จริงในฐานของคุณ
 */
function enumToRuleKey(qname, enumLevel) {
  if (!enumLevel) return null;
  const v = String(enumLevel).toLowerCase();

  switch (qname) {
    // PHQ-9 (id=2): none_minimal | mild | moderate | moderately_severe | severe
    case 'PHQ9': {
      if (['none', 'minimal', 'none_minimal', 'none_or_minimal', 'normal'].includes(v)) return 'none_minimal';;
      return v; // mild | moderate | severe
    }

    // 8Q (id=3): none | mild | moderate | severe
    case 'Q8': {
      if (['none_minimal', 'none_or_minimal', 'minimal', 'normal'].includes(v)) return 'none';
      return v; // mild | moderate | severe
    }

    // GAD-7 (id=4): ตารางคุณมีทั้ง none_or_slight และ none_minimal
    case 'GAD7': {
      return v; // mild | moderate | severe
    }

    // ST-5 (id=6): normal | mild | moderate | very_high | severe
    case 'ST5': {
     if (['none', 'none_minimal', 'none_or_minimal', 'minimal', 'normal', 'low'].includes(v)) return 'normal';
      return v; // mild | moderate  severe 
    }

    // 2Q (id=1): normal | at_risk
    case 'TWOQ': {
      if (['none', 'minimal', 'none_minimal', 'none_or_minimal', 'normal'].includes(v)) return 'normal';
      return v; // at_risk
    }

    default:
      return v;
  }
}


// ===== ดึง questionnaire_id จาก "code" แบบ lazy + cache =====
const QIDS_CACHE = {};
async function getQid(code, fallbackEnvName) {
  if (QIDS_CACHE[code]) return QIDS_CACHE[code];

  const idFromDb = await questionnaireRepo.getQuestionnaireIdByCode(code);
  if (idFromDb) return (QIDS_CACHE[code] = idFromDb);

  const idFromEnv = process.env[fallbackEnvName] ? Number(process.env[fallbackEnvName]) : null;
  if (idFromEnv) return (QIDS_CACHE[code] = idFromEnv);

  throw new Error(`QUESTIONNAIRE_ID not found for code=${code} (and ${fallbackEnvName} not set)`);
}

async function makeDbExplanations(userId) {
  const rs = await getRiskSummaryByUserId(userId);
  if (!rs) return null;

  const qids = {
    TWOQ: await getQid('2Q',   'QID_2Q'),
    PHQ9: await getQid('PHQ9', 'QID_PHQ9'),
    Q8  : await getQid('8Q',   'QID_8Q'),
    GAD7: await getQid('GAD7', 'QID_GAD7'),
    ST5 : await getQid('ST5',  'QID_ST5'),
  };

  const keys = {
    '2Q':    enumToRuleKey('TWOQ', rs.level_2q),
    'PHQ-9': enumToRuleKey('PHQ9', rs.level_phq9),
    '8Q':    enumToRuleKey('Q8',   rs.level_8q),
    'GAD-7': enumToRuleKey('GAD7', rs.level_gad7),
    'ST-5':  enumToRuleKey('ST5',  rs.level_st5),
  };

  const byTest = {};
  if (keys['2Q'])    byTest['2Q']    = await questionnaireRepo.getLevelLabelTh(qids.TWOQ, keys['2Q']);
  if (keys['PHQ-9']) byTest['PHQ-9'] = await questionnaireRepo.getLevelLabelTh(qids.PHQ9, keys['PHQ-9']);
  if (keys['8Q'])    byTest['8Q']    = await questionnaireRepo.getLevelLabelTh(qids.Q8,   keys['8Q']);
  if (keys['GAD-7']) byTest['GAD-7'] = await questionnaireRepo.getLevelLabelTh(qids.GAD7, keys['GAD-7']);
  if (keys['ST-5'])  byTest['ST-5']  = await questionnaireRepo.getLevelLabelTh(qids.ST5,  keys['ST-5']);

  const overview = Object.entries(byTest)
    .filter(([, t]) => !!t)
    .map(([name, t]) => `${name}: ${t.replace(/\s+/g, ' ').trim()}`)
    .join(' | ');

  return { overview, byTest };
}

module.exports = {
  makeDbExplanations,
  enumToRuleKey,
  getRiskSummaryByUserId,
  // ไม่ export QIDS แล้ว
};
