import 'dart:collection';

/// Prefix offsets are only needed for merged row groups. Ordinary rows are
/// laid out by ListView, so opening a sparse sheet need not measure empty rows.
class LazyRowOffsets extends ListBase<double> {
  LazyRowOffsets(this.rowCount, this.height);

  final int rowCount;
  final double Function(int row) height;
  final List<double> _offsets = [0];

  @override
  int get length => rowCount + 1;

  @override
  set length(int value) => throw UnsupportedError('Read-only offsets');

  @override
  double operator [](int index) {
    RangeError.checkValidIndex(index, this);
    while (_offsets.length <= index) {
      _offsets.add(_offsets.last + height(_offsets.length));
    }
    return _offsets[index];
  }

  @override
  void operator []=(int index, double value) =>
      throw UnsupportedError('Read-only offsets');
}
