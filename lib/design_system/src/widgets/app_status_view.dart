import 'package:flutter/material.dart';

import '../state/ui_state.dart';
import 'app_empty_state.dart';

/// Text comes from the feature's localization, not from raw exception strings.
class AppStatusView extends StatelessWidget {
  const AppStatusView({
    required this.status,
    required this.title,
    required this.message,
    this.action,
    super.key,
  }) : assert(status != UiLoadStatus.ready);

  final UiLoadStatus status;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: AppEmptyState(
      icon: switch (status) {
        UiLoadStatus.loading => Icons.hourglass_empty,
        UiLoadStatus.empty => Icons.folder_open_outlined,
        UiLoadStatus.offline => Icons.wifi_off_outlined,
        UiLoadStatus.permission => Icons.lock_outline,
        UiLoadStatus.unsupported => Icons.info_outline,
        UiLoadStatus.error => Icons.error_outline,
        UiLoadStatus.ready => Icons.check_circle_outline,
      },
      title: title,
      message: message,
      action: status == UiLoadStatus.loading
          ? CircularProgressIndicator(semanticsLabel: title)
          : action,
    ),
  );
}
