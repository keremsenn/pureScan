import 'package:flutter/material.dart';
import 'package:pure_scan/core/theme/app_theme.dart';

class RedactionMark extends StatelessWidget {
  final double width;
  final double height;
  final Color? color;

  const RedactionMark({
    super.key,
    this.width = 20,
    this.height = 8,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: color ?? AppTheme.ink,
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }
}

class RedactedSheet extends StatelessWidget {
  final double width;

  const RedactedSheet({super.key, this.width = 104});

  static const Color _paper = Color(0xFFFFFFFF);
  static const Color _rule = Color(0xFFDCDCD8);
  static const Color _heading = Color(0xFFA9A9A4);

  @override
  Widget build(BuildContext context) {
    final unit = width / 104;
    Widget lineOf(double fraction, {bool redacted = false}) => Padding(
      padding: EdgeInsets.only(bottom: 7 * unit),
      child: Row(
        children: [
          Container(
            width: (width - 24 * unit - 2) * fraction,
            height: 4 * unit,
            decoration: BoxDecoration(
              color: _rule,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          if (redacted) ...[
            SizedBox(width: 4 * unit),
            RedactionMark(
              width: 30 * unit,
              height: 7 * unit,
              color: AppTheme.redaction,
            ),
          ],
        ],
      ),
    );

    return ExcludeSemantics(
      child: Container(
        width: width,
        padding: EdgeInsets.fromLTRB(12 * unit, 14 * unit, 12 * unit, 8 * unit),
        decoration: BoxDecoration(
          color: _paper,
          borderRadius: BorderRadius.circular(4 * unit),
          border: Border.all(color: _rule),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: width * 0.45,
              height: 6 * unit,
              margin: EdgeInsets.only(bottom: 10 * unit),
              decoration: BoxDecoration(
                color: _heading,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            lineOf(1),
            lineOf(0.4, redacted: true),
            lineOf(0.85),
            lineOf(0.7),
            lineOf(0.15, redacted: true),
            lineOf(0.9),
          ],
        ),
      ),
    );
  }
}
