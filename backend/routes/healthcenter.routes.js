// backend/routes/healthcenter.routes.js
const router = require('express').Router();
const ctrl = require('../controllers/healthcenter.controller');
const { auth } = require('../middlewares/auth.middleware');

// ถ้าต้องการเปิดให้เฉพาะผู้ล็อกอิน
router.get('/', auth, ctrl.list);
router.get('/:id', auth, ctrl.getOne);

module.exports = router;
