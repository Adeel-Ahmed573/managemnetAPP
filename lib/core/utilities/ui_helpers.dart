import 'package:flutter/foundation.dart';

/// Disposes controllers owned by a `showDialog` or `showModalBottomSheet`
/// helper after the route exit animation finishes, preventing
/// "TextEditingController was used after being disposed" assertions during
/// dialog fade/slide-out frames.
void disposeControllersLater(List<ChangeNotifier> controllers) {
  Future<void>.delayed(const Duration(milliseconds: 500), () {
    for (final c in controllers) {
      c.dispose();
    }
  });
}
