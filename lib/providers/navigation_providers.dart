import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Notifier untuk mengontrol indeks tab navigasi utama
class NavigationIndexNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void setIndex(int index) => state = index;
}

final navigationIndexProvider =
    NotifierProvider<NavigationIndexNotifier, int>(NavigationIndexNotifier.new);
