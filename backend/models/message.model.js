const mongoose = require('mongoose');
const MessageSchema = new mongoose.Schema({
  conversationId: { type: mongoose.Schema.Types.ObjectId, ref: 'Conversation', required: true, index: true },
  role: { type: String, enum: ['user','assistant','system'], required: true },
  content: { type: String, required: true }, // เก็บ summary เป็น JSON string ได้
  type: { type: String, enum: ['text','summary','insight'], default: 'text', index: true }, // 👈 สำคัญ
  model: { type: String, default: '' },
  tokens: { type: Number, default: 0 },
  meta: { type: mongoose.Schema.Types.Mixed }, // เก็บ info เสริม เช่น canAccessChatbot
}, { timestamps: true });

// สำหรับเพจิเนชันแบบเลื่อนย้อนอดีต: ใช้ _id เป็น cursor
MessageSchema.index({ conversationId: 1, _id: -1 });

module.exports = mongoose.model('Message', MessageSchema);
