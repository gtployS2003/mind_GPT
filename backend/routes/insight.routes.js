// backend/routes/insight.routes.js
const router = require('express').Router();
const ctrl = require('../controllers/insight.controller');
const { auth } = require('../middlewares/auth.middleware');

// POST /api/insights            -> บันทึก insight
router.post('/insights', auth, ctrl.create);

// GET  /api/insights/me         -> (ถ้าจะใช้ req.user.id)
router.get('/insights/me', auth, ctrl.listByUser);

// GET  /api/insights/user/:userId -> เอา regex ออก
router.get('/insights/user/:userId', auth, ctrl.listByUser);

module.exports = router;
