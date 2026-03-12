// backend/controllers/public.controller.js
const repo = require('../services/pg/referral.repo');

const PUBLIC_KEY = process.env.PUBLIC_READ_KEY || ''; // ถ้าอยากให้เปิดจริงๆ ให้ตั้งว่างไว้

function checkKey(req, res) {
  if (!PUBLIC_KEY) return true; // เปิดกว้าง
  const k = (req.query.key || req.headers['x-public-key'] || '').toString();
  if (k && k === PUBLIC_KEY) return true;
  res.status(403).json({ error: 'forbidden' });
  return false;
}

// GET /public/centers
exports.listCenters = async (req, res) => {
  if (!checkKey(req, res)) return;
  const rows = await repo.listAllCenters();
  res.json(rows);
};

// GET /public/centers/:id/referrals?limit=&offset=
exports.listReferralsByCenter = async (req, res) => {
  if (!checkKey(req, res)) return;
  const id = Number(req.params.id);
  if (!id) return res.status(400).json({ error: 'invalid_center_id' });

  const limit  = Math.min(parseInt(req.query.limit || '200', 10), 500);
  const offset = Math.max(parseInt(req.query.offset || '0', 10), 0);

  const rows = await repo.listReferralsByCenter(id, { limit, offset });
  res.json(rows);
};

exports.updateReferralStatusPublic = async (req, res) => {
  if (!checkKey(req, res)) return;
  const id = Number(req.params.id);
  const { status } = req.body || {};
  if (!id || !status) return res.status(400).json({ error: 'invalid_params' });

  try {
    // ใช้ repo ของคุณที่มีอยู่แล้ว
    const row = await require('../services/pg/referral.repo').updateReferralStatus(id, status);
    if (!row) return res.sendStatus(404);
    res.json(row);
  } catch (e) {
    console.error('updateReferralStatusPublic error', e);
    res.status(500).json({ error: 'internal_error' });
  }
};


