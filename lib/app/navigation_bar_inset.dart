import 'dart:math';

import 'package:flutter/material.dart';

class NavigationBarInset extends StatelessWidget {
  final Widget child;

  const NavigationBarInset({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final navBar = media.viewPadding.bottom;
    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Padding(
        padding: EdgeInsets.only(bottom: navBar),
        child: MediaQuery(
          data: media.copyWith(
            padding: media.padding.copyWith(bottom: 0),
            viewPadding: media.viewPadding.copyWith(bottom: 0),
            viewInsets: media.viewInsets.copyWith(
              bottom: max(0, media.viewInsets.bottom - navBar),
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}
