// routes/auth.routes.js
const router = require('express').Router();
const { signup, login } = require('../controllers/auth.controller');
const { uploadAvatarDisk } = require('../services/storage.local');

function optionalAvatar(req, res, next) {
  const ct = req.headers['content-type'] || '';
  if (ct.startsWith('multipart/form-data')) {
    // เฉพาะ multipart เท่านั้นที่ให้ multer ทำงาน
    return uploadAvatarDisk.single('avatar')(req, res, next);
  }
  return next();
}

router.post('/signup', optionalAvatar, signup); // ✅ รูปไม่บังคับ
router.post('/login', login);

module.exports = router;
