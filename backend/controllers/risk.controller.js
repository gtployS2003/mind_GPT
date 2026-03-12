// backend/controllers/risk.controller.js
const {
  getLatestRiskSummaryByUserId,
  computeNeedsAssessment,
} = require('../services/risk.service');

async function getRiskStatus(req, res) {
  try {
    // สมมติว่ามี auth.middleware เติม req.user.id จาก JWT แล้ว
    const userId = parseInt(req.params.userId || req.user?.id, 10);
    if (!userId) {
      return res.status(400).json({ message: 'userId is required' });
    }

    const row = await getLatestRiskSummaryByUserId(userId);
    const { needsAssessment, daysSince } = computeNeedsAssessment(row);

    return res.json({
      userId,
      needsAssessment,
      lastUpdated: row?.last_updated || null,
      daysSinceLastAssessment: daysSince, // อาจเป็น null ถ้าไม่เคยมี
      // แนบระดับล่าสุดไว้ด้วย เผื่อใช้โชว์
      levels: row
        ? {
            level_2q: row.level_2q,
            level_phq9: row.level_phq9,
            level_8q: row.level_8q,
            level_gad7: row.level_gad7,
            level_st5: row.level_st5,
          }
        : null,
    });
  } catch (err) {
    console.error('getRiskStatus error:', err);
    return res.status(500).json({ message: 'Internal server error' });
  }
}

module.exports = { getRiskStatus };
