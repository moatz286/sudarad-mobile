import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../l10n/generated/app_localizations.dart';
import '../api/geo_api.dart';
import '../theme/app_theme.dart';

/// Address field with Google suggestions, a "use my location" GPS button and a
/// draggable map pin. Owns no state about the center: it reports changes via
/// [onChanged] and edits [addressController] in place.
class LocationPicker extends StatefulWidget {
  final TextEditingController addressController;
  final double? latitude;
  final double? longitude;
  final void Function(double lat, double lng, String? city) onChanged;

  const LocationPicker({
    super.key,
    required this.addressController,
    required this.latitude,
    required this.longitude,
    required this.onChanged,
  });

  @override
  State<LocationPicker> createState() => _LocationPickerState();
}

class _LocationPickerState extends State<LocationPicker> {
  static const _sudan = LatLng(15.5007, 32.5599);
  final _api = GeoApi();
  Timer? _debounce;
  List<PlaceSuggestion> _suggestions = [];
  bool _busy = false;
  String? _error;
  String _session = DateTime.now().microsecondsSinceEpoch.toString();
  GoogleMapController? _map;
  double? _lat;
  double? _lng;
  bool _programmatic = false;

  @override
  void initState() {
    super.initState();
    _lat = widget.latitude;
    _lng = widget.longitude;
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _map?.dispose();
    super.dispose();
  }

  String get _lang => Localizations.localeOf(context).languageCode == 'ar' ? 'ar' : 'en';

  void _onTyped(String text) {
    if (_programmatic) return;
    _debounce?.cancel();
    if (text.trim().length < 3) {
      setState(() => _suggestions = []);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      try {
        final s = await _api.autocomplete(text.trim(), _session, _lang);
        if (mounted) setState(() => _suggestions = s);
      } catch (_) {
        if (mounted) setState(() => _suggestions = []);
      }
    });
  }

  void _apply(ResolvedPlace p) {
    _programmatic = true;
    widget.addressController.text = p.address;
    _programmatic = false;
    setState(() {
      _lat = p.latitude;
      _lng = p.longitude;
      _suggestions = [];
    });
    _map?.animateCamera(CameraUpdate.newLatLngZoom(LatLng(p.latitude, p.longitude), 16));
    widget.onChanged(p.latitude, p.longitude, p.city);
  }

  Future<void> _guard(Future<void> Function() body, AppLocalizations l10n) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await body();
    } catch (_) {
      if (mounted) setState(() => _error = l10n.centerSettings_locationLookupFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pick(PlaceSuggestion s, AppLocalizations l10n) => _guard(() async {
        final p = await _api.place(s.placeId, _session, _lang);
        _session = DateTime.now().microsecondsSinceEpoch.toString();
        _apply(p);
      }, l10n);

  Future<void> _resolve(double lat, double lng, AppLocalizations l10n) async {
    setState(() {
      _lat = lat;
      _lng = lng;
    });
    widget.onChanged(lat, lng, null);
    await _guard(() async => _apply(await _api.reverse(lat, lng, _lang)), l10n);
  }

  Future<void> _useGps(AppLocalizations l10n) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        if (mounted) setState(() => _error = l10n.centerSettings_gpsDenied);
        return;
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 15)),
      );
      if (!mounted) return;
      await _resolve(pos.latitude, pos.longitude, l10n);
    } catch (_) {
      if (mounted) setState(() => _error = l10n.centerSettings_gpsFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final hasPin = _lat != null && _lng != null;
    final pin = hasPin ? LatLng(_lat!, _lng!) : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: widget.addressController,
          onChanged: _onTyped,
          decoration: InputDecoration(labelText: l10n.centerSettings_addressLabel),
        ),
        if (_suggestions.isNotEmpty)
          Card(
            margin: const EdgeInsets.only(top: 4),
            child: Column(children: [
              for (final s in _suggestions)
                ListTile(
                  dense: true,
                  title: Text(s.mainText),
                  subtitle: s.secondaryText.isEmpty ? null : Text(s.secondaryText),
                  onTap: () => _pick(s, l10n),
                ),
            ]),
          ),
        const SizedBox(height: AppTheme.gap),
        Row(children: [
          OutlinedButton.icon(
            onPressed: _busy ? null : () => _useGps(l10n),
            icon: _busy
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.my_location, size: 18),
            label: Text(l10n.centerSettings_useMyLocation),
          ),
          if (hasPin) ...[
            const SizedBox(width: 12),
            Directionality(
              textDirection: TextDirection.ltr,
              child: Text('${_lat!.toStringAsFixed(5)}, ${_lng!.toStringAsFixed(5)}',
                  style: Theme.of(context).textTheme.bodySmall),
            ),
          ],
        ]),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
        const SizedBox(height: AppTheme.gap),
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            height: 240,
            child: GoogleMap(
              initialCameraPosition: CameraPosition(target: pin ?? _sudan, zoom: pin != null ? 16 : 6),
              onMapCreated: (c) => _map = c,
              myLocationButtonEnabled: false,
              zoomControlsEnabled: false,
              mapToolbarEnabled: false,
              // Let the map take pan gestures inside a scrolling form.
              gestureRecognizers: {
                Factory<OneSequenceGestureRecognizer>(() => EagerGestureRecognizer()),
              },
              onTap: (p) => _resolve(p.latitude, p.longitude, l10n),
              markers: {
                if (pin != null)
                  Marker(
                    markerId: const MarkerId('center'),
                    position: pin,
                    draggable: true,
                    onDragEnd: (p) => _resolve(p.latitude, p.longitude, l10n),
                  ),
              },
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(l10n.centerSettings_locationMapHint, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}
