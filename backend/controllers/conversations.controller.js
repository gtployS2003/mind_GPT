const Conversation = require('../models/conversation.model');
const Message = require('../models/message.model');

// POST /api/conversations
// สร้างห้องใหม่ (ใช้เมื่อเริ่มแชทครั้งแรก)
exports.createConversation = async (req, res, next) => {
  try {
    const { title = '', model = '' } = req.body;
    const conv = await Conversation.create({
      userId: req.user.id,
      title,
      model,
    });
    res.status(201).json(conv);
  } catch (err) { next(err); }
};

// GET /api/conversations
// รายการห้องของ user (สรุป)
exports.listConversations = async (req, res, next) => {
  try {
    const limit = Math.min(parseInt(req.query.limit) || 50, 100);
    const list = await Conversation
      .find({ userId: req.user.id })
      .sort({ updatedAt: -1 })
      .limit(limit)
      .lean();
    res.json(list);
  } catch (err) { next(err); }
};

// GET /api/conversations/:id
exports.getConversation = async (req, res, next) => {
  try {
    const conv = await Conversation.findById(req.params.id).lean();
    if (!conv || conv.userId !== req.user.id) return res.sendStatus(404);
    res.json(conv);
  } catch (err) { next(err); }
};

// PATCH /api/conversations/:id (rename / change model)
exports.updateConversation = async (req, res, next) => {
  try {
    const conv = await Conversation.findById(req.params.id);
    if (!conv || conv.userId !== req.user.id) return res.sendStatus(404);

    const { title, model } = req.body;
    if (typeof title === 'string') conv.title = title;
    if (typeof model === 'string') conv.model = model;
    await conv.save();
    res.json(conv);
  } catch (err) { next(err); }
};

// DELETE /api/conversations/:id
exports.deleteConversation = async (req, res, next) => {
  try {
    const conv = await Conversation.findById(req.params.id);
    if (!conv || conv.userId !== req.user.id) return res.sendStatus(404);
    await Message.deleteMany({ conversationId: conv._id });
    await conv.deleteOne();
    res.sendStatus(204);
  } catch (err) { next(err); }
};

// POST /api/conversations/:id/messages
exports.appendMessage = async (req, res, next) => {
  try {
    const conv = await Conversation.findById(req.params.id);
    if (!conv || conv.userId !== req.user.id) return res.sendStatus(404);

    const { role, content, model = '', tokens = 0, meta = {} } = req.body;
    if (!role || !content) return res.status(400).json({ message: 'role & content required' });

    const msg = await require('../models/message.model').create({
      conversationId: conv._id,
      role, content, model, tokens, meta,
    });

    // อัปเดตสรุปในห้อง
    conv.lastMessage = content.slice(0, 200);
    await conv.save();

    res.status(201).json(msg);
  } catch (err) { next(err); }
};

// GET /api/conversations/:id/messages?limit=30&before=<messageId>
exports.listMessages = async (req, res, next) => {
  try {
    const conv = await Conversation.findById(req.params.id);
    if (!conv || conv.userId !== req.user.id) return res.sendStatus(404);

    const limit = Math.min(parseInt(req.query.limit) || 30, 100);
    const before = req.query.before; // ใช้ _id เป็น cursor

    const q = { conversationId: conv._id };
    if (before) q._id = { $lt: before }; // โหลดก่อนหน้า

    // ดึงแบบใหม่->เก่า แล้ว reverse กลับเพื่อแสดงเก่า->ใหม่
    const items = await Message.find(q).sort({ _id: -1 }).limit(limit).lean();
    const messages = items.reverse();

    res.json({
      items: messages,
      nextCursor: items.length ? items[0]._id : null, // สำหรับโหลดต่อ
    });
  } catch (err) { next(err); }
};

exports.appendSummary = async (req, res, next) => {
  try {
    const conv = await Conversation.findById(req.params.id);
    if (!conv || conv.userId !== req.user.id) return res.sendStatus(404);

    const payload = req.body || {};  // JSON summary ทั้งก้อนจาก frontend
    const content = JSON.stringify(payload);

    const msg = await Message.create({
      conversationId: conv._id,
      role: 'assistant',
      content,
      type: 'summary',              // 👈 ต้องมี field type = 'summary'
      model: '',
      tokens: 0,
      meta: {
        userId: payload.user_id,
        canAccessChatbot: payload.can_access_chatbot,
      },
    });

    // อัปเดต lastMessage ของห้อง
    conv.lastMessage = 'สรุปผลการประเมินถูกบันทึกแล้ว';
    await conv.save();

    return res.status(201).json({ ok: true, id: msg._id });
  } catch (err) { next(err); }
};

exports.getLatestSummary = async (req, res, next) => {
  try {
    const conv = await Conversation.findById(req.params.id);
    if (!conv || conv.userId !== req.user.id) return res.sendStatus(404);

    const msg = await Message.findOne({
      conversationId: conv._id,
      type: 'summary',
    }).sort({ _id: -1 }).lean();

    if (!msg) return res.status(404).json({ message: 'no_summary' });

    // แปลง content กลับเป็น JSON
    let data = {};
    try { data = JSON.parse(msg.content || '{}'); } catch { /* ignore */ }

    return res.json({
      _id: msg._id,
      createdAt: msg.createdAt,
      summary: data,
      meta: msg.meta || {},
    });
  } catch (err) { next(err); }
};
