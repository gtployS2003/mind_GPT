// backend/routes/risk.routes.js
const express = require('express');
const router = express.Router();
const { getRiskStatus } = require('../controllers/risk.controller');
const { auth } = require('../middlewares/auth.middleware');

// GET /api/risk/status/:userId  (ต้องส่ง JWT ด้วย)
router.get('/status', auth, getRiskStatus);
router.get('/status/:userId', auth, getRiskStatus);

module.exports = router;
