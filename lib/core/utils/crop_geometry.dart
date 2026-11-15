import 'dart:math';
import 'dart:ui';

enum CropHandle {
  topLeft,
  top,
  topRight,
  right,
  bottomRight,
  bottom,
  bottomLeft,
  left,
  move,
}

class CropGeometry {
  CropGeometry._();

  static const Rect full = Rect.fromLTRB(0, 0, 1, 1);

  static CropHandle? hitTest(Rect frame, Offset point, double radius) {
    final corners = {
      CropHandle.topLeft: frame.topLeft,
      CropHandle.topRight: frame.topRight,
      CropHandle.bottomLeft: frame.bottomLeft,
      CropHandle.bottomRight: frame.bottomRight,
    };
    CropHandle? nearestCorner;
    var nearestDistance = double.infinity;
    for (final e in corners.entries) {
      final d = (e.value - point).distance;
      if (d <= radius && d < nearestDistance) {
        nearestCorner = e.key;
        nearestDistance = d;
      }
    }
    if (nearestCorner != null) return nearestCorner;

    final withinX = point.dx >= frame.left && point.dx <= frame.right;
    final withinY = point.dy >= frame.top && point.dy <= frame.bottom;
    if (withinX && (point.dy - frame.top).abs() <= radius) {
      return CropHandle.top;
    }
    if (withinX && (point.dy - frame.bottom).abs() <= radius) {
      return CropHandle.bottom;
    }
    if (withinY && (point.dx - frame.left).abs() <= radius) {
      return CropHandle.left;
    }
    if (withinY && (point.dx - frame.right).abs() <= radius) {
      return CropHandle.right;
    }
    if (frame.contains(point)) return CropHandle.move;
    return null;
  }

  static Rect drag(
    Rect start,
    CropHandle handle,
    Offset delta, {
    double minWidth = 0.1,
    double minHeight = 0.1,
  }) {
    if (handle == CropHandle.move) {
      final dx = delta.dx.clamp(-start.left, 1.0 - start.right);
      final dy = delta.dy.clamp(-start.top, 1.0 - start.bottom);
      return start.shift(Offset(dx, dy));
    }

    var l = start.left, t = start.top, r = start.right, b = start.bottom;
    final movesLeft =
        handle == CropHandle.left ||
        handle == CropHandle.topLeft ||
        handle == CropHandle.bottomLeft;
    final movesRight =
        handle == CropHandle.right ||
        handle == CropHandle.topRight ||
        handle == CropHandle.bottomRight;
    final movesTop =
        handle == CropHandle.top ||
        handle == CropHandle.topLeft ||
        handle == CropHandle.topRight;
    final movesBottom =
        handle == CropHandle.bottom ||
        handle == CropHandle.bottomLeft ||
        handle == CropHandle.bottomRight;

    if (movesLeft) l = (l + delta.dx).clamp(0.0, max(0.0, r - minWidth));
    if (movesRight) r = (r + delta.dx).clamp(min(1.0, l + minWidth), 1.0);
    if (movesTop) t = (t + delta.dy).clamp(0.0, max(0.0, b - minHeight));
    if (movesBottom) b = (b + delta.dy).clamp(min(1.0, t + minHeight), 1.0);
    return Rect.fromLTRB(l, t, r, b);
  }

  static bool isFull(Rect r, {double tolerance = 0.002}) =>
      r.left <= tolerance &&
      r.top <= tolerance &&
      r.right >= 1 - tolerance &&
      r.bottom >= 1 - tolerance;
}
