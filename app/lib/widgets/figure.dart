import 'package:flutter/material.dart';

import '../app/theme.dart';

/// Con số kèm đơn vị nhỏ, tự thu lại khi thiếu chỗ.
class Figure extends StatelessWidget {
  const Figure(
    this.value, {
    this.unit,
    this.style = TrienText.cardFigure,
    super.key,
  });

  final String value;
  final String? unit;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final colors = TrienColors.of(context);
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text(value, style: style.copyWith(color: colors.ink)),
          if (unit case final unit?) ...[
            const SizedBox(width: 3),
            Text(
              unit,
              style: TrienText.metric.copyWith(
                color: colors.secondary,
                fontSize: style.fontSize! > 60 ? 28 : 15,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
