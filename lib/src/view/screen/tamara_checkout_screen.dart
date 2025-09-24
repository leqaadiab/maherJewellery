import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:martfury/core/app_config.dart';
import 'package:martfury/src/theme/app_fonts.dart';
import 'package:webview_flutter/webview_flutter.dart';

class TamaraCheckoutScreen extends StatefulWidget {
  final String url;
  const TamaraCheckoutScreen({super.key, required this.url});

  @override
  State<TamaraCheckoutScreen> createState() => _TamaraCheckoutScreenState();
}

class _TamaraCheckoutScreenState extends State<TamaraCheckoutScreen> {
  late final WebViewController _controller;
  bool _loading = true;

  bool _isReturnToStore(Uri uri) {
    final base = Uri.parse(AppConfig.apiBaseUrl);
    final isStore = uri.host == base.host;
    final p = uri.path.toLowerCase();
    final ok = p.contains('thank') || p.contains('success');
    final cancelled = p.contains('cancel') || p.contains('fail');
    if (isStore && ok) {
      Navigator.pop(context, true);
      return true;
    }
    if (isStore && cancelled) {
      Navigator.pop(context, false);
      return true;
    }
    return false;
  }

  @override
  void initState() {
    super.initState();
    _controller =
        WebViewController()
          ..setJavaScriptMode(JavaScriptMode.unrestricted)
          ..setBackgroundColor(const Color(0x00000000))
          ..setNavigationDelegate(
            NavigationDelegate(
              onPageFinished: (_) => setState(() => _loading = false),
              onNavigationRequest: (req) {
                if (_isReturnToStore(req.url as Uri)) {
                  return NavigationDecision.prevent;
                }
                return NavigationDecision.navigate;
              },
            ),
          )
          ..loadRequest(Uri.parse(widget.url));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          tr('Tamara'),
          style: kAppTextStyle(fontWeight: FontWeight.w600),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.pop(context, null),
          ),
        ],
      ),
      body: Stack(
        children: [
          WebViewWidget(controller: _controller),
          if (_loading)
            const Center(child: CircularProgressIndicator(strokeWidth: 2)),
        ],
      ),
    );
  }
}
