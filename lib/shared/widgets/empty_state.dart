import 'package:material_ui/material_ui.dart';

import 'kit/search_and_filters.dart';

/// v1: el estado vacío del kit ([EmptyNote]), centrado. Al rehacer cada
/// pantalla, C usa [EmptyNote] directo.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.action,
    this.compact = false,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? action;

  /// v1: se ignora; [EmptyNote] tiene un solo tamaño.
  final bool compact;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      child: EmptyNote(
        icon: icon,
        title: title,
        message: subtitle,
        action: action,
      ),
    ),
  );
}
