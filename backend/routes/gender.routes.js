const router = require('express').Router();
const { listGenders } = require('../controllers/gender.controller');

router.get('/', listGenders);

module.exports = router;
