import 'package:material_ui/material_ui.dart';

/// Shows a non-dismissible "Loading pages... a / b" dialog while [task] runs.
/// [message] builds the text from the (done, total) progress the task reports.
Future<T> runWithBusyDialog<T>(
  BuildContext context,
  String Function(int done, int total) message,
  Future<T> Function(void Function(int done, int total) report) task,
) async {
  final progress = ValueNotifier<(int, int)>((0, 0));
  final navigator = Navigator.of(context, rootNavigator: true);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    useRootNavigator: true,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: ValueListenableBuilder<(int, int)>(
          valueListenable: progress,
          builder: (_, p, _) => Row(children: [
            const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 3)),
            const SizedBox(width: 20),
            Expanded(child: Text(message(p.$1, p.$2))),
          ]),
        ),
      ),
    ),
  );
  try {
    return await task((done, total) => progress.value = (done, total));
  } finally {
    navigator.pop();
    progress.dispose();
  }
}
