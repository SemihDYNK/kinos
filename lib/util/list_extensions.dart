import 'package:collection/collection.dart';

extension ListExtensions<T> on List<T> {
  void reorderInPlace(int oldIndex, int newIndex) {
    if (oldIndex == newIndex) {
      return;
    }

    final item = removeAt(oldIndex);
    final targetIndex = (oldIndex < newIndex ? newIndex - 1 : newIndex).clamp(0, length);
    insert(targetIndex, item);
  }

  List<T> reordered(int oldIndex, int newIndex) {
    final updatedList = toList();
    updatedList.reorderInPlace(oldIndex, newIndex);
    return updatedList;
  }

  List<T> replace(T entry) {
    var tempList = toList();
    final index = indexOf(entry);
    tempList.removeAt(index);
    tempList.insert(index, entry);
    return tempList;
  }

  List<T> toggle(T entry) {
    var tempList = toList();
    if (contains(entry)) {
      return tempList..remove(entry);
    } else {
      return tempList..add(entry);
    }
  }

  bool containsAny(Iterable<T> entries) {
    for (var value in entries) {
      if (contains(value)) {
        return true;
      }
    }
    return false;
  }

  List<T> random() {
    List<T> tempList = this;
    tempList.shuffle();
    return tempList;
  }

  List<T> uniqueBy(dynamic Function(T value) keySelector) {
    final Map<dynamic, T> uniqueMap = {};

    for (var item in this) {
      final key = keySelector(item);
      if (!uniqueMap.containsKey(key)) {
        uniqueMap[key] = item;
      }
    }

    return uniqueMap.values.toList();
  }

  T? nextOrNull(T item) {
    final indexOf = this.indexOf(item);
    if (indexOf == -1) return null;
    final nextIndex = indexOf + 1;
    if (nextIndex >= length) return null;
    return elementAtOrNull(nextIndex);
  }

  T? previousOrNull(T item) {
    final indexOf = this.indexOf(item);
    if (indexOf == -1) return null;
    final prevIndex = indexOf - 1;
    if (prevIndex < 0) return null;
    return elementAtOrNull(prevIndex);
  }
}
