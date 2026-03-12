// backend/routes/public.routes.js
const router = require('express').Router();
const c = require('../controllers/public.controller');

// ✅ ไม่มี auth middleware (public)
router.get('/centers', c.listCenters);
router.get('/centers/:id/referrals', c.listReferralsByCenter);
router.patch('/referrals/:id/status', c.updateReferralStatusPublic);

module.exports = router;
