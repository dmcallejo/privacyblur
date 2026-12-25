import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:privacyblur/src/screens/image/helpers/image_states.dart';
import 'package:privacyblur/src/screens/image/utils/filter_position.dart';
import 'package:privacyblur/src/utils/image_filter/helpers/filter_result.dart';

import 'painter_image.dart';
import 'painter_shape.dart';

/// what the current press-and-hold gesture does, decided once at its start
enum _Handle { none, move, resize, rotate }

class InteractiveViewerWithScale extends StatefulWidget {
  final TransformationController controller;
  final double minScale;
  final double maxScale;
  final double initialScale;
  final double horizontalBorder;
  final double verticalBorder;
  final ImageFilterResult image;
  final ImageStateScreen extState;
  final void Function(double, double) moveFilterPosition;
  final void Function(double, double) addFilterPosition;
  final void Function(double, double) changeTopRightOffset;
  final void Function(int) selectFilter;
  final void Function(double, double) rotateFilter;

  const InteractiveViewerWithScale(
      this.image,
      this.extState,
      this.controller,
      this.minScale,
      this.maxScale,
      this.initialScale,
      this.horizontalBorder,
      this.verticalBorder,
      this.moveFilterPosition,
      this.addFilterPosition,
      this.changeTopRightOffset,
      this.selectFilter,
      this.rotateFilter,
      {Key? key})
      : super(key: key);

  @override
  _InteractiveViewerWithScaleState createState() =>
      _InteractiveViewerWithScaleState();
}

class _InteractiveViewerWithScaleState
    extends State<InteractiveViewerWithScale> {
  double imgPixelsInDP = 1.0;
  double devicePixelsInDP = 1.0;
  late final void Function() listenerCallback = _calculateScaleUpdate;

  /// distance between the finger and the center of the moved shape at the
  /// start of a press-and-hold, so the shape doesn't jump to the finger
  Offset _grabOffset = Offset.zero;

  /// handle held down by the finger, drawn bigger while dragging
  _Handle _pressedHandle = _Handle.none;

  void _setPressed(_Handle handle) {
    if (_pressedHandle == handle) return;
    setState(() => _pressedHandle = handle);
  }

  @override
  void initState() {
    super.initState();
  }

  @override
  void didChangeDependencies() {
    devicePixelsInDP = MediaQuery.of(context).devicePixelRatio;
    widget.controller.removeListener(listenerCallback);
    widget.controller.addListener(listenerCallback);
    _calculateScaleUpdate();
    super.didChangeDependencies();
  }

  @override
  Widget build(BuildContext context) {
    EdgeInsets boundaryMargin = EdgeInsets.fromLTRB(
        0, 0, widget.horizontalBorder, widget.verticalBorder);
    return GestureDetector(
        onTapUp: onTapPosition,
        onLongPressMoveUpdate: onLongMove,
        onLongPressStart: onLongPressStart,
        onLongPressEnd: (_) => _setPressed(_Handle.none),
        onLongPressCancel: () => _setPressed(_Handle.none),
        child: InteractiveViewer(
            transformationController: widget.controller,
            maxScale: widget.maxScale,
            scaleEnabled: true,
            panEnabled: true,
            constrained: false,
            boundaryMargin: boundaryMargin,
            minScale: widget.minScale,
            child: SizedBox(
                width: widget.image.mainImage.width.toDouble(),
                height: widget.image.mainImage.height.toDouble(),
                child: CustomPaint(
                  size: Size(widget.image.mainImage.height.toDouble(),
                      widget.image.mainImage.width.toDouble()),
                  isComplex: true,
                  willChange: true,
                  painter: ImgPainter(widget.image),
                  foregroundPainter: ShapePainter(widget.extState.positions,
                      widget.extState.selectedFilterIndex, imgPixelsInDP,
                      resizing: _pressedHandle == _Handle.resize,
                      rotating: _pressedHandle == _Handle.rotate),
                ))));
  }

  onTapPosition(TapUpDetails details) {
    Offset offset = widget.controller.toScene(
      details.localPosition,
    );
    var selected = _detectSelectedFilter(offset);
    if (selected >= 0) {
      HapticFeedback.selectionClick();
      widget.selectFilter(selected);
    } else {
      HapticFeedback.selectionClick();
      widget.addFilterPosition(offset.dx, offset.dy);
    }
  }

  onLongMove(LongPressMoveUpdateDetails details) {
    Offset offset = widget.controller.toScene(
      details.localPosition,
    );
    // one gesture does one thing from start to finish: the mode is the one
    // picked in onLongPressStart, not the bloc flags, which arrive later and
    // may still describe a previous gesture
    switch (_pressedHandle) {
      case _Handle.rotate:
        widget.rotateFilter(offset.dx, offset.dy);
        break;
      case _Handle.resize:
        widget.changeTopRightOffset(offset.dx, offset.dy);
        break;
      case _Handle.move:
        widget.moveFilterPosition(
            offset.dx - _grabOffset.dx, offset.dy - _grabOffset.dy);
        break;
      case _Handle.none:
        break;
    }
  }

  onLongPressStart(LongPressStartDetails details) {
    Offset offset = widget.controller.toScene(
      details.localPosition,
    );
    _grabOffset = Offset.zero;
    _setPressed(_Handle.none);
    HapticFeedback.lightImpact(); // the hold registered, drag now
    int curIndex = widget.extState.selectedFilterIndex;
    if (curIndex > -1) {
      var curFilter = widget.extState.getSelectedPosition();
      if ((curFilter != null) &&
          (!curFilter.isRounded) &&
          curFilter
              .getRotationHandleClickRect(imgPixelsInDP)
              .contains(offset)) {
        _setPressed(_Handle.rotate);
        widget.rotateFilter(offset.dx, offset.dy);
        return; //rotating, don't change selected index
      }
      if ((curFilter != null) && _detectDragAreaClick(offset, curFilter)) {
        _setPressed(_Handle.resize);
        widget.changeTopRightOffset(offset.dx, offset.dy);
        return; //if we in resize mode, don't change selected index
      }
    }
    var selected = _detectSelectedFilter(offset);
    widget.selectFilter(selected);
    if (selected >= 0) {
      var picked = widget.extState.positions[selected];
      _grabOffset = Offset(offset.dx - picked.posX, offset.dy - picked.posY);
      _setPressed(_Handle.move);
      widget.moveFilterPosition(
          offset.dx - _grabOffset.dx, offset.dy - _grabOffset.dy);
    }
  }

  int _detectSelectedFilter(Offset offset) {
    int index = -1;
    double dist = 10000000;
    widget.extState.positions.asMap().forEach((key, value) {
      var tmp =
          sqrt(pow(value.posX - offset.dx, 2) + pow(value.posY - offset.dy, 2));
      if (value.isInnerPoint(offset.dx, offset.dy)) {
        if (tmp < dist) {
          index = key;
          dist = tmp;
        }
      }
    });
    return index;
  }

  bool _detectDragAreaClick(Offset click, FilterPosition? filter) {
    if (filter == null) return false;
    var rect = filter.getResizingAreaClickRect(imgPixelsInDP);
    return rect.contains(click);
  }

  void _calculateScaleUpdate() {
    var currentImgDPPX = devicePixelsInDP / widget.controller.value.row0[0];
    if ((currentImgDPPX * 100).round() != (imgPixelsInDP * 100).round()) {
      setState(() {
        imgPixelsInDP = currentImgDPPX;
      });
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(listenerCallback);
    super.dispose();
  }
}
