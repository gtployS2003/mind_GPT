import 'package:flutter/material.dart';

class ChatInputBar extends StatefulWidget {
  final String hintText;
  final Future<void> Function(String text) onSend;
  final VoidCallback? onMicTap;

  const ChatInputBar({
    super.key,
    required this.hintText,
    required this.onSend,
    this.onMicTap,
  });

  @override
  State<ChatInputBar> createState() => _ChatInputBarState();
}

class _ChatInputBarState extends State<ChatInputBar> {
  final _controller = TextEditingController();
  bool _sending = false;

  Future<void> _handleSend() async {
    if (_sending) return;
    final text = _controller.text;
    if (text.trim().isEmpty) return;
    setState(() => _sending = true);
    await widget.onSend(text);
    _controller.clear();
    setState(() => _sending = false);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
        child: Row(
          children: [
            // ช่องพิมพ์
            Expanded(
              child: Container(
                height: 44,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(22),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                alignment: Alignment.center,
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _handleSend(),
                        decoration: InputDecoration(
                          hintText: widget.hintText,
                          border: InputBorder.none,
                          isCollapsed: true,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.send_rounded),
                      color: Colors.grey,
                      onPressed: _sending ? null : _handleSend,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            // ปุ่มไมค์
            InkWell(
              onTap: widget.onMicTap,
              borderRadius: BorderRadius.circular(14),
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: const Color(0xFFAEC4FF),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(Icons.mic, color: Colors.black),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
