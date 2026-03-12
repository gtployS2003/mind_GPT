// backend/routes/referral.routes.js
const router = require('express').Router();
const { auth } = require('../middlewares/auth.middleware'); // ถ้าโปรเจกต์ใช้ชื่อ authGuard ให้เปลี่ยนเป็น { authGuard } แล้วใช้แทน
const ctrl = require('../controllers/referral.controller');

router.use(auth);

// ===== สร้างเคส =====
router.post('/', ctrl.create);
router.post('/from-insight', ctrl.createFromInsight);

// ===== อ่านรายการของตัวเอง (จาก token) =====
router.get('/mine', ctrl.listMine);

// ===== อ่านรายการโดยระบุ userId (ผ่าน query หรือ path) =====
// แบบ query: /api/referrals?userId=7&limit=50
router.get('/', ctrl.listAllByUserIdParam);

// แบบ path เดิม: /api/referrals/user/:userId
router.get('/user/:userId', ctrl.listByUser);

// ===== สรุป “สถานะล่าสุดต่อศูนย์” ของผู้ใช้ =====
// /api/referrals/latest-per-center?userId=7
router.get('/latest-per-center', ctrl.latestPerCenter);

// ===== ปรับข้อมูลเคส =====
router.put('/:id/center', ctrl.assignCenter);     // ผู้ใช้เลือกศูนย์
router.patch('/:id/status', ctrl.updateStatus);   // อัปเดตสถานะ (รองรับ in_progress)

// ===== อ่านเคสตาม id =====
router.get('/:id', ctrl.getOne);

module.exports = router;
