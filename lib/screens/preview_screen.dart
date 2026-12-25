import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:gal/gal.dart';

class PreviewScreen extends StatefulWidget {
  final Uint8List imageBytes;
  final String filterLabel;

  const PreviewScreen({
    super.key,
    required this.imageBytes,
    required this.filterLabel,
  });

  @override
  State<PreviewScreen> createState() => _PreviewScreenState();
}

class _PreviewScreenState extends State<PreviewScreen> {
  bool _saving = false;
  bool _saved = false;

  Future<void> _saveToGallery() async {
    if (_saving || _saved) return;
    setState(() => _saving = true);

    try {
      await Gal.putImageBytes(
        widget.imageBytes,
        album: 'SnapCam',
        name: 'snap_${DateTime.now().millisecondsSinceEpoch}',
      );

      if (!mounted) return;
      setState(() {
        _saving = false;
        _saved = true;
      });
      _showMessage('تم حفظ الصورة في المعرض ✅');
    } on GalException catch (e) {
      if (e.type == GalExceptionType.permissionDenied) {
        final granted = await Gal.requestPermission(toAlbum: true);
        if (granted) {
          try {
            await Gal.putImageBytes(
              widget.imageBytes,
              album: 'SnapCam',
              name: 'snap_${DateTime.now().millisecondsSinceEpoch}',
            );
            if (!mounted) return;
            setState(() {
              _saving = false;
              _saved = true;
            });
            _showMessage('تم حفظ الصورة في المعرض ✅');
            return;
          } catch (_) {}
        }
        if (!mounted) return;
        setState(() => _saving = false);
        _showMessage('يرجى السماح بصلاحية حفظ الصور من إعدادات التطبيق', isError: true);
        return;
      }

      if (!mounted) return;
      setState(() => _saving = false);
      _showMessage('تعذر الحفظ: ${e.type.message}', isError: true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      _showMessage('حدث خطأ أثناء حفظ الصورة', isError: true);
    }
  }

  void _showMessage(String text, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        backgroundColor: isError ? Colors.redAccent : const Color(0xFF1E1E1E),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          InteractiveViewer(
            minScale: 1.0,
            maxScale: 3.0,
            child: Image.memory(
              widget.imageBytes,
              fit: BoxFit.contain,
            ),
          ),
          // Top bar
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Container(
              padding: EdgeInsets.only(
                top: MediaQuery.of(context).padding.top + 10,
                left: 16,
                right: 16,
                bottom: 12,
              ),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.black54, Colors.transparent],
                ),
              ),
              child: Row(
                children: [
                  _CircleActionButton(
                    icon: Icons.close_rounded,
                    tooltip: 'إغلاق',
                    onTap: () => Navigator.of(context).pop(),
                  ),
                  const Spacer(),
                  if (widget.filterLabel.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black45,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Colors.white24),
                      ),
                      child: Text(
                        widget.filterLabel,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          // Bottom action bar
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Container(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).padding.bottom + 20,
                top: 24,
                left: 24,
                right: 24,
              ),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [Colors.black87, Colors.transparent],
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.replay_rounded, color: Colors.white),
                    label: const Text(
                      'إعادة التصوير',
                      style: TextStyle(color: Colors.white, fontSize: 15),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Colors.white38),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(28),
                      ),
                    ),
                  ),
                  ElevatedButton.icon(
                    onPressed: _saving ? null : _saveToGallery,
                    icon: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.black,
                            ),
                          )
                        : Icon(
                            _saved ? Icons.check_rounded : Icons.download_rounded,
                            color: Colors.black,
                          ),
                    label: Text(
                      _saved ? 'تم الحفظ' : 'حفظ في المعرض',
                      style: const TextStyle(
                        color: Colors.black,
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor:
                          _saved ? Colors.greenAccent : const Color(0xFFFFFC00),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 22,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(28),
                      ),
                    ),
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

class _CircleActionButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  const _CircleActionButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.black45,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Icon(icon, color: Colors.white, size: 24),
          ),
        ),
      ),
    );
  }
}
