import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

/// A colour-matrix effect on [child], applied as an image filter.
///
/// v4-fix: a `ColorFiltered` (ColorFilterLayer) inside the second and later
/// track-matte composites of a frame was dropped by the compositor (only the
/// first matted panel of panel_collage showed its tint), while image filters
/// (blur) worked. `ui.ColorFilter` is also an `ImageFilter`, so the same
/// matrix goes through an ImageFilterLayer instead.
Widget colorMatrixFx(List<double> matrix, Widget child) =>
    ImageFiltered(imageFilter: ui.ColorFilter.matrix(matrix), child: child);
