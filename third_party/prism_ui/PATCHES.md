# Local patches

Target: Flutter 3.47.7 (Dart 3.13.5).

- `lib/prism_list.dart`, `lib/route_motion_hold.dart`,
  `lib/keyed_animated_list.dart`: add `import 'package:flutter/rendering.dart';`.
  `ScrollCacheExtent` lives in `rendering`, and Flutter 3.47 does not re-export
  it from `widgets.dart`. Without this import the Windows/AOT compiler reports
  `Type 'ScrollCacheExtent' not found` even though analysis passes.

- `lib/scaffold.dart`: always wrap the body in `BottomInsetScope` and always
  use the desktop `Stack` frame. Previously a `null` foot skipped both, so
  pages that toggle `foot` for a selection bar remounted their whole body and
  reset scroll positions (e.g. the library grid jumped back to the top after
  selecting an item near the bottom).

- `lib/scaffold.dart` (`AppBar`): paint `SurfaceLevel.page` behind page bars.
  The bar floats over the body, so without a background scrolled content ran
  underneath and made the title unreadable. Modal sheets (`ScaffoldSurface
  .isModal`) still get `Surface.transparent`, preserving their own surface.

Everything else is untouched from prism_ui 0.1.3 (GPL-3.0, see LICENSE/NOTICE).
