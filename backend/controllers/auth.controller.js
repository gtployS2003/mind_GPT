const pool = require('../config/db_pg');
const jwt = require('jsonwebtoken');
const { hash, compare } = require('../services/password');

exports.signup = async (req, res) => {
  try {
    // รองรับทั้ง JSON และ multipart (มี/ไม่มีไฟล์ก็ได้)
    const { username, password, age, gender_id } = req.body || {};
    if (!username?.trim() || !password || password.length < 6) {
      return res.status(400).json({ message: 'invalid input' });
    }

    // กันชื่อซ้ำ
    const dup = await pool.query('SELECT 1 FROM users WHERE username=$1', [username]);
    if (dup.rowCount) return res.status(409).json({ message: 'username exists' });

    // แปลงค่า age / gender_id ให้ยืดหยุ่น (string/number/null)
    const toInt = (v) => (v === undefined || v === null || `${v}`.trim() === '' ? null : Number(v));
    const ageVal = toInt(age);
    const genderIdVal = toInt(gender_id);

    if (ageVal !== null && (Number.isNaN(ageVal) || ageVal < 0 || ageVal > 120)) {
      return res.status(400).json({ message: 'invalid age' });
    }
    if (genderIdVal !== null && Number.isNaN(genderIdVal)) {
      return res.status(400).json({ message: 'invalid gender_id' });
    }

    // รูป (optional)
    const base = process.env.BASE_URL || `http://localhost:${process.env.PORT || 4000}`;
    let avatarUrl = null;
    if (req.file) {
      avatarUrl = `${base}/static/avatars/${req.file.filename}`;
    }

    // hash แล้ว INSERT users ทีเดียว
    const pw = await hash(password);
    const { rows } = await pool.query(
      `INSERT INTO users (username, password_hash, age, gender_id, avatar_url, created_at, last_active_at)
       VALUES ($1,$2,$3,$4,$5, NOW(), NOW())
       RETURNING id, username, age, gender_id, avatar_url`,
      [username, pw, ageVal, genderIdVal, avatarUrl]
    );

    const user = rows[0];
    const token = jwt.sign({ uid: user.id }, process.env.JWT_SECRET, { expiresIn: '7d' });
    return res.status(201).json({ user, token });
  } catch (e) {
    console.error(e);
    return res.status(500).json({ message: 'server error' });
  }
};

// (login เดิม แนะนำให้คืนฟิลด์เพิ่มเล็กน้อย)
exports.login = async (req, res) => {
  try {
    const { username, password } = req.body;
    const { rows } = await pool.query(
      'SELECT id, username, password_hash, age, gender_id, avatar_url FROM users WHERE username=$1',
      [username]
    );
    if (!rows.length) return res.status(401).json({ message: 'invalid credentials' });

    const ok = await compare(password, rows[0].password_hash);
    if (!ok) return res.status(401).json({ message: 'invalid credentials' });

    const token = jwt.sign({ uid: rows[0].id }, process.env.JWT_SECRET, { expiresIn: '7d' });
    const { id, username: un, age, gender_id, avatar_url } = rows[0];
    return res.json({ user: { id, username: un, age, gender_id, avatar_url }, token });
  } catch (e) {
    console.error(e);
    return res.status(500).json({ message: 'server error' });
  }
};
