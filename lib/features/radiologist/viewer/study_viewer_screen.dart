import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../../../core/api/studies_api.dart';
import '../../../core/models/study.dart';
import '../../../core/theme/app_colors.dart';
import '../../../l10n/generated/app_localizations.dart';

/// Displays a study's DICOM images by loading the OHIF web viewer inside a
/// [WebView], authenticated with a short-lived [ViewerToken]. Used by
/// radiologists (with a "write report" action) and by center/registrar
/// screens for a read-only view ([showReportAction] = false).
class StudyViewerScreen extends StatefulWidget {
  final String studyId;
  final bool showReportAction;

  const StudyViewerScreen({
    super.key,
    required this.studyId,
    this.showReportAction = true,
  });

  @override
  State<StudyViewerScreen> createState() => _StudyViewerScreenState();
}

class _StudyViewerScreenState extends State<StudyViewerScreen> {
  final _api = StudiesApi();
  late final WebViewController _controller;
  Timer? _refreshTimer;
  bool _loading = true;
  String? _error;
  Study? _study;

  @override
  void initState() {
    super.initState();
    // The OHIF toolbar's buttons wrap/overflow in phone portrait width —
    // force landscape while this screen is open, restored on dispose.
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    _api
        .getById(widget.studyId)
        .then((study) {
          if (mounted) setState(() => _study = study);
        })
        .catchError((_) {});
    if (kDebugMode) {
      AndroidWebViewController.enableDebugging(true);
    }
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(AppColors.background)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) async {
            final delivered = await _injectToken();
            if (!delivered && mounted) {
              setState(() {
                _error = AppLocalizations.of(
                  context,
                )!.studyViewer_loadDicomFailed;
                _loading = false;
              });
              return;
            }
            // loadRequest() only resolves once navigation *starts* — the
            // WebView stays blank (its background color, no spinner) while
            // the actual OHIF page loads over the network, since _loading
            // was already flipped false at that point. Wait for the page to
            // actually finish before dismissing the spinner.
            if (mounted) setState(() => _loading = false);
          },
          onWebResourceError: (error) {
            setState(
              () => _error = AppLocalizations.of(
                context,
              )!.studyViewer_loadViewerFailed(error.description),
            );
          },
        ),
      );
    _loadViewer();
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
    super.dispose();
  }

  Future<void> _loadViewer() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final token = await _api.viewerToken(widget.studyId);
      _scheduleRefresh(token.tokenExpiry);
      _pendingViewerToken = token.viewerToken;
      await _controller.loadRequest(Uri.parse(token.iframeViewerUrl));
      // _loading stays true — onPageFinished clears it once the page (not
      // just the navigation request) has actually finished loading.
    } catch (_) {
      setState(() {
        _error = AppLocalizations.of(context)!.studyViewer_loadDicomFailed;
        _loading = false;
      });
    }
  }

  String? _pendingViewerToken;

  Future<bool> _injectToken() async {
    final token = _pendingViewerToken;
    if (token == null) return false;
    final encodedToken = jsonEncode(token);
    for (var attempt = 0; attempt < 30; attempt++) {
      try {
        final result = await _controller.runJavaScriptReturningResult(
          'typeof window.__SUDARAD_SET_AUTH_TOKEN__ === "function" '
          '? (window.__SUDARAD_SET_AUTH_TOKEN__($encodedToken), true) : false',
        );
        if (result == true || result == 'true') return true;
      } catch (_) {
        // The OHIF app may still be initializing its authentication service.
      }
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    return false;
  }

  void _scheduleRefresh(DateTime expiry) {
    _refreshTimer?.cancel();
    final refreshAt = expiry.subtract(const Duration(minutes: 5));
    final delay = refreshAt.difference(DateTime.now());
    _refreshTimer = Timer(
      delay.isNegative ? Duration.zero : delay,
      _refreshToken,
    );
  }

  Future<void> _refreshToken() async {
    try {
      final token = await _api.viewerToken(widget.studyId);
      _pendingViewerToken = token.viewerToken;
      final delivered = await _injectToken();
      if (!delivered) {
        _refreshTimer = Timer(const Duration(minutes: 1), _refreshToken);
        return;
      }
      _scheduleRefresh(token.tokenExpiry);
    } catch (_) {
      // Silent — the viewer keeps working with the previous token until it
      // actually expires; the next scheduled attempt will retry.
      _refreshTimer = Timer(const Duration(minutes: 1), _refreshToken);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(l10n.studyViewer_title),
        actions: [
          if (widget.showReportAction &&
              _study != null &&
              _study!.status != StudyStatus.completed)
            IconButton(
              icon: const Icon(Icons.description_outlined),
              tooltip: l10n.studyViewer_writeReportTooltip,
              onPressed: () =>
                  context.push('/radiologist/report/${widget.studyId}'),
            ),
        ],
      ),
      body: Stack(
        children: [
          WebViewWidget(controller: _controller),
          if (_loading)
            Container(
              color: AppColors.background,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircularProgressIndicator(color: AppColors.primary),
                    const SizedBox(height: 12),
                    Text(
                      l10n.studyViewer_loadingViewer,
                      style: const TextStyle(color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
            ),
          if (_error != null)
            Container(
              color: AppColors.background,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      color: AppColors.danger,
                      size: 40,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _error!,
                      style: const TextStyle(color: AppColors.textPrimary),
                    ),
                    const SizedBox(height: 16),
                    OutlinedButton(
                      onPressed: _loadViewer,
                      child: Text(l10n.studyViewer_retry),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
