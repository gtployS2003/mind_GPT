const repo = require('../services/pg/phone.repo');

exports.list = async (req, res) => {
  const country = req.query.country || 'TH';
  const data = await repo.listForUser(req.user.id, country);
  return res.json({ items: data });
};

exports.create = async (req, res) => {
  const { name, phone, note } = req.body || {};
  if (!name || !phone) return res.status(400).json({ message: 'name & phone required' });
  const created = await repo.createUserContact(req.user.id, { name, phone, note });
  return res.status(201).json(created);
};

exports.update = async (req, res) => {
  const { id } = req.params;
  const updated = await repo.updateUserContact(req.user.id, Number(id), req.body || {});
  if (!updated) return res.status(404).json({ message: 'not found' });
  return res.json(updated);
};

exports.remove = async (req, res) => {
  const { id } = req.params;
  const ok = await repo.deleteUserContact(req.user.id, Number(id));
  if (!ok) return res.status(404).json({ message: 'not found' });
  return res.json({ ok: true });
};
