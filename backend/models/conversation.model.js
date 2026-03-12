const mongoose = require('mongoose');

const ConversationSchema = new mongoose.Schema(
  {
    userId: { type: String, required: true },
    title: { type: String, default: '' },
    model: { type: String, default: '' },
    lastMessage: { type: String, default: '' },
  },
  { timestamps: true }
);

// list เร็ว ๆ ตามผู้ใช้/อัปเดตล่าสุด
ConversationSchema.index({ userId: 1, updatedAt: -1 });

module.exports = mongoose.model('Conversation', ConversationSchema);
