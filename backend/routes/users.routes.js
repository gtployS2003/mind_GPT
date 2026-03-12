// backend/routes/users.routes.js
const router = require('express').Router();
const { auth } = require('../middlewares/auth.middleware');
const ctrl = require('../controllers/users.controller');

// ให้ชื่อ uploader ชัดเจน และให้ตรงกับสิ่งที่ export จาก storage.local.js
// ดูตัวอย่าง storage.local.js ด้านล่างว่าควร export อะไร
const { uploadAvatar: uploader } = require('../services/storage.local');

// ✅ ทุกเส้นทางต้องผ่าน auth
router.use(auth);

// โปรไฟล์ของตัวเอง
router.get('/me', ctrl.getMe);
router.patch('/me', ctrl.updateProfile);

// อัปโหลด avatar ของตัวเอง (multipart/form-data; field name: 'avatar')
router.post('/me/avatar', uploader.single('avatar'), ctrl.uploadAvatar);

// ห้อง+ประวัติแชทของผู้ใช้ตาม id (controller จะตรวจว่า id ต้องตรงกับ user ที่ล็อกอิน)
router.get('/:id/chats', ctrl.getUserChats);

module.exports = router;
