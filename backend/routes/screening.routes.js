const express = require('express');
const router = express.Router();
const { auth } = require('../middlewares/auth.middleware');
const ctrl = require('../controllers/screening.controller');

// ---------- READ ----------
router.get('/qnr/:code', ctrl.getQuestionnaireByCode);
router.get('/qnr/:code/questions', ctrl.getQuestionsByCode);
router.get('/question/:id/options', ctrl.getOptionsByQuestionId);

// ---------- WRITE (ใช้กับแอป) ----------
router.use(auth);

// เริ่มทำแบบ (แอปส่ง questionnaireId)
router.post('/assessments', ctrl.createAssessment);

// บันทึกคำตอบของ assessment ที่ระบุ
router.post('/assessments/:id/answers', ctrl.appendAnswer);

// ปิดแบบ (ให้ตรงกับแอป -> /complete)
router.patch('/assessments/:id/complete', ctrl.finishAssessment);

// ---------- ALIASES (ของเดิม เผื่อมีที่อื่นเรียก) ----------
router.post('/start', ctrl.startAssessment);     // body: { questionnaireCode }
router.post('/answer', ctrl.saveAnswer);
router.post('/finish', ctrl.finishAssessmentLegacy); // body: { assessmentId }

module.exports = router;
