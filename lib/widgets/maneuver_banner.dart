import 'package:flutter/material.dart';
import '../models/route_models.dart';
import '../utils/formatters.dart';

class ManeuverBanner extends StatelessWidget {
  final RouteOption activeRoute;
  final Map<String, dynamic> activeManeuver;
  final int activeManeuverIndex;
  final int currentPointIndex;
  final bool isNavigating;
  final bool gpsActive;
  final VoidCallback? onPrev;
  final VoidCallback? onNext;

  const ManeuverBanner({
    super.key,
    required this.activeRoute,
    required this.activeManeuver,
    required this.activeManeuverIndex,
    this.currentPointIndex = 0,
    required this.isNavigating,
    required this.gpsActive,
    this.onPrev,
    this.onNext,
  });

  String _formatLegDistance(dynamic lengthKm) {
    final km = (lengthKm as num?)?.toDouble() ?? 0.0;
    if (km <= 0) return 'Now';
    if (km < 1.0) return '${(km * 1000).round()} m';
    return '${km.toStringAsFixed(1)} km';
  }

  @override
  Widget build(BuildContext context) {
    final int? type = (activeManeuver['type'] as num?)?.toInt();
    final String instruction =
        activeManeuver['instruction']?.toString() ?? 'Continue';
    final String distanceText = _formatLegDistance(activeManeuver['length']);
    final int totalSteps = activeRoute.maneuvers.length;
    final traffic = estimateTraffic(activeRoute);
    final ahead = upcomingCongestionAhead(activeRoute, currentPointIndex);

    return Material(
      type: MaterialType.transparency,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(
          color: const Color(0xF214151C),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFF2B2F40)),
          boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 14)],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: const Color(0xFF00F2FF).withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: const Color(0xFF00F2FF).withValues(alpha: 0.45),
                    ),
                  ),
                  child: Icon(
                    maneuverIcon(type),
                    color: const Color(0xFF00F2FF),
                    size: 26,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            distanceText,
                            style: const TextStyle(
                              color: Color(0xFF00F2FF),
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.3,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: (gpsActive
                                      ? const Color(0xFF25D366)
                                      : Colors.white38)
                                  .withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              gpsActive ? 'LIVE GPS' : 'PREVIEW',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: gpsActive
                                    ? const Color(0xFF25D366)
                                    : Colors.white70,
                              ),
                            ),
                          ),
                          const Spacer(),
                          Text(
                            'Step ${activeManeuverIndex + 1}/$totalSteps',
                            style: const TextStyle(
                              color: Colors.white54,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        instruction,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          height: 1.25,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Flexible(
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: traffic.color.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: traffic.color.withValues(alpha: 0.5),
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
                      if (ahead != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: ahead.color.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: ahead.color.withValues(alpha: 0.65),
                            ),
                          ),
                          child: Text(
                            ahead.text,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: ahead.color,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                _StepButton(
                  icon: Icons.chevron_left,
                  label: 'Prev',
                  onPressed: onPrev,
                ),
                const SizedBox(width: 6),
                _StepButton(
                  icon: Icons.chevron_right,
                  label: 'Next',
                  onPressed: onNext,
                  isPrimary: isNavigating,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final bool isPrimary;

  const _StepButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.isPrimary = false,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      child: GestureDetector(
        onTap: onPressed,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: enabled && isPrimary
                ? const Color(0xFF00F2FF).withValues(alpha: 0.18)
                : const Color(0xFF1C1F2B),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: enabled && isPrimary
                  ? const Color(0xFF00F2FF)
                  : const Color(0xFF2D3142),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 16,
                color: enabled ? Colors.white : Colors.white30,
              ),
              const SizedBox(width: 2),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: enabled ? Colors.white : Colors.white30,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}