const multer = require('multer');
const path = require('path');
const fs = require('fs');
const root = process.env.UPLOAD_DIR || 'uploads';
const dir = path.join(root, 'avatars');
fs.mkdirSync(dir, { recursive: true });

const storage = multer.diskStorage({
  destination: (_, __, cb) => cb(null, dir),
  filename: (_, file, cb) => {
    const ext = path.extname(file.originalname);
    cb(null, `avatar_${Date.now()}${ext}`);
  },
});
exports.uploadAvatar = multer({ storage });
