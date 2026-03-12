import 'package:flutter/material.dart';

enum Mood { veryHappy, happy, angry, sad, tired }

class MoodSelector extends StatefulWidget {
  final ValueChanged<Mood?> onChanged;
  const MoodSelector({super.key, required this.onChanged});

  @override
  State<MoodSelector> createState() => _MoodSelectorState();
}

class _MoodSelectorState extends State<MoodSelector> {
  Mood? value;

  final _emojis = const {
    Mood.veryHappy: '😊',
    Mood.happy: '🙂',
    Mood.angry: '😡',
    Mood.sad: '😞',
    Mood.tired: '😔',
  };

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: _emojis.entries.map((e) {
        final selected = value == e.key;
        return GestureDetector(
          onTap: () {
            setState(() => value = e.key);
            widget.onChanged(value);
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
            decoration: BoxDecoration(
              color: selected ? Colors.white : Colors.white.withOpacity(0.0),
              borderRadius: BorderRadius.circular(12),
              boxShadow: selected
                  ? [BoxShadow(color: Colors.black12, blurRadius: 6)]
                  : [],
            ),
            child: Text(e.value, style: const TextStyle(fontSize: 28)),
          ),
        );
      }).toList(),
    );
  }
}
