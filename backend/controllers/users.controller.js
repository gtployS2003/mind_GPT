const pool = require('../config/db_pg');
const Conversation = require('../models/conversation.model');
const Message = require('../models/message.model');

/**
 * GET /api/users/me
 * ดึงโปรไฟล์ผู้ใช้จาก Postgres (public.users)
 */
exports.getMe = async (req, res) => {
  try {
    // ใน auth.middleware เรานอร์มัลไลซ์ให้มีทั้ง id และ uid แล้ว
    // แต่คีย์ที่ตรงกับ users.id คือ "id" (เลขล้วน)
    const userId = Number(req.user.id);
    if (!userId) return res.status(401).json({ message: 'Unauthorized' });

    const { rows } = await pool.query(
      `SELECT id, username, age, gender_id, avatar_url
         FROM users
        WHERE id = $1`,
      [userId]
    );

    if (rows.length === 0) return res.status(404).json({ message: 'User not found' });
    return res.json(rows[0]);
  } catch (e) {
    console.error('getMe error:', e);
    return res.status(500).json({ message: 'server error' });
  }
};

/**
 * PATCH /api/users/me
 * อัปเดตอายุ/เพศ
 */
exports.updateProfile = async (req, res) => {
  try {
    const userId = Number(req.user.id);
    if (!userId) return res.status(401).json({ message: 'Unauthorized' });

    const { age, gender_id } = req.body || {};

    const { rows } = await pool.query(
      `UPDATE users
          SET age = $1,
              gender_id = $2,
              last_active_at = NOW()
        WHERE id = $3
        RETURNING id, username, age, gender_id, avatar_url`,
      [
        // บังคับชนิดให้ชัดเจน (null ได้)
        Number.isFinite(Number(age)) ? Number(age) : null,
        Number.isFinite(Number(gender_id)) ? Number(gender_id) : null,
        userId
      ]
    );

    if (rows.length === 0) return res.status(404).json({ message: 'User not found' });
    return res.json(rows[0]);
  } catch (e) {
    console.error('updateProfile error:', e);
    return res.status(500).json({ message: 'server error' });
  }
};

/**
 * POST /api/users/me/avatar
 * อัปโหลด avatar → เซฟ URL ลง Postgres
 */
exports.uploadAvatar = async (req, res) => {
  try {
    const userId = Number(req.user.id);
    if (!userId) return res.status(401).json({ message: 'Unauthorized' });

    if (!req.file) return res.status(400).json({ message: 'no file' });

    const base = (process.env.BASE_URL || '').replace(/\/+$/, '');
    const url = `${base}/static/avatars/${req.file.filename}`;

    const { rows } = await pool.query(
      `UPDATE users
          SET avatar_url = $1
        WHERE id = $2
        RETURNING id, username, avatar_url`,
      [url, userId]
    );

    if (rows.length === 0) return res.status(404).json({ message: 'User not found' });
    return res.json(rows[0]);
  } catch (e) {
    console.error('uploadAvatar error:', e);
    return res.status(500).json({ message: 'server error' });
  }
};

/**
 * GET /api/users/:id/chats
 * ดึงห้องสนทนา (Mongo) + ข้อความของผู้ใช้คนนั้น
 * อนุญาตเฉพาะเจ้าของ
 */
exports.getUserChats = async (req, res, next) => {
  try {
    const paramId = String(req.params.id);
    const authId = String(req.user.id ?? req.user.uid);

    // ป้องกันส่องของคนอื่น
    if (paramId !== authId) return res.sendStatus(403);

    // ⚠️ ตรวจให้แน่ใจว่า field userId ที่เก็บใน Mongo มีชนิดตรงกับค่าที่ส่งค้นหา
    // ถ้า schema เก็บเป็น Number ให้แปลง:
    // const userIdQuery = Number(paramId);
    // ถ้า schema เก็บเป็น String (แนะนำ) ก็ใช้ paramId ได้เลย
    const userIdQuery = paramId;

    const limit = Math.min(parseInt(req.query.limit, 10) || 50, 200);

    const conversations = await Conversation
      .find({ userId: userIdQuery })
      .sort({ updatedAt: -1 })
      .limit(limit)
      .lean();

    if (conversations.length === 0) return res.json([]);

    const convIds = conversations.map(c => c._id);

    const groups = await Message.aggregate([
      { $match: { conversationId: { $in: convIds } } },
      { $sort: { createdAt: 1, _id: 1 } },
      {
        $group: {
          _id: '$conversationId',
          messages: {
            $push: {
              _id: '$_id',
              role: '$role',
              content: '$content',
              model: '$model',
              tokens: '$tokens',
              createdAt: '$createdAt',
              updatedAt: '$updatedAt',
            }
          }
        }
      }
    ]);

    const map = new Map(groups.map(g => [String(g._id), g.messages]));
    const result = conversations.map(c => ({
      ...c,
      messages: map.get(String(c._id)) ?? []
    }));

    return res.json(result);
  } catch (err) {
    return next(err);
  }
};
