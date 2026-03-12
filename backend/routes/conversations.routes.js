// backend/routes/conversations.routes.js
const router = require('express').Router();
const { auth } = require('../middlewares/auth.middleware');
const ctrl = require('../controllers/conversations.controller');

router.use(auth);

router.post('/', ctrl.createConversation);
router.get('/', ctrl.listConversations);
router.get('/:id', ctrl.getConversation);
router.patch('/:id', ctrl.updateConversation);
router.delete('/:id', ctrl.deleteConversation);

router.post('/:id/messages', ctrl.appendMessage);
router.get('/:id/messages', ctrl.listMessages);

router.post('/:id/summary', ctrl.appendSummary);
router.get('/:id/summary', ctrl.getLatestSummary);

module.exports = router;
