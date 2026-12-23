import 'package:flutter/material.dart';
import '../models/route_models.dart';
import '../utils/formatters.dart';

class ActiveNavBar extends StatelessWidget {
  final RouteOption activeRoute;
  final bool isMuted;
  final VoidCallback onToggleMute;
  final VoidCallback onExit;

  const ActiveNavBar({
    super.key,
    required this.activeRoute,
    required this.isMuted,
    required this.onToggleMute,
    required this.onExit,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xEE14151C),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF232530)),
        boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 12)],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${formatDuration(activeRoute.durationMin)} • ${activeRoute.distanceKm.toStringAsFixed(1)} km',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${formatEta(activeRoute.durationMin)} • ${activeRoute.isTollFree ? 'Toll-Free' : 'Est. Toll RM ${activeRoute.tollRm.toStringAsFixed(2)}'}',
                  style: TextStyle(
                    fontSize: 12,
                    color: activeRoute.isTollFree
                        ? const Color(0xFF25D366)
                        : const Color(0xFF00F2FF),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: onToggleMute,
            tooltip: isMuted ? 'Unmute Voice' : 'Mute Voice',
            icon: Icon(
              isMuted ? Icons.volume_off : Icons.volume_up,
              color: isMuted
                  ? const Color(0xFFFF5566)
                  : const Color(0xFF00F2FF),
            ),
          ),
          const SizedBox(width: 4),
          ElevatedButton(
            onPressed: onExit,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFF5566),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text(
              'Exit',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }
}

class RouteComparisonSheet extends StatelessWidget {
  final List<RouteOption> routes;
  final int selectedIndex;
  final RouteSortMode sortMode;
  final String? errorText;
  final ValueChanged<RouteSortMode> onSortChanged;
  final ValueChanged<int> onRouteSelected;
  final VoidCallback onStartNavigation;

  const RouteComparisonSheet({
    super.key,
    required this.routes,
    required this.selectedIndex,
    required this.sortMode,
    required this.errorText,
    required this.onSortChanged,
    required this.onRouteSelected,
    required this.onStartNavigation,
  });

  @override
  Widget build(BuildContext context) {
    if (errorText != null) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xEE1A1B26),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFFF5566)),
        ),
        child: Text(
          errorText!,
          style: const TextStyle(color: Color(0xFFFF8894), fontSize: 13),
        ),
      );
    }

    if (routes.isEmpty) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xEE14151C),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF232530)),
        boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 12)],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Text(
                'Suggested Routes',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
              const Spacer(),
              DropdownButton<RouteSortMode>(
                value: sortMode,
                dropdownColor: const Color(0xFF1A1B26),
                underline: const SizedBox.shrink(),
                style: const TextStyle(color: Colors.white70, fontSize: 12),
                onChanged: (mode) {
                  if (mode != null) onSortChanged(mode);
                },
                items: const [
                  DropdownMenuItem(
                    value: RouteSortMode.timeLowToHigh,
                    child: Text('Fastest first'),
                  ),
                  DropdownMenuItem(
                    value: RouteSortMode.timeHighToLow,
                    child: Text('Slowest first'),
                  ),
                  DropdownMenuItem(
                    value: RouteSortMode.costLowToHigh,
                    child: Text('Cheapest toll'),
                  ),
                  DropdownMenuItem(
                    value: RouteSortMode.costHighToLow,
                    child: Text('Highest toll'),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 165),
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: routes.length,
              separatorBuilder: (_, _) => const SizedBox(height: 6),
              itemBuilder: (context, idx) {
                final route = routes[idx];
                final isSelected = idx == selectedIndex;
                final traffic = estimateTraffic(route);
                final accentColor = route.isTollFree
                    ? const Color(0xFF25D366)
                    : const Color(0xFF00F2FF);

                return GestureDetector(
                  onTap: () => onRouteSelected(idx),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? const Color(0xFF1F2335)
                          : const Color(0xFF181A24),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isSelected
                            ? accentColor
                            : const Color(0xFF262938),
                        width: isSelected ? 1.5 : 1.0,
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                route.label,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13.5,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Wrap(
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 8,
                                runSpacing: 4,
                                children: [
                                  Text(
                                    '${formatDuration(route.durationMin)} • ${route.distanceKm.toStringAsFixed(1)} km',
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 12,
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: traffic.color
                                          .withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                        color: traffic.color
                                            .withValues(alpha: 0.55),
                                      ),
                                    ),
                                    child: Text(
                                      traffic.label,
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                        color: traffic.color,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          route.isTollFree
                              ? 'Free'
                              : 'RM ${route.tollRm.toStringAsFixed(2)}',
                          style: TextStyle(
                            color: accentColor,
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: onStartNavigation,
              icon: const Icon(Icons.navigation, size: 18),
              label: const Text(
                'Start Navigation',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF00F2FF),
                foregroundColor: const Color(0xFF090A0E),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}