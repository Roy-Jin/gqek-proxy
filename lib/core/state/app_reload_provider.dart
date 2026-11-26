import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Incremented whenever the whole account scope should refetch.
final StateProvider<int> appReloadProvider = StateProvider<int>((Ref ref) => 0);
