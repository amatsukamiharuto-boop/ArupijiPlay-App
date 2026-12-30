import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/i18n.dart';
import '../services/settings_store.dart';
import 'library_screen.dart';
import 'settings_screen.dart';
import 'translate_hub_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    context.watch<SettingsStore>();
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final items = <List<Object>>[
      [Icons.sports_esports_outlined, Icons.sports_esports, context.t('Pustaka', 'Library')],
      [Icons.translate, Icons.translate, context.t('Terjemahan', 'Translation')],
      [Icons.settings_outlined, Icons.settings, context.t('Pengaturan', 'Settings')],
    ];
    return Scaffold(
      body: IndexedStack(index: _index, children: const [
        LibraryScreen(),
        TranslateHubScreen(),
        SettingsScreen(),
      ]),
      // Bar bawah tiga tab. Tab aktif ditandai garis biru di atas ikon.
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: scheme.surface,
          border: Border(top: BorderSide(color: scheme.onSurface.withAlpha(dark ? 26 : 18))),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 62,
            child: Row(
              children: [
                for (var i = 0; i < items.length; i++)
                  Expanded(
                    child: InkWell(
                      onTap: () => setState(() => _index = i),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            height: 3,
                            width: i == _index ? 34 : 0,
                            margin: const EdgeInsets.only(bottom: 6),
                            decoration: BoxDecoration(color: scheme.primary, borderRadius: BorderRadius.circular(2)),
                          ),
                          Icon(i == _index ? items[i][1] as IconData : items[i][0] as IconData,
                              size: 23, color: i == _index ? scheme.primary : scheme.onSurface.withAlpha(150)),
                          const SizedBox(height: 2),
                          Text(items[i][2] as String,
                              style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: i == _index ? FontWeight.w700 : FontWeight.w500,
                                  color: i == _index ? scheme.primary : scheme.onSurface.withAlpha(150))),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
