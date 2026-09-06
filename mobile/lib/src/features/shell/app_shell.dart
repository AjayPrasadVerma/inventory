import 'package:flutter/material.dart';

import '../../models/auth.dart';
import '../dashboard/dashboard_screen.dart';
import '../directory/directory_screens.dart';
import '../search/search_screen.dart';
import 'bottom_tabs.dart';

/// The app's four tabs, and nothing else.
///
/// They are the website's menu, in the website's order — Dashboard, Vendors,
/// Karigars, Products. Sale and Customers are out of scope and hidden there too,
/// so they are absent here rather than disabled. Anything the phone gains that
/// the website does not have would be a second app to keep in step.
///
/// The bar sits at the bottom because that is the half of a phone a thumb
/// reaches, and because the owner is holding the phone one-handed while doing
/// something else with the other.
class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.user});

  final AuthUser user;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _tab = 0;

  static const _tabs = [
    TabItem(label: 'Dashboard', icon: Icons.space_dashboard_outlined),
    TabItem(label: 'Vendors', icon: Icons.local_shipping_outlined),
    TabItem(label: 'Karigars', icon: Icons.handyman_outlined),
    TabItem(label: 'Products', icon: Icons.inventory_2_outlined),
    // Not on the website's menu, and the one addition to it. Each tab searches
    // its own list; this answers the question they cannot — a name the owner has
    // not yet placed in one of the three.
    TabItem(label: 'Search', icon: Icons.search_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // IndexedStack, not a swap: a tab keeps its scroll position, its search
      // box and its loaded pages while another is open. Rebuilding each one on
      // every visit would re-fetch a list the owner had already scrolled.
      body: IndexedStack(
        index: _tab,
        children: [
          DashboardScreen(user: widget.user),
          const VendorsScreen(),
          const KarigarsScreen(),
          const ProductsScreen(),
          const SearchScreen(),
        ],
      ),
      // The bar floats over the page rather than reserving a strip under it, so
      // a list scrolls behind it and its last row is not cut off — each screen
      // pads its own bottom to clear it.
      extendBody: true,
      bottomNavigationBar: BottomTabs(
        items: _tabs,
        index: _tab,
        onSelected: (i) => setState(() => _tab = i),
      ),
    );
  }
}
