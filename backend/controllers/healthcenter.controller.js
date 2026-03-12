// backend/controllers/healthcenter.controller.js
const pool = require('../config/db_pg'); // ใช้ตัวเดียวกับ repo อื่น ๆ

/**
 * GET /api/health-centers
 * query:
 *  - q      : คำค้น (ค้นจาก name/address/fb_page)
 *  - limit  : จำนวนต่อหน้า (default 50)
 *  - offset : เลื่อนหน้า
 */
exports.list = async (req, res) => {
  try {
    const q = (req.query.q || '').toString().trim();
    const limit = Math.min(parseInt(req.query.limit || '50', 10), 200);
    const offset = Math.max(parseInt(req.query.offset || '0', 10), 0);

    const params = [];
    let where = '1=1';
    if (q) {
      params.push(`%${q}%`);
      // ค้นจาก name / address / fb_page
      where = `(name ILIKE $${params.length} OR address ILIKE $${params.length} OR fb_page ILIKE $${params.length})`;
    }

    params.push(limit);
    params.push(offset);

    const sql = `
      SELECT id, name, phone, fb_page, address, created_at
      FROM public.health_center
      WHERE ${where}
      ORDER BY id ASC
      LIMIT $${params.length-1} OFFSET $${params.length}
    `;

    const { rows } = await pool.query(sql, params);
    return res.json({ items: rows, limit, offset });
  } catch (err) {
    console.error('healthcenter.list error', err);
    return res.status(500).json({ message: 'Failed to fetch health centers' });
  }
};

/**
 * GET /api/health-centers/:id
 */
exports.getOne = async (req, res) => {
  try {
    const id = Number(req.params.id);
    if (!id || Number.isNaN(id)) {
      return res.status(400).json({ message: 'Invalid id' });
    }

    const { rows } = await pool.query(
      `SELECT id, name, phone, fb_page, address, created_at
       FROM public.health_center
       WHERE id = $1`,
      [id]
    );

    if (!rows[0]) return res.status(404).json({ message: 'Not found' });
    return res.json(rows[0]);
  } catch (err) {
    console.error('healthcenter.getOne error', err);
    return res.status(500).json({ message: 'Failed to fetch health center' });
  }
};
