# Local patches

Target: Flutter 3.47.7 (Dart 3.13.5).

- `lib/prism_list.dart`, `lib/route_motion_hold.dart`,
  `lib/keyed_animated_list.dart`: add `import 'package:flutter/rendering.dart';`.
  `ScrollCacheExtent` lives in `rendering`, and Flutter 3.47 does not re-export
  it from `widgets.dart`. Without this import the Windows/AOT compiler reports
  `Type 'ScrollCacheExtent' not found` even though analysis passes.

Everything else is untouched from prism_ui 0.1.3 (GPL-3.0, see LICENSE/NOTICE).
