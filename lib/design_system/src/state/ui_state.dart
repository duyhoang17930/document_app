import 'package:flutter/foundation.dart';

enum UiLoadStatus {
  loading,
  ready,
  empty,
  offline,
  permission,
  unsupported,
  error,
}

enum UiActionStatus { enabled, disabled, busy, success, unsupported }

/// Features supply localized messages; shared presentation never exposes errors
/// from engines (which can contain paths, passwords, or implementation details).
@immutable
class UiActionState {
  const UiActionState({this.status = UiActionStatus.enabled, this.message});

  final UiActionStatus status;
  final String? message;
  bool get canInvoke => status == UiActionStatus.enabled;
}

@immutable
class UiSelection<T> {
  UiSelection({Iterable<T> selected = const [], this.active = false})
    : selected = Set.unmodifiable(selected);

  final Set<T> selected;
  final bool active;

  UiSelection<T> toggle(T value) => UiSelection(
    active: true,
    selected: selected.contains(value)
        ? (selected.toSet()..remove(value))
        : {...selected, value},
  );

  UiSelection<T> retain(Iterable<T> available) => UiSelection(
    active: active,
    selected: selected.intersection(available.toSet()),
  );

  UiSelection<T> clear() => UiSelection<T>();
}

enum UiSortOrder { newest, oldest, name }

/// Filter sheets edit a new value and publish it only when Apply is selected.
@immutable
class UiFilter<T> {
  UiFilter({
    this.query = '',
    Iterable<T> types = const [],
    this.sort = UiSortOrder.newest,
    this.favoritesOnly = false,
  }) : types = Set.unmodifiable(types);

  final String query;
  final Set<T> types;
  final UiSortOrder sort;
  final bool favoritesOnly;

  UiFilter<T> copyWith({
    String? query,
    Iterable<T>? types,
    UiSortOrder? sort,
    bool? favoritesOnly,
  }) => UiFilter(
    query: query ?? this.query,
    types: types ?? this.types,
    sort: sort ?? this.sort,
    favoritesOnly: favoritesOnly ?? this.favoritesOnly,
  );
}
