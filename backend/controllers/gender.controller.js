const pool = require('../config/db_pg');

exports.listGenders = async (req, res) => {
  try {
    const { rows } = await pool.query(
      'SELECT id, gender FROM gender ORDER BY id'
    );
    res.json(rows); // [{id:1, gender:'ชาย'}, ...]
  } catch (e) {
    console.error(e);
    res.status(500).json({ message: 'server error' });
  }
};
