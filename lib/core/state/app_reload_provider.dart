import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

/// Incremented whenever the whole account scope should refetch.
final StateProvider<int> appReloadProvider = StateProvider<int>((Ref ref) => 0);
