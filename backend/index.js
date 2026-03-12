// backend/index.js
require('dotenv').config();
const express = require('express');
const cors = require('cors');
const path = require('path');
const fs = require('fs');

const connectMongo = require('./config/db_mongo');

const app = express();

// --- Middlewares ---
app.use(cors());
app.use(express.json());

// สร้างโฟลเดอร์อัปโหลดถ้ายังไม่มี (กัน error เวลาเสิร์ฟ static)
const UPLOAD_DIR = process.env.UPLOAD_DIR || path.join(__dirname, 'uploads');
const AVATAR_DIR = path.join(UPLOAD_DIR, 'avatars');
fs.mkdirSync(AVATAR_DIR, { recursive: true });

app.use('/static/avatars', express.static(AVATAR_DIR));

// Health check
app.get('/health', (_req, res) => res.json({ ok: true }));

// --- Connect Databases ---
connectMongo();

//const connectPg = require('./config/db_pg');
//connectPg();

app.use('/public', express.static(path.join(__dirname, 'public')));
app.use('/public', require('./routes/public.routes'));

// --- Routes ---
app.use('/api/auth', require('./routes/auth.routes'));
app.use('/api/users', require('./routes/users.routes'));
app.use('/api/genders', require('./routes/gender.routes'));
app.use('/api/conversations', require('./routes/conversations.routes')); 
app.use('/api/risk', require('./routes/risk.routes'));
app.use('/api/screening', require('./routes/screening.routes'));
app.use('/api/summary', require('./routes/summary.routes'));
app.use('/api/referrals', require('./routes/referral.routes'));
app.use('/api', require('./routes/insight.routes'));
app.use('/api/phone', require('./middlewares/auth.middleware').auth, require('./routes/phone.routes'));
app.use('/api/health-centers', require('./routes/healthcenter.routes'));

// Error handler กลาง (จะจับ next(err) จาก controllers)
app.use((err, _req, res, _next) => {
  console.error('Unhandled error:', err);
  res.status(500).json({ message: err.message || 'Internal Server Error' });
});

// --- Start Server ---
const port = process.env.PORT || 4000;
app.listen(port, () => console.log(`API running on :${port}`));

// กัน process ล่มแล้วเงียบ
process.on('unhandledRejection', (reason) => {
  console.error('Unhandled Rejection:', reason);
});
process.on('uncaughtException', (err) => {
  console.error('Uncaught Exception:', err);
});
