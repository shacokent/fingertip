import 'package:flutter/material.dart';

/// Going back to the viewfinder discards only this shot. An automatically
/// opened lash editor may still have a private, uncommitted set of changes.
class MakeupRetakeButton extends StatelessWidget {
  const MakeupRetakeButton({
    super.key,
    required this.onPressed,
    this.confirmLashChanges = false,
  });

  final VoidCallback? onPressed;
  final bool confirmLashChanges;

  Future<void> _request(BuildContext context) async {
    if (confirmLashChanges) {
      final discard = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          scrollable: true,
          title: const Text('放弃这次美睫调整？'),
          content: const Text('重拍会回到实时试妆，保留拍照前的妆效。'),
          actions: [
            TextButton(
              key: const ValueKey('lash-discard-retake'),
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('放弃并重拍'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('继续编辑'),
            ),
          ],
        ),
      );
      if (!context.mounted || discard != true) return;
    }
    if (ModalRoute.of(context)?.isCurrent == true) onPressed?.call();
  }

  @override
  Widget build(BuildContext context) => TextButton.icon(
    key: const ValueKey('photo-retake'),
    onPressed: onPressed == null ? null : () => _request(context),
    style: TextButton.styleFrom(
      minimumSize: const Size(64, 44),
      padding: const EdgeInsets.symmetric(horizontal: 5),
    ),
    icon: const Icon(Icons.camera_alt_outlined, size: 18),
    label: Text(
      '重拍',
      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
      textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3),
    ),
  );
}
