import 'package:flutter_riverpod/flutter_riverpod.dart';

typedef DeviceClock = DateTime Function();

/// Read once at confirmation. Derive both UTC and the original civil date
/// and offset from that same local value, independently of scheduling.
final clockProvider = Provider<DeviceClock>((ref) => DateTime.now);
