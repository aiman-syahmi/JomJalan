import 'dart:async';
import 'package:flutter/material.dart';
import '../models/route_models.dart';
import '../services/gps_service.dart';
import '../services/search_service.dart';

void openPlacePicker({
  required BuildContext context,
  required bool isOrigin,
  required ValueChanged<MyPlace> onPlaceSelected,
}) {
  final searchCtrl = TextEditingController();
  List<MyPlace> results = malaysiaPlaces;
  bool searching = false;
  String? errorText;
  Timer? debounce;
  int requestSeq = 0;

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF14151C),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setModalState) {
          void onQueryChanged(String value) {
            debounce?.cancel();
            final trimmed = value.trim();

            if (trimmed.isEmpty) {
              requestSeq++;
              if (!ctx.mounted) return;
              setModalState(() {
                results = malaysiaPlaces;
                searching = false;
                errorText = null;
              });
              return;
            }

            if (trimmed.length < 3) {
              requestSeq++;
              if (!ctx.mounted) return;
              setModalState(() {
                results = const [];
                searching = false;
                errorText = 'Type at least 3 characters to search.';
              });
              return;
            }

            final int currentSeq = ++requestSeq;
            if (!ctx.mounted) return;
            setModalState(() {
              searching = true;
              errorText = null;
            });

            debounce = Timer(const Duration(milliseconds: 350), () async {
              try {
                final found = await searchPlacesOnline(trimmed);
                if (!ctx.mounted || currentSeq != requestSeq) return;
                setModalState(() {
                  results = found;
                  searching = false;
                  errorText = found.isEmpty ? 'No places found' : null;
                });
              } catch (e) {
                if (!ctx.mounted || currentSeq != requestSeq) return;
                setModalState(() {
                  results = const [];
                  searching = false;
                  errorText = 'Search error: $e';
                });
              }
            });
          }

          return Padding(
            padding:
            EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
            child: SizedBox(
              height: MediaQuery.of(ctx).size.height * 0.65,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
                    child: TextField(
                      controller: searchCtrl,
                      autofocus: true,
                      onChanged: onQueryChanged,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        prefixIcon: Icon(
                          isOrigin ? Icons.my_location : Icons.search,
                          color: isOrigin
                              ? const Color(0xFF00F2FF)
                              : const Color(0xFFFF5566),
                        ),
                        hintText: isOrigin
                            ? 'Search starting location...'
                            : 'Search any place, mall, or jalan...',
                        filled: true,
                        fillColor: const Color(0xFF1A1B26),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                        suffixIcon: searching
                            ? const Padding(
                          padding: EdgeInsets.all(12),
                          child: SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                                strokeWidth: 2),
                          ),
                        )
                            : (searchCtrl.text.isNotEmpty
                            ? IconButton(
                          icon: const Icon(Icons.clear,
                              color: Colors.white54),
                          onPressed: () {
                            if (!ctx.mounted) return;
                            searchCtrl.clear();
                            onQueryChanged('');
                          },
                        )
                            : null),
                      ),
                    ),
                  ),
                  if (isOrigin)
                    ListTile(
                      leading: const Icon(Icons.gps_fixed,
                          color: Color(0xFF00F2FF)),
                      title: const Text(
                        'Use Current Location',
                        style: TextStyle(
                          color: Color(0xFF00F2FF),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      subtitle: const Text(
                        'Pinpoint via phone / browser GPS',
                        style: TextStyle(color: Colors.white54, fontSize: 12),
                      ),
                      onTap: () async {
                        if (!ctx.mounted) return;
                        setModalState(() => searching = true);
                        try {
                          final current =
                          await GpsService.getCurrentLocationPlace();
                          if (!ctx.mounted) return;
                          if (current != null) {
                            onPlaceSelected(current);
                            Navigator.pop(ctx);
                          } else {
                            setModalState(() => searching = false);
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              const SnackBar(
                                content: Text(
                                    'Location permission denied or GPS disabled.'),
                              ),
                            );
                          }
                        } catch (e) {
                          if (!ctx.mounted) return;
                          setModalState(() => searching = false);
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            SnackBar(content: Text('GPS error: $e')),
                          );
                        }
                      },
                    ),
                  const Divider(color: Color(0xFF232530), height: 1),
                  Expanded(
                    child: errorText != null
                        ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          errorText!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white54),
                        ),
                      ),
                    )
                        : results.isEmpty
                        ? const Center(
                      child: Text('No places found',
                          style: TextStyle(color: Colors.white54)),
                    )
                        : ListView.builder(
                      itemCount: results.length,
                      itemBuilder: (_, i) {
                        final place = results[i];
                        return ListTile(
                          leading: const Icon(Icons.place_outlined,
                              color: Colors.white54),
                          title: Text(place.name,
                              style: const TextStyle(
                                  color: Colors.white)),
                          subtitle: Text(
                            place.subtitle,
                            style: const TextStyle(
                                color: Colors.white54, fontSize: 12),
                          ),
                          onTap: () {
                            onPlaceSelected(place);
                            Navigator.pop(ctx);
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  ).whenComplete(() {
    debounce?.cancel();
  });
}