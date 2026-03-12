// backend/routes/summary.routes.js
const router = require('express').Router();
const { auth } = require('../middlewares/auth.middleware');
const ctrl = require('../controllers/summary.controller');

// โหมดใหม่: ฝั่ง FE จะเอา "ข้อมูลดิบ" ไป prompt/ตัดสินใจ/แสดงผลในแชทเอง
// NOTE: ต้องวางไว้ก่อน '/:userId' เพื่อไม่ให้ชน match ก่อน
router.get('/:userId/raw', auth, ctrl.getUserSummaryRaw);

// โหมดเดิม: BE คำนวณกฎ + reasons + centers ให้เสร็จ
router.get('/:userId', auth, ctrl.getUserSummary);

// (ทางเลือกแทนสองบรรทัดบน ถ้าอยากเหลือ endpoint เดียวให้เลือกด้วย query)
// router.get('/:userId', auth, ctrl.getUserSummarySmart);

module.exports = router;
