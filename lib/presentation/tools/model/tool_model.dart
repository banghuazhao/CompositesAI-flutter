import 'package:flutter/material.dart';

class Tool {
  const Tool({
    required this.icon,
    required this.title,
    required this.description,
    required this.page,
  });

  final IconData icon;
  final String title;
  final WidgetBuilder description;
  final WidgetBuilder page;
}
