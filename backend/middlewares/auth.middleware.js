const jwt = require('jsonwebtoken');
exports.auth = (req, res, next) => {
  const h = req.headers.authorization || '';
  const token = h.startsWith('Bearer ') ? h.slice(7) : null;
  if (!token) return res.status(401).json({ message: 'Unauthorized' });
  try {
    req.user = jwt.verify(token, process.env.JWT_SECRET);
    const decoded = jwt.verify(token, process.env.JWT_SECRET);
   // normalize: ให้มีทั้ง id และ uid เพื่อเข้ากับโค้ดเดิมทุกไฟล์
    req.user = { id: decoded.id ?? decoded.uid, uid: decoded.uid ?? decoded.id };
    next();
  } catch {
    return res.status(401).json({ message: 'Invalid token' });
  }
};
