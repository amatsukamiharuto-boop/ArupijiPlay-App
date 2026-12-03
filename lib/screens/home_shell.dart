import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/i18n.dart';
import '../services/settings_store.dart';
import 'about_screen.dart';
import 'library_screen.dart';
import 'settings_screen.dart';
import 'support_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _NavItem {
  const _NavItem(this.icon, this.selectedIcon, this.label);
  final IconData icon;
  final IconData selectedIcon;
  final String label;
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    context.watch<SettingsStore>();
    final items = [
      _NavItem(Icons.sports_esports_outlined, Icons.sports_esports, context.t('Pustaka', 'Library')),
      _NavItem(Icons.tune, Icons.tune, context.t('Pengaturan', 'Settings')),
      _NavItem(Icons.favorite_border, Icons.favorite, context.t('Dukung', 'Support')),
      _NavItem(Icons.info_outline, Icons.info, context.t('Tentang', 'About')),
    ];
    return Scaffold(
      body: IndexedStack(index: _index, children: const [
        LibraryScreen(),
        SettingsScreen(),
        SupportScreen(),
        AboutScreen(),
      ]),
      // dipasang di bawah isi halaman (bukan menimpa), jadi daftar tidak tertutup
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: _PillNav(index: _index, items: items, onTap: (i) => setState(() => _index = i)),
        ),
      ),
    );
  }
}

/// Navigasi berbentuk pil: tab yang aktif melebar dan menampilkan namanya, yang lain hanya ikon.
class _PillNav extends StatelessWidget {
  const _PillNav({required this.index, required this.items, required this.onTap});
  final int index;
  final List<_NavItem> items;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      height: 62,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(31),
        border: Border.all(color: scheme.onSurface.withAlpha(dark ? 30 : 20)),
        boxShadow: [
          BoxShadow(color: Colors.black.withAlpha(dark ? 110 : 28), blurRadius: 22, offset: const Offset(0, 8)),
        ],
      ),
      child: Row(
        children: [
          for (var i = 0; i < items.length; i++)
            Expanded(
              flex: i == index ? 4 : 2,
              child: _tab(context, scheme, items[i], i == index, () => onTap(i)),
            ),
        ],
      ),
    );
  }

  Widget _tab(BuildContext context, ColorScheme scheme, _NavItem item, bool selected, VoidCallback onTap) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(25),
          gradient: selected ? LinearGradient(colors: [scheme.primary, scheme.secondary]) : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(selected ? item.selectedIcon : item.icon,
                size: 22, color: selected ? Colors.white : scheme.onSurface.withAlpha(170)),
            if (selected) ...[
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
