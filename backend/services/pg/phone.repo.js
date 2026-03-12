const pool = require('../../config/db_pg');

exports.listForUser = async (userId, country = 'TH') => {
  const q = `
    SELECT id, name_th AS name, phone, 'default' AS source
    FROM emergency_contacts
    WHERE is_default = true AND country_code = $1

    UNION ALL

    SELECT id, name, phone, 'user' AS source
    FROM user_emergency_contacts
    WHERE user_id = $2 AND is_archived = false

    ORDER BY source, name;
  `;
  const { rows } = await pool.query(q, [country, userId]);
  return rows;
};

exports.createUserContact = async (userId, { name, phone, note }) => {
  const q = `
    INSERT INTO user_emergency_contacts (user_id, name, phone, note)
    VALUES ($1, $2, $3, $4)
    RETURNING id, name, phone, note;
  `;
  const { rows } = await pool.query(q, [userId, name, phone, note || null]);
  return rows[0];
};

exports.updateUserContact = async (userId, id, { name, phone, note }) => {
  const q = `
    UPDATE user_emergency_contacts
    SET name = COALESCE($3, name),
        phone = COALESCE($4, phone),
        note = COALESCE($5, note),
        updated_at = NOW()
    WHERE id = $1 AND user_id = $2 AND is_archived = false
    RETURNING id, name, phone, note;
  `;
  const { rows } = await pool.query(q, [id, userId, name, phone, note || null]);
  return rows[0];
};

exports.deleteUserContact = async (userId, id) => {
  const q = `
    UPDATE user_emergency_contacts
    SET is_archived = true, updated_at = NOW()
    WHERE id = $1 AND user_id = $2
    RETURNING id;
  `;
  const { rows } = await pool.query(q, [id, userId]);
  return rows[0];
};
