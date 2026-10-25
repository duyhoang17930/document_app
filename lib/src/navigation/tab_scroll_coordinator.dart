import 'package:flutter/material.dart';

/// Keeps root-tab scroll controllers available to the shell without retaining
/// route widgets or using global keys.
final class TabScrollCoordinator {
  final Map<int, ScrollController> _rootControllers = {};

  void dispose() => _rootControllers.clear();

  void registerRoot(int tabIndex, ScrollController controller) {
    _rootControllers[tabIndex] = controller;
  }

  void unregisterRoot(int tabIndex, ScrollController controller) {
    if (identical(_rootControllers[tabIndex], controller)) {
      _rootControllers.remove(tabIndex);
    }
  }

  void scrollRootToTop(int tabIndex, {required bool reduceMotion}) {
    final controller = _rootControllers[tabIndex];
    if (controller == null ||
        !controller.hasClients ||
        controller.positions.length != 1) {
      return;
    }

    final offset = controller.position.pixels;
    if (offset <= 0) return;
    if (reduceMotion) {
      controller.jumpTo(0);
      return;
    }

    final milliseconds = (120 + offset * .16).round().clamp(120, 320);
    controller.animateTo(
      0,
      duration: Duration(milliseconds: milliseconds),
      curve: Curves.easeOutCubic,
    );
  }
}

class NavigationScrollScope extends InheritedWidget {
  const NavigationScrollScope({
    required this.coordinator,
    required super.child,
    super.key,
  });

  final TabScrollCoordinator coordinator;

  static TabScrollCoordinator? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<NavigationScrollScope>()
      ?.coordinator;

  @override
  bool updateShouldNotify(NavigationScrollScope oldWidget) =>
      !identical(coordinator, oldWidget.coordinator);
}

final class TabScrollRegistration {
  TabScrollRegistration(this.tabIndex);

  final int tabIndex;
  TabScrollCoordinator? _coordinator;
  ScrollController? _controller;

  void update(
    BuildContext context,
    ScrollController controller, {
    bool enabled = true,
  }) {
    final next = enabled ? NavigationScrollScope.maybeOf(context) : null;
    if (identical(next, _coordinator) && identical(controller, _controller)) {
      return;
    }

    final previousCoordinator = _coordinator;
    final previousController = _controller;
    if (previousCoordinator != null && previousController != null) {
      previousCoordinator.unregisterRoot(tabIndex, previousController);
    }
    _coordinator = next;
    _controller = enabled ? controller : null;
    if (next != null && enabled) next.registerRoot(tabIndex, controller);
  }

  void dispose() {
    final coordinator = _coordinator;
    final controller = _controller;
    if (coordinator != null && controller != null) {
      coordinator.unregisterRoot(tabIndex, controller);
    }
    _coordinator = null;
    _controller = null;
  }
}
