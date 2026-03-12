import 'package:flutter/material.dart';

class TipCheckboxTile extends StatelessWidget {
  final String text;
  final bool checked;
  final ValueChanged<bool?> onChanged;
  const TipCheckboxTile({
    super.key,
    required this.text,
    required this.checked,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: CheckboxListTile(
        value: checked,
        onChanged: onChanged,
        title: Text(text),
        controlAffinity: ListTileControlAffinity.leading,
      ),
    );
  }
}
